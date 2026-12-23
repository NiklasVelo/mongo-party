extends Node3D
## Flakgelände zwischen Reichstag und Brandenburger Tor: Sandsackstände je Team, Kisten, Fahnen in Teamfarbe und die
## Ränder zum Laufen. Die Stadt ringsum steht in berlin.gd. Gebaut wird mit fester Saat: überall gleich.

const Rules := preload("rules.gd")
const Teams := preload("res://core/teams.gd")
const Berlin := preload("berlin.gd")
const Battlefield := preload("schlachtfeld.gd")
const Haze := preload("dunst.gd")

var _rng := RandomNumberGenerator.new()
var _bag_transforms: Array[Transform3D] = []


func build(rules: Rules, seed_value: int, visual: bool) -> void:
	_rng.seed = seed_value + 99
	# Boden und Ränder zum Laufen (die Figuren laufen nur auf Clients)
	if visual:
		var hole := Battlefield.HALF
		for side: float in [-1.0, 1.0]:
			_collider(Vector3(600, 2, 300), Vector3(0, -1, side * (150.0 + hole.y)))
			_collider(Vector3(300, 2, hole.y * 2.0), Vector3(side * (150.0 + hole.x), -1, 0))
	else:
		_collider(Vector3(5000, 2, 5000), Vector3(0, -1, 0))
	for side: float in [-1.0, 1.0]:
		_collider(Vector3(2, 12, Rules.GROUND.y * 2.0 + 4.0), Vector3(side * (Rules.GROUND.x + 1.0), 6, 0))
		_collider(Vector3(Rules.GROUND.x * 2.0 + 4.0, 12, 2), Vector3(0, 6, side * (Rules.GROUND.y + 1.0)))
	if not visual:
		return
	var city := Berlin.new()
	add_child(city)
	city.build()
	var ground := Battlefield.new()
	add_child(ground)
	ground.build(rules)
	var haze := Haze.new()
	add_child(haze)
	haze.build(ground)
	for st: Dictionary in rules.stations:
		_ring_of_bags(st["pos"], 3.1, 3, 0.9)
		_crates(st["pos"] + Vector3(2.0, 0, 1.6))
	for light in Rules.LIGHTS:
		_ring_of_bags(light, 3.3, 2, 1.2)
	# Sandsackwall am Rand, damit man sieht, wo das Gelände endet
	for side: float in [-1.0, 1.0]:
		_bag_line(Vector3(side * Rules.GROUND.x, 0, -Rules.GROUND.y), Vector3(side * Rules.GROUND.x, 0, Rules.GROUND.y))
		_bag_line(Vector3(-Rules.GROUND.x, 0, side * Rules.GROUND.y), Vector3(Rules.GROUND.x, 0, side * Rules.GROUND.y))
	for team in rules.team_count:
		_flag(rules.group_center(team) + Vector3(0, 0, -3.6), Teams.team_color(team))
	_build_bags()


func _bag_line(from: Vector3, to: Vector3) -> void:
	var along := (to - from).normalized()
	var turn := Basis(Vector3.UP, atan2(-along.z, along.x))
	for layer in 2:
		for k in int(from.distance_to(to) / 0.64):
			if (k / 16) % 5 == 4: # Lücken
				continue
			_bag_transforms.append(Transform3D(turn, from + along * (k + 0.5 * layer) * 0.64 + Vector3.UP * (0.15 + layer * 0.27)))


## Sandsackring mit Lücke als Zugang (nach hinten, +Z)
func _ring_of_bags(center: Vector3, radius: float, layers: int, gap: float) -> void:
	var around := int(TAU * radius / 0.62)
	for layer in layers:
		for k in around:
			var a := (k + (0.5 if layer % 2 == 1 else 0.0)) * TAU / around
			# Zugang nach hinten frei lassen
			if absf(angle_difference(a, PI / 2.0)) < gap / radius:
				continue
			var pos := center + Vector3(cos(a) * radius, 0.15 + layer * 0.27, sin(a) * radius)
			var basis := Basis(Vector3.UP, -a + PI / 2.0).rotated(Vector3.UP, _rng.randf_range(-0.08, 0.08))
			_bag_transforms.append(Transform3D(basis, pos))


func _build_bags() -> void:
	var bag := CapsuleMesh.new()
	bag.radius = 0.2
	bag.height = 0.7
	bag.radial_segments = 8
	bag.rings = 2
	var mm := _multimesh(bag, SurfaceMaterial.make(Color(0.55, 0.5, 0.37), SurfaceMaterial.Kind.DIRT), Vector3.ZERO)
	mm.multimesh.instance_count = _bag_transforms.size()
	for i in _bag_transforms.size():
		# Kapsel liegt quer (entlang X des Rings) und ist plattgedrückt
		var t := _bag_transforms[i]
		t.basis = t.basis * Basis(Vector3.FORWARD, PI / 2.0) * Basis.from_scale(Vector3(1.25, 1.0, 0.7))
		mm.multimesh.set_instance_transform(i, t)


func _collider(size: Vector3, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = pos
	add_child(body)


## Munitionskisten und ein Magazinkasten neben der Flak
func _crates(pos: Vector3) -> void:
	var wood := SurfaceMaterial.make(Color(0.34, 0.3, 0.2), SurfaceMaterial.Kind.WOOD)
	for k in 3:
		var c := _box(Vector3(0.7, 0.3, 0.4), pos + Vector3(0, 0.15 + k * 0.3, 0), wood)
		c.rotation.y = _rng.randf_range(-0.2, 0.2)


func _flag(pos: Vector3, color: Color) -> void:
	_box(Vector3(0.12, 7.0, 0.12), pos + Vector3(0, 3.5, 0), SurfaceMaterial.make(Color(0.3, 0.25, 0.2), SurfaceMaterial.Kind.WOOD))
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = color
	cloth.emission_enabled = true
	cloth.emission = color
	cloth.emission_energy_multiplier = 0.35
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	_box(Vector3(2.0, 1.3, 0.04), pos + Vector3(1.05, 6.2, 0), cloth)


func _multimesh(mesh: Mesh, material: Material, _offset: Vector3) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mmi.multimesh = mm
	mmi.material_override = material
	add_child(mmi)
	return mmi


func _box(size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	add_child(mi)
	return mi
