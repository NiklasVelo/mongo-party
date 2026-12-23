extends Node
## Test des Minispiels „Flugzeuge abschießen“ ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/flugabwehr_test.tscn
## Endet mit 0 (alles gut) oder 1. Geprüft: Hinsetzen und Aufstehen mit E (Idee von bscjannis):
## Gerät danach frei, Figur steht daneben und läuft, Sperre gegen Doppeltipp, ein anderer kann sich
## setzen, wer aufgestanden ist, wird nach der Vorbereitung nicht wieder hingesetzt (wer nie saß
## schon), der Abschuss zählt für den Schützen, auch wenn er inzwischen aufgestanden ist, und das
## Magazin des Geräts geht an den Nächsten.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/flugabwehr/flugabwehr.tscn")
const Game := preload("res://minigames/flugabwehr/flugabwehr.gd")
const Rules := preload("res://minigames/flugabwehr/rules.gd")

var _failed := 0
var _checks := 0


func _ready() -> void:
	# Host ohne Netzwerk: Spieler 1 ist man selbst.
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in range(1, 5):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 10000.0
	await _frames(2)
	_test_small_teams()
	await _test_leave()
	print("flugabwehr_test: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## Spielzeit vorspulen (der Server rechnet sie aus der Startzeit) und die eigene Sperre ablaufen lassen
func _advance(game: Game, seconds: float) -> void:
	game._start_local -= seconds
	game._seat_lock_left = maxf(0.0, game._seat_lock_left - seconds)


## E drücken (Aktion „interact“)
func _press(game: Game) -> void:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	game._unhandled_input(event)


## Schon ab 2 Spielern: zu zweit und zu dritt ist jeder sein eigenes Team, ab 4 gibt es richtige Teams
func _test_small_teams() -> void:
	var info := MinigameRegistry.get_info("flugabwehr")
	_check(info.min_players == 2 and info.max_players == 12, "2 bis 12 Spieler")
	_check(info.team_counts_for(1).is_empty(), "allein keine Teams")
	_check(info.team_counts_for(2) == [2], "2 Spieler: 1 gegen 1")
	_check(info.team_counts_for(3) == [3], "3 Spieler: jeder für sich")
	_check(info.team_counts_for(4) == [2], "4 Spieler: 2 gegen 2")
	for count in [2, 3]:
		_check(MinigameRegistry.fits(info, count, []), "kommt mit %d Spielern dran" % count)
		_check(GameManager._choose_team_count(info, count) == count, "%d Spieler: %d Teams" % [count, count])


func _test_leave() -> void:
	var game: Game = GameScene.instantiate()
	var players: Array[int] = [1, 2, 3, 4]
	game.players = players
	game.teams = [[1, 2], [3, 4]]
	game.info = MinigameRegistry.get_info("flugabwehr")
	add_child(game)
	game.setup(players, game.teams)
	game.start()
	await _frames(2)
	var rules: Rules = game._rules
	var me := game._avatars.local_avatar
	_check(me != null and me.controls_enabled, "eigene Figur läuft zu Beginn")
	var station := rules.home_of(1)
	var st: Dictionary = rules.stations[station]
	me.global_position = st["pos"] + Game.LEAVE_OFFSET

	# Hinsetzen mit E
	_press(game)
	_check(game._is_seated(1) and st["id"] == 1 and game._own == station, "E setzt an das Gerät")
	_check(not me.visible and not me.controls_enabled, "laufende Figur weg, solange man sitzt")
	_check(game._role_label.text.contains("verlassen"), "Hinweis aufs Verlassen fehlt: %s" % game._role_label.text)

	# Doppeltipp: gleich wieder E bleibt sitzen
	_press(game)
	_check(game._is_seated(1), "Doppeltipp stellt nicht gleich wieder auf (Client)")
	game._seat_lock_left = 0.0
	game._rpc_leave()
	_check(game._is_seated(1), "Doppeltipp stellt nicht gleich wieder auf (Server)")

	# Aufstehen
	_advance(game, 1.0)
	_press(game)
	_check(not game._is_seated(1) and st["id"] == -1 and game._own == -1, "E am Gerät steht auf, Gerät frei")
	_check(rules.station_of(1) == -1, "niemand mehr am Gerät")
	_check(me.visible and me.controls_enabled, "Figur läuft wieder")
	var flat := Vector2(me.global_position.x - st["pos"].x, me.global_position.z - st["pos"].z).length()
	_check(flat > 1.3 and flat < Rules.SIT_RANGE - 0.6, "Figur steht neben dem Gerät (%.2f m)" % flat)
	_check(not game._characters.has(1), "sitzende Figur entfernt")
	_check(game._free_marks[station].visible, "Markierung über dem freien Gerät wieder da")
	_check(game._gear_sound == null, "Gerätegeräusche aus")
	_check(game._tpc.camera.current, "Kamera wieder hinter der Figur")
	await _frames(2)

	# Doppeltipp nach dem Aufstehen: nicht gleich wieder hinsetzen
	_press(game)
	_check(not game._is_seated(1), "Doppeltipp setzt nicht gleich wieder hin (Client)")
	game._seat_lock_left = 0.0
	game._rpc_sit()
	_check(not game._is_seated(1), "Doppeltipp setzt nicht gleich wieder hin (Server)")

	# Ein Teamkamerad nimmt das freie Gerät
	game._seat_everywhere(2, station)
	_check(st["id"] == 2 and game._is_seated(2), "anderer kann sich an das freie Gerät setzen")
	_check(not game._free_marks[station].visible, "Markierung weg, sobald er sitzt")

	# Nach der Sperre wieder hinsetzen (am anderen freien Gerät des Teams)
	_advance(game, 1.0)
	var other := -1
	for i in rules.stations.size():
		if rules.stations[i]["team"] == 0 and i != station:
			other = i
	me.global_position = rules.stations[other]["pos"] + Game.LEAVE_OFFSET
	_press(game)
	_check(game._own == other and rules.stations[other]["id"] == 1, "nach der Sperre wieder hinsetzen")
	_advance(game, 1.0)
	_press(game)
	_check(game._own == -1, "wieder aufgestanden")

	# Magazin: an einer halb leer geschossenen Flak hat der Nächste nicht das volle Magazin
	var flak := station
	if rules.stations[flak]["id"] >= 0:
		game._unseat(rules.stations[flak]["id"])
	game._server_mag[flak] = 7
	_advance(game, 1.0)
	me.global_position = rules.stations[flak]["pos"] + Game.LEAVE_OFFSET
	_press(game)
	_check(game._own == flak and game._mag == 7, "Magazin der Flak übernommen (%d)" % game._mag)
	_advance(game, 1.0)
	_press(game)
	_check(game._own == -1, "von der Flak aufgestanden")

	# Nach der Vorbereitung: wer aufgestanden ist, bleibt stehen; wer nie saß, wird hingesetzt
	_advance(game, Rules.PREP_TIME + 1.0)
	game._server_tick(0.016, game._game_time())
	_check(not game._is_seated(1), "Aufgestandene werden nicht wieder hingesetzt")
	_check(game._is_seated(3) and game._is_seated(4), "wer nie saß, wird nach der Vorbereitung hingesetzt")

	# Abschuss zählt für den Schützen, auch wenn er schon aufgestanden ist
	var plane := 0
	var t: float = rules.planes[plane]["t0"] + 1.0
	rules.planes[plane]["hp"] = 1
	var before: int = game._kills.get(1, 0)
	game._server_hit(plane, t, flak, 1)
	_check(int(game._kills.get(1, 0)) == before + 1, "Abschuss zählt für den aufgestandenen Schützen")
	_check(not game._kills.has(-1), "kein Abschuss für „niemand“")

	game.queue_free()
	await _frames(2)
