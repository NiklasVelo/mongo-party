extends Node3D
## Kulisse von Woolblock: Die Plattform schwebt winzig klein in einem riesigen Nähzimmer. Unten der Holztisch mit
## Decke, ringsum Wollknäuel, Stricknadeln, Garnrollen, Knöpfe und ein Nadelkissen. Nur Optik, feste Saat.

const Knit := preload("res://minigames/woolblock/strick.gdshader")
const Wallpaper := preload("res://minigames/woolblock/tapete.gdshader")
const TABLE_Y := -30.0

static var _knit_cache: Dictionary = {}

var _fluff: CPUParticles3D


## Gestricktes Material je Farbe (für alle Blöcke geteilt).
static func knit(color: Color, half_size := 1.47, wrap := false) -> ShaderMaterial:
	var key := "%s|%.2f|%s" % [color.to_html(), half_size, wrap]
	if not _knit_cache.has(key):
		var material := ShaderMaterial.new()
		material.shader = Knit
		material.set_shader_parameter(&"tint", color)
		material.set_shader_parameter(&"half_size", half_size)
		material.set_shader_parameter(&"wrap", 1.0 if wrap else 0.0)
		_knit_cache[key] = material
	return _knit_cache[key]


## half = halbe Kantenlänge der Plattform (m), colors = Farben der Blöcke
func build(half: float, colors: Array) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	_build_room(half)
	# Wollknäuel mit losem Faden
	for i in 8:
		var a := TAU * i / 8.0 + rng.randf_range(-0.12, 0.12)
		var radius := rng.randf_range(8.0, 13.0)
		var away := half + radius + rng.randf_range(9.0, 20.0)
		var color: Color = colors[i % colors.size()]
		var at := Vector3(cos(a) * away, TABLE_Y + radius * 0.95, sin(a) * away)
		_ball(radius, at, knit(color, 1.0, true)).rotation = Vector3(rng.randf() * 3.0, rng.randf() * 3.0, 0)
		_thread(at + Vector3(0, -radius * 0.9, 0), a + 1.3, radius, color)
	# Zwei Stricknadeln, gekreuzt im größten Abstand
	for side: float in [-1.0, 1.0]:
		_needle(Vector3(side * 16.0, TABLE_Y, -half - 44.0), Vector3(-side * 20.0, 34.0, -half - 48.0))
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		var away := half + 44.0
		_spool(Vector3(cos(a) * away, TABLE_Y, sin(a) * away), colors[(i + 2) % colors.size()])
	for i in 16:
		var a := rng.randf() * TAU
		var away := rng.randf_range(half * 0.3, half + 26.0)
		_button(Vector3(cos(a) * away, TABLE_Y + 0.9, sin(a) * away), rng.randf_range(2.2, 3.8), colors[rng.randi() % colors.size()])
	_pincushion(Vector3(half + 30.0, TABLE_Y, half + 30.0), rng)
	_build_fluff(half)


## Wollfusseln, wenn die Blöcke verschwinden.
func puff() -> void:
	if _fluff:
		_fluff.restart()


func _build_room(half: float) -> void:
	var reach := half + 82.0
	var top := PlaneMesh.new()
	top.size = Vector2.ONE * reach * 2.0
	_put(top, Vector3(0, TABLE_Y, 0), SurfaceMaterial.make(Color(0.62, 0.42, 0.28), SurfaceMaterial.Kind.WOOD))
	# Karierte Häkeldecke unter der Plattform
	var cream := knit(Color(0.98, 0.93, 0.83), 100.0)
	var blush := knit(Color(0.88, 0.58, 0.56), 100.0)
	var patch := (half * 2.0 + 24.0) / 8.0
	for x in 8:
		for z in 8:
			var square := BoxMesh.new()
			square.size = Vector3(patch, 0.5, patch)
			_put(square, Vector3((x - 3.5) * patch, TABLE_Y + 0.25, (z - 3.5) * patch), cream if (x + z) % 2 else blush)
	var paper := ShaderMaterial.new()
	paper.shader = Wallpaper
	paper.set_shader_parameter(&"size", Vector2(reach * 2.0, 100.0))
	for i in 4:
		var wall := QuadMesh.new()
		wall.size = Vector2(reach * 2.0, 100.0)
		var a := i * PI / 2.0
		_put(wall, Vector3(-sin(a) * reach, TABLE_Y + 50.0, -cos(a) * reach), paper).rotation.y = a


func _thread(from: Vector3, angle: float, radius: float, color: Color) -> void:
	var points: Array[Vector3] = []
	for i in 12:
		var t := i / 11.0
		var ahead := Vector3(cos(angle), 0, sin(angle)) * (radius * 0.4 + t * 20.0)
		var aside := Vector3(-sin(angle), 0, cos(angle)) * sin(t * 9.0) * 3.0
		points.append(Vector3(from.x, TABLE_Y + 0.75, from.z) + ahead + aside)
	for i in points.size() - 1:
		_rod(points[i], points[i + 1], 0.4, knit(color, 1.0, true))


func _needle(from: Vector3, to: Vector3) -> void:
	var steel := _plain(Color(0.78, 0.82, 0.9), 0.3)
	_rod(from, to, 0.9, steel)
	_ball(2.4, to, _plain(Color(0.92, 0.32, 0.36), 0.4))


func _spool(at: Vector3, color: Color) -> void:
	var wood := SurfaceMaterial.make(Color(0.86, 0.66, 0.42), SurfaceMaterial.Kind.WOOD)
	_disc(6.0, 1.6, at + Vector3(0, 0.8, 0), wood)
	_disc(6.0, 1.6, at + Vector3(0, 15.2, 0), wood)
	_disc(2.0, 0.4, at + Vector3(0, 16.1, 0), _plain(Color(0.35, 0.22, 0.15), 0.9))
	for i in 12:
		_disc(4.9 if i % 2 else 4.6, 1.07, at + Vector3(0, 2.1 + i * 1.07, 0), _plain(color, 0.85))


func _button(at: Vector3, radius: float, color: Color) -> void:
	_disc(radius, 0.6, at, _plain(color, 0.35))
	var ring := TorusMesh.new()
	ring.inner_radius = radius * 0.78
	ring.outer_radius = radius
	ring.rings = 24
	ring.ring_segments = 6
	_put(ring, at + Vector3(0, 0.3, 0), _plain(color.lightened(0.2), 0.35))
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		_disc(radius * 0.13, 0.1, at + Vector3(cos(a) * radius * 0.3, 0.33, sin(a) * radius * 0.3), _plain(Color(0.2, 0.12, 0.12), 0.9))


func _pincushion(at: Vector3, rng: RandomNumberGenerator) -> void:
	var cushion := _ball(9.0, at + Vector3(0, 5.0, 0), knit(Color(0.85, 0.28, 0.42), 1.0, true))
	cushion.scale.y = 0.62
	for i in 9:
		var a := TAU * i / 9.0
		var lean := Vector3(cos(a) * 0.5, 1.0, sin(a) * 0.5).normalized()
		var foot := at + Vector3(cos(a) * 4.5, 9.0, sin(a) * 4.5)
		var head := foot + lean * rng.randf_range(5.0, 9.0)
		_rod(foot, head, 0.18, _plain(Color(0.8, 0.83, 0.9), 0.3))
		_ball(0.9, head, _plain([Color(1.0, 0.85, 0.3), Color(0.4, 0.8, 0.95), Color(0.98, 0.98, 0.95)][i % 3], 0.3))


func _build_fluff(half: float) -> void:
	_fluff = CPUParticles3D.new()
	_fluff.emitting = false
	_fluff.one_shot = true
	_fluff.explosiveness = 0.95
	_fluff.amount = 120
	_fluff.lifetime = 2.2
	_fluff.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_fluff.emission_box_extents = Vector3(half, 0.3, half)
	_fluff.direction = Vector3.UP
	_fluff.spread = 50.0
	_fluff.initial_velocity_min = 1.0
	_fluff.initial_velocity_max = 3.0
	_fluff.damping_min = 0.8
	_fluff.damping_max = 1.6
	_fluff.gravity = Vector3(0, -1.2, 0)
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, 0))
	_fluff.scale_amount_curve = shrink
	var tuft := SphereMesh.new()
	tuft.radius = 0.12
	tuft.height = 0.2
	tuft.radial_segments = 6
	tuft.rings = 3
	tuft.material = _plain(Color(1.0, 0.97, 0.92), 1.0)
	_fluff.mesh = tuft
	add_child(_fluff)


static func _plain(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


func _rod(from: Vector3, to: Vector3, radius: float, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = from.distance_to(to) + radius * 0.5
	mesh.radial_segments = 10
	mesh.rings = 1
	var up := (to - from).normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	_put(mesh, (from + to) / 2.0, material).basis = Basis(side, up, side.cross(up))


func _disc(radius: float, height: float, at: Vector3, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 24
	mesh.rings = 1
	_put(mesh, at, material)


func _ball(radius: float, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 28
	mesh.rings = 14
	return _put(mesh, at, material)


func _put(mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node
