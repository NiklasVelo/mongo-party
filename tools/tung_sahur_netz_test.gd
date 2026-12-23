extends Node
## Ein Rechner im Netztest von „Tung Tung Tung Sahur“, gestartet von tools/tung_sahur_lauf.sh:
## spielt ganz normal mit und schreibt auf, wer Jäger ist, wer wann wegfliegt, wann getrommelt
## und geworfen wird und wie die Runde endet. Das Skript vergleicht danach alle Rechner.
## Ob der Jäger-Bot trommelt oder wirft, hängt vom Zufall der Runde ab (Abstände, Sicht, wie schnell alle
## raus sind). Was er bis SKILL_AFTER nicht eingesetzt hat, löst sein Rechner deshalb selbst aus, wie ein
## Tastendruck. Die Entscheidung des Bots prüft tools/tung_sahur_test.gd (_test_bot_skills).

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const MainScene := preload("res://core/main.tscn")
## So lange nach der Schonfrist darf der Jäger-Bot selbst entscheiden, danach setzt der Test Fehlendes ein.
const SKILL_AFTER := 3.0

var _game: Node
var _flown := {}
var _slow := -1.0
var _bat := false
var _hunter := -1
var _over := false
var _events := {}
var _drummed := false
var _thrown := false
var _hunting := 0.0


func _ready() -> void:
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/tung_sahur_lauf.sh"):
		set_process(false)
		return
	# So heißt die Hauptszene im echten Spiel; der GameManager sucht sie unter /root/Main
	get_tree().root.add_child.call_deferred(MainScene.instantiate())
	process_priority = 100 # nach dem Minispiel


func _process(delta: float) -> void:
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
		_drummed = false
		_thrown = false
		_hunting = 0.0
		_events = { "kiste": 0, "netz": 0, "falle": 0, "festgesetzt": 0, "boost": 0, "zug": 0, "geschleudert": 0, "endspurt": 0 }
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
		_drummed = true
		print("TROMMEL")
	if game._bat_flying.visible != _bat:
		_bat = game._bat_flying.visible
		if _bat:
			_thrown = true
			print("WURF")
	_use_missing_skills(game, delta)
	if game._game_over and not _over:
		_over = true
		print("ENDE %d %d" % [1 if game._hunter_won else 0, game._alive.size()])


## Nur der Rechner des Jägers: fehlende Fähigkeit über den normalen Weg (Client -> Server -> alle) einsetzen.
## _try_drum und _try_throw prüfen Abklingzeit und Betäubung selbst; bis es alle sehen, wird es weiter versucht.
func _use_missing_skills(game: Node, delta: float) -> void:
	if _hunter != game.local_id() or game._game_over or game._grace_left > 0.0:
		return
	_hunting += delta
	if _hunting < SKILL_AFTER:
		return
	if not _drummed:
		game._try_drum()
	if not _thrown:
		game._try_throw()
