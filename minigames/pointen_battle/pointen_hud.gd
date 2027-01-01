extends Control
## Bildschirm von Pointen-Battle: oben Runde und Zeit, links die Bühne für Lückentext, Eingabe
## und Duell, rechts der Punktestand. Zeigt nur an und meldet Eingaben per Signal; was gilt,
## entscheidet der Server (pointen_battle.gd).

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const PadTyping := preload("res://minigames/shared/pad_typing.gd")
const Rules := preload("res://minigames/pointen_battle/rules.gd")

signal answer_submitted(text: String)
signal vote_pressed(side: int)

const WIDTH := 1260.0
const MAIN_WIDTH := 1000.0
const PAPER := Color(1.0, 0.97, 0.88)
## Sprechblase: Größe, Innenrand und Schrift. Lange Pointen werden kleiner gesetzt, statt die Blase über ihren Zipfel wachsen zu lassen.
const CARD := Vector2(470, 112)
const CARD_MARGIN := 10.0
const CARD_FONT := 24
## Erst dann lässt sich am Controller wählen: Wer beim Zeitablauf noch tippt, stimmt sonst mit dem nächsten A ab.
const VOTE_DELAY := 0.8

var _title: Label
var _time: Label
var _prompt: Label
var _field: LineEdit
var _hint: Label
var _typing: PadTyping
var _prompt_number := [1, 2]
var _vote_in := 0.0
var _duel: HBoxContainer
var _cards: Array[Button] = []
var _results: Array[Label] = []
var _status: Label
var _board: HudKit.Board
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

	# Rechtsbündig neben der Zeit: Links steht die Rundenanzeige
	_title = _label(26, HORIZONTAL_ALIGNMENT_RIGHT)
	PartyTheme.make_title(_title, 25)
	_place(root, _title, Vector2(8, 0), Vector2(MAIN_WIDTH - 140, 36))
	_time = _label(26, HORIZONTAL_ALIGNMENT_RIGHT)
	PartyTheme.make_title(_time, 28, Color.WHITE)
	_place(root, _time, Vector2(MAIN_WIDTH - 130, 0), Vector2(120, 36))

	var main := _panel(root, Vector2(0, 42), Vector2(MAIN_WIDTH, 300))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	main.add_child(box)
	_prompt = _label(28, HORIZONTAL_ALIGNMENT_CENTER)
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt.custom_minimum_size = Vector2(MAIN_WIDTH - 20, 76)
	_prompt.add_theme_color_override("font_color", PartyTheme.GOLD.lightened(0.35))
	box.add_child(_prompt)

	_field = LineEdit.new()
	_field.max_length = Rules.ANSWER_MAX
	_field.custom_minimum_size = Vector2(MAIN_WIDTH - 20, 48)
	_field.add_theme_font_size_override("font_size", 24)
	_field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_field.placeholder_text = "Deine Pointe eintippen + Enter"
	_field.text_submitted.connect(_on_submit)
	box.add_child(_field)
	_typing = PadTyping.make(_field)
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
		card.custom_minimum_size = CARD
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.clip_text = true
		Loc.raw(card) # die Pointen haben Spieler getippt
		MenuPad.reach(card)
		card.add_theme_font_size_override("font_size", CARD_FONT)
		var style := StyleBoxFlat.new()
		style.bg_color = PAPER
		style.border_color = PAPER.darkened(0.25)
		style.set_border_width_all(2)
		style.set_corner_radius_all(22)
		style.set_content_margin_all(CARD_MARGIN)
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			card.add_theme_stylebox_override(state, style)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
			card.add_theme_color_override(state, PartyTheme.INK)
		card.add_theme_constant_override("outline_size", 0)
		# Zipfel der Sprechblase, zeigt nach unten zu den Mikrofonen
		var tail := Polygon2D.new()
		tail.color = PAPER
		var x := 120.0 if side == 0 else 350.0
		tail.polygon = PackedVector2Array([Vector2(x - 14, 109), Vector2(x + 14, 109), Vector2(x + (14 if side == 0 else -14), 127)])
		card.add_child(tail)
		card.pressed.connect(_on_card.bind(side))
		column.add_child(card)
		_cards.append(card)
		_card_styles.append(style)
		var result := _label(17, HORIZONTAL_ALIGNMENT_CENTER)
		result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		result.custom_minimum_size = Vector2(470, 46)
		column.add_child(result)
		_results.append(result)

	_status = _label(19, HORIZONTAL_ALIGNMENT_CENTER)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(MAIN_WIDTH - 20, 26)
	box.add_child(_status)

	_board = HudKit.Board.new()
	_board.title = "Punkte"
	_board.width = WIDTH - MAIN_WIDTH - 10
	_board.max_height = 342.0
	_board.position = Vector2(MAIN_WIDTH + 10, 0)
	root.add_child(_board)
	root.add_child(_typing) # unter dem Kasten, nur mit dem Controller zu sehen
	_typing.position = Vector2((MAIN_WIDTH - _typing.get_combined_minimum_size().x) / 2.0, 347)
	show_message("")


func _process(delta: float) -> void:
	_vote_in -= delta
	PadPlay.offer(_duel, _can_vote and _vote_in <= 0.0)


# --- Zustände --------------------------------------------------------------------------

func set_header(text: String) -> void:
	_title.text = text


func set_time(seconds: float, shown: bool) -> void:
	_time.text = "%d s" % ceili(seconds) if shown else ""
	_time.add_theme_color_override("font_color", Color(1, 0.4, 0.3) if shown and seconds < 6.0 else Color.WHITE)


## Nur ein Text in der Mitte (Rundenbeginn, Warten, Schluss).
func show_message(text: String, sub := "") -> void:
	_set_mode(false, false)
	_prompt.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_INHERIT
	_prompt.text = text
	_status.text = sub


## Einen Lückentext beantworten. number: die wievielte Pointe (1 oder 2).
func show_answering(prompt: String, number: int, total: int, short: bool, focus := true) -> void:
	_set_mode(true, false)
	_short = short
	Loc.raw(_prompt) # Lückentexte stehen schon in der Serversprache da
	_prompt.text = prompt
	_field.clear()
	_field.editable = true
	_prompt_number = [number, total]
	refill_keys()
	_status.text = ""
	if focus:
		_typing.open(true)


## Gerät gewechselt (pad_play.gd): Die Hinweise nennen jetzt dessen Knöpfe.
func refill_keys() -> void:
	_field.placeholder_text = PadPlay.text("Deine Pointe eintippen + Enter")
	_hint.text = Keybinds.fill(tr(PadPlay.text("Pointe %d von %d · Enter schickt sie ab · höchstens %d Wörter!"))) % (_prompt_number + [Rules.SHORT_WORDS]) if _short \
			else Keybinds.fill(tr(PadPlay.text("Pointe %d von %d · Enter schickt sie ab"))) % _prompt_number # loc


## Lückentext oder Meldung, wie sie auf dem Bildschirm steht.
func shown_prompt() -> String:
	return _prompt.atr(_prompt.text) # übersetzt nur, wenn es das Label auch täte


## Was gerade im Feld steht, noch ohne Enter.
func draft() -> String:
	return _field.text if _field.visible and _field.editable else ""


func stop_answering() -> void:
	_typing.open(false)
	_field.editable = false
	_field.release_focus()


## Duell zeigen. can_vote: Darf man selbst abstimmen?
func show_duel(prompt: String, left: String, right: String, can_vote: bool, status: String) -> void:
	_set_mode(false, true)
	Loc.raw(_prompt)
	_prompt.text = prompt
	_can_vote = can_vote
	_vote_in = VOTE_DELAY
	for side in 2:
		_cards[side].text = left if side == 0 else right
		_fit_font(_cards[side])
		_cards[side].disabled = not can_vote
		_cards[side].mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if can_vote else Control.CURSOR_ARROW
		_card_styles[side].bg_color = PAPER
		_card_styles[side].border_color = PartyTheme.GOLD if can_vote else PAPER.darkened(0.25)
		_cards[side].modulate = Color.WHITE
		PartyTheme.pop(_cards[side], 0.6, 0.35 + side * 0.15)
		_card_styles[side].set_border_width_all(2)
		_results[side].text = ""
	_status.text = status


## Eigene Stimme markieren.
func mark_vote(side: int) -> void:
	_can_vote = false
	for i in 2:
		_cards[i].disabled = true
		_card_styles[i].border_color = PartyTheme.GOLD if i == side else PAPER.darkened(0.4)
		_card_styles[i].set_border_width_all(6 if i == side else 2)
		_cards[i].modulate = Color.WHITE if i == side else Color(0.72, 0.7, 0.78)


## Auflösung: je Seite { "name", "color", "votes", "points", "note" }; winner -1 = Gleichstand.
func show_reveal(sides: Array, winner: int, status: String) -> void:
	_can_vote = false
	for i in 2:
		var side: Dictionary = sides[i]
		_cards[i].disabled = true
		_card_styles[i].border_color = side["color"]
		_card_styles[i].set_border_width_all(7 if i == winner else 3)
		_cards[i].modulate = Color(0.72, 0.7, 0.78) if i == 1 - winner else Color.WHITE
		if i == winner:
			PartyTheme.pop(_cards[i], 1.12, 0.45)
			PartyTheme.burst(_cards[i], _cards[i].size / 2.0, _cards[i].size / 2.0, side["color"], 40)
		var text := Loc.n("%s · %d Stimme · +%d", "%s · %d Stimmen · +%d", side["votes"]) % [side["name"], side["votes"], side["points"]]
		if side["note"] != "":
			text += "\n" + side["note"]
		_results[i].text = text
		_results[i].add_theme_color_override("font_color", (side["color"] as Color).lightened(0.35))
	_status.text = status


func set_status(text: String) -> void:
	_status.text = text


## entries: [Name, Punkte, Farbe, ist man selbst, Spieler-ID], schon sortiert.
func set_scores(entries: Array) -> void:
	var rows: Array = []
	for i in entries.size():
		var entry: Array = entries[i]
		rows.append({ "id": entry[4], "name": entry[0], "value": entry[1], "color": entry[2], "own": entry[3],
				"place": rows[i - 1]["place"] if i > 0 and entries[i - 1][1] == entry[1] else i + 1 })
	_board.set_rows(rows)


# --- Intern ----------------------------------------------------------------------------

func _fit_font(card: Button) -> void:
	const BREAKS := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	var room := CARD - Vector2.ONE * CARD_MARGIN * 2.0
	var font_size := CARD_FONT
	while font_size > 14 and card.get_theme_font("font").get_multiline_string_size(card.text, HORIZONTAL_ALIGNMENT_LEFT, room.x,
			font_size, -1, BREAKS).y > room.y:
		font_size -= 1
	card.add_theme_font_size_override("font_size", font_size)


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
	var style := HudKit.Draw.panel().duplicate() as StyleBoxFlat
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	_place(parent, panel, pos, size_px)
	return panel


func _place(parent: Control, node: Control, pos: Vector2, size_px: Vector2) -> void:
	parent.add_child(node)
	node.position = pos
	node.size = size_px
	node.custom_minimum_size = size_px
