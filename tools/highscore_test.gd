extends Node
## Test der ewigen Rekorde ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/highscore_test.tscn
## Endet mit 0 (alles gut) oder 1. Der Weg über das echte Netz: tools/highscore_lauf.sh

const Highscores := preload("res://core/highscores.gd")
const CmdLine := preload("res://core/cmdline.gd")
const AccountReporter := preload("res://core/account/account_reporter.gd")
const OverlayScene := preload("res://ui/round_overlay.tscn")
const PATH := "user://rekorde_test.json"
const DAY := "2026-12-31"

var _failed := 0
var _checks := 0


func _ready() -> void:
	_clean()
	_test_store()
	_test_broken_files()
	_test_boards()
	_test_text()
	await _test_round()
	_clean()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _clean() -> void:
	for ending: String in ["", ".neu", ".kaputt"]:
		if FileAccess.file_exists(PATH + ending):
			DirAccess.remove_absolute(PATH + ending)


func _write(text: String) -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()


class FakeReporter extends AccountReporter:
	var sent: Array = []

	func send(path: String, body: Dictionary) -> void:
		sent.append([path, body])


## Meldung an den Konto-Dienst: Rekorde nennen die Spielversion des Servers.
func _test_service_report() -> void:
	var reporter := FakeReporter.new()
	var before := PlayerProfiles._reporter
	PlayerProfiles._reporter = reporter
	Account._server_key = "test"
	GameManager._report_records()
	Account._server_key = ""
	PlayerProfiles._reporter = before
	_check(reporter.sent.size() == 1 and reporter.sent[0][0] == "/v1/server/records"
			and reporter.sent[0][1].get("game_version") == GameVersion.current(), "Meldung ohne Spielversion: %s" % [reporter.sent])
	reporter.free()


# --- Speicher, Richtung, Gleichstand -----------------------------------------------------

func _test_store() -> void:
	var store := Highscores.new(PATH)
	_check(store.get_record("a").is_empty(), "ohne Datei gibt es schon einen Rekord")
	# Mehr ist besser
	var first := store.submit("a", 10.0, "Anna", false, DAY)
	_check(not first.is_empty() and first["old"].is_empty(), "erster Wert ist kein Rekord")
	_check(store.submit("a", 9.0, "Ben", false, DAY).is_empty(), "weniger Punkte sind ein Rekord")
	_check(store.submit("a", 10.0, "Ben", false, DAY).is_empty(), "Gleichstand (Punkte) ist ein Rekord")
	var second := store.submit("a", 11.0, "Ben", false, DAY)
	_check(second.get("name") == "Ben" and second["old"]["name"] == "Anna", "mehr Punkte sind kein Rekord")
	# Kürzer ist besser
	var time_key := Highscores.make_key("z", "Strecke")
	store.submit(time_key, 61.234, "Anna", true, DAY)
	_check(store.submit(time_key, 61.3, "Ben", true, DAY).is_empty(), "längere Zeit ist ein Rekord")
	_check(store.submit(time_key, 61.232, "Ben", true, DAY).is_empty(), "Gleichstand (Zeit) ist ein Rekord")
	_check(not store.submit(time_key, 61.22, "Ben", true, DAY).is_empty(), "kürzere Zeit ist kein Rekord")
	# Unsinn
	for value: float in [0.0, -5.0, NAN, INF]:
		_check(store.submit("unsinn", value, "X", false, DAY).is_empty(), "Rekord mit %s" % value)
	# Neustart
	var again := Highscores.new(PATH)
	_check(again.get_record("a") == { "value": 11.0, "name": "Ben", "date": DAY }, "Rekord nach Neustart falsch")
	_check(again.submit(time_key, 61.22, "Cem", true, DAY).is_empty(), "Gleichstand nach Neustart ist ein Rekord")
	_check(again.get_record("z").is_empty(), "Varianten sind nicht getrennt")
	_check(not FileAccess.file_exists(PATH + ".neu"), "Temp-Datei liegt noch da")
	# Mehrere Werte einer Runde
	var entries := [{ "name": "A", "value": 5.0 }, { "name": "B", "value": 7.0 }, { "name": "A", "value": 7.0 },
			{ "name": "B", "value": 7.0 }]
	_check(Highscores.best_entry(entries, false) == { "name": "B & A", "value": 7.0 }, "bester Wert (Punkte) falsch")
	_check(Highscores.best_entry(entries, true) == { "name": "A", "value": 5.0 }, "bester Wert (Zeit) falsch")
	_check(Highscores.best_entry([{ "name": "A", "value": 0.0 }], false).is_empty(), "0 Punkte sind ein Rekord")


func _test_broken_files() -> void:
	for text: String in ["", "{ kaputt", "[1, 2]", "{\"records\": 5}"]:
		_clean()
		_write(text)
		var store := Highscores.new(PATH)
		_check(store.get_record("a").is_empty(), "kaputte Datei liefert einen Rekord: " + text)
		_check(FileAccess.file_exists(PATH + ".kaputt"), "kaputte Datei nicht aufgehoben: " + text)
		store.submit("a", 3.0, "Anna", false, DAY)
		_check(Highscores.new(PATH).get_record("a").get("value") == 3.0, "nach kaputter Datei nicht gespeichert: " + text)
	_clean()
	_write('{"records": {"gut": {"value": 4, "name": "Anna"}, "a": 1, "b": {"value": "x", "name": "B"}, "c": {"value": 2}}}')
	var mixed := Highscores.new(PATH)
	_check(mixed.get_record("gut") == { "value": 4.0, "name": "Anna", "date": "" }, "guter Eintrag ging verloren")
	for key: String in ["a", "b", "c"]:
		_check(mixed.get_record(key).is_empty(), "kaputter Eintrag zählt: " + key)
	# Nicht schreibbar: Der Rekord gilt trotzdem, bis der Server endet.
	var locked := Highscores.new("user://gibt/es/nicht/rekorde.json")
	_check(not locked.submit("a", 3.0, "Anna", false, DAY).is_empty(), "ohne Schreibrecht kein Rekord")
	_check(locked.get_record("a").get("name") == "Anna", "Rekord ohne Schreibrecht sofort vergessen")
	_clean()


# --- Bestenlisten -------------------------------------------------------------------------

func _test_boards() -> void:
	# Eine Datei von früher (ohne Bestenlisten) bleibt gültig und behält ihre Rekorde.
	_write('{"version": 1, "records": {"rennen": {"value": 80.5, "name": "Anna", "date": "2026-01-02"}}}')
	var store := Highscores.new(PATH)
	_check(store.get_board("rennen").is_empty(), "alte Datei liefert eine Bestenliste")
	var first := store.submit_board("rennen", [{ "name": "Anna", "value": 26.0 }, { "name": "Ben", "value": 25.0 },
			{ "name": "Anna", "value": 24.504 }, { "name": "Cem", "value": NAN }, { "name": "Ben", "value": 0.0 }], true, DAY)
	_check(first == [{ "value": 24.5, "name": "Anna", "date": DAY, "new": true },
			{ "value": 25.0, "name": "Ben", "date": DAY, "new": true }], "Bestenliste falsch: %s" % [first])
	_check(store.submit_board("rennen", [{ "name": "ANNA", "value": 24.5 }, { "name": "Ben", "value": 26.0 }], true, DAY).is_empty(),
			"schlechtere Zeiten ändern die Bestenliste")
	_check(store.submit_board("rennen", [], true, DAY).is_empty(), "leere Runde ändert die Bestenliste")
	# Gleichstand kommt dahinter, wer sich verbessert, steht nur einmal drin
	var second := store.submit_board("rennen", [{ "name": "Cem", "value": 24.5 }, { "name": "ben", "value": 24.0 }], true, "2027-01-01")
	_check(second.map(func(e: Dictionary) -> String: return e["name"]) == ["ben", "Anna", "Cem"], "Reihenfolge: %s" % [second])
	_check(not second[1].has("new"), "alter Eintrag gilt als neu")
	# Neustart
	var again := Highscores.new(PATH)
	_check(again.get_board("rennen").map(func(e: Dictionary) -> float: return e["value"]) == [24.0, 24.5, 24.5]
			and again.get_board("rennen")[1] == { "value": 24.5, "name": "Anna", "date": DAY }, "Bestenliste nach Neustart falsch")
	_check(again.get_record("rennen") == { "value": 80.5, "name": "Anna", "date": "2026-01-02" }, "Rekord aus alter Datei verloren")
	again.submit("rennen", 70.0, "Ben", true, DAY)
	_check(Highscores.new(PATH).get_board("rennen").size() == 3, "neuer Rekord löscht die Bestenliste")
	# Höchstens BOARD_SIZE Plätze, mehr Punkte sind besser
	var many := []
	for i in Highscores.BOARD_SIZE + 3:
		many.append({ "name": "S%d" % i, "value": 10.0 + i })
	var full := again.submit_board("punkte", many, false, DAY)
	_check(full.size() == Highscores.BOARD_SIZE and full[0]["value"] == 22.0, "volle Bestenliste falsch: %s" % [full])
	_check(again.submit_board("punkte", [{ "name": "X", "value": 1.0 }], false, DAY).is_empty(), "zu schlecht für die Liste")
	# Kaputte Einträge
	_write('{"records": {}, "boards": {"a": 5, "b": [1, {"value": "x", "name": "B"}, {"value": 4, "name": "Anna"}, {"value": 5, "name": "anna"}]}}')
	var mixed := Highscores.new(PATH)
	_check(mixed.get_board("a").is_empty() and mixed.get_board("b") == [{ "value": 4.0, "name": "Anna", "date": "" }],
			"kaputte Bestenliste: %s" % [mixed.get_board("b")])
	_clean()


func _test_text() -> void:
	_check(Highscores.format_value(61.23, true, "") == "1:01.23", "Zeit falsch angezeigt")
	_check(Highscores.format_value(0.87, true, "") == "0.87 s", "kurze Zeit falsch angezeigt")
	_check(Highscores.format_value(59.999, true, "") == "1:00.00", "gerundete Zeit falsch angezeigt")
	_check(Highscores.format_value(70.0, false, "Felder") == "70 Felder", "Punkte falsch angezeigt")
	_check(Highscores.format_date(DAY) == "31.12.2026", "Datum falsch angezeigt")


# --- Echte Runden mit dem GameManager -----------------------------------------------------

func _test_round() -> void:
	var main := Node.new()
	main.name = "Main"
	var world := Node3D.new()
	world.name = "World"
	main.add_child(world)
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	GameManager.set_process(false) # die Phasen schaltet der Test
	GameManager._highscores = Highscores.new(PATH)
	GameManager.test_records_local = true # ohne offiziellen Server zählen Rekorde sonst nicht
	CmdLine.get_args()["minigame"] = "tasten_duell"
	CmdLine.get_args()["mutation"] = "aus" # sonst käme zufällig eine mit eigenem Rekord
	NetworkManager.mode = NetworkManager.Mode.SERVER
	_join(2)
	_join(3)

	# Erster Rekord
	await _start_round()
	_check(GameManager.record == { "variant": {} }, "vor der ersten Runde: %s" % GameManager.record)
	_finish_round({ 2: 50, 3: 70 })
	_check(GameManager.record.get("broken") == true and GameManager.record.get("name") == "S3"
			and GameManager.record.get("value") == 70.0, "erster Rekord: %s" % GameManager.record)
	_check(Highscores.new(PATH).get_record("tasten_duell").get("value") == 70.0, "Rekord nicht gespeichert")

	# Gleichstand
	await _start_round()
	_check(GameManager.record.get("name") == "S3" and not GameManager.record.has("broken"), "Anzeige beim Start fehlt")
	_finish_round({ 2: 70, 3: 10 })
	_check(not GameManager.record.has("broken"), "Gleichstand ist ein Rekord")

	# Unmöglich viel, Fremde, Client
	await _start_round()
	var game := GameManager.minigame
	game.report_record([2], 100000.0)
	game.report_record([99], 80.0)
	NetworkManager.mode = NetworkManager.Mode.CLIENT
	game.report_record([2], 80.0)
	NetworkManager.mode = NetworkManager.Mode.SERVER
	_check(game.get_record_entries().is_empty(), "unerlaubte Meldung angenommen: %s" % [game.get_record_entries()])
	# Wer geht, bekommt keinen Rekord mehr
	game.report_record([2], 90.0)
	var gone: Dictionary = NetworkManager.players[2]
	NetworkManager.players.erase(2)
	_finish_round({ 3: 5 })
	_check(not GameManager.record.has("broken"), "Rekord für jemanden, der weg ist")
	NetworkManager.players[2] = gone

	# Vom Framework abgebrochen
	await _start_round()
	GameManager.minigame.report_record([2], 90.0)
	GameManager._set_phase(GameManager.Phase.PLAYING)
	GameManager._phase_time_left = 0.0
	GameManager._process(0.0)
	_check(GameManager.phase == GameManager.Phase.ROUND_RESULTS and not GameManager.record.has("broken"),
			"Rekord in abgebrochener Runde")

	# Gebrochen, und so kommt es bei den Clients an
	await _start_round()
	_finish_round({ 2: 75, 3: 70 })
	_check(GameManager.record.get("old", {}).get("value") == 70.0, "alter Rekord fehlt: %s" % GameManager.record)
	_test_service_report()
	var sent: Dictionary = bytes_to_var(var_to_bytes(GameManager._get_state()))
	NetworkManager.mode = NetworkManager.Mode.CLIENT
	GameManager.record = {}
	GameManager._rpc_sync_state(sent)
	_check(GameManager.record.get("name") == "S2" and GameManager.record.get("broken") == true, "Client kennt den Rekord nicht")
	var overlay := OverlayScene.instantiate()
	add_child(overlay)
	var shown := ""
	for label: Label in overlay.find_children("*", "Label", true, false):
		shown += label.text + "\n"
	for part: String in ["NEUER REKORD!", "\n75 Anschläge\nS2\n", "Vorher: 70 Anschläge von S3"]:
		_check(shown.contains(part), "fehlt im Ergebnis: " + part)
	overlay.free()

	# Spiele, in denen Bots kaum punkten oder ins Ziel kommen; je Strecke bzw. Besetzung getrennt
	NetworkManager.mode = NetworkManager.Mode.SERVER
	CmdLine.get_args()["minigame"] = "jump_and_run"
	await _start_round()
	GameManager._set_phase(GameManager.Phase.PLAYING)
	var run: Node = GameManager.minigame
	var runner: PlayerAvatar = run.get("_avatars").get_avatar(3)
	var builder: RefCounted = run.get("_builder")
	var middle: Vector2 = builder.get("finish_rect").get_center()
	runner.global_position = Vector3(middle.x, builder.get("finish_y"), middle.y)
	runner.anim = "idle"
	run.set("_clock", 61.5)
	run.call("_server_tick", 0.0)
	run.call("_end_game")
	var course: String = run.get("_course")["name"]
	_check(GameManager.record.get("broken") == true and GameManager.record.get("name") == "S3"
			and Loc.german(GameManager.record.get("variant")) == course, "Jump and Run: %s" % GameManager.record)
	_check(Highscores.new(PATH).get_record("jump_and_run/" + course).get("value") == 61.5, "Streckenrekord fehlt")
	CmdLine.get_args()["minigame"] = "lasertag"
	CmdLine.get_args()["mode"] = "solo"
	await _start_round()
	GameManager._set_phase(GameManager.Phase.PLAYING)
	GameManager.minigame.set("_points", { 2: 4, 3: 1 })
	GameManager.minigame.call("_finish_game")
	GameManager.minigame.finish_now()
	_check(Highscores.new(PATH).get_record("lasertag/2 Spieler").get("name") == "S2", "Lasertag: %s" % GameManager.record)
	# Klavier-Hero: je Stück, die Punkte einzelner Spieler und nie mehr als möglich
	CmdLine.get_args()["minigame"] = "klavier_hero"
	CmdLine.get_args()["track"] = "fuer_elise"
	for mode: String in ["solo", "team"]:
		CmdLine.get_args()["mode"] = mode
		await _start_round()
		if mode == "team": # erst kommt die Auslosung
			GameManager._set_phase(GameManager.Phase.INTRO)
			await get_tree().process_frame
		GameManager._set_phase(GameManager.Phase.PLAYING)
		var piano := GameManager.minigame
		var judges: Dictionary = piano.get("_judges")
		judges[2].score = 5000 if mode == "solo" else 7000
		judges[3].score = 3000 if mode == "solo" else judges[3].max_score() + 1
		piano.call("_server_game_over")
		piano.force_finish() # Schlussbild überspringen
		var best := Highscores.new(PATH).get_record("klavier_hero/Für Elise")
		_check(best.get("name") == "S2" and best.get("value") == (5000.0 if mode == "solo" else 7000.0),
				"Klavier-Hero (%s): %s" % [mode, best])
		_check(piano.is_team_mode() == (mode == "team"), "Klavier-Hero nicht im Modus " + mode)
	CmdLine.get_args()["mode"] = "solo"

	# Kein RPC führt zu den Rekorden
	for path: String in ["res://core/minigame.gd", "res://core/highscores.gd"]:
		for line in FileAccess.get_file_as_string(path).split("\n"):
			_check(not line.begins_with("@rpc"), "RPC in " + path)
	GameManager._on_disconnected("")
	NetworkManager.mode = NetworkManager.Mode.OFFLINE


func _join(id: int) -> void:
	NetworkManager.players[id] = { "name": "S%d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }


func _start_round() -> void:
	GameManager._set_phase(GameManager.Phase.STANDINGS) # entfernt das vorige Minispiel
	GameManager._start_round()
	await get_tree().process_frame # der Rekord kommt gleich nach dem Laden


func _finish_round(counts: Dictionary) -> void:
	var game := GameManager.minigame
	GameManager._set_phase(GameManager.Phase.PLAYING)
	game.set("_counts", counts)
	game.set("_time_left", 0.0)
	game.call("_process", 0.01)
	game.finish_now() # ohne das Schlussbild abzuwarten
	_check(GameManager.phase == GameManager.Phase.ROUND_RESULTS, "Runde endet nicht")
