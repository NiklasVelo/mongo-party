extends RefCounted
## Besondere Lagen von „U-Boot im Dunkeln“ für tools/modus_schau.tscn, z. B.:
##   … -- --modus uboot_sonar --spieler 6 --ohne-bot --lagen ping,fremd,treffer,sieg --zeiten 0.1
## Alle Boote stehen vor dem eigenen, außer Sicht. dunkel = niemand pingt, ping = eigene Welle mit Echos,
## fremd = zwei andere pingen, schuss = Torpedos unterwegs, treffer = eben getroffen, versenkt = eben ein Boot versenkt,
## nah = Boot im Scheinwerferlicht, fels = Fels voraus, dicht = alles zugleich, sieg = Schlussbild,
## film = Ablauf von gut 8 s für Vorschau und Lade-Clip.

const Rules := preload("res://minigames/uboot_sonar/sonar_rules.gd")


static func lage(game: Minigame, name: String) -> void:
	var ids: Array = game._order
	var spot := _free_spot(game)
	_put(game, ids[0], spot, 0.0)
	for i in range(1, ids.size()):
		var way := Vector3(sin(i * 2.4) * 0.8, 0, -1.0).normalized()
		_put(game, ids[i], _push(game, spot + way * (13.0 + 3.2 * i)), 1.0 + i * 1.9)
		game._subs[ids[i]]["kills"] = [2, 0, 3, 1, 0, 1, 2, 0, 0, 1, 0][i - 1]
	game._subs[ids[0]]["kills"] = 2
	game._place_camera(0.0, true)
	await _wait(game, 1.0)
	match name:
		"ping":
			game._server_ping(ids[0])
			await _wait(game, 0.8)
		"echo":
			game._server_ping(ids[0])
			await _wait(game, 1.7)
		"fremd":
			game._server_ping(ids[1])
			await _wait(game, 0.35)
			game._server_ping(ids[mini(2, ids.size() - 1)])
			await _wait(game, 0.45)
		"schuss":
			game._server_ping(ids[0])
			await _wait(game, 0.5)
			game._server_fire(ids[0])
			await _wait(game, 0.5)
		"treffer", "versenkt":
			var victim: int = ids[0] if name == "treffer" else ids[1]
			var shooter: int = ids[1] if name == "treffer" else ids[0]
			var pos: Vector3 = game._subs[ids[0]]["pos"]
			_put(game, ids[1], pos + Vector3(0, 0, -11), PI)
			if name == "versenkt":
				game._subs[victim]["hp"] = 1
			await _wait(game, 0.2)
			game._server_fire(shooter)
			await _wait(game, 0.85)
		"fels": # ein Fels genau voraus, 11 m weit weg
			var rock: Array = game._rocks[0]
			_put(game, ids[0], (rock[0] as Vector3) + Vector3(0, 0, 11.0 + float(rock[1])), 0.0)
			game._place_camera(0.0, true)
			await _wait(game, 0.3)
		"nah":
			_put(game, ids[1], (game._subs[ids[0]]["pos"] as Vector3) + Vector3(1.5, 0, -7), 0.7)
			await _wait(game, 0.5)
		"dicht":
			game._server_ping(ids[0])
			await _wait(game, 0.4)
			for i in range(1, mini(4, ids.size())):
				game._server_ping(ids[i])
			for i in ids.size():
				game._server_fire(ids[i])
			await _wait(game, 0.5)
		"film": # läuft nach dem Aufruf weiter: Ping, zwei Torpedos, versenkt, ein anderer pingt
			_put(game, ids[1], _push(game, spot + Vector3(0.4, 0, -17)), 1.2)
			game._subs[ids[1]]["throttle"] = 0.0
			game._timer = 74.0
			game._center_time = 0.0
			_film(game, ids)
		"sieg":
			game._finish_game()
			await _wait(game, 2.4)


static func _film(game: Minigame, ids: Array) -> void:
	Input.action_press("move_forward", 0.25)
	await _wait(game, 0.4)
	game._try_ping()
	await _wait(game, 1.7)
	game._try_fire()
	await _wait(game, 2.3)
	game._try_fire()
	await _wait(game, 1.2)
	Input.action_release("move_forward")
	Input.action_press("move_right", 0.5)
	await _wait(game, 0.6)
	game._server_ping(ids[mini(2, ids.size() - 1)])
	await _wait(game, 0.8)
	game._try_ping()
	await _wait(game, 1.0)
	Input.action_release("move_right")


static func _put(game: Minigame, id: int, pos: Vector3, yaw: float) -> void:
	var sub: Dictionary = game._subs[id]
	sub["pos"] = pos
	sub["yaw"] = yaw
	sub["speed"] = 0.0
	sub["shown_pos"] = pos
	sub["shown_yaw"] = yaw


## Freies Wasser um das eigene Boot, davor Felsen und die anderen.
static func _free_spot(game: Minigame) -> Vector3:
	for ring in 12:
		for k in 16:
			var pos := Vector3(sin(TAU * k / 16.0), 0, cos(TAU * k / 16.0)) * ring * 2.0
			if _clear(game, pos, 6.0) and _clear(game, pos + Vector3(0, 0, -8), 4.0):
				return pos
	return Vector3.ZERO


static func _clear(game: Minigame, pos: Vector3, gap: float) -> bool:
	return game._rocks.all(func(rock: Array) -> bool: return pos.distance_to(rock[0]) > float(rock[1]) + gap)


static func _push(game: Minigame, pos: Vector3) -> Vector3:
	for rock: Array in game._rocks:
		var off: Vector3 = pos - rock[0]
		if off.length() < float(rock[1]) + 3.0:
			pos = rock[0] + off.normalized() * (float(rock[1]) + 3.0)
	return pos.limit_length(game._arena - 4.0)


static func _wait(game: Minigame, seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await game.get_tree().process_frame
		left -= game.get_process_delta_time()
