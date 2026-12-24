extends Node
## Messreihe für Sand Run: Bots spielen ganze Runden in einem Prozess, ohne Netz und ohne Fenster, mit der echten
## Laufphysik. Je Runde eine Zeile: Dauer, Rest an Sand, wer auf welchem Startplatz wie lange durchhielt.
##   godot --headless --path . --fixed-fps 60 res://tools/sand_run_messreihe.tscn -- --spieler 4 --partien 5 --saat 1

const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const Field := preload("res://minigames/sand_run/sand_field.gd")
const GameScene := preload("res://minigames/sand_run/sand_run.tscn")


func _ready() -> void:
	var count := CmdLine.get_value("spieler", "4").to_int()
	var first := CmdLine.get_value("saat", "1").to_int()
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "S%d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	for run in range(first, first + CmdLine.get_value("partien", "3").to_int()):
		seed(run * 7919)
		GameManager._phase_end_msec = Time.get_ticks_msec() + 3600000
		var game: Minigame = GameScene.instantiate()
		for id in range(1, count + 1):
			game.players.append(id)
		game.info = MinigameRegistry.get_info("sand_run")
		add_child(game)
		game.setup(game.players, [])
		for avatar: PlayerAvatar in game._avatars.avatars.values():
			if not avatar.is_local or not avatar.bot:
				avatar.is_local = true
				avatar.collision_layer = 2
				avatar.collision_mask = 1
				game.make_bot(avatar)
			avatar.controls_enabled = true
		game.start()
		for player in game.find_children("*", "AudioStreamPlayer", true, false):
			player.free() # Musik im Zeitraffer bringt Godots Tonmischer ab und zu zum Absturz
		var jumps := 0
		var ready := {}
		var arrived := [0.0, -1.0, -1.0] # wann der Erste auf jeder Ebene ankam
		while not game._game_over:
			await get_tree().physics_frame
			for id: int in game._jump_left:
				var loaded: bool = game.jump_ready(id)
				jumps += int(ready.get(id, true) and not loaded)
				ready[id] = loaded
			for id: int in game._alive:
				var layer := Field.layer_at(game._avatars.get_avatar(id).global_position.y)
				if layer > 0 and arrived[layer] < 0.0:
					arrived[layer] = game._elapsed
		var held: Array = []
		for id: int in game.players:
			held.append("%.1f" % game._out_time.get(id, 999.0))
		var left: Array = range(Field.LAYERS).map(func(layer: int) -> int: return roundi(100.0 * game._field.standing(layer) / _full(game._field, layer)))
		print("RUNDE n=%d saat=%d dauer=%.1f feld=%d rest=%s ebene2=%.1f ebene3=%.1f spruenge=%d zeiten=%s" % [count, run, game._elapsed,
				game._field.width, "/".join(left), arrived[1], arrived[2], jumps, ",".join(held)])
		game.free()
		await get_tree().physics_frame
	get_tree().quit()


func _full(field: Field, layer: int) -> int:
	return Array(field.states.slice(layer * field.per_layer, (layer + 1) * field.per_layer)).filter(func(state: int) -> bool: return state != Field.State.OUTSIDE).size()
