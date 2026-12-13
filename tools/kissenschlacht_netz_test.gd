extends Node
## Ein Rechner im Netztest der Kissenschlacht, gestartet von tools/kissenschlacht_lauf.sh: spielt ganz
## normal mit und schreibt auf, welche Kissen fliegen und wo sie landen, wen der Server als getroffen
## anerkennt und wann die eigene Figur weggestoßen wird. Die Zeiten sind die Uhr des Rechners (alle
## laufen auf demselben), so lassen sie sich vergleichen.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const MainScene := preload("res://core/main.tscn")

var _game: Node
var _seen: Dictionary = {}
var _hits: Dictionary = {}
var _pillow_hits: Dictionary = {}
var _knock := 0.0
var _state := -1


func _ready() -> void:
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/kissenschlacht_lauf.sh"):
		set_process(false)
		set_physics_process(false)
		return
	# So heißt die Hauptszene im echten Spiel; der GameManager sucht sie unter /root/Main
	get_tree().root.add_child.call_deferred(MainScene.instantiate())
	process_priority = 100 # nach dem Minispiel


func _process(_delta: float) -> void:
	var game := GameManager.minigame
	if not is_instance_valid(game) or game.get("_pillows") == null:
		return
	if game != _game:
		_game = game
		_seen.clear()
		game._pillows.ended.connect(func(key: int, pos: Vector3) -> void:
			if key > 0:
				print("LANDUNG %d %d %.3f,%.3f,%.3f" % [game._round, key, pos.x, pos.y, pos.z]))
	# Neue Kissen (eigene erst, wenn der Server sie bestätigt hat)
	for key: int in game._pillows.active:
		if key > 0 and not _seen.has(key):
			_seen[key] = true
			var p: Dictionary = game._pillows.active[key]
			var o: Vector3 = p["origin"]
			var v: Vector3 = p["vel"]
			print("KISSEN %d %d %d %.3f,%.3f,%.3f,%.3f,%.3f,%.3f %.3f" % [game._round, key, p["thrower"], o.x, o.y, o.z,
					v.x, v.y, v.z, _now()])
	# Server: anerkannte Treffer
	for id: int in game._last_hit:
		if _hits.get(id, []) != game._last_hit[id]:
			_hits[id] = game._last_hit[id]
			print("TREFFER %d %.3f" % [id, _now()])
	for key: int in game._pillow_live:
		if game._pillow_live[key]["hit"] and not _pillow_hits.has(key):
			_pillow_hits[key] = true
			print("KISSENTREFFER %d" % key)
	if game._state != _state:
		_state = game._state
		if _state in [game.State.END, game.State.DONE]:
			print("ENDE %d übrig %d" % [game._round, game._pillows.active.size() + game._pillow_live.size()])


## Client: Stoß auf die eigene Figur
func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_game) or _game._avatars.local_avatar == null:
		return
	var own: PlayerAvatar = _game._avatars.local_avatar
	if own._knock_time > _knock:
		print("STOSS %d %.3f" % [own.player_id, _now()])
	_knock = own._knock_time


func _now() -> float:
	return fmod(Time.get_unix_time_from_system(), 100000.0)
