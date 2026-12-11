extends Control
## Oberfläche von Mongo-Date im Stil einer Visual Novel: unten ein Textfeld mit Namensschild
## und vier Antworten, oben Fortschritt und Zeit, rechts die Herzen aller Spieler.
## Wird komplett per Code aufgebaut.

## Der lokale Spieler hat die k-te angezeigte Antwort gewählt.
signal choice_made(index: int)

const BUTTON_COLOR := Color(0.32, 0.12, 0.26)
const CHOSEN_COLOR := Color(0.85, 0.3, 0.55)
const PANEL_COLOR := Color(0.1, 0.05, 0.1, 0.9)
const BORDER_COLOR := Color(1.0, 0.55, 0.75)
const POINT_TEXTS: Array[String] = ["Autsch.", "Na ja …", "Ganz charmant!", "Herzklopfen!"]
const POINT_COLORS: Array[Color] = [
	Color(0.65, 0.68, 0.75), Color(1.0, 0.85, 0.55), Color(1.0, 0.6, 0.75), Color(1.0, 0.35, 0.55),
]

var _info: Label
var _time_bar: ProgressBar
var _scores: Label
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
	top.anchor_left = 0.5
	top.anchor_right = 0.5
	top.offset_left = -300
	top.offset_right = 300
	top.offset_top = 12
	top.add_theme_constant_override("separation", 6)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	_info = _label(22, Color(1.0, 0.85, 0.92))
	top.add_child(_info)
	_time_bar = ProgressBar.new()
	_time_bar.show_percentage = false
	_time_bar.custom_minimum_size = Vector2(600, 10)
	_time_bar.max_value = 1.0
	_time_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.45, 0.65)
	fill.set_corner_radius_all(5)
	_time_bar.add_theme_stylebox_override("fill", fill)
	top.add_child(_time_bar)

	# Rechts oben: Herzen aller Spieler
	var score_panel := PanelContainer.new()
	score_panel.add_theme_stylebox_override("panel", _box(Color(0.1, 0.05, 0.1, 0.7), Color(1, 0.55, 0.75, 0.6), 10))
	score_panel.anchor_left = 1.0
	score_panel.anchor_right = 1.0
	score_panel.offset_right = -12
	score_panel.offset_top = 12
	score_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	score_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(score_panel)
	_scores = _label(18, Color(1, 0.9, 0.95))
	_scores.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	score_panel.add_child(_scores)

	# Mitte: großer Text (Sieger)
	_big = _label(40, Color(1.0, 0.85, 0.4))
	_big.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_big.anchor_left = 0.0
	_big.anchor_right = 1.0
	_big.offset_top = 90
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
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_row.add_child(_name)
	_title = _label(18, Color(0.85, 0.75, 0.85))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title.size_flags_vertical = Control.SIZE_SHRINK_END
	name_row.add_child(_title)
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
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_on_button.bind(i))
		_choices.add_child(button)
		_buttons.append(button)
	_feedback = _label(26, Color.WHITE)
	_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_feedback.custom_minimum_size = Vector2(0, 34)
	column.add_child(_feedback)
	_set_buttons_visible(false)


## Wer spricht: Name in der Farbe der Figur, darunter klein, was sie ist.
func set_speaker(speaker: String, title: String, color: Color) -> void:
	_name.text = speaker
	_name.add_theme_color_override("font_color", color.lightened(0.2))
	_title.text = title


func set_info(text: String) -> void:
	_info.text = text


func set_time(left: float, total: float) -> void:
	_time_bar.visible = total > 0.0
	_time_bar.value = clampf(left / total, 0.0, 1.0) if total > 0.0 else 0.0


func set_scores(text: String) -> void:
	_scores.text = text


## Ein Satz der Figur ohne Antworten (Begrüßung, Abschied).
func show_line(text: String, feedback := "", feedback_color := Color.WHITE) -> void:
	_text.text = text
	_set_buttons_visible(false)
	_locked = true
	_feedback.text = feedback
	_feedback.add_theme_color_override("font_color", feedback_color)


## Neue Frage. can_answer = false: nur zuschauen (andere Figur oder kein Teilnehmer).
func show_question(text: String, answers: Array, can_answer: bool, note: String) -> void:
	_text.text = text
	_set_buttons_visible(true)
	for i in _buttons.size():
		var button := _buttons[i]
		button.text = answers[i] if i < answers.size() else ""
		button.disabled = not can_answer
		_style_button(button, BUTTON_COLOR)
	_locked = not can_answer
	_feedback.text = note
	_feedback.add_theme_color_override("font_color", Color(0.85, 0.75, 0.85))


## Eigene Wahl ist eingeloggt: Knopf hervorheben, die anderen sperren.
func mark_chosen(index: int) -> void:
	_locked = true
	for i in _buttons.size():
		_buttons[i].disabled = true
		_style_button(_buttons[i], CHOSEN_COLOR if i == index else BUTTON_COLOR.darkened(0.3))
	if index >= 0:
		_feedback.text = "Eingeloggt. Mal sehen, was sie dazu sagt …"
		_feedback.add_theme_color_override("font_color", Color(0.85, 0.75, 0.85))


## Reaktion der Figur auf die Antwort (index -1 = keine Antwort).
func show_reaction(text: String, points: int, index: int) -> void:
	_text.text = text
	mark_chosen(index)
	points = clampi(points, 0, 3)
	var hearts := "♥".repeat(points) if points > 0 else "♡"
	_feedback.text = "%s  +%d %s" % [POINT_TEXTS[points], points, hearts]
	_feedback.add_theme_color_override("font_color", POINT_COLORS[points])


func show_big(text: String) -> void:
	_big.text = text
	_big.visible = text != ""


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
		button.add_theme_stylebox_override(state, _box(c, color.lightened(0.35), 10))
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
