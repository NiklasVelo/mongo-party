extends Minigame
## Leck im U-Boot: Alle sind in einem sinkenden U-Boot mit vier Räumen hintereinander (Torpedoraum,
## Mannschaftsquartier, Kommandozentrale, Maschinenraum), verbunden durch kurze Gänge. Jede Runde
## heult der Alarm, rotes Licht flackert, ein Countdown läuft: Jeder läuft in einen Raum. Bei null
## gehen die Luken zu, und ein Raum läuft voll (jede zweite Runde zwei, spät mehr, nie alle). Wer
## dort steht oder in keinem Raum (im Gang), ist raus. Dann pumpen die Lenzpumpen das Wasser ab,
## die Luken gehen auf, die nächste Runde beginnt. Der Letzte gewinnt; erwischt es alle Übrigen
## zugleich, gewinnen sie gemeinsam.
##
## Druck: Der Server lost je Runde für jeden Raum 0 bis 3 aus. Je mehr, desto eher läuft er voll. Man
## erkennt ihn nur im Raum selbst und nur an dem, was dort passiert (Tropfen, Pfützen, Rinnsale, gewölbte
## Platten, Strahl), keine Anzeige nennt ihn: Der Server schickt ihn nur an Spieler, die gerade dort stehen,
## auch Bots und Ausgeschiedene erfahren nicht mehr. Am Ventil dreht man 2,5 s und schiebt damit 1 Druck in
## den Nachbarraum, je Raum und Runde einmal. Sind die Luken zu, erfahren alle den Druck jedes Raums.
##
## Team-Modus der Partie (team_match_variant): Jedes Team hat sein eigenes Boot, das zuletzt noch jemand im Trockenen hat, gewinnt.
## Alle Boote stehen an derselben Stelle, jeder Rechner zeigt nur eines (_shown_boat: das eigene, beim Zuschauen das des Beobachteten)
## und blendet die anderen Besatzungen aus. Der Alarm läuft für alle gleich, und jede Runde beginnen alle Boote mit demselben Druck
## und denselben Losen; auseinander laufen sie nur durch die Ventile. Solo gibt es genau ein Boot (Nummer 0).
##
## Probe (minigames/shared/practice.gd), nur wenn jemand das U-Boot noch nicht kennt: ein Probealarm als Runde 0. Die vier
## Räume haben dabei die vier verschiedenen Stufen, der schlimmste läuft voll, und niemand scheidet aus.
##
## Regeln: uboot_rules.gd, Aussehen: uboot_look.gd und uboot_deko.gd, Anzeichen für den Druck:
## uboot_druck.gd, Ventile: uboot_ventil.gd, Anzeige: uboot_hud.gd, Bot: uboot_bot.gd.
## Server: sagt die Runden an, lost Druck und Räume aus, prüft die Ventile, liest beim Schließen die
## Positionen, entscheidet, wer raus ist. Clients: steuern ihre Figur, zeigen Alarm, Druck und Wasser.

const Rules := preload("res://minigames/uboot_flut/uboot_rules.gd")
const Look := preload("res://minigames/uboot_flut/uboot_look.gd")
const UbootHud := preload("res://minigames/uboot_flut/uboot_hud.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Leak := preload("res://minigames/uboot_flut/uboot_druck.gd")
const Bot := preload("res://minigames/uboot_flut/uboot_bot.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const Finale := preload("res://minigames/shared/finale.gd")
const Practice := preload("res://minigames/shared/practice.gd")
const Teams := preload("res://core/teams.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")

const GOAL := "Such den sichersten Raum, bevor die Luken zugehen!" # loc

## Pause vor der ersten Runde.
const START_DELAY := 2.5
## Luken zu bis Wasser oben: so lange steigt es, dann bleibt es kurz stehen.
const FLOOD_RISE := 2.2
const FLOOD_HOLD := 1.8
## Lenzpumpen: so lange sinkt das Wasser, dann gehen die Luken auf.
const DRAIN_TIME := 2.5
## Luken fahren so schnell (Sekunden für ganz auf oder zu).
const HATCH_TIME := 0.45
## Probealarm: Pause davor und Countdown. Fluten und Abpumpen dauern wie sonst.
const PRACTICE_LEAD := 1.0
const PRACTICE_COUNTDOWN := 11.0

enum Phase { WAITING, COUNTDOWN, FLOODING, DRAINING, OVER }

@onready var _avatars: AvatarSync = $Avatars
@onready var _hud: CanvasLayer = $HUD

var _look := Look.new()
var _leak := Leak.new()
var _help: CanvasLayer
var _finale: Node
var _practice: Practice
var _home: Array = [] # eigener Startplatz: [Position, Blickrichtung]
var _camera: ThirdPersonCamera
var _running := false
var _phase := Phase.WAITING
var _round := 0
var _countdown := 0.0
## Restzeit der Phase, läuft auf allen Rechnern mit.
var _timer := 0.0
## Noch dabei (auf allen Rechnern gepflegt).
var _alive: Array[int] = []
## Diese Runde geflutete Räume im gezeigten Boot.
var _flooded: Array[int] = []
## Boot, das dieser Rechner gerade zeigt, und was jedes Boot in dieser Runde erlebt hat: [geflutete Räume, Druck je Raum].
var _shown_boat := 0
var _fates: Array = []
## Wasserstand 0..1 der Becken (je Raum, dann je Gang) und Lukenstellung 0 (zu) .. 1 (auf)
var _water_level: Array[float] = []
var _hatch_open := 1.0
var _spectate_index := 0
var _siren: AudioStreamPlayer
## Figuren, die gerade untergehen (ID -> Restzeit bis unsichtbar)
var _sinking: Dictionary = {}

## Raum, dessen Druck dieser Rechner gerade kennt (man steht drin), sonst -1; dazu Druck und Ventil.
var _live_room := -1
var _live_pressure := 0
var _live_used := false
## Druck aller Räume, erst wenn die Luken zu sind (vorher leer).
var _revealed: Array = []
var _want_valve := -1
## Wer dreht gerade (nur gemeldet, wenn man im selben Raum steht): ID -> [Raum, nach]
var _seen_turning: Dictionary = {}
var _turned := 0.0
## Meldung über das Ventil anstelle des Hinweises unten, und wie lange noch.
var _note := ""
var _note_left := 0.0
## So lange leuchtet der Hinweis noch rot, weil man an einem Ventil gedreht hat, das nicht geht.
var _denied := 0.0

# Nur Server
var _alive_before: Array[int] = []
var _out_round: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _ending := false
var _pressures: Array = [] # je Boot der Druck je Raum
var _valves_used: Array = [] # je Boot und Raum: Ventil gedreht?
## Druck und Ventile im ersten Boot (solo das einzige)
var _pressure: Array[int]:
	get: return _pressures[0]
	set(value): _pressures[0] = value
var _valve_used: Array[bool]:
	get: return _valves_used[0]
	set(value): _valves_used[0] = value
var _turning: Dictionary = {} # ID -> [Raum, nach, Sekunden]
var _told: Dictionary = {} # ID -> [Raum, Druck, Ventil gedreht], zuletzt gemeldet

var _bot := Bot.new() # nur auf dem eigenen Rechner

# Anzeigen
var _overlay: ColorRect
var _under: ColorRect # Kamera unter Wasser
var _title_label: Label
var _countdown_label: Label
var _status_label: Label
var _room_label: Label
var _hint_label: Label
var _center_label: Label
var _feed: VBoxContainer
var _boat: UbootHud.Boat
var _heads: HudKit.Heads
var _ring: UbootHud.Turning


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_look.build($World)
	$World.add_child(_leak)
	_leak.build()
	for i in _look.waters.size():
		_water_level.append(0.0)
	_alive = p_players.duplicate()
	_fill_boats([0, 0, 0, 0])
	_shown_boat = maxi(0, boat_of(local_id()))
	_rng.randomize()
	_bot.rng.randomize()
	var positions := _start_positions(p_players)
	var facings: Array[float] = []
	for pos in positions:
		facings.append(PI / 2.0 if pos.z < 0.0 else -PI / 2.0)
	_avatars.spawn(p_players, positions, facings)
	if _avatars.local_avatar and _avatars.local_avatar.bot:
		_avatars.local_avatar.bot_brain = _bot_brain
	_finale = Finale.make(self)
	_help = GameHelp.make(self, "uboot_flut")
	_help.goal_center = 0.365 # unter Countdown und „Du schaust zu“
	_help.goal_plate = true # sonst scheinen die Namen über den Figuren durch
	if is_participant():
		_home = [positions[p_players.find(local_id())], facings[p_players.find(local_id())]]
	PadPlay.make(self)
	_practice = Practice.make(self, "uboot_flut")
	_practice.sign_bottom = 118.0 # über dem Schnitt durchs Boot
	_practice.ended.connect(_on_practice_ended)
	_build_hud()
	if not NetworkManager.is_dedicated_server():
		_camera = ThirdPersonCamera.new()
		_camera.distance = 4.5
		_camera.pitch = -0.35
		add_child(_camera)
		var own := _avatars.local_avatar
		if own:
			_camera.target = own
			_camera.yaw = own.facing
		elif not p_players.is_empty():
			_camera.target = _avatars.get_avatar(p_players[0])
		_camera.snap_to_target()
	_update_hud()


func start() -> void:
	_running = true
	MinigameMusic.play(self, MinigameMusic.SUBMARINE, -8.9) # lauter abgemischt (-4,5 dB), dazu 40 % leiser (-4,4 dB)
	_timer = START_DELAY
	if _practice.wanted():
		_timer = PRACTICE_LEAD
		_practice.begin(PRACTICE_LEAD + PRACTICE_COUNTDOWN + FLOOD_RISE + FLOOD_HOLD + DRAIN_TIME + 1.0) # die letzte Sekunde ist Reserve
	var steps: Array = [ # loc
		"Trocken ist gut. Tropft, rinnt oder spritzt es, wird ein Raum gefährlich – das siehst du nur drinnen.",
		"{interact} am Handrad halten: Der Druck läuft durchs Rohr in den Nachbarraum.",
		"Bei null läuft ein Raum voll. Wer dort oder im Gang steht, ist raus.",
	]
	# Wer neu ist, lernt es im Probealarm statt auf der Karte. Zuschauern läge sie auf Countdown und „Du schaust zu“
	if _practice.is_new_here or not is_participant():
		steps = []
	if is_team_mode():
		var own := get_team_of(local_id())
		if not steps.is_empty():
			steps[2] = "Jedes Team hat sein eigenes Boot. Wer im gefluteten Raum oder im Gang steht, ist raus. Das Boot, in dem am längsten jemand trocken bleibt, gewinnt." # loc
		_help.intro(GOAL, tr(Teams.team_name(own)) if own >= 0 else "", Teams.team_color(own) if own >= 0 else Color.WHITE, steps)
	else:
		_help.intro(GOAL, "", Color.WHITE, steps)
	if _avatars.local_avatar:
		_avatars.local_avatar.controls_enabled = true
		if can_capture_mouse():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func on_player_left(id: int) -> void:
	if _alive.has(id):
		_eliminate([id])
	_alive_before.erase(id)
	_told.erase(id)
	if _turning.has(id):
		_stop_turning(id)
	_seen_turning.erase(id)
	rpc_clients(&"_rpc_player_left", id)
	_avatars.remove(id)
	if _phase == Phase.OVER:
		return
	if is_team_mode():
		if _dry_boats(_alive).size() <= 1:
			_end_game(_crews(_dry_boats(_alive)))
	elif players.size() > 1 and _alive.size() <= 1:
		_end_game(_alive.duplicate())


## Zeitlimit des Frameworks: Wer noch dabei ist, gewinnt gemeinsam.
func force_finish() -> void:
	_practice.stop(false)
	if _finale.finish_now():
		return
	_ending = true
	finish(_ranking_for(_crews(_dry_boats(_alive)) if is_team_mode() else _alive))


func _physics_process(delta: float) -> void:
	_note_left = maxf(0.0, _note_left - delta)
	_denied = maxf(0.0, _denied - delta)
	if _running and _phase != Phase.COUNTDOWN:
		_timer = maxf(0.0, _timer - delta)
	if _running and is_server() and not _ending:
		_server_tick(delta)
	if _phase == Phase.COUNTDOWN:
		var before := _countdown
		_countdown = maxf(0.0, _countdown - delta)
		if not NetworkManager.is_dedicated_server():
			Sfx.countdown(before, _countdown, self)
	_use_valve(delta)
	_animate(delta)
	_update_camera()
	_show_boat()
	_update_hud()


# --- Server-Logik ------------------------------------------------------------------

func _server_tick(delta: float) -> void:
	match _phase:
		Phase.WAITING, Phase.DRAINING:
			if _timer > 0.0:
				pass
			elif not _practice.running:
				_begin_round()
			elif _phase == Phase.WAITING:
				_begin_practice()
			else:
				_practice.stop()
		Phase.COUNTDOWN:
			_turn_valves(delta)
			_send_readings()
			if _countdown <= 0.0:
				_close_hatches()
		Phase.FLOODING:
			if _timer <= 0.0:
				_finish_round()


func _begin_round() -> void:
	var round_number := _round + 1
	var seconds := Rules.countdown_for(round_number)
	_alive_before.assign(_alive)
	_fill_boats(Rules.roll_pressure(_rng))
	_turning.clear()
	_told.clear()
	_on_round(round_number, seconds)
	rpc_clients(&"_rpc_round", round_number, seconds)


## Probealarm: jede Stufe von 0 bis 3 genau einmal, damit man den Unterschied sieht.
func _begin_practice() -> void:
	var levels := [0, 1, 2, 3]
	levels.shuffle()
	_fill_boats(levels)
	_turning.clear()
	_told.clear()
	_on_round(0, PRACTICE_COUNTDOWN)
	rpc_clients(&"_rpc_round", 0, PRACTICE_COUNTDOWN)


## Jedem Spieler den Druck des Raums melden, in dem er steht, sobald sich daran etwas ändert. Mehr nicht:
## Was in den anderen Räumen los ist, verlässt den Server erst, wenn die Luken zu sind.
func _send_readings() -> void:
	for id in _alive:
		var room := Rules.room_at(_avatars.get_raw_position(id))
		var boat := boat_of(id)
		var now := [room, _pressures[boat][room], _valves_used[boat][room]] if room >= 0 else [-1, 0, false]
		if _told.get(id, []) != now:
			_told[id] = now
			_send_to(id, &"_rpc_reading", now)


## Nur an diesen einen Spieler (bei der eigenen Figur des Gastgebers direkt).
func _send_to(id: int, method: StringName, args: Array) -> void:
	if id == local_id() and not NetworkManager.is_dedicated_server():
		callv(method, args)
	elif NetworkManager.is_peer_connected(id):
		callv("rpc_id", [id, method] + args)


## Nur an die, die gerade in diesem Raum dieses Boots stehen.
func _send_to_room(boat: int, room: int, method: StringName, args: Array) -> void:
	for id in _alive:
		if boat_of(id) == boat and Rules.room_at(_avatars.get_raw_position(id)) == room:
			_send_to(id, method, args)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_valve(to: int) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if _turning.has(id):
		_stop_turning(id)
	if to >= 0 and _phase == Phase.COUNTDOWN and _alive.has(id):
		var room := Rules.room_at(_avatars.get_raw_position(id))
		if _may_turn(id, room, to):
			_turning[id] = [room, to, 0.0]
			_send_to_room(boat_of(id), room, &"_rpc_turning", [id, room, to])


func _may_turn(id: int, room: int, to: int) -> bool:
	return room >= 0 and _alive.has(id) and not _valves_used[boat_of(id)][room] and _pressures[boat_of(id)][room] > 0 \
			and Rules.valve_at(_avatars.get_raw_position(id)) == to


func _stop_turning(id: int) -> void:
	var room: int = _turning[id][0]
	_turning.erase(id)
	_send_to_room(boat_of(id), room, &"_rpc_turning", [id, -1, -1])


func _turn_valves(delta: float) -> void:
	for id: int in _turning.keys():
		if not _turning.has(id): # ein anderer war im selben Raum schneller
			continue
		var turn: Array = _turning[id]
		var room: int = turn[0]
		if not _may_turn(id, room, turn[1]) or Rules.room_at(_avatars.get_raw_position(id)) != room:
			_stop_turning(id)
			continue
		turn[2] += delta
		if turn[2] >= Rules.VALVE_TIME:
			var boat := boat_of(id)
			_valves_used[boat][room] = true
			Rules.push_pressure(_pressures[boat], room, turn[1])
			NetworkManager.log_info("U-Boot-Ventil Runde %d: %s, %s nach %s" % [_round, get_player_name(id), Rules.ROOMS[room], Rules.ROOMS[turn[1]]])
			for other: int in _turning.keys():
				if _turning[other][0] == room and boat_of(other) == boat:
					_stop_turning(other)
			_send_to_room(boat, room, &"_rpc_valve_done", [id, turn[1]])


## Countdown abgelaufen: Positionen lesen, Räume nach Druck auslosen, wer falsch steht, ist raus.
func _close_hatches() -> void:
	if _practice.running: # Der schlimmste Raum läuft voll, niemand scheidet aus
		_turning.clear()
		var practice_fates: Array = _pressures.map(func(pressure: Array) -> Array: return [[pressure.find(pressure.max())], pressure])
		_on_flood(practice_fates)
		rpc_clients(&"_rpc_flood", practice_fates)
		return
	_turning.clear()
	var caught: Array[int] = []
	var fates: Array = []
	var lots := _rng.randi() if is_team_mode() else 0 # dieselben Lose für jedes Boot
	for boat in _pressures.size():
		if is_team_mode():
			_rng.seed = lots
		var flooded := Rules.pick_flooded(_round, _pressures[boat], _rng)
		fates.append([flooded, _pressures[boat]])
		caught.append_array(_check_crew(boat, flooded))
	_on_flood(fates)
	rpc_clients(&"_rpc_flood", fates)
	_eliminate(caught)


## Wen erwischt es in diesem Boot? Schreibt die Runde auch ins Protokoll.
func _check_crew(boat: int, flooded: Array[int]) -> Array[int]:
	var pressure: Array = _pressures[boat]
	var positions := {}
	for id in _alive:
		if boat_of(id) == boat:
			positions[id] = _avatars.get_raw_position(id)
	var caught := Rules.caught(positions, flooded)
	var counts: Array[int] = [0, 0, 0, 0, 0] # je Raum, zuletzt: in keinem
	for id: int in positions:
		counts[Rules.room_at(positions[id])] += 1 # -1 zählt zuletzt
	NetworkManager.log_info("U-Boot: %sRunde %d, verteilt %s (in keinem Raum: %d), Druck %s, geflutet: %s, raus: %s" % [
			Teams.team_name(boat) + ", " if is_team_mode() else "", _round,
			"/".join(counts.slice(0, 4).map(str)), counts[4], "/".join(pressure.map(str)), Rules.flooded_text(flooded), ", ".join(caught.map(get_player_name))])
	return caught


func _finish_round() -> void:
	if _practice.running:
		_on_drain()
		rpc_clients(&"_rpc_drain")
		return
	var result := Rules.resolve_round(_alive_before, _alive)
	if is_team_mode():
		result = Rules.resolve_round(_dry_boats(_alive_before), _dry_boats(_alive))
		result["winners"] = _crews(result["winners"])
	if result["over"]:
		var winners: Array[int] = []
		winners.assign(result["winners"])
		_end_game(winners)
		return
	_on_drain()
	rpc_clients(&"_rpc_drain")


func _eliminate(ids: Array[int]) -> void:
	if ids.is_empty():
		return
	for id in ids:
		_out_round[id] = _round
	_on_eliminated(ids)
	rpc_clients(&"_rpc_eliminated", ids)


func _end_game(winners: Array[int]) -> void:
	if _ending:
		return
	_ending = true
	_practice.stop(false)
	var present: Array[int] = []
	for id in winners:
		if NetworkManager.players.has(id):
			present.append(id)
	_on_game_over(present)
	rpc_clients(&"_rpc_game_over", present)
	var text := Loc.msg_n("Als Letzter im Trockenen – nach %d Runde", "Als Letzter im Trockenen – nach %d Runden", _round)
	if is_team_mode():
		text = Loc.msg_n("Das dichteste Boot – nach %d Runde", "Das dichteste Boot – nach %d Runden", _round)
	if present.size() > 1 and (not is_team_mode() or _dry_boats(present).size() > 1):
		text = Loc.msg("Alle auf einmal erwischt: gemeinsamer Sieg!")
	_finale.play(_ranking_for(present), text if not present.is_empty() else {}, 4.0)


# --- Boote ---------------------------------------------------------------------------------

## Boot eines Spielers: im Team-Modus das seines Teams (-1 = keins), solo sitzen alle im selben.
func boat_of(id: int) -> int:
	return get_team_of(id) if is_team_mode() else 0


## Neue Runde: jedes Boot mit demselben Druck, kein Ventil gedreht.
func _fill_boats(pressure: Array) -> void:
	_pressures.clear()
	_valves_used.clear()
	for boat in maxi(1, teams.size()):
		var levels: Array[int] = []
		levels.assign(pressure)
		var unused: Array[bool] = [false, false, false, false]
		_pressures.append(levels)
		_valves_used.append(unused)


## Startplätze in der Reihenfolge der Spieler; jede Besatzung verteilt sich für sich.
func _start_positions(ids: Array[int]) -> Array[Vector3]:
	if not is_team_mode():
		return Rules.start_positions(ids.size())
	var spots := {}
	for team: Array in teams:
		var places := Rules.start_positions(team.size())
		for i in team.size():
			spots[team[i]] = places[i]
	var result: Array[Vector3] = []
	for id in ids:
		result.append(spots[id])
	return result


## Boote, in denen von diesen Spielern noch jemand ist.
func _dry_boats(ids: Array) -> Array:
	return range(teams.size()).filter(func(boat: int) -> bool: return ids.any(func(id: int) -> bool: return boat_of(id) == boat))


## Alle Spieler dieser Boote, auch die schon erwischten: Das Team gewinnt zusammen.
func _crews(boats: Array) -> Array[int]:
	var result: Array[int] = []
	for boat: int in boats:
		result.append_array(teams[boat])
	return result


## Solo nach der Runde, in der es einen erwischt hat; im Team-Modus nach der, in der es den Letzten im Boot erwischt hat.
func _ranking_for(winners: Array) -> Array:
	var scores := Rules.scores(players, _out_round, winners)
	if not is_team_mode():
		return make_ranking(scores)
	return make_team_ranking(teams.map(func(team: Array) -> float:
		return team.map(func(id: int) -> float: return scores[id]).max()))


## Im Team-Modus nur die Besatzung des gezeigten Boots zeigen und beim Wechsel des Boots nachholen, was dort gerade los ist.
func _show_boat() -> void:
	if not is_team_mode() or NetworkManager.is_dedicated_server():
		return
	var target: PlayerAvatar = _camera.target if _camera else null
	var boat := boat_of(target.player_id) if target else _shown_boat
	if boat != _shown_boat and boat >= 0:
		_shown_boat = boat
		if _phase == Phase.FLOODING and boat < _fates.size():
			_flooded.assign(_fates[boat][0])
			_revealed = (_fates[boat][1] as Array).duplicate()
			_leak.reveal(_revealed)
			_look.deko.set_flooding(_flooded)
			for i in _water_level.size():
				_water_level[i] = 1.0 if (i >= Rules.ROOMS.size() or _flooded.has(i)) and _timer < FLOOD_HOLD else 0.0
		elif _phase == Phase.DRAINING and boat < _fates.size():
			_revealed = (_fates[boat][1] as Array).duplicate()
	for id: int in _avatars.avatars:
		if _phase != Phase.OVER:
			_avatars.get_avatar(id).visible = boat_of(id) == _shown_boat and (_alive.has(id) or _sinking.has(id))


# --- Ereignisse (Server ruft sie direkt auf, Clients per RPC) ------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_round(round_number: int, seconds: float) -> void:
	_on_round(round_number, seconds)


## Druck des Raums, in dem man gerade steht (room = -1: in keinem).
@rpc("authority", "call_remote", "reliable")
func _rpc_reading(room: int, pressure: int, used: bool) -> void:
	if _phase != Phase.COUNTDOWN:
		return
	var own := _avatars.local_avatar
	if room >= 0 and own and own.bot: # nur bei Bots: Niemand soll es im Protokoll nachlesen. tools/uboot_flut_lauf.sh prüft damit, dass nur der eigene Raum ankommt
		var off := maxf(Rules.room_start(room) - own.global_position.x, own.global_position.x - Rules.room_end(room))
		NetworkManager.log_info("U-Boot-Druck Runde %d, %s: %d%s" % [_round, Rules.ROOMS[room], pressure, " ABSEITS" if off > 2.5 else ""])
	if room == _live_room and room >= 0 and pressure > _live_pressure:
		_say(tr("Es zischt: Von nebenan kommt Druck, hier wird es gefährlicher!"))
		Sfx.play("zischen", -8.0, 0.05, self, 1.25)
		if _camera:
			_camera.kick(0.25)
	if room < 0:
		_seen_turning.clear()
	_live_room = room
	_live_pressure = pressure
	_live_used = used
	_leak.show_reading(room, pressure, used)


@rpc("authority", "call_remote", "reliable")
func _rpc_turning(id: int, room: int, to: int) -> void:
	if room >= 0:
		_seen_turning[id] = [room, to]
		Sfx.play("kurbel", -10.0, 0.05, self)
	else:
		_seen_turning.erase(id)
	if id == local_id():
		_turned = 0.0


@rpc("authority", "call_remote", "reliable")
func _rpc_valve_done(id: int, to: int) -> void:
	var goal := tr(Rules.ROOMS_TO[to])
	_say(tr("Du hast Druck %s geschoben: Hier wird es ruhiger, dort gefährlicher.") % goal if id == local_id()
			else tr("%s hat Druck %s geschoben: Hier wird es ruhiger, dort gefährlicher.") % [get_player_name(id), goal])
	var valve := _leak.valve(_live_room, to)
	if valve:
		valve.finish()
	Sfx.play("lampe_richtig" if id == local_id() else "schieben", -12.0, 0.0, self)


@rpc("authority", "call_remote", "reliable")
func _rpc_flood(fates: Array) -> void:
	_on_flood(fates)


@rpc("authority", "call_remote", "reliable")
func _rpc_drain() -> void:
	_on_drain()


@rpc("authority", "call_remote", "reliable")
func _rpc_eliminated(ids: Array) -> void:
	var typed: Array[int] = []
	typed.assign(ids)
	_on_eliminated(typed)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_alive.erase(id)
	_sinking.erase(id)
	_avatars.remove(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(winners: Array) -> void:
	var typed: Array[int] = []
	typed.assign(winners)
	_on_game_over(typed)


func _on_round(round_number: int, seconds: float) -> void:
	_round = round_number
	_countdown = seconds
	_phase = Phase.COUNTDOWN
	_flooded.clear()
	_center_label.text = ""
	_revealed = []
	_live_room = -1
	_want_valve = -1
	_note_left = 0.0
	_seen_turning.clear()
	_leak.begin_round()
	_bot.reset()
	if _siren and is_instance_valid(_siren):
		_siren.queue_free()
	_siren = Sfx.play("sirene", -9.0, 0.0, self)
	if round_number > 1:
		Sfx.play("schieben", -14.0, 0.05, self)


## Luken zu. Ab jetzt darf jeder wissen, wie hoch der Druck überall war. fates: je Boot [geflutete Räume, Druck je Raum].
func _on_flood(fates: Array) -> void:
	_fates = fates.duplicate(true)
	var flooded: Array[int] = []
	flooded.assign(fates[_shown_boat][0])
	var pressure: Array = fates[_shown_boat][1]
	_phase = Phase.FLOODING
	_timer = FLOOD_RISE + FLOOD_HOLD
	_revealed = pressure.duplicate()
	_live_room = -1
	_note_left = 0.0
	_seen_turning.clear()
	_leak.reveal(pressure)
	_flooded = flooded
	_look.deko.set_flooding(flooded)
	NetworkManager.log_info("U-Boot-Flut Runde %d: %s" % [_round, ",".join(flooded.map(str))])
	if _siren and is_instance_valid(_siren):
		_siren.queue_free()
	_siren = null
	_help.end_goal()
	_center_label.text = tr("Wasser %s!") % tr(" und ").join(flooded.map(func(i: int) -> String: return tr(Rules.ROOMS_IN[i])))
	Sfx.play("schieben", -8.0, 0.05, self, 0.8)
	Sfx.play("platsch", -6.0, 0.05, self)
	Sfx.play("zischen", -10.0, 0.05, self, 0.7)
	if _camera:
		_camera.kick(0.35)
	var own := _avatars.local_avatar
	if _practice.running and own:
		var room := Rules.room_at(own.global_position)
		if room < 0:
			_practice.verdict(false, "Im Gang erwischt es dich immer!", 3.5) # loc
		elif flooded.has(room):
			_practice.verdict(false, "Erwischt! Such einen Raum, in dem es trocken ist.", 3.5) # loc
		else:
			_practice.verdict(true, "Trocken! Je nasser ein Raum, desto gefährlicher.", 3.5) # loc


## Probealarm vorbei: Boot leer, alle zurück an ihren Platz, die echte Runde 1 beginnt nach der üblichen Pause.
func _on_practice_ended(real: bool) -> void:
	if not real:
		return
	_round = 0
	_phase = Phase.WAITING
	_timer = START_DELAY
	_countdown = 0.0
	_flooded.clear()
	_revealed = []
	_live_room = -1
	_want_valve = -1
	_note_left = 0.0
	_seen_turning.clear()
	_look.deko.set_flooding([])
	_leak.dry()
	_center_label.text = ""
	if _siren and is_instance_valid(_siren):
		_siren.queue_free()
	_siren = null
	var own := _avatars.local_avatar
	if own:
		own.teleport(_home[0], _home[1])


func _on_drain() -> void:
	_phase = Phase.DRAINING
	_timer = DRAIN_TIME
	_look.deko.set_flooding([])
	_leak.dry()
	_center_label.text = ""
	Sfx.play("zischen", -14.0, 0.05, self, 1.2)


func _on_eliminated(ids: Array[int]) -> void:
	for id in ids:
		_alive.erase(id)
		var avatar := _avatars.get_avatar(id)
		var where := Rules.room_at(avatar.global_position) if avatar else -1
		_add_feed((tr("%s stand im Gang") if where < 0 else tr("%s ist abgesoffen")) % get_player_name(id))
		Sfx.play("versinken", -12.0 if id == local_id() else -22.0, 0.05, self)
		_sinking[id] = FLOOD_RISE * 0.8
		if avatar and avatar.is_local:
			avatar.controls_enabled = false


func _on_game_over(winners: Array[int]) -> void:
	_running = false
	_ending = true
	_phase = Phase.OVER
	if _siren and is_instance_valid(_siren):
		_siren.queue_free()
	_leak.dry()
	_look.deko.set_flooding([])
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
	for id in winners:
		var avatar := _avatars.get_avatar(id)
		if avatar:
			avatar.forced_anim = "cheer"
			avatar.visible = true # beim gemeinsamen Sieg tauchen alle wieder auf
			_sinking.erase(id)
	if is_team_mode(): # die anderen Boote sind woanders
		for id: int in _avatars.avatars:
			_avatars.get_avatar(id).visible = winners.has(id)
	var names: Array = winners.map(func(id: int) -> String: return get_player_name(id))
	NetworkManager.log_info("U-Boot-Ende Runde %d: %s" % [_round, ", ".join(names)])
	_help.end_goal()
	_center_label.text = "Das U-Boot ist voll Wasser!" if names.is_empty() else "" # den Sieger nennt das Schlussbild


# --- Druck und Ventil auf dem eigenen Rechner (auch die Bots fragen nur hier) ----------------

## Druck in diesem Raum, wenn man gerade drinsteht, sonst -1.
func reading(room: int) -> int:
	return _live_pressure if room >= 0 and room == _live_room else -1


## Ist das Ventil dieses Raums schon benutzt? (nur zu beantworten, wenn man drinsteht)
func used(room: int) -> bool:
	return room >= 0 and room == _live_room and _live_used


## Lässt sich in diesem Raum das Ventil noch drehen? (nur zu beantworten, wenn man drinsteht)
func can_turn(room: int) -> bool:
	return reading(room) > 0 and not used(room)


## Taste am Handrad halten: dem Server sagen, dass man dreht, und den Fortschritt zeigen.
func _use_valve(delta: float) -> void:
	var own := _avatars.local_avatar
	var want := -1
	var near := -1
	if own and _phase == Phase.COUNTDOWN and _alive.has(own.player_id) and own.controls_enabled:
		var to := Rules.valve_at(own.global_position)
		near = to
		var pressed := _bot.valve == to if own.bot else Input.is_action_pressed(&"interact") and not GameManager.local_menu_open
		if to >= 0 and pressed and can_turn(Rules.room_at(own.global_position)):
			want = to
		elif to >= 0 and _live_room >= 0 and not own.bot and pressed and Input.is_action_just_pressed(&"interact"):
			_denied = 0.7
			_note_left = 0.0
			Sfx.play("flak_leer", -8.0, 0.05, self)
	_leak.stand_at(near)
	if want != _want_valve:
		_want_valve = want
		rpc_server(&"_rpc_valve", want)
	_turned = _turned + delta if want >= 0 and _seen_turning.has(local_id()) else 0.0
	for turn: Array in _seen_turning.values():
		var valve := _leak.valve(turn[0], turn[1])
		if valve:
			valve.turn()


func _bot_brain(pos: Vector3) -> Vector2:
	if _phase != Phase.COUNTDOWN:
		return Vector2.ZERO
	return _bot.think(pos, get_physics_process_delta_time(), self, _countdown)


# --- Darstellung --------------------------------------------------------------------

## Wasser, Luken, Licht und untergehende Figuren nachführen (auf allen Rechnern).
func _animate(delta: float) -> void:
	if _look.waters.is_empty():
		return
	var closed := _phase == Phase.FLOODING or (_phase == Phase.DRAINING and _timer > HATCH_TIME)
	_hatch_open = move_toward(_hatch_open, 0.0 if closed else 1.0, delta / HATCH_TIME)
	for hatch in _look.hatches:
		Look.set_hatch(hatch, _hatch_open)
	var rooms := Rules.ROOMS.size()
	for i in _look.waters.size():
		var full := _phase == Phase.FLOODING and (i >= rooms or _flooded.has(i))
		var speed := 1.0 / (FLOOD_RISE if full else (0.8 if _phase == Phase.OVER else DRAIN_TIME * 0.8))
		_water_level[i] = move_toward(_water_level[i], 1.0 if full else 0.0, delta * speed)
		var height := Look.WATER_FULL if i < rooms else Look.HATCH_HEIGHT - 0.1
		var wobble := sin(Time.get_ticks_msec() * 0.004 + i) * 0.05 if _water_level[i] > 0.05 else 0.0
		Look.set_water(_look.waters[i], _water_level[i] * height + wobble)
	# Licht: im Countdown flackert das rote Alarmlicht, das weiße wird schwach
	var t := Time.get_ticks_msec() / 1000.0
	var alarm := _phase == Phase.COUNTDOWN or _phase == Phase.FLOODING
	var pulse := 0.5 + 0.5 * sin(t * 9.0)
	var flicker := 1.0 if fmod(t * 7.3, 1.0) > 0.15 else 0.3
	for light in _look.red_lights:
		light.light_energy = (2.2 * pulse * flicker) if alarm else 0.0
	for i in _look.white_lights.size():
		_look.white_lights[i].light_energy = ((0.9 * flicker) if alarm else 2.1) * _leak.light_factor(i)
	_look.alarm_material.emission_energy_multiplier = 4.0 * pulse if alarm else 0.2
	if _overlay:
		_overlay.color.a = 0.13 * pulse if _phase == Phase.COUNTDOWN else 0.0
	if _camera and _under:
		var room := Rules.room_at(_camera.global_position)
		var below := room >= 0 and _camera.global_position.y < _water_level[room] * Look.WATER_FULL
		_under.color.a = move_toward(_under.color.a, 0.38 if below else 0.0, delta * 3.0)
	# Erwischte gehen unter und verschwinden
	for id: int in _sinking.keys():
		_sinking[id] -= delta
		if _sinking[id] <= 0.0:
			_sinking.erase(id)
			var avatar := _avatars.get_avatar(id)
			if avatar:
				avatar.visible = false


## Wem man beim Zuschauen folgt: im Team-Modus zuerst den eigenen Leuten, solange noch einer im Trockenen ist.
func _watched() -> int:
	var list: Array = _alive
	if is_team_mode():
		var mates := _alive.filter(func(id: int) -> bool: return boat_of(id) == get_team_of(local_id()))
		list = mates if not mates.is_empty() else list
	return list[posmod(_spectate_index, list.size())]


func _update_camera() -> void:
	if _camera == null:
		return
	var own := _avatars.local_avatar
	if own and (_alive.has(own.player_id) or _sinking.has(own.player_id)):
		own.camera_yaw = _camera.yaw
		_camera.target = own
		return
	if _alive.is_empty() or _phase == Phase.OVER:
		return
	if Input.is_action_just_pressed("spectate_next"):
		_spectate_index += 1
	if Input.is_action_just_pressed("spectate_prev"):
		_spectate_index -= 1
	var watched := _watched()
	var target := _avatars.get_avatar(watched)
	show_spectating(watched)
	if target and _camera.target != target:
		_camera.target = target
		_camera.snap_to_target()


# --- HUD ---------------------------------------------------------------------------

func _build_hud() -> void:
	_overlay = ColorRect.new()
	_overlay.color = Color(1.0, 0.05, 0.02, 0.0)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.add_child(_overlay)
	_under = ColorRect.new()
	_under.color = Color(0.02, 0.42, 0.6, 0.0)
	_under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_under.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.add_child(_under)
	_title_label = _label(30, Color(1.0, 0.35, 0.3))
	PartyTheme.make_title(_title_label, 30, Color(1.0, 0.5, 0.42))
	_place(_title_label, 0.5, 0.0, -400, 14, 400, 60)
	_countdown_label = _label(72, Color.WHITE)
	PartyTheme.make_title(_countdown_label, 74, Color.WHITE)
	_place(_countdown_label, 0.5, 0.0, -120, 58, 120, 150)
	_countdown_label.add_to_group(HudKit.TOP_GROUP) # „Du schaust zu“ rückt darunter
	_status_label = _label(24, Color.WHITE)
	PartyTheme.make_title(_status_label, 22)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_place(_status_label, 0.0, 0.0, 20, 50, 420, 86)
	_center_label = _label(48, Color.WHITE)
	PartyTheme.make_title(_center_label, 44)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(_center_label, 0.5, 0.5, -560, -190, 560, 40)
	_room_label = _label(26, Color.WHITE)
	_place(_room_label, 0.5, 1.0, -500, -170, 500, -134)
	_hint_label = _label(20, Color(0.9, 0.9, 0.9))
	_place(_hint_label, 0.5, 1.0, -600, -202, 600, -172)
	var kit := HudKit.make(self)
	_boat = UbootHud.Boat.new()
	kit.add(_boat, HudKit.BOTTOM)
	_ring = UbootHud.Turning.new()
	kit.add(_ring, HudKit.CENTER, Vector2(0, 70))
	_heads = HudKit.Heads.new()
	_heads.max_width = 470.0 # neben dem Countdown bleiben
	kit.add(_heads, HudKit.TOP_LEFT, Vector2(0, 38))
	_feed = VBoxContainer.new()
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_feed, 1.0, 0.0, -420, 70, -20, 360)


func _label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", maxi(6, size / 5))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Control an einem Ankerpunkt (ax, ay als Anteil des Bildschirms) mit festen Abständen.
func _place(node: Control, ax: float, ay: float, left: float, top: float, right: float, bottom: float) -> void:
	node.anchor_left = ax
	node.anchor_right = ax
	node.anchor_top = ay
	node.anchor_bottom = ay
	node.offset_left = left
	node.offset_top = top
	node.offset_right = right
	node.offset_bottom = bottom
	_hud.add_child(node)


func _update_hud() -> void:
	if _status_label == null:
		return
	match _phase:
		Phase.COUNTDOWN:
			_title_label.text = "PROBEALARM! Ab in einen Raum!" if _practice.running else "TAUCHALARM! Ab in einen Raum!"
		Phase.FLOODING:
			_title_label.text = "Luken dicht!"
		Phase.DRAINING:
			_title_label.text = "Lenzpumpen laufen …"
		_:
			_title_label.text = ""
	_countdown_label.text = str(ceili(_countdown)) if _phase == Phase.COUNTDOWN else ""
	_status_label.text = tr("Runde %d · %d von %d übrig") % [maxi(_round, 1), _alive.size(), players.size()]
	if is_team_mode(): # wie viele es je Boot sind, zeigen die Köpfe darunter
		_status_label.text = tr("Runde %d · %d von %d Booten dicht") % [maxi(_round, 1), _dry_boats(_alive).size(), teams.size()]
	if _practice.running:
		_status_label.text = "Probealarm"
	_countdown_label.add_theme_color_override("font_color", HudKit.RED if _countdown < 5.0 else Color.WHITE)
	_heads.show_players(self, players.filter(func(id: int) -> bool: return not _alive.has(id)))
	# Wie viele stehen in welchem Raum?
	var rooms: Array = [[], [], [], []]
	for id in _alive:
		var avatar := _avatars.get_avatar(id)
		if avatar and boat_of(id) == _shown_boat:
			var room := Rules.room_at(avatar.global_position)
			if room >= 0:
				rooms[room].append([NetworkManager.get_player_color(id), id == local_id()])
	var own := _avatars.local_avatar
	var own_room := -2
	if own and _alive.has(own.player_id):
		own_room = Rules.room_at(own.global_position)
	var water: Array = []
	for i in Rules.ROOMS.size():
		water.append(snappedf(_water_level[i], 0.02) if _flooded.has(i) else 0.0)
	_boat.set_state({ "rooms": rooms, "own": own_room, "water": water, "pressure": _revealed if _phase in [Phase.FLOODING, Phase.DRAINING] else [] })
	_ring.set_share(clampf(_turned / Rules.VALVE_TIME, 0.0, 1.0))
	if own_room >= 0:
		_room_label.text = tr("Du bist %s") % tr(Rules.ROOMS_IN[own_room])
		_room_label.add_theme_color_override("font_color", Color.WHITE)
	elif own_room == -1 and _phase != Phase.OVER:
		_room_label.text = "Du stehst in keinem Raum!"
		_room_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.3))
	else:
		_room_label.text = ""
	_hint_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	var spectating := own == null or not _alive.has(own.player_id)
	if _phase == Phase.OVER:
		_hint_label.text = ""
	elif spectating and not _alive.is_empty():
		var watched := get_player_name(_watched())
		var prefix := tr("Du bist raus!") if own else tr("Du schaust zu.")
		if own and is_team_mode() and boat_of(_watched()) == boat_of(own.player_id):
			prefix = tr("Du bist raus, dein Boot ist noch dicht!")
		_hint_label.text = tr("%s Du siehst %s zu  –  %s") % [prefix, watched, Keybinds.fill(tr("{spectate_prev} / {spectate_next}: wechseln"))]
	elif not _running or _phase == Phase.WAITING:
		_hint_label.text = "Gleich heult der Alarm: Schau dann, in welchem Raum es ruhig ist!"
	elif _note_left > 0.0 and _turned <= 0.0:
		_hint_label.text = _note
		_hint_label.add_theme_color_override("font_color", PartyTheme.GOLD)
	elif own_room >= 0 and _phase == Phase.COUNTDOWN and reading(own_room) >= 0 and Rules.valve_at(own.global_position) >= 0:
		var goal := tr(Rules.ROOMS_TO[Rules.valve_at(own.global_position)])
		if used(own_room):
			_hint_label.text = "Das Ventil in diesem Raum ist für diese Runde benutzt"
		elif reading(own_room) == 0:
			_hint_label.text = "Hier ist nichts zu schieben: Dieser Raum ist trocken"
		elif _turned > 0.0:
			_hint_label.text = tr("Der Druck läuft durchs Rohr %s …") % goal
		else:
			_hint_label.text = Keybinds.fill(tr("{interact} halten: Druck durchs Rohr %s schieben") % goal)
		if _denied > 0.0:
			_hint_label.add_theme_color_override("font_color", HudKit.RED)
	elif _practice.running and _phase == Phase.COUNTDOWN:
		_hint_label.text = "Schau in mehrere Räume: Trocken ist gut!"
	elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not NetworkManager.is_dedicated_server():
		_hint_label.text = "Klicken, um die Kamera mit der Maus zu steuern"
	else:
		_hint_label.text = ""


func _add_feed(text: String) -> void:
	if _feed == null:
		return
	var label := _label(20, Color.WHITE)
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_feed.add_child(label)
	var tween := label.create_tween()
	tween.tween_interval(4.0)
	tween.tween_property(label, "modulate:a", 0.0, 1.0)
	tween.tween_callback(label.queue_free)


## Kurze Meldung über das Ventil, da, wo sonst der Hinweis steht.
func _say(text: String) -> void:
	_note = text
	_note_left = 4.0
