extends Minigame
## Bodenlava: In einem Vulkankrater steigt die Lava immer schneller. Schwebende Basaltblöcke
## führen nach oben. Wer die Lava berührt, ist raus. Wer am längsten durchhält, gewinnt.
## Die Blöcke entstehen aus einer festen Saat (auf allen Rechnern gleich).
## Die Lavahöhe ist eine feste Funktion der Spielzeit, jeder Rechner berechnet sie selbst;
## nur der Server entscheidet, wer sie berührt hat.

const Teams := preload("res://core/teams.gd")
const LavaShader := preload("res://core/shaders/lava.gdshader")

const TIME_LIMIT := 100.0
## So lange steht die Lava noch unter dem Kraterboden
const GRACE := 8.0
const LAVA_START_Y := -1.2
const RATE_START := 0.16
const RATE_END := 0.52
const CRATER_RADIUS := 17.0
const LEVELS := 34
const LEVEL_HEIGHT := 1.05
const BLOCK_THICKNESS := 0.6
const JUMP_FACTOR := 1.15

var _blocks: Array[Dictionary] = [] # {pos: Vector3 (Mitte Oberseite), size: Vector2}
var _alive: Array[int] = []
var _out_time: Dictionary = {}
var _running := false
var _game_over := false
var _elapsed := 0.0
var _lava: MeshInstance3D
var _lava_light: OmniLight3D
var _camera: ThirdPersonCamera
var _spectate_index := 0
var _status_label: Label
var _center_label: Label
var _hint_label: Label
var _feed: VBoxContainer
var _height_bar: Control
var _bot_target := -1
var _glow_mat: StandardMaterial3D
var _bot_last_pos := Vector3.ZERO
var _bot_stuck := 0.0
var _bot_banned := -1
var _bot_retarget := 0.0

@onready var _world: Node3D = $World
@onready var _avatars: AvatarSync = $Avatars
@onready var _hud: Control = %Hud


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_build_crater()
	_alive = p_players.duplicate()
	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	for i in p_players.size():
		var angle := TAU * i / p_players.size()
		var pos := Vector3(cos(angle) * 9.0, 0.05, sin(angle) * 9.0)
		positions.append(pos)
		facings.append(atan2(pos.x, pos.z))
	_avatars.spawn(p_players, positions, facings)
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.jump_factor = JUMP_FACTOR
	var own := _avatars.local_avatar
	if own and own.bot:
		own.bot_brain = _bot_brain
	if not NetworkManager.is_dedicated_server():
		_camera = ThirdPersonCamera.new()
		_camera.collide_with_level = false
		_camera.distance = 8.0
		_camera.pitch = -0.45
		add_child(_camera)
		_camera.target = own if own else _avatars.get_avatar(p_players[0])
		if own:
			_camera.yaw = own.facing
		_camera.snap_to_target()
		_build_hud()


func start() -> void:
	_running = true
	if _avatars.local_avatar:
		_avatars.local_avatar.controls_enabled = true
		if can_capture_mouse():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func on_player_left(id: int) -> void:
	if _alive.has(id):
		_eliminate([id])
	rpc_clients(&"_rpc_player_left", id)
	_avatars.remove(id)


func force_finish() -> void:
	_end_game()


## Lavahöhe zur Spielzeit t: erst Pause, dann immer schneller steigend.
static func lava_height(t: float) -> float:
	var s := maxf(0.0, t - GRACE)
	var span := TIME_LIMIT - GRACE
	# Integral einer linear wachsenden Geschwindigkeit
	return LAVA_START_Y + RATE_START * s + (RATE_END - RATE_START) * s * s / (2.0 * span)


func _process(delta: float) -> void:
	if _running:
		_elapsed += delta
	var lava_y := lava_height(_elapsed)
	if _lava:
		_lava.position.y = lava_y
		_lava_light.position.y = lava_y + 3.0
	if is_server() and _running:
		_server_tick()
	if _camera:
		_update_camera()
		_update_hud()


# --- Server-Logik ------------------------------------------------------------------

func _server_tick() -> void:
	var lava_y := lava_height(_elapsed)
	var burnt: Array[int] = []
	for id in _alive:
		var avatar := _avatars.get_avatar(id)
		if avatar and avatar.global_position.y < lava_y - 0.15:
			burnt.append(id)
	if not burnt.is_empty():
		_eliminate(burnt)
	var solo := players.size() == 1
	var over := _alive.is_empty() if solo else _alive_groups() <= 1
	if over or _elapsed >= TIME_LIMIT:
		_end_game()


func _alive_groups() -> int:
	if not is_team_mode():
		return _alive.size()
	var alive_teams := {}
	for id in _alive:
		alive_teams[get_team_of(id)] = true
	return alive_teams.size()


func _eliminate(ids: Array[int]) -> void:
	for id in ids:
		_out_time[id] = _elapsed
		NetworkManager.log_info("Bodenlava: %s ist raus (%.1f s)" % [get_player_name(id), _elapsed])
	_on_eliminated(ids)
	rpc_clients(&"_rpc_eliminated", ids)


func _end_game() -> void:
	if _game_over or not is_server():
		return
	var score := {}
	for id in players:
		score[id] = _out_time.get(id, 1000000.0)
	_on_game_over(_alive.duplicate())
	rpc_clients(&"_rpc_game_over", _alive)
	if is_team_mode():
		# Ein Team ist so gut wie sein Mitglied, das am längsten durchhält.
		var team_scores: Array = []
		for team: Array in teams:
			var best := 0.0
			for id: int in team:
				best = maxf(best, score.get(id, 0.0))
			team_scores.append(best)
		finish(make_team_ranking(team_scores))
	else:
		finish(make_ranking(score))


# --- Ereignisse ------------------------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_eliminated(ids: Array) -> void:
	var typed: Array[int] = []
	typed.assign(ids)
	_on_eliminated(typed)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_alive.erase(id)
	_avatars.remove(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(winners: Array) -> void:
	var typed: Array[int] = []
	typed.assign(winners)
	_on_game_over(typed)


func _on_eliminated(ids: Array[int]) -> void:
	for id in ids:
		_alive.erase(id)
		_add_feed("%s ist in der Lava gelandet!" % get_player_name(id))
		var avatar := _avatars.get_avatar(id)
		if avatar == null:
			continue
		if _camera:
			_burst(avatar.global_position + Vector3(0, 0.5, 0))
		avatar.hide_model = true
		if avatar.is_local:
			avatar.controls_enabled = false
			if _center_label:
				_center_label.text = "Verbrannt! Du schaust jetzt zu."


func _on_game_over(winners: Array[int]) -> void:
	_running = false
	_game_over = true
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
	for id in winners:
		var avatar := _avatars.get_avatar(id)
		if avatar:
			avatar.forced_anim = "cheer"
	if _center_label == null:
		return
	var names: Array = winners.map(func(id: int) -> String: return get_player_name(id))
	var winning_teams := {}
	for id in winners:
		winning_teams[get_team_of(id)] = true
	if is_team_mode() and winning_teams.size() == 1:
		_center_label.text = "%s gewinnt!" % Teams.team_name(winning_teams.keys()[0])
	elif names.is_empty():
		_center_label.text = "Die Lava hat alle erwischt!"
	elif _elapsed >= TIME_LIMIT and names.size() > 1:
		_center_label.text = "Zeit um!\n%s teilen sich den Sieg" % ", ".join(names)
	else:
		_center_label.text = "%s gewinnt!" % " & ".join(names)


# --- Kamera, Zuschauen, Bot ------------------------------------------------------------

func _update_camera() -> void:
	var own := _avatars.local_avatar
	if own:
		own.camera_yaw = _camera.yaw
	if own and _alive.has(own.player_id) or _alive.is_empty():
		return
	# Zuschauen: Q/E wechseln
	if Input.is_action_just_pressed("spectate_next"):
		_spectate_index += 1
	elif Input.is_action_just_pressed("spectate_prev"):
		_spectate_index -= 1
	var target := _avatars.get_avatar(_alive[posmod(_spectate_index, _alive.size())])
	if target and _camera.target != target:
		_camera.target = target


## Testbot: sucht einen etwas höheren Block in Reichweite, läuft hin und springt.
func _bot_brain(pos: Vector3) -> Vector2:
	var own := _avatars.local_avatar
	var dt := get_physics_process_delta_time()
	_bot_retarget -= dt
	# Feststecken erkennen: kaum bewegt -> anderes Ziel
	_bot_stuck += dt
	if pos.distance_to(_bot_last_pos) > 0.5:
		_bot_last_pos = pos
		_bot_stuck = 0.0
	elif _bot_stuck > 1.0:
		_bot_stuck = 0.0
		_bot_banned = _bot_target
		_bot_target = -1
	if _bot_target < 0 or _bot_retarget <= 0.0:
		_bot_retarget = 1.2
		var best := -1
		var best_score := INF
		for i in _blocks.size():
			var b: Dictionary = _blocks[i]
			var dy: float = b["pos"].y - pos.y
			if dy < 0.3 or dy > 1.3 or i == _bot_banned:
				continue
			var d := Vector2(b["pos"].x - pos.x, b["pos"].z - pos.z).length()
			if d < best_score and d < 25.0:
				best_score = d
				best = i
		_bot_target = best
	if _bot_target < 0:
		own.bot_wants_jump = false
		return Vector2(-pos.x, -pos.z).normalized() if Vector2(pos.x, pos.z).length() > 6.0 else Vector2.ZERO
	var goal: Vector3 = _blocks[_bot_target]["pos"]
	var size: Vector2 = _blocks[_bot_target]["size"]
	var to := Vector2(goal.x - pos.x, goal.z - pos.z)
	# Erst kurz vor der Kante springen (Abstand zur Kante, nicht zur Mitte)
	var edge := to.length() - minf(size.x, size.y) / 2.0
	own.bot_wants_jump = edge < 1.2 and pos.y < goal.y - 0.3 and own.is_on_floor()
	if to.length() < 0.6 and pos.y > goal.y - 0.2:
		_bot_retarget = 0.0
	# Auf kleinen Blöcken nicht übers Ziel hinausschießen
	return to.normalized() * clampf(to.length() / 2.5, 0.35, 1.0)


# --- Krater -----------------------------------------------------------------------------

func _build_crater() -> void:
	_glow_mat = StandardMaterial3D.new()
	_glow_mat.albedo_color = Color(1, 0.4, 0.1)
	_glow_mat.emission_enabled = true
	_glow_mat.emission = Color(1, 0.35, 0.08)
	_glow_mat.emission_energy_multiplier = 1.6
	var stone := SurfaceMaterial.make(Color(0.24, 0.2, 0.2), SurfaceMaterial.Kind.STONE)
	# Kraterboden
	_static_box(Vector3(0, -0.5, 0), Vector3(CRATER_RADIUS * 2.0 + 20.0, 1.0, CRATER_RADIUS * 2.0 + 20.0), stone)
	# Kraterwand: Ring aus hohen, schrägen Felsblöcken
	var segments := 28
	for i in segments:
		var a := TAU * i / segments
		var h := 42.0 + 6.0 * sin(i * 1.7)
		# Weit genug draußen, damit die Kamera nicht in der Wand steckt
		var body := _static_box(Vector3(cos(a), 0, sin(a)) * (CRATER_RADIUS + 10.0) + Vector3(0, h / 2.0 - 2.0, 0),
				Vector3(7.0, h, 6.4), stone)
		body.rotation.y = -a
	# Basaltblöcke nach oben
	var rng := RandomNumberGenerator.new()
	rng.seed = 9172
	var levels: Array = [[Vector3(0, 0, 0)]] # Ebene 0: Boden (Platzhalter in der Mitte)
	for i in 6:
		levels[0].append(Vector3(cos(TAU * i / 6.0) * 9.0, 0, sin(TAU * i / 6.0) * 9.0))
	for level in range(1, LEVELS + 1):
		var y := level * LEVEL_HEIGHT
		var here: Array = []
		# Unten viele Einstiege (jeder Startplatz hat einen Block in der Nähe), oben wenige
		var want := 7 if level <= 2 else (3 if level < LEVELS * 0.6 else 2)
		var tries := 0
		while here.size() < want and tries < 200:
			tries += 1
			var below: Vector3 = levels[level - 1][rng.randi() % levels[level - 1].size()]
			var a := rng.randf() * TAU
			var dist := rng.randf_range(2.6, 4.2)
			var p := Vector3(below.x + cos(a) * dist, y, below.z + sin(a) * dist)
			var max_r := CRATER_RADIUS - 2.0
			if Vector2(p.x, p.z).length() > max_r:
				continue
			var size := Vector2(rng.randf_range(2.2, 3.4), rng.randf_range(2.2, 3.4))
			if level > LEVELS * 0.8:
				size *= 0.85
			if not _free(p, size):
				continue
			_blocks.append({ "pos": p, "size": size })
			here.append(p)
		if here.is_empty():
			here = levels[level - 1]
		levels.append(here)
	# Zeichnen: Basalt mit glühender Unterkante (Farbe wird nach oben etwas kühler)
	for b in _blocks:
		var p: Vector3 = b["pos"]
		var s: Vector2 = b["size"]
		var t := p.y / (LEVELS * LEVEL_HEIGHT)
		var color := Color(0.5, 0.4, 0.36).lerp(Color(0.56, 0.54, 0.56), t)
		_static_box(p - Vector3(0, BLOCK_THICKNESS / 2.0, 0), Vector3(s.x, BLOCK_THICKNESS, s.y),
				SurfaceMaterial.make(color, SurfaceMaterial.Kind.STONE))
		# Glühende Unterseite (von der Lava aufgeheizt)
		var glow := MeshInstance3D.new()
		var gm := BoxMesh.new()
		gm.size = Vector3(s.x - 0.1, 0.08, s.y - 0.1)
		glow.mesh = gm
		glow.position = p - Vector3(0, BLOCK_THICKNESS + 0.03, 0)
		glow.material_override = _glow_mat
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world.add_child(glow)
	# Gipfel-Fahne auf dem höchsten Block
	var top: Dictionary = _blocks[0]
	for b in _blocks:
		if b["pos"].y > top["pos"].y:
			top = b
	var pole := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.1, 2.2, 0.1)
	pole.mesh = pm
	pole.position = top["pos"] + Vector3(0, 1.1, 0)
	_world.add_child(pole)
	var flag := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.8, 0.5, 0.05)
	flag.mesh = fm
	flag.position = top["pos"] + Vector3(0.45, 1.9, 0)
	var flag_mat := StandardMaterial3D.new()
	flag_mat.albedo_color = Color(1, 0.85, 0.2)
	flag_mat.emission_enabled = true
	flag_mat.emission = Color(1, 0.8, 0.2)
	flag_mat.emission_energy_multiplier = 1.5
	flag.material_override = flag_mat
	_world.add_child(flag)
	# Lava
	_lava = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(CRATER_RADIUS * 2.0 + 24.0, CRATER_RADIUS * 2.0 + 24.0)
	plane.subdivide_width = 50
	plane.subdivide_depth = 50
	_lava.mesh = plane
	var lava_mat := ShaderMaterial.new()
	lava_mat.shader = LavaShader
	_lava.material_override = lava_mat
	_lava.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lava.position.y = LAVA_START_Y
	_world.add_child(_lava)
	_lava_light = OmniLight3D.new()
	_lava_light.light_color = Color(1.0, 0.45, 0.15)
	_lava_light.light_energy = 4.0
	_lava_light.omni_range = 26.0
	_lava_light.omni_attenuation = 1.2
	_world.add_child(_lava_light)


## Passt ein Block hierhin? (keine Überschneidung, Kopffreiheit über/unter anderen Blöcken)
func _free(p: Vector3, size: Vector2) -> bool:
	for b in _blocks:
		var q: Vector3 = b["pos"]
		var s: Vector2 = b["size"]
		if absf(q.y - p.y) > 4.2: # genug Kopffreiheit zum Springen
			continue
		if absf(q.x - p.x) < (s.x + size.x) / 2.0 + 0.5 and absf(q.z - p.z) < (s.y + size.y) / 2.0 + 0.5:
			return false
	return true


func _static_box(center: Vector3, size: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = center
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	body.add_child(mi)
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	_world.add_child(body)
	return body


func _burst(pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 30
	p.lifetime = 0.9
	p.direction = Vector3.UP
	p.spread = 50.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0, -14, 0)
	var mesh := SphereMesh.new()
	mesh.radius = 0.12
	mesh.height = 0.24
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(3.0, 1.2, 0.3)
	mesh.material = mat
	p.mesh = mesh
	_world.add_child(p)
	p.global_position = pos
	p.emitting = true
	var tween := create_tween()
	tween.tween_interval(1.5)
	tween.tween_callback(p.queue_free)


# --- HUD -------------------------------------------------------------------------------

func _build_hud() -> void:
	_status_label = _label(28, Color.WHITE)
	_status_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_status_label.position = Vector2(-450, 16)
	_status_label.custom_minimum_size = Vector2(900, 0)
	_hud.add_child(_status_label)
	_center_label = _label(48, Color(1, 0.85, 0.4))
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-500, -160)
	_center_label.custom_minimum_size = Vector2(1000, 0)
	_hud.add_child(_center_label)
	_hint_label = _label(20, Color(1, 1, 1, 0.9))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-600, -40)
	_hint_label.custom_minimum_size = Vector2(1200, 0)
	_hud.add_child(_hint_label)
	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_feed.position = Vector2(-420, 20)
	_feed.custom_minimum_size = Vector2(400, 0)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)
	_height_bar = Control.new()
	_height_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_height_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_height_bar.position = Vector2(30, -170)
	_height_bar.custom_minimum_size = Vector2(60, 340)
	_height_bar.draw.connect(_draw_height_bar)
	_hud.add_child(_height_bar)


func _update_hud() -> void:
	var lava_y := maxf(0.0, lava_height(_elapsed))
	var left := maxf(0.0, TIME_LIMIT - _elapsed)
	if not _game_over:
		var text := "Bodenlava  ·  %d s  ·  noch %d im Spiel" % [ceili(left), _alive.size()]
		if _elapsed < GRACE and _running:
			text = "Die Lava kommt in %d s – klettert nach oben!" % ceili(GRACE - _elapsed)
		_status_label.text = text
	_hint_label.text = "WASD laufen · Leertaste springen · Maus: Kamera" if _elapsed < 12.0 else \
			("Q/E: anderen zuschauen" if _avatars.local_avatar and not _alive.has(local_id()) else "")
	if lava_y > 0.0 and _running and _alive.has(local_id()):
		var own := _avatars.local_avatar
		if own and own.global_position.y - lava_y < 1.6:
			_hint_label.text = "Die Lava ist direkt unter dir!"
	_height_bar.queue_redraw()


## Höhenleiste links: Lava (orange) und die Spieler (Punkte in Spielerfarbe).
func _draw_height_bar() -> void:
	var top := LEVELS * LEVEL_HEIGHT + 2.0
	var h := _height_bar.size.y
	var w := 16.0
	_height_bar.draw_rect(Rect2(0, 0, w, h), Color(0, 0, 0, 0.45))
	var lava_frac := clampf(lava_height(_elapsed) / top, 0.0, 1.0)
	_height_bar.draw_rect(Rect2(0, h * (1.0 - lava_frac), w, h * lava_frac), Color(1.0, 0.4, 0.1))
	for id in _alive:
		var avatar := _avatars.get_avatar(id)
		if avatar == null:
			continue
		var frac := clampf(avatar.global_position.y / top, 0.0, 1.0)
		var y := h * (1.0 - frac)
		var r := 6.5 if id == local_id() else 5.0
		_height_bar.draw_circle(Vector2(w + 12.0, y), r + 1.5, Color.BLACK)
		_height_bar.draw_circle(Vector2(w + 12.0, y), r, NetworkManager.get_player_color(id))


func _add_feed(text: String) -> void:
	if _feed == null:
		return
	var label := _label(20, Color(1, 0.75, 0.5))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.text = text
	_feed.add_child(label)
	var tween := label.create_tween()
	tween.tween_interval(4.0)
	tween.tween_property(label, "modulate:a", 0.0, 1.0)
	tween.tween_callback(label.queue_free)


func _label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 7)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
