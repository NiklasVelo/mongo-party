extends Minigame
## Seifenkistenrennen: Bergab ohne Motor. Am Start wird angeschoben (Leertaste schnell
## drücken = mehr Starttempo), danach zählt nur das Gefälle. W duckt (weniger Luftwiderstand,
## aber träger in der Lenkung), S bremst. Schanzen werfen die Kisten in die Luft,
## Hindernisse bremsen (je Strecke andere: Strohballen, Schneemänner …). Wer zuerst durchs Ziel rollt, gewinnt.
##
## Fahren ist client-autoritativ (wie im Kartrennen): jeder rechnet seine Kiste selbst und
## schickt 20-mal pro Sekunde den Zustand. Der Server bestimmt Fortschritt und Zieleinlauf.

const Scenery := preload("res://minigames/seifenkiste/renn_kulisse.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Track := preload("res://minigames/seifenkiste/track.gd")
const Lineup := preload("res://minigames/seifenkiste/siegerplatz.gd")
const Finale := preload("res://minigames/shared/finale.gd")
const Soapbox := preload("res://minigames/seifenkiste/soapbox.gd")
const PushKey := preload("res://minigames/seifenkiste/anschieb_taste.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const CmdLine := preload("res://core/cmdline.gd")
const RemoteMotion := preload("res://core/remote_motion.gd")
const RemoteMotionDebug := preload("res://core/remote_motion_debug.gd")

const TIME_LIMIT := 180.0
const AFTER_FIRST := 20.0
## So lange steht das Schlussbild (finale.gd): der Sieger im Auslauf hinter dem Zieltor, dahinter das Feld
const FINALE_TIME := 4.0
const SEND_INTERVAL := 0.033
const PUSH_TIME := 3.0
const PUSH_PER_PRESS := 0.55
const PUSH_MAX := 9.0

## Führung für Neulinge: gemerkt, sobald man am Start das erste Mal so oft gedrückt hat, dass er das Prinzip kennt
const PUSH_KEY := "seifenkiste_anschieben"
const PUSH_LEARNED := 6

# Physik
const GRAVITY := 9.8
const AIR_GRAVITY := 15.0
const DRAG := 0.0017
const TUCK_DRAG := 0.55 # Faktor beim Ducken
const ROLL := 0.25
## Schwung holen: bergab bei kleinem Tempo stärker beschleunigen, bis FULL_SPEED (m/s)
## voll, ab END_SPEED normal. Das Höchsttempo bleibt dadurch gleich.
const LOW_SPEED_BOOST := 1.3
const LOW_SPEED_FULL := 10.0
const LOW_SPEED_END := 18.0
const BRAKE := 9.0
const OFFROAD_DRAG := 2.0
const MUD_DRAG := 9.0
const BOOST_SPEED := 7.0
const WALL_RUB := 2.0 # Bremsen, solange man an der Bande schleift
const MIN_SPEED := 3.0
const TURN_RATE := 1.35
const TUCK_TURN := 0.65
const GRIP := 6.0
const BOX_RADIUS := 0.9
## Rempler: Eine Berührung kostet einmal diesen Anteil des Tempos, egal wie lange sie dauert. Erst wenn die Kisten so lange (s)
## auseinander waren, zählt die nächste.
const BUMP_COST := 0.1
const BUMP_APART := 0.5
## Bot: Langsamer als das (m/s) wird er nur, wenn er in einem Hindernis hängt
const BOT_STUCK_SPEED := 5.0
const LAUNCH_FACTOR := 0.2 # Absprung: Aufwärtstempo = Tempo × Faktor

var _track := Track.new()
var _boxes: Dictionary = {}
var _running := false
var _done := false
var _time := 0.0
var _end_timer := 0.0 # Restzeit, läuft ab dem ersten Zieleinlauf (nur Server)

# Eigene Kiste
var _pos := Vector3.ZERO
var _heading := 0.0
var _speed := 0.0
var _vel := Vector2.ZERO
var _vy := 0.0
var _airborne := false
var _steer := 0.0
var _tuck := false
var _hint := 0
var _look_back := false
var _push := 0.0
var _rolling := false
var _send_timer := 0.0
var _finished_local := false
var _is_bot := false
var _bot_offset := 0.0
var _bot_push_timer := 0.0
var _crash_cooldown := 0.0
var _wall_cooldown := 0.0
var _boost_cooldown := 0.0
var _contacts := {} # id -> Restzeit, bis eine neue Berührung mit dieser Kiste wieder als Rempler zählt
var _finale: Finale
var _podium: Dictionary = {} # id -> Transform3D: Aufstellung im Schlussbild
var _last_s := 0.0
var _remote_hint := {}
var _sync_debug: RemoteMotionDebug = null
var _buffers := {} # id -> RemoteMotion (Sync-Modus umschaltbar, fremde Kisten gleichmäßig abspielen)
## Netz-Sync, Vorausrechnen: id -> [neuester Zustand beim letzten Bild, Höhenversatz] (siehe _remote_height)
var _remote_y := {}

# Netz: id -> [pos, heading, speed, steer, pitch, Absenderuhr, Steigtempo, in der Luft (1/0), geduckt (bool)]
var _net: Dictionary = {}
var _sv_hint: Dictionary = {}
var _sv_progress: Dictionary = {}
var _finish_order: Array[int] = []
var _finish_times: Dictionary = {}
var _broadcast_timer := 0.0
var _progress: Dictionary = {}

var _camera: Camera3D
var _cam_pos := Vector3.ZERO
var _fov_kick := 0.0
var _hud: CanvasLayer
var _scenery: Scenery
var _status_label: Label
var _place_label: Label
var _speed_label: Label
var _center_label: Label
var _hint_label: Label
var _board: HudKit.Board
var _push_bar: ProgressBar
var _profile: Control
var _message_time := 0.0
var _push_key: PushKey # Tastenbild für Neulinge, sonst null
var _presses := 0
var _wind_sound: AudioStreamPlayer # Fahrtwind der eigenen Kiste

@onready var _world: Node3D = $World


# --- Lebenszyklus ----------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	# Strecke aus der gemeinsamen Rundensaat (Server würfelt, alle bekommen dieselbe Saat)
	var layout := Track.pick(GameManager.round_seed)
	if CmdLine.has_flag("course"): # nur zum Testen: --course 0/1/2/3
		layout = clampi(CmdLine.get_value("course").to_int(), 0, Track.LAYOUTS.size() - 1)
	_track = Track.new(layout)
	_track.build(_world)
	if not NetworkManager.is_dedicated_server():
		_scenery = Scenery.new()
		_world.add_child(_scenery)
		_scenery.build(_track)
	_apply_theme()
	_finale = Finale.make(self)
	_finale.figure_of = func(id: int) -> Node3D: return _boxes[id].character if _boxes.has(id) else null
	_is_bot = CmdLine.has_flag("bot") and not NetworkManager.is_dedicated_server()
	_bot_offset = randf_range(-2.0, 2.0)
	for i in p_players.size():
		var id := p_players[i]
		var box: Node3D = Soapbox.new()
		box.name = "Box_%d" % id
		_world.add_child(box)
		box.build(id, NetworkManager.get_player_color(id), i)
		var spot := _grid_spot(i, p_players.size())
		box.position = spot[0]
		box.rotation.y = spot[1]
		_boxes[id] = box
		_net[id] = [spot[0], spot[1], 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, false]
		_progress[id] = 0.0
		if is_server():
			_sv_hint[id] = _track.nearest(Vector2(spot[0].x, spot[0].z))
	if _boxes.has(local_id()):
		var own: Node3D = _boxes[local_id()]
		_pos = own.position
		_heading = own.rotation.y
		_hint = _track.nearest(Vector2(_pos.x, _pos.z))
		own.character.set_name_visible(false)
	if not NetworkManager.is_dedicated_server():
		_camera = Camera3D.new()
		_camera.fov = 72.0
		_camera.far = 700.0
		_camera.top_level = true
		add_child(_camera)
		_camera.make_current()
		var target: Node3D = _boxes.get(local_id(), _boxes[p_players[0]])
		_cam_pos = target.position + target.global_basis.z * 7.0 + Vector3.UP * 3.0
		_update_camera(1.0)
		_wind_sound = Sfx.loop("wind", self)
		if _track.theme == "winter":
			_camera.add_child(_make_snowfall())
		_build_hud()
	PadPlay.make(self)
	if _camera and _boxes.has(local_id()) and not _is_bot and GameHelp.is_new(PUSH_KEY):
		_push_key = PushKey.new()
		_hud.add_child(_push_key)


func start() -> void:
	_running = true
	_show_message(tr("%s – Anschieben!") % tr(_track.layout_name), PUSH_TIME)
	MinigameMusic.play(self, MinigameMusic.RACE)


func on_player_left(id: int) -> void:
	rpc_clients(&"_rpc_player_left", id)
	_on_player_left(id)
	_check_end()


func force_finish() -> void:
	_finish_game()
	finish_now() # Zeit ist um: kein Schlussbild mehr, bzw. das laufende beenden


## Rekorde je Strecke; die erste Strecke behält den alten Eintrag ohne Zusatz.
func record_variant() -> String:
	return "" if _track.layout_index == 0 else _track.layout_name


## Schneefall um die Kamera (Schneehang). Gleiche Materialeinstellungen wie der Staub der
## Kisten (soapbox.gd), also keine neue Shader-Variante.
func _make_snowfall() -> CPUParticles3D:
	var snow := CPUParticles3D.new()
	snow.amount = 500
	snow.lifetime = 2.5
	snow.preprocess = 2.5
	snow.local_coords = true
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(22, 1, 22)
	snow.position = Vector3(0, 9, -10)
	snow.direction = Vector3.DOWN
	snow.spread = 15.0
	snow.initial_velocity_min = 3.0
	snow.initial_velocity_max = 5.0
	snow.gravity = Vector3(0.6, -2.0, 0)
	snow.color = Color(1, 1, 1, 0.9)
	var mesh := SphereMesh.new()
	mesh.radius = 0.05
	mesh.height = 0.1
	mesh.radial_segments = 4
	mesh.rings = 2
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mesh.material = mat
	snow.mesh = mesh
	return snow


## Himmel, Nebel und Wetter passend zur Strecke (die Heuwiese bleibt wie in der Szene).
## Das Environment wird kopiert, die Szenen-Ressource bleibt für die nächste Runde unverändert.
func _apply_theme() -> void:
	var theme: Dictionary = Track.THEMES[_track.theme]
	if not theme.has("sky_top"):
		return
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we and we.environment:
		var env := we.environment.duplicate(true) as Environment
		env.fog_light_color = theme["sky_horizon"]
		env.fog_density *= float(theme["fog"])
		if env.sky:
			var sky_mat := env.sky.sky_material
			if sky_mat is ProceduralSkyMaterial:
				sky_mat.sky_top_color = theme["sky_top"]
				sky_mat.sky_horizon_color = theme["sky_horizon"]
				sky_mat.ground_horizon_color = theme["sky_horizon"]
			elif sky_mat is ShaderMaterial:
				sky_mat.set_shader_parameter("top_color", theme["sky_top"])
				sky_mat.set_shader_parameter("horizon_color", theme["sky_horizon"])
		we.environment = env


## Startaufstellung: zwei Spalten auf der Startrampe, ab 9 Spielern drei (hinter der vierten
## Reihe ist die Rampe zu Ende).
func _grid_spot(i: int, player_count: int) -> Array:
	var row := i / 2
	var side := 2.0 if i % 2 == 0 else -2.0
	if player_count > 8:
		row = i / 3
		side = (i % 3 - 1) * 3.0
	var idx := _track.index_at(Track.START_S - row * 3.5)
	var p := _track.world(idx, side)
	return [p, _track.heading(idx)]


func _process(delta: float) -> void:
	if _running:
		_time += delta
	_update_remote(delta)
	if _wind_sound:
		_wind_sound.volume_db = -10.0 + linear_to_db(maxf(pow(clampf(_speed / 30.0, 0.0, 1.0), 1.5), 0.0001))
	if _camera:
		_update_camera(delta)
		_update_hud(delta)
	if is_server() and not _done:
		_server_tick(delta)


func _physics_process(delta: float) -> void:
	if _boxes.has(local_id()) and not _podium.has(local_id()):
		_drive(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("jump") and _running and not _rolling and not _is_bot:
		_push = minf(PUSH_MAX, _push + PUSH_PER_PRESS)
		_presses += 1
		if _push_key:
			_push_key.hit()
		Sfx.play("schieben", -8.0, 0.1, self)


# --- Fahren (eigene Kiste) --------------------------------------------------------------

func _drive(delta: float) -> void:
	var box: Node3D = _boxes[local_id()]
	# Anschieben
	if _running and not _rolling:
		if _is_bot:
			_bot_push_timer -= delta
			if _bot_push_timer <= 0.0:
				_bot_push_timer = randf_range(0.12, 0.25)
				_push = minf(PUSH_MAX, _push + PUSH_PER_PRESS)
		if _time >= PUSH_TIME:
			_rolling = true
			_speed = 3.0 + _push
			_kick(6.0)
			_show_message("Los!", 1.0)
	var steer := 0.0
	var brake := false
	_tuck = false
	if _rolling and not _finished_local:
		if _is_bot:
			var bot := _bot_input()
			steer = bot.x
			_tuck = bot.y > 0.5
		elif not GameManager.local_menu_open:
			steer = Input.get_action_strength("move_left") - Input.get_action_strength("move_right")
			_tuck = Input.is_action_pressed("move_forward")
			brake = Input.is_action_pressed("move_back")
	elif _finished_local:
		brake = true
	_steer = lerpf(_steer, steer, 1.0 - exp(-8.0 * delta))
	_crash_cooldown = maxf(0.0, _crash_cooldown - delta)
	_wall_cooldown = maxf(0.0, _wall_cooldown - delta)
	_boost_cooldown = maxf(0.0, _boost_cooldown - delta)
	if not (_pos.is_finite() and _vel.is_finite() and is_finite(_speed) and is_finite(_vy)):
		_reset_to_track() # kaputte Rechnung: zurück auf die Strecke
	var pos2 := Vector2(_pos.x, _pos.z)
	_hint = _track.nearest(pos2, _hint)
	var s := _track.s_at(pos2, _hint)
	var lat := _track.lateral(pos2, _hint)
	if _rolling:
		var forward := Vector2(-sin(_heading), -cos(_heading))
		var along := forward.dot(_track.tangents[_hint])
		var accel := 0.0
		if not _airborne:
			# Hangabtrieb: Höhenunterschied über 1 m Fahrt in Fahrtrichtung
			accel += GRAVITY * (_track.height(s) - _track.height(s + along))
			accel -= ROLL
			if accel > 0.0:
				accel *= lerpf(LOW_SPEED_BOOST, 1.0, smoothstep(LOW_SPEED_FULL, LOW_SPEED_END, _speed))
			if absf(lat) > Track.HALF_WIDTH:
				accel -= OFFROAD_DRAG
			for mud in _track.mud_spots:
				if pos2.distance_squared_to(mud) < Track.MUD_RADIUS * Track.MUD_RADIUS:
					accel -= MUD_DRAG
					_steer += sin(_time * 23.0) * 0.4 # rutschig
			if brake:
				accel -= BRAKE
		accel -= DRAG * (TUCK_DRAG if _tuck else 1.0) * _speed * _speed
		_speed = maxf(_speed + accel * delta, 0.0 if _finished_local else MIN_SPEED)
		var turn := TURN_RATE * (TUCK_TURN if _tuck else 1.0) * (0.35 if _airborne else 1.0)
		_heading += _steer * turn * clampf(_speed / 6.0, 0.0, 1.0) * delta
		forward = Vector2(-sin(_heading), -cos(_heading))
		_vel = _vel.lerp(forward * _speed, 1.0 - exp(-(GRIP * (0.15 if _airborne else 1.0)) * delta))
		pos2 += _vel * delta
		# Boost-Pfeile
		if not _airborne and _boost_cooldown <= 0.0:
			for boost in _track.boost_spots:
				if pos2.distance_squared_to(boost) < Track.BOOST_RADIUS * Track.BOOST_RADIUS:
					_speed += BOOST_SPEED
					_vel = Vector2(-sin(_heading), -cos(_heading)) * _speed
					_boost_cooldown = 1.0
					_kick(10.0)
					Sfx.play("boost", -13.0, 0.0, self)
					if not _is_bot:
						_show_message("Boost!", 0.8)
	# Strohballen-Inseln und Reifenstapel
	for k in _track.hay_spots.size():
		var spot := _track.hay_spots[k]
		var off := pos2 - spot
		var d := off.length()
		var r := _track.hay_radius[k] + BOX_RADIUS
		if d < r and d > 0.01 and not _airborne:
			pos2 = spot + off / d * r
			if _crash_cooldown <= 0.0:
				_speed *= 0.45
				_vel *= 0.45
				_crash_cooldown = 0.6
				_kick(0.0, 0.6)
				Sfx.play("stroh", -5.0, 0.1, self)
				if not _is_bot:
					_show_message(tr("Rumms! %s") % tr(_track.obstacle_name(_track.hay_kind[k])), 1.0)
	# Andere Kisten: auseinanderschieben, und jede neue Berührung kostet einmal Tempo
	for id: int in _contacts.keys():
		_contacts[id] -= delta
		if _contacts[id] <= 0.0:
			_contacts.erase(id)
	for id: int in _boxes:
		if id == local_id():
			continue
		var other: Vector3 = _boxes[id].position
		var off := pos2 - Vector2(other.x, other.z)
		var d := off.length()
		if d < BOX_RADIUS * 2.0 and d > 0.01 and absf(other.y - _pos.y) < 1.2:
			var shove := off / d * (BOX_RADIUS * 2.0 - d)
			# Von hinten angeschoben zu werden bringt nichts, sonst wären Zeiten im Pulk schneller als allein: Der Hintere bleibt hängen
			pos2 += shove - _track.tangents[_hint] * maxf(0.0, shove.dot(_track.tangents[_hint]))
			if not _contacts.has(id) and _rolling and not _finished_local:
				_speed *= 1.0 - BUMP_COST
				_kick(0.0, 0.2)
				Sfx.play("rempler", -10.0, 0.1, self)
			_contacts[id] = BUMP_APART
	# Begrenzung: Bande am Rand und Querbanden an Anfang und Ende (niemand fällt heraus)
	var clamped := _track.clamp_to_track(pos2, _hint, Track.LIMIT - BOX_RADIUS * 0.6)
	if pos2.distance_to(clamped[0]) > 4.0:
		_airborne = false # weit daneben gewesen: auf die Fahrbahn setzen statt fallen lassen
		_vel = Vector2.ZERO
	pos2 = clamped[0]
	_hint = clamped[2]
	var n: Vector2 = clamped[1]
	if n != Vector2.ZERO:
		var into := _vel.dot(n)
		if into > 0.0:
			# Seitliches Tempo weg und Kiste entlang der Bande drehen: so schleift man,
			# statt jedes Bild Tempo zu verlieren. Nur ein harter Einschlag kostet mehr.
			_vel -= n * into
			var t := _track.tangents[_hint]
			_heading = lerp_angle(_heading, atan2(-t.x, -t.y), 1.0 - exp(-6.0 * delta))
			_speed = maxf(_speed - WALL_RUB * delta, MIN_SPEED)
			if into > 4.0 and _wall_cooldown <= 0.0:
				_speed = maxf(_speed - into * 0.35, MIN_SPEED)
				_wall_cooldown = 0.5
				_kick(0.0, 0.4)
				Sfx.play("stroh", -11.0, 0.1, self)
	# Höhe: am Boden der Fahrbahn folgen, nach einer Schanze fliegen
	s = _track.s_at(pos2, _hint)
	var ground := _track.height(s)
	if _airborne:
		_vy -= AIR_GRAVITY * delta
		_pos.y += _vy * delta
		if _pos.y <= ground:
			_pos.y = ground
			_airborne = false
			box.land_puff()
			Sfx.play("landung", -8.0, 0.1, self)
			_kick(2.0, clampf(-_vy / 12.0, 0.0, 0.8))
	else:
		var vy_ground := (ground - _pos.y) / maxf(delta, 0.001)
		# Schanzenkante überfahren: abheben (fest über die Streckenposition statt über
		# Höhensprünge, damit man nie durch die Rampe fällt)
		if _rolling and s > _last_s and _track.kicker(_last_s) > Track.KICK_HEIGHT * 0.5 and _track.kicker(s) == 0.0:
			_airborne = true
			_vy = maxf(_vy, 0.0) + _speed * LAUNCH_FACTOR
			_pos.y = maxf(_pos.y, ground) + _vy * delta
		else:
			_vy = vy_ground
			_pos.y = ground
	_last_s = s
	_pos.x = pos2.x
	_pos.z = pos2.y
	box.position = _pos
	box.rotation.y = _heading
	var pitch := _pitch_for(s, _heading) if not _airborne else atan2(_vy, maxf(_speed, 1.0)) * 0.6
	box.rotation.x = lerpf(box.rotation.x, pitch, 1.0 - exp(-16.0 * delta))
	box.animate(delta, _speed, _steer, _airborne, _tuck)
	if not _finished_local: # danach jubelt sie
		box.character.anim = "sit"
	_send_timer -= delta
	if _send_timer <= 0.0 and not _done:
		_send_timer = SEND_INTERVAL
		var state := [_pos, _heading, _speed, _steer, box.rotation.x, RemoteMotion.clock(), _vy,
				1.0 if _airborne else 0.0, _tuck]
		if is_server():
			_net[local_id()] = state
		else:
			rpc_server(&"_rpc_state", state)


func _reset_to_track() -> void:
	_hint = clampi(_hint, 0, _track.count() - 1)
	_pos = _track.world(_hint)
	_vel = Vector2.ZERO
	_speed = MIN_SPEED
	_vy = 0.0
	_airborne = false
	_heading = _track.heading(_hint)


## Höhe einer fremden Kiste beim Vorausrechnen (Netz-Sync), für die gezeigte Stelle p2 (Streckenposition
## s): Geradeaus weitergerechnet schoss die Kiste an Schanzen über ihre Bahn hinaus und sackte hinter
## der Kante ab (bis 0,4 m, sichtbares Ruckeln). Deshalb rechnet die Höhe hier wie beim Fahrer:
## am Boden auf der Fahrbahn, über eine Schanzenkante hinweg mit Absprung, in der Luft als Bogen. Bringt
## ein neues Paket einen anderen Ausgangspunkt, wird der Unterschied geglättet abgebaut.
func _remote_height(id: int, p2: Vector2, s: float, hint: int, delta: float) -> float:
	var newest: Array = _buffers[id].newest()
	var ground := _track.height(s)
	var memo: Array = _remote_y.get(id, [newest, 0.0])
	var offset: float = memo[1]
	if memo[0] != newest:
		offset += _height_from(memo[0], p2, s, hint) - _height_from(newest, p2, s, hint)
		if absf(offset) > 3.0:
			offset = 0.0 # Sprung (Neustart): nicht glätten
	var smoothing := float(RemoteMotion.settings_for("seifenkiste")["smoothing"])
	offset = 0.0 if smoothing <= 0.0 else lerpf(offset, 0.0, 1.0 - exp(-smoothing * delta))
	_remote_y[id] = [newest, offset]
	return maxf(_height_from(newest, p2, s, hint) + offset, ground)


## Höhe an der Stelle p2/s, ausgehend vom Zustand state ([Zeit, Position, Gier, Daten] aus RemoteMotion).
func _height_from(state: Array, p2: Vector2, s: float, hint: int) -> float:
	var pos: Vector3 = state[1]
	var data: Array = state[3]
	var ground := _track.height(s)
	var from2 := Vector2(pos.x, pos.z)
	var speed := maxf(float(data[0]), 1.0)
	var from_s := _track.s_at(from2, _track.nearest(from2, hint))
	if s <= from_s:
		return maxf(pos.y, ground) # hinter dem Zustand (Glättung): nichts vorauszurechnen
	var dt := from2.distance_to(p2) / speed
	var vy := float(data[3])
	if float(data[4]) > 0.5:
		return pos.y + vy * dt - 0.5 * AIR_GRAVITY * dt * dt
	# Am Boden: über eine Schanzenkante hinweg? Dann abheben wie beim Fahrer (_physics_process)
	for js in _track.jump_s:
		var lip: float = js + Track.KICK_LEN
		if from_s < lip and s >= lip and _track.kicker(from_s) > 0.0:
			var t := (s - lip) / speed
			var up := maxf(vy, 0.0) + speed * LAUNCH_FACTOR
			return _track.base_height(lip) + Track.KICK_HEIGHT + up * t - 0.5 * AIR_GRAVITY * t * t
	return ground


## Neigung der Kiste entlang der Fahrbahn (Nase hoch = positiv).
func _pitch_for(s: float, heading: float) -> float:
	var forward := Vector2(-sin(heading), -cos(heading))
	var along := forward.dot(_track.tangents[_track.index_at(s)])
	return atan2(_track.height(s + along) - _track.height(s - along), 2.0)


## Bot: wählt die freie Spur (seitlicher Versatz), die am wenigsten Lenken kostet, und
## zielt auf einen Punkt voraus. Sind alle Spuren irgendwo versperrt, zählt das nächste Hindernis: Zählte ein fernes genauso
## viel, führe er in den Strohballen direkt vor sich und bliebe in der Kerbe zwischen zweien stecken.
## Rückgabe: (Lenkung, Ducken).
func _bot_input() -> Vector2:
	var here := _track.lateral(Vector2(_pos.x, _pos.z), _hint)
	# Hindernisse in den nächsten ~40 m: (seitlicher Versatz, Sperrbreite, Stützpunkte bis dorthin)
	var blocks: Array[Vector3] = []
	for k in _track.hay_spots.size():
		var spot := _track.hay_spots[k]
		var i := _track.nearest(spot, _hint + 10, 12)
		if i >= _hint and i <= _hint + 20:
			blocks.append(Vector3(_track.lateral(spot, i), _track.hay_radius[k] + BOX_RADIUS + 0.45, i - _hint))
	for mud in _track.mud_spots:
		var i := _track.nearest(mud, _hint + 10, 12)
		if i >= _hint and i <= _hint + 20:
			blocks.append(Vector3(_track.lateral(mud, i), Track.MUD_RADIUS + 0.3, i - _hint))
	var best := _bot_offset
	var best_cost := INF
	for k in 19:
		var off := -4.5 + k * 0.5
		var cost := absf(off - here) * 0.5 + absf(off - _bot_offset) * 0.2
		for b in blocks:
			if absf(off - b.x) < b.y:
				cost += 100.0 * pow(4.0, (20.0 - b.z) / 5.0) # 10 m näher zählt viermal so viel
		if cost < best_cost:
			best_cost = cost
			best = off
	# Steckt er vor einem Hindernis fest, lenkt er quer zur freien Spur. 14 m voraus gezielt drückte er nur weiter dagegen.
	var look := 7
	if _speed < BOT_STUCK_SPEED:
		for b in blocks:
			if absf(here - b.x) < b.y and absf(best - b.x) >= b.y:
				look = mini(look, maxi(int(b.z), 1))
	var ahead := _track.world(_hint + look, best)
	var to := Vector2(ahead.x - _pos.x, ahead.z - _pos.z)
	var want := atan2(-to.x, -to.y)
	var diff := wrapf(want - _heading, -PI, PI)
	return Vector2(clampf(diff * 3.0, -1.0, 1.0), 1.0 if absf(diff) < 0.12 and blocks.is_empty() else 0.0)


func _kick(fov: float, shake := 0.0) -> void:
	_fov_kick += fov
	if shake > 0.0:
		_cam_pos += Vector3(randf_range(-0.3, 0.3), randf_range(0.0, 0.3), 0) * (1.0 + shake)


# --- Netzwerk --------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_state(state: Array) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if _boxes.has(id) and _is_valid_state(state):
		_net[id] = state
		_buffer_push(id, state)


## Prüft Typen und Werte eines Zustands vom Client.
func _is_valid_state(s: Array) -> bool:
	return s.size() == 9 and s[8] is bool and s[0] is Vector3 and s[0].is_finite() and s[0].length() < 10000.0 \
			and s.slice(1, 8).all(func(v: Variant) -> bool: return v is float and is_finite(v))


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_states(states: Dictionary, progress: Dictionary) -> void:
	for id: int in states:
		if id != local_id() and _boxes.has(id):
			_net[id] = states[id]
			_buffer_push(id, states[id])
	for id: int in progress:
		_progress[id] = progress[id]


func _buffer_push(id: int, state: Array) -> void:
	if not _buffers.has(id):
		_buffers[id] = _new_motion(id)
	_buffers[id].push(state[5], state[0], state[1], [state[2], state[3], state[4],
			state[6] if state.size() > 7 else 0.0, state[7] if state.size() > 7 else 0.0, state.size() > 8 and state[8]])


func _server_tick(delta: float) -> void:
	for id: int in _boxes:
		if not _net.has(id) or _finish_order.has(id):
			continue
		var p: Vector3 = _net[id][0]
		var idx := _track.nearest(Vector2(p.x, p.z), _sv_hint[id])
		_sv_hint[id] = idx
		# Genauer als der Stützpunkt, sonst wären dicht beieinander Fahrende gleichauf
		_sv_progress[id] = _track.s_at(Vector2(p.x, p.z), idx)
		if _running and _track.cum[idx] >= _track.finish_s:
			_finish_order.append(id)
			_finish_times[id] = _time
			if _finish_order.size() == 1:
				_end_timer = AFTER_FIRST
			_on_finished(id, _finish_order.size(), _time)
			rpc_clients(&"_rpc_finished", id, _finish_order.size(), _time)
	_broadcast_timer -= delta
	if _broadcast_timer <= 0.0:
		_broadcast_timer = SEND_INTERVAL
		for id: int in _sv_progress:
			_progress[id] = _sv_progress[id]
		rpc_clients(&"_rpc_states", _net, _sv_progress)
	if _running:
		if not _finish_order.is_empty():
			_end_timer -= delta
		_check_end()


func _check_end() -> void:
	if _done or not is_server():
		return
	var all_done := true
	for id: int in _boxes:
		if not _finish_order.has(id):
			all_done = false
	if all_done or _time >= TIME_LIMIT or (not _finish_order.is_empty() and _end_timer <= 0.0):
		_finish_game()


func _finish_game() -> void:
	if _done or not is_server():
		return
	var rest: Array = _boxes.keys().filter(func(id: int) -> bool: return not _finish_order.has(id))
	rest.sort_custom(func(a: int, b: int) -> bool: return _sv_progress.get(a, 0.0) > _sv_progress.get(b, 0.0))
	var order: Array = _finish_order.duplicate()
	order.append_array(rest)
	var scores := {}
	for i in order.size():
		scores[order[i]] = order.size() - i
	var ranking := make_ranking(scores)
	# Aufstellung im Schlussbild: der Sieger oder das Siegerteam vorn, dann die anderen wie im Rennen
	var winners: Array = order.filter(func(id: int) -> bool: return ranking[0].has(id)) if not ranking.is_empty() else []
	var lineup := winners + order.filter(func(id: int) -> bool: return not winners.has(id))
	_on_game_over(lineup, winners.size())
	rpc_clients(&"_rpc_game_over", lineup, winners.size())
	# finish_after hält die Wertung fest (Weggang, Zeitlimit), finale.gd zeigt so lange die Sieger
	finish_after(ranking, FINALE_TIME)
	if GameManager.get_phase_time_left() <= Finale.RESERVE + Finale.PHASE_CHECK: # play() würde sofort beenden
		return
	_finale.play(ranking, _finale_text(), FINALE_TIME)


func _finale_text() -> Variant:
	if _finish_order.is_empty():
		return Loc.msg("Zeit um!")
	var time := _fmt_time(_finish_times[_finish_order[0]])
	if is_team_mode():
		return Loc.msg("Als Erster im Ziel: %s  ·  %s", [get_player_name(_finish_order[0]), time])
	return Loc.msg("Siegerzeit %s", [time])


@rpc("authority", "call_remote", "reliable")
func _rpc_finished(id: int, place: int, time: float) -> void:
	_on_finished(id, place, time)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(lineup: Array, winners: int) -> void:
	_on_game_over(lineup, winners)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


func _on_finished(id: int, place: int, time: float) -> void:
	report_record([id], time) # tut nur auf dem Server etwas
	_finish_times[id] = time
	if not _finish_order.has(id):
		_finish_order.append(id)
	if _boxes.has(id):
		_boxes[id].character.anim = "cheer"
	if _scenery:
		_scenery.cheer()
	if id == local_id():
		_finished_local = true
		Sfx.play("ziel", -10.0, 0.0, self)
		_show_message(tr("Ziel!  Platz %d  ·  %s") % [place, _fmt_time(time)], 4.0)


## lineup: alle in der Reihenfolge der Aufstellung, die ersten winners davon haben gewonnen.
func _on_game_over(lineup: Array, winners: int) -> void:
	_running = false
	_done = true
	_finished_local = true
	_speed = 0.0 # sonst rauscht der Fahrtwind weiter
	_line_up(lineup.filter(func(id: int) -> bool: return _boxes.has(id)), winners)


## Schlussbild: Alle stehen im Auslauf, mit dem Zieltor im Rücken, jede Kiste nach ihrer Stelle der Bahn ausgerichtet.
func _line_up(lineup: Array, winners: int) -> void:
	var spots := Lineup.spots(lineup.size(), winners)
	for i in lineup.size():
		var id: int = lineup[i]
		var s := _track.finish_s + 12.0 - spots[i].y
		var index := _track.index_at(s)
		var flat := _track.points[index] + _track.tangents[index] * (s - _track.cum[index]) - _track.normal(index) * spots[i].x
		var yaw := _track.heading(index)
		var box: Node3D = _boxes[id]
		box.position = Vector3(flat.x, _track.height(s), flat.y)
		box.rotation = Vector3(_pitch_for(s, yaw), yaw, 0.0)
		_podium[id] = box.transform
		box.animate(1.0, 0.0, 0.0)
		box.character.anim = "cheer" if i < winners else "sit"
		box.character.set_name_visible(i < mini(winners, 3)) # dahinter lägen die Namen übereinander


func _on_player_left(id: int) -> void:
	if _boxes.has(id):
		_boxes[id].queue_free()
		_boxes.erase(id)
	_net.erase(id)
	_progress.erase(id)
	_contacts.erase(id)
	if _sync_debug:
		_sync_debug.untrack(id)


func _update_remote(delta: float) -> void:
	for id: int in _boxes:
		if _podium.has(id): # Schlussbild: steht still
			_boxes[id].animate(delta, 0.0, 0.0)
			continue
		if id == local_id() or not _buffers.has(id):
			continue
		var sample: Array = _buffers[id].sample(delta)
		if sample.is_empty():
			continue
		var box: Node3D = _boxes[id]
		var data: Array = sample[2]
		box.position = sample[0]
		# Beim Interpolieren nie in eine Schanze tauchen
		var p2 := Vector2(box.position.x, box.position.z)
		var hint: int = _track.nearest(p2, _remote_hint.get(id, -1))
		_remote_hint[id] = hint
		var s := _track.s_at(p2, hint)
		if RemoteMotion.mode_of("seifenkiste") == RemoteMotion.Mode.EXTRAPOLATION:
			box.position.y = _remote_height(id, p2, s, hint, delta)
		else:
			_remote_y.erase(id)
			box.position.y = maxf(box.position.y, _track.height(s))
		box.rotation.y = sample[1]
		box.rotation.x = lerpf(box.rotation.x, data[2], 1.0 - exp(-12.0 * delta))
		box.animate(delta, data[0] if not _done else 0.0, data[1], false, data[5] and not _finish_order.has(id))
		if not _finish_order.has(id):
			box.character.anim = "sit"


# --- Kamera und HUD ----------------------------------------------------------------------

func _update_camera(delta: float) -> void:
	var target: Node3D = _boxes.get(local_id())
	if target == null:
		var best := -INF
		var leader := -1
		for id: int in _boxes:
			if _progress.get(id, 0.0) > best:
				best = _progress.get(id, 0.0)
				target = _boxes[id]
				leader = id
		if target == null:
			return
		if not _done: # im Schlussbild steht dort der Name des Siegers
			show_spectating(leader)
	# Mausrad gedrückt halten: nach hinten schauen (Kamera springt sofort um)
	var back_now: bool = target == _boxes.get(local_id()) and not GameManager.local_menu_open \
			and Input.is_action_pressed("look_back")
	var yaw := _heading if target == _boxes.get(local_id()) else target.rotation.y
	if back_now:
		yaw += PI
	var snap: bool = back_now != _look_back
	_look_back = back_now
	var back := Vector3(sin(yaw), 0, cos(yaw))
	var want := target.position + back * 6.5 + Vector3.UP * 2.8
	_cam_pos = want if snap else _cam_pos.lerp(want, 1.0 - exp(-7.0 * delta))
	# Nie in die Fahrbahn oder eine Schanze tauchen
	var cam2 := Vector2(_cam_pos.x, _cam_pos.z)
	var ci := _track.nearest(cam2)
	_cam_pos.y = maxf(_cam_pos.y, _track.height(_track.s_at(cam2, ci)) + 1.6)
	_camera.global_position = _cam_pos
	_camera.look_at(target.position - back * 4.0 + Vector3.UP * 0.6)
	_fov_kick = lerpf(_fov_kick, 0.0, 1.0 - exp(-3.0 * delta))
	var speed := _speed if target == _boxes.get(local_id()) else 15.0
	_camera.fov = 68.0 + clampf(speed / 30.0, 0.0, 1.4) * 12.0 + _fov_kick


func _place_of(id: int) -> int:
	var ids: Array = _boxes.keys()
	ids.sort_custom(func(a: int, b: int) -> bool:
		var fa := _finish_order.find(a)
		var fb := _finish_order.find(b)
		if fa >= 0 or fb >= 0:
			if fa < 0:
				return false
			if fb < 0:
				return true
			return fa < fb
		return _progress.get(a, 0.0) > _progress.get(b, 0.0))
	return ids.find(id) + 1


func _fmt_time(t: float) -> String:
	var tenths := roundi(t * 10.0) # erst runden, sonst steht da „0:60.0“
	return "%d:%04.1f" % [tenths / 600, (tenths % 600) / 10.0]


func _show_message(text: String, seconds: float) -> void:
	if _center_label:
		_center_label.text = text
		_message_time = seconds


func _update_hud(delta: float) -> void:
	_message_time -= delta
	if _message_time <= 0.0 and _center_label and not _done:
		_center_label.text = ""
	var own := _boxes.has(local_id())
	var left := maxf(0.0, TIME_LIMIT - _time)
	var extra := "  ·  " + tr("Ziel schließt bald") if not _finish_order.is_empty() and not _done else ""
	_status_label.text = "%s  ·  %s%s" % [tr(_track.layout_name), _fmt_time(_time), extra]
	if left < 15.0 and _running:
		_status_label.text += "  ·  " + tr("noch %d s") % ceili(left)
	_place_label.text = ("%d." % _place_of(local_id())) if own else ""
	_speed_label.text = ("%d km/h%s" % [roundi(_speed * 3.6), "  ·  " + tr("geduckt") if _tuck else ""]) if own else ""
	_push_bar.visible = own and _running and not _rolling
	_push_bar.value = _push
	if _running and not _rolling and own:
		_center_label.text = tr("Anschieben!  %d") % ceili(PUSH_TIME - _time)
		_hint_label.text = Keybinds.fill(tr("{jump} schnell drücken: mehr Schwung am Start"))
	elif _time < PUSH_TIME + 8.0 and own:
		_hint_label.text = Keybinds.fill(tr("{move_left.1}/{move_right.1} lenken · {move_forward.1} ducken (schneller, aber träger) · {move_back.1} bremsen · %s") % tr(_track.avoid_text()))
	else:
		_hint_label.text = ""
	if _push_key:
		_push_key.visible = _running and not _rolling
		if _push_key.visible:
			_hint_label.text = ""
		elif _rolling:
			if _presses >= PUSH_LEARNED:
				GameHelp.mark_seen(PUSH_KEY)
			_push_key.queue_free()
			_push_key = null
	var ids: Array = _boxes.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return _place_of(a) < _place_of(b))
	var rows: Array = []
	for id: int in ids:
		rows.append({ "id": id, "name": get_player_name(id), "color": NetworkManager.get_player_color(id), "place": _place_of(id),
				"own": id == local_id(), "value": _fmt_time(_finish_times[id]) if _finish_times.has(id) else "" })
	_board.set_rows(rows)
	_speed_label.visible = _speed_label.text != ""
	_profile.queue_redraw()


func _build_hud() -> void:
	_hud = CanvasLayer.new()
	add_child(_hud)
	var plate := PartyTheme.box(Color(PartyTheme.NIGHT, 0.88), PartyTheme.VIOLET, 2, 12, 16.0, 5.0)
	_status_label = _label(22, Color.WHITE)
	_status_label.add_theme_stylebox_override("normal", plate)
	_status_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_status_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_status_label.offset_top = 14.0
	_hud.add_child(_status_label)
	_place_label = _label(72, Color(1, 0.85, 0.3))
	PartyTheme.make_title(_place_label, 84)
	_place_label.position = Vector2(28, HudKit.BELOW_ROUND - 4.0)
	_place_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_hud.add_child(_place_label)
	_speed_label = _label(30, Color.WHITE)
	PartyTheme.make_title(_speed_label, 30, Color.WHITE)
	_speed_label.add_theme_stylebox_override("normal", plate)
	_speed_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_speed_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_speed_label.offset_left = -20.0
	_speed_label.offset_right = -20.0
	_speed_label.offset_top = -72.0
	_speed_label.offset_bottom = -20.0
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud.add_child(_speed_label)
	_center_label = _label(54, Color(1, 0.9, 0.4))
	PartyTheme.make_title(_center_label, 52)
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-500, -170)
	_center_label.custom_minimum_size = Vector2(1000, 0)
	_hud.add_child(_center_label)
	_hint_label = _label(20, Color(1, 1, 1, 0.9))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.offset_left = -290.0 # zwischen Höhenprofil und Tempo, notfalls in zwei Zeilen
	_hint_label.offset_right = 290.0
	_hint_label.offset_top = -72.0
	_hint_label.offset_bottom = -12.0
	_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_hint_label)
	_push_bar = ProgressBar.new()
	_push_bar.show_percentage = false
	_push_bar.max_value = PUSH_MAX
	_push_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_push_bar.position = Vector2(-200, -90)
	_push_bar.custom_minimum_size = Vector2(400, 22)
	_push_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.6, 0.2)
	fill.set_corner_radius_all(6)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.5)
	back.set_corner_radius_all(6)
	_push_bar.add_theme_stylebox_override("fill", fill)
	_push_bar.add_theme_stylebox_override("background", back)
	_hud.add_child(_push_bar)
	_board = HudKit.Board.new()
	_board.title = "Rennen"
	_board.width = 250.0
	HudKit.make(self).add(_board, HudKit.TOP_RIGHT)
	# Höhenprofil der Strecke mit allen Kisten (unten links)
	_profile = Control.new()
	_profile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_profile.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_profile.position = Vector2(20, -130)
	_profile.custom_minimum_size = Vector2(300, 100)
	_profile.draw.connect(_draw_profile)
	_hud.add_child(_profile)


func _draw_profile() -> void:
	var n := _track.count()
	var top := _track.heights[0]
	var bottom := top
	for h in _track.heights:
		bottom = minf(bottom, h)
	var to_screen := func(s: float, h: float) -> Vector2:
		return Vector2(s / _track.length * 300.0, (top - h) / maxf(top - bottom, 1.0) * 90.0 + 5.0)
	_profile.draw_style_box(HudKit.Draw.panel(), Rect2(-10, -12, 322, 122))
	var pts := PackedVector2Array()
	for i in range(0, n, 4):
		pts.append(to_screen.call(_track.cum[i], _track.heights[i]))
	_profile.draw_polyline(pts, Color(0, 0, 0, 0.55), 7.0, true)
	_profile.draw_polyline(pts, Color(0.95, 0.9, 0.8, 0.9), 3.0, true)
	var finish: Vector2 = to_screen.call(_track.finish_s, _track.base_height(_track.finish_s))
	_profile.draw_line(finish + Vector2(0, -12), finish + Vector2(0, 6), Color.WHITE, 3.0)
	for id: int in _boxes:
		var s: float = _progress.get(id, 0.0)
		if id == local_id():
			s = _track.cum[_hint]
		var dot: Vector2 = to_screen.call(s, _track.base_height(s))
		var r := 6.5 if id == local_id() else 5.0
		_profile.draw_circle(dot, r + 1.5, Color.BLACK)
		_profile.draw_circle(dot, r, NetworkManager.get_player_color(id))


func _label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 7)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Puffer für einen fremden Spieler; die Debug-Anzeige (Spielleiter: Netz-Sync) liest mit.
func _new_motion(id: int) -> RemoteMotion:
	var motion := RemoteMotion.new("seifenkiste", 10.0)
	if _sync_debug == null:
		_sync_debug = RemoteMotionDebug.new("seifenkiste", _world)
		add_child(_sync_debug)
	_sync_debug.track(id, motion)
	return motion
