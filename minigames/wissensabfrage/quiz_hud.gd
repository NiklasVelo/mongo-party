class_name QuizHud
extends Control
## Oberfläche der Wissensabfrage: Frage, Zeitbalken, 4 Antwort-Knöpfe oder
## Schieberegler, Auflösung und Punktestand. Wird komplett per Code aufgebaut.

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const QuestionBank := preload("res://minigames/wissensabfrage/question_bank.gd")

## Der lokale Spieler hat geantwortet (Index 0-3 oder geschätzte Zahl).
signal answer_submitted(value: float)

## Regler am Controller: ein Druck, und um so viel wächst der Schritt mit jeder Wiederholung beim Halten
const PAD_STEP := 0.002
const PAD_GROWTH := 1.3
const PAD_STEP_MAX := 0.05

const LETTERS: Array[String] = ["A", "B", "C", "D"]
const CHOICE_COLORS: Array[Color] = [
	Color(0.82, 0.3, 0.3), Color(0.28, 0.5, 0.88), Color(0.88, 0.66, 0.18), Color(0.3, 0.68, 0.36),
]

var _info: Label
var _time_bar: ProgressBar
var _time_fill: StyleBoxFlat
var _scores: Label
var _question_panel: PanelContainer
var _question: Label
var _choice_grid: GridContainer
var _choice_buttons: Array[Button] = []
var _estimate_box: VBoxContainer
var _slider: HSlider
var _value_label: Label
var _min_label: Label
var _max_label: Label
var _lock_button: Button
var _status: Label
var _big: Label
var _guess_list: GridContainer
var _bottom: VBoxContainer
var _pad_steps := 0 # Wiederholungen, seit die Richtung gehalten wird

var _q: Dictionary = {}
## Keine Eingabe mehr möglich (eingeloggt, raus oder Auflösung).
var _locked := false
## Selbst eine Antwort eingeloggt.
var _own_locked := false
## Hinweis für Zuschauer/Ausgeschiedene.
var _note := ""
var _answered_count := 0
var _answered_of := 0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Oben: Fragennummer, Zeitbalken, Punktestand
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.position = Vector2(-450, 12)
	top.custom_minimum_size = Vector2(900, 0)
	top.add_theme_constant_override("separation", 8)
	add_child(top)
	_info = _label(20, Color(0.85, 0.9, 1.0))
	_info.add_theme_stylebox_override("normal", _chip())
	_info.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	top.add_child(_info)
	_time_bar = ProgressBar.new()
	_time_bar.show_percentage = false
	_time_bar.custom_minimum_size = Vector2(900, 14)
	_time_fill = PartyTheme.box(PartyTheme.GOLD, PartyTheme.GOLD.lightened(0.4), 1, 7)
	_time_bar.add_theme_stylebox_override("fill", _time_fill)
	_time_bar.add_theme_stylebox_override("background", PartyTheme.box(PartyTheme.NIGHT, PartyTheme.VIOLET.darkened(0.3), 1, 7))
	_time_bar.max_value = 1.0
	top.add_child(_time_bar)
	_question_panel = PanelContainer.new()
	_question_panel.add_theme_stylebox_override("panel", _box(PartyTheme.NIGHT, PartyTheme.VIOLET, 14))
	top.add_child(_question_panel)
	PartyTheme.glow(_question_panel, PartyTheme.VIOLET, 0.35)
	_question = _label(30, Color.WHITE)
	_question.add_theme_font_override("font", PartyTheme.TitleFont)
	_question.add_theme_color_override("font_outline_color", PartyTheme.INK)
	_question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_question.custom_minimum_size = Vector2(860, 0)
	_question_panel.add_child(_question)

	_scores = _label(19, Color(1, 0.9, 0.6))
	_scores.add_theme_stylebox_override("normal", _box(PartyTheme.NIGHT, PartyTheme.VIOLET.darkened(0.2), 10))
	_scores.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_scores.position = Vector2(-16, 176) # unter der Frage, die oben fast die ganze Breite braucht
	_scores.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_scores.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_scores)

	# Mitte: großer Text (Lösung / Sieger) und Liste der Schätzungen
	var middle := VBoxContainer.new()
	middle.set_anchors_preset(Control.PRESET_CENTER)
	middle.position = Vector2(-400, -110)
	middle.custom_minimum_size = Vector2(800, 0)
	middle.add_theme_constant_override("separation", 6)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(middle)
	_big = _label(40, Color.WHITE)
	PartyTheme.make_title(_big, 46)
	_big.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	middle.add_child(_big)
	_guess_list = GridContainer.new()
	_guess_list.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_guess_list.add_theme_constant_override("h_separation", 48)
	middle.add_child(_guess_list)

	# Unten: Antworten
	var bottom := VBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	# Wird es höher (viele Namen unter den Antworten), wächst es nach oben
	bottom.custom_minimum_size = Vector2(900, 203)
	bottom.offset_left = -450
	bottom.offset_right = 450
	bottom.offset_top = -230
	bottom.offset_bottom = -27
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.add_theme_constant_override("separation", 10)
	add_child(bottom)
	_bottom = bottom
	_status = _label(22, Color(0.9, 0.9, 0.9))
	_status.add_theme_stylebox_override("normal", _chip())
	_status.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bottom.add_child(_status)

	_choice_grid = GridContainer.new()
	_choice_grid.columns = 2
	_choice_grid.add_theme_constant_override("h_separation", 12)
	_choice_grid.add_theme_constant_override("v_separation", 12)
	bottom.add_child(_choice_grid)
	for i in 4:
		var button := Button.new()
		button.custom_minimum_size = Vector2(444, 70)
		button.add_theme_font_size_override("font_size", 22)
		button.add_theme_color_override("font_outline_color", PartyTheme.INK)
		button.add_theme_constant_override("outline_size", 6)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		MenuPad.reach(button)
		button.pressed.connect(_on_choice.bind(i))
		_choice_grid.add_child(button)
		_choice_buttons.append(button)

	_estimate_box = VBoxContainer.new()
	_estimate_box.add_theme_constant_override("separation", 8)
	bottom.add_child(_estimate_box)
	_value_label = _label(44, Color.WHITE)
	PartyTheme.make_title(_value_label, 42, Color.WHITE)
	_estimate_box.add_child(_value_label)
	var slider_row := HBoxContainer.new()
	slider_row.add_theme_constant_override("separation", 12)
	_estimate_box.add_child(slider_row)
	_min_label = _label(18, Color(0.8, 0.8, 0.8))
	_min_label.custom_minimum_size.x = 130
	_min_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider_row.add_child(_min_label)
	_slider = HSlider.new()
	_slider.min_value = 0.0
	_slider.max_value = 1.0
	_slider.step = 0.0005
	_slider.custom_minimum_size = Vector2(600, 32)
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.value_changed.connect(func(_v: float) -> void: _update_value_label())
	_slider.gui_input.connect(_on_slider_input)
	slider_row.add_child(_slider)
	_max_label = _label(18, Color(0.8, 0.8, 0.8))
	_max_label.custom_minimum_size.x = 130
	_max_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	slider_row.add_child(_max_label)
	_lock_button = Button.new()
	_lock_button.text = "Antwort einloggen"
	_lock_button.custom_minimum_size = Vector2(300, 52)
	_lock_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_lock_button.add_theme_font_size_override("font_size", 22)
	_lock_button.pressed.connect(_on_lock_estimate)
	_style_choice(_lock_button, Color(0.3, 0.68, 0.36), false)
	_estimate_box.add_child(_lock_button)
	_slider.add_theme_stylebox_override("slider", _box(PartyTheme.NIGHT, PartyTheme.VIOLET, 7))
	_slider.add_theme_stylebox_override("grabber_area", _box(PartyTheme.VIOLET, PartyTheme.VIOLET.lightened(0.4), 7))
	_slider.add_theme_stylebox_override("grabber_area_highlight", _box(PartyTheme.GOLD, PartyTheme.GOLD.lightened(0.4), 7))

	show_waiting("")


func show_waiting(text: String) -> void:
	PadPlay.offer(_bottom, false)
	_question_panel.visible = false
	_choice_grid.visible = false
	_estimate_box.visible = false
	_time_bar.visible = false
	_info.text = ""
	_info.visible = false
	_status.text = ""
	_big.text = text
	_clear_guesses()


func show_question(q: Dictionary, can_answer: bool, note: String) -> void:
	_q = q
	_locked = not can_answer
	PadPlay.offer(_bottom, can_answer)
	var stars := "★".repeat(int(q.get("difficulty", 1)))
	_info.text = tr("Frage %d von %d   ·   %s   ·   %s") % [q["number"], q["total"], q["category"], stars]
	if q.get("double", false):
		_info.text += "   ·   " + tr("DOPPELTE PUNKTE!")
	_info.visible = true
	_question.text = q["question"]
	_question_panel.visible = true
	_time_bar.visible = true
	_big.text = ""
	_clear_guesses()
	_note = note
	_own_locked = false
	_answered_count = 0
	_refresh_status()
	var is_choice: bool = q["type"] == "choice"
	_choice_grid.visible = is_choice
	_estimate_box.visible = not is_choice
	if is_choice:
		for i in 4:
			var button := _choice_buttons[i]
			button.text = "%s   %s" % [LETTERS[i], q["answers"][i]]
			button.add_theme_font_size_override("font_size", 22)
			button.disabled = not can_answer
			button.modulate = Color.WHITE
			_style_choice(button, CHOICE_COLORS[i], false)
	else:
		_slider.editable = can_answer
		_slider.set_value_no_signal(0.5)
		_lock_button.disabled = not can_answer
		_lock_button.visible = true
		_min_label.text = _format(float(q["min"]))
		_max_label.text = _format(float(q["max"]))
		_update_value_label()


func set_time(left: float, total: float) -> void:
	_time_bar.value = left / maxf(total, 0.01)
	_time_fill.bg_color = Color(1.0, 0.32, 0.28).lerp(PartyTheme.GOLD, smoothstep(0.15, 0.4, _time_bar.value))


func set_answered(count: int, of: int) -> void:
	_answered_count = count
	_answered_of = of
	if not _time_bar.visible:
		return # Auflösung läuft schon
	_refresh_status()


func _refresh_status() -> void:
	var counter := "%d/%d" % [_answered_count, _answered_of]
	if _own_locked:
		_status.text = tr("Antwort eingeloggt – warte auf die anderen (%s)") % counter
	elif _note != "":
		_status.text = tr("%s   ·   Geantwortet: %s") % [tr(_note), counter]
	elif MenuPad.pad() >= 0 and not _locked:
		var how := tr("{look} wählt, {primary} loggt ein") if _q["type"] == "choice" \
				else tr("{look} stellt den Regler, gehalten schneller")
		_status.text = tr("%s   ·   Geantwortet: %s") % [Keybinds.fill(how), counter]
	else:
		_status.text = tr("Geantwortet: %s") % counter


## Anderes Eingabegerät (pad_play.gd)
func refill_keys() -> void:
	if _time_bar and _time_bar.visible:
		_refresh_status()


func _process(_delta: float) -> void:
	if _pad_steps > 0 and not MenuPad.is_held():
		_pad_steps = 0


## Godots Schritt (step) wäre am Controller viel zu klein: fein anfangen und beim Halten schneller werden.
func _on_slider_input(event: InputEvent) -> void:
	if not MenuPad.using or not _slider.editable:
		return
	var way := int(event.is_action_pressed(&"ui_right", true)) - int(event.is_action_pressed(&"ui_left", true))
	if way == 0:
		return
	_slider.accept_event()
	_slider.value += way * minf(PAD_STEP * pow(PAD_GROWTH, _pad_steps), PAD_STEP_MAX)
	_pad_steps += 1


func set_scores(text: String) -> void:
	_scores.text = text


## Auflösung. names: [{ name, value, color }]
func show_reveal(q: Dictionary, result: Dictionary, names: Array, feedback: String) -> void:
	_locked = true
	PadPlay.offer(_bottom, false)
	_own_locked = false
	_time_bar.visible = false
	_status.text = feedback
	if q["type"] == "choice":
		var correct := int(result["correct"])
		for i in 4:
			var button := _choice_buttons[i]
			button.disabled = true
			var pickers: Array = names.filter(func(n: Dictionary) -> bool: return int(n["value"]) == i) \
					.map(func(n: Dictionary) -> String: return n["name"])
			button.text = "%s   %s" % [LETTERS[i], q["answers"][i]]
			if not pickers.is_empty():
				button.text += "\n" + ", ".join(pickers)
			if pickers.size() > 6:
				button.add_theme_font_size_override("font_size", 17)
			_style_choice(button, Color(0.25, 0.8, 0.35) if i == correct else CHOICE_COLORS[i], i == correct)
			button.modulate = Color.WHITE if i == correct else Color(1, 1, 1, 0.4)
	else:
		var answer := float(result["correct"])
		_slider.editable = false
		_lock_button.visible = false
		_slider.set_value_no_signal(QuestionBank.to_slider(q, answer))
		_value_label.text = tr("Lösung: %s") % _format(answer)
		var sorted := names.duplicate()
		sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return QuestionBank.distance(q, a["value"], answer) < QuestionBank.distance(q, b["value"], answer))
		# Mit vielen Spielern zwei Spalten, sonst läuft die Liste in den Regler darunter
		_guess_list.columns = 2 if sorted.size() > 8 else 1
		for i in sorted.size():
			var entry: Dictionary = sorted[i]
			var label := _label(22 if sorted.size() <= 8 else 18, (entry["color"] as Color).lightened(0.4))
			label.text = "%d.  %s:  %s" % [i + 1, entry["name"], _format(entry["value"])]
			_guess_list.add_child(label)


func show_game_over(text: String) -> void:
	show_waiting(text)
	_big.add_theme_color_override("font_color", Color(1, 0.85, 0.3))


# --- Intern ------------------------------------------------------------------------


func _on_choice(index: int) -> void:
	if _locked:
		return
	_locked = true
	PadPlay.offer(_bottom, false)
	_own_locked = true
	for i in 4:
		_choice_buttons[i].disabled = true
		_choice_buttons[i].modulate = Color.WHITE if i == index else Color(1, 1, 1, 0.45)
	_style_choice(_choice_buttons[index], CHOICE_COLORS[index], true)
	_refresh_status()
	answer_submitted.emit(float(index))


func _on_lock_estimate() -> void:
	if _locked:
		return
	_locked = true
	PadPlay.offer(_bottom, false)
	_own_locked = true
	_slider.editable = false
	_lock_button.disabled = true
	_refresh_status()
	answer_submitted.emit(QuestionBank.from_slider(_q, _slider.value))


func _update_value_label() -> void:
	if _q.get("type") == "estimate":
		_value_label.text = _format(QuestionBank.from_slider(_q, _slider.value))


func _format(value: float) -> String:
	return QuestionBank.format_answer(_q, value)


func _clear_guesses() -> void:
	for child in _guess_list.get_children():
		child.queue_free()
	_big.add_theme_color_override("font_color", Color.WHITE)


func _style_choice(button: Button, color: Color, highlight: bool) -> void:
	var normal := _box(color.darkened(0.28), Color.WHITE if highlight else color.lightened(0.25), 10)
	if highlight:
		normal.set_border_width_all(5)
	for state in ["normal", "disabled"]:
		button.add_theme_stylebox_override(state, normal)
	button.add_theme_stylebox_override("hover", _box(color, color.lightened(0.5), 10))
	button.add_theme_stylebox_override("pressed", _box(color.lightened(0.1), Color.WHITE, 10))
	button.add_theme_color_override("font_disabled_color", Color.WHITE)


func _box(bg: Color, border: Color, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 5
	style.shadow_offset = Vector2(0, 3)
	style.set_content_margin_all(margin)
	return style


## Dunkles Schild hinter einer kurzen Zeile, damit sie auch vor dem Publikum lesbar ist.
func _chip() -> StyleBoxFlat:
	return PartyTheme.box(Color(PartyTheme.NIGHT, 0.82), Color(PartyTheme.VIOLET, 0.35), 1, 10, 14.0, 2.0)


func _label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", PartyTheme.INK)
	return label
