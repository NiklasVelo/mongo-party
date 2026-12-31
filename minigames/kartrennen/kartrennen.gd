extends Minigame
## Kartrennen: 3 Runden auf einem Rundkurs. Jeder fährt sein Kart selbst (client-autoritativ,
## wie im Flieger), der Server zählt Runden und Plätze aus den gemeldeten Positionen.
## Driften (Leertaste beim Lenken) lädt einen Mini-Boost, Boost-Felder geben Tempo.
## Strecke: Jede Runde eine aus Track.LAYOUTS, gewählt über die Rundensaat (auf allen Rechnern gleich).
## Sicherheitsnetz: Wer trotz Begrenzung von der Strecke gerät, kommt an den letzten Kontrollpunkt zurück.
## Rempler: Der Server rechnet mit der Rammphysik (minigames/shared/ram_physics.gd), wer wen rammt,
## und schickt jedem Fahrer seine Tempoänderung (Schub nach vorn/hinten aufs Tempo, zur Seite als
## Rutschen, nach oben als Hüpfer).
## Aufholbonus (Gummiband): Wer weit hinter dem Führenden liegt, fährt etwas schneller (COMEBACK_…).

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const Scenery := preload("res://minigames/kartrennen/kart_kulisse.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Track := preload("res://minigames/kartrennen/track.gd")
const Kart := preload("res://minigames/kartrennen/kart.gd")
const LapTimer := preload("res://minigames/kartrennen/lap_timer.gd")
const CmdLine := preload("res://core/cmdline.gd")
const RemoteMotion := preload("res://core/remote_motion.gd")
const RemoteMotionDebug := preload("res://core/remote_motion_debug.gd")
const Highscores := preload("res://core/highscores.gd")
const RamPhysics := preload("res://minigames/shared/ram_physics.gd")
const BotLevel := preload("res://core/bot_level.gd")
const Finale := preload("res://minigames/shared/finale.gd")
const StartLight := preload("res://minigames/kartrennen/startampel.gd")
const Lineup := preload("res://minigames/seifenkiste/siegerplatz.gd")

const LAPS := 3
## Mutation: Gas/Bremse und Lenkung vertauscht, dafür nur MIXED_UP_LAPS Runden. Gilt nur für
## Menschen (Bots fahren normal). Ohne Rekorde und Bestenliste, die gelten für die normale Runde.
const MIXED_UP := "verdreht"
const MIXED_UP_LAPS := 1
const HINT := "{move_forward.1} Gas · {move_back.1} Bremse/Rückwärts · {move_left.1}/{move_right.1} lenken · {jump} beim Lenken: Driften (lange driften = Boost) · {interact}: Hupe" # loc
const MIXED_UP_HINT := "Vertauscht! {move_back.1} Gas · {move_forward.1} Bremse/Rückwärts · {move_right.1}/{move_left.1} lenken · {jump} beim Lenken: Driften · {interact}: Hupe" # loc
const TIME_LIMIT := 210.0
## Nach dem ersten Zieleinlauf haben die anderen noch so lange Zeit
const AFTER_FIRST := 30.0
## So lange steht das Schlussbild (finale.gd): der Sieger vor der Ziellinie, dahinter das Feld
const FINALE_TIME := 4.0
## So lange bleibt die Kamera nach der eigenen Zieldurchfahrt noch am eigenen Kart, dann schaut man den Fahrenden zu
const WATCH_DELAY := 2.5
## Von selbst wechselt die Kamera erst zum neuen Führenden, wenn er so viele Meter vorn liegt (sonst spränge sie im Zweikampf)
const WATCH_LEAD := 12.0
const SEND_INTERVAL := 0.033

# Fahrphysik
const MAX_SPEED := 26.0
const ACCEL := 13.0
const BRAKE := 28.0
const REVERSE_MAX := 7.0
const COAST := 5.0
const TURN_RATE := 1.9
const GRIP := 9.0
const OFFROAD_FACTOR := 0.5
const BOOST_FACTOR := 1.35
const PAD_BOOST := 1.4
# Drift: alle Stellschrauben. Die Wirkung misst tools/kart_test.tscn (Kurvenradius, Rundenzeit).
## Ab diesem Tempo (m/s) beginnt ein Drift, unter dem zweiten endet er
const DRIFT_START_SPEED := 12.0
const DRIFT_END_SPEED := 8.0
## So schnell dreht sich das Kart im Drift, als Anteil der normalen Lenkung (TURN_RATE): beim
## Einlenken (enger), ohne Lenken und beim Gegenlenken (weiter; unter 0 = aus der Kurve heraus)
const DRIFT_TURN_IN := 1.15
const DRIFT_TURN_NEUTRAL := 0.6
const DRIFT_TURN_COUNTER := -0.2
## Wie schnell die Fahrtrichtung der Nase folgt: kleiner = rutscht weiter nach außen
const DRIFT_GRIP := 3.0
## Höchsttempo im Drift: kleiner = Driften kostet mehr und lohnt nur in echten Kurven
const DRIFT_SPEED := 0.95
## Nur Optik: So weit (rad) steht das Heck zusätzlich nach außen
const DRIFT_TAIL_ANGLE := 0.25
## Drift-Boost: Nach so vielen Sekunden Drift gibt es einen kleinen, dann einen großen Boost.
## Es zählt nur, was auch um die Kurve geht: Gegenlenken lädt langsamer oder gar nicht, sonst
## gäbe es den Boost auch auf der Geraden.
const DRIFT_LEVEL_1 := 0.7
const DRIFT_LEVEL_2 := 1.6
const DRIFT_BOOST_SMALL := 0.8
const DRIFT_BOOST_TIME := 1.9
## Windschatten: dicht hinter einem anderen Kart -> höhere Endgeschwindigkeit, nach
## voller Ladung ein kurzer Schub
const DRAFT_RANGE := 14.0
const DRAFT_CONE := 0.22 # Winkel in rad zur Fahrtrichtung
const DRAFT_CHARGE := 1.2
const DRAFT_TOP := 1.12
const DRAFT_BOOST := 0.9
const KART_RADIUS := 0.95
## Aufholbonus (Gummiband): Wer hinter dem Führenden liegt, bekommt mehr Höchsttempo und
## Beschleunigung, je nach Rückstand in Metern Fahrstrecke (sanft ansteigend, gedeckelt). Der
## Führende wird nie gebremst. Der Rückstand kommt aus dem Fortschritt, den der Server an alle
## schickt; jeder rechnet damit sein eigenes Kart (comeback_bonus).
const COMEBACK_ENABLED := true
## Unter diesem Rückstand (m) gibt es nichts (enges Duell, Startaufstellung mit 12 ca. 15 m)
const COMEBACK_GAP_START := 20.0
## Ab diesem Rückstand (m, ca. 8 s bei vollem Tempo) gibt es den vollen Bonus
const COMEBACK_GAP_FULL := 200.0
## Voller Bonus: so viel mehr Höchsttempo und Beschleunigung (0.15 = +15 %)
const COMEBACK_MAX := 0.15
## Ab so viel Bonus zählt eine Runde nicht für „Schnellste Runde“ und das Rennen nicht für den Rekord
const COMEBACK_RECORD_LIMIT := 0.02
## Rempler: So schnell (1/s) baut sich das Rutschen zur Seite ab, so schwer zieht es den Hüpfer zurück
const KNOCK_DECAY := 2.4
const HOP_GRAVITY := 22.0
## Höchstens so schnell (m/s) hüpft ein Kart nach einem Rempler hoch (ca. 1,8 m), niemand fliegt weg
const HOP_MAX := 9.0
## Berührung mit einem anderen Kart: Sie kostet einmal diesen Anteil des Tempos, egal wie lange sie dauert. Erst wenn die Karts so
## lange (s) auseinander waren, zählt die nächste. So viel kostete früher die mittlere Berührung (3 % je Bild, gemessen mit
## tools/kartrennen_messreihe.tscn). Den Rempler (wer wen wegschubst) rechnet davon getrennt der Server.
const BUMP_COST := 0.2
const BUMP_APART := 0.5
## Server: Ein Kart, das als verloren gemeldet wird, bekommt höchstens so oft (s) den Befehl zum Zurücksetzen
const RESCUE_COOLDOWN := 1.0
## Bots, je Stärke (BotLevel: leicht, mittel, schwer). Leicht driftet nie, mittel nur in engen Kurven, ohne laufenden Boost und
## bis zum kleinen Boost, schwer überall, wo es sich lohnt, und bis zum großen (gemessen mit tools/kartrennen_messreihe.tscn).
## Ab dieser Biegung (rad) der nächsten BOT_BEND_POINTS Stützpunkte beginnt der Drift, unter der zweiten ist die Kurve vorbei.
const BOT_BEND_POINTS := 14
const BOT_DRIFT_BEND := [INF, 0.95, 0.4]
const BOT_DRIFT_END := [0.0, 0.35, 0.15]
## So lange laden sie höchstens, und mit mehr Restboost als das beginnen sie keinen neuen Drift
const BOT_DRIFT_CHARGE := [0.0, DRIFT_LEVEL_1 + 0.1, DRIFT_LEVEL_2 + 0.05]
const BOT_DRIFT_BOOST := [0.0, 0.3, INF]
## Die Hupe ist die Aufnahme einer Schiffshupe (2,4 s), 5-mal so schnell abgespielt: hoch und 0,5 s kurz
const HORN_PITCH := 5.0
const HORN_VOLUME := -12.0
## Fremde Hupen leiser als die eigene, damit viele gleichzeitig nicht dröhnen
const HORN_VOLUME_OTHERS := -18.0

var _look_yaw := 0.0
var _look_idle := 0.0
var _track := Track.new()
var _karts: Dictionary = {}
var _running := false
var _done := false
var _time := 0.0
var _end_timer := 0.0 # Restzeit bis das Ziel schließt, läuft ab dem ersten Zieleinlauf

# Eigenes Kart
var _pos := Vector3.ZERO
var _heading := 0.0
var _speed := 0.0
var _vel := Vector2.ZERO
var _steer := 0.0
var _drifting := false
var _drift_time := 0.0 # geladene Zeit, siehe DRIFT_LEVEL_1
var _drift_dir := 0.0
var _drift_tail := 0.0 # Optik: aktueller Winkel des Hecks
var _boost := 0.0
var _contacts := {} # id -> Restzeit, bis eine neue Berührung mit diesem Kart wieder Tempo kostet
var _knock := Vector2.ZERO # Rutschen nach einem Rempler (m/s, Welt)
var _hop := 0.0 # Höhe über der Fahrbahn nach einem Rempler
var _hop_vel := 0.0
var _draft := 0.0 # 0..1 Windschatten-Ladung
var _comeback := 0.0 # aktueller Aufholbonus des eigenen Karts (0..COMEBACK_MAX)
var _hint := -1
var _send_timer := 0.0
var _horns: Dictionary = {} # id -> AudioStreamPlayer3D der letzten Hupe
var _finished_local := false
var _finished_for := 0.0 # Sekunden seit der eigenen Zieldurchfahrt
var _watched := 0 # wem die Kamera folgt (0 = noch niemandem)
var _watch_pick := 0 # selbst gewählt (0 = von selbst dem Führenden)
var _is_bot := false
## Rundenzahl dieser Partie (LAPS, mit Mutation MIXED_UP_LAPS) und ob die Steuerung vertauscht ist
var _lap_count := LAPS
var _mixed_up := false
var _bot_offset := 0.0
var _bot_drift := false
var _finale: Finale
var _podium: Dictionary = {} # id -> Transform3D: Aufstellung im Schlussbild
var _light: StartLight
## Letzter Stützpunkt, an dem das eigene Kart sicher auf der Fahrbahn war (Sicherheitsnetz)
var _checkpoint := 0
var _rescues := 0

# Netz: id -> {pos, heading, speed, steer, drift, boost}
var _net: Dictionary = {}
var _sync_debug: RemoteMotionDebug = null
var _buffers: Dictionary = {} # id -> RemoteMotion (Sync-Modus umschaltbar, fremde Karts gleichmäßig abspielen)
var _look_back := false
# Server: Fortschritt
var _sv_hint: Dictionary = {}
var _sv_lap: Dictionary = {}
var _sv_progress: Dictionary = {}
var _finish_order: Array[int] = []
var _finish_times: Dictionary = {}
var _lap_timer := LapTimer.new(_track)
var _broadcast_timer := 0.0
var _rams := RamPhysics.new()
var _bump_count := 0
var _sv_rescue_at: Dictionary = {} # id -> Uhrzeit des letzten Zurücksetzens
var _sv_comeback_race: Dictionary = {} # id -> true: hatte im Rennen Aufholbonus (kein Rekord)
var _sv_comeback_lap: Dictionary = {} # id -> true: hatte in der laufenden Runde Aufholbonus
# Alle: Fortschritt/Platz aus Server-Broadcast
var _progress: Dictionary = {}
var _laps: Dictionary = {}
# Alle: Rundenzeiten, die der Server gemessen hat (0 = noch keine)
var _last_lap := 0.0 # eigene
var _best_lap := 0.0 # eigene beste
var _race_best_lap := { "value": INF, "name": "" } # schnellste von allen in diesem Rennen
var _lap_flash := 0.0 # Restzeit, in der die Anzeige golden ist

var _camera: Camera3D
var _cam_pos := Vector3.ZERO
var _fov_kick := 0.0
var _scenery: Scenery
var _status_label: Label
var _lap_label: Label
var _place_label: Label
var _speed_label: Label
var _comeback_label: Label
var _center_label: Label
var _hint_label: Label
var _board: HudKit.Board
var _minimap: Control
var _message_time := 0.0

@onready var _world: Node3D = $World
@onready var _hud: Control = %Hud


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self)
	_mixed_up = has_mutation(MIXED_UP)
	_lap_count = MIXED_UP_LAPS if _mixed_up else LAPS
	_track = Track.new(_pick_track())
	NetworkManager.log_info("Kartrennen: Strecke %s" % _track.layout["name"])
	_lap_timer = LapTimer.new(_track)
	if not NetworkManager.is_dedicated_server():
		_scenery = Scenery.new()
		_world.add_child(_scenery)
		_scenery.plan(_track)
	_track.build(_world)
	if _scenery:
		_scenery.build_ring()
	_apply_environment()
	_finale = Finale.make(self)
	_finale.figure_of = func(id: int) -> Node3D: return _karts[id].character if _karts.has(id) else null
	_is_bot = CmdLine.has_flag("bot") and not NetworkManager.is_dedicated_server()
	_bot_offset = randf_range(-2.5, 2.5)
	var grid := _grid(p_players.size())
	for i in p_players.size():
		var id := p_players[i]
		var kart: Node3D = Kart.new()
		kart.name = "Kart_%d" % id
		_world.add_child(kart)
		kart.build(id, NetworkManager.get_player_color(id))
		kart.add_engine_sound()
		kart.position = grid[i][0]
		kart.rotation.y = grid[i][1]
		_karts[id] = kart
		_net[id] = { "pos": grid[i][0], "heading": grid[i][1], "speed": 0.0, "steer": 0.0, "drift": 0, "boost": false,
				"vel": Vector3.ZERO }
		_progress[id] = 0.0
		_laps[id] = 0
		if is_server():
			_sv_hint[id] = _track.nearest(Vector2(grid[i][0].x, grid[i][0].z))
			_sv_lap[id] = -1 if _sv_hint[id] > _track.count() / 2 else 0
	if _karts.has(local_id()):
		var own: Node3D = _karts[local_id()]
		_pos = own.position
		_heading = own.rotation.y
		_hint = _track.nearest(Vector2(_pos.x, _pos.z))
		_checkpoint = _hint
		own.character.set_name_visible(false)
	if not NetworkManager.is_dedicated_server():
		_camera = Camera3D.new()
		_camera.fov = 72.0
		_camera.far = 600.0
		_camera.top_level = true
		add_child(_camera)
		_camera.make_current()
		var target: Node3D = _karts.get(local_id(), _karts[p_players[0]])
		_cam_pos = target.position + target.global_basis.z * 7.0 + Vector3.UP * 3.0
		_update_camera(1.0)
		_build_hud()
		_light = StartLight.new()
		_light.position = _track.world(0)
		_light.rotation.y = _track.heading(0)
		_world.add_child(_light)
		_light.build(_hud)
		_show_message(_track.layout["name"], 4.0)


## Strecke dieser Runde: aus der Rundensaat, die alle Rechner kennen. --course N erzwingt eine (Tests).
func _pick_track() -> int:
	if CmdLine.has_flag("course"):
		return clampi(CmdLine.get_value("course").to_int(), 0, Track.LAYOUTS.size() - 1)
	return Track.pick(GameManager.round_seed)


## Himmel und Dunst passend zur Strecke. Die Umgebung wird kopiert, die Szene bleibt unverändert.
func _apply_environment() -> void:
	var world_env := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env == null:
		return
	var env := world_env.environment.duplicate(true) as Environment
	var sky := env.sky.sky_material as ProceduralSkyMaterial
	sky.sky_top_color = _track.layout["sky_top"]
	sky.sky_horizon_color = _track.layout["sky_horizon"]
	sky.ground_horizon_color = _track.layout["sky_horizon"]
	sky.ground_bottom_color = (_track.layout["ground"] as Color).darkened(0.4)
	env.fog_light_color = _track.layout["sky_horizon"]
	env.fog_density = _track.layout["fog"]
	world_env.environment = env


## Der Rekord und die Bestenliste gelten je Strecke; die erste Strecke behält die bisherigen.
func record_variant() -> String:
	return "" if _track.index == 0 else _track.layout["name"]


func start() -> void:
	_running = true # „LOS!“ zeigt das Framework, die Ampel springt im selben Bild auf Grün
	MinigameMusic.play(self, MinigameMusic.RACE)


func on_player_left(id: int) -> void:
	rpc_clients(&"_rpc_player_left", id)
	_on_player_left(id)
	_check_end()


func force_finish() -> void:
	_finish_game()
	finish_now() # Zeit ist um: kein Schlussbild mehr, bzw. das laufende beenden


## Startaufstellung: zwei Spalten hinter der Ziellinie.
func _grid(n: int) -> Array:
	var result := []
	for i in n:
		var row := i / 2
		var side := 2.6 if i % 2 == 0 else -2.6
		var idx := _track.count() - 3 - row * 3
		result.append([_track.world(idx, side) + Vector3(0, 0, 0), _track.heading(idx)])
	return result


func _process(delta: float) -> void:
	if _running:
		_time += delta
		if not _finish_order.is_empty():
			_end_timer -= delta
	if _finished_local:
		_finished_for += delta
	_update_remote(delta)
	if _camera:
		_light.follow(_running, delta)
		_update_camera(delta)
		_update_hud(delta)
	if is_server() and not _done:
		_server_tick(delta)


func _physics_process(delta: float) -> void:
	if _karts.has(local_id()) and not _podium.has(local_id()):
		_drive(delta)


# --- Fahren (eigenes Kart) -----------------------------------------------------------

func _drive(delta: float) -> void:
	var kart: Node3D = _karts[local_id()]
	if _track.is_lost(_pos): # Sicherheitsnetz, z. B. nach einem kaputten Zustand
		rescue()
	var throttle := 0.0
	var steer := 0.0
	var drift_key := false
	var can_drive := _running and not _finished_local
	if can_drive and _is_bot:
		var bot := _bot_input()
		throttle = bot.x
		steer = bot.y
		drift_key = _bot_wants_drift(steer)
	elif can_drive and not GameManager.local_menu_open:
		throttle = Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
		steer = Input.get_action_strength("move_left") - Input.get_action_strength("move_right")
		drift_key = Input.is_action_pressed("jump")
		if _mixed_up:
			throttle = -throttle
			steer = -steer
	_steer = lerpf(_steer, steer, 1.0 - exp(-10.0 * delta))
	var pos2 := Vector2(_pos.x, _pos.z)
	_hint = _track.nearest(pos2, _hint)
	var lat := _track.lateral(pos2, _hint)
	var offroad := absf(lat) > Track.HALF_WIDTH + 0.6
	# Boost-Felder
	for spot in _track.boost_spots:
		if spot.distance_to(pos2) < 2.2:
			if _boost < PAD_BOOST - 0.3:
				_kick(4.0)
			_boost = maxf(_boost, PAD_BOOST)
	_boost = maxf(0.0, _boost - delta)
	# Windschatten
	var in_draft := _in_slipstream(pos2)
	if in_draft and _speed > 14.0:
		_draft = minf(1.0, _draft + delta / DRAFT_CHARGE)
		if _draft >= 1.0:
			_draft = 0.0
			_boost = maxf(_boost, DRAFT_BOOST)
			_kick(4.0)
			if not _is_bot:
				_show_message("Windschatten!", 0.8)
	else:
		_draft = maxf(0.0, _draft - delta * 0.8)
	# Gas, Bremse, Rollen
	_comeback = comeback_bonus(_comeback_gap(local_id())) if can_drive else 0.0
	var top := MAX_SPEED * (OFFROAD_FACTOR if offroad and _boost <= 0.0 else 1.0) * (BOOST_FACTOR if _boost > 0.0 else 1.0)
	top *= 1.0 + _comeback
	var accel := ACCEL * (1.0 + _comeback)
	if in_draft:
		top *= DRAFT_TOP
	if _drifting:
		top *= DRIFT_SPEED
	if _boost > 0.0:
		_speed = move_toward(_speed, top, accel * 2.5 * delta)
	elif throttle > 0.0:
		_speed = move_toward(_speed, top * throttle, accel * delta) if _speed < top * throttle else _speed
	elif throttle < 0.0:
		_speed = move_toward(_speed, -REVERSE_MAX, (BRAKE if _speed > 0.0 else ACCEL * 0.6) * delta)
	else:
		_speed = move_toward(_speed, 0.0, COAST * delta)
	if _speed > top:
		_speed = move_toward(_speed, top, 18.0 * delta)
	# Driften: Leertaste beim Lenken ab mittlerem Tempo
	if drift_key and not _drifting and absf(steer) > 0.3 and _speed > DRIFT_START_SPEED:
		_drifting = true
		_drift_dir = signf(steer)
		_drift_time = 0.0
	if _drifting:
		if not drift_key or _speed < DRIFT_END_SPEED:
			if _drift_time > DRIFT_LEVEL_2:
				_boost = maxf(_boost, DRIFT_BOOST_TIME)
				_kick(6.0)
			elif _drift_time > DRIFT_LEVEL_1:
				_boost = maxf(_boost, DRIFT_BOOST_SMALL)
				_kick(3.0)
			_drifting = false
	# Lenken. Im Drift dreht das Kart von selbst weiter, Einlenken macht die Kurve enger,
	# Gegenlenken weiter.
	var turn := _steer
	if _drifting:
		var inward := _steer * _drift_dir # 1 = einlenken, -1 = gegenlenken
		var share := lerpf(DRIFT_TURN_NEUTRAL, DRIFT_TURN_IN if inward > 0.0 else DRIFT_TURN_COUNTER, absf(inward))
		turn = _drift_dir * share
		_drift_time += delta * clampf(share / DRIFT_TURN_NEUTRAL, 0.0, 1.0)
	var grip_speed := clampf(absf(_speed) / 8.0, 0.0, 1.0)
	_heading += turn * TURN_RATE * grip_speed * signf(_speed if absf(_speed) > 0.1 else 1.0) * delta
	var forward := Vector2(-sin(_heading), -cos(_heading))
	if _drifting:
		# Rutschen: Die Fahrtrichtung kommt der Nase nur langsam nach, das Tempo bleibt erhalten
		var pace := lerpf(_vel.length(), _speed, 1.0 - exp(-GRIP * delta))
		var slide := _vel.angle_to(forward) * (1.0 - exp(-DRIFT_GRIP * delta))
		_vel = _vel.rotated(slide).normalized() * pace
	else:
		_vel = _vel.lerp(forward * _speed, 1.0 - exp(-GRIP * delta))
	pos2 += (_vel + _knock) * delta
	_knock = _knock.lerp(Vector2.ZERO, 1.0 - exp(-KNOCK_DECAY * delta))
	if _hop > 0.0 or _hop_vel > 0.0:
		_hop_vel -= HOP_GRAVITY * delta
		_hop = maxf(0.0, _hop + _hop_vel * delta)
		if _hop <= 0.0:
			_hop_vel = 0.0
	# Andere Karts: auseinanderschieben, und jede neue Berührung kostet einmal Tempo
	for id: int in _contacts.keys():
		_contacts[id] -= delta
		if _contacts[id] <= 0.0:
			_contacts.erase(id)
	var along := _track.tangents[_hint]
	for id: int in _karts:
		if id == local_id():
			continue
		var other: Vector3 = _karts[id].position
		var off := pos2 - Vector2(other.x, other.z)
		var d := off.length()
		if d < KART_RADIUS * 2.0 and d > 0.01:
			var shove := off / d * (KART_RADIUS * 2.0 - d)
			# Das Schieben selbst bringt niemanden weiter nach vorn: Wer von hinten drückt, bleibt hängen
			pos2 += shove - along * maxf(0.0, shove.dot(along))
			if not _contacts.has(id) and can_drive:
				_speed *= 1.0 - BUMP_COST
			_contacts[id] = BUMP_APART
	# Begrenzung
	_hint = _track.nearest(pos2, _hint)
	lat = _track.lateral(pos2, _hint)
	var limit := Track.LIMIT - KART_RADIUS
	if absf(lat) > limit:
		var n := _track.normal(_hint)
		pos2 -= n * (lat - signf(lat) * limit)
		var into := _vel.dot(n * signf(lat))
		if into > 0.0:
			_vel -= n * signf(lat) * into * 1.6
			_speed *= 0.6
			if into > 6.0:
				_kick(0.0, 0.5)
				Sfx.play("kart_crash", -10.0, 0.1)
		var knock_in := _knock.dot(n * signf(lat))
		if knock_in > 0.0:
			_knock -= n * signf(lat) * knock_in * 1.5
	_pos = Vector3(pos2.x, _hop, pos2.y)
	if _track.is_lost(_pos):
		rescue()
	elif absf(lat) <= Track.HALF_WIDTH:
		_checkpoint = _hint
	kart.position = _pos
	_drift_tail = lerpf(_drift_tail, _drift_dir * DRIFT_TAIL_ANGLE if _drifting else 0.0, 1.0 - exp(-10.0 * delta))
	kart.rotation.y = _heading + _drift_tail
	var drift_level := 0 if not _drifting else (2 if _drift_time > DRIFT_LEVEL_2 else 1)
	kart.animate(delta, _speed, _steer, drift_level, _boost > 0.0)
	_send_timer -= delta
	if _send_timer <= 0.0 and not _done:
		_send_timer = SEND_INTERVAL
		var moving := _vel + _knock
		var state := [_pos, kart.rotation.y, _speed, _steer, drift_level, _boost > 0.0, RemoteMotion.clock(),
				Vector3(moving.x, _hop_vel, moving.y)]
		if is_server():
			_store_state(local_id(), state)
		else:
			rpc_server(&"_rpc_state", state)


## Aufholbonus für einen Rückstand in Metern: 0 bis COMEBACK_GAP_START, dann sanft steigend
## bis COMEBACK_MAX ab COMEBACK_GAP_FULL. Reine Funktion (tools/kart_test.tscn prüft sie).
static func comeback_bonus(gap: float) -> float:
	if not COMEBACK_ENABLED or not is_finite(gap):
		return 0.0
	return COMEBACK_MAX * smoothstep(COMEBACK_GAP_START, COMEBACK_GAP_FULL, gap)


## Rückstand (m Fahrstrecke) eines Karts auf den Führenden, aus dem Fortschritt vom Server.
## Wer im Ziel ist, hat keinen Rückstand mehr.
func _comeback_gap(id: int) -> float:
	if _finish_order.has(id) or not _progress.has(id):
		return 0.0
	var best := -INF
	for other: int in _progress:
		best = maxf(best, _progress[other])
	return maxf(0.0, best - float(_progress[id]))


## Bot: zielt auf einen Punkt ein Stück voraus. Rückgabe: (Gas, Lenkung).
func _bot_input() -> Vector2:
	var ahead := _track.world(_hint + 9, _bot_offset)
	var to := Vector2(ahead.x - _pos.x, ahead.z - _pos.z)
	var want := atan2(-to.x, -to.y)
	var diff := wrapf(want - _heading, -PI, PI)
	var steer := clampf(diff * 2.5, -1.0, 1.0)
	var throttle := 1.0 if absf(diff) < 0.5 else 0.55
	return Vector2(throttle, steer)


## Bot: Leertaste halten? Beginnt am Eingang einer passenden Kurve, wenn er schon in sie hineinlenkt, und lässt los, sobald die
## Kurve aufgeht oder der Boost seiner Stärke geladen ist.
func _bot_wants_drift(steer: float) -> bool:
	var level := BotLevel.level()
	if level == BotLevel.Level.LEICHT or _boost > BOT_DRIFT_BOOST[level]:
		_bot_drift = false
		return false
	var bend := 0.0
	for i in BOT_BEND_POINTS:
		bend += wrapf(_track.heading(_hint + i + 1) - _track.heading(_hint + i), -PI, PI)
	if _bot_drift:
		_bot_drift = bend * _drift_dir > BOT_DRIFT_END[level] and _drift_time < BOT_DRIFT_CHARGE[level]
	elif absf(bend) > BOT_DRIFT_BEND[level] and signf(steer) == signf(bend) and absf(steer) > 0.35 and _speed > DRIFT_START_SPEED:
		# Nicht, wenn er schon außen fährt: Der Drift trägt ihn noch weiter hinaus
		_bot_drift = _track.lateral(Vector2(_pos.x, _pos.z), _hint) * -signf(bend) < Track.HALF_WIDTH - 2.0
		_drift_dir = signf(bend)
	return _bot_drift


## Fährt das eigene Kart im Windschatten (kurz hinter einem anderen, in Fahrtrichtung)?
func _in_slipstream(pos2: Vector2) -> bool:
	var forward := Vector2(-sin(_heading), -cos(_heading))
	for id: int in _karts:
		if id == local_id():
			continue
		var other: Vector3 = _karts[id].position
		var to := Vector2(other.x, other.z) - pos2
		var d := to.length()
		if d < 2.5 or d > DRAFT_RANGE:
			continue
		if absf(forward.angle_to(to)) < DRAFT_CONE:
			return true
	return false


func _kick(fov: float, shake := 0.0) -> void:
	_fov_kick += fov
	if shake > 0.0:
		_cam_pos += Vector3(randf_range(-0.3, 0.3), randf_range(0.0, 0.3), 0)


# --- Netzwerk --------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_state(state: Array) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if _karts.has(id) and _is_valid_state(state):
		_store_state(id, state)


## Prüft Typen und Werte eines Zustands vom Client.
func _is_valid_state(s: Array) -> bool:
	return s.size() == 8 and s[0] is Vector3 and s[0].is_finite() and s[0].length() < 10000.0 \
			and [s[1], s[2], s[3], s[6]].all(func(v: Variant) -> bool: return v is float and is_finite(v)) \
			and s[4] is int and s[5] is bool and s[7] is Vector3 and s[7].is_finite() and s[7].length() < 100.0


## E: Hupe, ohne Abklingzeit. Man selbst hört sie sofort, die anderen über den Server.
func _try_horn() -> void:
	var id := local_id()
	if _done or GameManager.local_menu_open or not _karts.has(id):
		return
	_play_horn(id)
	if is_server():
		rpc_clients(&"_rpc_horn", id)
	else:
		rpc_server(&"_rpc_horn_request")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_horn_request() -> void:
	var id := get_sender_id()
	if not is_server() or _done or not _karts.has(id):
		return
	_play_horn(id)
	rpc_clients(&"_rpc_horn", id)


@rpc("authority", "call_remote", "reliable")
func _rpc_horn(id: int) -> void:
	if id != local_id():
		_play_horn(id)


## Jedes Hupen fängt neu an und blendet das vorige desselben Karts aus. So kann man im
## Takt hupen, und es wird beim Spammen nicht immer lauter.
func _play_horn(id: int) -> void:
	if not _karts.has(id):
		return
	var last: Variant = _horns.get(id)
	if is_instance_valid(last):
		var tween: Tween = last.create_tween()
		tween.tween_property(last, "volume_db", -60.0, 0.08)
		tween.tween_callback(last.queue_free)
	var volume := HORN_VOLUME if id == local_id() else HORN_VOLUME_OTHERS
	var horn := Sfx.play_on("schiffshupe", _karts[id], volume, 10.0)
	if horn: # null auf dem dedizierten Server
		horn.pitch_scale = HORN_PITCH * randf_range(0.95, 1.05)
	_horns[id] = horn


func _store_state(id: int, s: Array) -> void:
	# Tempo als Vektor (für Rempler); ältere Zustände ohne ihn: aus Richtung und Tempo
	var vel: Vector3 = s[7] if s.size() > 7 else Vector3(-sin(s[1]), 0.0, -cos(s[1])) * float(s[2])
	_net[id] = { "pos": s[0], "heading": s[1], "speed": s[2], "steer": s[3], "drift": s[4], "boost": s[5], "t": s[6], "vel": vel }
	if id != local_id():
		if not _buffers.has(id):
			_buffers[id] = _new_motion(id)
		_buffers[id].push(s[6], s[0], s[1], [s[2], s[3], s[4], s[5]])


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_states(states: Dictionary, progress: Dictionary, laps: Dictionary) -> void:
	for id: int in states:
		if id != local_id() and _karts.has(id):
			_store_state(id, states[id])
	_apply_progress(progress, laps)


func _apply_progress(progress: Dictionary, laps: Dictionary) -> void:
	for id: int in progress:
		if _karts.has(id): # ein verspätetes Paket soll keinen Gegangenen zurückholen
			_progress[id] = progress[id]
	for id: int in laps:
		var before: int = _laps.get(id, 0)
		_laps[id] = laps[id]
		if id == local_id() and laps[id] > before and laps[id] < _lap_count:
			_show_message(Loc.t("Letzte Runde!", "Rennen") if laps[id] == _lap_count - 1 else Loc.t("Runde %d / %d", "Rennen") % [laps[id] + 1, _lap_count], 1.5)


func _server_tick(delta: float) -> void:
	var n := _track.count()
	for id: int in _karts:
		if not _net.has(id) or _finish_order.has(id):
			continue
		var p: Vector3 = _net[id]["pos"]
		_server_rescue(id, p)
		var old: int = _sv_hint[id]
		var idx := _track.nearest(Vector2(p.x, p.z), old)
		var crossed := old > n * 0.75 and idx < n * 0.25 # über die Ziellinie
		if crossed:
			_sv_lap[id] += 1
		elif old < n * 0.25 and idx > n * 0.75:
			_sv_lap[id] -= 1
		_sv_hint[id] = idx
		if _running and not _is_closed():
			var lap_time := _lap_timer.update(id, old, idx, Vector2(p.x, p.z), _time)
			if lap_time > 0.0:
				_on_lap(id, lap_time)
				rpc_clients(&"_rpc_lap", id, lap_time)
		if crossed:
			_sv_comeback_lap.erase(id) # neue Runde, neue Chance auf „Schnellste Runde“
		# Genauer als der Stützpunkt, sonst wären dicht beieinander Fahrende gleichauf
		_sv_progress[id] = _sv_lap[id] * _track.length + _track.cum[idx] \
				+ (Vector2(p.x, p.z) - _track.points[idx]).dot(_track.tangents[idx])
		_sv_mark_comeback(id)
		if _running and _sv_lap[id] >= _lap_count and not _is_closed():
			_finish_order.append(id)
			_finish_times[id] = _time
			_on_finished(id, _finish_order.size(), _time)
			rpc_clients(&"_rpc_finished", id, _finish_order.size(), _time)
	_broadcast_timer -= delta
	if _broadcast_timer <= 0.0:
		_broadcast_timer = SEND_INTERVAL
		var states := {}
		for id: int in _net:
			var s: Dictionary = _net[id]
			states[id] = [s["pos"], s["heading"], s["speed"], s["steer"], s["drift"], s["boost"], s.get("t", 0.0), s["vel"]]
		var laps := {}
		for id: int in _sv_lap:
			laps[id] = maxi(0, _sv_lap[id])
		_apply_progress(_sv_progress.duplicate(), laps)
		rpc_clients(&"_rpc_states", states, _sv_progress, laps)
	if _running:
		_server_rams(delta)
		_check_end()


## Server: Wer gerade spürbar Aufholbonus hat (gleiche Rechnung wie beim Fahrer, aus dem
## Fortschritt des Servers), dessen Runde und Rennen zählen nicht für die ewigen Rekorde.
func _sv_mark_comeback(id: int) -> void:
	if not _running or _finish_order.has(id):
		return
	var best := -INF
	for other: int in _sv_progress:
		best = maxf(best, _sv_progress[other])
	if comeback_bonus(best - float(_sv_progress[id])) >= COMEBACK_RECORD_LIMIT:
		_sv_comeback_race[id] = true
		_sv_comeback_lap[id] = true


## Rempler aus den gemeldeten Zuständen (nur Server); wer schon im Ziel ist, fährt außer Konkurrenz.
func _server_rams(delta: float) -> void:
	var bodies := []
	for id: int in _karts:
		if _net.has(id) and not _finish_order.has(id):
			bodies.append({ "id": id, "pos": _net[id]["pos"], "vel": _net[id]["vel"], "radius": KART_RADIUS })
	for hit in _rams.step(bodies, delta):
		_bump_count += 1
		_on_bump(hit["a"], hit["dv_a"], hit["b"], hit["dv_b"], hit["point"], hit["strength"])
		rpc_clients(&"_rpc_bump", hit["a"], hit["dv_a"], hit["b"], hit["dv_b"], hit["point"], hit["strength"])


@rpc("authority", "call_remote", "reliable")
func _rpc_bump(a: int, dv_a: Vector3, b: int, dv_b: Vector3, point: Vector3, strength: float) -> void:
	_on_bump(a, dv_a, b, dv_b, point, strength)


## Rempler: Das eigene Kart bekommt seine Tempoänderung, alle hören es krachen.
func _on_bump(a: int, dv_a: Vector3, b: int, dv_b: Vector3, point: Vector3, strength: float) -> void:
	var id := local_id()
	if (a == id or b == id) and _karts.has(id) and not _finished_local:
		apply_bump(dv_a if a == id else dv_b)
		_kick(0.0, 0.5)
	if not NetworkManager.is_dedicated_server():
		Sfx.play_at("kart_crash" if strength > 9.0 else "rempler", point, -8.0 if strength > 9.0 else -10.0, 14.0, 0.1)


## Tempoänderung von einem Rempler: nach vorn/hinten aufs Tempo, zur Seite als Rutschen, nach oben als Hüpfer.
## Nach vorn schiebt er höchstens bis zum normalen Höchsttempo: Wer schon so schnell fährt, hat vom Auffahren des Hinteren nichts.
func apply_bump(dv: Vector3) -> void:
	var forward := Vector2(-sin(_heading), -cos(_heading))
	var flat := Vector2(dv.x, dv.z)
	var along := flat.dot(forward)
	_speed = maxf(minf(_speed + along, maxf(_speed, MAX_SPEED)), -REVERSE_MAX * 1.5)
	_knock += flat - forward * along
	_hop_vel = clampf(maxf(_hop_vel, dv.y), 0.0, HOP_MAX)


## Sicherheitsnetz: Das eigene Kart steht wieder still in der Mitte des letzten Kontrollpunkts,
## in Fahrtrichtung. Der Fortschritt bleibt, der Kontrollpunkt liegt ja hinter einem.
func rescue() -> void:
	if not _karts.has(local_id()):
		return
	_rescues += 1
	_hint = posmod(_checkpoint, _track.count())
	_pos = _track.world(_hint)
	_heading = _track.heading(_hint)
	_speed = 0.0
	_vel = Vector2.ZERO
	_knock = Vector2.ZERO
	_hop = 0.0
	_hop_vel = 0.0
	_drifting = false
	_boost = 0.0
	var kart: Node3D = _karts[local_id()]
	kart.position = _pos
	kart.rotation.y = _heading
	if not _is_bot:
		_show_message("Zurück auf die Strecke", 1.5)


## Server: Ein gemeldetes Kart ist verloren (z. B. ein Client mit hängendem Sicherheitsnetz):
## Es bekommt den Befehl, sich zurückzusetzen.
func _server_rescue(id: int, pos: Vector3) -> void:
	if not _track.is_lost(pos) or _time - float(_sv_rescue_at.get(id, -INF)) < RESCUE_COOLDOWN:
		return
	_sv_rescue_at[id] = _time
	NetworkManager.log_info("Kartrennen: %s zurückgesetzt" % get_player_name(id))
	if id == local_id():
		rescue()
	else:
		rpc_clients(&"_rpc_rescue", id)


@rpc("authority", "call_remote", "reliable")
func _rpc_rescue(id: int) -> void:
	if id == local_id():
		rescue()


func _check_end() -> void:
	if _done or not is_server():
		return
	var all_done := true
	for id: int in _karts:
		if not _finish_order.has(id):
			all_done = false
	if all_done or _is_closed():
		_finish_game()


## Nach Ablauf der Restzeit (oder der Gesamtzeit) zählt kein Zieleinlauf mehr.
func _is_closed() -> bool:
	return _time >= TIME_LIMIT or (not _finish_order.is_empty() and _end_timer <= 0.0)


func _finish_game() -> void:
	if _done or not is_server():
		return
	# Wertung: Zieleinlauf, dann nach Fortschritt
	var rest: Array = _karts.keys().filter(func(id: int) -> bool: return not _finish_order.has(id))
	rest.sort_custom(func(a: int, b: int) -> bool: return _sv_progress.get(a, 0.0) > _sv_progress.get(b, 0.0))
	var order: Array = _finish_order.duplicate()
	order.append_array(rest)
	var scores := {}
	for i in order.size():
		scores[order[i]] = order.size() - i
	NetworkManager.log_info("Kartrennen: Rempler %d" % _bump_count)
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
func _rpc_lap(id: int, time: float) -> void:
	_on_lap(id, time)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(lineup: Array, winners: int) -> void:
	_on_game_over(lineup, winners)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


func _on_finished(id: int, place: int, time: float) -> void:
	if not _mixed_up and not _sv_comeback_race.has(id):
		report_record([id], time) # tut nur auf dem Server etwas
	_finish_times[id] = time
	if not _finish_order.has(id):
		_finish_order.append(id)
	if _finish_order.size() == 1:
		_end_timer = AFTER_FIRST
		if id != local_id() and _karts.has(local_id()):
			_show_message(tr("%s ist im Ziel!") % get_player_name(id), 2.5)
	if _karts.has(id):
		_karts[id].character.anim = "cheer"
	if _scenery:
		_scenery.cheer()
	if id == local_id():
		_finished_local = true
		_show_message(tr("Ziel!  Platz %d  ·  %s") % [place, _fmt_time(time)], 4.0)


## Jemand hat eine gültige Runde fertig gefahren.
func _on_lap(id: int, time: float) -> void:
	if not _mixed_up and not _sv_comeback_lap.has(id):
		report_board(id, time) # tut nur auf dem Server etwas
	var record_before := _lap_record()
	if time < _race_best_lap["value"]:
		_race_best_lap = { "value": time, "name": get_player_name(id) }
	if id != local_id():
		return
	_last_lap = time
	if _best_lap <= 0.0 or time < _best_lap:
		_best_lap = time
	if not _mixed_up and (record_before.is_empty() or time < record_before["value"]):
		_lap_flash = 4.0


## Schnellste Runde aller Zeiten samt diesem Rennen: { "value", "name" } oder {}.
func _lap_record() -> Dictionary:
	var entries: Array = GameManager.board.get("entries", [])
	if not entries.is_empty() and entries[0]["value"] <= _race_best_lap["value"]:
		return entries[0]
	return _race_best_lap if is_finite(_race_best_lap["value"]) else {}


## lineup: alle in der Reihenfolge der Aufstellung, die ersten winners davon haben gewonnen.
func _on_game_over(lineup: Array, winners: int) -> void:
	_running = false
	_done = true
	_finished_local = true
	_line_up(lineup.filter(func(id: int) -> bool: return _karts.has(id)), winners)


## Schlussbild: Alle stehen kurz hinter der Ziellinie, mit dem Tor im Rücken.
func _line_up(lineup: Array, winners: int) -> void:
	var spots := Lineup.spots(lineup.size(), winners)
	for i in lineup.size():
		var id: int = lineup[i]
		var steps := 4.0 - spots[i].y / Track.STEP # Stützpunkte hinter der Linie
		var index := posmod(floori(steps), _track.count())
		var along := _track.tangents[index] * fposmod(steps, 1.0) * Track.STEP
		_podium[id] = Transform3D(Basis(Vector3.UP, _track.heading(index)), _track.world(index, -spots[i].x) + Vector3(along.x, 0, along.y))
		_karts[id].transform = _podium[id]
		_karts[id].animate(1.0, 0.0, 0.0, 0, false)
		_karts[id].character.anim = "cheer" if i < winners else "sit"
		_karts[id].character.set_name_visible(i < mini(winners, 3)) # dahinter lägen die Namen übereinander


func _on_player_left(id: int) -> void:
	if _karts.has(id):
		_karts[id].queue_free()
		_karts.erase(id)
	_net.erase(id)
	_rams.forget(id)
	_progress.erase(id)
	# Sonst trüge der Server ihn gleich wieder ein, und alle führen gegen einen Geist
	_sv_progress.erase(id)
	_sv_lap.erase(id)
	if _sync_debug:
		_sync_debug.untrack(id)


func _update_remote(delta: float) -> void:
	for id: int in _karts:
		if _podium.has(id): # Schlussbild: steht still, der Motor läuft im Leerlauf aus
			_karts[id].animate(delta, 0.0, 0.0, 0, false)
			continue
		if id == local_id() or not _buffers.has(id):
			continue
		var sample: Array = _buffers[id].sample(delta)
		if sample.is_empty():
			continue
		var kart: Node3D = _karts[id]
		var data: Array = sample[2]
		kart.position = sample[0]
		kart.rotation.y = sample[1]
		if _done:
			# Es kommen keine Zustände mehr: Motor und Reifen nicht auf dem letzten hängen lassen
			kart.animate(delta, 0.0, 0.0, 0, false)
		else:
			kart.animate(delta, data[0], data[1], data[2], data[3])


# --- Kamera und HUD ----------------------------------------------------------------------

## Umschauen mit der Maus (Maus fangen per Klick); dreht nach kurzer Zeit zurück.
func _unhandled_input(event: InputEvent) -> void:
	if _is_watching():
		if event.is_action_pressed("spectate_prev"):
			_watch_next(-1)
		elif event.is_action_pressed("spectate_next"):
			_watch_next(1)
	elif event.is_action_pressed("interact"):
		_try_horn()
	# Der rechte Stick (pad_play.gd) braucht keine gefangene Maus: Hier fängt sie erst ein Klick
	if event is InputEventMouseMotion and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or event.device == MenuPad.STICK_MOUSE):
		_look_yaw = clampf(_look_yaw - event.relative.x * 0.004 * Settings.mouse("kart"), -2.6, 2.6)
		_look_idle = 0.0
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and can_capture_mouse():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _update_camera(delta: float) -> void:
	_look_idle += delta
	if _look_idle > 0.8:
		_look_yaw = lerpf(_look_yaw, 0.0, 1.0 - exp(-4.0 * delta))
	var before := _watched
	_watched = _camera_target()
	if not _karts.has(_watched):
		return
	var target: Node3D = _karts[_watched]
	if _watched != local_id() and not _done: # im Schlussbild steht dort der Name des Siegers
		show_spectating(_watched)
	# Mausrad gedrückt halten: nach hinten schauen (Kamera springt sofort um)
	var back_now: bool = target == _karts.get(local_id()) and not GameManager.local_menu_open \
			and Input.is_action_pressed("look_back")
	var yaw := (_heading if target == _karts.get(local_id()) else target.rotation.y) + _look_yaw
	if back_now:
		yaw += PI
	var snap: bool = back_now != _look_back or (before != _watched and before != 0)
	_look_back = back_now
	var back := Vector3(sin(yaw), 0, cos(yaw))
	var want := target.position + back * 6.5 + Vector3.UP * 2.7
	_cam_pos = want if snap else _cam_pos.lerp(want, 1.0 - exp(-8.0 * delta))
	_camera.global_position = _cam_pos
	_camera.look_at(target.position - back * 3.0 + Vector3.UP * 1.0)
	_fov_kick = lerpf(_fov_kick, 0.0, 1.0 - exp(-3.0 * delta))
	var speed := absf(_speed) if target == _karts.get(local_id()) else 15.0
	_camera.fov = 70.0 + clampf(speed / MAX_SPEED, 0.0, 1.4) * 8.0 + _fov_kick


## Schaut man gerade anderen zu (nicht im Rennen, oder schon eine Weile im Ziel)?
func _is_watching() -> bool:
	return not _done and (not _karts.has(local_id()) or (_finished_local and _finished_for > WATCH_DELAY)) and not _still_racing().is_empty()


## Wer noch fährt, der Führende zuerst.
func _still_racing() -> Array:
	var ids := _karts.keys().filter(func(id: int) -> bool: return not _finish_order.has(id))
	ids.sort_custom(func(a: int, b: int) -> bool: return _progress.get(a, 0.0) > _progress.get(b, 0.0))
	return ids


## Wem die Kamera folgt: dem eigenen Kart, beim Zuschauen dem selbst Gewählten, sonst dem Führenden der noch Fahrenden. Fährt
## niemand mehr, bleibt sie, wo sie ist.
func _camera_target() -> int:
	if not _is_watching():
		if _karts.has(local_id()):
			return local_id()
		return _watched if _karts.has(_watched) or _karts.is_empty() else _karts.keys()[0]
	var racing := _still_racing()
	if racing.has(_watch_pick):
		return _watch_pick
	_watch_pick = 0
	if racing.has(_watched) and _progress.get(racing[0], 0.0) - _progress.get(_watched, 0.0) < WATCH_LEAD:
		return _watched
	return racing[0]


func _watch_next(step: int) -> void:
	var racing := _still_racing()
	racing.sort() # feste Reihenfolge, sonst käme man beim Überholen durcheinander
	_watch_pick = racing[posmod(racing.find(_watched) + step, racing.size())]


func _place_of(id: int) -> int:
	var ids: Array = _karts.keys()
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
	var own := _karts.has(local_id())
	var lap := clampi(int(_laps.get(local_id(), 0)) + 1, 1, _lap_count)
	var left := maxf(0.0, TIME_LIMIT - _time)
	var extra := ""
	if not _finish_order.is_empty() and not _done:
		left = minf(left, maxf(0.0, _end_timer))
		extra = "  ·  " + tr("Ziel schließt in %d s") % ceili(left)
	elif left < 15.0 and _running:
		extra = "  ·  " + tr("noch %d s") % ceili(left)
	_status_label.text = "%s  ·  %s%s" % [Loc.t("Runde %d / %d", "Rennen") % [lap, _lap_count] if own else tr(_track.layout["name"]), _fmt_time(_time), extra]
	_lap_flash -= delta
	_lap_label.modulate = Color(1, 0.82, 0.25) if _lap_flash > 0.0 else Color.WHITE
	_lap_label.text = _lap_text()
	_lap_label.visible = _lap_label.text != "" and not _light.is_shown() # am selben Platz
	_place_label.text = ("%d." % _place_of(local_id())) if own else ""
	_speed_label.text = ("%d km/h" % roundi(absf(_speed) * 3.6)) if own else ""
	# Ganz kleine Boni nicht anzeigen, sonst flackert die Zeile an der Schwelle
	_comeback_label.text = (tr("Aufholbonus +%d %%") % roundi(_comeback * 100.0)) if own and _comeback >= 0.01 else ""
	# Rangliste
	var ids: Array = _karts.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return _place_of(a) < _place_of(b))
	var rows: Array = []
	for id: int in ids:
		rows.append({ "id": id, "name": get_player_name(id), "color": NetworkManager.get_player_color(id), "place": _place_of(id),
				"own": id == local_id(), "value": _fmt_time(_finish_times[id]) if _finish_times.has(id) else "" })
	_board.set_rows(rows)
	_speed_label.visible = own and _watched == local_id()
	_hint_label.text = Keybinds.fill(tr(MIXED_UP_HINT if _mixed_up else HINT)) if _time < 8.0 else ""
	if _is_watching() and _still_racing().size() > 1:
		_hint_label.text = Keybinds.fill(tr("{spectate_prev}/{spectate_next}: anderen zuschauen"))
	_minimap.queue_redraw()


## Eigene Rundenzeiten und darunter der Rekord für eine Runde.
func _lap_text() -> String:
	var lines: Array[String] = []
	if _last_lap > 0.0:
		lines.append(tr("Letzte Runde %s  ·  Beste %s") % [Highscores.format_value(_last_lap, true, ""),
				Highscores.format_value(_best_lap, true, "")])
	if _lap_flash > 0.0:
		lines.append(tr("NEUER RUNDENREKORD!"))
	else:
		var best := _lap_record()
		if not best.is_empty():
			lines.append(tr("Rundenrekord %s (%s)") % [Highscores.format_value(best["value"], true, ""), best["name"]])
	return "\n".join(lines)


func _build_hud() -> void:
	var plate := PartyTheme.box(Color(PartyTheme.NIGHT, 0.88), PartyTheme.VIOLET, 2, 12, 16.0, 5.0)
	_status_label = _label(22, Color.WHITE)
	_status_label.add_theme_stylebox_override("normal", plate)
	_status_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_status_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_status_label.offset_top = 14.0
	_hud.add_child(_status_label)
	_lap_label = _label(18, Color.WHITE)
	_lap_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_lap_label.position = Vector2(-400, 60)
	_lap_label.custom_minimum_size = Vector2(800, 0)
	_lap_label.add_to_group(HudKit.TOP_GROUP) # „Du schaust zu“ rückt darunter
	_hud.add_child(_lap_label)
	_place_label = _label(72, Color(1, 0.85, 0.3))
	PartyTheme.make_title(_place_label, 84)
	_place_label.position = Vector2(28, HudKit.BELOW_ROUND - 4.0)
	_place_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_hud.add_child(_place_label)
	_speed_label = _label(30, Color.WHITE)
	PartyTheme.make_title(_speed_label, 32, Color.WHITE)
	_speed_label.add_theme_stylebox_override("normal", plate)
	_speed_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_speed_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_speed_label.offset_left = -20.0
	_speed_label.offset_right = -20.0
	_speed_label.offset_top = -74.0
	_speed_label.offset_bottom = -20.0
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud.add_child(_speed_label)
	_comeback_label = _label(20, Color(0.55, 1.0, 0.6))
	_comeback_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_comeback_label.position = Vector2(-260, -100)
	_comeback_label.custom_minimum_size = Vector2(230, 0)
	_comeback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud.add_child(_comeback_label)
	_center_label = _label(54, Color(1, 0.9, 0.4))
	PartyTheme.make_title(_center_label, 52)
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-500, -170)
	_center_label.custom_minimum_size = Vector2(1000, 0)
	_hud.add_child(_center_label)
	_hint_label = _label(20, Color(1, 1, 1, 0.9))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.offset_left = -400.0 # zwischen Minikarte und Tempo, notfalls in zwei Zeilen
	_hint_label.offset_right = 400.0
	_hint_label.offset_top = -72.0
	_hint_label.offset_bottom = -12.0
	_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_hint_label)
	_board = HudKit.Board.new()
	_board.title = "Rennen"
	_board.width = 250.0
	HudKit.make(self).add(_board, HudKit.TOP_RIGHT)
	_minimap = Control.new()
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_minimap.position = Vector2(20, -220)
	_minimap.custom_minimum_size = Vector2(200, 200)
	_minimap.draw.connect(_draw_minimap)
	_hud.add_child(_minimap)


func _draw_minimap() -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in _track.points:
		lo = lo.min(p)
		hi = hi.max(p)
	var size := hi - lo
	var scale := 180.0 / maxf(size.x, size.y)
	var off := Vector2(100, 100) - (lo + size / 2.0) * scale
	var pts := PackedVector2Array()
	for p in _track.points:
		pts.append(p * scale + off)
	pts.append(pts[0])
	_minimap.draw_style_box(HudKit.Draw.panel(), Rect2(-4, -4, 208, 208))
	_minimap.draw_polyline(pts, Color(0, 0, 0, 0.55), 9.0, true)
	_minimap.draw_polyline(pts, Color(0.85, 0.85, 0.9, 0.9), 5.0, true)
	var start := _track.points[0] * scale + off
	_minimap.draw_circle(start, 4.0, Color.WHITE)
	for id: int in _karts:
		var p: Vector3 = _karts[id].position
		var dot := Vector2(p.x, p.z) * scale + off
		var r := 6.5 if id == local_id() else 5.0
		_minimap.draw_circle(dot, r + 1.5, Color.BLACK)
		_minimap.draw_circle(dot, r, NetworkManager.get_player_color(id))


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
	var motion := RemoteMotion.new("kartrennen", 10.0)
	if _sync_debug == null:
		_sync_debug = RemoteMotionDebug.new("kartrennen", _world)
		add_child(_sync_debug)
	_sync_debug.track(id, motion)
	return motion
