extends RefCounted
## Strecke für „Sniper vs Runner“: Die Runner laufen gut 140 m von links (-X) nach rechts (+X),
## der Turm der Sniper steht in der Mitte davor (bei -Z). Markt, Güterbahnhof, Baustelle, dann
## der Rohbau mit den Gewehren. Einzelteile baut course_props.gd.
##
## Drei Wege: FRONT (näher am Turm, breite Deckungen, größere Lücken, dafür helfen fahrende
## Deckung und Hubwände), BACK (kürzere Lücken, Zickzack) und je Abschnitt eine Sprungstrecke
## (JUMPS) hinter einer hohen Wand: fast überall sicher, aber wer danebentritt, steckt im Schlamm.
##
## Alles Bewegliche ist nur eine Funktion der Zeit seit dem Start (update), also überall gleich.
## Ebene 1 = Level (stoppt Schüsse und Figuren), FENCE_LAYER = unsichtbare Zäune (nur Figuren).

const Props := preload("res://minigames/runner_sniper/course_props.gd")

const FENCE_LAYER := 8

const TOWER := Vector3(0, 8.0, -42.0) # Mitte der Plattform
const TOWER_HALF := Vector2(4.0, 2.0)
const FIELD := Rect2(-84, -1, 167, 22.2) # x/z, Bereich der Runner
const MAX_HEIGHT := 9.0

const MARKET_END_X := -27.0
const YARD_END_X := 18.0
const SITE_END_X := 56.0

## Rohbau = Ziel: Mitte; er ist zum Turm gedreht (lokal +Z = Vorderseite, +X = Seite der Eingänge).
const GOAL := Vector3(71, 0, 10)
const GOAL_HALF := Vector2(6.5, 4.5)
const GOAL_HEIGHT := 3.2
## Eingänge in der Seitenwand: von/bis (lokales z)
const DOORS: Array = [[-3.7, -1.5], [1.0, 3.2]]
## Schießscharten vorn: Mitte (lokales x), Breite, Unter- und Oberkante. Augenhöhe stehend 1,6 m,
## geduckt 1,15 m: Geduckt ist man hinter der Brüstung sicher.
const SLITS: Array[float] = [-4.5, -1.5, 1.5, 4.5]
const SLIT_WIDTH := 0.8
const SLIT_BOTTOM := 1.3
const SLIT_TOP := 1.85

## Deckungen: [x, z, Breite, Höhe, Bauart]
const FRONT: Array = [
	[-64.0, 3.5, 4.2, 2.4, "stall"], [-55.5, 4.0, 4.0, 2.5, "hay"], [-47.0, 3.2, 4.4, 2.4, "barrels"],
	[-38.5, 4.0, 4.2, 2.4, "stall"], [-30.0, 3.5, 4.2, 2.4, "jars"],
	[-21.5, 4.0, 4.6, 2.6, "container"], [-13.0, 3.2, 4.0, 2.4, "tires"], [-4.0, 4.0, 4.4, 2.4, "crates"],
	[5.0, 3.5, 4.2, 2.4, "drums"], [13.5, 4.0, 4.6, 2.6, "container"],
	[22.0, 3.5, 4.2, 2.4, "wall"], [30.5, 4.0, 4.4, 2.5, "digger"], [39.0, 3.2, 4.4, 2.5, "pipes"],
	[47.0, 4.0, 4.2, 2.5, "tarp"], [54.5, 5.0, 4.2, 2.4, "bricks"], [59.5, 10.0, 4.0, 2.5, "wall"],
]
const BACK: Array = [
	[-66.0, 13.2, 4.3, 2.5, "jars"], [-59.0, 10.4, 4.3, 2.5, "stall"], [-52.0, 13.2, 4.3, 2.5, "crates"],
	[-45.0, 10.4, 4.3, 2.5, "hay"], [-38.0, 13.2, 4.3, 2.5, "barrels"], [-31.0, 10.4, 4.3, 2.5, "stall"],
	[-24.0, 13.2, 4.3, 2.5, "crates"], [-17.0, 10.4, 4.3, 2.6, "container"], [-10.0, 13.2, 4.3, 2.5, "drums"],
	[-2.5, 10.4, 4.3, 2.5, "tires"], [5.0, 13.2, 4.3, 2.6, "container"], [12.0, 10.4, 4.3, 2.5, "crates"],
	[19.0, 13.2, 4.3, 2.5, "bricks"], [26.0, 10.4, 4.3, 2.5, "pipes"], [33.0, 13.2, 4.3, 2.5, "wall"],
	[40.0, 10.4, 4.3, 2.5, "tarp"], [46.5, 13.2, 4.3, 2.5, "bricks"], [52.5, 11.0, 4.3, 2.5, "wall"],
]
## Niedrige Deckung zwischen den Wegen (zum Ducken): x, Breite (z immer LOW_Z)
const LOW: Array = [[-60.0, 2.4], [-43.0, 2.6], [-34.0, 2.4], [-18.0, 2.4], [1.0, 2.6], [9.0, 2.4],
		[26.0, 2.6], [43.0, 2.4], [50.0, 2.4]]
const LOW_Z := 7.0
## Hürden quer über die Wege: x, z, Länge
const HURDLES: Array = [[-51.0, 5.2, 3.0], [-26.0, 5.4, 3.0], [0.5, 5.4, 2.8], [26.5, 5.4, 2.8], [43.0, 5.4, 2.8],
		[-48.6, 13.2, 2.6], [1.4, 12.4, 2.6], [36.4, 12.6, 2.6]]

## Sprungstrecken: Anfang (x), Plattformen [dx, z, Breite, Oberkante, Bewegung]. Bewegung: "" fest,
## "x" fährt seitlich, "y" fährt hoch und runter.
const JUMPS: Array = [
	[-61.0, [[0.0, 19.0, 2.0, 0.7, ""], [3.8, 18.2, 1.5, 1.2, ""], [7.6, 19.4, 1.4, 1.7, ""], [11.8, 19.0, 2.0, 1.7, "x"],
			[16.0, 18.4, 1.4, 1.9, ""], [19.6, 19.4, 1.3, 1.5, ""], [23.2, 18.8, 2.0, 0.9, ""]]],
	[-18.0, [[0.0, 18.8, 2.0, 0.8, ""], [3.8, 19.2, 1.5, 1.6, ""], [7.8, 19.0, 2.0, 1.5, "y"], [11.8, 18.6, 1.4, 1.9, ""],
			[16.0, 19.0, 2.0, 1.9, "x"], [20.2, 19.2, 1.4, 1.7, ""], [23.8, 18.8, 2.0, 0.8, ""]]],
	[25.0, [[0.0, 19.2, 1.8, 0.8, ""], [3.6, 18.4, 1.2, 1.5, ""], [7.0, 19.4, 1.2, 1.9, ""], [11.0, 19.0, 1.9, 1.8, "x"],
			[15.0, 18.4, 1.2, 1.9, ""], [18.8, 19.0, 1.9, 1.5, "y"], [22.4, 19.0, 1.8, 0.8, ""]]],
]
const JUMP_LENGTHS: Array[float] = [23.2, 23.8, 22.4]
const JUMP_WALL_Z := 16.6
const JUMP_WALL_HEIGHT := 4.8
## Lücken in der Wand (dx): hier ist man im Sprung kurz zu sehen
const JUMP_GAPS: Array[float] = [5.6, 14.0]
const JUMP_GAP_WIDTH := 1.3
## Tempo im Schlamm unter den Sprungstrecken
const MUD_SPEED := 0.4

## Fahrende Deckung vor der Strecke: [von x, bis x, Tempo, Art]
const SHUTTLES: Array = [[-62.0, -36.0, 3.2, "hay"], [-22.0, 12.0, 4.2, "train"], [22.0, 52.0, 3.4, "load"]]
const SHUTTLE_Z := -5.0
const SHUTTLE_PAUSE := 1.5
## Hubwände vor dem vorderen Weg: fahren aus dem Boden und wieder hinein
const LIFT_WALLS: Array[float] = [-51.2, -34.2, -8.5, 17.8, 35.0]
const LIFT_PERIOD := 7.0
## Drehende Werbetafeln zwischen den Wegen: [x, Umdrehung in s]
const TURNING_BOARDS: Array = [[-51.5, 9.0], [-9.0, 7.0], [17.0, 9.0], [34.5, 7.0]]

## Material der Scheinwerfer am Rohbau (Stärke setzt runner_sniper.gd)
var glare_material: StandardMaterial3D
## Bewegliche Teile: { body, move (Callable: Zeit -> Transform3D) }
var movers: Array[Dictionary] = []
## Kollisionskörper davon (der Server lässt sie bei der Wandprüfung aus, siehe _free_way)
var mover_rids: Array[RID] = []

var _parent: Node3D
var _p: Props


func build(parent: Node3D) -> void:
	_parent = parent
	_p = Props.new(parent)
	_build_ground()
	_build_tower()
	_build_start()
	for c: Array in FRONT + BACK:
		_p.at(Vector3(c[0], 0, c[1]), _towards_tower(c[0], c[1]))
		_p.cover(c[4], c[2], c[3])
	for c: Array in LOW:
		_p.at(Vector3(c[0], 0, LOW_Z), _towards_tower(c[0], LOW_Z))
		_p.low_cover(zone_of(c[0]), c[1])
	for h: Array in HURDLES:
		_p.at(Vector3(h[0], 0, h[1]))
		_p.hurdle(zone_of(h[0]), h[2])
	for i in JUMPS.size():
		_build_jump(i)
	_build_goal()
	_build_shuttles()
	_build_lift_walls()
	_build_boards()
	_build_clutter()
	_build_scenery()
	_p.at(Vector3.ZERO)
	var mid := FIELD.get_center()
	_p.fence(Vector3(mid.x, 0, FIELD.position.y), Vector3(FIELD.size.x, 12, 0.4), FENCE_LAYER)
	_p.fence(Vector3(mid.x, 0, FIELD.end.y), Vector3(FIELD.size.x, 12, 0.4), FENCE_LAYER)
	_p.fence(Vector3(FIELD.position.x, 0, mid.y), Vector3(0.4, 12, FIELD.size.y), FENCE_LAYER)
	_p.fence(Vector3(FIELD.end.x, 0, mid.y), Vector3(0.4, 12, FIELD.size.y), FENCE_LAYER)
	_p.commit()
	update(0.0)


## Alles Bewegliche an seinen Platz t Sekunden nach dem Start (im Physik-Schritt aufrufen).
func update(t: float) -> void:
	for mover in movers:
		(mover["body"] as Node3D).transform = (mover["move"] as Callable).call(maxf(t, 0.0))


# --- Abfragen ----------------------------------------------------------------------

## 0 = Markt, 1 = Güterbahnhof, 2 = Baustelle
static func zone_of(x: float) -> int:
	return 0 if x < MARKET_END_X else (1 if x < YARD_END_X else 2)


## Startplätze hinter der Mauer, vom Turm aus nicht zu sehen.
static func runner_spawn(index: int) -> Vector3:
	return Vector3(-78.6 if index % 2 == 0 else -80.4, 0.05, 8.0 + floorf(index / 2.0) * 1.2)


static func sniper_spawn(index: int, count: int) -> Vector3:
	return TOWER + Vector3((index - (count - 1) / 2.0) * (4.0 if count <= 2 else 2.8), 0.05, 0.6)


## Sicherer Platz hinter einer Deckung.
static func hide_point(cover: Array) -> Vector3:
	var pos := Vector3(cover[0], 0.05, cover[1])
	return pos + _away(pos) * 1.5


## Um das hintere Ende einer Deckung herum (dort kommt man vorbei).
static func corner_point(cover: Array) -> Vector3:
	var pos := Vector3(cover[0], 0.05, cover[1])
	var away := _away(pos)
	var side := Vector3(-away.z, 0, away.x)
	if side.z < 0.0:
		side = -side
	return pos * Vector3(1, 0, 1) + side * (float(cover[2]) / 2.0 + 0.75) + away * 0.9


static func _away(pos: Vector3) -> Vector3:
	return (pos - Vector3(TOWER.x, pos.y, TOWER.z)).normalized()


## Wegpunkte für Testbots. way: 0 = vorn, 1 = hinten, 2 = hinten und über die Sprungstrecken.
## Höhe 0 = durchlaufen, 0,05 = sicherer Platz (dort darf man warten), höher = Plattform (hinspringen).
static func route(way: int) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var start_z := 1.6 if way == 0 else 18.8
	result.append(Vector3(-79.4, 0, start_z))
	result.append(Vector3(-71.0, 0, start_z))
	var covers: Array = FRONT if way == 0 else BACK
	for c: Array in covers:
		if way == 2 and _jump_at(c[0]) >= 0:
			continue
		if way == 2:
			for i in JUMPS.size(): # Strecke einfügen, sobald man an ihr vorbei wäre
				if c[0] > JUMPS[i][0] and not result.has(jump_point(i, 0)):
					_append_jump(result, i)
		if c[0] < -8.0:
			result.append(hide_point(c))
			result.append(corner_point(c))
		elif c[0] > 8.0:
			result.append(corner_point(c))
			result.append(hide_point(c))
		else:
			result.append(hide_point(c))
	result.append(goal_to_world(Vector3(11.6, 0, 3.2)))
	result.append(goal_to_world(Vector3(8.2, 0, 2.1)))
	result.append(goal_to_world(Vector3(4.5, 0, 2.1)))
	return result


static func _jump_at(x: float) -> int:
	for i in JUMPS.size():
		if x > float(JUMPS[i][0]) - 6.0 and x < float(JUMPS[i][0]) + JUMP_LENGTHS[i] + 2.0:
			return i
	return -1


static func _append_jump(result: Array[Vector3], i: int) -> void:
	result.append(Vector3(float(JUMPS[i][0]) - 6.0, 0, 18.8))
	for k in (JUMPS[i][1] as Array).size():
		result.append(jump_point(i, k))
	result.append(Vector3(float(JUMPS[i][0]) + JUMP_LENGTHS[i] + 4.6, 0, 18.2))


## Oberkante einer Plattform (Mitte, bei beweglichen die Ruhelage).
static func jump_point(i: int, k: int) -> Vector3:
	var j: Array = JUMPS[i][1][k]
	return Vector3(float(JUMPS[i][0]) + float(j[0]), j[3], j[1])


static func jump_motion(i: int, k: int, t: float) -> Vector3:
	var kind: String = JUMPS[i][1][k][4]
	var swing := sin(TAU * t / (4.6 if kind == "x" else 4.0) + i * 1.3)
	match kind:
		"x":
			return Vector3(swing * 1.1, 0, 0)
		"y":
			return Vector3(0, swing * 0.45, 0)
	return Vector3.ZERO


static func in_mud(pos: Vector3) -> bool:
	if pos.y > 0.3 or pos.z < JUMP_WALL_Z:
		return false
	for i in JUMPS.size():
		if pos.x > float(JUMPS[i][0]) + 1.0 and pos.x < float(JUMPS[i][0]) + JUMP_LENGTHS[i] - 1.0:
			return true
	return false


static func _goal_frame() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _towards_tower(GOAL.x, GOAL.z)), GOAL)


static func goal_to_world(local: Vector3) -> Vector3:
	return _goal_frame() * local


static func in_goal(pos: Vector3) -> bool:
	var local := _goal_frame().affine_inverse() * pos
	return absf(local.x) < GOAL_HALF.x - 0.2 and absf(local.z) < GOAL_HALF.y - 0.2 and pos.y < GOAL_HEIGHT - 0.2


## Mitte der Schießscharten (Blendlicht).
static func slit_center() -> Vector3:
	return goal_to_world(Vector3(0, (SLIT_BOTTOM + SLIT_TOP) / 2.0, GOAL_HALF.y))


static func on_tower(pos: Vector3) -> bool:
	return absf(pos.x - TOWER.x) < TOWER_HALF.x + 0.6 and absf(pos.z - TOWER.z) < TOWER_HALF.y + 0.6 \
			and pos.y > TOWER.y - 1.0 and pos.y < TOWER.y + 4.0


static func shuttle_x(index: int, t: float) -> float:
	var s: Array = SHUTTLES[index]
	var travel := (float(s[1]) - float(s[0])) / float(s[2])
	var leg := travel + SHUTTLE_PAUSE
	var phase := fmod(t + index * 3.0, leg * 2.0)
	var k := clampf(phase / travel, 0.0, 1.0) if phase < leg else 1.0 - clampf((phase - leg) / travel, 0.0, 1.0)
	return lerpf(s[0], s[1], k)


static func _towards_tower(x: float, z: float) -> float:
	return atan2(TOWER.x - x, TOWER.z - z)


# --- Aufbau: fest --------------------------------------------------------------------

func _build_ground() -> void:
	_p.at(Vector3.ZERO)
	_p.box(Vector3(0, -0.5, -6), Vector3(260, 0.5, 130), Props.SAND)
	# Güterbahnhof auf Schotter, Baustelle auf Beton
	_p.box(Vector3((MARKET_END_X + YARD_END_X) / 2.0, 0, 8), Vector3(YARD_END_X - MARKET_END_X, 0.02, 30), Props.GRAVEL, false)
	_p.box(Vector3((YARD_END_X + 84) / 2.0, 0, 8), Vector3(84 - YARD_END_X, 0.02, 30), Props.CONCRETE, false)
	# Linien an den Abschnittsgrenzen
	for x: float in [MARKET_END_X, YARD_END_X, SITE_END_X]:
		for i in 11:
			_p.box(Vector3(x, 0.02, i * 2.0), Vector3(0.5, 0.02, 1.0), Props.YELLOW, false)
	# Pflaster auf dem Markt
	for i in 70:
		_p.box(Vector3(_p.rng.randf_range(-76, -28), 0, _p.rng.randf_range(0, 16)),
				Vector3(_p.rng.randf_range(0.5, 1.3), 0.025, _p.rng.randf_range(0.5, 1.3)), Props.PLASTER, false)


func _build_tower() -> void:
	_p.at(Vector3(TOWER.x, 0, TOWER.z))
	var top := TOWER.y
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_p.box(Vector3(sx * 3.6, 0, sz * 1.6), Vector3(0.5, top - 0.3, 0.5), Props.WOOD)
			_p.box(Vector3(sx * 3.6, 0, sz * 1.6), Vector3(1.0, 0.4, 1.0), Props.CONCRETE)
		for level in 2: # Kreuzstreben
			_p.box(Vector3(0, 1.8 + level * 3.2, sx * 1.6), Vector3(7.6, 0.18, 0.18), Props.PLANK, false, Vector3(0, 0, 0.38))
			_p.box(Vector3(0, 1.8 + level * 3.2, sx * 1.6), Vector3(7.6, 0.18, 0.18), Props.PLANK, false, Vector3(0, 0, -0.38))
	for i in 18: # Leiter
		_p.box(Vector3(-1.6, i * 0.42, -2.3), Vector3(0.7, 0.07, 0.07), Props.PLANK, false)
	_p.box(Vector3(0, top - 0.3, 0), Vector3(8.4, 0.3, 4.4), Props.WOOD)
	# Brüstung (hält Schüsse auf; geduckt verschwindet man dahinter)
	for sz: float in [-1.0, 1.0]:
		_p.box(Vector3(0, top, sz * TOWER_HALF.y), Vector3(8.4, 1.0, 0.3), Props.WOOD)
		_p.box(Vector3(sz * TOWER_HALF.x, top, 0), Vector3(0.3, 1.0, 4.4), Props.WOOD)
		_p.fence(Vector3(sz * TOWER_HALF.x, top, 0), Vector3(0.3, 5, 4.4), FENCE_LAYER)
		_p.fence(Vector3(0, top, sz * TOWER_HALF.y), Vector3(8.4, 5, 0.3), FENCE_LAYER)
		_p.box(Vector3(sz * 3.9, top, -1.9), Vector3(0.25, 3.2, 0.25), Props.WOOD)
	for i in 12:
		_p.box(Vector3(-3.85 + i * 0.7, top - 0.1, 2.2), Vector3(0.6, 0.9, 0.08), Props.PLANK, false)
	# Schmales Dach hinten, gestreift, mit Fahne
	for i in 8:
		_p.box(Vector3(-3.8 + i * 1.08, top + 3.2, -1.4), Vector3(1.08, 0.2, 2.0), Props.RED if i % 2 == 0 else Props.WHITE)
	_p.cylinder(Vector3(3.9, top + 4.6, -1.9), 0.05, 2.8, Props.STEEL, false)
	_p.box(Vector3(4.6, top + 5.1, -1.9), Vector3(1.4, 0.8, 0.05), Props.RED, false)


func _build_start() -> void:
	# Mauer mit zwei Ausgängen: vorn (z 0 bis 3) und hinten (z 17 bis 21)
	_p.at(Vector3.ZERO)
	_p.box(Vector3(-73.5, 0, 10), Vector3(0.6, 4.4, 14), Props.PLASTER)
	_p.box(Vector3(-77.5, 0, -0.6), Vector3(12.5, 4.4, 0.5), Props.PLASTER)
	for i in 8:
		_p.box(Vector3(-73.5, 4.4, 3.5 + i * 1.85), Vector3(0.7, 0.5, 0.9), Props.BRICK, false)
	for i in 7:
		_p.box(Vector3(-83 + i * 1.85, 4.4, -0.6), Vector3(0.9, 0.5, 0.6), Props.BRICK, false)
	# Zielflagge am Ausgang, Bänke und Kisten im Startbereich
	for z: float in [3.3, 17.0]:
		_p.cylinder(Vector3(-73.5, 3.0, z), 0.1, 6.0, Props.WOOD, false)
		_p.box(Vector3(-74.2, 5.2, z), Vector3(1.3, 0.8, 0.05), Props.GREEN, false)
	_p.box(Vector3(-82.6, 0, 10), Vector3(0.6, 0.5, 6), Props.PLANK)
	_p.crate(Vector3(-82.4, 0, 16), Vector3(0.9, 0.9, 0.9), 0.2)
	_p.crate(Vector3(-82.5, 0.9, 16), Vector3(0.6, 0.6, 0.6), 0.7)


## Sprungstrecke: Schlammbecken, feste Plattformen, hohe Wand zum Turm hin mit zwei Lücken.
func _build_jump(i: int) -> void:
	var x0 := float(JUMPS[i][0])
	var length := JUMP_LENGTHS[i]
	_p.at(Vector3(x0, 0, 0))
	_p.box(Vector3(length / 2.0, 0, 18.9), Vector3(length - 1.8, 0.04, 4.4), Props.MUD, false)
	for k in 26:
		_p.cylinder(Vector3(_p.rng.randf_range(1.5, length - 1.5), 0.05, _p.rng.randf_range(17.0, 20.8)),
				_p.rng.randf_range(0.1, 0.35), 0.04, Props.WOOD, false)
	var platforms: Array = JUMPS[i][1]
	for k in platforms.size():
		var j: Array = platforms[k]
		if j[4] != "":
			_build_jump_mover(i, k)
			continue
		var pos := Vector3(j[0], 0, j[1])
		var w: float = j[2]
		var top: float = j[3]
		match i:
			0: # Fass mit Brett
				_p.cylinder(pos + Vector3(0, top / 2.0 - 0.05, 0), w * 0.42, top - 0.1, Props.WOOD)
				_p.cylinder(pos + Vector3(0, top * 0.5, 0), w * 0.42 + 0.03, 0.08, Props.STEEL, false)
				_p.box(pos + Vector3(0, top - 0.1, 0), Vector3(w, 0.1, w), Props.PLANK)
			1: # Kistenstapel
				_p.crate(pos, Vector3(w, top * 0.6, w))
				_p.crate(pos + Vector3(0, top * 0.6, 0), Vector3(w * 0.94, top * 0.4, w * 0.94), 0.08)
			2: # Betonpfeiler
				_p.box(pos, Vector3(w * 0.7, top - 0.15, w * 0.7), Props.CONCRETE)
				_p.box(pos + Vector3(0, top - 0.15, 0), Vector3(w, 0.15, w), Props.YELLOW)
	_build_jump_wall(i, length)


func _build_jump_wall(i: int, length: float) -> void:
	var edges: Array[float] = [-4.8]
	for gap in JUMP_GAPS:
		edges.append(gap - JUMP_GAP_WIDTH / 2.0)
		edges.append(gap + JUMP_GAP_WIDTH / 2.0)
	edges.append(length + 3.6)
	var h := JUMP_WALL_HEIGHT
	for e in range(0, edges.size(), 2):
		var w := edges[e + 1] - edges[e]
		var mid := Vector3((edges[e] + edges[e + 1]) / 2.0, 0, JUMP_WALL_Z)
		match i:
			0: # Häuserzeile mit Fenstern und Läden
				_p.box(mid, Vector3(w, h, 0.4), Props.PLASTER)
				_p.box(mid + Vector3(0, h, 0), Vector3(w + 0.3, 0.25, 0.9), Props.BRICK, false)
				for k in floori(w / 2.4):
					var at := mid + Vector3(-w / 2.0 + 1.3 + k * 2.4, 2.4, -0.22)
					_p.box(at, Vector3(0.8, 1.2, 0.06), Props.DARK, false)
					for s: float in [-0.6, 0.6]:
						_p.box(at + Vector3(s, 0, -0.03), Vector3(0.36, 1.25, 0.06), Props.BRIGHT[(k + e) % 4], false)
					_p.box(at + Vector3(0, -0.2, -0.1), Vector3(1.1, 0.2, 0.25), Props.LEAF, false)
			1: # zwei Container übereinander
				for level in 2:
					var color: Color = [Props.RED, Props.BLUE, Props.GREEN, Props.ORANGE][(e + level * 3) % 4]
					_p.box(mid + Vector3(0, level * h / 2.0, 0), Vector3(w, h / 2.0, 0.6), color)
					_p.box(mid + Vector3(0, level * h / 2.0, 0), Vector3(w + 0.02, 0.12, 0.7), Props.STEEL, false)
					for k in floori(w / 0.5):
						for s: float in [-0.32, 0.32]:
							_p.box(mid + Vector3(-w / 2.0 + 0.25 + k * 0.5, level * h / 2.0 + 0.2, s), Vector3(0.18, h / 2.0 - 0.3, 0.06), color, false)
			2: # Mauerwerk im Gerüst
				_p.box(mid, Vector3(w, h * 0.6, 0.4), Props.BRICK)
				_p.box(mid + Vector3(0, h * 0.6, 0), Vector3(w, h * 0.4, 0.2), Props.BRIGHT[(e / 2 + 1) % 4])
				for k in floori(w / 1.8) + 1:
					_p.cylinder(mid + Vector3(-w / 2.0 + k * 1.8, h / 2.0, -0.6), 0.05, h + 0.6, Props.STEEL, false)
				for y: float in [1.6, 3.2]:
					_p.box(mid + Vector3(0, y, -0.45), Vector3(w, 0.07, 0.5), Props.PLANK, false)


## Rohbau, zum Turm gedreht: vorn schmale Schießscharten (geduckt ist man hinter der Brüstung
## sicher), die Eingänge liegen in der Seitenwand, davor steht eine Schutzwand. Über den Scharten
## hängen Scheinwerfer, die den Sniper blenden, solange ein Runner bewaffnet ist.
func _build_goal() -> void:
	_p.frame = _goal_frame()
	var h := GOAL_HEIGHT
	var hx := GOAL_HALF.x
	var hz := GOAL_HALF.y
	_p.box(Vector3(0, 0, hz), Vector3(hx * 2.0, SLIT_BOTTOM, 0.4), Props.CONCRETE) # Brüstung
	_p.box(Vector3(0, SLIT_TOP, hz), Vector3(hx * 2.0, h - SLIT_TOP, 0.4), Props.CONCRETE) # Sturz
	var edges: Array[float] = [-hx]
	for x: float in SLITS:
		edges.append(x - SLIT_WIDTH / 2.0)
		edges.append(x + SLIT_WIDTH / 2.0)
	edges.append(hx)
	for i in range(0, edges.size(), 2):
		_p.box(Vector3((edges[i] + edges[i + 1]) / 2.0, SLIT_BOTTOM, hz), Vector3(edges[i + 1] - edges[i], SLIT_TOP - SLIT_BOTTOM, 0.4), Props.CONCRETE)
	_p.box(Vector3(-hx, 0, 0), Vector3(0.4, h, hz * 2.0), Props.CONCRETE)
	_p.box(Vector3(0, 0, -hz), Vector3(hx * 2.0, h, 0.4), Props.CONCRETE)
	var z := -hz
	for door: Array in DOORS + [[hz, hz]]:
		_p.box(Vector3(hx, 0, (z + float(door[0])) / 2.0), Vector3(0.4, h, float(door[0]) - z), Props.CONCRETE)
		z = door[1]
	for door: Array in DOORS:
		var mid := (float(door[0]) + float(door[1])) / 2.0
		_p.box(Vector3(hx, 2.5, mid), Vector3(0.4, h - 2.5, float(door[1]) - float(door[0])), Props.YELLOW)
		_p.box(Vector3(hx + 0.6, 0.03, mid), Vector3(1.4, 0.03, 1.8), Props.YELLOW, false)
	_p.box(Vector3(0, h, 0), Vector3(hx * 2.0 + 0.4, 0.3, hz * 2.0 + 0.4), Props.YELLOW)
	# Obergeschoss im Bau: Stützen, Bewehrung, Ziegel
	for x: float in [-5.5, -1.8, 1.8, 5.5]:
		for sz: float in [-1.0, 1.0]:
			_p.box(Vector3(x, h + 0.3, sz * 3.8), Vector3(0.4, 2.2, 0.4), Props.CONCRETE, false)
			for k in 3:
				_p.cylinder(Vector3(x - 0.12 + k * 0.12, h + 2.8, sz * 3.8), 0.02, 0.7, Props.BRICK, false)
	_p.box(Vector3(3.5, h + 0.3, 3.9), Vector3(3.2, 1.0, 0.3), Props.BRICK, false)
	# Schutzwand vor den Eingängen
	_p.box(Vector3(hx + 2.2, 0, hz), Vector3(4.0, h, 0.4), Props.CONCRETE)
	_p.box(Vector3(hx + 2.2, h, hz), Vector3(4.0, 0.2, 0.45), Props.YELLOW)
	# Innen: Kisten, Munition, Sandsäcke unter den Scharten
	_p.crate(Vector3(-5.6, 0, -3.5), Vector3(1.0, 1.0, 1.0), 0.1)
	_p.crate(Vector3(-5.7, 1.0, -3.5), Vector3(0.6, 0.6, 0.6), 0.5)
	_p.box(Vector3(-4.4, 0, -3.7), Vector3(0.8, 0.45, 0.5), Props.GREEN)
	for x: float in SLITS:
		_p.sandbags(Vector3(x, 0, hz + 0.45), 3, 4)
		_p.sandbags(Vector3(x, 0, hz - 0.45), 2, 2)
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.albedo_color = Color(1.0, 0.95, 0.8)
	lamp_mat.emission_enabled = true # schon beim Laden an, später ändert sich nur die Stärke
	lamp_mat.emission = Color(1.0, 0.92, 0.7)
	lamp_mat.emission_energy_multiplier = 0.0
	glare_material = lamp_mat
	for x: float in SLITS:
		_p.box(Vector3(x, SLIT_TOP + 0.3, hz + 0.4), Vector3(0.7, 0.5, 0.5), Props.DARK, false)
		var glass := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.2
		disc.bottom_radius = 0.2
		disc.height = 0.05
		glass.mesh = disc
		glass.material_override = lamp_mat
		glass.transform = _goal_frame() * Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(x, SLIT_TOP + 0.55, hz + 0.67))
		_parent.add_child(glass)


# --- Aufbau: beweglich -----------------------------------------------------------------

func _add_mover(move: Callable, solid := true) -> Node3D:
	var body: Node3D
	if solid:
		var animated := AnimatableBody3D.new()
		animated.sync_to_physics = false
		animated.collision_layer = 1
		animated.collision_mask = 0
		mover_rids.append(animated.get_rid())
		body = animated
	else:
		body = Node3D.new()
	body.transform = move.call(0.0)
	_parent.add_child(body)
	movers.append({ "body": body, "move": move })
	return body


func _build_jump_mover(i: int, k: int) -> void:
	var rest := jump_point(i, k)
	var w: float = JUMPS[i][1][k][2]
	var body := _add_mover(func(t: float) -> Transform3D:
		return Transform3D(Basis.IDENTITY, rest + jump_motion(i, k, t)))
	_p.attach_box(body, Vector3(0, -0.12, 0), Vector3(w, 0.24, w), Props.YELLOW)
	for s: float in [-1.0, 1.0]:
		_p.attach_box(body, Vector3(s * w * 0.35, -0.11, 0), Vector3(0.2, 0.26, w + 0.02), Props.DARK, false)
		# hängt an Seilen (Optik)
		_p.attach_box(body, Vector3(s * w * 0.45, 3.0, -w * 0.45), Vector3(0.05, 6.0, 0.05), Props.DARK, false)
		_p.attach_box(body, Vector3(s * w * 0.45, 3.0, w * 0.45), Vector3(0.05, 6.0, 0.05), Props.DARK, false)
	# Träger darüber
	_p.box(Vector3(float(JUMPS[i][1][k][0]), 7.2, rest.z), Vector3(5.0, 0.3, 0.3), Props.STEEL, false)
	for s: float in [-1.0, 1.0]:
		_p.box(Vector3(float(JUMPS[i][1][k][0]) + s * 2.4, 0, 21.4), Vector3(0.3, 7.4, 0.3), Props.STEEL, false)
		_p.box(Vector3(float(JUMPS[i][1][k][0]) + s * 2.4, 7.2, (rest.z + 21.4) / 2.0), Vector3(0.25, 0.25, 21.4 - rest.z), Props.STEEL, false)


func _build_shuttles() -> void:
	_p.at(Vector3.ZERO)
	for i in SHUTTLES.size():
		var s: Array = SHUTTLES[i]
		var body := _add_mover(func(t: float) -> Transform3D:
			return Transform3D(Basis.IDENTITY, Vector3(shuttle_x(i, t), 0, SHUTTLE_Z)))
		var mid := (float(s[0]) + float(s[1])) / 2.0
		var length := float(s[1]) - float(s[0]) + 10.0
		match s[3]:
			"hay": # Erntewagen
				_p.attach_box(body, Vector3(0, 0.75, 0), Vector3(8.0, 1.5, 2.4), Props.WOOD)
				_p.attach_box(body, Vector3(0, 2.2, 0), Vector3(7.6, 1.5, 2.2), Props.HAY)
				_p.attach_box(body, Vector3(0, 3.2, 0), Vector3(5.5, 0.6, 1.6), Props.HAY)
				for x: float in [-2.8, 2.8]:
					for side: float in [-1.25, 1.25]:
						_p.attach_box(body, Vector3(x, 0.55, side), Vector3(1.1, 1.1, 0.15), Props.PLANK, false)
			"train": # Lok und Container auf Schienen
				_p.attach_box(body, Vector3(-1.5, 2.0, 0), Vector3(7.0, 3.2, 2.6), Props.ORANGE)
				_p.attach_box(body, Vector3(0, 0.3, 0), Vector3(11.5, 0.5, 2.4), Props.DARK)
				_p.attach_box(body, Vector3(3.8, 1.3, 0), Vector3(3.4, 1.8, 2.2), Props.BLUE)
				_p.attach_box(body, Vector3(3.0, 2.8, 0), Vector3(1.6, 1.4, 2.2), Props.BLUE)
				_p.attach_box(body, Vector3(4.8, 2.6, 0), Vector3(0.4, 0.9, 0.4), Props.DARK, false)
				for x in 12:
					_p.attach_box(body, Vector3(-4.7 + x * 0.58, 2.0, 0), Vector3(0.2, 2.9, 2.7), Props.ORANGE, false)
				for dz: float in [-0.9, 0.9]:
					_p.box(Vector3(mid, 0, SHUTTLE_Z + dz), Vector3(length, 0.12, 0.12), Props.STEEL, false)
				for k in roundi(length / 1.2):
					_p.box(Vector3(mid - length / 2.0 + k * 1.2, 0, SHUTTLE_Z), Vector3(0.35, 0.06, 2.6), Props.WOOD, false)
			"load": # Last am Portalkran
				_p.attach_box(body, Vector3(0, 1.9, 0), Vector3(8.0, 3.2, 0.6), Props.CONCRETE)
				_p.attach_box(body, Vector3(0, 0.4, 0), Vector3(8.2, 0.3, 0.8), Props.YELLOW)
				_p.attach_box(body, Vector3(0, 11.0, 0), Vector3(1.8, 0.9, 1.6), Props.YELLOW, false)
				for x: float in [-3.4, 3.4]:
					_p.attach_box(body, Vector3(x, 7.2, 0), Vector3(0.08, 7.4, 0.08), Props.DARK, false)
				_p.box(Vector3(mid, 11.5, SHUTTLE_Z), Vector3(length, 0.6, 0.6), Props.YELLOW, false)
				for x: float in [-1.0, 1.0]:
					_p.box(Vector3(mid + x * length / 2.0, 0, SHUTTLE_Z), Vector3(0.7, 12, 0.7), Props.YELLOW, false)


## Fährt weich aus dem Boden, steht eine Weile, fährt wieder hinein.
static func lift_height(index: int, t: float) -> float:
	var wave := sin(TAU * t / LIFT_PERIOD + index * 1.9)
	return 2.7 * smoothstep(-0.45, 0.15, wave)


func _build_lift_walls() -> void:
	_p.at(Vector3.ZERO)
	for i in LIFT_WALLS.size():
		var x := LIFT_WALLS[i]
		var turn := Basis(Vector3.UP, _towards_tower(x, 0.8))
		var body := _add_mover(func(t: float) -> Transform3D:
			return Transform3D(turn, Vector3(x, lift_height(i, t) - 2.75, 0.8)))
		_p.attach_box(body, Vector3(0, 1.35, 0), Vector3(3.6, 2.7, 0.4), Props.STEEL)
		_p.attach_box(body, Vector3(0, 2.6, 0), Vector3(3.62, 0.2, 0.42), Props.YELLOW, false)
		for k in 5:
			_p.attach_box(body, Vector3(-1.44 + k * 0.72, 1.4, 0), Vector3(0.3, 0.3, 0.46), Props.YELLOW if k % 2 == 0 else Props.DARK, false)
		_p.at(Vector3(x, 0, 0.8), turn.get_euler().y)
		_p.box(Vector3.ZERO, Vector3(4.0, 0.05, 0.8), Props.DARK, false)
	_p.at(Vector3.ZERO)


func _build_boards() -> void:
	for i in TURNING_BOARDS.size():
		var x := float(TURNING_BOARDS[i][0])
		var seconds := float(TURNING_BOARDS[i][1])
		var body := _add_mover(func(t: float) -> Transform3D:
			return Transform3D(Basis(Vector3.UP, TAU * t / seconds), Vector3(x, 0, LOW_Z)))
		_p.attach_box(body, Vector3(0, 1.45, 0), Vector3(2.4, 2.5, 0.2), Props.BRIGHT[i % 4])
		for side: float in [-1.0, 1.0]:
			_p.attach_box(body, Vector3(0, 1.9, side * 0.11), Vector3(1.7, 0.5, 0.03), Props.WHITE, false)
			_p.attach_box(body, Vector3(0, 1.0, side * 0.11), Vector3(1.2, 0.25, 0.03), Props.WHITE, false)
		_p.at(Vector3(x, 0, LOW_Z))
		_p.cylinder(Vector3(0, 0.08, 0), 0.7, 0.16, Props.DARK, false)
		_p.cylinder(Vector3(0, 1.6, 0), 0.09, 3.2, Props.STEEL, false)


# --- Kleinkram und Kulisse ----------------------------------------------------------------

## Kleinteile überall, aber nicht auf den Wegen der Runner.
func _build_clutter() -> void:
	var ways: Array = [route(0), route(1)]
	var placed := 0
	for attempt in 900:
		if placed >= 110:
			break
		var pos := Vector3(_p.rng.randf_range(-70, 60), 0, _p.rng.randf_range(0.2, 15.6))
		var free := true
		for way: Array in ways:
			for i in way.size() - 1:
				var a: Vector3 = way[i]
				var b: Vector3 = way[i + 1]
				if Geometry3D.get_closest_point_to_segment(pos, Vector3(a.x, 0, a.z), Vector3(b.x, 0, b.z)).distance_to(pos) < 1.3:
					free = false
		if not free:
			continue
		_p.at(pos, _p.rng.randf() * TAU)
		_p.clutter(zone_of(pos.x))
		placed += 1
	# Vorfeld bis zum Turm: flach, damit es die Sicht nicht stört
	for i in 90:
		_p.at(Vector3(_p.rng.randf_range(-80, 80), 0, _p.rng.randf_range(-36, -9)), _p.rng.randf() * TAU)
		if i % 3 == 0:
			for k in 3:
				_p.box(Vector3(k * 0.25, 0, k % 2 * 0.2), Vector3(0.08, _p.rng.randf_range(0.3, 0.6), 0.08), Props.LEAF, false, Vector3(0.2, k, 0.1))
		else:
			_p.clutter(zone_of(_p.frame.origin.x))


## Kulisse hinter der Strecke und oben drüber (nur Optik).
func _build_scenery() -> void:
	var rng := _p.rng
	for i in 18:
		var x := -84.0 + i * 10.0
		var height := rng.randf_range(4.5, 9.0)
		_p.at(Vector3(x, 0, 28))
		var zone := zone_of(x)
		var color: Color = [Props.PLASTER, Props.BRICK, Props.CONCRETE][zone]
		_p.box(Vector3.ZERO, Vector3(8.5, height, 6.0), color, false)
		for level in floori(height / 2.6):
			for k in 3:
				_p.box(Vector3(-2.6 + k * 2.6, 0.9 + level * 2.6, -3.02), Vector3(1.1, 1.3, 0.1), Props.DARK, false)
				if zone == 0:
					_p.box(Vector3(-2.6 + k * 2.6, 0.8 + level * 2.6, -3.15), Vector3(1.4, 0.12, 0.35), Props.BRIGHT[(i + k) % 4], false)
		if zone == 0:
			_p.box(Vector3(0, height, 0), Vector3(9.0, 0.4, 6.6), Props.BRICK, false)
			_p.box(Vector3(0, height + 0.4, 0), Vector3(6.5, 1.0, 4.2), Props.BRICK, false)
		elif zone == 1:
			_p.cylinder(Vector3(2.5, height + 1.5, 0), 0.5, 3.0, Props.BRICK, false) # Schornstein
		else:
			for k in 5:
				_p.cylinder(Vector3(-3.6 + k * 1.8, height + 0.6, -2.6), 0.05, 1.2, Props.STEEL, false)
	# Wimpelketten über dem Markt
	for row in 4:
		var x := -68.0 + row * 12.0
		_p.at(Vector3(x, 0, 0))
		for z: float in [-1.6, 15.8]:
			_p.cylinder(Vector3(0, 3.2, z), 0.08, 6.4, Props.WOOD, false)
		for k in 16:
			var f := (k + 0.5) / 16.0
			_p.box(Vector3(0, 6.1 - sin(f * PI) * 1.0, -1.6 + f * 17.4), Vector3(0.04, 0.4, 0.5), Props.BRIGHT[k % 4], false)
	# Laternen und Signale im Güterbahnhof
	for k in 5:
		_p.at(Vector3(-24.0 + k * 9.5, 0, -1.8))
		_p.cylinder(Vector3(0, 2.2, 0), 0.06, 4.4, Props.STEEL, false)
		_p.box(Vector3(0, 4.2, 0), Vector3(0.4, 0.9, 0.3), Props.DARK, false)
		_p.box(Vector3(0, 4.75, -0.17), Vector3(0.2, 0.2, 0.05), Props.RED if k % 2 == 0 else Props.GREEN, false)
	# Windmühle hinter dem Markt
	_p.at(Vector3(-50, 0, 33))
	_p.cylinder(Vector3(0, 7, 0), 2.6, 14, Props.PLASTER, false)
	_p.cylinder(Vector3(0, 14.6, 0), 2.9, 1.4, Props.BRICK, false)
	var blades := _add_mover(func(t: float) -> Transform3D:
		return Transform3D(Basis(Vector3.BACK, t * 0.7), Vector3(-50, 13.2, 29.8)), false)
	for k in 4:
		var blade := Node3D.new()
		blade.rotation.z = k * PI / 2.0
		blades.add_child(blade)
		_p.attach_box(blade, Vector3(0, 3.4, 0), Vector3(0.25, 6.8, 0.2), Props.WOOD, false)
		_p.attach_box(blade, Vector3(0.6, 3.9, 0), Vector3(1.0, 5.4, 0.06), Props.WHITE, false)
	# Baukran: der Ausleger dreht sich, unten hängt eine Last
	_p.at(Vector3(38, 0, 31))
	_p.box(Vector3.ZERO, Vector3(1.2, 20, 1.2), Props.YELLOW, false)
	for k in 12:
		_p.box(Vector3(0, 0.6 + k * 1.6, -0.62), Vector3(1.5, 0.12, 0.06), Props.DARK, false, Vector3(0, 0, 0.7 if k % 2 == 0 else -0.7))
	var jib := _add_mover(func(t: float) -> Transform3D:
		return Transform3D(Basis(Vector3.UP, 0.5 * sin(t * 0.25)), Vector3(38, 20.4, 31)), false)
	_p.attach_box(jib, Vector3(6, 0, 0), Vector3(26, 0.8, 0.8), Props.YELLOW, false)
	_p.attach_box(jib, Vector3(-6, -0.8, 0), Vector3(2.4, 1.6, 1.4), Props.CONCRETE, false)
	_p.attach_box(jib, Vector3(0, -0.9, -0.9), Vector3(1.4, 1.5, 1.2), Props.WHITE, false)
	_p.attach_box(jib, Vector3(15, -4.2, 0), Vector3(0.08, 8, 0.08), Props.DARK, false)
	_p.attach_box(jib, Vector3(15, -8.6, 0), Vector3(2.4, 1.0, 1.2), Props.BRICK, false)
