extends RefCounted
## Besondere Lagen des „Oinkspiels“ für tools/modus_schau.tscn, ohne echtes Mikrofon, z. B.:
##   … -- --modus oinkspiel --spieler 8 --ohne-bot --lagen frage,still,probe,taste,runde,schluss --zeiten 0.5
## „schluss“ mit --zeiten 2.5: Die Kamera fährt erst zum Sieger.

const Zaehler := preload("res://minigames/oinkspiel/oink_zaehler.gd")


static func lage(game: Minigame, name: String) -> void:
	game._mic.close()
	match name:
		"frage", "still", "probe":
			game._voice = { "frage": game.Voice.ASK, "still": game.Voice.QUIET, "probe": game.Voice.PROBE }[name]
			game._voice_time = 0.0
			if name != "frage": # nur die Anzeige: angeblich an, es kommt aber nie Ton
				game._ears = Zaehler.new()
				game._ears.threshold = -33.0
				game._mic._open = true
				game._loud = -20.0
				if name == "still":
					game._ears.begin_quiet()
		"taste":
			game._use_key()
		"runde", "schluss":
			game._use_key()
			game._enter(game.Phase.OINK, game.DURATION)
			await game.get_tree().process_frame
			for i in game.players.size():
				game._limit.counts[game.players[i]] = [37, 52, 21, 44, 9, 30, 48, 17, 26, 61, 33, 12][i]
			game._send_counts()
			if name == "schluss":
				game._end_game()
