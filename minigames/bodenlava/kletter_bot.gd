extends RefCounted
## Testbot der Bodenlava. Er kennt den Bauplan, sucht sich auf jedem Block kurz einen erreichbaren der nächsten Ebene
## aus, läuft los, springt an der Kante und lenkt in der Luft auf den Zielblock. Einem Geysir läuft er nach, wenn er
## zurückliegt, und mit einem Verfolger unter sich stampft er manchmal. Eine Figur, ein Objekt.

const Plan := preload("res://minigames/bodenlava/krater_plan.gd")
const BotLevel := preload("res://core/bot_level.gd")
const SPEED := 6.5
const GRAVITY := 24.0

var wants_jump := false
var wants_stomp := false
## Bedenkzeit je Block in Sekunden (mittel), kleinster und größter Wert
var think := Vector2(0.15, 0.8)
var _plan: Plan
var _rng := RandomNumberGenerator.new()
var _block := -1 # hier steht er (oder stand zuletzt)
var _goal := -1
var _wait := 0.0
var _offset := Vector2.ZERO # Zielfehler
var _on_block := 0.0
var _banned := -1 # dorthin kam er gerade nicht, z. B. weil dort ein Block über dem Kopf hängt


func _init(plan: Plan, random_seed: int) -> void:
	_plan = plan
	_rng.seed = random_seed


## Laufrichtung (Welt, x/z). broken: func(Block) -> bool, ist er weg oder bricht er gerade?
## geyser: Block eines angekündigten Geysirs oder -1. chased: Ist ein Gegner dicht unter ihm?
func steer(pos: Vector3, velocity: Vector3, on_floor: bool, clock: float, delta: float, broken: Callable, geyser: int, chased: bool) -> Vector2:
	wants_jump = false
	wants_stomp = false
	if not on_floor:
		return _fly(pos, velocity, clock)
	var here := _plan.under(pos, clock)
	if here < 0 and pos.y > 0.6: # Kante oder gerade weggebrochen: einfach weiter zum Ziel
		here = _block
	if here != _block or here < 0 and _goal < 0:
		_block = here
		_goal = -1
		_on_block = 0.0
		_wait = BotLevel.reaction(_rng.randf_range(think.x, think.y))
	_on_block += delta
	_wait -= delta
	if here >= 0 and here == geyser:
		return _toward(pos, _plan.top(here, clock)) # draufbleiben und warten
	if _goal >= 0 and broken.call(_goal) or _on_block > 2.2:
		_banned = _goal if _on_block > 2.2 else -1
		_goal = -1
		_on_block = 0.0
	if _goal < 0:
		_goal = _choose(pos, here, clock, broken, geyser)
		var error := BotLevel.aim_error(0.35)
		_offset = Vector2(_rng.randf_range(-error, error), _rng.randf_range(-error, error))
	if _wait > 0.0 and here >= 0 and not broken.call(here):
		return _toward(pos, _plan.top(here, clock))
	if _goal < 0:
		return _toward(pos, _plan.top(here, clock)) if here >= 0 else Vector2(-pos.x, -pos.z).limit_length(1.0)
	var target := _plan.top(_goal, clock + 0.5)
	var way := Vector2(target.x - pos.x, target.z - pos.z)
	var distance := _edge_distance(pos, target, _goal)
	var speed := Vector2(velocity.x, velocity.z).dot(way.normalized())
	if here < 0: # vom Boden: kurz vor der Kante
		wants_jump = distance < 1.1 and distance > 0.05
		return way.normalized() if distance > 0.05 else -way.normalized() # steht er darunter, erst heraus
	var room := _room_ahead(pos, way.normalized(), here, clock)
	if room < 0.25 or distance < 0.9 or distance < 2.0 and speed > 5.5:
		wants_jump = true
		wants_stomp = chased and _rng.randf() < 0.35
	return way.normalized()


## In der Luft: so lenken, dass er zur Landung über dem Ziel ist
func _fly(pos: Vector3, velocity: Vector3, clock: float) -> Vector2:
	if _goal < 0:
		return Vector2.ZERO
	var height := _plan.top(_goal, clock).y
	var under := velocity.y * velocity.y + 2.0 * GRAVITY * (pos.y - height)
	var left := maxf((velocity.y + sqrt(maxf(under, 0.0))) / GRAVITY, 0.05)
	var target := _plan.top(_goal, clock + left)
	var size: Vector2 = _plan.blocks[_goal]["size"]
	# nächster bequemer Punkt auf dem Block, nicht unbedingt die Mitte
	var inset := size / 2.0 - Vector2(0.45, 0.45)
	var spot := Vector2(clampf(pos.x + velocity.x * left, target.x - inset.x, target.x + inset.x),
			clampf(pos.z + velocity.z * left, target.z - inset.y, target.z + inset.y)) + _offset
	return ((spot - Vector2(pos.x, pos.z)) / left / SPEED).limit_length(1.0)


func _choose(pos: Vector3, here: int, clock: float, broken: Callable, geyser: int) -> int:
	var options: PackedInt32Array = _plan.levels[1] if here < 0 else _plan.next[here]
	if here >= 0 and geyser >= 0 and geyser != here and _plan.blocks[geyser]["level"] - _plan.blocks[here]["level"] in [0, 1] \
			and _edge_distance(pos, _plan.top(geyser, clock), geyser) < 2.6:
		return geyser
	var best := -1
	var best_score := -INF
	for index in options:
		if broken.call(index) or index == _banned and options.size() > 1:
			continue
		var score := _rng.randf() * 1.5 - _edge_distance(pos, _plan.top(index, clock), index) * (1.0 if here >= 0 else 0.6)
		score += float(_plan.blocks[index]["kind"] == "static") * 0.6 + mini(_plan.next[index].size(), 3) * 0.4
		if score > best_score:
			best_score = score
			best = index
	if best < 0 and here >= 0: # kein Weg nach oben: auf derselben Ebene ausweichen
		for index in _plan.levels[_plan.blocks[here]["level"]]:
			if index != here and not broken.call(index) and _edge_distance(pos, _plan.top(index, clock), index) < 3.2:
				return index
	return best


func _toward(pos: Vector3, target: Vector3) -> Vector2:
	var way := Vector2(target.x - pos.x, target.z - pos.z)
	return (way * 1.5).limit_length(0.6) if way.length() > 0.25 else Vector2.ZERO


func _edge_distance(pos: Vector3, target: Vector3, index: int) -> float:
	var size: Vector2 = _plan.blocks[index]["size"]
	return Vector2(maxf(0.0, absf(target.x - pos.x) - size.x / 2.0), maxf(0.0, absf(target.z - pos.z) - size.y / 2.0)).length()


## So weit ist es in Laufrichtung noch bis zur eigenen Kante
func _room_ahead(pos: Vector3, way: Vector2, here: int, clock: float) -> float:
	var middle := _plan.top(here, clock)
	var size: Vector2 = _plan.blocks[here]["size"]
	var room := INF
	if absf(way.x) > 0.01:
		room = minf(room, (size.x / 2.0 - (pos.x - middle.x) * signf(way.x)) / absf(way.x))
	if absf(way.y) > 0.01:
		room = minf(room, (size.y / 2.0 - (pos.z - middle.z) * signf(way.y)) / absf(way.y))
	return room
