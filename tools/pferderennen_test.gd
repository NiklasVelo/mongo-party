extends Node
## Test des Pferderennens ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/pferderennen_test.tscn
## Prüft Anmeldung, die fünf Namen, den Rennverlauf (Sieger, Dauer, Führungswechsel, Fotofinish),
## die Wahl (geheim, einmal, nicht nach Schluss), mehrere Sieger, die Wertung nach dem Zieleinlauf der
## Pferde, Letzte ohne Wahl, die Auflösung und dass die Figuren auf der Tribüne zur Bahn schauen.
## Endet mit 0 (alles gut) oder 1.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/pferderennen/pferderennen.tscn")
const RaceCourse := preload("res://minigames/pferderennen/race_course.gd")

var _failed := 0
var _checks := 0
var _rankings: Array = []


func _ready() -> void:
	# Host ohne Netzwerk: Anfragen landen direkt beim „Server“, der Host ist Spieler 1
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in range(1, 13):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
	await _frames(2)
	_test_info()
	_test_names()
	_test_course()
	await _test_placement()
	await _test_flow()
	await _test_secret_and_late()
	await _test_no_pick()
	await _test_twelve()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _start(count := 4) -> Minigame:
	var game: Minigame = GameScene.instantiate()
	game.info = MinigameRegistry.get_info("pferderennen")
	for id in range(1, count + 1):
		game.players.append(id)
	add_child(game)
	game.set_process(false) # die Zeit läuft nur, wenn der Test sie vorspult
	game.setup(game.players, [])
	game.start()
	_rankings.clear()
	game.finished.connect(func(ranking: Array) -> void: _rankings.append(ranking))
	return game


## Spult in Schritten von 0,1 s vor, bis die Bedingung gilt (höchstens 120 s Spielzeit).
func _until(game: Minigame, done: Callable) -> float:
	var elapsed := 0.0
	while not done.call() and elapsed < 120.0:
		game._process(0.1)
		elapsed += 0.1
	return elapsed


func _test_info() -> void:
	var info := MinigameRegistry.get_info("pferderennen")
	_check(info != null and info.title == "Pferderennen", "nicht angemeldet")
	_check(info.supports_solo and not info.supports_teams, "muss ein Solo-Spiel sein")
	_check(info.min_players == 1 and info.max_players == 12, "Spielerzahl")
	_check(info.max_duration > 40.0, "Zeitlimit zu knapp für Wahl, Rennen und Auflösung")
	_check(info.description.count(".") <= 2, "Beschreibung länger als zwei Sätze")
	_check(MinigameRegistry.any_playable(1, false, []), "mit einem Spieler nicht spielbar")


func _test_names() -> void:
	_check(", ".join(RaceCourse.HORSES) == "Kirsch Komet, Wilde Welle, Donner Dotter, Lavendel Turbo, Minze Mirakel",
			"Pferdenamen: %s" % [RaceCourse.HORSES])
	_check(RaceCourse.COUNT == 5, "nicht fünf Pferde")


func _test_course() -> void:
	var wins := [0, 0, 0, 0, 0]
	var changes_total := 0
	var cases := 0
	for race_seed in 60:
		for winner in RaceCourse.COUNT:
			var course = RaceCourse.create(race_seed * 7919 + 13, winner)
			var again = RaceCourse.create(race_seed * 7919 + 13, winner)
			cases += 1
			wins[course.finish_order()[0]] += 1
			_check(course.finish_order()[0] == winner, "Seed %d: Sieger ist nicht vorn im Ziel" % race_seed)
			_check(is_equal_approx(course.finish_times[winner], 15.0), "Siegerzeit nicht 15 s")
			_check(course.duration() > 15.0 and course.duration() < 17.5, "Rennen zu lang: %s" % course.duration())
			var second: int = course.finish_order()[1]
			_check(course.finish_times[second] - 15.0 < 0.4, "kein knapper Zieleinlauf")
			var changes: int = course.lead_changes()
			changes_total += changes
			_check(changes >= RaceCourse.MIN_LEAD_CHANGES, "Seed %d: nur %d Führungswechsel" % [race_seed, changes])
			var last := -1.0
			var same := true
			for step in 170:
				var t := step * 0.1
				for horse in RaceCourse.COUNT:
					var p: float = course.progress(horse, t)
					same = same and is_equal_approx(p, again.progress(horse, t))
					_check(p >= 0.0 and p <= 1.0, "Fortschritt außerhalb 0..1")
				var lead: float = course.progress(course.standings(t)[0], t)
				_check(lead >= last - 0.000001, "vorderstes Pferd geht zurück")
				last = lead
			_check(same, "gleiche Saat, anderer Lauf")
			for horse in RaceCourse.COUNT:
				_check(course.progress(horse, 0.0) == 0.0 and course.progress(horse, 100.0) == 1.0, "Start/Ziel")
	_check(wins.all(func(w: int) -> bool: return w == wins[0]), "Sieger nicht wie vorgegeben")
	print("Rennen: %d geprüft, im Schnitt %.1f Führungswechsel" % [cases, float(changes_total) / cases])


## Ganze Runden mit vier Spielern: mehrere Sieger, alle Phasen, Zeiten.
func _test_flow() -> void:
	var several_winners := 0
	# Mehrere Sieger kommen zufällig vor: so lange spielen, bis es einmal passiert (höchstens 100 Runden)
	var round_index := -1
	while round_index < 11 or (several_winners == 0 and round_index < 99):
		round_index += 1
		var game := _start()
		await _frames(1)
		_check(game._state == game.State.PICK, "startet nicht mit dem Tippen")
		# Spieler 1 (Host) tippt über den echten Weg, die anderen schicken ihren Tipp wie per RPC
		game._pick(round_index % 5)
		game._picks[2] = round_index % 5 # bewusst dasselbe Pferd wie der Host
		game._picks[3] = (round_index + 2) % 5
		game._has_picked[2] = true
		game._has_picked[3] = true
		_check(game._picks[1] == round_index % 5, "Tipp des Hosts kam nicht beim Server an")
		# Spieler 4 tippt zu spät: Wahl schließen, dann kommt sein Tipp an
		var pick_time := _until(game, func() -> bool: return game._state != game.State.PICK)
		_check(pick_time <= 16.0, "Wahl dauert zu lang: %s s" % pick_time)
		_check(game._state == game.State.LOCKED, "Wahl nicht geschlossen")
		game._rpc_pick(3) # Spieler 1 versucht es noch einmal nach Schluss: wird ignoriert
		_check(not game._picks.has(4), "Tipp nach Schluss angenommen")
		var race_start := _until(game, func() -> bool: return game._state == game.State.RACE)
		_check(race_start > 1.0 and race_start < 3.5, "Pause vor dem Rennen: %s" % race_start)
		var winner: int = game._winner
		_check(winner >= 0 and winner < 5, "kein Sieger gewürfelt")
		var race_time := _until(game, func() -> bool: return game._state == game.State.REVEAL)
		_check(race_time > 15.0 and race_time < 21.0, "Rennen dauert %s s" % race_time)
		_check(game._course.finish_order()[0] == winner, "Siegerpferd kommt nicht als erstes an")
		_check(game._revealed.size() == 3, "Auflösung zeigt nicht alle Tipps")
		_check(_rankings.is_empty(), "Runde zu früh beendet")
		_until(game, func() -> bool: return not _rankings.is_empty())
		_check(_rankings.size() == 1, "Runde nicht beendet")
		var ranking: Array = _rankings[0]
		_check(ranking == _expected(game, 4), "Rangliste nicht nach Zieleinlauf: %s statt %s" % [ranking, _expected(game, 4)])
		var got: Array = ranking[0].duplicate()
		got.sort()
		if game._picks.values().has(winner):
			several_winners += 1 if got.size() > 1 else 0
		game.queue_free()
		await _frames(1)
	_check(several_winners > 0, "in %d Runden nie mehrere Sieger (die Spieler 1 und 2 wählen dasselbe)" % (round_index + 1))


## Der Tipp wird erst bei der Auflösung bekannt; wer alles getippt hat, beendet die Wahl sofort.
func _test_secret_and_late() -> void:
	var game := _start()
	await _frames(1)
	game._pick(1)
	for id in [2, 3, 4]:
		game._picks[id] = 4
		game._has_picked[id] = true
	_check(game._revealed.is_empty(), "Tipps vor der Auflösung sichtbar")
	_check(game._has_picked.size() == 4, "Wer getippt hat, wird nicht gemerkt")
	_check(game._time_left > 10.0, "Zeit lief schon ab")
	game._process(0.1)
	_check(game._state == game.State.LOCKED, "Wahl endet nicht, obwohl alle getippt haben")
	_until(game, func() -> bool: return game._state == game.State.RACE)
	_check(game._revealed.is_empty(), "Tipps beim Rennstart schon sichtbar")
	_until(game, func() -> bool: return game._state == game.State.REVEAL)
	_check(game._revealed.size() == 4 and game._revealed[1] == 1, "Auflösung falsch: %s" % [game._revealed])
	game.queue_free()
	await _frames(1)
	# Zweimal tippen zählt nur das erste Mal, ungültige Pferde gar nicht
	game = _start()
	await _frames(1)
	game._rpc_pick(3)
	game._rpc_pick(0)
	_check(game._picks.get(1) == 3, "zweiter Tipp überschreibt den ersten")
	game._rpc_pick(9)
	game._rpc_pick(-2)
	_check(not game._picks.has(2), "fremder Spieler ohne Tipp")
	game.queue_free()
	await _frames(1)


## Wer nicht tippt, hat kein Pferd und ist Letzter – auch wenn alle anderen gewinnen.
func _test_no_pick() -> void:
	for i in 8:
		var game := _start()
		await _frames(1)
		for id in [1, 2, 3]:
			game._picks[id] = 0
			game._has_picked[id] = true
		# Spieler 4 tippt nie
		_until(game, func() -> bool: return not _rankings.is_empty())
		_check(_rankings.size() == 1, "Runde nicht beendet")
		_check(_rankings[0].size() == 2 and _rankings[0][0] == [1, 2, 3] and _rankings[0][1] == [4],
				"Wer nicht tippt, muss Letzter sein: %s" % [_rankings[0]])
		game.queue_free()
		await _frames(1)


## Zwölf Spieler: alle haben eine Figur auf der Tribüne (nicht übereinander), Wertung und Auflösung stimmen.
func _test_twelve() -> void:
	var game := _start(12)
	await _frames(1)
	_check(game._characters.size() == 12, "nicht für alle zwölf eine Figur")
	var spots := {}
	for character: Node3D in game._characters.values():
		spots[Vector2i(roundi(character.position.x * 10), roundi(character.position.z * 10) * 1000 + roundi(character.position.y * 10))] = true
	_check(spots.size() == 12, "Figuren stehen übereinander")
	_check_facing(game, "beim Tippen")
	for id in range(1, 13):
		if id == 1:
			game._pick(0)
		else:
			game._picks[id] = id % 5
			game._has_picked[id] = true
	_until(game, func() -> bool: return game._state == game.State.REVEAL)
	_check(game._revealed.size() == 12, "Auflösung nicht für alle zwölf")
	_check(game._reveal_box.get_child_count() >= 12, "Tafel ohne zwölf Zeilen")
	_check_facing(game, "bei der Auflösung")
	_until(game, func() -> bool: return not _rankings.is_empty())
	var ranking: Array = _rankings[0]
	var total := 0
	for place: Array in ranking:
		total += place.size()
	_check(total == 12, "Rangliste mit %d statt 12 Spielern" % total)
	_check(ranking == _expected(game, 12), "zwölf Spieler falsch gewertet: %s" % [ranking])
	_check(ranking.size() == 5, "fünf Pferde mit Tipps, aber %d Plätze" % ranking.size())
	game.queue_free()
	await _frames(1)


## Alle auf der Tribüne schauen zur Bahn (Mitte bei z = 0), nicht mit dem Rücken dorthin.
func _check_facing(game: Minigame, moment: String) -> void:
	for id: int in game._characters:
		var character: Character = game._characters[id]
		var to_track := Vector3(0.0, 0.0, -signf(character.global_position.z))
		var facing := -character.global_basis.z.normalized() # Figuren blicken nach -Z
		_check(facing.dot(to_track) > 0.7, "Spieler %d steht %s mit dem Rücken zur Bahn" % [id, moment])


## Erwartete Rangliste: Gruppen in der Reihenfolge des Zieleinlaufs, Pferde ohne Tipp fallen weg,
## wer kein Pferd hat, kommt zuletzt.
func _expected(game: Minigame, count: int) -> Array:
	var result: Array = []
	for horse: int in game._course.finish_order():
		var group: Array = []
		for id in range(1, count + 1):
			if game._picks.get(id, -1) == horse:
				group.append(id)
		if not group.is_empty():
			result.append(group)
	var none: Array = []
	for id in range(1, count + 1):
		if not game._picks.has(id):
			none.append(id)
	if not none.is_empty():
		result.append(none)
	return result


## Wertung nach dem Platz des Pferds: feste Saat, bekannter Zieleinlauf, abgestufte Plätze und Punkte.
func _test_placement() -> void:
	var game := _start(6)
	await _frames(1)
	# Vor dem Rennen (Zeitlimit des Frameworks) teilen sich alle Platz 1
	_check(game._ranking() == [[1, 2, 3, 4, 5, 6]], "vor dem Rennen nicht alle gleich: %s" % [game._ranking()])
	game._winner = 2
	game._course = RaceCourse.create(4711, 2)
	var order: Array = game._course.finish_order()
	_check(order[0] == 2 and order.size() == 5, "Zieleinlauf: %s" % [order])
	# Spieler 1 und 4 auf das zweite Pferd, 2 auf das vierte, 3 auf das fünfte, 5 auf das erste, 6 tippt nicht.
	# Das dritte Pferd hat keinen Tipp: Die Plätze rücken auf.
	game._picks = { 1: order[1], 4: order[1], 2: order[3], 3: order[4], 5: order[0] }
	var ranking: Array = game._ranking()
	_check(ranking == [[5], [1, 4], [2], [3], [6]], "Rangliste nach Zieleinlauf falsch: %s" % [ranking])
	# Punkte je Platz über den gemeinsamen Mechanismus (Spieler 1 und 4 bekommen beide die 7)
	var points: Array = []
	for place in ranking.size():
		points.append(GameManager.points_for_place(place + 1, 6))
	_check(points == [10, 7, 5, 3, 2], "Punkte je Platz: %s" % [points])
	# Niemand auf dem Sieger: Wer das beste Pferd hat, ist trotzdem vorn
	game._picks = { 1: order[4], 2: order[2], 3: order[2], 4: order[1], 5: order[3], 6: order[4] }
	ranking = game._ranking()
	_check(ranking == [[4], [2, 3], [5], [1, 6]], "ohne Tipp auf den Sieger falsch: %s" % [ranking])
	# Alle auf dasselbe Pferd: alle gleich
	game._picks = { 1: order[3], 2: order[3], 3: order[3], 4: order[3], 5: order[3], 6: order[3] }
	_check(game._ranking() == [[1, 2, 3, 4, 5, 6]], "alle auf einem Pferd: %s" % [game._ranking()])
	game.queue_free()
	await _frames(1)
