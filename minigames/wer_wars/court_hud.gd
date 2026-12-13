extends Control
## Oberfläche von „Wer war's?“: oben der Fall und die Zeit, links die Akte (Merkmale aller
## Verdächtigen) und die vorgelegten Beweise, rechts das Protokoll mit Eingabefeld, unten Mitte die
## eigene Karte (Rolle, Hinweis, Knöpfe) bzw. die Stimmzettel. Dazu der große „EINSPRUCH!“.
## Wird komplett per Code aufgebaut; die Spiellogik steht in wer_wars.gd.

signal said(text: String)
signal present_pressed(index: int)
signal objection_pressed
signal ready_pressed
signal vote_pressed(id: int)

const PANEL_COLOR := Color(0.08, 0.06, 0.05, 0.82)
const BORDER_COLOR := Color(0.85, 0.65, 0.35, 0.8)
const BUTTON_COLOR := Color(0.32, 0.22, 0.12)
const OBJECTION_COLOR := Color(0.75, 0.12, 0.08)
const MAX_CHAT := 80
const OBJECTION_TIME := 2.2

var _top: VBoxContainer
var _title: Label
var _story: Label
var _phase: Label
var _time_bar: ProgressBar
var _dossier: RichTextLabel
var _evidence: RichTextLabel
var _protocol: RichTextLabel
var _input: LineEdit
var _card: PanelContainer
var _role: Label
var _clue: Label
var _forgeries: VBoxContainer
var _forgery_buttons: Array[Button] = []
var _actions: HBoxContainer
var _present_button: Button
var _objection_button: Button
var _ready_button: Button
var _vote_box: VBoxContainer
var _vote_note: Label
var _vote_grid: GridContainer
var _vote_buttons: Dictionary = {} # Spieler-ID -> Button
var _big_panel: PanelContainer
var _big: Label
var _big_sub: Label
var _objection: Control
var _objection_word: Label
var _objection_quote: Label
var _objection_left := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Oben: Fall, Phase und Zeit
	var top := VBoxContainer.new()
	_top = top
	top.anchor_left = 0.28
	top.anchor_right = 0.72
	top.offset_top = 6
	top.add_theme_constant_override("separation", 2)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	_title = _label(28, Color(1.0, 0.85, 0.45))
	top.add_child(_title)
	_story = _label(16, Color(0.95, 0.92, 0.85))
	_story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(_story)
	_phase = _label(18, Color(0.85, 0.95, 1.0))
	top.add_child(_phase)
	_time_bar = ProgressBar.new()
	_time_bar.show_percentage = false
	_time_bar.custom_minimum_size = Vector2(0, 8)
	_time_bar.max_value = 1.0
	_time_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.95, 0.7, 0.3)
	fill.set_corner_radius_all(4)
	_time_bar.add_theme_stylebox_override("fill", fill)
	top.add_child(_time_bar)

	# Links: Akte und Beweise
	var left := _panel(0.012, 0.265, 0.012, 0.985)
	var left_box := VBoxContainer.new()
	left_box.add_theme_constant_override("separation", 6)
	left_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(left_box)
	left_box.add_child(_heading("Akte: Wer war wo, mit was?"))
	_dossier = _rich(15)
	_dossier.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_dossier.size_flags_stretch_ratio = 1.0
	left_box.add_child(_dossier)
	left_box.add_child(_heading("Vorgelegte Beweise"))
	_evidence = _rich(15)
	_evidence.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_evidence.size_flags_stretch_ratio = 1.1
	_evidence.scroll_following = true
	left_box.add_child(_evidence)

	# Rechts: Protokoll und Eingabe
	var right := _panel(0.735, 0.988, 0.012, 0.985)
	var right_box := VBoxContainer.new()
	right_box.add_theme_constant_override("separation", 6)
	right.add_child(right_box)
	right_box.add_child(_heading("Protokoll"))
	_protocol = _rich(15)
	_protocol.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_protocol.scroll_following = true
	right_box.add_child(_protocol)
	_input = LineEdit.new()
	_input.max_length = MAX_CHAT
	_input.editable = false
	_input.keep_editing_on_text_submit = true
	_input.placeholder_text = "Aussage tippen + Enter"
	_input.add_theme_font_size_override("font_size", 16)
	_input.text_submitted.connect(_on_submit)
	right_box.add_child(_input)

	# Unten Mitte: eigene Karte
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", _box(PANEL_COLOR, BORDER_COLOR, 10))
	_card.anchor_left = 0.28
	_card.anchor_right = 0.72
	_card.anchor_top = 1.0
	_card.anchor_bottom = 1.0
	_card.offset_bottom = -10
	_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	var card_box := VBoxContainer.new()
	card_box.add_theme_constant_override("separation", 5)
	card_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(card_box)
	_role = _label(20, Color.WHITE)
	_role.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	card_box.add_child(_role)
	_clue = _label(17, Color(1.0, 0.93, 0.75))
	_clue.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_clue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_box.add_child(_clue)
	_forgeries = VBoxContainer.new()
	_forgeries.add_theme_constant_override("separation", 3)
	card_box.add_child(_forgeries)
	for i in 3:
		var b := _button("", BUTTON_COLOR.darkened(0.1), 15)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.custom_minimum_size = Vector2(0, 28)
		b.pressed.connect(func() -> void: present_pressed.emit(i))
		_forgeries.add_child(b)
		_forgery_buttons.append(b)
	_actions = HBoxContainer.new()
	_actions.add_theme_constant_override("separation", 8)
	card_box.add_child(_actions)
	_present_button = _button("Hinweis vorlegen", BUTTON_COLOR, 16)
	_present_button.pressed.connect(func() -> void: present_pressed.emit(-1))
	_actions.add_child(_present_button)
	_objection_button = _button("EINSPRUCH!", OBJECTION_COLOR, 16)
	_objection_button.pressed.connect(func() -> void: objection_pressed.emit())
	_actions.add_child(_objection_button)
	_ready_button = _button("Zur Abstimmung", Color(0.15, 0.3, 0.4), 16)
	_ready_button.pressed.connect(func() -> void: ready_pressed.emit())
	_actions.add_child(_ready_button)

	# Unten Mitte, nur beim Abstimmen: Stimmzettel
	_vote_box = VBoxContainer.new()
	_vote_box.add_theme_constant_override("separation", 6)
	_vote_box.visible = false
	card_box.add_child(_vote_box)
	_vote_note = _label(17, Color(1.0, 0.93, 0.75))
	_vote_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_vote_box.add_child(_vote_note)
	_vote_grid = GridContainer.new()
	_vote_grid.columns = 4
	_vote_grid.add_theme_constant_override("h_separation", 6)
	_vote_grid.add_theme_constant_override("v_separation", 6)
	_vote_box.add_child(_vote_grid)

	# Mitte: großer Text (Urteil) auf dunklem Grund
	_big_panel = PanelContainer.new()
	_big_panel.add_theme_stylebox_override("panel", _box(Color(0.05, 0.03, 0.02, 0.82), BORDER_COLOR, 12))
	_big_panel.anchor_left = 0.285
	_big_panel.anchor_right = 0.715
	_big_panel.anchor_top = 0.24
	_big_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_big_panel.visible = false
	add_child(_big_panel)
	var big_box := VBoxContainer.new()
	big_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_big_panel.add_child(big_box)
	_big = _label(36, Color(1.0, 0.85, 0.4))
	_big.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_big.add_theme_constant_override("outline_size", 10)
	big_box.add_child(_big)
	_big_sub = _label(21, Color.WHITE)
	_big_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	big_box.add_child(_big_sub)

	# Der große Einspruch, quer über die Mitte
	_objection = Control.new()
	_objection.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_objection.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objection.visible = false
	add_child(_objection)
	var band := ColorRect.new()
	band.color = Color(0.0, 0.0, 0.0, 0.55)
	band.anchor_left = 0.0
	band.anchor_right = 1.0
	band.anchor_top = 0.3
	band.anchor_bottom = 0.6
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objection.add_child(band)
	_objection_word = _label(96, Color(1.0, 0.3, 0.15))
	_objection_word.add_theme_constant_override("outline_size", 22)
	_objection_word.add_theme_color_override("font_outline_color", Color(1.0, 0.95, 0.8))
	_objection_word.anchor_left = 0.0
	_objection_word.anchor_right = 1.0
	_objection_word.anchor_top = 0.3
	_objection_word.offset_top = 8
	_objection_word.text = "EINSPRUCH!"
	_objection.add_child(_objection_word)
	_objection_quote = _label(22, Color.WHITE)
	_objection_quote.anchor_left = 0.05
	_objection_quote.anchor_right = 0.95
	_objection_quote.anchor_top = 0.3
	_objection_quote.offset_top = 136
	_objection_quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objection.add_child(_objection_quote)


func _process(delta: float) -> void:
	if _objection_left > 0.0:
		_objection_left -= delta
		var t := OBJECTION_TIME - _objection_left
		# Kurz größer reinknallen, dann leicht zittern
		var pop := 1.0 + maxf(0.0, 0.35 - t) * 1.6
		_objection_word.pivot_offset = _objection_word.size / 2.0
		_objection_word.scale = Vector2.ONE * pop
		_objection_word.rotation = sin(t * 40.0) * 0.02 * maxf(0.0, 1.0 - t)
		if _objection_left <= 0.0:
			_objection.visible = false


# --- Von außen -----------------------------------------------------------------------

func set_case(title: String, story: String) -> void:
	_title.text = title
	_story.text = story


func set_phase(text: String) -> void:
	_phase.text = text


func set_time(left: float, total: float) -> void:
	_time_bar.visible = total > 0.0
	_time_bar.value = clampf(left / total, 0.0, 1.0) if total > 0.0 else 0.0


func set_dossier(bbcode: String) -> void:
	_dossier.text = bbcode


func set_evidence(bbcode: String) -> void:
	_evidence.text = bbcode


func add_line(bbcode: String) -> void:
	_protocol.append_text(bbcode + "\n")


func protocol_text() -> String:
	return _protocol.get_parsed_text()


func evidence_text() -> String:
	return _evidence.get_parsed_text()


func dossier_text() -> String:
	return _dossier.get_parsed_text()


## Eigene Karte. forgeries: Texte der gefälschten Hinweise (nur Täter), sonst leer.
func set_card(role: String, role_color: Color, clue: String, forgeries: Array) -> void:
	_role.text = role
	_role.add_theme_color_override("font_color", role_color)
	_clue.text = clue
	_clue.visible = clue != ""
	_forgeries.visible = not forgeries.is_empty()
	for i in _forgery_buttons.size():
		_forgery_buttons[i].visible = i < forgeries.size()
		_forgery_buttons[i].text = "Vorlegen: " + forgeries[i] if i < forgeries.size() else ""


## Was man gerade anklicken darf. objections: übrige Einsprüche.
func set_actions(can_talk: bool, can_present: bool, objections: int, can_ready: bool, ready_done: bool) -> void:
	_input.editable = can_talk
	if not can_talk:
		_input.release_focus()
	_present_button.disabled = not can_present
	for b in _forgery_buttons:
		b.disabled = not can_present
	_objection_button.disabled = not can_talk or objections <= 0
	_objection_button.text = "EINSPRUCH! (%d)" % objections
	_ready_button.disabled = not can_ready or ready_done
	_ready_button.text = "Warte auf die anderen …" if ready_done else "Zur Abstimmung"


## Unschuldige haben einen Knopf „Hinweis vorlegen“, der Täter drei Fälschungen.
func set_present_style(culprit: bool, presented: bool) -> void:
	_present_button.visible = not culprit
	_present_button.text = "Vorgelegt" if presented else "Hinweis vorlegen"


## Knöpfe für Beweis, Einspruch und „Zur Abstimmung“ (beim Abstimmen weg).
func show_actions(value: bool) -> void:
	_actions.visible = value


## Fokus ins Eingabefeld, damit man gleich lostippen kann.
func focus_input() -> void:
	if _input.editable:
		_input.grab_focus()
		_input.edit()


## Stimmzettel: entries = [[id, Name, Farbe], …]. note: Text darüber.
func show_vote(entries: Array, note: String, can_vote: bool) -> void:
	for b: Button in _vote_buttons.values():
		b.queue_free()
	_vote_buttons.clear()
	_vote_grid.columns = 4 if entries.size() > 6 else 3
	for entry: Array in entries:
		var id: int = entry[0]
		var b := _button(entry[1], Color(entry[2]).darkened(0.55), 16)
		b.custom_minimum_size = Vector2(118, 32)
		b.clip_text = true
		b.disabled = not can_vote
		b.pressed.connect(func() -> void: vote_pressed.emit(id))
		_vote_grid.add_child(b)
		_vote_buttons[id] = b
	_vote_note.text = note
	_vote_box.visible = true
	_actions.visible = false
	_forgeries.visible = false


## Eigene Stimme ist abgegeben: Knopf hervorheben, alle sperren.
func mark_vote(id: int) -> void:
	for other: int in _vote_buttons:
		var b: Button = _vote_buttons[other]
		b.disabled = true
		if other == id:
			_style(b, Color(0.85, 0.55, 0.15))
	_vote_note.text = "Deine Stimme ist abgegeben."


func vote_button(id: int) -> Button:
	return _vote_buttons.get(id)


func hide_vote() -> void:
	_vote_box.visible = false


func hide_card() -> void:
	_card.visible = false


func show_big(text: String, sub := "", color := Color(1.0, 0.85, 0.4)) -> void:
	_big.text = text
	_big.add_theme_color_override("font_color", color)
	_big_sub.text = sub
	_big_sub.visible = sub != ""
	_big_panel.visible = text != ""


func big_text() -> String:
	return _big.text if _big_panel.visible else ""


func show_objection(quote: String) -> void:
	_objection_quote.text = quote
	_objection.visible = true
	_objection_left = OBJECTION_TIME


func objection_visible() -> bool:
	return _objection.visible


func header_rect() -> Rect2:
	return _top.get_global_rect()


func side_rects() -> Array[Rect2]:
	var result: Array[Rect2] = []
	for panel in [_dossier, _protocol]:
		result.append(panel.get_parent().get_parent().get_global_rect())
	return result


func card_rect() -> Rect2:
	return _card.get_global_rect()


func role_text() -> String:
	return _role.text


func clue_text() -> String:
	return _clue.text if _clue.visible else ""


func present_button() -> Button:
	return _present_button


func forgery_button(index: int) -> Button:
	return _forgery_buttons[index]


func objection_button() -> Button:
	return _objection_button


func ready_button() -> Button:
	return _ready_button


func input_field() -> LineEdit:
	return _input


# --- Intern --------------------------------------------------------------------------

func _on_submit(text: String) -> void:
	text = text.strip_edges()
	if text != "":
		said.emit(text)
	_input.clear()


func _panel(left: float, right: float, top: float, bottom: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(PANEL_COLOR, BORDER_COLOR, 10))
	panel.anchor_left = left
	panel.anchor_right = right
	panel.anchor_top = top
	panel.anchor_bottom = bottom
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	return panel


func _heading(text: String) -> Label:
	var label := _label(17, Color(1.0, 0.8, 0.45))
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return label


func _rich(size: int) -> RichTextLabel:
	var rich := RichTextLabel.new()
	rich.bbcode_enabled = true
	rich.add_theme_font_size_override("normal_font_size", size)
	rich.add_theme_font_size_override("bold_font_size", size)
	rich.add_theme_color_override("default_color", Color(0.95, 0.93, 0.88))
	rich.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rich.mouse_filter = Control.MOUSE_FILTER_PASS
	rich.custom_minimum_size = Vector2(0, 40)
	return rich


func _button(text: String, color: Color, size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style(b, color)
	return b


func _style(b: Button, color: Color) -> void:
	for state in ["normal", "hover", "pressed", "disabled"]:
		var c := color
		if state == "hover":
			c = color.lightened(0.15)
		elif state == "pressed":
			c = color.lightened(0.3)
		elif state == "disabled":
			c = color.darkened(0.35)
		var box := _box(c, color.lightened(0.35), 8)
		box.content_margin_top = 4
		box.content_margin_bottom = 4
		box.content_margin_left = 10
		box.content_margin_right = 10
		b.add_theme_stylebox_override(state, box)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.55))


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
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	return box
