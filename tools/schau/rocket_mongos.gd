extends RefCounted
## Besondere Lagen von Rocket Mongos für tools/modus_schau.tscn, mit --ohne-bot:
## ball: Ball nahe am eigenen Auto, zuletzt von Blau berührt · tor: Ball rollt ins Tor, Rakete startet
## pfeil: Ball hoch über dem Bild, Pfeil und Landering · seite: Ball hinter dem Auto, ohne Ballkamera
## parade: eigene Parade · vorlage: Tor eines Mitspielers nach eigenem Pass · sieg, unentschieden: Schlussbild (nach 2 bis 4 s ansehen)
## fuehrung: Wegweiser für Neulinge auf dem gegnerischen Tor (mit --probe --ohne-bot)


static func lage(game: Minigame, name: String) -> void:
	game._phase_left = 0.0
	await game.get_tree().physics_frame
	await game.get_tree().physics_frame
	var ball: RefCounted = game._balls[0]
	if name == "fuehrung":
		game._time_left = game._game_time - 9.0 # die Tastenhilfe ist weg
		return
	match name:
		"ball":
			game._last_touch[0] = game._split[1][0]
			ball.pos = game._car.pos + Vector3(4.0, 3.5, -12.0)
			ball.vel = Vector3(3.0, 9.0, -6.0)
		"tor":
			game._last_touch[0] = game._split[0][0]
			game._car.pos = Vector3(3.0, 0.0, -game._arena.length * 0.5 + 30.0)
			ball.pos = Vector3(0, 4.0, -game._arena.length * 0.5 + 6.0)
			ball.vel = Vector3(0, 2.0, -24.0)
		"pfeil":
			game._ball_cam = false
			game._last_touch[0] = game._split[1][0]
			ball.pos = game._car.pos + Vector3(5.0, 21.0, -10.0)
			ball.vel = Vector3(0.0, 3.0, -4.0)
		"seite":
			game._ball_cam = false
			ball.pos = game._car.pos + Vector3(14.0, 4.0, 12.0)
			ball.vel = Vector3(-2.0, 7.0, -3.0)
		"parade":
			game._last_touch[0] = 1
			ball.pos = game._car.pos + Vector3(2.0, 3.0, -8.0)
			ball.vel = Vector3(4.0, 7.0, -14.0)
			game._on_save(1, 1)
		"vorlage":
			var mate: int = game._split[0][1]
			game._saves[game._split[1][0]] = 2
			game._car.pos = Vector3(3.0, 0.0, -game._arena.length * 0.5 + 30.0)
			ball.pos = Vector3(0, 4.0, -game._arena.length * 0.5 - 1.0)
			ball.vel = Vector3(0, 2.0, -24.0)
			for id: int in [1, mate]:
				game._plays.touch(id, 0, game._server_clock, game.Plays.copy_of(ball), ball, game._arena)
			game._last_touch[0] = mate
		"sieg":
			game._scores.assign([3, 1])
			game._goals[1] = 2
			game._assists[1] = 1
			game._goals[game._split[0][-1]] = 1
			game._finish_by_score()
		"unentschieden":
			game._scores.assign([2, 2])
			game._finish_by_score()
