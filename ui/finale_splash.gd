extends Control
## Ansage vor der letzten Runde: „FINALE“ schlägt Buchstabe für Buchstabe ein, dann „Doppelte Punkte“,
## „Jeder gegen jeden“ (die letzte Runde ist solo, außer im Team-Modus: „Team gegen Team“) und wer vorn liegt. Wie lange sie steht, bestimmt der Server (GameManager.PHASE_DURATIONS).

const TITLE_FONT := preload("res://assets/fonts/title_font.tres")
const BackShader := preload("res://core/shaders/finale.gdshader")
const PlayerColors := preload("res://core/player_colors.gd")
const Teams := preload("res://core/teams.gd")
const WORD := "FINALE" # loc
const GOLD := Color(1.0, 0.8, 0.25)
const FIRST_LETTER := 0.35
const LETTER_STEP := 0.13
const LETTER_FALL := 0.22
const FONT_SIZE := 190

var _time := 0.0
var _impact_at := FIRST_LETTER + LETTER_STEP * (tr(WORD).length() - 1) + LETTER_FALL
var _hit := false
var _landed := 0
var _back: ColorRect
var _material := ShaderMaterial.new()
var _stage := Control.new() # wackelt beim Einschlag
var _letters: Array[Label] = []
var _double: Label
var _solo: Label
var _leaders: HBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material.shader = BackShader
	_back = ColorRect.new()
	_back.material = _material
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_back)
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	for letter in tr(WORD):
		var label := _label(letter, FONT_SIZE, GOLD, true)
		label.modulate.a = 0.0
		_stage.add_child(label)
		_letters.append(label)
	_double = _label("DOPPELTE PUNKTE", 62, Color.WHITE, true)
	_double.modulate.a = 0.0
	_stage.add_child(_double)
	_solo = _label("Team gegen Team!" if GameManager.team_match else "Jeder gegen jeden!", 30, GOLD, true)
	_solo.modulate.a = 0.0
	_solo.visible = GameManager.team_match or GameManager.can_end_solo()
	_stage.add_child(_solo)
	_build_leaders()
	Sfx.play("mutation", -6.0, 0.0, self, 0.9)


func _process(delta: float) -> void:
	_time += delta
	_material.set_shader_parameter(&"time", _time)
	_material.set_shader_parameter(&"aspect", size.x / maxf(size.y, 1.0))
	_material.set_shader_parameter(&"impact", _time - _impact_at if _time >= _impact_at else -1.0)
	_place_letters()
	if not _hit and _time >= _impact_at:
		_hit = true
		_land()
	var after := maxf(_time - _impact_at, 0.0)
	var shake := 16.0 * exp(-after * 5.0) if _hit else 0.0
	_stage.position = Vector2(sin(_time * 71.0), cos(_time * 93.0)) * shake


## Jeder Buchstabe fällt aus riesiger Größe an seinen Platz; danach laufen sanfte Wellen durchs Wort.
func _place_letters() -> void:
	var width := 0.0
	for label in _letters:
		width += label.get_combined_minimum_size().x
	var x := (size.x - width) / 2.0
	for i in _letters.size():
		var label := _letters[i]
		var box := label.get_combined_minimum_size()
		var t := clampf((_time - FIRST_LETTER - i * LETTER_STEP) / LETTER_FALL, 0.0, 1.0)
		var settled := maxf(_time - FIRST_LETTER - i * LETTER_STEP - LETTER_FALL, 0.0)
		var wave := sin(_time * 2.6 - i * 0.55) * 7.0 * clampf(settled, 0.0, 1.0)
		label.size = box
		label.pivot_offset = box / 2.0
		label.position = Vector2(x, size.y * 0.34 - box.y / 2.0 + wave)
		label.scale = Vector2.ONE * (lerpf(5.0, 1.0, t * t) + 0.16 * sin(settled * 24.0) * exp(-settled * 8.0))
		label.rotation = lerpf(0.5 if i % 2 == 0 else -0.5, 0.0, t)
		label.modulate.a = t
		if t >= 1.0 and i >= _landed:
			_landed = i + 1
			Sfx.play("rempler", -8.0, 0.0, self, 0.8 + i * 0.07)
		x += box.x


func _land() -> void:
	Sfx.play("explosion", -12.0, 0.0, self, 0.8)
	Sfx.play("gong", -3.0, 0.0, self)
	var box := _double.get_combined_minimum_size()
	_double.size = box
	_double.position = Vector2((size.x - box.x) / 2.0, size.y * 0.555)
	_double.pivot_offset = box / 2.0
	_double.scale = Vector2(2.4, 0.1)
	_solo.size = _solo.get_combined_minimum_size()
	_solo.position = Vector2((size.x - _solo.size.x) / 2.0, _double.position.y + box.y)
	var tween := create_tween().set_parallel()
	tween.tween_property(_double, "modulate:a", 1.0, 0.15).set_delay(0.25)
	tween.tween_property(_double, "scale", Vector2.ONE, 0.45).set_delay(0.25) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_solo, "modulate:a", 1.0, 0.25).set_delay(0.6)
	for i in _leaders.get_child_count():
		var card: Control = _leaders.get_child(i)
		card.pivot_offset = card.size / 2.0
		card.scale = Vector2(0.3, 0.3)
		tween.tween_property(card, "modulate:a", 1.0, 0.2).set_delay(0.8 + i * 0.18)
		tween.tween_property(card, "scale", Vector2.ONE, 0.35).set_delay(0.8 + i * 0.18) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Die ersten drei (im Team-Modus alle Teams) mit ihrem Abstand nach vorn: Da ist noch alles drin.
func _build_leaders() -> void:
	_leaders = HBoxContainer.new()
	_leaders.alignment = BoxContainer.ALIGNMENT_CENTER
	_leaders.add_theme_constant_override("separation", 18)
	_leaders.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_leaders.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_leaders.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_leaders.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_leaders.offset_bottom = -70
	_leaders.offset_top = -70
	_stage.add_child(_leaders)
	var team_match := GameManager.team_match
	var table := GameManager.team_standings if team_match else GameManager.standings
	for i in mini(4 if team_match else 3, table.size()):
		var entry: Dictionary = table[i]
		var color := Teams.fixed_color(entry["team"]) if team_match else PlayerColors.get_color(entry["color"])
		var panel := PanelContainer.new()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.modulate.a = 0.0
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.08, 0.03, 0.12, 0.88)
		style.border_color = color
		style.border_width_bottom = 5
		style.set_corner_radius_all(10)
		style.set_content_margin_all(12)
		style.content_margin_left = 22
		style.content_margin_right = 22
		panel.add_theme_stylebox_override("panel", style)
		var lines := VBoxContainer.new()
		lines.add_theme_constant_override("separation", 0)
		panel.add_child(lines)
		var player := _label(Teams.fixed_name(entry["team"]) if team_match else entry["name"], 26, color.lightened(0.3), false)
		if not team_match:
			Loc.raw(player)
		lines.add_child(player)
		var behind: int = table[0]["total"] - entry["total"]
		lines.add_child(_label(Loc.n("%d Punkte", "%d Punkte", entry["total"]) % entry["total"] if behind == 0
				else Loc.n("%d Punkte Rückstand", "%d Punkte Rückstand", behind) % behind, 17,
				Color(0.9, 0.87, 0.95), false))
		_leaders.add_child(panel)


func _label(text: String, font_size: int, color: Color, title: bool) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.1, 0.02, 0.1))
	label.add_theme_constant_override("outline_size", clampi(font_size / 6, 5, 30))
	if title:
		label.add_theme_font_override("font", TITLE_FONT)
	return label
