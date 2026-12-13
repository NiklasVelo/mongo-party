extends Node
## Ein Rechner im Netztest von „Piratenschiffe“, gestartet von tools/piratenschiffe_lauf.sh: spielt ganz
## normal mit und schreibt auf, wie viele Schüsse, Treffer, versenkte Schiffe, Enterungen und
## aufgefischte Truhen er sieht und wie die Partie endet. Das Skript vergleicht danach alle Rechner.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const MainScene := preload("res://core/main.tscn")

var _game: Node
var _events := {}
var _over := false
var _roles := false


func _ready() -> void:
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/piratenschiffe_lauf.sh"):
		set_process(false)
		return
	# So heißt die Hauptszene im echten Spiel; der GameManager sucht sie unter /root/Main
	get_tree().root.add_child.call_deferred(MainScene.instantiate())
	process_priority = 100 # nach dem Minispiel


func _process(_delta: float) -> void:
	var game := GameManager.minigame
	if not is_instance_valid(game) or game.get("event_counts") == null or game.get("_ships") == null:
		return
	if game != _game:
		_game = game
		_over = false
		_roles = false
		_events = { "schuss": 0, "treffer": 0, "versenkt": 0, "entern": 0, "kiste": 0 }
	if not _roles:
		_roles = true
		var crews: Array = game._ships.map(func(s: Dictionary) -> String:
			return ",".join((s["crew"] as Array).map(func(id: int) -> String: return "%d:%s" % [id, game._people[id]["role"]])))
		print("SCHIFFE %d %s" % [game._ships.size(), " ".join(crews)])
	for key: String in _events:
		while _events[key] < game.event_counts[key]:
			_events[key] += 1
			print("%s %d" % [key.to_upper(), _events[key]])
	if game._state == game.State.DONE and not _over:
		_over = true
		print("ENDE %s" % " ".join((game.final_gold as Array).map(func(g: int) -> String: return str(g))))
