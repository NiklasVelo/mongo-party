extends RefCounted
## Wegsuche auf einem Raster (AStarGrid2D) über der XZ-Ebene. Läuft ohne Physik und ohne
## Navigationsserver, gibt auf allen Rechnern dasselbe Ergebnis und braucht keinen Bake.

const CELL := 0.5

var _grid := AStarGrid2D.new()
var _origin := Vector2.ZERO
var _size := Vector2i.ZERO
var _bounds := Rect2()


## bounds: begehbare Fläche (x/z), obstacles: Rechtecke in x/z, margin: Abstand, den die Figur
## zu Hindernissen und Rand hält (ihr Radius plus etwas Luft).
func build(bounds: Rect2, obstacles: Array[Rect2], margin: float) -> void:
	_bounds = bounds
	_origin = bounds.position
	_size = Vector2i(ceili(bounds.size.x / CELL), ceili(bounds.size.y / CELL))
	_grid.region = Rect2i(Vector2i.ZERO, _size)
	_grid.cell_size = Vector2(CELL, CELL)
	_grid.offset = _origin + Vector2(CELL, CELL) * 0.5
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()
	var walkable := bounds.grow(-margin)
	for x in _size.x:
		for y in _size.y:
			var center := _origin + Vector2(x + 0.5, y + 0.5) * CELL
			var solid := not walkable.has_point(center)
			if not solid:
				for rect in obstacles:
					if rect.grow(margin).has_point(center):
						solid = true
						break
			if solid:
				_grid.set_point_solid(Vector2i(x, y), true)


func is_solid_at(pos: Vector3) -> bool:
	var cell := _cell_of(pos)
	return not _in_grid(cell) or _grid.is_point_solid(cell)


## Nächster begehbarer Punkt (pos selbst, wenn er frei ist).
func nearest_free(pos: Vector3) -> Vector3:
	if not is_solid_at(pos):
		return Vector3(pos.x, 0.0, pos.z)
	var start := _cell_of(pos)
	start = Vector2i(clampi(start.x, 0, _size.x - 1), clampi(start.y, 0, _size.y - 1))
	var best := Vector3(pos.x, 0.0, pos.z)
	var best_dist := INF
	for ring in range(1, maxi(_size.x, _size.y)):
		for x in range(start.x - ring, start.x + ring + 1):
			for y in range(start.y - ring, start.y + ring + 1):
				if maxi(absi(x - start.x), absi(y - start.y)) != ring:
					continue
				var cell := Vector2i(x, y)
				if not _in_grid(cell) or _grid.is_point_solid(cell):
					continue
				var p := _center_of(cell)
				var dist := Vector2(p.x - pos.x, p.z - pos.z).length()
				if dist < best_dist:
					best_dist = dist
					best = p
		if best_dist < INF and best_dist <= ring * CELL:
			break
	return best


## Weg von from nach to (Eckpunkte, geglättet). Ist das Ziel nicht begehbar, endet er am
## nächsten begehbaren Punkt. Leer, wenn es keinen Weg gibt.
func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var start := nearest_free(from)
	var goal := nearest_free(to)
	if line_clear(start, goal):
		return PackedVector3Array([goal])
	var cells := _grid.get_id_path(_cell_of(start), _cell_of(goal))
	if cells.is_empty():
		return PackedVector3Array()
	var points := PackedVector3Array()
	for cell in cells:
		points.append(_center_of(cell))
	points[points.size() - 1] = goal
	# Glätten: von jedem Punkt so weit springen, wie die Sichtlinie frei ist
	var result := PackedVector3Array()
	var index := 0
	var here := start
	while index < points.size() - 1:
		var next := index + 1
		for k in range(points.size() - 1, index, -1):
			if line_clear(here, points[k]):
				next = k
				break
		result.append(points[next])
		here = points[next]
		index = next
	return result


## Ist die Strecke zwischen a und b frei von Hindernissen?
func line_clear(a: Vector3, b: Vector3) -> bool:
	var length := Vector2(b.x - a.x, b.z - a.z).length()
	var steps := maxi(1, ceili(length / (CELL * 0.5)))
	for i in steps + 1:
		if is_solid_at(a.lerp(b, float(i) / steps)):
			return false
	return true


func _cell_of(pos: Vector3) -> Vector2i:
	return Vector2i(floori((pos.x - _origin.x) / CELL), floori((pos.z - _origin.y) / CELL))


func _center_of(cell: Vector2i) -> Vector3:
	return Vector3(_origin.x + (cell.x + 0.5) * CELL, 0.0, _origin.y + (cell.y + 0.5) * CELL)


func _in_grid(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < _size.x and cell.y < _size.y
