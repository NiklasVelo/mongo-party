extends Node
## Ein Rechner im Netztest von Mongo-Mechs, gestartet von tools/mongo_mechs_lauf.sh: spielt ganz normal
## mit und schreibt auf, welche Mechs gebaut wurden, welche Geschosse fliegen (mit Bahn), wann Mechs
## Lebenspunkte verlieren, wer ausscheidet und wie es am Ende steht. Die Zeiten sind die Uhr des
## Rechners (alle laufen auf demselben), so lassen sie sich vergleichen.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const MainScene := preload("res://core/main.tscn")

var _game: Node
var _seen: Dictionary = {}
## Nur Server: Geschosse, die gerade fliegen (für „WEG“, wann eines verschwindet)
var _flying: Dictionary = {}
var _hp: Dictionary = {}
var _out: Dictionary = {}
var _state := -1


func _ready() -> void:
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/mongo_mechs_lauf.sh"):
		set_process(false)
		return
	# So heißt die Hauptszene im echten Spiel; der GameManager sucht sie unter /root/Main
	get_tree().root.add_child.call_deferred(MainScene.instantiate())
	process_priority = 100 # nach dem Minispiel


func _process(_delta: float) -> void:
	var game := GameManager.minigame
	if not is_instance_valid(game) or game.get("_server_shots") == null:
		return
	if game != _game:
		_game = game
		_seen.clear()
		_flying.clear()
	# Geschosse: der Server kennt sie aus _server_shots, die Spieler zeigen sie (eigene erst mit Kennung des Servers)
	var shots: Dictionary = game._server_shots if NetworkManager.is_dedicated_server() else game._shots
	for key: int in shots:
		if key > 0 and not _seen.has(key):
			_seen[key] = true
			var s: Dictionary = shots[key]
			var o: Vector3 = s["origin"]
			var v: Vector3 = s["vel"]
			print("GESCHOSS %d %d %.2f,%.2f,%.2f,%.2f,%.2f %.3f" % [key, s["owner"], o.x, o.y, o.z, v.x, v.z, _now()])
	# Server: wann ein Geschoss verschwindet. Trifft es sehr schnell, kann ein Spieler, der gerade hinterherhinkt,
	# Abschuss und Treffer im selben Frame bekommen und es nie im Frame sehen (der Lauf entschuldigt das).
	if NetworkManager.is_dedicated_server():
		for key: int in shots:
			_flying[key] = true
		for key: int in _flying.keys():
			if not shots.has(key):
				_flying.erase(key)
				print("WEG %d %.3f" % [key, _now()])
	for id: int in game._hp:
		var hp: float = game._hp[id]
		if game._state == game.State.FIGHT and _hp.has(id) and hp < float(_hp[id]) - 0.01:
			print("TREFFER %d %.1f %.3f" % [id, hp, _now()])
		_hp[id] = hp
	for id: int in game._hp:
		if game._state == game.State.FIGHT and not game._alive.has(id) and not _out.has(id):
			_out[id] = true
			print("RAUS %d" % id)
	if game._state != _state:
		_state = game._state
		if _state == game.State.FIGHT:
			for id: int in game._loadouts:
				var l: Dictionary = game._loadouts[id]
				print("BAU %d %s %s %s %d" % [id, l["legs"], l["arm"], l["weapon"], roundi(game._max_hp[id])])
			var o: Dictionary = game._options
			print("TEILE %s %s %s" % [",".join(o["legs"]), ",".join(o["arm"]), ",".join(o["weapon"])])
		if _state == game.State.END:
			print("ENDE geschosse %d" % (game._shots.size() + game._server_shots.size()))
			for id: int in game._score:
				print("PUNKTE %d %d" % [id, roundi(game._score[id])])
			for id: int in game._hp:
				print("LP_ENDE %d %.1f" % [id, game._hp[id]])


func _now() -> float:
	return fmod(Time.get_unix_time_from_system(), 100000.0)
