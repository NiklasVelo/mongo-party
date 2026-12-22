extends Minigame
## Flugzeuge abschießen: Nachts fliegen feindliche Verbände über die Stellungen. Jedes Team hat
## 2-cm-Flak 38 und Flakscheinwerfer (so viele Geräte wie Spieler, je Team genau ein Scheinwerfer). Die
## Scheinwerfer suchen den Himmel ab, die Flak schießt mit Kreisvisier und Vorhalt. Alle schießen
## auf dieselben Flugzeuge; den Abschuss bekommt das Team mit dem letzten Treffer.
## Bomber 3 Punkte, Jäger 4. Nach 2:30 gewinnt das Team mit den meisten Punkten.
## Zu Beginn steht jedes Team in der Mitte seiner Geräte; jeder sucht sich ein freies aus und setzt
## sich mit E daran. Wer nach Rules.PREP_TIME = 20 s noch steht, wird an ein freies gesetzt, dann
## kommen die ersten Flugzeuge. Mit E steht man auch wieder auf (neben dem Gerät) und kann sich ein
## anderes freies aussuchen (Idee von bscjannis); wer schon einmal saß, wird nicht mehr hingesetzt.
## Gerichtet wird mit W/A/S/D (Handräder), nicht mit der Maus. Ab und zu schießt in der Ferne
## Schein-Flak (nur Leuchtspuren und Knall, ohne Wirkung), damit es nach mehr Batterien aussieht.
##
## Netz: Flugplan und Flugbahnen rechnen alle aus der Saat (rules.gd) und der Spielzeit, die
## Clients schätzen dazu die Serveruhr (ServerClock). Clients schicken ihre Richtung (15/s) und
## jeden Schuss mit der Spielzeit, zu der er fiel; der Server rechnet die Granate ab diesem
## Zeitpunkt nach (höchstens MAX_REWIND zurück), prüft die Treffer und meldet Treffer und Abschüsse.
## Leuchtspuren und Lichtkegel zeichnet jeder Client selbst.

const Rules := preload("rules.gd")
const Flak38 := preload("flak38.gd")
const Searchlight := preload("searchlight.gd")
const PlaneModel := preload("plane_model.gd")
const Field := preload("field.gd")
const ServerClock := preload("res://minigames/shared/server_clock.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const CmdLine := preload("res://core/cmdline.gd")
const Teams := preload("res://core/teams.gd")
const NightSky := preload("night_sky.gdshader")

const AIM_SEND := 1.0 / 15.0
const MAX_REWIND := 0.4
## Feinrichten (rechte Maustaste): so viel langsamer
const FINE := 0.3
## Richtgeschwindigkeit (rad/s) und Beschleunigung (rad/s²): Die Flak dreht flott, der schwere
## Scheinwerfer träge (aber 60 % flotter als früher: 0,7/0,5 rad/s, 2,2 rad/s²).
const FLAK_SPEED := Vector2(1.35, 1.0)
const FLAK_ACCEL := 7.0
const LIGHT_SPEED := Vector2(1.12, 0.8)
const LIGHT_ACCEL := 3.52
const MAX_TRACERS := 512
const MOON_DIR := Vector3(0.42, 0.38, -0.82)
## Sperre nach Hinsetzen/Aufstehen (s), damit ein Doppeltipp auf E nicht gleich wieder umschaltet
const SEAT_LOCK := 0.6
## Wo man nach dem Aufstehen steht: neben dem Gerät (zur Mitte des Teams hin, innerhalb SIT_RANGE)
const LEAVE_OFFSET := Vector3(0.0, 0.0, 2.3)

# Gemeinsam
var _rules := Rules.new()
var _models: Array[Node3D] = [] # je Station Flak38 oder Searchlight
var _aim: Array[Vector2] = [] # angezeigte Richtung je Station (yaw, pitch)
var _aim_target: Array[Vector2] = [] # empfangen bzw. eigenes Ziel
var _aim_speed: Array[Vector2] = []
var _characters: Dictionary = {} # Spieler-ID -> Character
var _plane_models: Array = [] # je Flugzeug PlaneModel (nur mit Bild)
var _team_score: Array[int] = []
var _running := false
var _over := false
var _avatars: AvatarSync
var _seated: Dictionary = {} # Spieler-ID -> sitzt am Gerät
var _ever_seated: Dictionary = {} # Spieler-ID -> saß schon einmal (wird nach PREP_TIME nicht mehr hingesetzt)
var _players: Array[int] = []

# Server
var _start_local := 0.0
var _shells: Array = [] # { "origin", "dir", "t0", "t", "station" }
var _last_shot: Dictionary = {} # Station -> Spielzeit
var _server_mag: Dictionary = {} # Station -> Schuss im Magazin
var _server_reload: Dictionary = {} # Station -> Spielzeit, ab der wieder voll
var _last_hit_team: Dictionary = {} # Flugzeug -> Team
var _kills: Dictionary = {} # Spieler-ID -> Abschüsse
var _aims_send := 0.0
var _seat_changed: Dictionary = {} # Spieler-ID -> Spielzeit des letzten Hinsetzens/Aufstehens

# Client
var _clock := ServerClock.new()
var _clock_left := 0.0
var _start_server := -1.0
var _own := -1 # Station, an der man sitzt (-1 = noch zu Fuß oder Zuschauer)
var _team := -1 # eigenes Team (-1 = Zuschauer)
var _is_bot := false
var _camera: Camera3D
var _mag := Rules.MAGAZINE
var _reload_left := 0.0
var _fire_cd := 0.0
var _aim_send_left := 0.0
var _seat_lock_left := 0.0 # eigene Sperre nach Hinsetzen/Aufstehen
var _own_speed := Vector2.ZERO
var _tracers: Array = [] # { "origin", "dir", "t0", "station" (-1 = Schein-Flak) }
var _tracer_mm: MultiMeshInstance3D
var _bursts: Array[MeshInstance3D] = []
var _burst_left: Array[float] = []
var _burst_next := 0
var _crash_lights: Array[OmniLight3D] = []
var _crashed: Dictionary = {} # Flugzeug -> schon aufgeschlagen
var _gear_sound: AudioStreamPlayer
var _hum_sound: AudioStreamPlayer
var _bot_target := -1
var _bot_think := 0.0
var _bot_error := Vector2.ZERO
var _bot_sweep := 0.0
var _orbit := 0.0
var _tpc: ThirdPersonCamera # Laufphase
var _free_marks: Dictionary = {} # Station -> Label3D „Flak“/„Scheinwerfer“ über freien Geräten des eigenen Teams
var _bot_sit_left := 0.0
var _fake_left := 4.0 # Schein-Flak: bis zum nächsten Feuerstoß
var _fake_bursts: Array = [] # { "origin", "plane", "dir", "left", "next" }

# HUD
var _hud: CanvasLayer
var _time_label: Label
var _score_box: HBoxContainer
var _score_labels: Array[Label] = []
var _role_label: Label
var _status_label: Label
var _center_label: Label
var _feed: VBoxContainer
var _center_left := 0.0


# --- Lebenszyklus ----------------------------------------------------------------------

func setup(p_players: Array[int], p_teams: Array) -> void:
	var visual := not NetworkManager.is_dedicated_server()
	_is_bot = CmdLine.has_flag("bot") and visual
	_rules.build_stations(p_players, p_teams, GameManager.round_seed)
	_rules.make_schedule(GameManager.round_seed)
	_team_score.resize(_rules.team_count)
	_team_score.fill(0)
	_players = p_players.duplicate()
	_team = _rules.team_of.get(local_id(), -1)
	var field := Field.new()
	add_child(field)
	field.build(_rules, GameManager.round_seed, visual)
	for i in _rules.stations.size():
		_build_station(i)
	# Alle starten zu Fuß in der Mitte der Geräte ihres Teams
	_avatars = AvatarSync.new()
	_avatars.name = "Avatars"
	add_child(_avatars)
	var spawn := _rules.spawn_points()
	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	for id in p_players:
		positions.append(spawn[id][0])
		facings.append(spawn[id][1])
	_avatars.spawn(p_players, positions, facings)
	var own_avatar := _avatars.local_avatar
	if own_avatar and own_avatar.bot:
		own_avatar.bot_brain = _bot_walk
	for i in _rules.planes.size():
		_last_hit_team[i] = -1
	if is_server():
		for i in _rules.stations.size():
			_server_mag[i] = Rules.MAGAZINE
			_server_reload[i] = 0.0
			_last_shot[i] = -INF
	if not visual:
		return
	_setup_environment()
	for i in _rules.planes.size():
		var plane := PlaneModel.new()
		add_child(plane)
		plane.build(_rules.planes[i]["kind"])
		plane.visible = false
		_plane_models.append(plane)
	_build_effects()
	_camera = Camera3D.new()
	_camera.fov = 62.0
	_camera.near = 0.02
	_camera.far = 4000.0
	add_child(_camera)
	_camera.make_current()
	if own_avatar:
		_tpc = ThirdPersonCamera.new()
		_tpc.distance = 6.0
		_tpc.pitch = -0.3
		add_child(_tpc)
		_tpc.camera.far = 4000.0
		_tpc.target = own_avatar
		_tpc.yaw = own_avatar.facing
		_tpc.snap_to_target()
		_build_free_marks()
	_build_hud()
	_update_camera(0.0)
	if _team >= 0:
		_role_label.text = "Such dir ein freies Gerät aus: Flak schießt, Scheinwerfer leuchtet"
		_role_label.add_theme_color_override("font_color", Teams.team_color(_team).lightened(0.25))
	else:
		_role_label.text = "Du schaust zu"


func start() -> void:
	_running = true
	var own := _avatars.local_avatar
	if own and not _seated.has(own.player_id):
		own.controls_enabled = true
	if is_server():
		_start_local = ServerClock.local()
		rpc_clients(&"_rpc_begin", _start_local)
		_on_begin()


func _on_begin() -> void:
	if NetworkManager.is_dedicated_server():
		return
	Sfx.play("sirene", -8.0)
	_show_center("Fliegeralarm!", 3.0)
	for i in _models.size():
		if _models[i] is Searchlight:
			_models[i].set_on(true)
			Sfx.play_at("scheinwerfer_an", _models[i].global_position + Vector3.UP * 2.0, -4.0, 25.0)
	if _team >= 0 and not _is_bot and can_capture_mouse():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var own := _avatars.local_avatar
	if own and not _seated.has(own.player_id):
		own.controls_enabled = true


@rpc("authority", "call_remote", "reliable")
func _rpc_begin(start_server: float) -> void:
	_client_begin(start_server)


## Client: Startzeit des Servers ist da (per _rpc_begin oder, wer den verpasst hat, mit _rpc_aims)
func _client_begin(start_server: float) -> void:
	if _start_server >= 0.0 or _over:
		return
	_start_server = start_server
	_clock.guess(start_server, ServerClock.local())
	_running = true
	_on_begin()


## Das Team spielt mit den übrigen weiter, das Gerät ist wieder frei (auch der einzige Scheinwerfer).
func on_player_left(id: int) -> void:
	rpc_clients(&"_rpc_player_left", id)
	_on_player_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


func _on_player_left(id: int) -> void:
	_unseat(id)
	_players.erase(id) # wird nach der Vorbereitung nicht mehr hingesetzt
	_avatars.remove(id)


func force_finish() -> void:
	_finish_round()


func _finish_round() -> void:
	if not is_server() or is_finished():
		return
	_running = false
	_over = true
	rpc_clients(&"_rpc_over", _team_score)
	if is_team_mode():
		finish(make_team_ranking(_team_score))
	else:
		finish(make_ranking(_kills))


@rpc("authority", "call_remote", "reliable")
func _rpc_over(scores: Array) -> void:
	_running = false
	_over = true
	_team_score.assign(scores)
	_update_scores()
	_show_center("Feuer einstellen!", 5.0)


## Spielzeit (s seit dem Start). Clients: aus der geschätzten Serveruhr.
func _game_time() -> float:
	if is_server():
		return ServerClock.local() - _start_local if _running or _over else 0.0
	if _start_server < 0.0:
		return 0.0
	return _clock.now(ServerClock.local()) - _start_server


# --- Aufbau --------------------------------------------------------------------------------

func _build_station(i: int) -> void:
	var st: Dictionary = _rules.stations[i]
	var visual := not NetworkManager.is_dedicated_server()
	var model: Node3D
	# Die Geräte schauen anfangs nach Norden (-Z), etwas angehoben
	var start := Vector2(0.0, 0.5 if st["role"] == Rules.Role.FLAK else 0.6)
	if st["role"] == Rules.Role.FLAK:
		model = Flak38.new()
		add_child(model)
		model.build()
	else:
		model = Searchlight.new()
		add_child(model)
		model.build(1.0 if st["slot"] % 2 == 0 else -1.0)
	model.position = st["pos"]
	_models.append(model)
	if visual:
		# Abgeblendete Tarnlampe am Stand: gerade hell genug für Gerät und Besatzung
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.72, 0.42)
		lamp.light_energy = 0.9
		lamp.omni_range = 7.0
		lamp.position = Vector3(1.6, 2.4, 1.8)
		model.add_child(lamp)
	_aim.append(start)
	_aim_target.append(start)
	_aim_speed.append(Vector2.ZERO)
	model.set_aim(start.x, start.y, 0.0, 0.0, 0.0)
	if visual:
		# Damit niemand durch das Gerät läuft
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 1.0 if st["role"] == Rules.Role.FLAK else 1.25
		cyl.height = 2.5
		shape.shape = cyl
		shape.position.y = 1.25
		body.add_child(shape)
		body.position = st["pos"]
		add_child(body)


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = NightSky
	sky_mat.set_shader_parameter("moon_dir", MOON_DIR.normalized())
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.38, 0.55)
	env.ambient_light_energy = 0.55
	env.fog_enabled = true
	env.fog_light_color = Color(0.035, 0.045, 0.075)
	env.fog_density = 0.0016
	env.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	# Mondlicht
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.62, 0.7, 0.95)
	moon.light_energy = 0.65
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 90.0
	add_child(moon)
	moon.look_at_from_position(Vector3.ZERO, -MOON_DIR, Vector3.UP)


func _build_effects() -> void:
	# Leuchtspuren: ein MultiMesh, jede Spur ein langer, glühender Strich
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.14, 0.14, 7.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(4.0, 1.35, 0.45)
	mesh.material = mat
	_tracer_mm = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = MAX_TRACERS
	mm.visible_instance_count = 0
	_tracer_mm.multimesh = mm
	_tracer_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tracer_mm.custom_aabb = AABB(Vector3(-3000, -100, -3000), Vector3(6000, 3000, 6000))
	add_child(_tracer_mm)
	# Sprengpunkte (Selbstzerleger, Treffer): kurze Blitze, vorab angelegt
	var flash_mat := StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	flash_mat.albedo_texture = Searchlight._soft_circle()
	flash_mat.albedo_color = Color(3.0, 1.8, 0.7)
	for k in 48:
		var q := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(3.0, 3.0)
		q.mesh = quad
		q.material_override = flash_mat
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.visible = false
		add_child(q)
		_bursts.append(q)
		_burst_left.append(0.0)
	for k in 3:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.55, 0.2)
		l.omni_range = 120.0
		l.light_energy = 0.0
		add_child(l)
		_crash_lights.append(l)


# --- Ablauf ------------------------------------------------------------------------------

func _process(delta: float) -> void:
	# Nach dem Ende nichts mehr an den Server schicken: Dort verschwindet das Minispiel bald
	var sending := not _over and GameManager.phase == GameManager.Phase.PLAYING
	if not is_server():
		_clock.tick(delta)
		_clock_left -= delta
		if _clock_left <= 0.0 and sending:
			_clock_left = 0.3 if not _clock.is_settled() else 2.0
			rpc_server(&"_rpc_ask_time", ServerClock.local())
	var t := _game_time()
	if is_server():
		_server_tick(delta, t)
	if NetworkManager.is_dedicated_server():
		return
	_local_tick(delta, t)
	_update_stations(delta)
	_update_planes(delta, t)
	_update_fake_flak(delta, t)
	_update_tracers(t)
	_update_bursts(delta)
	_update_camera(delta)
	_update_hud(delta, t)


func _server_tick(delta: float, t: float) -> void:
	if not _running:
		return
	# Wer nach der Vorbereitung noch nie saß, wird an ein freies Gerät gesetzt: an sein
	# vorgeschlagenes, sonst an das nächste. Wer selbst aufgestanden ist, bleibt stehen.
	if t >= Rules.PREP_TIME:
		for id in _players:
			if _is_seated(id) or _ever_seated.has(id) or not _rules.team_of.has(id):
				continue
			var station := _rules.home_of(id)
			if station < 0 or _rules.stations[station]["id"] >= 0:
				station = _rules.nearest_free(_rules.team_of[id], _avatars.get_raw_position(id))
			if station >= 0:
				_seat_everywhere(id, station)
	_advance_shells(t)
	_aims_send -= delta
	if _aims_send <= 0.0:
		_aims_send = AIM_SEND
		var packed := PackedFloat32Array()
		for a in _aim_target:
			packed.append(a.x)
			packed.append(a.y)
		rpc_clients(&"_rpc_aims", _start_local, packed)
	if t >= Rules.ROUND_TIME:
		_finish_round()


## Client fragt nach der Uhr des Servers; sent ist seine eigene Uhr.
@rpc("any_peer", "call_remote", "unreliable")
func _rpc_ask_time(sent: float) -> void:
	var id := get_sender_id()
	if is_server() and GameManager.get_viewers().has(id) and NetworkManager.is_peer_connected(id):
		_rpc_time.rpc_id(id, sent, ServerClock.local())


@rpc("authority", "call_remote", "unreliable")
func _rpc_time(sent: float, server_time: float) -> void:
	_clock.add_sample(sent, server_time, ServerClock.local())


# --- Richten ---------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_aim(yaw: float, pitch: float) -> void:
	if not is_server():
		return
	var station := _rules.station_of(get_sender_id())
	if station < 0 or not _is_seated(get_sender_id()) or not is_finite(yaw) or not is_finite(pitch):
		return
	_aim_target[station] = Vector2(wrapf(yaw, -PI, PI), clampf(pitch, -0.1, 1.55))


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_aims(start_server: float, packed: PackedFloat32Array) -> void:
	_client_begin(start_server)
	for i in mini(_aim_target.size(), packed.size() / 2):
		if i != _own:
			_aim_target[i] = Vector2(packed[i * 2], packed[i * 2 + 1])


## Angezeigte Richtungen: fremde Geräte folgen weich dem Empfangenen, das eigene richtet der
## Spieler (siehe _local_tick).
func _update_stations(delta: float) -> void:
	var k := 1.0 - exp(-10.0 * delta)
	for i in _models.size():
		var before := _aim[i]
		if i != _own:
			_aim[i] = Vector2(before.x + angle_difference(before.x, _aim_target[i].x) * k,
					lerpf(before.y, _aim_target[i].y, k))
			_aim_speed[i] = Vector2(angle_difference(before.x, _aim[i].x), _aim[i].y - before.y) / maxf(delta, 0.001)
		_models[i].set_aim(_aim[i].x, _aim[i].y, _aim_speed[i].x, _aim_speed[i].y, delta)


func _unhandled_input(event: InputEvent) -> void:
	if _team < 0 or _is_bot or GameManager.local_menu_open:
		return
	if event.is_action_pressed("interact") and _running and not _over and _seat_lock_left <= 0.0:
		rpc_server(&"_rpc_leave" if _is_seated(local_id()) else &"_rpc_sit")
		return
	if not _is_seated(local_id()):
		return
	if event.is_action_pressed("reload"):
		_start_reload()
	elif event.is_action_pressed("primary") and _reload_left > 0.0:
		Sfx.play("flak_leer", -6.0) # Abzug ins Leere, das Magazin ist draußen


func _is_seated(id: int) -> bool:
	return _seated.has(id)


func _local_tick(delta: float, t: float) -> void:
	if _team < 0:
		return
	_seat_lock_left = maxf(0.0, _seat_lock_left - delta)
	var own_avatar := _avatars.local_avatar
	if own_avatar and _tpc:
		own_avatar.camera_yaw = _tpc.yaw
	if _own < 0:
		# Bots setzen sich, sobald sie an einem freien Gerät stehen (nochmal, falls es knapp weg war)
		_bot_sit_left -= delta
		if _is_bot and _running and own_avatar and _bot_sit_left <= 0.0 \
				and _rules.nearest_free(_team, own_avatar.global_position, Rules.SIT_RANGE - 0.6) >= 0:
			_bot_sit_left = 0.5
			rpc_server(&"_rpc_sit")
		return
	var flak: bool = _rules.stations[_own]["role"] == Rules.Role.FLAK
	var speed := FLAK_SPEED if flak else LIGHT_SPEED
	var accel := FLAK_ACCEL if flak else LIGHT_ACCEL
	var cur := _aim[_own]
	var want := Vector2.ZERO
	if _is_bot:
		if _running:
			_bot_tick(delta, t, flak)
		# Bots richten auf ein Ziel: Geschwindigkeit nach der Abweichung
		var diff := Vector2(angle_difference(cur.x, _aim_target[_own].x), _aim_target[_own].y - cur.y)
		want = Vector2(clampf(diff.x * 7.0, -speed.x, speed.x), clampf(diff.y * 7.0, -speed.y, speed.y))
	elif not GameManager.local_menu_open:
		# W/S Höhe, A/D Seite: wie Kurbeln an den Handrädern, mit Anlauf und Auslaufen
		var input := Vector2(Input.get_axis("move_right", "move_left"), Input.get_axis("move_back", "move_forward"))
		want = Vector2(input.x * speed.x, input.y * speed.y)
		if Input.is_action_pressed("aim"):
			want *= FINE
	_own_speed = _own_speed.move_toward(want, accel * delta)
	cur += _own_speed * delta
	cur.x = wrapf(cur.x, -PI, PI)
	var lo := Rules.FLAK_PITCH_MIN if flak else Rules.LIGHT_PITCH_MIN
	var hi := Rules.FLAK_PITCH_MAX if flak else Rules.LIGHT_PITCH_MAX
	if cur.y <= lo or cur.y >= hi:
		_own_speed.y = 0.0 # Anschlag
	cur.y = clampf(cur.y, lo, hi)
	_aim[_own] = cur
	_aim_speed[_own] = _own_speed
	if not _is_bot:
		_aim_target[_own] = cur
	if _gear_sound:
		var turning := clampf(_own_speed.length() / speed.x, 0.0, 1.0)
		_gear_sound.volume_db = linear_to_db(maxf(turning, 0.001)) - (8.0 if flak else 4.0)
		_gear_sound.pitch_scale = (0.8 if flak else 0.55) + turning * 0.4
	if _hum_sound:
		_hum_sound.volume_db = -14.0 if _running or _over else -80.0
	_aim_send_left -= delta
	if _aim_send_left <= 0.0 and not _over and GameManager.phase == GameManager.Phase.PLAYING:
		_aim_send_left = AIM_SEND
		rpc_server(&"_rpc_aim", cur.x, cur.y)
	if flak:
		_fire_cd = maxf(-0.05, _fire_cd - delta)
		if _reload_left > 0.0:
			_reload_left -= delta
			if _reload_left <= 0.0:
				_mag = Rules.MAGAZINE
				(_models[_own] as Flak38).set_magazine_visible(true)
		var trigger := Input.is_action_pressed("primary") and not GameManager.local_menu_open and not _is_bot
		if (trigger or (_is_bot and _bot_wants_fire(t))) and _running:
			_try_fire(t)


# --- Laufphase: ein freies Gerät aussuchen und hinsetzen ----------------------------------------

## Client drückt E: Steht er nah genug an einem freien Gerät seines Teams, setzt der Server ihn an
## das nächste davon.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_sit() -> void:
	if not is_server() or not _running:
		return
	var id := get_sender_id()
	if _is_seated(id) or not _rules.team_of.has(id) or _seat_locked(id):
		return
	var station := _rules.nearest_free(_rules.team_of[id], _avatars.get_raw_position(id), Rules.SIT_RANGE)
	if station >= 0:
		_seat_everywhere(id, station)


## Server: Hat id gerade erst die Sitzposition gewechselt (Doppeltipp)?
func _seat_locked(id: int) -> bool:
	return _game_time() < float(_seat_changed.get(id, -INF)) + SEAT_LOCK


## Server: Magazin des Geräts mitschicken, damit der Neue an einer halb leer geschossenen Flak
## nicht mit vollem Magazin rechnet. Rückgabe [Schuss, Restzeit des Wechsels].
func _station_magazine(station: int) -> Array:
	if _rules.stations[station]["role"] != Rules.Role.FLAK or _server_mag[station] > 0:
		return [_server_mag.get(station, Rules.MAGAZINE), 0.0]
	var left := float(_server_reload[station]) - _game_time()
	return [0, left] if left > 0.0 else [Rules.MAGAZINE, 0.0]


func _seat_everywhere(id: int, station: int) -> void:
	_seat_changed[id] = _game_time()
	var mag := _station_magazine(station)
	rpc_clients(&"_rpc_seated", id, station, mag[0], mag[1])
	_seat(id, station, mag[0], mag[1])


@rpc("authority", "call_remote", "reliable")
func _rpc_seated(id: int, station: int, mag: int, reload_left: float) -> void:
	if station >= 0 and station < _rules.stations.size():
		_seat(id, station, mag, reload_left)


## Spieler sitzt jetzt am Gerät: Laufende Figur weg, sitzende/stehende Figur am Gerät zeigen
func _seat(id: int, station: int, mag := Rules.MAGAZINE, reload_left := 0.0) -> void:
	if _is_seated(id) or _rules.stations[station]["id"] >= 0:
		return
	_seated[id] = true
	_ever_seated[id] = true
	var st: Dictionary = _rules.stations[station]
	st["id"] = id
	var avatar := _avatars.get_avatar(id)
	if avatar:
		avatar.controls_enabled = false
		avatar.visible = false
	var flak: bool = st["role"] == Rules.Role.FLAK
	var character: Character = CharacterScene.instantiate()
	if flak:
		_models[station].seat.add_child(character)
		character.anim = "sit"
	else:
		_models[station].operator_spot.add_child(character)
		character.anim = "idle"
	character.setup_for_player(id)
	if is_team_mode():
		character.set_team_color(Teams.team_color(st["team"]))
	character.visible = id != local_id() or NetworkManager.is_dedicated_server()
	_characters[id] = character
	if _free_marks.has(station):
		_free_marks[station].visible = false
	if id != local_id() or _camera == null:
		return
	_own = station
	_seat_lock_left = SEAT_LOCK
	_own_speed = Vector2.ZERO
	_aim_target[station] = _aim[station]
	_mag = clampi(mag, 0, Rules.MAGAZINE)
	# Läuft noch ein Wechsel, wartet der Client etwas länger als der Server (der rechnet mit 80 %)
	_reload_left = minf(Rules.RELOAD_TIME, reload_left / 0.8) if _mag == 0 and reload_left > 0.0 else 0.0
	if _mag == 0 and _reload_left <= 0.0:
		_mag = Rules.MAGAZINE
	if flak:
		(_models[station] as Flak38).set_magazine_visible(_reload_left <= 0.0)
	_fire_cd = 0.0
	_camera.make_current()
	for model: PlaneModel in _plane_models:
		model.set_flak_view(flak)
	for mark: Label3D in _free_marks.values():
		mark.visible = false
	_role_label.text = Keybinds.fill(("Du bist an der 2-cm-Flak 38" if flak else "Du bedienst einen Flakscheinwerfer") \
			+ "   ·   {interact}: verlassen")
	_gear_sound = Sfx.loop("kurbel", self)
	if not flak:
		_hum_sound = Sfx.loop("scheinwerfer", self)
	Sfx.play_at("flak_leer" if flak else "scheinwerfer_an", _models[station].global_position, -4.0, 10.0)
	_show_center("Bereit!" if _game_time() < Rules.PREP_TIME else "Feuer frei!" if flak else "Licht an!", 1.5)


## Client drückt am Gerät E: Der Server lässt ihn aufstehen, das Gerät ist danach wieder frei.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_leave() -> void:
	if not is_server() or not _running or _over:
		return
	var id := get_sender_id()
	if not _is_seated(id) or _seat_locked(id) or _rules.station_of(id) < 0:
		return
	_seat_changed[id] = _game_time()
	rpc_clients(&"_rpc_left", id)
	_unseat(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_left(id: int) -> void:
	_unseat(id)


## Spieler steht vom Gerät auf: Figur am Gerät weg, laufende Figur steht daneben, das Gerät ist
## für alle (auch ihn selbst) wieder frei.
func _unseat(id: int) -> void:
	var station := _rules.station_of(id)
	if not _is_seated(id) or station < 0:
		return
	_seated.erase(id)
	var st: Dictionary = _rules.stations[station]
	st["id"] = -1
	if _characters.has(id):
		(_characters[id] as Node).queue_free()
		_characters.erase(id)
	var spot: Vector3 = st["pos"] + LEAVE_OFFSET
	var avatar := _avatars.get_avatar(id)
	if avatar:
		avatar.visible = true
		avatar.teleport(spot, 0.0)
		avatar.controls_enabled = avatar == _avatars.local_avatar
	if id != local_id() or _camera == null:
		if _free_marks.has(station) and _own < 0:
			_free_marks[station].visible = true
		return
	var flak: bool = st["role"] == Rules.Role.FLAK
	if flak:
		(_models[station] as Flak38).set_magazine_visible(true)
	_own = -1
	_seat_lock_left = SEAT_LOCK
	_own_speed = Vector2.ZERO
	_reload_left = 0.0
	for sound: AudioStreamPlayer in [_gear_sound, _hum_sound]:
		if sound:
			sound.queue_free()
	_gear_sound = null
	_hum_sound = null
	for model: PlaneModel in _plane_models:
		model.set_flak_view(false)
	for i: int in _free_marks:
		_free_marks[i].visible = _rules.stations[i]["id"] < 0
	if _tpc:
		_tpc.yaw = 0.0
		_tpc.snap_to_target()
		_tpc.camera.make_current()
	_role_label.text = "Such dir ein freies Gerät aus: Flak schießt, Scheinwerfer leuchtet"
	Sfx.play_at("flak_leer" if flak else "scheinwerfer_an", st["pos"], -8.0, 10.0)


## Bot läuft zu seinem vorgeschlagenen Gerät oder, wenn das schon besetzt ist, zum nächsten freien
## (Weltrichtung x, z)
func _bot_walk(pos: Vector3) -> Vector2:
	if _team < 0 or _own >= 0:
		return Vector2.ZERO
	var station := _rules.home_of(local_id())
	if station < 0 or _rules.stations[station]["id"] >= 0:
		station = _rules.nearest_free(_team, pos)
	if station < 0:
		return Vector2.ZERO
	var target: Vector3 = _rules.stations[station]["pos"]
	var to := Vector2(target.x - pos.x, target.z - pos.z)
	return to.normalized() if to.length() > 1.6 else Vector2.ZERO


## Über jedem freien Gerät des eigenen Teams steht, was es ist; verschwindet, sobald jemand sitzt.
func _build_free_marks() -> void:
	if _team < 0:
		return
	for i in _rules.stations.size():
		var st: Dictionary = _rules.stations[i]
		if st["team"] != _team:
			continue
		var mark := Label3D.new()
		mark.text = ("Flak" if st["role"] == Rules.Role.FLAK else "Scheinwerfer") + "\n▼"
		mark.font_size = 64
		mark.outline_size = 12
		mark.pixel_size = 0.01
		mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		mark.no_depth_test = true
		mark.modulate = Teams.team_color(_team).lightened(0.3) if is_team_mode() else Color.WHITE
		mark.position = st["pos"] + Vector3.UP * 4.2
		mark.visible = st["id"] < 0
		add_child(mark)
		_free_marks[i] = mark


func _try_fire(t: float) -> void:
	if _reload_left > 0.0:
		return
	if _mag <= 0:
		_start_reload()
		return
	if _fire_cd > 0.0:
		return
	_fire_cd += Rules.FIRE_INTERVAL
	_mag -= 1
	var dir := Rules.aim_dir(_aim[_own].x, _aim[_own].y)
	_add_tracer(_own, t, dir)
	rpc_server(&"_rpc_fire", t, dir)
	if _mag == 0:
		_start_reload()


func _start_reload() -> void:
	if _own < 0 or _rules.stations[_own]["role"] != Rules.Role.FLAK or _reload_left > 0.0 \
			or _mag == Rules.MAGAZINE or not _running:
		return
	_reload_left = Rules.RELOAD_TIME
	(_models[_own] as Flak38).set_magazine_visible(false)
	Sfx.play("flak_nachladen", -4.0)
	rpc_server(&"_rpc_reload")


# --- Schießen (Server) ------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_fire(t: float, dir: Vector3) -> void:
	if not is_server() or not _running:
		return
	var station := _rules.station_of(get_sender_id())
	if station < 0 or _rules.stations[station]["role"] != Rules.Role.FLAK or not _is_seated(get_sender_id()):
		return
	if not is_finite(t) or not dir.is_finite() or dir.length_squared() < 0.5:
		return
	var now := _game_time()
	t = clampf(t, now - MAX_REWIND, now)
	if t < _last_shot[station] + Rules.FIRE_INTERVAL * 0.75:
		return # schneller als die Kadenz
	if _server_mag[station] <= 0:
		if t < _server_reload[station]:
			return
		_server_mag[station] = Rules.MAGAZINE
	_server_mag[station] -= 1
	if _server_mag[station] == 0:
		_server_reload[station] = t + Rules.RELOAD_TIME * 0.8
	_last_shot[station] = t
	dir = dir.normalized()
	_shells.append({ "origin": _rules.muzzle(station, dir), "dir": dir, "t0": t, "t": t, "station": station,
			"shooter": get_sender_id() })
	rpc_clients(&"_rpc_shot", station, t, dir)
	if not NetworkManager.is_dedicated_server() and station != _own:
		_add_tracer(station, t, dir)
	_advance_shells(now)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_reload() -> void:
	if not is_server():
		return
	var station := _rules.station_of(get_sender_id())
	if station < 0 or _rules.stations[station]["role"] != Rules.Role.FLAK:
		return
	_server_mag[station] = 0
	_server_reload[station] = _game_time() + Rules.RELOAD_TIME * 0.8


## Granaten bis zur Zeit now weiterrechnen (in kleinen Schritten) und Treffer prüfen
func _advance_shells(now: float) -> void:
	var step := 1.0 / 90.0
	for k in range(_shells.size() - 1, -1, -1):
		var shell: Dictionary = _shells[k]
		var end := minf(now, shell["t0"] + Rules.SHELL_LIFE)
		var hit := -1
		var hit_t := 0.0
		while shell["t"] < end - 0.0001:
			var ta: float = shell["t"]
			var tb := minf(end, ta + step)
			var a := Rules.shell_position(shell["origin"], shell["dir"], ta - shell["t0"])
			var b := Rules.shell_position(shell["origin"], shell["dir"], tb - shell["t0"])
			hit = _rules.hit_test(a, b, tb)
			shell["t"] = tb
			if hit >= 0:
				hit_t = tb
				break
		if hit >= 0:
			_shells.remove_at(k)
			_server_hit(hit, hit_t, shell["station"], shell["shooter"])
		elif shell["t"] >= shell["t0"] + Rules.SHELL_LIFE - 0.0001:
			_shells.remove_at(k)


## shooter: wer den Schuss abgab (kann inzwischen aufgestanden sein)
func _server_hit(plane: int, t: float, station: int, shooter: int) -> void:
	var p: Dictionary = _rules.planes[plane]
	var team: int = _rules.stations[station]["team"]
	p["hp"] -= 1
	_last_hit_team[plane] = team
	if p["hp"] > 0:
		rpc_clients(&"_rpc_hit", plane, p["hp"], t)
		_on_hit(plane, p["hp"], t)
		return
	_rules.shoot_down(plane, t)
	_kills[shooter] = _kills.get(shooter, 0) + 1
	# Wer hatte das Flugzeug im Licht? Licht eines Teamkameraden bringt Zusatzpunkte.
	var spotters: Array[int] = []
	var gain := Rules.points(p["kind"])
	var bonus := false
	var pos: Vector3 = p["down_pos"]
	for i in _rules.stations.size():
		if _rules.stations[i]["role"] == Rules.Role.LIGHT:
			var dir := Rules.aim_dir(_aim_target[i].x, _aim_target[i].y)
			if _rules.stations[i]["id"] >= 0 and Rules.lit_amount(_rules.light_origin(i), dir, pos, Rules.KINDS[p["kind"]]["radius"]) > 0.0:
				spotters.append(_rules.stations[i]["id"])
				if _rules.stations[i]["team"] == team and _rules.stations[i]["id"] != shooter:
					bonus = true
	if bonus:
		gain += Rules.LIGHT_BONUS
	_team_score[team] += gain
	rpc_clients(&"_rpc_down", plane, t, team, shooter, spotters, _team_score, gain)
	_on_down(plane, t, team, shooter, spotters, gain)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_shot(station: int, t: float, dir: Vector3) -> void:
	if station == _own or station < 0 or station >= _models.size():
		return
	_add_tracer(station, t, dir)


@rpc("authority", "call_remote", "reliable")
func _rpc_hit(plane: int, hp: int, t: float) -> void:
	if plane >= 0 and plane < _rules.planes.size():
		_rules.planes[plane]["hp"] = hp
		_on_hit(plane, hp, t)


@rpc("authority", "call_remote", "reliable")
func _rpc_down(plane: int, t: float, team: int, shooter: int, spotters: Array, scores: Array, gain: int) -> void:
	if plane < 0 or plane >= _rules.planes.size():
		return
	_rules.shoot_down(plane, t)
	_team_score.assign(scores)
	_on_down(plane, t, team, shooter, spotters, gain)


func _on_hit(plane: int, hp: int, t: float) -> void:
	if _plane_models.is_empty():
		return
	var pos := _rules.position(plane, t)
	_burst(pos + Vector3(randf_range(-2, 2), randf_range(-1, 1), randf_range(-2, 2)), 4.0)
	Sfx.play_at("flak_treffer", pos, 2.0, 160.0, 0.1)
	_plane_models[plane].set_damage(hp, Rules.KINDS[_rules.planes[plane]["kind"]]["hp"])


func _on_down(plane: int, t: float, team: int, shooter: int, spotters: Array, gain: int) -> void:
	if _plane_models.is_empty():
		return
	var kind: int = _rules.planes[plane]["kind"]
	_plane_models[plane].set_crashing(true)
	var pos: Vector3 = _rules.planes[plane]["down_pos"]
	_burst(pos, 9.0)
	Sfx.play_at("flak_treffer", pos, 6.0, 220.0, 0.1, 0.8)
	_update_scores()
	var text := "%s holt einen %s runter (+%d)" % [get_player_name(shooter), Rules.KINDS[kind]["name"], gain]
	if not spotters.is_empty():
		text += ", im Licht von " + ", ".join(spotters.map(get_player_name))
	_add_feed(text, Teams.team_color(team) if is_team_mode() else Color.WHITE)
	if shooter == local_id():
		_show_center("Abschuss!", 1.5)
	elif spotters.has(local_id()):
		_show_center("Abschuss in deinem Licht!", 1.5)


# --- Darstellung ------------------------------------------------------------------------------

func _update_planes(delta: float, t: float) -> void:
	var lights: Array = [] # [Ursprung, Richtung]
	for i in _models.size():
		if _models[i] is Searchlight and _models[i].is_on():
			lights.append([_rules.light_origin(i), Rules.aim_dir(_aim[i].x, _aim[i].y)])
	var own_lit := false
	for i in _plane_models.size():
		var model: PlaneModel = _plane_models[i]
		var p: Dictionary = _rules.planes[i]
		if p["down_t"] >= 0.0:
			var ground_t := _rules.crash_ground_time(i)
			if t < ground_t:
				model.visible = true
				model.global_transform = Transform3D(_rules.crash_basis(i, t), _rules.crash_position(i, t))
				# Abgeschossen: Die Scheinwerfer lassen ab, das Wrack ist nur noch ein brennender Schatten
				model.set_lit(0.0, delta * 3.0)
			else:
				model.visible = false
				if not _crashed.has(i):
					_crashed[i] = true
					_crash_fx(_rules.crash_position(i, ground_t))
			continue
		if not _rules.is_flying(i, t):
			model.visible = false
			continue
		model.visible = true
		var pos := _rules.position(i, t)
		model.global_transform = Transform3D(_rules.basis(i, t), pos)
		var radius: float = Rules.KINDS[p["kind"]]["radius"]
		var lit := 0.0
		for k in lights.size():
			var amount := Rules.lit_amount(lights[k][0], lights[k][1], pos, radius)
			lit = maxf(lit, amount)
		if _own >= 0 and _rules.stations[_own]["role"] == Rules.Role.LIGHT and lit > 0.0:
			if Rules.lit_amount(_rules.light_origin(_own), Rules.aim_dir(_aim[_own].x, _aim[_own].y), pos, radius) > 0.3:
				own_lit = true
		model.set_lit(lit, delta)
	if _own >= 0 and _rules.stations[_own]["role"] == Rules.Role.LIGHT:
		_status_label.text = "Ziel im Licht – festhalten!" if own_lit else "Suche den Himmel ab: Brummen verrät die Richtung"
		_status_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.6) if own_lit else Color(0.8, 0.85, 0.95))


func _add_tracer(station: int, t: float, dir: Vector3) -> void:
	if _tracer_mm == null:
		return
	var muzzle := _rules.muzzle(station, dir)
	_spawn_tracer(muzzle, dir, t, station)
	(_models[station] as Flak38).fire_fx()
	if station == _own:
		Sfx.play("flak_schuss", -3.0, 0.04)
	else:
		Sfx.play_at("flak_schuss", muzzle, 2.0, 30.0, 0.05)


func _spawn_tracer(origin: Vector3, dir: Vector3, t: float, station: int) -> void:
	if _tracers.size() >= MAX_TRACERS:
		_tracers.pop_front()
	_tracers.append({ "origin": origin, "dir": dir, "t0": t, "station": station })


## Schein-Flak: Batterien jenseits des Waldes schießen ab und zu Feuerstöße auf die Verbände
## (oder ins Blaue). Nur Bild und Ton, auf jedem Rechner für sich, ohne jede Wirkung.
func _update_fake_flak(delta: float, t: float) -> void:
	if not _running or t < Rules.PREP_TIME - 2.0:
		return
	_fake_left -= delta
	if _fake_left <= 0.0:
		_fake_left = randf_range(1.5, 5.0)
		var half := _rules.team_count * Rules.ZONE_SPACING / 2.0
		var a := randf() * TAU
		var origin := Vector3(cos(a) * (half + randf_range(250.0, 650.0)), 1.5, sin(a) * randf_range(250.0, 600.0))
		var plane := -1
		var flying: Array[int] = []
		for i in _rules.planes.size():
			if _rules.is_flying(i, t) and _rules.position(i, t).distance_to(origin) < 1300.0:
				flying.append(i)
		if not flying.is_empty() and randf() < 0.75:
			plane = flying.pick_random()
		var dir := Rules.aim_dir(randf() * TAU, randf_range(0.5, 1.2))
		_fake_bursts.append({ "origin": origin, "plane": plane, "dir": dir, "left": randi_range(5, 16),
				"next": 0.0, "error": Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.03 })
	for k in range(_fake_bursts.size() - 1, -1, -1):
		var burst: Dictionary = _fake_bursts[k]
		burst["next"] -= delta
		if burst["next"] > 0.0:
			continue
		burst["next"] = Rules.FIRE_INTERVAL * randf_range(0.95, 1.1)
		var dir: Vector3 = burst["dir"]
		var plane: int = burst["plane"]
		if plane >= 0 and _rules.is_flying(plane, t):
			# Vorhalt mit Absicht etwas daneben: Die fremden Batterien treffen selten
			dir = (_rules.lead_dir(burst["origin"], plane, t) + burst["error"]).normalized()
		dir = (dir + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.006).normalized()
		_spawn_tracer(burst["origin"], dir, t, -1)
		if burst["left"] % 3 == 0:
			Sfx.play_at("flak_schuss", burst["origin"], -4.0, 45.0, 0.08, 0.92)
		burst["left"] -= 1
		if burst["left"] <= 0:
			_fake_bursts.remove_at(k)


func _update_tracers(t: float) -> void:
	if _tracer_mm == null:
		return
	var mm := _tracer_mm.multimesh
	var shown := 0
	for k in range(_tracers.size() - 1, -1, -1):
		var tr: Dictionary = _tracers[k]
		var s: float = t - tr["t0"]
		if s >= Rules.SHELL_LIFE:
			# Selbstzerleger: kleiner Sprengpunkt am Ende der Leuchtspur
			var end := Rules.shell_position(tr["origin"], tr["dir"], Rules.SHELL_LIFE)
			_burst(end, 2.5)
			if _own >= 0 and tr["station"] == _own and randf() < 0.5:
				Sfx.play_at("flak_detonation", end, -2.0, 300.0, 0.15)
			_tracers.remove_at(k)
			continue
		if s < 0.02:
			s = 0.02
		var pos := Rules.shell_position(tr["origin"], tr["dir"], s)
		var vel: Vector3 = tr["dir"] * Rules.SHELL_SPEED + Vector3.DOWN * (Rules.GRAVITY * s)
		var basis := Basis.looking_at(vel.normalized(), Vector3.UP if absf(vel.normalized().y) < 0.99 else Vector3.FORWARD)
		# Nah an der Kamera dünner, sonst blendet die eigene Spur
		var width := clampf(s * 6.0, 0.25, 1.6)
		mm.set_instance_transform(shown, Transform3D(basis.scaled_local(Vector3(width, width, 1.0)), pos - vel.normalized() * 3.5))
		shown += 1
	mm.visible_instance_count = shown


## Kurzer Blitz (Sprengpunkt) an pos
func _burst(pos: Vector3, size: float) -> void:
	if _bursts.is_empty():
		return
	var q := _bursts[_burst_next]
	_burst_left[_burst_next] = 0.12
	q.visible = true
	q.global_position = pos
	q.scale = Vector3.ONE * size * randf_range(0.8, 1.2)
	_burst_next = (_burst_next + 1) % _bursts.size()


func _update_bursts(delta: float) -> void:
	for k in _bursts.size():
		if _burst_left[k] > 0.0:
			_burst_left[k] -= delta
			_bursts[k].scale *= 1.0 + delta * 4.0
			if _burst_left[k] <= 0.0:
				_bursts[k].visible = false


func _crash_fx(pos: Vector3) -> void:
	_burst(pos + Vector3.UP * 4.0, 30.0)
	Sfx.play_at("explosion", pos, 6.0, 400.0, 0.1, 0.7)
	for l in _crash_lights:
		if l.light_energy <= 0.01:
			l.global_position = pos + Vector3.UP * 15.0
			l.light_energy = 6.0
			var tween := create_tween()
			tween.tween_property(l, "light_energy", 0.0, 2.5)
			break


func _update_camera(delta: float) -> void:
	if _camera == null:
		return
	if _team >= 0 and _own < 0:
		return # Laufphase: die Third-Person-Kamera folgt der Figur
	if _team < 0:
		# Zuschauer: hinter der ersten Zone, der Blick schwenkt langsam über den Himmel
		_orbit += delta * 0.06
		var center := Vector3(Rules.zone_center(0, _rules.team_count), 0, 0)
		_camera.global_position = center + Vector3(0, 5.0, 48.0)
		_camera.look_at(center + Vector3(sin(_orbit) * 260.0, 170.0, -160.0))
		return
	var model := _models[_own]
	if model is Flak38:
		var eye: Node3D = model.eye
		_camera.global_transform = Transform3D(eye.global_basis.orthonormalized(), eye.global_position)
	else:
		# Hinter und neben dem Scheinwerfer, Blick parallel zum Strahl
		var light := model as Searchlight
		var basis := Basis.from_euler(Vector3(_aim[_own].y, _aim[_own].x, 0.0), EULER_ORDER_YXZ)
		var pivot := light.drum.global_position
		var offset := Basis(Vector3.UP, _aim[_own].x) * Vector3(-1.9, 0.7, 3.6)
		_camera.global_transform = Transform3D(basis, pivot + offset)


# --- Bots ---------------------------------------------------------------------------------

func _bot_tick(delta: float, t: float, flak: bool) -> void:
	_bot_think -= delta
	var from := _rules.muzzle(_own, Vector3.UP) if flak else _rules.light_origin(_own)
	if _bot_think <= 0.0:
		_bot_think = randf_range(1.0, 2.0)
		_bot_error = Vector2(randf_range(-0.012, 0.012), randf_range(-0.01, 0.01))
		_bot_target = _bot_pick(t, from, flak)
	if _bot_target >= 0 and not _rules.is_flying(_bot_target, t):
		_bot_target = -1
	if _bot_target < 0:
		# Kein Ziel: Himmel absuchen
		_bot_sweep += delta * 0.25
		_aim_target[_own] = Vector2(wrapf(sin(_bot_sweep) * 1.4, -PI, PI), 0.6 + 0.25 * sin(_bot_sweep * 1.7))
		return
	var dir := _rules.lead_dir(from, _bot_target, t) if flak else (_rules.position(_bot_target, t) - from).normalized()
	var aim := Rules.yaw_pitch(dir) + _bot_error
	_aim_target[_own] = aim


func _bot_pick(t: float, from: Vector3, flak: bool) -> int:
	var best := -1
	var best_score := INF
	for i in _rules.planes.size():
		if not _rules.is_flying(i, t):
			continue
		var pos := _rules.position(i, t)
		var dist := from.distance_to(pos)
		if dist > (950.0 if flak else 1300.0) or pos.y < 40.0:
			continue
		var score := dist
		if flak and _plane_models.size() > i and _plane_models[i].get_lit() > 0.3:
			score *= 0.4
		if score < best_score:
			best_score = score
			best = i
	return best


func _bot_wants_fire(t: float) -> bool:
	if _bot_target < 0 or not _rules.is_flying(_bot_target, t):
		return false
	var from := _rules.muzzle(_own, Vector3.UP)
	if from.distance_to(_rules.position(_bot_target, t)) > 900.0:
		return false
	var want := _rules.lead_dir(from, _bot_target, t)
	return Rules.aim_dir(_aim[_own].x, _aim[_own].y).angle_to(want) < 0.03


# --- HUD ---------------------------------------------------------------------------------

func _build_hud() -> void:
	_hud = CanvasLayer.new()
	add_child(_hud)
	_time_label = _label(38)
	_time_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_time_label.position = Vector2(-150, 14)
	_time_label.custom_minimum_size = Vector2(300, 0)
	_hud.add_child(_time_label)
	_score_box = HBoxContainer.new()
	_score_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_score_box.add_theme_constant_override("separation", 36)
	_score_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_score_box.position = Vector2(-450, 64)
	_score_box.custom_minimum_size = Vector2(900, 0)
	_score_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_score_box)
	for team in _rules.team_count:
		var l := _label(24)
		l.add_theme_color_override("font_color", Teams.team_color(team) if is_team_mode() else Color.WHITE)
		_score_box.add_child(l)
		_score_labels.append(l)
	_update_scores()
	_center_label = _label(46)
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-500, -150)
	_center_label.custom_minimum_size = Vector2(1000, 0)
	_hud.add_child(_center_label)
	_role_label = _label(20)
	_role_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_role_label.position = Vector2(-450, -84)
	_role_label.custom_minimum_size = Vector2(900, 0)
	_hud.add_child(_role_label)
	_status_label = _label(24)
	_status_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_status_label.position = Vector2(-450, -52)
	_status_label.custom_minimum_size = Vector2(900, 0)
	_hud.add_child(_status_label)
	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_feed.position = Vector2(-470, 104)
	_feed.custom_minimum_size = Vector2(450, 0)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)


func _label(size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _update_scores() -> void:
	for team in _score_labels.size():
		var name := Teams.team_name(team) if is_team_mode() else "Abschüsse"
		_score_labels[team].text = "%s: %d" % [name, _team_score[team]]


func _add_feed(text: String, color: Color) -> void:
	if _feed == null:
		return
	var l := _label(17)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(450, 0)
	l.text = text
	l.add_theme_color_override("font_color", color.lightened(0.2))
	_feed.add_child(l)
	while _feed.get_child_count() > 4:
		var old := _feed.get_child(0)
		_feed.remove_child(old)
		old.queue_free()
	var tween := l.create_tween()
	tween.tween_interval(7.0)
	tween.tween_property(l, "modulate:a", 0.0, 1.0)
	tween.tween_callback(l.queue_free)


func _show_center(text: String, seconds: float) -> void:
	if _center_label == null:
		return
	_center_label.text = text
	_center_label.modulate.a = 1.0
	_center_left = seconds


func _update_hud(delta: float, t: float) -> void:
	var left := maxf(0.0, Rules.ROUND_TIME - t) if _running else (0.0 if _over else Rules.ROUND_TIME)
	var before := _time_label.get_meta("left", left) as float
	_time_label.set_meta("left", left)
	Sfx.countdown(before, left, self)
	_time_label.text = "%d:%02d" % [int(left) / 60, int(left) % 60]
	if _center_left > 0.0:
		_center_left -= delta
		_center_label.modulate.a = clampf(_center_left / 0.5, 0.0, 1.0)
	if _running and t < Rules.PREP_TIME:
		_time_label.text = "Flugzeuge in %d s" % ceili(Rules.PREP_TIME - t)
	if _team < 0:
		_status_label.text = ""
		return
	if _own < 0:
		var near := -1
		var own := _avatars.local_avatar
		if own:
			near = _rules.nearest_free(_team, own.global_position, Rules.SIT_RANGE - 0.3)
		if near >= 0:
			_status_label.text = Keybinds.fill("{interact}: an die Flak setzen" if _rules.stations[near]["role"] == Rules.Role.FLAK \
					else "{interact}: an den Scheinwerfer")
		else:
			_status_label.text = "Lauf zu einer freien Flak oder einem Scheinwerfer (Markierung)"
		_status_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.6) if near >= 0 else Color(0.9, 0.9, 0.85))
		return
	var flak: bool = _rules.stations[_own]["role"] == Rules.Role.FLAK
	if flak:
		if _reload_left > 0.0:
			_status_label.text = "Magazinwechsel …"
			_status_label.add_theme_color_override("font_color", Color(1.0, 0.7, 0.4))
		else:
			_status_label.text = "Magazin %d / %d   ·   Innerer Ring: Vorhalt Bomber, äußerer: Jäger" % [_mag, Rules.MAGAZINE]
			_status_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.85))
