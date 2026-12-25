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
	game._elapsed = 30.0
	_put(game, monster, Vector3(-12, 0, -30), PI)
	for i in army.size():
		var spot := Vector3(-12, 0, 14) if i == 0 else Vector3(-12 + (4.0 if i % 2 else -4.0), 0, 12.0 - i * 2.2)
		_put(game, army[i], spot, 0.0)
		game._damage[army[i]] = [420.0, 516.0, 88.0, 240.0, 0.0, 36.0, 312.0, 176.0, 64.0, 404.0, 120.0][i]
	game._monster_hp = game._monster_max * 0.62
	if name in ["alarm", "bruellt"]:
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


static func _hit(game: Minigame, id: int) -> void:
	var from: Vector3 = game._unit_pos(id) + Vector3(0, Rules.EYE_Y, 0)
	var aim := Rules.aim_angles(from, game._unit_pos(game._monster) + Vector3(0, 13, 0))
	game._server_fire(id, aim.x, aim.y)


## Häuser umwerfen, bis so viel der Stadt weg ist.
static func _ruin(game: Minigame, share: float) -> void:
	for i in game._city.size():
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
