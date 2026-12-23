extends CanvasLayer
## Anzeige von Mongo Fighters: Lebensbalken beider Kämpfer der gezeigten Arena, Zeit, Runde,
## große Ansagen, Turnierübersicht, Tastenhinweis und die Heldenauswahl.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const FighterHero := preload("res://minigames/mongo_fighters/fighter_hero.gd")

signal hero_clicked(index: int)

const BAR_WIDTH := 460.0
const BAR_HEIGHT := 28.0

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
var _special: Label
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
	_anchor(_bracket, 1.0, 0.0, -30, 142, 0, 0)
	_bracket.add_theme_stylebox_override("normal", PartyTheme.box(Color(PartyTheme.NIGHT, 0.75), Color(PartyTheme.VIOLET, 0.5), 2, 10, 10.0, 5.0))
	_hint = _label(16, HORIZONTAL_ALIGNMENT_CENTER)
	_anchor(_hint, 0.5, 1.0, -620, -58, 1240, 50)
	_hint.modulate = Color(1, 1, 1, 0.8)
	_special = _label(20, HORIZONTAL_ALIGNMENT_LEFT)
	_special.add_theme_stylebox_override("normal", PartyTheme.box(Color(PartyTheme.NIGHT, 0.85), PartyTheme.VIOLET, 2, 10, 12.0, 3.0))
	_anchor(_special, 0.0, 1.0, 30, -76, 40, 36)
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
	_anchor(name_label, ax, 0.0, x, 40, BAR_WIDTH, 32)
	PartyTheme.make_title(name_label, 24)
	_names.append(name_label)
	var bar := Control.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	_anchor(bar, ax, 0.0, x, 76, BAR_WIDTH, BAR_HEIGHT)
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
	_anchor(value, ax, 0.0, x, 77, BAR_WIDTH, 24)
	_hp_values.append(value)
	var hero_label := _label(16, align)
	_anchor(hero_label, ax, 0.0, x, 106, BAR_WIDTH, 24)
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
	if _message_left > 0.0:
		_message_left -= delta
		if _message_left <= 0.0:
			_message.text = ""
			_sub.text = ""


## Balken sofort ohne Nachlauf setzen (neue Runde).
func reset_bars() -> void:
	_trail = [1.0, 1.0]
	_shown = [1.0, 1.0]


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


## Große Ansage; seconds <= 0 = bleibt stehen.
func message(text: String, sub := "", seconds := 2.0) -> void:
	_message.text = text
	_sub.text = sub
	_message_left = seconds


func set_bracket(text: String) -> void:
	_bracket.visible = text != ""
	if _bracket.text != text:
		_bracket.text = text
		var need := _bracket.get_minimum_size()
		_anchor(_bracket, 1.0, 0.0, -30.0 - need.x, 142, need.x, need.y)


func set_hint(text: String, big: bool = false) -> void:
	_hint.text = text
	_hint.add_theme_font_size_override("font_size", 30 if big else 16)
	_hint.modulate = Color(1, 1, 1, 1.0 if big else 0.8)


func set_special(text: String) -> void:
	_special.visible = text != ""
	_special.text = text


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
		_card_label(box, "Leben  " + _stars(hero.max_hp, 80.0, 130.0), 14, Color(0.6, 1.0, 0.6))
		_card_label(box, "Tempo  " + _stars(hero.walk_speed, 3.5, 6.0), 14, Color(0.6, 0.85, 1.0))
		_card_label(box, "Sprung " + _stars(hero.jump_speed + hero.air_jumps * 3.0, 8.0, 13.0), 14, Color(1.0, 0.85, 0.5))
		_card_label(box, "Spezial: " + hero.special.title, 15, hero.accent.lightened(0.4))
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
