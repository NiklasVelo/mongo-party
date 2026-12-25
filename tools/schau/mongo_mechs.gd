extends RefCounted
## Besondere Lagen der Mongo-Mechs für tools/modus_schau.tscn, die Führung für Neulinge:
##   … -- --modus mongo_mechs --spieler 4 --probe --ohne-bot --lagen bauen,vor_waffe,vor_modul,vor_arm,kampf --zeiten 0.2
##   bauen        am Anfang der Bauzeit                 vor_waffe, vor_modul, vor_arm   das angeklickte Teil wird vorgeführt
##   kampf        die eigenen Tasten stehen da, bis jede benutzt ist


static func lage(game: Minigame, name: String) -> void:
	game._options["weapon"] = ["mg", "rakete", "hammer"]
	game._options["arm"] = ["faust", "schild", "duese"]
	game._options["module"] = ["kuppel", "drohne", "minen"]
	game._fill_build_panel()
	for i in 10:
		await game.get_tree().process_frame
	if name == "bauen":
		return
	for part: Array in { "vor_waffe": [["weapon", "rakete"]], "vor_modul": [["module", "kuppel"]], "vor_arm": [["arm", "faust"]],
			"kampf": [["weapon", "rakete"], ["arm", "faust"], ["module", "kuppel"]] }[name]:
		game._choose(part[0], part[1])
	if name == "kampf":
		game._timer = 0.0
		for i in 45:
			await game.get_tree().process_frame
