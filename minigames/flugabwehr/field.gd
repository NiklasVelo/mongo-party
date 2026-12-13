extends Node3D
## Das Gelände: weite Wiese bei Nacht, für jedes Team eine Zone mit Sandsackständen, zwischen den
## Zonen eine hohe Mauer mit Wald auf beiden Seiten, ringsum Waldränder. Bäume und Sandsäcke als
## MultiMesh (tausende Stück). Gebaut wird mit fester Saat: überall gleich.

const Rules := preload("rules.gd")
const Teams := preload("res://core/teams.gd")

var _rng := RandomNumberGenerator.new()
var _tree_transforms: Array[Transform3D] = []
var _bag_transforms: Array[Transform3D] = []


func build(rules: Rules, seed_value: int, visual: bool) -> void:
	_rng.seed = seed_value + 99
	var count := rules.team_count
	var half_width := count * Rules.ZONE_SPACING / 2.0
	# Boden: kollisionsfrei, nur zum Ansehen
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(5000, 5000)
	plane.subdivide_depth = 0
	ground.mesh = plane
	ground.material_override = SurfaceMaterial.make(Color(0.2, 0.27, 0.15), SurfaceMaterial.Kind.GRASS)
	add_child(ground)
	# Boden und Mauern zum Laufen (die Figuren laufen nur auf Clients)
	_collider(Vector3(5000, 2, 5000), Vector3(0, -1, 0))
	for x in Rules.wall_xs(count):
		_collider(Vector3(Rules.WALL_THICK + 2.4, Rules.WALL_HEIGHT + 2.0, Rules.WALL_LENGTH), Vector3(x, Rules.WALL_HEIGHT / 2.0, 0))
	if not visual:
		return
	# Mauern mit Wald
	for x in Rules.wall_xs(count):
		_wall(x)
		_forest(Rect2(x - Rules.WALL_THICK / 2.0 - Rules.FOREST_WIDTH - 2.0, -Rules.WALL_LENGTH / 2.0,
				Rules.FOREST_WIDTH, Rules.WALL_LENGTH), 5.5)
		_forest(Rect2(x + Rules.WALL_THICK / 2.0 + 2.0, -Rules.WALL_LENGTH / 2.0,
				Rules.FOREST_WIDTH, Rules.WALL_LENGTH), 5.5)
	# Waldränder ringsum (lichter, weiter weg)
	var outer := half_width + 10.0
	_forest(Rect2(-outer - 60.0, -Rules.WALL_LENGTH / 2.0, 60.0, Rules.WALL_LENGTH), 7.0)
	_forest(Rect2(outer, -Rules.WALL_LENGTH / 2.0, 60.0, Rules.WALL_LENGTH), 7.0)
	_forest(Rect2(-outer, 105.0, outer * 2.0, 50.0), 7.0)
	_forest(Rect2(-outer, -175.0, outer * 2.0, 50.0), 7.0)
	# Stände
	for i in rules.stations.size():
		var st: Dictionary = rules.stations[i]
		if st["role"] == Rules.Role.FLAK:
			_ring_of_bags(st["pos"], 3.1, 3, 0.9)
			_crates(st["pos"] + Vector3(2.0, 0, 1.6))
		else:
			_ring_of_bags(st["pos"], 3.3, 2, 1.2)
	for team in count:
		_flag(Vector3(Rules.zone_center(team, count) - 6.0, 0, -6.0), Teams.team_color(team))
	_rocks(rules, half_width)
	_build_trees()
	_build_bags()


## Hohe Mauer aus Bruchstein mit Pfeilern und Abdeckung
func _wall(x: float) -> void:
	var stone := SurfaceMaterial.make(Color(0.42, 0.41, 0.39), SurfaceMaterial.Kind.STONE)
	var cap := SurfaceMaterial.make(Color(0.33, 0.32, 0.31), SurfaceMaterial.Kind.STONE)
	_box(Vector3(Rules.WALL_THICK, Rules.WALL_HEIGHT, Rules.WALL_LENGTH), Vector3(x, Rules.WALL_HEIGHT / 2.0, 0), stone)
	_box(Vector3(Rules.WALL_THICK + 1.0, 1.0, Rules.WALL_LENGTH), Vector3(x, Rules.WALL_HEIGHT + 0.5, 0), cap)
	var z := -Rules.WALL_LENGTH / 2.0
	while z <= Rules.WALL_LENGTH / 2.0:
		_box(Vector3(Rules.WALL_THICK + 2.4, Rules.WALL_HEIGHT + 2.0, 3.0), Vector3(x, Rules.WALL_HEIGHT / 2.0 + 1.0, z), stone)
		z += 30.0


## Nadelwald in einem Rechteck (x, z), Abstand ungefähr spacing
func _forest(area: Rect2, spacing: float) -> void:
	var nx := int(area.size.x / spacing)
	var nz := int(area.size.y / spacing)
	for i in nx:
		for k in nz:
			var p := Vector3(area.position.x + (i + _rng.randf_range(0.1, 0.9)) * spacing, 0,
					area.position.y + (k + _rng.randf_range(0.1, 0.9)) * spacing)
			# Sehr unterschiedlich: junge Fichten, alte Riesen, schlanke und breite
			var s := _rng.randf_range(0.5, 1.0) if _rng.randf() < 0.35 else _rng.randf_range(0.9, 1.75)
			var wide := _rng.randf_range(0.75, 1.3)
			var t := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s * wide, s * _rng.randf_range(0.85, 1.35), s * wide)), p)
			_tree_transforms.append(t)


func _build_trees() -> void:
	# Ein Baum: Stamm plus drei Kegel, zu zwei Meshes zusammengefasst
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.18
	trunk.bottom_radius = 0.32
	trunk.height = 6.0
	trunk.radial_segments = 6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 3.4 - k * 0.9
		cone.height = 6.0 - k * 0.8
		cone.radial_segments = 7
		cone.rings = 1
		st.append_from(cone, 0, Transform3D(Basis(), Vector3(0, 5.0 + k * 3.6 + cone.height / 2.0, 0)))
	var crown := st.commit()
	var trunks := _multimesh(trunk, SurfaceMaterial.make(Color(0.26, 0.19, 0.13), SurfaceMaterial.Kind.WOOD), Vector3(0, 3.0, 0))
	var crowns := _multimesh(crown, SurfaceMaterial.make(Color(0.1, 0.2, 0.12), SurfaceMaterial.Kind.FOLIAGE), Vector3.ZERO)
	trunks.multimesh.instance_count = _tree_transforms.size()
	crowns.multimesh.instance_count = _tree_transforms.size()
	for i in _tree_transforms.size():
		var t := _tree_transforms[i]
		trunks.multimesh.set_instance_transform(i, t.translated_local(Vector3(0, 3.0, 0)))
		crowns.multimesh.set_instance_transform(i, t)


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


## Feldsteine und Findlinge, verstreut über die Wiesen (nicht auf den Ständen und Wegen)
func _rocks(rules: Rules, half_width: float) -> void:
	var transforms: Array[Transform3D] = []
	var tries := 0
	while transforms.size() < int(70 * rules.team_count) and tries < 3000:
		tries += 1
		var p := Vector3(_rng.randf_range(-half_width, half_width), 0, _rng.randf_range(-120.0, 100.0))
		var free := true
		for x in Rules.wall_xs(rules.team_count):
			if absf(p.x - x) < Rules.WALL_THICK / 2.0 + Rules.FOREST_WIDTH + 4.0:
				free = false
		for st: Dictionary in rules.stations:
			if p.distance_to(st["pos"]) < 9.0:
				free = false
		if absf(p.z + 8.0) < 10.0 and absf(p.x - _nearest_zone(p.x, rules.team_count)) < 45.0:
			free = false # Sammelplatz und Wege zu den Geräten
		if not free:
			continue
		# Meist kleine Steine, selten ein großer Findling
		var size := _rng.randf_range(0.25, 0.7) if _rng.randf() < 0.8 else _rng.randf_range(1.0, 2.6)
		var basis := Basis.from_euler(Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf() * TAU, _rng.randf_range(-0.4, 0.4)))
		basis = basis.scaled(Vector3(size * _rng.randf_range(0.8, 1.5), size * _rng.randf_range(0.5, 0.9), size * _rng.randf_range(0.8, 1.3)))
		transforms.append(Transform3D(basis, p + Vector3.UP * size * 0.15))
	var rock := SphereMesh.new()
	rock.radius = 1.0
	rock.height = 1.6
	rock.radial_segments = 7
	rock.rings = 4
	var mm := _multimesh(rock, SurfaceMaterial.make(Color(0.45, 0.44, 0.42), SurfaceMaterial.Kind.STONE), Vector3.ZERO)
	mm.multimesh.instance_count = transforms.size()
	for i in transforms.size():
		mm.multimesh.set_instance_transform(i, transforms[i])


func _nearest_zone(x: float, count: int) -> float:
	var best := Rules.zone_center(0, count)
	for team in count:
		if absf(Rules.zone_center(team, count) - x) < absf(best - x):
			best = Rules.zone_center(team, count)
	return best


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
