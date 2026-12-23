extends RefCounted
## Besondere Lagen von „Mongo-Küche“ für tools/modus_schau.tscn, z. B.:
##   … -- --modus mongo_kueche --spieler 4 --saat 1 --ohne-bot --lagen hacken,braten,servieren,sieg --zeiten 0.1
##   hacken     drei Köche schneiden an allen drei Brettern      braten   ein Herd brät, einer ist gar, einer verbrannt
##   servieren  Spieler 1 gibt ein Gericht ab                    sieg     Schlussbild
##   gleich     Schluss mit Gleichstand

const R := preload("res://minigames/mongo_kueche/kueche_rules.gd")


static func lage(game: Minigame, name: String) -> void:
	game._help._goal_left = 0.01
	game._help._card_left = 0.01
	game._kitchen_hint_after_card = false
	game._message_time = 0.0
	game.clock = 3.0
	var k: int = game.kitchen_of[1]
	var team: Array = game.members[k]
	match name:
		"hacken":
			var boards := _all(game, R.Station.BOARD)
			var what := ["tomate:r", "salat:r", "kaese:r"]
			for i in boards.size():
				game.items[k][boards[i]] = what[i]
				game.progress[k][boards[i]] = 0.2 + i * 0.1
				if i < team.size():
					_stand(game, team[i], boards[i])
			for i in 9: # knapp 1 s: mitten im Schneiden
				for n in mini(boards.size(), team.size()):
					game._workers[team[n]] = [boards[n], game.clock + 0.35]
				game._own_work = [boards[0], game.clock + 0.35]
				await _wait(game, 0.1)
		"braten":
			var stoves := _all(game, R.Station.STOVE)
			for i in stoves.size():
				game.items[k][stoves[i]] = ["fleisch:r", "fleisch:b", "fleisch:v"][i]
				game.progress[k][stoves[i]] = [3.0, R.COOK_TIME + 1.0, 0.0][i]
			_stand(game, 1, stoves[0] - 1)
			await _wait(game, 1.8)
		"servieren":
			var serve := _all(game, R.Station.SERVE)[0]
			_stand(game, 1, serve)
			game.orders[k].append([4, game.clock + 90.0, 105.0])
			game.held[1] = "teller:brot:r+fleisch:b+salat:g+tomate:g"
			await _wait(game, 0.5)
			game._rpc_use(serve)
			await _wait(game, 0.4)
		"sieg", "gleich":
			game.raw_scores[k] = 210
			game.served[k] = 6
			game.raw_scores[1 - k] = 210 if name == "gleich" else 140
			game.served[1 - k] = 5
			await _wait(game, 0.3)
			game.clock = R.ROUND_TIME
			await _wait(game, 2.0)


static func _all(game: Minigame, type: int) -> Array[int]:
	var found: Array[int] = []
	for s in game.stations.size():
		if game.stations[s]["type"] == type:
			found.append(s)
	return found


## Figur vor die Station stellen, Blick auf sie.
static func _stand(game: Minigame, id: int, s: int) -> void:
	var pos: Vector3 = game.station_world(game.kitchen_of[id], s)
	var back: bool = game.stations[s]["pos"].z < 0.0
	pos += Vector3(0, 0.05, 0.95 if back else -0.95)
	var facing := 0.0 if back else PI
	var avatar: PlayerAvatar = game._avatars.get_avatar(id)
	avatar.teleport(pos, facing)
	game._avatars._latest[id] = [pos, facing, "idle", 0.0]
	if not avatar.is_local:
		avatar.apply_remote(pos, facing, "idle")


static func _wait(game: Minigame, seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await game.get_tree().process_frame
		left -= game.get_process_delta_time()
