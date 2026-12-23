extends Control
## Einleitung beim Spielstart:
##   1. PRESENTS_TIME s: Logo und "Claude + Josh präsentieren"
##   2. CINEMATIC_TIME s: Kamerafahrt über die Scharfschützen-Karte, ein paar
##      Figuren laufen herum. Nach TITLE_AT s erscheint der Titel "Mongo Party".
## Dazu läuft ab dem ersten Moment die Musik. Genau bei MENU_AT s (Höhepunkt der Musik)
## wird finished ausgelöst und das Menü erscheint; die Musik klingt darüber aus.
## Der Übergang ist eine Überblendung ohne Schwarz: main.gd baut das Menü schon bei
## prepare_menu verdeckt auf (dunkler Moment nach dem Logo, dort stört das Laden nicht).
## Ab crossfade_started wird die Kamerafahrt über CROSSFADE s durchsichtig. Im Spiel lässt sie sich nicht überspringen.
## Überspringen beim Start: --no-intro

signal prepare_menu
signal crossfade_started
signal finished

const CharacterScene := preload("res://core/character/character.tscn")
const SniperMap := preload("res://minigames/scharfschuetzen/sniper_map.gd")
const SniperScenery := preload("res://minigames/scharfschuetzen/sniper_kulisse.gd")
const PlayerColors := preload("res://core/player_colors.gd")
const TitleFont := preload("res://assets/fonts/title_font.tres")

const MUSIC := preload("res://assets/musik/intro.mp3")

## Höhepunkt der Musik: In diesem Moment erscheint das Menü.
const MENU_AT := 14.5
## So lange vorher beginnt die Überblendung zum Menü-Hintergrund.
const CROSSFADE := 1.2
const PRESENTS_TIME := 4.0
const CINEMATIC_TIME := MENU_AT - PRESENTS_TIME
const TITLE_AT := 4.0
const FADE := 0.6
const WALKERS := 7
const WALK_SPEED := 2.6
## Farbe des Claude-Logos
const CLAUDE_ORANGE := Color(0.85, 0.47, 0.34)

var _time := 0.0
var _done := false
var _prepared := false
var _crossfading := false
var _background: ColorRect
var _music: AudioStreamPlayer
var _title_shown := false
var _presents: Control
var _cinematic: NativeViewport
var _viewport: SubViewport
var _camera: Camera3D
var _title: Control
var _fade: ColorRect
var _map := SniperMap.new()
## [{ "node": Character, "target": Vector3 }]
var _walkers: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background = ColorRect.new()
	_background.color = Color(0.05, 0.04, 0.07)
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_background)
	_build_cinematic()
	_build_presents()
	_build_title()
	_fade = ColorRect.new()
	_fade.color = Color(0.05, 0.04, 0.07)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	_start_music()


## Die Musik hängt am Elternknoten, damit sie nach der Einleitung über dem Menü ausklingt.
func _start_music() -> void:
	_music = AudioStreamPlayer.new()
	_music.stream = MUSIC
	_music.bus = &"Musik"
	get_parent().add_child.call_deferred(_music)
	_music.ready.connect(_music.play)
	_music.finished.connect(_music.queue_free)


## Zeit seit dem Start, ausgerichtet an der Musik, damit Bild und Ton auch nach einem Ruckler
## (Laden, Shader) zusammenpassen. Die Abspielposition zittert leicht; deshalb läuft die Zeit
## gleichmäßig mit delta und wird nur sanft nachgezogen (nie rückwärts).
func _advance_time(delta: float) -> void:
	if _music.is_inside_tree() and _music.playing:
		var heard := _music.get_playback_position() + AudioServer.get_time_since_last_mix() \
				- AudioServer.get_output_latency()
		var behind := heard - _time
		if behind > 0.15:
			_time = heard
		else:
			_time += delta * clampf(1.0 + behind * 2.0, 0.5, 1.5)
	elif _music.is_inside_tree():
		_time += delta


func _process(delta: float) -> void:
	_advance_time(delta)
	if _time >= MENU_AT:
		_finish()
		return
	# Am Anfang und nach dem Logo über Schwarz blenden
	var to_edge := minf(_time, absf(_time - PRESENTS_TIME))
	_fade.modulate.a = clampf(1.0 - to_edge / FADE, 0.0, 1.0)

	var in_cinematic := _time >= PRESENTS_TIME
	_presents.visible = not in_cinematic
	_cinematic.visible = in_cinematic
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if in_cinematic else SubViewport.UPDATE_DISABLED
	if not in_cinematic:
		var logo: Control = _presents.get_node("Logo")
		logo.rotation = _time * 0.15
		logo.scale = Vector2.ONE * (0.92 + 0.08 * minf(_time / PRESENTS_TIME, 1.0))
		return
	if not _prepared:
		_prepared = true
		prepare_menu.emit()
	_update_crossfade()
	var t := _time - PRESENTS_TIME
	_update_camera(t / CINEMATIC_TIME)
	_update_walkers(delta)
	if t >= TITLE_AT and not _title_shown:
		_show_title()


## Kamerafahrt (samt Titel) wird durchsichtig, darunter steht schon der Menü-Hintergrund.
func _update_crossfade() -> void:
	var start := MENU_AT - CROSSFADE
	if _time < start:
		return
	if not _crossfading:
		_crossfading = true
		# Sonst schiene das Dunkle durch und das Bild würde zwischendurch düster.
		_background.visible = false
		_fade.visible = false
		crossfade_started.emit()
	modulate.a = 1.0 - smoothstep(start, MENU_AT, _time)


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()
	queue_free()


# --- 1. "präsentieren" -------------------------------------------------------------

func _build_presents() -> void:
	_presents = VBoxContainer.new()
	_presents.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_presents.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_presents.grow_vertical = Control.GROW_DIRECTION_BOTH
	_presents.alignment = BoxContainer.ALIGNMENT_CENTER
	_presents.add_theme_constant_override("separation", 28)
	add_child(_presents)
	var logo := Control.new()
	logo.name = "Logo"
	logo.custom_minimum_size = Vector2(180, 180)
	logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	logo.pivot_offset = Vector2(90, 90)
	logo.draw.connect(_draw_logo.bind(logo))
	_presents.add_child(logo)
	var names := Label.new()
	names.text = "Claude + Josh"
	names.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	names.add_theme_font_size_override("font_size", 56)
	names.add_theme_color_override("font_color", Color(0.96, 0.93, 0.88))
	_presents.add_child(names)
	var presents := Label.new()
	presents.text = "präsentieren"
	presents.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	presents.add_theme_font_size_override("font_size", 28)
	presents.add_theme_color_override("font_color", Color(0.75, 0.72, 0.7))
	_presents.add_child(presents)


## Claude-Logo nachgezeichnet: ein Strahlenkranz aus spitz zulaufenden Strahlen.
func _draw_logo(logo: Control) -> void:
	var center := logo.custom_minimum_size / 2.0
	var count := 11
	for i in count:
		var angle := TAU * i / count + 0.2
		var length := 86.0 * (0.78 + 0.22 * fposmod(sin(i * 12.9898) * 43758.5453, 1.0))
		var dir := Vector2(cos(angle), sin(angle))
		var side := dir.orthogonal()
		logo.draw_colored_polygon(PackedVector2Array([
			center + side * 9.0 + dir * 6.0,
			center + dir * length + side * 3.0,
			center + dir * (length + 3.0),
			center + dir * length - side * 3.0,
			center - side * 9.0 + dir * 6.0,
		]), CLAUDE_ORANGE)
	logo.draw_circle(center, 14.0, CLAUDE_ORANGE)


# --- 2. Kamerafahrt -------------------------------------------------------------------

func _build_cinematic() -> void:
	# In echter Bildschirmauflösung rendern (siehe NativeViewport)
	_cinematic = NativeViewport.new()
	_cinematic.visible = false
	_cinematic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_cinematic)
	_viewport = _cinematic.viewport
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var world := Node3D.new()
	_viewport.add_child(world)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.35, 0.55, 0.85)
	sky_mat.sky_horizon_color = Color(0.85, 0.78, 0.7)
	sky_mat.ground_horizon_color = Color(0.85, 0.78, 0.7)
	sky_mat.ground_bottom_color = Color(0.85, 0.78, 0.7)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.72)
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	world.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.75, 0.6, 0)
	sun.light_color = Color(1, 0.92, 0.8)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	world.add_child(sun)

	var map := Node3D.new()
	world.add_child(map)
	_map.build(map)
	var scenery := SniperScenery.new() # Hügel ringsum, Vögel und das Rad des Windrads
	world.add_child(scenery)
	scenery.build(_map.id)

	var colors := range(PlayerColors.COLORS.size())
	colors.shuffle()
	for i in WALKERS:
		var character: Character = CharacterScene.instantiate()
		character.set_color(PlayerColors.get_color(colors[i % colors.size()]))
		character.set_name_visible(false)
		character.anim = "run"
		character.move_speed = 0.3
		world.add_child(character)
		character.position = _random_point(Vector3.ZERO, 22.0)
		_walkers.append({ "node": character, "target": _next_target(character.position) })

	_camera = Camera3D.new()
	_camera.fov = 60.0
	world.add_child(_camera)
	_camera.current = true
	_update_camera(0.0)


## Kamera kreist im Bogen um die Mitte und kommt dabei langsam tiefer und näher.
func _update_camera(progress: float) -> void:
	var p := smoothstep(0.0, 1.0, progress)
	var angle := lerpf(-2.4, -0.6, p)
	var radius := lerpf(36.0, 20.0, p)
	var height := lerpf(22.0, 7.0, p)
	_camera.position = Vector3(cos(angle) * radius, height, sin(angle) * radius)
	_camera.look_at(Vector3(0, lerpf(0.0, 1.5, p), 0))


func _update_walkers(delta: float) -> void:
	for walker: Dictionary in _walkers:
		var node: Character = walker["node"]
		var to_target: Vector3 = walker["target"] - node.position
		to_target.y = 0
		if to_target.length() < 0.3:
			walker["target"] = _next_target(node.position)
			continue
		var dir := to_target.normalized()
		node.position += dir * minf(WALK_SPEED * delta, to_target.length())
		var wanted := atan2(-dir.x, -dir.z) # Figuren schauen nach -Z
		node.rotation.y = lerp_angle(node.rotation.y, wanted, 1.0 - exp(-8.0 * delta))


## Neues Ziel in der Nähe, das auf gerader Linie ohne Hindernis erreichbar ist.
func _next_target(from: Vector3) -> Vector3:
	for attempt in 30:
		var target := _random_point(from, 12.0)
		if target.length() < 26.0 and _line_free(from, target):
			return target
	return from + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))


func _random_point(around: Vector3, radius: float) -> Vector3:
	for attempt in 50:
		var p := around + Vector3(randf_range(-radius, radius), 0, randf_range(-radius, radius))
		if _map.is_free(p):
			return p
	return around


func _line_free(a: Vector3, b: Vector3) -> bool:
	var steps := ceili(a.distance_to(b) / 0.5)
	for i in steps + 1:
		if not _map.is_free(a.lerp(b, float(i) / steps)):
			return false
	return true


# --- Titel ----------------------------------------------------------------------------

func _build_title() -> void:
	_title = VBoxContainer.new()
	_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_title.grow_vertical = Control.GROW_DIRECTION_BOTH
	(_title as VBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	_title.add_theme_constant_override("separation", -40)
	_title.visible = false
	add_child(_title)
	_title.add_child(_title_word("MONGO", Color(1.0, 0.82, 0.2), -0.05))
	_title.add_child(_title_word("PARTY", Color(1.0, 0.33, 0.62), 0.04))


func _title_word(text: String, color: Color, tilt: float) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", TitleFont)
	label.add_theme_font_size_override("font_size", 150)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.16, 0.05, 0.3))
	label.add_theme_constant_override("outline_size", 34)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	label.add_theme_constant_override("shadow_offset_x", 8)
	label.add_theme_constant_override("shadow_offset_y", 10)
	label.rotation = tilt
	return label


## Titel ploppt Wort für Wort auf und wackelt danach leicht.
func _show_title() -> void:
	_title_shown = true
	_title.visible = true
	var tween := create_tween()
	for i in _title.get_child_count():
		var word: Label = _title.get_child(i)
		word.pivot_offset = word.get_combined_minimum_size() / 2.0
		word.scale = Vector2.ZERO
		tween.tween_property(word, "scale", Vector2.ONE, 0.45) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.1 if i > 0 else 0.0)
	var wobble := create_tween().set_loops()
	wobble.tween_property(_title, "scale", Vector2.ONE * 1.04, 0.5).set_trans(Tween.TRANS_SINE)
	wobble.tween_property(_title, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_SINE)
	_title.pivot_offset = _title.size / 2.0
