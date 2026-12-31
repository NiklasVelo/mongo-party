extends Minigame
## U-Boot im Dunkeln: Jeder steuert ein kleines U-Boot (die eigene Figur sitzt in der Glaskuppel) durch
## ein stockdunkles Becken mit Felsen. Sehen kann man fast nichts: Der eigene Scheinwerfer reicht ein
## paar Meter. Ein Sonar-Ping schickt eine Welle hinaus; was sie trifft (Felsen, fremde Boote), leuchtet
## kurz als Echo auf und piept aus seiner Richtung. Aber jeder Ping verrät auch die eigene Position:
## Alle sehen die Welle und das Boot, von dem sie ausgeht, und hören den Ping aus dieser Richtung.
## Torpedos laufen geradeaus; zwei Treffer versenken ein Boot, das kurz darauf anderswo wieder
## auftaucht. Nahe Boote hört man am Motorbrummen, Torpedos am Surren. Wer nach der Zeit die meisten
## versenkt hat, gewinnt (Gleichstand: wer seltener versenkt wurde).
##
## Team-Modus der Partie (team_match_variant): Die Versenkten des ganzen Teams zählen zusammen. Eigene Boote sind immer zu sehen und
## tragen Namen und Pfeil in Teamfarbe, Torpedos laufen durch sie hindurch, und was der Ping eines Teams trifft, sehen alle im Team.
##
## Regeln: sonar_rules.gd, Aussehen: sonar_look.gd, Anzeigen: sonar_hud.gd, Schlussbild an der Oberfläche:
## auftauchen.gd, Klänge (aus Code): sonar_sounds.gd.
##
## Der Server ist autoritativ: Er rechnet Boote, Torpedos, Treffer und Wertung. Clients schicken nur
## Eingaben (Ruder/Fahrt, Ping, Torpedo) und zeigen den Zustand, den der Server 20-mal pro Sekunde
## schickt. Was ein Ping aufdeckt, rechnet jeder Rechner selbst aus den gezeigten Positionen
## (Regeln gleich auf allen Rechnern); es ist nur Anzeige und ändert nichts am Spielstand.

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const Rules := preload("res://minigames/uboot_sonar/sonar_rules.gd")
const Look := preload("res://minigames/uboot_sonar/sonar_look.gd")
const Sounds := preload("res://minigames/uboot_sonar/sonar_sounds.gd")
const BotLevel := preload("res://core/bot_level.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const Hud := preload("res://minigames/uboot_sonar/sonar_hud.gd")
const Surface := preload("res://minigames/uboot_sonar/auftauchen.gd")
const GlassShader := preload("res://minigames/uboot_sonar/sichtglas.gdshader")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const Teams := preload("res://core/teams.gd")
const Finale := preload("res://minigames/shared/finale.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const Explosion := preload("res://core/explosion.gd")
const CmdLine := preload("res://core/cmdline.gd")

const ROUND_TIME := 150.0
const END_TIME := 3.0
## So lange steht danach das Schlussbild (finale.gd).
const FINALE_TIME := 4.0
## So lange sinkt ein versenktes Boot sichtbar zum Grund.
const SINK_TIME := 1.7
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
var _ground: ShaderMaterial
var _net: ShaderMaterial
var _terrain: Node3D
var _wake: CPUParticles3D
var _fx: Fx
var _surface: Surface
var _finale: Node
var _help: CanvasLayer # nur im Team-Modus: Namen und Pfeile zu den eigenen Booten
## Zeit seit dem letzten Ping der eigenen Sicht, für das Abtasten des Grunds (< 0 = keiner)
var _scan_age := -1.0
var _sinking: Dictionary = {} # id -> Restzeit
var _shake := 0.0
var _alarm := 0.0
var _flooded := 0.0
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
var _panels: HudKit.Layer
var _clock_panel: HudKit.Clock
var _board: HudKit.Board
var _hull: Hud.Hull
var _sonar_ring: HudKit.Ring
var _torpedo_ring: HudKit.Ring
var _feed: Hud.Feed
var _glass: ShaderMaterial
var _hint_label: Label
var _center_label: Label
var _center_time := 0.0

# Testbot
var _bot := false
var _bot_think := 0.0
## Letzter bekannter Gegner: { id, pos, time }
var _bot_contact: Dictionary = {}
var _bot_wander := Vector3.INF


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self)
	_bot = CmdLine.has_flag("bot") and not NetworkManager.is_dedicated_server()
	_order = p_players.duplicate()
	_order.sort()
	_seed = _start_seed(_order)
	_arena = Rules.arena_radius(_order.size())
	_rocks = Rules.make_rocks(_seed, _order.size(), _arena)
	var spawns := Rules.spawn_points(_order.size(), _arena)
	for i in _order.size():
		var place := _start_place(i)
		var pos: Vector3 = spawns[place][0]
		var yaw: float = spawns[place][1]
		_subs[_order[i]] = { "pos": pos, "yaw": yaw, "speed": 0.0, "throttle": 0.0, "rudder": 0.0,
				"hp": Rules.MAX_HP, "alive": true, "respawn": 0.0, "shield": 0.0, "kills": 0, "deaths": 0,
				"left": false, "target_pos": pos, "target_yaw": yaw, "age": 0.0, "shown_pos": pos, "shown_yaw": yaw }
	_finale = Finale.make(self)
	_finale.move_camera = false # die Kamera über Wasser gehört auftauchen.gd
	if is_team_mode():
		_help = GameHelp.make(self, "uboot_sonar")
		_help.edge_right = 282.0 # die Tafel
	if NetworkManager.is_dedicated_server():
		return
	_fx = Fx.of(self)
	_terrain = Node3D.new()
	_world_root.add_child(_terrain)
	var world := Look.build_world(_terrain, _arena, _rocks, _seed)
	_ground = world["ground"]
	_net = world["net"]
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
	_wake = Look.build_wake()
	_effects.add_child(_wake)
	_surface = Surface.new()
	add_child(_surface)
	_surface.build()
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
		if remaining.size() < 2 or is_team_mode() and remaining.all(func(other: int) -> bool: return get_team_of(other) == get_team_of(remaining[0])):
			_finish_game()


func force_finish() -> void:
	_finish_game()
	_finale.finish_now()


func record_variant() -> String:
	return lineup()


## Sind das zwei verschiedene Boote desselben Teams?
func _are_mates(a: int, b: int) -> bool:
	return is_team_mode() and a != b and get_team_of(a) >= 0 and get_team_of(a) == get_team_of(b)


## Startplatz des i-ten Spielers aus _order auf dem Ring: Teams liegen beisammen, die Teams gegenüber.
func _start_place(i: int) -> int:
	if not is_team_mode():
		return i
	var before := 0
	for team: Array in teams:
		var sorted := team.duplicate()
		sorted.sort()
		if sorted.has(_order[i]):
			return before + sorted.find(_order[i])
		before += team.size()
	return i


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
		if id == torpedo["owner"] or _are_mates(id, torpedo["owner"]) or sub["left"] or not sub["alive"] or float(sub["shield"]) > 0.0:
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
	NetworkManager.log_info("U-Boot im Dunkeln: Endstand %s, Ereignisse %s" % [str(scores), str(event_counts)])
	var kills: Array = _order.map(func(id: int) -> int: return int(_subs[id]["kills"]))
	_on_game_over(winners, kills)
	rpc_clients(&"_rpc_game_over", winners, kills)
	if is_team_mode(): # dem Team gehört die Summe
		best_kills = range(teams.size()).map(_team_kills).max()
	var note := Loc.msg("Niemand wurde versenkt") if best_kills == 0 else Loc.msg_n("%d Boot versenkt", "%d Boote versenkt", best_kills)
	_finale.play(ranking, note, FINALE_TIME)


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
func _rpc_game_over(winners: Array, kills: Array) -> void:
	_on_game_over(winners, kills)


# --- Ereignisse (alle Rechner) -------------------------------------------------------

func _on_fight(time_left: float) -> void:
	_state = State.FIGHT
	_timer = time_left
	if _camera:
		_show_center("Abtauchen! Lauscht – und pingt mit Bedacht." if not is_team_mode() else "Abtauchen! Eure Torpedos treffen nur Gegner, und jedes Echo seht ihr alle.", 2.5 if not is_team_mode() else 4.0) # loc


func _on_ping(id: int, pos: Vector3) -> void:
	event_counts["ping"] += 1
	if NetworkManager.is_dedicated_server() or not _subs.has(id):
		return
	var own := id == _view_id()
	var color := Look.SONAR if own else NetworkManager.get_player_color(id).lightened(0.35)
	var node := Look.build_wave(color, own)
	if own:
		_scan_age = 0.0
		_ground.set_shader_parameter(&"scan_at", Vector2(pos.x, pos.z))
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
	_fx.ring(pos, Color(1.0, 0.75, 0.4), 2.4 if victim < 0 else 4.0)
	if victim < 0:
		return
	_fx.splinters(pos, NetworkManager.get_player_color(victim), 16 if sunk else 7, 0.8 if sunk else 0.5)
	if sunk:
		_sinking[victim] = SINK_TIME
	if victim == _view_id():
		_shake = 1.0
		_alarm = 1.0
	_seen[victim] = maxf(float(_seen.get(victim, 0.0)), 1.5)
	_bot_note(victim, pos)
	var shooter := get_player_name(owner)
	var target := get_player_name(victim)
	_feed.add_line(shooter, NetworkManager.get_player_color(owner), target, NetworkManager.get_player_color(victim), sunk)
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
	_sinking.erase(id)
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


func _on_game_over(winners: Array, kills: Array) -> void:
	_state = State.DONE
	final_kills = kills.duplicate()
	for i in mini(kills.size(), _order.size()):
		_subs[_order[i]]["kills"] = kills[i]
	for id in _order:
		var character: Character = _subs[id].get("character")
		if character:
			character.anim = "cheer" if winners.has(id) else "idle"
	if _camera == null:
		return
	if _help:
		_help.clear()
		for id in _order:
			(_subs[id]["character"] as Character).set_name_visible(true)
	# Alle tauchen auf: Das Becken verschwindet, die Boote liegen nach Rang im Mondlicht
	_terrain.visible = false
	_effects.visible = false
	var boats: Array = winners.filter(func(id: int) -> bool: return not _subs[id]["left"])
	var rest: Array = _order.filter(func(id: int) -> bool: return not winners.has(id) and not _subs[id]["left"])
	rest.sort_custom(func(a: int, b: int) -> bool: return int(_subs[a]["kills"]) > int(_subs[b]["kills"]))
	for id in _order:
		(_subs[id]["look"]["hum"] as AudioStreamPlayer3D).stop()
	if is_team_mode():
		rest.sort_custom(func(a: int, b: int) -> bool: return _team_kills(get_team_of(a)) > _team_kills(get_team_of(b)))
	_surface.show_boats((boats + rest).map(func(id: int) -> Dictionary: return _subs[id]),
			NetworkManager.get_player_color(winners[0]) if not winners.is_empty() else Color.WHITE)
	for layer: CanvasLayer in [_hud.get_parent(), _panels]:
		layer.hide()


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
		(node.material_override as ShaderMaterial).set_shader_parameter(&"power", 0.85 * (1.0 - radius / Rules.PING_RANGE))
		if listening and (wave["owner"] == local_id() or _are_mates(wave["owner"], local_id())):
			_listen(wave)
		if float(wave["age"]) * Rules.PING_SPEED > Rules.PING_RANGE + 1.0:
			_waves.erase(wave)
			node.queue_free()
	if _scan_age >= 0.0:
		_scan_age += delta
		if _scan_age > Rules.PING_RANGE / Rules.PING_SPEED + Rules.ECHO_TIME:
			_scan_age = -1.0
		_ground.set_shader_parameter(&"scan_age", _scan_age)
	for echo: Dictionary in _echoes.duplicate():
		echo["age"] = float(echo["age"]) + delta
		var node: Node3D = echo["node"]
		var k := 1.0 - float(echo["age"]) / Rules.ECHO_TIME
		(echo["mat"] as ShaderMaterial).set_shader_parameter(&"power", clampf(k, 0.0, 1.0))
		var blip: MeshInstance3D = echo["blip"]
		blip.scale = Vector3.ONE * (1.6 + 2.6 * (1.0 - k))
		(blip.material_override as ShaderMaterial).set_shader_parameter(&"power", clampf(k, 0.0, 1.0) * 0.8)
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
		(_rock_mats[i] as ShaderMaterial).set_shader_parameter(&"power", 0.85 * k)


## Die eigene Welle: wen und was hat sie gerade erreicht?
func _listen(wave: Dictionary) -> void:
	var origin: Vector3 = wave["origin"]
	var age: float = wave["age"]
	var found: Dictionary = wave["found"]
	for id in _order:
		var sub: Dictionary = _subs[id]
		if id == wave["owner"] or id == local_id() or _are_mates(id, local_id()) or found.has(id) or not sub["alive"] or sub["left"]:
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
	var blip := Look.build_wave(Look.SONAR, false)
	node.add_child(blip)
	_effects.add_child(node)
	node.position = pos
	node.rotation.y = yaw
	_echoes.append({ "id": id, "pos": pos, "age": 0.0, "node": node, "mat": ghost.material_override, "blip": blip })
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
	look["meshes"] = (look["root"] as Node3D).find_children("*", "MeshInstance3D", true, false)
	look["own"] = false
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
	if _state == State.DONE:
		return # die Boote gehören jetzt dem Schlussbild
	var viewer := _view_id()
	var viewer_pos := _shown_pos(viewer) if _subs.has(viewer) else Vector3.INF
	var all_visible := not is_participant()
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
		var mate := _are_mates(id, viewer)
		var visible := id == viewer or all_visible or mate
		if not visible and viewer_pos.is_finite():
			visible = _seen.has(id) or viewer_pos.distance_to(pos) < Rules.NEAR_SIGHT
		# Schutz nach dem Auftauchen: Boot blinkt
		var blink := float(sub["shield"]) > 0.0 and fmod(_clock, 0.3) < 0.12
		root.visible = visible and sub["alive"] and not sub["left"] and not blink
		root.rotation.x = 0.0
		(look["lights"] as Node3D).visible = id == viewer and sub["alive"]
		if look["own"] != (id == viewer):
			look["own"] = id == viewer
			Look.set_own(look["meshes"], look["own"])
		# Bullaugen fremder Boote leuchten nur, solange das Boot sich verrät
		(look["windows"] as Node3D).visible = id == viewer or all_visible or mate or _seen.has(id)
		if mate and _help and is_participant():
			_mark_mate(id, root.visible)
		var flash := clampf(float(_seen.get(id, 0.0)) / Rules.SOURCE_TIME, 0.0, 1.0) if id != viewer else 0.0
		if _sinking.has(id):
			# Versenkt: kippt an der Stelle der Explosion nach vorn und sinkt, das Echo erlischt dabei
			_sinking[id] = float(_sinking[id]) - delta
			var t := 1.0 - maxf(0.0, _sinking[id]) / SINK_TIME
			root.visible = not sub["alive"] and not sub["left"]
			root.position.y = -2.6 * t * t
			root.rotation.x = -0.75 * t
			(look["windows"] as Node3D).visible = fmod(_clock, 0.22) < 0.12 and t < 0.6
			flash = 0.8 * (1.0 - t)
			if _sinking[id] <= 0.0:
				_sinking.erase(id)
				root.visible = false
		(look["flash"] as ShaderMaterial).set_shader_parameter(&"power", flash)
		var hum: AudioStreamPlayer3D = look["hum"]
		hum.global_position = pos
		var loud := absf(float(sub["speed"])) / Rules.MAX_SPEED
		hum.volume_db = -60.0 if not sub["alive"] or sub["left"] else lerpf(-20.0, -4.0, loud) - (8.0 if id == viewer else 0.0)
		hum.pitch_scale = 0.85 + 0.35 * loud


## Eigenes Boot des Teams: Name in Teamfarbe darüber, außer Sicht ein Pfeil am Bildrand.
func _mark_mate(id: int, on: bool) -> void:
	var root: Node3D = _subs[id]["look"]["root"]
	if on and not _help.has_marker(root):
		(_subs[id]["character"] as Character).set_name_visible(false) # der steht jetzt darüber
		_help.add_marker(root, get_player_name(id), Teams.team_color(get_team_of(id)).lightened(0.2), 2.6, true, 0.8)


## Verfolgerkamera schräg hinter und über dem beobachteten Boot.
func _place_camera(delta: float, snap: bool) -> void:
	var id := _view_id()
	if not _subs.has(id) or _state == State.DONE:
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
	_shake = maxf(0.0, _shake - delta * 2.2)
	_camera.h_offset = sin(_clock * 47.0) * 0.22 * _shake * _shake
	_camera.v_offset = sin(_clock * 39.0 + 1.0) * 0.18 * _shake * _shake
	if _snow:
		_snow.global_position = pos + Vector3.UP * 1.5
	if _wake:
		_wake.global_position = pos - dir * 2.8
		_wake.emitting = _subs[id]["alive"] and absf(float(_subs[id]["speed"])) > 1.0
	_net.set_shader_parameter(&"viewer", pos)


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
	if not _bot or id == local_id() or _are_mates(id, local_id()):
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
	var glass := ColorRect.new()
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_glass = ShaderMaterial.new()
	_glass.shader = GlassShader
	glass.material = _glass
	_hud.add_child(glass)
	_panels = HudKit.make(self)
	_clock_panel = _panels.add(HudKit.Clock.new(), HudKit.TOP)
	_board = _panels.add(HudKit.Board.new(), HudKit.TOP_RIGHT)
	_board.title = "Versenkt"
	_board.width = 250.0
	_board.row_height = 28.0
	_board.max_rows = 8 if not is_team_mode() else 12
	_feed = _panels.add(Hud.Feed.new(), HudKit.TOP_LEFT)
	_hull = _panels.add(Hud.Hull.new(), HudKit.BOTTOM_LEFT)
	_sonar_ring = _panels.add(HudKit.Ring.new(Hud.sonar_symbol, &"jump", Hud.SONAR), HudKit.BOTTOM_LEFT, Vector2(188, 0))
	_torpedo_ring = _panels.add(HudKit.Ring.new(Hud.torpedo_symbol, &"primary", Hud.TORPEDO), HudKit.BOTTOM_LEFT, Vector2(272, 0))
	for panel: Control in [_hull, _sonar_ring, _torpedo_ring]:
		panel.visible = is_participant()
	_center_label = PartyTheme.title("", 34, Color(0.6, 1.0, 0.85))
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-450, -190)
	_center_label.custom_minimum_size = Vector2(900, 0)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if is_team_mode(): # der lange Satz zu Beginn reichte sonst bis unter die Tafel
		_center_label.position.x = -340
		_center_label.custom_minimum_size.x = 680
	_hud.add_child(_center_label)
	# Steht rechts neben den Rädern, bei schmalem Fenster in zwei Zeilen
	_hint_label = PartyTheme.text("", 16, Color(0.8, 0.95, 0.92))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint_label.offset_left = 380.0
	_hint_label.offset_right = -20.0
	_hint_label.offset_top = -62.0
	_hint_label.offset_bottom = -16.0
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_hint_label)
	_update_hud(0.0)


func _update_hud(delta: float) -> void:
	if _board == null:
		return
	_clock_panel.set_time(_timer)
	_center_time -= delta
	if _center_time <= 0.0:
		_center_label.text = ""
	var scores := {}
	var extra := {}
	for id in _order:
		scores[id] = Rules.score(_subs[id]["kills"], _subs[id]["deaths"]) if not _subs[id]["left"] else -INF
		extra[id] = { "value": int(_subs[id]["kills"]), "gone": _subs[id]["left"] }
	var sums: Array = range(teams.size()).map(func(i: int) -> Dictionary:
		return { "team": i, "name": Teams.team_name(i), "color": Teams.team_color(i), "value": _team_kills(i) })
	sums.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["value"] > b["value"] if a["value"] != b["value"] else a["team"] < b["team"])
	_board.set_rows(HudKit.Scores.rows(self, scores, true, extra), sums)
	_alarm = maxf(0.0, _alarm - delta * 0.9)
	var viewed: Dictionary = _subs.get(_view_id(), {})
	var down: bool = not viewed.is_empty() and not viewed["alive"] and _state == State.FIGHT
	_flooded = move_toward(_flooded, 1.0 if down else 0.0, delta * (0.8 if down else 2.5))
	_glass.set_shader_parameter(&"alarm", _alarm)
	_glass.set_shader_parameter(&"flooded", _flooded)
	if not is_participant():
		_hint_label.text = Keybinds.fill(tr("Du schaust zu ({spectate_prev} / {spectate_next}: Boot wechseln)"))
		return
	var sub: Dictionary = _subs[local_id()]
	_hull.set_state(maxi(0, int(sub["hp"])), Rules.MAX_HP, NetworkManager.get_player_color(local_id()))
	_sonar_ring.set_cooldown(_ping_cooldown, Rules.PING_COOLDOWN)
	_torpedo_ring.set_cooldown(_fire_cooldown, Rules.TORPEDO_COOLDOWN)
	_sonar_ring.set_enabled(sub["alive"])
	_torpedo_ring.set_enabled(sub["alive"])
	if _state != State.FIGHT:
		_hint_label.text = ""
	elif not sub["alive"]:
		_hint_label.text = "Versenkt … gleich tauchst du wieder auf."
	else:
		_hint_label.text = Keybinds.fill(tr("{move} steuern (hinten = rückwärts)  ·  {jump} Sonar-Ping (verrät dich!)  ·  {primary} Torpedo"))


func _team_kills(team: int) -> int:
	return teams[team].reduce(func(sum: int, id: int) -> int: return sum + int(_subs[id]["kills"]), 0)


func _show_center(text: String, seconds: float) -> void:
	if _center_label == null:
		return
	_center_label.text = text
	_center_time = seconds
	if text != "":
		_center_label.pivot_offset = Vector2(_center_label.custom_minimum_size.x / 2.0, 25)
		PartyTheme.pop(_center_label, 1.25, 0.3)
