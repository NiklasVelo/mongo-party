extends Node
## Ein Rechner im Netztest von „Mongo Fighters“, gestartet von tools/mongo_fighters_lauf.sh:
## spielt ganz normal mit (als Bot) und schreibt auf, welche Paarungen und Freilose jede Turnierrunde
## hat, wie jeder Kampf ausgeht (Sieger, Verlierer, Leben, Grund) und wie oft Treffer, Blocks,
## Geschosse, K.o. und Zeitablauf ankommen. Das Skript vergleicht danach alle Rechner.

const MainScene := preload("res://core/main.tscn")

var _game: Node
var _round := 0
var _over := {}
var _ended := false


func _ready() -> void:
	# So heißt die Hauptszene im echten Spiel; der GameManager sucht sie unter /root/Main
	get_tree().root.add_child.call_deferred(MainScene.instantiate())
	process_priority = 100 # nach dem Minispiel


func _process(_delta: float) -> void:
	var game := GameManager.minigame
	if not is_instance_valid(game) or game.get("_fights") == null:
		return
	if game != _game:
		_game = game
		_round = 0
		_over.clear()
		_ended = false
	if game._round_no != _round and not game._fights.is_empty():
		_round = game._round_no
		var pairs: Array[String] = []
		for fight: Dictionary in game._fights:
			pairs.append("%s-%s" % [game.get_player_name(fight["a"]), game.get_player_name(fight["b"])])
		print("RUNDE %d %s FREILOS %s" % [_round, ",".join(pairs), game.get_player_name(game._bye) if game._bye >= 0 else "-"])
		var heroes: Array[String] = []
		for id: int in game.players:
			heroes.append("%s=%s" % [game.get_player_name(id), game._heroes.get(id, "?")])
		heroes.sort()
		print("HELDEN %d %s" % [_round, ",".join(heroes)])
	for i in game._fights.size():
		var fight: Dictionary = game._fights[i]
		var key := "%d/%d" % [_round, i]
		if fight["over"] and not _over.has(key):
			_over[key] = true
			var winner: int = fight["winner"]
			var loser: int = fight["b"] if winner == fight["a"] else fight["a"]
			print("KAMPF %d %d %s %s %d %d" % [_round, i, game.get_player_name(winner), game.get_player_name(loser),
					ceili(float(fight["hp"][winner])), ceili(float(fight["hp"][loser]))])
	if game._phase == game.Phase.DONE and not _ended:
		_ended = true
		var c: Dictionary = game.event_counts
		print("ZAEHLER %d %d %d %d %d" % [c["treffer"], c["geblockt"], c["geschoss"], c["ko"], c["zeit"]])
		if game.is_server():
			print("TIPPS %d" % c["tipp"])
		print("ENDE %s" % game.get_player_name(game._champion) if game._champion >= 0 else "ENDE -")
