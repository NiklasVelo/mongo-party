extends RefCounted
## Besondere Lagen der Kissenschlacht für tools/modus_schau.tscn, die Führung für Neulinge:
##   … -- --modus kissenschlacht --spieler 6 --probe --ohne-bot --lagen ring --zeiten 0.4
##   ring    der eigene Ring ist zum ersten Mal gelb


static func lage(game: Minigame, _name: String) -> void:
	game._timer = 0.0
	for i in 40:
		await game.get_tree().process_frame
	for id: int in game.players:
		game._on_hit(id, game.players[0] if id != game.players[0] else game.players[1], Vector3.ZERO, 62.0 if id == 1 else id * 22.0, 0)
