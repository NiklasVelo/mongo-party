extends RefCounted
## Eine Karte der Scharfschützen: baut den Plan aus sniper_karten.gd auf und kennt Startplätze, freie Stellen und
## Wege. Alles 84 x 84 m und aus fester Saat, also auf allen Rechnern gleich. Der Vorspann (ui/splash_screen.gd)
## fliegt ebenfalls über den Bauernhof.

const Karten := preload("res://minigames/scharfschuetzen/sniper_karten.gd")
const Bau := preload("res://minigames/scharfschuetzen/sniper_bau.gd")

const HALF_SIZE := 42.0
## Raster der Wegesuche in Metern.
const CELL := 0.5
## So viel Platz braucht eine Figur zur Wand (Radius 0,35 m und etwas Luft).
const BODY := 0.45

var id := "bauernhof"
## Grundrisse aus dem Baukasten: [Transform2D (Welt -> Teil), halbe Größe, unten, oben].
var footprints: Array = []
## Aufstiege zu den erhöhten Stellungen, je vom Boden bis zum Platz oben.
var climbs: Array[PackedVector3Array] = []
var _grid: AStarGrid2D
var _covers: PackedVector3Array = []


func build(parent: Node3D, map_id := "bauernhof") -> void:
	id = map_id
	var bau := Bau.new(parent)
	Karten.find(id)["plan"].build(bau)
	bau.finish()
	footprints = bau.footprints
	climbs = bau.climbs
	_grid = null
	_covers = []


## Zwölf Startplätze, von keinem sieht man einen anderen (tools/scharfschuetzen_karten_test.gd).
static func spawn_points(_player_count := 0, map_id := "bauernhof") -> Array[Vector3]:
	var result: Array[Vector3] = []
	result.assign(Karten.find(map_id)["plan"].SPAWNS)
	return result


## Ist an dieser Stelle (x/z) am Boden Platz für eine Figur?
func is_free(pos: Vector3, room := 0.6) -> bool:
	if absf(pos.x) > HALF_SIZE - 1.5 or absf(pos.z) > HALF_SIZE - 1.5:
		return false
	for entry: Array in footprints:
		if _blocks_way(entry):
			var local: Vector2 = entry[0] * Vector2(pos.x, pos.z)
			if absf(local.x) < entry[1].x + room and absf(local.y) < entry[1].y + room:
				return false
	return true


## Nächster freier Platz um pos (spiralförmige Suche).
func find_free(pos: Vector3) -> Vector3:
	if is_free(pos):
		return pos
	for ring in range(1, 24):
		for i in 12:
			var angle := TAU * i / 12.0
			var candidate := pos + Vector3(cos(angle), 0, sin(angle)) * ring * 0.5
			if is_free(candidate):
				return candidate
	return pos


static func _blocks_way(entry: Array) -> bool:
	return entry[2] < 1.9 and entry[3] > 0.3


# --- Wege -------------------------------------------------------------------------------------------------

## Begehbarer Boden als Raster; entsteht beim ersten Abruf (nur für Bots, Übersichtskarte und Tests).
func grid() -> AStarGrid2D:
	if _grid:
		return _grid
	_grid = AStarGrid2D.new()
	var edge := int((HALF_SIZE - 1.0) / CELL)
	_grid.region = Rect2i(-edge, -edge, edge * 2 + 1, edge * 2 + 1)
	_grid.cell_size = Vector2(CELL, CELL)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for entry: Array in footprints:
		if _blocks_way(entry):
			_each_cell(entry, BODY, func(cell: Vector2i) -> void: _grid.set_point_solid(cell))
	return _grid


## Ruft use(Zelle) für alle Zellen, die ein Grundriss (plus Rand) bedeckt.
func _each_cell(entry: Array, room: float, use: Callable) -> void:
	var to_world: Transform2D = entry[0].affine_inverse()
	var half: Vector2 = entry[1] + Vector2(room, room)
	var reach := Vector2(absf(to_world.x.x) * half.x + absf(to_world.y.x) * half.y, absf(to_world.x.y) * half.x + absf(to_world.y.y) * half.y)
	var from := Vector2i(((to_world.origin - reach) / CELL).ceil())
	var to := Vector2i(((to_world.origin + reach) / CELL).floor())
	var region := grid().region
	for x in range(maxi(from.x, region.position.x), mini(to.x, region.end.x - 1) + 1):
		for y in range(maxi(from.y, region.position.y), mini(to.y, region.end.y - 1) + 1):
			var local: Vector2 = entry[0] * (Vector2(x, y) * CELL)
			if absf(local.x) < half.x and absf(local.y) < half.y:
				use.call(Vector2i(x, y))


func cell_of(pos: Vector3) -> Vector2i:
	var cell := Vector2i(roundi(pos.x / CELL), roundi(pos.z / CELL))
	return cell.clamp(grid().region.position, grid().region.end - Vector2i.ONE)


## Nächste begehbare Zelle.
func open_cell(pos: Vector3) -> Vector2i:
	var cell := cell_of(pos)
	for ring in 12:
		for x in range(-ring, ring + 1):
			for y in range(-ring, ring + 1):
				var next := cell + Vector2i(x, y)
				if maxi(absi(x), absi(y)) == ring and grid().region.has_point(next) and not grid().is_point_solid(next):
					return next
	return cell


## Weg am Boden als Punkte in der Welt; leer, wenn es keinen gibt.
func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var result := PackedVector3Array()
	for p in grid().get_point_path(open_cell(from), open_cell(to)):
		result.append(Vector3(p.x, 0, p.y))
	return result


## Stellen am Boden direkt neben etwas, das mindestens mannshoch ist: dort sucht ein Bot Deckung.
func covers() -> PackedVector3Array:
	if _covers.is_empty():
		var near := {}
		for entry: Array in footprints:
			if entry[2] < 0.5 and entry[3] > 1.5:
				_each_cell(entry, BODY + 0.6, func(cell: Vector2i) -> void: near[cell] = true)
		for cell: Vector2i in near:
			if (cell.x + cell.y * 3) % 7 == 0 and not grid().is_point_solid(cell):
				_covers.append(Vector3(cell.x * CELL, 0, cell.y * CELL))
	return _covers


## Übersichtskarte von oben (Norden = -z oben): je höher ein Hindernis, desto heller.
func picture(ground: Color, pixels := 168) -> ImageTexture:
	var heights := {}
	for entry: Array in footprints:
		if entry[3] > 0.6:
			_each_cell(entry, 0.15, func(cell: Vector2i) -> void: heights[cell] = maxf(heights.get(cell, 0.0), entry[3]))
	var image := Image.create(pixels, pixels, false, Image.FORMAT_RGBA8)
	image.fill(ground)
	for cell: Vector2i in heights:
		var at := cell + Vector2i(pixels, pixels) / 2
		if Rect2i(0, 0, pixels, pixels).has_point(at):
			image.set_pixelv(at, ground.darkened(0.35).lerp(Color(0.95, 0.93, 1.0), clampf(heights[cell] / 6.0, 0.25, 0.9)))
	return ImageTexture.create_from_image(image)
