extends RefCounted
## Piratenschiffe: alles Sichtbare aus Code (Meer, Schatzinsel, Felsen, Schiffe, Kugeln, Effekte).
## Nur Optik, keine Spielregeln. Material-Features werden nur beim Bau gesetzt (AGENTS.md).

const Rules := preload("res://minigames/piratenschiffe/schiff_rules.gd")

const WOOD := Color(0.5, 0.33, 0.19)
const WOOD_DARK := Color(0.34, 0.22, 0.13)
const SAND := Color(0.9, 0.8, 0.55)
const ROCK := Color(0.45, 0.43, 0.42)
const IRON := Color(0.16, 0.16, 0.18)
const GOLD := Color(1.0, 0.78, 0.2)
## Die Zielanzeige glüht leicht (Farbe > 1 über das Glow aus VisualStyle)
const MARKER_COLOR := Color(1.6, 1.25, 0.4, 0.9)


# --- Seegebiet -----------------------------------------------------------------------

## Meer, Schatzinsel mit Palmen und Truhe, Bojen um die Schatzbucht und Felsen am Rand.
## Ergebnis: { "zone_mat": StandardMaterial3D (Farbe des Rings), "chest": Node3D }
static func build_world(parent: Node3D, arena: float) -> Dictionary:
	var sea := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(arena * 2.0 + 260.0, arena * 2.0 + 260.0)
	plane.subdivide_width = 140
	plane.subdivide_depth = 140
	sea.mesh = plane
	var sea_mat := ShaderMaterial.new()
	sea_mat.shader = preload("res://minigames/flieger/water.gdshader")
	sea_mat.set_shader_parameter("wave_height", 0.22)
	sea_mat.set_shader_parameter("wave_scale", 2.2)
	sea_mat.set_shader_parameter("deep_color", Color(0.08, 0.36, 0.56))
	sea_mat.set_shader_parameter("shallow_color", Color(0.18, 0.6, 0.72))
	sea.material_override = sea_mat
	sea.position.y = -0.15
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(sea)
	var result := _build_island(parent)
	# Ring der Schatzbucht: flacher, leuchtender Reif auf dem Wasser und Bojen mit Fähnchen
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = Rules.ZONE_RADIUS - 0.18
	torus.outer_radius = Rules.ZONE_RADIUS + 0.18
	torus.rings = 64
	torus.ring_segments = 4
	ring.mesh = torus
	ring.scale = Vector3(1, 0.15, 1)
	ring.position.y = 0.12
	var zone_mat := StandardMaterial3D.new()
	zone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	zone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	zone_mat.albedo_color = Color(1.4, 1.15, 0.5, 0.55)
	ring.material_override = zone_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ring)
	result["zone_mat"] = zone_mat
	var buoy_mat := SurfaceMaterial.make(Color(0.85, 0.2, 0.15), SurfaceMaterial.Kind.PLASTER)
	var white := SurfaceMaterial.make(Color(0.95, 0.95, 0.92), SurfaceMaterial.Kind.PLASTER)
	for i in 16:
		var angle := TAU * i / 16.0
		var buoy := Node3D.new()
		buoy.position = Vector3(sin(angle), 0, cos(angle)) * Rules.ZONE_RADIUS
		var body := _cylinder(buoy, 0.45, 0.55, 1.0, Vector3(0, 0.3, 0), buoy_mat if i % 2 == 0 else white)
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_box(buoy, Vector3(0.06, 1.6, 0.06), Vector3(0, 1.4, 0), SurfaceMaterial.make(WOOD_DARK, SurfaceMaterial.Kind.WOOD))
		_box(buoy, Vector3(0.05, 0.4, 0.6), Vector3(0, 1.95, 0.3), SurfaceMaterial.make(GOLD, SurfaceMaterial.Kind.PLASTER))
		parent.add_child(buoy)
	_build_rocks(parent, arena)
	return result


static func _build_island(parent: Node3D) -> Dictionary:
	var sand_mat := SurfaceMaterial.make(SAND, SurfaceMaterial.Kind.DIRT)
	var grass_mat := SurfaceMaterial.make(Color(0.36, 0.62, 0.28), SurfaceMaterial.Kind.GRASS)
	_cylinder(parent, Rules.ISLAND_RADIUS - 1.5, Rules.ISLAND_RADIUS + 0.6, 2.4, Vector3(0, -0.6, 0), sand_mat, 14)
	_cylinder(parent, Rules.ISLAND_RADIUS - 4.0, Rules.ISLAND_RADIUS - 2.0, 1.6, Vector3(0, 1.0, 0), grass_mat, 12)
	_cylinder(parent, 2.2, 3.6, 1.4, Vector3(0, 2.2, 0.5), grass_mat, 9)
	# Palmen
	var trunk_mat := SurfaceMaterial.make(Color(0.55, 0.4, 0.25), SurfaceMaterial.Kind.WOOD)
	var leaf_mat := SurfaceMaterial.make(Color(0.2, 0.55, 0.22), SurfaceMaterial.Kind.FOLIAGE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1720
	for i in 6:
		var angle := TAU * i / 6.0 + rng.randf_range(-0.3, 0.3)
		var base := Vector3(sin(angle), 0, cos(angle)) * rng.randf_range(3.6, 5.6) + Vector3(0, 1.6, 0)
		var palm := Node3D.new()
		palm.position = base
		palm.rotation = Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2))
		var height := rng.randf_range(4.0, 5.5)
		for k in 4:
			_cylinder(palm, 0.2 - k * 0.02, 0.24 - k * 0.02, height / 4.0, Vector3(k * 0.12, height / 8.0 + k * height / 4.0, 0), trunk_mat, 6)
		for k in 6:
			var leaf := Node3D.new()
			leaf.position = Vector3(0.48, height, 0)
			leaf.rotation = Vector3(0, TAU * k / 6.0, -0.45)
			_box(leaf, Vector3(2.4, 0.06, 0.6), Vector3(1.1, 0, 0), leaf_mat)
			palm.add_child(leaf)
		parent.add_child(palm)
	# Schatztruhe auf dem Hügel, glänzt
	var chest := make_chest(1.4)
	chest.position = Vector3(0, 2.9, 0.5)
	parent.add_child(chest)
	# Flagge mit Totenkopf-Farben
	_box(parent, Vector3(0.12, 5.0, 0.12), Vector3(-1.6, 5.0, -0.6), SurfaceMaterial.make(WOOD_DARK, SurfaceMaterial.Kind.WOOD))
	_box(parent, Vector3(0.04, 1.2, 1.8), Vector3(-1.6, 6.8, 0.3), SurfaceMaterial.make(Color(0.08, 0.08, 0.1), SurfaceMaterial.Kind.PLASTER))
	_box(parent, Vector3(0.05, 0.4, 0.4), Vector3(-1.6, 6.9, 0.3), SurfaceMaterial.make(Color(0.95, 0.95, 0.9), SurfaceMaterial.Kind.PLASTER))
	return { "chest": chest }


## Felsen rund um das Seegebiet (dahinter geht es nicht weiter).
static func _build_rocks(parent: Node3D, arena: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	var mat := SurfaceMaterial.make(ROCK, SurfaceMaterial.Kind.STONE)
	var moss := SurfaceMaterial.make(Color(0.35, 0.45, 0.3), SurfaceMaterial.Kind.STONE)
	var count := int(TAU * arena / 6.0)
	for i in count:
		var angle := TAU * i / count + rng.randf_range(-0.03, 0.03)
		var r := arena + rng.randf_range(1.5, 4.0)
		var rock := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = rng.randf_range(0.6, 1.6)
		mesh.bottom_radius = rng.randf_range(2.6, 3.8)
		mesh.height = rng.randf_range(2.0, 6.5)
		mesh.radial_segments = 5
		mesh.rings = 1
		rock.mesh = mesh
		rock.material_override = moss if i % 3 == 0 else mat
		rock.position = Vector3(sin(angle) * r, mesh.height / 2.0 - 0.6, cos(angle) * r)
		rock.rotation = Vector3(rng.randf_range(-0.15, 0.15), rng.randf() * TAU, rng.randf_range(-0.15, 0.15))
		parent.add_child(rock)


# --- Schiff --------------------------------------------------------------------------

## Ein Schiff in Mannschaftsfarbe. Der Bug zeigt nach -Z. gunners: so viele Kanonenpaare.
## Ergebnis: { "root" (Position/Gier), "body" (schaukelt, sinkt; Figuren hängen hier dran),
##   "cannons": Array von [Steuerbord-Drehpunkt, Backbord-Drehpunkt] je Kanonier-Platz,
##   "wheel", "sail", "label" (Label3D), "hull_mats" }
static func build_ship(color: Color, gunners: int, title: String) -> Dictionary:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var wood := SurfaceMaterial.make(WOOD, SurfaceMaterial.Kind.WOOD)
	var dark := SurfaceMaterial.make(WOOD_DARK, SurfaceMaterial.Kind.WOOD)
	var paint := SurfaceMaterial.make(color.darkened(0.15), SurfaceMaterial.Kind.WOOD)
	var hl := Rules.HALF_LENGTH
	var hw := Rules.HALF_WIDTH
	# Rumpf: unten schmaler Kiel, darüber breiter Körper, vorn ein Bug aus zwei schrägen Platten
	_box(body, Vector3(hw * 1.2, 0.8, hl * 1.6), Vector3(0, -0.1, 0.35), dark)
	_box(body, Vector3(hw * 2.0, 0.9, hl * 1.5), Vector3(0, 0.55, 0.5), wood)
	var bow := Node3D.new()
	bow.position = Vector3(0, 0.55, -hl * 0.25)
	body.add_child(bow)
	for s in [-1.0, 1.0]:
		var plate := _box(bow, Vector3(0.3, 0.9, hl * 0.95), Vector3(s * hw * 0.5, 0, -hl * 0.42), wood)
		plate.rotation.y = s * 0.42
	_box(body, Vector3(0.25, 0.25, 2.2), Vector3(0, 1.0, -hl - 0.6), dark) # Bugspriet
	# Farbige Bordwand mit Kanonenpforten
	for s in [-1.0, 1.0]:
		_box(body, Vector3(0.14, 0.45, hl * 1.5), Vector3(s * (hw + 0.02), 1.2, 0.5), paint)
	_box(body, Vector3(hw * 2.0, 0.45, 0.14), Vector3(0, 1.2, hl + 0.05), paint)
	# Deck und Achterdeck
	_box(body, Vector3(hw * 1.9, 0.08, hl * 1.45), Vector3(0, Rules.DECK_Y, 0.5), SurfaceMaterial.make(Color(0.66, 0.5, 0.32), SurfaceMaterial.Kind.WOOD))
	_box(body, Vector3(hw * 2.0, 0.5, 1.6), Vector3(0, 1.0, hl - 0.4), dark)
	# Mast, Rahe, Segel in Mannschaftsfarbe, Ausguck und Fahne
	_box(body, Vector3(0.28, 8.0, 0.28), Vector3(0, 4.8, -0.8), dark)
	_box(body, Vector3(4.6, 0.18, 0.18), Vector3(0, 7.6, -0.8), dark)
	var sail := Node3D.new()
	sail.position = Vector3(0, 5.6, -0.7)
	body.add_child(sail)
	var sail_mat := SurfaceMaterial.make(Color(0.96, 0.93, 0.84), SurfaceMaterial.Kind.PLASTER)
	_box(sail, Vector3(4.2, 3.8, 0.08), Vector3.ZERO, sail_mat)
	_box(sail, Vector3(4.25, 0.9, 0.1), Vector3(0, 0.2, 0), SurfaceMaterial.make(color, SurfaceMaterial.Kind.PLASTER))
	_cylinder(body, 0.55, 0.45, 0.5, Vector3(0, 8.4, -0.8), dark, 8)
	_box(body, Vector3(0.05, 0.7, 1.2), Vector3(0, 9.3, -0.2), SurfaceMaterial.make(color, SurfaceMaterial.Kind.PLASTER))
	# Steuerrad
	var wheel := Node3D.new()
	wheel.position = Rules.HELM_SPOT + Vector3(0, 0.95, -0.7)
	body.add_child(wheel)
	var rim := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.38
	torus.outer_radius = 0.48
	torus.rings = 10
	torus.ring_segments = 4
	rim.mesh = torus
	rim.rotation.x = PI / 2.0
	rim.material_override = dark
	wheel.add_child(rim)
	for k in 4:
		var spoke := _box(wheel, Vector3(0.06, 1.15, 0.06), Vector3.ZERO, wood)
		spoke.rotation.z = PI * k / 4.0
	_box(body, Vector3(0.18, 0.9, 0.18), Rules.HELM_SPOT + Vector3(0, 0.45, -0.75), dark)
	# Kanonen: an jedem Kanonier-Platz eine auf jeder Seite (mindestens zwei Paare)
	var cannons: Array = []
	var iron := SurfaceMaterial.make(IRON, SurfaceMaterial.Kind.STONE)
	for i in maxi(2, gunners):
		var pair: Array = []
		for side in [-1, 1]:
			var pivot := Node3D.new()
			pivot.position = Vector3(-side * (hw - 0.2), 1.35, Rules.GUNNER_Z[i])
			pivot.rotation.y = side * PI / 2.0
			body.add_child(pivot)
			_box(pivot, Vector3(0.7, 0.35, 0.8), Vector3(0, -0.2, 0.25), dark) # Lafette
			var barrel := Node3D.new()
			barrel.name = "Barrel"
			pivot.add_child(barrel)
			var tube := _cylinder(barrel, 0.16, 0.22, 1.5, Vector3(0, 0, -0.35), iron, 8)
			tube.rotation.x = PI / 2.0
			pair.append(pivot)
		cannons.append(pair)
	var label := Label3D.new()
	label.text = title
	label.font_size = 56
	label.outline_size = 14
	label.modulate = color.lightened(0.25)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = false
	label.pixel_size = 0.012
	label.position = Vector3(0, 10.8, 0)
	root.add_child(label)
	return { "root": root, "body": body, "cannons": cannons, "wheel": wheel, "sail": sail, "label": label }


## Kanone in Zielrichtung drehen (rel_yaw relativ zum Schiff, pitch nach oben).
static func aim_cannon(ship: Dictionary, slot: int, rel_yaw: float, pitch: float) -> void:
	var cannons: Array = ship["cannons"]
	if slot < 0 or slot >= cannons.size():
		return
	var side := Rules.side_of(rel_yaw)
	var pivot: Node3D = cannons[slot][0 if side < 0 else 1]
	pivot.rotation.y = rel_yaw
	(pivot.get_node("Barrel") as Node3D).rotation.x = pitch


# --- Kugeln, Truhen, Effekte --------------------------------------------------------------

static func make_ball() -> Node3D:
	var root := Node3D.new()
	var ball := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.22
	mesh.height = 0.44
	mesh.radial_segments = 8
	mesh.rings = 4
	ball.mesh = mesh
	ball.material_override = SurfaceMaterial.make(Color(0.12, 0.12, 0.13), SurfaceMaterial.Kind.STONE)
	root.add_child(ball)
	var trail := CPUParticles3D.new()
	trail.name = "Trail"
	trail.amount = 16
	trail.lifetime = 0.5
	trail.local_coords = false
	trail.direction = Vector3.UP
	trail.spread = 30.0
	trail.initial_velocity_min = 0.1
	trail.initial_velocity_max = 0.4
	trail.gravity = Vector3.ZERO
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(0.85, 0.85, 0.82, 0.55), Color(0.9, 0.9, 0.9, 0.0)])
	trail.color_ramp = ramp
	trail.mesh = _puff_mesh(0.16)
	root.add_child(trail)
	return root


## Schatztruhe (auf der Insel und treibend im Wasser).
static func make_chest(size := 1.0) -> Node3D:
	var root := Node3D.new()
	var wood := SurfaceMaterial.make(Color(0.48, 0.28, 0.14), SurfaceMaterial.Kind.WOOD)
	var gold := StandardMaterial3D.new()
	gold.albedo_color = GOLD
	gold.metallic = 0.8
	gold.roughness = 0.3
	gold.emission_enabled = true
	gold.emission = Color(1.0, 0.7, 0.15)
	gold.emission_energy_multiplier = 0.6
	_box(root, Vector3(1.0, 0.55, 0.65) * size, Vector3(0, 0.27 * size, 0), wood)
	_box(root, Vector3(1.04, 0.28, 0.69) * size, Vector3(0, 0.66 * size, 0), wood)
	_box(root, Vector3(1.08, 0.1, 0.12) * size, Vector3(0, 0.55 * size, 0), gold)
	_box(root, Vector3(0.18, 0.2, 0.05) * size, Vector3(0, 0.5 * size, -0.35 * size), gold)
	# Goldmünzen quellen heraus
	_box(root, Vector3(0.7, 0.12, 0.4) * size, Vector3(0, 0.84 * size, 0.05 * size), gold)
	return root


## Treibende Truhe mit Fass-Schwimmern und einem kleinen Fähnchen, damit man sie von weitem sieht.
static func make_floating_chest() -> Node3D:
	var root := Node3D.new()
	var chest := make_chest(1.2)
	chest.position.y = 0.0
	root.add_child(chest)
	_box(root, Vector3(0.06, 2.2, 0.06), Vector3(0.5, 1.4, 0), SurfaceMaterial.make(WOOD_DARK, SurfaceMaterial.Kind.WOOD))
	_box(root, Vector3(0.04, 0.45, 0.7), Vector3(0.5, 2.3, 0.35), SurfaceMaterial.make(GOLD, SurfaceMaterial.Kind.PLASTER))
	return root


## Ring auf dem Wasser, wo die Kugel landen würde, und Punkte entlang der Flugbahn.
static func make_marker() -> Dictionary:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = MARKER_COLOR
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.6
	torus.outer_radius = 2.0
	torus.rings = 24
	torus.ring_segments = 4
	ring.mesh = torus
	ring.scale = Vector3(1, 0.2, 1)
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	var dots: Array[MeshInstance3D] = []
	var dot_mesh := SphereMesh.new()
	dot_mesh.radius = 0.12
	dot_mesh.height = 0.24
	dot_mesh.radial_segments = 6
	dot_mesh.rings = 3
	for i in 14:
		var dot := MeshInstance3D.new()
		dot.mesh = dot_mesh
		dot.material_override = mat
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(dot)
		dots.append(dot)
	return { "root": root, "ring": ring, "dots": dots, "mat": mat }


## Wasserfontäne (Kugel ins Wasser, Figur über Bord).
static func splash(parent: Node3D, pos: Vector3, size := 1.0) -> void:
	burst(parent, Vector3(pos.x, 0.1, pos.z), Color(0.85, 0.95, 1.0), int(22 * size), 7.0 * size, 0.22 * size, 0.9)


## Rauch aus der Mündung.
static func muzzle_smoke(parent: Node3D, pos: Vector3, dir: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = 14
	p.lifetime = 1.3
	p.local_coords = false
	p.direction = dir
	p.spread = 20.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, 0.6, 0)
	p.damping_min = 2.0
	p.damping_max = 3.0
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.2
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(0.95, 0.95, 0.92, 0.85), Color(0.7, 0.7, 0.7, 0.0)])
	p.color_ramp = ramp
	p.mesh = _puff_mesh(0.3)
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	var tween := parent.create_tween()
	tween.tween_interval(2.0)
	tween.tween_callback(p.queue_free)
	burst(parent, pos, Color(2.0, 1.4, 0.5), 8, 4.0, 0.14, 0.2)


## Rauch über einem sinkenden Schiff.
static func make_smoke() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 24
	p.lifetime = 2.0
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 20.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.0
	p.gravity = Vector3(0.4, 0.5, 0)
	p.scale_amount_min = 1.2
	p.scale_amount_max = 2.4
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(0.2, 0.2, 0.2, 0.75), Color(0.4, 0.4, 0.4, 0.0)])
	p.color_ramp = ramp
	p.mesh = _puff_mesh(0.35)
	p.position.y = 1.6
	p.emitting = false
	return p


static func burst(parent: Node3D, pos: Vector3, color: Color, amount: int, speed: float, size: float,
		lifetime := 0.5) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = lifetime
	p.direction = Vector3.UP
	p.spread = 50.0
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


static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = mat
	instance.position = pos
	parent.add_child(instance)
	return instance


static func _cylinder(parent: Node3D, top: float, bottom: float, height: float, pos: Vector3, mat: Material,
		segments := 10) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = mat
	instance.position = pos
	parent.add_child(instance)
	return instance
