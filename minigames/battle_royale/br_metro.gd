extends Node3D
## U-Bahn von Mongo Royale: feste Teile (Haltestellen, Tunnel, Treppen), die fahrenden Wagen und alle Regeln dazu.
## Strecke und Fahrplan rechnet br_metro_line.gd, Bild und Ton macht br_metro_view.gd.
##
## Mitfahren: Wer im Wagen steht, dessen Position ist die im Wagen. Über das Netz gehen dafür Wagenkoordinaten (Netzposition:
## x/y/z im Wagen, y um FRAME je Wagen nach unten versetzt), und jeder Rechner setzt die Figur in seinen Wagen. Ein paar Zehntel
## Verzögerung schieben deshalb niemanden durch Wand oder Boden. Ein- und aussteigen geht nur bei offenen Türen.
## Der Server entscheidet Fahrplan (seine Spieluhr), Türen, Ein- und Aussteigen und wen der Zug erfasst (server_run_over).

const Line := preload("res://minigames/battle_royale/br_metro_line.gd")
const BrMap := preload("res://minigames/battle_royale/br_map.gd")
const Step := Line.Step
const Kind := Line.Kind

## Netzpositionen: y = Höhe im Wagen - FRAME * (Nummer + 1)
const FRAME := 1000.0
## Wagen von innen: halbe Breite, halbe Länge, Höhe
const INSIDE := Vector3(1.42, 2.5, 5.25)
## Weiter kommt die Mitte einer Figur bei geschlossenen Türen nicht
const ROOM := Vector2(0.98, 4.68)
const DOORS_Z: Array[float] = [-2.6, 2.6]
const DOOR_WIDE := 1.6
const DOOR_HIGH := 2.1
const WALL := 0.4
const TUNNEL_STEP := 2.0
## Schneller fahrende Züge töten (m/s)
const DEADLY := 0.8

enum Look { PLATFORM, WALL, CEILING, BED, STUB, RIM, ROOF, PILLAR, BENCH, BUFFER }

var line: Line
## Spieluhr der Züge: folgt der Spieluhr weich, sonst ruckte der Wagen beim Abgleich
var time := 0.0
## Je Zug der Stand aus line.train_at
var trains: Array[Dictionary] = []
## Je Wagen (Zug * WAGONS + Wagen) die Lage jetzt und einen Schritt davor
var frames: Array[Transform3D] = []
var before: Array[Transform3D] = []
## In welchem Wagen die eigene Figur steht (-1 = in keinem)
var ride := -1
## Feste Kästen für das Bild: [Haltestelle, AABB, Look]; Tunnel: je Abschnitt [[s, Vector2 Mitte, Winkel, halbe Breite], ...]
var boxes: Array = []
var tunnels: Array = []
## Die Höhe des Bodens an jeder Treppe (wie Line.stairs())
var levels: Array[float] = []

## Alle Treppen, Nummern wie in levels
var stairs: Array = []

var _statics: StaticBody3D
var _wagons: Array[StaticBody3D] = []
var _doors: Array = [] # je Wagen [[Formen links], [Formen rechts]]
var _cells: Dictionary = {} # Vector2i -> [Tunnelringe]
var _started := false


func setup(map: BrMap) -> void:
	process_physics_priority = -10 # vor den Figuren
	line = Line.new(map.is_big())
	stairs = Line.stairs(map.is_big())
	for entry: Array in map.entrances:
		levels.append(entry[1])
	_statics = _body()
	for i in line.count:
		_build_hall(i)
	for i in stairs.size():
		_build_stairs(i)
	_build_tunnels()
	add_child(_statics)
	for i in line.trains * Line.WAGONS:
		_build_wagon()
	_place(0.0)


# --- Feste Teile ------------------------------------------------------------------------------------------

func _body() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	return body


static func _shape(body: StaticBody3D, shape: Shape3D, at := Transform3D.IDENTITY) -> CollisionShape3D:
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = at
	body.add_child(node)
	return node


static func _box_shape(body: StaticBody3D, from: Vector3, to: Vector3) -> CollisionShape3D:
	var shape := BoxShape3D.new()
	shape.size = to - from
	return _shape(body, shape, Transform3D(Basis.IDENTITY, (from + to) / 2.0))


## Fester Kasten in den Achsen der Haltestelle.
func _slab(stop: int, u0: float, u1: float, v0: float, v1: float, y0: float, y1: float, look: Look) -> void:
	var area := Line.rect(stop, u0, u1, v0, v1)
	var box := AABB(Vector3(area.position.x, y0, area.position.y), Vector3(area.size.x, y1 - y0, area.size.y))
	_box_shape(_statics, box.position, box.end)
	boxes.append([stop, box, look])


## Halbe Breite des Tunnels an der Haltestelle
static func mouth(stop: int) -> float:
	return (Line.TRACK if Line.station(stop)["kind"] == Kind.SIDE else Line.TRACK_ISLAND) + Line.SIDE_ROOM


func _build_hall(stop: int) -> void:
	var kind: Kind = Line.station(stop)["kind"]
	var wide: float = Line.HALL_WIDE[kind]
	var end := Line.HALF_HALL
	var open := mouth(stop)
	var bed := Line.BED
	_slab(stop, -wide, wide, -end, end, bed - 0.5, bed, Look.BED)
	for platform: Array in Line.PLATFORMS[kind]:
		_slab(stop, platform[0], platform[1], -end, end, bed, Line.PLATFORM, Look.PLATFORM)
	for s: float in [-1.0, 1.0]:
		_slab(stop, minf(s * wide, s * (wide + WALL)), maxf(s * wide, s * (wide + WALL)), -end - WALL, end + WALL, bed - 0.5, Line.CEILING + WALL, Look.WALL)
		var v := Vector2(end, end + WALL) if s > 0.0 else Vector2(-end - WALL, -end)
		_slab(stop, -open, open, v.x, v.y, Line.TUNNEL_TOP, Line.CEILING, Look.WALL)
		var last := open
		if kind == Kind.MAIN:
			last = 9.4
			for side: float in [-1.0, 1.0]:
				_slab(stop, minf(side * last, side * wide), maxf(side * last, side * wide), v.x, v.y, Line.TUNNEL_TOP, Line.CEILING, Look.WALL)
				_build_stub(stop, side, s)
				for along: float in [4.0, 12.0]:
					_slab(stop, side * 7.75 - 0.25, side * 7.75 + 0.25, s * along - 0.25, s * along + 0.25, Line.PLATFORM, Line.CEILING, Look.PILLAR)
		if last > open or kind == Kind.SIDE:
			var to := last if kind == Kind.MAIN else wide
			for side: float in [-1.0, 1.0]:
				_slab(stop, minf(side * open, side * to), maxf(side * open, side * to), v.x, v.y, bed, Line.CEILING, Look.WALL)
	if kind == Kind.SIDE: # Bänke an der Wand, gegenüber der Treppe
		var away: float = -Line.station(stop)["stairs"][0][1]
		for side: float in [-1.0, 1.0]:
			for along: float in [5.0, 11.0]:
				_slab(stop, side * 8.32 - 0.28, side * 8.32 + 0.28, away * along - 1.1, away * along + 1.1, Line.PLATFORM, Line.PLATFORM + 0.45, Look.BENCH)
	_build_ceiling(stop, wide, end)


## Decke mit Löchern über den Treppen: Streifen längs, je Streifen die Lücken quer.
func _build_ceiling(stop: int, wide: float, end: float) -> void:
	var holes: Array[Rect2] = []
	var cuts: Array[float] = [-end, end]
	for stair: Array in stairs:
		if stair[0] == stop:
			var low: float = stair[4] - stair[2] * Line.HOLE_LONG
			var hole := Rect2(stair[1] - Line.HOLE_WIDE / 2.0, minf(low, stair[4]), Line.HOLE_WIDE, Line.HOLE_LONG)
			holes.append(hole)
			cuts.append_array([hole.position.y, hole.end.y])
	cuts.sort()
	for i in cuts.size() - 1:
		if cuts[i + 1] - cuts[i] < 0.01:
			continue
		var from := -wide
		var row := holes.filter(func(h: Rect2) -> bool: return h.has_point(Vector2(h.get_center().x, (cuts[i] + cuts[i + 1]) / 2.0)))
		row.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.x < b.position.x)
		for hole: Rect2 in row:
			if hole.position.x > from:
				_slab(stop, from, hole.position.x, cuts[i], cuts[i + 1], Line.CEILING, Line.CEILING + WALL, Look.CEILING)
			from = hole.end.x
		if from < wide:
			_slab(stop, from, wide, cuts[i], cuts[i + 1], Line.CEILING, Line.CEILING + WALL, Look.CEILING)


## Hauptbahnhof: zwei Gleise, die hinter der Halle im Dunkeln enden.
func _build_stub(stop: int, side: float, s: float) -> void:
	var from := Line.HALF_HALL
	var to := from + Line.STUB
	var v := Vector2(from, to) if s > 0.0 else Vector2(-to, -from)
	var u := Vector2(9.4, 15.8) if side > 0.0 else Vector2(-15.8, -9.4)
	_slab(stop, u.x, u.y, v.x, v.y, Line.BED - 0.5, Line.BED, Look.STUB)
	_slab(stop, u.x, u.y, v.x, v.y, Line.TUNNEL_TOP, Line.TUNNEL_TOP + WALL, Look.STUB)
	_slab(stop, u.x - WALL, u.x, v.x, v.y, Line.BED, Line.TUNNEL_TOP, Look.STUB)
	_slab(stop, u.y, u.y + WALL, v.x, v.y, Line.BED, Line.TUNNEL_TOP, Look.STUB)
	_slab(stop, u.x, u.y, minf(s * to, s * (to + WALL)), maxf(s * to, s * (to + WALL)), Line.BED, Line.TUNNEL_TOP, Look.STUB)
	for track in Line.DEAD_TRACKS:
		_slab(stop, side * track - 1.2, side * track + 1.2, s * (to - 4.0) - 0.3, s * (to - 4.0) + 0.3, Line.BED, Line.BED + 1.1, Look.BUFFER)


## Treppe: massiver Keil vom Bahnsteig bis zum Gelände, darüber Schacht mit Brüstung und Dach.
func _build_stairs(index: int) -> void:
	var stair: Array = stairs[index]
	var stop: int = stair[0]
	var u: float = stair[1]
	var up: float = stair[2]
	var level := levels[index]
	var half := Line.STAIR_WIDE / 2.0
	var wedge := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for side: float in [-half, half]:
		for corner: Array in [[stair[3], Line.PLATFORM], [stair[4], level], [stair[4], Line.PLATFORM - 0.3], [stair[3], Line.PLATFORM - 0.3]]:
			var p := Line.place(stop, u + side, corner[0])
			points.append(Vector3(p.x, corner[1], p.y))
	wedge.points = points
	_shape(_statics, wedge)
	var low: float = stair[4] - up * Line.HOLE_LONG
	var from := minf(low, stair[4])
	var to := maxf(low, stair[4])
	var rim := level + 1.1
	for side: float in [-1.0, 1.0]:
		_slab(stop, minf(u + side * half, u + side * 2.0), maxf(u + side * half, u + side * 2.0), from, to, Line.CEILING, rim, Look.RIM)
	_slab(stop, u - half, u + half, minf(low, low + up * WALL), maxf(low, low + up * WALL), Line.CEILING, rim, Look.RIM)
	_slab(stop, u - 2.2, u + 2.2, from - 0.2, to + 0.2, level + 3.0, level + 3.15, Look.ROOF)
	for side: float in [-1.0, 1.0]:
		for v: float in [from + 0.2, to - 0.2]:
			_slab(stop, u + side * 1.8 - 0.1, u + side * 1.8 + 0.1, v - 0.1, v + 0.1, rim, level + 3.0, Look.RIM)


func _build_tunnels() -> void:
	for i in line.count:
		var from: float = line.stops[i] + Line.HALF_HALL
		var long: float = line.leg_length(i, 1) - 2.0 * Line.HALF_HALL
		var count := ceili(long / TUNNEL_STEP)
		var rings: Array = []
		for k in count + 1:
			var s := from + long * k / count
			var p := line.at(s)
			# Hinter der Halle etwas breiter: In den Bögen schwenken die Wagen aus
			var room := lerpf(Line.SIDE_ROOM, Line.SIDE_ROOM + 0.5, smoothstep(0.0, 6.0, minf(k, count - k) * long / count))
			var ring := [s, p[0], p[1], line.track_offset(s) + room]
			rings.append(ring)
			var cell := Vector2i((ring[1] / 8.0).floor())
			if not _cells.has(cell):
				_cells[cell] = []
			_cells[cell].append(ring)
		tunnels.append(rings)
		var faces := PackedVector3Array()
		for k in count:
			var a := ring_corners(rings[k])
			var b := ring_corners(rings[k + 1])
			for side in 4:
				var next := (side + 1) % 4
				faces.append_array([a[side], b[side], b[next], a[side], b[next], a[next]])
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		_shape(_statics, shape)


## Ecken des Tunnels an einem Ring: unten links, unten rechts, oben rechts, oben links (in Richtung wachsender s).
static func ring_corners(ring: Array) -> Array[Vector3]:
	var side := Vector2(-sin(ring[2]), cos(ring[2])) * float(ring[3])
	var l: Vector2 = ring[1] - side
	var r: Vector2 = ring[1] + side
	return [Vector3(l.x, Line.BED, l.y), Vector3(r.x, Line.BED, r.y), Vector3(r.x, Line.TUNNEL_TOP, r.y), Vector3(l.x, Line.TUNNEL_TOP, l.y)]


func _build_wagon() -> void:
	var body := _body()
	var x := INSIDE.x
	var z := INSIDE.z
	_box_shape(body, Vector3(-x, -0.2, -z), Vector3(x, 0, z))
	_box_shape(body, Vector3(-1.2, -1.05, -z), Vector3(1.2, -0.2, z))
	_box_shape(body, Vector3(-x, INSIDE.y, -z), Vector3(x, INSIDE.y + 0.15, z))
	for s: float in [-1.0, 1.0]:
		_box_shape(body, Vector3(-x, 0, s * z - 0.1 - s * 0.1), Vector3(x, INSIDE.y, s * z + 0.1 - s * 0.1))
	var sides: Array = []
	for s: float in [-1.0, 1.0]:
		var near := minf(s * x, s * (x - 0.1))
		var from := -z
		var leaves: Array = []
		for door in DOORS_Z:
			_box_shape(body, Vector3(near, 0, from), Vector3(near + 0.1, INSIDE.y, door - DOOR_WIDE / 2.0))
			_box_shape(body, Vector3(near, DOOR_HIGH, door - DOOR_WIDE / 2.0), Vector3(near + 0.1, INSIDE.y, door + DOOR_WIDE / 2.0))
			leaves.append(_box_shape(body, Vector3(near, 0, door - DOOR_WIDE / 2.0), Vector3(near + 0.1, DOOR_HIGH, door + DOOR_WIDE / 2.0)))
			from = door + DOOR_WIDE / 2.0
		_box_shape(body, Vector3(near, 0, from), Vector3(near + 0.1, INSIDE.y, z))
		sides.append(leaves)
		var bench := s * (x - 0.35)
		_box_shape(body, Vector3(bench - 0.25, 0, -1.6), Vector3(bench + 0.25, 0.45, 1.6))
	add_child(body)
	_wagons.append(body)
	_doors.append(sides)
	frames.append(Transform3D.IDENTITY)
	before.append(Transform3D.IDENTITY)


## Knoten eines Wagens (für Bild und Beute darin)
func wagon_node(frame: int) -> Node3D:
	return _wagons[frame]


# --- Fahren -------------------------------------------------------------------------------------------------

## Einen Schritt weiter; clock = Spieluhr. Nimmt die eigene Figur und die Kamera mit, wenn sie im Wagen sind.
func step(delta: float, clock: float, own: PlayerAvatar, camera: ThirdPersonCamera, viewed: int) -> void:
	time += delta
	var off := clock - time
	time = clock if absf(off) > 1.0 or not _started else time + off * minf(1.0, delta * 2.0)
	_started = true
	var inside := frames[ride].affine_inverse() * own.global_position if own and ride >= 0 else Vector3.ZERO
	for i in frames.size():
		before[i] = frames[i]
	_place(time)
	if own:
		_carry_own(own, inside)
	if camera and viewed >= 0:
		camera.global_position = frames[viewed] * (before[viewed].affine_inverse() * camera.global_position)
		camera.yaw += _turned(viewed)


func _place(at: float) -> void:
	trains.clear()
	for train in line.trains:
		var state := line.train_at(train, at)
		trains.append(state)
		var sides := Line.door_sides(state["stop"])
		for wagon in Line.WAGONS:
			var i := train * Line.WAGONS + wagon
			frames[i] = line.wagon_transform(train, wagon, state["s"])
			_wagons[i].transform = frames[i]
			_wagons[i].force_update_transform() # sonst träfen Figuren und Strahlen in diesem Schritt noch die alte Lage
			for side in 2:
				var shut: bool = sides[side] == 0 or not _doors_free(state)
				for leaf: CollisionShape3D in _doors[i][side]:
					if leaf.disabled == shut:
						leaf.disabled = not shut


## Kann man durch die Türen? Der Server lässt bis zur Abfahrt durch: Bei den Spielern gehen sie etwas später zu.
func _doors_free(state: Dictionary) -> bool:
	if NetworkManager.is_dedicated_server():
		return state["held"] >= Line.OPEN_AT
	return state["door"] >= 0.5


## Nur Server: Darf jemand diesen Wagen jetzt betreten oder verlassen? Mit etwas Spielraum für die Leitung.
func may_change(frame: int) -> bool:
	var state := trains[frame / Line.WAGONS]
	return state["held"] >= Line.OPEN_AT - 0.2 or (state["step"] == Step.DRIVE and state["speed"] < Line.ACCEL * 0.6)


func _turned(frame: int) -> float:
	return wrapf(frames[frame].basis.get_euler().y - before[frame].basis.get_euler().y, -PI, PI)


## Eigene Figur: im Wagen fährt sie mit, bei offenen Türen steigt sie von selbst ein und aus.
func _carry_own(own: PlayerAvatar, inside: Vector3) -> void:
	if ride >= 0:
		if not _doors_free(trains[ride / Line.WAGONS]):
			inside.x = clampf(inside.x, -ROOM.x, ROOM.x)
			inside.z = clampf(inside.z, -ROOM.y, ROOM.y)
			inside.y = clampf(inside.y, 0.0, INSIDE.y)
		own.global_position = frames[ride] * inside
		var turn := _turned(ride)
		own.facing += turn
		own.velocity = own.velocity.rotated(Vector3.UP, turn)
		if _doors_free(trains[ride / Line.WAGONS]):
			ride = frame_at(own.global_position)
	else:
		var frame := frame_at(own.global_position)
		if frame >= 0 and _doors_free(trains[frame / Line.WAGONS]):
			ride = frame


## Wagen, in dem diese Stelle der Welt liegt, oder -1.
func frame_at(pos: Vector3) -> int:
	if pos.y > Line.PLATFORM + INSIDE.y or pos.y < Line.PLATFORM - 0.6:
		return -1
	for i in frames.size():
		if is_inside(frames[i].affine_inverse() * pos):
			return i
	return -1


static func is_inside(local: Vector3, more := 0.0) -> bool:
	return absf(local.x) < INSIDE.x + more and absf(local.z) < INSIDE.z + more and local.y > -0.5 and local.y < INSIDE.y


## Was in einem Wagen liegt oder fliegt (Granaten), um dessen letzten Schritt weiterschieben.
func carry(pos: Vector3) -> Vector3:
	if pos.y > Line.PLATFORM + INSIDE.y or pos.y < Line.PLATFORM - 0.5:
		return pos
	for i in frames.size():
		var local := before[i].affine_inverse() * pos
		if is_inside(local):
			return frames[i] * local
	return pos


# --- Netzpositionen --------------------------------------------------------------------------------------------

## Zu welchem Wagen eine Netzposition gehört, oder -1 (dann ist sie eine Stelle der Welt).
func frame_of(net: Vector3) -> int:
	if net.y > -FRAME / 2.0:
		return -1
	var frame := roundi(-net.y / FRAME) - 1
	return frame if frame < frames.size() else -1


func to_world(net: Vector3) -> Vector3:
	var frame := frame_of(net)
	return net if frame < 0 else frames[frame] * (net + Vector3(0, FRAME * (frame + 1), 0))


func to_net(pos: Vector3, frame: int) -> Vector3:
	return pos if frame < 0 else frames[frame].affine_inverse() * pos - Vector3(0, FRAME * (frame + 1), 0)


## Stelle im Wagen einer Netzposition
static func inside_of(net: Vector3, frame: int) -> Vector3:
	return net + Vector3(0, FRAME * (frame + 1), 0)


## Netzposition von etwas, das liegen bleibt: im Wagen, wenn es dort liegt.
func net_of(pos: Vector3) -> Vector3:
	return to_net(pos, frame_at(pos))


# --- Wo ist unten? ----------------------------------------------------------------------------------------------

## Haltestelle, in deren Halle diese Stelle liegt (ohne Treppe), oder -1.
func hall_at(pos: Vector3) -> int:
	if pos.y > Line.CEILING + 0.2 or pos.y < Line.BED - 0.6:
		return -1
	for i in line.count:
		var p := Line.local(i, Vector2(pos.x, pos.z))
		var kind: Kind = Line.station(i)["kind"]
		if absf(p.y) < Line.HALF_HALL + 0.5 and absf(p.x) < Line.HALL_WIDE[kind] + 0.2:
			return i
		if kind == Kind.MAIN and absf(p.x) > 9.0 and absf(p.x) < 16.0 and absf(p.y) < Line.HALF_HALL + Line.STUB + 0.2:
			return i
	return -1


## Treppe, auf der diese Stelle liegt (Nummer in Line.stairs()), oder -1.
func stairs_at(pos: Vector3, more := 0.0) -> int:
	for i in stairs.size():
		var stair: Array = stairs[i]
		var p := Line.local(stair[0], Vector2(pos.x, pos.z))
		if absf(p.x - stair[1]) < Line.HOLE_WIDE / 2.0 + more and p.y > minf(stair[3], stair[4]) - more and p.y < maxf(stair[3], stair[4]) + more:
			return i
	return -1


## Nächster Tunnelring oder [].
func ring_at(pos: Vector3) -> Array:
	var here := Vector2(pos.x, pos.z)
	var cell := Vector2i((here / 8.0).floor())
	var best: Array = []
	var near := INF
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for ring: Array in _cells.get(cell + Vector2i(dx, dz), []):
				if here.distance_to(ring[1]) < near:
					near = here.distance_to(ring[1])
					best = ring
	return best if near < 10.0 and near < float(best[3]) + 0.8 else []


## Gehört diese Stelle zur U-Bahn (Halle, Tunnel oder Treppe)? Dort darf man tiefer stehen als das Gelände.
func contains(pos: Vector3) -> bool:
	if pos.y < Line.BED - 0.6:
		return false
	if hall_at(pos) >= 0:
		return true
	var stair := stairs_at(pos)
	if stair >= 0:
		return pos.y > Line.PLATFORM - 0.3
	return pos.y < Line.TUNNEL_TOP + 0.2 and not ring_at(pos).is_empty()


## Unter der Erde (für die Ich-Sicht und das Licht): in Halle, Tunnel oder schon ein gutes Stück die Treppe hinunter.
func is_below(pos: Vector3) -> bool:
	if pos.y > 4.0:
		return false
	var stair := stairs_at(pos)
	if stair >= 0:
		return pos.y < levels[stair] - 2.2
	return pos.y < Line.CEILING and contains(pos)


## Platz oben vor dem nächsten Eingang (index: mehrere nebeneinander).
func exit_near(pos: Vector3, index: int) -> Vector3:
	var best := 0
	for i in stairs.size():
		if Line.hole(stairs[i]).get_center().distance_to(Vector2(pos.x, pos.z)) < Line.hole(stairs[best]).get_center().distance_to(Vector2(pos.x, pos.z)):
			best = i
	var stair: Array = stairs[best]
	var p := Line.place(stair[0], stair[1] + [0.0, 1.1, -1.1, 2.0][index % 4], stair[4] + stair[2] * 1.6)
	return Vector3(p.x, levels[best] + 0.05, p.y)


# --- Server -------------------------------------------------------------------------------------------------

## Erfasst ein fahrender Zug diese Stelle (Füße)? Wer im Wagen mitfährt, wird gar nicht erst gefragt.
func runs_over(pos: Vector3) -> bool:
	if pos.y < Line.BED - 0.6 or pos.y > Line.PLATFORM + 1.6:
		return false
	for train in line.trains:
		if trains[train]["speed"] < DEADLY:
			continue
		for wagon in Line.WAGONS:
			var local := frames[train * Line.WAGONS + wagon].affine_inverse() * pos
			# Unten im Gleis zählt auch, wer halb danebensteht; auf Höhe des Bahnsteigs nur, wer wirklich davor ist
			var wide := INSIDE.x + 0.1 if local.y < -0.25 else INSIDE.x - 0.15
			if absf(local.x) < wide and absf(local.z) < INSIDE.z + (0.5 if wagon == 0 else 0.0):
				return true
	return false


# --- Testbots ------------------------------------------------------------------------------------------------

## Wer als Bot unten ist, geht auf dem kürzesten Weg wieder nach oben: [Richtung (x/z), springen?]; [] = er ist oben.
## Im fahrenden Zug bleibt er stehen und steigt am nächsten Halt aus.
func bot_way(pos: Vector3, frame: int) -> Array:
	if frame >= 0:
		var state := trains[frame / Line.WAGONS]
		if state["step"] != Step.OPEN:
			return [Vector2.ZERO, false]
		var local := frames[frame].affine_inverse() * pos
		var door := DOORS_Z[0] if local.z < 0.0 else DOORS_Z[1]
		var side := 1.0 if Line.door_sides(state["stop"]).y == 1 else -1.0
		var goal := Vector3(side * 2.6, 0, door) if absf(local.z - door) < 0.35 else Vector3(0, 0, door)
		return [_flat(frames[frame] * goal - pos), false]
	var on_stair := stairs_at(pos)
	if on_stair >= 0 and pos.y > Line.PLATFORM + 0.2:
		if pos.y > levels[on_stair] - 0.3:
			return []
		var stair: Array = stairs[on_stair]
		return [_flat(_world(stair[0], stair[1], stair[4] + stair[2] * 2.5) - pos), false]
	var stop := hall_at(pos)
	if stop >= 0:
		return _bot_in_hall(pos, stop)
	if pos.y > Line.TUNNEL_TOP:
		return []
	var ring := ring_at(pos)
	if ring.is_empty():
		return []
	# Im Tunnel: zwischen den Gleisen zur näheren Haltestelle
	var s: float = ring[0]
	var ahead := INF
	for i in line.count:
		var d := line.from_stop(i, s)
		if absf(d) < absf(ahead):
			ahead = d
	var target := line.beside(s - signf(ahead) * 4.0, 0.0)
	return [_flat(Vector3(target.x, pos.y, target.y) - pos), false]


func _bot_in_hall(pos: Vector3, stop: int) -> Array:
	var here := Line.local(stop, Vector2(pos.x, pos.z))
	var best: Array = []
	for stair: Array in stairs:
		if stair[0] == stop and (best.is_empty() or absf(stair[1] - here.x) * 3.0 + absf(stair[3] - here.y) < absf(best[1] - here.x) * 3.0 + absf(best[3] - here.y)):
			best = stair
	var foot := Vector2(best[1], best[3] - best[2] * 1.3)
	var goal := foot
	if (here.y - best[3]) * best[2] < 0.3 and absf(here.x - best[1]) < 0.9:
		goal = Vector2(best[1], best[4])
	elif (here.y - best[3]) * best[2] > -0.8 and pos.y > Line.PLATFORM - 0.3: # neben der Treppe: erst zurück zum Fuß
		if absf(here.x - best[1]) < Line.STAIR_WIDE / 2.0 + 0.42: # dahinter: erst zur Seite
			var side := -signf(best[1]) if best[1] != 0.0 else (1.0 if here.x >= 0.0 else -1.0)
			goal = Vector2(best[1] + side * (Line.STAIR_WIDE / 2.0 + 0.7), here.y)
		else:
			goal = Vector2(here.x, foot.y - best[2] * 0.5)
	return [_flat(_world(stop, goal.x, goal.y) - pos), pos.y < Line.PLATFORM - 0.3]


func _world(stop: int, u: float, v: float) -> Vector3:
	var p := Line.place(stop, u, v)
	return Vector3(p.x, Line.PLATFORM, p.y)


static func _flat(way: Vector3) -> Vector2:
	return Vector2(way.x, way.z).normalized()


## Bots an der Oberfläche laufen um die Eingänge herum, statt hineinzufallen: Führt ihr Weg durch die Ellipse um das Loch, folgen
## sie deren Rand auf der Seite, auf der sie ohnehin vorbeikämen.
func bot_avoid(pos: Vector3, way: Vector2) -> Vector2:
	if way == Vector2.ZERO or pos.y < -1.0:
		return way
	const RIM := 1.45 # gut die Wurzel aus 2: Die Ellipse schließt die Ecken ein
	for stair: Array in stairs:
		var area := Line.entrance(stair).grow(0.6)
		var half := area.size / 2.0
		var here := (Vector2(pos.x, pos.z) - area.get_center()) / half
		var far := here.length()
		if far > 2.4:
			continue
		var ahead := (way / half).normalized()
		var miss := here.cross(ahead)
		if here.dot(ahead) >= 0.0 or absf(miss) >= RIM:
			continue
		var along := Vector2(-here.y, here.x) * (1.0 if miss >= 0.0 else -1.0)
		return ((along + here * maxf(0.0, RIM - far) * 1.5) * half).normalized()
	return way
