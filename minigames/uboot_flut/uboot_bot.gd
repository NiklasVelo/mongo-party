extends RefCounted
## Testbot für „Leck im U-Boot“ (--bot). Er kennt vom Druck nur, was sein Spieler auch sieht: die Anzeichen in dem
## Raum, in dem er steht (game.reading()). Die schätzt er einmal je Raum ein und verschätzt sich dabei manchmal um eine
## Stufe, je schwächer der Bot, desto öfter. Was er unterwegs gesehen hat, merkt er sich bis zum Ende der Runde.
## Ablauf je Runde: in einen Raum laufen, hinsehen, manchmal am Ventil drehen, bei zu viel Druck einmal wechseln.

const Rules := preload("res://minigames/uboot_flut/uboot_rules.gd")
const BotLevel := preload("res://core/bot_level.gd")
const SPEED := 6.0 # etwas unter dem Tempo der Figur, als Reserve

var rng := RandomNumberGenerator.new()
var room := -1
var point := Vector3.ZERO
var wait := 0.0
## Ventil, an dem er drehen will (Raum, in den es drückt), -1 = keins.
var valve := -1
var _decided := false
## Raum -> geschätzter Druck, nur diese Runde
var _guess := {}


## Neue Runde: alles vergessen.
func reset() -> void:
	room = -1
	valve = -1
	wait = 0.0
	_decided = false
	_guess.clear()


## Laufrichtung (Welt, x/z). seconds_left: bis die Luken zugehen.
func think(pos: Vector3, delta: float, game: Object, seconds_left: float) -> Vector2:
	if room < 0:
		var here := Rules.room_at(pos)
		# Ab und zu bleibt er, wo er ist; sonst irgendein Raum
		_go(here if here >= 0 and rng.randf() < 0.3 else rng.randi_range(0, Rules.ROOMS.size() - 1))
		wait = BotLevel.reaction(rng.randf_range(0.3, 1.5))
	var inside := Rules.room_at(pos)
	if inside >= 0 and not _guess.has(inside) and game.reading(inside) >= 0:
		_look_around(inside, game)
	if wait > 0.0:
		wait -= delta
		return Vector2.ZERO
	if valve >= 0:
		if game.can_turn(room) and seconds_left > 0.3:
			var spot := Rules.valve_position(room, valve)
			return _walk(pos, spot - Vector3(signf(valve - room) * 0.7, 0, 0), 0.5)
		valve = -1
		if game.reading(room) >= 0:
			_look_around(room, game) # hat es gewirkt?
		_choose_after_looking(seconds_left)
		return Vector2.ZERO
	if not _decided and inside == room and absf(pos.x - Rules.room_center(room).x) < Rules.ROOM_LENGTH / 2.0 - 1.0:
		if not _guess.has(room):
			return _walk(pos, point, 0.4) # man sieht es gleich
		_decided = true
		wait = BotLevel.reaction(rng.randf_range(0.3, 0.8))
		if _guess[room] > 0 and not game.used(room) and rng.randf() < Rules.BOT_VALVE_CHANCE and seconds_left > Rules.VALVE_TIME + 2.5:
			var near := Rules.neighbors(room)
			valve = near[rng.randi_range(0, near.size() - 1)]
			return Vector2.ZERO
		_choose_after_looking(seconds_left - wait)
	return _walk(pos, point, 0.4)


## Bleiben oder einmal wechseln, wenn die Zeit für den Weg reicht.
func _choose_after_looking(seconds_left: float) -> void:
	var pressure: int = _guess.get(room, 0)
	if pressure < Rules.BOT_FLEE_FROM or rng.randf() > BotLevel.hit_chance(Rules.BOT_FLEE_CHANCE):
		return
	var better: Array[int] = []
	for i in Rules.ROOMS.size():
		var way := absf(Rules.room_center(i).x - Rules.room_center(room).x)
		if i != room and way / SPEED + 1.0 < seconds_left and _guess.get(i, -1) < pressure: # unbekannt = -1
			better.append(i)
	if not better.is_empty():
		_go(better[rng.randi_range(0, better.size() - 1)])


## Den Druck nach Augenmaß einschätzen, manchmal eine Stufe daneben.
func _look_around(where: int, game: Object) -> void:
	var guess: int = game.reading(where)
	if rng.randf() * 100.0 < BotLevel.miss_percent(Rules.BOT_MISJUDGE):
		guess += 1 if guess == 0 or (guess < Rules.MAX_PRESSURE and rng.randf() < 0.5) else -1
	_guess[where] = guess


func _go(to: int) -> void:
	room = to
	point = Rules.room_center(to) + Vector3(rng.randf_range(-3.0, 3.0), 0, rng.randf_range(-1.6, 1.6))


func _walk(pos: Vector3, goal: Vector3, close: float) -> Vector2:
	var way := Vector2(goal.x - pos.x, goal.z - pos.z)
	if Rules.room_at(pos) == Rules.room_at(goal):
		return Vector2.ZERO if way.length() < close else way.normalized()
	# Erst auf die Mittellinie (dort sind die Luken), dann am Boot entlang
	if absf(pos.z) > 0.5:
		return Vector2(0.0, -signf(pos.z))
	return Vector2(signf(way.x), -pos.z).normalized()
