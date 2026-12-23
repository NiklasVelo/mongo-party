extends Node3D
## Kulisse von Plattform-Fallen: Uhrwerk am Himmel. Strudel in der Tiefe, schwebende Inseln, Zahnräder, Trümmer
## beim Absturz einer Platte. Nur Optik, mit fester Saat gebaut (überall gleich).

const Vortex := preload("res://minigames/plattform_fallen/strudel.gdshader")
const BRASS := Color(0.86, 0.62, 0.24)
const DEPTH := -36.0
const DEBRIS_POOL := 12

var _gears: Array = [] # [Knoten, Tempo]
var _islands: Array = [] # [Knoten, Grundhöhe, Versatz]
var _debris: Array[CPUParticles3D] = []
var _next := 0
var _time := 0.0


## half = halbe Kantenlänge des Felds (m)
func build(half: float) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var disc := PlaneMesh.new()
	disc.size = Vector2.ONE * (half * 2.0 + 130.0)
	var swirl := ShaderMaterial.new()
	swirl.shader = Vortex
	_put(self, disc, Vector3(0, DEPTH, 0), swirl)
	for i in 9:
		var a := TAU * i / 9.0 + rng.randf_range(-0.15, 0.15)
		var away := half + rng.randf_range(14.0, 34.0)
		var at := Vector3(cos(a) * away, rng.randf_range(-13.0, 5.0), sin(a) * away)
		_islands.append([_island(at, rng.randf_range(2.6, 5.0), i, rng), at.y, rng.randf() * TAU])
	for i in 7:
		var a := TAU * (i + 0.5) / 7.0
		var away := half + 24.0 + (i % 3) * 9.0
		var gear := _gear(rng.randf_range(4.0, 8.5), 12 + (i % 3) * 4)
		gear.position = Vector3(cos(a) * away, -14.0 + (i % 4) * 7.0, sin(a) * away)
		gear.rotation = Vector3(PI / 2.0, 0, 0)
		var holder := Node3D.new()
		holder.position = gear.position
		gear.position = Vector3.ZERO
		holder.rotation.y = -a + PI / 2.0 + rng.randf_range(-0.4, 0.4)
		add_child(holder)
		holder.add_child(gear)
		_gears.append([gear, (0.12 if i % 2 else -0.12) * rng.randf_range(0.7, 1.4)])
	for i in DEBRIS_POOL:
		_debris.append(_make_debris())


## Splitter und Staub, wenn eine Platte fällt.
func crumble(at: Vector3, color: Color) -> void:
	if _debris.is_empty():
		return
	var burst := _debris[_next]
	_next = (_next + 1) % _debris.size()
	burst.position = at
	burst.color = color
	burst.restart()


func _process(delta: float) -> void:
	_time += delta
	for gear: Array in _gears:
		(gear[0] as Node3D).rotate_object_local(Vector3.UP, gear[1] * delta)
	for island: Array in _islands:
		(island[0] as Node3D).position.y = island[1] + sin(_time * 0.4 + island[2]) * 0.6


func _island(at: Vector3, radius: float, index: int, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.position = at
	add_child(root)
	var rock := SurfaceMaterial.make(Color(0.5, 0.45, 0.55), SurfaceMaterial.Kind.STONE)
	var grass := SurfaceMaterial.make(Color(0.42, 0.7, 0.4), SurfaceMaterial.Kind.GRASS)
	_cylinder(root, radius, radius * 0.9, 0.6, Vector3.ZERO, grass, 9)
	_cylinder(root, radius * 0.92, radius * 0.5, radius * 0.8, Vector3(0, -0.3 - radius * 0.4, 0), rock, 8)
	_cylinder(root, radius * 0.5, 0.0, radius * 1.0, Vector3(0, -0.3 - radius * 1.3, 0), rock, 7)
	if index % 3 == 0: # Säulenring, eine ist abgebrochen
		var marble := SurfaceMaterial.make(Color(0.9, 0.87, 0.8), SurfaceMaterial.Kind.STONE)
		for i in 5:
			var a := TAU * i / 5.0
			var height := 3.4 if i != 2 else 1.3
			var spot := Vector3(cos(a), 0, sin(a)) * radius * 0.6
			_cylinder(root, 0.28, 0.34, height, spot + Vector3(0, 0.3 + height / 2.0, 0), marble, 8)
			_box(root, Vector3(0.9, 0.22, 0.9), spot + Vector3(0, 0.4 + height, 0), marble)
	else: # Bäume und Büsche
		var trunk := SurfaceMaterial.make(Color(0.42, 0.29, 0.2), SurfaceMaterial.Kind.WOOD)
		for i in 3:
			var spot := Vector3(rng.randf_range(-0.55, 0.55), 0, rng.randf_range(-0.55, 0.55)) * radius
			var height := rng.randf_range(1.4, 2.6)
			var crown := [Color(0.95, 0.62, 0.72), Color(0.95, 0.72, 0.35), Color(0.4, 0.68, 0.42)][(index + i) % 3] as Color
			_cylinder(root, 0.14, 0.22, height, spot + Vector3(0, 0.3 + height / 2.0, 0), trunk, 6)
			_ball(root, 0.95, spot + Vector3(0, height + 0.8, 0), SurfaceMaterial.make(crown, SurfaceMaterial.Kind.FOLIAGE))
	return root


func _gear(radius: float, teeth: int) -> Node3D:
	var root := Node3D.new()
	var brass := StandardMaterial3D.new()
	brass.albedo_color = BRASS
	brass.metallic = 0.35
	brass.roughness = 0.45
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.42, 0.28, 0.2)
	var ring := TorusMesh.new()
	ring.inner_radius = radius * 0.72
	ring.outer_radius = radius
	ring.rings = 32
	ring.ring_segments = 4
	_put(root, ring, Vector3.ZERO, brass)
	_cylinder(root, radius * 0.2, radius * 0.2, radius * 0.24, Vector3.ZERO, dark, 12)
	for i in teeth:
		var a := TAU * i / teeth
		_box(root, Vector3(radius * 0.17, radius * 0.14, radius * 0.17), Vector3(cos(a), 0, sin(a)) * radius * 1.02, brass).rotation.y = -a
	for i in 3:
		_box(root, Vector3(radius * 1.6, radius * 0.1, radius * 0.13), Vector3.ZERO, brass).rotation.y = PI * i / 3.0
	return root


func _make_debris() -> CPUParticles3D:
	var burst := CPUParticles3D.new()
	burst.emitting = false
	burst.one_shot = true
	burst.explosiveness = 0.9
	burst.amount = 14
	burst.lifetime = 1.1
	burst.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	burst.emission_box_extents = Vector3(0.9, 0.1, 0.9)
	burst.direction = Vector3.UP
	burst.spread = 60.0
	burst.initial_velocity_min = 1.0
	burst.initial_velocity_max = 3.5
	burst.gravity = Vector3(0, -12, 0)
	burst.angular_velocity_min = -300.0
	burst.angular_velocity_max = 300.0
	burst.scale_amount_min = 0.5
	burst.scale_amount_max = 1.4
	var chip := BoxMesh.new()
	chip.size = Vector3(0.18, 0.12, 0.15)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	chip.material = material
	burst.mesh = chip
	add_child(burst)
	return burst


func _cylinder(parent: Node3D, top: float, bottom: float, height: float, at: Vector3, material: Material, sides: int) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	_put(parent, mesh, at, material)


func _ball(parent: Node3D, radius: float, at: Vector3, material: Material) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 1.8
	mesh.radial_segments = 9
	mesh.rings = 5
	_put(parent, mesh, at, material)


func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _put(parent, mesh, at, material)


func _put(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node
