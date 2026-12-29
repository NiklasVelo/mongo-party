extends Node
## Ganze Runden Mongo Royale mit Bots in einem Prozess, vom Absprung bis zur Ergebnistafel, ohne Netz und schneller als Echtzeit
## (tools/schau/royale_partie.gd):
##   godot --headless --path . res://tools/royale_messreihe.tscn -- --bot --spieler 12 --gruppe 3 --partien 2 --saat 1
## gruppe: Teamgröße (0 = solo). Schreibt je Runde Sieger, Dauer, Beute, Treffer und Wiederbelebungen. Endet mit 1, wenn eine nicht
## zu Ende geht.

const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const Partie := preload("res://tools/schau/royale_partie.gd")

var _bad := 0


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	var count := clampi(CmdLine.get_value("spieler", "12").to_int(), 2, 12)
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Bot%d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	await get_tree().process_frame
	for i in maxi(1, CmdLine.get_value("partien", "1").to_int()):
		await _play(count, CmdLine.get_value("gruppe", "0").to_int(), CmdLine.get_value("saat", "1").to_int() + i)
	print("ROYALE-REIHE nicht zu Ende: %d" % _bad)
	get_tree().quit(1 if _bad > 0 else 0)


func _play(count: int, group: int, saat: int) -> void:
	seed(saat)
	var info := MinigameRegistry.get_info("battle_royale")
	var ids: Array[int] = []
	ids.assign(range(1, count + 1))
	var teams: Array = []
	if group > 0:
		for i in count / group:
			teams.append(ids.slice(i * group, (i + 1) * group))
	GameManager.participants = ids
	GameManager.teams = teams.duplicate(true)
	GameManager.minigame_id = info.id
	GameManager.round_seed = saat
	GameManager.phase = GameManager.Phase.INTRO
	var game: Minigame = load(info.scene_path).instantiate()
	game.info = info
	game.players = ids.duplicate()
	game.teams = teams
	for id in ids:
		game.player_names[id] = NetworkManager.get_player_name(id)
	var done: Array = []
	game.finished.connect(func(ranking: Array) -> void: done.append(ranking))
	GameManager.minigame = game
	add_child(game)
	game.setup(game.players, game.teams)
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_end_msec = Time.get_ticks_msec() + 3600000
	game.start()
	var partie := Partie.new()
	game.add_child(partie)
	partie.setup(game, saat)
	partie.running = false # hier wird nur vorgespult
	game.set_process(false)
	game.set_physics_process(false)
	var landed := 0
	var helped := 0
	var last_down := 0
	while game._state == game.State.RUNNING and game._clock < 400.0:
		partie.skip(0.5)
		if fmod(game._clock, 5.0) < 0.5: # ab und zu ein Bild: Anzeige, Kamera, Effekte
			game._process(0.0)
			await get_tree().process_frame
		landed = maxi(landed, ids.filter(func(id: int) -> bool: return game._phase.get(id) == game.Phase.GROUND).size())
		var down: int = game._revive.downed.size()
		if down < last_down:
			helped += last_down - down
		last_down = down
	game.set_process(true)
	var end: float = game._clock
	var shown: bool = game._finale.is_shown()
	for i in 1200:
		if not done.is_empty():
			break
		await get_tree().process_frame
	if done.size() != 1 or not shown:
		_bad += 1
	var kills := 0
	for id in ids:
		kills += game.kills_of(id)
	print("RUNDE Saat %d, %d Spieler, Teams zu %d: Sieger %s nach %d s, gelandet höchstens %d zugleich, Abschüsse %d, %s, am Boden erledigt oder aufgeholfen %d, Schlussbild %s" % [saat, count, group,
			done[0][0] if not done.is_empty() else "keiner", end, landed, kills, game._combat.summary(), helped, shown])
	GameManager.phase = GameManager.Phase.LOBBY
	GameManager.minigame = null
	game.queue_free()
	await get_tree().process_frame
