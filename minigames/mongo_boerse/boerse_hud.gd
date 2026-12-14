extends Control
## Bildschirm der Mongo-Börse: eigenes Depot, Kursverlauf, Rangliste, Handelstisch mit Knöpfen,
## Gerüchte, Eilmeldungen und die Crash-Warnung. Zeigt nur an und meldet Klicks per Signal; was
## gilt, entscheidet der Server (mongo_boerse.gd).

const Market := preload("res://minigames/mongo_boerse/market.gd")

## amount > 0: kaufen, < 0: verkaufen; ALL steht für „so viel wie geht“.
signal trade_pressed(stock: int, amount: int)
signal crash_pressed(stock: int)

const ALL := 1000000
const WIDTH := 1240.0
const ROWS := 12
const KEEP_LINES := 4

var _title: Label
var _own: Array[Label] = []
var _chart: Chart
var _rank_names: Array[Label] = []
var _rank_values: Array[Label] = []
var _rows: Array[Dictionary] = [] # je Aktie: { "price", "change", "owned", "buttons", "crash" }
var _rumor_lines: Array[Label] = []
var _news_lines: Array[Label] = []
var _warning: Label
var _warning_left := 0.0
var _can_trade := false
var _crash_ready := true
var _crash_pulse := 0.0 # > 0: Crash-Knöpfe blinken (Hilfe: „den gibt es auch“)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_preset(Control.PRESET_CENTER_TOP)
	root.offset_left = -WIDTH / 2.0
	root.offset_right = WIDTH / 2.0
	root.offset_top = 6
	root.offset_bottom = 560

	_title = _label(28, HORIZONTAL_ALIGNMENT_CENTER)
	_place(root, _title, Vector2(0, 0), Vector2(WIDTH, 36))

	var own := _panel(root, Vector2(0, 42), Vector2(250, 210))
	var own_box := VBoxContainer.new()
	own_box.add_theme_constant_override("separation", 2)
	own.add_child(own_box)
	for i in 6:
		var label := _label(20 if i == 0 else 17)
		label.clip_text = true
		label.custom_minimum_size.x = 230
		own_box.add_child(label)
		_own.append(label)

	var chart_panel := _panel(root, Vector2(260, 42), Vector2(700, 210))
	_chart = Chart.new()
	_chart.custom_minimum_size = Vector2(684, 194)
	chart_panel.add_child(_chart)

	var rank := _panel(root, Vector2(970, 42), Vector2(270, 210))
	var rank_box := VBoxContainer.new()
	rank_box.add_theme_constant_override("separation", -3) # zwölf Zeilen müssen hineinpassen
	rank.add_child(rank_box)
	for i in ROWS:
		var row := HBoxContainer.new()
		rank_box.add_child(row)
		var name_label := _label(13)
		name_label.clip_text = true
		name_label.custom_minimum_size.x = 170
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var value_label := _label(13, HORIZONTAL_ALIGNMENT_RIGHT)
		value_label.custom_minimum_size.x = 74
		row.add_child(value_label)
		_rank_names.append(name_label)
		_rank_values.append(value_label)

	var table := _panel(root, Vector2(0, 262), Vector2(760, 262))
	var table_box := VBoxContainer.new()
	table_box.add_theme_constant_override("separation", 4)
	table.add_child(table_box)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 3)
	header.modulate = Color(1, 1, 1, 0.7)
	table_box.add_child(header)
	# Breiten wie in _stock_row
	for column: Array in [["", 8], ["Aktie", 168], ["Kurs", 72], ["seit Start", 62], ["Stück", 52], ["", 6],
			["Kaufen", 156], ["Verkaufen", 103], ["", 64]]:
		var label := _label(13, HORIZONTAL_ALIGNMENT_LEFT if column[0] == "Aktie" else HORIZONTAL_ALIGNMENT_CENTER)
		label.text = column[0]
		label.clip_text = true
		label.custom_minimum_size.x = column[1]
		header.add_child(label)
	for stock in Market.count():
		table_box.add_child(_stock_row(stock))

	var rumors := _panel(root, Vector2(770, 262), Vector2(470, 128))
	var rumor_box := VBoxContainer.new()
	rumor_box.add_theme_constant_override("separation", 1)
	rumors.add_child(rumor_box)
	var rumor_title := _label(15)
	rumor_title.text = "Gerüchte nur für dich (nicht alle stimmen!)"
	rumor_title.modulate = Color(1, 0.85, 0.4)
	rumor_box.add_child(rumor_title)
	for i in KEEP_LINES:
		var line := _label(14)
		line.clip_text = true
		line.custom_minimum_size.x = 452
		rumor_box.add_child(line)
		_rumor_lines.append(line)

	var news := _panel(root, Vector2(770, 396), Vector2(470, 128))
	var news_box := VBoxContainer.new()
	news_box.add_theme_constant_override("separation", 1)
	news.add_child(news_box)
	var news_title := _label(15)
	news_title.text = "Eilmeldungen"
	news_title.modulate = Color(0.6, 0.85, 1)
	news_box.add_child(news_title)
	for i in KEEP_LINES:
		var line := _label(14)
		line.clip_text = true
		line.custom_minimum_size.x = 452
		news_box.add_child(line)
		_news_lines.append(line)

	_warning = _label(30, HORIZONTAL_ALIGNMENT_CENTER)
	_warning.add_theme_color_override("font_color", Color(1, 0.3, 0.25))
	_warning.add_theme_constant_override("outline_size", 10)
	_warning.visible = false
	_place(root, _warning, Vector2(260, 128), Vector2(700, 40)) # mitten über dem Kursverlauf


func _process(delta: float) -> void:
	if _warning_left > 0.0:
		_warning_left -= delta
		_warning.visible = _warning_left > 0.0
		_warning.modulate.a = 0.55 + 0.45 * absf(sin(_warning_left * 6.0))
	if _crash_pulse > 0.0:
		_crash_pulse -= delta
		var glow := 1.0 + 0.6 * absf(sin(_crash_pulse * 5.0)) if _crash_pulse > 0.0 else 1.0
		for row: Dictionary in _rows:
			(row["crash"] as Button).modulate = Color(glow, glow, glow)


# --- Von außen -------------------------------------------------------------------------

## Darf man gerade handeln (Teilnehmer und die Börse ist offen)?
func set_trading(can_trade: bool, crash_ready: bool) -> void:
	_can_trade = can_trade
	_crash_ready = crash_ready
	for row: Dictionary in _rows:
		for button: Button in row["buttons"]:
			button.disabled = not can_trade
		row["crash"].disabled = not (can_trade and crash_ready)


func set_time(seconds: float, open: bool) -> void:
	_title.text = "MONGO-BÖRSE   –   noch %d s" % ceili(seconds) if open else "MONGO-BÖRSE   –   Handelsschluss"


## row: [Bargeld, Stück 0 … 4] oder leer (Zuschauer). start: Kurse beim Start der Runde.
func set_market(prices: PackedFloat32Array, start: PackedFloat32Array, row: PackedFloat32Array) -> void:
	for stock in _rows.size():
		var entry := _rows[stock]
		entry["price"].text = money(prices[stock])
		var change := (prices[stock] / start[stock] - 1.0) * 100.0 if start.size() > stock else 0.0
		entry["change"].text = "%+.0f %%" % change
		entry["change"].add_theme_color_override("font_color", Color(0.45, 1, 0.5) if change >= 0.0 else Color(1, 0.45, 0.4))
		entry["owned"].text = str(int(row[stock + 1])) if row.size() > stock + 1 else "–"
	if row.is_empty():
		_own[0].text = "Du schaust zu"
		for i in range(1, _own.size()):
			_own[i].text = ""
		return
	var stocks_value := 0.0
	for stock in prices.size():
		stocks_value += row[stock + 1] * prices[stock]
	var total := row[0] + stocks_value
	var gain := (total / Market.START_CASH - 1.0) * 100.0
	_own[0].text = "Dein Depot"
	_own[1].text = "Bargeld: %s" % money(row[0])
	_own[2].text = "Aktien: %s" % money(stocks_value)
	_own[3].text = "Gesamt: %s" % money(total)
	_own[4].text = "%+.1f %% seit Start" % gain
	_own[4].add_theme_color_override("font_color", Color(0.45, 1, 0.5) if gain >= 0.0 else Color(1, 0.45, 0.4))
	_own[5].text = "Crash-Knopf: bereit (1×)" if _crash_ready else "Crash-Knopf: verbraucht"


func set_history(history: Array) -> void:
	_chart.history = history
	_chart.queue_redraw()


## entries: [[Name, Vermögen, Farbe, ist man selbst], …], schon sortiert.
func set_ranking(entries: Array) -> void:
	for i in ROWS:
		if i < entries.size():
			var entry: Array = entries[i]
			_rank_names[i].text = "%d. %s" % [i + 1, entry[0]]
			_rank_values[i].text = money(entry[1])
			var color: Color = entry[2]
			_rank_names[i].add_theme_color_override("font_color", color.lightened(0.35) if not entry[3] else Color(1, 0.95, 0.5))
		else:
			_rank_names[i].text = ""
			_rank_values[i].text = ""


func add_rumor(text: String) -> void:
	_push(_rumor_lines, text, Color.WHITE)


func add_news(text: String, color: Color) -> void:
	_push(_news_lines, text, color.lightened(0.3))


## Crash-Knöpfe ein paar Sekunden aufleuchten lassen.
func pulse_crash(seconds: float) -> void:
	_crash_pulse = seconds


## Bestätigung eines eigenen Handels kurz neben der Aktienzeile, z. B. „+10 TUNG  −312 T“.
func show_trade(stock: int, text: String, color: Color) -> void:
	if stock < 0 or stock >= _rows.size():
		return
	var anchor: Control = _rows[stock]["owned"]
	var label := _label(17)
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 6)
	label.z_index = 5
	add_child(label)
	label.reset_size()
	var rect := anchor.get_global_rect()
	label.global_position = Vector2(rect.position.x - label.size.x - 6.0, rect.position.y - 14.0)
	var tween := label.create_tween()
	tween.tween_property(label, "global_position:y", label.global_position.y - 16.0, 1.4)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 1.4).set_ease(Tween.EASE_IN)
	tween.tween_callback(label.queue_free)


func show_warning(text: String, seconds: float) -> void:
	_warning.text = text
	_warning_left = seconds
	_warning.visible = true


## Taler mit Tausenderpunkt, ohne Nachkommastellen.
static func money(value: float) -> String:
	var whole := str(roundi(absf(value)))
	var out := ""
	while whole.length() > 3:
		out = "." + whole.right(3) + out
		whole = whole.left(whole.length() - 3)
	return ("-" if value < -0.5 else "") + whole + out + " T"


# --- Aufbau --------------------------------------------------------------------------

func _push(lines: Array[Label], text: String, color: Color) -> void:
	for i in range(lines.size() - 1, 0, -1):
		lines[i].text = lines[i - 1].text
		lines[i].add_theme_color_override("font_color", lines[i - 1].get_theme_color("font_color"))
		lines[i].modulate.a = 1.0 - 0.2 * i
	lines[0].text = text
	lines[0].add_theme_color_override("font_color", color)


func _stock_row(stock: int) -> HBoxContainer:
	var info: Dictionary = Market.STOCKS[stock]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.custom_minimum_size.y = 40
	var swatch := ColorRect.new()
	swatch.color = info["color"]
	swatch.custom_minimum_size = Vector2(8, 30)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(swatch)
	var name_label := _label(16)
	name_label.text = info["name"]
	name_label.clip_text = true
	name_label.custom_minimum_size.x = 168
	row.add_child(name_label)
	var entry := { "buttons": [] }
	for key: String in ["price", "change", "owned"]:
		var label := _label(16, HORIZONTAL_ALIGNMENT_RIGHT)
		label.clip_text = true
		label.custom_minimum_size.x = { "price": 72, "change": 62, "owned": 52 }[key]
		row.add_child(label)
		entry[key] = label
	var spacer := Control.new()
	spacer.custom_minimum_size.x = 6
	row.add_child(spacer)
	for pair: Array in [["+1", 1], ["+10", 10], ["Max", ALL], ["−1", -1], ["Alle", -ALL]]:
		var button := _button(pair[0], 50, Color(0.2, 0.5, 0.25) if pair[1] > 0 else Color(0.55, 0.22, 0.2))
		var amount: int = pair[1]
		button.pressed.connect(func() -> void: trade_pressed.emit(stock, amount))
		row.add_child(button)
		entry["buttons"].append(button)
	var crash := _button("Crash", 64, Color(0.35, 0.1, 0.45))
	crash.tooltip_text = "Lässt %s in 5 Sekunden abstürzen (einmal pro Runde)" % info["name"]
	crash.pressed.connect(func() -> void: crash_pressed.emit(stock))
	row.add_child(crash)
	entry["crash"] = crash
	_rows.append(entry)
	return row


func _button(text: String, width: float, color: Color) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(width, 34)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 15)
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


func _panel(parent: Control, pos: Vector2, size_px: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.06, 0.12, 0.86)
	style.border_color = Color(0.3, 0.4, 0.6, 0.8)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	panel.clip_contents = true
	_place(parent, panel, pos, size_px)
	return panel


func _place(parent: Control, node: Control, pos: Vector2, size_px: Vector2) -> void:
	parent.add_child(node)
	node.position = pos
	node.size = size_px
	node.custom_minimum_size = size_px


## Kursverlauf aller Aktien in ihren Farben, logarithmisch, damit Prozente gleich hoch aussehen.
class Chart extends Control:
	var history: Array = [] # PackedFloat32Array je Zeitpunkt

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.25))
		for i in range(1, 4):
			var y := size.y * i / 4.0
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(1, 1, 1, 0.08), 1.0)
		if history.size() < 2:
			return
		var low := INF
		var high := -INF
		for prices: PackedFloat32Array in history:
			for p in prices:
				low = minf(low, log(p))
				high = maxf(high, log(p))
		if high - low < 0.2:
			var mid := (high + low) / 2.0
			low = mid - 0.1
			high = mid + 0.1
		var label_space := 52.0
		var width := size.x - label_space
		var count := Market.count()
		for stock in count:
			var color: Color = Market.STOCKS[stock]["color"]
			var points := PackedVector2Array()
			for i in history.size():
				var p: float = history[i][stock]
				points.append(Vector2(width * i / (history.size() - 1.0),
						size.y - 6.0 - (size.y - 12.0) * (log(p) - low) / (high - low)))
			draw_polyline(points, color, 2.5, true)
			var font := get_theme_default_font()
			draw_string(font, points[-1] + Vector2(4, 5), Market.STOCKS[stock]["short"], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, color)
