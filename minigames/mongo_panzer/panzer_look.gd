extends RefCounted
## Mongo-Panzer: Aussehen (Panzer, Arena, Geschosse, Minen), alles aus Code.
## Einbinden per: const Look := preload("res://minigames/mongo_panzer/panzer_look.gd")
## Materialien werden beim Bauen fertig eingestellt; zur Laufzeit ändern sich nur Werte
## (Farbe, Leuchtstärke), nie Material-Features (AGENTS.md, Shader-Varianten).

const Rules := preload("res://minigames/mongo_panzer/panzer_rules.gd")

const WALL_HEIGHT := 1.25
const CRATE_HEIGHT := 1.0
const WALL_COLOR := Color(0.72, 0.66, 0.56)
const WALL_TOP := Color(0.8, 0.75, 0.66)
const CRATE_COLOR := Color(0.62, 0.42, 0.22)
const CRATE_BAND := Color(0.42, 0.27, 0.13)
const FLOOR_COLOR := Color(0.78, 0.68, 0.5)
const FLOOR_DARK := Color(0.72, 0.62, 0.45)
const GRASS_COLOR := Color(0.36, 0.56, 0.3)
const TRACK_COLOR := Color(0.16, 0.16, 0.17)
const WRECK_COLOR := Color(0.13, 0.12, 0.11)
## Geschoss leuchtet (Farbe > 1 glüht über das Glow aus VisualStyle)
const BULLET_COLOR := Color(2.4, 1.7, 0.6)


# --- Arena -------------------------------------------------------------------------

## Boden, Wiese ringsum und ein paar Bäume. Nur einmal pro Minispiel.
static func build_surroundings(parent: Node3D) -> void:
	var grass := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(160, 120)
	grass.mesh = plane
	grass.position.y = -0.02
	grass.material_override = SurfaceMaterial.make(GRASS_COLOR, SurfaceMaterial.Kind.GRASS)
	parent.add_child(grass)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var trunk_mat := SurfaceMaterial.make(Color(0.4, 0.27, 0.16), SurfaceMaterial.Kind.WOOD)
	var leaf_mats := [SurfaceMaterial.make(Color(0.24, 0.48, 0.22), SurfaceMaterial.Kind.FOLIAGE),
			SurfaceMaterial.make(Color(0.3, 0.55, 0.24), SurfaceMaterial.Kind.FOLIAGE)]
	for i in 46:
		var angle := rng.randf() * TAU
		var pos := Vector3(cos(angle) * rng.randf_range(26.0, 55.0), 0, sin(angle) * rng.randf_range(18.0, 40.0))
		var tree := Node3D.new()
		tree.position = pos
		var trunk := MeshInstance3D.new()
		var trunk_mesh := CylinderMesh.new()
		trunk_mesh.top_radius = 0.18
		trunk_mesh.bottom_radius = 0.25
		trunk_mesh.height = 1.6
		trunk_mesh.radial_segments = 6
		trunk.mesh = trunk_mesh
		trunk.position.y = 0.8
		trunk.material_override = trunk_mat
		tree.add_child(trunk)
		var crown := MeshInstance3D.new()
		var crown_mesh := CylinderMesh.new()
		crown_mesh.top_radius = 0.0
		crown_mesh.bottom_radius = rng.randf_range(1.1, 1.7)
		crown_mesh.height = rng.randf_range(2.4, 3.4)
		crown_mesh.radial_segments = 7
		crown.mesh = crown_mesh
		crown.position.y = 1.4 + crown_mesh.height / 2.0
		crown.material_override = leaf_mats[i % 2]
		tree.add_child(crown)
		tree.scale = Vector3.ONE * rng.randf_range(0.8, 1.3)
		parent.add_child(tree)


## Arena aus dem Raster: Boden, Mauern, Kisten, dazu Kollision (Ebene 1).
## Ergebnis: Zelle -> Knoten der Kiste (zum Wegsprengen).
static func build_arena(parent: Node3D, rules: Rules) -> Dictionary:
	var crates := {}
	var extent := rules.extent()
	# Boden: Schachbrett aus zwei Sandtönen, darunter eine Platte für die Kollision
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(extent.x + 4.0, 1.0, extent.y + 4.0)
	floor_shape.shape = floor_box
	floor_shape.position.y = -0.5
	floor_body.add_child(floor_shape)
	parent.add_child(floor_body)
	var tile := PlaneMesh.new()
	tile.size = Vector2(Rules.CELL, Rules.CELL)
	var floor_mats := [SurfaceMaterial.make(FLOOR_COLOR, SurfaceMaterial.Kind.DIRT),
			SurfaceMaterial.make(FLOOR_DARK, SurfaceMaterial.Kind.DIRT)]
	var wall_mesh := BoxMesh.new()
	wall_mesh.size = Vector3(Rules.CELL, WALL_HEIGHT, Rules.CELL)
	var wall_cap := BoxMesh.new()
	wall_cap.size = Vector3(Rules.CELL + 0.06, 0.12, Rules.CELL + 0.06)
	var wall_mat := SurfaceMaterial.make(WALL_COLOR, SurfaceMaterial.Kind.STONE)
	var cap_mat := SurfaceMaterial.make(WALL_TOP, SurfaceMaterial.Kind.STONE)
	var wall_shape := BoxShape3D.new()
	wall_shape.size = Vector3(Rules.CELL, WALL_HEIGHT, Rules.CELL)
	var walls := StaticBody3D.new()
	walls.collision_layer = 1
	walls.collision_mask = 0
	parent.add_child(walls)
	for z in rules.height:
		for x in rules.width:
			var c := Vector2i(x, z)
			var center := rules.cell_center(c)
			match rules.get_cell(c):
				Rules.Cell.WALL:
					var wall := MeshInstance3D.new()
					wall.mesh = wall_mesh
					wall.material_override = wall_mat
					wall.position = center + Vector3(0, WALL_HEIGHT / 2.0, 0)
					parent.add_child(wall)
					var cap := MeshInstance3D.new()
					cap.mesh = wall_cap
					cap.material_override = cap_mat
					cap.position = center + Vector3(0, WALL_HEIGHT, 0)
					parent.add_child(cap)
					var col := CollisionShape3D.new()
					col.shape = wall_shape
					col.position = wall.position
					walls.add_child(col)
				Rules.Cell.CRATE:
					crates[c] = _build_crate(parent, center)
					_add_floor_tile(parent, tile, floor_mats[(x + z) % 2], center)
				_:
					_add_floor_tile(parent, tile, floor_mats[(x + z) % 2], center)
	return crates


static func _add_floor_tile(parent: Node3D, mesh: Mesh, mat: Material, center: Vector3) -> void:
	var tile := MeshInstance3D.new()
	tile.mesh = mesh
	tile.material_override = mat
	tile.position = center + Vector3(0, 0.005, 0)
	tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(tile)


## Holzkiste mit dunklen Bändern und eigener Kollision (fällt beim Sprengen weg).
static func _build_crate(parent: Node3D, center: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	var size := Rules.CELL - 0.08
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size, CRATE_HEIGHT, size)
	box.mesh = mesh
	box.position.y = CRATE_HEIGHT / 2.0
	box.material_override = SurfaceMaterial.make(CRATE_COLOR, SurfaceMaterial.Kind.WOOD)
	body.add_child(box)
	var band_mat := SurfaceMaterial.make(CRATE_BAND, SurfaceMaterial.Kind.WOOD)
	for i in 2:
		var band := MeshInstance3D.new()
		var band_mesh := BoxMesh.new()
		band_mesh.size = Vector3(size + 0.04, 0.12, 0.16) if i == 0 else Vector3(0.16, 0.12, size + 0.04)
		band.mesh = band_mesh
		band.position.y = CRATE_HEIGHT + 0.0
		band.material_override = band_mat
		body.add_child(band)
	var cross := MeshInstance3D.new()
	var cross_mesh := BoxMesh.new()
	cross_mesh.size = Vector3(size + 0.03, 0.14, 0.14)
	cross.mesh = cross_mesh
	cross.position.y = CRATE_HEIGHT * 0.5
	cross.rotation.z = atan2(CRATE_HEIGHT, size)
	cross.material_override = band_mat
	body.add_child(cross)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(Rules.CELL, CRATE_HEIGHT, Rules.CELL)
	shape.shape = box_shape
	shape.position.y = CRATE_HEIGHT / 2.0
	body.add_child(shape)
	parent.add_child(body)
	return body


# --- Panzer ------------------------------------------------------------------------

## Panzer in Spielerfarbe: Wanne mit Ketten (dreht mit der Fahrtrichtung), Turm mit Rohr (dreht
## zum Ziel). team_color: Streifen auf der Wanne (Team-Modus), sonst durchsichtig = keiner.
## Ergebnis: { "root", "hull", "turret", "paint" (Materialien, die beim Wrack dunkel werden) }
static func build_tank(color: Color, team_color: Color) -> Dictionary:
	var root := Node3D.new()
	root.name = "Tank"
	var hull := Node3D.new()
	root.add_child(hull)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = 0.55
	var dark := StandardMaterial3D.new()
	dark.albedo_color = color.darkened(0.3)
	dark.roughness = 0.6
	var track := StandardMaterial3D.new()
	track.albedo_color = TRACK_COLOR
	track.roughness = 0.9
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.3, 0.31, 0.32)
	metal.roughness = 0.5
	metal.metallic = 0.4
	_box(hull, Vector3(0.78, 0.32, 1.25), Vector3(0, 0.38, 0), paint)
	# Schräge Bugplatte und Heck
	var bow := _box(hull, Vector3(0.78, 0.08, 0.36), Vector3(0, 0.5, -0.66), dark)
	bow.rotation.x = 0.45
	_box(hull, Vector3(0.7, 0.18, 0.12), Vector3(0, 0.36, 0.66), dark)
	for side in [-1.0, 1.0]:
		_box(hull, Vector3(0.24, 0.34, 1.45), Vector3(side * 0.5, 0.2, 0), track)
		_box(hull, Vector3(0.28, 0.05, 1.3), Vector3(side * 0.5, 0.4, 0), dark) # Kettenblech
		for k in 4:
			var wheel := MeshInstance3D.new()
			var wheel_mesh := CylinderMesh.new()
			wheel_mesh.top_radius = 0.13
			wheel_mesh.bottom_radius = 0.13
			wheel_mesh.height = 0.06
			wheel_mesh.radial_segments = 10
			wheel.mesh = wheel_mesh
			wheel.material_override = metal
			wheel.rotation.z = PI / 2.0
			wheel.position = Vector3(side * 0.63, 0.18, -0.48 + k * 0.32)
			hull.add_child(wheel)
	if team_color.a > 0.0:
		var band := StandardMaterial3D.new()
		band.albedo_color = team_color
		band.roughness = 0.5
		_box(hull, Vector3(0.8, 0.04, 0.18), Vector3(0, 0.55, 0.42), band)
	var turret := Node3D.new()
	turret.position.y = 0.54
	root.add_child(turret)
	var dome := MeshInstance3D.new()
	var dome_mesh := CylinderMesh.new()
	dome_mesh.top_radius = 0.3
	dome_mesh.bottom_radius = 0.38
	dome_mesh.height = 0.24
	dome_mesh.radial_segments = 10
	dome.mesh = dome_mesh
	dome.position.y = 0.12
	dome.material_override = paint
	turret.add_child(dome)
	var barrel := MeshInstance3D.new()
	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.06
	barrel_mesh.bottom_radius = 0.075
	barrel_mesh.height = 0.75
	barrel_mesh.radial_segments = 8
	barrel.mesh = barrel_mesh
	barrel.rotation.x = -PI / 2.0
	barrel.position = Vector3(0, 0.13, -0.62)
	barrel.material_override = metal
	turret.add_child(barrel)
	var muzzle := MeshInstance3D.new()
	var muzzle_mesh := CylinderMesh.new()
	muzzle_mesh.top_radius = 0.095
	muzzle_mesh.bottom_radius = 0.095
	muzzle_mesh.height = 0.12
	muzzle_mesh.radial_segments = 8
	muzzle.mesh = muzzle_mesh
	muzzle.rotation.x = -PI / 2.0
	muzzle.position = Vector3(0, 0.13, -0.98)
	muzzle.material_override = dark
	turret.add_child(muzzle)
	# Lukenring, aus dem die Figur schaut
	var hatch := MeshInstance3D.new()
	var hatch_mesh := CylinderMesh.new()
	hatch_mesh.top_radius = 0.22
	hatch_mesh.bottom_radius = 0.22
	hatch_mesh.height = 0.05
	hatch_mesh.radial_segments = 10
	hatch.mesh = hatch_mesh
	hatch.position = Vector3(0, 0.26, 0.06)
	hatch.material_override = metal
	turret.add_child(hatch)
	return { "root": root, "hull": hull, "turret": turret, "paint": [paint, dark] }


static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = mat
	instance.position = pos
	parent.add_child(instance)
	return instance


## Panzer zum Wrack machen (oder wieder heil): nur Farben ändern.
static func set_wrecked(tank: Dictionary, color: Color, wrecked: bool) -> void:
	var paint: Array = tank["paint"]
	(paint[0] as StandardMaterial3D).albedo_color = WRECK_COLOR if wrecked else color
	(paint[1] as StandardMaterial3D).albedo_color = WRECK_COLOR.darkened(0.3) if wrecked else color.darkened(0.3)


## Rauch über einem Wrack (läuft, bis der Knoten weg ist)
static func make_smoke() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 14
	p.lifetime = 1.6
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 15.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 1.4
	p.gravity = Vector3(0.3, 0.4, 0)
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.6
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(1, 1.6))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(0.2, 0.2, 0.2, 0.7), Color(0.4, 0.4, 0.4, 0.0)])
	p.color_ramp = ramp
	p.mesh = _puff_mesh(0.22)
	p.position.y = 0.8
	return p


# --- Geschosse und Minen -----------------------------------------------------------

## Geschoss: leuchtende Granate mit Rauchspur. Die Spitze zeigt nach -Z.
static func make_bullet() -> Node3D:
	var root := Node3D.new()
	var shell := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.1
	mesh.height = 0.38
	mesh.radial_segments = 8
	mesh.rings = 2
	shell.mesh = mesh
	shell.rotation.x = -PI / 2.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = BULLET_COLOR
	shell.material_override = mat
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shell)
	var trail := CPUParticles3D.new()
	trail.name = "Trail"
	trail.amount = 18
	trail.lifetime = 0.45
	trail.local_coords = false
	trail.direction = Vector3.UP
	trail.spread = 30.0
	trail.initial_velocity_min = 0.1
	trail.initial_velocity_max = 0.3
	trail.gravity = Vector3.ZERO
	trail.scale_amount_min = 0.6
	trail.scale_amount_max = 1.0
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(0.9, 0.88, 0.85, 0.6), Color(0.9, 0.9, 0.9, 0.0)])
	trail.color_ramp = ramp
	trail.mesh = _puff_mesh(0.09)
	root.add_child(trail)
	return root


## Mine: flache gelbe Scheibe mit schwarzem Ring und rotem Licht obendrauf.
## Ergebnis: { "root", "light" (StandardMaterial3D mit Emission, nur die Stärke ändern) }
static func make_mine() -> Dictionary:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.3
	mesh.bottom_radius = 0.36
	mesh.height = 0.12
	mesh.radial_segments = 12
	body.mesh = mesh
	body.position.y = 0.06
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.78, 0.15)
	mat.roughness = 0.5
	body.material_override = mat
	root.add_child(body)
	var ring := MeshInstance3D.new()
	var ring_mesh := CylinderMesh.new()
	ring_mesh.top_radius = 0.2
	ring_mesh.bottom_radius = 0.2
	ring_mesh.height = 0.04
	ring_mesh.radial_segments = 12
	ring.mesh = ring_mesh
	ring.position.y = 0.13
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.1, 0.1, 0.1)
	ring.material_override = ring_mat
	root.add_child(ring)
	var lamp := MeshInstance3D.new()
	var lamp_mesh := SphereMesh.new()
	lamp_mesh.radius = 0.08
	lamp_mesh.height = 0.12
	lamp_mesh.radial_segments = 8
	lamp_mesh.rings = 4
	lamp.mesh = lamp_mesh
	lamp.position.y = 0.16
	var light := StandardMaterial3D.new()
	light.albedo_color = Color(0.5, 0.05, 0.05)
	light.emission_enabled = true
	light.emission = Color(1.0, 0.15, 0.1)
	light.emission_energy_multiplier = 0.0
	lamp.material_override = light
	root.add_child(lamp)
	return { "root": root, "light": light }


## Kurzer Funkenregen (Abprall, Kiste, Schuss)
static func burst(parent: Node3D, pos: Vector3, color: Color, amount: int, speed: float, size: float,
		lifetime := 0.5) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false # erst am Zielort starten, sonst pufft es am Ursprung (Kartenmitte)
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = lifetime
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -12, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mesh.material = mat
	p.mesh = mesh
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	var tween := parent.create_tween()
	tween.tween_interval(lifetime + 0.5)
	tween.tween_callback(p.queue_free)


static func _puff_mesh(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mesh.material = mat
	return mesh
