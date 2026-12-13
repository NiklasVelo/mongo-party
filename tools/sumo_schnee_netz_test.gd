extends Node
## Ein Rechner im Netztest der Schneebälle, gestartet von tools/sumo_schnee_lauf.sh: spielt ganz
## normal mit und schreibt auf, welche Bälle wann fallen und wer wann getroffen wird.
## Die Zeiten sind die Uhr des Rechners (alle laufen auf demselben), so lassen sie sich vergleichen.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const MainScene := preload("res://core/main.tscn")

## So viele gezielte Bälle wirft der Test, im Abstand von AIMED_GAP Sekunden Kampfzeit.
const AIMED_BALLS := 6
const AIMED_GAP := 1.0
const AIMED_RADIUS := 3.5

var _game: Node
var _hits: Dictionary = {}
var _knock := 0.0
var _state := -1
var _aimed := 0 # Wie viele Bälle der Test selbst gezielt geworfen hat
var _aim_at := 0.0 # Kampfzeit des nächsten gezielten Balls


func _ready() -> void:
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/sumo_schnee_lauf.sh"):
		set_process(false)
		return
	# So heißt die Hauptszene im echten Spiel; der GameManager sucht sie unter /root/Main
	get_tree().root.add_child.call_deferred(MainScene.instantiate())
	process_priority = 100 # nach dem Minispiel


func _process(_delta: float) -> void:
	var game := GameManager.minigame
	if not is_instance_valid(game) or game.get("_snowballs") == null:
		return
	if game != _game:
		_game = game
		_aimed = 0
		_aim_at = 0.0
		game._snowballs.landed.connect(func(id: int, pos: Vector3, radius: float) -> void:
			print("BALL %d %d %.3f,%.3f,%.3f,%.2f %.3f" % [game._round, id, pos.x, pos.y, pos.z, radius, _now()]))
	_throw_aimed(game)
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


## Nur Server: Die zufälligen Bälle der Mutation treffen in einer kurzen Runde mit zufälligen Bots
## oft keinen einzigen (dann wäre „Treffer stoßen weg“ ohne Befund rot). Damit die Prüfung immer etwas
## zu prüfen hat, wirft der Server einige Bälle zusätzlich genau auf einen Lebenden, mit dem
## normalen Wurf des Spiels (_throw_snowball): Sie zählen und werden geprüft wie alle anderen.
func _throw_aimed(game: Node) -> void:
	if not game.is_server() or game._state != game.State.FIGHT or _aimed >= AIMED_BALLS \
			or game._fight_time < _aim_at or game._alive.is_empty():
		return
	_aim_at = game._fight_time + AIMED_GAP
	var avatar: PlayerAvatar = game._avatars.get_avatar(game._alive.pick_random())
	if avatar == null:
		return
	_aimed += 1
	# Der Ball fällt 1,4 s lang und die Bots laufen weiter: mit Vorhalt auf die Laufrichtung und einem
	# größeren Kreis als im Spiel (der Server nimmt Treffer bis 5 m Abstand an), sonst bliebe es Glück.
	var lead: Vector3 = Vector3(avatar.velocity.x, 0.0, avatar.velocity.z) * game._snowballs.FALL_TIME
	game._throw_snowball(Vector3(avatar.global_position.x, 0.0, avatar.global_position.z) + lead, AIMED_RADIUS, Vector3.ZERO)
