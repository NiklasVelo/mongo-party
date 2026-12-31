extends Minigame
## Sumo-Ring: Alle stehen auf einer runden Eisscholle im Polarmeer und rempeln sich
## gegenseitig ins Wasser. Die Scholle ist rutschig; nach und nach brechen Randstücke
## ab (sie blinken vorher). Wer ins Wasser fällt, ist für den Durchgang raus.
## 3 Durchgänge; Punkte nach Platz wie bei den Scharfschützen. Solo und Team.
##
## Rempeln: Linksklick oder Shift = kurzer Sprint nach vorn (Abklingzeit 1,5 s).
## Der Rempelnde erkennt den Treffer auf seinem Rechner und meldet ihn; der Server prüft
## (Sprint kurz vorher gestartet, Abstand plausibel) und schickt den Stoß an alle –
## die getroffene Figur stößt sich selbst weg (Bewegung ist client-autoritativ).
## Mutation „Schneebälle“: Der Server wirft (_throw_snowball), alle sehen denselben Ball fallen
## (snowballs.gd); wer getroffen wird, meldet es, und der Server verteilt den Stoß wie beim Rempeln.
## Leichtes Schieben ohne Sprint macht jeder Client selbst (weicher Abstand zu anderen).

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const Teams := preload("res://core/teams.gd")
const WaterShader := preload("res://minigames/flieger/water.gdshader")
const IceShader := preload("res://minigames/sumo_ring/ice.gdshader")
const Scenery := preload("res://minigames/sumo_ring/polarnacht.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Snowballs := preload("res://minigames/sumo_ring/snowballs.gd")

## Durchgänge: 3, ab 4 Spielern 2 (siehe setup)
var _durchgaenge := 3
var _music: AudioStreamPlayer
const ROUND_TIME := 75.0
const PREP_TIME := 3.0
const END_TIME := 4.0

## Stille zwischen zwei Wiederholungen der Musik.
const MUSIC_PAUSE := 10.0
## Übergang beim Durchgangswechsel: Ausblenden, dann Stille (zusammen kürzer als PREP_TIME).
const MUSIC_FADE := 1.2
const MUSIC_GAP := 0.8

# Scholle
## Innerer Kern, der nie abbricht.
const CORE_RADIUS := 3.5
const RING_WIDTH := 2.2
## Ungefähre Bogenlänge eines Randstücks.
const PIECE_ARC := 3.2
const ICE_THICKNESS := 0.8
const WATER_Y := -0.45
## Darunter ist man ins Wasser gefallen.
const OUT_Y := -1.0
## Ab dann brechen Stücke ab; bis ROUND_TIME - SHRINK_END_BEFORE ist nur noch der Kern übrig.
const SHRINK_START := 8.0
const SHRINK_END_BEFORE := 12.0
## So lange blinkt ein Stück, bevor es abbricht.
const CRACK_TIME := 1.5

# Bewegung und Rempeln
const ICE_ACCEL := 0.3
const DASH_SPEED := 15.0
const DASH_COOLDOWN := 1.5
## Solange nach dem Start eines Sprints zählt eine Berührung als Rempler.
const DASH_HIT_TIME := 0.3
const HIT_DISTANCE := 1.25
const KNOCK_SPEED := 12.0
const KNOCK_UP := 4.0
## Weicher Mindestabstand zwischen Figuren (Schieben ohne Sprint).
const BODY_DISTANCE := 0.85
## Wer innerhalb dieser Zeit gerempelt hat, bekommt den Stoß ins Wasser zugeschrieben.
const CREDIT_TIME := 4.0

# Mutation „Schneebälle“
const SNOW := "schneebaelle"
## Erster Ball so lange nach dem „Los!“.
const SNOW_START := 2.5
## Bälle pro Sekunde am Anfang: Grundwert und je lebendem Spieler.
const SNOW_RATE := 0.6
const SNOW_RATE_PER_PLAYER := 0.15
## Auf das Wievielfache es bis SNOW_FULL Sekunden ansteigt.
const SNOW_RATE_END := 2.5
const SNOW_FULL := 40.0
## So viele sind höchstens zugleich in der Luft.
const SNOW_MAX := 20
const SNOW_RADIUS := 1.25
const SNOW_RADIUS_BIG := 2.0
const SNOW_BIG_CHANCE := 0.15
## Anteil der Bälle, die in die Nähe eines Spielers zielen; die anderen fallen irgendwohin.
const SNOW_AIMED := 0.5
## Stoß in der Mitte und am Rand der Trefferfläche. Schwächer als ein Rempler (KNOCK_SPEED).
const SNOW_KNOCK := 9.0
const SNOW_KNOCK_EDGE := 6.0
const SNOW_KNOCK_UP := 3.5
## So lange nach einem Treffer trifft einen kein weiterer.
const SNOW_IMMUNE := 0.8
## So viel später (Laufzeit im Netz) oder früher darf ein Treffer gemeldet werden.
const SNOW_LATE := 1.0
const SNOW_EARLY := 0.25

const ICE_TOP := Color(0.74, 0.86, 0.94)
const ICE_TOP2 := Color(0.68, 0.82, 0.92)
const ICE_SIDE := Color(0.3, 0.56, 0.74)
const CRACK_COLOR := Color(1.0, 0.45, 0.35)

enum State { WAITING, PREP, FIGHT, END, DONE }
enum Piece { INTACT, CRACKING, BROKEN }

@onready var _avatars: AvatarSync = $Avatars
@onready var _ice_root: Node3D = $Ice
@onready var _effects: Node3D = $Effects
@onready var _hud: Control = %Hud

var _state := State.WAITING
var _round := 0
var _alive: Array[int] = []
## Gruppe -> Punkte (Gruppe = Spieler-ID solo, Team-Index im Team-Modus)
var _points: Dictionary = {}
var _time_left := 0.0
var _rings := 4

# Scholle: Stücke als StaticBody3D mit Material, Ring-Index und Zustand
var _pieces: Array[StaticBody3D] = []
var _piece_ring: Array[int] = []
var _piece_state: Array[int] = []
var _piece_materials: Array[ShaderMaterial] = []
var _piece_home: Array[Vector3] = []
var _piece_tweens: Dictionary = {} # Stück -> Array[Tween] (Blinken, Wackeln, Versinken)

# Lokal
var _camera: ThirdPersonCamera
var _dash_cooldown := 0.0
var _dash_time := 99.0
var _dash_hit: Dictionary = {}
var _spectate_index := 0
var _scenery: Scenery
var _clock: HudKit.Clock
var _board: HudKit.Board
var _dash_ring: HudKit.Ring
var _gained: Dictionary = {} # Punkte des letzten Durchgangs, stehen kurz hinter der Summe
var _center_label: Label
var _hint_label: Label
var _feed: VBoxContainer

# Nur Server
var _timer := 0.0
var _fight_time := 0.0
var _shrink_timer := 0.0
var _shrink_interval := 1.0
var _cracking: Dictionary = {} # Stück -> Restzeit
var _out_order: Array = []
var _last_dash: Dictionary = {} # Peer-ID -> Zeitpunkt (ms)
var _bumped: Dictionary = {} # Peer-ID -> im laufenden Sprint gerempelte Gegner
var _last_bump: Dictionary = {} # Opfer -> [Rempler, Zeitpunkt ms]
var _snow_wait := 0.0
var _snow_id := 0
var _snow_live: Dictionary = {} # Kennung -> { "pos", "radius", "drift", "lands" (_fight_time), "lands_msec" (Wanduhr), "hit" }
var _last_snow: Dictionary = {} # Getroffener -> _fight_time
var _last_snow_msec: Dictionary = {} # dasselbe nach der Wanduhr (ms)

# Mutation „Schneebälle“ (sonst null)
var _snowballs: Snowballs

# Nur Testbots
var _bot_dash_wait := 1.0


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self)
	_durchgaenge = 2 if p_players.size() >= 4 else 3
	_rings = 3 + ceili(p_players.size() / 3.0)
	_build_scene()
	_build_ice()
	if has_mutation(SNOW):
		_snowballs = Snowballs.new()
		add_child(_snowballs)
		_snowballs.prepare()
		_snowballs.landed.connect(_on_snowball_landed)
	_alive = p_players.duplicate()
	for group in _groups():
		_points[group] = 0
	var spawn := _choose_spawns(p_players)
	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	for id in p_players:
		positions.append(spawn[id][0])
		facings.append(spawn[id][1])
	_avatars.spawn(p_players, positions, facings)
	for id in p_players:
		_avatars.get_avatar(id).accel_factor = ICE_ACCEL
	# Netz-Sync: fremde Figuren beim Spieler vorausrechnen (Standard Extrapolation); Rempler und
	# Rauswurf entscheidet der Server wie bisher
	_avatars.use_remote_motion("sumo_ring")
	var own := _avatars.local_avatar
	if own and own.bot:
		own.bot_brain = _bot_brain
	if not NetworkManager.is_dedicated_server():
		_camera = ThirdPersonCamera.new()
		_camera.collide_with_level = false
		_camera.distance = 8.0
		_camera.pitch = -0.6
		add_child(_camera)
		if own:
			_camera.target = own
			_camera.yaw = own.facing
		elif not p_players.is_empty():
			_camera.target = _avatars.get_avatar(p_players[0])
		_camera.snap_to_target()
		_build_hud()


func start() -> void:
	if can_capture_mouse():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_server():
		_start_round()


func on_player_left(id: int) -> void:
	if _alive.has(id) and _state == State.FIGHT:
		_eliminate(id, Loc.msg("%s hat das Spiel verlassen", [get_player_name(id)]))
	_alive.erase(id)
	rpc_clients(&"_rpc_player_left", id)
	_on_player_left(id)


func force_finish() -> void:
	_finish_game()
	finish_now()


func _process(delta: float) -> void:
	if _state == State.FIGHT:
		_time_left = maxf(0.0, _time_left - delta)
	if _camera:
		_update_camera()
		_update_hud()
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


# --- Server: Ablauf ----------------------------------------------------------------

func _start_round() -> void:
	_round += 1
	_alive.clear()
	for id in players:
		if NetworkManager.players.has(id):
			_alive.append(id)
	_out_order.clear()
	_cracking.clear()
	_last_bump.clear()
	var data := { "round": _round, "spawn": _choose_spawns(_alive), "points": _points.duplicate() }
	_timer = PREP_TIME
	_on_prepare(data)
	rpc_clients(&"_rpc_prepare", data)


## Startplätze am Rand der Scholle, Blick zur Mitte. Teams stehen beieinander.
## Ergebnis: Peer-ID -> [Position, Blickrichtung]
func _choose_spawns(ids: Array[int]) -> Dictionary:
	var result := {}
	var radius := _outer_radius() - 1.6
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
		var pos := Vector3(cos(angle), 0.05, sin(angle)) * Vector3(radius, 1, radius)
		result[order[i]] = [pos, atan2(pos.x, pos.z)]
	return result


func _begin_fight() -> void:
	_timer = ROUND_TIME
	_fight_time = 0.0
	var breakable := 0
	for ring in _piece_ring:
		if ring >= 0:
			breakable += 1
	_shrink_interval = (ROUND_TIME - SHRINK_END_BEFORE - SHRINK_START) / maxf(1.0, breakable)
	_shrink_timer = SHRINK_START
	_snow_wait = SNOW_START
	_snow_live.clear()
	_last_snow.clear()
	_last_snow_msec.clear()
	_on_fight()
	rpc_clients(&"_rpc_fight")


func _server_fight_tick(delta: float) -> void:
	_fight_time += delta
	# Ins Wasser gefallen?
	var out_before := _out_order.size()
	for id in _alive.duplicate():
		var avatar := _avatars.get_avatar(id)
		if avatar and avatar.global_position.y < OUT_Y:
			_eliminate(id, "")
	_share_place(out_before)
	# Randstücke abbrechen lassen, immer vom äußersten noch intakten Ring
	_shrink_timer -= delta
	if _shrink_timer <= 0.0:
		_shrink_timer = _shrink_interval
		var index := _pick_piece_to_crack()
		if index >= 0:
			_cracking[index] = CRACK_TIME
			_on_crack(index)
			rpc_clients(&"_rpc_crack", index)
	for index: int in _cracking.keys():
		_cracking[index] -= delta
		if _cracking[index] <= 0.0:
			_cracking.erase(index)
			_on_break(index)
			rpc_clients(&"_rpc_break", index)
	if _snowballs:
		_server_snow_tick(delta)
	if _alive_groups().size() <= 1 and players.size() > 1:
		_timer = minf(_timer, 1.0)
	elif _alive.is_empty():
		_timer = minf(_timer, 1.0)


func _pick_piece_to_crack() -> int:
	var outer := -1
	for i in _pieces.size():
		if _piece_ring[i] >= 0 and _piece_state[i] == Piece.INTACT:
			outer = maxi(outer, _piece_ring[i])
	if outer < 0:
		return -1
	var candidates: Array[int] = []
	for i in _pieces.size():
		if _piece_ring[i] == outer and _piece_state[i] == Piece.INTACT:
			candidates.append(i)
	return candidates.pick_random()


## Rempler meldet: Sprint gestartet (für die Prüfung der Treffer).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_dash() -> void:
	# Abklingzeit auch hier prüfen (etwas großzügiger wegen schwankender Laufzeiten)
	if is_server() and NetworkManager.allow_request(get_sender_id(), "dash", int((DASH_COOLDOWN - 0.5) * 1000.0)):
		_last_dash[get_sender_id()] = Time.get_ticks_msec()
		_bumped.erase(get_sender_id())


## Rempler meldet einen Treffer.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_bump(victim: int, dir: Vector3) -> void:
	if not is_server() or _state != State.FIGHT:
		return
	var attacker := get_sender_id()
	if not _alive.has(attacker) or not _alive.has(victim) or attacker == victim:
		return
	if Time.get_ticks_msec() - int(_last_dash.get(attacker, -100000)) > 700:
		return
	var a := _avatars.get_avatar(attacker)
	var v := _avatars.get_avatar(victim)
	if a == null or v == null or a.global_position.distance_to(v.global_position) > 4.0:
		return
	dir.y = 0.0
	if not dir.is_finite() or dir.length() < 0.1:
		return
	# Jeder Gegner höchstens einmal pro Sprint
	var bumped: Array = _bumped.get_or_add(attacker, [])
	if bumped.has(victim):
		return
	bumped.append(victim)
	_last_bump[victim] = [attacker, Time.get_ticks_msec()]
	var impulse := dir.normalized() * KNOCK_SPEED + Vector3.UP * KNOCK_UP
	_on_bonk(victim, impulse)
	rpc_clients(&"_rpc_bonk", victim, impulse)


# --- Server: Schneebälle -------------------------------------------------------------

func _server_snow_tick(delta: float) -> void:
	for id: int in _snow_live.keys():
		if _fight_time > _snow_live[id]["lands"] + SNOW_LATE:
			_snow_live.erase(id)
	_snow_wait -= delta
	# Steht der Sieger fest, fällt nichts mehr
	if _snow_wait > 0.0 or _snowballs.active.size() >= SNOW_MAX or _is_decided():
		return
	_snow_wait = randf_range(0.6, 1.4) / _snow_rate()
	var spot := Vector2.from_angle(randf() * TAU) * sqrt(randf()) * _safe_radius()
	if randf() < SNOW_AIMED and not _alive.is_empty():
		var avatar := _avatars.get_avatar(_alive.pick_random())
		if avatar:
			spot = Vector2(avatar.global_position.x, avatar.global_position.z) + Vector2.from_angle(randf() * TAU) * randf() * 1.5
			spot = spot.limit_length(_safe_radius())
	_throw_snowball(Vector3(spot.x, 0, spot.y), SNOW_RADIUS_BIG if randf() < SNOW_BIG_CHANCE else SNOW_RADIUS,
			Vector3(1, 0, 0).rotated(Vector3.UP, randf() * TAU) * randf_range(2.0, 6.0))


## Bälle pro Sekunde: mehr bei mehr Spielern, und im Lauf des Durchgangs immer mehr.
func _snow_rate() -> float:
	return (SNOW_RATE + SNOW_RATE_PER_PLAYER * _alive.size()) * lerpf(1.0, SNOW_RATE_END, clampf(_fight_time / SNOW_FULL, 0.0, 1.0))


func _is_decided() -> bool:
	return _alive.is_empty() or (_alive_groups().size() <= 1 and players.size() > 1)


## drift: so weit seitlich versetzt fängt der Ball oben an.
func _throw_snowball(pos: Vector3, radius: float, drift: Vector3) -> void:
	_snow_id += 1
	_snow_live[_snow_id] = { "pos": pos, "radius": radius, "drift": drift,
			"lands": _fight_time + Snowballs.FALL_TIME,
			"lands_msec": Time.get_ticks_msec() + int(Snowballs.FALL_TIME * 1000.0), "hit": [] }
	_on_snowball(_snow_id, pos, radius, drift)
	rpc_clients(&"_rpc_snowball", _snow_id, pos, radius, drift)


## Wer unter einem Schneeball stand, meldet es selbst (wie beim Rempeln: Seine Figur steht nur bei
## ihm genau da, wo er sie sieht). offset: wo er stand, von der Mitte des Einschlags aus.
## „Zu früh“ und der Schutz nach einem Treffer gelten nur, wenn auch die Wanduhr das sagt: Hängt der Server, verwirft Godot alles
## über 8 Physikschritte (0,13 s) und _fight_time geht nach, während der Ball bei den Spielern weiterfällt.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_snow_hit(ball_id: int, offset: Vector3) -> void:
	if not is_server() or _state != State.FIGHT or not _snow_live.has(ball_id) or _is_decided():
		return
	var victim := get_sender_id()
	var ball: Dictionary = _snow_live[ball_id]
	var now := Time.get_ticks_msec()
	if not _alive.has(victim) or ball["hit"].has(victim) or _fight_time > ball["lands"] + SNOW_LATE \
			or (_fight_time < ball["lands"] - SNOW_EARLY and now < int(ball["lands_msec"]) - int(SNOW_EARLY * 1000.0)):
		return
	var avatar := _avatars.get_avatar(victim)
	offset.y = 0.0
	if avatar == null or not offset.is_finite() or offset.length() > ball["radius"] + 0.01 \
			or avatar.global_position.distance_to(ball["pos"]) > 5.0:
		return
	ball["hit"].append(victim)
	if _fight_time - float(_last_snow.get(victim, -100.0)) < SNOW_IMMUNE \
			and now - int(_last_snow_msec.get(victim, now)) < int(SNOW_IMMUNE * 1000.0):
		return
	_last_snow[victim] = _fight_time
	_last_snow_msec[victim] = now
	# Genau in der Mitte: dorthin, wohin der Ball flog
	var dir := offset if offset.length() > 0.1 else -(ball["drift"] as Vector3)
	var impulse := dir.normalized() * lerpf(SNOW_KNOCK, SNOW_KNOCK_EDGE, offset.length() / ball["radius"]) + Vector3.UP * SNOW_KNOCK_UP
	_on_bonk(victim, impulse)
	rpc_clients(&"_rpc_bonk", victim, impulse)


## Wer im selben Augenblick ausscheidet, teilt sich den Platz: Einträge ab from zu einem zusammenlegen.
func _share_place(from: int) -> void:
	var same: Array = []
	for groups: Array in _out_order.slice(from):
		same.append_array(groups)
	if same.size() > 1:
		_out_order.resize(from)
		_out_order.append(same)


func _eliminate(victim: int, cause: Variant) -> void:
	var group := _group_of(victim)
	_alive.erase(victim)
	var pusher := -1
	if _last_bump.has(victim) and Time.get_ticks_msec() - int(_last_bump[victim][1]) < CREDIT_TIME * 1000.0:
		pusher = _last_bump[victim][0]
	elif Loc.german(cause) == "" and _snowballs and _fight_time - float(_last_snow.get(victim, -100.0)) < CREDIT_TIME:
		cause = Loc.msg("%s wurde vom Schneeball erwischt", [get_player_name(victim)])
	NetworkManager.log_info("Sumo-Ring: %s ist raus (%s)" % [get_player_name(victim),
			Loc.german(cause) if Loc.german(cause) != "" else "gestoßen von %s" % get_player_name(pusher) if pusher >= 0 else "abgerutscht"])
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
	NetworkManager.log_info("Sumo-Ring: Durchgang %d – Punkte %s" % [_round, str(gained)])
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
	_on_game_over(text, best)
	rpc_clients(&"_rpc_game_over", text, best)
	finish_after(ranking)


# --- Ereignisse (Server ruft direkt auf, Clients per RPC) -----------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_prepare(data: Dictionary) -> void:
	_on_prepare(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_fight() -> void:
	_on_fight()


@rpc("authority", "call_remote", "reliable")
func _rpc_crack(index: int) -> void:
	_on_crack(index)


@rpc("authority", "call_remote", "reliable")
func _rpc_break(index: int) -> void:
	_on_break(index)


@rpc("authority", "call_remote", "reliable")
func _rpc_bonk(victim: int, impulse: Vector3) -> void:
	_on_bonk(victim, impulse)


@rpc("authority", "call_remote", "reliable")
func _rpc_snowball(id: int, pos: Vector3, radius: float, drift: Vector3) -> void:
	_on_snowball(id, pos, radius, drift)


@rpc("authority", "call_remote", "reliable")
func _rpc_out(victim: int, pusher: int, cause: Variant) -> void:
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
func _rpc_game_over(text: Variant, winners: Array) -> void:
	_on_game_over(text, winners)


## Musik von vorn, in jedem Durchgang neu. Läuft noch welche, blendet sie erst aus, dann
## kurz Stille, dann der Neustart.
func _restart_music() -> void:
	if _music == null:
		_start_music()
		return
	MinigameMusic.fade_out(_music, MUSIC_FADE)
	_music = null
	_after(MUSIC_FADE + MUSIC_GAP, _start_music)


func _start_music() -> void:
	_music = MinigameMusic.play(self, MinigameMusic.SUMO, 5.4, MUSIC_PAUSE) # 5,4 dB leiser abgemischt als die Rennmusik


func _on_prepare(data: Dictionary) -> void:
	_restart_music()
	_state = State.PREP
	_round = data["round"]
	_reset_ice()
	_clear_snowballs()
	var spawn: Dictionary = data["spawn"]
	_alive.clear()
	for id: int in spawn:
		_alive.append(id)
		var avatar := _avatars.get_avatar(id)
		if avatar == null:
			continue
		avatar.visible = true
		avatar.forced_anim = ""
		avatar.controls_enabled = false
		if avatar.is_local:
			avatar.teleport(spawn[id][0], spawn[id][1])
			if _camera:
				_camera.yaw = spawn[id][1]
				_camera.target = avatar
				_camera.snap_to_target()
	_dash_cooldown = 0.0
	_dash_time = 99.0
	_bot_dash_wait = randf_range(0.5, 1.5)
	_time_left = ROUND_TIME
	if _center_label:
		_center_label.text = tr("Durchgang %d / %d") % [_round, _durchgaenge]
		_update_scores(data.get("points", _points))


func _on_fight() -> void:
	_state = State.FIGHT
	_time_left = ROUND_TIME
	var own := _avatars.local_avatar
	if own and _alive.has(own.player_id):
		own.controls_enabled = true
	if _center_label:
		_center_label.text = "Los!"
		_after(1.0, func() -> void:
			if _state == State.FIGHT and _center_label.text == "Los!":
				_center_label.text = "")


func _on_crack(index: int) -> void:
	if _piece_state[index] != Piece.INTACT:
		return
	_piece_state[index] = Piece.CRACKING
	Sfx.play_at("eis_knackt", _piece_home[index], -4.0, 10.0)
	var mat := _piece_materials[index]
	_stop_piece_tweens(index)
	var tween := create_tween().set_loops(int(CRACK_TIME / 0.3))
	tween.tween_property(mat, "shader_parameter/tint", CRACK_COLOR, 0.15)
	tween.tween_property(mat, "shader_parameter/tint", Color.WHITE, 0.15)
	var body := _pieces[index]
	var shake := create_tween().set_loops(int(CRACK_TIME / 0.1))
	shake.tween_property(body, "position", _piece_home[index] + Vector3(0.05, 0, 0.04), 0.05)
	shake.tween_property(body, "position", _piece_home[index] + Vector3(-0.05, 0, -0.04), 0.05)
	_piece_tweens[index] = [tween, shake]


func _stop_piece_tweens(index: int) -> void:
	for t: Tween in _piece_tweens.get(index, []):
		if t.is_valid():
			t.kill()
	_piece_tweens.erase(index)


func _on_break(index: int) -> void:
	if _piece_state[index] == Piece.BROKEN:
		return
	_piece_state[index] = Piece.BROKEN
	Sfx.play_at("eis_bricht", _piece_home[index], -5.0, 10.0)
	var body := _pieces[index]
	_stop_piece_tweens(index)
	body.collision_layer = 0
	_piece_materials[index].set_shader_parameter("tint", Color(0.85, 0.9, 1.0))
	# Stück kippt nach außen weg und versinkt
	var out := _piece_home[index]
	out.y = 0.0
	var tilt_axis := Vector3.UP.cross(out.normalized()) if out.length() > 0.1 else Vector3.RIGHT
	var tween := create_tween().set_parallel()
	tween.tween_property(body, "position", _piece_home[index] + out.normalized() * 1.5 + Vector3(0, -3.0, 0), 2.0) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(body, "quaternion", Quaternion(tilt_axis, 0.6), 2.0)
	tween.chain().tween_callback(body.hide)
	_piece_tweens[index] = [tween]
	if _camera:
		_spawn_splash(body.global_position + out.normalized() * 0.5, 14)


func _on_bonk(victim: int, impulse: Vector3) -> void:
	var avatar := _avatars.get_avatar(victim)
	if avatar == null:
		return
	if avatar.is_local and _alive.has(victim):
		avatar.knockback(impulse)
	Sfx.play_at("rempler", avatar.global_position, -3.0, 12.0)
	if _camera:
		_spawn_bonk(avatar.global_position + Vector3(0, 1.0, 0))


func _on_out(victim: int, pusher: int, cause: Variant) -> void:
	var avatar := _avatars.get_avatar(victim)
	if avatar:
		avatar.controls_enabled = false
		avatar.forced_anim = "fall"
		if _camera:
			_scenery.cheer(3.0)
			_spawn_splash(Vector3(avatar.global_position.x, WATER_Y, avatar.global_position.z), 30)
			Sfx.play_at("platsch", avatar.global_position, 0.0, 14.0)
	if _feed == null:
		return
	if Loc.render(cause) != "":
		_add_feed(Loc.render(cause))
	elif pusher >= 0:
		_add_feed("%s  →  %s" % [get_player_name(pusher), get_player_name(victim)])
	else:
		_add_feed(tr("%s ist abgerutscht") % get_player_name(victim))
	if victim == local_id():
		_center_label.text = "Platsch! Du bist im Wasser."
		_after(2.0, func() -> void:
			if _center_label.text.begins_with("Platsch"): # noloc
				_center_label.text = "")
	elif pusher == local_id():
		var pushed := tr("Rausgeschubst: %s!") % get_player_name(victim)
		_center_label.text = pushed
		_after(1.5, func() -> void:
			if _center_label.text == pushed:
				_center_label.text = "")


func _on_round_end(result: Dictionary) -> void:
	_state = State.END
	_clear_snowballs()
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
	_points = result["points"]
	var winners: Array = result["winners"]
	for id in _alive:
		var avatar := _avatars.get_avatar(id)
		if avatar and winners.has(_group_of(id)):
			avatar.forced_anim = "cheer"
	_scenery.cheer(END_TIME)
	if _center_label == null:
		return
	var names: Array = winners.map(func(g: int) -> String: return Loc.render(group_label(g)))
	if names.is_empty():
		_center_label.text = tr("Durchgang %d: alle im Wasser!") % result["round"]
	elif names.size() == 1:
		_center_label.text = tr("%s gewinnt Durchgang %d!") % [names[0], result["round"]]
	else:
		_center_label.text = tr("Zeit um! Unentschieden zwischen %s") % ", ".join(names)
	_update_scores(result["points"], result["gained"])


func _on_snowball(id: int, pos: Vector3, radius: float, drift: Vector3) -> void:
	if _snowballs and _state == State.FIGHT:
		_snowballs.add(id, pos, radius, drift)


## Auf jedem Rechner: Ein Ball schlägt ein. Jeder prüft nur die eigene Figur.
func _on_snowball_landed(id: int, pos: Vector3, radius: float) -> void:
	if _camera:
		if _ice_at(pos):
			Sfx.play_at("landung", pos, -4.0, 8.0, 0.1, 0.8)
		else:
			Sfx.play_at("platsch", pos, -10.0, 8.0)
	if _state != State.FIGHT or not _own_alive():
		return
	var own := _avatars.local_avatar
	var offset := own.global_position - pos
	offset.y = 0.0
	if own.global_position.y > OUT_Y and offset.length() <= radius:
		rpc_server(&"_rpc_snow_hit", id, offset)


func _clear_snowballs() -> void:
	_snow_live.clear()
	if _snowballs:
		_snowballs.clear()


func _on_player_left(id: int) -> void:
	_avatars.remove(id)


func _on_game_over(text: Variant, winners: Array) -> void:
	_state = State.DONE
	_scenery.cheer(8.0)
	_clear_snowballs()
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
		avatar.forced_anim = "cheer" if winners.has(avatar.player_id) else "idle"
	if _center_label:
		_center_label.text = Loc.render(text)


# --- Lokal: Rempeln, Schieben, Kamera ----------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or GameManager.local_menu_open:
		return
	if event.is_action_pressed("primary") or event.is_action_pressed("dash"):
		_try_dash()


func _own_alive() -> bool:
	var own := _avatars.local_avatar
	return own != null and _alive.has(own.player_id)


func _try_dash() -> void:
	var own := _avatars.local_avatar
	if own == null or _state != State.FIGHT or not _own_alive() or _dash_cooldown > 0.0 \
			or not own.is_on_floor():
		return
	_dash_cooldown = DASH_COOLDOWN
	_dash_time = 0.0
	_dash_hit.clear()
	Sfx.play("sprint", -12.0, 0.05, self)
	var forward := Vector3(-sin(own.facing), 0, -cos(own.facing))
	own.knockback(forward * DASH_SPEED)
	rpc_server(&"_rpc_dash")


func _local_tick(delta: float) -> void:
	var own := _avatars.local_avatar
	_dash_cooldown = maxf(0.0, _dash_cooldown - delta)
	_dash_time += delta
	if own == null or not _alive.has(own.player_id) or _state != State.FIGHT:
		return
	if own.bot:
		_bot_tick(delta)
	var pos := own.global_position
	for id in _alive:
		if id == own.player_id:
			continue
		var other := _avatars.get_avatar(id)
		if other == null:
			continue
		var offset := pos - other.global_position
		offset.y = 0.0
		var distance := offset.length()
		# Rempler: während des Sprints Berührung = Treffer (einmal pro Gegner)
		if _dash_time < DASH_HIT_TIME and distance < HIT_DISTANCE and not _dash_hit.has(id):
			if is_team_mode() and get_team_of(id) == get_team_of(own.player_id):
				continue
			_dash_hit[id] = true
			var dir := -offset.normalized() if distance > 0.05 else Vector3(-sin(own.facing), 0, -cos(own.facing))
			# Leichter Rückstoß für den Rempelnden
			own.velocity = Vector3(own.velocity.x * 0.25, own.velocity.y, own.velocity.z * 0.25)
			rpc_server(&"_rpc_bump", id, dir)
			continue
		# Weicher Abstand: wer in jemanden hineinläuft, wird ein Stück zurückgeschoben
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
	var target := _avatars.get_avatar(_alive[posmod(_spectate_index, _alive.size())])
	show_spectating(_alive[posmod(_spectate_index, _alive.size())])
	if target and _camera.target != target:
		_camera.target = target
		if own == null or own.global_position.y < OUT_Y - 6.0:
			_camera.snap_to_target()


# --- Testbots ----------------------------------------------------------------------

## Läuft auf den nächsten Gegner zu, bleibt aber auf der Scholle.
func _bot_brain(pos: Vector3) -> Vector2:
	var safe := _safe_radius() - 1.2
	var flat := Vector2(pos.x, pos.z)
	if _snowballs:
		# Jedem zweiten Schneeball ausweichen
		for id: int in _snowballs.active:
			var ball: Dictionary = _snowballs.active[id]
			var away := flat - Vector2(ball["pos"].x, ball["pos"].z)
			if id % 2 == 0 and away.length() < ball["radius"] + 0.3:
				return (away - flat * 0.2).normalized()
	if flat.length() > safe:
		return -flat.normalized()
	var target := _bot_target(pos)
	if target == null:
		return -flat.normalized() if flat.length() > 1.0 else Vector2.ZERO
	var to := Vector2(target.global_position.x - pos.x, target.global_position.z - pos.z)
	# Leicht von außen anlaufen, damit der Gegner nach außen fliegt
	var outward := Vector2(target.global_position.x, target.global_position.z).normalized()
	return (to.normalized() + outward * 0.35).normalized()


func _bot_target(pos: Vector3) -> PlayerAvatar:
	var own := _avatars.local_avatar
	var best: PlayerAvatar = null
	var best_distance := INF
	for id in _alive:
		if id == own.player_id or (is_team_mode() and get_team_of(id) == get_team_of(own.player_id)):
			continue
		var other := _avatars.get_avatar(id)
		if other and other.global_position.distance_to(pos) < best_distance:
			best_distance = other.global_position.distance_to(pos)
			best = other
	return best


func _bot_tick(delta: float) -> void:
	_bot_dash_wait -= delta
	var own := _avatars.local_avatar
	var target := _bot_target(own.global_position)
	if target == null or _bot_dash_wait > 0.0:
		return
	var to := target.global_position - own.global_position
	to.y = 0.0
	var forward := Vector3(-sin(own.facing), 0, -cos(own.facing))
	if to.length() < 3.2 and forward.angle_to(to) < 0.5:
		_bot_dash_wait = randf_range(0.3, 1.2)
		_try_dash()


# --- Scholle -----------------------------------------------------------------------

func _outer_radius() -> float:
	return CORE_RADIUS + _rings * RING_WIDTH


## Ist hier noch Eis?
func _ice_at(pos: Vector3) -> bool:
	var flat := Vector3(pos.x, 0, pos.z)
	if flat.length() <= CORE_RADIUS:
		return true
	var ring := int((flat.length() - CORE_RADIUS) / RING_WIDTH)
	var best := -1
	for i in _pieces.size():
		if _piece_ring[i] == ring and (best < 0 or _piece_home[i].distance_squared_to(flat) < _piece_home[best].distance_squared_to(flat)):
			best = i
	return best >= 0 and _piece_state[best] != Piece.BROKEN


## Radius, bis zu dem die Scholle noch sicher steht (äußerster intakter Ring).
func _safe_radius() -> float:
	var outer := -1
	for i in _pieces.size():
		if _piece_ring[i] >= 0 and _piece_state[i] == Piece.INTACT:
			outer = maxi(outer, _piece_ring[i])
	return CORE_RADIUS + (outer + 1) * RING_WIDTH


func _build_ice() -> void:
	# Kern (Ring -1, bricht nie)
	_add_piece(_sector_mesh(0.0, CORE_RADIUS, 0.0, TAU, 20), -1, Vector3.ZERO)
	for ring in _rings:
		var inner := CORE_RADIUS + ring * RING_WIDTH
		var outer := inner + RING_WIDTH
		var count := maxi(6, roundi(TAU * (inner + outer) / 2.0 / PIECE_ARC))
		var offset := ring * 0.37 # Fugen der Ringe gegeneinander versetzt
		for i in count:
			var a0 := offset + TAU * i / count
			var a1 := offset + TAU * (i + 1) / count
			var mid := (a0 + a1) / 2.0
			var center := Vector3(cos(mid), 0, sin(mid)) * (inner + outer) / 2.0
			_add_piece(_sector_mesh(inner + 0.06, outer - 0.06, a0 + 0.012, a1 - 0.012, 3, center),
					ring, center)


## Ringstück (oder Scheibe bei inner = 0) als flach schattiertes Prisma.
## Eckpunkte relativ zu center.
func _sector_mesh(inner: float, outer: float, a0: float, a1: float, steps: int,
		center := Vector3.ZERO) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points := PackedVector3Array()
	var top := 0.0
	var bottom := -ICE_THICKNESS
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2(inner, a0))
	var top_color := ICE_TOP if rng.randf() < 0.5 else ICE_TOP2
	for s in steps:
		var t0 := lerpf(a0, a1, float(s) / steps)
		var t1 := lerpf(a0, a1, float(s + 1) / steps)
		var o0 := Vector3(cos(t0), 0, sin(t0)) * outer - center
		var o1 := Vector3(cos(t1), 0, sin(t1)) * outer - center
		var i0 := Vector3(cos(t0), 0, sin(t0)) * inner - center
		var i1 := Vector3(cos(t1), 0, sin(t1)) * inner - center
		var up := Vector3(0, top, 0)
		var down := Vector3(0, bottom, 0)
		# Oberseite (Godot: Vorderseite = im Uhrzeigersinn gesehen)
		_tri(st, top_color, i0 + up, o0 + up, o1 + up)
		if inner > 0.0:
			_tri(st, top_color, i0 + up, o1 + up, i1 + up)
		# Außenkante
		_tri(st, ICE_SIDE, o0 + up, o1 + down, o1 + up)
		_tri(st, ICE_SIDE, o0 + up, o0 + down, o1 + down)
		for p in [o0 + up, o1 + up, o0 + down, o1 + down, i0 + up, i1 + up, i0 + down, i1 + down]:
			points.append(p)
	if inner > 0.0:
		# Seitenflächen an den Fugen
		for a: float in [a0, a1]:
			var o := Vector3(cos(a), 0, sin(a)) * outer - center
			var i := Vector3(cos(a), 0, sin(a)) * inner - center
			var it := i + Vector3(0, top, 0)
			var ot := o + Vector3(0, top, 0)
			var ob := o + Vector3(0, bottom, 0)
			var ib := i + Vector3(0, bottom, 0)
			if a == a0:
				_tri(st, ICE_SIDE, it, ob, ot)
				_tri(st, ICE_SIDE, it, ib, ob)
			else:
				_tri(st, ICE_SIDE, it, ot, ob)
				_tri(st, ICE_SIDE, it, ob, ib)
	st.generate_normals()
	return [st.commit(), points]


func _tri(st: SurfaceTool, color: Color, a: Vector3, b: Vector3, c: Vector3) -> void:
	for v in [a, b, c]:
		st.set_color(color)
		st.add_vertex(v)


func _add_piece(mesh_and_points: Array, ring: int, center: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	var instance := MeshInstance3D.new()
	instance.mesh = mesh_and_points[0]
	var mat := ShaderMaterial.new()
	mat.shader = IceShader
	mat.set_shader_parameter("tint", Color.WHITE)
	mat.set_shader_parameter("mark", CORE_RADIUS if ring < 0 else 0.0)
	instance.material_override = mat
	body.add_child(instance)
	var shape := ConvexPolygonShape3D.new()
	shape.points = mesh_and_points[1]
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	_ice_root.add_child(body)
	_pieces.append(body)
	_piece_ring.append(ring)
	_piece_state.append(Piece.INTACT)
	_piece_materials.append(mat)
	_piece_home.append(center)


func _reset_ice() -> void:
	for i in _pieces.size():
		var body := _pieces[i]
		_stop_piece_tweens(i)
		body.position = _piece_home[i]
		body.quaternion = Quaternion.IDENTITY
		body.visible = true
		body.collision_layer = 1
		_piece_state[i] = Piece.INTACT
		_piece_materials[i].set_shader_parameter("tint", Color.WHITE)


# --- Umgebung und Effekte ----------------------------------------------------------

func _build_scene() -> void:
	# Polarmeer
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(240, 240)
	plane.subdivide_width = 90
	plane.subdivide_depth = 90
	water.mesh = plane
	water.position.y = WATER_Y
	var mat := ShaderMaterial.new()
	mat.shader = WaterShader
	mat.set_shader_parameter("wave_scale", 7.0)
	mat.set_shader_parameter("wave_height", 0.12)
	mat.set_shader_parameter("wave_speed", 1.2)
	mat.set_shader_parameter("deep_color", Color(0.03, 0.13, 0.27))
	mat.set_shader_parameter("shallow_color", Color(0.08, 0.32, 0.46))
	water.material_override = mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	_scenery = Scenery.new()
	add_child(_scenery)
	_scenery.build(CORE_RADIUS + _rings * RING_WIDTH)
	# Leichter Schneefall
	if not NetworkManager.is_dedicated_server():
		var snow := CPUParticles3D.new()
		snow.amount = 300
		snow.lifetime = 6.0
		snow.preprocess = 6.0
		snow.position = Vector3(0, 14, 0)
		snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		snow.emission_box_extents = Vector3(30, 1, 30)
		snow.direction = Vector3(0.2, -1, 0.1)
		snow.spread = 10.0
		snow.gravity = Vector3.ZERO
		snow.initial_velocity_min = 2.0
		snow.initial_velocity_max = 3.0
		var flake := QuadMesh.new()
		flake.size = Vector2(0.08, 0.08)
		var flake_mat := StandardMaterial3D.new()
		flake_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flake_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		flake_mat.albedo_color = Color(1, 1, 1, 0.9)
		flake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		flake.material = flake_mat
		snow.mesh = flake
		add_child(snow)


func _spawn_splash(pos: Vector3, amount: int) -> void:
	_burst(pos, amount, Color(0.85, 0.95, 1.0), Vector3.UP, 40.0, 3.0, 6.0, 0.22, 0.9)


func _spawn_bonk(pos: Vector3) -> void:
	_burst(pos, 14, Color(1.0, 0.9, 0.4), Vector3.UP, 180.0, 3.0, 6.0, 0.14, 0.5)


func _burst(pos: Vector3, amount: int, color: Color, direction: Vector3, spread: float,
		speed_min: float, speed_max: float, size: float, lifetime: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false # erst am Zielort starten, sonst pufft es am Ursprung (Kartenmitte)
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = lifetime
	p.direction = direction
	p.spread = spread
	p.initial_velocity_min = speed_min
	p.initial_velocity_max = speed_max
	p.gravity = Vector3(0, -14, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mesh.material = mat
	p.mesh = mesh
	_effects.add_child(p)
	p.global_position = pos
	p.emitting = true
	_after(lifetime + 0.5, p.queue_free)


## callback nach seconds Sekunden aufrufen – nur solange das Minispiel existiert.
func _after(seconds: float, callback: Callable) -> void:
	var tween := create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(callback)


# --- HUD ---------------------------------------------------------------------------

func _build_hud() -> void:
	var kit := HudKit.make(self)
	_clock = kit.add(HudKit.Clock.new("Durchgang"), HudKit.TOP_LEFT)
	_clock.size.x = 200.0
	_board = kit.add(HudKit.Board.new(), HudKit.TOP_RIGHT)
	_board.title = "Punkte"
	_board.width = 250.0
	_board.row_height = 28.0
	_board.max_height = 420.0
	_dash_ring = kit.add(HudKit.Ring.new(&"bolt", &"dash", Color(0.45, 0.9, 1.0)), HudKit.BOTTOM_RIGHT)

	_center_label = _make_label(40, Color(1, 0.85, 0.35))
	PartyTheme.make_title(_center_label, 44)
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-450, -150)
	_center_label.custom_minimum_size = Vector2(900, 0)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_center_label)

	_hint_label = _make_label(20, Color(0.9, 0.9, 0.9))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-450, -40)
	_hint_label.custom_minimum_size = Vector2(900, 0)
	_hud.add_child(_hint_label)

	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_feed.position = Vector2(16, 136) # unter der Uhr
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)
	_update_scores(_points)


func _update_hud() -> void:
	_clock.set_time(_time_left)
	_clock.set_caption(tr("Durchgang %d/%d  ·  noch %d") % [maxi(1, _round), _durchgaenge, _alive.size()])
	_dash_ring.visible = _own_alive()
	_refresh_board()
	if not _own_alive():
		if _avatars.local_avatar and _state == State.FIGHT:
			_hint_label.text = Keybinds.fill(tr("Du bist raus – du schaust zu ({spectate_prev} / {spectate_next}: wechseln)"))
		elif _avatars.local_avatar == null:
			_hint_label.text = "Du schaust zu."
		else:
			_hint_label.text = ""
		return
	_dash_ring.set_cooldown(_dash_cooldown, DASH_COOLDOWN)
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_hint_label.text = "Klicken, um zu spielen"
	elif _state == State.PREP:
		_hint_label.text = Keybinds.fill(tr("{move} rutschen  ·  {primary} / {dash} rempeln  ·  {jump} springen"))
	else:
		_hint_label.text = ""


func _update_scores(points: Dictionary, gained: Dictionary = {}) -> void:
	_points = points
	_gained = gained
	if _board:
		_refresh_board()


## Punktetafel: je Spieler bzw. Team eine Zeile. Wer im Wasser ist, bekommt ein Kreuz.
func _refresh_board() -> void:
	var groups := _groups()
	groups.sort_custom(func(a: int, b: int) -> bool: return int(_points.get(a, 0)) > int(_points.get(b, 0)))
	var alive := _alive_groups()
	var rows: Array = []
	for group: int in groups:
		var points := int(_points.get(group, 0))
		var color := Teams.team_color(group) if is_team_mode() else NetworkManager.get_player_color(group)
		rows.append({ "id": group, "name": Loc.render(group_label(group)), "color": color, "own": group == _group_of(local_id()),
				"value": "%d  +%d" % [points, _gained[group]] if _gained.has(group) else str(points),
				"out": _state == State.FIGHT and not alive.has(group) })
	_board.set_rows(rows)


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
	label.add_theme_color_override("font_outline_color", PartyTheme.INK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
