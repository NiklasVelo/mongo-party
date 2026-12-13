extends Node
## Ein Rechner im Netztest von „Tung Tung Tung Sahur“, gestartet von tools/tung_sahur_lauf.sh:
## spielt ganz normal mit und schreibt auf, wer Jäger ist, wer wann wegfliegt, wann getrommelt
## und geworfen wird und wie die Runde endet. Das Skript vergleicht danach alle Rechner.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const MainScene := preload("res://core/main.tscn")

var _game: Node
var _flown := {}
var _slow := -1.0
var _bat := false
var _hunter := -1
var _over := false
var _events := {}


func _ready() -> void:
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/tung_sahur_lauf.sh"):
		set_process(false)
		return
	# So heißt die Hauptszene im echten Spiel; der GameManager sucht sie unter /root/Main
	get_tree().root.add_child.call_deferred(MainScene.instantiate())
	process_priority = 100 # nach dem Minispiel


func _process(_delta: float) -> void:
	var game := GameManager.minigame
	if not is_instance_valid(game) or game.get("_flights") == null:
		return
	if game != _game:
		_game = game
		_flown.clear()
		_slow = -1.0
		_bat = false
		_hunter = -1
		_over = false
		_events = { "kiste": 0, "netz": 0, "falle": 0, "festgesetzt": 0, "boost": 0 }
	for key: String in _events:
		while _events[key] < game.event_counts[key]:
			_events[key] += 1
			print("%s %d" % [key.to_upper(), _events[key]])
	if game._hunter != _hunter:
		_hunter = game._hunter
		print("JAEGER %d %d" % [_hunter, game._alive.size()])
	for flight: Dictionary in game._flights:
		if not _flown.has(flight["victim"]):
			_flown[flight["victim"]] = true
			print("FLUG %d" % flight["victim"])
	if game._slow_until != _slow and game._slow_until > 0.0:
		_slow = game._slow_until
		print("TROMMEL")
	if game._bat_flying.visible != _bat:
		_bat = game._bat_flying.visible
		if _bat:
			print("WURF")
	if game._game_over and not _over:
		_over = true
		print("ENDE %d %d" % [1 if game._hunter_won else 0, game._alive.size()])
