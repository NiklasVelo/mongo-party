extends RefCounted
## Besondere Lagen des Mongo-Imbiss für tools/modus_schau.tscn, die Führung für Neulinge, z. B.:
##   … -- --modus mongo_imbiss --spieler 5 --probe --ohne-bot --lagen anfang,kunde,kunde_halb,ratten --zeiten 0.3
##   anfang       noch kein Kunde da       kunde, kunde_halb   der erste Kunde zeigt auf sein Gericht, dann auf das zweite
##   ratten       die ersten Ratten in der eigenen Bude
##   kuerzel      mitten im Betrieb, alle Figuren reichen gerade etwas aus (mit --ohne-bot, --zeiten 0.1,0.25)
##   feierabend   Kassensturz (Zeiten 1.5 und 3.5), danach der Sieger (ab 6)

const Rules := preload("res://minigames/mongo_imbiss/imbiss_rules.gd")


static func lage(game: Minigame, name: String) -> void:
	if name == "anfang":
		return
	if name in ["kuerzel", "feierabend"]:
		_busy(game)
		game._process(0.1)
		game._help._goal_left = 0.01
		for i in 45:
			await game.get_tree().process_frame
		if name == "kuerzel":
			for id: int in game.players:
				if id == game.local_id():
					game._request_action(game.Action.SERVE, 0)
				else:
					game._rules.serve(id, game._rules.queue[id][0]["cid"], id % 3)
		else:
			game._elapsed = game.MARKET_TIME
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


## Volle Schlangen und verschieden volle Kassen, wie kurz vor Schluss.
static func _busy(game: Minigame) -> void:
	game._elapsed = 38.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for id: int in game.players:
		var rules: Rules = game._rules
		rules.queue[id].clear()
		for k in 1 + rng.randi() % 3:
			rules.queue[id].append({ "cid": id * 100 + k, "order": PackedInt32Array([1, 1, 1]), "done": PackedInt32Array([0, 0, 0]),
					"patience": rng.randf_range(4.0, 8.0), "walk": 0.0 })
		rules.sold[id] = 2.0 * rng.randi_range(18, 45)
		rules.tips[id] = float(rng.randi_range(10, 40))
		rules.stolen[id] = float(rng.randi_range(0, 20))
		rules.robbed[id] = float(rng.randi_range(0, 20))
		rules.spent[id] = 5.0 * rng.randi_range(0, 3)
		rules.cash[id] = rules.sold[id] + rules.tips[id] + rules.stolen[id] - rules.robbed[id] - rules.spent[id]
