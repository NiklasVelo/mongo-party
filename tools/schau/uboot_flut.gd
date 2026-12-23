extends RefCounted
## Besondere Lagen von „Leck im U-Boot“ für tools/modus_schau.tscn, z. B.:
##   … -- --modus uboot_flut --spieler 8 --lagen druck3,ventil,flut --zeiten 1.6
## druck0 … druck3: im eigenen Raum herrscht dieser Druck.

const Rules := preload("res://minigames/uboot_flut/uboot_rules.gd")


static func lage(game: Minigame, name: String) -> void:
	game._avatars.local_avatar.bot_brain = func(_pos: Vector3) -> Vector2: return Vector2.ZERO
	game._rng.seed = 4
	var ids := game.players
	var rooms := { 1: 1 }
	for i in range(1, ids.size()):
		rooms[ids[i]] = [1, 2, 0, 3, 1, 2, 3, 0, 2, 1, 3][i - 1]
	_place(game, rooms)
	game._help._goal_left = 0.01
	game._begin_round()
	game._pressure.assign([1, 2, 3, 0])
	# erst einmal quer durchs Boot geschaut, wie ein Spieler, der die Räume abgelaufen hat
	for room: int in [3, 2]:
		game._send_to(1, &"_rpc_reading", [room, game._pressure[room], false])
		await _wait(game, 1.3)
	game._told.clear() # den eigenen Raum gleich wieder melden
	if name.begins_with("druck"):
		game._pressure[1] = int(name.right(1))
	match name:
		"ventil":
			_stand(game, 1, Rules.valve_position(1, 2) - Vector3(1.0, 1.25, 0.2), -PI / 2.0)
			await _wait(game, 0.2)
			game._bot.valve = 2
		"flut":
			game._pressure.assign([0, 3, 0, 0])
			await _wait(game, 0.3)
			while Rules.pick_flooded(1, game._pressure, _probe(game)) != [1]:
				game._rng.randi()
			game._countdown = 0.0


static func _probe(game: Minigame) -> RandomNumberGenerator:
	var probe := RandomNumberGenerator.new()
	probe.state = game._rng.state
	return probe


static func _place(game: Minigame, rooms: Dictionary) -> void:
	var used := [0, 0, 0, 0]
	for id: int in rooms:
		var room: int = rooms[id]
		var k: int = used[room]
		used[room] += 1
		_stand(game, id, Rules.room_center(room) + Vector3([-1.2, 1.6, 2.6, 0.4][k % 4], 0.05, [0.3, 1.2, -1.3, -1.6][k % 4]), -PI / 2.0 if id == 1 else k * 2.1)


static func _stand(game: Minigame, id: int, pos: Vector3, facing: float) -> void:
	var avatar: PlayerAvatar = game._avatars.get_avatar(id)
	avatar.teleport(pos, facing)
	game._avatars._latest[id] = [pos, facing, "idle", 0.0]
	if avatar.is_local:
		game._camera.yaw = facing
		game._camera.snap_to_target()
	else:
		avatar.apply_remote(pos, facing, "idle")


static func _wait(game: Minigame, seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await game.get_tree().process_frame
		left -= game.get_process_delta_time()
