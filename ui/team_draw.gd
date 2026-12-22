extends Control
## Animation der Auslosung vor einem Minispiel: Ein Schriftzug springt zwischen
## SOLO und TEAMS hin und her, wird langsamer und bleibt beim Ergebnis stehen.
## Bei Teams fliegen danach die Spielernamen nacheinander in ihre Team-Spalten.
## Das Ergebnis steht schon fest (vom Server) – hier ist alles nur Show.

const PlayerColors := preload("res://core/player_colors.gd")
const Teams := preload("res://core/teams.gd")

const FACES: Array[String] = ["SOLO", "TEAMS"]

var _time := 0.0
var _switch_times: Array[float] = []
var _face_offset := 0
var _landed := false
var _cards: Array[Control] = [] # in Erscheinungsreihenfolge
var _cards_start := 0.0
## So hoch ist der Platz für die Team-Spalten, solange noch gelost wird – auch wenn es solo wird: Sonst
## verriete schon die Lage des Schriftzugs das Ergebnis.
const COLUMNS_HEIGHT := 330.0
var _heads: Array[Control] = [] # Überschriften der Team-Spalten, erst nach der Entscheidung sichtbar

var _slot: Label
var _sub: Label
var _columns: HBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.06, 0.1, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)

	var info := GameManager.get_current_info()
	var title := _make_label("Nächstes Spiel: " + (info.title if info else ""), 30, Color(0.85, 0.88, 1.0))
	box.add_child(title)
	_slot = _make_label("", 110, Color.WHITE)
	_slot.add_theme_constant_override("outline_size", 18)
	_slot.add_theme_color_override("font_outline_color", Color.BLACK)
	box.add_child(_slot)
	_sub = _make_label("", 26, Color(1, 1, 1, 0))
	box.add_child(_sub)
	_columns = HBoxContainer.new()
	_columns.alignment = BoxContainer.ALIGNMENT_CENTER
	_columns.add_theme_constant_override("separation", 30)
	if GameManager.team_drawn:
		_columns.custom_minimum_size.y = COLUMNS_HEIGHT
	box.add_child(_columns)

	var team_mode := not GameManager.teams.is_empty()
	var result := 1 if team_mode else 0
	if GameManager.team_drawn:
		# Wechselzeitpunkte: erst schnell, dann immer langsamer
		var t := 0.0
		var i := 0
		while true:
			var step := 0.05 + 0.4 * pow(t / Teams.ROULETTE_TIME, 2.0)
			if t + step > Teams.ROULETTE_TIME:
				break
			t += step
			_switch_times.append(t)
			i += 1
		_face_offset = posmod(result - _switch_times.size(), 2)
		_cards_start = Teams.ROULETTE_TIME + Teams.REVEAL_HOLD
		_slot.text = FACES[_face_offset]
	else:
		_slot.text = FACES[result]
		_cards_start = 0.6
	if team_mode:
		_build_team_columns()
	if not GameManager.team_drawn:
		_land()


func _process(delta: float) -> void:
	_time += delta
	if not _landed:
		var steps := 0
		while steps < _switch_times.size() and _switch_times[steps] <= _time:
			steps += 1
		_slot.text = FACES[(_face_offset + steps) % 2]
		_slot.modulate = Color(1, 1, 1, 0.75)
		if _time >= Teams.ROULETTE_TIME:
			_land()
	# Team-Karten nacheinander einblenden
	for i in _cards.size():
		var card := _cards[i]
		if not card.visible and _time >= _cards_start + i * Teams.CARD_INTERVAL:
			card.visible = true
			card.pivot_offset = card.size / 2.0
			card.scale = Vector2(0.2, 0.2)
			card.modulate.a = 0.0
			var tween := card.create_tween().set_parallel()
			tween.tween_property(card, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tween.tween_property(card, "modulate:a", 1.0, 0.15)


func _land() -> void:
	_landed = true
	for i in _heads.size():
		var head := _heads[i]
		create_tween().tween_property(head, "modulate:a", 1.0, 0.3).set_delay(0.25 + i * 0.12)
	var team_mode := not GameManager.teams.is_empty()
	_slot.text = FACES[1 if team_mode else 0]
	_slot.modulate = Color.WHITE
	_slot.add_theme_color_override("font_color", Teams.team_color(0) if team_mode else Color(1, 0.55, 0.35))
	_sub.text = Teams.versus_text(GameManager.teams) if team_mode else "Jeder gegen jeden!"
	# Ergebnis "ploppt" auf
	_slot.pivot_offset = _slot.size / 2.0
	_slot.scale = Vector2(1.6, 1.6)
	var tween := create_tween().set_parallel()
	tween.tween_property(_slot, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_sub, "modulate:a", 1.0, 0.4)


func _build_team_columns() -> void:
	var columns: Array[VBoxContainer] = []
	for team_index in GameManager.teams.size():
		var column := VBoxContainer.new()
		column.custom_minimum_size.x = 230
		column.add_theme_constant_override("separation", 6)
		var head := _make_label(Teams.team_name(team_index), 28, Teams.team_color(team_index))
		head.modulate.a = 0.0 # _land() blendet sie ein
		_heads.append(head)
		column.add_child(head)
		_columns.add_child(column)
		columns.append(column)
	# Abwechselnd ein Name pro Team, damit es spannend bleibt
	var longest := 0
	for team: Array in GameManager.teams:
		longest = maxi(longest, team.size())
	for row in longest:
		for team_index in GameManager.teams.size():
			var team: Array = GameManager.teams[team_index]
			if row < team.size():
				var card := _make_card(team[row], team_index)
				card.visible = false
				columns[team_index].add_child(card)
				_cards.append(card)


func _make_card(id: int, team_index: int) -> Control:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Teams.team_color(team_index).darkened(0.55)
	style.border_color = Teams.team_color(team_index)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	var swatch := ColorRect.new()
	swatch.custom_minimum_size = Vector2(20, 20)
	swatch.color = NetworkManager.get_player_color(id)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(swatch)
	var player_name := NetworkManager.get_player_name(id)
	if id == NetworkManager.local_id():
		player_name += "  (du)"
	var label := _make_label(player_name, 22, Color.WHITE)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(label)
	return panel


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.modulate = color
	return label
