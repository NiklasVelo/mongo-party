extends RefCounted
## Wegenetz der Testbots im Lasertag: ein feines Raster, in dem alles gesperrt ist, was einer Figur im Weg steht:
## Wände, Kisten, Säulen, Mauerwinkel, Brüstungen. Es liest nur die fertigen Kollisionskörper der Karte und ändert
## nichts an ihr. Gebaut wird es erst, wenn ein Bot den ersten Weg sucht (LaserMap.bot_paths), Spieler brauchen es nicht.

## Fein genug für die engsten Lücken neben den Kisten: Mit 0,2 m wäre die kleine Arena in drei Teile getrennt.
const STEP := 0.15
## Abstand der Figurmitte zu jedem Hindernis: Radius der Figur (0,35 m) und etwas Luft
const CLEARANCE := 0.37
## Näher als das ist es eng: möglichst meiden, und dort Punkt für Punkt gehen statt abzukürzen
const ROOM := 0.55
const TIGHT_WEIGHT := 2.0
## Was höher anfängt, stört nicht (Türsturz) ...
const HEAD := 1.9
## ... und was niedriger aufhört auch nicht (Boden).
const FEET := 0.1
## Über das Podest nur, wenn der Weg dorthin führt, nicht als Abkürzung
const PODIUM_WEIGHT := 4.0

var _grid := AStarGrid2D.new()
var _size := 0


## body: Kollision der Karte, half: halbe Kantenlänge. podium: halbe Breite des Podests, ramp: halbe Breite und Länge
## der Rampen (sie steigen in Richtung z an).
func _init(body: Node3D, half: float, podium: float, ramp: Vector2) -> void:
	_size = roundi(half * 2.0 / STEP)
	_grid.region = Rect2i(0, 0, _size, _size)
	_grid.cell_size = Vector2(STEP, STEP)
	_grid.offset = Vector2.ONE * (STEP / 2.0 - half)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()
	for node in body.get_children():
		var shape := node as CollisionShape3D
		var size := (shape.shape as BoxShape3D).size
		var at := shape.transform
		if at.basis.y.y < 0.999:
			continue # Rampe: begehbar, die Kanten kommen unten dazu
		if at.origin.y - size.y / 2.0 >= HEAD or at.origin.y + size.y / 2.0 <= FEET:
			continue
		if Vector2(at.origin.x, at.origin.z).is_zero_approx() and size.x >= podium * 2.0:
			continue # Podest: oben begehbar
		_block(Vector2(at.origin.x, at.origin.z), Vector2(size.x, size.z) / 2.0, Vector2(at.basis.x.x, at.basis.x.z))
	# Kanten, über die man nicht hinauf- oder hinunterläuft: Seiten der Rampen und das Podest neben ihnen
	for s: float in [-1.0, 1.0]:
		for side: float in [-1.0, 1.0]:
			_block(Vector2(side * ramp.x, s * (podium + ramp.y / 2.0)), Vector2(0.0, ramp.y / 2.0))
			_block(Vector2(side * (ramp.x + podium) / 2.0, s * podium), Vector2((podium - ramp.x) / 2.0, 0.0))
	_grid.fill_weight_scale_region(Rect2i(_cell(Vector2(-podium, -podium - ramp.y)),
			_cell(Vector2(podium, podium + ramp.y)) - _cell(Vector2(-podium, -podium - ramp.y)) + Vector2i.ONE), PODIUM_WEIGHT)


## Sperrt ein (gedrehtes) Rechteck samt Abstand. axis: Richtung seiner ersten Seite.
func _block(center: Vector2, half: Vector2, axis := Vector2.RIGHT) -> void:
	var reach := Vector2.ONE * (half.length() + ROOM)
	var from := _cell(center - reach)
	var to := _cell(center + reach)
	for x in range(from.x, to.x + 1):
		for y in range(from.y, to.y + 1):
			var id := Vector2i(x, y)
			var d := _grid.get_point_position(id) - center
			var outside := Vector2(absf(d.dot(axis)), absf(d.dot(axis.orthogonal()))) - half
			var distance := outside.max(Vector2.ZERO).length()
			if distance < CLEARANCE:
				_grid.set_point_solid(id)
			elif distance < ROOM:
				_grid.set_point_weight_scale(id, TIGHT_WEIGHT)


func _cell(at: Vector2) -> Vector2i:
	return Vector2i(((at - _grid.offset) / STEP).round()).clampi(0, _size - 1)


func is_free(at: Vector2) -> bool:
	return not _grid.is_point_solid(_cell(at))


## Kommt eine Figur mit genug Platz geradeaus von a nach b? (Podest und Rampen zählen als eng.)
func is_clear(a: Vector2, b: Vector2) -> bool:
	var steps := ceili(a.distance_to(b) / (STEP / 2.0))
	for i in steps + 1:
		var id := _cell(a.lerp(b, float(i) / maxi(1, steps)))
		if _grid.is_point_solid(id) or _grid.get_point_weight_scale(id) > 1.0:
			return false
	return true


## Weg als dichte Punktfolge. Steht der Bot an einer Wand oder liegt das Ziel an einer, gilt das nächste freie Feld.
## Führt kein Weg hin (hinter einem Mauerwinkel an der Wand, dort kommt man nur springend hinein), endet er so nah wie möglich.
func find(from: Vector2, to: Vector2) -> PackedVector2Array:
	return _grid.get_point_path(_nearest_free(from), _nearest_free(to), true)


func _nearest_free(at: Vector2) -> Vector2i:
	var middle := _cell(at)
	var best := middle
	var best_distance := INF
	for ring in 20: # 3 m
		for x in range(maxi(0, middle.x - ring), mini(_size - 1, middle.x + ring) + 1):
			for y in range(maxi(0, middle.y - ring), mini(_size - 1, middle.y + ring) + 1):
				var id := Vector2i(x, y)
				var distance := _grid.get_point_position(id).distance_to(at)
				if distance < best_distance and not _grid.is_point_solid(id):
					best = id
					best_distance = distance
		if best_distance <= ring * STEP:
			break # weiter außen liegt nichts Näheres mehr
	return best
