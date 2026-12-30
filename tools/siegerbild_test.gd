extends Node
## Test der Wartezeit vor der Ergebnistafel (Minigame.finish_after), ohne Fenster, als Szene:
##   godot --headless --path . res://tools/siegerbild_test.tscn
## Alle Minispiele mit eigenem Siegerbild: Die Tafel kommt nach WINNER_TIME, zählt genau einmal, und
## force_finish() liefert sofort. Dazu mit dem GameManager: Weggang, Zeitlimit, Alleinsein und Rekord währenddessen.
## Endet mit 0 (alles gut) oder 1.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const CmdLine := preload("res://core/cmdline.gd")
const Highscores := preload("res://core/highscores.gd")
const PATH := "user://rekorde_siegerbild_test.json"

## Minispiel -> [Funktion, die es regulär beendet, längste Dauer ohne Siegerbild (rechnerisch, s), Siegerbild (s), falls nicht
## WINNER_TIME]. Rocket Mongos: 0,2 + 180 + 3,5 + 3 + 60 + 3,5 s und je Tor 3 s Anstoß (Bots schaffen gut 12), hier mit 25 Toren.
## Mongo-Imbiss: 4 s Kassensturz und 3,5 s Sieger. Tasten-Duell: „Marathon“. Lampenfieber: alle 15 Stufen ohne Fehler.
const GAMES := {
	"plattform_fallen": ["_end_game", 186.0], "hot_potato": ["_end_game", 212.0], "wissensabfrage": ["_finish_game", 391.0],
	"sumo_ring": ["_finish_game", 246.0], "kritzel_raten": ["_finish_game", 325.0], "malerei": ["_finish_game", 38.0],
	"kissenschlacht": ["_finish_game", 261.0], "mongo_boerse": ["_server_end", 102.0], "stichfest": ["_finish_game", 1180.0],
	"pointen_battle": ["_server_end", 345.0], "mongo_panzer": ["_finish_game", 201.0], "lasertag": ["_finish_game", 150.0],
	"ritterturnier": ["_finish_tournament", 458.0], "showdown": ["_finish_tournament", 0.0],
	"mongo_mechs": ["_finish_game", 122.0],
	"rocket_mongos": ["_finish_by_score", 325.2, 4.0], "mongo_imbiss": ["_server_end", 60.0, 7.5],
	"tasten_duell": ["_end_game", 90.0], "lampenfieber": ["_finish_game", 327.0],
}

var _failed := 0
var _checks := 0
var _done := 0
var _rankings: Array = []


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	for id: String in GAMES:
		GameHelp.mark_seen(id)
	var main := Node.new()
	main.name = "Main"
	var world := Node3D.new()
	world.name = "World"
	main.add_child(world)
	get_tree().root.add_child.call_deferred(main)
	await _frames(2)
	for id: String in GAMES:
		await _test_game(id)
	GameManager.test_records_local = true
	GameManager._highscores = Highscores.new(PATH)
	for test: Callable in [_test_wait, _test_leaver, _test_limit, _test_alone, _test_all_gone]:
		await test.call()
	_clean()
	# Ein Skriptfehler bricht nur die eine Funktion ab, das darf nicht als bestanden gelten
	_check(_done == GAMES.size() + 5, "nur %d Prüfungen bis zum Ende gekommen" % _done)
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


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _players(count: int) -> void:
	NetworkManager.players.clear()
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }


# --- Jedes Minispiel einzeln -----------------------------------------------------------

func _start(info: MinigameInfo) -> Minigame:
	var count := maxi(5, info.min_players)
	_players(count)
	_rankings.clear()
	var game: Minigame = (load(info.scene_path) as PackedScene).instantiate()
	game.info = info
	for id in range(1, count + 1):
		game.players.append(id)
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void: _rankings.append(ranking))
	game.setup(game.players, [])
	game.start()
	await _frames(2)
	return game


func _test_game(id: String) -> void:
	var info := MinigameRegistry.get_info(id)
	var picture: float = GAMES[id][2] if GAMES[id].size() > 2 else Minigame.WINNER_TIME
	_check(float(GAMES[id][1]) + picture <= info.max_duration, "%s: Siegerbild passt nicht in max_duration" % id)
	GameManager.phase = GameManager.Phase.PLAYING
	var game := await _start(info)
	game.call(GAMES[id][0])
	_check(game.is_ending() and _rankings.is_empty(), "%s: Tafel kommt sofort" % id)
	var expected: Array = game._end_ranking.duplicate(true)
	game.call(GAMES[id][0])
	for gone: int in [2, 3]: # währenddessen gehen zwei
		NetworkManager.players.erase(gone)
		game.on_player_left(gone)
	await _wait(0.3)
	_check(game.is_ending() and _rankings.is_empty(), "%s: Weggang beendet das Siegerbild" % id)
	game.force_finish()
	game.force_finish()
	_check(_rankings == [expected], "%s: Zeitlimit beim Siegerbild liefert %s statt %s" % [id, _rankings, expected])
	await _wait(0.1)
	game.free()
	# Mitten im Spiel: force_finish() liefert sofort und nur einmal
	game = await _start(info)
	game.force_finish()
	_check(_rankings.size() == 1 and game.is_finished(), "%s: force_finish liefert nicht sofort" % id)
	game.free()
	await _frames(1)
	GameManager.phase = GameManager.Phase.LOBBY
	_done += 1


# --- Mit dem GameManager -----------------------------------------------------------------

## Malerei-Arena zu viert bis kurz nach dem Start; Spieler 2 hat am meisten gemalt.
func _start_round(count := 4) -> Minigame:
	_clean()
	GameManager._highscores = Highscores.new(PATH)
	_players(count)
	GameManager._scores.clear()
	CmdLine.get_args()["minigame"] = "malerei"
	CmdLine.get_args()["mode"] = "solo"
	CmdLine.get_args()["mutation"] = "aus"
	GameManager.phase = GameManager.Phase.LOBBY
	GameManager._start_round()
	await _frames(1)
	GameManager._set_phase(GameManager.Phase.PLAYING)
	var game: Minigame = GameManager.minigame
	game.set_process(false)
	for index in 300:
		if game._tiles[index] != game.BLOCKED:
			game._set_tile(index, game.players.find(2) if index < 200 else game.players.find(1))
	return game


func _leave(id: int) -> void:
	var info: Dictionary = NetworkManager.players[id]
	NetworkManager.players.erase(id)
	GameManager._on_player_left(id, info)


func _place(id: int) -> int:
	for r: Dictionary in GameManager.round_results:
		if r["id"] == id:
			return r["place"]
	return -1


func _record_name() -> String:
	return Highscores.new(PATH).get_record("malerei/4 Spieler").get("name", "")


func _end(game: Minigame, what: String) -> void:
	_check(GameManager.phase == GameManager.Phase.ROUND_RESULTS, "%s: keine Ergebnistafel" % what)
	_check(_place(2) == 1 and _place(1) == 2, "%s: Plätze %s" % [what, GameManager.round_results])
	_check(GameManager._scores["spieler 2"]["total"] == 10, "%s: Punkte %s" % [what, GameManager._scores["spieler 2"]])
	_check(_record_name() == "Spieler 2", "%s: Rekord von „%s“" % [what, _record_name()])
	# Die Uhr des Siegerbilds läuft nicht ein zweites Mal ab
	game.finish_now()
	await _wait(0.2)
	_check(GameManager._scores["spieler 2"]["total"] == 10 and GameManager._history.size() == 1, "%s: zählt doppelt" % what)
	GameManager._server_return_to_lobby()
	GameManager._history.clear()
	await _frames(2)
	_done += 1


## Nichts passiert: Nach WINNER_TIME kommt die Tafel von selbst.
func _test_wait() -> void:
	GameManager._history.clear()
	var game := await _start_round()
	game._finish_game()
	await _wait(Minigame.WINNER_TIME - 0.5)
	_check(GameManager.phase == GameManager.Phase.PLAYING and game.is_ending(), "Tafel kommt zu früh")
	await _wait(0.8)
	await _end(game, "Wartezeit")


## Der Sieger geht beim Siegerbild: Er behält Platz, Punkte und Rekord.
func _test_leaver() -> void:
	var game := await _start_round()
	game._finish_game()
	_leave(2)
	_leave(3)
	_check(GameManager.phase == GameManager.Phase.PLAYING, "Weggang beendet die Runde")
	game.finish_now()
	await _end(game, "Weggang")


## Das Zeitlimit des Frameworks läuft beim Siegerbild ab: reguläres Ende, kein Abbruch.
func _test_limit() -> void:
	var game := await _start_round()
	game._finish_game()
	GameManager._phase_time_left = 0.01
	GameManager._process(0.1)
	_check(not GameManager._round_aborted, "Zeitlimit beim Siegerbild gilt als Abbruch")
	await _end(game, "Zeitlimit")
	# Kurz vor dem Limit: Wartezeit wird gekürzt
	game = await _start_round()
	GameManager._phase_end_msec = Time.get_ticks_msec() + 700
	game._finish_game()
	await _wait(0.8)
	_check(GameManager.phase == GameManager.Phase.ROUND_RESULTS and not GameManager._round_aborted, "Wartezeit läuft über das Limit")
	GameManager._server_return_to_lobby()
	GameManager._history.clear()
	await _frames(2)


## Nur einer bleibt übrig: Der Abbruch nach ALONE_TIME greift beim Siegerbild nicht.
func _test_alone() -> void:
	var game := await _start_round()
	for id: int in [2, 3, 4]:
		if id == 4:
			game._finish_game()
		if id != 2:
			_leave(id)
	_leave(2)
	GameManager._alone_left = 0.05
	GameManager._process(0.1)
	_check(GameManager.phase == GameManager.Phase.PLAYING and not GameManager._round_aborted, "Abbruch beim Siegerbild")
	game.finish_now()
	# Spieler 3 ging vor dem Ende: ohne Wertung, und ohne ihn ist der Wert kein Rekord
	_check(_place(2) == 1 and _place(1) == 2 and _place(3) == 0 and _place(4) > 0, "allein: Plätze %s" % [GameManager.round_results])
	_check(_record_name() == "", "Rekord, obwohl einer mitten im Spiel ging")
	GameManager._server_return_to_lobby()
	GameManager._history.clear()
	await _frames(2)
	_done += 1


## Alle gehen beim Siegerbild: Der Rekord ist trotzdem gespeichert.
func _test_all_gone() -> void:
	var game := await _start_round()
	game._finish_game()
	for id: int in [1, 2, 3, 4]:
		_leave(id)
	_check(GameManager.phase == GameManager.Phase.LOBBY, "leerer Server geht nicht in die Lobby")
	_check(_record_name() == "Spieler 2", "Rekord ging verloren: „%s“" % _record_name())
	await _frames(2)
	_done += 1
