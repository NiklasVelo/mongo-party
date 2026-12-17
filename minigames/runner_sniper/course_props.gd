extends RefCounted
## Bausteine der Strecke „Sniper vs Runner“: Quader und Zylinder sammeln (gleiche Form und Farbe
## werden am Ende zu einem MultiMesh) und daraus Deckungen, Hindernisse und Kleinkram bauen.
##
## Alles wird im Rahmen `frame` gebaut: at(Ort, Drehung) setzen, dann lokale Maße benutzen.
## Deckungen: +Z zeigt zum Turm, der Runner steht bei -Z. Jede hat eine durchgehende Wand (_core),
## damit zwischen den Einzelteilen kein Schuss durchgeht; nach hinten steht nichts über 0,45 m vor.

const SAND := Color(0.78, 0.68, 0.48)
const CONCRETE := Color(0.62, 0.62, 0.6)
const WOOD := Color(0.5, 0.35, 0.2)
const PLANK := Color(0.66, 0.48, 0.28)
const PLASTER := Color(0.82, 0.72, 0.56)
const BRICK := Color(0.66, 0.32, 0.24)
const GRAVEL := Color(0.5, 0.48, 0.45)
const MUD := Color(0.27, 0.19, 0.12)
const HAY := Color(0.88, 0.74, 0.34)
const LEAF := Color(0.33, 0.52, 0.24)
const STEEL := Color(0.42, 0.45, 0.5)
const DARK := Color(0.16, 0.16, 0.18)
const WHITE := Color(0.92, 0.92, 0.9)
const YELLOW := Color(0.95, 0.7, 0.15)
const ORANGE := Color(0.85, 0.4, 0.15)
const RED := Color(0.8, 0.28, 0.22)
const BLUE := Color(0.25, 0.5, 0.75)
const GREEN := Color(0.35, 0.6, 0.35)
const SANDBAG := Color(0.66, 0.6, 0.42)
const BRIGHT: Array[Color] = [RED, YELLOW, BLUE, GREEN]

var frame := Transform3D.IDENTITY
var rng := RandomNumberGenerator.new()

var _parent: Node3D
var _batches: Dictionary = {} # [runde Form, Farbe] -> Array[Transform3D]
var _materials: Dictionary = {}
var _cube := BoxMesh.new()
var _tube := CylinderMesh.new()


func _init(parent: Node3D) -> void:
	_parent = parent
	rng.seed = 1915 # überall dieselbe Karte
	_tube.top_radius = 0.5
	_tube.bottom_radius = 0.5
	_tube.height = 1.0
	_tube.radial_segments = 14
	_tube.rings = 1


## Rahmen für die nächsten Teile: Ort am Boden und Drehung.
func at(pos: Vector3, rot_y := 0.0) -> void:
	frame = Transform3D(Basis(Vector3.UP, rot_y), pos)


## Quader, bottom = Mitte der Unterseite.
func box(bottom: Vector3, size: Vector3, color: Color, solid := true, rot := Vector3.ZERO) -> void:
	var place := frame * Transform3D(Basis.from_euler(rot), bottom + Vector3(0, size.y / 2.0, 0))
	_collect(false, color, place, size)
	if solid:
		var shape := BoxShape3D.new()
		shape.size = size
		_body(shape, place, 1)


## Zylinder; rot dreht ihn um seine Mitte (Achse = Y).
func cylinder(center: Vector3, radius: float, height: float, color: Color, solid := true, rot := Vector3.ZERO) -> void:
	var place := frame * Transform3D(Basis.from_euler(rot), center)
	_collect(true, color, place, Vector3(radius * 2.0, height, radius * 2.0))
	if solid:
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		_body(shape, place, 1)


## Unsichtbarer Zaun, nur für Figuren.
func fence(bottom: Vector3, size: Vector3, layer: int) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_body(shape, frame * Transform3D(Basis.IDENTITY, bottom + Vector3(0, size.y / 2.0, 0)), layer)


func _body(shape: Shape3D, place: Transform3D, layer: int) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	body.transform = place
	_parent.add_child(body)


func _collect(is_round: bool, color: Color, place: Transform3D, size: Vector3) -> void:
	var key := [is_round, color]
	if not _batches.has(key):
		_batches[key] = []
	_batches[key].append(Transform3D(place.basis.scaled_local(size), place.origin))


## Alle gesammelten Teile anzeigen (einmal am Ende).
func commit() -> void:
	for key: Array in _batches:
		var places: Array = _batches[key]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = _tube if key[0] else _cube
		multi.instance_count = places.size()
		for i in places.size():
			multi.set_instance_transform(i, places[i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		node.material_override = material(key[1])
		_parent.add_child(node)
	_batches.clear()


## Einzelner Quader an einem beweglichen Körper.
func attach_box(body: Node3D, center: Vector3, size: Vector3, color: Color, solid := true) -> void:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = material(color, true)
	node.position = center
	body.add_child(node)
	if solid:
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
		collision.position = center
		body.add_child(collision)


## moving: ohne Muster in Weltkoordinaten (das würde über bewegte Teile wandern).
func material(color: Color, moving := false) -> Material:
	var key := [color, moving]
	if not _materials.has(key):
		var kinds := {
			SAND: SurfaceMaterial.Kind.DIRT, GRAVEL: SurfaceMaterial.Kind.DIRT, MUD: SurfaceMaterial.Kind.DIRT,
			CONCRETE: SurfaceMaterial.Kind.STONE, BRICK: SurfaceMaterial.Kind.STONE,
			WOOD: SurfaceMaterial.Kind.WOOD, PLANK: SurfaceMaterial.Kind.WOOD,
			PLASTER: SurfaceMaterial.Kind.PLASTER, HAY: SurfaceMaterial.Kind.GRASS, LEAF: SurfaceMaterial.Kind.GRASS,
		}
		if kinds.has(color) and not moving:
			_materials[key] = SurfaceMaterial.make(color, kinds[color], 0.0)
		else:
			var mat := StandardMaterial3D.new()
			mat.albedo_color = color
			mat.roughness = 0.9
			_materials[key] = mat
	return _materials[key]


# --- Deckungen (Breite w, Höhe h) -----------------------------------------------------

## kind: Name der Bauart, siehe Course.FRONT / Course.BACK.
func cover(kind: String, w: float, h: float) -> void:
	match kind:
		"stall": _stall(w, h)
		"hay": _hay_cart(w, h)
		"barrels": _barrels(w, h, WOOD, PLANK)
		"drums": _barrels(w, h, BLUE, STEEL)
		"jars": _jars(w, h)
		"container": _container(w, h)
		"crates": _crates(w, h)
		"tires": _tires(w, h)
		"wall": _wall(w, h)
		"bricks": _bricks(w, h)
		"pipes": _pipes(w, h)
		"digger": _digger(w, h)
		"tarp": _tarp(w, h)


func _core(w: float, h: float, color: Color) -> void:
	box(Vector3.ZERO, Vector3(w, h, 0.3), color)


func _stall(w: float, h: float) -> void:
	_core(w, h, WOOD)
	var color := _bright()
	for i in roundi(w / 0.6): # Latten hinten
		box(Vector3(-w / 2.0 + 0.3 + i * 0.6, 0.1, -0.18), Vector3(0.08, h - 0.2, 0.06), PLANK, false)
	for sx: float in [-1.0, 1.0]:
		box(Vector3(sx * (w / 2.0 - 0.06), 0, 1.5), Vector3(0.12, h - 0.35, 0.12), PLANK)
	# Markise: gestreift, fällt zum Turm hin ab
	var stripes := 7
	for i in stripes:
		box(Vector3((i + 0.5) * w / stripes - w / 2.0, h - 0.22, 0.75), Vector3(w / stripes, 0.08, 1.9),
				color if i % 2 == 0 else WHITE, i == 3, Vector3(0.2, 0, 0))
	# Tresen mit Kisten voll Obst
	box(Vector3(0, 0, 1.0), Vector3(w - 0.5, 0.85, 0.6), PLANK)
	for i in 4:
		var x := -w / 2.0 + 0.75 + i * (w - 1.5) / 3.0
		box(Vector3(x, 0.85, 1.0), Vector3(0.62, 0.14, 0.5), WOOD, false)
		var fruit := _bright()
		for k in 6:
			box(Vector3(x - 0.2 + (k % 3) * 0.2, 0.97, 0.9 + floorf(k / 3.0) * 0.2), Vector3.ONE * 0.15, fruit, false,
					Vector3(0, rng.randf() * 3.0, 0))
	box(Vector3(w / 2.0 + 0.45, 0, 0.5), Vector3(0.6, 0.6, 0.6), PLANK, true, Vector3(0, 0.3, 0))


func _hay_cart(w: float, h: float) -> void:
	_core(w - 0.3, 1.0, WOOD)
	box(Vector3(0, 0.75, 0.55), Vector3(w, 0.15, 1.6), PLANK)
	for sx: float in [-1.0, 1.0]:
		for z: float in [-0.28, 1.4]:
			cylinder(Vector3(sx * w * 0.3, 0.5, z), 0.5, 0.12, WOOD, false, Vector3(PI / 2.0, 0, 0))
			cylinder(Vector3(sx * w * 0.3, 0.5, z), 0.14, 0.18, DARK, false, Vector3(PI / 2.0, 0, 0))
		box(Vector3(sx * w / 2.0, 0.9, 0.55), Vector3(0.08, 0.7, 1.6), PLANK)
	# Heu: unten breit, oben kleiner, dazu lose Ballen
	box(Vector3(0, 0.9, 0.5), Vector3(w - 0.15, h - 1.4, 1.4), HAY)
	box(Vector3(0, h - 0.5, 0.35), Vector3(w - 0.4, 0.5, 1.0), HAY)
	for i in 3:
		box(Vector3(-w / 2.0 + 0.6 + i * 1.3, 0, 1.9 + rng.randf() * 0.4), Vector3(0.9, 0.45, 0.5), HAY, i == 1,
				Vector3(0, rng.randf_range(-0.5, 0.5), 0))
	box(Vector3(w / 2.0 + 0.5, 0.75, 0.6), Vector3(1.1, 0.08, 0.08), PLANK, false, Vector3(0, 0, -0.3))


func _barrels(w: float, h: float, color: Color, ring: Color) -> void:
	_core(w, h, PLANK if color == WOOD else STEEL)
	var r := 0.42
	var each := h * 0.48
	var count := floori(w / (r * 2.0))
	for layer in 2:
		for i in count - layer:
			var pos := Vector3((i - (count - layer - 1) / 2.0) * r * 2.02, each * (layer + 0.5), 0.62)
			var c := color if rng.randf() < 0.75 else _bright()
			cylinder(pos, r, each - 0.02, c, i % 2 == 0)
			for y: float in [-0.3, 0.3]:
				cylinder(pos + Vector3(0, y * each, 0), r + 0.02, 0.06, ring, false)
	# eines ist umgefallen
	cylinder(Vector3(w * 0.2, r, 1.65), r, 1.1, color, true, Vector3(PI / 2.0, 0, 1.2))


func _jars(w: float, h: float) -> void:
	# Regal mit Töpfen
	_core(w, h, PLASTER)
	for level in 3:
		var y := 0.1 + level * (h - 0.3) / 3.0
		box(Vector3(0, y, 0.45), Vector3(w, 0.07, 0.6), PLANK, false)
		for i in 6:
			var radius := rng.randf_range(0.13, 0.22)
			var tall := rng.randf_range(0.28, 0.5)
			var pos := Vector3(-w / 2.0 + 0.35 + i * (w - 0.7) / 5.0, y + 0.07 + tall / 2.0, 0.45)
			var c: Color = [ORANGE, BRICK, BLUE, PLASTER][rng.randi() % 4]
			cylinder(pos, radius, tall, c, false)
			cylinder(pos + Vector3(0, tall / 2.0 + 0.04, 0), radius * 0.6, 0.08, c, false)
	for sx: float in [-1.0, 1.0]:
		box(Vector3(sx * w / 2.0, 0, 0.35), Vector3(0.1, h + 0.1, 0.8), WOOD)
		cylinder(Vector3(sx * (w / 2.0 - 0.5), 0.45, 1.3), 0.35, 0.9, BRICK)


func _container(w: float, h: float) -> void:
	var color: Color = [RED, BLUE, GREEN, ORANGE][rng.randi() % 4]
	box(Vector3(0, 0, 0.5), Vector3(w, h, 1.8), color)
	for i in roundi(w / 0.4): # Sicken
		for z: float in [-0.42, 1.42]:
			box(Vector3(-w / 2.0 + 0.2 + i * 0.4, 0.15, z), Vector3(0.14, h - 0.3, 0.06), color, false)
	for y: float in [0.0, h - 0.12]:
		for z: float in [-0.42, 1.42]:
			box(Vector3(0, y, z), Vector3(w + 0.04, 0.12, 0.1), STEEL, false)
	for z: float in [0.1, 0.9]: # Türstangen
		cylinder(Vector3(w / 2.0 + 0.04, h / 2.0, z), 0.03, h - 0.3, WHITE, false)
	box(Vector3(w * 0.2, h * 0.5, 1.45), Vector3(1.0, 0.5, 0.06), WHITE, false) # Schild
	box(Vector3(-w * 0.25, h, 0.6), Vector3(0.9, 0.6, 0.8), PLANK, true, Vector3(0, 0.25, 0))


func _crates(w: float, h: float) -> void:
	_core(w, h * 0.96, PLANK)
	var x := -w / 2.0
	while x < w / 2.0 - 0.4:
		var size := rng.randf_range(0.6, 1.1)
		size = minf(size, w / 2.0 - x)
		var y := 0.0
		while y + 0.45 < h + 0.2:
			var tall := minf(size, h + 0.2 - y)
			crate(Vector3(x + size / 2.0, y, 0.2 + size / 2.0), Vector3(size - 0.04, tall - 0.02, size - 0.04))
			y += tall
		x += size
	crate(Vector3(w * 0.1, 0, 1.75), Vector3(0.7, 0.7, 0.7), 0.4)
	crate(Vector3(w * 0.1 + 0.9, 0, 1.7), Vector3(0.45, 0.45, 0.45), 0.9)


## Holzkiste mit Leisten.
func crate(bottom: Vector3, size: Vector3, turn := 0.0) -> void:
	var rot := Vector3(0, turn, 0)
	box(bottom, size, PLANK if rng.randf() < 0.6 else WOOD, true, rot)
	for y: float in [0.0, size.y - 0.08]:
		box(bottom + Vector3(0, y, 0), Vector3(size.x + 0.04, 0.08, size.z + 0.04), WOOD, false, rot)


func _tires(w: float, h: float) -> void:
	_core(w, h, STEEL)
	var r := 0.46
	var count := floori(w / (r * 2.0))
	for i in count:
		var y := 0.0
		while y < h - rng.randf() * 0.8:
			cylinder(Vector3((i - (count - 1) / 2.0) * r * 2.03 + rng.randf_range(-0.04, 0.04), y + 0.12, 0.65),
					r, 0.22, DARK, false)
			y += 0.24
		cylinder(Vector3((i - (count - 1) / 2.0) * r * 2.03, y, 0.65), r * 0.55, 0.06, STEEL, false)
	box(Vector3(0, 0, 0.65), Vector3(w - 0.1, h * 0.65, 0.7), DARK)
	cylinder(Vector3(w * 0.3, 0.45, 1.5), 0.46, 0.24, DARK, false, Vector3(1.2, 0.4, 0))


func _wall(w: float, h: float) -> void:
	box(Vector3.ZERO, Vector3(w, h - 0.2, 0.6), CONCRETE)
	box(Vector3(0, h - 0.2, 0), Vector3(w, 0.2, 0.62), YELLOW)
	for i in 7: # Bewehrung
		cylinder(Vector3(-w / 2.0 + 0.3 + i * (w - 0.6) / 6.0, h + 0.2, 0), 0.025, rng.randf_range(0.3, 0.7), BRICK, false)
	for i in 5: # Warnstreifen
		box(Vector3(-w / 2.0 + 0.45 + i * (w - 0.9) / 4.0, 0.5, 0.31), Vector3(0.18, 0.5, 0.03), DARK, false, Vector3(0, 0, 0.5))
	sandbags(Vector3(-w * 0.2, 0, 0.75), 3, 2)
	cone(Vector3(w * 0.35, 0, 1.0))


func _bricks(w: float, h: float) -> void:
	_core(w, h, BRICK)
	var rows := floori(h / 0.3)
	for row in rows:
		var shift := 0.3 if row % 2 == 0 else 0.0
		for i in floori((w - shift) / 0.62):
			if row > rows - 3 and rng.randf() < 0.45:
				continue
			box(Vector3(-w / 2.0 + 0.3 + shift + i * 0.62, row * 0.3, 0.42), Vector3(0.57, 0.26, 0.5),
					BRICK if rng.randf() < 0.8 else ORANGE, false)
	box(Vector3(0, 0, 0.42), Vector3(w - 0.1, h * 0.7, 0.45), BRICK)
	for i in 5:
		box(Vector3(rng.randf_range(-w / 2.0, w / 2.0), 0, rng.randf_range(0.95, 1.7)), Vector3(0.5, 0.24, 0.25), BRICK, false,
				Vector3(0, rng.randf() * 3.0, 0))


func _pipes(w: float, h: float) -> void:
	_core(w - 0.2, h * 0.95, CONCRETE)
	var r := h / 5.4
	for row in 3:
		for i in 3 - row:
			var pos := Vector3(0, r + row * r * 1.75, 0.2 + r + (i + row * 0.5) * r * 2.0)
			cylinder(pos, r, w, CONCRETE, true, Vector3(0, 0, PI / 2.0))
			cylinder(pos, r * 0.75, w + 0.02, DARK, false, Vector3(0, 0, PI / 2.0))
	for sx: float in [-1.0, 1.0]:
		box(Vector3(sx * w * 0.3, 0, 0.2 + r * 6.2), Vector3(0.15, 0.35, 0.3), PLANK, false)


func _digger(w: float, h: float) -> void:
	_core(w - 0.4, h, YELLOW)
	for z: float in [0.0, 1.5]: # Ketten
		box(Vector3(0, 0, z), Vector3(w, 0.65, 0.5), DARK)
		for i in 5:
			cylinder(Vector3((i - 2) * w * 0.2, 0.32, z + 0.22), 0.24, 0.12, STEEL, false, Vector3(PI / 2.0, 0, 0))
	box(Vector3(-0.3, 0.7, 0.75), Vector3(w - 0.9, 1.0, 1.7), YELLOW)
	box(Vector3(0.3, 1.7, 0.9), Vector3(1.3, 1.1, 1.2), DARK)
	box(Vector3(0.3, 2.8, 0.9), Vector3(1.5, 0.1, 1.4), YELLOW, false)
	# Arm und Schaufel
	box(Vector3(w * 0.5 + 0.35, 1.5, 0.75), Vector3(2.2, 0.35, 0.35), YELLOW, false, Vector3(0, 0, 0.6))
	box(Vector3(w * 0.5 + 1.5, 0.7, 0.75), Vector3(0.3, 1.7, 0.3), YELLOW, false, Vector3(0, 0, 0.25))
	box(Vector3(w * 0.5 + 1.7, 0.0, 0.75), Vector3(0.8, 0.7, 1.0), STEEL)


func _tarp(w: float, h: float) -> void:
	_core(w, h, _bright())
	for sx: float in [-1.0, 0.0, 1.0]: # Gerüst
		for z: float in [0.25, 1.3]:
			cylinder(Vector3(sx * (w / 2.0 - 0.1), (h + 0.8) / 2.0, z), 0.05, h + 0.8, STEEL, false)
	for y: float in [1.1, h]:
		box(Vector3(0, y, 0.78), Vector3(w, 0.08, 1.1), PLANK)
	cylinder(Vector3(0, h / 2.0, 1.32), 0.035, w * 1.1, STEEL, false, Vector3(0, 0, 1.0))
	cylinder(Vector3(-w * 0.2, 1.18 + 0.15, 0.8), 0.16, 0.3, WHITE, false) # Eimer
	cylinder(Vector3(w * 0.25, 1.18 + 0.15, 0.7), 0.16, 0.3, RED, false)


# --- Niedriges und Kleinkram ------------------------------------------------------------

## Niedrige Deckung, gut 1,5 m hoch: dahinter muss man sich ducken.
func low_cover(zone: int, w: float) -> void:
	match zone:
		0:
			box(Vector3.ZERO, Vector3(w, 1.1, 0.7), PLASTER) # Blumenkasten
			box(Vector3(0, 1.1, 0), Vector3(w + 0.1, 0.12, 0.8), WOOD, false)
			for i in 7:
				box(Vector3(-w / 2.0 + 0.2 + i * (w - 0.4) / 6.0, 1.15, 0), Vector3(0.4, rng.randf_range(0.4, 0.55), 0.5), LEAF, false,
						Vector3(0, rng.randf(), 0))
				box(Vector3(-w / 2.0 + 0.2 + i * (w - 0.4) / 6.0, 1.6, rng.randf_range(-0.2, 0.2)), Vector3.ONE * 0.12, _bright(), false)
			box(Vector3(0, 1.1, 0), Vector3(w - 0.1, 0.45, 0.4), LEAF)
		1:
			for i in 8: # Palettenstapel
				box(Vector3(rng.randf_range(-0.04, 0.04), i * 0.19, 0), Vector3(w, 0.11, 1.0), PLANK, false)
				for sx: float in [-1.0, 0.0, 1.0]:
					box(Vector3(sx * (w / 2.0 - 0.1), i * 0.19 + 0.1, 0), Vector3(0.14, 0.1, 1.0), WOOD, false)
			box(Vector3.ZERO, Vector3(w - 0.1, 1.5, 0.9), WOOD)
		_:
			sandbags(Vector3.ZERO, roundi(w / 0.62), 6)
			box(Vector3.ZERO, Vector3(w - 0.1, 1.5, 0.3), SANDBAG)


## Kniehoch, quer über den Weg: drüberspringen.
func hurdle(zone: int, length: float) -> void:
	match zone:
		0:
			cylinder(Vector3(0, 0.36, 0), 0.36, length, WOOD, true, Vector3(PI / 2.0, 0, 0)) # Baumstamm
			for z: float in [-0.5, 0.5]:
				cylinder(Vector3(0, 0.36, z * length), 0.3, 0.03, PLANK, false, Vector3(PI / 2.0, 0, 0))
		1:
			box(Vector3.ZERO, Vector3(0.5, 0.65, length), STEEL) # Prellbock
			for i in 4:
				box(Vector3(0, 0.65, (i - 1.5) * length / 4.0), Vector3(0.54, 0.06, length / 8.0), RED, false)
		_:
			box(Vector3.ZERO, Vector3(0.7, 0.25, length), CONCRETE) # Betonschwelle
			box(Vector3(0, 0.25, 0), Vector3(0.35, 0.45, length), CONCRETE)
			for i in 5:
				box(Vector3(0, 0.68, (i - 2) * length / 5.0), Vector3(0.37, 0.04, length / 10.0), YELLOW, false)


func sandbags(bottom: Vector3, count: int, rows: int) -> void:
	for row in rows:
		for i in maxi(1, count - row % 2):
			box(bottom + Vector3((i - (count - row % 2 - 1) / 2.0) * 0.62, row * 0.24, 0), Vector3(0.6, 0.23, 0.42), SANDBAG,
					false, Vector3(0, rng.randf_range(-0.08, 0.08), 0))


func cone(bottom: Vector3) -> void:
	box(bottom, Vector3(0.42, 0.05, 0.42), ORANGE, false)
	for i in 4:
		cylinder(bottom + Vector3(0, 0.12 + i * 0.14, 0), 0.16 - i * 0.035, 0.14, WHITE if i == 1 else ORANGE, false)


## Kleinkram an einer freien Stelle (nie höher als 0,8 m, stört also weder Sicht noch Sprung).
func clutter(zone: int) -> void:
	match [rng.randi() % 5, zone]:
		[0, _]:
			crate(Vector3.ZERO, Vector3.ONE * rng.randf_range(0.35, 0.75))
		[1, 0]:
			cylinder(Vector3(0, 0.25, 0), 0.22, 0.5, BRICK, false)
			box(Vector3(0, 0.45, 0), Vector3(0.45, 0.35, 0.45), LEAF, false, Vector3(0, 0.7, 0))
		[1, _]:
			cone(Vector3.ZERO)
		[2, 0]:
			box(Vector3.ZERO, Vector3(0.9, 0.45, 0.5), HAY)
		[2, 1]:
			cylinder(Vector3(0, 0.13, 0), 0.46, 0.24, DARK, false)
			cylinder(Vector3(0.1, 0.37, 0), 0.46, 0.24, DARK, false)
		[2, _]:
			for i in 4:
				box(Vector3((i % 2) * 0.5, floorf(i / 2.0) * 0.2, 0), Vector3(0.48, 0.19, 0.24), BRICK, false, Vector3(0, i * 0.1, 0))
		[3, _]:
			cylinder(Vector3(0, 0.15, 0), 0.16, 0.3, _bright(), false)
			cylinder(Vector3(0.4, 0.1, 0.1), 0.1, 0.2, WHITE, false)
		_:
			for i in 3: # Steine
				box(Vector3(i * 0.3, 0, rng.randf_range(-0.3, 0.3)), Vector3.ONE * rng.randf_range(0.12, 0.35), GRAVEL, false,
						Vector3(rng.randf(), rng.randf(), 0))


func _bright() -> Color:
	return BRIGHT[rng.randi() % BRIGHT.size()]
