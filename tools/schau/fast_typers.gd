extends RefCounted
## Besondere Lagen von Fast Typers für tools/modus_schau.tscn, z. B.:
##   … -- --modus fast_typers --lang en --server-lang en --ohne-bot --lagen tippen,vertippt --zeiten 0.1
## tippen: bis kurz hinter den ersten Apostroph getippt, vertippt: dahinter zwei falsche Zeichen.


static func lage(game: Minigame, name: String) -> void:
	for id: int in game.players:
		game._referees[id].typist.correct = 25 + 9 * id
	var stop: int = game._text.find("'") + 1
	if stop == 0:
		stop = 40
	game._typist.correct = stop - 1
	game._referees[1].typist.correct = stop - 1
	await game.get_tree().process_frame
	game._press(game._text[stop - 1])
	if name == "vertippt":
		game._press("x")
		game._press("y") # noloc
