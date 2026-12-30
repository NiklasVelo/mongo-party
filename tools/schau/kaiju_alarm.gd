extends RefCounted
## Besondere Lagen von „Kaiju-Alarm“ für tools/modus_schau.tscn, z. B.:
##   … -- --modus kaiju_alarm --spieler 12 --saat 3 --ohne-bot --lagen treffer,schaden --zeiten 0.1
## Man selbst ist Spieler 1. Ist die Saat durch die Spielerzahl teilbar, ist man das Monster.
##   treffer    eigener Schuss sitzt               schaden    vom Monster erwischt, im Panzer
##   beschuss   das Monster wird beschossen        alarm      40 % der Stadt sind weg
##   dampf      Monster fast am Ende, 9 s Rest     faellt, bruellt, zeit   die drei Schlussbilder
##   ladung     der Strahl lädt und zielt auf einen selbst (man ist das Monster: auf den ersten Soldaten);
##              Zeiten bis 0.7 zeigen die Ladung, danach den Schuss
##   ladung_luft  dasselbe, aber auf ein Flugzeug
##   weg        das Monster verlässt das Spiel     start      der Anfang der Runde
##   fuehrung   Wegweiser für Neulinge (mit --probe --ohne-bot), fuehrung_davor: man steht am Fahrzeug
##   haus_stufen  vier Häuser nebeneinander: heil, Risse, Bruch, Brand (eigene Kamera; mit --ohne-anzeigen)
##   haus_risse, haus_bruch, haus_brand   alle Häuser dort in dieser Stufe
##   haus_einsturz   zwei davon stürzen ein (Zeiten 0.4,0.9,1.5), haus_schutt: es ist vorbei
##   stadt_brennt    die ganze Stadt von oben, viele beschädigt   stadt_hart: dazu vier Einstürze zugleich
##   sicht_soldat, sicht_monster   beschädigte Stadt mit der normalen Spielkamera

const Rules := preload("res://minigames/kaiju_alarm/kaiju_rules.gd")


static func lage(game: Minigame, name: String) -> void:
	var monster: int = game._monster
	var army: Array[int] = game._army.duplicate()
	if name == "start":
		return # so, wie jeder in die Runde kommt
	if name.begins_with("fuehrung"):
		game._help._goal_left = 0.01
		game._help._card_left = 0.01
		game._elapsed = 5.0
		if name == "fuehrung_davor":
			await _wait(game, 0.2)
			_put(game, 1, game._parked_node(game._melder._guide).global_position + Vector3(2.0, 0, 3.5), 0.3)
		return
	game._help._goal_left = 0.01
	game._help._card_left = 0.01
	if name.begins_with("haus_") or name.begins_with("stadt_"):
		await _houses(game, name)
		return
	game._elapsed = 30.0
	_put(game, monster, Vector3(-12, 0, -30), PI)
	for i in army.size():
		var spot := Vector3(-12, 0, 14) if i == 0 else Vector3(-12 + (4.0 if i % 2 else -4.0), 0, 12.0 - i * 2.2)
		_put(game, army[i], spot, 0.0)
		game._damage[army[i]] = [420.0, 516.0, 88.0, 240.0, 0.0, 36.0, 312.0, 176.0, 64.0, 404.0, 120.0][i]
	game._monster_hp = game._monster_max * 0.62
	if name.begins_with("sicht_"):
		wreck(game, 0.45)
	elif name in ["alarm", "bruellt"]:
		_ruin(game, 0.405 if name == "alarm" else 0.499)
	else:
		_ruin(game, 0.22)
	await _wait(game, 1.5)
	match name:
		"treffer":
			_hit(game, army[0])
		"schaden":
			game._set_unit_all(army[0], Rules.Unit.TANK, 80.0, true, Vector3(-12, 0, 14))
			await _wait(game, 2.6)
			game._server_attack(monster, Rules.Attack.BEAM, PI, -0.5)
			await _wait(game, Rules.BEAM_CHARGE + 0.05)
			if game._unit_hp[army[0]] >= 80.0:
				game._protect_until.clear()
				game._hurt_unit(army[0], 55.0)
		"ladung", "ladung_luft":
			var at := Vector3(-12, 1, 14)
			if name == "ladung_luft":
				game._set_unit_all(army[1], Rules.Unit.JET, 1.0, true, Vector3(-30, Rules.JET_Y, 20))
				at = Vector3(-30, Rules.JET_Y + 1.0, 20)
			var aim := Rules.aim_angles(game._unit_pos(monster) + Vector3(0, Rules.MONSTER_HEAD, 0), at)
			game._server_attack(monster, Rules.Attack.BEAM, aim.x, aim.y)
		"beschuss":
			for id in army:
				_hit(game, id)
		"dampf":
			game._monster_hp = game._monster_max * 0.2
			game._time_left = 9.0
			await _wait(game, 2.0)
		"faellt":
			game._monster_hp = 1.0
			_hit(game, army[0])
		"bruellt":
			_ruin(game, 0.51)
		"zeit":
			game._time_left = 0.0
		"weg":
			game.on_player_left(monster)


## Häuser der Stadt in gemischten Stufen, share davon beschädigt; ein Achtel liegt schon.
static func wreck(game: Minigame, share: float) -> void:
	for i: int in game._city.size():
		var k := (i * 37 % 101) / 101.0
		if k < share:
			to_rest(game, i, [0.0, 0.8, 0.5, 0.2, 0.75, 0.3, 0.55, 0.15][i % 8])
	game._flush_buildings()


## Haus auf diesen Rest seiner Lebenspunkte bringen.
static func to_rest(game: Minigame, index: int, rest: float) -> void:
	game._damage_building(index, game._srv_hp[index] - floorf(game._city[index]["hp"] * rest))


static func _houses(game: Minigame, name: String) -> void:
	for id in game.players:
		_put(game, id, Vector3(-60.0 + id * 2.0, 0, 92.0), 0.0)
	var camera := Camera3D.new()
	camera.far = 500.0
	game.add_child(camera)
	camera.make_current()
	if name.begins_with("stadt_"):
		game._running = false # sonst endet die Runde bei der Hälfte
		camera.look_at_from_position(Vector3(-46, 40, 62), Vector3(-4, 2, -4))
		wreck(game, 0.8)
		await _wait(game, 4.5)
		if name == "stadt_hart":
			var left := 4
			for i: int in game._city.size():
				if left > 0 and game._srv_hp[i] > 0.0 and (game._city[i]["pos"] as Vector3).distance_to(Vector3(-20, 0, 24)) < 30.0:
					to_rest(game, i, 0.0)
					left -= 1
			game._flush_buildings()
		return
	# Die vorderste Reihe, von der Straße davor gesehen
	var row: Array[int] = []
	for i: int in game._city.size():
		row.append(i)
	var key := func(i: int) -> float: return game._city[i]["pos"].z * 100.0 - absf(game._city[i]["pos"].x + 5.0)
	row.sort_custom(func(a: int, b: int) -> bool: return key.call(a) > key.call(b))
	row = row.slice(0, 4)
	row.sort_custom(func(a: int, b: int) -> bool: return game._city[a]["pos"].x < game._city[b]["pos"].x)
	var middle := Vector3.ZERO
	for i in row:
		middle += game._city[i]["pos"] / 4.0
	camera.look_at_from_position(middle + Vector3(-6, 9, 22), middle + Vector3(-1, 5, 0))
	for n in 4:
		var rest: float = [1.0, 0.8, 0.5, 0.2][n]
		match name:
			"haus_risse": rest = 0.8
			"haus_bruch": rest = 0.5
			"haus_brand", "haus_einsturz", "haus_schutt": rest = 0.2
		to_rest(game, row[n], rest)
	game._flush_buildings()
	await _wait(game, 1.2)
	if name in ["haus_einsturz", "haus_schutt"]:
		to_rest(game, row[1], 0.0)
		to_rest(game, row[2], 0.0)
		game._flush_buildings()
		if name == "haus_schutt":
			await _wait(game, 4.5)


static func _hit(game: Minigame, id: int) -> void:
	var from: Vector3 = game._unit_pos(id) + Vector3(0, Rules.EYE_Y, 0)
	var aim := Rules.aim_angles(from, game._unit_pos(game._monster) + Vector3(0, 13, 0))
	game._server_fire(id, aim.x, aim.y)


## Häuser umwerfen, bis so viel der Stadt weg ist.
static func _ruin(game: Minigame, share: float) -> void:
	for i: int in game._city.size():
		var k: int = (i * 7) % game._city.size()
		if Rules.destruction(game._city, game._srv_hp) >= share:
			break
		game._damage_building(k, 1000.0)
	game._flush_buildings()


static func _put(game: Minigame, id: int, pos: Vector3, facing: float) -> void:
	var avatar: PlayerAvatar = game._avatars.get_avatar(id)
	avatar.teleport(pos, facing)
	game._avatars._latest[id] = [pos, facing, "idle", 0.0]
	if avatar.is_local:
		game._camera.yaw = facing
		game._camera.pitch = 0.22 if id != game._monster else -0.15
		game._camera.snap_to_target()
	else:
		avatar.apply_remote(pos, facing, "idle")


static func _wait(game: Minigame, seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await game.get_tree().process_frame
		left -= game.get_process_delta_time()
