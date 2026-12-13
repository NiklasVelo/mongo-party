extends RefCounted
## Optik von „Kaiju-Alarm“: Stadt, Basis, Flugfeld, Panzer, Jets, Mecha und die Verkleidung des
## Monsters. Alles aus einfachen Formen im Code (keine Dateien). Die Häuser bekommen einen
## Kollisionskasten auf Ebene HOUSE_LAYER: Soldaten laufen dagegen, Monster und Mecha hindurch.

const Rules := preload("res://minigames/kaiju_alarm/kaiju_rules.gd")

## Kollisionsebene der Häuser (Bit 3). Der Boden und der Rand liegen auf Ebene 1.
const HOUSE_LAYER := 4
const HOUSE_COLORS: Array[Color] = [Color(0.86, 0.8, 0.68), Color(0.72, 0.78, 0.84), Color(0.9, 0.7, 0.6),
		Color(0.78, 0.84, 0.7), Color(0.95, 0.88, 0.62), Color(0.7, 0.68, 0.74)]
const OLIVE := Color(0.36, 0.42, 0.24)
const STEEL := Color(0.55, 0.58, 0.62)
const DARK := Color(0.16, 0.17, 0.19)
## Name der angehängten Fahrzeug-Knoten an der Figur
const NODE_VEHICLE := &"KaijuVehicle"
const NODE_MONSTER := &"KaijuMonster"

static var _flat_cache := {}


## Einfaches Material ohne Shader-Spielereien (für Fenster, Metall, Effekte beim Laden).
static func flat(color: Color, unshaded := false) -> StandardMaterial3D:
	var key := "%s|%s" % [color.to_html(), unshaded]
	if _flat_cache.has(key):
		return _flat_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	if unshaded:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flat_cache[key] = mat
	return mat


static func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


static func cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, sides := 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


## Boden, Straßen, Gehwege, Platz, Basis, Flugfeld, Mecha-Plattform und Rand.
static func build_ground(root: Node3D) -> void:
	var ground := StaticBody3D.new()
	ground.collision_layer = 1
	var shape := CollisionShape3D.new()
	var shape_box := BoxShape3D.new()
	shape_box.size = Vector3(Rules.WORLD_HALF * 2.0 + 40.0, 2.0, Rules.WORLD_HALF * 2.0 + 40.0)
	shape.shape = shape_box
	shape.position = Vector3(0, -1.0, 0)
	ground.add_child(shape)
	root.add_child(ground)
	box(root, Vector3(Rules.WORLD_HALF * 2.0 + 40.0, 0.2, Rules.WORLD_HALF * 2.0 + 40.0), Vector3(0, -0.1, 0),
			SurfaceMaterial.make(Color(0.42, 0.6, 0.3), SurfaceMaterial.Kind.GRASS))
	# Asphalt der Stadt mit Gehwegen je Block
	box(root, Vector3(128, 0.06, 128), Vector3(0, 0.0, 0), SurfaceMaterial.make(Color(0.3, 0.31, 0.33), SurfaceMaterial.Kind.STONE))
	var walk := SurfaceMaterial.make(Color(0.66, 0.65, 0.62), SurfaceMaterial.Kind.STONE)
	var park := SurfaceMaterial.make(Color(0.45, 0.66, 0.32), SurfaceMaterial.Kind.GRASS)
	for bx in Rules.BLOCKS:
		for bz in Rules.BLOCKS:
			var center := Rules.block_center(Vector2i(bx, bz))
			box(root, Vector3(Rules.BLOCK_SIZE, 0.18, Rules.BLOCK_SIZE), center + Vector3(0, 0.06, 0), walk)
			box(root, Vector3(Rules.BLOCK_SIZE - 2.0, 0.2, Rules.BLOCK_SIZE - 2.0), center + Vector3(0, 0.07, 0), park)
	# Mittelstreifen
	var line := flat(Color(0.95, 0.9, 0.6))
	for s in Rules.STREETS:
		for k in range(-28, 29):
			if k % 2 == 0:
				box(root, Vector3(0.25, 0.02, 1.6), Vector3(s, 0.04, k * 2.2), line)
				box(root, Vector3(1.6, 0.02, 0.25), Vector3(k * 2.2, 0.04, s), line)
	# Brunnen auf dem Platz in der Mitte
	var stone := SurfaceMaterial.make(Color(0.75, 0.74, 0.7), SurfaceMaterial.Kind.STONE)
	cylinder(root, 4.0, 0.8, Vector3(0, 0.4, 0), stone, 16)
	cylinder(root, 3.4, 0.1, Vector3(0, 0.82, 0), flat(Color(0.35, 0.6, 0.85)), 16)
	cylinder(root, 0.5, 2.6, Vector3(0, 1.3, 0), stone, 8)
	# Basis im Süden: Platte, Sandsäcke, Flagge
	box(root, Vector3(70, 0.1, 16), Vector3(0, 0.05, Rules.BASE_Z + 2.0), SurfaceMaterial.make(Color(0.5, 0.48, 0.4), SurfaceMaterial.Kind.DIRT))
	var sand := SurfaceMaterial.make(Color(0.72, 0.64, 0.45), SurfaceMaterial.Kind.DIRT)
	for x: float in [-30.0, -14.0, 14.0, 26.0]:
		box(root, Vector3(6, 1.0, 1.2), Vector3(x, 0.5, Rules.BASE_Z - 6.5), sand)
	cylinder(root, 0.12, 9.0, Vector3(12, 4.5, Rules.BASE_Z + 6), flat(STEEL), 6)
	box(root, Vector3(2.4, 1.4, 0.06), Vector3(13.2, 8.2, Rules.BASE_Z + 6), flat(Color(0.25, 0.45, 0.25)))
	# Flugfeld im Westen: Piste mit Markierung
	box(root, Vector3(12, 0.1, 50), Vector3(-78, 0.05, 62), SurfaceMaterial.make(Color(0.27, 0.27, 0.29), SurfaceMaterial.Kind.STONE))
	for k in range(-5, 6):
		box(root, Vector3(0.4, 0.02, 2.5), Vector3(-74, 0.12, 62 + k * 4.5), flat(Color.WHITE))
	# Mecha-Plattform: Ring in Warnfarben
	cylinder(root, Rules.MECHA_PAD_RADIUS, 0.16, Rules.MECHA_PAD + Vector3(0, 0.08, 0), flat(Color(0.95, 0.75, 0.1)), 24)
	cylinder(root, Rules.MECHA_PAD_RADIUS - 0.8, 0.18, Rules.MECHA_PAD + Vector3(0, 0.09, 0), flat(DARK), 24)
	# Rand: unsichtbare Wände
	for side in 4:
		var wall := StaticBody3D.new()
		wall.collision_layer = 1
		var col := CollisionShape3D.new()
		var wall_box := BoxShape3D.new()
		wall_box.size = Vector3(Rules.WORLD_HALF * 2.0 + 4.0, 60.0, 2.0)
		col.shape = wall_box
		wall.add_child(col)
		wall.rotation.y = side * PI / 2.0
		wall.position = Vector3(0, 30.0, 0) + Vector3(0, 0, Rules.WORLD_HALF + 1.0).rotated(Vector3.UP, side * PI / 2.0)
		root.add_child(wall)
	# Ein paar Bäume außerhalb der Stadt
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var trunk := SurfaceMaterial.make(Color(0.45, 0.3, 0.18), SurfaceMaterial.Kind.WOOD)
	var leaves := SurfaceMaterial.make(Color(0.3, 0.55, 0.25), SurfaceMaterial.Kind.FOLIAGE)
	for i in 40:
		var angle := rng.randf() * TAU
		var dist := rng.randf_range(70.0, 88.0)
		var pos := Vector3(cos(angle) * dist, 0, sin(angle) * dist)
		if pos.distance_to(Vector3(0, 0, Rules.BASE_Z)) < 40.0 or Vector2(pos.x + 78.0, pos.z - 62.0).length() < 30.0 or pos.distance_to(Rules.MONSTER_SPAWN) < 12.0:
			continue
		cylinder(root, 0.3, 2.0, pos + Vector3(0, 1.0, 0), trunk, 6)
		var crown := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 1.6
		sphere.height = 3.0
		sphere.radial_segments = 8
		sphere.rings = 4
		crown.mesh = sphere
		crown.position = pos + Vector3(0, 3.2, 0)
		crown.material_override = leaves
		root.add_child(crown)


## Ein Haus mit Fensterbändern und Dach; Kollision auf HOUSE_LAYER.
static func make_building(building: Dictionary) -> Node3D:
	var root := Node3D.new()
	var size: Vector3 = building["size"]
	root.position = building["pos"]
	var color: Color = HOUSE_COLORS[int(building["color"]) % HOUSE_COLORS.size()]
	var body := StaticBody3D.new()
	body.name = "Body"
	body.collision_layer = HOUSE_LAYER
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = Vector3(0, size.y / 2.0, 0)
	body.add_child(col)
	root.add_child(body)
	box(root, size, Vector3(0, size.y / 2.0, 0), SurfaceMaterial.make(color, SurfaceMaterial.Kind.PLASTER))
	var glass := flat(Color(0.25, 0.33, 0.45))
	var floor_y := 2.0
	while floor_y < size.y - 1.0:
		box(root, Vector3(size.x + 0.06, 0.9, size.z + 0.06), Vector3(0, floor_y, 0), glass)
		floor_y += 3.0
	box(root, Vector3(size.x + 0.3, 0.35, size.z + 0.3), Vector3(0, size.y + 0.1, 0),
			SurfaceMaterial.make(color.darkened(0.35), SurfaceMaterial.Kind.STONE))
	if size.y > 18.0: # Antenne auf den Hochhäusern
		cylinder(root, 0.12, 4.0, Vector3(0, size.y + 2.0, 0), flat(STEEL), 6)
	return root


## Trümmerhaufen, der nach dem Einsturz liegen bleibt.
static func make_rubble(building: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.position = building["pos"]
	var size: Vector3 = building["size"]
	var color: Color = HOUSE_COLORS[int(building["color"]) % HOUSE_COLORS.size()]
	var mat := SurfaceMaterial.make(color.darkened(0.3), SurfaceMaterial.Kind.STONE)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(size.y * 100.0) + int(root.position.x * 7.0) + int(root.position.z * 13.0)
	for i in 6:
		var chunk := box(root, Vector3(rng.randf_range(1.2, 2.6), rng.randf_range(0.5, 1.4), rng.randf_range(1.2, 2.6)),
				Vector3(rng.randf_range(-2.2, 2.2), 0.3, rng.randf_range(-2.2, 2.2)), mat)
		chunk.rotation = Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))
	return root


## Panzer (Wanne, Ketten, Turm, Rohr); Blickrichtung -Z. Der Turm heißt „Turret“.
static func make_tank(color: Color) -> Node3D:
	var root := Node3D.new()
	var hull := SurfaceMaterial.make(OLIVE, SurfaceMaterial.Kind.STONE)
	box(root, Vector3(2.6, 0.9, 3.8), Vector3(0, 0.75, 0), hull)
	var tracks := flat(DARK)
	box(root, Vector3(0.6, 0.8, 4.0), Vector3(-1.45, 0.45, 0), tracks)
	box(root, Vector3(0.6, 0.8, 4.0), Vector3(1.45, 0.45, 0), tracks)
	var turret := Node3D.new()
	turret.name = "Turret"
	turret.position = Vector3(0, 1.45, 0.3)
	root.add_child(turret)
	box(turret, Vector3(1.8, 0.6, 1.9), Vector3.ZERO, hull)
	var barrel := cylinder(turret, 0.13, 2.6, Vector3(0, 0.05, -2.1), flat(DARK), 8)
	barrel.rotation.x = PI / 2.0
	box(turret, Vector3(1.82, 0.14, 0.5), Vector3(0, 0.25, 0.6), flat(color)) # Streifen in Spielerfarbe
	return root


## Jet (Rumpf, Flügel, Leitwerk); Blickrichtung -Z.
static func make_jet(color: Color) -> Node3D:
	var root := Node3D.new()
	var skin := SurfaceMaterial.make(STEEL, SurfaceMaterial.Kind.STONE)
	var body := cylinder(root, 0.6, 7.0, Vector3(0, 1.2, 0), skin, 10)
	body.rotation.x = PI / 2.0
	var nose := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.6
	cone.height = 1.6
	cone.radial_segments = 10
	nose.mesh = cone
	nose.rotation.x = -PI / 2.0
	nose.position = Vector3(0, 1.2, -4.3)
	nose.material_override = skin
	root.add_child(nose)
	box(root, Vector3(7.0, 0.15, 2.2), Vector3(0, 1.1, 0.6), skin)
	box(root, Vector3(2.8, 0.12, 1.2), Vector3(0, 1.3, 3.1), skin)
	box(root, Vector3(0.14, 1.6, 1.4), Vector3(0, 2.0, 3.0), flat(color))
	box(root, Vector3(0.9, 0.5, 1.6), Vector3(0, 1.75, -1.6), flat(Color(0.3, 0.45, 0.6))) # Kanzel
	box(root, Vector3(7.02, 0.16, 0.4), Vector3(0, 1.1, 1.5), flat(color))
	return root


## Mecha: kantiger Riesenroboter, der Pilot sitzt offen in der Brust. Höhe rund 12 m bei Maßstab 1.
## Knoten „LegL“/„LegR“ schwingen beim Laufen.
static func make_mecha(color: Color) -> Node3D:
	var root := Node3D.new()
	var plate := SurfaceMaterial.make(Color(0.62, 0.64, 0.68), SurfaceMaterial.Kind.STONE)
	var accent := flat(color)
	for side: float in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.name = "LegL" if side < 0.0 else "LegR"
		leg.position = Vector3(side * 1.6, 5.6, 0)
		root.add_child(leg)
		box(leg, Vector3(1.4, 5.6, 1.6), Vector3(0, -2.8, 0), plate)
		box(leg, Vector3(1.8, 0.6, 2.6), Vector3(0, -5.3, -0.3), flat(DARK))
		box(root, Vector3(1.2, 5.0, 1.2), Vector3(side * 3.4, 7.8, 0), plate) # Arme
		box(root, Vector3(1.6, 1.6, 1.6), Vector3(side * 3.4, 5.0, -0.3), accent) # Fäuste
	box(root, Vector3(5.2, 4.4, 3.0), Vector3(0, 8.0, 0), plate)
	box(root, Vector3(5.3, 0.6, 3.1), Vector3(0, 6.2, 0), accent)
	box(root, Vector3(2.0, 1.4, 1.8), Vector3(0, 10.9, 0), plate)
	box(root, Vector3(1.4, 0.3, 0.1), Vector3(0, 11.0, -0.92), flat(Color(1.6, 0.4, 0.2), true)) # Visier
	box(root, Vector3(2.4, 1.8, 0.4), Vector3(0, 8.2, -1.5), flat(Color(0.3, 0.45, 0.6))) # Cockpit-Scheibe
	return root


## Verkleidung des Monsters an der (riesigen) Figur: Rückenstacheln, Schwanz, Krallen.
## Mehrfaches Aufrufen schadet nicht.
static func dress_monster(character: Character, color: Color) -> void:
	var model: Node3D = character.get_node("Model")
	if model.has_node(NodePath(NODE_MONSTER)):
		return
	var root := Node3D.new()
	root.name = NODE_MONSTER
	model.add_child(root)
	var spike_mat := flat(color.darkened(0.45))
	for i in 5:
		var spike := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.09
		cone.height = 0.28 - i * 0.025
		cone.radial_segments = 4
		spike.mesh = cone
		spike.position = Vector3(0, 1.85 - i * 0.2, 0.22 + i * 0.015)
		spike.rotation.x = 0.5
		spike.material_override = spike_mat
		root.add_child(spike)
	var tail_mat := SurfaceMaterial.make(color.darkened(0.15), SurfaceMaterial.Kind.PLASTER)
	for i in 4:
		var seg := box(root, Vector3(0.3 - i * 0.05, 0.25 - i * 0.04, 0.32), Vector3(0, 0.75 - i * 0.12, 0.3 + i * 0.28), tail_mat)
		seg.rotation.x = -0.25
	var claw := flat(Color(0.95, 0.92, 0.8))
	for arm in ["ArmL", "ArmR"]:
		var holder: Node3D = model.get_node(arm)
		for k in 3:
			var c := box(holder, Vector3(0.04, 0.1, 0.04), Vector3(-0.06 + k * 0.06, -0.62, -0.06), claw)
			c.rotation.x = -0.4
	# Glühende Augen
	var eye := flat(Color(2.0, 1.4, 0.2), true)
	var head: Node3D = model.get_node("Head")
	for x: float in [-0.12, 0.12]:
		box(head, Vector3(0.12, 0.05, 0.02), Vector3(x, 0.14, -0.25), eye)
