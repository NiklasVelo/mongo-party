extends Node3D
## Kulisse von Mongo Date: eine Dachterrasse über der Stadt im Abendrot. Jeder Tisch hat einen Rosenbogen in Herzform,
## Lichterketten, gedeckten Tisch mit flackernder Kerze und Herzen, die nach einer guten Antwort aufsteigen.
## Die feste Deko eines Tischs entsteht einmal und wird für alle wiederverwendet. Nur Optik, auf dem dedizierten Server
## ohne Wirkung.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const SkyShader := preload("res://minigames/mongo_date/abendhimmel.gdshader")

const ROSE := Color(0.93, 0.25, 0.4)
const PINK := Color(1.0, 0.62, 0.74)
const CREAM := Color(0.98, 0.92, 0.84)
const LEAF := Color(0.26, 0.5, 0.3)
const GOLD := Color(0.95, 0.72, 0.32)
const EDGE_Z := -3.7
const SKY_Z := -62.0

var _spacing := 8.0
var _count := 1
var _booth_mesh: ArrayMesh
var _booth_glow: ArrayMesh
var _sky := ShaderMaterial.new()
var _lights: Array[OmniLight3D] = []
var _flames: Array[MeshInstance3D] = []
var _hearts: Dictionary = {} # Spieler -> CPUParticles3D
var _fx: Fx
var _time := 0.0

static var _heart_mesh: ArrayMesh


func build(game: Node, count: int, spacing: float) -> void:
	_spacing = spacing
	_count = maxi(1, count)
	if NetworkManager.is_dedicated_server():
		set_process(false)
		return
	_fx = Fx.of(game)
	_sky.shader = SkyShader
	var wall := QuadMesh.new()
	wall.size = Vector2(_count * spacing + 440.0, 90.0)
	_put(self, wall, Vector3(0, 10, SKY_Z), _sky)
	_terrace()
	_city()


## Kamera steht bei x: Mond und Herzwolke bleiben im Bild.
func look_from(x: float) -> void:
	# Die Kamera schaut etwas nach links, der Himmel liegt weit hinten
	_sky.set_shader_parameter(&"center", x - 27.0)


## Feste Deko und Effekte eines Tischs.
func add_booth(root: Node3D, id: int) -> void:
	if _fx == null:
		return
	var deco := MeshInstance3D.new()
	if _booth_mesh == null:
		_booth_mesh = _booth_deco()
	deco.mesh = _booth_mesh
	root.add_child(deco)
	var flame := MeshInstance3D.new()
	flame.mesh = _flame_mesh()
	flame.position = Vector3(0.3, 1.0, 0.08)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(flame)
	_flames.append(flame)
	var light := OmniLight3D.new()
	light.position = Vector3(0.3, 1.35, 0.2)
	light.light_color = Color(1.0, 0.72, 0.45)
	light.light_energy = 1.5
	light.omni_range = 4.5
	root.add_child(light)
	_lights.append(light)
	var hearts := CPUParticles3D.new()
	hearts.emitting = false
	hearts.one_shot = true
	hearts.explosiveness = 0.55
	hearts.amount = 18
	hearts.lifetime = 2.6
	hearts.mesh = heart_mesh()
	hearts.position = Vector3(0, 1.3, -0.9)
	hearts.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	hearts.emission_box_extents = Vector3(0.55, 0.25, 0.15)
	hearts.direction = Vector3.UP
	hearts.spread = 28.0
	hearts.gravity = Vector3(0, 0.12, 0)
	hearts.initial_velocity_min = 0.3
	hearts.initial_velocity_max = 0.85
	hearts.angle_min = -25.0
	hearts.angle_max = 25.0
	hearts.scale_amount_min = 0.13
	hearts.scale_amount_max = 0.27
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0))
	curve.add_point(Vector2(0.12, 1))
	curve.add_point(Vector2(0.7, 0.85))
	curve.add_point(Vector2(1, 0))
	hearts.scale_amount_curve = curve
	root.add_child(hearts)
	_hearts[id] = hearts


## Reaktion auf eine Antwort: je mehr Punkte, desto mehr Herzen; bei 0 nur ein Staubwölkchen.
func react(id: int, points: int) -> void:
	if not _hearts.has(id):
		return
	var hearts: CPUParticles3D = _hearts[id]
	if points <= 0:
		_fx.dust(hearts.global_position + Vector3(0, 0.6, 0.2), 0.5, Color(0.55, 0.5, 0.62))
		return
	hearts.amount = [0, 5, 11, 22][clampi(points, 0, 3)]
	hearts.restart()


func celebrate(id: int) -> void:
	if _hearts.has(id):
		react(id, 3)
		_fx.confetti((_hearts[id] as Node3D).global_position + Vector3(0, 0.8, 0.2), [ROSE, PINK, GOLD, Color.WHITE], 40, 0.7)


func _process(delta: float) -> void:
	_time += delta
	for i in _lights.size():
		var flicker := 0.9 + 0.1 * sin(_time * 11.0 + i * 1.7) + 0.07 * sin(_time * 23.0 + i)
		_lights[i].light_energy = 1.5 * flicker
		_flames[i].scale = Vector3(1.0, flicker * 1.05, 1.0)
		_flames[i].rotation.z = 0.12 * sin(_time * 5.0 + i)


## Flaches Herz mit etwas Dicke, 1 m hoch, Mitte im Ursprung.
static func heart_mesh() -> ArrayMesh:
	if _heart_mesh:
		return _heart_mesh
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var line := _heart_line(20)
	for i in line.size():
		var a: Vector2 = line[i]
		var b: Vector2 = line[(i + 1) % line.size()]
		for side: float in [1.0, -1.0]:
			var tip := Vector3(0, 0.05, 0.22 * side)
			var corners := [tip, Vector3(b.x, b.y, 0), Vector3(a.x, a.y, 0)] if side > 0 else [tip, Vector3(a.x, a.y, 0), Vector3(b.x, b.y, 0)]
			var normal: Vector3 = (corners[2] - corners[0]).cross(corners[1] - corners[0]).normalized()
			for corner: Vector3 in corners:
				tool.set_normal(normal)
				tool.add_vertex(corner)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.28, 0.45)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.2, 0.42)
	material.emission_energy_multiplier = 0.55
	material.roughness = 0.35
	tool.set_material(material)
	_heart_mesh = tool.commit()
	return _heart_mesh


static func _heart_line(steps: int) -> Array:
	var line: Array = []
	for i in steps:
		var a := TAU * i / steps
		line.append(Vector2(pow(sin(a), 3.0) * 0.55, (13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a)) / 30.0))
	return line


func _flame_mesh() -> Mesh:
	var mesh := SphereMesh.new()
	mesh.radius = 0.032
	mesh.height = 0.13
	mesh.radial_segments = 8
	mesh.rings = 5
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(2.2, 1.35, 0.5)
	mesh.material = material
	return mesh


func _booth_deco() -> ArrayMesh:
	var poly := LowPoly.new(41)
	var rng := poly.rng
	# Teppich
	for ring: Array in [[1.95, ROSE.darkened(0.4), 0.012], [1.8, GOLD, 0.016], [1.72, ROSE.darkened(0.2), 0.02], [1.1, PINK, 0.024], [1.02, ROSE.darkened(0.3), 0.028]]:
		poly.cone(ring[0], ring[0], ring[2], Vector3.ZERO, ring[1], 32)
	# Tisch mit Decke in Falten
	poly.cone(0.34, 0.12, 0.08, Vector3.ZERO, Color(0.3, 0.2, 0.16), 12)
	poly.cone(0.07, 0.07, 0.7, Vector3(0, 0.05, 0), Color(0.3, 0.2, 0.16), 8)
	for i in 28:
		var a := TAU * i / 28.0
		var b := TAU * (i + 1) / 28.0
		var low_a := 0.66 + 0.05 * (i % 2)
		var low_b := 0.66 + 0.05 * ((i + 1) % 2)
		var top_a := Vector3(cos(a) * 0.6, 0.77, sin(a) * 0.6)
		var top_b := Vector3(cos(b) * 0.6, 0.77, sin(b) * 0.6)
		poly.tri(Vector3(0, 0.775, 0), top_a, top_b, CREAM)
		poly.quad(top_a, Vector3(cos(a) * low_a, 0.42, sin(a) * low_a), Vector3(cos(b) * low_b, 0.42, sin(b) * low_b), top_b,
				PINK.lightened(0.15) if i % 2 else CREAM)
	# Gedeck auf beiden Seiten
	for z: float in [-0.34, 0.34]:
		poly.cone(0.13, 0.17, 0.02, Vector3(0, 0.775, z), Color.WHITE, 14)
		poly.cone(0.1, 0.11, 0.01, Vector3(0, 0.796, z), PINK, 14)
		poly.block(Vector3(0.02, 0.008, 0.2), Vector3(0.22, 0.782, z), Color(0.8, 0.8, 0.88))
		poly.block(Vector3(0.02, 0.008, 0.2), Vector3(-0.22, 0.782, z), Color(0.8, 0.8, 0.88))
		poly.cone(0.045, 0.045, 0.008, Vector3(-0.3, 0.777, z * 0.55), Color(0.85, 0.9, 1.0), 8)
		poly.cone(0.01, 0.01, 0.1, Vector3(-0.3, 0.78, z * 0.55), Color(0.85, 0.9, 1.0), 5)
		poly.cone(0.02, 0.055, 0.1, Vector3(-0.3, 0.88, z * 0.55), Color(1.0, 0.5, 0.55), 8)
	# Kerze im Halter, Rose in der Vase
	poly.cone(0.09, 0.06, 0.03, Vector3(0.3, 0.775, 0.08), GOLD, 10)
	poly.cone(0.034, 0.032, 0.14, Vector3(0.3, 0.8, 0.08), CREAM, 8)
	poly.cone(0.035, 0.05, 0.13, Vector3(-0.12, 0.775, -0.06), Color(0.55, 0.75, 0.95), 8)
	poly.block(Vector3(0.012, 0.24, 0.012), Vector3(-0.12, 0.98, -0.06), LEAF)
	_rose(poly, Vector3(-0.12, 1.11, -0.06), 0.06, ROSE)
	# Rosenbogen in Herzform hinter dem Date
	var line := _heart_line(44)
	for i in line.size():
		var a: Vector2 = line[i] * Vector2(3.3, 3.0)
		var b: Vector2 = line[(i + 1) % line.size()] * Vector2(3.3, 3.0)
		var at := Vector3(a.x, a.y + 1.62, -2.3)
		var span := b - a
		poly.block(Vector3(span.length() + 0.03, 0.09, 0.12), at + Vector3(span.x, span.y, 0) / 2.0, CREAM, Vector3(0, 0, span.angle()))
		poly.rock(Vector3(0.17, 0.15, 0.15), at + Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.05, 0.05), 0.02), LEAF.lightened(rng.randf() * 0.12), 0.2, 6)
		if i % 2 == 0:
			_rose(poly, at + Vector3(rng.randf_range(-0.06, 0.06), rng.randf_range(-0.06, 0.06), 0.15), rng.randf_range(0.09, 0.13), [ROSE, PINK, CREAM][(i / 2) % 3])
		if i % 4 == 1:
			poly.block(Vector3.ONE * 0.06, at + Vector3(0, 0, 0.2), Color(1.9, 1.4, 0.7), Vector3(0.6, 0.6, 0), true)
	# Zwei Blumenkübel am Fuß des Bogens
	for x: float in [-1.15, 1.15]:
		poly.cone(0.26, 0.34, 0.45, Vector3(x, 0, -2.25), Color(0.86, 0.52, 0.4), 10)
		poly.cone(0.37, 0.37, 0.07, Vector3(x, 0.42, -2.25), Color(0.86, 0.52, 0.4).lightened(0.12), 10)
		for k in 6:
			var a := k * 1.05
			var at := Vector3(x + cos(a) * 0.2, 0.6 + 0.08 * (k % 2), -2.25 + sin(a) * 0.2)
			poly.rock(Vector3.ONE * 0.13, at, LEAF, 0.2, 5)
			_rose(poly, at + Vector3(0, 0.1, 0.06), 0.09, [PINK, CREAM, ROSE][k % 3])
	# Rosenblätter auf dem Boden
	for i in 26:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.8, 2.6)
		poly.block(Vector3(0.09, 0.008, 0.06), Vector3(cos(a) * r, 0.036, sin(a) * r), ROSE.lightened(rng.randf() * 0.3), Vector3(0, a * 3.0, 0))
	var node := poly.commit(self)
	var mesh: ArrayMesh = node.mesh
	node.queue_free()
	return mesh


func _rose(poly: LowPoly, at: Vector3, size: float, color: Color) -> void:
	poly.rock(Vector3(size, size * 0.85, size), at, color, 0.12, 6)
	poly.rock(Vector3(size, size, size) * 0.6, at + Vector3(0.0, size * 0.25, size * 0.55), color.lightened(0.18), 0.1, 5)


## Boden, Brüstung mit Blumenkästen, Laternenmasten mit Lichterketten und Herzbäumchen zwischen den Tischen.
func _terrace() -> void:
	var half := _count * _spacing / 2.0 + 14.0
	var tiles := LowPoly.new(42)
	var columns := int(half * 2.0 / 1.25)
	for column in columns:
		for row in 9:
			var x := -half + (column + 0.5) * 1.25
			tiles.block(Vector3(1.21, 0.2, 1.21), Vector3(x, -0.1, 6.0 - row * 1.25), Color(0.8, 0.52, 0.5) if (column + row) % 2 else Color(0.93, 0.76, 0.66))
	tiles.commit(self)
	var poly := LowPoly.new(43)
	poly.block(Vector3(half * 2.0, 0.18, 0.4), Vector3(0, 0.09, EDGE_Z), CREAM.darkened(0.08))
	poly.block(Vector3(half * 2.0, 0.14, 0.44), Vector3(0, 0.98, EDGE_Z), CREAM)
	poly.block(Vector3(half * 2.0, 8.0, 0.3), Vector3(0, -4.0, EDGE_Z - 0.1), Color(0.5, 0.3, 0.42))
	for i in int(half * 2.0 / 0.42):
		var x := -half + (i + 0.5) * 0.42
		poly.cone(0.1, 0.07, 0.37, Vector3(x, 0.18, EDGE_Z), CREAM.darkened(0.04), 6)
		poly.cone(0.07, 0.1, 0.37, Vector3(x, 0.55, EDGE_Z), CREAM.darkened(0.04), 6)
	for i in _count + 3: # Masten zwischen den Tischen
		var x := (i - (_count + 2) / 2.0) * _spacing
		poly.block(Vector3(0.5, 1.2, 0.5), Vector3(x, 0.6, EDGE_Z), CREAM.darkened(0.05))
		poly.cone(0.06, 0.05, 3.4, Vector3(x, 1.2, EDGE_Z), Color(0.25, 0.18, 0.28), 8)
		poly.block(Vector3(0.24, 0.32, 0.24), Vector3(x, 4.7, EDGE_Z), Color(1.9, 1.35, 0.7), Vector3.ZERO, true)
		poly.cone(0.24, 0.02, 0.2, Vector3(x, 4.86, EDGE_Z), Color(0.25, 0.18, 0.28), 6)
		var last := Vector3(x, 4.5, EDGE_Z)
		for k in range(1, 15):
			var t := k / 14.0
			var p := Vector3(x + _spacing * t, 4.5 - sin(t * PI) * 1.15, EDGE_Z + sin(t * PI) * 0.5)
			var span := p - last
			poly.box(Vector3(0.02, 0.02, span.length()), Transform3D(Basis.looking_at(span.normalized(), Vector3.UP), (last + p) / 2.0), Color(0.2, 0.14, 0.24))
			if k < 14:
				poly.block(Vector3.ONE * 0.11, p - Vector3.UP * 0.1, Color(1.9, 1.4, 0.7) if k % 2 else Color(1.8, 0.8, 1.1), Vector3(0.6, 0.6, 0), true)
			last = p
		# Bäumchen, zum Herz geschnitten
		var foot := Vector3(x, 0, -1.9)
		poly.cone(0.3, 0.4, 0.5, foot, Color(0.62, 0.35, 0.5), 10)
		poly.cone(0.06, 0.05, 0.7, foot + Vector3.UP * 0.5, LowPoly.BARK, 6)
		for part: Array in [[Vector3(-0.3, 1.95, 0), 0.4], [Vector3(0.3, 1.95, 0), 0.4], [Vector3(0, 1.68, 0), 0.44], [Vector3(0, 1.36, 0), 0.27]]:
			poly.rock(Vector3.ONE * part[1], foot + part[0], LEAF, 0.08, 8)
		for k in 7:
			var a := k * 0.9
			_rose(poly, foot + Vector3(cos(a) * 0.45, 1.75 + sin(a) * 0.3, 0.36), 0.07, [ROSE, CREAM, PINK][k % 3])
	poly.commit(self)


## Dächer und Häuser im Dunst hinter der Brüstung, mit hellen Fenstern.
func _city() -> void:
	var poly := LowPoly.new(44)
	var rng := poly.rng
	var half := _count * _spacing / 2.0 + 70.0
	for layer: Array in [[-46.0, Color(0.82, 0.46, 0.56), 0.6, 4.4], [-32.0, Color(0.55, 0.31, 0.56), -1.6, 2.0], [-20.0, Color(0.33, 0.21, 0.46), -4.0, -0.6]]:
		var x := -half - 20.0
		while x < half:
			var wide := rng.randf_range(2.6, 5.2)
			var top := rng.randf_range(layer[2], layer[3])
			var color: Color = (layer[1] as Color).lightened(rng.randf() * 0.09)
			var z: float = layer[0] + rng.randf_range(-1.5, 1.5)
			poly.block(Vector3(wide, top + 14.0, 3.0), Vector3(x, (top - 14.0) / 2.0, z), color)
			match rng.randi() % 4:
				0:
					poly.cone(wide * 0.62, 0.0, wide * 0.5, Vector3(x, top, z), color.darkened(0.15), 4, Vector3(0, PI / 4.0, 0))
				1:
					poly.rock(Vector3(wide * 0.42, wide * 0.42, 1.4), Vector3(x, top, z), color.darkened(0.12), 0.0, 10)
					poly.cone(0.12, 0.0, 1.6, Vector3(x, top + wide * 0.4, z), color.darkened(0.12), 5)
				2:
					poly.block(Vector3(0.7, 1.2, 0.7), Vector3(x + wide * 0.2, top + 0.5, z), color.darkened(0.12))
			for k in 7:
				if rng.randf() < 0.75:
					poly.block(Vector3(0.36, 0.5, 0.1), Vector3(x + (rng.randi_range(-1, 1)) * wide * 0.28, top - 0.9 - rng.randi_range(0, 6) * 0.95, z + 1.52),
							Color(1.6, 1.1, 0.55), Vector3.ZERO, true)
			x += wide * rng.randf_range(0.9, 1.15)
	poly.commit(self, false)


func _put(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node
