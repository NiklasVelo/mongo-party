extends Node
## Test des Oinkspiels ohne Fenster und ohne echtes Mikrofon (ein Ersatz liefert künstliche Töne):
##   godot --headless --path . res://tools/oinkspiel_test.tscn
## Prüft vor allem: Das Mikrofon geht nur nach dem Ja und nur in diesem Minispiel an und ist nach jedem Ende wieder aus
## (Schluss, Abbruch, Verlassen, Wechsel zur Taste, kein Ton), ohne Mikrofon geht es mit der Taste weiter, die Taste bringt
## keinen Vorteil, Bots spielen eine Runde bis zur Wertung, Gleichstand und ungleiche Teams zählen richtig, und keine zwei
## Anzeigen liegen aufeinander. Den Zähler selbst prüft tools/oink_zaehler_test.gd.
## Endet mit 0 (alles gut) oder 1.

const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const Oinkspiel := preload("res://minigames/oinkspiel/oinkspiel.gd")
const Grenze := preload("res://minigames/oinkspiel/oink_grenze.gd")
const Mikro := preload("res://minigames/oinkspiel/oink_mikro.gd")
const Saustall := preload("res://minigames/oinkspiel/saustall.gd")
const STEP := 1.0 / 30.0
const RATE := 16000.0
const CANVASES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1280, 960), Vector2i(1720, 720)]


## Ersatz für den Ton-Eingang.
class FakeMic extends RefCounted:
	var active := false
	var opened := 0
	var error := OK
	var dead := false
	var gate := false ## Rauschunterdrückung: ohne Stimme lauter Nullen
	var gone := false ## abgezogen, es kommt nichts mehr
	var frames := PackedVector2Array()
	var rng := RandomNumberGenerator.new()

	func activate(on: bool) -> Error:
		if on:
			opened += 1
			if error != OK:
				return error
		active = on
		frames.clear()
		return OK

	func rate() -> float:
		return RATE

	func read() -> PackedVector2Array:
		var out := frames.duplicate()
		frames.clear()
		return out

	## Zeit vergeht: Raumrauschen, bei loud dazu ein rauer Ton.
	func pass_time(seconds: float, loud: bool) -> void:
		if gone:
			return
		for i in int(seconds * RATE):
			var x := 0.0 if dead or (gate and not loud) else rng.randf_range(-0.001, 0.001)
			if loud:
				x += 0.3 * sin(TAU * 200.0 * i / RATE) + 0.1 * sin(TAU * 620.0 * i / RATE)
			frames.append(Vector2(x, x))


var _failed := 0
var _checks := 0
var _done := 0
var _mic: FakeMic
var _game: Oinkspiel
var _rankings: Array = []
var _clock := 0.0


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	PartyTheme.install()
	get_window().size = CANVASES[0]
	await get_tree().process_frame
	var tests: Array[Callable] = [_test_consent, _test_known, _test_refused, _test_broken, _test_always_off, _test_key, _test_bots,
			_test_scores, _test_teams, _test_leavers, _test_layout, _test_texts]
	for test in tests:
		await test.call()
		_drop()
	# Ein Skriptfehler bricht nur die eine Funktion ab, das darf nicht als bestanden gelten
	_check(_done == tests.size(), "nur %d von %d Prüfungen bis zum Ende gekommen" % [_done, tests.size()])
	Mikro.test_driver = null
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


# --- Aufbau ---------------------------------------------------------------------------------------------

## Eine Runde mit count Spielern, man selbst ist Spieler 1. sizes: Teamgrößen (leer = solo).
func _build(count: int, sizes: Array = [], mic := true, bot := false) -> void:
	_drop()
	if bot:
		CmdLine.get_args()["bot"] = ""
	_mic = FakeMic.new()
	_mic.rng.seed = 3
	Mikro.test_driver = _mic if mic else null
	NetworkManager.players.clear()
	_rankings.clear()
	var ids: Array[int] = []
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Alexandra Mey %02d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
		ids.append(id)
	var teams: Array = []
	var next := 0
	for size: int in sizes:
		teams.append(ids.slice(next, next + size))
		next += size
	GameManager.teams = teams
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_end_msec = Time.get_ticks_msec() + 3600000
	var info := MinigameRegistry.get_info("oinkspiel")
	_game = (load(info.scene_path) as PackedScene).instantiate()
	_game.info = info
	_game.players = ids
	_game.teams = teams
	_game.finished.connect(func(ranking: Array) -> void: _rankings.append(ranking))
	add_child(_game)
	_game.set_process(false) # die Zeit läuft hier von Hand
	_game.setup(ids, teams)
	_clock = 0.0


func _drop() -> void:
	if _game:
		_game.free()
		_game = null
	CmdLine.get_args().erase("bot")
	GameManager.teams = []
	GameManager.phase = GameManager.Phase.LOBBY


## Lässt seconds vergehen. oinks_per_second: so oft grunzt man dabei ins Ersatz-Mikrofon.
func _run(seconds: float, oinks_per_second := 0.0) -> void:
	var end := _clock + seconds
	while _clock < end - 0.0001:
		_clock += STEP
		_game._mic.set_process(false)
		if _mic.active:
			_mic.pass_time(STEP, oinks_per_second > 0.0 and fposmod(_clock * oinks_per_second, 1.0) < 0.15 * oinks_per_second)
			if _game._mic.is_open():
				_game._mic._process(STEP)
		_game._process(STEP)
		_game._finale._process(STEP)


func _run_until(phase: Oinkspiel.Phase, oinks_per_second := 0.0) -> bool:
	for i in 1200:
		if _game._phase == phase:
			return true
		_run(STEP, oinks_per_second)
	return false


func _tap(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	_game._unhandled_input(event)


# --- Mikrofon ----------------------------------------------------------------------------------------------

func _test_consent() -> void:
	GameHelp.forget_all()
	_build(1)
	_check(_mic.opened == 0, "Mikrofon geht schon im Ladescreen an")
	_game.start()
	_run(0.5)
	_check(_game._voice == Oinkspiel.Voice.ASK and _mic.opened == 0, "beim ersten Mal geht das Mikrofon ohne Frage an")
	_tap(&"jump")
	_check(_mic.opened == 0, "wer schon auf die Taste hämmert, sagt damit Ja")
	_check(_game._hud.meter.status == "MIKROFON AUS", "Leiste sagt nicht, dass es aus ist")
	_run(1.0)
	_tap(&"jump")
	_run(STEP)
	_check(_mic.active and _game._hud.meter.on and _game._hud.meter.visible, "nach dem Ja ist es nicht an oder nicht angezeigt")
	_run(2.5)
	_check(_game._voice == Oinkspiel.Voice.PROBE, "nach der Stille kommt keine Probe")
	_run(1.6, 2.0)
	_check(_game._voice == Oinkspiel.Voice.MIC and _game._ready_ids.has(1), "zwei Probe-Oinks reichen nicht")
	_check(_game._limit.counts[1] >= 2, "Probe-Oinks kommen nicht an")
	_check(_run_until(Oinkspiel.Phase.OINK), "es geht nicht los")
	_check(_game._counts[1] == 0 and _game._limit.counts[1] == 0, "Probe-Oinks zählen mit")
	_run(10.0, 2.0)
	_run(3.0)
	_check(absi(_game._counts[1] - 20) <= 1, "20 Oinks, gezählt %d" % _game._counts[1])
	_check(_game._stall.piglets_of(0) == _game._counts[1] / Saustall.PER_PIGLET, "Ferkelturm passt nicht zur Zahl")
	_check(_run_until(Oinkspiel.Phase.STOP), "Runde endet nicht")
	_check(not _mic.active, "Mikrofon ist nach dem letzten Oink noch an")
	_check(_run_until(Oinkspiel.Phase.DONE), "keine Wertung")
	_run(5.0)
	_check(_rankings == [[[1]]], "Rangliste: %s" % [_rankings])
	_check(_mic.opened == 1 and not _mic.active, "Mikrofon ging noch einmal an")
	_done += 1


func _test_known() -> void:
	_build(1) # die Erlaubnis von eben gilt weiter
	_game.start()
	_run(STEP)
	_check(_mic.active and _game._voice == Oinkspiel.Voice.QUIET, "erlaubtes Mikrofon geht beim nächsten Mal nicht an")
	_check(not GameHelp.is_new(Oinkspiel.CONSENT), "Erlaubnis nicht gemerkt")
	# Dauerton: höchstens nichts
	_run_until(Oinkspiel.Phase.OINK)
	_mic.pass_time(5.0, true)
	_run(STEP)
	_check(_game._limit.counts[1] == 0, "Dauerton zählt")
	# Mitten in der Runde aus: weiter mit der Taste, an geht es dann nicht mehr
	_tap(&"interact")
	_check(not _mic.active and _game._voice == Oinkspiel.Voice.KEY, "E schaltet das Mikrofon nicht aus")
	_run(1.0)
	_tap(&"interact")
	_check(not _mic.active, "Mikrofon geht mitten in der Runde wieder an")
	_tap(&"jump")
	_run(0.5)
	_check(_game._counts[1] == 1, "nach dem Wechsel zählt die Taste nicht")
	_done += 1


func _test_refused() -> void:
	GameHelp.forget_all()
	_build(2)
	_game.start()
	_run(1.2)
	_tap(&"interact")
	_check(_mic.opened == 0 and _game._voice == Oinkspiel.Voice.KEY and _game._ready_ids.has(1), "Nein führt nicht zur Taste")
	_check(GameHelp.is_new(Oinkspiel.CONSENT), "ein Nein wird als Ja gemerkt")
	# Doch noch: solange das Einpegeln läuft
	_tap(&"interact")
	_check(_mic.active, "Umentscheiden geht nicht")
	_tap(&"interact")
	_check(not _mic.active, "und zurück geht nicht")
	# Gar keine Antwort: nichts hängt, das Mikrofon bleibt aus
	GameHelp.forget_all()
	_build(2)
	_game.start()
	_check(_run_until(Oinkspiel.Phase.OINK) and _clock <= Oinkspiel.TUNE_TIME + Oinkspiel.READY_TIME + 0.5, "ohne Antwort hängt der Start (%.1f s)" % _clock)
	_check(_mic.opened == 0 and _game._voice == Oinkspiel.Voice.KEY, "ohne Antwort geht das Mikrofon an")
	_done += 1


func _test_broken() -> void:
	GameHelp.mark_seen(Oinkspiel.CONSENT)
	# Das System verbietet es oder es gibt kein Gerät
	_build(1)
	_mic.error = FAILED
	_game.start()
	_run(0.2)
	_check(not _mic.active and _game._voice == Oinkspiel.Voice.KEY and _game._no_mic, "Fehler beim Einschalten führt nicht zur Taste")
	# Es geht an, liefert aber nur Nullen (stummgeschaltet)
	_build(1)
	_mic.dead = true
	_game.start()
	_run(6.5)
	_check(not _mic.active and _game._voice == Oinkspiel.Voice.KEY and _game._no_mic, "stummes Mikrofon führt nicht zur Taste")
	_run_until(Oinkspiel.Phase.OINK)
	_tap(&"jump")
	_run(0.5)
	_check(_game._counts[1] == 1, "danach zählt die Taste nicht")
	# Rauschunterdrückung: zwischen den Oinks lauter Nullen, das Mikrofon bleibt trotzdem an
	_build(1)
	_mic.gate = true
	_game.start()
	_run(2.5)
	_check(_mic.active, "Rauschunterdrückung gilt beim Einpegeln als stummes Mikrofon")
	_run_until(Oinkspiel.Phase.OINK, 2.0)
	_run(4.0)
	_run(5.0, 2.0)
	_run(0.5)
	_check(_mic.active and _game._counts[1] >= 9, "mit Rauschunterdrückung nur %d Oinks" % _game._counts[1])
	# Mitten in der Runde abgezogen: weiter mit der Taste
	_mic.gone = true
	_run(3.5)
	_check(not _mic.active and _game._voice == Oinkspiel.Voice.KEY, "abgezogenes Mikrofon führt nicht zur Taste")
	# Ohne Fenster und ohne Ersatz: kein Mikrofon möglich
	_build(1, [], false)
	_check(not Mikro.possible(), "ohne Ton-Eingang gilt das Mikrofon als möglich")
	_game.start()
	_run(0.2)
	_check(_game._voice == Oinkspiel.Voice.KEY, "ohne Ton-Eingang keine Taste")
	_check(not ProjectSettings.get_setting(Mikro.SETTING, false), "Projekteinstellung für die Aufnahme ist an")
	_done += 1


## Jeder Weg aus der Runde schaltet das Mikrofon aus.
func _test_always_off() -> void:
	for way: String in ["Verlassen", "Abbruch", "Zeitlimit", "Fenster zu", "eigene Uhr"]:
		_build(3)
		_game.start()
		_run(3.0)
		_check(_mic.active, "%s: Mikrofon war gar nicht an" % way)
		match way:
			"Verlassen": # so räumt das Framework auf, auch wenn die Verbindung weg ist
				_game.free()
				_game = null
			"Abbruch":
				remove_child(_game)
			"Zeitlimit":
				_game.force_finish()
				_check(_rankings.size() == 1, "Zeitlimit liefert kein Ergebnis")
			"Fenster zu":
				_game.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
			"eigene Uhr":
				for i in 80:
					_mic.pass_time(0.01, false)
					_game._mic.read()
					_game._mic._process(1.0)
		_check(not _mic.active, "%s: Mikrofon bleibt an" % way)
	_done += 1


# --- Taste ----------------------------------------------------------------------------------------------------

func _test_key() -> void:
	var results := {}
	for style: String in ["Hämmern", "Takt", "Mikrofon"]:
		GameHelp.mark_seen(Oinkspiel.CONSENT)
		_build(1)
		_mic.error = OK if style == "Mikrofon" else FAILED
		_game.start()
		_run_until(Oinkspiel.Phase.OINK, 2.5)
		var next := 0.0
		while _game._phase == Oinkspiel.Phase.OINK:
			next -= STEP
			if style != "Mikrofon" and next <= 0.0:
				next = 0.12 if style == "Hämmern" else 0.6
				_tap(&"jump")
			_run(STEP, 2.5)
		_run_until(Oinkspiel.Phase.DONE)
		results[style] = _game._limit.counts[1]
	_check(results["Hämmern"] <= 2, "Hämmern bringt %d Oinks" % results["Hämmern"])
	_check(results["Takt"] >= 35, "im Takt nur %d Oinks" % results["Takt"])
	_check(results["Takt"] <= Oinkspiel.DURATION * Grenze.KEY_RATE + Grenze.BURST, "Taste zu schnell: %d" % results["Takt"])
	_check(results["Mikrofon"] > results["Takt"], "Taste (%d) schlägt Mikrofon (%d)" % [results["Takt"], results["Mikrofon"]])
	print("Oinks je Runde: ", results)
	_done += 1


# --- Wertung ----------------------------------------------------------------------------------------------------

## Der eigene Spieler als Bot, die anderen melden wie Bots übers Netz.
func _test_bots() -> void:
	_build(12, [], true, true)
	_check(_game._bot, "Bot nicht erkannt")
	_game.start()
	for id in range(2, 13):
		_game._ready_ids[id] = true
	_check(_run_until(Oinkspiel.Phase.OINK) and _clock < 9.0, "alle bereit, trotzdem %.1f s Wartezeit" % _clock)
	_check(_mic.opened == 0, "ein Bot schaltet das Mikrofon ein")
	var totals := {}
	var peak := 0
	while _game._phase != Oinkspiel.Phase.DONE:
		for id in range(2, 13):
			totals[id] = int(_clock * (1.0 + 0.1 * id))
			_game._limit.report(id, totals[id], false)
		_run(0.2)
		peak = maxi(peak, _game._counts[1])
	_check(peak >= 25 and peak <= 60, "Bot kommt auf %d Oinks" % peak)
	_run(6.0)
	_check(_rankings.size() == 1 and _rankings[0][0] == [12], "Ergebnis der Bot-Runde: %s" % [_rankings])
	_check(_game.is_finished(), "Runde nicht zu Ende")
	print("Bot: %d Oinks in %d s" % [peak, int(Oinkspiel.DURATION)])
	_done += 1


## Setzt Oinks direkt beim Server und wertet.
func _score(counts: Dictionary) -> Array:
	_game.start()
	_run_until(Oinkspiel.Phase.OINK)
	for id: int in counts:
		_game._limit.counts[id] = counts[id]
	_game._end_game()
	_run(6.0)
	return _rankings[0] if _rankings.size() == 1 else []


func _test_scores() -> void:
	_build(5)
	_check(_score({ 1: 7, 2: 30, 3: 7, 4: 0, 5: 12 }) == [[2], [5], [1, 3], [4]], "Gleichstand: %s" % [_rankings])
	_check(Loc.render(_game._result_text([2])) == "mit 30 Oinks" and Loc.render(_game._result_text([4])) == "mit 0 Oinks", "Text am Schluss")
	var entries := _game.get_record_entries()
	_check(entries.size() == 5, "Rekorde: %d gemeldet" % entries.size())
	_check_finale("fünf Spieler", [2])
	_build(12)
	_score({ 10: 40 })
	_check_finale("zwölf Spieler, hinten", [10])
	_build(12)
	_score({ 1: 40, 12: 40 })
	_check_finale("zwei Sieger, vorn und hinten", [1, 12])
	_build(3)
	_check(_score({}) == [[1, 2, 3]], "niemand oinkt: %s" % [_rankings])
	_done += 1


## Schlussbild: Die Sieger sind samt Goldener Sau zu sehen, zwischen Kinobalken und Namensband, und kein Schild steht dahinter.
func _check_finale(what: String, winners: Array) -> void:
	_check(_game._camera.is_current(), what + ": falsche Kamera")
	for id: int in winners:
		var spot: Vector3 = _game._spots[_game._places[id]]
		var top := _game._camera.unproject_position(spot + Vector3(0, 2.8, 0))
		var feet := _game._camera.unproject_position(spot)
		_check(top.y > 54.0 and feet.y < 500.0 and top.x > 60.0 and top.x < 1220.0, "%s: Sieger %d nicht im Bild (%s, %s)" % [what, id, top, feet])
	for place in _game._spots.size():
		for label: Label3D in _game._stall.sign_labels(place):
			var at := _game._camera.unproject_position(label.global_position)
			_check(not label.visible or absf(at.y - 556.0) > 85.0, "%s: Schild %d hinter dem Namen des Siegers (%s)" % [what, place, at])


func _test_teams() -> void:
	_build(5, [3, 2])
	# 3 Köpfe mit 60 zusammen verlieren gegen 2 Köpfe mit 44
	_check(_score({ 1: 20, 2: 20, 3: 20, 4: 22, 5: 22 }) == [[4, 5], [1, 2, 3]], "ungleiche Teams: %s" % [_rankings])
	_check(Loc.render(_game._result_text([4, 5])) == "im Schnitt 22,0 Oinks je Kopf", "Text am Schluss: " + Loc.render(_game._result_text([4, 5])))
	_build(5, [3, 2])
	_check(_score({ 1: 10, 2: 11, 3: 12, 4: 8, 5: 14 }) == [[1, 2, 3, 4, 5]], "gleicher Schnitt ist kein Gleichstand: %s" % [_rankings])
	var info := MinigameRegistry.get_info("oinkspiel")
	var uneven: Array[int] = [3, 2]
	_check(info.fits_teams(uneven) and info.supports_teams, "3 gegen 2 geht im Team-Modus nicht")
	_done += 1


func _test_leavers() -> void:
	_build(4, [2, 2])
	_game.start()
	_run_until(Oinkspiel.Phase.OINK)
	NetworkManager.players.erase(4)
	_game.on_player_left(4)
	_game._limit.report(4, 50, false)
	_run(1.0)
	_check(_game._limit.counts[4] == 0, "wer weg ist, oinkt weiter")
	for id: int in [1, 2, 3]:
		_game._limit.counts[id] = [10, 10, 11][id - 1]
	_game._end_game()
	_run(6.0)
	_check(_rankings.size() == 1 and _rankings[0][0].has(3), "Team mit einem Weggegangenen: %s" % [_rankings])
	# Im Einpegeln wartet niemand auf ihn
	_build(2)
	_mic.error = FAILED
	_game.start()
	NetworkManager.players.erase(2)
	_game.on_player_left(2)
	_check(_run_until(Oinkspiel.Phase.READY) and _clock < 5.0, "wartet auf einen, der weg ist (%.1f s)" % _clock)
	_done += 1


# --- Anzeigen ----------------------------------------------------------------------------------------------------

func _test_layout() -> void:
	GameHelp.forget_all()
	for canvas in CANVASES:
		get_window().size = canvas
		_build(8, [4, 4])
		_game.start()
		_run(1.2)
		await get_tree().process_frame
		_check_rects("%s Frage" % canvas)
		_tap(&"jump")
		_run(2.3)
		await get_tree().process_frame
		_check_rects("%s Probe" % canvas)
		_run_until(Oinkspiel.Phase.READY)
		await get_tree().process_frame
		_check_rects("%s Countdown" % canvas)
		_run_until(Oinkspiel.Phase.OINK)
		_run(0.3)
		await get_tree().process_frame
		_check_rects("%s Los" % canvas)
		_run(1.0)
		await get_tree().process_frame
		_check(_game._hud.teams.visible and not _game._hud.board.visible, "%s: Teamstand fehlt" % canvas)
		_check_rects("%s Runde" % canvas)
		GameHelp.forget_all()
	# Alle Figuren, Schilder und Ferkeltürme im Bild, die Namen verdecken nichts
	get_window().size = CANVASES[0]
	for count in range(1, 13):
		_build(count)
		await get_tree().process_frame
		var signs: Array[Rect2] = []
		for id: int in _game._figures:
			var spot: Vector3 = _game._spots[_game._places[id]]
			var feet := _game._camera.unproject_position(spot + Vector3(0, -0.85, 0.7))
			var head := _game._camera.unproject_position(spot + Vector3(0, 2.2, 0))
			_check(feet.y < 720.0 - 112.0, "%d Spieler: Schild unter der Leiste (%d)" % [count, feet.y])
			_check(head.y > 164.0, "%d Spieler: Kopf hinter der Tafel (%d)" % [count, head.y])
			_check(head.x > 30.0 and head.x < 1250.0, "%d Spieler: Figur am Rand (%d)" % [count, head.x])
			_check(not _game._figures[id].get_node("Model/NameTag").visible, "Name schwebt über dem Kopf")
			var label: Label3D = _game._stall._signs[_game._places[id]]["name"]
			var half := label.font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x * label.pixel_size / 2.0
			_check(half <= 0.78, "Name ragt über das Schild")
			var from := _game._camera.unproject_position(label.global_position + Vector3(-0.9, 0.2, 0))
			var to := _game._camera.unproject_position(label.global_position + Vector3(0.9, -0.6, 0))
			signs.append(Rect2(from, to - from))
		for i in signs.size():
			for j in i:
				_check(not signs[i].intersects(signs[j]), "%d Spieler: Schilder %d und %d übereinander" % [count, j, i])
	_done += 1


func _check_rects(what: String) -> void:
	var hud := _game._hud
	var shown: Array = [hud.clock, hud.board, hud.meter, hud.teams].filter(func(c: Control) -> bool: return c != null and c.is_visible_in_tree())
	_check(shown.size() >= 2, "%s: nur %d Anzeigen" % [what, shown.size()])
	var screen := get_viewport().get_visible_rect()
	for i in shown.size():
		var rect: Rect2 = shown[i].get_global_rect()
		_check(screen.encloses(rect), "%s: Anzeige ragt aus dem Bild: %s" % [what, rect])
		for j in i:
			_check(not rect.intersects(shown[j].get_global_rect()), "%s: zwei Anzeigen übereinander: %s, %s" % [what, rect, shown[j].get_global_rect()])


## Kein Text wird abgeschnitten, deutsch wie englisch, und alle englischen Texte sind da.
func _test_texts() -> void:
	var texts: Array = [["MIKROFON AUS", 18, 562], ["MIKROFON AN: Nur dein Rechner hört zu", 18, 562], ["MIKROFON AUS: Du oinkst mit {jump}", 18, 562],
			["Der Ton bleibt immer auf deinem Rechner.", 15, 588], ["Verschluckt! Erst Luft holen, dann drücken.", 15, 588],
			["Kurz und laut oinken, dazwischen Pause · {interact}: Mikrofon aus, weiter mit Taste", 15, 588],
			["{interact}: Mikrofon aus, weiter mit Taste", 15, 588],
			["Balken voll? Dann {jump}! Zu früh gedrückt heißt neu Luft holen.", 15, 588],
			["Wer am öftesten oinkt, gewinnt!", 19, 748], ["Das Team mit den meisten Oinks je Kopf gewinnt!", 19, 748],
			["OINKT!", 44, 748], ["AUS!", 44, 748], ["Gleich wird geoinkt!", 44, 748], ["Alle machen gerade ihre Oink-Probe.", 19, 748],
			["Darf dein Mikrofon mitoinken?", 44, 748], ["Gezählt wird auf deinem Rechner. Kein Ton wird verschickt oder gespeichert.", 19, 748],
			["{jump}: Mikrofon an", 18, 320], ["{interact}: lieber mit Taste", 18, 320], ["Pssst! Kurz still sein …", 44, 748],
			["Dein Rechner misst, wie laut es bei dir ist.", 19, 748], ["Und jetzt: oink mal!", 44, 748], ["Klingt nach Schwein!", 44, 748],
			["Gleich geht's los. Noch zählt nichts.", 19, 748], ["Es kommt kein Ton vom Mikrofon, die Taste geht genauso.", 19, 748],
			["{interact}: doch lieber mit Mikrofon", 19, 748], ["Oink mit {jump}!", 44, 748]] # noloc
	for language: String in ["de", "en"]:
		Languages.apply(language)
		for entry: Array in texts:
			var shown := Keybinds.fill(tr(entry[0]))
			var font: Font = PartyTheme.TitleFont if entry[1] in [18, 44] else ThemeDB.fallback_font
			var wide := font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, entry[1]).x
			_check(wide <= entry[2], "%s: „%s“ ist %d statt höchstens %d breit" % [language, shown, wide, entry[2]])
			_check(language == "de" or tr(entry[0]) != entry[0], "nicht übersetzt: " + entry[0])
	Languages.apply(Languages.ORIGINAL)
	_done += 1
