extends Node
## Schwierigkeit der Level von „Schleuder-Mongos“ mit Bots messen (kein Test, nur Ausgabe):
##   godot --headless --path . res://tools/schleuder_schwierigkeit.tscn [-- --map wiese --level 2]
## Je Level schießen 8 Bots (gezielt, Stärke wie --bot-staerke) ihre fünf Schüsse. Ausgabe je Level:
## Bahnen mit allen Pokalen, Pokale im Schnitt und die Punkte. Ziel: alle Pokale auf etwa 3 bis 7 von 8.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/schleuder_mongos/schleuder_mongos.tscn")
const Game := preload("res://minigames/schleuder_mongos/schleuder_mongos.gd")
const Rules := preload("res://minigames/schleuder_mongos/schleuder_rules.gd")

const CmdLine := preload("res://core/cmdline.gd")
const LANES := 8


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in range(1, LANES + 1):
		NetworkManager.players[id] = { "name": "Bot %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 100000.0
	Engine.time_scale = 3.0
	Engine.physics_ticks_per_second = 180
	var only_map := -1
	var only_level := int(CmdLine.get_value("level", "0")) - 1
	for map: int in Rules.MAP_IDS:
		if Rules.MAP_IDS[map] == CmdLine.get_value("map", ""):
			only_map = map
	for map: int in Rules.MAP_NAMES:
		for level in Rules.LEVELS:
			if (only_map >= 0 and map != only_map) or (only_level >= 0 and level != only_level):
				continue
			await _measure(map, level)
	get_tree().quit(0)


func _measure(map: int, level: int) -> void:
	for candidate in 5000:
		var plan := Rules.round_plan(candidate)
		if plan[0] == map and plan[1][0] == level:
			GameManager.round_seed = candidate
			break
	var game: Game = GameScene.instantiate()
	for id in range(1, LANES + 1):
		game.players.append(id)
	game.info = MinigameRegistry.get_info("schleuder_mongos")
	add_child(game)
	game.setup(game.players, [])
	await _physics(30)
	game.start()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + map * 10 + level
	for shot in Rules.SHOTS:
		for id in game.players:
			if game._shots[id] > 0:
				var aim := game.bot_aim(id, rng)
				game._server_fire(id, aim[0], aim[1])
		for i in 1200:
			if not game._flying.values().has(true):
				break
			await get_tree().physics_frame
	# Nachrutschen zählt noch; sobald das nächste Level kommt, bleibt der letzte Stand
	var targets := Rules.count_targets(game._fort)
	var cleared := 0
	var got := 0
	var points := 0
	var standing := []
	for frame in 240:
		if game._stage != 0 or frame == 239:
			break
		cleared = 0
		got = 0
		points = 0
		for id in game.players:
			var left := game._targets_left(id)
			got += targets - left
			cleared += 1 if left == 0 else 0
			points += game._score[id]
		standing = []
		for i in game._fort.size():
			if game._fort[i]["mat"] == Rules.Mat.TARGET:
				var count := 0
				for id in game.players:
					count += 0 if game._down[id][i] else 1
				if count > 0:
					standing.append("(%.1f|%.1f): %d" % [game._fort[i]["pos"].x, game._fort[i]["pos"].y, count])
			elif game._fort[i]["mat"] == Rules.Mat.TNT:
				var count := 0
				for id in game.players:
					count += 1 if game._blown[id].has(i) else 0
				standing.append("TNT (%.1f|%.1f) gezündet: %d" % [game._fort[i]["pos"].x, game._fort[i]["pos"].y, count])
		await get_tree().physics_frame
	print("%-10s %d %-14s Pokale %d  alle: %d/%d  Schnitt %.1f  Punkte %d  Teile %d" % [Rules.MAP_NAMES[map], level + 1,
			Rules.LEVEL_NAMES[map][level], targets, cleared, LANES, float(got) / LANES, points / LANES, game._fort.size()])
	if not standing.is_empty():
		print("    stehen geblieben: ", ", ".join(standing))
	game.queue_free()
	await _physics(2)


func _physics(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
