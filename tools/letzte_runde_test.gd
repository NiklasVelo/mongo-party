extends Node
## Test: Die letzte Runde einer Partie ist immer solo (GameManager._wants_solo, MinigameRegistry.pick mit solo_only):
##   godot --headless --path . res://tools/letzte_runde_test.tscn
## Endet mit 0 (alles gut) oder 1.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const FinaleSplash := preload("res://ui/finale_splash.gd")
const PLAYERS := 8 # alle reinen Team-Minispiele gehen auf
const TRIES := 80
## Bildformate wie in tools/rundenanzeige_test.gd (16:9 bis 5:4, breit und sehr breit)
const CANVASES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1280, 960), Vector2i(1280, 1024),
		Vector2i(1720, 720), Vector2i(2560, 720)]

var _failed := 0
var _checks := 0
var _all: Array = []
var _team_only: Array = []


func _ready() -> void:
	PartyTheme.install()
	get_tree().node_added.connect(PartyTheme.on_node_added)
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.set("_joined", true)
	GameManager.set_process(false) # die Phasen schaltet nur der Test weiter
	# Hier lädt der GameManager die Minispiele hinein
	var main := Node.new()
	main.name = "Main"
	var world := Node3D.new()
	world.name = "World"
	main.add_child(world)
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	await get_tree().process_frame
	for id in range(1, PLAYERS + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	for info in MinigameRegistry.all_infos():
		_all.append(info.id)
		if not info.supports_solo:
			_team_only.append(info.id)
	_check(_team_only.size() >= 3, "zu wenige reine Team-Minispiele für diesen Test")
	_test_pick()
	_test_team_count()
	_test_vote()
	_test_match()
	_test_splash()
	await _test_splash_layout()
	GameManager.mode_settings["off"] = []
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


## Nur diese Minispiele sind eingeschaltet.
func _only(ids: Array) -> Array:
	return _all.filter(func(id: String) -> bool: return not ids.has(id))


func _at_round(index: int, total: int) -> void:
	GameManager.round_index = index
	GameManager.rounds_total = total


func _test_pick() -> void:
	var none: Array[String] = []
	var off := _only(_team_only + ["tasten_duell"])
	var normal := {}
	for i in TRIES:
		normal[MinigameRegistry.pick(PLAYERS, none, false, off).id] = true
		_check(MinigameRegistry.pick(PLAYERS, none, false, off, true).id == "tasten_duell", "reines Team-Minispiel trotz solo_only")
	_check(normal.size() > 1, "normale Runden: reine Team-Minispiele kommen nicht mehr")
	var several := MinigameRegistry.pick_several(3, PLAYERS, none, false, off, true)
	_check(several == ["tasten_duell"], "Auswahl mit solo_only: %s" % [several])
	_check(MinigameRegistry.pick_several(3, PLAYERS, none, false, off).size() == 3, "Auswahl ohne solo_only unvollständig")
	# Rückfall: nur reine Team-Minispiele an
	off = _only(_team_only)
	var info := MinigameRegistry.pick(PLAYERS, none, false, off, true)
	_check(info != null and _team_only.has(info.id), "Rückfall auf Team-Minispiele fehlt")
	_check(not MinigameRegistry.any_playable(PLAYERS, false, off, true) and MinigameRegistry.any_playable(PLAYERS, false, off),
			"any_playable unterscheidet solo nicht")
	# Rückfall, bei dem nicht einmal die Teams aufgehen: wie bisher trotzdem spielen
	info = MinigameRegistry.pick(7, none, false, _only(["liga_der_mongos"]), true)
	_check(info != null and info.id == "liga_der_mongos", "Rückfall mit gesperrtem Team-Minispiel fehlt")

	# Zu zweit bildet jeder ein eigenes Team (single_teams): bleibt ein Team-Minispiel, also nur als Rückfall
	off = _only(["flugabwehr", "tasten_duell"])
	for i in TRIES:
		_check(MinigameRegistry.pick(2, none, false, off, true).id == "tasten_duell", "Einzelteams trotz solo_only")
	_check(MinigameRegistry.pick(2, none, false, _only(["flugabwehr"]), true).id == "flugabwehr", "Rückfall auf Einzelteams fehlt")


func _test_team_count() -> void:
	var both := MinigameRegistry.get_info("sumo_ring")
	for total: int in [1, 2, 3, 5]:
		_at_round(total, total)
		for i in TRIES:
			GameManager.team_drawn = true
			_check(GameManager._choose_team_count(both, PLAYERS) == 0 and not GameManager.team_drawn,
					"letzte von %d Runden: Team oder Auslosung" % total)
		_check(GameManager._choose_team_count(MinigameRegistry.get_info("liga_der_mongos"), PLAYERS) == 2, "reines Team-Minispiel ohne Teams")
	_at_round(4, 5)
	var seen := {}
	for i in TRIES:
		seen[GameManager._choose_team_count(both, PLAYERS) > 0] = true
		_check(GameManager.team_drawn, "normale Runde ohne Auslosung")
	_check(seen.size() == 2, "normale Runde: nicht mehr Solo und Team")


## Abstimmung vor der letzten Runde (50 % Chance, deshalb oft versuchen).
func _test_vote() -> void:
	GameManager._played_ids.clear()
	GameManager.mode_settings["off"] = _only(_team_only + ["sumo_ring", "tasten_duell", "kartrennen"])
	var team_seen := false
	for last: bool in [true, false]:
		_at_round(5 if last else 4, 5)
		var votes := 0
		for i in TRIES:
			var options := GameManager._choose_vote_options()
			votes += int(not options.is_empty())
			var teams := options.filter(func(id: String) -> bool: return _team_only.has(id))
			_check(not last or teams.is_empty(), "reines Team-Minispiel in der letzten Abstimmung: %s" % [options])
			team_seen = team_seen or not teams.is_empty()
		_check(votes > 0, "keine Abstimmung (letzte Runde: %s)" % last)
	_check(team_seen, "normale Abstimmung ohne reine Team-Minispiele")
	# Nur zwei solo spielbare: keine Abstimmung vor der letzten Runde
	GameManager.mode_settings["off"] = _only(_team_only + ["sumo_ring", "tasten_duell"])
	_at_round(5, 5)
	for i in TRIES:
		_check(GameManager._choose_vote_options().is_empty(), "Abstimmung mit zu wenigen Solo-Minispielen")


## Der echte Weg: _next_round zählt weiter, sagt an, stimmt ab und startet die Runde.
func _test_match() -> void:
	for total: int in [1, 3]:
		GameManager.mode_settings["off"] = _only(["sumo_ring", "liga_der_mongos", "rocket_mongos"])
		for i in 6:
			_play_last(total)
			_check(GameManager.minigame_id == "sumo_ring" and GameManager.teams.is_empty() and not GameManager.team_drawn,
					"letzte von %d Runden: %s mit Teams %s" % [total, GameManager.minigame_id, GameManager.teams])
			_check(GameManager.phase in [GameManager.Phase.INTRO, GameManager.Phase.MUTATION], "letzte Runde zeigt die Auslosung")
	# Rückfall: Die Partie geht im Team weiter, statt abzubrechen
	GameManager.mode_settings["off"] = _only(["liga_der_mongos"])
	_play_last(3)
	_check(GameManager.minigame_id == "liga_der_mongos" and GameManager.teams.size() == 2, "Rückfall: keine Team-Runde")
	# Abgestimmt, dann passt die Wahl nicht mehr (ausgeschaltet): Ersatz ist wieder solo
	GameManager.mode_settings["off"] = _only(["sumo_ring", "liga_der_mongos", "rocket_mongos"])
	_at_round(3, 3)
	GameManager._start_round(MinigameRegistry.get_info("tasten_duell"), true)
	_check(GameManager.minigame_id == "sumo_ring" and GameManager.teams.is_empty(), "Ersatz nach der Abstimmung ist nicht solo")


func _play_last(total: int) -> void:
	_at_round(total - 1, total)
	GameManager._played_ids.assign(["sumo_ring"]) # zuletzt gespielt: trotzdem lieber das als ein Team-Minispiel
	GameManager._next_round()
	_check(GameManager.round_index == total and (GameManager.phase == GameManager.Phase.FINALE) == (total >= 3), "Ablauf der letzten Runde")
	if GameManager.phase == GameManager.Phase.FINALE:
		GameManager._advance()
	_check(GameManager.phase != GameManager.Phase.VOTE, "Abstimmung trotz zu weniger Minispiele")


func _test_splash() -> void:
	for solo: bool in [true, false]:
		GameManager.mode_settings["off"] = [] if solo else _only(_team_only)
		var splash: Control = FinaleSplash.new()
		add_child(splash)
		_check(splash._solo.visible == solo, "Ansage „Jeder gegen jeden“ stimmt nicht (solo: %s)" % solo)
		splash.free()


## „Jeder gegen jeden!“ steht in jedem Bildformat frei zwischen „Doppelte Punkte“ und den Karten der Führenden.
func _test_splash_layout() -> void:
	GameManager.mode_settings["off"] = []
	GameManager.standings = range(3).map(func(i: int) -> Dictionary:
		return { "name": "Spieler mit Namen %d" % i, "color": i, "total": 120 - i * 7, "connected": true, "cosmetics": {} })
	for canvas in CANVASES:
		get_window().size = canvas
		await get_tree().process_frame
		var splash: Control = FinaleSplash.new()
		add_child(splash)
		await get_tree().process_frame
		splash._land()
		var solo: Rect2 = splash._solo.get_rect()
		var double := Rect2(splash._double.position, splash._double.size) # ohne die Skalierung des Auftritts
		_check(splash.size.y >= 720.0 and splash._leaders.get_child_count() == 3 and solo.size.x > 100.0, "%s: Ansage nicht aufgebaut" % canvas)
		_check(solo.position.y >= double.end.y - 0.5, "%s: verdeckt „Doppelte Punkte“" % canvas)
		_check(solo.end.y <= splash._leaders.get_rect().position.y, "%s: verdeckt die Führenden (%s, %s)" % [canvas, solo, splash._leaders.get_rect()])
		_check(solo.position.x >= 0.0 and solo.end.x <= splash.size.x, "%s: ragt aus dem Bild" % canvas)
		if canvas == CANVASES[0]:
			print("Ansage: ", double, solo, splash._leaders.get_rect())
		splash.free()
