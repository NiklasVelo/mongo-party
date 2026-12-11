extends Node
## Ein Rechner im Netztest der Schneebälle, gestartet von tools/sumo_schnee_lauf.sh: spielt ganz
## normal mit und schreibt auf, welche Bälle wann fallen und wer wann getroffen wird.
## Die Zeiten sind die Uhr des Rechners (alle laufen auf demselben), so lassen sie sich vergleichen.

const MainScene := preload("res://core/main.tscn")

var _game: Node
var _hits: Dictionary = {}
var _knock := 0.0
var _state := -1


func _ready() -> void:
	# So heißt die Hauptszene im echten Spiel; der GameManager sucht sie unter /root/Main
	get_tree().root.add_child.call_deferred(MainScene.instantiate())
	process_priority = 100 # nach dem Minispiel


func _process(_delta: float) -> void:
	var game := GameManager.minigame
	if not is_instance_valid(game) or game.get("_snowballs") == null:
		return
	if game != _game:
		_game = game
		game._snowballs.landed.connect(func(id: int, pos: Vector3, radius: float) -> void:
			print("BALL %d %d %.3f,%.3f,%.3f,%.2f %.3f" % [game._round, id, pos.x, pos.y, pos.z, radius, _now()]))
	# Server: anerkannte Treffer
	for id: int in game._last_snow:
		if _hits.get(id, -1.0) != game._last_snow[id]:
			_hits[id] = game._last_snow[id]
			print("TREFFER %d %.3f" % [id, _now()])
	if game._state != _state:
		_state = game._state
		if _state in [game.State.END, game.State.DONE]:
			print("ENDE %d übrig %d" % [game._round, game._snowballs.active.size() + game._snowballs._puffs.size()])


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
