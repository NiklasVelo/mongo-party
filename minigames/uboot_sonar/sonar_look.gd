extends RefCounted
## U-Boot im Dunkeln: alles Sichtbare aus Code (Meeresgrund, Felsen mit Sonar-Echo, Becken-Rand,
## U-Boote, Torpedos, Sonar-Wellen, Echos, Schwebeteilchen). Nur Optik, keine Spielregeln.
## Material-Features werden nur beim Bau gesetzt (AGENTS.md); später ändern sich nur Farben.

const Rules := preload("res://minigames/uboot_sonar/sonar_rules.gd")

const SAND := Color(0.16, 0.17, 0.15)
const ROCK := Color(0.2, 0.22, 0.24)
## Sonar-Grün: Echos und die eigene Welle leuchten (Farbe > 1 über das Glow aus VisualStyle)
const SONAR := Color(0.35, 1.6, 0.9)
const STEEL := Color(0.24, 0.26, 0.28)
const FLOOR_Y := -3.2


## Meeresgrund, Felsen und Becken-Rand. Ergebnis: { "rock_echoes": Array[StandardMaterial3D] je Fels,
## "rock_overlays": Array[MeshInstance3D] }
static func build_world(parent: Node3D, arena: float, rocks: Array, seed_value: int) -> Dictionary:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(arena * 2.0 + 80.0, arena * 2.0 + 80.0)
	ground.mesh = plane
	ground.material_override = SurfaceMaterial.make(SAND, SurfaceMaterial.Kind.DIRT)
	ground.position.y = FLOOR_Y
	parent.add_child(ground)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 17
	var stone := SurfaceMaterial.make(ROCK, SurfaceMaterial.Kind.STONE)
	var echoes: Array = []
	var overlays: Array = []
	for rock: Array in rocks:
		var radius := float(rock[1])
		var body := Node3D.new()
		body.position = rock[0]
		body.rotation.y = rng.randf() * TAU
		parent.add_child(body)
		# Säule aus zwei, drei unregelmäßigen Brocken vom Grund bis über die Tauchtiefe
		var heights: Array[float] = [FLOOR_Y + 2.2, 0.6, 2.8]
		for k in heights.size():
			var mesh := CylinderMesh.new()
			var shrink := 1.0 - 0.18 * k
			mesh.top_radius = radius * shrink * rng.randf_range(0.6, 0.8)
			mesh.bottom_radius = radius * shrink * rng.randf_range(0.95, 1.05)
			mesh.height = 3.6 - k * 0.6
			mesh.radial_segments = 7
			mesh.rings = 1
			var part := MeshInstance3D.new()
			part.mesh = mesh
			part.material_override = stone
			# Nur wenig versetzt: der feste Kern (Rules.ROCK_SOLID_SHARE) muss überall im Sichtbaren liegen
			part.position = Vector3(rng.randf_range(-0.06, 0.06) * radius, heights[k], rng.randf_range(-0.06, 0.06) * radius)
			part.rotation.y = rng.randf() * TAU
			body.add_child(part)
		# Echo-Hülle: liegt über dem Fels und leuchtet, wenn eine Welle ihn trifft
		var echo_mat := _glow_material(Color(SONAR, 0.0))
		var overlay := Node3D.new()
		overlay.visible = false
		body.add_child(overlay)
		for k in heights.size():
			var part := body.get_child(k) as MeshInstance3D
			var copy := MeshInstance3D.new()
			copy.mesh = part.mesh
			copy.material_override = echo_mat
			copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			copy.transform = part.transform
			copy.scale = Vector3.ONE * 1.06
			overlay.add_child(copy)
		echoes.append(echo_mat)
		overlays.append(overlay)
	# Rand des Beckens: ein schwach rot glimmender Ring aus Bojen-Lichtern
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = arena - 0.12
	torus.outer_radius = arena + 0.12
	torus.rings = 96
	torus.ring_segments = 4
	ring.mesh = torus
	ring.material_override = _glow_material(Color(1.3, 0.25, 0.2, 0.55))
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ring)
	var lamp_mat := _glow_material(Color(2.2, 0.4, 0.3, 1.0))
	var lamp_mesh := SphereMesh.new()
	lamp_mesh.radius = 0.25
	lamp_mesh.height = 0.5
	lamp_mesh.radial_segments = 8
	lamp_mesh.rings = 4
	var lamps := int(arena / 3.0)
	for i in lamps:
		var angle := TAU * i / lamps
		var lamp := MeshInstance3D.new()
		lamp.mesh = lamp_mesh
		lamp.material_override = lamp_mat
		lamp.position = Vector3(sin(angle) * arena, 0.4, cos(angle) * arena)
		parent.add_child(lamp)
	return { "rock_echoes": echoes, "rock_overlays": overlays }


## Unbeleuchtetes, durchscheinendes Material (eine Variante, die shader_warmup schon kennt).
static func _glow_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	return mat


# --- U-Boot ---------------------------------------------------------------------------

## Kleines U-Boot in Spielerfarbe mit Glaskuppel (darin sitzt die Spielfigur), Turm, Schraube.
## Ergebnis: { "root", "body", "seat" (Node3D für die Figur), "screw", "lights" (Node3D), "flash" (Material) }
static func build_sub(color: Color) -> Dictionary:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var paint := SurfaceMaterial.make(color.darkened(0.15), SurfaceMaterial.Kind.PLASTER)
	var steel := SurfaceMaterial.make(STEEL, SurfaceMaterial.Kind.STONE)
	# Rumpf: liegende Kapsel entlang -Z
	var hull := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = Rules.HULL_RADIUS
	capsule.height = Rules.HALF_LENGTH * 2.0 + Rules.HULL_RADIUS * 2.0
	capsule.radial_segments = 14
	capsule.rings = 6
	hull.mesh = capsule
	hull.material_override = paint
	hull.rotation.x = PI / 2.0
	body.add_child(hull)
	# Streifen um den Rumpf
	for z: float in [-1.2, 1.2]:
		var band := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = Rules.HULL_RADIUS - 0.04
		torus.outer_radius = Rules.HULL_RADIUS + 0.06
		torus.rings = 16
		torus.ring_segments = 6
		band.mesh = torus
		band.material_override = steel
		band.rotation.x = PI / 2.0
		band.position.z = z
		body.add_child(band)
	# Turm mit Sehrohr
	var tower := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.6, 0.7, 1.1)
	tower.mesh = box
	tower.material_override = paint
	tower.position = Vector3(0, 0.95, 0.75)
	body.add_child(tower)
	var scope := MeshInstance3D.new()
	var pipe := CylinderMesh.new()
	pipe.top_radius = 0.05
	pipe.bottom_radius = 0.05
	pipe.height = 0.8
	scope.mesh = pipe
	scope.material_override = steel
	scope.position = Vector3(0, 1.6, 0.95)
	body.add_child(scope)
	# Glaskuppel vorn oben, die Figur sitzt darin
	var dome := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.62
	sphere.height = 1.24
	sphere.radial_segments = 16
	sphere.rings = 8
	dome.mesh = sphere
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.6, 0.85, 1.0, 0.22)
	glass.roughness = 0.1
	glass.metallic_specular = 0.9
	dome.material_override = glass
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome.position = Vector3(0, 0.75, -0.55)
	body.add_child(dome)
	var seat := Node3D.new()
	seat.position = Vector3(0, 0.2, -0.55)
	body.add_child(seat)
	# Flossen und Schraube hinten
	for side: float in [-1.0, 1.0]:
		var fin := MeshInstance3D.new()
		var plate := BoxMesh.new()
		plate.size = Vector3(0.9, 0.06, 0.45)
		fin.mesh = plate
		fin.material_override = steel
		fin.position = Vector3(side * 0.6, 0, 2.05)
		body.add_child(fin)
	var screw := Node3D.new()
	screw.position = Vector3(0, 0, Rules.HALF_LENGTH + Rules.HULL_RADIUS + 0.1)
	body.add_child(screw)
	for k in 3:
		var blade := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.12, 0.65, 0.05)
		blade.mesh = b
		blade.material_override = steel
		blade.rotation.z = k * TAU / 3.0
		screw.add_child(blade)
	# Echo-Blitz: leuchtende Hülle, wenn das Boot sich verrät (Ping, Abschuss)
	var flash := _glow_material(Color(color.lightened(0.3) * 1.6, 0.0))
	var shell := MeshInstance3D.new()
	var big := CapsuleMesh.new()
	big.radius = Rules.HULL_RADIUS * 1.25
	big.height = capsule.height + 0.5
	big.radial_segments = 12
	big.rings = 4
	shell.mesh = big
	shell.material_override = flash
	shell.rotation.x = PI / 2.0
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(shell)
	# Scheinwerfer und schwaches Licht rundum: nur am eigenen (bzw. beobachteten) Boot an
	var lights := Node3D.new()
	lights.visible = false
	body.add_child(lights)
	var spot := SpotLight3D.new()
	spot.light_color = Color(0.75, 0.95, 1.0)
	spot.light_energy = 6.0
	spot.spot_range = 16.0
	spot.spot_angle = 32.0
	spot.position = Vector3(0, 0.3, -2.3)
	spot.rotation.x = -0.12
	lights.add_child(spot)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.4, 0.75, 0.9)
	glow.light_energy = 1.4
	glow.omni_range = 7.0
	glow.position = Vector3(0, 2.0, 0)
	lights.add_child(glow)
	return { "root": root, "body": body, "seat": seat, "screw": screw, "lights": lights, "flash": flash }


# --- Torpedo, Wellen, Echos ---------------------------------------------------------

## Torpedo: schlanker Zylinder mit leuchtender Spitze und Blasenspur.
static func build_torpedo(color: Color) -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.16
	mesh.height = 1.1
	mesh.radial_segments = 8
	mesh.rings = 2
	body.mesh = mesh
	body.material_override = SurfaceMaterial.make(STEEL, SurfaceMaterial.Kind.STONE)
	body.rotation.x = PI / 2.0
	root.add_child(body)
	var tip := MeshInstance3D.new()
	var dot := SphereMesh.new()
	dot.radius = 0.14
	dot.height = 0.28
	dot.radial_segments = 8
	dot.rings = 4
	tip.mesh = dot
	tip.material_override = _glow_material(Color(color.lightened(0.4) * 2.0, 1.0))
	tip.position.z = -0.6
	root.add_child(tip)
	var bubbles := CPUParticles3D.new()
	bubbles.name = "Trail"
	bubbles.amount = 24
	bubbles.lifetime = 0.9
	bubbles.local_coords = false
	bubbles.direction = Vector3.UP
	bubbles.spread = 30.0
	bubbles.initial_velocity_min = 0.3
	bubbles.initial_velocity_max = 0.8
	bubbles.gravity = Vector3(0, 0.6, 0)
	bubbles.scale_amount_min = 0.5
	bubbles.scale_amount_max = 1.0
	var bubble := SphereMesh.new()
	bubble.radius = 0.06
	bubble.height = 0.12
	bubble.radial_segments = 6
	bubble.rings = 3
	var bubble_mat := StandardMaterial3D.new()
	bubble_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bubble_mat.vertex_color_use_as_albedo = true
	bubble_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bubble_mat.albedo_color = Color(0.7, 0.9, 1.0, 0.5)
	bubble.material = bubble_mat
	bubbles.mesh = bubble
	bubbles.position.z = 0.7
	root.add_child(bubbles)
	return root


## Sonar-Welle: flacher Ring, den das Spiel jedes Bild größer macht und ausblendet.
static func build_wave(color: Color) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.985
	torus.outer_radius = 1.0
	torus.rings = 96
	torus.ring_segments = 4
	ring.mesh = torus
	ring.material_override = _glow_material(color)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring


## Echo eines fremden Boots: leuchtender Umriss an der Stelle, an der die Welle es traf.
static func build_ghost() -> MeshInstance3D:
	var ghost := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = Rules.HULL_RADIUS * 1.1
	capsule.height = Rules.HALF_LENGTH * 2.0 + Rules.HULL_RADIUS * 2.2
	capsule.radial_segments = 12
	capsule.rings = 4
	ghost.mesh = capsule
	ghost.material_override = _glow_material(Color(SONAR, 0.6))
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ghost


## Schwebeteilchen um die Kamera („Meeresschnee“): zeigen Bewegung, auch wenn man nichts sieht.
static func build_snow() -> CPUParticles3D:
	var snow := CPUParticles3D.new()
	snow.amount = 160
	snow.lifetime = 6.0
	snow.preprocess = 6.0
	snow.local_coords = false
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(22, 6, 22)
	snow.direction = Vector3.DOWN
	snow.spread = 20.0
	snow.initial_velocity_min = 0.05
	snow.initial_velocity_max = 0.25
	snow.gravity = Vector3(0, -0.05, 0)
	var dot := SphereMesh.new()
	dot.radius = 0.035
	dot.height = 0.07
	dot.radial_segments = 4
	dot.rings = 2
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.55, 0.75, 0.8, 0.55)
	dot.material = mat
	snow.mesh = dot
	return snow


## Blasenwolke (Treffer, Auftauchen).
static func bubble_burst(parent: Node3D, pos: Vector3, amount := 30) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false # erst am Zielort starten, sonst pufft es am Ursprung (Kartenmitte)
	p.explosiveness = 0.9
	p.amount = amount
	p.lifetime = 1.6
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.0
	p.gravity = Vector3(0, 1.5, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	var bubble := SphereMesh.new()
	bubble.radius = 0.1
	bubble.height = 0.2
	bubble.radial_segments = 6
	bubble.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.8, 0.95, 1.0, 0.6)
	bubble.material = mat
	p.mesh = bubble
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)
