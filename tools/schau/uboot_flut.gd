extends RefCounted
## Besondere Lagen von „Leck im U-Boot“ für tools/modus_schau.tscn, z. B.:
##   … -- --modus uboot_flut --spieler 8 --lagen druck3,ventil_drehen,flut --zeiten 1.6
## druck0 … druck3: im eigenen Raum herrscht dieser Druck (Mannschaftsquartier; druck2_raum0: im Torpedoraum).
## ventil_vor, ventil_drehen, ventil_fertig: am Handrad, ventil_leer: nichts zu schieben, ventil_nebenan: im Raum, in den
## ein anderer gerade geschoben hat. menuebild: für assets/modi/uboot_flut.webp.
## ventil_vorschau: sechs Sekunden für das Vorschauvideo.

const Rules := preload("res://minigames/uboot_flut/uboot_rules.gd")


## probe, probe_nass, probe_trocken: Probealarm für Neulinge (mit --probe --ohne-bot).
static func lage(game: Minigame, name: String) -> void:
	if name.begins_with("probe"):
		await _practice(game, name)
		return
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
	if name.begins_with("druck"):
		var room := int(name.get_slice("_raum", 1)) if name.contains("_raum") else 1
		game._pressure[room] = int(name.substr(5, 1))
		if room != 1:
			_place(game, { 1: room })
	if name.begins_with("ventil"):
		if name == "ventil_leer":
			game._pressure[1] = 0
		_place(game, { 1: 1, 2: 0, 3: 0, 4: 2, 5: 3, 6: 3 }.duplicate())
		_stand(game, 1, Rules.valve_position(1, 2) - Vector3(1.0, 1.25, 0.9), -PI / 2.0 + 0.12)
		await _wait(game, 1.2)
	match name:
		"ventil_drehen":
			game._bot.valve = 2
		"ventil_fertig":
			game._bot.valve = 2
			await _wait(game, Rules.VALVE_TIME + 0.15)
			game._bot.valve = -1
		"menuebild": # mit --ohne-anzeigen: Es spritzt, einer dreht am Ventil, die anderen laufen
			game._pressure[1] = 3
			_place(game, { 1: 1, 2: 1, 3: 1, 4: 1, 5: 2, 6: 0 })
			_stand(game, 3, Rules.room_center(1) + Vector3(2.6, 0.05, -1.5), 2.2)
			_stand(game, 4, Rules.room_center(1) + Vector3(3.6, 0.05, -0.2), PI / 2.0)
			_stand(game, 2, Rules.valve_position(1, 2) - Vector3(0.75, 1.2, 0.1), -PI / 2.0)
			_stand(game, 1, Rules.room_center(1) + Vector3(-0.9, 0.05, 0.5), -PI / 2.0 - 0.12)
			await _wait(game, 1.0)
			game._turning[2] = [1, 2, 0.0]
			game._send_to_room(1, &"_rpc_turning", [2, 1, 2])
		"ventil_vorschau": # für das Vorschauvideo: am Ventil drehen, Luken zu, nebenan Wasser
			game._pressure.assign([1, 3, 2, 0])
			await _wait(game, 0.5)
			while Rules.pick_flooded(1, [1, 2, 3, 0] as Array[int], _probe(game)) != [2]:
				game._rng.randi()
			game._countdown = 4.3
			game._bot.valve = 2
		"ventil_nebenan":
			game._pressure[1] = 1
			await _wait(game, 1.0)
			game._pressure[1] = 2
		"flut":
			game._pressure.assign([0, 3, 0, 0])
			await _wait(game, 0.3)
			while Rules.pick_flooded(1, game._pressure, _probe(game)) != [1]:
				game._rng.randi()
			game._countdown = 0.0


static func _practice(game: Minigame, name: String) -> void:
	await _wait(game, 1.2)
	game._pressure.assign([3, 1, 0, 2])
	var rooms := { 1: 0 if name == "probe_nass" else 2 }
	for i in range(1, game.players.size()):
		rooms[game.players[i]] = [2, 0, 1, 3, 2, 2, 1][(i - 1) % 7]
	_place(game, rooms)
	if name != "probe":
		await _wait(game, 3.5) # bis die Startmeldung weg ist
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
	if avatar == null: # Lage mit mehr Plätzen als Spielern (--spieler)
		return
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
