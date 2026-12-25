extends Node
## Messreihe der Bodenlava mit Bots, alle Figuren in einem Prozess (kein Test):
##   godot --headless --fixed-fps 60 --path . res://tools/bodenlava_messreihe.tscn -- --spieler 4 --partien 5 --saat 1
## Schalter: --teams N, --denken A,B (Bedenkzeit je Block in s), --schnell (die erste Figur denkt gar nicht nach),
## --verlauf (Höhen alle 10 s), --ohne-lava (nur klettern). Eine Zeile je Runde, am Ende die Mittelwerte.

const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	var count := CmdLine.get_value("spieler", "4").to_int()
	var rounds := CmdLine.get_value("partien", "5").to_int()
	var first := CmdLine.get_value("saat", "1").to_int()
	var teams := CmdLine.get_value("teams", "0").to_int()
	var think := CmdLine.get_value("denken", "").split_floats(",", false)
	var times: Array[float] = []
	for k in rounds:
		seed(first + k)
		GameManager.round_seed = first + k
		NetworkManager.players.clear()
		for id in range(1, count + 1):
			NetworkManager.players[id] = { "name": "Bot %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
		GameManager.phase = GameManager.Phase.PLAYING
		GameManager._phase_end_msec = Time.get_ticks_msec() + 36000000
		var info := MinigameRegistry.get_info("bodenlava")
		var game: Minigame = load(info.scene_path).instantiate()
		game.info = info
		for id in range(1, count + 1):
			game.players.append(id)
		if teams > 0:
			for t in teams:
				game.teams.append([])
			for id in range(1, count + 1):
				game.teams[id % teams].append(id)
		add_child(game)
		game.setup(game.players, game.teams)
		var stats := { "boulders": 0, "geysers": 0, "riders": 0 }
		for id: int in game.players:
			var avatar: PlayerAvatar = game._avatars.get_avatar(id)
			avatar.is_local = true
			avatar.collision_layer = 2
			avatar.collision_mask = 1
			avatar.controls_enabled = true
			var bot: Variant = game.make_bot(avatar)
			if think.size() == 2:
				bot.think = Vector2(think[0], think[1])
			if id == 1 and CmdLine.has_flag("schnell"):
				bot.think = Vector2.ZERO
		game.start()
		for player in game.find_children("*", "AudioStreamPlayer", true, false):
			player.queue_free()
		var outs := {}
		var mark := 0
		var flying := 0
		var rocks := 0
		var was_geyser := false
		var top_rate := 0.0
		var lead := 0.0
		var frames := 0.001
		while not game._game_over:
			await get_tree().process_frame
			if CmdLine.has_flag("ohne-lava"):
				game._flow.height = -5.0
			if CmdLine.has_flag("verlauf") and int(game._elapsed / 10.0) != mark:
				mark = int(game._elapsed / 10.0)
				print("  %3d s: Lava %.1f (%.2f m/s), Höhen %s" % [mark * 10, game._flow.height, game._flow.rate,
						game._alive.map(func(id: int) -> String: return "%.1f" % game._avatars.get_avatar(id).global_position.y)])
			for id: int in game._out_time:
				outs[id] = game._out_time[id]
			top_rate = maxf(top_rate, game._flow.rate)
			if game._elapsed > 15.0:
				frames += 1.0
				lead += game._highest() - game._flow.height
			if not game._geyser.is_empty() and not was_geyser:
				stats["geysers"] += 1
			was_geyser = not game._geyser.is_empty()
			stats["riders"] += maxi(0, game._flights.size() - flying)
			flying = game._flights.size()
			stats["boulders"] += int(game._boulders.size() > rocks)
			rocks = game._boulders.size()
		times.append(game._elapsed)
		var list: Array = outs.values().map(func(t: float) -> String: return "%.0f" % t)
		print("RUNDE n=%d Saat %d: %.1f s, übrig %d, raus bei %s s, Lava %.1f m (höchstens %.2f m/s), Vorsprung des Höchsten im Mittel %.1f m, Höhe %s, Geysire %d (%d geflogen), Brocken %d, gebaut %d" % [count, first + k, game._elapsed, game._alive.size(),
				" ".join(list), game._flow.height, top_rate, lead / frames, game._stand.values().map(func(s: Array) -> int: return roundi(s[2])), stats["geysers"], stats["riders"], stats["boulders"], game._built])
		game.free()
	times.sort()
	print("Mittel %.1f s, kürzeste %.1f, längste %.1f" % [times.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / times.size(), times[0], times[-1]])
	get_tree().quit()
