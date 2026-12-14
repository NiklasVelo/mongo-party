extends Control
## Bildschirm des Mongo-Imbiss: eigene Bude (Kasse, Vorrat, Ruf, Preis und Knöpfe), Rangliste mit
## einem Rattenknopf je Konkurrent und Meldungen. Zeigt nur an und meldet Klicks per Signal; was
## gilt, entscheidet der Server (mongo_imbiss.gd).

const Rules := preload("res://minigames/mongo_imbiss/imbiss_rules.gd")

enum Action { PRICE, STOCK, AD, RATS, GUARD }

## kind: Action, arg: neuer Preis (PRICE) oder Ziel (RATS), sonst 0.
signal action_pressed(kind: int, arg: int)

const ROWS := 12
const KEEP_LINES := 4
const RIGHT_W := 268.0
const BOTTOM_H := 150.0

var _title: Label
var _rush: Label
var _own: Array[Label] = []
var _price_label: Label
var _price_buttons: Array[Button] = []
var _stock_button: Button
var _ad_button: Button
var _guard_button: Button
var _rank_names: Array[Label] = []
var _rank_values: Array[Label] = []
var _rank_rats: Array[Button] = []
var _rank_ids: Array[int] = []
var _news_lines: Array[Label] = []
var _warning: Label
var _price := Rules.START_PRICE
var _rush_on := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_title = _label(26, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_title)
	_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_title.offset_left = -360
	_title.offset_right = 360
	_title.offset_top = 6
	_title.offset_bottom = 40

	_rush = _label(24, HORIZONTAL_ALIGNMENT_CENTER)
	_rush.add_theme_color_override("font_color", Color(1, 0.8, 0.3))
	_rush.text = "MITTAGSANSTURM! Doppelt so viele Kunden"
	_rush.visible = false
	add_child(_rush)
	_rush.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_rush.offset_left = -360
	_rush.offset_right = 360
	_rush.offset_top = 40
	_rush.offset_bottom = 72

	# Rangliste rechts
	var rank := _panel(self)
	rank.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	rank.offset_left = -RIGHT_W - 8
	rank.offset_right = -8
	rank.offset_top = 50
	rank.offset_bottom = 50 # wächst mit dem Inhalt nach unten
	var rank_box := VBoxContainer.new()
	rank_box.add_theme_constant_override("separation", 1)
	rank.add_child(rank_box)
	var rank_title := _label(15)
	rank_title.text = "Kasse   ·   Ratten schicken"
	rank_title.modulate = Color(1, 0.85, 0.4)
	rank_box.add_child(rank_title)
	for i in ROWS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 3)
		rank_box.add_child(row)
		var name_label := _label(13)
		name_label.clip_text = true
		name_label.custom_minimum_size.x = 136
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var value_label := _label(13, HORIZONTAL_ALIGNMENT_RIGHT)
		value_label.custom_minimum_size.x = 54
		row.add_child(value_label)
		var rat := _button("Ratte", 54, 24, Color(0.45, 0.32, 0.25), 12)
		var index := i
		rat.pressed.connect(func() -> void:
			if index < _rank_ids.size():
				action_pressed.emit(Action.RATS, _rank_ids[index]))
		row.add_child(rat)
		_rank_names.append(name_label)
		_rank_values.append(value_label)
		_rank_rats.append(rat)

	# Eigene Bude unten
	var own := _panel(self)
	own.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	own.offset_left = 8
	own.offset_right = -8
	own.offset_top = -BOTTOM_H - 8
	own.offset_bottom = -8
	var own_row := HBoxContainer.new()
	own_row.add_theme_constant_override("separation", 14)
	own.add_child(own_row)

	var stats := VBoxContainer.new()
	stats.add_theme_constant_override("separation", 0)
	stats.custom_minimum_size.x = 310
	own_row.add_child(stats)
	for i in 5:
		var label := _label(18 if i == 0 else 16)
		label.clip_text = true
		label.custom_minimum_size.x = 310
		stats.add_child(label)
		_own.append(label)

	var price_box := VBoxContainer.new()
	price_box.add_theme_constant_override("separation", 4)
	own_row.add_child(price_box)
	var price_title := _label(15, HORIZONTAL_ALIGNMENT_CENTER)
	price_title.text = "Preis pro Portion"
	price_box.add_child(price_title)
	_price_label = _label(30, HORIZONTAL_ALIGNMENT_CENTER)
	_price_label.custom_minimum_size = Vector2(180, 40)
	price_box.add_child(_price_label)
	var price_row := HBoxContainer.new()
	price_row.add_theme_constant_override("separation", 4)
	price_box.add_child(price_row)
	for pair: Array in [["−1", -1], ["+1", 1]]:
		var button := _button(pair[0], 88, 34, Color(0.3, 0.35, 0.5))
		var step: int = pair[1]
		button.pressed.connect(func() -> void:
			action_pressed.emit(Action.PRICE, clampi(_price + step, Rules.PRICE_MIN, Rules.PRICE_MAX)))
		price_row.add_child(button)
		_price_buttons.append(button)

	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 5)
	own_row.add_child(actions)
	_stock_button = _button("Zutaten: +%d Portionen (%d T)" % [Rules.PACK, Rules.PACK_COST], 250, 38, Color(0.2, 0.5, 0.25))
	_stock_button.pressed.connect(func() -> void: action_pressed.emit(Action.STOCK, 0))
	actions.add_child(_stock_button)
	_ad_button = _button("Werbung: %d s (%d T)" % [Rules.AD_TIME, Rules.AD_COST], 250, 38, Color(0.55, 0.35, 0.1))
	_ad_button.pressed.connect(func() -> void: action_pressed.emit(Action.AD, 0))
	actions.add_child(_ad_button)
	_guard_button = _button("Kammerjäger (%d T)" % Rules.GUARD_COST, 250, 38, Color(0.55, 0.2, 0.2))
	_guard_button.pressed.connect(func() -> void: action_pressed.emit(Action.GUARD, 0))
	actions.add_child(_guard_button)

	var news_box := VBoxContainer.new()
	news_box.add_theme_constant_override("separation", 1)
	news_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	own_row.add_child(news_box)
	var news_title := _label(15)
	news_title.text = "Marktgeflüster"
	news_title.modulate = Color(0.6, 0.85, 1)
	news_box.add_child(news_title)
	for i in KEEP_LINES:
		var line := _label(14)
		line.clip_text = true
		line.custom_minimum_size.x = 200
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		news_box.add_child(line)
		_news_lines.append(line)

	_warning = _label(30, HORIZONTAL_ALIGNMENT_CENTER)
	_warning.add_theme_color_override("font_color", Color(1, 0.35, 0.25))
	_warning.add_theme_constant_override("outline_size", 10)
	_warning.text = "RATTEN IN DEINER KÜCHE! Ruf den Kammerjäger!"
	_warning.visible = false
	add_child(_warning)
	_warning.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_warning.offset_left = -500
	_warning.offset_right = 360
	_warning.offset_top = -BOTTOM_H - 60
	_warning.offset_bottom = -BOTTOM_H - 20


func _process(_delta: float) -> void:
	if _warning.visible:
		_warning.modulate.a = 0.55 + 0.45 * absf(sin(Time.get_ticks_msec() / 160.0))
	if _rush.visible:
		_rush.modulate.a = 0.7 + 0.3 * absf(sin(Time.get_ticks_msec() / 250.0))


# --- Von außen -------------------------------------------------------------------------

func set_time(seconds: float, open: bool, rush: bool) -> void:
	_title.text = "MONGO-IMBISS   –   noch %d s" % ceili(seconds) if open else "MONGO-IMBISS   –   Feierabend"
	_rush_on = rush and open
	_rush.visible = _rush_on


## row: Spalten wie Rules.Col oder leer (Zuschauer). can_act: Teilnehmer und der Markt ist offen.
func set_stand(row: PackedFloat32Array, can_act: bool, rat_cost: float) -> void:
	if row.is_empty():
		_own[0].text = "Du schaust zu"
		for i in range(1, _own.size()):
			_own[i].text = ""
		_price_label.text = "–"
		for button in _price_buttons + [_stock_button, _ad_button, _guard_button]:
			button.disabled = true
		_warning.visible = false
		return
	var cash := row[Rules.Col.CASH]
	var stock := int(row[Rules.Col.STOCK])
	var rats := row[Rules.Col.RATS]
	_price = int(row[Rules.Col.PRICE])
	_own[0].text = "Deine Bude: %s" % Rules.dish_name(int(row[Rules.Col.DISH]))
	_own[1].text = "Kasse: %s" % money(cash)
	_own[2].text = "Vorrat: %d Portionen%s" % [stock, "  – LEER!" if stock <= 0 else ""]
	_own[2].add_theme_color_override("font_color", Color(1, 0.45, 0.4) if stock < 4 else Color.WHITE)
	_own[3].text = "Ruf: %s" % rep_text(row[Rules.Col.REP])
	_own[3].add_theme_color_override("font_color", Color(0.45, 1, 0.5) if row[Rules.Col.REP] >= 0.0 else Color(1, 0.45, 0.4))
	var cooldown := row[Rules.Col.COOLDOWN]
	_own[4].text = "Verkauft: %d  ·  Ratten: %s" % [int(row[Rules.Col.SOLD]),
			("in %d s" % ceili(cooldown)) if cooldown > 0.0 else ("bereit (%d T)" % rat_cost)]
	_price_label.text = "%d T" % _price
	_price_buttons[0].disabled = not can_act or _price <= Rules.PRICE_MIN
	_price_buttons[1].disabled = not can_act or _price >= Rules.PRICE_MAX
	_stock_button.disabled = not can_act or cash < Rules.PACK_COST or stock + Rules.PACK > Rules.MAX_STOCK
	var ad := row[Rules.Col.AD]
	_ad_button.text = ("Werbung läuft: %d s (+%d s für %d T)" % [ceili(ad), Rules.AD_TIME, Rules.AD_COST]) if ad > 0.0 \
			else "Werbung: %d s (%d T)" % [Rules.AD_TIME, Rules.AD_COST]
	_ad_button.disabled = not can_act or cash < Rules.AD_COST or ad + Rules.AD_TIME > Rules.AD_MAX + 0.01
	var guard := row[Rules.Col.GUARD]
	_guard_button.text = ("Rattensicher: %d s" % ceili(guard)) if guard > 0.0 else "Kammerjäger (%d T)" % Rules.GUARD_COST
	_guard_button.disabled = not can_act or rats <= 0.0 or cash < Rules.GUARD_COST
	_warning.visible = can_act and rats > 0.0


## entries: [[Name, Kasse, Farbe, ist man selbst, Peer-ID, Ratten möglich, hat Ratten], …], sortiert.
func set_ranking(entries: Array) -> void:
	_rank_ids.clear()
	for i in ROWS:
		var on := i < entries.size()
		_rank_rats[i].visible = on
		if not on:
			_rank_names[i].text = ""
			_rank_values[i].text = ""
			continue
		var entry: Array = entries[i]
		_rank_ids.append(entry[4])
		_rank_names[i].text = "%d. %s%s" % [i + 1, entry[0], "  (Ratten!)" if entry[6] else ""]
		_rank_values[i].text = money(entry[1])
		var color: Color = entry[2]
		_rank_names[i].add_theme_color_override("font_color", color.lightened(0.35) if not entry[3] else Color(1, 0.95, 0.5))
		_rank_rats[i].disabled = not entry[5]
		_rank_rats[i].modulate.a = 0.0 if entry[3] else 1.0 # bei sich selbst unsichtbar, Zeile bleibt gleich hoch


func add_news(text: String, color: Color = Color.WHITE) -> void:
	for i in range(_news_lines.size() - 1, 0, -1):
		_news_lines[i].text = _news_lines[i - 1].text
		_news_lines[i].add_theme_color_override("font_color", _news_lines[i - 1].get_theme_color("font_color"))
		_news_lines[i].modulate.a = 1.0 - 0.2 * i
	_news_lines[0].text = text
	_news_lines[0].add_theme_color_override("font_color", color)


## Taler mit Tausenderpunkt, ohne Nachkommastellen.
static func money(value: float) -> String:
	var whole := str(roundi(absf(value)))
	var out := ""
	while whole.length() > 3:
		out = "." + whole.right(3) + out
		whole = whole.left(whole.length() - 3)
	return ("-" if value < -0.5 else "") + whole + out + " T"


static func rep_text(value: float) -> String:
	if value > 0.5:
		return "Kult-Imbiss"
	if value > 0.15:
		return "beliebt"
	if value > -0.15:
		return "unbekannt"
	if value > -0.5:
		return "zweifelhaft"
	return "Gammelbude"


# --- Aufbau --------------------------------------------------------------------------

func _button(text: String, width: float, height: float, color: Color, font_size := 15) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(width, height)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.clip_text = true
	button.add_theme_font_size_override("font_size", font_size)
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(6)
		match state:
			"normal": style.bg_color = color
			"hover": style.bg_color = color.lightened(0.25)
			"pressed": style.bg_color = color.darkened(0.3)
			"disabled": style.bg_color = Color(0.25, 0.25, 0.28, 0.7)
		button.add_theme_stylebox_override(state, style)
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


func _panel(parent: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.06, 0.04, 0.86)
	style.border_color = Color(0.65, 0.45, 0.25, 0.8)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	panel.clip_contents = true
	parent.add_child(panel)
	return panel
