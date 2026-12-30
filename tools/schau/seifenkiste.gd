extends RefCounted
## Besondere Lagen des Seifenkistenrennens für tools/modus_schau.tscn, die Führung für Neulinge:
##   … -- --modus seifenkiste --spieler 6 --probe --ohne-bot --lagen anschieben --zeiten 0.1
##   anschieben    das Tastenbild am Start, die Taste ist gerade unten
## Mit --ohne-bot ohne --probe: geduckt (man selbst und jeder zweite daneben duckt sich, dazu die Warnung vor den Hindernissen) ·
## sieg (Schlussbild, nach 2 bis 3 s ansehen)


static func lage(game: Minigame, name: String) -> void:
	if name == "geduckt":
		_ducked(game)
		return
	if name == "sieg":
		game._time = 71.0
		for id: int in game.players.slice(0, 5):
			game._time += 1.3
			game._finish_order.append(id)
			game._finish_times[id] = game._time
			game._on_finished(id, game._finish_order.size(), game._time)
		game._finish_game()
		return
	for i in 30:
		await game.get_tree().process_frame
	game._push = 2.7
	game._push_key.hit()


## Alle auf freier Fahrt kurz vor dem ersten Hindernis. Die anderen bekommen ihren Zustand wie übers Netz.
static func _ducked(game: Minigame) -> void:
	var track: RefCounted = game._track
	Input.action_press("move_forward")
	game._time = 4.0
	game._rolling = true
	game._speed = 6.0
	var s: float = track.s_at(track.hay_spots[0], track.nearest(track.hay_spots[0])) - 22.0
	for i in game.players.size():
		var index: int = track.index_at(s + (0 if i == 0 else 4 + (i / 2) * 3))
		var at: Vector3 = track.world(index, 0.0 if i == 0 else (2.4 if i % 2 else -2.4))
		var yaw: float = track.heading(index)
		if i == 0:
			game._pos = at
			game._heading = yaw
			game._hint = index
			game._last_s = track.cum[index]
		else:
			var state := [at, yaw, 0.0, 0.0, game._pitch_for(track.cum[index], yaw), 1.0, 0.0, 0.0, i % 2 == 1]
			game._net[game.players[i]] = state
			game._buffer_push(game.players[i], state)
