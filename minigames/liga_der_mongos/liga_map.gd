extends RefCounted
## Testkarte der Liga der Mongos (Etappe 1): eine rechteckige Arena mit Steinblöcken als Deckung
## und je einer Basis links (Team 0) und rechts (Team 1). Spiegelsymmetrisch, damit kein Team im
## Vorteil ist. Feste Zahlen statt Zufall: überall dieselbe Karte.
## Karte mit Türmen und Vasallen folgt in einer späteren Etappe.

## Begehbare Fläche (x/z), Mitte bei (0, 0).
const HALF_X := 24.0
const HALF_Z := 15.0
const WALL_HEIGHT := 1.6
const WALL_THICKNESS := 1.0
## Steinblöcke: Mitte x, Mitte z, halbe Breite x, halbe Breite z (nur die linke Hälfte und die
## Mitte, die rechte entsteht durch Spiegeln).
const BLOCKS: Array[Array] = [
	[0.0, 0.0, 2.2, 2.2],
	[-8.0, 7.0, 1.6, 1.6],
	[-8.0, -7.0, 1.6, 1.6],
	[-3.5, 10.5, 1.0, 3.0],
	[-3.5, -10.5, 1.0, 3.0],
	[-12.5, 0.0, 1.0, 2.0],
]
const BLOCK_HEIGHT := 2.4
## Mittelpunkt der Basis (links; rechts gespiegelt) und Abstand der Startplätze.
const BASE_X := -20.0
const SPAWN_SPACING := 1.6
const SPAWNS_PER_TEAM := 6

var bounds := Rect2(-HALF_X, -HALF_Z, HALF_X * 2.0, HALF_Z * 2.0)
var obstacles: Array[Rect2] = []
## Team -> Array[Vector3]
var spawn_points: Dictionary = {}


func _init() -> void:
	for block in BLOCKS:
		obstacles.append(_rect(block[0], block[1], block[2], block[3]))
		if block[0] != 0.0:
			obstacles.append(_rect(-block[0], block[1], block[2], block[3]))
	for team in 2:
		var points: Array[Vector3] = []
		for i in SPAWNS_PER_TEAM:
			var z := (i - (SPAWNS_PER_TEAM - 1) * 0.5) * SPAWN_SPACING
			points.append(Vector3(BASE_X if team == 0 else -BASE_X, 0.0, z))
		spawn_points[team] = points


## Baut Boden, Rand, Blöcke und Basen unter root. Kollision immer, Meshes nur mit Bild.
func build(root: Node3D, visuals: bool, team_colors: Array[Color]) -> void:
	var body := StaticBody3D.new()
	body.name = "Collision"
	root.add_child(body)
	_box(body, Vector3(0.0, -0.5, 0.0), Vector3(HALF_X * 2.0 + 8.0, 1.0, HALF_Z * 2.0 + 8.0))
	var stone := SurfaceMaterial.make(Color(0.55, 0.55, 0.58), SurfaceMaterial.Kind.STONE) if visuals else null
	var rock := SurfaceMaterial.make(Color(0.46, 0.44, 0.42), SurfaceMaterial.Kind.STONE) if visuals else null
	var grass := SurfaceMaterial.make(Color(0.36, 0.62, 0.3), SurfaceMaterial.Kind.GRASS) if visuals else null
	if visuals:
		_visual_box(root, Vector3(0.0, -0.5, 0.0), Vector3(HALF_X * 2.0 + 2.0, 1.0, HALF_Z * 2.0 + 2.0), grass)
	# Rand
	var edge := [
		[Vector3(0.0, WALL_HEIGHT * 0.5, -HALF_Z - WALL_THICKNESS * 0.5), Vector3(HALF_X * 2.0 + WALL_THICKNESS * 2.0, WALL_HEIGHT, WALL_THICKNESS)],
		[Vector3(0.0, WALL_HEIGHT * 0.5, HALF_Z + WALL_THICKNESS * 0.5), Vector3(HALF_X * 2.0 + WALL_THICKNESS * 2.0, WALL_HEIGHT, WALL_THICKNESS)],
		[Vector3(-HALF_X - WALL_THICKNESS * 0.5, WALL_HEIGHT * 0.5, 0.0), Vector3(WALL_THICKNESS, WALL_HEIGHT, HALF_Z * 2.0)],
		[Vector3(HALF_X + WALL_THICKNESS * 0.5, WALL_HEIGHT * 0.5, 0.0), Vector3(WALL_THICKNESS, WALL_HEIGHT, HALF_Z * 2.0)],
	]
	for piece in edge:
		_box(body, piece[0], piece[1])
		if visuals:
			_visual_box(root, piece[0], piece[1], stone)
	for rect in obstacles:
		var size := Vector3(rect.size.x, BLOCK_HEIGHT, rect.size.y)
		var center := Vector3(rect.get_center().x, BLOCK_HEIGHT * 0.5, rect.get_center().y)
		_box(body, center, size)
		if visuals:
			_visual_box(root, center, size, rock)
	if visuals:
		for team in 2:
			_build_base(root, team, team_colors[team])


func _build_base(root: Node3D, team: int, color: Color) -> void:
	var center := Vector3(BASE_X if team == 0 else -BASE_X, 0.03, 0.0)
	var pad := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 4.2
	mesh.bottom_radius = 4.2
	mesh.height = 0.06
	mesh.radial_segments = 24
	mesh.material = SurfaceMaterial.make(color.darkened(0.2), SurfaceMaterial.Kind.PLASTER)
	pad.mesh = mesh
	pad.position = center
	root.add_child(pad)
	# Kristall als Wahrzeichen der Basis
	var crystal := MeshInstance3D.new()
	var shape := PrismMesh.new()
	shape.size = Vector3(1.4, 2.6, 1.4)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.6
	shape.material = mat
	crystal.mesh = shape
	crystal.position = Vector3(center.x + (-3.4 if team == 0 else 3.4), 1.3, 0.0)
	root.add_child(crystal)


func _rect(cx: float, cz: float, hx: float, hz: float) -> Rect2:
	return Rect2(cx - hx, cz - hz, hx * 2.0, hz * 2.0)


func _box(body: StaticBody3D, center: Vector3, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = center
	body.add_child(shape)


func _visual_box(root: Node3D, center: Vector3, size: Vector3, material: Material) -> void:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	node.mesh = mesh
	node.position = center
	root.add_child(node)
