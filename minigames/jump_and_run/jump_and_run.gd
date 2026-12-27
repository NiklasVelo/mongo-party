extends Minigame
## Jump and Run: Alle laufen gleichzeitig dieselbe Strecke (eine von drei, zufällig
## pro Runde). Andere Spieler sieht man halbtransparent und ohne Kollision.
## Wer runterfällt, startet am letzten Checkpoint neu.
##
## Wertung: Wer im Ziel ist, nach Zielzeit. Wer es nach TIME_LIMIT nicht geschafft
## hat, nach Fortschritt (weiteste erreichte Stelle auf festem Boden).
## Im Team-Modus zählt der Durchschnitt der Plätze jedes Teams (_team_places), der kleinste gewinnt.
## Ab zwei Teilnehmern endet die Runde auch, wenn nach dem ersten Zieleinlauf nur noch einer läuft.
##
## Server: verfolgt Fortschritt und Zieleinlauf anhand der Positionen und beendet das Spiel.
## Clients: steuern ihre Figur. Checkpoints, Neustart nach Absturz, bröckelnde Platten
##          und Stöße der Drehbalken berechnet jeder Client für seine eigene Figur.
##          Bewegte Teile laufen auf allen Instanzen nach derselben Uhr.

const Teams := preload("res://core/teams.gd")
const CmdLine := preload("res://core/cmdline.gd")
const Courses := preload("res://minigames/jump_and_run/courses.gd")
const CourseBuilder := preload("res://minigames/jump_and_run/course_builder.gd")

const Scenery := preload("res://minigames/jump_and_run/kulisse.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")

const TIME_LIMIT := 140.0
## Lauf- und Sprungtempo gegenüber dem Standard (Sprung ca. 1,9 m hoch, ca. 6 m weit).
const SPEED_FACTOR := 1.2
const JUMP_FACTOR := 1.2
## Deckkraft der anderen Spieler
const GHOST_ALPHA := 0.35
## So weit unter dem tiefsten Punkt der Strecke gilt man als abgestürzt.
const KILL_DEPTH := 4.0
const CRUMBLE_DELAY := 0.5
const CRUMBLE_RESPAWN := 3.0
const KNOCKBACK_SPEED := 10.0
## Zum Schluss fliegen alle außer dem Sieger in die Luft, der Sieger jubelt noch so lange (s)
const CELEBRATE_TIME := 2.0

## Warum die Runde endet
enum End { ALL_DONE, LAST_ONE, TIME }

@onready var _course_root: Node3D = $Course
@onready var _avatars: AvatarSync = $Avatars
@onready var _hud_layer: CanvasLayer = $HudLayer

var _course: Dictionary
var _builder := CourseBuilder.new()
var _camera: ThirdPersonCamera
var _running := false
var _game_over := false
var _clock := 0.0
var _kill_y := -10.0
## Peer-ID -> Zielzeit (auf allen Instanzen)
var _finish_times: Dictionary = {}
## Peer-ID -> weiteste Strecke in Metern (jede Instanz berechnet sie selbst aus den Positionen)
var _progress: Dictionary = {}

# Eigene Figur
var _checkpoint := 0
var _knock_cooldown := 0.0
## Dunkler Fleck senkrecht unter der eigenen Figur: zeigt, wo man landet.
var _blob: MeshInstance3D
## Zustand der bröckelnden Platten: [{ "state": 0 heil / 1 wackelt / 2 weg, "timer": float }]
var _crumble_state: Array = []

# HUD
var _clock_face: HudKit.Clock
var _board: HudKit.Board
var _kit: HudKit.Layer
var _fx: Fx
var _center_label: Label
var _hint_label: Label
var _message_until := 0.0

## Schluss: alle außer dem Sieger sind schon in die Luft geflogen
var _finale := false

# Nur Server
var _end_timer := -1.0
var _ranking: Array = []


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	var index := GameManager.round_seed % Courses.ALL.size()
	if CmdLine.has_flag("course"): # nur zum Testen: --course 0/1/2
		index = clampi(CmdLine.get_value("course").to_int(), 0, Courses.ALL.size() - 1)
	_course = Courses.ALL[index]
	_builder.build(_course_root, _course)
	_fx = Fx.of(self)
	_build_environment()
	_kill_y = _builder.min_y - KILL_DEPTH
	for c in _builder.crumbles:
		_crumble_state.append({ "state": 0, "timer": 0.0 })

	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	for i in p_players.size():
		# Höchstens acht in einer Reihe, mehr passen nicht auf die Startplattform
		var per_row := p_players.size() if p_players.size() <= 8 else ceili(p_players.size() / 2.0)
		var row := i / per_row
		var in_row := mini(per_row, p_players.size() - row * per_row)
		positions.append(Vector3((i % per_row - (in_row - 1) / 2.0) * 0.9, 0.05, 0.5 + row * 1.2))
		facings.append(0.0)
		_progress[p_players[i]] = 0.0
	_avatars.spawn(p_players, positions, facings)
	var own := _avatars.local_avatar
	for avatar: PlayerAvatar in _avatars.avatars.values():
		if avatar != own and own != null:
			avatar.character.set_ghost(GHOST_ALPHA)
	if own:
		own.speed_factor = SPEED_FACTOR
		own.jump_factor = JUMP_FACTOR
		if own.bot:
			own.bot_brain = _bot_brain

	PadPlay.make(self).changed.connect(_fill_hint)
	if not NetworkManager.is_dedicated_server():
		_camera = ThirdPersonCamera.new()
		_camera.collide_with_level = false
		_camera.pitch = -0.35
		add_child(_camera)
		_camera.target = own if own else (_avatars.get_avatar(p_players[0]) if not p_players.is_empty() else null)
		_camera.snap_to_target()
		_build_hud()
		_hud_layer.visible = false
		_kit.visible = false
		if own:
			_build_blob()


func start() -> void:
	_running = true
	_hud_layer.visible = true
	if _kit:
		_kit.visible = true
	MinigameMusic.play(self, MinigameMusic.JUMP)
	if _avatars.local_avatar:
		_avatars.local_avatar.controls_enabled = true
		if can_capture_mouse():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func on_player_left(id: int) -> void:
	rpc_clients(&"_rpc_player_left", id)
	_remove_player(id)


## Jede Strecke hat ihren eigenen Rekord.
func record_variant() -> String:
	return _course["name"]


func force_finish() -> void:
	_end_game()


func _physics_process(delta: float) -> void:
	if _running:
		_clock += delta
	_update_moving_parts()
	_update_progress()
	if _running:
		_update_own(delta)
	# Der Server tickt auch nach "alle im Ziel" weiter (_running ist dann false),
	# sonst läuft die kurze Nachlaufzeit bis zum Spielende nie ab.
	if is_server() and (_running or _end_timer >= 0.0):
		_server_tick(delta)
	if _camera:
		var own := _avatars.local_avatar
		if own:
			own.camera_yaw = _camera.yaw
		_update_blob()
		# Andere Figuren direkt vor der Kamera ausblenden, damit sie nicht die Sicht verdecken
		var eye := _camera.camera.global_position
		for avatar: PlayerAvatar in _avatars.avatars.values():
			if avatar != own and own != null and not _finale:
				avatar.hide_model = avatar.global_position.distance_to(eye) < 3.5
		_update_hud()


# --- Bewegte Teile (alle Instanzen, gleiche Uhr) ------------------------------------------

func _update_moving_parts() -> void:
	for m: Dictionary in _builder.movers:
		if m.has("radius"): # kreisend
			var a: float = m["phase"] + m["speed"] * _clock
			(m["body"] as AnimatableBody3D).position = m["center"] + Vector3(cos(a), 0, sin(a)) * m["radius"]
			continue
		var offset: float = sin(TAU * _clock / m["period"] + m["phase"]) * m["amp"]
		(m["body"] as AnimatableBody3D).position = m["base"] + m["axis"] * offset
	for s: Dictionary in _builder.spinners:
		(s["node"] as Node3D).rotation.y = s["angle0"] + s["speed"] * _clock


# --- Eigene Figur: Checkpoints, Absturz, bröckelnde Platten, Drehbalken ------------------------

func _update_own(delta: float) -> void:
	var own := _avatars.local_avatar
	if own == null or _finish_times.has(own.player_id):
		return
	var pos := own.global_position
	# Absturz -> zurück zum letzten Checkpoint
	if pos.y < _kill_y:
		var cp: Dictionary = _builder.checkpoints[_checkpoint]
		own.teleport(cp["pos"] + Vector3(0, 0.1, 0), 0.0)
		_camera.yaw = 0.0
		Sfx.play("runter", -20.0, 0.05, self)
		_show_message("Zurück zum Checkpoint", 1.0)
		return
	var grounded := own.is_on_floor()
	var foot := Vector2(pos.x, pos.z)
	# Checkpoints
	for i in range(_checkpoint + 1, _builder.checkpoints.size()):
		var cp: Dictionary = _builder.checkpoints[i]
		if grounded and (cp["rect"] as Rect2).has_point(foot) and absf(pos.y - cp["pos"].y) < 1.0:
			_checkpoint = i
			var cloth: MeshInstance3D = cp["flag"].get_node("Cloth")
			# Nur Werte ändern (Emission ist schon an, siehe course_builder._checkpoint_marker)
			var mat := cloth.material_override as StandardMaterial3D
			mat.albedo_color = Color(0.3, 0.9, 0.4)
			mat.emission = Color(0.3, 1.0, 0.45)
			mat.emission_energy_multiplier = 1.8
			Sfx.play("checkpoint", -12.0, 0.0, self)
			_fx.ring(cp["pos"] + Vector3(0, 0.1, 0), Color(0.4, 1.0, 0.5), 3.0)
			_fx.confetti((cp["flag"] as Node3D).global_position + Vector3(0, 2.4, 0), [Color(0.4, 1.0, 0.5), Color.WHITE], 20)
			_show_message("Checkpoint!", 1.0)
	# Bröckelnde Platten
	for i in _builder.crumbles.size():
		var c: Dictionary = _builder.crumbles[i]
		var st: Dictionary = _crumble_state[i]
		match st["state"]:
			0:
				if grounded and (c["rect"] as Rect2).grow(0.2).has_point(foot) and absf(pos.y - c["top"]) < 0.4:
					st["state"] = 1
					st["timer"] = CRUMBLE_DELAY
					_shake(c["body"])
					Sfx.play("broeckeln", -10.0, 0.1, self)
			1:
				st["timer"] -= delta
				if st["timer"] <= 0.0:
					st["state"] = 2
					st["timer"] = CRUMBLE_RESPAWN
					c["body"].collision_layer = 0
					c["body"].visible = false
					_fx.splinters(c["body"].position, _course["crumble"], 16)
			2:
				st["timer"] -= delta
				if st["timer"] <= 0.0:
					st["state"] = 0
					c["body"].collision_layer = 1
					c["body"].visible = true
	# Drehbalken
	_knock_cooldown -= delta
	if _knock_cooldown <= 0.0:
		_check_spinners(own)


func _check_spinners(own: PlayerAvatar) -> void:
	var pos := own.global_position
	for s: Dictionary in _builder.spinners:
		var center: Vector3 = s["center"]
		var half := CourseBuilder.BAR_THICK / 2.0
		# Höhe: Figur (Füße bis Kopf, ca. 1,8 m) überlappt den Balken?
		if pos.y > center.y + half - 0.05 or pos.y + 1.8 < center.y - half:
			continue
		var angle: float = (s["node"] as Node3D).rotation.y
		var dir := Vector3(cos(angle), 0, -sin(angle))
		var length: float = s["length"]
		var rel := Vector3(pos.x - center.x, 0, pos.z - center.z)
		var along := clampf(rel.dot(dir), -length if s["full"] else 0.0, length)
		var closest := dir * along
		if rel.distance_to(closest) > 0.35 + half:
			continue
		# Stoß in Drehrichtung des Balkens an dieser Stelle
		var speed: float = s["speed"]
		var push := Vector3(speed * closest.z, 0, -speed * closest.x)
		if push.length() < 0.1:
			push = rel
		push = push.normalized()
		own.knockback(push * KNOCKBACK_SPEED + Vector3.UP * 5.0)
		_knock_cooldown = 0.6
		Sfx.play("rempler", -8.0, 0.05, self)
		_fx.dust(pos + Vector3(0, 0.8, 0))
		return


func _shake(body: Node3D) -> void:
	var mesh: Node3D = body.get_child(0)
	var tween := create_tween().set_loops(5)
	tween.tween_property(mesh, "position", Vector3(0.07, 0, 0.05), 0.05)
	tween.tween_property(mesh, "position", Vector3(-0.07, 0, -0.05), 0.05)
	tween.finished.connect(func() -> void: mesh.position = Vector3.ZERO)


# --- Fortschritt (alle Instanzen) und Zieleinlauf (Server) ---------------------------------

func _update_progress() -> void:
	var total := -_builder.finish_z
	for id: int in _avatars.avatars:
		var avatar: PlayerAvatar = _avatars.avatars[id]
		var on_ground := avatar.anim in ["idle", "run"] or (avatar.is_local and avatar.is_on_floor())
		if on_ground and avatar.global_position.y > _kill_y + 1.0:
			_progress[id] = maxf(_progress.get(id, 0.0), clampf(-avatar.global_position.z, 0.0, total))


func _server_tick(delta: float) -> void:
	if _game_over:
		return
	for id: int in _avatars.avatars:
		if _finish_times.has(id) or _end_timer >= 0.0:
			continue
		var avatar: PlayerAvatar = _avatars.avatars[id]
		var pos := avatar.global_position
		if avatar.anim in ["idle", "run"] and _builder.finish_rect.has_point(Vector2(pos.x, pos.z)) \
				and pos.y > _builder.finish_y - 0.6:
			_finish_times[id] = _clock
			report_record([id], _clock)
			NetworkManager.log_info("Jump and Run: %s im Ziel nach %.1f s" % [get_player_name(id), _clock])
			_on_finished(id, _clock)
			rpc_clients(&"_rpc_finished", id, _clock)
	var open := 0
	for id in players:
		if _avatars.avatars.has(id) and not _finish_times.has(id):
			open += 1
	# Wer als Einziger noch läuft, ist ohnehin Letzter
	var last_one := open == 1 and players.size() > 1 and not _finish_times.is_empty()
	if _end_timer < 0.0 and (open == 0 or last_one or _clock >= TIME_LIMIT):
		var reason := End.ALL_DONE if open == 0 else (End.LAST_ONE if last_one else End.TIME)
		_end_timer = CELEBRATE_TIME
		# Jetzt festhalten, danach ändert sich nichts mehr an der Wertung
		_ranking = _make_final_ranking()
		var winners: Array = _ranking[0] if not _ranking.is_empty() else []
		_on_round_over(reason, winners)
		rpc_clients(&"_rpc_round_over", reason, winners)
	if _end_timer >= 0.0:
		_end_timer -= delta
		if _end_timer < 0.0:
			_end_game()


func _end_game() -> void:
	if _game_over:
		return
	_game_over = true
	finish(_ranking if not _ranking.is_empty() else _make_final_ranking())


func _make_final_ranking() -> Array:
	return make_team_ranking(_team_places(), false) if is_team_mode() else make_ranking(_scores())


## Wertungszahl je Spieler, höher ist besser.
func _scores() -> Dictionary:
	var score := {}
	for id in players:
		# Im Ziel: immer vor allen anderen, schneller ist besser. Sonst: Fortschritt in Metern.
		# Gezählt werden die Langsameren: make_ranking vergleicht relativ, große Werte minus Zielzeit fielen zusammen.
		if _finish_times.has(id):
			var slower := _finish_times.values().filter(func(time: float) -> bool: return time > _finish_times[id]).size()
			score[id] = -_builder.finish_z + 1.0 + slower
		else:
			score[id] = _progress.get(id, 0.0)
	return score


## Durchschnittlicher Platz je Team, so ist die Teamgröße egal. Wer die Verbindung verloren hat, zählt nicht mit, die anderen
## rücken auf. Ein Team ohne Spieler liegt hinter allen.
func _team_places() -> Array:
	var score := _scores()
	var here := players.filter(func(id: int) -> bool: return NetworkManager.players.has(id))
	# Gleich gut teilt sich die Mitte der Plätze (1, 2,5, 2,5, 4): So ist der Durchschnitt aller immer gleich
	var place := {}
	for id: int in here:
		var better := 0
		var equal := 0
		for other: int in here:
			if is_equal_approx(score[other], score[id]):
				equal += 1
			elif score[other] > score[id]:
				better += 1
		place[id] = better + (equal + 1) / 2.0
	return teams.map(func(team: Array) -> float:
		var members := team.filter(func(id: int) -> bool: return place.has(id))
		var total := 0.0
		for id: int in members:
			total += place[id]
		return total / members.size() if not members.is_empty() else players.size() + 1.0)


@rpc("authority", "call_remote", "reliable")
func _rpc_finished(id: int, time: float) -> void:
	_on_finished(id, time)


@rpc("authority", "call_remote", "reliable")
func _rpc_round_over(reason: End, winners: Array) -> void:
	_on_round_over(reason, winners)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_remove_player(id)


func _on_finished(id: int, time: float) -> void:
	_finish_times[id] = time
	_progress[id] = -_builder.finish_z
	var avatar := _avatars.get_avatar(id)
	if avatar:
		avatar.forced_anim = "cheer"
		_fx.confetti(avatar.global_position + Vector3(0, 2.0, 0))
		if avatar.is_local:
			avatar.controls_enabled = false
			Sfx.play("ziel", -10.0, 0.0, self)
			_show_message(tr("Im Ziel! Platz %d · %s") % [_finish_times.size(), _format_time(time)], 4.0)


func _on_round_over(reason: End, winners: Array) -> void:
	_running = false
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
	match reason:
		End.LAST_ONE:
			_show_message("Rennen vorbei!", 5.0)
		End.TIME:
			_show_message("Zeit um!", 5.0)
	if is_team_mode() and not winners.is_empty():
		var text := Loc.render(winner_message(winner_labels(winners)))
		_show_message((tr("Zeit um!") + "\n" + text) if reason == End.TIME else text, 5.0)
	_play_finale(winners)


## Alle außer den Siegern fliegen in die Luft, die Sieger jubeln.
func _play_finale(winners: Array) -> void:
	_finale = true
	var anyone := false
	for id: int in _avatars.avatars:
		var avatar := _avatars.get_avatar(id)
		avatar.character.set_ghost(1.0) # alle wieder voll sichtbar
		if winners.has(id):
			avatar.hide_model = false
			avatar.forced_anim = "cheer"
			if avatar.is_local and not avatar.is_on_floor():
				# Mitten im Sprung: sicher auf den letzten Checkpoint stellen
				avatar.teleport(_builder.checkpoints[_checkpoint]["pos"] + Vector3(0, 0.1, 0), 0.0)
			continue
		anyone = true
		if not NetworkManager.is_dedicated_server():
			avatar.character.burst(_course_root)
		avatar.visible = false
		avatar.set_physics_process(false)
	if anyone:
		Sfx.play("explosion", -14.0, 0.0, self) # 80 % leiser als bei der Heißen Kartoffel


func _remove_player(id: int) -> void:
	_avatars.remove(id)
	_progress.erase(id)


# --- Testbot -------------------------------------------------------------------------------

## Läuft zum nächsten Punkt der Strecke und springt, wenn er in Reichweite ist.
func _bot_brain(pos: Vector3) -> Vector2:
	var target := pos + Vector3(0, 0, -3)
	for p: Vector3 in _builder.path:
		if p.z < pos.z - 1.2:
			target = p
			break
	var to := Vector2(target.x - pos.x, target.z - pos.z)
	var own := _avatars.local_avatar
	if own and own.is_on_floor() and to.length() < 5.0 and to.length() > 1.8 and randf() < 0.15:
		own.bot_wants_jump = true
	return to.normalized()


# --- Umgebung -------------------------------------------------------------------------------

func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = _course["sky_top"]
	sky_mat.sky_horizon_color = _course["sky_horizon"]
	sky_mat.ground_horizon_color = _course["sky_horizon"]
	sky_mat.ground_bottom_color = (_course["sky_top"] as Color).darkened(0.3)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.44, 0.52)
	# Leichter Dunst: entfernte Teile wirken blasser, das hilft beim Einschätzen der Tiefe
	env.fog_enabled = true
	env.fog_light_color = _course["sky_horizon"]
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.0
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.6, 0.5, 0) # eher flach: Oberseiten nicht zu grell, Seiten mit Kontrast
	sun.shadow_enabled = true
	sun.light_energy = 0.75
	sun.directional_shadow_max_distance = 60.0
	if _course["floor"] == "lava":
		sun.light_color = Color(1.0, 0.75, 0.6)
	add_child(sun)
	# Boden tief unter der Strecke (nur Deko, keine Kollision)
	var length := -_builder.finish_z + 60.0
	var floor_y := _builder.min_y - KILL_DEPTH - 1.0
	match _course["floor"]:
		"lava", "water":
			var plane := MeshInstance3D.new()
			var mesh := PlaneMesh.new()
			mesh.size = Vector2(160, length + 80)
			plane.mesh = mesh
			if _course["floor"] == "lava":
				# Glühende Lava mit treibenden Krustenschollen (gemeinsamer Shader)
				mesh.subdivide_width = 80
				mesh.subdivide_depth = int(mesh.size.y / 2.0)
				var mat := ShaderMaterial.new()
				mat.shader = preload("res://core/shaders/lava.gdshader")
				plane.material_override = mat
				plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				# Wellen-Shader des Fliegers, in Dschungelfarben und mit kürzeren Wellen
				mesh.subdivide_width = 80
				mesh.subdivide_depth = int(mesh.size.y / 2.0)
				var mat := ShaderMaterial.new()
				mat.shader = preload("res://minigames/flieger/water.gdshader")
				mat.set_shader_parameter("deep_color", Color(0.08, 0.36, 0.38))
				mat.set_shader_parameter("shallow_color", Color(0.18, 0.55, 0.5))
				mat.set_shader_parameter("crest_color", Color(0.75, 0.95, 0.88))
				mat.set_shader_parameter("sky_color", Color(0.7, 0.88, 0.82))
				mat.set_shader_parameter("wave_scale", 3.0)
				mat.set_shader_parameter("wave_height", 0.45)
				plane.material_override = mat
				plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			plane.position = Vector3(0, floor_y, -length / 2.0)
			add_child(plane)
	var scenery := Scenery.new()
	add_child(scenery)
	scenery.build(_course["floor"], -_builder.finish_z, floor_y)
	scenery.gate(_builder.finish_line, _course["hazard"])


# --- Landeschatten ------------------------------------------------------------------------

func _build_blob() -> void:
	_blob = MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.42
	mesh.bottom_radius = 0.42
	mesh.height = 0.01
	mesh.radial_segments = 20
	_blob.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0, 0, 0, 0.45)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_blob.material_override = mat
	_blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_blob)


func _update_blob() -> void:
	var own := _avatars.local_avatar
	if _blob == null or own == null:
		return
	var from := own.global_position + Vector3.UP * 0.2
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 40.0, 1)
	query.exclude = [own.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	_blob.visible = not hit.is_empty()
	if hit.is_empty():
		return
	_blob.global_position = hit["position"] + Vector3.UP * 0.02
	var height: float = from.y - hit["position"].y
	_blob.scale = Vector3.ONE * clampf(1.0 - height / 12.0, 0.4, 1.0)


# --- HUD --------------------------------------------------------------------------------

func _build_hud() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(root)
	_kit = HudKit.make(self)
	_clock_face = _kit.add(HudKit.Clock.new(_course["name"]), HudKit.TOP)
	_board = _kit.add(HudKit.Board.new(), HudKit.TOP_RIGHT)
	_board.width = 270.0
	_board.format = func(value: float) -> String: return "%d %%" % roundi(value)
	_center_label = _label(52)
	PartyTheme.make_title(_center_label, 54)
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_center_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	_center_label.position.y -= 120
	root.add_child(_center_label)
	_hint_label = _label(20)
	_fill_hint()
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint_label.position.y -= 50
	root.add_child(_hint_label)


func _fill_hint() -> void:
	if _hint_label:
		_hint_label.text = Keybinds.fill(tr("{move} laufen · {jump} springen · {look}: Kamera"))


func _update_hud() -> void:
	if _board == null:
		return
	_clock_face.set_time(maxf(0.0, TIME_LIMIT - _clock))
	_center_label.visible = Time.get_ticks_msec() / 1000.0 < _message_until
	# Rangliste: im Ziel nach Zeit, sonst nach Fortschritt
	var total := -_builder.finish_z
	var scores := {}
	var extra := {}
	for id: int in _progress:
		scores[id] = roundi(100.0 * _progress[id] / total)
		if _finish_times.has(id):
			extra[id] = { "value": _format_time(_finish_times[id]), "score": 100000.0 - _finish_times[id], "marks": [[&"crown", PartyTheme.GOLD]] }
	if is_team_mode():
		_board.set_rows(HudKit.Scores.rows(self, scores, true, extra), _team_rows())
	else:
		_board.show_scores(self, scores, true, extra)


## Teams nach dem Durchschnitt ihrer Plätze, so wie es gerade steht.
func _team_rows() -> Array:
	var averages := _team_places()
	var order := range(teams.size())
	order.sort_custom(func(a: int, b: int) -> bool: return averages[a] < averages[b] if averages[a] != averages[b] else a < b)
	return order.map(func(i: int) -> Dictionary:
		var gone: bool = averages[i] > players.size()
		return { "team": i, "name": Teams.team_name(i), "color": Teams.team_color(i),
				"value": tr("weg") if gone else "Ø " + Loc.decimal("%.1f" % averages[i]) })


func _show_message(text: String, seconds: float) -> void:
	if _center_label == null:
		return
	_center_label.text = text
	_message_until = Time.get_ticks_msec() / 1000.0 + seconds


func _format_time(seconds: float) -> String:
	return "%d:%04.1f" % [int(seconds) / 60, fmod(seconds, 60.0)]


func _label(size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
