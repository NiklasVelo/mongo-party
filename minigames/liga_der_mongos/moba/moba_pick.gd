extends Control
## Champion-Wahl vor der Runde: Oben stehen die fünf Champions als Figuren des Spielers auf Podesten (seine Farbe, seine
## Kosmetik, Ausrüstung und Umhang des Teams), darunter je eine Karte mit Rolle, Werten und den vier Fähigkeiten als Bild.
## Fährt man über eine Fähigkeit, steht unten, was sie tut. Was ein Mitspieler schon hat, ist gesperrt; die Reihe unten
## zeigt, wer im Team was gewählt hat. Die Zeit läuft oben mit; wer bis zum Ende nicht wählt, bekommt zufällig einen
## Champion. Nur Anzeige: Die Wahl prüft der Server.
## Controller: Steuerkreuz wählt die Karte, A nimmt den Champion, LB/RB zeigen der Reihe nach, was seine Fähigkeiten tun.

const Champions := preload("res://minigames/liga_der_mongos/moba/champions.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const MobaActions := preload("res://minigames/liga_der_mongos/moba/moba_actions.gd")
const MobaGear := preload("res://minigames/liga_der_mongos/moba/moba_gear.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const Symbols := preload("res://minigames/liga_der_mongos/moba/moba_symbols.gd")
const Draw := HudKit.Draw

const CARD := Vector2(226.0, 452.0)
const GAP := 12.0
const STAGE_HEIGHT := 206.0
## So viele Meter der Bühne sieht man in der Höhe.
const STAGE_METERS := 2.75
## Höchstwerte der Balken (Leben, Schaden je Sekunde, Reichweite, Tempo).
const STATS := [["Leben", 940.0], ["Angriff", 74.0], ["Reichweite", 9.0], ["Tempo", 0.7]] # loc
const TOP := 74.0

var arena: Node3D

var _root: Control
var _head: Header
var _info: Info
var _team: TeamRow
var _buttons: Dictionary = {}
var _cards: Dictionary = {}
var _figures: Dictionary = {} # Champion-ID -> Character
var _picked := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := Backdrop.new()
	add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var list := Champions.all()
	var wide := list.size() * (CARD.x + GAP) - GAP
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_preset(Control.PRESET_CENTER)
	_root.offset_left = -wide * 0.5
	_root.offset_right = wide * 0.5
	_root.offset_top = -352.0
	_root.offset_bottom = 352.0
	_head = Header.new()
	_head.size = Vector2(540.0, 64.0) # nicht breiter: oben links steht die Rundenanzeige
	_head.position = Vector2((wide - _head.size.x) * 0.5, 6.0)
	_root.add_child(_head)
	for i in list.size():
		var card := Card.new()
		card.def = list[i]
		card.panel = self
		card.size = CARD
		card.position = Vector2(i * (CARD.x + GAP), TOP)
		_root.add_child(card)
		var button := Button.new()
		button.position = Vector2(12.0, CARD.y - 50.0)
		button.size = Vector2(CARD.x - 24.0, 40.0)
		button.clip_text = true
		button.add_theme_font_size_override("font_size", 17)
		MenuPad.reach(button)
		button.focus_entered.connect(card._set_hover.bind(true))
		button.focus_exited.connect(card._set_hover.bind(false))
		button.pressed.connect(func() -> void: arena.local_pick(list[i].id))
		card.add_child(button)
		_buttons[list[i].id] = button
		_cards[list[i].id] = card
	_build_stage(list, wide)
	_info = Info.new()
	_info.position = Vector2(0.0, TOP + CARD.y + 8.0)
	_info.size = Vector2(wide, 34.0)
	_root.add_child(_info)
	_team = TeamRow.new()
	_team.arena = arena
	_team.position = Vector2(0.0, _info.position.y + 42.0)
	_team.size = Vector2(wide, 92.0)
	_root.add_child(_team)
	refresh()
	PadPlay.offer(self, true)
	MenuPad.switcher(self, _inspect)


## Die Knöpfe nennen Mitspieler, ihr Text ist also schon übersetzt.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _team != null:
		refresh()
		propagate_call(&"refill_keys")


func _process(delta: float) -> void:
	_head.set_time(arena.pick_left, arena.PICK_TIME)
	for id: String in _figures:
		var figure: Character = _figures[id]
		var chosen := id == _picked
		# Zur Kamera gedreht, wiegt sich leicht; der gewählte dreht sich einmal herum
		var goal := PI + 0.3 + 0.35 * sin(Time.get_ticks_msec() / 1000.0 * 0.9 + figure.position.x)
		figure.rotation.y = lerp_angle(figure.rotation.y, goal, 1.0 - exp(-6.0 * delta))
		figure.anim = "cheer" if chosen and figure.get_meta(&"joy", 0.0) > 0.0 else "idle"
		figure.set_meta(&"joy", maxf(0.0, figure.get_meta(&"joy", 0.0) - delta))


## Alle Figuren in einer Bühne, die quer über den Karten liegt: eine Kamera, ein Bild.
func _build_stage(list: Array, wide: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var view := NativeViewport.new()
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.position = Vector2(0.0, TOP + 4.0)
	view.size = Vector2(wide, STAGE_HEIGHT)
	_root.add_child(view)
	view.viewport.own_world_3d = true
	view.viewport.transparent_bg = true
	var stage := Node3D.new()
	view.viewport.add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.66, 0.62, 0.76)
	var world := WorldEnvironment.new()
	world.environment = env
	world.set_meta("keep_style", true)
	stage.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.75, 0.55, 0)
	sun.light_energy = 1.2
	stage.add_child(sun)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = STAGE_METERS
	camera.position = Vector3(0, 1.12 + 1.4, 8.0)
	camera.rotation.x = -atan2(1.4, 8.0)
	stage.add_child(camera)
	camera.current = true
	var meters := STAGE_METERS / STAGE_HEIGHT # je Pixel
	var me := NetworkManager.local_id()
	var team: int = arena.team_of(me)
	var podium := LowPoly.new(4)
	for i in list.size():
		var x := ((i + 0.5) * CARD.x + i * GAP - wide * 0.5) * meters
		podium.cone(1.0, 0.9, 0.16, Vector3(x, -0.16, 0), list[i].color.darkened(0.45), 12)
		podium.cone(1.06, 1.06, 0.06, Vector3(x, -0.2, 0), list[i].color, 12)
		var figure: Character = CharacterScene.instantiate()
		stage.add_child(figure)
		figure.setup_for_player(me)
		figure.set_name_visible(false)
		figure.position.x = x
		figure.rotation.y = PI + 0.3
		MobaGear.attach(figure, list[i].id, arena.team_colors[maxi(team, 0)])
		_figures[list[i].id] = figure
	podium.commit(stage)


## LB/RB: nächste Fähigkeit des markierten Champions erklären.
func _inspect(step: int) -> void:
	for id: String in _buttons:
		if _buttons[id].has_focus():
			var card: Card = _cards[id]
			card.show_ability(posmod(card._icon + step, 4) if card._icon >= 0 else (0 if step > 0 else 3))


## Fähigkeit, die gerade unter der Maus liegt ("" = keine).
func explain(text: String, color := Color.WHITE) -> void:
	_info.show_text(text, color)


## Knöpfe und Teamzeile neu beschriften (nach jeder Meldung des Servers).
func refresh() -> void:
	var me := NetworkManager.local_id()
	var mine: String = arena.picks.get(me, "")
	if mine != _picked and _figures.has(mine):
		_figures[mine].set_meta(&"joy", 1.6)
		_figures[mine].rotation.y += TAU * 0.49
		Sfx.play("lampe_stufe", -10.0)
	_picked = mine
	for champion_id: String in _buttons:
		var button: Button = _buttons[champion_id]
		var mate: int = arena.picked_by_mate(me, champion_id)
		if champion_id == mine:
			button.text = "Deine Wahl"
			button.disabled = true
		elif not arena.can_pick(me, champion_id):
			button.text = tr("%s hat ihn") % _short_name(mate)
			button.disabled = true
		else:
			button.text = "Wählen" if mate == 0 else tr("Wählen (auch %s)") % _short_name(mate)
			button.disabled = false
		var card: Card = _cards[champion_id]
		card.set_state(champion_id == mine, button.disabled and champion_id != mine)
		if _figures.has(champion_id):
			_figures[champion_id].visible = not card.locked
	_team.queue_redraw()


func _short_name(id: int) -> String:
	return arena.host.get_player_name(id) if id != 0 else tr("jemand")


## Hintergrund: links Sonne, rechts Mond, zur Mitte dunkel.
class Backdrop extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _draw() -> void:
		var s := size
		var dark := Color(0.07, 0.04, 0.13, 0.94)
		var gold := Color(0.36, 0.2, 0.08, 0.93)
		var blue := Color(0.05, 0.18, 0.3, 0.93)
		var middle := s.x * 0.5
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(middle, 0), Vector2(middle, s.y), Vector2(0, s.y)]), PackedColorArray([gold, dark, dark, gold.darkened(0.5)]))
		draw_polygon(PackedVector2Array([Vector2(middle, 0), Vector2(s.x, 0), s, Vector2(middle, s.y)]), PackedColorArray([dark, blue, blue.darkened(0.5), dark]))
		Symbols.draw(self, "sonne", Vector2(s.x * 0.03, s.y * 0.12), s.y * 0.3, Color(1.0, 0.76, 0.2, 0.09), false)
		Symbols.draw(self, "mond", Vector2(s.x * 0.98, s.y * 0.14), s.y * 0.28, Color(0.4, 0.85, 1.0, 0.1), false)


class Header extends Control:
	var _left := 0.0
	var _total := 1.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_time(left: float, total: float) -> void:
		_left = left
		_total = total
		queue_redraw()

	func _draw() -> void:
		var middle := size.x * 0.5
		var urgent := _left <= 5.0
		Draw.title(self, Vector2(0, 36), tr("Wähle deinen Champion"), 34, PartyTheme.GOLD, size.x, HORIZONTAL_ALIGNMENT_CENTER)
		var place := Rect2(middle - 220.0, 48.0, 440.0, 8.0)
		draw_style_box(Draw.flat(PartyTheme.INK, 5), place.grow(2.0))
		draw_style_box(Draw.flat(HudKit.RED if urgent else PartyTheme.GOLD, 4), Rect2(place.position, Vector2(maxf(4.0, place.size.x * clampf(_left / _total, 0.0, 1.0)), 8.0)))
		Draw.title(self, Vector2(place.end.x + 14.0, 60.0), str(ceili(_left)), 24, HudKit.RED if urgent else Color.WHITE)


class Card extends Control:
	const ICON := 42.0
	var def = null
	var panel: Control
	var chosen := false
	var locked := false
	var _hover := false
	var _icon := -1
	var _time := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _ready() -> void:
		mouse_entered.connect(func() -> void: _set_hover(true))
		mouse_exited.connect(func() -> void: _set_hover(false))

	func set_state(p_chosen: bool, p_locked: bool) -> void:
		chosen = p_chosen
		locked = p_locked
		queue_redraw()

	func _set_hover(on: bool) -> void:
		_hover = on
		if not on:
			_icon = -1
			panel.explain("")
		queue_redraw()

	func _process(delta: float) -> void:
		_time += delta
		if chosen:
			queue_redraw() # Rand pulsiert

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			var over := -1
			for slot in 4:
				if _icon_place(slot).grow(3.0).has_point(event.position):
					over = slot
			if over != _icon:
				show_ability(over)
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not chosen and not locked:
			panel.arena.local_pick(def.id) # ein Klick irgendwo auf die Karte reicht

	func show_ability(slot: int) -> void:
		_icon = slot
		if slot < 0:
			panel.explain("")
		else:
			var ability = def.abilities[slot]
			panel.explain("%s  %s – %s" % [MobaActions.ability_label(slot), tr(ability.name), Keybinds.fill(tr(PadPlay.text(ability.description)))], ability.color) # loc
		queue_redraw()

	## Gerät gewechselt (pad_play.gd)
	func refill_keys() -> void:
		show_ability(_icon)

	func _icon_place(slot: int) -> Rect2:
		var step := (size.x - 24.0) / 4.0
		return Rect2(12.0 + step * slot + (step - ICON) * 0.5, size.y - 110.0, ICON, ICON)

	func _draw() -> void:
		var tone: Color = def.color
		var dim := 0.42 if locked else 1.0
		var edge := PartyTheme.GOLD if chosen else (tone.lightened(0.2) if _hover else Color(tone, 0.6))
		draw_style_box(Draw.panel(Color(edge, edge.a * dim), Color(0.1, 0.06, 0.17, 0.96), 3 if chosen or _hover else 2, 14), Rect2(Vector2.ZERO, size))
		if chosen:
			draw_style_box(Draw.flat(Color(PartyTheme.GOLD, 0.0), 16, Color(PartyTheme.GOLD, 0.35 + 0.25 * sin(_time * 4.0)), 4), Rect2(Vector2.ZERO, size).grow(4.0))
		# Bühne in der Farbe des Champions, dahinter groß sein Wappen
		var stage := Rect2(6, 6, size.x - 12.0, STAGE_HEIGHT - 4.0)
		var up := tone.darkened(0.62)
		var down := tone.darkened(0.3)
		draw_polygon(PackedVector2Array([stage.position, Vector2(stage.end.x, stage.position.y), stage.end, Vector2(stage.position.x, stage.end.y)]),
				PackedColorArray([Color(up, dim), Color(up, dim), Color(down, dim), Color(down, dim)]))
		Symbols.draw(self, def.id, stage.get_center() - Vector2(0, 8), 84.0, Color(tone.lightened(0.3), 0.16), false)
		if locked:
			Symbols.draw(self, def.id, stage.get_center(), 44.0, Color(1, 1, 1, 0.35), false)
		var y := STAGE_HEIGHT + 24.0
		Draw.title(self, Vector2(8, y), tr(def.display_name), 26, Color(tone.lightened(0.35), dim), size.x - 16.0, HORIZONTAL_ALIGNMENT_CENTER)
		var kind := tr("Nahkampf") if def.attack_range < 4.0 else tr("Fernkampf")
		Draw.text(self, Vector2(8, y + 19.0), "%s · %s" % [tr(def.role), kind], 15, Color(1, 1, 1, 0.9 * dim), size.x - 16.0, HORIZONTAL_ALIGNMENT_CENTER)
		# Stärken als Balken
		var values := [def.max_health, def.attack_damage / def.attack_interval, def.attack_range, def.speed()]
		for i in 4:
			var row := y + 40.0 + i * 18.0
			Draw.text(self, Vector2(14, row), tr(STATS[i][0]), 13, Color(PartyTheme.SOFT, dim), 78.0)
			for k in 8:
				var on: bool = k < clampi(roundi(float(values[i]) / float(STATS[i][1]) * 8.0), 1, 8)
				draw_rect(Rect2(96.0 + k * 14.6, row - 9.0, 12.0, 9.0), Color(tone.lightened(0.15), dim) if on else Color(1, 1, 1, 0.1 * dim))
		for slot in 4:
			var ability = def.abilities[slot]
			var place := _icon_place(slot)
			var hot := slot == _icon
			draw_style_box(Draw.flat(Color(ability.color.darkened(0.66), dim), 8, Color(Color.WHITE if hot else ability.color, dim), 2), place.grow(2.0 if hot else 0.0))
			Symbols.draw(self, Symbols.ability_key(def.id, slot, ability), place.get_center(), 13.0, Color(ability.color.lightened(0.35), dim))
			var label := MobaActions.ability_label(slot)
			var key := Rect2(place.position + Vector2(-5, -7), Vector2(8.0 + 10.0 * label.length(), 16))
			draw_style_box(Draw.flat(Color(0.95, 0.94, 0.98, dim), 4), key)
			draw_string(PartyTheme.TitleFont, Vector2(key.position.x, key.end.y - 3.0), label, HORIZONTAL_ALIGNMENT_CENTER, key.size.x, 12, PartyTheme.INK)


## Zeile mit der Erklärung der Fähigkeit unter der Maus, sonst der Hinweis zur Wahl.
class Info extends Control:
	var _text := ""
	var _color := Color.WHITE

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func refill_keys() -> void:
		queue_redraw()

	func show_text(text: String, color: Color) -> void:
		_text = text
		_color = color
		queue_redraw()

	func _draw() -> void:
		var idle := _text == ""
		var shown := Keybinds.fill(tr(PadPlay.text("Wer nicht wählt, bekommt einen zufälligen Champion."))) if idle else _text # loc
		if not idle:
			draw_style_box(Draw.panel(_color), Rect2(Vector2.ZERO, size))
		Draw.text(self, Vector2(14, 23), shown, 17 if not idle else 16, Color.WHITE if not idle else PartyTheme.SOFT, size.x - 28.0, HORIZONTAL_ALIGNMENT_CENTER)


## Das eigene Team: je Platz Wappen des gewählten Champions (oder „?“) und Name.
class TeamRow extends Control:
	const FaceThumbs := preload("res://ui/face_thumbs.gd")
	var arena: Node3D
	var _faces: FaceThumbs
	var _pictures: Dictionary = {}

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _ready() -> void:
		_faces = FaceThumbs.new()
		add_child(_faces)

	func _process(_delta: float) -> void:
		queue_redraw() # Gesichter kommen nach und nach

	func _mates() -> Array:
		var team: int = arena.team_of(NetworkManager.local_id())
		var ids: Array = arena.champions().filter(func(u) -> bool: return u.team == team and not u.left).map(func(u) -> int: return u.id)
		ids.sort()
		return ids

	func _face(id: int) -> Texture2D:
		if not _pictures.has(id):
			var picture := TextureRect.new()
			picture.hide()
			add_child(picture)
			_pictures[id] = picture
			_faces.fill(picture, id)
		return _pictures[id].texture

	func _draw() -> void:
		var ids := _mates()
		var me := NetworkManager.local_id()
		var team: int = maxi(0, arena.team_of(me))
		var color: Color = arena.team_colors[team]
		var wide := minf(190.0, (size.x + 8.0) / maxi(1, ids.size()) - 8.0)
		var x := (size.x - ids.size() * (wide + 8.0) + 8.0) * 0.5
		for id: int in ids:
			var def = Champions.get_def(arena.picks.get(id, ""))
			var place := Rect2(x, 4.0, wide, 62.0)
			draw_style_box(Draw.panel(Color.WHITE if id == me else Color(color, 0.75), Color(color.darkened(0.8), 0.94), 2, 10), place)
			var face := _face(id)
			var head := Rect2(place.position + Vector2(8, 8), Vector2(46, 46))
			draw_style_box(Draw.flat(NetworkManager.get_player_color(id).darkened(0.35), 8), head)
			if face:
				draw_texture_rect(face, head.grow(-2.0), false)
			var badge := Vector2(head.end.x, head.end.y - 5.0)
			draw_circle(badge, 14.0, PartyTheme.INK)
			draw_circle(badge, 12.0, def.color.darkened(0.3) if def else Color(0.3, 0.27, 0.36))
			if def:
				Symbols.draw(self, def.id, badge, 7.5, Color.WHITE, false)
			else:
				Draw.title(self, badge + Vector2(-10, 6), "?", 17, Color.WHITE, 20, HORIZONTAL_ALIGNMENT_CENTER)
			var left := head.end.x + 18.0
			Draw.text(self, Vector2(left, place.position.y + 27.0), arena.host.get_player_name(id), 15, Color.WHITE, place.end.x - left - 6.0)
			Draw.text(self, Vector2(left, place.position.y + 47.0), tr(def.display_name) if def else tr("wählt noch …"), 14,
					def.color.lightened(0.35) if def else PartyTheme.SOFT, place.end.x - left - 6.0)
			x += wide + 8.0
