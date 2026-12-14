extends Minigame
## U-Boot im Dunkeln: Jeder steuert ein kleines U-Boot (die eigene Figur sitzt in der Glaskuppel) durch
## ein stockdunkles Becken mit Felsen. Sehen kann man fast nichts: Der eigene Scheinwerfer reicht ein
## paar Meter. Ein Sonar-Ping schickt eine Welle hinaus; was sie trifft (Felsen, fremde Boote), leuchtet
## kurz als Echo auf und piept aus seiner Richtung. Aber jeder Ping verrät auch die eigene Position:
## Alle sehen die Welle und das Boot, von dem sie ausgeht, und hören den Ping aus dieser Richtung.
## Torpedos laufen geradeaus; zwei Treffer versenken ein Boot, das kurz darauf anderswo wieder
## auftaucht. Nahe Boote hört man am Motorbrummen, Torpedos am Surren. Wer nach der Zeit die meisten
## versenkt hat, gewinnt (Gleichstand: wer seltener versenkt wurde).
## Regeln: sonar_rules.gd, Aussehen: sonar_look.gd, Klänge (aus Code): sonar_sounds.gd.
##
## Der Server ist autoritativ: Er rechnet Boote, Torpedos, Treffer und Wertung. Clients schicken nur
## Eingaben (Ruder/Fahrt, Ping, Torpedo) und zeigen den Zustand, den der Server 20-mal pro Sekunde
## schickt. Was ein Ping aufdeckt, rechnet jeder Rechner selbst aus den gezeigten Positionen
## (Regeln gleich auf allen Rechnern); es ist nur Anzeige und ändert nichts am Spielstand.

const Rules := preload("res://minigames/uboot_sonar/sonar_rules.gd")
const Look := preload("res://minigames/uboot_sonar/sonar_look.gd")
const Sounds := preload("res://minigames/uboot_sonar/sonar_sounds.gd")
const BotLevel := preload("res://core/bot_level.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const Explosion := preload("res://core/explosion.gd")
const CmdLine := preload("res://core/cmdline.gd")

const ROUND_TIME := 150.0
const END_TIME := 3.0
const STATE_INTERVAL := 0.05
## Ab diesem Versatz springt ein gezeigtes Boot, statt hinzugleiten (Wiederauftauchen).
const SNAP_DISTANCE := 6.0

enum State { WAITING, FIGHT, END, DONE }

@onready var _world_root: Node3D = $World
@onready var _effects: Node3D = $Effects
@onready var _hud: Control = %Hud

var _state := State.WAITING
## Restzeit (Server zählt, Clients übernehmen sie aus dem Zustand)
var _timer := ROUND_TIME
var _end_timer := 0.0
var _arena := 40.0
var _rocks: Array = []
var _seed := 0
## Spieler in fester Reihenfolge (gleich auf allen Rechnern)
var _order: Array[int] = []
## id -> { pos, yaw, speed, throttle, rudder, hp, alive, respawn, shield, kills, deaths, left, … }
var _subs: Dictionary = {}
## Torpedo-ID -> { owner, pos, yaw, age, node }
var _torpedoes: Dictionary = {}
var _next_torpedo := 1
var _sim_time := 0.0
var _state_send := 0.0
var _last_ping: Dictionary = {} # nur Server: id -> _sim_time
var _last_fire: Dictionary = {}
## Für die Netztests und das Log (jeder Rechner zählt, was er gesehen hat)
var event_counts := { "ping": 0, "torpedo": 0, "treffer": 0, "versenkt": 0 }
## Versenkte je Spieler (Reihenfolge wie _order), sobald das Spiel vorbei ist
var final_kills: Array = []

# Anzeige (nicht auf dem dedizierten Server)
var _camera: Camera3D
var _sounds := Sounds.new()
var _snow: CPUParticles3D
var _rock_echo: Array[float] = [] # Restzeit des Echos je Fels
var _rock_mats: Array = []
var _rock_overlays: Array = []
## Laufende Wellen: { owner, origin, age, node, found: {id: true}, rocks: {Index: true} }
var _waves: Array = []
## Echos fremder Boote: { id, pos, age, node }
var _echoes: Array = []
## Wie lange ein fremdes Boot noch zu sehen ist (eigener Ping, Abschuss, Treffer): id -> Sekunden
var _seen: Dictionary = {}
var _ping_cooldown := 0.0
var _fire_cooldown := 0.0
var _helm_send := 0.0
var _last_helm := Vector2(INF, INF)
var _spectate := 0
var _clock := 0.0
var _status_label: Label
var _score_label: Label
var _info_label: Label
var _hint_label: Label
var _center_label: Label
var _feed: VBoxContainer
var _center_time := 0.0

# Testbot
var _bot := false
var _bot_think := 0.0
## Letzter bekannter Gegner: { id, pos, time }
var _bot_contact: Dictionary = {}
var _bot_wander := Vector3.INF


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_bot = CmdLine.has_flag("bot") and not NetworkManager.is_dedicated_server()
	_order = p_players.duplicate()
	_order.sort()
	_seed = _start_seed(_order)
	_arena = Rules.arena_radius(_order.size())
	_rocks = Rules.make_rocks(_seed, _order.size(), _arena)
	var spawns := Rules.spawn_points(_order.size(), _arena)
	for i in _order.size():
		var pos: Vector3 = spawns[i][0]
		var yaw: float = spawns[i][1]
		_subs[_order[i]] = { "pos": pos, "yaw": yaw, "speed": 0.0, "throttle": 0.0, "rudder": 0.0,
				"hp": Rules.MAX_HP, "alive": true, "respawn": 0.0, "shield": 0.0, "kills": 0, "deaths": 0,
				"left": false, "target_pos": pos, "target_yaw": yaw, "age": 0.0, "shown_pos": pos, "shown_yaw": yaw }
	if NetworkManager.is_dedicated_server():
		return
	var world := Look.build_world(_world_root, _arena, _rocks, _seed)
	_rock_mats = world["rock_echoes"]
	_rock_overlays = world["rock_overlays"]
	for i in _rocks.size():
		_rock_echo.append(0.0)
	for id in _order:
		_build_sub(id)
	_camera = Camera3D.new()
	_camera.fov = 62.0
	_camera.far = 300.0
	add_child(_camera)
	_camera.current = true
	_snow = Look.build_snow()
	_effects.add_child(_snow)
	_update_visuals(0.0)
	_place_camera(0.0, true)
	_build_hud()


func start() -> void:
	if is_server():
		_on_fight(ROUND_TIME)
		rpc_clients(&"_rpc_fight", ROUND_TIME)


func on_player_left(id: int) -> void:
	_on_player_left(id)
	rpc_clients(&"_rpc_player_left", id)
	if is_server() and _state == State.FIGHT:
		var remaining := _order.filter(func(other: int) -> bool: return not _subs[other]["left"])
		if remaining.size() < 2:
			_finish_game()


func force_finish() -> void:
	_finish_game()


func record_variant() -> String:
	return lineup()


func _start_seed(ids: Array[int]) -> int:
	var value := 7919
	for id in ids:
		value = (value * 31 + id) % 2147483647
	return value


func _process(delta: float) -> void:
	_clock += delta
	if _state == State.FIGHT:
		_timer = maxf(0.0, _timer - delta)
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING:
		if _state == State.FIGHT and _timer <= 0.0:
			_end_fight()
		elif _state == State.END:
			_end_timer -= delta
			if _end_timer <= 0.0:
				_finish_game()
	if _camera:
		_local_tick(delta)
		_update_sonar(delta)
		_update_visuals(delta)
		_place_camera(delta, false)
		_update_hud(delta)


func _physics_process(delta: float) -> void:
	_advance_torpedoes(delta)
	if is_server() and _state == State.FIGHT:
		_server_tick(delta)


# --- Server: Ablauf ----------------------------------------------------------------

func _server_tick(delta: float) -> void:
	_sim_time += delta
	var moving: Array = []
	for id in _order:
		var sub: Dictionary = _subs[id]
		if sub["left"]:
			continue
		sub["shield"] = maxf(0.0, float(sub["shield"]) - delta)
		if not sub["alive"]:
			sub["respawn"] = float(sub["respawn"]) - delta
			if float(sub["respawn"]) <= 0.0:
				_server_respawn(id)
			continue
		Rules.step(sub, sub["throttle"], sub["rudder"], delta)
		moving.append(sub)
	Rules.resolve(moving, _rocks, _arena)
	_state_send -= delta
	if _state_send <= 0.0:
		_state_send = STATE_INTERVAL
		_broadcast_state()


func _broadcast_state() -> void:
	var states: Array = []
	for id in _order:
		var sub: Dictionary = _subs[id]
		var pos: Vector3 = sub["pos"]
		states.append([pos.x, pos.z, sub["yaw"], sub["speed"], sub["hp"], 1 if sub["alive"] else 0,
				sub["kills"], sub["deaths"], sub["shield"]])
	rpc_clients(&"_rpc_state", states, _timer)


## Torpedo trifft Fels, Rand oder ein Boot? Dann meldet der Server den Knall an alle.
func _server_torpedo_hit(tid: int) -> bool:
	var torpedo: Dictionary = _torpedoes[tid]
	var pos: Vector3 = torpedo["pos"]
	if Rules.hits_rock(pos, _rocks) or Rules.flat(pos).length() > _arena:
		_server_boom(tid, -1)
		return true
	for id in _order:
		var sub: Dictionary = _subs[id]
		if id == torpedo["owner"] or sub["left"] or not sub["alive"] or float(sub["shield"]) > 0.0:
			continue
		if Rules.hits_sub(sub["pos"], sub["yaw"], pos):
			_server_boom(tid, id)
			return true
	return false


func _server_boom(tid: int, victim: int) -> void:
	var torpedo: Dictionary = _torpedoes[tid]
	var owner: int = torpedo["owner"]
	var sunk := false
	if victim >= 0:
		var sub: Dictionary = _subs[victim]
		sub["hp"] = int(sub["hp"]) - 1
		if int(sub["hp"]) <= 0:
			sunk = true
			sub["alive"] = false
			sub["respawn"] = Rules.RESPAWN_TIME
			sub["speed"] = 0.0
			sub["deaths"] = int(sub["deaths"]) + 1
			if _subs.has(owner):
				_subs[owner]["kills"] = int(_subs[owner]["kills"]) + 1
	var pos: Vector3 = torpedo["pos"]
	_on_boom(tid, pos, victim, owner, sunk)
	rpc_clients(&"_rpc_boom", tid, pos, victim, owner, sunk)


func _server_respawn(id: int) -> void:
	var others: Array = []
	for other in _order:
		if other != id and _subs[other]["alive"] and not _subs[other]["left"]:
			others.append(_subs[other]["pos"])
	var spot := Rules.respawn_point(_order.size(), _arena, others)
	var sub: Dictionary = _subs[id]
	sub["pos"] = spot[0]
	sub["yaw"] = spot[1]
	sub["speed"] = 0.0
	sub["hp"] = Rules.MAX_HP
	sub["alive"] = true
	sub["shield"] = Rules.SHIELD_TIME
	_on_respawn(id, spot[0], spot[1])
	rpc_clients(&"_rpc_respawn", id, spot[0], spot[1])


func _end_fight() -> void:
	_end_timer = END_TIME
	_on_end()
	rpc_clients(&"_rpc_end")


func _finish_game() -> void:
	if _state == State.DONE or not is_server():
		return
	var scores := {}
	var best_kills := 0
	for id in _order:
		scores[id] = Rules.score(_subs[id]["kills"], _subs[id]["deaths"])
		best_kills = maxi(best_kills, int(_subs[id]["kills"]))
	var ranking := make_ranking(scores)
	var champions: Array = _order.filter(func(id: int) -> bool: return int(_subs[id]["kills"]) == best_kills)
	if best_kills > 0 and champions.size() == 1:
		report_record(champions, best_kills)
	var winners: Array = ranking[0] if not ranking.is_empty() else []
	var names: Array = winners.map(get_player_name)
	var text := "%s %s!" % [" & ".join(names), "gewinnt" if names.size() == 1 else "gewinnen"]
	if best_kills == 0:
		text = "Niemand wurde versenkt – Unentschieden!"
	NetworkManager.log_info("U-Boot im Dunkeln: Endstand %s, Ereignisse %s" % [str(scores), str(event_counts)])
	var kills: Array = _order.map(func(id: int) -> int: return int(_subs[id]["kills"]))
	_on_game_over(text, winners, kills)
	rpc_clients(&"_rpc_game_over", text, winners, kills)
	finish(ranking)


# --- Server: Eingaben ----------------------------------------------------------------

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_helm(throttle: float, rudder: float) -> void:
	if is_server():
		_server_helm(get_sender_id(), throttle, rudder)


func _server_helm(id: int, throttle: float, rudder: float) -> void:
	if not is_finite(throttle) or not is_finite(rudder) or not _subs.has(id):
		return
	_subs[id]["throttle"] = clampf(throttle, -1.0, 1.0)
	_subs[id]["rudder"] = clampf(rudder, -1.0, 1.0)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_want_ping() -> void:
	if is_server():
		_server_ping(get_sender_id())


## Sonar-Ping (mit Abklingzeit; etwas Spielraum für die Laufzeit). Liefert, ob er zählt.
func _server_ping(id: int) -> bool:
	if _state != State.FIGHT or not _can_act(id):
		return false
	if _last_ping.has(id) and _sim_time - float(_last_ping[id]) < Rules.PING_COOLDOWN - 0.15:
		return false
	_last_ping[id] = _sim_time
	var pos: Vector3 = _subs[id]["pos"]
	_on_ping(id, pos)
	rpc_clients(&"_rpc_ping", id, pos)
	return true


@rpc("any_peer", "call_remote", "reliable")
func _rpc_want_fire() -> void:
	if is_server():
		_server_fire(get_sender_id())


func _server_fire(id: int) -> bool:
	if _state != State.FIGHT or not _can_act(id):
		return false
	if _last_fire.has(id) and _sim_time - float(_last_fire[id]) < Rules.TORPEDO_COOLDOWN - 0.15:
		return false
	_last_fire[id] = _sim_time
	var sub: Dictionary = _subs[id]
	var tid := _next_torpedo
	_next_torpedo += 1
	var pos := Rules.torpedo_start(sub["pos"], sub["yaw"])
	_on_torpedo(tid, id, pos, sub["yaw"])
	rpc_clients(&"_rpc_torpedo", tid, id, pos, sub["yaw"])
	return true


func _can_act(id: int) -> bool:
	return _subs.has(id) and _subs[id]["alive"] and not _subs[id]["left"]


# --- Nachrichten an die Clients ------------------------------------------------------

@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_state(states: Array, time_left: float) -> void:
	if states.size() != _order.size():
		return
	_timer = time_left
	for i in states.size():
		var s: Array = states[i]
		var sub: Dictionary = _subs[_order[i]]
		var pos := Vector3(s[0], 0, s[1])
		sub["pos"] = pos
		sub["yaw"] = s[2]
		sub["speed"] = s[3]
		sub["hp"] = s[4]
		sub["alive"] = s[5] == 1
		sub["kills"] = s[6]
		sub["deaths"] = s[7]
		sub["shield"] = s[8]
		sub["target_pos"] = pos
		sub["target_yaw"] = s[2]
		sub["age"] = 0.0


@rpc("authority", "call_remote", "reliable")
func _rpc_fight(time_left: float) -> void:
	_on_fight(time_left)


@rpc("authority", "call_remote", "reliable")
func _rpc_ping(id: int, pos: Vector3) -> void:
	_on_ping(id, pos)


@rpc("authority", "call_remote", "reliable")
func _rpc_torpedo(tid: int, owner: int, pos: Vector3, yaw: float) -> void:
	_on_torpedo(tid, owner, pos, yaw)


@rpc("authority", "call_remote", "reliable")
func _rpc_boom(tid: int, pos: Vector3, victim: int, owner: int, sunk: bool) -> void:
	_on_boom(tid, pos, victim, owner, sunk)


@rpc("authority", "call_remote", "reliable")
func _rpc_respawn(id: int, pos: Vector3, yaw: float) -> void:
	_on_respawn(id, pos, yaw)


@rpc("authority", "call_remote", "reliable")
func _rpc_end() -> void:
	_on_end()


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(text: String, winners: Array, kills: Array) -> void:
	_on_game_over(text, winners, kills)


# --- Ereignisse (alle Rechner) -------------------------------------------------------

func _on_fight(time_left: float) -> void:
	_state = State.FIGHT
	_timer = time_left
	if _camera:
		_show_center("Abtauchen! Lauscht – und pingt mit Bedacht.", 2.5)


func _on_ping(id: int, pos: Vector3) -> void:
	event_counts["ping"] += 1
	if NetworkManager.is_dedicated_server() or not _subs.has(id):
		return
	var own := id == _view_id()
	var color := Look.SONAR if own else NetworkManager.get_player_color(id).lightened(0.35) * 1.5
	var node := Look.build_wave(Color(color, 0.8))
	_effects.add_child(node)
	node.position = pos + Vector3.UP * 0.1
	node.scale = Vector3(0.1, 1.0, 0.1)
	_waves.append({ "owner": id, "origin": pos, "age": 0.0, "node": node, "found": {}, "rocks": {} })
	if id != local_id():
		# Der Ping verrät das Boot: alle anderen sehen es kurz
		_seen[id] = maxf(float(_seen.get(id, 0.0)), Rules.SOURCE_TIME)
		_bot_note(id, pos)
	if own:
		_play_2d(_sounds.ping(), -3.0)
	else:
		_play_3d(_sounds.ping(), pos, 0.0, 22.0)


func _on_torpedo(tid: int, owner: int, pos: Vector3, yaw: float) -> void:
	var torpedo := { "owner": owner, "pos": pos, "yaw": yaw, "age": 0.0 }
	_torpedoes[tid] = torpedo
	event_counts["torpedo"] += 1
	if _camera == null:
		return
	var node := Look.build_torpedo(NetworkManager.get_player_color(owner))
	_effects.add_child(node)
	node.position = pos
	node.rotation.y = yaw
	var whirr := AudioStreamPlayer3D.new()
	whirr.stream = _sounds.whirr()
	whirr.bus = Sfx.BUS
	whirr.unit_size = 9.0
	whirr.volume_db = -4.0
	whirr.max_db = 0.0
	whirr.autoplay = true
	node.add_child(whirr)
	torpedo["node"] = node
	Sfx.play_at("platsch", pos, -6.0, 14.0, 0.1, 1.4)
	Look.bubble_burst(_effects, pos, 14)
	if owner != local_id():
		_seen[owner] = maxf(float(_seen.get(owner, 0.0)), Rules.LAUNCH_TIME)
		_bot_note(owner, pos)


func _on_boom(tid: int, pos: Vector3, victim: int, owner: int, sunk: bool) -> void:
	var torpedo: Dictionary = _torpedoes.get(tid, {})
	_torpedoes.erase(tid)
	_free_torpedo(torpedo)
	if victim >= 0:
		event_counts["treffer"] += 1
		if sunk:
			event_counts["versenkt"] += 1
	if victim >= 0 and _subs.has(victim) and not is_server():
		var sub: Dictionary = _subs[victim]
		sub["hp"] = maxi(0, int(sub["hp"]) - 1)
		if sunk:
			sub["alive"] = false
			sub["deaths"] = int(sub["deaths"]) + 1
			if _subs.has(owner):
				_subs[owner]["kills"] = int(_subs[owner]["kills"]) + 1
	if _camera == null:
		return
	Explosion.spawn(_effects, pos, 0.7 if victim < 0 else 1.1, 30.0)
	Look.bubble_burst(_effects, pos, 40)
	if victim < 0:
		return
	_seen[victim] = maxf(float(_seen.get(victim, 0.0)), 1.5)
	_bot_note(victim, pos)
	var shooter := get_player_name(owner)
	var target := get_player_name(victim)
	_add_feed(("%s versenkt %s!" if sunk else "%s trifft %s") % [shooter, target])
	if victim == local_id():
		_show_center("Versenkt! Gleich tauchst du woanders wieder auf …" if sunk else "Getroffen! Noch ein Treffer und du sinkst.", 2.5)
	elif owner == local_id():
		_show_center("Versenkt!" if sunk else "Treffer!", 1.5)


func _on_respawn(id: int, pos: Vector3, yaw: float) -> void:
	var sub: Dictionary = _subs[id]
	if not is_server():
		sub["pos"] = pos
		sub["yaw"] = yaw
		sub["speed"] = 0.0
		sub["hp"] = Rules.MAX_HP
		sub["alive"] = true
		sub["shield"] = Rules.SHIELD_TIME
		sub["target_pos"] = pos
		sub["target_yaw"] = yaw
		sub["age"] = 0.0
	sub["shown_pos"] = pos
	sub["shown_yaw"] = yaw
	if _camera and id == local_id():
		_place_camera(0.0, true)


func _on_end() -> void:
	_state = State.END
	_timer = 0.0
	for id: int in _torpedoes.keys():
		_free_torpedo(_torpedoes[id])
	_torpedoes.clear()
	if _camera:
		_show_center("Auftauchen! Die Zeit ist um.", END_TIME)


func _on_player_left(id: int) -> void:
	if not _subs.has(id):
		return
	_subs[id]["left"] = true
	_subs[id]["alive"] = false
	var look: Dictionary = _subs[id].get("look", {})
	if not look.is_empty():
		(look["root"] as Node3D).visible = false
		(look["hum"] as AudioStreamPlayer3D).stop()


func _on_game_over(text: String, winners: Array, kills: Array) -> void:
	_state = State.DONE
	final_kills = kills.duplicate()
	for i in mini(kills.size(), _order.size()):
		_subs[_order[i]]["kills"] = kills[i]
	for id in _order:
		var character: Character = _subs[id].get("character")
		if character:
			character.anim = "cheer" if winners.has(id) else "sit"
	if _camera:
		_show_center(text, 10.0)


# --- Sonar (Anzeige, jeder Rechner für sich) ------------------------------------------

## Wessen Sicht gilt: der eigene Spieler, beim Zuschauen der Beobachtete.
func _view_id() -> int:
	if is_participant():
		return local_id()
	return _order[_spectate] if not _order.is_empty() else -1


func _update_sonar(delta: float) -> void:
	var listening := is_participant()
	for wave: Dictionary in _waves.duplicate():
		wave["age"] = float(wave["age"]) + delta
		var radius := minf(float(wave["age"]) * Rules.PING_SPEED, Rules.PING_RANGE)
		var node: MeshInstance3D = wave["node"]
		node.scale = Vector3(maxf(radius, 0.1), 1.0, maxf(radius, 0.1))
		var mat := node.material_override as StandardMaterial3D
		mat.albedo_color.a = 0.85 * (1.0 - radius / Rules.PING_RANGE)
		if listening and wave["owner"] == local_id():
			_listen(wave)
		if float(wave["age"]) * Rules.PING_SPEED > Rules.PING_RANGE + 1.0:
			_waves.erase(wave)
			node.queue_free()
	for echo: Dictionary in _echoes.duplicate():
		echo["age"] = float(echo["age"]) + delta
		var node: Node3D = echo["node"]
		var k := 1.0 - float(echo["age"]) / Rules.ECHO_TIME
		(echo["mat"] as StandardMaterial3D).albedo_color.a = 0.6 * clampf(k, 0.0, 1.0)
		if k <= 0.0:
			_echoes.erase(echo)
			node.queue_free()
	for id: int in _seen.keys():
		_seen[id] = float(_seen[id]) - delta
		if float(_seen[id]) <= 0.0:
			_seen.erase(id)
	for i in _rock_echo.size():
		_rock_echo[i] = maxf(0.0, _rock_echo[i] - delta)
		var k := _rock_echo[i] / Rules.ECHO_TIME
		(_rock_overlays[i] as Node3D).visible = k > 0.0
		(_rock_mats[i] as StandardMaterial3D).albedo_color.a = 0.4 * k


## Die eigene Welle: wen und was hat sie gerade erreicht?
func _listen(wave: Dictionary) -> void:
	var origin: Vector3 = wave["origin"]
	var age: float = wave["age"]
	var found: Dictionary = wave["found"]
	for id in _order:
		var sub: Dictionary = _subs[id]
		if id == wave["owner"] or found.has(id) or not sub["alive"] or sub["left"]:
			continue
		var pos := _shown_pos(id)
		if Rules.ping_reveals(origin, pos, age, _rocks):
			found[id] = true
			_add_echo(id, pos, _shown_yaw(id))
	var seen_rocks: Dictionary = wave["rocks"]
	for i in _rocks.size():
		if not seen_rocks.has(i) and Rules.ping_reveals_rock(origin, _rocks[i], age):
			seen_rocks[i] = true
			_rock_echo[i] = Rules.ECHO_TIME


func _add_echo(id: int, pos: Vector3, yaw: float) -> void:
	var node := Node3D.new()
	var ghost := Look.build_ghost()
	ghost.rotation.x = PI / 2.0
	node.add_child(ghost)
	_effects.add_child(node)
	node.position = pos
	node.rotation.y = yaw
	_echoes.append({ "id": id, "pos": pos, "age": 0.0, "node": node, "mat": ghost.material_override })
	_play_3d(_sounds.echo(), pos, 2.0, 30.0)
	_bot_note(id, pos)


## Wo zeigt dieser Rechner das Boot? Server und Host: genau; Clients: geglättet.
func _shown_pos(id: int) -> Vector3:
	var sub: Dictionary = _subs[id]
	return sub["pos"] if is_server() else sub["shown_pos"]


func _shown_yaw(id: int) -> float:
	var sub: Dictionary = _subs[id]
	return sub["yaw"] if is_server() else sub["shown_yaw"]


# --- Torpedos bewegen (alle Rechner) ---------------------------------------------------

func _advance_torpedoes(delta: float) -> void:
	for tid: int in _torpedoes.keys():
		var torpedo: Dictionary = _torpedoes[tid]
		Rules.torpedo_step(torpedo, delta)
		if is_server() and _state == State.FIGHT and _server_torpedo_hit(tid):
			continue
		if float(torpedo["age"]) > Rules.TORPEDO_LIFE:
			_torpedoes.erase(tid)
			_free_torpedo(torpedo)
			continue
		var node: Node3D = torpedo.get("node")
		if node and is_instance_valid(node):
			node.position = torpedo["pos"]


func _free_torpedo(torpedo: Dictionary) -> void:
	var node: Node3D = torpedo.get("node")
	if node == null or not is_instance_valid(node):
		return
	var trail: CPUParticles3D = node.get_node_or_null("Trail")
	if trail:
		trail.emitting = false
	for child in node.get_children():
		if child != trail and child is Node3D:
			(child as Node3D).visible = false
		if child is AudioStreamPlayer3D:
			(child as AudioStreamPlayer3D).stop()
	var tween := node.create_tween()
	tween.tween_interval(1.0)
	tween.tween_callback(node.queue_free)


# --- Darstellung ----------------------------------------------------------------------

func _build_sub(id: int) -> void:
	var sub: Dictionary = _subs[id]
	var look := Look.build_sub(NetworkManager.get_player_color(id))
	_world_root.add_child(look["root"])
	var character: Character = CharacterScene.instantiate()
	(look["seat"] as Node3D).add_child(character)
	character.setup_for_player(id)
	character.scale = Vector3.ONE * 0.62
	character.anim = "sit"
	sub["character"] = character
	# Motorbrummen: hängt nicht am (oft unsichtbaren) Boot, damit man es auch im Dunkeln hört
	var hum := AudioStreamPlayer3D.new()
	hum.stream = _sounds.hum()
	hum.bus = Sfx.BUS
	hum.unit_size = 5.0
	hum.volume_db = -30.0
	hum.max_db = -2.0
	hum.autoplay = true
	_effects.add_child(hum)
	look["hum"] = hum
	sub["look"] = look


func _update_visuals(delta: float) -> void:
	var viewer := _view_id()
	var viewer_pos := _shown_pos(viewer) if _subs.has(viewer) else Vector3.INF
	var all_visible := not is_participant() or _state == State.DONE
	for id in _order:
		var sub: Dictionary = _subs[id]
		var look: Dictionary = sub.get("look", {})
		if look.is_empty():
			continue
		if not is_server() and delta > 0.0:
			# Vom letzten Zustand mit Tempo vorausrechnen, dann weich hingleiten
			sub["age"] = float(sub["age"]) + delta
			var aim: Vector3 = (sub["target_pos"] as Vector3) + Rules.forward(sub["target_yaw"]) * float(sub["speed"]) * minf(float(sub["age"]), 0.25)
			if (sub["shown_pos"] as Vector3).distance_to(aim) > SNAP_DISTANCE:
				sub["shown_pos"] = aim
			else:
				sub["shown_pos"] = (sub["shown_pos"] as Vector3).lerp(aim, 1.0 - exp(-12.0 * delta))
			sub["shown_yaw"] = lerp_angle(float(sub["shown_yaw"]), float(sub["target_yaw"]), 1.0 - exp(-12.0 * delta))
		var pos := _shown_pos(id)
		var root: Node3D = look["root"]
		root.position = pos + Vector3.UP * sin(_clock * 1.3 + id) * 0.08
		root.rotation.y = _shown_yaw(id)
		(look["body"] as Node3D).rotation.z = sin(_clock * 0.9 + id * 2.0) * 0.04
		(look["screw"] as Node3D).rotate_z(float(sub["speed"]) * delta * 3.0)
		var visible := id == viewer or all_visible
		if not visible and viewer_pos.is_finite():
			visible = _seen.has(id) or viewer_pos.distance_to(pos) < Rules.NEAR_SIGHT
		# Schutz nach dem Auftauchen: Boot blinkt
		var blink := float(sub["shield"]) > 0.0 and fmod(_clock, 0.3) < 0.12
		root.visible = visible and sub["alive"] and not sub["left"] and not blink
		(look["lights"] as Node3D).visible = id == viewer and sub["alive"]
		var flash := clampf(float(_seen.get(id, 0.0)) / Rules.SOURCE_TIME, 0.0, 1.0) if id != viewer else 0.0
		(look["flash"] as StandardMaterial3D).albedo_color.a = 0.45 * flash
		var hum: AudioStreamPlayer3D = look["hum"]
		hum.global_position = pos
		var loud := absf(float(sub["speed"])) / Rules.MAX_SPEED
		hum.volume_db = -60.0 if not sub["alive"] or sub["left"] else lerpf(-20.0, -4.0, loud) - (8.0 if id == viewer else 0.0)
		hum.pitch_scale = 0.85 + 0.35 * loud


## Verfolgerkamera schräg hinter und über dem beobachteten Boot.
func _place_camera(delta: float, snap: bool) -> void:
	var id := _view_id()
	if not _subs.has(id):
		return
	var pos := _shown_pos(id)
	var dir := Rules.forward(_shown_yaw(id))
	var target := pos - dir * 9.0 + Vector3.UP * 8.5
	if snap or delta <= 0.0:
		_camera.global_position = target
	else:
		_camera.global_position = _camera.global_position.lerp(target, 1.0 - exp(-5.0 * delta))
	var look_at_point := pos + dir * 6.0
	if not _camera.global_position.is_equal_approx(look_at_point):
		_camera.look_at(look_at_point, Vector3.UP)
	if _snow:
		_snow.global_position = pos + Vector3.UP * 1.5


func _play_2d(stream: AudioStream, volume_db: float) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = Sfx.BUS
	player.volume_db = volume_db
	player.finished.connect(player.queue_free)
	add_child(player)
	player.play()


func _play_3d(stream: AudioStream, pos: Vector3, volume_db: float, reach: float) -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = Sfx.BUS
	player.volume_db = volume_db
	player.max_db = minf(volume_db, 3.0)
	player.unit_size = reach
	player.finished.connect(player.queue_free)
	_effects.add_child(player)
	player.global_position = pos
	player.play()


# --- Eingaben ------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _camera == null or _bot or GameManager.local_menu_open or not is_participant():
		return
	if event.is_action_pressed("jump"):
		_try_ping()
	elif event.is_action_pressed("primary"):
		_try_fire()


func _try_ping() -> bool:
	if _state != State.FIGHT or not _can_act(local_id()) or _ping_cooldown > 0.0:
		return false
	_ping_cooldown = Rules.PING_COOLDOWN
	rpc_server(&"_rpc_want_ping")
	return true


func _try_fire() -> bool:
	if _state != State.FIGHT or not _can_act(local_id()) or _fire_cooldown > 0.0:
		return false
	_fire_cooldown = Rules.TORPEDO_COOLDOWN
	rpc_server(&"_rpc_want_fire")
	return true


func _local_tick(delta: float) -> void:
	_ping_cooldown = maxf(0.0, _ping_cooldown - delta)
	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	if not is_participant():
		if Input.is_action_just_pressed("spectate_next"):
			_spectate = (_spectate + 1) % _order.size()
		elif Input.is_action_just_pressed("spectate_prev"):
			_spectate = (_spectate + _order.size() - 1) % _order.size()
		show_spectating(_view_id())
		return
	if _state != State.FIGHT or not _can_act(local_id()):
		return
	var helm := Vector2.ZERO
	if _bot:
		helm = _bot_tick(delta)
	elif not GameManager.local_menu_open:
		helm = Vector2(Input.get_axis("move_back", "move_forward"), Input.get_axis("move_left", "move_right"))
	_helm_send -= delta
	if _helm_send <= 0.0 or helm != _last_helm:
		_helm_send = 0.1
		_last_helm = helm
		rpc_server(&"_rpc_helm", helm.x, helm.y)


# --- Testbots ----------------------------------------------------------------------

## Gegner-Hinweis für den Bot merken (Echo, fremder Ping, Abschuss, Treffer).
func _bot_note(id: int, pos: Vector3) -> void:
	if not _bot or id == local_id():
		return
	_bot_contact = { "id": id, "pos": pos, "time": _clock }


## Ein Bot fährt herum, pingt, wenn er nichts weiß, dreht sich zum letzten Kontakt und schießt,
## wenn der Bug darauf zeigt. Ergebnis: (Fahrt, Ruder).
func _bot_tick(delta: float) -> Vector2:
	var id := local_id()
	var pos := _shown_pos(id)
	var yaw := _shown_yaw(id)
	_bot_think -= delta
	var fresh := not _bot_contact.is_empty() and _clock - float(_bot_contact["time"]) < 5.0
	if fresh and _subs.has(_bot_contact["id"]) and not _subs[_bot_contact["id"]]["alive"]:
		_bot_contact = {}
		fresh = false
	if not fresh and _ping_cooldown <= 0.0 and _bot_think <= 0.0:
		_bot_think = BotLevel.reaction(randf_range(0.5, 1.2))
		_try_ping()
	var goal: Vector3
	if fresh:
		goal = _bot_contact["pos"]
	else:
		if not _bot_wander.is_finite() or pos.distance_to(_bot_wander) < 5.0:
			var angle := randf() * TAU
			_bot_wander = Vector3(sin(angle), 0, cos(angle)) * randf_range(0.1, 0.6) * _arena
		goal = _bot_wander
	var turn := Rules.turn_to(pos, yaw, goal)
	var rudder := clampf(-turn * 2.5, -1.0, 1.0)
	var avoid := _bot_avoid(pos, yaw)
	if avoid != 0.0:
		rudder = avoid
	var distance := pos.distance_to(goal)
	var throttle := 1.0
	if absf(turn) > 1.2 or (fresh and distance < 10.0):
		throttle = 0.35
	if fresh and _fire_cooldown <= 0.0 and _bot_think <= 0.0 and distance < Rules.torpedo_range() * 0.75 \
			and absf(turn) < 0.1 + BotLevel.aim_error(0.08) and not Rules.blocked(pos, goal, _rocks):
		_bot_think = BotLevel.reaction(randf_range(0.2, 0.5))
		_try_fire()
	return Vector2(throttle, rudder)


## Fels oder Rand voraus? Dann Ruder weg davon (sonst 0).
func _bot_avoid(pos: Vector3, yaw: float) -> float:
	var ahead := Rules.forward(yaw)
	for reach: float in [3.0, 6.0, 9.0]:
		var probe := pos + ahead * reach
		if Rules.flat(probe).length() > _arena - 4.0:
			return -1.0 if Rules.turn_to(pos, yaw, Vector3.ZERO) > 0.0 else 1.0
		for rock: Array in _rocks:
			if Rules.flat(probe).distance_to(Rules.flat(rock[0])) < float(rock[1]) + 2.0:
				# Fels links vom Kurs -> nach rechts ausweichen und umgekehrt
				return 1.0 if Rules.turn_to(pos, yaw, rock[0]) > 0.0 else -1.0
	return 0.0


# --- HUD ---------------------------------------------------------------------------

func _build_hud() -> void:
	_status_label = _make_label(26, Color(0.75, 1.0, 0.9))
	_status_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_status_label.position = Vector2(-300, 10)
	_status_label.custom_minimum_size = Vector2(600, 0)
	_hud.add_child(_status_label)
	_center_label = _make_label(36, Color(0.6, 1.0, 0.85))
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-450, -170)
	_center_label.custom_minimum_size = Vector2(900, 0)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_center_label)
	_info_label = _make_label(22, Color(0.85, 1.0, 0.95))
	_info_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_info_label.position = Vector2(16, -120)
	_info_label.custom_minimum_size = Vector2(380, 0)
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_hud.add_child(_info_label)
	_hint_label = _make_label(20, Color(0.85, 0.92, 0.92))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-460, -40)
	_hint_label.custom_minimum_size = Vector2(920, 0)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_hint_label)
	_score_label = _make_label(18, Color(0.85, 1.0, 0.95))
	_score_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_score_label.position = Vector2(-316, 12)
	_score_label.custom_minimum_size = Vector2(300, 0)
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_score_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hud.add_child(_score_label)
	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_feed.position = Vector2(16, 48)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)
	_update_hud(0.0)


func _update_hud(delta: float) -> void:
	if _status_label == null:
		return
	var seconds := ceili(_timer)
	_status_label.text = "%d:%02d" % [seconds / 60, seconds % 60]
	_center_time -= delta
	if _center_time <= 0.0:
		_center_label.text = ""
	var order: Array = _order.filter(func(id: int) -> bool: return not _subs[id]["left"])
	order.sort_custom(func(a: int, b: int) -> bool:
		return Rules.score(_subs[a]["kills"], _subs[a]["deaths"]) > Rules.score(_subs[b]["kills"], _subs[b]["deaths"]))
	var lines: Array[String] = ["Versenkt"]
	for id: int in order.slice(0, 8):
		lines.append("%s  %d" % [get_player_name(id).left(14), int(_subs[id]["kills"])])
	_score_label.text = "\n".join(lines)
	if not is_participant():
		_info_label.text = ""
		_hint_label.text = Keybinds.fill("Du schaust zu ({spectate_prev} / {spectate_next}: Boot wechseln)")
		return
	var sub: Dictionary = _subs[local_id()]
	var hull := "♥".repeat(maxi(0, int(sub["hp"]))) + "♡".repeat(maxi(0, Rules.MAX_HP - int(sub["hp"])))
	var sonar := "bereit" if _ping_cooldown <= 0.0 else "%.1f s" % _ping_cooldown
	var torpedo := "bereit" if _fire_cooldown <= 0.0 else "%.1f s" % _fire_cooldown
	_info_label.text = "Rumpf %s\nSonar: %s\nTorpedo: %s" % [hull, sonar, torpedo]
	if _state != State.FIGHT:
		_hint_label.text = ""
	elif not sub["alive"]:
		_hint_label.text = "Versenkt … gleich tauchst du wieder auf."
	else:
		_hint_label.text = Keybinds.fill("{move} steuern (hinten = rückwärts)  ·  {jump} Sonar-Ping (verrät dich!)  ·  {primary} Torpedo")


func _show_center(text: String, seconds: float) -> void:
	if _center_label == null:
		return
	_center_label.text = text
	_center_time = seconds


func _add_feed(text: String) -> void:
	if _feed == null:
		return
	var label := _make_label(20, Color(0.85, 1.0, 0.95))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.text = text
	_feed.add_child(label)
	while _feed.get_child_count() > 6:
		_feed.get_child(0).free()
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
