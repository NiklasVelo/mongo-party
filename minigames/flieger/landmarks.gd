class_name Landmarks
extends RefCounted
## Große Wahrzeichen auf der Flieger-Karte: Burg, Eisenbahnviadukt und Felsnadeln.
## Dienen als Deckung: Kugeln bleiben daran hängen, Anfliegen = Absturz.

const STONE := Color(0.62, 0.6, 0.56)
const STONE_DARK := Color(0.47, 0.45, 0.42)
const ROOF := Color(0.62, 0.2, 0.16)
const BRICK := Color(0.6, 0.36, 0.26)
const SANDSTONE := Color(0.76, 0.52, 0.34)
const SANDSTONE_DARK := Color(0.64, 0.42, 0.28)
const TRAIN := Color(0.16, 0.16, 0.18)
const WAGON := Color(0.45, 0.28, 0.18)

## Kollisionskörper: { "kind": "box", "inv": Transform3D, "half": Vector3 }
## oder { "kind": "cyl", "base": Vector3, "radius": float, "height": float }
var solids: Array = []
## Grobe Hüllkugeln pro Wahrzeichen: [Mittelpunkt, Radius]
var _bounds: Array = []

var _terrain # Terrain (ohne Typ, sonst zyklische Abhängigkeit)
var _parent: Node3D
var _body: StaticBody3D
var _materials: Dictionary = {}


func _init(terrain: RefCounted) -> void:
	_terrain = terrain


func build(parent: Node3D) -> void:
	_parent = parent
	_body = StaticBody3D.new()
	_body.collision_layer = 1
	_body.collision_mask = 0
	parent.add_child(_body)
	_build_castle(Vector2(-300, -180))
	_build_viaduct(150.0, -100.0, 250.0)
	_build_rocks(Vector2(320, -60))


## Berührt ein Punkt ein Wahrzeichen (mit Sicherheitsabstand)?
func hits(pos: Vector3, margin: float) -> bool:
	var near := false
	for b: Array in _bounds:
		if pos.distance_to(b[0]) < float(b[1]) + margin:
			near = true
			break
	if not near:
		return false
	for s: Dictionary in solids:
		if s["kind"] == "box":
			var local: Vector3 = (s["inv"] as Transform3D) * pos
			var half: Vector3 = s["half"]
			if absf(local.x) < half.x + margin and absf(local.y) < half.y + margin \
					and absf(local.z) < half.z + margin:
				return true
		else:
			var base: Vector3 = s["base"]
			if pos.y < base.y - margin or pos.y > base.y + float(s["height"]) + margin:
				continue
			if Vector2(pos.x - base.x, pos.z - base.z).length() < float(s["radius"]) + margin:
				return true
	return false


# --- Burg auf einem Felssockel ----------------------------------------------------------

func _build_castle(at: Vector2) -> void:
	var ground: float = _terrain.height(at.x, at.y) - 6.0
	var top := ground + 46.0
	# Felssockel
	_cylinder(Vector3(at.x, ground, at.y), 82.0, 56.0, 46.0, STONE_DARK, 7)
	# Mauern
	var c := Vector3(at.x, top, at.y)
	for side in [-1.0, 1.0]:
		_box(c + Vector3(side * 42.0, 8.0, 0), Vector3(4, 16, 88), STONE)
		_box(c + Vector3(0, 8.0, side * 42.0), Vector3(88, 16, 4), STONE)
	# Ecktürme mit spitzen Dächern
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var p := c + Vector3(sx * 42.0, 0, sz * 42.0)
			_cylinder(p, 8.0, 8.0, 32.0, STONE, 8)
			_cone(p + Vector3(0, 32, 0), 10.0, 14.0, ROOF, 8)
	# Bergfried
	_box(c + Vector3(-8, 30, 6), Vector3(24, 60, 24), STONE)
	_cone(c + Vector3(-8, 60, 6), 18.0, 20.0, ROOF, 4, PI / 4.0)
	# Palas (Wohnhaus)
	_box(c + Vector3(16, 11, -14), Vector3(30, 22, 18), BRICK)
	_box(c + Vector3(16, 25, -14), Vector3(30, 6, 18), ROOF)
	_bounds.append([c + Vector3(0, 10, 0), 110.0])


# --- Eisenbahnviadukt über den Fluss -----------------------------------------------------

func _build_viaduct(z: float, x_from: float, x_to: float) -> void:
	# Hoch und weit genug, dass man zwischen den Pfeilern durchfliegen kann
	# (Lücke ca. 42 m breit, ca. 60 m hoch über dem Wasser)
	const DECK_Y := 72.0
	const SPAN := 50.0
	const PILLAR := 8.0
	var length := x_to - x_from
	var count := int(length / SPAN)
	for i in count + 1:
		var x := x_from + i * SPAN
		var foot: float = minf(_terrain.height(x, z), 0.0) - 8.0
		var h := DECK_Y - foot
		_box(Vector3(x, foot + h / 2.0, z), Vector3(PILLAR, h, 12), STONE)
		# Gestufter Bogen zwischen den Pfeilern
		if i < count:
			var gap := SPAN - PILLAR
			var y := DECK_Y
			for step: Array in [[0.0, 4.0], [8.0, 3.5], [18.0, 3.0], [28.0, 2.5]]:
				y -= float(step[1])
				_box(Vector3(x + SPAN / 2.0, y + float(step[1]) / 2.0, z),
						Vector3(gap - float(step[0]), float(step[1]), 11), STONE_DARK)
	# Fahrbahn und Brüstung
	var mid := (x_from + x_to) / 2.0
	_box(Vector3(mid, DECK_Y + 1.5, z), Vector3(length + 10.0, 3.0, 12), STONE)
	for side in [-1.0, 1.0]:
		_box(Vector3(mid, DECK_Y + 4.0, z + side * 5.6), Vector3(length + 10.0, 2.0, 0.8), STONE_DARK)
	# Ein Zug steht auf der Brücke
	var rail := DECK_Y + 3.0
	var tx := mid + 20.0
	_box(Vector3(tx, rail + 2.5, z), Vector3(10, 5, 3.6), TRAIN)
	_cylinder_x(Vector3(tx - 7.5, rail + 3.2, z), 1.7, 8.0, TRAIN)
	_cylinder(Vector3(tx - 9.0, rail + 4.5, z), 0.7, 0.9, 3.5, TRAIN, 8)
	for i in 3:
		_box(Vector3(tx + 12.0 + i * 13.0, rail + 2.8, z), Vector3(12, 5.6, 3.8), WAGON)
	var start := Vector3(x_from, DECK_Y / 2.0, z)
	var end := Vector3(x_to, DECK_Y / 2.0, z)
	_bounds.append([(start + end) / 2.0, length / 2.0 + 40.0])


# --- Felsnadeln -------------------------------------------------------------------------

func _build_rocks(at: Vector2) -> void:
	var spires := [
		[Vector2(0, 0), 140.0, 24.0],
		[Vector2(48, 34), 105.0, 17.0],
		[Vector2(-38, 50), 88.0, 15.0],
		[Vector2(30, -46), 64.0, 13.0],
		[Vector2(-50, -20), 46.0, 11.0],
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 1915
	for s: Array in spires:
		var p: Vector2 = at + (s[0] as Vector2)
		var total: float = s[1]
		var radius: float = s[2]
		var y: float = _terrain.height(p.x, p.y) - 4.0
		var segments := 4
		var seg_h := total / segments
		var offset := Vector2.ZERO
		for i in segments:
			var r_bottom := radius * (1.0 - 0.17 * i)
			var r_top := radius * (1.0 - 0.17 * (i + 1))
			if i == segments - 1:
				r_top *= 0.6
			var color := SANDSTONE if i % 2 == 0 else SANDSTONE_DARK
			_cylinder(Vector3(p.x + offset.x, y, p.y + offset.y), r_bottom, r_top, seg_h, color, 6)
			y += seg_h
			offset += Vector2(rng.randf_range(-2.5, 2.5), rng.randf_range(-2.5, 2.5))
	_bounds.append([Vector3(at.x, 70, at.y), 130.0])


# --- Bausteine --------------------------------------------------------------------------

func _material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 1.0
		_materials[color] = mat
	return _materials[color]


func _mesh(mesh: Mesh, xf: Transform3D, color: Color) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _material(color)
	instance.transform = xf
	_parent.add_child(instance)


func _add_shape(shape: Shape3D, xf: Transform3D) -> void:
	var col := CollisionShape3D.new()
	col.shape = shape
	col.transform = xf
	_body.add_child(col)


func _box(center: Vector3, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var xf := Transform3D(Basis(), center)
	_mesh(mesh, xf, color)
	var shape := BoxShape3D.new()
	shape.size = size
	_add_shape(shape, xf)
	solids.append({ "kind": "box", "inv": xf.affine_inverse(), "half": size / 2.0 })


## Senkrechter (kegelstumpfförmiger) Zylinder, unten bei base.
func _cylinder(base: Vector3, r_bottom: float, r_top: float, height: float, color: Color,
		sides: int) -> void:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = r_bottom
	mesh.top_radius = r_top
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 0
	var xf := Transform3D(Basis(), base + Vector3(0, height / 2.0, 0))
	_mesh(mesh, xf, color)
	var shape := CylinderShape3D.new()
	shape.radius = (r_bottom + r_top) / 2.0
	shape.height = height
	_add_shape(shape, xf)
	solids.append({ "kind": "cyl", "base": base, "radius": maxf(r_bottom, r_top) * 0.9,
			"height": height })


## Liegender Zylinder entlang x (Kessel der Lok).
func _cylinder_x(center: Vector3, radius: float, length: float, color: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 10
	var xf := Transform3D(Basis(Vector3.FORWARD, PI / 2.0), center)
	_mesh(mesh, xf, color)
	var size := Vector3(length, radius * 2.0, radius * 2.0)
	var shape := BoxShape3D.new()
	shape.size = size
	_add_shape(shape, Transform3D(Basis(), center))
	solids.append({ "kind": "box", "inv": Transform3D(Basis(), center).affine_inverse(),
			"half": size / 2.0 })


## Spitzes Dach (nur Optik und Kugeln; der Absturz zählt über den Zylinder-Ansatz).
func _cone(base: Vector3, radius: float, height: float, color: Color, sides: int,
		turn := 0.0) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 0
	var xf := Transform3D(Basis(Vector3.UP, turn), base + Vector3(0, height / 2.0, 0))
	_mesh(mesh, xf, color)
	var shape := CylinderShape3D.new()
	shape.radius = radius * 0.5
	shape.height = height
	_add_shape(shape, xf)
	solids.append({ "kind": "cyl", "base": base, "radius": radius * 0.5, "height": height * 0.7 })
