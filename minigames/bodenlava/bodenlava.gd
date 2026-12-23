extends Minigame
## Bodenlava: In einem Vulkankrater steigt die Lava immer schneller. Schwebende Basaltblöcke
## führen nach oben. Wer die Lava berührt, ist raus. Wer am längsten durchhält, gewinnt.
## Die Blöcke entstehen aus einer festen Saat (auf allen Rechnern gleich).
## Die Lavahöhe ist eine feste Funktion der Spielzeit, jeder Rechner berechnet sie selbst;
## nur der Server entscheidet, wer sie berührt hat.

const Teams := preload("res://core/teams.gd")
const LavaShader := preload("res://core/shaders/lava.gdshader")

## Mutation „Blackout“: Sonne und Himmel sind aus, nur die Lava leuchtet.
const BLACKOUT := "blackout"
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
## Schubsen: wer in jemanden hineinläuft, stupst ihn ein Stück weg (reicht für eine Kante)
const BUMP_DISTANCE := 0.85
const BUMP_MIN_SPEED := 2.0
const BUMP_SPEED := 5.5
const BUMP_UP := 2.2
const BUMP_COOLDOWN := 0.7

## {pos (Mitte Oberseite, Ruhelage), size, kind ("static"/"move"/"crumble"), level, axis, amp,
##  period, phase, body, base, state (0 heil, 1 wackelt, 2 weg), timer}
var _blocks: Array[Dictionary] = []
## Uhr für bewegte Blöcke (läuft ab dem Laden auf allen Rechnern)
var _clock := 0.0
var _alive: Array[int] = []
var _out_time: Dictionary = {}
var _running := false
var _game_over := false
var _elapsed := 0.0
var _lava: MeshInstance3D
var _lava_light: OmniLight3D
var _lava_sound: AudioStreamPlayer # lauter, je näher die Lava ist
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
var _bump_ready: Dictionary = {} # Opfer -> frühester nächster Stupser (ms), lokal

@onready var _world: Node3D = $World
@onready var _avatars: AvatarSync = $Avatars
@onready var _hud: Control = %Hud


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_build_crater()
	if has_mutation(BLACKOUT) and not NetworkManager.is_dedicated_server():
		_lights_out()
	_alive = p_players.duplicate()
	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	for i in p_players.size():
		var angle := TAU * i / p_players.size()
		var pos := _free_start(angle)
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
		_lava_sound = Sfx.loop("lava", self)
		_build_hud()


func _lights_out() -> void:
	$Sun.visible = false
	var world: WorldEnvironment = $WorldEnvironment
	# Eigene Kopie: Das Environment der Szene teilen sich alle späteren Runden
	var env: Environment = world.environment.duplicate()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.006, 0.01)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.42, 0.6)
	env.ambient_light_energy = 0.42
	env.fog_light_color = Color(0.1, 0.03, 0.02)
	world.environment = env
	# Die Unterseiten glimmen nur noch, sonst sähe man jeden Block sofort
	_glow_mat.albedo_color = Color(0.25, 0.08, 0.03)
	_glow_mat.emission_energy_multiplier = 0.3
	_lava_light.light_energy = 7.0
	_lava_light.omni_range = 30.0
	(_lava.material_override as ShaderMaterial).set_shader_parameter("glow_energy", 3.4)


## Startplatz in dieser Richtung: möglichst 9 m von der Mitte, aber nicht in einem Block.
func _free_start(angle: float) -> Vector3:
	var dir := Vector3(cos(angle), 0, sin(angle))
	for step: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.0, -2.0, 3.0, -3.0, 4.0, -4.0, 5.0, 6.0]:
		var pos := dir * (9.0 + step)
		var free := true
		for b in _blocks:
			var p: Vector3 = b["pos"]
			var size: Vector2 = b["size"]
			if p.y - BLOCK_THICKNESS < 2.0 and absf(p.x - pos.x) < size.x / 2.0 + 0.6 and absf(p.z - pos.z) < size.y / 2.0 + 0.6:
				free = false
				break
		if free:
			return pos + Vector3(0, 0.05, 0)
	return dir * 9.0 + Vector3(0, 0.05, 0)


func start() -> void:
	_running = true
	MinigameMusic.play(self, MinigameMusic.JUMP)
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


func _physics_process(delta: float) -> void:
	# Erst ab „Los!“, nicht ab dem Laden: Sonst stünden die bewegten Blöcke auf jedem Rechner woanders
	if _running:
		_clock += delta
	for b in _blocks:
		if b["kind"] == "move":
			var off: float = sin(TAU * _clock / b["period"] + b["phase"]) * b["amp"]
			(b["body"] as Node3D).position = b["base"] + b["axis"] * off
		elif b["state"] == 1:
			# Wackeln vor dem Einbrechen
			var v: Node3D = b["body"].get_node("Visual")
			v.position = Vector3(randf_range(-0.06, 0.06), randf_range(-0.03, 0.03), randf_range(-0.06, 0.06))


func _process(delta: float) -> void:
	if _running:
		_elapsed += delta
		_bump_tick()
	var lava_y := lava_height(_elapsed)
	if _lava:
		_lava.position.y = lava_y
		_lava_light.position.y = lava_y + 3.0
	if _lava_sound and is_instance_valid(_camera.target):
		var height := maxf(0.0, _camera.target.global_position.y - lava_y)
		_lava_sound.volume_db = lerpf(-9.0, -28.0, minf(height / 12.0, 1.0))
	if is_server() and _running:
		_server_tick()
	if _camera:
		_update_camera()
		_update_hud()


# --- Schubsen ------------------------------------------------------------------------

## Lokal: läuft die eigene Figur in eine andere hinein, meldet sie einen Stupser.
func _bump_tick() -> void:
	var own := _avatars.local_avatar
	if own == null or not _alive.has(own.player_id):
		return
	var vel := Vector3(own.velocity.x, 0, own.velocity.z)
	if vel.length() < BUMP_MIN_SPEED:
		return
	var now := Time.get_ticks_msec()
	for id in _alive:
		if id == own.player_id or now < int(_bump_ready.get(id, 0)):
			continue
		if is_team_mode() and get_team_of(id) == get_team_of(own.player_id):
			continue
		var other := _avatars.get_avatar(id)
		if other == null:
			continue
		var offset := other.global_position - own.global_position
		if absf(offset.y) > 1.0:
			continue
		offset.y = 0.0
		if offset.length() > BUMP_DISTANCE or offset.length() < 0.01:
			continue
		if vel.normalized().dot(offset.normalized()) < 0.3:
			continue # nur wer auf den anderen zuläuft
		_bump_ready[id] = now + int(BUMP_COOLDOWN * 1000.0)
		rpc_server(&"_rpc_bump", id, (offset.normalized() + vel.normalized()).normalized())


@rpc("any_peer", "call_remote", "reliable")
func _rpc_bump(victim: int, dir: Vector3) -> void:
	if not is_server() or not _running:
		return
	var attacker := get_sender_id()
	if not _alive.has(attacker) or not _alive.has(victim) or attacker == victim:
		return
	var a := _avatars.get_avatar(attacker)
	var v := _avatars.get_avatar(victim)
	if a == null or v == null or a.global_position.distance_to(v.global_position) > 2.5:
		return
	dir.y = 0.0
	if not dir.is_finite() or dir.length() < 0.1:
		return
	# Abklingzeit auch hier prüfen (etwas großzügiger wegen schwankender Laufzeiten)
	if not NetworkManager.allow_request(attacker, "bump_%d" % victim, int((BUMP_COOLDOWN - 0.2) * 1000.0)):
		return
	var impulse := dir.normalized() * BUMP_SPEED + Vector3.UP * BUMP_UP
	_on_bumped(victim, impulse)
	rpc_clients(&"_rpc_bumped", victim, impulse)


@rpc("authority", "call_remote", "reliable")
func _rpc_bumped(victim: int, impulse: Vector3) -> void:
	_on_bumped(victim, impulse)


func _on_bumped(victim: int, impulse: Vector3) -> void:
	var avatar := _avatars.get_avatar(victim)
	if avatar:
		Sfx.play_at("rempler", avatar.global_position, -8.0, 8.0)
	if avatar and avatar.is_local and _alive.has(victim):
		avatar.knockback(impulse)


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
	_crumble_tick()
	var solo := players.size() == 1
	var over := _alive.is_empty() if solo else _alive_groups() <= 1
	if over or _elapsed >= TIME_LIMIT:
		_end_game()


## Bröckelnde Blöcke: betreten -> 0,7 s wackeln -> weg -> nach 5 s wieder da.
func _crumble_tick() -> void:
	var delta := get_process_delta_time()
	for i in _blocks.size():
		var b: Dictionary = _blocks[i]
		if b["kind"] != "crumble":
			continue
		match int(b["state"]):
			0:
				var top := _block_top(i)
				var s: Vector2 = b["size"]
				for id in _alive:
					var avatar := _avatars.get_avatar(id)
					if avatar == null:
						continue
					var p := avatar.global_position
					if absf(p.y - top.y) < 0.35 and absf(p.x - top.x) < s.x / 2.0 + 0.2 and absf(p.z - top.z) < s.y / 2.0 + 0.2:
						b["timer"] = 0.7
						_on_crumble(i, 1)
						rpc_clients(&"_rpc_crumble", i, 1)
						break
			1, 2:
				b["timer"] -= delta
				if b["timer"] <= 0.0:
					var next := 2 if b["state"] == 1 else 0
					b["timer"] = 5.0
					_on_crumble(i, next)
					rpc_clients(&"_rpc_crumble", i, next)


@rpc("authority", "call_remote", "reliable")
func _rpc_crumble(i: int, state: int) -> void:
	_on_crumble(i, state)


func _on_crumble(i: int, state: int) -> void:
	if i < 0 or i >= _blocks.size():
		return
	var b: Dictionary = _blocks[i]
	b["state"] = state
	var body: StaticBody3D = b["body"]
	var v: Node3D = body.get_node("Visual")
	match state:
		1:
			Sfx.play_at("broeckeln", body.global_position, -8.0, 6.0)
		2:
			Sfx.play_at("faellt", body.global_position, -10.0, 6.0)
			body.collision_layer = 0
			v.position = Vector3.ZERO
			var tween := v.create_tween()
			tween.tween_property(v, "position:y", -3.0, 0.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			tween.parallel().tween_property(v, "scale", Vector3.ONE * 0.6, 0.6)
			tween.tween_callback(func() -> void: v.visible = false)
		0:
			body.collision_layer = 1
			v.position = Vector3.ZERO
			v.visible = true
			v.scale = Vector3.ONE * 0.2
			v.create_tween().tween_property(v, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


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
			Sfx.play_at("zischen", avatar.global_position, -3.0, 15.0)
		avatar.hide_model = true
		if avatar.is_local:
			avatar.controls_enabled = false
			if _center_label:
				_center_label.text = "Verbrannt! Du schaust jetzt zu."
				var tween := create_tween()
				tween.tween_interval(3.5)
				tween.tween_callback(func() -> void:
					if not _game_over:
						_center_label.text = "")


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
	show_spectating(_alive[posmod(_spectate_index, _alive.size())])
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
			var top := _block_top(i)
			var dy: float = top.y - pos.y
			if dy < 0.3 or dy > 1.4 or i == _bot_banned or int(b["state"]) == 2:
				continue
			var d := Vector2(top.x - pos.x, top.z - pos.z).length()
			if d < best_score and d < 25.0:
				best_score = d
				best = i
		_bot_target = best
	if _bot_target < 0:
		own.bot_wants_jump = false
		return Vector2(-pos.x, -pos.z).normalized() if Vector2(pos.x, pos.z).length() > 6.0 else Vector2.ZERO
	var goal := _block_top(_bot_target)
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
	_generate_blocks()
	if is_server():
		var top_level := 0
		for b in _blocks:
			top_level = maxi(top_level, b["level"])
		NetworkManager.log_info("Bodenlava: %d Blöcke, oberste Ebene %d, Wege je Ebene %s, entfernte Sackgassen %d" % [_blocks.size(), top_level, str(_paths_per_level), _dead_ends])
	for i in _blocks.size():
		_build_block(i)
	# Gipfel-Fahne auf dem höchsten Block
	var top: Dictionary = _blocks[0]
	for b in _blocks:
		if b["pos"].y > top["pos"].y and b["kind"] == "static":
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


## Blöcke erzeugen (feste Saat). Regel: Jeder Block hat auf der nächsten Ebene mindestens
## einen Block in Sprungweite. So führt (fast) jeder Weg nach oben und niemand läuft
## unverdient in eine Sackgasse. Ebene 1 ist vom Kraterboden aus überall erreichbar.
const MIN_PATHS := 4
var _dead_ends := 0
## Getrennte Wege je Ebene (für das Log)
var _paths_per_level: Array[int] = []


func _generate_blocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9172
	var previous: Array[int] = []
	# Ebene 1: Ring aus Einstiegen
	for k in 8:
		var a := TAU * k / 8.0 + rng.randf_range(-0.2, 0.2)
		var r := rng.randf_range(5.0, 11.0)
		var b := _random_block(rng, Vector3(cos(a) * r, _level_y(rng, 1), sin(a) * r), 1, false)
		if _free(b):
			_blocks.append(b)
			previous.append(_blocks.size() - 1)
	for level in range(2, LEVELS + 1):
		var here: Array[int] = []
		var parents := previous.duplicate()
		_shuffle(parents, rng)
		for parent_index: int in parents:
			# Jeder Weg bekommt einen eigenen Block, damit es mehrere getrennte Wege nach oben
			# gibt. Nur wenn kein Platz ist, schließt er an einen erreichbaren Block an.
			if _place_child(rng, parent_index, level, here, 60, false):
				continue
			var merged := false
			for other: int in here:
				if _reachable(_blocks[parent_index], _blocks[other]):
					merged = true
					break
			# Zweiter, gründlicher Versuch: kleiner fester Block, jede Richtung
			if not merged and not _place_child(rng, parent_index, level, here, 300, true):
				_dead_ends += 1
		# Abzweigungen, damit immer mindestens MIN_PATHS Wege nebeneinander bestehen
		var tries := 0
		while here.size() < MIN_PATHS and tries < 40 and not previous.is_empty():
			tries += 1
			_place_child(rng, previous[rng.randi() % previous.size()], level, here, 40, false)
		if here.is_empty():
			break
		_paths_per_level.append(here.size())
		previous = here
	_prune_dead_ends()


## Entfernt Blöcke, von denen kein Block der nächsten Ebene erreichbar ist (außer ganz
## oben), so lange, bis es keine Sackgasse mehr gibt. Niemand landet in einer Falle.
func _prune_dead_ends() -> void:
	var top := 0
	for b: Dictionary in _blocks:
		top = maxi(top, b["level"])
	var changed := true
	while changed:
		changed = false
		for i in range(_blocks.size() - 1, -1, -1):
			var b: Dictionary = _blocks[i]
			if b["level"] >= top:
				continue
			var ok := false
			for other: Dictionary in _blocks:
				if other["level"] == b["level"] + 1 and _reachable(b, other):
					ok = true
					break
			if not ok:
				_blocks.remove_at(i)
				_dead_ends += 1
				changed = true


## Setzt über dem Block parent_index einen erreichbaren Block auf die Ebene level.
func _place_child(rng: RandomNumberGenerator, parent_index: int, level: int, here: Array[int],
		attempts: int, small: bool) -> bool:
	var parent: Dictionary = _blocks[parent_index]
	var pp: Vector3 = parent["pos"]
	for attempt in attempts:
		var a := rng.randf() * TAU
		if not small:
			# Grob im Kreis um die Mitte weiterklettern (Wege bleiben verteilt)
			a = lerp_angle(a, atan2(pp.z, pp.x) + PI / 2.0, 0.35)
		if Vector2(pp.x, pp.z).length() > CRATER_RADIUS - 6.0:
			a = lerp_angle(a, atan2(-pp.z, -pp.x), 0.5)
		var b := _random_block(rng, Vector3.ZERO, level, level > 2 and not small)
		if small:
			b["size"] = Vector2(rng.randf_range(1.4, 1.9), rng.randf_range(1.4, 1.9))
		var reach: float = _half_extent(parent, a) + _half_extent(b, a + PI) + rng.randf_range(0.4, 1.6)
		b["pos"] = Vector3(pp.x + cos(a) * reach, _level_y(rng, level), pp.z + sin(a) * reach)
		if Vector2(b["pos"].x, b["pos"].z).length() > CRATER_RADIUS - 2.0:
			continue
		if not _reachable(parent, b) or not _free(b):
			continue
		_blocks.append(b)
		here.append(_blocks.size() - 1)
		return true
	return false


func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t = arr[i]
		arr[i] = arr[j]
		arr[j] = t


func _level_y(rng: RandomNumberGenerator, level: int) -> float:
	return level * LEVEL_HEIGHT + rng.randf_range(-0.12, 0.08)


## Zufälliger Block: Größe (klein, mittel, groß, langer Steg) und Art (fest, bewegt, bröckelnd).
func _random_block(rng: RandomNumberGenerator, pos: Vector3, level: int, allow_special: bool) -> Dictionary:
	var size: Vector2
	var roll := rng.randf()
	if roll < 0.25:
		size = Vector2(rng.randf_range(1.4, 1.9), rng.randf_range(1.4, 1.9))
	elif roll < 0.7:
		size = Vector2(rng.randf_range(2.2, 3.2), rng.randf_range(2.2, 3.2))
	elif roll < 0.85:
		size = Vector2(rng.randf_range(3.6, 4.6), rng.randf_range(3.2, 4.2))
	else:
		size = Vector2(rng.randf_range(4.0, 5.2), rng.randf_range(1.2, 1.6))
		if rng.randf() < 0.5:
			size = Vector2(size.y, size.x)
	if level > LEVELS * 0.75:
		size *= 0.85
	var kind := "static"
	var special := rng.randf()
	if allow_special and special < 0.15:
		kind = "move"
	elif allow_special and special < 0.3:
		kind = "crumble"
	var a := rng.randf() * TAU
	return { "pos": pos, "size": size, "kind": kind, "level": level,
			"axis": Vector3(cos(a), 0, sin(a)), "amp": rng.randf_range(0.8, 1.4) if kind == "move" else 0.0,
			"period": rng.randf_range(3.5, 6.0), "phase": rng.randf() * TAU }


## Halbe Ausdehnung eines Blocks in Richtung a (für den Abstand beim Platzieren).
func _half_extent(b: Dictionary, a: float) -> float:
	var s: Vector2 = b["size"]
	return absf(cos(a)) * s.x / 2.0 + absf(sin(a)) * s.y / 2.0 + float(b["amp"])


## Kann man von a nach b springen? (höher, Kantenabstand klein genug, auch bei Bewegung)
func _reachable(a: Dictionary, b: Dictionary) -> bool:
	var dy: float = b["pos"].y - a["pos"].y
	if dy < 0.4 or dy > 1.35:
		return false
	var sa: Vector2 = a["size"]
	var sb: Vector2 = b["size"]
	var gx := maxf(0.0, absf(b["pos"].x - a["pos"].x) - (sa.x + sb.x) / 2.0)
	var gz := maxf(0.0, absf(b["pos"].z - a["pos"].z) - (sa.y + sb.y) / 2.0)
	return Vector2(gx, gz).length() + float(a["amp"]) + float(b["amp"]) <= 2.0


## Passt ein Block hierhin? (keine Überschneidung, Kopffreiheit über/unter anderen Blöcken)
func _free(nb: Dictionary) -> bool:
	var p: Vector3 = nb["pos"]
	var size: Vector2 = nb["size"]
	for b in _blocks:
		var q: Vector3 = b["pos"]
		var s: Vector2 = b["size"]
		if absf(q.y - p.y) > 4.2: # genug Kopffreiheit zum Springen
			continue
		var margin := 0.5 + float(b["amp"]) + float(nb["amp"])
		if absf(q.x - p.x) < (s.x + size.x) / 2.0 + margin and absf(q.z - p.z) < (s.y + size.y) / 2.0 + margin:
			return false
	return true


func _build_block(i: int) -> void:
	var b: Dictionary = _blocks[i]
	var p: Vector3 = b["pos"]
	var s: Vector2 = b["size"]
	var t := p.y / (LEVELS * LEVEL_HEIGHT)
	var color := Color(0.5, 0.4, 0.36).lerp(Color(0.56, 0.54, 0.56), t)
	match b["kind"]:
		"move":
			color = Color(0.36, 0.4, 0.5)
		"crumble":
			color = Color(0.72, 0.5, 0.32)
	var body: PhysicsBody3D
	if b["kind"] == "move":
		var anim := AnimatableBody3D.new()
		anim.sync_to_physics = true
		body = anim
	else:
		body = StaticBody3D.new()
	body.position = p - Vector3(0, BLOCK_THICKNESS / 2.0, 0)
	var visual := Node3D.new()
	visual.name = "Visual"
	body.add_child(visual)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(s.x, BLOCK_THICKNESS, s.y)
	mi.mesh = mesh
	mi.material_override = SurfaceMaterial.make(color, SurfaceMaterial.Kind.STONE)
	visual.add_child(mi)
	# Glühende Unterseite (von der Lava aufgeheizt); bröckelnde Blöcke mit Glutrissen oben
	var glow := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(s.x - 0.1, 0.08, s.y - 0.1)
	glow.mesh = gm
	glow.position.y = -BLOCK_THICKNESS / 2.0 - 0.03
	glow.material_override = _glow_mat
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.add_child(glow)
	if b["kind"] == "crumble":
		for k in 3:
			var crack := MeshInstance3D.new()
			var cm := BoxMesh.new()
			cm.size = Vector3(s.x * 0.8, 0.02, 0.07) if k % 2 == 0 else Vector3(0.07, 0.02, s.y * 0.8)
			crack.mesh = cm
			crack.position = Vector3((k - 1) * s.x * 0.2, BLOCK_THICKNESS / 2.0 + 0.005, (1 - k) * s.y * 0.15)
			crack.rotation.y = 0.3 * (k - 1)
			crack.material_override = _glow_mat
			visual.add_child(crack)
	var shape := BoxShape3D.new()
	shape.size = Vector3(s.x, BLOCK_THICKNESS, s.y)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	_world.add_child(body)
	b["body"] = body
	b["base"] = body.position
	b["state"] = 0 # 0 heil, 1 wackelt, 2 weg
	b["timer"] = 0.0


## Aktuelle Oberseite eines Blocks (bewegte Blöcke!).
func _block_top(i: int) -> Vector3:
	var body: Node3D = _blocks[i]["body"]
	return body.position + Vector3(0, BLOCK_THICKNESS / 2.0, 0)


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
	p.emitting = false # erst am Zielort starten, sonst pufft es am Ursprung (Kartenmitte)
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
	_hint_label.text = Keybinds.fill("{move} laufen · {jump} springen · Maus: Kamera") if _elapsed < 12.0 else \
			(Keybinds.fill("{spectate_prev}/{spectate_next}: anderen zuschauen") if _avatars.local_avatar and not _alive.has(local_id()) else "")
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
