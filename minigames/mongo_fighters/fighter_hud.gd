extends CanvasLayer
## Anzeige von Mongo Fighters: Lebensbalken beider Kämpfer der gezeigten Arena, Zeit, Runde,
## große Ansagen, Turnierübersicht, Tastenhinweis, Spezialangriff als Ring, Trefferzähler, Tippzettel der Bank
## und die Heldenauswahl.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const FighterHero := preload("res://minigames/mongo_fighters/fighter_hero.gd")
const FighterMove := preload("res://minigames/mongo_fighters/fighter_move.gd")
const TeamStrip := preload("res://minigames/mongo_fighters/team_strip.gd")
const TipPanel := preload("res://minigames/mongo_fighters/tip_panel.gd")

signal hero_clicked(index: int)

const BAR_WIDTH := 460.0
const BAR_HEIGHT := 28.0
const RING_SCALE := 1.4
const COMBO_TIME := 1.3

var _names: Array[Label] = []
var _heroes: Array[Label] = []
var _fills: Array[ColorRect] = []
var _trails: Array[ColorRect] = []
var _hp_values: Array[Label] = []
var _bars: Array[Control] = []
var _shown: Array[float] = [1.0, 1.0] # Anteil im Balken
var _trail: Array[float] = [1.0, 1.0] # verzögerter Schadensbalken
var _clock_plate: Panel
var _timer: Label
var _round: Label
var _message: Label
var _sub: Label
var _bracket: Label
var _hint: Label
var _ring: HudKit.Ring
var _ring_name: Label
var _ring_left := 0.0
var _combos: Array[Label] = [] # je Seite „3 Treffer!“
var _combo_left: Array[float] = [0.0, 0.0]
var tips: TipPanel
var _strips: Array = [] # Schilder der Teams, nur im Staffelkampf
var _message_left := 0.0
# Heldenauswahl
var _select: Control
var _select_title: Label
var _select_info: Label
var _cards: Array[PanelContainer] = []
var _card_states: Array[Label] = []


func _ready() -> void:
	layer = 5
	for side in 2:
		_build_bar(side)
	# Schild hinter Zeit und Runde
	_clock_plate = Panel.new()
	_clock_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock_plate.add_theme_stylebox_override("panel", HudKit.Draw.panel(PartyTheme.GOLD.darkened(0.2)))
	add_child(_clock_plate)
	_anchor(_clock_plate, 0.5, 0.0, -112, 34, 224, 94)
	_timer = _label(44, HORIZONTAL_ALIGNMENT_CENTER)
	PartyTheme.make_title(_timer, 44, Color.WHITE)
	_anchor(_timer, 0.5, 0.0, -80, 40, 160, 56)
	_round = _label(16, HORIZONTAL_ALIGNMENT_CENTER)
	_anchor(_round, 0.5, 0.0, -150, 96, 300, 26)
	_message = _label(72, HORIZONTAL_ALIGNMENT_CENTER)
	PartyTheme.make_title(_message, 76)
	_anchor(_message, 0.5, 0.5, -600, -150, 1200, 96)
	_sub = _label(28, HORIZONTAL_ALIGNMENT_CENTER)
	_anchor(_sub, 0.5, 0.5, -600, -50, 1200, 40)
	_bracket = _label(15, HORIZONTAL_ALIGNMENT_RIGHT)
	_anchor(_bracket, 1.0, 0.0, -30, 152, 0, 0)
	_bracket.add_theme_stylebox_override("normal", PartyTheme.box(Color(PartyTheme.NIGHT, 0.75), Color(PartyTheme.VIOLET, 0.5), 2, 10, 10.0, 5.0))
	_hint = _label(16, HORIZONTAL_ALIGNMENT_CENTER)
	_anchor(_hint, 0.5, 1.0, -620, -58, 1240, 50)
	_hint.modulate = Color(1, 1, 1, 0.8)
	_ring = HudKit.Ring.new(&"bolt", &"interact")
	add_child(_ring)
	_anchor(_ring, 0.0, 1.0, 40, -156, _ring.size.x, _ring.size.y)
	_ring.pivot_offset = _ring.size / 2.0
	_ring.scale = Vector2.ONE * RING_SCALE
	_ring.visible = false
	_ring_name = _label(20, HORIZONTAL_ALIGNMENT_LEFT)
	_ring_name.add_theme_font_override("font", PartyTheme.TitleFont)
	_anchor(_ring_name, 0.0, 1.0, 146, -146, 240, 52)
	_ring_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for side in 2:
		var combo := _label(32, HORIZONTAL_ALIGNMENT_RIGHT if side == 0 else HORIZONTAL_ALIGNMENT_LEFT)
		combo.add_theme_font_override("font", PartyTheme.TitleFont)
		combo.add_theme_color_override("font_color", PartyTheme.GOLD)
		_anchor(combo, 0.0 if side == 0 else 1.0, 0.0, 270.0 if side == 0 else -490.0, 142, 220, 46)
		combo.modulate.a = 0.0
		_combos.append(combo)
	tips = TipPanel.new()
	add_child(tips)
	_build_select()


func _label(size: int, align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", maxi(4, size / 5))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


## Fester Platz relativ zu einem Anker (0..1) des Bildschirms.
func _anchor(node: Control, ax: float, ay: float, x: float, y: float, w: float, h: float) -> void:
	node.anchor_left = ax
	node.anchor_right = ax
	node.anchor_top = ay
	node.anchor_bottom = ay
	node.offset_left = x
	node.offset_top = y
	node.offset_right = x + w
	node.offset_bottom = y + h


func _build_bar(side: int) -> void:
	var x := 30.0 if side == 0 else -30.0 - BAR_WIDTH
	var ax := 0.0 if side == 0 else 1.0
	var align := HORIZONTAL_ALIGNMENT_LEFT if side == 0 else HORIZONTAL_ALIGNMENT_RIGHT
	var name_label := _label(24, align)
	Loc.raw(name_label)
	_anchor(name_label, ax, 0.0, x, 50, BAR_WIDTH, 32)
	PartyTheme.make_title(name_label, 24)
	_names.append(name_label)
	var bar := Control.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	_anchor(bar, ax, 0.0, x, 86, BAR_WIDTH, BAR_HEIGHT)
	var back := Panel.new()
	back.add_theme_stylebox_override("panel", HudKit.Draw.panel())
	back.position = Vector2(-5, -5)
	back.size = Vector2(BAR_WIDTH + 10.0, BAR_HEIGHT + 10.0)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(back)
	var trail := ColorRect.new()
	trail.color = Color(1.0, 0.95, 0.8)
	trail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(trail)
	var fill := ColorRect.new()
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(fill)
	var shine := ColorRect.new() # heller Streifen oben auf dem Balken
	shine.color = Color(1, 1, 1, 0.25)
	shine.size = Vector2(BAR_WIDTH, 7)
	shine.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	shine.offset_bottom = 7
	shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.add_child(shine)
	_bars.append(bar)
	_trails.append(trail)
	_fills.append(fill)
	var value := _label(16, HORIZONTAL_ALIGNMENT_CENTER)
	_anchor(value, ax, 0.0, x, 87, BAR_WIDTH, 24)
	_hp_values.append(value)
	var hero_label := _label(16, align)
	_anchor(hero_label, ax, 0.0, x, 116, BAR_WIDTH, 24)
	_heroes.append(hero_label)


## Kämpfer links (side 0) oder rechts (1); name "" blendet die Seite aus.
func set_fighter(side: int, fighter_name: String, color: Color, hero_text: String, hp: float, max_hp: float) -> void:
	var visible_now := fighter_name != ""
	_names[side].visible = visible_now
	_bars[side].visible = visible_now
	_hp_values[side].visible = visible_now
	_heroes[side].visible = visible_now
	if not visible_now:
		return
	_names[side].text = fighter_name
	_names[side].add_theme_color_override("font_color", color.lightened(0.35))
	_heroes[side].text = hero_text
	_hp_values[side].text = "%d / %d" % [ceili(hp), roundi(max_hp)]
	var share := clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
	_shown[side] = share
	var fill := _fills[side]
	fill.color = Color(0.25, 0.85, 0.3) if share > 0.5 else (Color(0.95, 0.75, 0.15) if share > 0.25 else Color(0.95, 0.25, 0.2))


func _process(delta: float) -> void:
	for side in 2:
		_trail[side] = maxf(_shown[side], move_toward(_trail[side], _shown[side], delta * 0.5))
		if _trail[side] < _shown[side]:
			_trail[side] = _shown[side]
		var w := BAR_WIDTH * _shown[side]
		var tw := BAR_WIDTH * _trail[side]
		# Links leert sich der Balken nach links, rechts nach rechts (zur Mitte hin voll)
		_fills[side].size = Vector2(w, BAR_HEIGHT)
		_fills[side].position.x = 0.0 if side == 0 else BAR_WIDTH - w
		_trails[side].size = Vector2(tw, BAR_HEIGHT)
		_trails[side].position.x = 0.0 if side == 0 else BAR_WIDTH - tw
	for side in 2:
		_combo_left[side] -= delta
		_combos[side].modulate.a = clampf(_combo_left[side] / 0.35, 0.0, 1.0)
	_place_tips()
	if _message_left > 0.0:
		_message_left -= delta
		if _message_left <= 0.0:
			_message.text = ""
			_sub.text = ""


## Balken sofort ohne Nachlauf setzen (neue Runde).
func reset_bars() -> void:
	_combo_left = [0.0, 0.0]
	_trail = [1.0, 1.0]
	_shown = [1.0, 1.0]


func reset_bar(side: int) -> void:
	_combo_left = [0.0, 0.0]
	_trail[side] = 1.0
	_shown[side] = 1.0


## Staffelkampf: Schild des Teams unter dem Lebensbalken; Trefferzähler und Übersicht rücken darunter.
func set_team(side: int, team: String, color: Color, points: int, shift: float, next: Array, own: bool) -> void:
	if _strips.is_empty():
		for i in 2:
			var strip := TeamStrip.new(i)
			add_child(strip)
			move_child(strip, 0)
			_anchor(strip, float(i), 0.0, 25.0 if i == 0 else -25.0 - TeamStrip.SIZE.x, 146, TeamStrip.SIZE.x, TeamStrip.SIZE.y)
			_strips.append(strip)
			_combos[i].offset_top = 240.0
			_combos[i].offset_bottom = 286.0
			if i == 0:
				_combos[i].offset_left = 30.0
				_combos[i].offset_right = 330.0
				_combos[i].horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_strips[side].set_state(team, color, points, shift, next, own)


## Was im Bild steht und einen Namen auf der Tribüne verdecken würde, auch der Tippzettel.
func top_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for node: Control in [_clock_plate, _bracket, tips] + _strips:
		if node.is_visible_in_tree():
			rects.append(node.get_global_rect())
	if _strips.is_empty() and not _clock_plate.visible and _round.text != "": # nach dem Kampf steht im Turnier nur noch die Runde da
		var need := _round.get_minimum_size()
		rects.append(Rect2(_round.get_global_rect().get_center() - need / 2.0, need))
	for bar in _bars: # samt dem Namen darüber
		if bar.is_visible_in_tree():
			rects.append(bar.get_global_rect().grow_individual(0, 36, 0, 6))
	for side in 2: # Held und Rolle unter dem Balken: nur so breit wie der Text
		if _heroes[side].is_visible_in_tree():
			var line := _heroes[side].get_global_rect()
			var width := _heroes[side].get_minimum_size().x
			rects.append(Rect2(line.position.x if side == 0 else line.end.x - width, line.position.y, width, line.size.y))
	return rects


func set_timer(text: String) -> void:
	_clock_plate.visible = text != ""
	_timer.text = text


## Beim Zuschauen steht oben „Du schaust zu“ (core/spectate_banner.gd): Zeit und Runde rücken darunter.
func set_spectating(value: bool) -> void:
	var y := 104.0 if value else 40.0
	_clock_plate.offset_top = y - 6.0
	_clock_plate.offset_bottom = y + 88.0
	_timer.offset_top = y
	_timer.offset_bottom = y + 56.0
	_round.offset_top = y + 56.0
	_round.offset_bottom = y + 82.0


func set_round(text: String) -> void:
	_round.text = text


## Große Ansage; seconds <= 0 = bleibt stehen. low = weiter unten, damit der Sieger dahinter zu sehen ist.
func message(text: String, sub := "", seconds := 2.0, low := false) -> void:
	var y := 105.0 if low else -150.0
	_message.offset_top = y
	_message.offset_bottom = y + 96.0
	_sub.offset_top = y + 92.0
	_sub.offset_bottom = y + 132.0
	_message.text = text
	_sub.text = sub
	_message_left = seconds


func set_bracket(text: String) -> void:
	_bracket.visible = text != ""
	if _bracket.text != text:
		_bracket.text = text
		var need := _bracket.get_minimum_size()
		_anchor(_bracket, 1.0, 0.0, -30.0 - need.x, 142 if _strips.is_empty() else 244, need.x, need.y)


func set_hint(text: String, big: bool = false) -> void:
	_hint.text = text
	_hint.add_theme_font_size_override("font_size", 30 if big else 16)
	_hint.modulate = Color(1, 1, 1, 1.0 if big else 0.8)


## Spezialangriff des eigenen Kämpfers: Symbol, Taste und Abklingzeit. true = gerade wieder bereit geworden.
func show_special(hero: FighterHero, left: float, total: float) -> bool:
	_ring.symbol = special_symbol(hero.special)
	_ring.color = hero.accent.lightened(0.15)
	_ring.set_cooldown(left, total)
	var ready_now := _ring.visible and _ring_left > 0.0 and left <= 0.0
	_ring_left = left
	_ring.visible = true
	_ring_name.text = hero.special.title
	_ring_name.add_theme_color_override("font_color", _ring.color.lightened(0.3) if left <= 0.0 else Color(0.7, 0.68, 0.76))
	if ready_now:
		_ring.scale = Vector2.ONE * RING_SCALE * 1.45
		_ring.create_tween().tween_property(_ring, "scale", Vector2.ONE * RING_SCALE, 0.45) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		PartyTheme.burst(self, _ring.position + _ring.size / 2.0, Vector2(26, 26), _ring.color, 26)
	return ready_now


func hide_special() -> void:
	_ring.visible = false
	_ring_name.text = ""
	_ring_left = 0.0


## Symbol nach Art des Angriffs, damit auch neue Helden eins haben.
static func special_symbol(move: FighterMove) -> Callable:
	match move.kind:
		FighterMove.Kind.LUNGE:
			return _draw_dash
		FighterMove.Kind.PROJECTILE:
			return _draw_fireball
		FighterMove.Kind.SHOCKWAVE:
			return _draw_quake
	return _draw_whirl


## Wirbel: zwei Klingenbögen um die Mitte.
static func _draw_whirl(node: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	for turn: float in [0.0, PI]:
		node.draw_arc(at, radius * 0.85, turn - 0.2, turn + 2.0, 16, color, radius * 0.28, true)
		var tip := at + Vector2.from_angle(turn + 2.0) * radius * 0.85
		var along := Vector2.from_angle(turn + 2.0 + PI / 2.0) * radius * 0.65
		var out := Vector2.from_angle(turn + 2.0) * radius * 0.42
		node.draw_colored_polygon(PackedVector2Array([tip + along, tip + out, tip - out]), color)
	node.draw_circle(at, radius * 0.24, color)


## Vorstoß: zwei Winkel nach rechts und Tempostriche.
static func _draw_dash(node: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	for x: float in [-0.05, 0.55]:
		node.draw_polyline(PackedVector2Array([at + Vector2(x - 0.4, -0.8) * radius, at + Vector2(x + 0.35, 0) * radius,
				at + Vector2(x - 0.4, 0.8) * radius]), color, radius * 0.3, true)
	for y: float in [-0.45, 0.0, 0.45]:
		node.draw_line(at + Vector2(-1.1, y) * radius, at + Vector2(-0.65 if y != 0.0 else -0.35, y) * radius, Color(color, color.a * 0.7), radius * 0.16, true)


## Geschoss: Kugel mit Schweif.
static func _draw_fireball(node: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	var ball := at + Vector2(0.35, 0.2) * radius
	for tail: Vector2 in [Vector2(-1.1, -0.85), Vector2(-1.15, -0.1), Vector2(-0.35, -1.05)]:
		var side := tail.normalized().orthogonal() * radius * 0.3
		node.draw_colored_polygon(PackedVector2Array([ball + side, at + tail * radius, ball - side]), Color(color, color.a * 0.65))
	node.draw_circle(ball, radius * 0.62, color)
	node.draw_circle(ball + Vector2(0.1, 0.1) * radius, radius * 0.3, color.lightened(0.6))


## Bodenwelle: Boden mit Wellen nach beiden Seiten.
static func _draw_quake(node: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	var ground := at + Vector2(0, 0.6) * radius
	node.draw_line(ground - Vector2(radius, 0), ground + Vector2(radius, 0), color, radius * 0.22, true)
	for size: float in [0.45, 0.95]:
		node.draw_arc(ground, radius * size, PI + 0.25, TAU - 0.25, 18, Color(color, color.a * (1.0 if size < 0.5 else 0.7)), radius * 0.22, true)


## „3 Treffer!“ auf der Seite des Angreifers, ab dem zweiten Treffer in Folge.
func show_combo(side: int, count: int) -> void:
	if count < 2:
		return
	_combos[side].text = tr("%d Treffer!") % count
	_combo_left[side] = COMBO_TIME
	PartyTheme.pop(_combos[side], 1.35 + 0.15 * count, 0.3)


## Offen unten in der Mitte, danach klein in der Ecke unten links.
func _place_tips() -> void:
	if not tips.visible:
		return
	var screen := get_viewport().get_visible_rect().size
	tips.position = Vector2((screen.x - tips.size.x) / 2.0, screen.y - tips.size.y - 62.0) if tips.is_open \
			else Vector2(24.0, screen.y - tips.size.y - 24.0)


# --- Heldenauswahl ----------------------------------------------------------------

func _build_select() -> void:
	_select = Control.new()
	_select.set_anchors_preset(Control.PRESET_FULL_RECT)
	_select.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_select.visible = false
	add_child(_select)
	_select_title = Label.new()
	_select_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PartyTheme.make_title(_select_title, 42)
	_select.add_child(_select_title)
	_anchor(_select_title, 0.5, 0.0, -600, 34, 1200, 56)
	_select_info = Label.new()
	_select_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_select_info.add_theme_font_size_override("font_size", 20)
	_select_info.add_theme_color_override("font_outline_color", Color.BLACK)
	_select_info.add_theme_constant_override("outline_size", 6)
	_select.add_child(_select_info)
	_anchor(_select_info, 0.5, 0.0, -600, 88, 1200, 30)


## Karten für die Helden bauen (einmal). Breite passt sich der Zahl der Helden an.
func build_cards(heroes: Array) -> void:
	for card in _cards:
		card.queue_free()
	_cards.clear()
	_card_states.clear()
	var count := maxi(1, heroes.size())
	var gap := 16.0
	var width := minf(270.0, (1220.0 - gap * (count - 1)) / count)
	var total := width * count + gap * (count - 1)
	for i in heroes.size():
		var hero: FighterHero = heroes[i]
		var card := PanelContainer.new()
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.gui_input.connect(func(event: InputEvent) -> void:
			# Nur Linksklick: Auch das Mausrad ist eine Maustaste, und die Wahl ist endgültig
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				hero_clicked.emit(i))
		_select.add_child(card)
		_anchor(card, 0.5, 1.0, -total / 2.0 + i * (width + gap), -352, width, 284)
		var box := VBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override("separation", 3)
		card.add_child(box)
		var title := _card_label(box, hero.title, 26, hero.accent.lightened(0.3))
		PartyTheme.make_title(title, 24, hero.accent.lightened(0.3))
		_card_label(box, hero.role, 15, Color(0.85, 0.85, 0.85))
		var desc := _card_label(box, hero.description, 13, Color.WHITE)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.clip_text = false
		desc.custom_minimum_size = Vector2(width - 24, 92)
		_card_label(box, tr("Leben  %s") % _stars(hero.max_hp, 80.0, 130.0), 14, Color(0.6, 1.0, 0.6))
		_card_label(box, tr("Tempo  %s") % _stars(hero.walk_speed, 3.5, 6.0), 14, Color(0.6, 0.85, 1.0))
		_card_label(box, tr("Sprung %s") % _stars(hero.jump_speed + hero.air_jumps * 3.0, 8.0, 13.0), 14, Color(1.0, 0.85, 0.5))
		_card_label(box, tr("Spezial: %s") % tr(hero.special.title), 15, hero.accent.lightened(0.4))
		var state := _card_label(box, "", 16, Color(0.5, 1.0, 0.5))
		_cards.append(card)
		_card_states.append(state)


func _card_label(parent: Control, text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.clip_text = true
	parent.add_child(label)
	return label


## Wert als 1–5 Punkte zwischen low und high.
static func _stars(value: float, low: float, high: float) -> String:
	var n := clampi(1 + roundi(4.0 * (value - low) / maxf(0.01, high - low)), 1, 5)
	return "●".repeat(n) + "○".repeat(5 - n)


## Auswahl zeigen: selected = markierter Held, locked = bestätigt, info = Zeile darunter.
func show_select(heroes: Array, selected: int, locked: bool, title: String, info: String) -> void:
	_select.visible = true
	_select_title.text = title
	_select_info.text = info
	for i in _cards.size():
		var hero: FighterHero = heroes[i]
		var style := StyleBoxFlat.new()
		style.bg_color = Color(PartyTheme.NIGHT, 0.92) if i != selected else Color(hero.accent.darkened(0.6), 0.92)
		style.border_color = hero.accent if i == selected else Color(PartyTheme.VIOLET, 0.55)
		style.set_border_width_all(5 if i == selected else 2)
		style.set_corner_radius_all(14)
		style.content_margin_left = 12
		style.content_margin_right = 12
		style.content_margin_top = 10
		style.content_margin_bottom = 8
		_cards[i].add_theme_stylebox_override("panel", style)
		_card_states[i].text = ("✔ GEWÄHLT" if locked else "◀ ▶ AUSGEWÄHLT") if i == selected else ""


func hide_select() -> void:
	_select.visible = false


func is_select_visible() -> bool:
	return _select.visible
