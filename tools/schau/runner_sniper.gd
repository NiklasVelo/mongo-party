extends RefCounted
## Besondere Lagen von „Sniper vs Runner“ für tools/modus_schau.tscn, die Führung für Neulinge, z. B.:
##   … -- --modus runner_sniper --spieler 6 --probe --ohne-bot --lagen runner,runner_los,schiessstand,schiessstand_zielt,schiessstand_treffer --zeiten 0.3
##   runner, runner_los      man ist Runner, vor dem Durchgang bzw. auf der Strecke
##   schiessstand            man ist Sniper vor dem Durchgang, _zielt: durchs Fernrohr, _treffer: eine Scheibe fällt


static func lage(game: Minigame, name: String) -> void:
	var sniper := name.begins_with("schiessstand")
	game._sniper_turns.clear()
	for id: int in game.players:
		game._sniper_turns[id] = int((id == 1) != sniper)
	game._start_round()
	await _wait(game, 0.1)
	match name:
		"runner_los":
			game._timer = 0.0
			await _wait(game, 0.3)
			game._move[1]["pos"] = Vector3(-69.0, 0.1, 6.0)
			game._avatars._latest.erase(1)
			game._avatars.local_avatar.teleport(Vector3(-69.0, 0.1, 6.0), -PI / 2.0)
			game._elapsed = 4.0
			await _wait(game, 1.2)
		"schiessstand_zielt", "schiessstand_treffer":
			var to: Vector3 = game._targets.left()[1].global_position - game._fp_camera.global_position
			game._yaw = atan2(-to.x, -to.z) + 0.02
			game._pitch = atan2(to.y, Vector2(to.x, to.z).length())
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			Input.action_press(&"aim")
			await _wait(game, 0.8)
			if name == "schiessstand_treffer":
				game._try_shoot()
				await _wait(game, 0.15)


static func _wait(game: Minigame, seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await game.get_tree().process_frame
		left -= game.get_process_delta_time()
