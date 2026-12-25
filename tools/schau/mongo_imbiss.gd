extends RefCounted
## Besondere Lagen des Mongo-Imbiss für tools/modus_schau.tscn, die Führung für Neulinge, z. B.:
##   … -- --modus mongo_imbiss --spieler 5 --probe --ohne-bot --lagen anfang,kunde,kunde_halb,ratten --zeiten 0.3
##   anfang       noch kein Kunde da       kunde, kunde_halb   der erste Kunde zeigt auf sein Gericht, dann auf das zweite
##   ratten       die ersten Ratten in der eigenen Bude

const Rules := preload("res://minigames/mongo_imbiss/imbiss_rules.gd")


static func lage(game: Minigame, name: String) -> void:
	if name == "anfang":
		return
	game._help._goal_left = 0.01
	while game._own_line().is_empty() or game._own_line()[0]["walk"] > 0.0:
		await game.get_tree().process_frame
	game._rules.queue[1][0]["order"] = PackedInt32Array([1, 0, 1])
	for i in 20:
		await game.get_tree().process_frame
	match name:
		"kunde_halb":
			game._request_action(game.Action.SERVE, 0)
		"ratten":
			game._rules.rats[1] = Rules.RAT_COUNT
			game._help.explain_once("ratten", TranslationServer.translate("Ratten klauen aus deiner Kasse, und keiner kauft etwas! Klick sie weg."))
