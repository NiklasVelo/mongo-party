extends Control
## Bildschirm der Mongo-Börse, bewusst schlicht: ein großer Kursgraph, rechts die Gerüchte (grün gut,
## rot schlecht, gelb unklar) und darunter genau ein Knopf, der je nach Lage „Kaufen (all in)“ oder
## „Verkaufen (alles)“ ist. Zeigt nur an und meldet Klicks per Signal; was gilt, entscheidet der
## Server (mongo_boerse.gd).

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const PadGlyph := preload("res://ui/pad_glyph.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const Market := preload("res://minigames/mongo_boerse/market.gd")

signal trade_pressed

const WIDTH := 1240.0
const CHART_WIDTH := 820.0
const TOP := 42.0
const CHART_HEIGHT := 380.0
const KEEP_RUMORS := 5
const BUY_COLOR := Color(0.18, 0.6, 0.26)
const SELL_COLOR := Color(0.7, 0.22, 0.18)

var chart: Chart
var button: Button
var _title: Label
var _worth: Label
var _feedback: Label
var _rumor_box: VBoxContainer
var _rumor_lines: Array[Label] = []
var _invested := false
var _flash := 0.0 # > 0: das neueste Gerücht blinkt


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
	root.offset_bottom = 530

	_title = _label(26, HORIZONTAL_ALIGNMENT_CENTER)
	PartyTheme.make_title(_title, 24, Color.WHITE)
	_place(root, _title, Vector2(0, 0), Vector2(WIDTH, 36))

	var chart_panel := _panel(root, Vector2(0, TOP), Vector2(CHART_WIDTH, CHART_HEIGHT))
	chart = Chart.new()
	chart.custom_minimum_size = Vector2(CHART_WIDTH - 16.0, CHART_HEIGHT - 16.0)
	chart_panel.add_child(chart)

	var rumors := _panel(root, Vector2(CHART_WIDTH + 10.0, TOP), Vector2(WIDTH - CHART_WIDTH - 10.0, CHART_HEIGHT))
	_rumor_box = VBoxContainer.new()
	_rumor_box.add_theme_constant_override("separation", 8)
	rumors.add_child(_rumor_box)
	var rumor_title := _label(20)
	rumor_title.text = "Gerüchte"
	PartyTheme.make_title(rumor_title, 21)
	_rumor_box.add_child(rumor_title)
	for i in KEEP_RUMORS:
		var line := _label(17)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.custom_minimum_size.x = WIDTH - CHART_WIDTH - 36.0
		line.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		line.max_lines_visible = 3
		_rumor_box.add_child(line)
		_rumor_lines.append(line)

	button = Button.new()
	MenuPad.reach(button)
	button.add_theme_font_size_override("font_size", 30)
	button.add_theme_font_override("font", PartyTheme.TitleFont)
	button.add_theme_color_override("font_outline_color", PartyTheme.INK)
	button.add_theme_constant_override("outline_size", 8)
	button.pressed.connect(func() -> void: trade_pressed.emit())
	_place(root, button, Vector2(CHART_WIDTH / 2.0 - 230.0, TOP + CHART_HEIGHT + 10.0), Vector2(460, 66))
	_style_button(BUY_COLOR)
	button.text = "KAUFEN (all in)"
	var glyph := PadGlyph.new(&"a") # nur am Controller zu sehen
	glyph.name = "Glyph"
	button.add_child(glyph)
	glyph.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	glyph.position = Vector2(22.0, (66.0 - PadGlyph.HEIGHT) / 2.0)

	_worth = _label(24, HORIZONTAL_ALIGNMENT_CENTER)
	PartyTheme.make_title(_worth, 27, Color.WHITE)
	_worth.add_theme_stylebox_override("normal", PartyTheme.box(Color(PartyTheme.NIGHT, 0.88), Color(PartyTheme.VIOLET, 0.5), 2, 12))
	_place(root, _worth, Vector2(CHART_WIDTH + 10.0, TOP + CHART_HEIGHT + 6.0),
			Vector2(WIDTH - CHART_WIDTH - 10.0, 40))
	_feedback = _label(18, HORIZONTAL_ALIGNMENT_CENTER)
	_place(root, _feedback, Vector2(CHART_WIDTH + 10.0, TOP + CHART_HEIGHT + 48.0),
			Vector2(WIDTH - CHART_WIDTH - 10.0, 30))


func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta)
		_rumor_lines[0].modulate.a = 0.6 + 0.4 * absf(cos(_flash * 8.0)) if _flash > 0.0 else 1.0


# --- Von außen -------------------------------------------------------------------------

## can_trade: Teilnehmer und die Börse ist offen. invested: man hat Aktien (Knopf verkauft).
func set_trading(can_trade: bool, invested: bool) -> void:
	button.disabled = not can_trade
	PadPlay.offer(button, can_trade)
	if invested != _invested or button.text == "":
		_invested = invested
		button.text = "VERKAUFEN (alles)" if invested else "KAUFEN (all in)"
		_style_button(SELL_COLOR if invested else BUY_COLOR)


func is_sell_button() -> bool:
	return _invested


func set_time(seconds: float, open: bool, soon := false) -> void:
	if soon:
		_title.text = "MONGO-BÖRSE   –   öffnet gleich"
		return
	_title.text = tr("MONGO-BÖRSE   –   noch %d s") % ceili(seconds) if open else "MONGO-BÖRSE   –   Handelsschluss"


## Eigenes Vermögen (negativ: zuschauen). Grün, wenn man im Plus ist, sonst rot.
func set_worth(value: float) -> void:
	if value < 0.0:
		_worth.text = "Du schaust zu"
		_worth.remove_theme_color_override("font_color")
		return
	_worth.text = tr("Dein Geld: %s") % money(value)
	_worth.add_theme_color_override("font_color",
			Market.MOOD_COLORS[Market.Mood.GOOD] if value >= Market.START_CASH else Market.MOOD_COLORS[Market.Mood.BAD])


## Neues Gerücht oben in die Liste, in der Farbe seiner Stimmung (Market.Mood).
func add_rumor(text: String, mood: int) -> void:
	for i in range(_rumor_lines.size() - 1, 0, -1):
		_rumor_lines[i].text = _rumor_lines[i - 1].text
		_rumor_lines[i].add_theme_color_override("font_color", _rumor_lines[i - 1].get_theme_color("font_color"))
		_rumor_lines[i].modulate.a = 1.0 - 0.17 * i
	_rumor_lines[0].text = text
	_rumor_lines[0].add_theme_color_override("font_color", mood_color(mood))
	_rumor_lines[0].modulate.a = 1.0
	_flash = 1.2


## Eine Zeile ohne Stimmung (Start, Handelsschluss) in Weiß.
func add_line(text: String) -> void:
	add_rumor(text, -1)
	_flash = 0.0


## Bestätigung des eigenen Handels unter dem Geld, z. B. „gekauft bei 112 T“; verblasst nach 2,5 s.
func show_trade(text: String, color: Color) -> void:
	_feedback.text = text
	_feedback.add_theme_color_override("font_color", color)
	_feedback.modulate.a = 1.0
	var tween := _feedback.create_tween()
	tween.tween_interval(1.5)
	tween.tween_property(_feedback, "modulate:a", 0.0, 1.0)


## Münzregen aus dem Knopf nach einem Verkauf; mit Verlust nur ein paar graue Splitter.
func burst(win: bool) -> void:
	PartyTheme.burst(button, button.size / 2.0, button.size / 2.0, PartyTheme.GOLD if win else Color(0.6, 0.55, 0.65), 60 if win else 14)


func feedback_text() -> String:
	return _feedback.text if _feedback.modulate.a > 0.0 else ""


func newest_rumor() -> Label:
	return _rumor_lines[0]


static func mood_color(mood: int) -> Color:
	return Market.MOOD_COLORS[mood] if mood >= 0 and mood < Market.MOOD_COLORS.size() else Color.WHITE


## Taler mit Tausenderpunkt, ohne Nachkommastellen.
static func money(value: float) -> String:
	var whole := str(roundi(absf(value)))
	var out := ""
	while whole.length() > 3:
		out = ("," if Languages.decimal_sign() == "." else ".") + whole.right(3) + out
		whole = whole.left(whole.length() - 3)
	return ("-" if value < -0.5 else "") + whole + out + " T"


# --- Aufbau --------------------------------------------------------------------------

func _style_button(color: Color) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(12)
		style.set_border_width_all(3)
		style.border_color = color.lightened(0.4)
		match state:
			"normal": style.bg_color = color
			"hover": style.bg_color = color.lightened(0.2)
			"pressed": style.bg_color = color.darkened(0.3)
			"disabled":
				style.bg_color = Color(0.25, 0.25, 0.28, 0.8)
				style.border_color = Color(0.4, 0.4, 0.45)
		button.add_theme_stylebox_override(state, style)


func _label(font_size: int, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", PartyTheme.INK)
	label.add_theme_constant_override("outline_size", 4)
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _panel(parent: Control, pos: Vector2, size_px: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.045, 0.14, 0.94)
	style.border_color = Color(PartyTheme.VIOLET, 0.75)
	style.shadow_color = Color(0, 0, 0, 0.4)
	style.shadow_size = 10
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	panel.clip_contents = true
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(parent, panel, pos, size_px)
	return panel


func _place(parent: Control, node: Control, pos: Vector2, size_px: Vector2) -> void:
	parent.add_child(node)
	node.position = pos
	node.size = size_px
	node.custom_minimum_size = size_px


## Der große Kursgraph: die ganze Runde von links nach rechts, logarithmisch (gleiche Prozente sind
## gleich hoch). Punkte in Gerüchtefarbe zeigen, wann ein Gerücht kam; gestrichelt der eigene Kauf.
class Chart extends Control:
	## Kurs je Tick
	var history := PackedFloat32Array()
	## So viele Ticks hat die ganze Runde (Breite der x-Achse)
	var span := 360
	## [Tick, Stimmung] je Gerücht
	var marks: Array = []
	## Kurs des eigenen Kaufs (0: keine Aktien)
	var buy_price := 0.0

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.02, 0.08, 0.6))
		for i in range(1, 12): # ein Strich je 7,5 s
			var x := (size.x - 110.0) * i / 12.0
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color(PartyTheme.VIOLET, 0.13), 1.0)
		for i in range(1, 4):
			var y := size.y * i / 4.0
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(PartyTheme.VIOLET, 0.22), 1.0)
		if history.is_empty():
			return
		var low := INF
		var high := -INF
		for p in history:
			low = minf(low, log(p))
			high = maxf(high, log(p))
		if buy_price > 0.0:
			low = minf(low, log(buy_price))
			high = maxf(high, log(buy_price))
		if high - low < 0.5:
			var mid := (high + low) / 2.0
			low = mid - 0.25
			high = mid + 0.25
		var pad := (high - low) * 0.08
		low -= pad
		high += pad
		var width := size.x - 110.0
		var to_y := func(p: float) -> float: return size.y * (1.0 - (log(p) - low) / (high - low))
		var to_x := func(i: int) -> float: return width * i / maxf(1.0, span - 1.0)
		var font := get_theme_default_font()
		if buy_price > 0.0:
			var y: float = to_y.call(buy_price)
			draw_dashed_line(Vector2(0, y), Vector2(width, y), Color(1, 1, 1, 0.7), 2.0, 10.0)
			draw_string(font, Vector2(4, y - 6), Loc.t("dein Kauf"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.85))
		var last := history[-1]
		var color := Color(0.55, 0.85, 1.0)
		if buy_price > 0.0:
			color = Market.MOOD_COLORS[Market.Mood.GOOD] if last >= buy_price else Market.MOOD_COLORS[Market.Mood.BAD]
		var points := PackedVector2Array()
		for i in history.size():
			points.append(Vector2(to_x.call(i), to_y.call(history[i])))
		if points.size() >= 2:
			# Fläche unter der Linie stückweise (ein Vieleck aus Hunderten Punkten kann Godot nicht immer zerlegen)
			for i in range(1, points.size()):
				draw_polygon(PackedVector2Array([points[i - 1], points[i], Vector2(points[i].x, size.y),
						Vector2(points[i - 1].x, size.y)]), PackedColorArray([Color(color, 0.42), Color(color, 0.42), Color(color, 0.0), Color(color, 0.0)]))
			draw_polyline(points, Color(color, 0.16), 15.0, true) # Schein
			draw_polyline(points, Color(color, 0.3), 9.0, true)
			draw_polyline(points, color.lightened(0.25), 4.0, true)
		for mark: Array in marks:
			if mark[0] < history.size():
				var at := Vector2(to_x.call(mark[0]), to_y.call(history[mark[0]]))
				draw_circle(at, 8.0, Color.BLACK)
				draw_circle(at, 6.0, Market.MOOD_COLORS[mark[1]])
		draw_circle(points[-1], 14.0, Color(color, 0.25))
		draw_circle(points[-1], 7.0, Color.WHITE)
		# Preisschild am Ende der Linie
		var price := "%d T" % roundi(last)
		var wide := PartyTheme.TitleFont.get_string_size(price, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x + 18.0
		var tag := Rect2(points[-1].x + 14.0, clampf(points[-1].y - 18.0, 2.0, size.y - 38.0), wide, 36.0)
		draw_style_box(PartyTheme.box(color.darkened(0.1), Color.WHITE, 2, 9), tag)
		draw_string(PartyTheme.TitleFont, tag.position + Vector2(9, 27), price, HORIZONTAL_ALIGNMENT_LEFT, -1, 25, PartyTheme.INK)
