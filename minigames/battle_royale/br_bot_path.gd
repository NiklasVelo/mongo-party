extends RefCounted
## Wegfindung der Testbots auf der großen Insel von Mongo Royale: Geradeaus bleiben sie dort in Burghof, Kühlturm oder hinter einem
## Hochhaus hängen und kommen zu spät in die Zone. Raster von 1 m, beim ersten Gebrauch einmal abgetastet (nur auf Rechnern mit Bot).

const BrMap := preload("res://minigames/battle_royale/br_map.gd")
const CELL := 1.0
## So weit vor sich zielt der Bot auf seinem Weg, und so weit darf er davon abkommen, bevor er neu sucht
const AHEAD := 2.0
const ASTRAY := 7.0

var _map: BrMap
var _grid := AStarGrid2D.new()
var _ready := false
var _path := PackedVector2Array()
var _goal := Vector2.INF
var _next := 0


func _init(map: BrMap) -> void:
	_map = map


## Richtung zum Ziel (x/z), um Hindernisse herum. Nur im Physik-Schritt.
func way(from: Vector2, to: Vector2, space: PhysicsDirectSpaceState3D) -> Vector2:
	if not _ready:
		_scan(space)
	if _goal.distance_to(to) > 12.0 or _path.is_empty() or _path[_next].distance_to(from) > ASTRAY:
		_goal = to
		_next = 0
		_path = _grid.get_point_path(_free_near(from), _free_near(to), true)
	while _next < _path.size() - 1 and _path[_next].distance_to(from) < AHEAD:
		_next += 1
	return (_path[_next] - from).normalized() if not _path.is_empty() else (to - from).normalized()


func _cell(p: Vector2) -> Vector2i:
	return Vector2i(((p - _map.area().position) / CELL).round()).clamp(Vector2i.ZERO, _grid.region.size - Vector2i.ONE)


func _free_near(p: Vector2) -> Vector2i:
	var middle := _cell(p)
	for reach in 12:
		for iz in range(-reach, reach + 1):
			for ix in range(-reach, reach + 1):
				var at := middle + Vector2i(ix, iz)
				if maxi(absi(ix), absi(iz)) == reach and _grid.is_in_boundsv(at) and not _grid.is_point_solid(at):
					return at
	return middle


## Gesperrt: Wasser, Steilhang, Treppenlöcher und wo keine Figur steht. Gefragt wird nur, wo überhaupt etwas steht.
func _scan(space: PhysicsDirectSpaceState3D) -> void:
	_ready = true
	var area := _map.area()
	var n := int(area.size.x / CELL)
	_grid.region = Rect2i(0, 0, n, n)
	_grid.cell_size = Vector2(CELL, CELL)
	_grid.offset = area.position # Punkte auf ganzen Metern: Dort sitzen die Türen, zwischen den Punkten passte niemand hindurch
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()
	var busy := PackedByteArray()
	busy.resize(n * n)
	for print: Rect2 in _map.footprints():
		var box := Rect2i(Rect2(((print.position - area.position) / CELL).floor(), Vector2.ZERO).expand(((print.end - area.position) / CELL).ceil())).grow(1).intersection(_grid.region)
		for iz in range(box.position.y, box.end.y):
			for ix in range(box.position.x, box.end.x):
				busy[iz * n + ix] = 1
	var shape := CapsuleShape3D.new()
	shape.radius = 0.42
	shape.height = 1.2
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1
	for iz in n:
		for ix in n:
			var p := Vector2(ix, iz) * CELL + _grid.offset
			var y := _map.ground_y(p.x, p.y)
			var solid := y < 0.1 or absf(_map.ground_y(p.x + 0.7, p.y) - y) > 0.65 or absf(_map.ground_y(p.x, p.y + 0.7) - y) > 0.65 or _map.is_hole(p.x, p.y)
			if not solid and busy[iz * n + ix] == 1:
				query.transform.origin = Vector3(p.x, y + 1.2, p.y)
				solid = not space.intersect_shape(query, 1).is_empty()
			if solid:
				_grid.set_point_solid(Vector2i(ix, iz))
