extends RefCounted
## Testbot von Sand Run. Er denkt in Feldern und plant voraus: Für jeden der acht Nachbarn probiert er im Kopf ein paar
## Wege aus, die kein Feld zweimal betreten und keine Kehrtwende brauchen, und nimmt den mit dem längsten. Dabei läuft er
## gern geradeaus und hält Abstand zu anderen. Wird es eng, springt er auf ein größeres Stück. Eine Figur, ein Objekt.

const Field := preload("res://minigames/sand_run/sand_field.gd")
const BotLevel := preload("res://core/bot_level.gd")
const WAYS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0),
		Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]
## So viele Schritte plant er voraus (mittel) und so viele Wege probiert er je Nachbar.
const DEPTH := 14
const TRIES := 4

var wants_jump := false
var _field: Field
var _rng := RandomNumberGenerator.new()
var _heading := Vector2.ZERO
var _goal := -1
var _from := -1
var _jumping := false
var _room := 0 # so viele Schritte hat er noch vor sich


func _init(field: Field, random_seed: int) -> void:
	_field = field
	_rng.seed = random_seed


## Laufrichtung (Welt, x/z). others: Positionen der anderen, jump_ready: Sprung geladen.
func steer(pos: Vector3, on_floor: bool, others: Array[Vector3], jump_ready: bool) -> Vector2:
	wants_jump = false
	var layer := Field.layer_at(pos.y)
	if not on_floor or layer < 0:
		if not _jumping: # im Fallen schon das beste Stück der nächsten Ebene ansteuern
			_goal = _landing(pos)
			_from = -1
			if _goal >= 0:
				var to := _field.center(_goal) - pos
				return Vector2(to.x, to.z).limit_length(1.0)
		return _toward(pos)
	var cell := _field.index_at(pos.x, pos.z, layer)
	if cell < 0:
		return Vector2(-pos.x, -pos.z).normalized()
	_jumping = false
	if cell == _from and _goal >= 0 and _field.state(_goal) == Field.State.SAND and _goal / _field.per_layer == layer:
		return _toward(pos)
	_from = cell
	_room = 0
	_goal = _choose(cell, pos, others)
	if jump_ready and _room < 5:
		var far := _jump_target(pos, layer)
		if far >= 0 and _region(far, 20) > _room + 3:
			_goal = far
			_jumping = true
			wants_jump = true
	return _toward(pos)


func _toward(pos: Vector3) -> Vector2:
	if _goal >= 0:
		var to := _field.center(_goal) - pos
		if Vector2(to.x, to.z).length() > 0.15:
			_heading = Vector2(to.x, to.z).normalized()
	return _heading


func _choose(cell: int, pos: Vector3, others: Array[Vector3]) -> int:
	var best := -1
	var best_score := -INF
	var depth := roundi(DEPTH / BotLevel.reaction(1.0))
	for way in WAYS:
		var next := _step(cell, way)
		if next < 0:
			continue
		var turn := _heading.dot(Vector2(way).normalized())
		var steps := _plan(cell, next, way, depth) if turn > -0.4 else 1 # eine Kehrtwende schafft er kaum
		_room = maxi(_room, steps)
		var score := steps + turn * 1.5 + _region(next, 60) * 0.06
		for side in WAYS: # an Löchern entlang: spart Sand für später
			score += 0.2 * float(_field.state(_field.neighbor(next, side.x, side.y)) == Field.State.GONE)
		var there := _field.center(next)
		for other in others:
			if absf(other.y - pos.y) < 2.0:
				score -= maxf(0.0, 3.0 - there.distance_to(other)) * 0.8
		score += _rng.randf() * BotLevel.aim_error(1.0)
		if score > best_score:
			best_score = score
			best = next
	return best


## Nachbarfeld in dieser Richtung, wenn er dorthin laufen kann, sonst -1.
func _step(cell: int, way: Vector2i) -> int:
	var next := _field.neighbor(cell, way.x, way.y)
	if _field.state(next) != Field.State.SAND:
		return -1
	if way.x != 0 and way.y != 0 and _open(cell, way.x, 0) + _open(cell, 0, way.y) == 0:
		return -1 # nur über eine Ecke verbunden
	return next


## Längster gefundener Weg ab next (höchstens depth Felder), ohne ein Feld zweimal und ohne scharfe Kehren.
func _plan(cell: int, next: int, way: Vector2i, depth: int) -> int:
	var longest := 1
	for i in TRIES:
		var used := { cell: true, next: true }
		var at := next
		var heading := Vector2(way).normalized()
		var steps := 1
		while steps < depth:
			var found := -1
			var found_way := Vector2.ZERO
			var top := -INF
			for option in WAYS:
				var straight := heading.dot(Vector2(option).normalized())
				if straight < -0.1:
					continue
				var to := _step(at, option)
				if to < 0 or used.has(to):
					continue
				var score := straight + _rng.randf() * 1.6
				if score > top:
					top = score
					found = to
					found_way = Vector2(option).normalized()
			if found < 0:
				break
			at = found
			heading = found_way
			used[at] = true
			steps += 1
		longest = maxi(longest, steps)
		if longest >= depth:
			break
	return longest


func _open(cell: int, dx: int, dz: int) -> int:
	return int(_field.state(_field.neighbor(cell, dx, dz)) <= Field.State.SINKING)


## Zusammenhängender Sand ab einem Feld, höchstens limit.
func _region(start: int, limit: int) -> int:
	if _field.state(start) != Field.State.SAND:
		return 0
	var seen := { start: true }
	var queue: Array[int] = [start]
	var at := 0
	while at < queue.size() and queue.size() < limit:
		var cell := queue[at]
		at += 1
		for k in [0, 2, 4, 6]:
			var next := _field.neighbor(cell, WAYS[k].x, WAYS[k].y)
			if not seen.has(next) and _field.state(next) == Field.State.SAND:
				seen[next] = true
				queue.append(next)
	return mini(queue.size(), limit)


## Feld in Sprungweite (gut 3 m) mit dem meisten Sand dahinter.
func _jump_target(pos: Vector3, layer: int) -> int:
	var best := -1
	var most := 0
	for k in 16:
		var way := Vector2.from_angle(TAU * k / 16.0)
		var cell := _field.index_at(pos.x + way.x * 3.0, pos.z + way.y * 3.0, layer)
		var room := _region(cell, 40) if cell >= 0 else 0
		if room + int(way.dot(_heading) > 0.5) * 4 > most and room > 0: # aus dem Lauf heraus fliegt man weiter
			most = room + int(way.dot(_heading) > 0.5) * 4
			best = cell
	return best


func _landing(pos: Vector3) -> int:
	var layer := Field.layer_below(pos.y)
	if layer >= Field.LAYERS:
		return -1
	if _goal >= 0 and _goal / _field.per_layer == layer and _field.state(_goal) == Field.State.SAND:
		return _goal
	var best := -1
	var most := 0
	for k in 9:
		var way := Vector2.from_angle(TAU * k / 8.0) * (2.2 if k < 8 else 0.0)
		var cell := _field.index_at(pos.x + way.x, pos.z + way.y, layer)
		var room := _region(cell, 40) if cell >= 0 else 0
		if room > 0 and Vector2(pos.x + way.x, pos.z + way.y).length() < _field.radius(layer) - 3.0:
			room += 20 # nicht am Rand landen, dort schießt er sonst hinaus
		if room > most:
			most = room
			best = cell
	return best
