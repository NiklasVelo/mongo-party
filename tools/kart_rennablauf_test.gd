extends Node
## Test zum Ablauf im Kartrennen ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/kart_rennablauf_test.tscn
## Startampel (Zeitpunkt, kein Tempovorteil), Zuschauen nach dem eigenen Ziel, Schlussbild und Dauer, driftende Bots,
## Berührungen kosten einmal Tempo (egal wie lange und bei welcher Schrittweite), Anschieben von hinten bringt nichts.
## Endet mit 0 (alles gut) oder 1.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")
const Game := preload("res://minigames/kartrennen/kartrennen.gd")
const StartLight := preload("res://minigames/kartrennen/startampel.gd")
const Lineup := preload("res://minigames/seifenkiste/siegerplatz.gd")
const STEP := 1.0 / 60.0

var _failed := 0
var _checks := 0
var _done := 0
var _rankings: Array = []


func _ready() -> void:
	await get_tree().process_frame
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.set_process(false)
	CmdLine.get_args()["course"] = "0"
	var tests: Array[Callable] = [_test_light, _test_no_advantage, _test_watching, _test_finale, _test_team_finale, _test_no_time_left, _test_lineup, _test_bot_drift, _test_contact, _test_push]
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


func _open(count: int, teams: Array = []) -> Minigame:
	NetworkManager.players.clear()
	for peer in range(1, count + 1):
		NetworkManager.players[peer] = { "name": "Spieler %d" % peer, "color": peer - 1, "ready": true, "order": peer, "cosmetics": {} }
	_rankings.clear()
	_phase(GameManager.Phase.INTRO, 60.0)
	var info := MinigameRegistry.get_info("kartrennen")
	var game: Minigame = load(info.scene_path).instantiate()
	game.info = info
	game.teams = teams
	for peer in range(1, count + 1):
		game.players.append(peer)
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void: _rankings.append(ranking))
	GameManager.minigame = game
	game.setup(game.players, teams)
	game.set_process(false)
	game.set_physics_process(false)
	return game


func _phase(phase: GameManager.Phase, left: float) -> void:
	GameManager.phase = phase
	GameManager._phase_end_msec = Time.get_ticks_msec() + int(left * 1000.0)


func _go(game: Minigame) -> void:
	_phase(GameManager.Phase.PLAYING, game.info.max_duration)
	game.start()


func _close(game: Minigame) -> void:
	GameManager.minigame = null
	GameManager.phase = GameManager.Phase.LOBBY
	game.free()
	await get_tree().process_frame


# --- Startampel ------------------------------------------------------------------------------

func _test_light() -> void:
	var countdown := GameManager.Phase.COUNTDOWN
	for pair: Array in [[3.0, 1], [2.01, 1], [1.9, 2], [1.01, 2], [0.9, 3], [0.01, 3], [0.0, 3]]:
		_check(StartLight.stage_of(false, countdown, pair[0]) == pair[1], "bei %.2f s leuchten nicht %d Lichter" % pair)
	_check(StartLight.stage_of(false, GameManager.Phase.INTRO, 1.0) == 0, "Ampel an im Ladescreen")
	# Die Phase allein gibt nie Grün: Erst start() gibt das Gas frei, und zwar im selben Bild
	_check(StartLight.stage_of(false, GameManager.Phase.PLAYING, 200.0) == 0, "Grün ohne Freigabe")
	var game := _open(3)
	var light: StartLight = game._light
	game._process(STEP)
	_check(light.stage == 0 and not light.is_shown(), "Ampel an vor dem Countdown")
	for i in 3:
		_phase(countdown, 2.8 - i)
		game._process(STEP)
		_check(light.stage == i + 1 and light.is_shown(), "Sekunde %d: Stufe %d" % [i + 1, light.stage])
		_check(not game._lap_label.visible, "Rundenzeit liegt unter der Ampel")
	_check(game._time == 0.0, "Rennzeit läuft schon im Countdown")
	_go(game)
	_check(game._running and game._time == 0.0, "Rennzeit beginnt nicht mit dem Start")
	game._process(STEP)
	_check(light.stage == StartLight.GREEN and is_equal_approx(game._time, STEP), "nicht im ersten Bild grün: Stufe %d nach %.3f s" % [light.stage, game._time])
	for i in 110:
		game._process(STEP)
	_check(light.stage == 0 and not light.is_shown(), "Ampel geht nach dem Start nicht aus")
	await _close(game)
	_done += 1


## Wer das Gas schon im Countdown drückt, steht bis zum Start und fährt danach genau wie einer, der erst bei Grün drückt.
func _test_no_advantage() -> void:
	var ways: Array[Vector3] = []
	for early: bool in [true, false]:
		var game := _open(1)
		_phase(GameManager.Phase.COUNTDOWN, 3.0)
		var from: Vector3 = game._pos
		if early:
			Input.action_press("move_forward")
			Input.action_press("jump")
		for i in 170:
			game._process(STEP)
			game._drive(STEP)
		_check(game._pos == from and game._speed == 0.0 and game._boost == 0.0, "Kart rollt vor dem Start")
		_go(game)
		Input.action_press("move_forward")
		Input.action_release("jump")
		for i in 60:
			game._drive(STEP)
		ways.append(game._pos - from)
		_check(absf(game._speed - Game.ACCEL) < 0.001 and game._boost == 0.0, "nach 1 s %.3f m/s statt %.1f" % [game._speed, Game.ACCEL])
		Input.action_release("move_forward")
		await _close(game)
	_check(ways[0] == ways[1], "früh gedrückt bringt etwas: %s" % [ways])
	_done += 1


# --- Zuschauen im Ziel -----------------------------------------------------------------------

func _finish(game: Minigame, id: int) -> void:
	game._finish_order.append(id)
	game._finish_times[id] = game._time
	game._on_finished(id, game._finish_order.size(), game._time)


func _test_watching() -> void:
	var game := _open(4)
	_go(game)
	game._progress = { 1: 900.0, 2: 500.0, 3: 480.0, 4: 100.0 }
	for id: int in game._karts:
		game._sv_progress[id] = game._progress[id]
	var watch := func(seconds: float) -> void:
		for i in ceili(seconds / STEP):
			game._finished_for += STEP if game._finished_local else 0.0
			game._update_camera(STEP)
	watch.call(0.2)
	_check(game._watched == 1, "im Rennen nicht das eigene Kart: %d" % game._watched)
	_finish(game, 1)
	watch.call(1.0)
	_check(game._watched == 1, "Kamera springt sofort weg")
	watch.call(2.0)
	_check(game._watched == 2, "schaut nicht dem Führenden der Fahrenden zu: %d" % game._watched)
	_check(game._camera.global_position.distance_to(game._karts[2].position) < 9.0, "Kamera nicht am Kart")
	_check(game._spectate_banner != null and game._spectate_banner.visible, "Name fehlt")
	game._update_hud(STEP)
	_check(not game._speed_label.visible, "eigenes Tempo über dem fremden Kart")
	# Zweikampf: kein Hin und Her; ein klarer Führungswechsel schon
	game._progress[3] = 505.0
	watch.call(0.1)
	_check(game._watched == 2, "Kamera springt im Zweikampf")
	game._progress[3] = 530.0
	watch.call(0.1)
	_check(game._watched == 3, "Kamera folgt nicht dem neuen Führenden")
	var press := func(action: StringName) -> void:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = true
		game._unhandled_input(event)
	press.call(&"spectate_next")
	watch.call(0.1)
	_check(game._watched == 4, "Weiterschalten geht nicht: %d" % game._watched)
	_finish(game, 4)
	watch.call(0.1)
	_check(game._watched == 3, "bleibt an einem, der im Ziel ist")
	# Geht der Beobachtete, kommt der nächste
	NetworkManager.players.erase(3)
	game._on_player_left(3)
	watch.call(0.1)
	_check(game._watched == 2, "Gegangener wird weiter beobachtet")
	_check(is_equal_approx(game._end_timer, Game.AFTER_FIRST) and Game.AFTER_FIRST == 30.0, "nicht mehr 30 s nach dem Ersten")
	await _close(game)
	_done += 1


# --- Schlussbild -----------------------------------------------------------------------------

func _test_finale() -> void:
	var info := MinigameRegistry.get_info("kartrennen")
	_check(Game.TIME_LIMIT + Game.FINALE_TIME + 5.0 <= info.max_duration, "Schlussbild passt nicht in max_duration")
	var game := _open(3)
	_go(game)
	game._time = 80.0
	_finish(game, 2)
	_finish(game, 1)
	game._sv_progress = { 1: 9.0, 2: 9.0, 3: 5.0 }
	_check(_rankings.is_empty() and not game.is_ending(), "endet zu früh")
	_finish(game, 3)
	game._check_end()
	_check(game.is_ending() and _rankings.is_empty(), "Tafel kommt sofort")
	_check(game._finale.is_shown() and game._finale._left > 3.5, "Schlussbild fehlt oder ist zu kurz: %.1f s" % game._finale._left)
	_check(game._finale._banner.big == "Spieler 2" and game._finale._banner.note.contains("1:20.0"), "Text: %s, %s" % [game._finale._banner.big, game._finale._banner.note])
	_check(game._finale._figures == [game._karts[2].character], "Kamera nicht auf dem Sieger")
	_check(not game._hud.get_parent().visible, "Anzeigen des Rennens stehen noch da")
	var place: Vector3 = game._karts[1].position
	game._process(STEP)
	game._physics_process(STEP)
	_check(game._karts[1].position == place, "eigenes Kart rollt aus dem Bild")
	_check(game._spectate_banner == null or not game._spectate_banner.visible, "„Du schaust zu“ über dem Schlussbild")
	# Ein Weggang ändert nichts mehr
	NetworkManager.players.erase(3)
	game.on_player_left(3)
	_check(game.is_ending(), "Weggang beendet das Schlussbild")
	game.finish_now()
	_check(_rankings == [[[2], [1], [3]]], "Rangliste: %s" % [_rankings])
	await _close(game)
	_done += 1


func _test_team_finale() -> void:
	var game := _open(4, [[1, 3], [2, 4]])
	_go(game)
	game._time = 70.0
	for id in [2, 1, 4, 3]: # Team 2 und 4 vorn
		_finish(game, id)
	game._check_end()
	_check(game._finale._figures.size() == 2, "nicht das ganze Siegerteam im Bild: %d" % game._finale._figures.size())
	_check(game._finale._banner.note.contains("Spieler 2"), "Erster im Ziel fehlt: %s" % game._finale._banner.note)
	game.finish_now()
	_check(_rankings == [[[2, 4], [1, 3]]], "Rangliste: %s" % [_rankings])
	await _close(game)
	_done += 1


## Das Framework beendet die Runde, weil seine Zeit um ist: sofort ein Ergebnis, auch mitten im Schlussbild.
func _test_no_time_left() -> void:
	for running: bool in [false, true]:
		var game := _open(2)
		_go(game)
		if running:
			_finish(game, 1)
			_finish(game, 2)
			game._check_end()
		else:
			_phase(GameManager.Phase.PLAYING, 0.0)
		game.force_finish()
		_check(_rankings.size() == 1, "kein sofortiges Ergebnis")
		await _close(game)
	_done += 1


func _test_lineup() -> void:
	for count in range(1, 13):
		for front in range(1, count + 1):
			var spots := Lineup.spots(count, front)
			_check(spots.size() == count, "%d Karts, %d Plätze" % [count, spots.size()])
			for i in spots.size():
				_check(absf(spots[i].x) < Game.Track.HALF_WIDTH - 0.8, "Platz neben der Fahrbahn: %s" % spots[i])
				for k in i:
					_check(absf(spots[i].x - spots[k].x) > 1.8 or absf(spots[i].y - spots[k].y) > 2.5, "%d/%d: Plätze %d und %d zu dicht" % [count, front, k, i])
	_done += 1


# --- Bots ------------------------------------------------------------------------------------

## Fliegende Runde eines Bots: { "lap": Sekunden, "drifts": Anzahl }.
func _bot_lap(track: int, level: int) -> Dictionary:
	BotLevel._level = level
	CmdLine.get_args()["course"] = str(track)
	var game := _open(1)
	_go(game)
	game._is_bot = true
	game._bot_offset = 1.0
	var n: int = game._track.count()
	var time := 0.0
	var lines: Array[float] = []
	var drifts := 0
	var slow := 0
	while lines.size() < 3 and time < 130.0:
		var hint: int = game._hint
		var drifting: bool = game._drifting
		game._drive(STEP)
		time += STEP
		drifts += 1 if game._drifting and not drifting else 0
		slow += 1 if time > 3.0 and game._speed < 4.0 else 0
		if hint > n * 0.75 and game._hint < n * 0.25:
			lines.append(time)
	_check(lines.size() == 3 and slow == 0 and game._rescues == 0, "Strecke %d, Stärke %d: Bot hängt (%d Linien, %d langsame Bilder)" % [track, level, lines.size(), slow])
	var result := { "lap": lines[-1] - lines[-2] if lines.size() > 1 else INF, "drifts": drifts }
	await _close(game)
	return result


func _test_bot_drift() -> void:
	for track in Game.Track.LAYOUTS.size():
		var laps: Array = []
		for level in 3:
			laps.append(await _bot_lap(track, level))
		print("%s: Bot-Runde leicht %.2f s, mittel %.2f s (%d Drifts), schwer %.2f s (%d Drifts)" % [Game.Track.LAYOUTS[track]["name"],
				laps[0]["lap"], laps[1]["lap"], laps[1]["drifts"], laps[2]["lap"], laps[2]["drifts"]])
		_check(laps[0]["drifts"] == 0 and laps[1]["drifts"] > 0 and laps[2]["drifts"] > laps[1]["drifts"], "Drifts nicht nach Stärke abgestuft")
		_check(laps[2]["lap"] < laps[1]["lap"] and laps[1]["lap"] < laps[0]["lap"], "Driften macht den Bot nicht schneller")
	BotLevel._level = BotLevel.Level.MITTEL
	CmdLine.get_args()["course"] = "0"
	_done += 1


# --- Berührungen -----------------------------------------------------------------------------

## Kart auf freier Fahrt mit vollem Tempo, ohne Boostfelder; das zweite steht weit weg.
func _free_ride() -> Minigame:
	var game := _open(2)
	_go(game)
	game._track.boost_spots.clear()
	var i := 8
	game._pos = game._track.world(i)
	game._heading = game._track.heading(i)
	game._hint = i
	game._speed = Game.MAX_SPEED
	game._vel = game._track.tangents[i] * Game.MAX_SPEED
	game._karts[2].position = Vector3(0, 0, 900)
	return game


func _end(game: Minigame) -> void:
	GameManager.minigame = null
	game.free()


## Verlorener Weg (m) gegen freie Fahrt, wenn das andere Kart contact Sekunden lang seitlich anliegt und herüberdrängt.
## step: Schrittweite der Rechnung, again: noch eine kurze Berührung ab dieser Zeit. Dazu das Tempo am Ende.
func _lost_way(contact: float, step := STEP, again := -1.0) -> Array:
	var ways: Array[float] = []
	var speed := 0.0
	Input.action_press("move_forward")
	for touch: bool in [false, true]:
		var game := _free_ride()
		var way := 0.0
		var time := 0.0
		while time < 2.0 - step * 0.5:
			var touching := touch and (time < contact - step * 0.5 or (again >= 0.0 and time > again - step * 0.5 and time < again + 0.1 - step * 0.5))
			var side: Vector2 = Vector2(-sin(game._heading), -cos(game._heading)).orthogonal()
			game._karts[2].position = game._pos + Vector3(side.x, 0, side.y) * (Game.KART_RADIUS * 2.0 - 0.6 * step) + Vector3(game._vel.x, 0, game._vel.y) * step if touching else Vector3(0, 0, 900)
			var before := Vector2(game._pos.x, game._pos.z)
			var t: Vector2 = game._track.tangents[game._hint]
			game._drive(step)
			way += (Vector2(game._pos.x, game._pos.z) - before).dot(t)
			time += step
		ways.append(way)
		speed = game._speed
		_end(game)
	Input.action_release("move_forward")
	return [ways[0] - ways[1], speed]


func _test_contact() -> void:
	var brief: float = _lost_way(0.05)[0]
	var long := _lost_way(1.5)
	print("Berührung kostet: 0,05 s %.2f m, 1,5 s %.2f m (danach %.1f m/s)" % [brief, long[0], long[1]])
	_check(brief > 0.5 and brief < 2.5, "eine Berührung kostet nicht spürbar, aber fair Weg: %.2f m" % brief)
	_check(absf(long[0] - brief) < 0.4 and long[1] > Game.MAX_SPEED - 0.5, "langes Anliegen bremst weiter")
	for hertz: float in [30.0, 144.0, 240.0]:
		var other: float = _lost_way(1.5, 1.0 / hertz)[0]
		print("  bei %d Schritten je Sekunde %.2f m" % [hertz, other])
		_check(absf(other - long[0]) < 0.3, "Einbuße hängt an der Bildrate: %.2f m bei %d Hz, %.2f m bei 60" % [other, hertz, long[0]])
	_check(absf(_lost_way(0.05, STEP, 0.35)[0] - brief) < 0.4, "kurz gelöst zählt als neue Berührung")
	_check(_lost_way(0.05, STEP, 0.8)[0] > brief + 0.5, "eine neue Berührung nach der Trennung kostet nichts")
	_done += 1


## Weg in 3 s, zu Beginn mit Tempo start. rear: Ein schnelleres Kart fährt die ganze Zeit von hinten auf, der Server
## rechnet die Rempler dazu; overlap: so weit steckt es dabei in einem drin (Verzögerung im Netz).
func _pushed_way(rear: bool, start: float, overlap := 0.0) -> float:
	var game := _free_ride()
	game._speed = start
	game._vel = game._vel.normalized() * start
	game._is_bot = true # lenkt durch die Kurven
	game._bot_offset = 0.0
	BotLevel._level = BotLevel.Level.LEICHT # ohne Drift
	var gap := 2.4
	var pace := start + 4.0
	var way := 0.0
	for k in 180:
		var t: Vector2 = game._track.tangents[game._hint]
		if rear:
			pace = minf(pace + Game.ACCEL * STEP, Game.MAX_SPEED * Game.DRAFT_TOP)
			gap = maxf(gap - (pace - game._speed) * STEP, Game.KART_RADIUS * 2.0 - overlap)
			game._karts[2].position = game._pos - Vector3(t.x, 0, t.y) * gap + (Vector3(game._vel.x, 0, game._vel.y) * STEP if overlap > 0.0 else Vector3.ZERO)
			game._net[1]["pos"] = game._pos
			game._net[1]["vel"] = Vector3(game._vel.x, 0, game._vel.y)
			game._net[2]["pos"] = game._karts[2].position
			game._net[2]["vel"] = Vector3(t.x, 0, t.y) * pace
			var bumps: int = game._bump_count
			game._server_rams(STEP)
			if game._bump_count > bumps:
				pace -= 2.0 # der Rückstoß für den Hinteren
		var before := Vector2(game._pos.x, game._pos.z)
		game._drive(STEP)
		way += (Vector2(game._pos.x, game._pos.z) - before).dot(t)
	BotLevel._level = BotLevel.Level.MITTEL
	print("  %s ab %.0f m/s, %.1f m überlappt: %.2f m, %d Rempler" % ["geschoben" if rear else "allein", start, overlap, way, game._bump_count])
	_end(game)
	return way


func _test_push() -> void:
	var alone := _pushed_way(false, Game.MAX_SPEED)
	for overlap: float in [0.0, 0.3]:
		var pushed := _pushed_way(true, Game.MAX_SPEED, overlap)
		_check(pushed < alone + 0.05, "Anschieben bringt Weg: %.2f statt %.2f m" % [pushed, alone])
	# Wer langsamer ist, wird weiter angeschoben, aber nie über das normale Höchsttempo (außer er war schon schneller)
	var game := _free_ride()
	for pair: Array in [[5.0, 15.0], [20.0, Game.MAX_SPEED], [33.0, 33.0]]:
		game._speed = pair[0]
		game.apply_bump(Vector3(-sin(game._heading), 0, -cos(game._heading)) * 10.0)
		_check(is_equal_approx(game._speed, pair[1]), "Schub bei %.0f m/s gibt %.1f" % [pair[0], game._speed])
	_end(game)
	_done += 1
