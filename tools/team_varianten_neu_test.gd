extends "res://tools/team_varianten_test.gd"
## Test: Team-Varianten, die es nur im Team-Modus der Partie gibt, zweiter Teil: Leck im U-Boot, Showdown, Ritterturnier,
## U-Boot im Dunkeln, Sniper vs Runner und Verstecken. Gemeinsame Regeln und die Hilfen stehen in tools/team_varianten_test.gd.
##   godot --headless --path . res://tools/team_varianten_neu_test.tscn
## Wertung, Teamzuordnung, ungleiche Teams, Verlassen mitten in der Runde, Anzeigen, und dass solo alles beim Alten ist.

const TeamDuels := preload("res://minigames/shared/team_duels.gd")
const Flood := preload("res://minigames/uboot_flut/uboot_rules.gd")


func _tests() -> Array[Callable]:
	return [_test_flood_sizes, _test_flood_boats, _test_flood_valve, _test_flood_end, _test_flood_leave, _test_flood_view, _test_flood_solo,
			_test_duel_plan, _test_duel_turns, _test_duel_decider, _test_duel_games, _test_duel_leave, _test_duel_solo,
			_test_sonar_mates, _test_sonar_score, _test_sonar_look, _test_sonar_sizes, _test_sonar_solo,
			_test_sniper_rounds, _test_sniper_score, _test_sniper_leave, _test_sniper_view, _test_sniper_solo,
			_test_hide_sizes, _test_hide_rounds, _test_hide_score, _test_hide_whistle, _test_hide_leave, _test_hide_view, _test_hide_bench]


# --- Leck im U-Boot --------------------------------------------------------------------------------------

func _in_room(id: int, room: int) -> void:
	_put(id, Flood.room_center(room) + Vector3(0, 0.05, 0) if room >= 0 else Flood.corridor_center(0))


## Eine Runde mit diesem Druck in allen Booten; rooms: Spieler -> Raum. Danach sind die Luken zu und die Erwischten raus.
func _flood_round(pressure: Array, rooms: Dictionary) -> void:
	_game._begin_round()
	_game._fill_boats(pressure)
	for id: int in rooms:
		_in_room(id, rooms[id])


func _flood_close() -> void:
	_game._close_hatches()
	_game._finish_round()


## Fairness: gleich große Teams und ein Spieler Unterschied (ab 2 je Team), sonst spielt jeder für sich.
func _test_flood_sizes() -> void:
	var info := MinigameRegistry.get_info("uboot_flut")
	for sizes: Array in [[3, 2], [4, 3], [3, 2, 2]]:
		_check(info.has_team_match_teams(Array(sizes, TYPE_INT, "", null)), "U-Boot: %s spielt einzeln" % [sizes])
	for sizes: Array in [[2, 1], [4, 2], [1, 5]]:
		_check(not info.has_team_match_teams(Array(sizes, TYPE_INT, "", null)), "U-Boot: %s spielt als Team" % [sizes])
	await _begin("uboot_flut", [0, 0, 1])
	_check(GameManager.is_average_round() and not _game.is_team_mode(), "U-Boot: 2 gegen 1 nicht im Durchschnitt")
	await _end()
	_done += 1


func _test_flood_boats() -> void:
	await _begin("uboot_flut", [0, 0, 0, 2, 2])
	_equal([_game.boat_of(1), _game.boat_of(4), _game._pressures.size()], [0, 1, 2], "U-Boot: Boote")
	# Der Druck ist zu Beginn überall gleich, und dieselben Lose fluten dieselben Räume
	for i in 20:
		_game._begin_round()
		_equal(_game._pressures[0], _game._pressures[1], "U-Boot: Druck zu Beginn")
		_check(not is_same(_game._pressures[0], _game._pressures[1]), "U-Boot: beide Boote teilen sich den Druck")
		for id in range(1, 6):
			_in_room(id, 0)
		_game._alive.assign([1, 2, 3, 4, 5])
		_game._close_hatches()
		_equal(_game._fates[0][0], _game._fates[1][0], "U-Boot: gleicher Druck, andere Räume geflutet")
	await _end()
	_done += 1


func _test_flood_valve() -> void:
	await _begin("uboot_flut", [0, 0, 1, 1])
	_flood_round([2, 1, 0, 0], { 1: 0, 2: 0, 3: 0, 4: 3 })
	_game._send_readings()
	_equal(_game.reading(0), 2, "U-Boot: eigener Druck")
	# Spieler 3 dreht in Boot 1; Boot 0 merkt davon nichts
	_put(3, Flood.valve_position(0, 1) - Vector3(0.6, 1.2, 0))
	_game._turning[3] = [0, 1, 0.0]
	_game._turn_valves(Flood.VALVE_TIME + 0.1)
	_equal(_game._pressures, [[2, 1, 0, 0], [1, 2, 0, 0]], "U-Boot: Druck nach dem Ventil")
	_check(_game._valves_used[1][0] and not _game._valves_used[0][0] and _game._may_turn(1, 0, 1) == (Flood.valve_at(_game._avatars.get_raw_position(1)) == 1),
			"U-Boot: Ventil im anderen Boot benutzt")
	_game._send_readings()
	_equal(_game.reading(0), 2, "U-Boot: Druck aus dem anderen Boot")
	_equal([_game._told[3], _game._told[1]], [[0, 1, true], [0, 2, false]], "U-Boot: gemeldeter Druck je Boot")
	await _end()
	_done += 1


func _test_flood_end() -> void:
	# Gold steht im sicheren Raum, Türkis im Gang: Türkis ist komplett weg, Gold gewinnt, auch der schon Erwischte
	await _begin("uboot_flut", [0, 0, 0, 1, 1])
	_flood_round([0, 3, 3, 3], { 1: 0, 2: -1, 3: -1, 4: -1, 5: -1 })
	_game._rng.seed = 3
	while Flood.pick_flooded(1, _game._pressures[0], _lots()).has(0):
		_game._rng.seed += 1
	_flood_close()
	_equal(_game._alive, [1] as Array[int], "U-Boot: Überlebende")
	_check(_game._phase == _game.Phase.OVER, "U-Boot: geht weiter, obwohl nur ein Boot dicht ist")
	_equal(_places_of_finale(), [[1, 2, 3], [4, 5]], "U-Boot: Rangliste")
	await _end()
	# Beide Boote laufen in derselben Runde ganz voll: gemeinsamer Sieg der Teams, die noch dabei waren
	await _begin("uboot_flut", [0, 0, 1, 1, 2, 2])
	_flood_round([1, 1, 1, 1], { 1: -1, 2: 0, 3: -1, 4: 0, 5: -1, 6: -1 })
	_game._alive_before.assign([1, 2, 3, 4, 5, 6])
	_game._eliminate([5, 6] as Array[int])
	_game._finish_round()
	_check(_game._phase == _game.Phase.DRAINING, "U-Boot: endet mit zwei Booten")
	_flood_round([1, 1, 1, 1], { 1: -1, 2: -1, 3: -1, 4: -1 })
	_flood_close()
	_equal(_places_of_finale(), [[1, 2, 3, 4], [5, 6]], "U-Boot: gemeinsamer Sieg")
	await _end()
	_done += 1


## Kopie des Zufalls, mit der man das Los der nächsten Runde vorhersieht.
func _lots() -> RandomNumberGenerator:
	var copy := RandomNumberGenerator.new()
	copy.seed = _game._rng.seed
	copy.state = _game._rng.state
	var lots := copy.randi()
	copy.seed = lots
	return copy


## Rangliste, die gerade im Schlussbild steht, sortiert je Platz.
func _places_of_finale() -> Array:
	_ranking = _game._finale._ranking if not _game._finale._ranking.is_empty() else _ranking
	return _places()


func _test_flood_leave() -> void:
	await _begin("uboot_flut", [0, 0, 1, 1])
	_game._begin_round()
	_leave(3)
	_check(_game._phase != _game.Phase.OVER, "U-Boot: endet, obwohl das Boot noch besetzt ist")
	_leave(4)
	_check(_game._phase == _game.Phase.OVER, "U-Boot: läuft mit einem Boot weiter")
	_equal(_places_of_finale()[0], [1, 2], "U-Boot: Sieger nach Weggang")
	await _end()
	# Zeit um: Alle Boote, in denen noch jemand ist, teilen sich den Sieg
	await _begin("uboot_flut", [0, 0, 1, 1, 2, 2])
	_game._begin_round()
	_game._eliminate([2, 5, 6] as Array[int])
	_game.force_finish()
	_equal(_places(), [[1, 2, 3, 4], [5, 6]], "U-Boot: Zeitlimit")
	await _end()
	_done += 1


## Man sieht nur das eigene Boot; wer raus ist, folgt zuerst den eigenen Leuten, danach dem anderen Boot.
func _test_flood_view() -> void:
	await _begin("uboot_flut", [0, 0, 1, 1])
	_flood_round([0, 0, 0, 0], { 1: 1, 2: 1, 3: 1, 4: 2 })
	_game._physics_process(0.01)
	_equal(_seen(), [1, 2], "U-Boot: sichtbare Figuren")
	_equal(_game._boat._state["rooms"][1].size(), 2, "U-Boot: Köpfe im Schnitt")
	_equal(_game._status_label.text, "Runde 1 · 2 von 2 Booten dicht", "U-Boot: Stand")
	_game._eliminate([1] as Array[int])
	_game._sinking.clear()
	_game._physics_process(0.01)
	_equal([_game._watched(), _game._shown_boat], [2, 0], "U-Boot: Zuschauen im eigenen Boot")
	_check(_game._hint_label.text.begins_with("Du bist raus, dein Boot ist noch dicht!"), "U-Boot: Hinweis „%s“" % _game._hint_label.text)
	_game._eliminate([2] as Array[int])
	_game._sinking.clear()
	_game._physics_process(0.01)
	_game._physics_process(0.01)
	_equal([_game._shown_boat, _seen()], [1, [3, 4]], "U-Boot: Blick ins andere Boot")
	await _end()
	_done += 1


func _seen() -> Array:
	return _game._avatars.avatars.keys().filter(func(id: int) -> bool: return _game._avatars.get_avatar(id).visible)


func _test_flood_solo() -> void:
	await _begin("uboot_flut", [], 4)
	var copy := RandomNumberGenerator.new() # solo dieselben Lose wie vor den Team-Varianten
	copy.seed = _game._rng.seed
	copy.state = _game._rng.state
	var wanted := Flood.pick_flooded(1, Flood.roll_pressure(copy), copy)
	_game._begin_round()
	_game._close_hatches()
	_equal(_game._flooded, wanted, "U-Boot solo: geflutete Räume")
	_game._alive.assign([1, 2, 3, 4])
	_game._phase = _game.Phase.DRAINING
	_game._round = 0
	_flood_round([0, 3, 3, 3], { 1: 0, 2: -1, 3: -1, 4: -1 })
	_equal([_game._pressures.size(), _game.boat_of(3)], [1, 0], "U-Boot solo: Boote")
	_game._physics_process(0.01)
	_equal(_seen(), [1, 2, 3, 4], "U-Boot solo: sichtbare Figuren")
	_equal(_game._status_label.text, "Runde 1 · 4 von 4 übrig", "U-Boot solo: Stand")
	_game._eliminate([2] as Array[int])
	_check(not _game._hint_label.text.contains("Boot ist"), "U-Boot solo: Hinweis")
	await _end()
	_done += 1


# --- Duelle Team gegen Team (Showdown, Ritterturnier) -----------------------------------------------------

## Jede Paarung gleich oft, jedes Team gleich viele Duelle, jeder kommt dran, und nie mehr als MAX_DUELS.
func _test_duel_plan() -> void:
	for sizes: Array in [[1, 1], [2, 2], [3, 2], [4, 3], [6, 6], [11, 1], [2, 2, 2], [4, 4, 4], [3, 2, 1], [10, 1, 1], [3, 3, 3, 3], [2, 1, 1, 1], [9, 1, 1, 1]]:
		var plan := TeamDuels.schedule(sizes)
		var per_team := []
		per_team.resize(sizes.size())
		per_team.fill(0)
		var pairs := {}
		for pair: Array in plan:
			for team: int in pair:
				per_team[team] += 1
			var sorted := pair.duplicate()
			sorted.sort()
			pairs[sorted] = pairs.get(sorted, 0) + 1
		_check(plan.size() <= TeamDuels.MAX_DUELS and per_team.min() == per_team.max(), "Duelle %s: je Team %s" % [sizes, per_team])
		_check(pairs.values().min() == pairs.values().max() and pairs.size() == sizes.size() * (sizes.size() - 1) / 2, "Duelle %s: Paarungen %s" % [sizes, pairs])
		_check(sizes.max() <= per_team[0] or sizes.max() > 8, "Duelle %s: nicht jeder kommt dran" % [sizes])
		_check(sizes.size() > 2 or plan.size() % 2 == 1, "Duelle %s: gerade Zahl, das gibt Gleichstände" % [sizes])
	_done += 1


func _test_duel_turns() -> void:
	var here := func(_id: int) -> bool: return true
	var duels := TeamDuels.new([[1, 2, 3], [4, 5]])
	var fought := {}
	while true:
		var pair := duels.next(here)
		if pair.is_empty():
			break
		_check((pair[0] <= 3) != (pair[1] <= 3), "Duelle: %s aus demselben Team" % [pair])
		for id: int in pair:
			fought[id] = fought.get(id, 0) + 1
		duels.win(pair.min())
	_equal(fought.size(), 5, "Duelle: wer dran war")
	_equal(duels.wins, [3, 0] as Array[int], "Duelle: Punkte")
	_equal(duels.number, 3, "Duelle: gespielt")
	# 7 geplant: Bei 5 zu 0 ist es entschieden, aber der Sechste muss noch ran
	duels = TeamDuels.new([[1, 2, 3, 4, 5, 6], [7, 8, 9, 10, 11, 12]])
	while true:
		var pair := duels.next(here)
		if pair.is_empty():
			break
		duels.win(pair.min())
	_equal(duels.number, 6, "Duelle: Abbruch, sobald entschieden und alle dran waren")
	_done += 1


func _test_duel_decider() -> void:
	var here := func(_id: int) -> bool: return true
	# Drei Teams: Gold schlägt niemanden mehr als Türkis, beide vorn mit 3 -> Stechen
	var duels := TeamDuels.new([[1], [2], [3]])
	var number := 0
	while true:
		var pair := duels.next(here)
		if pair.is_empty():
			break
		number += 1
		if duels.decider:
			var sorted := pair.duplicate()
			sorted.sort()
			_equal(sorted, [1, 2], "Duelle: Stechen")
			duels.win(2)
		elif pair.has(3):
			duels.win(pair.min())
		else:
			duels.win(1 if number < 4 else 2)
	_check(duels.decider and number == 7, "Duelle: kein Stechen nach %d" % number)
	_equal(duels.wins, [3, 4, 0] as Array[int], "Duelle: Punkte mit Stechen")
	_done += 1


func _next_duel() -> void:
	if not _game._duel.is_empty(): # ohne Probe läuft das erste schon
		return
	if _game.get("_practice"):
		_game._practice.stop(false)
	_game._next_duel()


## Alle Duelle zu Ende bringen; beats: func(a, b) -> Sieger.
func _play_duels(beats: Callable) -> int:
	var count := 0
	_next_duel()
	while _game._state != _game.State.DONE and count < 30:
		count += 1
		var a: int = _game._duel[0]
		var b: int = _game._duel[1]
		_check(_game.get_team_of(a) != _game.get_team_of(b), "Duell %d gegen %d im selben Team" % [a, b])
		var winner: int = beats.call(a, b)
		_game._state = _game.State.READY if _game.info.id == "showdown" else _game.State.CHARGE
		_game._end_duel(winner, b if winner == a else a, "Treffer")
		_game._next_duel()
	return count


func _test_duel_games() -> void:
	for id: String in ["showdown", "ritterturnier"]:
		# 3 gegen 2: Türkis gewinnt immer. Die Teamgröße zählt nicht
		await _begin(id, [0, 0, 0, 1, 1])
		_equal(_play_duels(func(a: int, b: int) -> int: return maxi(a, b)), 3, id + ": Duelle")
		_equal(_game._center_label.text, "Team Türkis gewinnt!", id + ": Siegtext")
		_equal(_game._sub_label.text, "3 : 0 Duelle", id + ": Stand am Ende")
		_equal(_game._sheet._lines[2], "Team Türkis: 3", id + ": letzter Punkt auf dem Blatt")
		_equal([_game._characters[4].anim, _game._characters[5].anim, _game._characters[1].anim], ["cheer", "cheer", "sit"], id + ": Jubel")
		_check(_game._characters[4].position.distance_to(_game._characters[5].position) > 0.8, id + ": Sieger stehen ineinander")
		_game.finish_now()
		_equal(_places(), [[4, 5], [1, 2, 3]], id + ": Rangliste")
		_equal(_team_places(), { 1: 1, 0: 2 }, id + ": Teamwertung")
		await _end()
		# Ansage und Blatt
		await _begin(id, [0, 2, 2])
		_next_duel()
		_equal(_game._sheet._lines[0], "Duell 1 von 3", id + ": Blatt")
		_equal([_game._sheet._lines[1], _game._sheet._lines[2]], ["Team Gold: 0", "Team Violett: 0"], id + ": Stand auf dem Blatt")
		_equal(_game._sheet._lines[3], _game._sheet._current, id + ": laufendes Duell nicht hervorgehoben")
		_check(_game._sub_label.text.contains("Team Gold  gegen  Team Violett") and _game._sub_label.text.contains("Duell 1 von 3"), id + ": Ansage „%s“" % _game._sub_label.text)
		await _end()
	_done += 1


func _test_duel_leave() -> void:
	for id: String in ["showdown", "ritterturnier"]:
		# Wer im Duell geht, verliert es; sein Team macht mit dem Rest weiter
		await _begin(id, [0, 0, 1, 1])
		_next_duel()
		var gone: int = _game._duel.filter(func(p: int) -> bool: return p <= 2)[0]
		_leave(gone)
		_equal(_game._duels.wins, [0, 1] as Array[int], id + ": Punkt nach Weggang")
		_game._next_duel()
		_check(not _game._duel.has(gone) and _game._state != _game.State.DONE, id + ": Weggegangener ist wieder dran")
		# Jetzt geht der Letzte: Das andere Team gewinnt
		_leave(3 - gone)
		_game._next_duel()
		_check(_game._state == _game.State.DONE, id + ": läuft gegen niemanden weiter")
		_game.finish_now()
		_equal(_team_places(), { 1: 1, 0: 0 }, id + ": Teamwertung ohne Gegner")
		await _end()
		# Das führende Team geht ganz: Es kommt trotzdem hinter die anderen
		await _begin(id, [0, 1, 2])
		_next_duel()
		_game._duels.wins.assign([5, 2, 0])
		_leave(1)
		_game.force_finish()
		_equal(_team_places(), { 1: 1, 2: 2, 0: 0 }, id + ": Führender ist weg")
		await _end()
	_done += 1


func _test_duel_solo() -> void:
	for id: String in ["showdown", "ritterturnier"]:
		await _begin(id, [], 4)
		_check(_game._duels == null, id + " solo: Duelle nach Teams")
		_next_duel()
		_check(_game._sheet._lines[0].begins_with("Turnier"), id + " solo: Blatt „%s“" % _game._sheet._lines[0])
		_equal(_game._sub_label.text, "Runde 1", id + " solo: Ansage")
		var order: Array = _game._bracket.duplicate()
		for i in 3:
			_game._state = _game.State.READY if id == "showdown" else _game.State.CHARGE
			_game._end_duel(_game._duel[0], _game._duel[1], "Treffer")
			_game._next_duel()
		_check(_game._state == _game.State.DONE, id + " solo: Turnier nicht zu Ende")
		_game.finish_now()
		_equal(_ranking[0], [order[0]], id + " solo: Sieger")
		_equal(_ranking.size(), 3, id + " solo: Plätze")
		await _end()
	_done += 1


# --- U-Boot im Dunkeln -----------------------------------------------------------------------------------

## Zwei Boote hintereinander vor einem Torpedo von shooter. Liefert, wen er trifft (-1 = keinen).
func _sonar_shot(shooter: int, target: int) -> bool:
	_game._rocks = []
	for id: int in _game._subs:
		_game._subs[id]["pos"] = Vector3(0, 0, 10.0 * id - 30.0)
		_game._subs[id]["shield"] = 0.0
	_game._subs[target]["pos"] = Vector3(12, 0, 0)
	var hp: int = _game._subs[target]["hp"]
	_game._torpedoes[99] = { "owner": shooter, "pos": Vector3(12, 0, 0), "yaw": 0.0, "age": 0.0 }
	var hit: bool = _game._server_torpedo_hit(99)
	_game._torpedoes.erase(99)
	return hit and _game._subs[target]["hp"] == hp - 1


func _test_sonar_mates() -> void:
	await _begin("uboot_sonar", [0, 0, 1, 1])
	_check(_game._are_mates(1, 2) and not _game._are_mates(1, 3) and not _game._are_mates(1, 1), "Sonar: wer zum Team gehört")
	_check(not _sonar_shot(1, 2), "Sonar: Torpedo trifft den Mitspieler")
	_check(_sonar_shot(1, 3) and _sonar_shot(3, 1), "Sonar: Torpedo trifft den Gegner nicht")
	# Der Torpedo läuft durch den Mitspieler hindurch und trifft den Gegner dahinter
	_game._subs[2]["pos"] = Vector3(0, 0, -5)
	_game._subs[4]["pos"] = Vector3(0, 0, -10)
	_game._subs[1]["pos"] = Vector3(0, 0, 0)
	_game._subs[3]["pos"] = Vector3(30, 0, 0)
	_game._on_torpedo(7, 1, Vector3(0, 0, -3), 0.0)
	for i in 60:
		_game._advance_torpedoes(1.0 / 60.0)
	_equal([_game._subs[2]["hp"], _game._subs[4]["hp"]], [2, 1], "Sonar: hinter dem Mitspieler")
	# Echos: der Ping eines Mitspielers deckt für das ganze Team auf, aber nie die eigenen Leute
	_game._on_ping(2, _game._subs[2]["pos"])
	for i in 20:
		_game._update_sonar(0.1)
	var found: Array = _game._echoes.map(func(echo: Dictionary) -> int: return echo["id"])
	found.sort()
	_equal(found, [3, 4], "Sonar: Echos aus dem Ping des Mitspielers")
	_game._echoes.clear()
	_game._on_ping(3, _game._subs[3]["pos"])
	for i in 20:
		_game._update_sonar(0.1)
	_check(_game._echoes.is_empty(), "Sonar: Echos aus dem Ping des Gegners")
	await _end()
	_done += 1


func _test_sonar_score() -> void:
	await _begin("uboot_sonar", [0, 0, 1, 1])
	# Der beste Einzelne ist in Gold, aber Türkis hat zusammen mehr
	for entry: Array in [[1, 4, 0], [2, 0, 5], [3, 3, 2], [4, 2, 2]]:
		_game._subs[entry[0]]["kills"] = entry[1]
		_game._subs[entry[0]]["deaths"] = entry[2]
	_game._update_hud(0.0)
	_equal(_game._board._teams.map(func(t: Dictionary) -> Array: return [t["team"], t["value"]]), [[1, 5], [0, 4]], "Sonar: Tafel")
	_game._finish_game()
	_equal(_places_of_finale(), [[3, 4], [1, 2]], "Sonar: Rangliste")
	await _end()
	# Gleich viele versenkt: wer seltener versenkt wurde
	await _begin("uboot_sonar", [0, 1])
	_game._subs[1].merge({ "kills": 2, "deaths": 3 }, true)
	_game._subs[2].merge({ "kills": 2, "deaths": 2 }, true)
	_game._finish_game()
	_equal(_places_of_finale(), [[2], [1]], "Sonar: Gleichstand")
	await _end()
	# Ein ganzes Team geht: Schluss
	await _begin("uboot_sonar", [0, 0, 1, 1])
	_leave(3)
	_check(_game._state == _game.State.FIGHT, "Sonar: endet, obwohl das Team noch fährt")
	_leave(4)
	_check(_game._state == _game.State.DONE, "Sonar: läuft ohne Gegner weiter")
	await _end()
	_done += 1


func _test_sonar_look() -> void:
	await _begin("uboot_sonar", [0, 1, 0, 1, 0, 1])
	# Teams liegen beim Start nebeneinander
	var gap := func(a: int, b: int) -> float: return (_game._subs[a]["pos"] as Vector3).distance_to(_game._subs[b]["pos"])
	_check(gap.call(1, 3) < gap.call(1, 4) and gap.call(3, 5) < gap.call(1, 4), "Sonar: Team startet verstreut")
	# Weit weg und ohne Ping: der Mitspieler ist zu sehen, der Gegner nicht
	for id in range(1, 7):
		_game._subs[id]["pos"] = Vector3(25.0 * id - 70.0, 0, 0)
	_game._update_visuals(0.0)
	_equal(_game._subs.keys().filter(func(id: int) -> bool: return (_game._subs[id]["look"]["root"] as Node3D).visible), [1, 3, 5], "Sonar: sichtbare Boote")
	_equal(_game._help.marker_count(), 2, "Sonar: Schilder über den eigenen Booten")
	# Rechts außer Sicht, in jeder Höhe: Der Pfeil bleibt neben der Tafel
	_game._subs[1].merge({ "pos": Vector3.ZERO, "yaw": 0.0 }, true)
	var shown := 0
	for z in range(-60, 21, 10):
		_game._subs[3]["pos"] = Vector3(60, 0, z)
		_game._subs[5]["pos"] = Vector3(45, 0, z)
		_game._update_visuals(0.0)
		_game._place_camera(0.0, true)
		await _frames(2)
		for marker: Dictionary in _game._help._markers:
			var arrow: Label = marker["edge"]
			shown += int(arrow.visible)
			_check(not arrow.visible or not arrow.get_global_rect().intersects(_game._board.get_global_rect()), "Sonar: Pfeil auf der Tafel (z = %d)" % z)
	_check(shown >= 9, "Sonar: kein Pfeil zu Mitspielern außer Sicht")
	await _end()
	_done += 1


func _test_sonar_sizes() -> void:
	await _begin("uboot_sonar", [0, 0, 0, 1, 1])
	_check(not _game.is_team_mode() and GameManager.is_average_round(), "Sonar: 3 gegen 2 als Team")
	_check(not _game._are_mates(1, 2) and _sonar_shot(1, 2), "Sonar: einzeln, aber Mitspieler geschützt")
	await _end()
	_done += 1


func _test_sonar_solo() -> void:
	await _begin("uboot_sonar", [], 4)
	_check(_game._help == null and _sonar_shot(1, 2), "Sonar solo: Schutz oder Schilder wie im Team")
	_game._update_hud(0.0)
	_check(_game._board._teams.is_empty(), "Sonar solo: Teams auf der Tafel")
	_equal([_game._start_place(0), _game._start_place(3)], [0, 3], "Sonar solo: Startplätze")
	await _end()
	_done += 1


# --- Sniper vs Runner ------------------------------------------------------------------------------------

const SniperRules := preload("res://minigames/runner_sniper/rules.gd")


## Jedes Team spielt beide Rollen gleich oft, und alles passt ins Zeitlimit.
func _test_sniper_rounds() -> void:
	var info := MinigameRegistry.get_info("runner_sniper")
	_check(not info.has_team_match_teams([3, 2] as Array[int]) and info.has_team_match_teams([2, 2] as Array[int]), "Sniper: erlaubte Teams")
	for picks: Array in [[0, 0, 1, 1], [0, 0, 0, 0, 1, 1, 1, 1], [0, 1, 2], [0, 0, 1, 1, 2, 2, 3, 3], [0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1]]:
		await _begin("runner_sniper", picks)
		var what := "Sniper %s" % [GameManager.teams.map(func(team: Array) -> int: return team.size())]
		var rounds: int = _game._round_count()
		_equal(rounds % _game.teams.size(), 0, what + ": Durchgänge")
		_check(rounds * (SniperRules.PREP_TIME + _game._round_time() + SniperRules.END_TIME) <= info.max_duration, what + ": passt nicht ins Zeitlimit")
		var sniped := {}
		var ran := {}
		for r in rounds:
			_equal(_game._round, r + 1, what + ": Nummer")
			var team: int = _game.get_team_of(_game._snipers[0])
			_check(_game._snipers.all(func(id: int) -> bool: return _game.get_team_of(id) == team), what + ": Sniper aus zwei Teams")
			_check(_game._runners.all(func(id: int) -> bool: return _game.get_team_of(id) != team), what + ": Mitspieler der Sniper laufen")
			_equal(_game._snipers.size(), 1 if picks.size() == 4 else mini(3, _game.teams[team].size()), what + ": Zahl der Sniper")
			for id: int in _game._snipers:
				sniped[id] = sniped.get(id, 0) + 1
			for id: int in _game._runners:
				ran[id] = ran.get(id, 0) + 1
			_game._state = _game.State.FIGHT
			_game._end_round()
			if r < rounds - 1:
				_game._start_round()
		_equal(sniped.size(), picks.size(), what + ": nicht jeder war Sniper")
		_equal(ran.values().min(), ran.values().max(), what + ": Läufe je Spieler")
		await _end()
	_done += 1


## Einen Durchgang spielen: hits = erwischte Runner, points = Punkte je Runner.
func _sniper_round(points: Dictionary, hits: Array) -> void:
	_game._state = _game.State.FIGHT
	for id: int in points:
		_game._add_points(id, points[id])
	_game._hits.assign(hits)
	for id: int in hits:
		_game._alive.erase(id)
	for id: int in _game._runners:
		_game._progress[id] = _game.Section.GOAL
	_game._end_round()


func _test_sniper_score() -> void:
	await _begin("runner_sniper", [0, 0, 1, 1])
	_equal(_game.get_team_of(_game._snipers[0]), 0, "Sniper: erstes Team")
	# Gold erwischt einen von zweien (3 Punkte), Türkis läuft 4 und 1 (Schnitt 2,5)
	_sniper_round({ 3: 4, 4: 1 }, [4])
	_equal(_game._team_scores, [3.0, 2.5], "Sniper: nach dem ersten Durchgang")
	_equal(_game._board._teams.map(func(t: Dictionary) -> String: return t["value"]), ["3,0", "2,5"], "Sniper: Tafel")
	_game._start_round()
	_equal(_game.get_team_of(_game._snipers[0]), 1, "Sniper: Rollentausch")
	# Türkis erwischt niemanden, Gold läuft 4 und 4: Gold 3 + 4, Türkis 2,5 + 0
	_sniper_round({ 1: 4, 2: 4 }, [])
	_equal(_game._team_scores, [7.0, 2.5], "Sniper: am Ende")
	_game._finish_game()
	_equal(_game._center_label.text, "Team Gold gewinnt!", "Sniper: Siegtext")
	_equal(_places(), [[1, 2], [3, 4]], "Sniper: Rangliste")
	_equal(_team_places(), { 0: 1, 1: 2 }, "Sniper: Teamwertung")
	await _end()
	# Drei Teams: Läufe zählen im Schnitt, nicht doppelt
	await _begin("runner_sniper", [0, 1, 2])
	_sniper_round({ 2: 4, 3: 2 }, [3])
	_game._start_round()
	_sniper_round({ 1: 4, 3: 4 }, [])
	_game._start_round()
	_sniper_round({ 1: 2, 2: 0 }, [1, 2])
	_equal(_game._team_scores, [3.0 + 3.0, 2.0 + 0.0, 3.0 + 6.0], "Sniper: drei Teams")
	await _end()
	_done += 1


func _test_sniper_leave() -> void:
	# Ein Runner geht: Sein Team wird nach den Übrigen gewertet
	await _begin("runner_sniper", [0, 0, 1, 1])
	_game._state = _game.State.FIGHT
	_leave(4)
	_sniper_round({ 3: 4 }, [])
	_equal(_game._team_scores, [0.0, 4.0], "Sniper: nach Weggang")
	# Jetzt fehlt das ganze Team: Schluss, das andere gewinnt
	_leave(3)
	_game._start_round()
	_equal(_game._state, _game.State.DONE, "Sniper: läuft mit einem Team weiter")
	_equal(_team_places(), { 0: 1, 1: 0 }, "Sniper: Teamwertung ohne Gegner")
	await _end()
	# Drei Teams, das zweite geht in der Vorbereitung seines eigenen Durchgangs: Der fällt aus
	await _begin("runner_sniper", [0, 1, 2])
	_sniper_round({ 2: 1, 3: 1 }, [])
	_game._start_round()
	_leave(2)
	_equal([_game._round, _game._state], [3, _game.State.PREP], "Sniper: Durchgang des fehlenden Teams")
	_equal(_game._snipers, [3] as Array[int], "Sniper: Sniper danach")
	await _end()
	_done += 1


## Vier gegen vier: Einer aus dem Sniper-Team setzt aus und ist weder zu sehen noch zu treffen.
func _test_sniper_view() -> void:
	await _begin("runner_sniper", [0, 0, 0, 0, 1, 1, 1, 1])
	var bench: Array = range(1, 9).filter(func(id: int) -> bool: return not _game._snipers.has(id) and not _game._runners.has(id))
	_equal(bench.size(), 1, "Sniper: wie viele aussetzen")
	_check(_game.get_team_of(bench[0]) == 0 and not _game._avatars.get_avatar(bench[0]).visible and not _game._alive.has(bench[0]), "Sniper: wer aussetzt, steht noch da")
	_equal((_game._hitboxes[bench[0]] as CollisionObject3D).collision_layer, 0, "Sniper: wer aussetzt, ist zu treffen")
	_equal(_game._points.size(), 8, "Sniper: Punkte der Aussetzenden")
	await _end()
	_done += 1


func _test_sniper_solo() -> void:
	await _begin("runner_sniper", [], 4)
	_equal([_game._round_count(), _game._round_time(), _game._snipers.size(), _game._runners.size()], [3, SniperRules.ROUND_TIME, 1, 3], "Sniper solo: Ablauf")
	_game._update_scores()
	_check(_game._board._teams.is_empty(), "Sniper solo: Teams auf der Tafel")
	_sniper_round({}, [])
	_check(_game._team_scores.is_empty(), "Sniper solo: Teampunkte")
	await _end()
	_done += 1


# --- Verstecken ------------------------------------------------------------------------------------------

const Hide := preload("res://minigames/verstecken/verstecken.gd")


func _test_hide_sizes() -> void:
	var info := MinigameRegistry.get_info("verstecken")
	for sizes: Array in [[2, 2], [3, 2], [4, 3], [3, 3, 2], [3, 3, 3, 2], [1, 1, 1, 1]]:
		_check(info.has_team_match_teams(Array(sizes, TYPE_INT, "", null)), "Verstecken: %s spielt einzeln" % [sizes])
	for sizes: Array in [[3, 1], [4, 2], [2, 1, 1]]:
		_check(not info.has_team_match_teams(Array(sizes, TYPE_INT, "", null)), "Verstecken: %s spielt als Team" % [sizes])
	await _begin("verstecken", [0, 0, 0, 1])
	_check(GameManager.is_average_round() and not _game.is_team_mode(), "Verstecken: 3 gegen 1 nicht im Durchschnitt")
	_equal(_game._seekers.size(), 1, "Verstecken: 3 gegen 1, Sucher")
	await _end()
	_done += 1


func _sorted(ids: Array) -> Array:
	var list := Array(ids.duplicate(), TYPE_NIL, "", null)
	list.sort()
	return list


## Bis zur Suche vorspulen.
func _hide_seek() -> void:
	_game._process(Hide.PREP_TIME + 0.01)
	_game._process(Hide.HIDE_TIME + 0.01)
	_equal(_game._state, _game.State.SEEK, "Verstecken: Suche")


## Jedes Team sucht gleich oft, immer gleich viele gegen gleich viele, wer im größeren Team aussetzt, wechselt, und auch die längste
## Partie passt ins Zeitlimit.
func _test_hide_rounds() -> void:
	var limit := MinigameRegistry.get_info("verstecken").max_duration
	for picks: Array in [[0, 0, 1, 1], [0, 0, 0, 1, 1], [0, 0, 0, 0, 1, 1, 1], [0, 0, 1, 1, 2, 2], [0, 0, 0, 1, 1, 1, 2, 2],
			[0, 0, 0, 1, 1, 2, 2, 3, 3], [0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1]]:
		await _begin("verstecken", picks)
		var sizes: Array = _game.teams.map(func(team: Array) -> int: return team.size())
		var what := "Verstecken %s" % [sizes]
		var sought := []
		sought.resize(sizes.size())
		sought.fill(0)
		var roles := {}
		for id in range(1, picks.size() + 1):
			roles[id] = [0, 0]
		var time := 0.0
		for r: int in _game._rounds_total:
			_equal(_game._round, r + 1, what + ": Nummer")
			var team: int = _game.get_team_of(_game._seekers[0])
			sought[team] += 1
			_equal(_game._seekers.filter(func(id: int) -> bool: return _game.get_team_of(id) == team).size(), sizes.min(), what + ": Zahl der Sucher")
			_equal(_game._seekers.size(), sizes.min(), what + ": Sucher aus zwei Teams")
			for other in sizes.size():
				_equal(_game._hiders.filter(func(id: int) -> bool: return _game.get_team_of(id) == other).size(), 0 if other == team else sizes.min(), what + ": Zahl der Versteckten")
			for id: int in roles:
				var playing: bool = _game._seekers.has(id) or _game._hiders.has(id)
				_equal(_game._avatars.get_avatar(id).visible, playing, what + ": wer aussetzt, steht herum")
				roles[id][0] += int(_game._seekers.has(id))
				roles[id][1] += int(_game._hiders.has(id))
			# Startplätze: Niemand steht im anderen
			var places: Array = _game._spawn_places(_game._seekers, _game._hiders).values()
			for i in places.size():
				for j in i:
					_check((places[i][0] as Vector3).distance_to(places[j][0]) >= 1.0, what + ": Startplätze %d und %d" % [i, j])
			time += Hide.PREP_TIME + Hide.HIDE_TIME + _game._seek_time() + Hide.END_TIME
			_game._state = _game.State.SEEK
			_game._end_round()
			if r < _game._rounds_total - 1:
				_game._start_round()
		_check(sought.min() == sought.max() and sought.min() >= 1, what + ": jedes Team sucht %s" % [sought])
		for t in sizes.size(): # im selben Team kommt jeder fast gleich oft dran
			var turns: Array = _game.teams[t].map(func(id: int) -> int: return roles[id][0] + roles[id][1])
			_check(turns.max() - turns.min() <= 1 and turns.min() >= 1, what + ": Einsätze im Team %s" % [turns])
		_check(time + 15.0 <= limit, what + ": %.0f s passen nicht ins Zeitlimit" % time)
		await _end()
	_done += 1


## 3 gegen 2: Es zählt der Durchschnitt je Kopf, gemessen am Anteil der Suchzeit.
func _test_hide_score() -> void:
	await _begin("verstecken", [0, 0, 0, 1, 1])
	_equal([_game._seekers.size(), _sorted(_game._hiders)], [2, [4, 5]], "Verstecken: zwei gegen zwei")
	_hide_seek()
	var seeker: int = _game._seekers[0]
	# Türkis: einer nach der halben Zeit gefunden, einer nie, der pfeift einmal selbst
	_game._seek_clock = _game._seek_time() / 2.0
	_put(4, Vector3(10, 0, 0))
	_put(1, Vector3(11.5, 0, 0))
	if seeker != 1: # der Fund kommt vom eigenen Rechner
		_game._seekers[0] = 1
	_game._rpc_tap(4)
	_equal([_game._seekers.size(), _game._hiders, _game._points[4], _game._points[1]], [2, [5] as Array[int], 5.0, 0], "Verstecken: gefunden")
	_game._add_points(5, Hide.WHISTLE_POINTS)
	_game._end_round()
	_equal(_game._team_scores, [0.0, (5.0 + 11.0) / 2.0], "Verstecken: nach dem ersten Durchgang")
	_equal(_game._board._teams.map(func(t: Dictionary) -> String: return t["value"]), ["8,0", "0,0"], "Verstecken: Tafel")
	_equal(_game._reveal._tags.headline, "Durchgang 1: 1 von 2 nicht gefunden", "Verstecken: Überschrift")
	_game._start_round()
	_equal([_sorted(_game._seekers), _game._hiders.size()], [[4, 5], 2], "Verstecken: Wechsel")
	_check(_game._avatars.get_avatar(4).visible, "Verstecken: Gefundener bleibt verschwunden")
	# Gold: beide nie gefunden = 10, nicht 20
	_game._state = _game.State.SEEK
	_game._end_round()
	_equal(_game._team_scores, [10.0, 8.0], "Verstecken: Durchschnitt statt Summe")
	# Zweiter Umlauf: Türkis wird sofort gefunden, der Schnitt über beide zählt
	_game._start_round()
	_game._hiders.clear()
	_game._state = _game.State.SEEK
	_game._end_round()
	_equal(_game._team_scores, [10.0, 4.0], "Verstecken: Schnitt über die Durchgänge")
	_game._finish_game()
	_equal(_game._center_label.text, "Team Gold gewinnt!", "Verstecken: Siegtext")
	_equal(_places(), [[1, 2, 3], [4, 5]], "Verstecken: Rangliste")
	_equal(_team_places(), { 0: 1, 1: 2 }, "Verstecken: Teamwertung")
	await _end()
	_done += 1


## Der automatische Pfiff bringt im Team keinen Punkt, der eigene schon.
func _test_hide_whistle() -> void:
	await _begin("verstecken", [1, 1, 0, 0]) # Team Gold (3, 4) sucht zuerst, man selbst versteckt sich
	_check(_game._hiders.has(1), "Verstecken: man versteckt sich")
	_hide_seek()
	_game._process(0.0)
	_equal(_game._clock._left, Hide.TEAM_SEEK_TIME, "Verstecken: Uhr")
	_game._process(Hide.HINT_INTERVAL - Hide.HINT_WARNING + 0.5)
	_check(_game._warning.visible, "Verstecken: Vorwarnung")
	_game._process(Hide.HINT_WARNING)
	_game._process(0.0)
	_check(not _game._warning.visible and _game._points[1] == 0, "Verstecken: automatischer Pfiff zählt im Team")
	_game._rpc_whistle_request()
	_equal(_game._points[1], 1, "Verstecken: eigener Pfiff")
	await _end()
	_done += 1


func _test_hide_leave() -> void:
	# Ein Versteckter geht: gewertet wird, wer noch da ist
	await _begin("verstecken", [0, 0, 1, 1])
	_hide_seek()
	_leave(4)
	_game._end_round()
	_equal(_game._team_scores, [0.0, 10.0], "Verstecken: nach Weggang")
	# Jetzt fehlt das ganze Team: Schluss, das andere gewinnt
	_leave(3)
	_game._start_round()
	_equal(_game._state, _game.State.DONE, "Verstecken: läuft mit einem Team weiter")
	_equal(_team_places(), { 0: 1, 1: 0 }, "Verstecken: Teamwertung ohne Gegner")
	await _end()
	# Drei Teams, das zweite geht ganz: Sein Durchgang fällt aus
	await _begin("verstecken", [0, 0, 1, 1, 2, 2])
	_leave(3)
	_leave(4)
	_game._state = _game.State.SEEK
	_game._end_round()
	_game._start_round()
	_equal([_game._round, _sorted(_game._seekers)], [3, [5, 6]], "Verstecken: Durchgang des fehlenden Teams")
	await _end()
	# Alle Sucher gehen: Der Durchgang ist sofort zu Ende, die Versteckten bekommen alles
	await _begin("verstecken", [0, 0, 1, 1, 2, 2])
	_hide_seek()
	_leave(1)
	_leave(2)
	_game._process(0.01)
	_game._process(1.1)
	_equal([_game._state, _game._team_scores], [_game.State.END, [0.0, 10.0, 10.0]], "Verstecken: ohne Sucher")
	await _end()
	_done += 1


## Wer gefunden ist, verschwindet, folgt den eigenen Leuten und sucht nicht gegen sein Team.
func _test_hide_view() -> void:
	await _begin("verstecken", [1, 1, 0, 0, 2, 2])
	for id in range(1, 7):
		var band: MeshInstance3D = _character(id).get_node_or_null("Model/Head/Headband")
		_check(band != null and band.visible, "Verstecken: Spieler %d ohne Stirnband seines Teams" % id)
	_check(_game._center_label.text.contains("Team Gold sucht."), "Verstecken: Ansage „%s“" % _game._center_label.text)
	_hide_seek()
	_put(1, Vector3(10, 0, 0))
	_game._on_caught(1, 3, _game._points)
	_game._process(0.01)
	_check(not _game._avatars.get_avatar(1).visible and not _game._avatars.local_avatar.controls_enabled and not _game._seekers.has(1), "Verstecken: Gefundener läuft noch herum")
	_equal(_game._camera.target, _game._avatars.get_avatar(2), "Verstecken: Zuschauen beim eigenen Team")
	_check(_game._hint_label.text.begins_with("Du bist raus") and not _game._crosshair.visible, "Verstecken: Hinweis „%s“" % _game._hint_label.text)
	_game._on_caught(2, 3, _game._points)
	_game._process(0.01)
	_check(_game._camera.target in [_game._avatars.get_avatar(3), _game._avatars.get_avatar(4)], "Verstecken: danach bei den Suchern, nie bei fremden Versteckten")
	_game._state = _game.State.SEEK
	_game._end_round()
	_game._start_round()
	_check(_game._seekers.has(1) and _game._avatars.get_avatar(1).visible and _game._camera.target == _game._avatars.get_avatar(1), "Verstecken: nächster Durchgang")
	_check(_game._center_label.text.ends_with("Du suchst!"), "Verstecken: Ansage für Sucher „%s“" % _game._center_label.text)
	await _end()
	_done += 1


## Drei gegen zwei: Einer setzt aus. Er sieht nichts, was er seinem suchenden Team verraten könnte.
func _test_hide_bench() -> void:
	await _begin("verstecken", [0, 0, 0, 1, 1])
	while _game._seekers.has(1) or _game._hiders.has(1): # bis man selbst aussetzt, während das eigene Team sucht
		_game._role_turns[1] = [5, 5]
		_game._round = 0
		_game._start_round()
	_check(_game._center_label.text.contains("Dein Team sucht. Du setzt einmal aus"), "Verstecken: Ansage „%s“" % _game._center_label.text)
	_game._process(Hide.PREP_TIME + 0.01)
	_game._process(0.0)
	_check(_game._blind.visible, "Verstecken: Aussetzender sieht den Gegnern beim Verstecken zu")
	_game._process(Hide.HIDE_TIME)
	_game._process(0.0)
	_check(not _game._blind.visible and _game._seekers.has(_game._camera.target.player_id), "Verstecken: Aussetzender schaut den Versteckten zu")
	_check(_game._hint_label.text.begins_with("Du setzt diesen Durchgang aus"), "Verstecken: Hinweis „%s“" % _game._hint_label.text)
	_check(not _game._avatars.local_avatar.controls_enabled, "Verstecken: Aussetzender läuft herum")
	await _end()
	_done += 1
