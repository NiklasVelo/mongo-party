extends RefCounted
## Besondere Lagen von „Spelling Bee“ für tools/modus_schau.tscn: das Probewort für Neulinge, z. B.:
##   … -- --modus spelling_bee --spieler 6 --probe --ohne-bot --lagen tippen,klein,gut --zeiten 0.5


static func lage(game: Minigame, name: String) -> void:
	await _until(game, func() -> bool: return game._state == game.State.TYPE)
	var word: String = game._word
	match name:
		"tippen":
			word = word.left(3)
		"klein":
			word = word.to_lower()
	for letter in word:
		game._type_letter(letter)
	if name == "tippen":
		return
	game._submit()
	game._timer = 0.0
	await _until(game, func() -> bool: return game._state == game.State.RESULT)


static func _until(game: Minigame, ready: Callable) -> void:
	while not ready.call():
		await game.get_tree().process_frame
