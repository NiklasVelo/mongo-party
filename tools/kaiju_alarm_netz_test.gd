extends Node
## Ein Rechner im Netztest von „Kaiju-Alarm“, gestartet von tools/kaiju_alarm_lauf.sh: spielt ganz
## normal mit und schreibt auf, wer das Monster ist, wie viele Schüsse, Treffer, Ladungen des Strahls,
## Angriffe, eingestürzte Häuser und Einheitswechsel er sieht und wie die Partie endet. Das Skript vergleicht
## danach alle Rechner.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const MainScene := preload("res://core/main.tscn")

var _game: Node
var _events := {}
var _over := false
var _units := {}


func _ready() -> void:
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/kaiju_alarm_lauf.sh"):
		set_process(false)
		set_physics_process(false)
		return
	# So heißt die Hauptszene im echten Spiel; der GameManager sucht sie unter /root/Main
	get_tree().root.add_child.call_deferred(MainScene.instantiate())
	process_priority = 100 # nach dem Minispiel


func _process(_delta: float) -> void:
	var game := GameManager.minigame
	if not is_instance_valid(game) or game.get("event_counts") == null or game.get("_city") == null:
		return
	if game != _game:
		_game = game
		_over = false
		_units = {}
		_events = { "schuss": 0, "treffer": 0, "ladung": 0, "angriff": 0, "haus": 0, "einheit": 0 }
		print("MONSTER %d %d" % [game._monster, game._city.size()])
	for key: String in _events:
		while _events[key] < game.event_counts[key]:
			_events[key] += 1
			print("%s %d" % [key.to_upper(), _events[key]])
	for id: int in game._unit:
		var u: int = game._unit[id]
		if _units.get(id, 0) != u:
			_units[id] = u
			if u != 0:
				print("EINSTIEG %d %d" % [id, u])
	if game._game_over and not _over:
		_over = true
		var down := 0
		for hp: float in game._hp:
			if hp <= 0.0:
				down += 1
		print("ENDE %s %d %d" % ["monster" if game._monster_won else "armee", roundi(game._monster_hp), down])
