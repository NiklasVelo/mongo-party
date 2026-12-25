extends RefCounted
## Besondere Lagen von Schwerkraft-Billard für tools/modus_schau.tscn, die Führung für Neulinge:
##   … -- --modus schwerkraft_billard --spieler 6 --probe --ohne-bot --lagen sog --zeiten 0.5
##   sog    der eigene Mond ist in den Sog geraten

const Space := preload("res://minigames/schwerkraft_billard/billard_space.gd")


static func lage(game: Minigame, _name: String) -> void:
	for i in 80: # die Ansage am Anfang abwarten
		await game.get_tree().process_frame
	game._moons[0].pos = Vector2.from_angle(2.4) * (Space.PULL_RADIUS - 0.6)
	game._moons[0].vel = Vector2(2.0, 1.5)
