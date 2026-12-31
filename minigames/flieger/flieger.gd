extends Minigame
## Flieger: Luftkampf mit Doppeldeckern in der Ego-Perspektive (Cockpit).
## Gesteuert wird mit Maus-Zielen: Die Maus bewegt einen Zielpunkt, das Flugzeug
## dreht von selbst dorthin. W/S Gas, A/D rollen, linke Maustaste MG, R nachladen.
##
## Mehrere Durchgänge (2, ab 5 Spielern 1); jeder läuft, bis nur ein Spieler bzw. Team übrig ist
## (oder die Zeit um ist).
## Team (Rot gegen Blau): Platzpunkte wie bei den Scharfschützen.
## Solo: Punkte für Abschüsse plus Überlebensbonus.
##
## Netzwerk: Jeder Client fliegt sein Flugzeug selbst und schickt Position und Lage
## (20x/s). Treffer erkennt der Schütze auf seinem Bildschirm und meldet sie; der
## Server prüft grob, rechnet den Schaden und entscheidet über Abschüsse. Abstürze
## in Boden oder Bäume meldet der Pilot, Zusammenstöße erkennt der Server.
## Fremde Flugzeuge zeigt RemoteMotion (Netz-Sync, Standard Vorausrechnen); „Aus“ im Menü des
## Spielleiters ist die alte Vorhersage in _update_remote_planes. Prüfungen des Servers rechnen
## weiter mit den gemeldeten Zuständen (_net), nie mit dem Gezeigten.

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const Terrain := preload("res://minigames/flieger/terrain.gd")
const Countryside := preload("res://minigames/flieger/landschaft.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Teams := preload("res://core/teams.gd")
const CmdLine := preload("res://core/cmdline.gd")
const RemoteMotion := preload("res://core/remote_motion.gd")
const RemoteMotionDebug := preload("res://core/remote_motion_debug.gd")
## Ab diesem Versatz springt ein fremdes Flugzeug (Neustart des Durchgangs), statt zu gleiten
const SYNC_TELEPORT := 40.0
const Flak := preload("res://minigames/flieger/flak.gd")
## Mutation: Flakgeschütze am Boden schießen auf alle (siehe flak.gd)
const FLAK := "flak"
const FLAK_CAUSE := "Von der Flak abgeschossen" # loc

## Durchgänge: 2, ab 5 Spielern 1 (siehe setup)
var _durchgaenge := 2
const ROUND_TIME := 150.0
const PREP_TIME := 3.0
const END_TIME := 4.0

## Spielbereich: außerhalb Warnung, nach AUTOPILOT_DELAY s fliegt der Autopilot zurück.
const PLAY_RADIUS := 620.0
const CEILING := 380.0
const AUTOPILOT_DELAY := 3.0
const SPAWN_RADIUS := 520.0
const SPAWN_ALTITUDE := 140.0

const MAX_HP := 100
const DAMAGE := { "engine": 9, "pilot": 14, "body": 4, "wing": 3, "tail": 4 }
const MAG_SIZE := 50
const RELOAD_TIME := 5.0
const FIRE_INTERVAL := 0.1
const SPREAD := 0.008
const GUN_RANGE := 450.0
## Geschosse fliegen mit endlicher Geschwindigkeit: auf Distanz muss man vorhalten.
const BULLET_SPEED := 320.0
const BULLET_GRAVITY := 4.0
const BULLET_LIFETIME := GUN_RANGE / BULLET_SPEED

## Tempo in m/s (ca. 70 bis 225 km/h)
const MIN_SPEED := 20.0
const MAX_SPEED := 62.0
const THROTTLE_RATE := 0.6
# 30 % wendiger als ursprünglich (1.3 / 2.6 / 0.45)
const PITCH_RATE := 1.69
const ROLL_RATE := 3.38
const YAW_RATE := 0.585
## So weit darf der Maus-Zielpunkt von der Flugrichtung weg sein (Bogenmaß).
const AIM_MAX_ANGLE := 0.6
const MOUSE_SENSITIVITY := 0.0022
## Abstand, ab dem zwei Flugzeuge zusammenstoßen
const COLLIDE_DISTANCE := 5.0
## Wer einen Gegner so kurz vor dessen Absturz getroffen hat, bekommt den Abschuss.
const KILL_CREDIT_TIME := 10.0
const SEND_INTERVAL := 0.05
## Namen nur zeigen, wenn das Flugzeug weit weg (klein) ist.
const NAME_DISTANCE := 180.0
## Abgeschossene Flugzeuge stürzen bis zum Boden; spätestens nach dieser Zeit sind sie weg.
const MAX_FALL_TIME := 12.0

## Solo-Punkte
const KILL_POINTS := 2
const LAST_SURVIVOR_POINTS := 3
const SURVIVOR_POINTS := 1

enum State { WAITING, PREP, FIGHT, END, DONE }

@onready var _world: Node3D = $World
@onready var _planes_root: Node3D = $Planes
@onready var _effects: Node3D = $Effects
@onready var _hud_layer: CanvasLayer = $HudLayer

var _terrain := Terrain.new()
var _state := State.WAITING
var _round := 0
var _alive: Array[int] = []
## Gruppe -> Punkte (Gruppe = Spieler-ID solo, Team-Index im Team-Modus)
var _points: Dictionary = {}
var _time_left := 0.0
## Peer-ID -> Biplane
var _planes: Dictionary = {}
## id -> RemoteMotion: fremde Flugzeuge (Netz-Sync), Daten je Zustand: [Lage]
var _motions: Dictionary = {}
var _sync_debug: RemoteMotionDebug = null
## Peer-ID -> Lebenspunkte (auf allen Instanzen)
var _hp: Dictionary = {}
## Peer-ID -> letzter Netzwerkzustand { pos, rot, speed, throttle, firing, time }
var _net: Dictionary = {}

# Eigenes Flugzeug
var _speed := 40.0
var _throttle := 0.6
var _aim_dir := Vector3.FORWARD
var _look_back := false
var _out_time := 0.0
var _autopilot := false
var _ammo := MAG_SIZE
var _reload_left := 0.0
var _fire_cooldown := 0.0
var _firing := false
var _muzzle_index := 0
var _send_timer := 0.0
var _fall_time := -1.0
var _crashed := false

# Darstellung
var _camera: Camera3D
var _spectate_index := 0
var _remote_fire_timer: Dictionary = {}
## Fliegende Geschosse: [{ "pos", "vel", "life", "report", "mesh" }]
## report = eigene Geschosse (melden Treffer), sonst nur zur Anzeige.
var _bullets: Array = []
var _center_label: Label
var _warning_label: Label
var _kit: HudKit.Layer
var _clock: HudKit.Clock
var _heads: HudKit.Heads
var _hp_bar: HudKit.Bar
var _ammo_bar: HudKit.Bar
var _gas_bar: HudKit.Bar
var _board: HudKit.Board
var _feed: VBoxContainer
var _reticle: Control
var _hint_label: Label
var _hit_flash := 0.0

# Nur Server
var _timer := 0.0
var _broadcast_timer := 0.0
var _out_order: Array = []
var _last_attacker: Dictionary = {} # Opfer -> [Schütze, Zeit in ms]
var _hit_times: Dictionary = {} # Schütze -> Array der letzten Treffer-Zeiten
var _kills_round: Dictionary = {}
var _flak: Flak = null
## Opfer -> Zeit (ms) des letzten Flak-Treffers: Wer danach abstürzt, wurde von der Flak erwischt
var _flak_hits: Dictionary = {}

# Nur Testbots
var _is_bot := false


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self)
	_durchgaenge = 1 if p_players.size() >= 5 else 2
	_terrain.build(_world)
	if not NetworkManager.is_dedicated_server():
		var countryside := Countryside.new()
		_world.add_child(countryside)
		countryside.build(_terrain)
	_build_environment()
	if has_mutation(FLAK):
		_flak = Flak.new()
		_flak.name = "Flak"
		_effects.add_child(_flak)
		_flak.setup(_terrain, not NetworkManager.is_dedicated_server(), p_players.size() * 7907 + 88)
	_is_bot = CmdLine.has_flag("bot") and not NetworkManager.is_dedicated_server()
	for group in _groups():
		_points[group] = 0
	var spawns := _spawn_points(p_players)
	for id in p_players:
		var plane := Biplane.new()
		plane.name = "Plane_%d" % id
		_planes_root.add_child(plane)
		plane.build(id, _plane_color(id))
		plane.add_engine_sound()
		_place_plane(plane, spawns[id])
		_planes[id] = plane
		_hp[id] = MAX_HP
	_alive = p_players.duplicate()
	var own := _own_plane()
	if own:
		own.add_cockpit()
		_aim_dir = -own.global_basis.z
	if not NetworkManager.is_dedicated_server():
		_camera = Camera3D.new()
		_camera.fov = 75.0
		_camera.near = 0.05
		_camera.far = 2600.0
		_camera.top_level = true
		add_child(_camera)
		_camera.make_current()
		_build_hud()
		_hud_layer.visible = false
		_kit.visible = false
		_update_camera()


func start() -> void:
	_hud_layer.visible = true
	if _kit:
		_kit.visible = true
	if can_capture_mouse():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_server():
		_start_round()


func on_player_left(id: int) -> void:
	if _alive.has(id) and _state == State.FIGHT:
		_eliminate(id, -1, Loc.msg("hat das Spiel verlassen"))
	_alive.erase(id)
	rpc_clients(&"_rpc_player_left", id)
	_on_player_left(id)
	if _state == State.FIGHT:
		_check_round_over()
	elif _state == State.PREP and is_last_party():
		_finish_game() # sonst spielt der Letzte den Durchgang allein


func force_finish() -> void:
	_finish_game()


func _process(delta: float) -> void:
	if _state == State.FIGHT:
		_time_left = maxf(0.0, _time_left - delta)
	_update_remote_planes(delta)
	if _camera:
		_update_camera()
		_update_hud(delta)
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING \
			and _state != State.DONE and _state != State.WAITING:
		_timer -= delta
		if _timer <= 0.0:
			match _state:
				State.PREP:
					_begin_fight()
				State.FIGHT:
					_end_round()
				State.END:
					if _round >= _durchgaenge or is_last_party():
						_finish_game()
					else:
						_start_round()


func _physics_process(delta: float) -> void:
	_fly_own(delta)
	_update_bullets(delta)
	if is_server():
		_server_tick(delta)


# --- Gruppen -------------------------------------------------------------------------

func _groups() -> Array:
	return range(teams.size()) if is_team_mode() else players.duplicate()


func _group_of(id: int) -> int:
	return get_team_of(id) if is_team_mode() else id


func _alive_groups() -> Array:
	var result: Array = []
	for id in _alive:
		if not result.has(_group_of(id)):
			result.append(_group_of(id))
	return result


func _group_name(group: int) -> String:
	return Loc.render(group_label(group))


func _is_enemy(a: int, b: int) -> bool:
	return a != b and (not is_team_mode() or get_team_of(a) != get_team_of(b))


func _plane_color(id: int) -> Color:
	return Teams.team_color(get_team_of(id)) if is_team_mode() else NetworkManager.get_player_color(id)


func _own_plane() -> Biplane:
	if NetworkManager.is_dedicated_server():
		return null
	return _planes.get(local_id())


func _own_alive() -> bool:
	return _own_plane() != null and _alive.has(local_id())


# --- Startplätze ---------------------------------------------------------------------

## Peer-ID -> [Position, Blickrichtung (Yaw)]. Solo: gleichmäßig im Kreis.
## Team: jedes Team auf einer Seite, nebeneinander.
func _spawn_points(ids: Array[int]) -> Dictionary:
	var result := {}
	var offset := float(_round) * 0.9
	if is_team_mode():
		for t in teams.size():
			var angle := offset + TAU * t / teams.size()
			var center := Vector3(cos(angle), 0, sin(angle)) * SPAWN_RADIUS
			var side := Vector3(-sin(angle), 0, cos(angle))
			var members: Array = teams[t].filter(func(id: int) -> bool: return ids.has(id))
			for i in members.size():
				var pos: Vector3 = center + side * (i - (members.size() - 1) / 2.0) * 40.0
				pos.y = SPAWN_ALTITUDE + i * 6.0
				result[members[i]] = [pos, atan2(pos.x, pos.z)]
		return result
	for i in ids.size():
		var angle := offset + TAU * i / ids.size()
		var pos := Vector3(cos(angle), 0, sin(angle)) * SPAWN_RADIUS
		pos.y = SPAWN_ALTITUDE
		result[ids[i]] = [pos, atan2(pos.x, pos.z)]
	return result


func _place_plane(plane: Biplane, spawn: Array) -> void:
	plane.global_transform = Transform3D(Basis(Vector3.UP, spawn[1]), spawn[0])


# --- Server: Ablauf ---------------------------------------------------------------------

func _start_round() -> void:
	_round += 1
	_alive.clear()
	for id in players:
		if NetworkManager.players.has(id):
			_alive.append(id)
	_out_order.clear()
	_last_attacker.clear()
	_kills_round.clear()
	_flak_hits.clear()
	if _flak:
		_flak.reset()
	var data := { "round": _round, "spawn": _spawn_points(_alive), "points": _points.duplicate() }
	_timer = PREP_TIME
	_on_prepare(data)
	rpc_clients(&"_rpc_prepare", data)


func _begin_fight() -> void:
	_timer = ROUND_TIME
	_on_fight()
	rpc_clients(&"_rpc_fight")


func _server_tick(delta: float) -> void:
	# Zustände verteilen
	_broadcast_timer -= delta
	if _broadcast_timer <= 0.0 and not _net.is_empty():
		_broadcast_timer = SEND_INTERVAL
		rpc_clients(&"_rpc_states", _pack_states())
	if _state != State.FIGHT:
		return
	if _flak:
		_server_flak(delta)
	# Zusammenstöße
	var ids := _alive.duplicate()
	var crashed: Array[int] = []
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a: int = ids[i]
			var b: int = ids[j]
			if not _net.has(a) or not _net.has(b):
				continue
			if (_net[a]["pos"] as Vector3).distance_to(_net[b]["pos"]) < COLLIDE_DISTANCE:
				for id in [a, b]:
					if not crashed.has(id):
						crashed.append(id)
	var out_before := _out_order.size()
	for id in crashed:
		if _alive.has(id):
			_eliminate(id, _credited_killer(id), Loc.msg("Zusammenstoß"))
	if not crashed.is_empty():
		_share_place(out_before)
		_check_round_over()


## Flak schießt auf die lebenden Flugzeuge; die Granaten platzen nach ihrer Flugzeit.
func _server_flak(delta: float) -> void:
	var targets := []
	for id: int in _alive:
		if _net.has(id):
			var n: Dictionary = _net[id]
			targets.append({ "pos": n["pos"], "vel": Basis(n["rot"] as Quaternion) * Vector3.FORWARD * float(n["speed"]) })
	for shot: Array in _flak.server_tick(delta, targets):
		_on_flak(shot[0], shot[1], shot[2])
		rpc_clients(&"_rpc_flak", shot[0], shot[1], shot[2])
		_after(shot[2], _flak_burst.bind(shot[1], _round))


## Nur Server: Sprengwolke bei pos. Schaden nach Abstand für alle Flugzeuge, auch eigene Teams.
func _flak_burst(pos: Vector3, round_number: int) -> void:
	if _state != State.FIGHT or round_number != _round:
		return
	var hit := false
	var out_before := _out_order.size()
	for id: int in _alive.duplicate():
		if not _net.has(id):
			continue
		var damage := Flak.damage_at((_net[id]["pos"] as Vector3).distance_to(pos))
		if damage <= 0:
			continue
		_hp[id] = maxi(0, int(_hp[id]) - damage)
		_flak_hits[id] = Time.get_ticks_msec()
		_on_damage(id, _hp[id], -1, "flak")
		rpc_clients(&"_rpc_damage", id, _hp[id], -1, "flak")
		if _hp[id] <= 0:
			_eliminate(id, -1, Loc.msg(FLAK_CAUSE))
			hit = true
	if hit:
		_share_place(out_before)
		_check_round_over()


@rpc("authority", "call_remote", "reliable")
func _rpc_flak(gun: int, burst: Vector3, flight: float) -> void:
	_on_flak(gun, burst, flight)


func _on_flak(gun: int, burst: Vector3, flight: float) -> void:
	if _flak and _camera and burst.is_finite() and is_finite(flight):
		_flak.show_shot(gun, burst, clampf(flight, 0.0, 5.0))


func _pack_states() -> Dictionary:
	var states := {}
	for id: int in _net:
		var n: Dictionary = _net[id]
		states[id] = [n["pos"], n["rot"], n["speed"], n["throttle"], n["firing"], n["t"]]
	return states


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_state(pos: Vector3, rot: Quaternion, speed: float, throttle: float, firing: bool, time: float) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if not _planes.has(id) or not pos.is_finite() or pos.length() > 10000.0 or not is_finite(speed) \
			or not is_finite(throttle) or not rot.is_finite() or absf(rot.length() - 1.0) > 0.1 or not is_finite(time):
		return
	_store_state(id, pos, rot.normalized(), speed, clampf(throttle, 0.0, 1.0), firing, time)


## time: Uhr des Piloten (RemoteMotion.clock()) beim Senden; < 0 = kein gemeldeter Zustand
## (Startplatz), der dann auch nicht in den Netz-Sync-Puffer geht.
func _store_state(id: int, pos: Vector3, rot: Quaternion, speed: float, throttle: float, firing: bool,
		time := -1.0) -> void:
	_net[id] = { "pos": pos, "rot": rot, "speed": speed, "throttle": throttle, "firing": firing,
			"time": Time.get_ticks_msec(), "t": time }
	if time >= 0.0 and (id != local_id() or NetworkManager.is_dedicated_server()):
		if not _motions.has(id):
			_motions[id] = _new_motion(id)
		var forward := Basis(rot) * Vector3.FORWARD
		_motions[id].push(time, pos, atan2(-forward.x, -forward.z), [rot])


## Netz-Sync-Puffer für ein fremdes Flugzeug; die Debug-Anzeige (Spielleiter) liest mit.
func _new_motion(id: int) -> RemoteMotion:
	var motion := RemoteMotion.new("flieger", SYNC_TELEPORT)
	if _sync_debug == null:
		_sync_debug = RemoteMotionDebug.new("flieger", self)
		add_child(_sync_debug)
	_sync_debug.track(id, motion)
	return motion


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_states(states: Dictionary) -> void:
	for id: int in states:
		if id == local_id() or not _planes.has(id):
			continue
		var s: Array = states[id]
		_store_state(id, s[0], s[1], s[2], s[3], s[4], s[5] if s.size() > 5 else -1.0)


## Schütze meldet einen Treffer (vom Server geprüft).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_hit(victim: int, part: String) -> void:
	if not is_server():
		return
	var shooter := get_sender_id()
	if _state != State.FIGHT or not _alive.has(shooter) or not _alive.has(victim) \
			or not _is_enemy(shooter, victim) or not DAMAGE.has(part):
		return
	# Grobe Prüfung: nicht schneller als das MG, nicht über große Entfernung
	var now := Time.get_ticks_msec()
	var times: Array = _hit_times.get(shooter, [])
	times = times.filter(func(t: int) -> bool: return now - t < 1000)
	if times.size() >= 14:
		return
	times.append(now)
	_hit_times[shooter] = times
	if not _net.has(shooter) or not _net.has(victim) \
			or (_net[shooter]["pos"] as Vector3).distance_to(_net[victim]["pos"]) > GUN_RANGE + 60.0:
		return
	_hp[victim] = maxi(0, int(_hp[victim]) - int(DAMAGE[part]))
	_last_attacker[victim] = [shooter, now]
	_on_damage(victim, _hp[victim], shooter, part)
	rpc_clients(&"_rpc_damage", victim, _hp[victim], shooter, part)
	if _hp[victim] <= 0:
		_eliminate(victim, shooter, "")
		_check_round_over()


## Pilot meldet Absturz (Boden, Baum, Wasser).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_crash() -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if _state != State.FIGHT or not _alive.has(id):
		return
	var killer := _credited_killer(id)
	var flak_hit: int = _flak_hits.get(id, -100000)
	var by_flak := killer < 0 and Time.get_ticks_msec() - flak_hit < KILL_CREDIT_TIME * 1000.0
	_eliminate(id, killer, Loc.msg(FLAK_CAUSE) if by_flak else Loc.msg("Absturz"))
	_check_round_over()


func _credited_killer(victim: int) -> int:
	if not _last_attacker.has(victim):
		return -1
	var entry: Array = _last_attacker[victim]
	if Time.get_ticks_msec() - int(entry[1]) > KILL_CREDIT_TIME * 1000.0:
		return -1
	return entry[0]


## Teams, die im selben Augenblick ausscheiden, teilen sich den Platz: Einträge ab from zusammenlegen.
func _share_place(from: int) -> void:
	var same: Array = []
	for groups: Array in _out_order.slice(from):
		same.append_array(groups)
	if same.size() > 1:
		_out_order.resize(from)
		_out_order.append(same)


func _eliminate(victim: int, killer: int, cause: Variant) -> void:
	var group := _group_of(victim)
	_alive.erase(victim)
	if killer >= 0 and _is_enemy(killer, victim):
		_kills_round[killer] = int(_kills_round.get(killer, 0)) + 1
	NetworkManager.log_info("Flieger: %s abgeschossen von %s %s" % [get_player_name(victim),
			get_player_name(killer) if killer >= 0 else "-", Loc.german(cause)])
	if not _alive_groups().has(group):
		_out_order.append([group])
	_on_killed(victim, killer, cause)
	rpc_clients(&"_rpc_killed", victim, killer, cause)


func _check_round_over() -> void:
	if _alive_groups().size() <= 1:
		_timer = minf(_timer, 2.0)


func _end_round() -> void:
	var gained := {}
	var alive_groups := _alive_groups()
	if is_team_mode():
		# Platzpunkte: Überlebende vorn, dann umgekehrte Ausscheide-Reihenfolge
		var placing: Array = []
		if not alive_groups.is_empty():
			placing.append(alive_groups)
		for i in range(_out_order.size() - 1, -1, -1):
			placing.append(_out_order[i])
		var group_count := 0
		for place: Array in placing:
			group_count += place.size()
		for index in placing.size():
			for group: int in placing[index]:
				gained[group] = group_count - index
	else:
		# Abschüsse plus Überlebensbonus
		for id: int in _kills_round:
			gained[id] = int(gained.get(id, 0)) + int(_kills_round[id]) * KILL_POINTS
		for id in _alive:
			gained[id] = int(gained.get(id, 0)) + (LAST_SURVIVOR_POINTS if _alive.size() == 1 else SURVIVOR_POINTS)
	for group: int in gained:
		_points[group] = int(_points.get(group, 0)) + int(gained[group])
	var winners: Array = alive_groups if alive_groups.size() == 1 else []
	var result := { "round": _round, "winners": winners, "gained": gained, "points": _points.duplicate() }
	_timer = END_TIME
	_on_round_end(result)
	rpc_clients(&"_rpc_round_end", result)


func _finish_game() -> void:
	if _state == State.DONE or not is_server():
		return
	var ranking: Array
	if is_team_mode():
		var team_scores: Array = []
		for t in teams.size():
			team_scores.append(_points.get(t, 0))
		ranking = make_team_ranking(team_scores)
	else:
		ranking = make_ranking(_points)
	var best: Array = ranking[0] if not ranking.is_empty() else []
	var text := winner_message(winner_labels(best))
	_on_game_over(text)
	rpc_clients(&"_rpc_game_over", text)
	finish(ranking)


# --- Ereignisse (Server ruft direkt auf, Clients per RPC) ---------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_prepare(data: Dictionary) -> void:
	_on_prepare(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_fight() -> void:
	_on_fight()


@rpc("authority", "call_remote", "reliable")
func _rpc_damage(victim: int, hp: int, shooter: int, part: String) -> void:
	_on_damage(victim, hp, shooter, part)


@rpc("authority", "call_remote", "reliable")
func _rpc_killed(victim: int, killer: int, cause: Variant) -> void:
	_alive.erase(victim)
	_on_killed(victim, killer, cause)


@rpc("authority", "call_remote", "reliable")
func _rpc_round_end(result: Dictionary) -> void:
	_on_round_end(result)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_alive.erase(id)
	_on_player_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(text: Variant) -> void:
	_on_game_over(text)


func _on_prepare(data: Dictionary) -> void:
	_state = State.PREP
	_round = data["round"]
	_points = data["points"]
	_time_left = ROUND_TIME
	var spawn: Dictionary = data["spawn"]
	_alive.clear()
	_net.clear()
	# Neuer Durchgang: alte Zustände nicht weiter abspielen (sonst stünde das Flugzeug kurz an
	# der Absturzstelle), bis neue kommen, gilt der Startplatz
	for id: int in _motions:
		if _sync_debug:
			_sync_debug.untrack(id)
	_motions.clear()
	for id: int in spawn:
		_alive.append(id)
		_hp[id] = MAX_HP
		var plane: Biplane = _planes.get(id)
		if plane == null:
			continue
		plane.visible = true
		plane.set_damage_level(0)
		plane.set_hitboxes(true)
		_place_plane(plane, spawn[id])
		_store_state(id, plane.global_position, plane.global_basis.get_rotation_quaternion(), 40.0, 0.6, false)
	# Eigenes Flugzeug zurücksetzen
	_speed = 40.0
	_throttle = 0.6
	_ammo = MAG_SIZE
	_reload_left = 0.0
	_fire_cooldown = 0.0
	_out_time = 0.0
	_autopilot = false
	_fall_time = -1.0
	_crashed = false
	for b: Dictionary in _bullets:
		if b["mesh"]:
			(b["mesh"] as Node).queue_free()
	_bullets.clear()
	var own := _own_plane()
	if own:
		_aim_dir = -own.global_basis.z
	if _center_label:
		_center_label.text = tr("Durchgang %d / %d") % [_round, _durchgaenge]
		_update_scores()


func _on_fight() -> void:
	_state = State.FIGHT
	_time_left = ROUND_TIME
	_show_message("Los!", 1.0)


func _on_damage(victim: int, hp: int, shooter: int, _part: String) -> void:
	_hp[victim] = hp
	var plane: Biplane = _planes.get(victim)
	if plane:
		plane.set_damage_level(0 if hp > 60 else (1 if hp > 30 else 2))
	if shooter == local_id():
		_hit_flash = 0.15
	if victim == local_id() and _part == "flak" and hp > 0:
		_show_message("Flak-Treffer!", 1.0)


func _on_killed(victim: int, killer: int, cause: Variant) -> void:
	var plane: Biplane = _planes.get(victim)
	if plane:
		plane.set_hitboxes(false)
		plane.set_damage_level(2)
		_spawn_explosion(plane.global_position)
		# Sicherheitsnetz, falls die Absturzmeldung nie ankommt
		_after(MAX_FALL_TIME + 2.0, func() -> void:
			if is_instance_valid(plane) and not _alive.has(victim) and _state != State.PREP:
				plane.visible = false)
	if victim == local_id() and not _crashed:
		_fall_time = 0.0
		_firing = false
	if _feed == null:
		return
	if killer >= 0:
		_add_feed("%s  →  %s" % [get_player_name(killer), get_player_name(victim)])
	else:
		_add_feed("%s: %s" % [get_player_name(victim), Loc.render(cause) if Loc.render(cause) != "" else tr("raus")])
	if victim == local_id():
		var text := tr("Abgeschossen von %s!") % get_player_name(killer) if killer >= 0 else "%s!" % Loc.render(cause)
		_show_message(text, 2.5)
	elif killer == local_id():
		_show_message(tr("Abschuss! %s ist raus.") % get_player_name(victim), 2.0)


func _on_round_end(result: Dictionary) -> void:
	_state = State.END
	_points = result["points"]
	_firing = false
	if _center_label == null:
		return
	var winners: Array = result["winners"]
	if winners.size() == 1:
		_show_message(tr("%s gewinnt Durchgang %d!") % [_group_name(winners[0]), result["round"]], END_TIME)
	else:
		_show_message(tr("Durchgang %d vorbei") % result["round"], END_TIME)
	_update_scores(result["gained"])


func _on_player_left(id: int) -> void:
	var plane: Biplane = _planes.get(id)
	if plane:
		plane.queue_free()
	_planes.erase(id)
	_net.erase(id)
	_motions.erase(id)
	if _sync_debug:
		_sync_debug.untrack(id)


func _on_game_over(text: Variant) -> void:
	_state = State.DONE
	_firing = false
	if _center_label:
		_show_message(Loc.render(text), 30.0)


# --- Eigenes Flugzeug ----------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _camera == null:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var own := _own_plane()
		if own and not _autopilot:
			# Zielpunkt um die Kamera-Achsen drehen und nicht zu weit vom Kurs weg lassen
			var basis := own.global_basis
			var sens := MOUSE_SENSITIVITY * Settings.mouse("flight")
			_aim_dir = _aim_dir.rotated(basis.y, -event.relative.x * sens)
			_aim_dir = _aim_dir.rotated(basis.x, -event.relative.y * sens).normalized()
			_clamp_aim(own)
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and can_capture_mouse():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed("reload"):
		_start_reload()


func _clamp_aim(plane: Biplane) -> void:
	var forward := -plane.global_basis.z
	var angle := forward.angle_to(_aim_dir)
	if angle > AIM_MAX_ANGLE:
		var axis := forward.cross(_aim_dir).normalized()
		if axis.length() > 0.5:
			_aim_dir = forward.rotated(axis, AIM_MAX_ANGLE)


func _fly_own(delta: float) -> void:
	var own := _own_plane()
	if own == null or not own.visible:
		return
	var flying := (_state == State.FIGHT and _alive.has(local_id())) or _fall_time >= 0.0
	own.spin_propeller(delta, _throttle if _fall_time < 0.0 else 0.1)
	if not flying or _crashed:
		_send_own_state(own, delta)
		return
	var falling := _fall_time >= 0.0
	var pitch_cmd := 0.0
	var roll_cmd := 0.0
	var yaw_cmd := 0.0
	if falling:
		# Abgeschossen: keine Steuerung, kein MG mehr. Nase runter, trudeln bis zum Boden.
		_fall_time += delta
		# Steil nach unten, damit der Absturz nicht ewig dauert
		pitch_cmd = -1.2
		roll_cmd = 0.9
		_throttle = 0.2
		_firing = false
		if _fall_time > MAX_FALL_TIME:
			_wreck_own(own)
			return
	else:
		_read_controls(own, delta)
		var cmds := _steer(own)
		pitch_cmd = cmds.x
		yaw_cmd = cmds.y
		roll_cmd = cmds.z
		var manual := Input.get_axis("move_left", "move_right") if not GameManager.local_menu_open else 0.0
		if absf(manual) > 0.1 and not _autopilot:
			roll_cmd = manual
	# Drehen im eigenen Koordinatensystem
	var basis := own.global_basis
	basis = basis * Basis(Vector3.RIGHT, pitch_cmd * PITCH_RATE * delta)
	basis = basis * Basis(Vector3.UP, -yaw_cmd * YAW_RATE * delta)
	basis = basis * Basis(Vector3.BACK, -roll_cmd * ROLL_RATE * delta)
	own.global_basis = basis.orthonormalized()
	# Tempo: Gas, im Sturzflug schneller, im Steigflug langsamer
	var forward := -own.global_basis.z
	var target_speed := MIN_SPEED + _throttle * (MAX_SPEED - MIN_SPEED) - forward.y * 22.0
	_speed = move_toward(_speed, clampf(target_speed, MIN_SPEED * 0.8, MAX_SPEED * 1.3), 9.0 * delta)
	own.global_position += forward * _speed * delta
	if falling:
		# Zusätzlich durchsacken, immer schneller
		own.global_position.y -= (8.0 + _fall_time * 14.0) * delta
	# Mit dem Flugzeug mitdrehen, damit der Zielpunkt nicht "hängen bleibt" beim Rollen
	_clamp_aim(own)
	# Absturz in Boden, Wasser oder Bäume
	var pos := own.global_position
	var ground := maxf(_terrain.height(pos.x, pos.z), Terrain.WATER_Y)
	if pos.y < ground + 1.2 or _terrain.hits_tree(pos, 1.5) \
			or (_terrain.landmarks and _terrain.landmarks.hits(pos, 2.5)):
		if not falling:
			rpc_server(&"_rpc_crash")
		_wreck_own(own)
		return
	# Schießen
	if not falling:
		_update_gun(own, delta)
	_send_own_state(own, delta)


## Eigenes Flugzeug ist am Boden zerschellt: allen Bescheid geben.
func _wreck_own(own: Biplane) -> void:
	_crashed = true
	_on_wrecked(local_id(), own.global_position)
	rpc_server(&"_rpc_wreck", own.global_position)


## Pilot meldet: Wrack liegt am Boden (Explosion und ausblenden bei allen).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_wreck(pos: Vector3) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	# Wer noch lebt, hat kein Wrack
	if not _planes.has(id) or _alive.has(id) or not pos.is_finite():
		return
	if id != local_id():
		_on_wrecked(id, pos)
	for peer in GameManager.get_viewers():
		if peer != id and NetworkManager.is_peer_connected(peer):
			_rpc_wrecked.rpc_id(peer, id, pos)


@rpc("authority", "call_remote", "reliable")
func _rpc_wrecked(id: int, pos: Vector3) -> void:
	_on_wrecked(id, pos)


func _on_wrecked(id: int, pos: Vector3) -> void:
	var plane: Biplane = _planes.get(id)
	if plane == null or not plane.visible:
		return
	_spawn_explosion(pos)
	plane.visible = false


func _read_controls(own: Biplane, delta: float) -> void:
	var menu := GameManager.local_menu_open
	if _is_bot:
		_bot_controls(own)
	elif not menu:
		_throttle = clampf(_throttle + Input.get_axis("move_back", "move_forward") * THROTTLE_RATE * delta, 0.0, 1.0)
		_firing = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_action_pressed("primary")
	else:
		_firing = false
	# Grenze: außerhalb des Spielbereichs Warnung, danach Autopilot zurück zur Mitte
	var pos := own.global_position
	var outside := Vector2(pos.x, pos.z).length() > PLAY_RADIUS or pos.y > CEILING
	if outside:
		_out_time += delta
	elif not _autopilot:
		_out_time = 0.0
	if _out_time > AUTOPILOT_DELAY:
		_autopilot = true
	if _autopilot:
		_aim_dir = (Vector3(0, 150, 0) - pos).normalized()
		_firing = false
		if Vector2(pos.x, pos.z).length() < PLAY_RADIUS - 100.0 and pos.y < CEILING - 50.0:
			_autopilot = false
			_out_time = 0.0
			_aim_dir = -own.global_basis.z


## Lenkbefehle Richtung Zielpunkt: Vector3(nicken, gieren, rollen), je -1..1.
func _steer(own: Biplane) -> Vector3:
	var basis := own.global_basis
	var local := basis.inverse() * _aim_dir
	var forward := -basis.z
	var angle_off := forward.angle_to(_aim_dir)
	var pitch := clampf(local.y * 4.0, -1.0, 1.0)
	var yaw := clampf(local.x * 4.0, -1.0, 1.0)
	# Weit neben dem Ziel: in die Kurve legen. Nahe am Ziel: Flügel gerade richten.
	var aggressive := clampf(local.x * 3.0, -1.0, 1.0)
	var wings_level := clampf(basis.x.y * 2.0, -1.0, 1.0)
	var roll := lerpf(wings_level, aggressive, clampf(angle_off / 0.2, 0.0, 1.0))
	return Vector3(pitch, yaw, roll)


func _update_gun(own: Biplane, delta: float) -> void:
	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	if _reload_left > 0.0:
		_reload_left -= delta
		if _reload_left <= 0.0:
			_ammo = MAG_SIZE
		return
	if not _firing or _fire_cooldown > 0.0:
		return
	if _ammo <= 0:
		_start_reload()
		return
	_ammo -= 1
	_fire_cooldown = FIRE_INTERVAL
	var forward := -own.global_basis.z
	var spread := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * SPREAD
	_muzzle_index = 1 - _muzzle_index
	# Geschoss fliegt mit Flugzeugtempo + Mündungsgeschwindigkeit
	_spawn_bullet(own.global_transform * Biplane.MUZZLES[_muzzle_index],
			forward * _speed + (forward + spread).normalized() * BULLET_SPEED, true)
	if _ammo == 0:
		_start_reload()


func _own_hitbox_rids(own: Biplane) -> Array[RID]:
	var rids: Array[RID] = []
	for child in own.get_children():
		if child is StaticBody3D:
			rids.append(child.get_rid())
	return rids


func _start_reload() -> void:
	if _reload_left > 0.0 or _ammo >= MAG_SIZE or not _own_alive():
		return
	_reload_left = RELOAD_TIME
	_firing = false


func _send_own_state(own: Biplane, delta: float) -> void:
	_send_timer -= delta
	if _send_timer > 0.0 or GameManager.phase != GameManager.Phase.PLAYING:
		return
	_send_timer = SEND_INTERVAL
	var rot := own.global_basis.get_rotation_quaternion()
	var firing := _firing and _reload_left <= 0.0 and _ammo > 0
	if is_server():
		_store_state(local_id(), own.global_position, rot, _speed, _throttle, firing, RemoteMotion.clock())
	else:
		rpc_server(&"_rpc_state", own.global_position, rot, _speed, _throttle, firing, RemoteMotion.clock())


## Testbot: fliegt auf den nächsten Gegner zu, schießt, wenn er gut zielt, und zieht
## hoch, wenn der Boden zu nah ist.
func _bot_controls(own: Biplane) -> void:
	_throttle = 0.8
	var pos := own.global_position
	var best: Biplane = null
	for id in _alive:
		if not _is_enemy(local_id(), id):
			continue
		var other: Biplane = _planes.get(id)
		if other and (best == null or other.global_position.distance_to(pos) < best.global_position.distance_to(pos)):
			best = other
	_firing = false
	if best:
		# Vorhalten: dort hinzielen, wo der Gegner bei Ankunft der Kugel ist
		var target := best.global_position
		if _net.has(best.plane_id):
			var flight := pos.distance_to(target) / BULLET_SPEED
			target += (-best.global_basis.z) * float(_net[best.plane_id]["speed"]) * flight
		_aim_dir = (target - pos).normalized()
		var forward := -own.global_basis.z
		_firing = forward.angle_to(_aim_dir) < 0.06 and best.global_position.distance_to(pos) < 350.0
	if pos.y - _terrain.height(pos.x, pos.z) < 70.0:
		_aim_dir = (_aim_dir + Vector3.UP * 1.5).normalized()
	# Wahrzeichen ausweichen: hochziehen, wenn voraus etwas im Weg ist
	var ahead := pos + (-own.global_basis.z) * maxf(_speed, 30.0) * 2.0
	if _terrain.landmarks and (_terrain.landmarks.hits(ahead, 25.0) or _terrain.landmarks.hits(pos.lerp(ahead, 0.5), 25.0)):
		_aim_dir = (_aim_dir + Vector3.UP * 2.0).normalized()
	_clamp_aim(own)


# --- Fremde Flugzeuge -------------------------------------------------------------------

func _update_remote_planes(delta: float) -> void:
	var now := Time.get_ticks_msec()
	for id: int in _planes:
		if id == local_id() and not NetworkManager.is_dedicated_server():
			continue
		var plane: Biplane = _planes[id]
		if not _net.has(id):
			continue
		var n: Dictionary = _net[id]
		var rot: Quaternion = n["rot"]
		var k := 1.0 - exp(-12.0 * delta)
		var motion: RemoteMotion = _motions.get(id)
		var shown: Array = motion.sample(delta) if motion and not motion.is_empty() else [] # auch aus: Messwerte
		if not shown.is_empty() and RemoteMotion.is_active("flieger"):
			# Netz-Sync: Position vorausgerechnet und geglättet, Lage des gezeigten Zustands
			plane.global_position = shown[0]
			rot = shown[2][0]
		else:
			# Aus (wie bisher): seit dem letzten Paket mit dem gemeldeten Tempo weitergeflogen
			var age := minf((now - int(n["time"])) / 1000.0, 0.3)
			var predicted: Vector3 = n["pos"] + (Basis(rot) * Vector3.FORWARD) * float(n["speed"]) * age
			if plane.global_position.distance_to(predicted) > 60.0:
				plane.global_position = predicted
			else:
				plane.global_position = plane.global_position.lerp(predicted, k)
		plane.quaternion = plane.quaternion.slerp(rot, k)
		plane.spin_propeller(delta, n["throttle"])
		# Leuchtspuren, solange der andere feuert
		if n["firing"] and plane.visible and _camera:
			var t: float = _remote_fire_timer.get(id, 0.0) - delta
			if t <= 0.0:
				t = FIRE_INTERVAL
				var muzzle := plane.global_transform * Biplane.MUZZLES[randi() % 2]
				var fwd := -plane.global_basis.z
				_spawn_bullet(muzzle, fwd * float(n["speed"]) + fwd * BULLET_SPEED, false)
			_remote_fire_timer[id] = t
		# Namen nur aus großer Entfernung
		if _camera:
			plane.character.set_name_visible(plane.global_position.distance_to(_camera.global_position) > NAME_DISTANCE)


# --- Kamera und HUD ------------------------------------------------------------------

func _update_camera() -> void:
	var own := _own_plane()
	_look_back = false
	if own and own.visible and (_alive.has(local_id()) or _fall_time >= 0.0) and not _crashed:
		if CmdLine.has_flag("chase-cam"): # nur zum Testen: eigenes Flugzeug von außen
			_camera.global_transform = own.global_transform * Transform3D(Basis(Vector3.UP, 0.5), Vector3(5, 2.5, 9))
			return
		# Mausrad gedrückt halten: nach hinten schauen. Gesteuert wird weiter wie nach vorn.
		_look_back = not GameManager.local_menu_open and Input.is_action_pressed("look_back")
		_camera.global_transform = own.global_transform * Transform3D(Basis(Vector3.UP, PI if _look_back else 0.0), Biplane.EYE)
		return
	# Zuschauen: hinter einem lebenden Flugzeug (Teamkollegen zuerst), Q/E wechselt
	var candidates: Array[int] = []
	for id in _alive:
		if is_team_mode() and get_team_of(id) == get_team_of(local_id()):
			candidates.push_front(id)
		else:
			candidates.append(id)
	if Input.is_action_just_pressed("spectate_next"):
		_spectate_index += 1
	if Input.is_action_just_pressed("spectate_prev"):
		_spectate_index -= 1
	if candidates.is_empty():
		if own == null:
			_camera.global_transform = Transform3D(Basis(), Vector3(0, 260, 560)).looking_at(Vector3.ZERO)
		return
	var target: Biplane = _planes.get(candidates[posmod(_spectate_index, candidates.size())])
	show_spectating(candidates[posmod(_spectate_index, candidates.size())])
	if target:
		var behind := target.global_transform * Vector3(0, 3.5, 14.0)
		_camera.global_position = _camera.global_position.lerp(behind, 0.2) \
				if _camera.global_position.distance_to(behind) < 30.0 else behind
		_camera.look_at(target.global_position + target.global_basis.y * 1.5, target.global_basis.y)


func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.32, 0.52, 0.85)
	sky_mat.sky_horizon_color = Color(0.78, 0.84, 0.9)
	sky_mat.ground_horizon_color = Color(0.78, 0.84, 0.9)
	sky_mat.ground_bottom_color = Color(0.4, 0.5, 0.4)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.52, 0.58)
	env.fog_enabled = true
	env.fog_light_color = Color(0.78, 0.84, 0.9)
	env.fog_density = 0.0006
	env.fog_sky_affect = 0.0
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.7, 0)
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 150.0
	add_child(sun)


func _build_hud() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(root)
	_reticle = Control.new()
	_reticle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reticle.draw.connect(_draw_reticle)
	root.add_child(_reticle)
	_center_label = _label(root, 46, Control.PRESET_CENTER, Vector2(0, -140))
	PartyTheme.make_title(_center_label, 46)
	_warning_label = _label(root, 36, Control.PRESET_CENTER, Vector2(0, 110))
	PartyTheme.make_title(_warning_label, 36, HudKit.RED)
	var kit := HudKit.make(self)
	_kit = kit
	_clock = HudKit.Clock.new("Durchgang 1") # loc
	kit.add(_clock, HudKit.TOP)
	_heads = HudKit.Heads.new() # wer noch fliegt
	_heads.head = 34.0
	_heads.max_width = 520.0
	kit.add(_heads, HudKit.TOP, Vector2(0, 80))
	_hp_bar = HudKit.Bar.new("Zustand", HudKit.GREEN, &"heart") # loc
	_hp_bar.warn_below = 0.31
	kit.add(_hp_bar, HudKit.BOTTOM_LEFT)
	_ammo_bar = HudKit.Bar.new("MG", PartyTheme.GOLD, &"bolt")
	_ammo_bar.warn_below = 0.0
	kit.add(_ammo_bar, HudKit.BOTTOM_RIGHT)
	_gas_bar = HudKit.Bar.new("Gas", Color(0.45, 0.75, 1.0), &"arrow") # loc
	_gas_bar.warn_below = 0.0
	kit.add(_gas_bar, HudKit.BOTTOM_RIGHT, Vector2(0, -58))
	_board = HudKit.Board.new()
	_board.title = "Punkte"
	_board.width = 240.0
	_board.max_height = 320.0
	kit.add(_board, HudKit.TOP_RIGHT)
	var hint := _label(root, 16, Control.PRESET_CENTER_BOTTOM, Vector2(0, -24))
	hint.add_theme_color_override("font_color", PartyTheme.SOFT)
	_hint_label = hint
	refill_keys()
	_feed = VBoxContainer.new()
	_feed.position = Vector2(20, 80)
	root.add_child(_feed)
	_update_scores()


## Anderes Eingabegerät (pad_play.gd): Der Hinweis steht die ganze Runde.
func refill_keys() -> void:
	if _hint_label:
		_hint_label.text = Keybinds.fill(tr("{look} lenken · {move_forward.1}/{move_back.1} Gas · {move_left.1}/{move_right.1} rollen · {primary} MG · {reload} nachladen"))


func _label(root: Control, size: int, preset: Control.LayoutPreset, offset: Vector2) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(label)
	label.set_anchors_and_offsets_preset(preset)
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH if offset.x == 0.0 \
			else (Control.GROW_DIRECTION_BEGIN if offset.x < 0.0 else Control.GROW_DIRECTION_END)
	label.grow_vertical = Control.GROW_DIRECTION_BOTH if preset == Control.PRESET_CENTER \
			else (Control.GROW_DIRECTION_BEGIN if offset.y < 0.0 else Control.GROW_DIRECTION_END)
	label.position += offset
	return label


func _update_hud(delta: float) -> void:
	_hit_flash = maxf(0.0, _hit_flash - delta)
	_clock.set_time(_time_left)
	_clock.set_caption(tr("Durchgang %d/%d") % [maxi(_round, 1), _durchgaenge])
	_heads.show_players(self, players.filter(func(id: int) -> bool: return not _alive.has(id)))
	var alive := _own_alive() and _fall_time < 0.0
	for bar: HudKit.Bar in [_hp_bar, _ammo_bar, _gas_bar]:
		bar.visible = alive
	if alive:
		var loading := _reload_left > 0.0
		_ammo_bar.label = tr("Lädt nach") if loading else "MG"
		_ammo_bar.value_text = "%.1f s" % _reload_left if loading else "%d / %d" % [_ammo, MAG_SIZE]
		_ammo_bar.set_value(0.0 if loading else float(_ammo), MAG_SIZE)
		if loading:
			_ammo_bar.touch()
		_gas_bar.value_text = "%d %%" % roundi(_throttle * 100.0)
		_gas_bar.set_value(_throttle)
		var hp: int = _hp.get(local_id(), MAX_HP)
		_hp_bar.value_text = "%d %%" % hp
		_hp_bar.color = HudKit.GREEN if hp > 60 else Color(1, 0.8, 0.3)
		_hp_bar.set_value(hp, MAX_HP)
		var own := _own_plane()
		own.update_gauges(_speed * 3.6, own.global_position.y - maxf(_terrain.height(own.global_position.x, own.global_position.z), 0.0))
	# Grenzwarnung
	_warning_label.visible = alive and _out_time > 0.0
	if _autopilot:
		_warning_label.text = "Autopilot bringt dich zurück …"
	elif _out_time > 0.0:
		_warning_label.text = tr("Kehr um!  %d") % ceili(AUTOPILOT_DELAY - _out_time)
	_reticle.queue_redraw()


## Fadenkreuz (feste Schussrichtung) und Zielpunkt der Maus.
func _draw_reticle() -> void:
	if not (_own_alive() and _fall_time < 0.0) or _state == State.DONE or _look_back:
		return
	var center := _reticle.size / 2.0
	var color := Color(1, 0.3, 0.2) if _hit_flash > 0.0 else Color(1, 1, 1, 0.85)
	_reticle.draw_arc(center, 16.0, 0.0, TAU, 32, color, 2.0)
	_reticle.draw_line(center + Vector2(-26, 0), center + Vector2(-10, 0), color, 2.0)
	_reticle.draw_line(center + Vector2(10, 0), center + Vector2(26, 0), color, 2.0)
	_reticle.draw_line(center + Vector2(0, 10), center + Vector2(0, 22), color, 2.0)
	var point := _camera.global_position + _aim_dir * 200.0
	if not _camera.is_position_behind(point):
		var screen := _camera.unproject_position(point)
		_reticle.draw_circle(screen, 5.0, Color(0.3, 1.0, 0.5, 0.9))
		_reticle.draw_arc(screen, 9.0, 0.0, TAU, 20, Color(0, 0, 0, 0.6), 1.5)


func _update_scores(gained: Dictionary = {}) -> void:
	if _board == null:
		return
	var groups := _groups()
	groups.sort_custom(func(a: int, b: int) -> bool: return int(_points.get(a, 0)) > int(_points.get(b, 0)))
	var rows: Array = []
	for g: int in groups:
		var points := int(_points.get(g, 0))
		var place := 1 + groups.filter(func(o: int) -> bool: return int(_points.get(o, 0)) > points).size()
		rows.append({ "id": g, "name": _group_name(g), "place": place, "own": is_participant() and _group_of(local_id()) == g,
				"color": Teams.team_color(g) if is_team_mode() else NetworkManager.get_player_color(g),
				"value": "%d  (+%d)" % [points, gained[g]] if int(gained.get(g, 0)) > 0 else points })
	_board.set_rows(rows)


func _show_message(text: String, seconds: float) -> void:
	if _center_label == null:
		return
	_center_label.text = text
	_after(seconds, func() -> void:
		if _center_label.text == text:
			_center_label.text = "")


func _add_feed(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	_feed.add_child(label)
	_after(6.0, label.queue_free)


func _after(seconds: float, callback: Callable) -> void:
	var tween := create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(callback)


# --- Effekte --------------------------------------------------------------------------

## Neues Geschoss. Eigene Geschosse (report) prüfen per Strahl, ob sie etwas treffen.
func _spawn_bullet(pos: Vector3, vel: Vector3, report: bool) -> void:
	if _camera == null and not report:
		return
	Sfx.play_at("mg_schuss", pos, -8.0, 30.0)
	var mesh: MeshInstance3D = null
	if _camera:
		mesh = MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.07, 0.07, 5.0)
		mesh.mesh = box
		mesh.material_override = _tracer_material()
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_effects.add_child(mesh)
	_bullets.append({ "pos": pos, "vel": vel, "life": BULLET_LIFETIME, "report": report, "mesh": mesh })


var _tracer_mat: StandardMaterial3D


func _tracer_material() -> StandardMaterial3D:
	if _tracer_mat == null:
		_tracer_mat = StandardMaterial3D.new()
		_tracer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_tracer_mat.albedo_color = Color(3.0, 2.4, 1.0) # > 1: leuchtet im Glow
	return _tracer_mat


func _update_bullets(delta: float) -> void:
	if _bullets.is_empty():
		return
	var space := get_world_3d().direct_space_state
	var own := _own_plane()
	var exclude: Array[RID] = _own_hitbox_rids(own) if own else []
	var keep: Array = []
	for b: Dictionary in _bullets:
		var from: Vector3 = b["pos"]
		b["vel"] = (b["vel"] as Vector3) + Vector3.DOWN * BULLET_GRAVITY * delta
		var to: Vector3 = from + (b["vel"] as Vector3) * delta
		b["life"] = float(b["life"]) - delta
		var done := float(b["life"]) <= 0.0
		if b["report"]:
			var query := PhysicsRayQueryParameters3D.create(from, to, 1 | Biplane.HITBOX_LAYER)
			query.exclude = exclude
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				done = true
				to = hit["position"]
				var collider: Object = hit["collider"]
				if collider and collider.has_meta("plane_id"):
					var victim: int = collider.get_meta("plane_id")
					if _is_enemy(local_id(), victim) and _alive.has(victim):
						rpc_server(&"_rpc_hit", victim, String(collider.get_meta("part")))
		elif to.y < _terrain.height(to.x, to.z) or _terrain.landmarks.hits(to, 0.0):
			done = true
		b["pos"] = to
		var mesh: MeshInstance3D = b["mesh"]
		if done:
			if mesh:
				mesh.queue_free()
			continue
		if mesh:
			mesh.global_transform = Transform3D(Basis.looking_at((b["vel"] as Vector3).normalized()), to)
		keep.append(b)
	_bullets = keep


func _spawn_explosion(pos: Vector3) -> void:
	if _camera == null:
		return
	Sfx.play_at("explosion", pos, 0.0, 60.0)
	var fire := CPUParticles3D.new()
	fire.position = pos
	fire.one_shot = true
	fire.amount = 40
	fire.lifetime = 1.4
	fire.explosiveness = 0.9
	fire.direction = Vector3.UP
	fire.spread = 180.0
	fire.initial_velocity_min = 4.0
	fire.initial_velocity_max = 12.0
	fire.gravity = Vector3(0, 2, 0)
	fire.scale_amount_min = 1.5
	fire.scale_amount_max = 3.5
	var mesh := QuadMesh.new()
	mesh.size = Vector2(1.5, 1.5)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = Biplane.soft_circle()
	mesh.material = mat
	fire.mesh = mesh
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(1, 0.9, 0.4), Color(1, 0.4, 0.1), Color(0.15, 0.15, 0.15, 0.0)])
	ramp.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	fire.color_ramp = ramp
	_effects.add_child(fire)
	fire.emitting = true
	_after(2.0, fire.queue_free)
