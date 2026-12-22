extends Node
## Ein Rechner im Netztest der Schneebälle, gestartet von tools/sumo_schnee_lauf.sh: spielt ganz
## normal mit und schreibt auf, welche Bälle wann fallen und wer wann getroffen wird.
## Die Zeiten sind die Uhr des Rechners (alle laufen auf demselben), so lassen sie sich vergleichen.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const MainScene := preload("res://core/main.tscn")

## So viele gezielte Bälle wirft der Test, im Abstand von AIMED_GAP Sekunden Kampfzeit.
const AIMED_BALLS := 6
const AIMED_GAP := 1.0
## Größer als jeder Ball im Spiel: daran erkennen die Bots einen gezielten Ball.
const AIMED_RADIUS := 3.5
## Bots, die einem gezielten Ball so nahe sind, stellen sich darunter.
const STAND_DISTANCE := 5.0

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
		var own: PlayerAvatar = game._avatars.local_avatar
		if own and own.bot:
			own.bot_brain = _bot_brain.bind(own.bot_brain)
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
## Vorausberechnen, wo er beim Einschlag 1,4 s später ist, geht nicht: Die velocity fremder Figuren ist
## auf dem Server immer 0, und auch mit der aus den Positionen gemessenen lag der Ball oft 5 bis 14 m
## daneben, weil die Bots ständig wenden und gerempelt werden. Deshalb bleibt das Ziel stehen (_bot_brain).
func _throw_aimed(game: Node) -> void:
	if not game.is_server() or game._state != game.State.FIGHT or _aimed >= AIMED_BALLS \
			or game._fight_time < _aim_at or game._is_decided():
		return
	_aim_at = game._fight_time + AIMED_GAP
	_aimed += 1
	var spot: Vector3 = game._avatars.get_raw_position(game._alive.pick_random())
	spot.y = 0.0
	# So weit innen, wie die Bots auch sonst bleiben, damit keiner am Rand ins Wasser rutscht
	game._throw_snowball(spot.limit_length(game._safe_radius() - 1.2), AIMED_RADIUS, Vector3.ZERO)


## Client: Wer einem gezielten Ball nahe ist, läuft in seine Mitte und rempelt solange nicht; sonst
## spielt der Bot wie immer. Ob der Ball trifft und stößt, entscheidet allein das Spiel.
func _bot_brain(pos: Vector3, normal: Callable) -> Vector2:
	for ball: Dictionary in _game._snowballs.active.values(): # der älteste zuerst
		var way := Vector2(ball["pos"].x - pos.x, ball["pos"].z - pos.z)
		if ball["radius"] == AIMED_RADIUS and way.length() < STAND_DISTANCE:
			_game._bot_dash_wait = maxf(_game._bot_dash_wait, 0.2)
			return way.limit_length(1.0)
	return normal.call(pos)
