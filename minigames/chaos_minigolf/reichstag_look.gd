extends RefCounted
## Aussehen der Minigolf-Karte „Reichstag“ (um 1925): das Gebäude mit Ecktürmen, Portikus und der
## alten Glas-Stahl-Kuppel von 1894 (Dachbahnen), dazu je Innenbahn ein Raum im Stil der Weimarer
## Zeit: Holzvertäfelung, Stuckdecke, Kronleuchter, Fahnen in Schwarz-Rot-Gold, im Plenarsaal
## Abgeordnetenbänke, Präsidium und Rednerpult. Alles aus Code, alle Materialien beim Laden.
## Die Lage der Bahnen kommt aus golf_course.gd; golf_look.gd baut die Bahnen selbst und ruft für
## die Reichstag-Teile (Schornsteine, Säulen, Schächte, Drehtür, Bänke, Fahne am Loch) hierher.

const Course := preload("res://minigames/chaos_minigolf/golf_course.gd")

## Dach: Oberkante der Dachfläche, Gebäudekante, Boden des Platzes davor.
const ROOF_Y := -0.4
const BUILDING := Rect2(-14.0, -16.0, 80.0, 88.0)
const GROUND_Y := -26.0
const DOME := Vector2(26.0, 53.0)
## Räume drinnen: Höhe, halbe Breite, Abstand vor dem Abschlag und hinter dem Bahnende.
const ROOM_HEIGHT := 7.5
const ROOM_HALF := 11.5
const ROOM_BEFORE := 9.0
const ROOM_AFTER := 6.0
const PANEL_HEIGHT := 2.6

var _stone: Material
var _roof: Material
var _copper: Material
var _glass: StandardMaterial3D
var _iron: StandardMaterial3D
var _oak: Material
var _dark_oak: Material
var _plaster: Material
var _parquet: Material
var _brass: StandardMaterial3D
var _brick: Material
var _leather: StandardMaterial3D
var _bulb: StandardMaterial3D
var _window: StandardMaterial3D
var _skylight: StandardMaterial3D
var _flag: Array[StandardMaterial3D] = []


static func _box(parent: Node3D, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	parent.add_child(node)
	return node


static func _cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, material: Material,
		top := -1.0, sides := 16) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius if top < 0.0 else top
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	parent.add_child(node)
	return node


static func _flat(color: Color, roughness := 0.6, metallic := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat


static func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var mat := _flat(color, 0.4)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


func _init() -> void:
	_stone = SurfaceMaterial.make(Color(0.74, 0.68, 0.57), SurfaceMaterial.Kind.STONE)
	_roof = SurfaceMaterial.make(Color(0.5, 0.5, 0.48), SurfaceMaterial.Kind.STONE)
	_copper = SurfaceMaterial.make(Color(0.36, 0.58, 0.5), SurfaceMaterial.Kind.PLASTER)
	_glass = _flat(Color(0.55, 0.68, 0.75), 0.15, 0.5)
	_iron = _flat(Color(0.2, 0.23, 0.24), 0.5, 0.6)
	_oak = SurfaceMaterial.make(Color(0.42, 0.27, 0.15), SurfaceMaterial.Kind.WOOD)
	_dark_oak = SurfaceMaterial.make(Color(0.27, 0.16, 0.09), SurfaceMaterial.Kind.WOOD)
	_plaster = SurfaceMaterial.make(Color(0.9, 0.85, 0.74), SurfaceMaterial.Kind.PLASTER)
	_parquet = SurfaceMaterial.make(Color(0.5, 0.33, 0.18), SurfaceMaterial.Kind.WOOD)
	_brass = _flat(Color(0.85, 0.66, 0.3), 0.3, 0.8)
	_brick = SurfaceMaterial.make(Color(0.55, 0.27, 0.2), SurfaceMaterial.Kind.STONE)
	_leather = _flat(Color(0.2, 0.32, 0.22), 0.7)
	_bulb = _glow(Color(1.0, 0.85, 0.55), 3.0)
	_window = _glow(Color(0.75, 0.85, 0.95), 0.9)
	_skylight = _glow(Color(0.95, 0.93, 0.85), 1.1)
	# Fahne der Weimarer Republik: Schwarz, Rot, Gold
	for c: Color in [Color(0.06, 0.06, 0.06), Color(0.8, 0.08, 0.08), Color(0.95, 0.75, 0.1)]:
		_flag.append(_flat(c, 0.8))


## Materialien für die Bahnen selbst: [Rasen, Bande, Kante der Bande].
func lane_materials(inside: bool) -> Array:
	if inside:
		return [SurfaceMaterial.make(Color(0.55, 0.1, 0.12), SurfaceMaterial.Kind.PLASTER), _dark_oak, _brass]
	return [SurfaceMaterial.make(Color(0.25, 0.58, 0.3), SurfaceMaterial.Kind.GRASS), _stone, _copper]


# --- Gebäude und Dach ---------------------------------------------------------------------------

## Gebäude, Platz davor, Kuppel und Räume für die gespielten Innenbahnen.
func build(world: Node3D) -> void:
	_build_building(world)
	_build_dome(world)
	var rooms: Array[int] = []
	for i in Course.HOLE_COUNT:
		var h := Course.hole(i)
		if h["inside"] and not rooms.has(Course.hole_number(i)):
			rooms.append(Course.hole_number(i))
			_build_room(world, Course.hole_number(i), h)


func _build_building(world: Node3D) -> void:
	var b := BUILDING
	var c := b.get_center()
	var height := ROOF_Y - GROUND_Y
	# Platz der Republik: Rasen, Wege, Bäume
	_box(world, Vector3(420.0, 1.0, 420.0), Vector3(c.x, GROUND_Y - 0.5, c.y), SurfaceMaterial.make(Color(0.3, 0.48, 0.22), SurfaceMaterial.Kind.GRASS))
	_box(world, Vector3(b.size.x + 16.0, 0.1, b.size.y + 16.0), Vector3(c.x, GROUND_Y + 0.05, c.y), SurfaceMaterial.make(Color(0.62, 0.6, 0.55), SurfaceMaterial.Kind.STONE))
	_box(world, Vector3(14.0, 0.1, 120.0), Vector3(c.x, GROUND_Y + 0.05, b.position.y - 68.0), SurfaceMaterial.make(Color(0.62, 0.6, 0.55), SurfaceMaterial.Kind.STONE))
	_build_trees(world)
	# Baukörper: Sockel, Mauern, Gesims, Dachfläche
	_box(world, Vector3(b.size.x, height, b.size.y), Vector3(c.x, GROUND_Y + height * 0.5, c.y), _stone)
	_box(world, Vector3(b.size.x + 1.2, 3.0, b.size.y + 1.2), Vector3(c.x, GROUND_Y + 1.5, c.y), SurfaceMaterial.make(Color(0.6, 0.55, 0.47), SurfaceMaterial.Kind.STONE))
	_box(world, Vector3(b.size.x + 0.8, 0.8, b.size.y + 0.8), Vector3(c.x, ROOF_Y - 1.2, c.y), _stone)
	_box(world, Vector3(b.size.x, 0.2, b.size.y), Vector3(c.x, ROOF_Y - 0.1, c.y), _roof)
	# Fensterreihen an allen vier Seiten (zwei Geschosse)
	var dark := _flat(Color(0.12, 0.14, 0.16), 0.3, 0.3)
	for floor_y: float in [GROUND_Y + 7.0, GROUND_Y + 15.0]:
		for side in 4:
			var along := b.size.x if side < 2 else b.size.y
			var count := int(along / 4.0) - 3
			for k in count:
				var f := (k - (count - 1) * 0.5) * 4.0
				var pos: Vector3
				var size := Vector3(1.6, 3.6, 0.2)
				match side:
					0: pos = Vector3(c.x + f, floor_y, b.position.y - 0.05)
					1: pos = Vector3(c.x + f, floor_y, b.end.y + 0.05)
					2:
						pos = Vector3(b.position.x - 0.05, floor_y, c.y + f)
						size = Vector3(0.2, 3.6, 1.6)
					3:
						pos = Vector3(b.end.x + 0.05, floor_y, c.y + f)
						size = Vector3(0.2, 3.6, 1.6)
				_box(world, size, pos, dark)
	# Brüstung um das Dach (die Bahnen haben eigene Banden)
	for side in 4:
		var size := Vector3(b.size.x, 0.9, 0.35) if side < 2 else Vector3(0.35, 0.9, b.size.y)
		var pos := Vector3(c.x, ROOF_Y + 0.45, b.position.y if side == 0 else b.end.y) if side < 2 \
				else Vector3(b.position.x if side == 2 else b.end.x, ROOF_Y + 0.45, c.y)
		_box(world, size, pos, _stone)
	# Ecktürme mit Fahnen
	for corner: Vector2 in [b.position, Vector2(b.end.x, b.position.y), Vector2(b.position.x, b.end.y), b.end]:
		var tc := corner + Vector2(5.0 if corner.x < c.x else -5.0, 5.0 if corner.y < c.y else -5.0)
		_box(world, Vector3(10.0, 7.0, 10.0), Vector3(tc.x, ROOF_Y + 3.5, tc.y), _stone)
		_box(world, Vector3(10.8, 0.6, 10.8), Vector3(tc.x, ROOF_Y + 7.2, tc.y), _stone)
		for k in 4:
			var a := k * PI / 2.0
			var turret := tc + Vector2(cos(a), sin(a)).rotated(PI / 4.0) * 6.2
			_cylinder(world, 0.6, 2.4, Vector3(turret.x, ROOF_Y + 8.7, turret.y), _stone, 0.35, 8)
		var cap := PrismMesh.new()
		cap.size = Vector3(8.0, 3.0, 8.0)
		var top := MeshInstance3D.new()
		top.mesh = cap
		top.material_override = _copper
		top.position = Vector3(tc.x, ROOF_Y + 9.0, tc.y)
		world.add_child(top)
		_flagpole(world, Vector3(tc.x, ROOF_Y + 10.5, tc.y), 6.0, 2.4)
	# Portikus an der Westseite (hinter den Abschlägen): Säulen, Gebälk, Giebel
	var front := b.position.y
	for k in 6:
		var x := c.x + (k - 2.5) * 4.2
		_cylinder(world, 0.8, height - 3.0, Vector3(x, GROUND_Y + 3.0 + (height - 3.0) * 0.5, front - 4.0), _stone)
	_box(world, Vector3(25.0, 2.0, 5.0), Vector3(c.x, ROOF_Y - 1.0, front - 3.0), _stone)
	var gable := PrismMesh.new()
	gable.size = Vector3(26.0, 4.5, 5.0)
	var pediment := MeshInstance3D.new()
	pediment.mesh = gable
	pediment.material_override = _stone
	pediment.position = Vector3(c.x, ROOF_Y + 2.25, front - 3.0)
	world.add_child(pediment)
	_box(world, Vector3(18.0, 2.2, 0.3), Vector3(c.x, GROUND_Y + 1.1 + 3.0, front - 0.1), dark)


## Bäume rund um das Gebäude (feste Saat).
func _build_trees(world: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1925
	var leaves := SurfaceMaterial.make(Color(0.22, 0.44, 0.2), SurfaceMaterial.Kind.FOLIAGE)
	var bark := SurfaceMaterial.make(Color(0.35, 0.24, 0.15), SurfaceMaterial.Kind.WOOD)
	var keep_out := BUILDING.grow(14.0)
	for i in 90:
		var x := rng.randf_range(BUILDING.position.x - 70.0, BUILDING.end.x + 70.0)
		var z := rng.randf_range(BUILDING.position.y - 90.0, BUILDING.end.y + 70.0)
		if keep_out.has_point(Vector2(x, z)) or absf(x - BUILDING.get_center().x) < 12.0 and z < BUILDING.position.y:
			continue
		var height := rng.randf_range(6.0, 10.0)
		_cylinder(world, 0.35, height * 0.5, Vector3(x, GROUND_Y + height * 0.25, z), bark)
		var crown := SphereMesh.new()
		crown.radius = height * 0.3
		crown.height = height * 0.6
		var node := MeshInstance3D.new()
		node.mesh = crown
		node.material_override = leaves
		node.position = Vector3(x, GROUND_Y + height * 0.65, z)
		world.add_child(node)


## Die Kuppel von 1894: viereckiger Tambour, Glas zwischen Stahlrippen, oben die Laterne mit Krone.
func _build_dome(world: Node3D) -> void:
	var base := ROOF_Y
	_box(world, Vector3(18.0, 4.0, 18.0), Vector3(DOME.x, base + 2.0, DOME.y), _stone)
	_box(world, Vector3(18.8, 0.6, 18.8), Vector3(DOME.x, base + 4.2, DOME.y), _stone)
	# Glasflächen: vier gewölbte Seiten, angenähert durch eine viereckige Halbkugel
	var shell := SphereMesh.new()
	shell.radius = 11.6
	shell.height = 11.6 # Halbkugel: height = Radius
	shell.is_hemisphere = true
	shell.radial_segments = 4
	shell.rings = 8
	var dome := MeshInstance3D.new()
	dome.mesh = shell
	dome.material_override = _glass
	dome.position = Vector3(DOME.x, base + 4.5, DOME.y)
	dome.rotation.y = PI / 4.0
	dome.scale = Vector3(1.0, 0.85, 1.0)
	world.add_child(dome)
	# Rippen auf den Kanten und in der Mitte jeder Seite
	for k in 8:
		var a := k * PI / 4.0
		var corner := k % 2 == 0
		var reach := 11.6 if corner else 11.6 * 0.7071
		var rib := Node3D.new()
		rib.position = Vector3(DOME.x, base + 4.5, DOME.y)
		rib.rotation.y = a + PI / 4.0
		world.add_child(rib)
		var steps := 10
		for s in steps:
			var t0 := float(s) / steps * PI / 2.0
			var t1 := float(s + 1) / steps * PI / 2.0
			var p0 := Vector2(cos(t0) * reach, sin(t0) * 11.6 * 0.85)
			var p1 := Vector2(cos(t1) * reach, sin(t1) * 11.6 * 0.85)
			var seg := _box(rib, Vector3(p0.distance_to(p1) + 0.05, 0.22, 0.22), Vector3((p0.x + p1.x) * 0.5, (p0.y + p1.y) * 0.5, 0.0), _iron)
			seg.rotation.z = (p1 - p0).angle()
	# Waagerechte Ringe
	for ring_y: float in [3.0, 6.0, 8.2]:
		var f := sqrt(maxf(0.0, 1.0 - pow(ring_y / (11.6 * 0.85), 2.0)))
		var half := 11.6 * f * 0.7071
		for side in 4:
			var bar := _box(world, Vector3(half * 2.0, 0.18, 0.18), Vector3(DOME.x, base + 4.5 + ring_y, DOME.y), _iron)
			bar.rotation.y = side * PI / 2.0
			bar.position += Vector3(sin(side * PI / 2.0), 0.0, cos(side * PI / 2.0)) * half
	# Laterne mit Krone
	var top := base + 4.5 + 11.6 * 0.85
	_cylinder(world, 1.6, 2.6, Vector3(DOME.x, top + 1.0, DOME.y), _glass, -1.0, 8)
	for k in 8:
		var a := k * TAU / 8.0
		_box(world, Vector3(0.15, 2.6, 0.15), Vector3(DOME.x + cos(a) * 1.62, top + 1.0, DOME.y + sin(a) * 1.62), _iron)
	_cylinder(world, 1.9, 0.3, Vector3(DOME.x, top + 2.45, DOME.y), _copper, -1.0, 8)
	_cylinder(world, 1.4, 1.6, Vector3(DOME.x, top + 3.4, DOME.y), _copper, 0.4, 8)
	var orb := SphereMesh.new()
	orb.radius = 0.45
	orb.height = 0.9
	var crown := MeshInstance3D.new()
	crown.mesh = orb
	crown.material_override = _brass
	crown.position = Vector3(DOME.x, top + 4.5, DOME.y)
	world.add_child(crown)
	_flagpole(world, Vector3(DOME.x, top + 4.9, DOME.y), 4.0, 2.0)


## Fahnenmast mit Fahne in Schwarz-Rot-Gold (Fuß bei foot).
func _flagpole(world: Node3D, foot: Vector3, height: float, width: float) -> void:
	_cylinder(world, 0.07, height, foot + Vector3(0.0, height * 0.5, 0.0), _iron, -1.0, 8)
	var stripe := width * 0.6 / 3.0
	for k in 3:
		_box(world, Vector3(0.04, stripe, width), foot + Vector3(0.0, height - 0.2 - stripe * (k + 0.5), width * 0.5 + 0.07), _flag[k])


# --- Räume drinnen -------------------------------------------------------------------------------

func _build_room(world: Node3D, number: int, h: Dictionary) -> void:
	var x0: float = h["x0"]
	var bounds: Rect2 = h["bounds"]
	var z0 := bounds.position.y - ROOM_BEFORE
	var z1 := bounds.end.y + ROOM_AFTER
	var zc := (z0 + z1) * 0.5
	var depth := z1 - z0
	var width := ROOM_HALF * 2.0
	# Boden, Decke
	_box(world, Vector3(width, 0.3, depth), Vector3(x0, -0.2, zc), _parquet)
	_box(world, Vector3(width, 0.4, depth), Vector3(x0, ROOM_HEIGHT + 0.2, zc), _plaster)
	# Wände: unten Holzvertäfelung, oben Putz, dazwischen ein Messingband
	for side in 4:
		var along_x := side < 2
		var length := width if along_x else depth
		var pos := Vector3(x0, 0.0, z0 if side == 0 else z1) if along_x else Vector3(x0 + (-ROOM_HALF if side == 2 else ROOM_HALF), 0.0, zc)
		var size := Vector3(length, 1.0, 0.3) if along_x else Vector3(0.3, 1.0, length)
		var inward := Vector3(0.0, 0.0, 1.0 if side == 0 else -1.0) if along_x else Vector3(1.0 if side == 2 else -1.0, 0.0, 0.0)
		_box(world, size * Vector3(1.0, ROOM_HEIGHT, 1.0), pos + Vector3(0.0, ROOM_HEIGHT * 0.5, 0.0), _plaster)
		_box(world, size * Vector3(1.0, PANEL_HEIGHT, 1.0) + Vector3(0.1, 0.0, 0.1), pos + inward * 0.08 + Vector3(0.0, PANEL_HEIGHT * 0.5, 0.0), _oak)
		_box(world, size * Vector3(1.0, 0.12, 1.0) + Vector3(0.14, 0.0, 0.14), pos + inward * 0.1 + Vector3(0.0, PANEL_HEIGHT, 0.0), _brass)
		_box(world, size * Vector3(1.0, 0.35, 1.0) + Vector3(0.3, 0.0, 0.3), pos + inward * 0.12 + Vector3(0.0, ROOM_HEIGHT - 0.2, 0.0), _plaster)
		# Pilaster entlang der Wand
		var count := int(length / 5.0)
		for k in count + 1:
			var f := (k - count * 0.5) * (length / maxf(count, 1)) * 0.9
			var at := pos + inward * 0.25 + (Vector3(f, 0.0, 0.0) if along_x else Vector3(0.0, 0.0, f))
			_box(world, Vector3(0.6, ROOM_HEIGHT, 0.6), at + Vector3(0.0, ROOM_HEIGHT * 0.5, 0.0), _dark_oak if number == 5 else _plaster)
	# Kassettendecke: Holzbalken
	var beams := int(depth / 4.0)
	for k in beams + 1:
		_box(world, Vector3(width, 0.35, 0.3), Vector3(x0, ROOM_HEIGHT - 0.15, z0 + k * depth / beams), _oak)
	for k in 5:
		_box(world, Vector3(0.3, 0.35, depth), Vector3(x0 + (k - 2) * width / 5.0, ROOM_HEIGHT - 0.15, zc), _oak)
	# Hohe Fenster an den Seitenwänden (Tageslicht)
	for side: float in [-1.0, 1.0]:
		var wx := x0 + side * (ROOM_HALF - 0.18)
		var n := int(depth / 8.0)
		for k in n:
			var wz := z0 + (k + 0.5) * depth / n
			_box(world, Vector3(0.08, 3.4, 1.8), Vector3(wx, PANEL_HEIGHT + 2.1, wz), _window)
			_box(world, Vector3(0.12, 3.4, 0.1), Vector3(wx, PANEL_HEIGHT + 2.1, wz), _dark_oak)
			_box(world, Vector3(0.12, 0.1, 1.8), Vector3(wx, PANEL_HEIGHT + 2.6, wz), _dark_oak)
	# Kronleuchter
	var lamps := 3
	for k in lamps:
		_chandelier(world, Vector3(x0, ROOM_HEIGHT - 1.8, z0 + depth * (k + 0.5) / lamps))
	# Fahnen an der Stirnwand hinter dem Loch
	for side: float in [-1.0, 1.0]:
		_banner(world, Vector3(x0 + side * 6.5, 3.6, z1 - 0.3))
	match number:
		3: _portal_hall(world, h, z0, z1)
		4: _promenade(world, h, z0, z1)
		5: _plenary(world, h, z0, z1)


## Kronleuchter: Kette, Messingring, Lichter; ein warmes Licht ohne Schatten.
func _chandelier(world: Node3D, at: Vector3) -> void:
	_cylinder(world, 0.03, ROOM_HEIGHT - at.y, at + Vector3(0.0, (ROOM_HEIGHT - at.y) * 0.5, 0.0), _brass, -1.0, 6)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 0.95
	var ring := MeshInstance3D.new()
	ring.mesh = torus
	ring.material_override = _brass
	ring.position = at
	world.add_child(ring)
	_cylinder(world, 0.2, 0.5, at + Vector3(0.0, -0.1, 0.0), _brass, 0.05, 8)
	var bulb := SphereMesh.new()
	bulb.radius = 0.1
	bulb.height = 0.2
	for k in 8:
		var a := k * TAU / 8.0
		var node := MeshInstance3D.new()
		node.mesh = bulb
		node.material_override = _bulb
		node.position = at + Vector3(cos(a) * 0.9, 0.15, sin(a) * 0.9)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(node)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.82, 0.55)
	light.light_energy = 1.6
	light.omni_range = 13.0
	light.position = at + Vector3(0.0, -0.3, 0.0)
	world.add_child(light)


## Hängende Fahne in Schwarz-Rot-Gold an der Wand (Mitte bei at).
func _banner(world: Node3D, at: Vector3) -> void:
	var stripe := 1.0
	_box(world, Vector3(2.0, 0.08, 0.08), at + Vector3(0.0, stripe * 1.5 + 0.1, 0.0), _brass)
	for k in 3:
		_box(world, Vector3(1.8, stripe, 0.05), at + Vector3(0.0, stripe * (1.0 - k), 0.0), _flag[k])


## Portal: Windfang-Wand mit der Drehtür (die baut door()), Säulen bis zur Decke, Bänke an den Wänden.
func _portal_hall(world: Node3D, h: Dictionary, _z0: float, _z1: float) -> void:
	var x0: float = h["x0"]
	var mill: Dictionary = h["mill"]
	var z: float = mill["z"]
	var half: float = mill["half"]
	var lane: Rect2 = h["bounds"]
	# Wand mit Durchgang quer durch den Raum, nur halb hoch (die Kamera schaut darüber)
	for side: float in [-1.0, 1.0]:
		var inner := half + 0.25
		var outer := ROOM_HALF
		var w := outer - inner
		_box(world, Vector3(w, 2.2, 2.0), Vector3(x0 + side * (inner + w * 0.5), 1.1, z + 1.0), _dark_oak)
		_box(world, Vector3(w + 0.1, 0.12, 2.1), Vector3(x0 + side * (inner + w * 0.5), 2.25, z + 1.0), _brass)
	_box(world, Vector3(half * 2.0 + 0.6, 0.5, 2.2), Vector3(x0, 2.45, z + 1.0), _dark_oak)
	for side: float in [-1.0, 1.0]:
		_bench(world, Vector3(x0 + side * (lane.size.x * 0.5 + 3.5), 0.0, 5.0), true)
		_bench(world, Vector3(x0 + side * (lane.size.x * 0.5 + 3.5), 0.0, 22.0), true)


## Wandelhalle: Gemälde an den Wänden, Bänke und Topfpalmen.
func _promenade(world: Node3D, h: Dictionary, z0: float, z1: float) -> void:
	var x0: float = h["x0"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 1919
	var frame := _brass
	for side: float in [-1.0, 1.0]:
		var wx := x0 + side * (ROOM_HALF - 0.3)
		for k in 4:
			var wz := z0 + 6.0 + k * (z1 - z0 - 12.0) / 3.0
			var paint := _flat(Color.from_hsv(rng.randf_range(0.05, 0.35), rng.randf_range(0.3, 0.6), rng.randf_range(0.35, 0.6)), 0.9)
			_box(world, Vector3(0.1, 1.5, 2.0), Vector3(wx, PANEL_HEIGHT + 1.3, wz), frame)
			_box(world, Vector3(0.14, 1.3, 1.8), Vector3(wx, PANEL_HEIGHT + 1.3, wz), paint)
			_bench(world, Vector3(x0 + side * 7.5, 0.0, wz), true)
	var pot := _flat(Color(0.5, 0.3, 0.2), 0.8)
	var palm := SurfaceMaterial.make(Color(0.2, 0.42, 0.18), SurfaceMaterial.Kind.FOLIAGE)
	for side: float in [-1.0, 1.0]:
		for wz: float in [z0 + 3.0, z1 - 3.0]:
			var at := Vector3(x0 + side * 8.5, 0.0, wz)
			_cylinder(world, 0.4, 0.8, at + Vector3(0.0, 0.4, 0.0), pot, 0.5)
			for k in 5:
				var leaf := _box(world, Vector3(0.3, 0.05, 1.4), at + Vector3(0.0, 1.3, 0.0), palm)
				leaf.rotation = Vector3(0.5, k * TAU / 5.0, 0.0)


## Plenarsaal: Bankreihen zu beiden Seiten steigen an, vorn das Präsidium, darüber ein Oberlicht.
func _plenary(world: Node3D, h: Dictionary, _z0: float, z1: float) -> void:
	var x0: float = h["x0"]
	var lane: Rect2 = h["bounds"]
	# Ansteigende Bankreihen links und rechts der Bahn
	for side: float in [-1.0, 1.0]:
		for row in 3:
			var x := x0 + side * (lane.size.x * 0.5 + 1.6 + row * 1.6)
			var floor_y := row * 0.45
			_box(world, Vector3(1.6, floor_y + 0.1, 20.0), Vector3(x, (floor_y + 0.1) * 0.5 - 0.05, 13.0), _dark_oak)
			for k in 5:
				_desk(world, Vector3(x, floor_y, 4.6 + k * 4.0), Vector3(1.0, 0.0, 3.6), side)
	# Präsidium hinter dem Rednerpult: Podest, langer Tisch, Stühle
	var back := z1 - 2.5
	_box(world, Vector3(12.0, 1.2, 3.6), Vector3(x0, 0.6, back), _dark_oak)
	_box(world, Vector3(12.2, 0.1, 3.7), Vector3(x0, 1.22, back), _brass)
	_box(world, Vector3(8.0, 1.0, 0.9), Vector3(x0, 1.7, back - 0.6), _oak)
	_box(world, Vector3(8.2, 0.08, 1.1), Vector3(x0, 2.22, back - 0.6), _dark_oak)
	for k in 5:
		var cx := x0 + (k - 2) * 1.5
		_box(world, Vector3(0.6, 1.4, 0.15), Vector3(cx, 1.9, back + 0.5), _leather)
	# Oberlicht (Glasdecke unter der Kuppel)
	_box(world, Vector3(10.0, 0.1, 18.0), Vector3(x0, ROOM_HEIGHT - 0.02, 16.0), _skylight)
	for k in 7:
		_box(world, Vector3(10.0, 0.14, 0.12), Vector3(x0, ROOM_HEIGHT - 0.06, 7.0 + k * 3.0), _iron)
	for k in 5:
		_box(world, Vector3(0.12, 0.14, 18.0), Vector3(x0 + (k - 2) * 2.5, ROOM_HEIGHT - 0.06, 16.0), _iron)
	# Zuschauertribünen oben an den Seitenwänden
	for side: float in [-1.0, 1.0]:
		var gx := x0 + side * (ROOM_HALF - 1.2)
		_box(world, Vector3(2.4, 0.3, 26.0), Vector3(gx, 4.4, 15.0), _dark_oak)
		_box(world, Vector3(0.12, 0.8, 26.0), Vector3(gx - side * 1.15, 4.95, 15.0), _brass)
	# Große Fahne über dem Präsidium
	for k in 3:
		_box(world, Vector3(5.0, 0.8, 0.05), Vector3(x0, 5.6 - k * 0.8, z1 - 0.3), _flag[k])


## Abgeordnetenpult mit Bank dahinter. at = Mitte auf dem Boden, size.x = Tiefe, size.z = Länge.
## facing: Richtung (in x), in die die Abgeordneten schauen (zur Bahnmitte = -side).
func _desk(world: Node3D, at: Vector3, size: Vector3, side: float) -> void:
	var front := -side
	_box(world, Vector3(0.12, 0.8, size.z), at + Vector3(front * 0.3, 0.4, 0.0), _oak)
	_box(world, Vector3(0.6, 0.06, size.z), at + Vector3(front * 0.1, 0.82, 0.0), _dark_oak)
	_box(world, Vector3(0.45, 0.45, size.z), at + Vector3(-front * 0.35, 0.225, 0.0), _leather)
	_box(world, Vector3(0.1, 0.6, size.z), at + Vector3(-front * 0.6, 0.75, 0.0), _oak)


## Holzbank an der Wand (Länge in z).
func _bench(world: Node3D, at: Vector3, along_z: bool) -> void:
	var size := Vector3(0.6, 0.12, 2.4) if along_z else Vector3(2.4, 0.12, 0.6)
	_box(world, size, at + Vector3(0.0, 0.45, 0.0), _oak)
	for k: float in [-1.0, 1.0]:
		var leg := Vector3(0.0, 0.0, k * 1.0) if along_z else Vector3(k * 1.0, 0.0, 0.0)
		_box(world, Vector3(0.5, 0.42, 0.1) if along_z else Vector3(0.1, 0.42, 0.5), at + leg + Vector3(0.0, 0.21, 0.0), _dark_oak)


# --- Teile der Bahnen ----------------------------------------------------------------------------

## Pfosten: draußen ein Schornstein, drinnen eine Säule bis zur Decke.
func post(world: Node3D, center: Vector2, radius: float, inside: bool) -> void:
	if inside:
		_cylinder(world, radius, ROOM_HEIGHT, Vector3(center.x, ROOM_HEIGHT * 0.5, center.y), _plaster, -1.0, 20)
		_box(world, Vector3(radius * 2.6, 0.3, radius * 2.6), Vector3(center.x, 0.15, center.y), _stone)
		_box(world, Vector3(radius * 2.6, 0.4, radius * 2.6), Vector3(center.x, ROOM_HEIGHT - 0.6, center.y), _plaster)
		_cylinder(world, radius + 0.03, 0.12, Vector3(center.x, 0.36, center.y), _brass, -1.0, 20)
	else:
		_cylinder(world, radius, 1.4, Vector3(center.x, 0.7, center.y), _brick, -1.0, 8)
		_cylinder(world, radius + 0.08, 0.15, Vector3(center.x, 1.45, center.y), _stone, -1.0, 8)
		_cylinder(world, radius * 0.5, 0.3, Vector3(center.x, 1.65, center.y), _iron, -1.0, 8)


## Lichtschacht in der Dachfläche: dunkle Öffnung mit Steinrand (der Rand liegt außen um den Schacht).
func shaft(world: Node3D, r: Rect2) -> void:
	var c := r.get_center()
	_box(world, Vector3(r.size.x, 0.4, r.size.y), Vector3(c.x, -0.21, c.y), _flat(Color(0.015, 0.015, 0.02), 1.0))
	var rim := 0.12
	for side in 4:
		var size := Vector3(r.size.x + rim * 2.0, 0.06, rim) if side < 2 else Vector3(rim, 0.06, r.size.y)
		var pos := Vector3(c.x, 0.0, r.position.y - rim * 0.5 if side == 0 else r.end.y + rim * 0.5) if side < 2 \
				else Vector3(r.position.x - rim * 0.5 if side == 2 else r.end.x + rim * 0.5, 0.0, c.y)
		_box(world, size, pos, _stone)


## Drehtür im Portal: Gehäuse mit Messingpfosten, vier Glasflügel um eine senkrechte Achse.
## Steht ein Flügel quer im Eingang, ist zu (mill_blocked). Gibt die drehende Achse zurück.
func door(world: Node3D, mill: Dictionary) -> Node3D:
	var x: float = mill["x"]
	var z: float = mill["z"]
	var half: float = mill["half"]
	var center := Vector3(x, 0.0, z + half)
	for k in 4:
		var a := PI / 4.0 + k * PI / 2.0
		_cylinder(world, 0.07, 2.4, center + Vector3(cos(a) * half, 1.2, sin(a) * half), _brass, -1.0, 8)
	_cylinder(world, half + 0.1, 0.2, center + Vector3(0.0, 2.45, 0.0), _brass, -1.0, 24)
	var hub := Node3D.new()
	hub.position = center
	world.add_child(hub)
	_cylinder(hub, 0.08, 2.3, Vector3(0.0, 1.2, 0.0), _brass, -1.0, 8)
	var pane := _flat(Color(0.6, 0.75, 0.8), 0.1, 0.4)
	for k in 4:
		var wing := Node3D.new()
		wing.rotation.y = k * PI / 2.0
		hub.add_child(wing)
		# Flügel zeigt bei Winkel 0 nach -z (in den Eingang)
		_box(wing, Vector3(0.05, 2.0, half - 0.1), Vector3(0.0, 1.2, -(half - 0.1) * 0.5 - 0.08), pane)
		_box(wing, Vector3(0.08, 0.12, half - 0.1), Vector3(0.0, 0.25, -(half - 0.1) * 0.5 - 0.08), _dark_oak)
		_box(wing, Vector3(0.08, 0.12, half - 0.1), Vector3(0.0, 2.15, -(half - 0.1) * 0.5 - 0.08), _dark_oak)
	return hub


## Abgeordnetenbank oder Rednerpult auf der Bahn (Banden liegen genau darum).
func block(world: Node3D, r: Rect2, lectern: bool) -> void:
	var c := r.get_center()
	var size := Vector3(r.size.x + 0.2, 0.0, r.size.y + 0.2)
	if lectern:
		_box(world, Vector3(size.x, 1.15, size.z), Vector3(c.x, 0.575, c.y), _oak)
		var top := _box(world, Vector3(size.x + 0.1, 0.08, size.z * 0.8), Vector3(c.x, 1.22, c.y + 0.05), _dark_oak)
		top.rotation.x = 0.25
		_box(world, Vector3(size.x * 0.6, 0.5, 0.06), Vector3(c.x, 0.6, r.position.y - 0.12), _brass)
		return
	# Pultreihe: Vorderwand, Pultplatte, Sitze dahinter
	_box(world, Vector3(size.x, 0.75, size.z), Vector3(c.x, 0.375, c.y), _oak)
	_box(world, Vector3(size.x + 0.06, 0.06, size.z + 0.06), Vector3(c.x, 0.78, c.y), _dark_oak)
	var seats := int(r.size.x / 1.0)
	for k in seats:
		var sx := r.position.x + (k + 0.5) * r.size.x / seats
		_box(world, Vector3(0.6, 0.5, 0.12), Vector3(sx, 1.05, r.end.y + 0.02), _leather)


## Fahne am Loch: Schwarz-Rot-Gold statt Rot.
func cup_flag(world: Node3D, cup: Vector2) -> void:
	for k in 3:
		_box(world, Vector3(0.7, 0.15, 0.02), Vector3(cup.x + 0.35, 1.9 - k * 0.15, cup.y), _flag[k])
