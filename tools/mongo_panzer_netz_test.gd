extends Node
## Ein Rechner im Netztest von „Mongo-Panzer“, gestartet von tools/mongo_panzer_lauf.sh: spielt ganz
## normal mit und schreibt auf, wer in welchem Durchgang ausscheidet, wie viele Schüsse, Minen,
## Explosionen und gesprengte Kisten er sieht und wie die Partie endet. Das Skript vergleicht danach
## alle Rechner.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const MainScene := preload("res://core/main.tscn")

var _game: Node
var _round := 0
var _alive := {}
var _events := {}
var _over := false


func _ready() -> void:
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/mongo_panzer_lauf.sh"):
		set_process(false)
		return
	# So heißt die Hauptszene im echten Spiel; der GameManager sucht sie unter /root/Main
	get_tree().root.add_child.call_deferred(MainScene.instantiate())
	process_priority = 100 # nach dem Minispiel


func _process(_delta: float) -> void:
	var game := GameManager.minigame
	if not is_instance_valid(game) or game.get("event_counts") == null:
		return
	if game != _game:
		_game = game
		_round = 0
		_alive = {}
		_over = false
		_events = { "schuss": 0, "mine": 0, "boom": 0, "kiste": 0 }
	for key: String in _events:
		while _events[key] < game.event_counts[key]:
			_events[key] += 1
			print("%s %d" % [key.to_upper(), _events[key]])
	if game._round != _round:
		_round = game._round
		_alive = {}
		for id: int in game._alive:
			_alive[id] = true
		print("DURCHGANG %d %d" % [_round, _alive.size()])
	for id: int in _alive.keys():
		if not game._alive.has(id):
			_alive.erase(id)
			print("RAUS %d %d" % [_round, id])
	if game._state == game.State.DONE and not _over:
		_over = true
		var groups: Array = game._points.keys()
		groups.sort()
		print("ENDE %s" % " ".join(groups.map(func(g: int) -> String: return "%d=%d" % [g, game._points[g]])))
