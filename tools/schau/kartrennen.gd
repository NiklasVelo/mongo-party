extends RefCounted
## Besondere Lagen des Kartrennens für tools/modus_schau.tscn, mit --ohne-bot:
## ampel: letzte Sekunde im Countdown (nach 0.2 s ansehen) · ampel_hinten: dasselbe aus der letzten Startreihe · gruen: der Start
## zuschauen: selbst im Ziel, die Kamera folgt den anderen (ab 3 s) · sieg: Schlussbild (nach 2 bis 3 s ansehen)

const StartLight := preload("res://minigames/kartrennen/startampel.gd")


static func lage(game: Minigame, name: String) -> void:
	match name:
		"ampel", "ampel_hinten":
			game._running = false
			game._time = 0.0
			GameManager.phase = GameManager.Phase.COUNTDOWN
			GameManager._phase_end_msec = Time.get_ticks_msec()
			if name == "ampel_hinten":
				var back: Array = game._grid(game.players.size())[-1]
				game._karts[game.players[-1]].position = game._pos
				game._pos = back[0]
				game._heading = back[1]
				game._cam_pos = back[0] + Vector3(sin(back[1]), 0, cos(back[1])) * 6.5 + Vector3.UP * 2.7
		"zuschauen":
			_spread(game, 0.35)
			game._time = 84.0
			_finish(game, 1)
		"sieg":
			_spread(game, 0.9)
			game._time = 84.0
			for id: int in game.players.slice(0, 5):
				game._time += 1.3
				_finish(game, id)
			game._finish_game()


## Verteilt die anderen auf der Strecke, der Letzte bei share der Runde.
static func _spread(game: Minigame, share: float) -> void:
	var n: int = game._track.count()
	for i in game.players.size():
		var id: int = game.players[i]
		var index := int(n * share) - i * 5
		game._sv_lap[id] = 2
		game._sv_hint[id] = index
		game._net[id]["pos"] = game._track.world(index, 2.0 if i % 2 else -2.0)
		game._karts[id].position = game._net[id]["pos"]
		game._karts[id].rotation.y = game._track.heading(index)


static func _finish(game: Minigame, id: int) -> void:
	game._finish_order.append(id)
	game._finish_times[id] = game._time
	game._on_finished(id, game._finish_order.size(), game._time)
