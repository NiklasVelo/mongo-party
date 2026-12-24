extends RefCounted
## Besondere Lagen der Wissensabfrage für tools/modus_schau.tscn, z. B.:
##   … -- --modus wissensabfrage --lang en --ohne-bot --lagen frage_neu-188,loesung_geo-003 --zeiten 0.5
## frage_KENNUNG: diese Frage wird gerade gestellt, loesung_KENNUNG: sie ist aufgelöst (die anderen haben geantwortet).

const QuestionBank := preload("res://minigames/wissensabfrage/question_bank.gd")


static func lage(game: Minigame, name: String) -> void:
	var q := QuestionBank.find(name.get_slice("_", 1))
	game._questions[0] = q
	game._ask_next()
	if not name.begins_with("loesung"):
		return
	for id in game.players:
		game._answers[id] = game._correct_index if id % 2 == 1 else (game._correct_index + 1) % 4
		if q["type"] == "estimate":
			game._answers[id] = QuestionBank.from_slider(q, clampf(QuestionBank.to_slider(q, q["answer"]) + 0.04 * (id - 2), 0.0, 1.0))
	game._reveal()
