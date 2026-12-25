extends RefCounted
## Besondere Lagen von „Piratenschiffe“ für tools/modus_schau.tscn: das Hafenmanöver für Neulinge, z. B.:
##   … -- --modus piratenschiffe --spieler 4 --probe --ohne-bot --lagen deck,kanone,treffer,wasser --zeiten 0.5

const Rules := preload("res://minigames/piratenschiffe/schiff_rules.gd")


static func lage(game: Minigame, name: String) -> void:
	var person: Dictionary = game._people[1]
	await _wait(game, 1.0)
	match name:
		"wasser":
			person["deck"] = Vector2(3.15, 5.0)
			await _wait(game, 0.2)
			game._try_jump()
		"kanone", "treffer":
			person["deck"] = Rules.station_spot(3)
			await _wait(game, 0.2)
			game._try_interact()
			var raft: Node3D = game._targets.nearest(game._ships[0], -1, -PI / 2.0)
			var local := Rules.to_local(game._ships[0]["pos"], game._ships[0]["yaw"], raft.position) - Vector3(4.2, 0, 0.6)
			game._rel = atan2(-local.x, -local.z) + (0.06 if name == "kanone" else 0.0)
			await _wait(game, 0.6)
			if name == "treffer":
				game._try_fire()
				await _wait(game, 0.7)


static func _wait(game: Minigame, seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await game.get_tree().process_frame
		left -= game.get_process_delta_time()
