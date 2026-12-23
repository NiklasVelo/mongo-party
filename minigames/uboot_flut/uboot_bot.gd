extends RefCounted
## Testbot für „Leck im U-Boot“ (--bot). Er kennt vom Druck nur, was sein Spieler auch weiß: die Anzeige des
## Raums, in dem er steht (game.reading()), und was er in dieser Runde unterwegs gesehen hat (game.seen()).
## Ablauf je Runde: in einen Raum laufen, ablesen, manchmal am Ventil drehen, bei zu viel Druck einmal wechseln.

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


## Neue Runde: alles vergessen.
func reset() -> void:
	room = -1
	valve = -1
	wait = 0.0
	_decided = false


## Laufrichtung (Welt, x/z). seconds_left: bis die Luken zugehen.
func think(pos: Vector3, delta: float, game: Object, seconds_left: float) -> Vector2:
	if room < 0:
		var here := Rules.room_at(pos)
		# Ab und zu bleibt er, wo er ist; sonst irgendein Raum
		_go(here if here >= 0 and rng.randf() < 0.3 else rng.randi_range(0, Rules.ROOMS.size() - 1))
		wait = BotLevel.reaction(rng.randf_range(0.3, 1.5))
	if wait > 0.0:
		wait -= delta
		return Vector2.ZERO
	if valve >= 0:
		if game.can_turn(room) and seconds_left > 0.3:
			var spot := Rules.valve_position(room, valve)
			return _walk(pos, spot - Vector3(signf(valve - room) * 0.7, 0, 0), 0.5)
		valve = -1
		_choose_after_reading(game, seconds_left)
		return Vector2.ZERO
	if not _decided and Rules.room_at(pos) == room and absf(pos.x - Rules.room_center(room).x) < Rules.ROOM_LENGTH / 2.0 - 1.0:
		var pressure: int = game.reading(room)
		if pressure < 0:
			return _walk(pos, point, 0.4) # Anzeige kommt gleich
		_decided = true
		wait = BotLevel.reaction(rng.randf_range(0.3, 0.8))
		if game.can_turn(room) and rng.randf() < Rules.BOT_VALVE_CHANCE and seconds_left > Rules.VALVE_TIME + 2.5:
			var near := Rules.neighbors(room)
			valve = near[rng.randi_range(0, near.size() - 1)]
			return Vector2.ZERO
		_choose_after_reading(game, seconds_left - wait)
	return _walk(pos, point, 0.4)


## Bleiben oder einmal wechseln, wenn die Zeit für den Weg reicht.
func _choose_after_reading(game: Object, seconds_left: float) -> void:
	var pressure: int = game.reading(room)
	if pressure < Rules.BOT_FLEE_FROM or rng.randf() > BotLevel.hit_chance(Rules.BOT_FLEE_CHANCE):
		return
	var better: Array[int] = []
	for i in Rules.ROOMS.size():
		var way := absf(Rules.room_center(i).x - Rules.room_center(room).x)
		if i != room and way / SPEED + 1.0 < seconds_left and game.seen(i) < pressure: # unbekannt = -1
			better.append(i)
	if not better.is_empty():
		_go(better[rng.randi_range(0, better.size() - 1)])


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
