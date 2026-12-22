extends Node3D
## Kulisse der Rennbahn: Zuschauertribüne, Hecken, Bäume, Hügel, Wimpelketten und Konfetti. Nur Optik,
## mit fester Saat gebaut (überall gleich).

const CROWD_COLORS: Array[Color] = [Color(0.9, 0.3, 0.3), Color(0.25, 0.6, 0.9), Color(0.95, 0.8, 0.25),
	Color(0.65, 0.4, 0.85), Color(0.35, 0.75, 0.45), Color(0.95, 0.95, 0.92), Color(0.95, 0.55, 0.2)]

var _crowd: MultiMeshInstance3D
var _crowd_base: Array[Transform3D] = []
var _time := 0.0
## 0 = ruhig, 1 = tobt
var excitement := 0.0


## length = Rennstrecke, side = halbe Breite der Bahn
func build(length: float, side: float) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	_build_crowd(length, side, rng)
	_build_plants(length, side, rng)
	_build_pennants(length, side)


func _build_crowd(length: float, side: float, rng: RandomNumberGenerator) -> void:
	var stone := SurfaceMaterial.make(Color(0.62, 0.6, 0.66), SurfaceMaterial.Kind.STONE)
	var wood := SurfaceMaterial.make(Color(0.93, 0.92, 0.9), SurfaceMaterial.Kind.WOOD)
	var roof := SurfaceMaterial.make(Color(0.75, 0.2, 0.25), SurfaceMaterial.Kind.WOOD)
	# Lange Tribüne neben der Strecke; am Ziel steht die Tribüne der Mitspieler
	var from := -4.0
	var to := length - 20.0
	var middle := (from + to) / 2.0
	var back := -side - 4.2
	for row in 4:
		_box(Vector3(to - from, 0.7 + row * 0.7, 1.5), Vector3(middle, 0.35 + row * 0.35, back - row * 1.5), stone)
	_box(Vector3(to - from, 5.6, 0.3), Vector3(middle, 2.8, back - 5.6), wood)
	_box(Vector3(to - from + 1.0, 0.2, 7.0), Vector3(middle, 5.9, back - 2.6), roof).rotation.x = -0.07
	var x := from + 1.0
	while x <= to:
		_box(Vector3(0.22, 5.4, 0.22), Vector3(x, 2.7, back + 0.55), wood)
		x += 8.0
	var body := BoxMesh.new()
	body.size = Vector3(0.5, 0.95, 0.4)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.85
	body.material = material
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = body
	var colors: Array[Color] = []
	for row in 4:
		var seat := from + 0.7
		while seat < to - 0.4:
			if rng.randf() < 0.86:
				var at := Vector3(seat + rng.randf_range(-0.1, 0.1), 1.15 + row * 0.7, back - row * 1.5 + 0.1)
				_crowd_base.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf_range(-0.3, 0.3), 0)), at))
				colors.append(CROWD_COLORS[rng.randi() % CROWD_COLORS.size()].darkened(rng.randf_range(0.0, 0.2)))
				# Kopf als zweiter, kleiner Quader in derselben Menge
				_crowd_base.append(Transform3D(Basis.from_scale(Vector3(0.72, 0.4, 0.85)), at + Vector3(0, 0.68, 0)))
				colors.append([Color(0.98, 0.8, 0.66), Color(0.75, 0.5, 0.36), Color(0.48, 0.31, 0.22)][rng.randi() % 3])
			seat += 0.95
	multi.instance_count = _crowd_base.size()
	for i in _crowd_base.size():
		multi.set_instance_transform(i, _crowd_base[i])
		multi.set_instance_color(i, colors[i])
	_crowd = MultiMeshInstance3D.new()
	_crowd.multimesh = multi
	_crowd.set_meta("glatt", true)
	add_child(_crowd)


func _build_plants(length: float, side: float, rng: RandomNumberGenerator) -> void:
	var hedge := SurfaceMaterial.make(Color(0.2, 0.45, 0.22), SurfaceMaterial.Kind.FOLIAGE)
	var trunk := SurfaceMaterial.make(Color(0.42, 0.29, 0.19), SurfaceMaterial.Kind.WOOD)
	var x := -9.0
	while x < length + 12.0:
		# Niedrige Blumenhecke an der Kameraseite, sie verdeckt niemanden
		_box(Vector3(2.8, 0.45, 0.6), Vector3(x, 0.2, side + 2.6), hedge)
		for i in 4:
			var bloom := _ball(Vector3(x - 1.05 + i * 0.7, 0.47, side + 2.6 + rng.randf_range(-0.2, 0.2)), 0.11,
					SurfaceMaterial.make(CROWD_COLORS[rng.randi() % CROWD_COLORS.size()], SurfaceMaterial.Kind.PLASTER))
			bloom.scale.y = 0.7
		x += 3.1
	for i in 26:
		var at := Vector3(-22.0 + i * (length + 44.0) / 25.0, 0, -side - 14.0 - rng.randf_range(0.0, 9.0))
		var height := rng.randf_range(2.6, 4.4)
		_box(Vector3(0.5, height, 0.5), at + Vector3(0, height / 2.0, 0), trunk)
		var leaves := SurfaceMaterial.make([Color(0.27, 0.55, 0.25), Color(0.36, 0.62, 0.28), Color(0.95, 0.62, 0.72)][rng.randi() % 3],
				SurfaceMaterial.Kind.FOLIAGE)
		for blob in 3:
			_ball(at + Vector3(rng.randf_range(-1.0, 1.0), height + rng.randf_range(0.2, 1.6), rng.randf_range(-0.8, 0.8)),
					rng.randf_range(1.3, 2.0), leaves)
	for i in 7:
		var hill := _ball(Vector3(-30.0 + i * 24.0, -4.0, -62.0 - (i % 2) * 14.0), 1.0,
				SurfaceMaterial.make(Color(0.42, 0.62, 0.45).lightened(0.08 * (i % 2)), SurfaceMaterial.Kind.GRASS))
		hill.scale = Vector3(rng.randf_range(20.0, 28.0), rng.randf_range(12.0, 19.0), 14.0)


func _build_pennants(length: float, side: float) -> void:
	var pole := SurfaceMaterial.make(Color(0.95, 0.94, 0.9), SurfaceMaterial.Kind.WOOD)
	var number := 0
	var x := 0.0
	while x < length - 14.0:
		_box(Vector3(0.14, 4.2, 0.14), Vector3(x, 2.1, -side - 2.4), pole)
		if x + 9.0 < length - 14.0:
			for i in 12:
				var t := (i + 0.5) / 12.0
				var flag := PrismMesh.new()
				flag.size = Vector3(0.5, 0.55, 0.04)
				var node := MeshInstance3D.new()
				node.mesh = flag
				node.material_override = SurfaceMaterial.make(CROWD_COLORS[number % 5], SurfaceMaterial.Kind.PLASTER)
				node.position = Vector3(x + t * 9.0, 4.0 - sin(t * PI) * 0.7, -side - 2.4)
				node.rotation.z = PI
				add_child(node)
				number += 1
		x += 9.0


## Konfetti am Zielbogen.
func celebrate(at: Vector3) -> void:
	if NetworkManager.is_dedicated_server():
		return
	for side: float in [-1.0, 1.0]:
		var paper := CPUParticles3D.new()
		paper.one_shot = true
		paper.explosiveness = 0.8
		paper.amount = 90
		paper.lifetime = 3.5
		paper.position = at + Vector3(0, 0, side * 5.5)
		paper.direction = Vector3(-0.2, 1.0, -side * 0.55)
		paper.spread = 24.0
		paper.initial_velocity_min = 7.0
		paper.initial_velocity_max = 13.0
		paper.gravity = Vector3(0, -6.0, 0)
		paper.damping_min = 1.0
		paper.damping_max = 2.5
		paper.angular_velocity_min = -300.0
		paper.angular_velocity_max = 300.0
		var ramp := Gradient.new()
		ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
		ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8])
		ramp.colors = PackedColorArray(CROWD_COLORS.slice(0, 5))
		paper.color_initial_ramp = ramp
		var piece := BoxMesh.new()
		piece.size = Vector3(0.16, 0.02, 0.1)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.vertex_color_use_as_albedo = true
		piece.material = material
		paper.mesh = piece
		add_child(paper)
		paper.emitting = true
		paper.finished.connect(paper.queue_free)


func _process(delta: float) -> void:
	_time += delta
	if _crowd == null or excitement <= 0.01:
		return
	for i in _crowd_base.size():
		var base := _crowd_base[i]
		# Körper und Kopf (Paare) hüpfen zusammen
		base.origin.y += absf(sin(_time * 6.0 + (i / 2) * 1.7)) * 0.28 * excitement
		_crowd.multimesh.set_instance_transform(i, base)


func _box(size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	add_child(node)
	return node


func _ball(at: Vector3, radius: float, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 10
	mesh.rings = 5
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	add_child(node)
	return node
