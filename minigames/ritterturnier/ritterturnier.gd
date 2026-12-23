extends Minigame
## Ritterturnier: Lanzenstechen im K.-o.-Turnier. Immer zwei Ritter reiten auf einer Bahn mit
## Planke in der Mitte aufeinander zu, alle anderen sitzen auf der Tribüne. Während des Anritts
## pendelt ein Zeiger über das Schild des Gegners; wer die Lanze senkt ({primary} oder
## {jump}), legt sich fest. Mitte = Volltreffer (3), dann Treffer (2), Streifschuss (1),
## daneben (0). Ein Volltreffer wirft den Gegner vom Pferd (außer der trifft auch voll),
## sonst gewinnt nach drei Ritten die höhere Summe; bei Gleichstand gibt es ein Stechen.
## Wertung wie beim Showdown: wer weiter im Turnier kommt, ist besser. Nur solo.
##
## Server: Turnierbaum, Startzeit jedes Ritts, prüft die Lanze gegen die Zeit, die der
## Spieler gesehen hat (ritter_rules.gd). Clients: Pferde und Reiter als Funktion der
## Serverzeit (Uhrabgleich wie beim Showdown), Verfolgerkamera für die beiden Ritter,
## Tribünen-Kamera für alle anderen.
##
## Hilfen (minigames/shared/game_help.gd): Kennt ein Teilnehmer das Turnier noch nicht (lokal
## gemerkt, meldet sein Rechner in setup()), gibt es vor dem ersten Duell einen Probe-Ritt für alle:
## PRACTICE_TIME Sekunden lang pendelt bei jedem der eigene Zeiger, Drücken zeigt, was es gewesen
## wäre. Das zählt nicht und ändert die Turnierregeln nicht; so fliegt niemand raus, bevor er den
## Zeiger einmal ausprobiert hat.

const TournamentBye := preload("res://minigames/shared/tournament_bye.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")
const Horse := preload("res://minigames/showdown/horse.gd")
const ServerClock := preload("res://minigames/shared/server_clock.gd")
const Rules := preload("ritter_rules.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")

const INTRO_TIME := 3.0 # Ansage vor dem ersten Ritt eines Duells
const PASS_INTRO_TIME := 1.6 # vor jedem weiteren Ritt
const PASS_RESULT_TIME := 2.2 # Ergebnis eines Ritts
const RESULT_TIME := 3.0 # Ergebnis eines Duells
const CROWD := 9 # ab so vielen Spielern geht es schneller
const CROWD_INTRO_TIME := 2.0
const CROWD_RESULT_TIME := 2.5
## Der Server wertet die Lanze zu der Zeit, die der Spieler sah, aber nie weiter zurück.
const MAX_REWIND := 0.5
const LANCE_UP := 1.15 # Neigung der erhobenen Lanze (rad)
const LANCE_DOWN := 0.06
const LANCE_INWARD := 0.33 # gesenkt zeigt die Lanze so weit über die Planke
## Probe-Ritt vor dem ersten Duell (nur, wenn jemand das Turnier noch nicht kennt)
const PRACTICE_TIME := 10.0
## Nach einem Probe-Stoß so lange das Ergebnis zeigen, dann pendelt der Zeiger wieder
const PRACTICE_SHOW := 1.0

enum State { WAITING, INTRO, CHARGE, PASS_RESULT, RESULT, DONE, PRACTICE }

var _state := State.WAITING
var _timer := 0.0
var _duel: Array[int] = [] # die beiden aktuellen Ritter (Index 0 reitet nach +x)
var _characters: Dictionary = {} # Peer-ID -> Character
var _gear: Dictionary = {} # Peer-ID -> { "lance": Node3D, "tip": Node3D, "shield": Node3D, "helmet": Node3D }
var _seats: Array[Vector3] = []
var _start := 0.0 # Serverzeit, zu der der laufende Ritt losgeht
var _phases := [0.0, 0.0]
var _rate := Rules.BASE_RATE
var _zone_scale := 1.0 # Breite der Treffer-Zonen im laufenden Ritt
var _zone_rects: Array[ColorRect] = [] # Zonen des Zeigers, von außen nach innen
var _pass := 0
var _totals := [0, 0]
var _fallen := -1 # vom Pferd geworfen (Peer-ID)

# Server
var _bracket: Array[int] = []
var _pair_index := 0
var _next_round: Array[int] = []
var _tour_round := 0
var _score: Dictionary = {} # Peer-ID -> erreichte Turnierrunde
var _byes: Dictionary = {} # Peer-ID -> Freilose in diesem Minispiel
var _locks: Dictionary = {} # Index im Duell -> Zeigerwert
var _misses := [0.0, 0.0]
var _newcomers: Dictionary = {} # Peer-ID -> true: kennt das Turnier noch nicht

# Lokal
var _clock := ServerClock.new()
var _clock_left := 0.0
var _now := 0.0 # Serverzeit, die gerade zu sehen ist
var _camera: Camera3D
var _horses: Array[Horse] = []
var _locked_local := false
var _local_value := 0.0
var _is_bot := false
var _bot_offset := 0.0
var _bot_last := 0.0
var _broken: Dictionary = {} # Peer-ID -> Lanze in diesem Ritt zersplittert
var _falls: Dictionary = {} # Peer-ID -> Tween des Sturzes (wird beim Hinsetzen abgebrochen)
var _help: CanvasLayer
var _practice_left := 0.0
var _practice_time := 0.0 # Zeit des pendelnden Zeigers im Probe-Ritt
var _practice_phase := 0.0
var _practice_shown := 0.0 # > 0: Ergebnis des letzten Probe-Stoßes wird gezeigt

var _hud: CanvasLayer
var _center_label: Label
var _sub_label: Label
var _hint_label: Label
var _bracket_label: Label
var _score_label: Label
var _meter: Control
var _needle: ColorRect


# --- Lebenszyklus ----------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_is_bot = CmdLine.has_flag("bot") and not NetworkManager.is_dedicated_server()
	process_priority = 1 # nach den Figuren, deren Beine die Reithaltung überschreibt
	_build_lists()
	_build_tribune()
	for id in p_players:
		var character: Character = CharacterScene.instantiate()
		add_child(character)
		character.setup_for_player(id)
		_characters[id] = character
		_add_gear(id, character)
		_score[id] = 0
		_seat(id)
	_help = GameHelp.make(self, "ritterturnier")
	if NetworkManager.is_dedicated_server():
		return
	if is_participant() and not _is_bot:
		rpc_server(&"_rpc_newcomer", GameHelp.is_new("ritterturnier"))
	_build_horses()
	_camera = Camera3D.new()
	_camera.far = 400.0
	add_child(_camera)
	_camera.make_current()
	_build_hud()
	_tribune_camera()
	_center_label.text = "Ritterturnier"
	_sub_label.text = "Gleich beginnt das Turnier …"


func start() -> void:
	MinigameMusic.play(self, MinigameMusic.TOURNAMENT, -5.0, 5.0) # 5 dB lauter abgemischt als die Rennmusik
	if is_server():
		var order := players.duplicate()
		order.shuffle()
		_bracket.assign(order)
		_tour_round = 1
		_pair_index = 0
		_next_round.clear()
		var practice: bool = _newcomers.keys().any(func(id: int) -> bool: return NetworkManager.players.has(id))
		if practice:
			_state = State.PRACTICE
			_timer = PRACTICE_TIME
			rpc_clients(&"_rpc_practice", PRACTICE_TIME)
			_on_practice(PRACTICE_TIME)
		else:
			_next_duel()
	_help.intro("Senk die Lanze, wenn der Zeiger in der blauen Mitte steht!",
			"K.-o.-Turnier: Wer sein Duell verliert, schaut ab da zu.", Color(1, 0.6, 0.5), [
				"Immer zwei Ritter reiten gegeneinander, alle anderen sitzen auf der Tribüne.",
				"Unten pendelt ein Zeiger: {primary} oder {jump} drücken, wenn er in der blauen Mitte steht. Nur einmal pro Ritt!",
				"Volltreffer wirft vom Pferd, sonst zählen die Punkte aus drei Ritten.",
			])


## Client meldet, ob sein Spieler das Turnier schon kennt (aus setup(), vor dem Start).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_newcomer(is_new: bool) -> void:
	var id := get_sender_id()
	if is_server() and is_new and players.has(id) and _state == State.WAITING:
		_newcomers[id] = true


func on_player_left(id: int) -> void:
	if not is_server():
		return
	rpc_clients(&"_rpc_player_left", id)
	_on_player_left(id)
	if _duel.has(id) and _state in [State.INTRO, State.CHARGE, State.PASS_RESULT]:
		var other := _duel[1 - _duel.find(id)]
		_end_duel(other, id, "%s ist weg." % get_player_name(id))
		return
	var index := _bracket.find(id)
	if index >= _pair_index * 2:
		_bracket.remove_at(index)
	_next_round.erase(id)


func force_finish() -> void:
	_finish_tournament()


func _process(delta: float) -> void:
	if not is_server():
		_clock.tick(delta)
		_clock_left -= delta
		if _clock_left <= 0.0:
			_clock_left = 0.3 if not _clock.is_settled() else 2.0
			rpc_server(&"_rpc_ask_time", ServerClock.local())
	_now = _server_time()
	if is_server():
		_server_tick(delta)
	_ride_tick()
	if _camera:
		_local_tick(delta)


func _server_tick(delta: float) -> void:
	match _state:
		State.PRACTICE:
			_timer -= delta
			if _timer <= 0.0:
				_next_duel()
		State.INTRO:
			if _now >= _start:
				_state = State.CHARGE
		State.CHARGE:
			if _now >= _start + Rules.IMPACT:
				_impact()
		State.PASS_RESULT, State.RESULT:
			_timer -= delta
			if _timer <= 0.0:
				if _state == State.RESULT:
					_next_duel()
				else:
					_start_pass("")


# --- Server: Turnier --------------------------------------------------------------------

func _next_duel() -> void:
	if _state == State.DONE:
		return
	# Nur noch Spieler, die noch da sind. Wer schon dran war, bleibt stehen, sonst verrutschen die Paare
	var played := _bracket.slice(0, _pair_index * 2)
	var waiting := _bracket.slice(_pair_index * 2).filter(func(id: int) -> bool: return NetworkManager.players.has(id))
	_bracket.assign(played + waiting)
	while true:
		var a_index := _pair_index * 2
		if a_index >= _bracket.size():
			if _next_round.size() <= 1:
				_finish_tournament()
				return
			_bracket.assign(_next_round)
			_next_round.clear()
			TournamentBye.arrange(_bracket, _byes)
			_pair_index = 0
			_tour_round += 1
			continue
		if a_index + 1 >= _bracket.size():
			var lucky := _bracket[a_index]
			_next_round.append(lucky)
			_byes[lucky] = int(_byes.get(lucky, 0)) + 1
			_score[lucky] = _tour_round
			_pair_index += 1
			rpc_clients(&"_rpc_message", "%s hat ein Freilos." % get_player_name(lucky))
			_on_message("%s hat ein Freilos." % get_player_name(lucky))
			continue
		_pair_index += 1
		_duel.assign([_bracket[a_index], _bracket[a_index + 1]])
		_pass = 0
		_totals = [0, 0]
		_misses = [0.0, 0.0]
		_start_pass("")
		return


func _is_crowd() -> bool:
	return players.size() >= CROWD


## Neuer Ritt des laufenden Duells (_duel, _pass sind gesetzt).
func _start_pass(note: String) -> void:
	_state = State.INTRO
	_locks.clear()
	var wait := PASS_INTRO_TIME
	if _pass == 0:
		wait = CROWD_INTRO_TIME if _is_crowd() else INTRO_TIME
	var data := { "a": _duel[0], "b": _duel[1], "pass": _pass, "start": _server_time() + wait,
			"phases": [randf(), randf()], "rate": Rules.rate(_pass), "zone": Rules.zone_scale(_tour_round, _pass), "totals": _totals.duplicate(),
			"note": note, "round": _tour_round, "bracket": _bracket_text() }
	_on_pass(data)
	rpc_clients(&"_rpc_pass", data)


## Lanze senken. time: die Serverzeit, die der Spieler dabei sah.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_lock(time: float) -> void:
	if not is_server() or not is_finite(time):
		return
	var id := get_sender_id()
	var index := _duel.find(id)
	var now := _server_time()
	var charging := _state == State.CHARGE or (_state == State.INTRO and now >= _start - 0.05)
	if index < 0 or _locks.has(index) or not charging:
		return
	var t := clampf(time, maxf(now - MAX_REWIND, _start), minf(now, _start + Rules.IMPACT))
	_locks[index] = Rules.aim(_phases[index], _rate, t - _start)
	rpc_clients(&"_rpc_locked", id)
	_on_locked(id)


func _impact() -> void:
	_state = State.PASS_RESULT
	_timer = PASS_RESULT_TIME
	var values := [0.0, 0.0]
	var locked := [false, false]
	var pts := [0, 0]
	for i in 2:
		locked[i] = _locks.has(i)
		values[i] = _locks.get(i, Rules.NO_LANCE)
		pts[i] = Rules.points(values[i], _zone_scale) if locked[i] else 0
		_totals[i] += pts[i]
		_misses[i] += absf(values[i]) if locked[i] else Rules.NO_LANCE
	_pass += 1
	var down := Rules.unhorsed(pts[0], pts[1])
	var data := { "pass": _pass, "values": values, "locked": locked, "points": pts, "totals": _totals.duplicate(), "down": down }
	_on_impact(data)
	rpc_clients(&"_rpc_impact", data)
	if down >= 0:
		_end_duel(_duel[1 - down], _duel[down], "%s stößt %s mit einem Volltreffer vom Pferd!" % [
				get_player_name(_duel[1 - down]), get_player_name(_duel[down])])
		return
	var winner := Rules.decide(_totals, _misses, _pass)
	if winner == -2:
		winner = randi() % 2
		_end_duel(_duel[winner], _duel[1 - winner], "Völlig gleich – das Los entscheidet für %s." % get_player_name(_duel[winner]))
	elif winner >= 0:
		var how := "%d : %d Punkte" % [_totals[winner], _totals[1 - winner]]
		if _totals[0] == _totals[1]:
			how = "gleiche Punkte, aber genauer gezielt"
		_end_duel(_duel[winner], _duel[1 - winner], "%s gewinnt nach %d Ritten (%s)." % [get_player_name(_duel[winner]), _pass, how])


func _end_duel(winner: int, loser: int, text: String) -> void:
	if _state == State.RESULT or _state == State.DONE:
		return
	_state = State.RESULT
	_timer = PASS_RESULT_TIME + (CROWD_RESULT_TIME if _is_crowd() else RESULT_TIME)
	_next_round.append(winner)
	_score[winner] = _tour_round
	_score[loser] = _tour_round - 1
	NetworkManager.log_info("Ritterturnier: %s besiegt %s (%s)" % [get_player_name(winner), get_player_name(loser), text])
	_on_result(winner, loser, text)
	rpc_clients(&"_rpc_result", winner, loser, text)


func _finish_tournament() -> void:
	if _state == State.DONE or not is_server():
		return
	_state = State.DONE
	var champion := -1
	if _next_round.size() == 1 and _pair_index * 2 >= _bracket.size():
		champion = _next_round[0]
	if champion >= 0:
		_score[champion] = 1000
	var text := "%s ist Turniersieger!" % get_player_name(champion) if champion >= 0 else "Turnier vorbei"
	NetworkManager.log_info("Ritterturnier: %s" % text)
	_on_game_over(text, champion)
	rpc_clients(&"_rpc_game_over", text, champion)
	finish(make_ranking(_score))


func _bracket_text() -> String:
	var lines: Array[String] = ["Turnier – Runde %d" % _tour_round]
	for i in range(0, _bracket.size(), 2):
		if i + 1 < _bracket.size():
			lines.append("%s  vs  %s" % [get_player_name(_bracket[i]), get_player_name(_bracket[i + 1])])
		else:
			lines.append("%s  (Freilos)" % get_player_name(_bracket[i]))
	return "\n".join(lines)


# --- Uhr ---------------------------------------------------------------------------------

func _server_time() -> float:
	return ServerClock.local() if is_server() else _clock.now(ServerClock.local())


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_ask_time(sent: float) -> void:
	var id := get_sender_id()
	if is_server() and GameManager.get_viewers().has(id) and NetworkManager.is_peer_connected(id):
		_rpc_time.rpc_id(id, sent, ServerClock.local())


@rpc("authority", "call_remote", "unreliable")
func _rpc_time(sent: float, server_time: float) -> void:
	_clock.add_sample(sent, server_time, ServerClock.local())


# --- Ereignisse (Server direkt, Clients per RPC) -----------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_practice(seconds: float) -> void:
	_on_practice(seconds)


@rpc("authority", "call_remote", "reliable")
func _rpc_pass(data: Dictionary) -> void:
	_on_pass(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_locked(id: int) -> void:
	_on_locked(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_impact(data: Dictionary) -> void:
	_on_impact(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_result(winner: int, loser: int, text: String) -> void:
	_on_result(winner, loser, text)


@rpc("authority", "call_remote", "reliable")
func _rpc_message(text: String) -> void:
	_on_message(text)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(text: String, champion: int) -> void:
	_on_game_over(text, champion)


func _on_pass(data: Dictionary) -> void:
	_state = State.INTRO
	var a: int = data["a"]
	var b: int = data["b"]
	_duel.assign([a, b])
	_pass = data["pass"]
	_start = data["start"]
	_phases = data["phases"]
	_rate = data["rate"]
	_zone_scale = data["zone"]
	_layout_zones()
	_totals = data["totals"]
	_fallen = -1
	_broken.clear()
	if not is_server():
		_clock.guess(_start - (INTRO_TIME if _pass == 0 else PASS_INTRO_TIME), ServerClock.local())
	for id: int in _characters:
		if id != a and id != b:
			_seat(id)
	for i in 2:
		var c: Character = _characters.get(_duel[i])
		if c == null:
			continue
		var fall: Tween = _falls.get(_duel[i])
		if fall and fall.is_valid():
			fall.kill()
		c.rotation = Vector3(0, Rules.heading(i), 0)
		c.anim = "idle"
		c.visible = true
		_show_gear(_duel[i], true)
		_set_lance(_duel[i], false)
		_set_legs(c, true)
	for i in _horses.size():
		_horses[i].set_blanket(NetworkManager.get_player_color(_duel[i]) if _characters.has(_duel[i]) else Color.GRAY)
		_horses[i].visible = true
	_ride_tick()
	if _camera == null:
		return
	_locked_local = false
	_bot_offset = randf_range(-1.0, 1.0) * BotLevel.aim_error(0.08)
	_bot_last = 0.0
	var me := _duel.find(local_id())
	if me < 0:
		_tribune_camera()
	_center_label.text = "%s  gegen  %s" % [get_player_name(a), get_player_name(b)]
	_center_label.modulate = Color.WHITE
	if data["note"] != "":
		_sub_label.text = data["note"]
	elif _pass >= Rules.PASSES:
		_sub_label.text = "Gleichstand – Stechen!"
	elif _pass == 0:
		_sub_label.text = "Runde %d" % data["round"]
	else:
		_sub_label.text = "Ritt %d von %d" % [_pass + 1, Rules.PASSES]
	_bracket_label.text = data["bracket"]
	_update_score()
	_meter.visible = me >= 0
	_needle.color = Color.WHITE
	if me >= 0 and _pass == 0:
		_help.explain_once("eigenes_duell", "Dein Duell! Zeiger in die blaue Mitte, dann {primary} oder {jump}.")


## Probe-Ritt: Jeder Teilnehmer übt mit dem eigenen Zeiger, nichts zählt.
func _on_practice(seconds: float) -> void:
	_state = State.PRACTICE
	if _camera == null:
		return
	_practice_left = seconds
	_practice_time = 0.0
	_practice_shown = 0.0
	_practice_phase = randf()
	_zone_scale = Rules.zone_scale(1, 0)
	_layout_zones()
	_tribune_camera()
	_center_label.text = "Probe-Ritt"
	_center_label.modulate = Color(0.55, 0.85, 1.0)
	_sub_label.text = "Alle üben gleichzeitig. Das zählt noch nicht!"
	_meter.visible = is_participant()
	_needle.color = Color.WHITE


## Lokal: Zeiger im Probe-Ritt bewegen, Restzeit anzeigen.
func _practice_tick(delta: float) -> void:
	_practice_left = maxf(0.0, _practice_left - delta)
	_center_label.text = "Probe-Ritt  ·  %d" % ceili(_practice_left)
	if _practice_shown > 0.0:
		_practice_shown -= delta
		if _practice_shown <= 0.0:
			_practice_time = 0.0
			_practice_phase = randf()
			_needle.color = Color.WHITE
		return
	_practice_time += delta
	_set_needle(Rules.aim(_practice_phase, Rules.BASE_RATE, _practice_time))


func _practice_lock() -> void:
	if _practice_shown > 0.0 or _practice_left <= 0.0:
		return
	var value := Rules.aim(_practice_phase, Rules.BASE_RATE, _practice_time)
	var pts := Rules.points(value, _zone_scale)
	_set_needle(value)
	_needle.color = Color(1, 0.85, 0.3)
	_practice_shown = PRACTICE_SHOW
	_sub_label.text = "%s! %s" % [Rules.points_text(value, true, _zone_scale),
			"So wirfst du ihn vom Pferd." if pts == 3 else "Ziel: die blaue Mitte."]
	Sfx.play("richtig" if pts >= 2 else "daneben", -8.0)


func _set_needle(value: float) -> void:
	_needle.position.x = (value + 1.0) / 2.0 * _meter.size.x - _needle.size.x / 2.0


func _on_locked(id: int) -> void:
	_set_lance(id, true)


func _on_impact(data: Dictionary) -> void:
	_state = State.PASS_RESULT
	_totals = data["totals"]
	var pts: Array = data["points"]
	var values: Array = data["values"]
	var locked: Array = data["locked"]
	# Auf jedem Rechner dieselbe Zeile (der Netztest vergleicht sie)
	NetworkManager.log_info("Ritterturnier: Ritt %d, %s %d (%s), %s %d (%s)" % [data["pass"], get_player_name(_duel[0]), pts[0],
			Rules.points_text(values[0], locked[0], _zone_scale), get_player_name(_duel[1]), pts[1], Rules.points_text(values[1], locked[1], _zone_scale)])
	for i in 2:
		if not locked[i]:
			continue
		_set_lance(_duel[i], true, values[i])
		if pts[i] > 0:
			_splinter(_duel[i], _duel[1 - i], pts[i])
	var down: int = data["down"]
	if down >= 0:
		_unhorse(_duel[down], down)
	if _camera == null:
		return
	if down >= 0:
		_help.explain_once("abwurf", "Volltreffer wirft vom Pferd: Das Duell ist sofort entschieden!")
	var lines: Array[String] = []
	for i in 2:
		lines.append("%s: %s (%d)" % [get_player_name(_duel[i]), Rules.points_text(values[i], locked[i], _zone_scale), pts[i]])
	_center_label.text = "\n".join(lines)
	_center_label.modulate = Color(1, 0.85, 0.3) if pts.max() > 0 else Color.WHITE
	_sub_label.text = ""
	_update_score()
	_meter.visible = false
	if pts.max() > 0:
		Sfx.play_at("kart_crash", Vector3(0, 1.5, 0), -4.0, 40.0)


func _on_result(winner: int, loser: int, text: String) -> void:
	_state = State.RESULT
	var w: Character = _characters.get(winner)
	if w:
		w.anim = "cheer"
	if _fallen != loser:
		var l: Character = _characters.get(loser)
		if l:
			l.anim = "sit"
	if _camera == null:
		return
	_meter.visible = false
	_center_label.text = "%s gewinnt!" % get_player_name(winner)
	_center_label.modulate = Color(1, 0.85, 0.3)
	_sub_label.text = text
	if loser == local_id():
		_help.explain_once("raus", "Ausgeschieden. Von der Tribüne siehst du, wie die anderen es machen.")


func _on_message(text: String) -> void:
	if _sub_label:
		_sub_label.text = text


func _on_player_left(id: int) -> void:
	var c: Character = _characters.get(id)
	if c:
		c.queue_free()
	_characters.erase(id)
	_gear.erase(id)


func _on_game_over(text: String, champion: int) -> void:
	_state = State.DONE
	_fallen = -1
	for horse in _horses:
		horse.visible = false
	for id: int in _characters:
		_seat(id)
	var c: Character = _characters.get(champion)
	if c:
		c.position = Vector3(0, 0, 4.0)
		c.rotation = Vector3(0, PI, 0) # Figur blickt nach -Z, Tribüne und Kamera liegen bei +Z
		c.anim = "cheer"
		_show_gear(champion, true)
		_set_lance(champion, false)
	if _camera == null:
		return
	_help.clear()
	_meter.visible = false
	_tribune_camera()
	_center_label.text = text
	_center_label.modulate = Color(1, 0.85, 0.3)
	_sub_label.text = ""
	Sfx.play("jubel", -6.0)


# --- Reiten (alle Rechner) -----------------------------------------------------------------

func _elapsed() -> float:
	return _now - _start


## Pferde und Reiter an die Stelle, die zur Serverzeit gehört.
func _ride_tick() -> void:
	if _duel.size() != 2 or _state in [State.WAITING, State.DONE]:
		return
	var elapsed := _elapsed()
	var pace := Rules.pace(elapsed)
	for i in 2:
		var ground := Rules.ground(i, elapsed)
		var bob := absf(sin(Rules.distance(elapsed) * 1.1)) * 0.12 * pace
		if i < _horses.size():
			_horses[i].position = ground
			_horses[i].rotation.y = Rules.heading(i)
			_horses[i].pose(Rules.distance(elapsed) * 1.1, pace, bob)
		var c: Character = _characters.get(_duel[i])
		if c and _duel[i] != _fallen:
			c.position = ground + Vector3.UP * (Rules.RIDER_HEIGHT + bob)
			_set_legs(c, true)


## Beine links und rechts am Pferd (wie beim Showdown).
func _set_legs(c: Character, mounted: bool) -> void:
	for side: int in [-1, 1]:
		var leg: Node3D = c.get_node("Model/LegL" if side < 0 else "Model/LegR")
		leg.position = Vector3(side * 0.16, 0.65, 0)
		leg.rotation = Vector3(0.3, 0, side * 0.5) if mounted else Vector3.ZERO


## Abgeworfen: kippt nach außen (weg von der Planke) zu Boden.
func _unhorse(id: int, index: int) -> void:
	var c: Character = _characters.get(id)
	if c == null:
		return
	_fallen = id
	_set_legs(c, false)
	c.anim = "fall"
	var out := Rules.LANE_SIDE * (1.0 if index == 0 else -1.0) * 2.2
	var tween := c.create_tween()
	_falls[id] = tween
	tween.tween_property(c, "position:z", out, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(c, "position:y", 0.3, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(c, "rotation:z", PI / 2.0 * (1.0 if index == 0 else -1.0), 0.6)
	Sfx.play_at("faellt", c.global_position, 0.0, 40.0)


# --- Lokal: Eingabe, Zeiger, Kamera, Bots ---------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _camera == null or _is_bot:
		return
	if _state == State.PRACTICE and is_participant():
		if event.is_action_pressed("primary") or event.is_action_pressed("jump"):
			_practice_lock()
		return
	if not _duel.has(local_id()):
		return
	if event.is_action_pressed("primary") or event.is_action_pressed("jump"):
		_try_lock()


func _try_lock() -> void:
	if _locked_local or not _state in [State.INTRO, State.CHARGE] or _elapsed() < 0.0 \
			or _elapsed() > Rules.IMPACT:
		return
	var me := _duel.find(local_id())
	if me < 0:
		return
	_locked_local = true
	_local_value = Rules.aim(_phases[me], _rate, _elapsed())
	_set_lance(local_id(), true)
	_needle.color = Color(1, 0.85, 0.3)
	rpc_server(&"_rpc_lock", _now)


func _local_tick(delta: float) -> void:
	if _state == State.PRACTICE:
		_practice_tick(delta)
		_update_hint(-1)
		return
	var me := _duel.find(local_id())
	if not is_server() and _state == State.INTRO and _elapsed() >= 0.0:
		_state = State.CHARGE
	if me >= 0 and _state in [State.INTRO, State.CHARGE, State.PASS_RESULT]:
		_chase_camera(me)
		_bot_tick(me)
		var value := _local_value if _locked_local else Rules.aim(_phases[me], _rate, maxf(0.0, _elapsed()))
		var width := _meter.size.x
		_needle.position.x = (value + 1.0) / 2.0 * width - _needle.size.x / 2.0
	_update_hint(me)


func _update_hint(me: int) -> void:
	if _state == State.PRACTICE:
		_hint_label.text = Keybinds.fill("Probe, zählt nicht: {primary} oder {jump} drücken, wenn der Zeiger in der blauen Mitte ist") \
				if is_participant() else "Die Ritter üben, gleich beginnt das Turnier."
		return
	if me < 0:
		_hint_label.text = "Du schaust von der Tribüne zu." if _state != State.DONE else ""
		return
	match _state:
		State.INTRO:
			_hint_label.text = Keybinds.fill("Gleich geht es los · {primary} oder {jump}: Lanze senken, wenn der Zeiger in der Mitte ist")
		State.CHARGE:
			_hint_label.text = "Lanze gesenkt!" if _locked_local else Keybinds.fill("{primary} oder {jump}: Lanze senken!")
		_:
			_hint_label.text = ""


## Testbot: senkt die Lanze, wenn der Zeiger die Mitte kreuzt, mit einem kleinen Zeitfehler
## nach Bot-Stärke. Wartet erst ein wenig, damit es nicht immer gleich aussieht.
func _bot_tick(me: int) -> void:
	if not _is_bot or _locked_local or _state != State.CHARGE:
		return
	var elapsed := _elapsed() + _bot_offset
	var value := Rules.aim(_phases[me], _rate, elapsed)
	var crossed := elapsed > 0.4 and _bot_last != 0.0 and value * _bot_last <= 0.0
	_bot_last = value
	if crossed or _elapsed() > Rules.IMPACT - 0.15:
		_try_lock()


func _chase_camera(me: int) -> void:
	var c: Character = _characters.get(_duel[me])
	if c == null:
		return
	var heading := Rules.heading(me)
	var forward := Vector3(-sin(heading), 0, -cos(heading))
	var right := Vector3(-forward.z, 0, forward.x) # weg von der Planke
	var base := Rules.ground(me, _elapsed())
	_camera.fov = 65.0
	_camera.global_position = base - forward * 4.6 + right * 0.2 + Vector3.UP * 3.2
	_camera.look_at(base + forward * 9.0 + Vector3.UP * 1.2)


func _tribune_camera() -> void:
	if _camera == null:
		return
	_camera.global_position = Vector3(0, 9.0, 13.5)
	_camera.look_at(Vector3(0, 0.5, -1.0))
	_camera.fov = 62.0


func _update_score() -> void:
	if _score_label == null or _duel.size() != 2:
		return
	_score_label.text = "%s  %d : %d  %s" % [get_player_name(_duel[0]), _totals[0], _totals[1], get_player_name(_duel[1])]


## Figur auf ihren Tribünenplatz setzen.
func _seat(id: int) -> void:
	var c: Character = _characters.get(id)
	if c == null:
		return
	var index := players.find(id)
	if index < 0 or _seats.is_empty():
		return
	var fall: Tween = _falls.get(id)
	if fall and fall.is_valid():
		fall.kill()
	_falls.erase(id)
	c.position = _seats[index % _seats.size()]
	c.rotation = Vector3.ZERO # Blick zur Bahn (-Z ist vorn, die Bahn liegt bei z = 0)
	c.anim = "sit"
	c.visible = true
	_set_legs(c, false)
	_show_gear(id, false)


# --- Ausrüstung ------------------------------------------------------------------------------

func _add_gear(id: int, character: Character) -> void:
	var model: Node3D = character.get_node("Model")
	var color := NetworkManager.get_player_color(id)
	var steel := Color(0.62, 0.64, 0.68)
	# Lanze: Drehpunkt an der rechten Hüfte, zeigt nach vorn (-Z)
	var lance := Node3D.new()
	lance.position = Vector3(0.42, 1.08, 0.1)
	model.add_child(lance)
	_cylinder(Vector3(0, 0, 0.2), 0.05, 0.7, Color(0.4, 0.26, 0.15), lance, -1.0, true) # Griff
	_cylinder(Vector3(0, 0, -0.2), 0.2, 0.25, steel, lance, 0.04, true) # Brechscheibe
	var tip := Node3D.new()
	lance.add_child(tip)
	_cylinder(Vector3(0, 0, -1.6), 0.07, 2.8, color.lightened(0.2), tip, 0.03, true) # Schaft in Spielerfarbe
	_cylinder(Vector3(0, 0, -1.0), 0.072, 0.18, Color(0.95, 0.95, 0.95), tip, 0.068, true)
	_cylinder(Vector3(0, 0, -2.0), 0.055, 0.18, Color(0.95, 0.95, 0.95), tip, 0.05, true)
	_cylinder(Vector3(0, 0, -3.1), 0.035, 0.2, steel, tip, 0.0, true) # Spitze
	# Schild am linken Arm, außen in Spielerfarbe mit hellem Balken
	var shield := Node3D.new()
	shield.position = Vector3(-0.56, 1.12, -0.05)
	model.add_child(shield)
	_box(Vector3.ZERO, Vector3(0.07, 0.62, 0.5), color, -1, shield)
	_box(Vector3(-0.04, 0, 0), Vector3(0.02, 0.62, 0.12), color.lightened(0.55), -1, shield)
	_box(Vector3(-0.04, 0.0, 0), Vector3(0.02, 0.12, 0.5), color.lightened(0.55), -1, shield)
	# Helm mit Sehschlitz und Federbusch
	var helmet := Node3D.new()
	helmet.position = Vector3(0, 1.64, 0)
	model.add_child(helmet)
	_box(Vector3(0, 0.02, 0), Vector3(0.6, 0.58, 0.56), steel, -1, helmet)
	_box(Vector3(0, 0.06, -0.285), Vector3(0.44, 0.06, 0.02), Color(0.08, 0.08, 0.1), -1, helmet)
	_box(Vector3(0, 0.38, 0.05), Vector3(0.1, 0.22, 0.4), color, -1, helmet)
	_gear[id] = { "lance": lance, "tip": tip, "shield": shield, "helmet": helmet }
	_show_gear(id, false)


func _show_gear(id: int, on: bool) -> void:
	var gear: Dictionary = _gear.get(id, {})
	for key: String in gear:
		(gear[key] as Node3D).visible = on
	if on and gear.has("tip"):
		(gear["tip"] as Node3D).visible = true
		(gear["tip"] as Node3D).scale = Vector3.ONE


## Lanze erhoben oder gesenkt. aim: Zeigerwert, um den die gesenkte Lanze daneben zeigt.
func _set_lance(id: int, down: bool, aim := 0.0) -> void:
	var gear: Dictionary = _gear.get(id, {})
	if gear.is_empty():
		return
	var lance: Node3D = gear["lance"]
	var target := Vector3(LANCE_DOWN + aim * 0.12, LANCE_INWARD + aim * 0.18, 0) if down else Vector3(LANCE_UP, 0.08, 0)
	if not lance.is_inside_tree() or NetworkManager.is_dedicated_server():
		lance.rotation = target
		return
	var tween := lance.create_tween()
	tween.tween_property(lance, "rotation", target, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Lanze von shooter zersplittert am Schild von target.
func _splinter(shooter: int, target: int, pts: int) -> void:
	var gear: Dictionary = _gear.get(shooter, {})
	if gear.is_empty() or NetworkManager.is_dedicated_server() or not is_inside_tree():
		return
	(gear["tip"] as Node3D).scale = Vector3(1, 1, 0.35) # nur ein Stumpf bleibt
	_broken[shooter] = true
	var t: Character = _characters.get(target)
	var spot: Vector3 = t.global_position + Vector3.UP * 1.1 if t else Vector3(0, 1.5, 0)
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false # erst am Zielort starten, sonst pufft es am Ursprung (Kartenmitte)
	p.amount = 10 + pts * 8
	p.lifetime = 1.1
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.0 + pts
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.04, 0.04, 0.28)
	mesh.material = _flat(NetworkManager.get_player_color(shooter).lightened(0.3))
	p.mesh = mesh
	add_child(p)
	p.global_position = spot
	p.emitting = true
	get_tree().create_timer(1.6).timeout.connect(p.queue_free)
	Sfx.play_at("broeckeln", spot, 0.0, 40.0)


func _build_horses() -> void:
	for coat: Array in [[Color(0.32, 0.2, 0.12), Color(0.1, 0.07, 0.05)], [Color(0.86, 0.84, 0.8), Color(0.5, 0.48, 0.46)]]:
		var horse := Horse.new()
		add_child(horse)
		horse.build(coat[0], coat[1])
		horse.visible = false
		_horses.append(horse)


# --- Aufbau: Turnierplatz, Tribüne ---------------------------------------------------------

func _build_lists() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1415
	_box(Vector3(0, -0.25, 0), Vector3(240, 0.5, 240), Color(0.36, 0.55, 0.26), SurfaceMaterial.Kind.GRASS)
	# Sandbahn und Planke in der Mitte
	_box(Vector3(0, -0.24, 0), Vector3(Rules.LANE_HALF * 2.0 + 12.0, 0.5, 6.0), Color(0.78, 0.66, 0.46), SurfaceMaterial.Kind.DIRT)
	var length := Rules.LANE_HALF * 2.0 + 4.0
	_box(Vector3(0, 1.1, 0), Vector3(length, 0.14, 0.14), Color(0.45, 0.3, 0.18), SurfaceMaterial.Kind.WOOD)
	var posts := int(length / 2.0)
	for i in posts + 1:
		_box(Vector3(-length / 2.0 + i * length / posts, 0.55, 0), Vector3(0.16, 1.1, 0.16), Color(0.4, 0.27, 0.16), SurfaceMaterial.Kind.WOOD)
	for i in posts:
		var stripe := Color(0.85, 0.2, 0.2) if i % 2 == 0 else Color(0.95, 0.9, 0.8)
		_box(Vector3(-length / 2.0 + (i + 0.5) * length / posts, 0.65, 0), Vector3(length / posts - 0.18, 0.8, 0.06), stripe)
	# Zelte an beiden Enden
	for side: float in [-1.0, 1.0]:
		_tent(Vector3(side * (Rules.LANE_HALF + 7.0), 0, side * 4.0), Color(0.2, 0.35, 0.75) if side < 0 else Color(0.75, 0.2, 0.2))
	# Burgmauer im Hintergrund mit Türmen und Bannern
	var stone := Color(0.62, 0.6, 0.56)
	_box(Vector3(0, 4.0, -26.0), Vector3(90, 8.0, 3.0), stone, SurfaceMaterial.Kind.STONE)
	for i in 23:
		_box(Vector3(-44.0 + i * 4.0, 8.5, -26.5), Vector3(2.0, 1.0, 2.0), stone, SurfaceMaterial.Kind.STONE)
	for x: float in [-30.0, 0.0, 30.0]:
		_box(Vector3(x, 7.0, -26.5), Vector3(7.0, 14.0, 7.0), stone.darkened(0.08), SurfaceMaterial.Kind.STONE)
		var roof := _cylinder(Vector3(x, 16.5, -26.5), 5.2, 5.0, Color(0.55, 0.2, 0.18), self, 0.0)
		roof.mesh.radial_segments = 4
		roof.rotation.y = PI / 4.0
	var banners := [Color(0.85, 0.2, 0.2), Color(0.95, 0.8, 0.25), Color(0.2, 0.4, 0.8), Color(0.25, 0.6, 0.3)]
	for i in 8:
		_box(Vector3(-35.0 + i * 10.0, 5.0, -24.4), Vector3(2.0, 4.0, 0.08), banners[i % banners.size()])
	# Bäume rundherum
	for i in 34:
		var a := rng.randf() * TAU
		var r := rng.randf_range(38.0, 75.0)
		var pos := Vector3(cos(a) * r, 0, sin(a) * r)
		if pos.z < -22.0 and absf(pos.x) < 50.0:
			continue
		var h := rng.randf_range(2.0, 3.5)
		_box(pos + Vector3(0, h / 2.0, 0), Vector3(0.5, h, 0.5), Color(0.38, 0.25, 0.15), SurfaceMaterial.Kind.WOOD)
		_box(pos + Vector3(0, h + 1.2, 0), Vector3(2.6, 2.6, 2.6) * rng.randf_range(0.8, 1.2), Color(0.22, 0.45, 0.2), SurfaceMaterial.Kind.FOLIAGE)


func _tent(pos: Vector3, color: Color) -> void:
	var tent := Node3D.new()
	tent.position = pos
	add_child(tent)
	_cylinder(Vector3(0, 1.5, 0), 2.6, 3.0, Color(0.95, 0.92, 0.85), tent, -1.0, false, 12)
	_cylinder(Vector3(0, 3.9, 0), 2.9, 1.8, color, tent, 0.05, false, 12)
	_cylinder(Vector3(0, 5.2, 0), 0.05, 1.2, Color(0.35, 0.22, 0.14), tent)
	_box(Vector3(0.35, 5.6, 0), Vector3(0.7, 0.4, 0.04), color.lightened(0.3), -1, tent)


## Holztribüne auf der Südseite (z > 0) mit Dach, Blick zur Bahn. Legt die Sitzplätze an.
func _build_tribune() -> void:
	var wood := Color(0.52, 0.36, 0.22)
	for row in 3:
		var z := 6.0 + row * 1.4
		var y := 0.45 + row * 0.7
		_box(Vector3(0, y / 2.0, z), Vector3(16, y, 1.4), wood.darkened(0.12 * row), SurfaceMaterial.Kind.WOOD)
		_box(Vector3(0, y + 0.05, z + 0.25), Vector3(16, 0.1, 0.6), wood.lightened(0.1), SurfaceMaterial.Kind.WOOD)
		for i in 6:
			_seats.append(Vector3(-6.25 + i * 2.5 + (row % 2) * 0.6, y + 0.55, z + 0.2))
	# Wimpel nur an den Seiten, damit nichts zwischen Kamera und Bahn hängt
	for x: float in [-8.2, 8.2]:
		_box(Vector3(x, 2.6, 7.4), Vector3(0.2, 5.2, 0.2), wood.darkened(0.2), SurfaceMaterial.Kind.WOOD)
		_box(Vector3(x + signf(x) * 0.45, 4.6, 7.4), Vector3(0.8, 1.0, 0.05), Color(0.85, 0.2, 0.2))


# --- HUD -----------------------------------------------------------------------------

func _build_hud() -> void:
	_hud = CanvasLayer.new()
	add_child(_hud)
	_center_label = _label(34)
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_center_label.position = Vector2(-310, 70)
	_center_label.custom_minimum_size = Vector2(620, 0)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_center_label)
	_sub_label = _label(24)
	_sub_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_sub_label.position = Vector2(-310, 200)
	_sub_label.custom_minimum_size = Vector2(620, 0)
	_sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_sub_label)
	_hint_label = _label(20)
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-600, -46)
	_hint_label.custom_minimum_size = Vector2(1200, 0)
	_hud.add_child(_hint_label)
	_bracket_label = _label(18)
	_bracket_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_bracket_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_bracket_label.position = Vector2(20, 40)
	_bracket_label.custom_minimum_size = Vector2(300, 0)
	_hud.add_child(_bracket_label)
	_score_label = _label(24)
	_score_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_score_label.position = Vector2(-400, 24)
	_score_label.custom_minimum_size = Vector2(800, 0)
	_hud.add_child(_score_label)
	# Zielzeiger: Zonen von außen (daneben) nach innen (Volltreffer)
	_meter = Control.new()
	_meter.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_meter.size = Vector2(560, 34)
	_meter.position = Vector2(-280, -130)
	_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_meter)
	for zone: Array in [[1.0, Color(0.6, 0.15, 0.12)], [Rules.GRAZE, Color(0.85, 0.65, 0.15)],
			[Rules.GOOD, Color(0.3, 0.65, 0.25)], [Rules.FULL, Color(0.55, 0.85, 1.0)]]:
		var rect := ColorRect.new()
		rect.color = zone[1]
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_meter.add_child(rect)
		_zone_rects.append(rect)
	_layout_zones()
	_needle = ColorRect.new()
	_needle.size = Vector2(8, 52)
	_needle.position = Vector2(0, -9)
	_needle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter.add_child(_needle)
	_meter.visible = false


## Zonen des Zeigers in der aktuellen Breite (sie werden mit jedem Ritt schmaler).
func _layout_zones() -> void:
	var widths := [1.0, Rules.GRAZE * _zone_scale, Rules.GOOD * _zone_scale, Rules.FULL * _zone_scale]
	for i in _zone_rects.size():
		var rect := _zone_rects[i]
		rect.size = Vector2(_meter.size.x * widths[i], _meter.size.y)
		rect.position = Vector2((_meter.size.x - rect.size.x) / 2.0, 0)


func _label(size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


# --- Bausteine -----------------------------------------------------------------------

func _box(pos: Vector3, size: Vector3, color: Color, kind := -1, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = SurfaceMaterial.make(color, kind as SurfaceMaterial.Kind) if kind >= 0 else _flat(color)
	(parent if parent else self).add_child(mi)
	return mi


## Zylinder (top: Radius oben, -1 = wie unten). lying: liegt entlang Z (für die Lanze).
func _cylinder(pos: Vector3, radius: float, height: float, color: Color, parent: Node3D = null, top := -1.0,
		lying := false, segments := 8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius if top < 0.0 else top
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mi.mesh = mesh
	mi.position = pos
	if lying:
		mi.rotation.x = -PI / 2.0 # oben zeigt nach vorn (-Z)
	mi.material_override = _flat(color)
	(parent if parent else self).add_child(mi)
	return mi


var _flat_cache: Dictionary = {}


func _flat(color: Color) -> StandardMaterial3D:
	if not _flat_cache.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.6
		_flat_cache[color] = mat
	return _flat_cache[color]
