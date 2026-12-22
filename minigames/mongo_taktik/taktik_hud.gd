extends Control
## Bildschirm von Mongo-Taktik: Runde und Zeit oben, Gold und Brettplätze links, Siegpunkte rechts,
## unten der Laden (fünf Karten, jede mit dem großen Symbol der Einheit aus taktik_icons.gd), Neu
## würfeln, Verkaufen und Bereit. Zeigt nur an und meldet Klicks
## per Signal; was gilt, entscheidet der Server (mongo_taktik.gd).

const Rules := preload("res://minigames/mongo_taktik/taktik_rules.gd")

signal buy_pressed(index: int)
signal reroll_pressed
signal sell_pressed
signal ready_pressed

const SCORE_ROWS := 12
const CARD_SIZE := Vector2(176, 92)
const CARD_ICON := 64
## Oben links steht auf jedem Bildschirm schon „Runde 2 / 8 – Mongo-Taktik“ (ui/round_overlay.gd,
## bis y = 52): Alles Eigene links beginnt darunter.
const LEFT_TOP := 60.0

var _title: Label
var _gold: Label
var _count: Label
var _info: Label
var _banner: Label
var _banner_left := 0.0
var _shop_panel: PanelContainer
var _cards: Array[Button] = []
var _reroll: Button
var _sell: Button
var _ready_button: Button
var _score_names: Array[Label] = []
var _score_values: Array[Label] = []
## Symbole je Typ (ImageTexture), vom Spiel gesetzt
var icons: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_title = _label(26, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_title)
	_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_title.offset_left = -360
	_title.offset_right = 360
	_title.offset_top = 8
	_title.offset_bottom = 44

	var left := _panel(self, Vector2(16, LEFT_TOP), Vector2(250, 76))
	var left_box := VBoxContainer.new()
	left.add_child(left_box)
	_gold = _label(24)
	left_box.add_child(_gold)
	_count = _label(16)
	_count.clip_text = true
	left_box.add_child(_count)

	var right := _panel(self, Vector2.ZERO, Vector2(240, 214))
	right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right.offset_left = -250
	right.offset_right = -10
	right.offset_top = 10
	right.offset_bottom = 224
	var score_box := VBoxContainer.new()
	score_box.add_theme_constant_override("separation", -3) # zwölf Zeilen müssen hineinpassen
	right.add_child(score_box)
	for i in SCORE_ROWS:
		var row := HBoxContainer.new()
		score_box.add_child(row)
		var name_label := _label(13)
		name_label.clip_text = true
		name_label.custom_minimum_size.x = 150
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var value_label := _label(13, HORIZONTAL_ALIGNMENT_RIGHT)
		value_label.custom_minimum_size.x = 70
		row.add_child(value_label)
		_score_names.append(name_label)
		_score_values.append(value_label)

	_banner = _label(48, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_banner)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_banner.offset_left = -400
	_banner.offset_right = 400
	_banner.offset_top = -150
	_banner.offset_bottom = -90
	_banner.visible = false

	# Laden unten
	_shop_panel = PanelContainer.new()
	_style(_shop_panel)
	add_child(_shop_panel)
	_shop_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_shop_panel.offset_left = -560
	_shop_panel.offset_right = 560
	_shop_panel.offset_top = -118
	_shop_panel.offset_bottom = -8
	var shop_box := HBoxContainer.new()
	shop_box.add_theme_constant_override("separation", 8)
	_shop_panel.add_child(shop_box)
	for i in Rules.SHOP_SIZE:
		var card := Button.new()
		card.custom_minimum_size = CARD_SIZE
		card.add_theme_font_size_override("font_size", 15)
		card.add_theme_constant_override("icon_max_width", CARD_ICON)
		card.expand_icon = true
		card.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.focus_mode = Control.FOCUS_NONE
		card.pressed.connect(func() -> void: buy_pressed.emit(i))
		card.clip_text = true
		for state: String in ["normal", "hover", "pressed", "disabled"]:
			var style := StyleBoxFlat.new()
			style.set_corner_radius_all(8)
			style.set_border_width_all(3 if state == "hover" else 2)
			style.set_content_margin_all(6)
			card.add_theme_stylebox_override(state, style)
		for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
			card.add_theme_color_override(state, Color.WHITE)
		card.add_theme_color_override("icon_disabled_color", Color.WHITE) # abgeblendet wird per modulate
		card.add_theme_color_override("font_outline_color", Color.BLACK)
		card.add_theme_constant_override("outline_size", 4)
		shop_box.add_child(card)
		_cards.append(card)
	var buttons := VBoxContainer.new()
	buttons.custom_minimum_size.x = 160
	shop_box.add_child(buttons)
	_reroll = _button(buttons, "Neu würfeln (%d)" % Rules.REROLL_COST, reroll_pressed)
	_sell = _button(buttons, "Verkaufen", sell_pressed)
	_ready_button = _button(buttons, "Bereit", ready_pressed)

	_info = _label(15, HORIZONTAL_ALIGNMENT_CENTER)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_info)
	_info.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_info.offset_left = -560
	_info.offset_right = 560
	_info.offset_top = -170
	_info.offset_bottom = -122


func _process(delta: float) -> void:
	if _banner_left > 0.0:
		_banner_left -= delta
		_banner.visible = _banner_left > 0.0


func set_title(text: String) -> void:
	_title.text = text


func set_own(gold: int, on_board: int, limit: int, bench: int) -> void:
	_gold.text = "Gold: %d" % gold
	_count.text = "Brett: %d/%d Helden · Bank: %d" % [on_board, limit, bench]


## shop: Typen (leer = verkauft). active: Laden bedienbar (Einkaufsphase, Teilnehmer, nicht bereit).
func set_shop(shop: Array, gold: int, active: bool, can_sell: bool, sell_value: int, is_ready: bool) -> void:
	_shop_panel.visible = active or is_ready
	for i in _cards.size():
		var card := _cards[i]
		var type: String = shop[i] if i < shop.size() else ""
		if type == "":
			card.text = "–"
			card.icon = null
			card.disabled = true
			_tint(card, Color(0.2, 0.22, 0.28))
			card.modulate = Color(1, 1, 1, 0.5)
			continue
		var def := Rules.def_of(type)
		card.text = "%s\n%s\n%d Gold" % [def.display_name, def.role, Rules.COSTS[type]]
		card.icon = icons.get(type)
		card.disabled = not active or gold < Rules.COSTS[type]
		# Farbe der Einheit als Hintergrund (nicht modulate: das würde das Symbol mitfärben)
		_tint(card, def.color)
		card.modulate = Color(1, 1, 1, 0.55) if card.disabled else Color.WHITE
		card.tooltip_text = "%s\nMit voller Mana: %s" % [def.description, Rules.SIGNATURE_TEXT[type]]
	_reroll.disabled = not active or gold < Rules.REROLL_COST
	_sell.disabled = not active or not can_sell
	_sell.text = "Verkaufen (+%d)" % sell_value if can_sell else "Verkaufen"
	_ready_button.disabled = not active
	_ready_button.text = "Warte auf andere …" if is_ready else "Bereit"


func _tint(card: Button, color: Color) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var style: StyleBoxFlat = card.get_theme_stylebox(state)
		style.bg_color = color.darkened(0.45 if state != "hover" else 0.3)
		style.border_color = color.lightened(0.25) if state == "hover" else color.darkened(0.1)


func set_info(text: String) -> void:
	_info.text = text


## entries: [[Name, Siegpunkte, Farbe, ist man selbst], …], schon sortiert.
func set_scores(entries: Array) -> void:
	for i in SCORE_ROWS:
		var shown := i < entries.size()
		_score_names[i].visible = shown
		_score_values[i].visible = shown
		if not shown:
			continue
		var entry: Array = entries[i]
		_score_names[i].text = ("▶ " if entry[3] else "") + entry[0]
		_score_names[i].add_theme_color_override("font_color", entry[2])
		_score_values[i].text = "%d Pkt." % entry[1]


func show_banner(text: String, color: Color, seconds := 3.0) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	_banner.visible = true
	_banner_left = seconds


## Liegt der Punkt (Bildschirm) auf einem Bedienelement? Dann kein Klick aufs Brett.
func blocks(point: Vector2) -> bool:
	return _shop_panel.visible and _shop_panel.get_global_rect().has_point(point)


func _button(parent: Control, text: String, sig: Signal) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 15)
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.pressed.connect(func() -> void: sig.emit())
	parent.add_child(button)
	return button


func _label(font_size: int, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _style(panel: PanelContainer) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.06, 0.12, 0.86)
	style.border_color = Color(0.3, 0.4, 0.6, 0.8)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	panel.clip_contents = true


func _panel(parent: Control, pos: Vector2, size_px: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	_style(panel)
	parent.add_child(panel)
	panel.position = pos
	panel.size = size_px
	panel.custom_minimum_size = size_px
	return panel
