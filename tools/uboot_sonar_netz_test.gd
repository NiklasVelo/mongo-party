extends Node
## Ein Rechner im Netztest von „U-Boot im Dunkeln“, gestartet von tools/uboot_sonar_lauf.sh: spielt ganz
## normal mit und schreibt auf, wie viele Pings, Torpedos, Treffer und versenkte Boote er sieht und wie
## die Partie endet. Das Skript vergleicht danach alle Rechner.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const MainScene := preload("res://core/main.tscn")

var _game: Node
var _events := {}
var _over := false


func _ready() -> void:
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/uboot_sonar_lauf.sh"):
		set_process(false)
		return
	# So heißt die Hauptszene im echten Spiel; der GameManager sucht sie unter /root/Main
	get_tree().root.add_child.call_deferred(MainScene.instantiate())
	process_priority = 100 # nach dem Minispiel


func _process(_delta: float) -> void:
	var game := GameManager.minigame
	if not is_instance_valid(game) or game.get("event_counts") == null or game.get("_subs") == null:
		return
	if game != _game:
		_game = game
		_over = false
		_events = { "ping": 0, "torpedo": 0, "treffer": 0, "versenkt": 0 }
		print("BOOTE %d %d" % [game._order.size(), game._rocks.size()])
	for key: String in _events:
		while _events[key] < game.event_counts[key]:
			_events[key] += 1
			print("%s %d" % [key.to_upper(), _events[key]])
	if game._state == game.State.DONE and not _over:
		_over = true
		print("ENDE %s" % " ".join((game.final_kills as Array).map(func(k: int) -> String: return str(k))))
