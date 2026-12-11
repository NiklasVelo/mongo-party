extends RefCounted
## Karte für das Scharfschützen-Spiel: 84 x 84 m, punktsymmetrisch zur Mitte.
## HALF enthält eine Hälfte, jedes Objekt wird zusätzlich an der Mitte gespiegelt
## (x, z) -> (-x, -z). CENTER liegt genau in der Mitte und wird nicht gespiegelt.
##
## Ein Block: [Unterkante-Mitte Vector3, Größe Vector3, Farbe, Drehung um Y, Neigung um X]
## Häuser: [Mitte Vector3, Breite, Tiefe, Tür-Seite "n"/"s"/"w"/"o"]
## Alles liegt auf Ebene 1 ("Level"), damit Figuren und Schüsse damit kollidieren.

const HALF_SIZE := 42.0
const WALL_HEIGHT := 3.0
const WALL_THICK := 0.4

const GRASS := Color(0.42, 0.55, 0.32)
const STONE := Color(0.62, 0.58, 0.52)
const HOUSE := Color(0.8, 0.68, 0.52)
const ROOF := Color(0.58, 0.3, 0.25)
const CRATE := Color(0.62, 0.43, 0.22)
const HEDGE := Color(0.26, 0.5, 0.26)
const ROCK := Color(0.5, 0.5, 0.53)
const WOOD := Color(0.45, 0.32, 0.2)
const LEAVES := Color(0.3, 0.58, 0.3)
const CONTAINER_RED := Color(0.65, 0.25, 0.2)
const CONTAINER_BLUE := Color(0.22, 0.38, 0.6)
const RUST := Color(0.5, 0.35, 0.28)
const METAL := Color(0.42, 0.44, 0.48)
const HAY := Color(0.85, 0.75, 0.4)

const RAMP_TILT := -0.497 # ca. 28,5°: höheres Ende Richtung +Z

## Eine Kartenhälfte (wird gespiegelt).
const HALF: Array = [
	# Aussichtsturm mit Rampe und Geländer
	[Vector3(28, 0, 6.2), Vector3(0.5, 3.5, 0.5), WOOD, 0.0, 0.0],
	[Vector3(31.8, 0, 6.2), Vector3(0.5, 3.5, 0.5), WOOD, 0.0, 0.0],
	[Vector3(28, 0, 9.8), Vector3(0.5, 3.5, 0.5), WOOD, 0.0, 0.0],
	[Vector3(31.8, 0, 9.8), Vector3(0.5, 3.5, 0.5), WOOD, 0.0, 0.0],
	[Vector3(29.9, 3.5, 8), Vector3(4.4, 0.3, 4.4), WOOD, 0.0, 0.0],
	[Vector3(29.9, 3.8, 10.05), Vector3(4.4, 1.1, 0.3), WOOD, 0.0, 0.0],
	[Vector3(27.85, 3.8, 8), Vector3(0.3, 1.1, 4.4), WOOD, 0.0, 0.0],
	[Vector3(31.95, 3.8, 8), Vector3(0.3, 1.1, 4.4), WOOD, 0.0, 0.0],
	[Vector3(29.9, 1.75, 2.3), Vector3(1.8, 0.3, 8.2), WOOD, 0.0, RAMP_TILT],
	# Lange Mauer mit Lücke
	[Vector3(-12.5, 0, 14), Vector3(7, 2.6, 0.6), STONE, 0.0, 0.0],
	[Vector3(-2.5, 0, 14), Vector3(7, 2.6, 0.6), STONE, 0.0, 0.0],
	# Mauer quer zur Mittellinie
	[Vector3(18, 0, 0), Vector3(0.6, 2.6, 6), STONE, 0.0, 0.0],
	# Hecken
	[Vector3(9, 0, 18), Vector3(1.2, 2.6, 7), HEDGE, 0.0, 0.0],
	[Vector3(-8, 0, 31), Vector3(8, 2.6, 1.2), HEDGE, 0.0, 0.0],
	[Vector3(38, 0, 32), Vector3(1.2, 2.6, 6), HEDGE, 0.0, 0.0],
	# Kisten (teils gestapelt)
	[Vector3(2, 0, 24), Vector3(1.6, 1.6, 1.6), CRATE, 0.0, 0.0],
	[Vector3(3.7, 0, 24.2), Vector3(1.6, 1.6, 1.6), CRATE, 0.3, 0.0],
	[Vector3(2.4, 1.6, 24.1), Vector3(1.6, 1.6, 1.6), CRATE, 0.15, 0.0],
	[Vector3(2.8, 0, 25.9), Vector3(1.6, 1.6, 1.6), CRATE, 0.0, 0.0],
	[Vector3(-34, 0, 6), Vector3(1.6, 1.6, 1.6), CRATE, 0.0, 0.0],
	[Vector3(-34, 0, 7.7), Vector3(1.6, 1.6, 1.6), CRATE, 0.2, 0.0],
	[Vector3(-34, 1.6, 6.8), Vector3(1.6, 1.6, 1.6), CRATE, 0.0, 0.0],
	[Vector3(14, 0, 6), Vector3(1.6, 1.6, 1.6), CRATE, 0.0, 0.0],
	[Vector3(15.7, 0, 6.4), Vector3(1.6, 1.6, 1.6), CRATE, 0.4, 0.0],
	[Vector3(14.6, 1.6, 6.2), Vector3(1.6, 1.6, 1.6), CRATE, 0.1, 0.0],
	# Felsen
	[Vector3(-16, 0, 5), Vector3(5, 3.2, 3.5), ROCK, 0.3, 0.0],
	[Vector3(36, 0, 22), Vector3(3, 2.6, 6), ROCK, -0.2, 0.0],
	[Vector3(-37, 0, 30), Vector3(4, 3.0, 4), ROCK, 0.5, 0.0],
	[Vector3(-24, 0, 12), Vector3(3, 2.4, 2.5), ROCK, 0.0, 0.0],
	# Bäume (Stamm + Krone)
	[Vector3(-6, 0, 21), Vector3(0.6, 3.2, 0.6), WOOD, 0.0, 0.0],
	[Vector3(-6, 3.0, 21), Vector3(3.2, 2.4, 3.2), LEAVES, 0.0, 0.0],
	[Vector3(26, 0, 18), Vector3(0.6, 3.2, 0.6), WOOD, 0.0, 0.0],
	[Vector3(26, 3.0, 18), Vector3(3.2, 2.4, 3.2), LEAVES, 0.0, 0.0],
	[Vector3(-30, 0, 20), Vector3(0.6, 3.2, 0.6), WOOD, 0.0, 0.0],
	[Vector3(-30, 3.0, 20), Vector3(3.2, 2.4, 3.2), LEAVES, 0.0, 0.0],
	# Container
	[Vector3(-16, 0, 20), Vector3(6, 2.6, 2.5), CONTAINER_RED, 0.2, 0.0],
	[Vector3(36, 0, -2), Vector3(2.5, 2.6, 6), CONTAINER_BLUE, 0.0, 0.0],
	[Vector3(-26, 0, 36), Vector3(6, 2.6, 2.5), CONTAINER_BLUE, 0.0, 0.0],
	[Vector3(-26, 2.6, 36), Vector3(6, 2.6, 2.5), CONTAINER_RED, 0.05, 0.0],
	# Autowrack (Unterteil + Kabine)
	[Vector3(12, 0, 28), Vector3(4.2, 1.5, 2.0), RUST, 0.4, 0.0],
	[Vector3(12.2, 1.5, 28), Vector3(2.2, 1.0, 1.8), RUST, 0.4, 0.0],
	# Schuppen
	[Vector3(-9, 0, 8), Vector3(4, 2.8, 3), WOOD, 0.0, 0.0],
	[Vector3(-9, 2.8, 8), Vector3(4.6, 0.25, 3.6), ROOF, 0.0, 0.0],
	# Heuballen
	[Vector3(30, 0, 26), Vector3(2.4, 1.4, 1.6), HAY, 0.0, 0.0],
	[Vector3(30.3, 1.4, 26), Vector3(2.4, 1.4, 1.6), HAY, 0.2, 0.0],
	[Vector3(32.6, 0, 26.4), Vector3(2.4, 1.4, 1.6), HAY, -0.3, 0.0],
	# Fässer
	[Vector3(6, 0, 10), Vector3(0.8, 1.2, 0.8), METAL, 0.0, 0.0],
	[Vector3(6.9, 0, 10.4), Vector3(0.8, 1.2, 0.8), METAL, 0.3, 0.0],
	[Vector3(6.4, 0, 11.3), Vector3(0.8, 1.2, 0.8), METAL, 0.0, 0.0],
	[Vector3(6.5, 1.2, 10.6), Vector3(0.8, 1.2, 0.8), METAL, 0.6, 0.0],
	# Weitere Kisten
	[Vector3(-28, 0, 4), Vector3(1.6, 1.6, 1.6), CRATE, 0.0, 0.0],
	[Vector3(-26.3, 0, 4.3), Vector3(1.6, 1.6, 1.6), CRATE, 0.2, 0.0],
	[Vector3(-27.2, 1.6, 4.1), Vector3(1.6, 1.6, 1.6), CRATE, 0.0, 0.0],
	[Vector3(26, 0, 38), Vector3(1.6, 1.6, 1.6), CRATE, 0.0, 0.0],
	[Vector3(26, 1.6, 38), Vector3(1.6, 1.6, 1.6), CRATE, 0.3, 0.0],
	# Mauerreste und weitere Hecken
	[Vector3(0, 0, 9.5), Vector3(4, 2.2, 0.5), STONE, 0.0, 0.0],
	[Vector3(-33, 0, 13), Vector3(1.2, 2.6, 5), HEDGE, 0.0, 0.0],
	[Vector3(20, 0, 12), Vector3(6, 2.6, 1.2), HEDGE, 0.0, 0.0],
	[Vector3(-9, 0, 1), Vector3(3, 2.6, 2.5), ROCK, 0.4, 0.0],
	# Weitere Bäume
	[Vector3(12, 0, 34), Vector3(0.6, 3.2, 0.6), WOOD, 0.0, 0.0],
	[Vector3(12, 3.0, 34), Vector3(3.2, 2.4, 3.2), LEAVES, 0.0, 0.0],
	[Vector3(-14, 0, 27), Vector3(0.6, 3.2, 0.6), WOOD, 0.0, 0.0],
	[Vector3(-14, 3.0, 27), Vector3(3.2, 2.4, 3.2), LEAVES, 0.0, 0.0],
	[Vector3(37, 0, 12), Vector3(0.6, 3.2, 0.6), WOOD, 0.0, 0.0],
	[Vector3(37, 3.0, 12), Vector3(3.2, 2.4, 3.2), LEAVES, 0.0, 0.0],
	# Säulen am Platz in der Mitte
	[Vector3(5, 0, 5), Vector3(1.2, 4, 1.2), STONE, 0.0, 0.0],
	[Vector3(-5, 0, 5), Vector3(1.2, 4, 1.2), STONE, 0.0, 0.0],
]

## Häuser einer Hälfte (werden gespiegelt). Fenster auf Augenhöhe, eine Tür.
const HOUSES: Array = [
	[Vector3(-24, 0, 26), 9.0, 8.0, "n"],
	[Vector3(22, 0, 30), 8.0, 8.0, "w"],
	[Vector3(-2, 0, -36.5), 7.0, 6.0, "s"], # nah am Rand der anderen Hälfte
]

## Genau in der Mitte (nicht gespiegelt): Brunnen.
const CENTER: Array = [
	[Vector3(0, 0, 0), Vector3(5, 1.3, 5), STONE, 0.0, 0.0],
	[Vector3(0, 1.3, 0), Vector3(1.4, 1.8, 1.4), STONE, 0.0, 0.0],
]

## Teich einer Hälfte (wird gespiegelt): Mitte, Halbachsen x/z. Flach, man kann durchwaten.
const POND_CENTER := Vector3(18, 0, 20)
const POND_RADII := Vector2(5.0, 4.0)
const SAND := Color(0.68, 0.62, 0.44)
const REED := Color(0.42, 0.55, 0.25)
const WaterShader := preload("res://minigames/flieger/water.gdshader")

## Startpunkte einer Hälfte (werden gespiegelt -> 10 Stück).
const SPAWNS_HALF: Array[Vector3] = [
	Vector3(-34, 0, 37), Vector3(-12, 0, 38), Vector3(12, 0, 39),
	Vector3(36, 0, 38), Vector3(-39, 0, 15),
]
## Zusätzlicher Startpunkt je Hälfte, wenn die zehn nicht reichen.
const SPAWN_EXTRA := Vector3(39, 0, 12)

var _materials: Dictionary = {}
## Grundrisse aller Blöcke als [Rect2 (x/z), Unterkante, Oberkante] für die Startplatz-Suche.
var footprints: Array = []


## Baut die Karte unter parent auf.
func build(parent: Node3D) -> void:
	var ground := Vector3(0, -0.5, 0)
	_add_block(parent, ground, Vector3(HALF_SIZE * 2 + 4, 0.5, HALF_SIZE * 2 + 4), GRASS, 0.0, 0.0, false)
	# Außenmauern
	var h := HALF_SIZE + 0.5
	for side in [Vector3(0, 0, h), Vector3(0, 0, -h)]:
		_add_block(parent, side, Vector3(h * 2 + 1, 6, 1), STONE, 0.0, 0.0)
	for side in [Vector3(h, 0, 0), Vector3(-h, 0, 0)]:
		_add_block(parent, side, Vector3(1, 6, h * 2 + 1), STONE, 0.0, 0.0)
	for block: Array in CENTER:
		_add_block(parent, block[0], block[1], block[2], block[3], block[4])
	for block: Array in HALF:
		_add_block(parent, block[0], block[1], block[2], block[3], block[4])
		_add_block(parent, mirror(block[0]), block[1], block[2], block[3] + PI, block[4])
	for house: Array in HOUSES:
		_add_house(parent, house[0], house[1], house[2], house[3], false)
		_add_house(parent, mirror(house[0]), house[1], house[2], house[3], true)
	_add_pond(parent, POND_CENTER, 0.0)
	_add_pond(parent, mirror(POND_CENTER), PI)


## Kleiner Teich: Sandrand, Wasserfläche mit Wellen-Shader, Schilf und Steine.
func _add_pond(parent: Node3D, center: Vector3, turn: float) -> void:
	var pond := Node3D.new()
	pond.position = center
	pond.rotation.y = turn
	parent.add_child(pond)
	var rim := MeshInstance3D.new()
	rim.mesh = _pond_mesh(POND_RADII + Vector2(1.1, 1.1), 0.02, 2)
	rim.material_override = _material(SAND)
	pond.add_child(rim)
	var water := MeshInstance3D.new()
	water.mesh = _pond_mesh(POND_RADII, 0.07, 6)
	var mat := ShaderMaterial.new()
	mat.shader = WaterShader
	mat.set_shader_parameter("wave_scale", 9.0)
	mat.set_shader_parameter("wave_height", 0.04)
	mat.set_shader_parameter("wave_speed", 1.0)
	mat.set_shader_parameter("deep_color", Color(0.14, 0.36, 0.5))
	mat.set_shader_parameter("shallow_color", Color(0.24, 0.52, 0.66))
	water.material_override = mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pond.add_child(water)
	# Schilf am Ufer (nur Optik) und zwei Steine als kleine Deckung
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in 18:
		var angle := rng.randf_range(-0.9, 1.4)
		var edge := Vector3(cos(angle) * POND_RADII.x, 0, sin(angle) * POND_RADII.y) * rng.randf_range(0.85, 1.05)
		var reed := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.08, rng.randf_range(0.8, 1.5), 0.08)
		reed.mesh = box
		reed.material_override = _material(REED)
		reed.position = edge + Vector3(0, box.size.y / 2.0, 0)
		reed.rotation = Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2))
		pond.add_child(reed)
	var world := pond.global_transform if pond.is_inside_tree() else Transform3D(Basis(Vector3.UP, turn), center)
	for local: Vector3 in [Vector3(-POND_RADII.x - 0.6, 0, -1.2), Vector3(POND_RADII.x * 0.3, 0, -POND_RADII.y - 0.8)]:
		_add_block(parent, world * local, Vector3(1.6, 1.0, 1.3), ROCK, turn + 0.4, 0.0)


## Flache, unregelmäßige Ellipse aus Ringen (damit der Shader Wellen heben kann).
func _pond_mesh(radii: Vector2, y: float, rings: int) -> ArrayMesh:
	const SEGMENTS := 28
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points: Array = [] # [Ring][Segment]
	for r in rings + 1:
		var row: Array[Vector3] = []
		var k := float(r) / rings
		for i in SEGMENTS:
			var a := TAU * i / SEGMENTS
			var wobble := 1.0 + 0.08 * sin(a * 3.0 + 1.0) + 0.05 * sin(a * 5.0)
			row.append(Vector3(cos(a) * radii.x, y, sin(a) * radii.y) * Vector3(k * wobble, 1, k * wobble))
		points.append(row)
	st.set_normal(Vector3.UP)
	for r in rings:
		for i in SEGMENTS:
			var j := (i + 1) % SEGMENTS
			var a: Vector3 = points[r][i]
			var b: Vector3 = points[r][j]
			var c: Vector3 = points[r + 1][i]
			var d: Vector3 = points[r + 1][j]
			# Godot: Vorderseite im Uhrzeigersinn (von oben gesehen)
			for v in [a, c, d, a, d, b]:
				st.add_vertex(v)
	return st.commit()


## Alle 10 Startpunkte, ab 11 Spielern 12.
static func spawn_points(player_count := 0) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for p in SPAWNS_HALF:
		result.append(p)
		result.append(mirror(p))
	if player_count > result.size():
		result.append(SPAWN_EXTRA)
		result.append(mirror(SPAWN_EXTRA))
	return result


static func mirror(p: Vector3) -> Vector3:
	return Vector3(-p.x, p.y, -p.z)


## Ist an dieser Stelle (x/z) Platz für eine Figur?
func is_free(pos: Vector3) -> bool:
	if absf(pos.x) > HALF_SIZE - 1.5 or absf(pos.z) > HALF_SIZE - 1.5:
		return false
	for entry: Array in footprints:
		var rect: Rect2 = entry[0]
		if entry[1] < 2.0 and entry[2] > 0.3 and rect.grow(0.6).has_point(Vector2(pos.x, pos.z)):
			return false
	return true


## Nächster freier Platz um pos (spiralförmige Suche).
func find_free(pos: Vector3) -> Vector3:
	if is_free(pos):
		return pos
	for ring in range(1, 12):
		for i in 12:
			var angle := TAU * i / 12.0
			var candidate := pos + Vector3(cos(angle), 0, sin(angle)) * ring * 1.0
			if is_free(candidate):
				return candidate
	return pos


func _add_block(parent: Node3D, bottom: Vector3, size: Vector3, color: Color, rot_y: float, tilt: float,
		record := true) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = bottom + Vector3(0, size.y / 2.0, 0)
	body.basis = Basis(Vector3.UP, rot_y) * Basis(Vector3.RIGHT, tilt)
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.material_override = _material(color)
	body.add_child(mesh_instance)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)
	if record:
		# Grundriss (bei Drehung großzügig als umschließendes Quadrat)
		var extent := Vector2(size.x, size.z) / 2.0
		if rot_y != 0.0 and fmod(absf(rot_y), PI) > 0.01:
			var r := extent.length()
			extent = Vector2(r, r)
		footprints.append([Rect2(Vector2(bottom.x, bottom.z) - extent, extent * 2.0), bottom.y, bottom.y + size.y])


## Haus mit Fenstern auf Augenhöhe, einer Tür und Flachdach. mirrored dreht die Tür mit.
func _add_house(parent: Node3D, center: Vector3, width: float, depth: float, door: String, mirrored: bool) -> void:
	if mirrored:
		door = { "n": "s", "s": "n", "w": "o", "o": "w" }[door]
	var hw := width / 2.0
	var hd := depth / 2.0
	_add_wall(parent, center + Vector3(0, 0, -hd), width, true, door == "n")
	_add_wall(parent, center + Vector3(0, 0, hd), width, true, door == "s")
	_add_wall(parent, center + Vector3(-hw, 0, 0), depth, false, door == "w")
	_add_wall(parent, center + Vector3(hw, 0, 0), depth, false, door == "o")
	_add_block(parent, center + Vector3(0, WALL_HEIGHT, 0), Vector3(width + 0.6, 0.3, depth + 0.6), ROOF, 0.0, 0.0, false)


## Wand mit Tür (1,6 m breit) oder Fenster (1,6 m breit, 1,1–2,0 m hoch) in der Mitte.
func _add_wall(parent: Node3D, center: Vector3, length: float, along_x: bool, is_door: bool) -> void:
	var gap := 1.6
	var side := (length - gap) / 2.0
	var offset := gap / 2.0 + side / 2.0
	var pieces: Array = [] # [Versatz entlang der Wand, Höhe unten, Länge, Höhe]
	if is_door:
		pieces = [[-offset, 0.0, side, WALL_HEIGHT], [offset, 0.0, side, WALL_HEIGHT], [0.0, 2.4, gap, 0.6]]
	else:
		pieces = [[0.0, 0.0, length, 1.1], [0.0, 2.0, length, 1.0],
				[-offset, 1.1, side, 0.9], [offset, 1.1, side, 0.9]]
	for piece: Array in pieces:
		var along: float = piece[0]
		var pos := center + (Vector3(along, piece[1], 0) if along_x else Vector3(0, piece[1], along))
		var size := Vector3(piece[2], piece[3], WALL_THICK) if along_x else Vector3(WALL_THICK, piece[3], piece[2])
		_add_block(parent, pos, size, HOUSE, 0.0, 0.0)


## Große Flächen bekommen den Oberflächen-Shader (Farbe -> Art), der Rest bleibt schlicht.
func _material(color: Color) -> Material:
	var kinds := {
		GRASS: SurfaceMaterial.Kind.GRASS, STONE: SurfaceMaterial.Kind.STONE,
		ROCK: SurfaceMaterial.Kind.STONE, HOUSE: SurfaceMaterial.Kind.PLASTER,
		CRATE: SurfaceMaterial.Kind.WOOD, WOOD: SurfaceMaterial.Kind.WOOD,
		HEDGE: SurfaceMaterial.Kind.FOLIAGE, LEAVES: SurfaceMaterial.Kind.FOLIAGE,
		SAND: SurfaceMaterial.Kind.DIRT, REED: SurfaceMaterial.Kind.FOLIAGE,
	}
	if kinds.has(color):
		return SurfaceMaterial.make(color, kinds[color], 0.0)
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.9
		_materials[color] = mat
	return _materials[color]
