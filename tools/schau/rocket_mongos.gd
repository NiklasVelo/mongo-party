extends RefCounted
## Besondere Lagen von Rocket Mongos für tools/modus_schau.tscn, mit --ohne-bot:
## ball: Ball nahe am eigenen Auto, zuletzt von Blau berührt · tor: Ball rollt ins Tor, Rakete startet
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
