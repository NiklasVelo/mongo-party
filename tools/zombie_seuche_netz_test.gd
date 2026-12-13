extends Node
## Ein Rechner im Netztest von „Zombie-Seuche“, gestartet von tools/zombie_seuche_lauf.sh: spielt ganz
## normal mit und schreibt auf, wer Patient null ist, wer wann angesteckt wird, wann Schläger auftauchen,
## aufgehoben, geschwungen werden und treffen, wann die Zombies schneller werden und wie die Runde
## endet. Das Skript vergleicht danach alle Rechner.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const MainScene := preload("res://core/main.tscn")

var _game: Node
var _zero := -1
var _over := false
var _seen := {}
var _events := {}


func _ready() -> void:
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/zombie_seuche_lauf.sh"):
		set_process(false)
		return
	# So heißt die Hauptszene im echten Spiel; der GameManager sucht sie unter /root/Main
	get_tree().root.add_child.call_deferred(MainScene.instantiate())
	process_priority = 100 # nach dem Minispiel


func _process(_delta: float) -> void:
	var game := GameManager.minigame
	if not is_instance_valid(game) or game.get("_infected_at") == null:
		return
	if game != _game:
		_game = game
		_zero = -1
		_over = false
		_seen.clear()
		_events.clear()
		for key: String in game.event_counts:
			_events[key] = 0
	if game._zero != _zero:
		_zero = game._zero
		print("PATIENT %d %d" % [_zero, game.players.size()])
	for id: int in game._infected_at:
		if not _seen.has(id):
			_seen[id] = true
			print("INFIZIERT %d" % id)
	for key: String in _events:
		while _events[key] < game.event_counts[key]:
			_events[key] += 1
			print("%s %d" % [key.to_upper(), _events[key]])
	if game._game_over and not _over:
		_over = true
		print("ENDE %d %d %d" % [1 if game._survivors_won else 0, game._healthy.size(), game._zombies.size()])
