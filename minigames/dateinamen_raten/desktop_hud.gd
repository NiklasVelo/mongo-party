extends Control
## Anzeige von Dateinamen-Raten: der erfundene Schreibtisch auf dem Bildschirm aus desk.gd. Je Phase ein Bild: Datei mit
## Eingabefenster (show_file), Karten zur Abstimmung (show_options), Auflösung (show_reveal, open_file). Zeigt nur an und meldet
## Eingaben per Signal; was gilt, entscheidet der Server (dateinamen_raten.gd).

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const Rules := preload("res://minigames/dateinamen_raten/rules.gd")
const Art := preload("res://minigames/dateinamen_raten/desktop_art.gd")
const Desk := preload("res://minigames/dateinamen_raten/desk.gd")

signal text_submitted(text: String)
signal option_pressed(option: int)

const PAPER := Color(0.99, 0.97, 0.92)
const INK := Color(0.12, 0.08, 0.2)
const FADED := Color(0.42, 0.38, 0.5)
const BAR := Color(0.42, 0.28, 0.68)
const RIGHT := Color(0.13, 0.62, 0.34)
const TASKBAR := 38.0
const BOARD_WIDTH := 228.0
## Platz neben der Rangliste, auf dem alles andere liegt.
const MAIN := Rect2(12, 8, 898, 382)
const GRID_TOP := 50.0
const GAP := 8.0
const CARD_MAX := 108.0
## Unterste Zeile einer Karte: Autor und wer darauf hereinfiel.
const NOTE := 17.0
const BREAKS := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE

var _root: Control
var _screen: Control
var _round: Label
var _status: Label
var _time: Label
var _board: HudKit.Board

var _file_page: Control
var _file_icon: Drawing
var _file_name: Label
var _question: Label
var _editor: Control
var _field: LineEdit
var _hint: Label
var _count: Label
var _own_text: Label

var _vote_page: Control
var _small_icon: Drawing
var _small_name: Label
var _grid: Control
var _cards: Array[Button] = []
var _own := -1
var _can_vote := false

var _window: Control
var _window_title: Label
var _content: Drawing
var _truth_line: Label
var _truth: Label

var _message_page: Control
var _message: Label
var _sub: Label


## Fläche, die eine Funktion func(node, size, time) zeichnet; moving = jedes Bild neu.
class Drawing extends Control:
	var painter := Callable()
	var moving := false
	var time := 0.0

	func _init(what := Callable(), moves := false) -> void:
		painter = what
		moving = moves
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if moving and is_visible_in_tree():
			time += delta
			queue_redraw()

	func _draw() -> void:
		if painter.is_valid():
			painter.call(self, size, time)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root = _holder(self, Rect2())
	_root.set_anchors_preset(Control.PRESET_CENTER)
	_root.offset_left = -640
	_root.offset_right = 640
	_root.offset_top = -360
	_root.offset_bottom = 360
	_screen = _holder(_root, Desk.SCREEN)
	_screen.clip_contents = true
	_place(_screen, Drawing.new(func(node: CanvasItem, area: Vector2, _t: float) -> void: Art.wallpaper(node, area)), Rect2(Vector2.ZERO, Desk.SCREEN.size))
	_build_taskbar()
	_build_file_page()
	_build_vote_page()
	_build_window()
	_build_message()
	_board = HudKit.Board.new()
	_board.title = "Punkte"
	_board.width = BOARD_WIDTH
	_board.row_height = 28.0 # kleinere Schrift, so passen auch lange Namen ganz hinein
	_board.max_height = MAIN.size.y
	_screen.add_child(_board)
	_board.position = Vector2(Desk.SCREEN.size.x - BOARD_WIDTH - 10, MAIN.position.y)
	show_message("")


# --- Zustände --------------------------------------------------------------------------------------

## Dauerhaft in der Taskleiste.
func set_round(text: String) -> void:
	_round.text = text


func set_status(text: String) -> void:
	_status.text = text
	_fit(_status, 18, 12, false)


func set_time(seconds: float, shown: bool) -> void:
	_time.text = "%d s" % ceili(seconds) if shown else ""
	_time.add_theme_color_override("font_color", HudKit.RED if shown and seconds < 6.0 else Color.WHITE)


func show_message(text: String, sub := "") -> void:
	_show_page(_message_page)
	_message.text = text
	_sub.text = sub


## Neue Datei. typing: Darf man selbst schreiben? focus: Eingabefeld gleich benutzen.
func show_file(file_name: String, typing: bool, focus := true) -> void:
	_show_page(_file_page)
	var kind := Art.kind_of(file_name)
	_file_icon.painter = func(node: CanvasItem, area: Vector2, _t: float) -> void: Art.icon(node, kind, Rect2(Vector2.ZERO, area))
	_file_icon.queue_redraw()
	_file_name.text = file_name
	_fit(_file_name, 32, 16, false)
	_pop_in(_file_icon)
	_question.text = "Was steckt wirklich dahinter?"
	_editor.visible = typing
	_field.clear()
	_field.visible = true
	_field.editable = typing
	_own_text.visible = false
	_count.visible = true
	_count.text = "0 / %d" % Rules.TEXT_MAX
	_hint.text = "Erfinde eine glaubwürdige Erklärung, auf die die anderen hereinfallen. Enter schickt sie ab."
	if typing and focus:
		_field.grab_focus()
		_field.edit() # Fokus allein reicht zum Tippen nicht


## Eigene Erklärung ist abgeschickt.
func show_submitted(text: String) -> void:
	stop_typing()
	_field.visible = false
	_count.visible = false
	_own_text.visible = true
	_own_text.text = "„%s“" % text if Languages.active() == "de" else "“%s”" % text
	_fit(_own_text, 24, 14, true)
	_hint.text = "Gespeichert! Gleich siehst du, wer darauf hereinfällt."


## Was gerade im Feld steht, noch ohne Enter.
func draft() -> String:
	return _field.text if _field.is_visible_in_tree() and _field.editable else ""


func stop_typing() -> void:
	_field.editable = false
	_field.release_focus()


## Karten zeigen. own: die eigene (-1 = keine), dafür darf man nicht stimmen. own_auto: Es ist ein Ersatz-Bluff.
func show_options(file_name: String, texts: Array, own: int, own_auto: bool, can_vote: bool) -> void:
	_show_page(_vote_page)
	_own = own
	_can_vote = can_vote
	var kind := Art.kind_of(file_name)
	_small_icon.painter = func(node: CanvasItem, area: Vector2, _t: float) -> void: Art.icon(node, kind, Rect2(Vector2.ZERO, area))
	_small_icon.queue_redraw()
	_small_name.text = file_name
	_fit(_small_name, 24, 14, false)
	_build_cards(texts)
	for i in _cards.size():
		var card := _cards[i]
		card.disabled = not can_vote or i == own
		card.mouse_default_cursor_shape = Control.CURSOR_ARROW if card.disabled else Control.CURSOR_POINTING_HAND
		if not card.disabled:
			MenuPad.reach(card)
		_paint(card, PAPER if i != own else Color(0.86, 0.83, 0.92), BAR if can_vote and i != own else PAPER.darkened(0.25), 2)
		if i == own:
			_note(card, "Dein Ersatz-Bluff" if own_auto else "Dein Bluff", FADED)
	# Fürs Steuerkreuz ein eigenes Fenster, aber nur, solange es etwas zu wählen gibt
	_grid.visible = true
	if can_vote:
		MenuPad.window(_grid, func() -> void: pass)
	else:
		_leave_pad()


## Eigene Stimme steht fest.
func mark_vote(option: int) -> void:
	_can_vote = false
	for i in _cards.size():
		_cards[i].disabled = true
		_cards[i].mouse_default_cursor_shape = Control.CURSOR_ARROW
		if i == option:
			_paint(_cards[i], Color(1.0, 0.93, 0.68), PartyTheme.GOLD.darkened(0.15), 5)
			_note(_cards[i], "Deine Wahl", INK)
	_leave_pad()


## Erster Teil der Auflösung: Auf jeder Karte erscheinen nacheinander die Farben derer, die dafür gestimmt haben.
## voters: je Karte die Farben.
func show_voters(voters: Array, delay: float, step: float) -> void:
	_can_vote = false
	_leave_pad()
	var number := 0
	for i in _cards.size():
		_cards[i].disabled = true
		var dots: Drawing = _cards[i].get_node("Dots")
		var born: Array = []
		for color: Color in voters[i]:
			born.append([color, delay + number * step])
			number += 1
		# Der Name daneben bekommt den Rest der Zeile
		var note: Label = _cards[i].get_node("Note")
		note.custom_minimum_size.x = dots.size.x - born.size() * 13.5 - 4.0
		note.size.x = note.custom_minimum_size.x
		dots.painter = _draw_dots.bind(born)
		dots.moving = true
		dots.time = 0.0


## Zweiter Teil: die Wahrheit wird grün, die Bluffs bekommen ihre Autoren. authors: je Karte der Text der untersten Zeile,
## colors: je Karte die Farbe dazu.
func show_reveal(truth: int, authors: Array, colors: Array) -> void:
	for i in _cards.size():
		var card := _cards[i]
		if i == truth:
			_paint(card, Color(0.8, 1.0, 0.82), RIGHT, 6)
			_pop_in(card, 1.12)
			PartyTheme.burst(card, card.size / 2.0, card.size / 2.0, HudKit.GREEN, 36)
		else:
			_paint(card, PAPER.darkened(0.1), colors[i], 3)
			card.modulate = Color(0.85, 0.83, 0.9)
		_note(card, authors[i], RIGHT.darkened(0.25) if i == truth else INK)


## Dritter Teil: Die Datei öffnet sich.
func open_file(file_name: String, art: String, truth: String) -> void:
	var kind := Art.kind_of(file_name)
	_window_title.text = file_name
	_content.painter = func(node: CanvasItem, area: Vector2, t: float) -> void: Art.content(node, kind, art, area, t)
	_content.time = 0.0
	_truth.text = truth
	_fit(_truth, 28, 16, true)
	_window.visible = true
	# Wächst aus dem kleinen Symbol oben heraus
	_window.pivot_offset = Vector2(_window.size.x * 0.5, 0)
	_window.scale = Vector2.ONE * 0.08
	_window.modulate.a = 0.0
	var tween := _window.create_tween().set_parallel()
	tween.tween_property(_window, "scale", Vector2.ONE, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_window, "modulate:a", 1.0, 0.12)


func is_file_open() -> bool:
	return _window.visible


## entries: [Name, Punkte, Farbe, ist man selbst, Spieler-ID], schon sortiert.
func set_scores(entries: Array) -> void:
	var rows: Array = []
	for i in entries.size():
		var entry: Array = entries[i]
		rows.append({ "id": entry[4], "name": entry[0], "value": entry[1], "color": entry[2], "own": entry[3],
				"place": rows[i - 1]["place"] if i > 0 and entries[i - 1][1] == entry[1] else i + 1 })
	_board.set_rows(rows)


# --- Aufbau ------------------------------------------------------------------------------------------

func _build_taskbar() -> void:
	var area := Desk.SCREEN.size
	var bar := _panel(_screen, Rect2(0, area.y - TASKBAR, area.x, TASKBAR), Color(0.13, 0.09, 0.22, 0.96), Color.TRANSPARENT, 0, 0)
	_place(bar, Drawing.new(func(node: CanvasItem, _s: Vector2, _t: float) -> void:
		for i in 4:
			node.draw_rect(Rect2(12 + (i % 2) * 11, 9 + (i / 2) * 11, 9, 9), [HudKit.RED, HudKit.GREEN, PartyTheme.VIOLET, PartyTheme.GOLD][i])), Rect2(0, 0, 44, TASKBAR))
	_round = _label(bar, Rect2(46, 0, 250, TASKBAR), 16, PartyTheme.GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	_status = _label(bar, Rect2(304, 0, area.x - 304 - 104, TASKBAR), 18, Color.WHITE)
	_time = _label(bar, Rect2(area.x - 100, 0, 88, TASKBAR), 22, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)


func _build_file_page() -> void:
	_file_page = _holder(_screen, MAIN)
	# Was sonst noch auf dem Schreibtisch liegt
	var extras := [[&"bin", "Papierkorb"], [&"folder", "Neuer Ordner"], [&"folder", "Neuer Ordner (2)"], [&"folder", "Wichtig (leer)"]] # loc
	for i in extras.size():
		var at := Vector2(0.0 if i < 2 else MAIN.size.x - 116.0, 2.0 + 88.0 * (i % 2))
		var kind: StringName = extras[i][0]
		_place(_file_page, Drawing.new(func(node: CanvasItem, area: Vector2, _t: float) -> void: Art.icon(node, kind, Rect2(Vector2.ZERO, area))),
				Rect2(at + Vector2(34, 0), Vector2(48, 48)))
		_label(_file_page, Rect2(at + Vector2(0, 50), Vector2(116, 20)), 13, Color.WHITE).text = extras[i][1]
	_file_icon = _place(_file_page, Drawing.new(), Rect2(MAIN.size.x / 2.0 - 55, 0, 110, 112))
	var chosen := _panel(_file_page, Rect2(120, 116, MAIN.size.x - 240, 46), Color(0.3, 0.42, 0.9, 0.85), Color(1, 1, 1, 0.7), 2, 8)
	_file_name = _label(chosen, Rect2(8, 0, MAIN.size.x - 256, 46), 32, Color.WHITE)
	Loc.raw(_file_name)
	_question = _label(_file_page, Rect2(0, 163, MAIN.size.x, 34), 22, PartyTheme.GOLD.lightened(0.3))
	_question.add_theme_color_override("font_outline_color", INK)
	_question.add_theme_constant_override("outline_size", 6)
	_editor = _make_window(_file_page, Rect2(109, 200, 680, 180))
	_title_of(_editor).text = "Neue Erklärung"
	_field = LineEdit.new()
	_field.max_length = Rules.TEXT_MAX
	_field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_field.placeholder_text = "Deine Erklärung eintippen + Enter"
	_field.add_theme_font_size_override("font_size", 22)
	for state: String in ["normal", "read_only"]:
		_field.add_theme_stylebox_override(state, PartyTheme.box(Color.WHITE, BAR, 2, 8, 10, 5))
	_field.add_theme_color_override("font_color", INK)
	_field.add_theme_color_override("font_placeholder_color", Color(FADED, 0.8))
	_field.add_theme_color_override("caret_color", BAR)
	_field.text_submitted.connect(_on_submit)
	_field.text_changed.connect(func(text: String) -> void: _count.text = "%d / %d" % [text.length(), Rules.TEXT_MAX])
	_place(_editor, _field, Rect2(16, 44, 648, 50))
	_own_text = _label(_editor, Rect2(16, 38, 648, 68), 24, INK)
	Loc.raw(_own_text)
	_count = _label(_editor, Rect2(564, 96, 100, 20), 14, FADED, HORIZONTAL_ALIGNMENT_RIGHT)
	Loc.raw(_count)
	_hint = _label(_editor, Rect2(16, 114, 648, 60), 18, FADED.darkened(0.25))
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _build_vote_page() -> void:
	_vote_page = _holder(_screen, MAIN)
	var head := _panel(_vote_page, Rect2(0, 0, MAIN.size.x, 42), Color(0.3, 0.42, 0.9, 0.85), Color(1, 1, 1, 0.7), 2, 8)
	_small_icon = _place(head, Drawing.new(), Rect2(10, 4, 34, 34))
	_small_name = _label(head, Rect2(52, 0, MAIN.size.x - 104, 42), 24, Color.WHITE)
	Loc.raw(_small_name)
	_grid = _holder(_vote_page, Rect2(0, GRID_TOP, MAIN.size.x, MAIN.size.y - GRID_TOP))


func _build_window() -> void:
	_window = _make_window(_screen, Rect2(MAIN.position + Vector2(59, 0), Vector2(780, MAIN.size.y)))
	_window_title = _title_of(_window)
	Loc.raw(_window_title)
	_content = Drawing.new(Callable(), true)
	_content.clip_contents = true
	_place(_window, _content, Rect2(10, 36, 760, 234))
	_truth_line = _label(_window, Rect2(10, 273, 760, 26), 17, FADED)
	_truth_line.text = "Das steckt wirklich dahinter:"
	_truth = _label(_window, Rect2(14, 299, 752, 76), 28, INK)
	Loc.raw(_truth)


func _build_message() -> void:
	_message_page = _make_window(_screen, Rect2(MAIN.position + Vector2(149, 110), Vector2(600, 170)))
	_title_of(_message_page).text = "Hinweis"
	_message = _label(_message_page, Rect2(16, 40, 568, 60), 26, INK)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub = _label(_message_page, Rect2(16, 100, 568, 58), 18, FADED)
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


## Karten im Raster, bis sechs in zwei Spalten, darüber in drei. Eine unvollständige letzte Reihe steht in der Mitte.
func _build_cards(texts: Array) -> void:
	for card in _cards:
		card.queue_free()
		_grid.remove_child(card)
	_cards.clear()
	var columns := 2 if texts.size() <= 6 else 3
	var rows := ceili(texts.size() / float(columns))
	var high := minf(CARD_MAX, (_grid.size.y - GAP * (rows - 1)) / rows)
	var wide := (_grid.size.x - GAP * (columns - 1)) / columns
	var top := (_grid.size.y - rows * high - (rows - 1) * GAP) / 2.0
	for i in texts.size():
		var row := i / columns
		var in_row := mini(columns, texts.size() - row * columns)
		var left := (_grid.size.x - in_row * wide - (in_row - 1) * GAP) / 2.0
		var card := _make_card(texts[i], Vector2(wide, high))
		_grid.add_child(card)
		card.position = Vector2(left + (i % columns) * (wide + GAP), top + row * (high + GAP))
		card.pressed.connect(_on_card.bind(i))
		_cards.append(card)
	for i in _cards.size():
		_pop_in(_cards[i], 0.7, 0.25 + 0.04 * i)


func _make_card(text: String, area: Vector2) -> Button:
	var card := Button.new()
	card.focus_mode = Control.FOCUS_NONE
	card.custom_minimum_size = area
	card.size = area
	var label := _label(card, Rect2(10, 3, area.x - 20, area.y - NOTE - 7), 20, INK)
	label.name = "Text"
	Loc.raw(label)
	label.text = text
	_fit(label, 21, 9, true)
	label.custom_minimum_size.y = area.y - 6.0 # ohne unterste Zeile steht der Text in der Mitte der ganzen Karte
	label.size.y = area.y - 6.0
	var note := _label(card, Rect2(10, area.y - NOTE - 4, area.x - 20, NOTE), 12, FADED, HORIZONTAL_ALIGNMENT_LEFT)
	note.name = "Note"
	note.clip_text = true
	note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var dots := Drawing.new()
	dots.name = "Dots"
	_place(card, dots, Rect2(10, area.y - NOTE - 4, area.x - 20, NOTE))
	return card


static func _draw_dots(node: CanvasItem, area: Vector2, time: float, born: Array) -> void:
	for i in born.size():
		var pop := clampf((time - born[i][1]) / 0.2, 0.0, 1.0)
		if pop > 0.0:
			var at := Vector2(area.x - 7.0 - (born.size() - 1 - i) * 13.5, area.y / 2.0)
			var r := 6.0 * (pop + 0.5 * sin(pop * PI))
			node.draw_circle(at, r + 1.0, INK)
			node.draw_circle(at, r - 0.5, born[i][0])


func _note(card: Button, text: String, color: Color) -> void:
	var note: Label = card.get_node("Note")
	note.text = text
	var label: Label = card.get_node("Text")
	label.custom_minimum_size.y = card.size.y - NOTE - 7.0
	label.size.y = label.custom_minimum_size.y
	note.add_theme_color_override("font_color", color)


func _paint(card: Button, fill: Color, border: Color, width: int) -> void:
	for state: String in ["normal", "disabled"]:
		card.add_theme_stylebox_override(state, PartyTheme.box(fill, border, width, 10))
	card.add_theme_stylebox_override("hover", PartyTheme.box(Color.WHITE, PartyTheme.GOLD, 4, 10))
	card.add_theme_stylebox_override("pressed", PartyTheme.box(Color(1.0, 0.93, 0.68), PartyTheme.GOLD, 4, 10))
	card.add_theme_stylebox_override("focus", PartyTheme.box(Color.TRANSPARENT, PartyTheme.GOLD, 4, 10))


func _on_submit(text: String) -> void:
	var clean := Rules.clean(text)
	if clean != "" and _field.editable:
		text_submitted.emit(clean)


func _on_card(option: int) -> void:
	if _can_vote and option != _own:
		mark_vote(option)
		option_pressed.emit(option)


func _show_page(page: Control) -> void:
	for other: Control in [_file_page, _vote_page, _message_page, _window]:
		other.visible = other == page
	if page != _file_page:
		stop_typing()
	if page != _vote_page:
		_leave_pad()


## Das Steuerkreuz hat hier nichts mehr zu wählen.
func _leave_pad() -> void:
	_grid.remove_from_group(MenuPad.WINDOW)
	for card in _cards:
		card.remove_from_group(MenuPad.REACH)
		card.release_focus()
		card.focus_mode = Control.FOCUS_NONE


# --- Bausteine -----------------------------------------------------------------------------------------

func _pop_in(node: Control, from := 0.6, time := 0.35) -> void:
	PartyTheme.pop(node, from, time)


## Größte Schrift, mit der der Text in sein Feld passt; lines: darf umbrechen.
func _fit(label: Label, biggest: int, smallest: int, lines: bool) -> void:
	var font := label.get_theme_font("font")
	var text := label.atr(label.text)
	var room := label.custom_minimum_size
	var font_size := biggest
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if lines else TextServer.AUTOWRAP_OFF
	while font_size > smallest:
		var need := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, room.x, font_size, -1, BREAKS) if lines \
				else font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		if need.x <= room.x + 0.5 and need.y <= room.y:
			break
		font_size -= 1
	label.add_theme_font_size_override("font_size", font_size)


func _make_window(parent: Control, area: Rect2) -> Panel:
	var window := _panel(parent, area, PAPER, INK, 2, 10)
	var style: StyleBoxFlat = window.get_theme_stylebox("panel")
	style.shadow_color = Color(0, 0, 0, 0.4)
	style.shadow_size = 10
	style.shadow_offset = Vector2(0, 5)
	var bar := _panel(window, Rect2(2, 2, area.size.x - 4, 28), BAR, Color.TRANSPARENT, 0, 0)
	(bar.get_theme_stylebox("panel") as StyleBoxFlat).corner_radius_top_left = 8
	(bar.get_theme_stylebox("panel") as StyleBoxFlat).corner_radius_top_right = 8
	bar.name = "Bar"
	var title := _label(bar, Rect2(12, 0, area.size.x - 100, 28), 15, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	title.name = "Title"
	_place(bar, Drawing.new(func(node: CanvasItem, _s: Vector2, _t: float) -> void:
		for i in 3:
			node.draw_circle(Vector2(12 + i * 20, 14), 6.5, [PartyTheme.GOLD, HudKit.GREEN, HudKit.RED][i])), Rect2(area.size.x - 72, 0, 66, 28))
	return window


func _title_of(window: Control) -> Label:
	return window.get_node("Bar/Title")


func _panel(parent: Control, area: Rect2, fill: Color, border: Color, width: int, radius: int) -> Panel:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", PartyTheme.box(fill, border, width, radius))
	return _place(parent, panel, area)


func _label(parent: Control, area: Rect2, font_size: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_constant_override("line_spacing", 0)
	return _place(parent, label, area)


func _holder(parent: Control, area: Rect2) -> Control:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return _place(parent, holder, area)


func _place(parent: Control, node: Control, area: Rect2) -> Control:
	node.custom_minimum_size = area.size
	parent.add_child(node)
	node.position = area.position
	node.size = area.size
	return node
