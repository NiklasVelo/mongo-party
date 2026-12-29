extends Node
## Ganze Partien der Liga der Mongos mit Bots in einem Prozess, ohne Netz und schneller als Echtzeit, samt Anzeige, Schlussbild und
## Ergebnis (tools/schau/liga_partie.gd):
##   godot --headless --fixed-fps 60 --path . res://tools/liga_messreihe.tscn -- --bot --spieler 12 --partien 3 --saat 1
## Schreibt je Partie Sieger, Dauer, Besiegte, Zauber und die höchste Zahl gleichzeitiger Effekte. Endet mit 1, wenn eine nicht zu Ende geht.

const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const Partie := preload("res://tools/schau/liga_partie.gd")

var _bad := 0


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	var count := clampi(CmdLine.get_value("spieler", "12").to_int(), 4, 12)
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Bot%d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	await get_tree().process_frame
	var wins := [0, 0]
	for i in maxi(1, CmdLine.get_value("partien", "1").to_int()):
		var winner := await _play(count, CmdLine.get_value("saat", "1").to_int() + i)
		if winner >= 0:
			wins[winner] += 1
	print("LIGA-REIHE %d Spieler: Sonne %d, Mond %d, nicht zu Ende %d" % [count, wins[0], wins[1], _bad])
	get_tree().quit(1 if _bad > 0 else 0)


func _play(count: int, saat: int) -> int:
	seed(saat)
	var info := MinigameRegistry.get_info("liga_der_mongos")
	var ids: Array[int] = []
	ids.assign(range(1, count + 1))
	var teams: Array = []
	if count % 2 == 0:
		teams = [ids.filter(func(id: int) -> bool: return id % 2 == 1), ids.filter(func(id: int) -> bool: return id % 2 == 0)]
	GameManager.participants = ids
	GameManager.teams = teams.duplicate(true)
	GameManager.minigame_id = info.id
	GameManager.phase = GameManager.Phase.INTRO
	var game: Minigame = load(info.scene_path).instantiate()
	game.info = info
	game.players = ids.duplicate()
	game.teams = teams
	var done: Array = []
	game.finished.connect(func(ranking: Array) -> void: done.append(ranking))
	GameManager.minigame = game
	add_child(game)
	game.setup(game.players, game.teams)
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_end_msec = Time.get_ticks_msec() + 3600000
	game.start()
	game._arena.server_finish_pick()
	var partie := Partie.new()
	game.add_child(partie)
	partie.setup(game)
	var most := 0
	while game._playing and game._time_left > 0.0:
		partie.skip(1.0)
		most = maxi(most, game._arena.fx.live_count())
		await get_tree().process_frame
	for i in 1200: # Siegmeldung, Kamerafahrt, Schlussbild
		if not done.is_empty():
			break
		await get_tree().process_frame
	var winner := -1
	if done.size() == 1 and done[0].size() == 2:
		winner = 0 if done[0][0].has(1) else 1
	if done.size() != 1:
		_bad += 1
	print("PARTIE Saat %d: Sieger %s nach %d s, Besiegte %d : %d, Zauber %d, Effekte zugleich %d" % [saat, ["niemand", "Sonne", "Mond"][winner + 1],
			roundi(game._game_time - game._time_left), game._team_kills(0), game._team_kills(1), game._arena.cast_count, most])
	GameManager.phase = GameManager.Phase.LOBBY
	GameManager.minigame = null
	game.queue_free()
	await get_tree().process_frame
	return winner
