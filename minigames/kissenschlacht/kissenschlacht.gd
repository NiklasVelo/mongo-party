extends Minigame
## Kissenschlacht: Alle stehen auf dem Flachdach eines Hochhauses und hauen sich mit Kissen herunter.
## Nahkampf (Linksklick): ein Hieb vor sich, großer Rückstoß. Fernkampf (Rechtsklick): das Kissen
## werfen, dann dauert es kurz, bis man ein neues hat. Wer vom Dach fällt, ist für den Durchgang raus.
## 3 Durchgänge (ab 4 Spielern 2); Punkte nach Platz wie im Sumo-Ring. Solo und Team.
##
## Damit Leute sicher herunterfliegen, gibt es zwei Mechaniken:
## - Zerzaust (Prozent wie in Prügelspielen): Jeder Treffer zerzaust mehr, und je zerzauster einer
##   ist, desto weiter fliegt er beim nächsten Treffer. Ein Ring unter der Figur zeigt es (stufenlos grün, gelb, rot); neu in jedem Durchgang.
## - Mutation „Orkan“: Der Wind bläst von Anfang an ohne Pause und wechselt die Richtung.
## - Windböen: Ab WIND_START kommt in Abständen eine Böe aus einer zufälligen Richtung (vorher
##   angekündigt) und schiebt alle ein Stück; im Lauf des Durchgangs werden sie stärker und häufiger.
##
## Netz wie im Sumo-Ring: Bewegung ist client-autoritativ. Der Schlagende erkennt einen Hieb auf
## seinem Rechner und meldet ihn, der Getroffene erkennt ein Kissen auf seinem Rechner und meldet es.
## Der Server prüft (Abklingzeit, Abstand, Flugbahn), rechnet Zerzaust und Stoß aus und schickt den
## Treffer an alle; die getroffene Figur stößt sich selbst weg. Fremde Figuren mit Extrapolation.

const Teams := preload("res://core/teams.gd")
const Pillows := preload("res://minigames/kissenschlacht/pillows.gd")

## Durchgänge: 3, ab 4 Spielern 2 (siehe setup)
var _durchgaenge := 3
const ROUND_TIME := 80.0
const PREP_TIME := 3.0
const END_TIME := 4.0

# Dach
## Halbe Kantenlänge des Dachs: Grundwert und je Spieler.
const ROOF_BASE := 8.0
const ROOF_PER_PLAYER := 0.45
## Darunter ist man vom Dach gefallen.
const OUT_Y := -3.0
## So tief reicht das Hochhaus (die Straße liegt darunter).
const STREET_Y := -90.0

# Nahkampf
const SWING_COOLDOWN := 0.6
const SWING_RANGE := 2.3
## Halber Öffnungswinkel des Hiebs (rad).
const SWING_ANGLE := 1.2
const SWING_FLUFF := 12.0
const SWING_KNOCK := 6.5
const SWING_KNOCK_GROW := 0.13

# Wurf
const THROW_COOLDOWN := 1.8
const THROW_FLUFF := 8.0
const THROW_KNOCK := 5.0
const THROW_KNOCK_GROW := 0.1
## So viel später (Laufzeit im Netz) darf ein Kissentreffer gemeldet werden.
const THROW_LATE := 1.0

# Stoß
const KNOCK_UP := 4.0
const KNOCK_UP_GROW := 0.045
const MAX_FLUFF := 300.0
## Ab so viel Zerzaust ist der Ring ganz rot
const FLUFF_RED := 150.0
## Nach einem Treffer rutscht man kurz (wenig Halt am Boden).
const TUMBLE_TIME := 0.45
const TUMBLE_TIME_GROW := 0.004
const TUMBLE_ACCEL := 0.12
## Wer innerhalb dieser Zeit getroffen hat, bekommt den Sturz zugeschrieben.
const CREDIT_TIME := 5.0

# Windböen
const WIND_START := 18.0
const WIND_WARN := 1.5
const WIND_TIME := 2.2
## Abstand zwischen zwei Böen am Anfang und am Ende des Durchgangs (s).
const WIND_GAP_START := 11.0
const WIND_GAP_END := 6.0
## Schub (m/s) am Anfang und am Ende.
const WIND_SPEED_START := 2.4
const WIND_SPEED_END := 4.2

## Mutation „Orkan“: Der Wind hört nie auf und dreht alle STORM_GAP Sekunden (mit Ankündigung).
const STORM := "orkan"
const STORM_START := 2.0
const STORM_GAP := 6.0
const STORM_SPEED_START := 1.7
const STORM_SPEED_END := 2.9

## So lange ist die Hand nach einem Wurf leer (ms).
const HELD_BACK_MS := 600
## Weicher Mindestabstand zwischen Figuren.
const BODY_DISTANCE := 0.85

enum State { WAITING, PREP, FIGHT, END, DONE }

@onready var _avatars: AvatarSync = $Avatars
@onready var _roof_root: Node3D = $Roof
@onready var _effects: Node3D = $Effects
@onready var _hud: Control = %Hud

var _state := State.WAITING
var _round := 0
var _alive: Array[int] = []
## Gruppe -> Punkte (Gruppe = Spieler-ID solo, Team-Index im Team-Modus)
var _points: Dictionary = {}
var _time_left := 0.0
## Halbe Kantenlänge des Dachs.
var _half := ROOF_BASE
## Spieler -> Zerzaust in Prozent (auf allen Rechnern, der Server rechnet)
var _fluff: Dictionary = {}
var _pillows: Pillows
## Hindernisse auf dem Dach (Weltkoordinaten)
var _obstacles: Array[AABB] = []

# Lokal
var _camera: ThirdPersonCamera
var _swing_cooldown := 0.0
var _throw_cooldown := 0.0
var _throw_seq := 0
var _tumble := 0.0
var _reported: Dictionary = {} # Kissen, die die eigene Figur schon gemeldet hat
var _gust_dir := Vector3.ZERO
var _gust_speed := 0.0
var _storm_push := Vector3.ZERO # Schub, der gerade wirkt (nur Orkan)
var _gust_time := 99.0 # Zeit seit Beginn der Böe (negativ = angekündigt)
var _spectate_index := 0
var _held: Dictionary = {} # Spieler -> Kissen in der Hand
var _held_back: Dictionary = {} # Spieler -> ab dann (ms) wieder ein Kissen in der Hand
var _fluff_tags: Dictionary = {} # Spieler -> Ring unter der Figur
var _wind_particles: CPUParticles3D
var _status_label: Label
var _center_label: Label
var _hint_label: Label
var _score_label: Label
var _cooldown_label: Label
var _wind_label: Label
var _feed: VBoxContainer

# Nur Server
var _timer := 0.0
var _fight_time := 0.0
var _out_order: Array = []
var _last_swing: Dictionary = {} # Spieler -> Zeitpunkt (ms)
var _swatted: Dictionary = {} # Spieler -> in diesem Hieb schon getroffene Gegner
var _last_hit: Dictionary = {} # Opfer -> [Angreifer, Zeitpunkt ms]
var _pillow_id := 0
var _pillow_live: Dictionary = {} # Kennung -> { "thrower", "origin", "vel", "born" (_fight_time), "hit" }
var _wind_wait := 0.0

# Nur Testbots
var _bot_swing_wait := 0.5
var _bot_throw_wait := 2.0


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_durchgaenge = 2 if p_players.size() >= 4 else 3
	_half = ROOF_BASE + ROOF_PER_PLAYER * p_players.size()
	_build_roof()
	_build_city()
	_pillows = Pillows.new()
	add_child(_pillows)
	_pillows.obstacles = _obstacles
	_pillows.roof_half = _half
	var colors := {}
	for id in p_players:
		colors[id] = NetworkManager.get_player_color(id)
	_pillows.prepare(colors)
	_pillows.ended.connect(_on_pillow_ended)
	_alive = p_players.duplicate()
	for group in _groups():
		_points[group] = 0
	var spawn := _choose_spawns(p_players)
	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	for id in p_players:
		positions.append(spawn[id][0])
		facings.append(spawn[id][1])
		_fluff[id] = 0.0
	_avatars.spawn(p_players, positions, facings)
	# Netz-Sync: fremde Figuren beim Spieler vorausrechnen (Standard Extrapolation, wie Sumo-Ring);
	# Treffer und Absturz entscheidet der Server
	_avatars.use_remote_motion("kissenschlacht")
	var own := _avatars.local_avatar
	if own and own.bot:
		own.bot_brain = _bot_brain
	if not NetworkManager.is_dedicated_server():
		for id in p_players:
			_add_held_pillow(id)
			_add_fluff_tag(id)
		_camera = ThirdPersonCamera.new()
		_camera.distance = 8.0
		_camera.pitch = -0.5
		add_child(_camera)
		if own:
			_camera.target = own
			_camera.yaw = own.facing
		elif not p_players.is_empty():
			_camera.target = _avatars.get_avatar(p_players[0])
		_camera.snap_to_target()
		_build_wind_particles()
		_build_hud()


func start() -> void:
	if can_capture_mouse():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_server():
		_start_round()


func on_player_left(id: int) -> void:
	if _alive.has(id) and _state == State.FIGHT:
		_eliminate(id, "hat das Spiel verlassen")
	_alive.erase(id)
	rpc_clients(&"_rpc_player_left", id)
	_on_player_left(id)


func force_finish() -> void:
	_finish_game()


func _process(delta: float) -> void:
	if _state == State.FIGHT:
		_time_left = maxf(0.0, _time_left - delta)
	if _camera:
		_update_camera()
		_update_hud()
		_update_held()
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING and _state != State.DONE \
			and _state != State.WAITING:
		_timer -= delta
		if _state == State.FIGHT:
			_server_fight_tick(delta)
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
	_pillows.step(delta)
	_local_tick(delta)


# --- Gruppen (Spieler solo, Teams im Team-Modus) -----------------------------------

func _groups() -> Array:
	if is_team_mode():
		return range(teams.size())
	return players.duplicate()


func _group_of(id: int) -> int:
	return get_team_of(id) if is_team_mode() else id


func _alive_groups() -> Array:
	var result: Array = []
	for id in _alive:
		var group := _group_of(id)
		if not result.has(group):
			result.append(group)
	return result


func _group_name(group: int) -> String:
	return Teams.team_name(group) if is_team_mode() else get_player_name(group)


func _same_team(a: int, b: int) -> bool:
	return is_team_mode() and get_team_of(a) == get_team_of(b)


func _is_decided() -> bool:
	return _alive.is_empty() or (_alive_groups().size() <= 1 and players.size() > 1)


# --- Server: Ablauf ----------------------------------------------------------------

func _start_round() -> void:
	_round += 1
	_alive.clear()
	for id in players:
		if NetworkManager.players.has(id):
			_alive.append(id)
	_out_order.clear()
	_last_hit.clear()
	_pillow_live.clear()
	var data := { "round": _round, "spawn": _choose_spawns(_alive), "points": _points.duplicate() }
	_timer = PREP_TIME
	_on_prepare(data)
	rpc_clients(&"_rpc_prepare", data)


## Startplätze im Kreis um die Dachmitte, Blick zur Mitte. Teams stehen beieinander.
## Ergebnis: Peer-ID -> [Position, Blickrichtung]
func _choose_spawns(ids: Array[int]) -> Dictionary:
	var result := {}
	var radius := _half * 0.7
	var order: Array[int] = []
	if is_team_mode():
		for team: Array in teams:
			for id: int in team:
				if ids.has(id):
					order.append(id)
	else:
		order = ids.duplicate()
		order.shuffle()
	var offset := randf() * TAU
	for i in order.size():
		var angle := offset + TAU * i / maxi(1, order.size())
		var pos := Vector3(cos(angle) * radius, 0.05, sin(angle) * radius)
		result[order[i]] = [pos, atan2(pos.x, pos.z)]
	return result


func _begin_fight() -> void:
	_timer = ROUND_TIME
	_fight_time = 0.0
	_wind_wait = STORM_START if has_mutation(STORM) else WIND_START
	_on_fight()
	rpc_clients(&"_rpc_fight")


func _server_fight_tick(delta: float) -> void:
	_fight_time += delta
	# Vom Dach gefallen?
	var out_before := _out_order.size()
	for id in _alive.duplicate():
		var avatar := _avatars.get_avatar(id)
		if avatar and avatar.global_position.y < OUT_Y:
			_eliminate(id, "")
	_share_place(out_before)
	for id: int in _pillow_live.keys():
		if _fight_time > _pillow_live[id]["born"] + Pillows.LIFETIME + THROW_LATE:
			_pillow_live.erase(id)
	_server_wind_tick(delta)
	if _is_decided():
		_timer = minf(_timer, 1.0)


func _server_wind_tick(delta: float) -> void:
	_wind_wait -= delta
	if _wind_wait > 0.0 or _is_decided():
		return
	var progress := _wind_progress()
	_wind_wait = lerpf(WIND_GAP_START, WIND_GAP_END, progress) * randf_range(0.85, 1.15)
	var angle := randf() * TAU
	var speed := lerpf(WIND_SPEED_START, WIND_SPEED_END, progress)
	if has_mutation(STORM):
		_wind_wait = STORM_GAP * randf_range(0.8, 1.2)
		speed = lerpf(STORM_SPEED_START, STORM_SPEED_END, clampf(_fight_time / ROUND_TIME, 0.0, 1.0))
		# Immer spürbar drehen, nie fast dieselbe Richtung
		angle = atan2(_gust_dir.z, _gust_dir.x) + randf_range(PI * 0.4, PI * 1.6)
	_on_gust(angle, speed)
	rpc_clients(&"_rpc_gust", angle, speed)


## 0 beim ersten Windstoß, 1 kurz vor dem Ende des Durchgangs.
func _wind_progress() -> float:
	return clampf((_fight_time - WIND_START) / maxf(1.0, ROUND_TIME - WIND_START - 10.0), 0.0, 1.0)


## Stoß für einen Treffer: waagerecht in Richtung dir, je zerzauster, desto weiter und höher.
static func knock_impulse(dir: Vector3, fluff: float, base: float, grow: float) -> Vector3:
	var flat := Vector3(dir.x, 0, dir.z).normalized()
	return flat * (base + fluff * grow) + Vector3.UP * (KNOCK_UP + fluff * KNOCK_UP_GROW)


## Schlagender meldet: Hieb gestartet (für die Prüfung der Treffer und die Bewegung bei allen).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_swing() -> void:
	if not is_server() or _state != State.FIGHT:
		return
	var id := get_sender_id()
	if not _alive.has(id) or not NetworkManager.allow_request(id, "swing", int((SWING_COOLDOWN - 0.2) * 1000.0)):
		return
	_last_swing[id] = Time.get_ticks_msec()
	_swatted.erase(id)
	_on_swing(id)
	rpc_clients(&"_rpc_swung", id)


## Schlagender meldet einen Treffer.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_swat(victim: int, dir: Vector3) -> void:
	if is_server():
		_server_swat(get_sender_id(), victim, dir)


func _server_swat(attacker: int, victim: int, dir: Vector3) -> void:
	if _state != State.FIGHT or _is_decided():
		return
	if not _alive.has(attacker) or not _alive.has(victim) or attacker == victim or _same_team(attacker, victim):
		return
	if Time.get_ticks_msec() - int(_last_swing.get(attacker, -100000)) > 700:
		return
	var a := _avatars.get_avatar(attacker)
	var v := _avatars.get_avatar(victim)
	if a == null or v == null or a.global_position.distance_to(v.global_position) > 4.5:
		return
	dir.y = 0.0
	if not dir.is_finite() or dir.length() < 0.1:
		return
	# Jeder Gegner höchstens einmal pro Hieb
	var swatted: Array = _swatted.get_or_add(attacker, [])
	if swatted.has(victim):
		return
	swatted.append(victim)
	_hit(victim, attacker, dir, SWING_FLUFF, SWING_KNOCK, SWING_KNOCK_GROW, 0)


## Werfer meldet einen Wurf: von origin (an seiner Figur) in Richtung dir.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_throw(seq: int, origin: Vector3, dir: Vector3) -> void:
	if is_server():
		_server_throw(get_sender_id(), seq, origin, dir)


func _server_throw(thrower: int, seq: int, origin: Vector3, dir: Vector3) -> void:
	if _state != State.FIGHT or _is_decided():
		return
	var avatar := _avatars.get_avatar(thrower)
	if not _alive.has(thrower) or avatar == null or not origin.is_finite() or not dir.is_finite() \
			or dir.length() < 0.1 or avatar.global_position.distance_to(origin) > 3.5:
		return
	if not NetworkManager.allow_request(thrower, "throw", int((THROW_COOLDOWN - 0.4) * 1000.0)):
		return
	dir = dir.normalized()
	dir.y = clampf(dir.y, -0.5, 0.6)
	var vel := dir.normalized() * Pillows.SPEED
	_pillow_id += 1
	_pillow_live[_pillow_id] = { "thrower": thrower, "origin": origin, "vel": vel, "born": _fight_time, "hit": false }
	_on_pillow(_pillow_id, thrower, seq, origin, vel)
	rpc_clients(&"_rpc_pillow", _pillow_id, thrower, seq, origin, vel)


## Wer von einem Kissen getroffen wurde, meldet es selbst (seine Figur steht nur bei ihm genau da).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_pillow_hit(pillow_id: int) -> void:
	if is_server():
		_server_pillow_hit(get_sender_id(), pillow_id)


func _server_pillow_hit(victim: int, pillow_id: int) -> void:
	if _state != State.FIGHT or not _pillow_live.has(pillow_id) or _is_decided():
		return
	var pillow: Dictionary = _pillow_live[pillow_id]
	var thrower: int = pillow["thrower"]
	if pillow["hit"] or not _alive.has(victim) or victim == thrower or _same_team(victim, thrower):
		return
	var avatar := _avatars.get_avatar(victim)
	if avatar == null:
		return
	# Passt die Flugbahn grob zur Figur, wie der Server sie kennt?
	var age := _fight_time - float(pillow["born"])
	if age < 0.0 or age > Pillows.LIFETIME + THROW_LATE:
		return
	var near := false
	var t := maxf(0.0, age - THROW_LATE)
	while t <= minf(age + 0.1, Pillows.LIFETIME) and not near:
		var pos := Pillows.position_at(pillow["origin"], pillow["vel"], t)
		near = pos.distance_to(avatar.global_position + Vector3(0, 1.0, 0)) < 3.0
		t += 0.05
	if not near:
		return
	pillow["hit"] = true
	_hit(victim, thrower, pillow["vel"], THROW_FLUFF, THROW_KNOCK, THROW_KNOCK_GROW, pillow_id)


func _hit(victim: int, attacker: int, dir: Vector3, fluff_add: float, base: float, grow: float, pillow_id: int) -> void:
	var fluff := minf(MAX_FLUFF, float(_fluff.get(victim, 0.0)) + fluff_add)
	_fluff[victim] = fluff
	_last_hit[victim] = [attacker, Time.get_ticks_msec()]
	var impulse := knock_impulse(dir, fluff, base, grow)
	_on_hit(victim, attacker, impulse, fluff, pillow_id)
	rpc_clients(&"_rpc_hit", victim, attacker, impulse, fluff, pillow_id)


## Wer im selben Augenblick ausscheidet, teilt sich den Platz: Einträge ab from zu einem zusammenlegen.
func _share_place(from: int) -> void:
	var same: Array = []
	for groups: Array in _out_order.slice(from):
		same.append_array(groups)
	if same.size() > 1:
		_out_order.resize(from)
		_out_order.append(same)


func _eliminate(victim: int, cause: String) -> void:
	var group := _group_of(victim)
	_alive.erase(victim)
	var pusher := -1
	if _last_hit.has(victim) and Time.get_ticks_msec() - int(_last_hit[victim][1]) < CREDIT_TIME * 1000.0:
		pusher = _last_hit[victim][0]
	NetworkManager.log_info("Kissenschlacht: %s ist raus (%s)" % [get_player_name(victim),
			cause if cause != "" else "geschubst von %s" % get_player_name(pusher) if pusher >= 0 else "gefallen"])
	if not _alive_groups().has(group):
		_out_order.append([group])
	_on_out(victim, pusher, cause)
	rpc_clients(&"_rpc_out", victim, pusher, cause)


func _end_round() -> void:
	# Plätze: Überlebende gemeinsam vorn, dann umgekehrte Ausscheide-Reihenfolge
	var placing: Array = []
	var alive_groups := _alive_groups()
	if not alive_groups.is_empty():
		placing.append(alive_groups)
	for i in range(_out_order.size() - 1, -1, -1):
		placing.append(_out_order[i])
	var group_count := 0
	for place: Array in placing:
		group_count += place.size()
	var gained := {}
	for index in placing.size():
		for group: int in placing[index]:
			var pts := group_count - index
			gained[group] = pts
			_points[group] = int(_points.get(group, 0)) + pts
	var winners: Array = placing[0] if not placing.is_empty() else []
	var result := { "round": _round, "winners": winners, "gained": gained, "points": _points.duplicate() }
	_timer = END_TIME
	NetworkManager.log_info("Kissenschlacht: Durchgang %d – Punkte %s" % [_round, str(gained)])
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
	var names: Array = []
	for id: int in best:
		var n := _group_name(_group_of(id))
		if not names.has(n):
			names.append(n)
	var text := "%s %s!" % [" & ".join(names), "gewinnt" if names.size() == 1 else "gewinnen"]
	_on_game_over(text, best)
	rpc_clients(&"_rpc_game_over", text, best)
	finish(ranking)


# --- Ereignisse (Server ruft direkt auf, Clients per RPC) -----------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_prepare(data: Dictionary) -> void:
	_on_prepare(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_fight() -> void:
	_on_fight()


@rpc("authority", "call_remote", "reliable")
func _rpc_swung(id: int) -> void:
	_on_swing(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_pillow(id: int, thrower: int, seq: int, origin: Vector3, vel: Vector3) -> void:
	_on_pillow(id, thrower, seq, origin, vel)


@rpc("authority", "call_remote", "reliable")
func _rpc_hit(victim: int, attacker: int, impulse: Vector3, fluff: float, pillow_id: int) -> void:
	_on_hit(victim, attacker, impulse, fluff, pillow_id)


@rpc("authority", "call_remote", "reliable")
func _rpc_gust(angle: float, speed: float) -> void:
	_on_gust(angle, speed)


@rpc("authority", "call_remote", "reliable")
func _rpc_out(victim: int, pusher: int, cause: String) -> void:
	_alive.erase(victim)
	_on_out(victim, pusher, cause)


@rpc("authority", "call_remote", "reliable")
func _rpc_round_end(result: Dictionary) -> void:
	_on_round_end(result)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_alive.erase(id)
	_on_player_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(text: String, winners: Array) -> void:
	_on_game_over(text, winners)


func _on_prepare(data: Dictionary) -> void:
	_state = State.PREP
	_round = data["round"]
	_clear_pillows()
	_gust_time = 99.0
	_tumble = 0.0
	var spawn: Dictionary = data["spawn"]
	_alive.clear()
	for id: int in _fluff:
		_fluff[id] = 0.0
	for id: int in spawn:
		_alive.append(id)
		var avatar := _avatars.get_avatar(id)
		if avatar == null:
			continue
		avatar.visible = true
		avatar.forced_anim = ""
		avatar.controls_enabled = false
		avatar.accel_factor = 1.0
		if avatar.is_local:
			avatar.teleport(spawn[id][0], spawn[id][1])
			if _camera:
				_camera.yaw = spawn[id][1]
				_camera.target = avatar
				_camera.snap_to_target()
	_swing_cooldown = 0.0
	_throw_cooldown = 0.0
	_bot_swing_wait = randf_range(0.3, 1.0)
	_bot_throw_wait = randf_range(1.0, 3.0)
	_time_left = ROUND_TIME
	_update_fluff_tags()
	if _center_label:
		_center_label.text = "Durchgang %d / %d" % [_round, _durchgaenge]
		_update_scores(data.get("points", _points))


func _on_fight() -> void:
	_state = State.FIGHT
	_time_left = ROUND_TIME
	var own := _avatars.local_avatar
	if own and _alive.has(own.player_id):
		own.controls_enabled = true
	if _center_label:
		_center_label.text = "Kissenschlacht!"
		_after(1.0, func() -> void:
			if _state == State.FIGHT and _center_label.text == "Kissenschlacht!":
				_center_label.text = "")


## Hieb: Armbewegung und Geräusch (die eigene Figur hat schon beim Drücken ausgeholt).
func _on_swing(id: int) -> void:
	var avatar := _avatars.get_avatar(id)
	if avatar == null or (avatar.is_local and id == local_id()):
		return
	avatar.character.strike()
	if _camera:
		Sfx.play_at("tung_wurf", avatar.global_position + Vector3.UP * 1.3, -8.0, 14.0, 0.1, 1.3)


func _on_pillow(id: int, thrower: int, seq: int, origin: Vector3, vel: Vector3) -> void:
	if _state != State.FIGHT:
		return
	# Eigener Wurf fliegt schon seit dem Klick (oder ist schon irgendwo gelandet)
	if thrower == local_id() and not is_server():
		_pillows.rekey(-seq, id, origin, vel)
		return
	_pillows.add(id, thrower, origin, vel)
	_held_back[thrower] = Time.get_ticks_msec() + HELD_BACK_MS
	var avatar := _avatars.get_avatar(thrower)
	if avatar and not avatar.is_local:
		avatar.character.strike()
		if _camera:
			Sfx.play_at("tung_wurf", origin, -6.0, 16.0, 0.1, 0.9)


func _on_hit(victim: int, attacker: int, impulse: Vector3, fluff: float, pillow_id: int) -> void:
	_fluff[victim] = fluff
	if pillow_id > 0:
		_pillows.remove(pillow_id)
	var avatar := _avatars.get_avatar(victim)
	_update_fluff_tags()
	if avatar == null:
		return
	if avatar.is_local and _alive.has(victim):
		avatar.knockback(impulse)
		_tumble = TUMBLE_TIME + fluff * TUMBLE_TIME_GROW
	if _camera:
		Sfx.play_at("rempler", avatar.global_position, -2.0, 14.0, 0.1, 1.2)
		_spawn_feathers(avatar.global_position + Vector3(0, 1.2, 0), 10 + int(fluff / 10.0))
		if attacker == local_id():
			_camera.kick(0.15, 2.0)


func _on_gust(angle: float, speed: float) -> void:
	if _state != State.FIGHT:
		return
	_gust_dir = Vector3(cos(angle), 0, sin(angle))
	_gust_speed = speed
	_gust_time = -WIND_WARN
	if _camera:
		Sfx.play("wind", -6.0, 0.05, self)


func _on_out(victim: int, pusher: int, cause: String) -> void:
	var avatar := _avatars.get_avatar(victim)
	if avatar:
		avatar.controls_enabled = false
		avatar.forced_anim = "fall"
		if _camera:
			Sfx.play_at("runter", avatar.global_position, 0.0, 20.0)
	if _fluff_tags.has(victim):
		_fluff_tags[victim].visible = false
	if _feed == null:
		return
	if cause != "":
		_add_feed("%s %s" % [get_player_name(victim), cause])
	elif pusher >= 0:
		_add_feed("%s  →  %s" % [get_player_name(pusher), get_player_name(victim)])
	else:
		_add_feed("%s ist vom Dach gefallen" % get_player_name(victim))
	if victim == local_id():
		_center_label.text = "Aaah! Du bist vom Dach gefallen."
		_after(2.0, func() -> void:
			if _center_label.text.begins_with("Aaah"):
				_center_label.text = "")
	elif pusher == local_id():
		_center_label.text = "Vom Dach gehauen: %s!" % get_player_name(victim)
		_after(1.5, func() -> void:
			if _center_label.text.begins_with("Vom Dach"):
				_center_label.text = "")


func _on_round_end(result: Dictionary) -> void:
	_state = State.END
	_clear_pillows()
	_gust_time = 99.0
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
	_points = result["points"]
	var winners: Array = result["winners"]
	for id in _alive:
		var avatar := _avatars.get_avatar(id)
		if avatar and winners.has(_group_of(id)):
			avatar.forced_anim = "cheer"
	if _center_label == null:
		return
	var names: Array = winners.map(func(g: int) -> String: return _group_name(g))
	if names.is_empty():
		_center_label.text = "Durchgang %d: alle vom Dach!" % result["round"]
	elif names.size() == 1:
		_center_label.text = "%s gewinnt Durchgang %d!" % [names[0], result["round"]]
	else:
		_center_label.text = "Zeit um! Unentschieden zwischen %s" % ", ".join(names)
	_update_scores(result["points"], result["gained"])


func _on_player_left(id: int) -> void:
	_avatars.remove(id)
	_held.erase(id)
	_fluff_tags.erase(id)


func _on_game_over(text: String, winners: Array) -> void:
	_state = State.DONE
	_clear_pillows()
	_gust_time = 99.0
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
		avatar.forced_anim = "cheer" if winners.has(avatar.player_id) else "idle"
	if _center_label:
		_center_label.text = text


func _clear_pillows() -> void:
	_pillow_live.clear()
	_reported.clear()
	if _pillows:
		_pillows.clear()


## Auf jedem Rechner: Ein Kissen ist irgendwo aufgeschlagen.
func _on_pillow_ended(_key: int, pos: Vector3) -> void:
	if _camera and pos.y > OUT_Y:
		_spawn_feathers(pos, 6)


# --- Lokal: Hauen, Werfen, Wind, Kamera --------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or GameManager.local_menu_open:
		return
	if event.is_action_pressed("primary"):
		_try_swing(_camera.yaw if _camera else 0.0)
	elif event.is_action_pressed("aim"):
		_try_throw(_aim_direction())


func _own_alive() -> bool:
	var own := _avatars.local_avatar
	return own != null and _alive.has(own.player_id)


## Hieb in Blickrichtung yaw. Wen er trifft, erkennt dieser Rechner und meldet es.
func _try_swing(yaw: float) -> void:
	var own := _avatars.local_avatar
	if own == null or _state != State.FIGHT or not _own_alive() or _swing_cooldown > 0.0:
		return
	_swing_cooldown = SWING_COOLDOWN
	own.facing = yaw
	own.character.strike()
	Sfx.play_at("tung_wurf", own.global_position + Vector3.UP * 1.3, -8.0, 14.0, 0.1, 1.3)
	rpc_server(&"_rpc_swing")
	var forward := Vector3(-sin(yaw), 0, -cos(yaw))
	for id in _alive:
		if id == own.player_id or _same_team(id, own.player_id):
			continue
		var other := _avatars.get_avatar(id)
		if other == null:
			continue
		var to := other.global_position - own.global_position
		if absf(to.y) > 1.6:
			continue
		to.y = 0.0
		if to.length() > SWING_RANGE:
			continue
		if to.length() > 0.3 and forward.angle_to(to) > SWING_ANGLE:
			continue
		var dir := to.normalized() if to.length() > 0.3 else forward
		rpc_server(&"_rpc_swat", id, dir.lerp(forward, 0.3).normalized())


## Wurfrichtung aus der Kamera: etwas angehoben, damit das Kissen weit fliegt.
func _aim_direction() -> Vector3:
	var yaw := _camera.yaw if _camera else 0.0
	var pitch := clampf((_camera.pitch if _camera else -0.5) + 0.55, -0.3, 0.45)
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


func _try_throw(dir: Vector3) -> void:
	var own := _avatars.local_avatar
	if own == null or _state != State.FIGHT or not _own_alive() or _throw_cooldown > 0.0 or dir.length() < 0.1:
		return
	_throw_cooldown = THROW_COOLDOWN
	dir = dir.normalized()
	own.facing = atan2(-dir.x, -dir.z)
	own.character.strike()
	_throw_seq += 1
	_held_back[own.player_id] = Time.get_ticks_msec() + HELD_BACK_MS
	var origin := own.global_position + Vector3(0, 1.4, 0) + Vector3(dir.x, 0, dir.z).normalized() * 0.6
	var vel := Vector3(dir.x, clampf(dir.y, -0.5, 0.6), dir.z).normalized() * Pillows.SPEED
	if not is_server():
		_pillows.add(-_throw_seq, own.player_id, origin, vel)
	Sfx.play_at("tung_wurf", origin, -6.0, 16.0, 0.1, 0.9)
	rpc_server(&"_rpc_throw", _throw_seq, origin, dir)


func _local_tick(delta: float) -> void:
	_swing_cooldown = maxf(0.0, _swing_cooldown - delta)
	_throw_cooldown = maxf(0.0, _throw_cooldown - delta)
	_gust_time += delta
	if has_mutation(STORM):
		# Bis die neue Richtung da ist, bläst es in der alten weiter
		if _gust_time >= WIND_WARN + 90.0 or _state != State.FIGHT:
			_storm_push = Vector3.ZERO
		elif _gust_time >= 0.0:
			_storm_push = _storm_push.lerp(_gust_dir * _gust_speed, 1.0 - exp(-3.0 * delta))
	if _wind_particles:
		_wind_particles.emitting = _storm_push.length() > 0.5 if has_mutation(STORM) \
				else _gust_time >= 0.0 and _gust_time < WIND_TIME
		if _wind_particles.emitting:
			var blowing := _storm_push.normalized() if has_mutation(STORM) else _gust_dir
			_wind_particles.direction = blowing
			_wind_particles.position = Vector3(0, 2.0, 0) - blowing * _half
	var own := _avatars.local_avatar
	if own == null or not _alive.has(own.player_id) or _state != State.FIGHT:
		return
	_tumble = maxf(0.0, _tumble - delta)
	own.accel_factor = TUMBLE_ACCEL if _tumble > 0.0 else 1.0
	if own.bot:
		_bot_tick(delta)
	# Windböe schiebt die eigene Figur (an- und abschwellend)
	if has_mutation(STORM):
		own.move_and_collide(_storm_push * delta)
	elif _gust_time >= 0.0 and _gust_time < WIND_TIME:
		var envelope := sin(PI * _gust_time / WIND_TIME)
		own.move_and_collide(_gust_dir * _gust_speed * envelope * delta)
	# Kissen, die durch die eigene Figur fliegen, melden
	for key: int in _pillows.active.keys():
		if not _pillows.active.has(key):
			continue # im Host-Modus räumt ein Treffer sofort weg
		var p: Dictionary = _pillows.active[key]
		if key < 0 or _reported.has(key) or p["thrower"] == own.player_id or _same_team(p["thrower"], own.player_id):
			continue
		var pos := Pillows.position_at(p["origin"], p["vel"], p["age"])
		if Pillows.hits_body(p["prev"], pos, own.global_position):
			_reported[key] = true
			rpc_server(&"_rpc_pillow_hit", key)
	# Weicher Abstand: wer in jemanden hineinläuft, wird ein Stück zurückgeschoben
	var mine := own.global_position
	for id in _alive:
		if id == own.player_id:
			continue
		var other := _avatars.get_avatar(id)
		if other == null:
			continue
		var offset := mine - other.global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance < BODY_DISTANCE and distance > 0.01:
			var push := offset / distance * (BODY_DISTANCE - distance)
			own.global_position += push * 0.5
			own.velocity += push * 6.0


func _update_camera() -> void:
	var own := _avatars.local_avatar
	if own and _alive.has(own.player_id):
		own.camera_yaw = _camera.yaw
		_camera.target = own
		return
	if _alive.is_empty() or _state != State.FIGHT:
		return
	if Input.is_action_just_pressed("spectate_next"):
		_spectate_index += 1
	if Input.is_action_just_pressed("spectate_prev"):
		_spectate_index -= 1
	var watched := _alive[posmod(_spectate_index, _alive.size())]
	var target := _avatars.get_avatar(watched)
	show_spectating(watched)
	if target and _camera.target != target:
		_camera.target = target
		if own == null or own.global_position.y < OUT_Y - 6.0:
			_camera.snap_to_target()


# --- Testbots ----------------------------------------------------------------------

## Läuft auf den nächsten Gegner zu, bleibt aber vom Rand weg und stemmt sich gegen den Wind.
func _bot_brain(pos: Vector3) -> Vector2:
	var flat := Vector2(pos.x, pos.z)
	var safe := _half - 2.0
	var dir := Vector2.ZERO
	if absf(flat.x) > safe or absf(flat.y) > safe:
		dir = -flat.normalized()
	else:
		var target := _bot_target(pos)
		if target:
			var to := Vector2(target.global_position.x - pos.x, target.global_position.z - pos.z)
			if to.length() > 1.3:
				# Leicht von der Mitte her anlaufen, damit der Gegner nach außen fliegt
				var outward := Vector2(target.global_position.x, target.global_position.z).normalized()
				dir = (to.normalized() + outward * 0.3).normalized()
		elif flat.length() > 1.0:
			dir = -flat.normalized()
	# Um Hindernisse herum
	for box in _obstacles:
		var center := Vector2(box.get_center().x, box.get_center().z)
		var away := flat - center
		var reach := maxf(box.size.x, box.size.z) * 0.5 + 0.9
		if away.length() < reach and away.length() > 0.01:
			dir += away.normalized() * (reach - away.length()) * 1.5
	if has_mutation(STORM):
		dir -= Vector2(_storm_push.x, _storm_push.z) * 0.25
	elif _gust_time >= -0.3 and _gust_time < WIND_TIME:
		dir -= Vector2(_gust_dir.x, _gust_dir.z) * 1.6
	return dir.normalized() if dir.length() > 0.05 else Vector2.ZERO


func _bot_target(pos: Vector3) -> PlayerAvatar:
	var own := _avatars.local_avatar
	var best: PlayerAvatar = null
	var best_distance := INF
	for id in _alive:
		if id == own.player_id or _same_team(id, own.player_id):
			continue
		var other := _avatars.get_avatar(id)
		if other and other.global_position.y > OUT_Y and other.global_position.distance_to(pos) < best_distance:
			best_distance = other.global_position.distance_to(pos)
			best = other
	return best


func _bot_tick(delta: float) -> void:
	_bot_swing_wait -= delta
	_bot_throw_wait -= delta
	var own := _avatars.local_avatar
	var target := _bot_target(own.global_position)
	if target == null:
		return
	var to := target.global_position - own.global_position
	to.y = 0.0
	var yaw := atan2(-to.x, -to.z)
	if to.length() < SWING_RANGE - 0.3 and _bot_swing_wait <= 0.0:
		_bot_swing_wait = randf_range(0.2, 0.9)
		_try_swing(yaw)
	elif to.length() > 4.0 and to.length() < 14.0 and _bot_throw_wait <= 0.0:
		_bot_throw_wait = randf_range(1.5, 3.5)
		# Mit Vorhalt auf die Laufrichtung, leicht angehoben gegen das Absinken
		var flight := to.length() / Pillows.SPEED
		var aim := to + Vector3(target.velocity.x, 0, target.velocity.z) * flight
		aim.y = 0.5 * Pillows.GRAVITY * flight * flight - 0.3
		_try_throw(aim.normalized())


# --- Dach und Stadt ----------------------------------------------------------------

func _build_roof() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var size := _half * 2.0
	# Dachfläche mit Kollision (Oberkante y = 0)
	var roof := StaticBody3D.new()
	roof.collision_layer = 1
	roof.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(size, 1.0, size)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = -0.5
	roof.add_child(col)
	_roof_root.add_child(roof)
	_add_box(Vector3(size, 0.4, size), Vector3(0, -0.2, 0), SurfaceMaterial.make(Color(0.42, 0.42, 0.44), SurfaceMaterial.Kind.STONE))
	# Hochhaus darunter
	var height := -STREET_Y
	var facade := SurfaceMaterial.make(Color(0.62, 0.6, 0.56), SurfaceMaterial.Kind.PLASTER)
	_add_box(Vector3(size - 0.2, height, size - 0.2), Vector3(0, -0.4 - height / 2.0, 0), facade)
	# Dachrand: gelb-schwarze Warnstreifen ohne Kollision (man soll ja hinunterfallen können)
	var yellow := _flat_lit(Color(0.95, 0.75, 0.1))
	var dark := _flat_lit(Color(0.12, 0.12, 0.12))
	var stripes := int(size)
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI / 2.0)
		for i in stripes:
			var along := -_half + (i + 0.5) * size / stripes
			var stripe := _add_box(Vector3(size / stripes, 0.06, 0.3), turn * Vector3(along, 0.03, _half - 0.15),
					yellow if i % 2 == 0 else dark)
			stripe.rotation.y = side * PI / 2.0
	# Fenster: Reihen dunkler Scheiben rundherum, einige erleuchtet
	_build_windows(rng)
	# Hubschrauberlandeplatz in der Mitte (nur Farbe)
	var pad := _flat_lit(Color(0.3, 0.32, 0.36))
	var pad_mesh := CylinderMesh.new()
	pad_mesh.top_radius = 2.6
	pad_mesh.bottom_radius = 2.6
	pad_mesh.height = 0.04
	pad_mesh.radial_segments = 24
	var pad_node := MeshInstance3D.new()
	pad_node.mesh = pad_mesh
	pad_node.material_override = pad
	pad_node.position.y = 0.02
	_roof_root.add_child(pad_node)
	var white := _flat_lit(Color(0.92, 0.92, 0.9))
	_add_box(Vector3(0.35, 0.05, 2.4), Vector3(-0.75, 0.04, 0), white)
	_add_box(Vector3(0.35, 0.05, 2.4), Vector3(0.75, 0.04, 0), white)
	_add_box(Vector3(1.2, 0.05, 0.35), Vector3(0, 0.04, 0), white)
	# Hindernisse: Klimageräte schräg vor den Ecken, Lüftungsrohre an den Seiten
	var metal := SurfaceMaterial.make(Color(0.7, 0.72, 0.74), SurfaceMaterial.Kind.STONE)
	var vent := SurfaceMaterial.make(Color(0.5, 0.52, 0.55), SurfaceMaterial.Kind.STONE)
	var diagonal := _half * 0.36
	for corner in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var center := Vector3(corner.x * diagonal, 0.6, corner.y * diagonal)
		_add_obstacle(Vector3(1.6, 1.2, 1.2) if int(corner.x * corner.y) > 0 else Vector3(1.2, 1.2, 1.6), center, metal)
		# Lüftergitter oben drauf
		_add_box(Vector3(0.8, 0.05, 0.8), center + Vector3(0, 0.62, 0), dark)
	for side in [Vector2(0.56, 0), Vector2(-0.56, 0)]:
		_add_obstacle(Vector3(0.7, 1.5, 0.7), Vector3(side.x * _half, 0.75, side.y), vent)
	# Funkmast in einer Ecke (dünn, ohne Kollision) mit rotem Warnlicht
	var corner := Vector3(_half - 0.35, 0, -_half + 0.35)
	var mast := _add_box(Vector3(0.14, 6.0, 0.14), corner + Vector3(0, 3.0, 0), dark)
	mast.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_box(Vector3(0.3, 0.3, 0.3), corner + Vector3(0, 6.1, 0), _flat_lit(Color(2.5, 0.2, 0.15)))


func _build_windows(rng: RandomNumberGenerator) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var quad := QuadMesh.new()
	quad.size = Vector2(1.3, 1.7)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.16, 0.22, 0.32)
	dark.metallic = 0.4
	dark.roughness = 0.25
	var lit := StandardMaterial3D.new()
	lit.albedo_color = Color(1.6, 1.3, 0.7)
	var multis: Array[MultiMesh] = []
	for mat in [dark, lit]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = quad.duplicate()
		(mm.mesh as QuadMesh).material = mat
		multis.append(mm)
	var transforms: Array = [[], []]
	var columns := int(_half * 2.0 / 2.6)
	for side in 4:
		var basis := Basis(Vector3.UP, side * PI / 2.0)
		for row in 26:
			for c in columns:
				var x := -_half + (c + 0.5) * (_half * 2.0 / columns)
				var local := Vector3(x, -2.6 - row * 3.2, _half + 0.01)
				transforms[1 if rng.randf() < 0.18 else 0].append(Transform3D(basis, basis * local))
	for k in 2:
		multis[k].instance_count = transforms[k].size()
		for i in transforms[k].size():
			multis[k].set_instance_transform(i, transforms[k][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = multis[k]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_roof_root.add_child(node)


## Andere Häuser ringsum, alle niedriger: Man sieht tief hinunter.
func _build_city() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1312
	var street := StandardMaterial3D.new()
	street.albedo_color = Color(0.18, 0.18, 0.2)
	_add_box(Vector3(400, 1, 400), Vector3(0, STREET_Y - 0.5, 0), street)
	var tones := [Color(0.55, 0.52, 0.48), Color(0.36, 0.45, 0.58), Color(0.6, 0.38, 0.32), Color(0.42, 0.43, 0.46),
			Color(0.7, 0.64, 0.52)]
	var mats: Array[ShaderMaterial] = []
	for tone: Color in tones:
		mats.append(SurfaceMaterial.make(tone, SurfaceMaterial.Kind.PLASTER))
	for i in 46:
		var angle := TAU * i / 46.0 + rng.randf_range(-0.05, 0.05)
		var distance := rng.randf_range(_half + 14.0, _half + 110.0)
		# Nah: tief unten, damit man die Höhe spürt; weit weg auch ein paar höhere für die Silhouette
		var top := rng.randf_range(-75.0, -30.0) if distance < _half + 50.0 else rng.randf_range(-50.0, 8.0)
		var width := rng.randf_range(8.0, 18.0)
		var depth := rng.randf_range(8.0, 18.0)
		var box := _add_box(Vector3(width, top - STREET_Y, depth), Vector3(cos(angle) * distance, (top + STREET_Y) / 2.0,
				sin(angle) * distance), mats[rng.randi() % mats.size()])
		box.rotation.y = rng.randf() * PI


func _add_box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	_roof_root.add_child(node)
	return node


func _add_obstacle(size: Vector3, center: Vector3, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	body.add_child(node)
	_roof_root.add_child(body)
	_obstacles.append(AABB(center - size / 2.0, size))


func _flat_lit(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	return mat


# --- Figuren: Kissen in der Hand, Zerzaust-Ring unter den Füßen -----------------------------

func _add_held_pillow(id: int) -> void:
	var avatar := _avatars.get_avatar(id)
	if avatar == null:
		return
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 10
	mesh.rings = 5
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NetworkManager.get_player_color(id).lerp(Color.WHITE, 0.55)
	mat.roughness = 0.95
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.scale = Pillows.SIZE
	# In der rechten Faust, schwingt mit dem Arm
	node.position = Vector3(0, -0.62, -0.1)
	node.rotation = Vector3(0, 0, PI / 2.0)
	avatar.character.get_node("Model/ArmR").add_child(node)
	_held[id] = node


func _add_fluff_tag(id: int) -> void:
	var avatar := _avatars.get_avatar(id)
	if avatar == null:
		return
	# Ring flach unter den Füßen; unbeleuchtet, damit die Farbe überall gleich gut zu sehen ist.
	# Das Material wird hier einmal fertig eingestellt, später ändert sich nur die Farbe.
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.62
	mesh.outer_radius = 0.95
	mesh.rings = 24
	mesh.ring_segments = 6
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = fluff_color(0.0)
	var ring := MeshInstance3D.new()
	ring.mesh = mesh
	ring.material_override = mat
	ring.scale = Vector3(1.0, 0.25, 1.0)
	ring.position = Vector3(0, 0.06, 0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	avatar.add_child(ring)
	_fluff_tags[id] = ring


func _update_fluff_tags() -> void:
	for id: int in _fluff_tags:
		var ring: MeshInstance3D = _fluff_tags[id]
		(ring.material_override as StandardMaterial3D).albedo_color = fluff_color(float(_fluff.get(id, 0.0)))
		ring.visible = _alive.has(id)


## Ringfarbe stufenlos: Grün bei 0 %, über Gelb zu Rot bei FLUFF_RED (fliegt beim nächsten Treffer weit).
static func fluff_color(fluff: float) -> Color:
	var f := clampf(fluff / FLUFF_RED, 0.0, 1.0)
	return Color(0.2, 0.9, 0.25).lerp(Color(1.0, 0.85, 0.15), minf(1.0, f * 2.0)).lerp(Color(1.0, 0.2, 0.15), maxf(0.0, f * 2.0 - 1.0))


## Nach einem Wurf ist die Hand kurz leer, dann hat man ein neues Kissen (zum Hauen reicht es
## schon, werfen kann man es erst nach THROW_COOLDOWN wieder).
func _update_held() -> void:
	var now := Time.get_ticks_msec()
	for id: int in _held:
		_held[id].visible = now >= int(_held_back.get(id, 0))


# --- Effekte -----------------------------------------------------------------------

func _build_wind_particles() -> void:
	var p := CPUParticles3D.new()
	p.amount = 90
	p.lifetime = 1.2
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(_half, 2.0, _half)
	p.spread = 4.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 16.0
	p.initial_velocity_max = 22.0
	p.local_coords = false
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.03, 0.03, 0.9)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.95, 0.97, 1.0)
	mesh.material = mat
	p.mesh = mesh
	p.particle_flag_align_y = false
	_effects.add_child(p)
	_wind_particles = p


func _spawn_feathers(pos: Vector3, amount: int) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false # erst am Zielort starten, sonst pufft es am Ursprung (Kartenmitte)
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = 1.4
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.0
	p.gravity = Vector3(0, -1.5, 0)
	p.damping_min = 2.0
	p.damping_max = 3.0
	p.angular_velocity_min = -200.0
	p.angular_velocity_max = 200.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.14, 0.02, 0.06)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.98, 0.97, 0.94)
	mesh.material = mat
	p.mesh = mesh
	_effects.add_child(p)
	p.global_position = pos
	p.emitting = true
	_after(p.lifetime + 0.5, p.queue_free)


## callback nach seconds Sekunden aufrufen – nur solange das Minispiel existiert.
func _after(seconds: float, callback: Callable) -> void:
	var tween := create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(callback)


# --- HUD ---------------------------------------------------------------------------

func _build_hud() -> void:
	_status_label = _make_label(24, Color.WHITE)
	_status_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_status_label.position = Vector2(-300, 12)
	_status_label.custom_minimum_size = Vector2(600, 0)
	_hud.add_child(_status_label)

	_center_label = _make_label(40, Color(1, 0.85, 0.35))
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-450, -150)
	_center_label.custom_minimum_size = Vector2(900, 0)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_center_label)

	_wind_label = _make_label(30, Color(0.75, 0.9, 1.0))
	_wind_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_wind_label.position = Vector2(-300, 60)
	_wind_label.custom_minimum_size = Vector2(600, 0)
	_hud.add_child(_wind_label)

	_cooldown_label = _make_label(24, Color.WHITE)
	_cooldown_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_cooldown_label.position = Vector2(-340, -96)
	_cooldown_label.custom_minimum_size = Vector2(320, 0)
	_cooldown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud.add_child(_cooldown_label)

	_hint_label = _make_label(20, Color(0.9, 0.9, 0.9))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-450, -40)
	_hint_label.custom_minimum_size = Vector2(900, 0)
	_hud.add_child(_hint_label)

	_score_label = _make_label(20, Color(1, 0.92, 0.7))
	_score_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_score_label.position = Vector2(-316, 12)
	_score_label.custom_minimum_size = Vector2(300, 0)
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud.add_child(_score_label)

	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_feed.position = Vector2(16, 48)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)
	_update_scores(_points)


func _update_hud() -> void:
	_status_label.text = "Durchgang %d / %d   ·   %d s   ·   %d übrig" % [
			maxi(1, _round), _durchgaenge, ceili(_time_left), _alive.size()]
	_wind_label.text = _wind_text()
	if not _own_alive():
		_cooldown_label.text = ""
		if _avatars.local_avatar and _state == State.FIGHT:
			_hint_label.text = Keybinds.fill("Du bist raus – du schaust zu ({spectate_prev} / {spectate_next}: wechseln)")
		elif _avatars.local_avatar == null:
			_hint_label.text = "Du schaust zu."
		else:
			_hint_label.text = ""
		return
	var lines: Array[String] = []
	lines.append("Hieb bereit" if _swing_cooldown <= 0.0 else "Hieb …")
	if _throw_cooldown > 0.0:
		var filled := roundi((1.0 - _throw_cooldown / THROW_COOLDOWN) * 10.0)
		lines.append("Kissen  " + "▮".repeat(filled) + "▯".repeat(10 - filled))
	else:
		lines.append("Kissen bereit!")
	_cooldown_label.text = "\n".join(lines)
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_hint_label.text = "Klicken, um zu spielen"
	elif _state == State.PREP:
		_hint_label.text = Keybinds.fill("{primary} zuschlagen  ·  {aim} Kissen werfen  ·  {jump} springen")
	else:
		_hint_label.text = ""


## Ankündigung und Richtung der Böe, aus Sicht der Kamera.
func _wind_text() -> String:
	var storm := has_mutation(STORM)
	if _state != State.FIGHT or _gust_time >= (90.0 if storm else WIND_TIME) or _camera == null:
		return ""
	var arrows := ["↑", "↗", "→", "↘", "↓", "↙", "←", "↖"]
	# Bildschirmrichtung: vorn = von der Kamera weg
	var forward := Vector2(-sin(_camera.yaw), -cos(_camera.yaw))
	var right := Vector2(cos(_camera.yaw), -sin(_camera.yaw))
	var wind := Vector2(_gust_dir.x, _gust_dir.z)
	var screen_angle := atan2(wind.dot(right), wind.dot(forward))
	var arrow: String = arrows[posmod(roundi(screen_angle / (TAU / 8.0)), 8)]
	if storm:
		return ("Der Orkan dreht!  " if _gust_time < 0.0 else "Orkan  ") + arrow
	return ("Windböe kommt!  " if _gust_time < 0.0 else "Windböe!  ") + arrow


func _update_scores(points: Dictionary, gained: Dictionary = {}) -> void:
	if _score_label == null:
		return
	var groups := _groups()
	groups.sort_custom(func(a: int, b: int) -> bool: return int(points.get(a, 0)) > int(points.get(b, 0)))
	var lines: Array[String] = ["Punkte"]
	for group: int in groups:
		var line := "%s  %d" % [_group_name(group), int(points.get(group, 0))]
		if gained.has(group):
			line += "  (+%d)" % int(gained[group])
		lines.append(line)
	_score_label.text = "\n".join(lines)


func _add_feed(text: String) -> void:
	var label := _make_label(20, Color.WHITE)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.text = text
	_feed.add_child(label)
	var tween := label.create_tween()
	tween.tween_interval(4.0)
	tween.tween_property(label, "modulate:a", 0.0, 1.0)
	tween.tween_callback(label.queue_free)


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
