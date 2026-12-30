extends Node
## Test zum Ablauf im Seifenkistenrennen ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/seifenkiste_rennen_test.tscn
## Rempler kosten einmal Tempo (egal wie lange und bei welcher Schrittweite), Ducken kommt bei den Mitspielern an, die Warnung
## passt zu den Hindernissen der Strecke, Schlussbild und Dauer,
## Bots kommen an jedem Hindernis vorbei. Endet mit 0 (alles gut) oder 1.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const CmdLine := preload("res://core/cmdline.gd")
const Track := preload("res://minigames/seifenkiste/track.gd")
const STEP := 1.0 / 60.0

var _failed := 0
var _checks := 0
var _done := 0
var _rankings: Array = []


func _ready() -> void:
	await get_tree().process_frame
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.set_process(false)
	var tests: Array[Callable] = [_test_bumps, _test_duck, _test_obstacles, _test_finale, _test_no_time_left, _test_bot_gets_past]
	for test in tests:
		await test.call()
	CmdLine.get_args().erase("course")
	_check(_done == tests.size(), "nur %d von %d Prüfungen bis zum Ende gekommen" % [_done, tests.size()])
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _open(count: int, course := 0) -> Minigame:
	CmdLine.get_args()["course"] = str(course)
	NetworkManager.players.clear()
	for peer in range(1, count + 1):
		NetworkManager.players[peer] = { "name": "Spieler %d" % peer, "color": peer - 1, "ready": true, "order": peer, "cosmetics": {} }
	_rankings.clear()
	var info := MinigameRegistry.get_info("seifenkiste")
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_end_msec = Time.get_ticks_msec() + int(info.max_duration * 1000.0)
	var game: Minigame = load(info.scene_path).instantiate()
	game.info = info
	for peer in range(1, count + 1):
		game.players.append(peer)
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void: _rankings.append(ranking))
	GameManager.minigame = game
	game.setup(game.players, [])
	game.set_process(false)
	game.set_physics_process(false)
	game.start()
	return game


func _close(game: Minigame) -> void:
	GameManager.minigame = null
	GameManager.phase = GameManager.Phase.LOBBY
	game.free()
	await get_tree().process_frame


# --- Rempler ---------------------------------------------------------------------------------

## Freie Fahrt neben einer anderen Kiste her, die contact Sekunden lang anliegt (danach weit weg ist). Liefert das Tempo
## nach 1,5 s. step: Schrittweite der Rechnung.
func _ride(contact: float, step := STEP, again := -1.0) -> float:
	var game := _open(2)
	var track: Track = game._track
	track.hay_spots.clear()
	track.mud_spots.clear()
	track.boost_spots.clear()
	var i := track.index_at(40.0)
	game._pos = track.world(i)
	game._heading = track.heading(i)
	game._hint = i
	game._last_s = track.cum[i]
	game._time = 5.0
	game._rolling = true
	game._speed = 14.0
	game._vel = track.tangents[i] * 14.0
	var time := 0.0
	while time < 1.5 - step * 0.5:
		var touching := time < contact - step * 0.5 or (again >= 0.0 and time >= again and time < again + 0.1 - step * 0.5)
		# Liegt seitlich an und drängt langsam herüber: Die eigene Kiste steckt in jedem Schritt ein wenig in ihr
		var here := track.nearest(Vector2(game._pos.x, game._pos.z), game._hint)
		var beside := track.world(here, 1.7 - 0.3 * time)
		var ahead := track.tangents[here] * (Vector2(game._pos.x, game._pos.z) - track.points[here]).dot(track.tangents[here])
		game._boxes[2].position = Vector3(beside.x + ahead.x, game._pos.y, beside.z + ahead.y) if touching else Vector3(0, 500, 0)
		game._drive(step)
		time += step
	var speed: float = game._speed
	game.free()
	GameManager.minigame = null
	return speed


## Weg entlang der Strecke in einer Sekunde; behind: eine zweite Kiste drückt die ganze Zeit von hinten.
func _pushed(behind: bool) -> float:
	var game := _open(2)
	var track: Track = game._track
	var i := track.index_at(40.0)
	game._pos = track.world(i)
	game._heading = track.heading(i)
	game._hint = i
	game._last_s = track.cum[i]
	game._time = 5.0
	game._rolling = true
	game._speed = 14.0
	game._vel = track.tangents[i] * 14.0
	var from := track.s_at(Vector2(game._pos.x, game._pos.z), i)
	for k in 60:
		var t := track.tangents[int(game._hint)]
		game._boxes[2].position = game._pos - Vector3(t.x, 0, t.y) * 1.4 if behind else Vector3(0, 500, 0)
		game._drive(STEP)
	var way := track.s_at(Vector2(game._pos.x, game._pos.z), int(game._hint)) - from
	game.free()
	GameManager.minigame = null
	return way


func _test_bumps() -> void:
	var free := _ride(0.0)
	var brief := _ride(0.05)
	var long := _ride(1.0)
	var fine := _ride(1.0, 1.0 / 240.0) - _ride(0.0, 1.0 / 240.0)
	var coarse := _ride(1.0, 1.0 / 30.0) - _ride(0.0, 1.0 / 30.0)
	print("Tempo nach 1,5 s: frei %.2f m/s, 0,05 s Berührung %.2f, 1 s Berührung %.2f; Einbuße bei 240 Hz %.2f, bei 30 Hz %.2f" % [free, brief, long, fine, coarse])
	_check(brief < free - 0.7 and brief > free * 0.85, "ein Rempler kostet nicht spürbar, aber fair Tempo")
	_check(absf(long - brief) < 0.4, "langes Anliegen bremst weiter: %.2f statt %.2f m/s" % [long, brief])
	_check(absf(fine - coarse) < 0.3, "Einbuße hängt an der Schrittweite")
	_check(_ride(0.05, STEP, 0.3) > brief - 0.1, "kurz gelöst zählt als zweiter Rempler")
	_check(_ride(0.05, STEP, 0.8) < brief - 0.7, "ein neuer Rempler kostet nichts")
	# Von hinten angeschoben: nie weiter als allein, sonst wären Rekorde im Pulk leichter
	var alone := _pushed(false)
	var pushed := _pushed(true)
	print("Weg in 1 s: allein %.2f m, von hinten geschoben %.2f m" % [alone, pushed])
	_check(pushed < alone and pushed > alone * 0.85, "Anschieben bringt Weg oder kostet zu viel")
	_done += 1


# --- Ducken ----------------------------------------------------------------------------------

## Der Zustand geht vom Fahrer als Bytes zum Server, von dort als Bytes zum Mitspieler, und dort duckt sich die Figur.
func _test_duck() -> void:
	var driver := _open(2)
	driver._time = 5.0
	driver._rolling = true
	driver._speed = 12.0
	var states: Array = []
	for ducked: bool in [true, false]:
		if ducked:
			Input.action_press("move_forward")
		else:
			Input.action_release("move_forward")
		for i in 30:
			driver._drive(STEP)
		var own: Character = driver._boxes[1].character
		_check((own.rotation.x < -0.6) == ducked, "eigene Figur duckt sich nicht (%s): %.2f" % [ducked, own.rotation.x])
		states.append(bytes_to_var(var_to_bytes(driver._net[1])))
	print("Zustand mit Ducken: %d Bytes, ohne das Feld %d" % [var_to_bytes(states[0]).size(), var_to_bytes(states[0].slice(0, 8)).size()])
	_check(driver._is_valid_state(states[0]) and states[0].size() == 9 and states[0][8] == true and states[1][8] == false, "Zustand: %s" % [states[0]])
	for broken: Variant in [1.0, "ja", null]:
		_check(not driver._is_valid_state(states[0].slice(0, 8) + [broken]), "kaputtes Feld angenommen: %s" % broken)
	_check(not driver._is_valid_state(states[0].slice(0, 8)), "Zustand ohne das Feld angenommen")
	await _close(driver)
	var watcher := _open(2)
	for i in 2:
		var state: Array = states[i]
		state[5] = 100.0 + i
		watcher._rpc_states({ 2: state }, {})
		for k in 30:
			watcher._update_remote(STEP)
		var other: Character = watcher._boxes[2].character
		_check((other.rotation.x < -0.6) == (i == 0), "Mitspieler duckt sich nicht richtig (%d): %.2f" % [i, other.rotation.x])
	await _close(watcher)
	_done += 1


# --- Hindernisse -----------------------------------------------------------------------------

func _test_obstacles() -> void:
	# Einzahl der Aufprall-Meldung -> so beginnt die Mehrzahl in der Warnung
	var plural := { "Strohballen": "Strohballen", "Reifen": "Reifen", "Schneemann": "Schneemänner", "Eisblock": "Eisblöcke",
			"Baumstumpf": "Baumstümpfe", "Felsbrocken": "Felsbrocken", "Kaktus": "Kakteen" }
	for language: String in ["de", "en"]:
		Languages.apply(language)
		for course in Track.LAYOUTS.size():
			var game := _open(2, course)
			var track: Track = game._track
			for kind in 2:
				_check(track.avoid_text().contains(plural[track.obstacle_name(kind)]), "%s: „%s“ nennt %s nicht" % [track.layout_name, track.avoid_text(), track.obstacle_name(kind)])
			game._time = 4.0
			game._rolling = true
			game._update_hud(STEP)
			var hint: String = game._hint_label.text
			_check(hint.contains(tr(track.avoid_text())) and not hint.contains("%s"), "Hinweis: %s" % hint)
			_check(course == 0 or not (hint.contains("Stroh") or hint.contains("hay")), "%s warnt vor Strohballen" % track.layout_name)
			_check(language == "de" or tr(track.avoid_text()) != track.avoid_text(), "nicht übersetzt: %s" % track.avoid_text())
			await _close(game)
	Languages.apply("de")
	var info := MinigameRegistry.get_info("seifenkiste")
	_check(not info.description.contains("Stroh"), "Beschreibung gilt nur für eine Strecke")
	_done += 1


# --- Schlussbild -----------------------------------------------------------------------------

func _finish(game: Minigame, id: int) -> void:
	game._finish_order.append(id)
	game._finish_times[id] = game._time
	game._on_finished(id, game._finish_order.size(), game._time)


func _test_finale() -> void:
	for course in Track.LAYOUTS.size():
		var game := _open(12, course)
		_check(game.TIME_LIMIT + game.FINALE_TIME + 5.0 <= game.info.max_duration, "Schlussbild passt nicht in max_duration")
		game._time = 65.0
		for id in [2, 1]:
			_finish(game, id)
		game._drive(STEP)
		_check(game._boxes[1].character.anim == "cheer", "eigene Figur jubelt nicht im Ziel")
		_check(not game.is_ending(), "endet zu früh")
		game._end_timer = 0.0
		game._check_end()
		_check(game.is_ending() and _rankings.is_empty(), "Tafel kommt sofort")
		_check(game._finale.is_shown() and game._finale._left > 3.5, "Schlussbild fehlt oder ist zu kurz")
		_check(game._finale._banner.big == "Spieler 2" and game._finale._banner.note.contains("1:05.0"), "Text: %s, %s" % [game._finale._banner.big, game._finale._banner.note])
		game._process(STEP)
		game._physics_process(STEP)
		_check(game._boxes[2].character.anim == "cheer", "Sieger jubelt nicht")
		var track: Track = game._track
		for id: int in game._boxes:
			var pos: Vector3 = game._boxes[id].position
			var flat := Vector2(pos.x, pos.z)
			var i := track.nearest(flat)
			_check(absf(track.lateral(flat, i)) < Track.LIMIT - 1.0 and absf(pos.y - track.height(track.s_at(flat, i))) < 0.05,
					"%s: Kiste %d steht nicht auf der Bahn" % [track.layout_name, id])
		game.finish_now()
		_check(_rankings.size() == 1 and _rankings[0][0] == [2] and _rankings[0][1] == [1], "Rangliste: %s" % [_rankings])
		await _close(game)
	_done += 1


func _test_no_time_left() -> void:
	for running: bool in [false, true]:
		var game := _open(2)
		if running:
			_finish(game, 1)
			_finish(game, 2)
			game._check_end()
		else:
			GameManager._phase_end_msec = Time.get_ticks_msec()
		game.force_finish()
		_check(_rankings.size() == 1, "kein sofortiges Ergebnis")
		await _close(game)
	_done += 1


# --- Bots ------------------------------------------------------------------------------------

## Auf jeder Strecke klemmt ein Bot vor jedem Hindernis, mittig davor und in den Kerben daneben: Er muss von selbst vorbeikommen.
## Vorher zielte er mit einem weiteren Hindernis dahinter mitten in die Wand und hing dort bis zum Schluss (Schneehang bei 991 m).
func _test_bot_gets_past() -> void:
	var tried := 0
	var stuck: Array[String] = []
	var slowest := 0.0
	for course in Track.LAYOUTS.size():
		var game := _open(1, course)
		var track: Track = game._track
		game._is_bot = true
		game._bot_offset = -0.7
		for k in track.hay_spots.size():
			var at := track.nearest(track.hay_spots[k])
			for beside: float in [-1.4, 0.0, 1.4]:
				var lat := clampf(track.lateral(track.hay_spots[k], at) + beside, -5.0, 5.0)
				var i := at - 1
				game._pos = track.world(i, lat)
				game._hint = i
				game._last_s = track.cum[i]
				game._heading = track.heading(i)
				game._speed = 3.0
				game._vel = track.tangents[i] * 3.0
				game._steer = 0.0
				game._airborne = false
				game._time = 5.0
				game._rolling = true
				var time := 0.0
				while time < 12.0 and game._last_s < track.cum[at] + 4.0:
					game._time += STEP
					game._drive(STEP)
					time += STEP
				tried += 1
				slowest = maxf(slowest, time)
				if time >= 12.0:
					stuck.append("%s %.0f m, seitlich %.1f m" % [track.layout_name, track.cum[at], lat])
		await _close(game)
	print("Bots vor Hindernissen: %d Lagen, längste %.1f s, hängen geblieben %d" % [tried, slowest, stuck.size()])
	_check(tried > 100 and stuck.is_empty(), "Bot kommt nicht vorbei: %s" % ["; ".join(stuck)])
	_done += 1
