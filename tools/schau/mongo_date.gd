extends RefCounted
## Besondere Lagen von Mongo Date für tools/modus_schau.tscn, z. B.:
##   … -- --modus mongo_date --lang en --lagen sieg,niederlage,gleichstand --zeiten 1.5
## Alle drei sind die Abschiedsszene nach der letzten Frage: man selbst mit den meisten bzw. den wenigsten Herzen, oder
## alle mit gleich vielen (längste Siegerzeile).


static func lage(game: Minigame, name: String) -> void:
	var rivals := 0
	for id: int in game.players:
		rivals += 1
		game._hearts[id] = 9 if name == "gleichstand" else mini(4 + 2 * rivals, 14)
	if name != "gleichstand":
		game._hearts[game.players[0]] = 17 if name == "sieg" else 1
	game._number = 5
	game._farewell()
