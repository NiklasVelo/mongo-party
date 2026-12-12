extends RefCounted
## Karte der Liga der Mongos (Etappe 2): eine gerade Bahn von links (Team 0) nach rechts
## (Team 1). Je Team von hinten nach vorn: Kern, Startplätze (Basis), Turm; an der Bahn zwei
## Heilpakete. Spiegelsymmetrisch, damit kein Team im Vorteil ist.
## Feste Zahlen statt Zufall: überall dieselbe Karte.

## Begehbare Fläche (x/z), Mitte bei (0, 0).
const HALF_X := 28.0
const HALF_Z := 13.0
const WALL_HEIGHT := 1.6
const WALL_THICKNESS := 1.0
## Steinblöcke: Mitte x, Mitte z, halbe Breite x, halbe Breite z (die linke Hälfte und die
## Mitte; Blöcke mit x != 0 werden an der Mitte gespiegelt).
const BLOCKS: Array[Array] = [
	[-10.0, 6.0, 5.0, 1.0], # Bahnwand
	[-10.0, -6.0, 5.0, 1.0],
	[0.0, 8.8, 1.8, 1.4], # Deckung vor den Heilpaketen
	[0.0, -8.8, 1.8, 1.4],
	[-21.0, 9.5, 1.6, 1.6], # Ecken der Basis
	[-21.0, -9.5, 1.6, 1.6],
]
const BLOCK_HEIGHT := 2.4
## Basis: Startplätze (links; rechts gespiegelt) und ihr Abstand.
const SPAWN_X := -21.0
const SPAWN_SPACING := 1.6
const SPAWNS_PER_TEAM := 6
## Bauwerke (links; rechts gespiegelt) und die halbe Breite ihres Hindernisses für die Wegsuche.
const TOWER_X := -13.0
const CORE_X := -25.0
const TOWER_HALF := 1.0
const CORE_HALF := 1.6
## Heilpakete (neutral, in der Mitte der Karte, je Seite eines).
const PACK_POINTS: Array[Vector3] = [Vector3(0.0, 0.0, 11.4), Vector3(0.0, 0.0, -11.4)]

## IDs der Bauwerke: Turm und Kern je Team.
const TOWER_IDS: Array[int] = [-1, -3]
const CORE_IDS: Array[int] = [-2, -4]

var bounds := Rect2(-HALF_X, -HALF_Z, HALF_X * 2.0, HALF_Z * 2.0)
## Blöcke, danach (je Team) Turm und Kern.
var obstacles: Array[Rect2] = []
## Team -> Array[Vector3]
var spawn_points: Dictionary = {}
## Weg der Vasallen von der Basis von Team 0 zu der von Team 1.
var lane: Array[Vector3] = [Vector3(-19.0, 0.0, 0.0), Vector3(19.0, 0.0, 0.0)]
var tower_pos: Array[Vector3] = []
var core_pos: Array[Vector3] = []
var pack_points: Array[Vector3] = PACK_POINTS
## Bauwerk-ID -> Node3D (nur mit Bild), damit das Spiel zerstörte Bauwerke ausblenden kann.
var structure_nodes: Dictionary = {}

var _block_count := 0


func _init() -> void:
	for block in BLOCKS:
		obstacles.append(_rect(block[0], block[1], block[2], block[3]))
		if block[0] != 0.0:
			obstacles.append(_rect(-block[0], block[1], block[2], block[3]))
	_block_count = obstacles.size()
	for team in 2:
		var side := 1.0 if team == 0 else -1.0 # Team 1 ist an der Mitte gespiegelt
		var points: Array[Vector3] = []
		for i in SPAWNS_PER_TEAM:
			var z := (i - (SPAWNS_PER_TEAM - 1) * 0.5) * SPAWN_SPACING
			points.append(Vector3(SPAWN_X * side, 0.0, z))
		spawn_points[team] = points
		tower_pos.append(Vector3(TOWER_X * side, 0.0, 0.0))
		core_pos.append(Vector3(CORE_X * side, 0.0, 0.0))
		obstacles.append(_rect(tower_pos[team].x, 0.0, TOWER_HALF, TOWER_HALF))
		obstacles.append(_rect(core_pos[team].x, 0.0, CORE_HALF, CORE_HALF))


## Baut Boden, Rand, Blöcke, Bahn und Bauwerke unter root. Kollision immer, Meshes nur mit Bild.
func build(root: Node3D, visuals: bool, team_colors: Array[Color]) -> void:
	var body := StaticBody3D.new()
	body.name = "Collision"
	root.add_child(body)
	_box(body, Vector3(0.0, -0.5, 0.0), Vector3(HALF_X * 2.0 + 8.0, 1.0, HALF_Z * 2.0 + 8.0))
	var stone := SurfaceMaterial.make(Color(0.55, 0.55, 0.58), SurfaceMaterial.Kind.STONE) if visuals else null
	var rock := SurfaceMaterial.make(Color(0.46, 0.44, 0.42), SurfaceMaterial.Kind.STONE) if visuals else null
	var grass := SurfaceMaterial.make(Color(0.36, 0.62, 0.3), SurfaceMaterial.Kind.GRASS) if visuals else null
	var dirt := SurfaceMaterial.make(Color(0.62, 0.52, 0.38), SurfaceMaterial.Kind.DIRT) if visuals else null
	if visuals:
		_visual_box(root, Vector3(0.0, -0.5, 0.0), Vector3(HALF_X * 2.0 + 2.0, 1.0, HALF_Z * 2.0 + 2.0), grass)
		# Bahn: Sandstreifen zwischen den Basen
		_visual_box(root, Vector3(0.0, 0.01, 0.0), Vector3(HALF_X * 2.0 - 4.0, 0.04, 6.4), dirt)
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
	for i in _block_count:
		var rect := obstacles[i]
		var size := Vector3(rect.size.x, BLOCK_HEIGHT, rect.size.y)
		var center := Vector3(rect.get_center().x, BLOCK_HEIGHT * 0.5, rect.get_center().y)
		_box(body, center, size)
		if visuals:
			_visual_box(root, center, size, rock)
	for team in 2:
		_box(body, tower_pos[team] + Vector3.UP * 1.5, Vector3(TOWER_HALF * 2.0, 3.0, TOWER_HALF * 2.0))
		_box(body, core_pos[team] + Vector3.UP * 1.5, Vector3(CORE_HALF * 2.0, 3.0, CORE_HALF * 2.0))
		if visuals:
			_build_base(root, team, team_colors[team])
			structure_nodes[TOWER_IDS[team]] = _build_tower(root, tower_pos[team], team_colors[team], stone)
			structure_nodes[CORE_IDS[team]] = _build_core(root, core_pos[team], team_colors[team], stone)


func _build_base(root: Node3D, team: int, color: Color) -> void:
	var center: Vector3 = spawn_points[team][0]
	center.z = 0.0
	center.y = 0.03
	var mesh := _cylinder(4.6, 4.6, 0.06, 24)
	_part(root, mesh, center, SurfaceMaterial.make(color.darkened(0.2), SurfaceMaterial.Kind.PLASTER))


func _glow(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.6
	return mat


## Turm: Steinsockel, Schaft und leuchtender Kristall in Teamfarbe.
func _build_tower(root: Node3D, at: Vector3, color: Color, stone: Material) -> Node3D:
	var node := Node3D.new()
	node.name = "Tower"
	node.position = at
	root.add_child(node)
	_part(node, _cylinder(1.5, 1.5, 0.7, 10), Vector3(0, 0.35, 0), stone)
	_part(node, _cylinder(0.9, 1.1, 2.6, 8), Vector3(0, 2.0, 0), stone)
	_part(node, _cylinder(1.3, 1.0, 0.5, 8), Vector3(0, 3.55, 0), SurfaceMaterial.make(color.darkened(0.3), SurfaceMaterial.Kind.PLASTER))
	var crystal := PrismMesh.new()
	crystal.size = Vector3(0.9, 1.4, 0.9)
	_part(node, crystal, Vector3(0, 4.5, 0), _glow(color))
	return node


## Kern: breiter Sockel mit großem Kristall.
func _build_core(root: Node3D, at: Vector3, color: Color, stone: Material) -> Node3D:
	var node := Node3D.new()
	node.name = "Core"
	node.position = at
	root.add_child(node)
	_part(node, _cylinder(2.2, 2.4, 0.8, 12), Vector3(0, 0.4, 0), stone)
	_part(node, _cylinder(1.5, 1.8, 0.5, 12), Vector3(0, 1.05, 0), SurfaceMaterial.make(color.darkened(0.3), SurfaceMaterial.Kind.PLASTER))
	var crystal := PrismMesh.new()
	crystal.size = Vector3(2.2, 3.6, 2.2)
	_part(node, crystal, Vector3(0, 3.1, 0), _glow(color))
	return node


func _cylinder(top: float, bottom: float, height: float, segments: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = segments
	return mesh


func _part(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> void:
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	parent.add_child(node)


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
