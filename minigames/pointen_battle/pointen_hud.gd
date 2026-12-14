extends Control
## Bildschirm von Pointen-Battle: oben Runde und Zeit, links die Bühne für Lückentext, Eingabe
## und Duell, rechts der Punktestand. Zeigt nur an und meldet Eingaben per Signal; was gilt,
## entscheidet der Server (pointen_battle.gd).

const Rules := preload("res://minigames/pointen_battle/rules.gd")

signal answer_submitted(text: String)
signal vote_pressed(side: int)

const WIDTH := 1260.0
const MAIN_WIDTH := 1000.0
const ROWS := 12

var _title: Label
var _time: Label
var _prompt: Label
var _field: LineEdit
var _hint: Label
var _duel: HBoxContainer
var _cards: Array[Button] = []
var _results: Array[Label] = []
var _status: Label
var _rank_names: Array[Label] = []
var _rank_values: Array[Label] = []
var _card_styles: Array[StyleBoxFlat] = []
var _can_vote := false
var _short := false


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
	root.offset_bottom = 360

	_title = _label(26, HORIZONTAL_ALIGNMENT_LEFT)
	_place(root, _title, Vector2(8, 0), Vector2(MAIN_WIDTH - 140, 36))
	_time = _label(26, HORIZONTAL_ALIGNMENT_RIGHT)
	_place(root, _time, Vector2(MAIN_WIDTH - 130, 0), Vector2(120, 36))

	var main := _panel(root, Vector2(0, 42), Vector2(MAIN_WIDTH, 300))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	main.add_child(box)
	_prompt = _label(26, HORIZONTAL_ALIGNMENT_CENTER)
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt.custom_minimum_size = Vector2(MAIN_WIDTH - 20, 76)
	_prompt.add_theme_color_override("font_color", Color(1.0, 0.93, 0.55))
	box.add_child(_prompt)

	_field = LineEdit.new()
	_field.max_length = Rules.ANSWER_MAX
	_field.custom_minimum_size = Vector2(MAIN_WIDTH - 20, 48)
	_field.add_theme_font_size_override("font_size", 24)
	_field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_field.placeholder_text = "Deine Pointe eintippen + Enter"
	_field.text_submitted.connect(_on_submit)
	box.add_child(_field)
	_hint = _label(17, HORIZONTAL_ALIGNMENT_CENTER)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(MAIN_WIDTH - 20, 50)
	box.add_child(_hint)

	_duel = HBoxContainer.new()
	_duel.add_theme_constant_override("separation", 16)
	_duel.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_duel)
	for side in 2:
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 4)
		_duel.add_child(column)
		var card := Button.new()
		card.custom_minimum_size = Vector2(470, 112)
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.clip_text = true
		card.focus_mode = Control.FOCUS_NONE
		card.add_theme_font_size_override("font_size", 23)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.16, 0.1, 0.26, 0.95)
		style.border_color = Color(1, 1, 1, 0.35)
		style.set_border_width_all(2)
		style.set_corner_radius_all(10)
		style.set_content_margin_all(10)
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			card.add_theme_stylebox_override(state, style)
		card.add_theme_color_override("font_disabled_color", Color.WHITE)
		card.pressed.connect(_on_card.bind(side))
		column.add_child(card)
		_cards.append(card)
		_card_styles.append(style)
		var result := _label(16, HORIZONTAL_ALIGNMENT_CENTER)
		result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		result.custom_minimum_size = Vector2(470, 46)
		column.add_child(result)
		_results.append(result)

	_status = _label(19, HORIZONTAL_ALIGNMENT_CENTER)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(MAIN_WIDTH - 20, 26)
	box.add_child(_status)

	var rank := _panel(root, Vector2(MAIN_WIDTH + 10, 0), Vector2(WIDTH - MAIN_WIDTH - 10, 342))
	var rank_box := VBoxContainer.new()
	rank_box.add_theme_constant_override("separation", 0)
	rank.add_child(rank_box)
	var head := _label(17, HORIZONTAL_ALIGNMENT_CENTER)
	head.text = "Punkte"
	rank_box.add_child(head)
	for i in ROWS:
		var row := HBoxContainer.new()
		rank_box.add_child(row)
		var name_label := _label(15)
		name_label.clip_text = true
		name_label.custom_minimum_size = Vector2(160, 23)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var value_label := _label(15, HORIZONTAL_ALIGNMENT_RIGHT)
		value_label.custom_minimum_size = Vector2(58, 23)
		row.add_child(value_label)
		_rank_names.append(name_label)
		_rank_values.append(value_label)
	show_message("")


# --- Zustände --------------------------------------------------------------------------

func set_header(text: String) -> void:
	_title.text = text


func set_time(seconds: float, shown: bool) -> void:
	_time.text = "%d s" % ceili(seconds) if shown else ""
	_time.add_theme_color_override("font_color", Color(1, 0.4, 0.3) if shown and seconds < 6.0 else Color.WHITE)


## Nur ein Text in der Mitte (Rundenbeginn, Warten, Schluss).
func show_message(text: String, sub := "") -> void:
	_set_mode(false, false)
	_prompt.text = text
	_status.text = sub


## Einen Lückentext beantworten. number: die wievielte Pointe (1 oder 2).
func show_answering(prompt: String, number: int, total: int, short: bool, focus := true) -> void:
	_set_mode(true, false)
	_short = short
	_prompt.text = prompt
	_field.clear()
	_field.editable = true
	_hint.text = "Pointe %d von %d · Enter schickt sie ab%s" % [number, total,
			" · höchstens %d Wörter!" % Rules.SHORT_WORDS if short else ""]
	_status.text = ""
	if focus:
		_field.grab_focus()
		_field.edit() # Fokus allein reicht zum Tippen nicht


func stop_answering() -> void:
	_field.editable = false
	_field.release_focus()


## Duell zeigen. can_vote: Darf man selbst abstimmen?
func show_duel(prompt: String, left: String, right: String, can_vote: bool, status: String) -> void:
	_set_mode(false, true)
	_prompt.text = prompt
	_can_vote = can_vote
	for side in 2:
		_cards[side].text = left if side == 0 else right
		_cards[side].disabled = not can_vote
		_cards[side].mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if can_vote else Control.CURSOR_ARROW
		_card_styles[side].border_color = Color(1, 1, 1, 0.35)
		_card_styles[side].set_border_width_all(2)
		_results[side].text = ""
	_status.text = status


## Eigene Stimme markieren.
func mark_vote(side: int) -> void:
	_can_vote = false
	for i in 2:
		_cards[i].disabled = true
		_card_styles[i].border_color = Color(1, 0.85, 0.3) if i == side else Color(1, 1, 1, 0.2)
		_card_styles[i].set_border_width_all(5 if i == side else 2)


## Auflösung: je Seite { "name", "color", "votes", "points", "note" }; winner -1 = Gleichstand.
func show_reveal(sides: Array, winner: int, status: String) -> void:
	_can_vote = false
	for i in 2:
		var side: Dictionary = sides[i]
		_cards[i].disabled = true
		_card_styles[i].border_color = side["color"]
		_card_styles[i].set_border_width_all(6 if i == winner else 3)
		var text := "%s · %d %s · +%d" % [side["name"], side["votes"], "Stimme" if side["votes"] == 1 else "Stimmen", side["points"]]
		if side["note"] != "":
			text += "\n" + side["note"]
		_results[i].text = text
		_results[i].add_theme_color_override("font_color", (side["color"] as Color).lightened(0.35))
	_status.text = status


func set_status(text: String) -> void:
	_status.text = text


## entries: [Name, Punkte, Farbe, ist man selbst], schon sortiert.
func set_scores(entries: Array) -> void:
	for i in ROWS:
		var shown := i < entries.size()
		_rank_names[i].text = entries[i][0] if shown else ""
		_rank_values[i].text = str(entries[i][1]) if shown else ""
		if shown:
			var color: Color = (entries[i][2] as Color).lightened(0.3)
			_rank_names[i].add_theme_color_override("font_color", Color(1, 0.9, 0.4) if entries[i][3] else color)
			_rank_values[i].add_theme_color_override("font_color", Color(1, 0.9, 0.4) if entries[i][3] else Color.WHITE)


# --- Intern ----------------------------------------------------------------------------

func _set_mode(answering: bool, duel: bool) -> void:
	_field.visible = answering
	_hint.visible = answering
	_duel.visible = duel
	if not answering:
		stop_answering()


func _on_submit(text: String) -> void:
	var clean := Rules.clean_answer(text, _short)
	if clean == "" or not _field.editable:
		return
	stop_answering()
	answer_submitted.emit(clean)


func _on_card(side: int) -> void:
	if _can_vote:
		mark_vote(side)
		vote_pressed.emit(side)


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
	style.bg_color = Color(0.08, 0.04, 0.12, 0.86)
	style.border_color = Color(0.85, 0.35, 0.5, 0.8)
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
