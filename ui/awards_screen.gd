extends Control
## Verleihung der Spezialpreise vor der Siegerehrung: Der Vorhang geht auf, dann steht für je
## GameManager.AWARD_TIME Sekunden ein Preisträger im Scheinwerferlicht, daneben Medaille, Titel und
## Begründung. Den Takt gibt der Server über die Länge der Phase AWARDS vor.

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const TITLE_FONT := preload("res://assets/fonts/title_font.tres")
const CurtainShader := preload("res://core/shaders/curtain.gdshader")
const CharacterScene := preload("res://core/character/character.tscn")
const PlayerColors := preload("res://core/player_colors.gd")
const AwardIcon := preload("res://ui/award_icon.gd")
const GOLD := Color(1.0, 0.82, 0.3)
const FIGURE_X := -0.75 # Mitte der Figur, wie spot_x im Shader (1 = halbe Bildhöhe)

var _time := 0.0
var _index := -1
var _open := 0.0
var _spot := 0.0
var _color := Color.WHITE
var _material := ShaderMaterial.new()
var _heading: Label
var _view: NativeViewport
var _stage := Node3D.new()
var _figure: Character
var _figure_time := 0.0
var _card: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := ColorRect.new()
	_material.shader = CurtainShader
	back.material = _material
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	_build_stage()
	_heading = _label("SPEZIALPREISE", 104, GOLD, true)
	_heading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_heading)
	_heading.modulate.a = 0.0
	create_tween().tween_property(_heading, "modulate:a", 1.0, 0.25)
	# Wer erst mittendrin dazukommt, steigt beim laufenden Preis ein
	var total: float = GameManager.AWARDS_INTRO + GameManager.awards.size() * GameManager.AWARD_TIME
	_time = clampf(total - GameManager.get_phase_time_left(), 0.0, total)
	Sfx.play("tung_trommel", -10.0, 0.0, self)


func _process(delta: float) -> void:
	_time += delta
	var intro: float = GameManager.AWARDS_INTRO
	var wanted := clampf((_time - intro * 0.6) / 1.1, 0.0, 1.0)
	_open = wanted * wanted * (3.0 - 2.0 * wanted)
	_heading.pivot_offset = _heading.size / 2.0
	_heading.scale = Vector2.ONE * (1.0 + 0.05 * sin(_time * 5.0) + _open * 0.6)
	if _time > intro * 0.6:
		_heading.modulate.a = 1.0 - clampf((_time - intro * 0.6) * 3.0, 0.0, 1.0)
	var index := mini(int((_time - intro) / GameManager.AWARD_TIME), GameManager.awards.size() - 1) if _time >= intro else -1
	if index != _index and index >= 0:
		_show(index)
	# Licht geht kurz aus, wenn der Nächste dran ist
	_spot = lerpf(_spot, 1.0 if _index >= 0 and _figure_time > 0.12 else 0.0, 1.0 - exp(-9.0 * delta))
	_material.set_shader_parameter(&"time", _time)
	_material.set_shader_parameter(&"aspect", size.x / maxf(size.y, 1.0))
	_material.set_shader_parameter(&"open", _open)
	_material.set_shader_parameter(&"spot", _spot * (1.0 + 0.05 * sin(_time * 13.0)))
	_material.set_shader_parameter(&"spot_color", _color)
	_material.set_shader_parameter(&"spot_x", FIGURE_X)
	_move_figure(delta)


## Die Figur springt ins Licht, dreht sich einmal und jubelt.
func _move_figure(delta: float) -> void:
	if _figure == null:
		return
	_figure_time += delta
	var t := clampf(_figure_time / 0.55, 0.0, 1.0)
	_figure.position = Vector3(0, sin(t * PI) * 0.9, 0)
	_figure.rotation.y = (1.0 - pow(1.0 - t, 3.0)) * TAU + sin(_figure_time * 1.6) * 0.22
	_figure.scale = Vector3.ONE * lerpf(0.2, 1.0, minf(t * 1.6, 1.0))
	_figure.anim = "jump" if t < 1.0 else "cheer"


func _show(index: int) -> void:
	_index = index
	_figure_time = 0.0
	_spot = 0.0
	var award: Dictionary = GameManager.awards[index]
	_color = PlayerColors.get_color(award["color"]).lerp(Color(1.0, 0.9, 0.7), 0.35)
	if _figure:
		_figure.queue_free()
	_figure = CharacterScene.instantiate()
	_figure.set_color(PlayerColors.get_color(award["color"]))
	_figure.set_display_name("")
	_figure.set_name_visible(false)
	_stage.add_child(_figure)
	_figure.set_cosmetics(award.get("cosmetics", {}))
	# Wer im Licht steht, darf Emotes machen (GameManager.emotes_allowed)
	for id: int in NetworkManager.players:
		if NetworkManager.get_player_name(id).to_lower() == String(award["name"]).to_lower():
			_figure.follow_emotes(id)
			if id == NetworkManager.local_id():
				_show_emote_hint()
	if _card:
		var old := _card
		var out := old.create_tween().set_parallel()
		out.tween_property(old, "position:x", old.position.x + 260.0, 0.22).set_ease(Tween.EASE_IN)
		out.tween_property(old, "modulate:a", 0.0, 0.2)
		out.chain().tween_callback(old.queue_free)
	_card = _make_card(award)
	add_child(_card)
	Sfx.play("scheinwerfer_an", -4.0, 0.0, self)
	Sfx.play("jubel", -13.0, 0.03, self, 1.0 + index * 0.04)


## Nur beim Preisträger selbst: Hinweis unter der Figur.
func _show_emote_hint() -> void:
	var hint := _label(PadPlay.emote_hint("Deine Bühne! {emote_menu} halten oder 1 bis 8: Emote", "Deine Bühne! {emote_menu}: Emote"), 24, GOLD, false) # loc
	add_child(hint)
	hint.size = Vector2(620, 40)
	hint.position = Vector2(size.x * 0.5 + FIGURE_X * size.y * 0.5 - 310.0, size.y - 64.0)
	hint.position.x = maxf(hint.position.x, 10.0)
	hint.modulate.a = 0.0
	var tween := hint.create_tween()
	tween.tween_property(hint, "modulate:a", 1.0, 0.25).set_delay(0.3)
	tween.tween_interval(GameManager.AWARD_TIME - 0.8)
	tween.tween_property(hint, "modulate:a", 0.0, 0.2)
	tween.tween_callback(hint.queue_free)


## Rechte Bildhälfte: Medaille, Titel des Preises, Name und Begründung nacheinander.
func _make_card(award: Dictionary) -> Control:
	var tint := PlayerColors.get_color(award["color"]).lightened(0.3)
	var card := Control.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.size = Vector2(620, 420)
	card.position = Vector2(size.x * 0.5 - 30.0, (size.y - card.size.y) / 2.0 + 12.0)
	var icon := AwardIcon.new()
	icon.setup(award["id"], 150.0)
	icon.position = Vector2((card.size.x - 150.0) / 2.0, 0)
	icon.pivot_offset = icon.size / 2.0
	card.add_child(icon)
	var title := _label(Loc.render(award["title"]).to_upper(), 58, GOLD, true)
	while title.get_theme_font_size("font_size") > 30 and TITLE_FONT.get_string_size(title.text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, title.get_theme_font_size("font_size")).x > card.size.x - 20.0:
		title.add_theme_font_size_override("font_size", title.get_theme_font_size("font_size") - 2)
	var player := _label(award["name"], 46, tint, true)
	Loc.raw(player)
	var text := _label(Loc.render(award["text"]), 25, Color(0.95, 0.93, 1.0), false)
	var y := 164.0
	var tween := create_tween().set_parallel()
	icon.scale = Vector2.ZERO
	tween.tween_property(icon, "scale", Vector2.ONE, 0.5).set_delay(0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for i in 3:
		var label: Label = [title, player, text][i]
		label.position = Vector2(0, y)
		label.size = Vector2(card.size.x, 70)
		label.pivot_offset = label.size / 2.0
		label.modulate.a = 0.0
		label.scale = Vector2(1.5, 1.5) if i == 0 else Vector2(0.8, 0.8)
		card.add_child(label)
		var wait := 0.3 + i * 0.28
		tween.tween_property(label, "modulate:a", 1.0, 0.2).set_delay(wait)
		tween.tween_property(label, "scale", Vector2.ONE, 0.35).set_delay(wait).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		y += 76.0 if i == 0 else 66.0
	return card


## Figur in eigener, durchsichtiger Ansicht vor dem Vorhang-Shader.
func _build_stage() -> void:
	_view = NativeViewport.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.viewport.own_world_3d = true
	_view.viewport.transparent_bg = true
	add_child(_view)
	_view.viewport.add_child(_stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.55, 0.7)
	var world := WorldEnvironment.new()
	world.environment = env
	world.set_meta("keep_style", true)
	_stage.add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, 160, 0)
	light.light_energy = 1.5
	light.light_color = Color(1.0, 0.94, 0.84)
	_stage.add_child(light)
	var camera := Camera3D.new()
	camera.fov = 40.0
	_stage.add_child(camera)
	# Figur schaut nach -Z. Halbe Bildhöhe an ihrer Stelle: distance * tan(fov / 2)
	var distance := 4.4
	var half := distance * tan(deg_to_rad(camera.fov / 2.0))
	camera.position = Vector3(FIGURE_X * half, 1.25, -distance)
	camera.rotation.y = PI
	camera.current = true


func _label(text: String, font_size: int, color: Color, title: bool) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.08, 0.02, 0.08))
	label.add_theme_constant_override("outline_size", clampi(font_size / 5, 6, 24))
	if title:
		label.add_theme_font_override("font", TITLE_FONT)
	return label
