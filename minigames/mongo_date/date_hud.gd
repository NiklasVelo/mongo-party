extends Control
## Oberfläche von Mongo Date im Stil einer Visual Novel: unten ein Textfeld mit Namensschild
## und vier Antworten, oben Fortschritt und Zeit, rechts die Herzen aller Spieler.
## Wird komplett per Code aufgebaut.

## Der lokale Spieler hat die k-te angezeigte Antwort gewählt.
signal choice_made(index: int)

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")

const BUTTON_COLOR := Color(0.27, 0.13, 0.32)
const CHOSEN_COLOR := Color(0.85, 0.3, 0.55)
const PANEL_COLOR := Color(0.12, 0.06, 0.18, 0.94)
const BORDER_COLOR := Color(1.0, 0.55, 0.75)
const POINT_COLORS: Array[Color] = [
	Color(0.65, 0.68, 0.75), Color(1.0, 0.85, 0.55), Color(1.0, 0.6, 0.75), Color(1.0, 0.35, 0.55),
]

## Platz links und rechts der Siegerzeile, damit sie nicht unter die Herzen aller Spieler läuft
const BIG_MARGIN := 280.0

var _info: Label
var _time_bar: ProgressBar
var _board: HudKit.Board
var _hearts: HeartRow
var _name_box: StyleBoxFlat
var _typing: Tween
var _dialog: PanelContainer
var _name: Label
var _title: Label
var _text: Label
var _choices: GridContainer
var _buttons: Array[Button] = []
var _feedback: Label
var _big: Label

var _locked := true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Oben: Fortschritt und Zeitbalken
	var top := VBoxContainer.new()
	# Links, damit das Namensschild des Dates in der Mitte frei bleibt
	top.offset_left = 20
	top.offset_right = 420
	top.offset_top = HudKit.BELOW_ROUND
	top.add_theme_constant_override("separation", 6)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	_info = PartyTheme.title("", 22, Color(1.0, 0.85, 0.92))
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_info)
	_time_bar = ProgressBar.new()
	_time_bar.show_percentage = false
	_time_bar.custom_minimum_size = Vector2(400, 14)
	_time_bar.max_value = 1.0
	_time_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.45, 0.65)
	fill.set_corner_radius_all(7)
	_time_bar.add_theme_stylebox_override("fill", fill)
	_time_bar.add_theme_stylebox_override("background", HudKit.Draw.flat(Color(PartyTheme.INK, 0.8), 7, Color(1, 1, 1, 0.35), 2))
	top.add_child(_time_bar)

	# Rechts oben: Herzen aller Spieler
	var kit := HudKit.make(self)
	_board = HudKit.Board.new()
	_board.title = "Herzen"
	_board.width = 250.0
	_board.row_height = 28.0
	_board.max_height = 370.0 # über dem Textfeld bleiben
	kit.add(_board, HudKit.TOP_RIGHT)

	# Mitte: großer Text (Sieger)
	_big = _label(40, Color(1.0, 0.85, 0.4))
	PartyTheme.make_title(_big, 40)
	_big.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_big.anchor_left = 0.0
	_big.anchor_right = 1.0
	_big.offset_left = BIG_MARGIN
	_big.offset_right = -BIG_MARGIN
	_big.offset_top = 90
	_big.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_big.add_theme_constant_override("outline_size", 12)
	_big.add_theme_color_override("font_outline_color", Color(0.2, 0.0, 0.1))
	_big.visible = false
	add_child(_big)

	# Unten: Textfeld der Visual Novel
	_dialog = PanelContainer.new()
	_dialog.add_theme_stylebox_override("panel", _box(PANEL_COLOR, BORDER_COLOR, 16))
	_dialog.anchor_left = 0.5
	_dialog.anchor_right = 0.5
	_dialog.anchor_top = 1.0
	_dialog.anchor_bottom = 1.0
	_dialog.offset_left = -560
	_dialog.offset_right = 560
	_dialog.offset_bottom = -14
	_dialog.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_dialog.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_dialog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dialog)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialog.add_child(column)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 12)
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(name_row)
	_name = _label(28, Color.WHITE)
	PartyTheme.make_title(_name, 26, Color.WHITE)
	_name_box = HudKit.Draw.flat(Color.WHITE, 10).duplicate() as StyleBoxFlat
	_name_box.content_margin_left = 14
	_name_box.content_margin_right = 14
	_name.add_theme_stylebox_override("normal", _name_box)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_row.add_child(_name)
	_title = _label(18, Color(0.85, 0.75, 0.85))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title.size_flags_vertical = Control.SIZE_SHRINK_END
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(_title)
	_hearts = HeartRow.new()
	_hearts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_row.add_child(_hearts)
	_text = _label(24, Color.WHITE)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(1080, 64)
	column.add_child(_text)
	_choices = GridContainer.new()
	_choices.columns = 2
	_choices.add_theme_constant_override("h_separation", 10)
	_choices.add_theme_constant_override("v_separation", 8)
	column.add_child(_choices)
	for i in 4:
		var button := Button.new()
		button.custom_minimum_size = Vector2(535, 58)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.add_theme_font_size_override("font_size", 19)
		MenuPad.reach(button)
		button.pressed.connect(_on_button.bind(i))
		_choices.add_child(button)
		_buttons.append(button)
	# Date-Texte kommen schon in der richtigen Sprache an, Godot darf sie nicht noch einmal übersetzen
	for shown: Control in [_name, _title, _text, _choices]:
		Loc.raw(shown)
	_feedback = _label(26, Color.WHITE)
	_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_feedback.custom_minimum_size = Vector2(0, 34)
	column.add_child(_feedback)
	_set_buttons_visible(false)


## Wer spricht: Name in der Farbe der Figur, darunter klein, was sie ist.
func set_speaker(speaker: String, title: String, color: Color) -> void:
	_name.text = speaker
	_name_box.bg_color = color.darkened(0.25)
	_name.visible = speaker != ""
	_title.text = title


func set_info(text: String) -> void:
	_info.text = text


func set_time(left: float, total: float) -> void:
	_time_bar.visible = total > 0.0
	_time_bar.value = clampf(left / total, 0.0, 1.0) if total > 0.0 else 0.0


## Fertige Zeilen für HudKit.Board, schon sortiert.
func set_scores(rows: Array) -> void:
	_board.set_rows(rows)


## Ein Satz der Figur ohne Antworten (Begrüßung, Abschied).
func show_line(text: String, feedback := "", feedback_color := Color.WHITE) -> void:
	_say(text)
	_hearts.show_points(-1)
	_set_buttons_visible(false)
	_locked = true
	PadPlay.offer(_choices, false)
	_feedback.text = feedback
	_feedback.add_theme_color_override("font_color", feedback_color)


## Neue Frage. can_answer = false: nur zuschauen (andere Figur oder kein Teilnehmer).
func show_question(text: String, answers: Array, can_answer: bool, note: String) -> void:
	_say(text)
	_hearts.show_points(-1)
	_set_buttons_visible(true)
	for i in _buttons.size():
		var button := _buttons[i]
		button.text = answers[i] if i < answers.size() else ""
		button.disabled = not can_answer
		_style_button(button, BUTTON_COLOR)
	_locked = not can_answer
	PadPlay.offer(_choices, can_answer)
	set_note(note)


## Hinweis unter den Antworten, solange noch keine gewählt ist.
func set_note(note: String) -> void:
	_feedback.text = note
	_feedback.add_theme_color_override("font_color", Color(0.85, 0.75, 0.85))


## Eigene Wahl ist eingeloggt: Knopf hervorheben, die anderen sperren.
func mark_chosen(index: int) -> void:
	_locked = true
	PadPlay.offer(_choices, false)
	for i in _buttons.size():
		_buttons[i].disabled = true
		_style_button(_buttons[i], CHOSEN_COLOR if i == index else BUTTON_COLOR.darkened(0.3))
	if index >= 0:
		_feedback.text = "Eingeloggt. Mal sehen, was sie dazu sagt …"
		_feedback.add_theme_color_override("font_color", Color(0.85, 0.75, 0.85))


## Reaktion der Figur auf die Antwort (index -1 = keine Antwort).
func show_reaction(text: String, points: int, index: int) -> void:
	_say(text)
	mark_chosen(index)
	points = clampi(points, 0, 3)
	_hearts.show_points(points)
	if index >= 0: # der gewählte Knopf zeigt, wie gut die Antwort war
		_style_button(_buttons[index], [Color(0.4, 0.42, 0.52), Color(0.72, 0.5, 0.2), Color(0.85, 0.35, 0.6), Color(0.95, 0.22, 0.42)][points])
	var hearts := "♥".repeat(points) if points > 0 else "♡"
	_feedback.text = "%s  +%d %s" % [[Loc.t("Autsch."), Loc.t("Na ja …"), Loc.t("Ganz charmant!"), Loc.t("Herzklopfen!")][points], points, hearts]
	_feedback.add_theme_color_override("font_color", POINT_COLORS[points])


func show_big(text: String) -> void:
	_big.text = text
	_big.add_theme_font_size_override("font_size", 40 if text.length() <= 120 else 26) # viele teilen sich den Sieg
	_big.visible = text != ""
	if _big.visible:
		PartyTheme.pop(_big, 0.4, 0.5)


## Der Satz erscheint wie gesprochen, Zeichen für Zeichen (der Text steht sofort ganz im Feld).
func _say(text: String) -> void:
	if text == _text.text:
		return
	_text.text = text
	if _typing:
		_typing.kill()
	_text.visible_ratio = 0.0
	_typing = create_tween()
	_typing.tween_property(_text, "visible_ratio", 1.0, clampf(text.length() / 90.0, 0.25, 1.4))


func dialog_rect() -> Rect2:
	return _dialog.get_global_rect()


func button(index: int) -> Button:
	return _buttons[index]


func dialog_text() -> String:
	return _text.text


func feedback_text() -> String:
	return _feedback.text


func is_locked() -> bool:
	return _locked


func _on_button(index: int) -> void:
	if _locked:
		return
	choice_made.emit(index)


func _set_buttons_visible(value: bool) -> void:
	_choices.visible = value


func _style_button(button: Button, color: Color) -> void:
	for state in ["normal", "hover", "pressed", "disabled"]:
		var c := color
		if state == "hover":
			c = color.lightened(0.15)
		elif state == "pressed":
			c = color.lightened(0.3)
		button.add_theme_stylebox_override(state, _box(c, PartyTheme.GOLD if state == "hover" else color.lightened(0.35), 14))
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.85))
	button.add_theme_color_override("font_hover_color", Color.WHITE)


func _label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 6)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _box(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	return box


## Drei Herzen im Textfeld: füllen sich nacheinander nach den Punkten der Antwort.
class HeartRow extends HudKit.Widget:
	var _points := -1
	var _time := 0.0

	func _init() -> void:
		super()
		custom_minimum_size = Vector2(132, 34)

	func show_points(points: int) -> void:
		if points == _points:
			return
		_points = points
		_time = 0.0
		touch()

	func _tick(delta: float) -> bool:
		if _points < 0 or _time > 1.6:
			return false
		_time += delta
		return true

	func _draw() -> void:
		if _points < 0:
			return
		for i in 3:
			var at := Vector2(24 + i * 42, size.y / 2.0)
			HudKit.Draw.symbol(self, &"heart", at, 13.0, Color(0.36, 0.28, 0.44))
			var k := clampf((_time - 0.15 - i * 0.22) / 0.3, 0.0, 1.0)
			if i < _points and k > 0.0:
				HudKit.Draw.symbol(self, &"heart", at, 14.0 * (k + sin(k * PI) * 0.6), Color(1.0, 0.3, 0.48))
