extends RefCounted
## Besondere Lagen des Seifenkistenrennens für tools/modus_schau.tscn, die Führung für Neulinge:
##   … -- --modus seifenkiste --spieler 6 --probe --ohne-bot --lagen anschieben --zeiten 0.1
##   anschieben    das Tastenbild am Start, die Taste ist gerade unten


static func lage(game: Minigame, _name: String) -> void:
	for i in 30:
		await game.get_tree().process_frame
	game._push = 2.7
	game._push_key.hit()
