extends RefCounted
## Besondere Lagen von Kritzel-Raten für tools/modus_schau.tscn, z. B.:
##   … -- --modus kritzel_raten --lang en --server-lang en --ohne-bot --lagen "zeichnen_ice cream,raten_ice cream" --zeiten 0.5
## zeichnen_WORT: man selbst zeichnet, raten_WORT: man rät und bekommt den Hinweis, loesung_WORT: eben erraten.


static func lage(game: Minigame, name: String) -> void:
	var kind := name.get_slice("_", 0)
	var word := name.get_slice("_", 1)
	game._drawers.assign([1, 2, 3] if kind == "zeichnen" else [2, 3, 1])
	game._turn = 0
	game._words.assign([word])
	game._next_turn()
	for stroke: Array in [
			[Color(0.5, 0.32, 0.18), [Vector2(300, 330), Vector2(400, 540), Vector2(500, 330), Vector2(300, 330)]],
			[Color(1.0, 0.55, 0.75), [Vector2(300, 325), Vector2(310, 220), Vector2(400, 160), Vector2(490, 220), Vector2(500, 325)]],
			[Color(0.85, 0.15, 0.15), [Vector2(395, 135), Vector2(405, 140)]]]:
		game._on_stroke(PackedVector2Array(stroke[1]), stroke[0], 12.0)
	game._on_chat(3, "lamp")
	game._on_chat(4, "hot-air balloon")
	if kind != "zeichnen":
		game._on_mask(game._reveal_one(game._reveal_one(game._mask, word), word))
		game._on_close_guess(word + "s")
	if kind == "loesung":
		game._end_turn(1)
	await game.get_tree().process_frame
