extends RefCounted
## Baut das Innere des U-Boots aus Code: Boden, Decke, Wände, Schotten mit Luken, Gänge, die
## Einrichtung der vier Räume, Lampen, Bullaugen, Schilder und das Wasser.
## Alles, was steht, liegt auf Ebene 1 (Level); Möbel nur am Rand (Rules.FREE_HALF_WIDTH).
## Einbinden per: const Look := preload("res://minigames/uboot_flut/uboot_look.gd")

const Rules := preload("res://minigames/uboot_flut/uboot_rules.gd")

const Deko := preload("res://minigames/uboot_flut/uboot_deko.gd")
const PlateShader := preload("res://minigames/uboot_flut/stahlplatte.gdshader")
const SeaShader := preload("res://minigames/uboot_flut/bullauge.gdshader")
const WaterShader := preload("res://minigames/uboot_flut/flutwasser.gdshader")

## Höhe der Luken und um wie viel sie zum Öffnen nach oben fahren.
const HATCH_HEIGHT := 2.4
const HATCH_THICKNESS := 0.12
## Wasserstand eines vollgelaufenen Raums.
const WATER_FULL := Rules.ROOM_HEIGHT - 0.4

const STEEL := Color(0.54, 0.58, 0.62)
const STEEL_DARK := Color(0.33, 0.37, 0.43)
const FLOOR := Color(0.38, 0.4, 0.42)
const PAINT_GREEN := Color(0.36, 0.48, 0.42)
const RUST := Color(0.52, 0.3, 0.18)
const WARN_YELLOW := Color(0.95, 0.75, 0.1)

## Ergebnis von build(): Knoten, die das Spiel später bewegt oder einfärbt.
var hatches: Array[Node3D] = [] # je Gang zwei (vorne, hinten)
var waters: Array[MeshInstance3D] = [] # je Raum eins, danach je Gang eins
var white_lights: Array[OmniLight3D] = []
var red_lights: Array[OmniLight3D] = []
var alarm_material: StandardMaterial3D
var deko: Deko
var _materials: Dictionary = {}
var _portholes := 0


func build(root: Node3D) -> void:
	alarm_material = StandardMaterial3D.new()
	alarm_material.albedo_color = Color(0.4, 0.05, 0.05)
	alarm_material.emission_enabled = true
	alarm_material.emission = Color(1.0, 0.1, 0.05)
	alarm_material.emission_energy_multiplier = 0.2
	deko = Deko.new()
	root.add_child(deko)
	deko.build()
	_build_shell(root)
	for i in Rules.ROOMS.size():
		_build_room(root, i)
	for i in Rules.ROOMS.size() - 1:
		_build_corridor(root, i)
	_build_pipes(root)
	for i in Rules.ROOMS.size():
		waters.append(_water(root, Rules.room_center(i), Vector2(Rules.ROOM_LENGTH, Rules.ROOM_WIDTH)))
	for i in Rules.ROOMS.size() - 1:
		waters.append(_water(root, Rules.corridor_center(i), Vector2(Rules.CORRIDOR_LENGTH - 0.4, Rules.CORRIDOR_WIDTH)))


## Wasserstand eines Beckens setzen (0 = trocken, dann liegt es unsichtbar unter dem Boden).
## Das Mesh bleibt immer sichtbar, damit sein Shader schon beim Laden kompiliert ist.
static func set_water(water: MeshInstance3D, level: float) -> void:
	var h := maxf(level, 0.02)
	water.scale.y = h
	water.position.y = h / 2.0 if level > 0.01 else -0.5


## Luke auf (open = 1) oder zu (0) – fährt nach oben in den Sturz über der Öffnung.
static func set_hatch(hatch: Node3D, open: float) -> void:
	hatch.position.y = HATCH_HEIGHT / 2.0 + open * (HATCH_HEIGHT + 0.05)


# --- Hülle --------------------------------------------------------------------------

func _build_shell(root: Node3D) -> void:
	var length := Rules.total_length()
	var w := Rules.ROOM_WIDTH
	var h := Rules.ROOM_HEIGHT
	# Boden (Gitterbleche) und Decke
	_box(root, Vector3(length + 2.0, 0.6, w + 2.0), Vector3(0, -0.3, 0), FLOOR, true, SurfaceMaterial.Kind.PLASTER)
	_box(root, Vector3(length + 2.0, 0.6, w + 2.0), Vector3(0, h + 0.3, 0), STEEL_DARK, true)
	# Seitenwände über die ganze Länge, Bug und Heck
	for side: float in [-1.0, 1.0]:
		_box(root, Vector3(length + 2.0, h, 0.4), Vector3(0, h / 2.0, side * (w / 2.0 + 0.2)), STEEL, true)
	_box(root, Vector3(0.4, h, w), Vector3(Rules.room_start(0) - 0.2, h / 2.0, 0), STEEL, true)
	_box(root, Vector3(0.4, h, w), Vector3(Rules.room_end(Rules.ROOMS.size() - 1) + 0.2, h / 2.0, 0), STEEL, true)


func _build_room(root: Node3D, i: int) -> void:
	var c := Rules.room_center(i)
	var half_l := Rules.ROOM_LENGTH / 2.0
	var half_w := Rules.ROOM_WIDTH / 2.0
	var tint := Deko.COLORS[i].lerp(STEEL_DARK, 0.62)
	# Farbiger Sockel an den Wänden, damit man die Räume auseinanderhält
	for side: float in [-1.0, 1.0]:
		_box(root, Vector3(Rules.ROOM_LENGTH, 1.0, 0.06), c + Vector3(0, 0.5, side * (half_w - 0.03)), tint, false)
		_box(root, Vector3(Rules.ROOM_LENGTH, 0.08, 0.08), c + Vector3(0, 1.04, side * (half_w - 0.05)), WARN_YELLOW, false)
	# Bullaugen: blaues Meer draußen
	for side: float in [-1.0, 1.0]:
		for k: float in [-1.0, 1.0]:
			_porthole(root, c + Vector3(k * half_l * 0.55, 2.4, side * (half_w - 0.02)), side)
	# Deckenlampen: eine weiße, eine rote Alarmlampe
	var white := OmniLight3D.new()
	white.light_color = Color(1.0, 0.92, 0.78)
	white.light_energy = 2.1
	white.omni_range = 13.0
	white.position = c + Vector3(-1.5, Rules.ROOM_HEIGHT - 0.6, 0)
	root.add_child(white)
	white_lights.append(white)
	var red := OmniLight3D.new()
	red.light_color = Color(1.0, 0.12, 0.08)
	red.light_energy = 0.0
	red.omni_range = 12.0
	red.position = c + Vector3(1.5, Rules.ROOM_HEIGHT - 0.6, 0)
	root.add_child(red)
	red_lights.append(red)
	_box(root, Vector3(0.9, 0.12, 0.3), c + Vector3(-1.5, Rules.ROOM_HEIGHT - 0.06, 0), Color(1.4, 1.3, 1.1), false)
	var lamp := MeshInstance3D.new()
	var lamp_mesh := SphereMesh.new()
	lamp_mesh.radius = 0.22
	lamp_mesh.height = 0.3
	lamp.mesh = lamp_mesh
	lamp.material_override = alarm_material
	lamp.position = c + Vector3(1.5, Rules.ROOM_HEIGHT - 0.1, 0)
	root.add_child(lamp)
	# Schilder mit dem Raumnamen an beiden Stirnseiten
	for end: float in [-1.0, 1.0]:
		var plate := Label3D.new()
		plate.text = Loc.t(Rules.ROOMS[i]).to_upper()
		plate.font_size = 72
		plate.pixel_size = 0.0055
		plate.outline_size = 14
		plate.font = PartyTheme.TitleFont
		plate.modulate = Deko.COLORS[i].lightened(0.35)
		plate.outline_modulate = PartyTheme.INK
		plate.position = c + Vector3(end * (half_l - 0.05), 3.62, 0)
		plate.rotation.y = -end * PI / 2.0
		root.add_child(plate)
	match i:
		0: _furnish_torpedo(root, c)
		1: _furnish_quarters(root, c)
		2: _furnish_control(root, c)
		3: _furnish_engine(root, c)


## Gang zwischen Raum i und i + 1: zwei massive Schottblöcke links und rechts, ein Sturz über der
## Öffnung und je eine Luke an beiden Enden.
func _build_corridor(root: Node3D, i: int) -> void:
	var c := Rules.corridor_center(i)
	var h := Rules.ROOM_HEIGHT
	var half_w := Rules.ROOM_WIDTH / 2.0
	var half_c := Rules.CORRIDOR_WIDTH / 2.0
	var block_w := half_w - half_c
	for side: float in [-1.0, 1.0]:
		_box(root, Vector3(Rules.CORRIDOR_LENGTH, h, block_w), c + Vector3(0, h / 2.0, side * (half_c + block_w / 2.0)), STEEL_DARK, true)
	_box(root, Vector3(Rules.CORRIDOR_LENGTH, h - HATCH_HEIGHT, Rules.CORRIDOR_WIDTH),
			c + Vector3(0, HATCH_HEIGHT + (h - HATCH_HEIGHT) / 2.0, 0), STEEL_DARK, true)
	# Gelb-schwarze Rahmen um beide Öffnungen
	for end: float in [-1.0, 1.0]:
		var x := c.x + end * (Rules.CORRIDOR_LENGTH / 2.0 + 0.02)
		for side: float in [-1.0, 1.0]:
			_box(root, Vector3(0.06, HATCH_HEIGHT + 0.2, 0.18), Vector3(x, HATCH_HEIGHT / 2.0, side * (half_c + 0.09)), WARN_YELLOW, false)
		_box(root, Vector3(0.06, 0.18, Rules.CORRIDOR_WIDTH + 0.36), Vector3(x, HATCH_HEIGHT + 0.09, 0), WARN_YELLOW, false)
		hatches.append(_hatch(root, Vector3(c.x + end * (Rules.CORRIDOR_LENGTH / 2.0 - HATCH_THICKNESS), 0, 0)))
	# Lampe im Gang
	_box(root, Vector3(0.5, 0.08, 0.2), c + Vector3(0, HATCH_HEIGHT - 0.05, 0), Color(1.2, 1.1, 0.9), false)


func _hatch(root: Node3D, pos: Vector3) -> Node3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos
	root.add_child(body)
	var size := Vector3(HATCH_THICKNESS, HATCH_HEIGHT, Rules.CORRIDOR_WIDTH)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	_box(body, size, Vector3.ZERO, RUST.lerp(STEEL, 0.5), false)
	# Handrad in der Mitte, auf beiden Seiten
	for side: float in [-1.0, 1.0]:
		var wheel := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.22
		torus.outer_radius = 0.3
		wheel.mesh = torus
		wheel.material_override = SurfaceMaterial.make(Color(0.75, 0.12, 0.1), SurfaceMaterial.Kind.PLASTER)
		wheel.rotation.z = PI / 2.0
		wheel.position = Vector3(side * (HATCH_THICKNESS / 2.0 + 0.05), 0.1, 0)
		body.add_child(wheel)
	set_hatch(body, 1.0)
	return body


func _build_pipes(root: Node3D) -> void:
	var length := Rules.total_length()
	for z: float in [-3.3, -2.9, 3.1]:
		_cylinder(root, 0.12, length, Vector3(0, Rules.ROOM_HEIGHT - 0.35, z), Vector3(0, 0, PI / 2.0),
				RUST if z > 0 else STEEL.lightened(0.15), false)


func _water(root: Node3D, center: Vector3, size: Vector2) -> MeshInstance3D:
	var water := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size.x, 1.0, size.y)
	water.mesh = mesh
	mesh.subdivide_width = 14
	mesh.subdivide_depth = 12
	var mat := ShaderMaterial.new()
	mat.shader = WaterShader
	mat.set_shader_parameter(&"half_size", size / 2.0)
	mat.set_shader_parameter(&"center", Vector2(center.x, center.z))
	water.material_override = mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.position = center
	root.add_child(water)
	set_water(water, 0.0)
	return water


# --- Einrichtung -----------------------------------------------------------------------

## Torpedoraum: vier Rohre im Bug, Torpedos auf Gestellen an den Seiten.
func _furnish_torpedo(root: Node3D, c: Vector3) -> void:
	var bow := Rules.room_start(0)
	for y: float in [1.3, 2.7]:
		for z: float in [-1.2, 1.2]:
			_cylinder(root, 0.5, 0.4, Vector3(bow + 0.2, y, z), Vector3(0, 0, PI / 2.0), STEEL.lightened(0.1), true)
			_cylinder(root, 0.36, 0.05, Vector3(bow + 0.41, y, z), Vector3(0, 0, PI / 2.0), Color(0.05, 0.05, 0.06), false)
	for side: float in [-1.0, 1.0]:
		var z: float = side * 3.1
		_box(root, Vector3(6.0, 1.8, 1.2), Vector3(c.x + 0.8, 0.9, z), STEEL_DARK, true)
		for y: float in [0.55, 1.35]:
			_cylinder(root, 0.27, 5.4, Vector3(c.x + 0.8, y + 0.4, z), Vector3(0, 0, PI / 2.0), Color(0.3, 0.36, 0.32), false)
			_sphere(root, 0.27, Vector3(c.x + 3.5, y + 0.4, z), Color(0.75, 0.2, 0.12))


## Mannschaftsquartier: Stockbetten und Spinde an beiden Wänden.
func _furnish_quarters(root: Node3D, c: Vector3) -> void:
	for side: float in [-1.0, 1.0]:
		var z: float = side * 3.3
		for k in 3:
			var x := c.x - 3.0 + k * 2.4
			_box(root, Vector3(2.0, 0.12, 1.0), Vector3(x, 0.5, z), STEEL_DARK, false)
			_box(root, Vector3(2.0, 0.12, 1.0), Vector3(x, 1.7, z), STEEL_DARK, false)
			_box(root, Vector3(1.9, 0.16, 0.9), Vector3(x, 0.64, z), Color(0.55, 0.6, 0.45), false)
			_box(root, Vector3(1.9, 0.16, 0.9), Vector3(x, 1.84, z), Color(0.5, 0.55, 0.62), false)
			_box(root, Vector3(0.4, 0.14, 0.6), Vector3(x - 0.7, 0.8, z), Color(0.9, 0.9, 0.85), false)
			_box(root, Vector3(0.4, 0.14, 0.6), Vector3(x - 0.7, 2.0, z), Color(0.9, 0.9, 0.85), false)
			_box(root, Vector3(2.0, 2.2, 1.0), Vector3(x, 1.1, z), Color(0, 0, 0, 0), true, SurfaceMaterial.Kind.PLASTER, false)
		_box(root, Vector3(0.9, 2.2, 0.6), Vector3(c.x + 3.9, 1.1, side * 3.6), PAINT_GREEN, true)


## Kommandozentrale: Sehrohr, Kartentisch, Pulte mit grünen Schirmen.
func _furnish_control(root: Node3D, c: Vector3) -> void:
	_cylinder(root, 0.22, Rules.ROOM_HEIGHT, Vector3(c.x, Rules.ROOM_HEIGHT / 2.0, -2.9), Vector3.ZERO, STEEL.lightened(0.2), true)
	_box(root, Vector3(0.5, 0.3, 0.3), Vector3(c.x, 1.6, -2.65), STEEL_DARK, false)
	_box(root, Vector3(2.2, 1.0, 1.1), Vector3(c.x - 0.5, 0.5, 3.2), Color(0.45, 0.32, 0.2), true, SurfaceMaterial.Kind.WOOD)
	_box(root, Vector3(1.8, 0.02, 0.9), Vector3(c.x - 0.5, 1.01, 3.2), Color(0.85, 0.82, 0.65), false)
	for side: float in [-1.0, 1.0]:
		for x: float in [-3.0, 2.8]:
			_box(root, Vector3(1.6, 1.4, 0.8), Vector3(c.x + x, 0.7, side * 3.5), PAINT_GREEN.darkened(0.2), true)


## Maschinenraum: zwei große Diesel an den Seiten, dazwischen die Welle zum Heck.
func _furnish_engine(root: Node3D, c: Vector3) -> void:
	for side: float in [-1.0, 1.0]:
		var z: float = side * 3.0
		_box(root, Vector3(6.4, 1.6, 1.4), Vector3(c.x, 0.8, z), Color(0.3, 0.33, 0.36), true)
		for k in 6:
			_cylinder(root, 0.2, 0.5, Vector3(c.x - 2.6 + k * 1.04, 1.85, z), Vector3.ZERO, RUST, false)
		_cylinder(root, 0.1, 6.4, Vector3(c.x, 2.15, z), Vector3(0, 0, PI / 2.0), STEEL.lightened(0.2), false)
	var stern := Rules.room_end(Rules.ROOMS.size() - 1)
	_cylinder(root, 0.18, 2.0, Vector3(stern - 1.0, 0.5, 0), Vector3(0, 0, PI / 2.0), STEEL.lightened(0.25), false)
	_box(root, Vector3(1.0, 1.6, 1.4), Vector3(stern - 0.5, 0.8, -3.0), Color(0.5, 0.12, 0.1), true)


# --- Bausteine -------------------------------------------------------------------------

func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, collide: bool,
		kind := SurfaceMaterial.Kind.PLASTER, visible := true) -> void:
	var target: Node3D = parent
	if collide:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = pos
		parent.add_child(body)
		var shape := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = size
		shape.shape = box_shape
		body.add_child(shape)
		target = body
		pos = Vector3.ZERO
	if not visible:
		return
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = _plate(color) if kind == SurfaceMaterial.Kind.PLASTER and size.length() > 3.4 and color.v <= 1.0 else _material(color, kind)
	mesh.position = pos
	target.add_child(mesh)


func _cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, rot: Vector3, color: Color, collide: bool) -> void:
	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = height
	cyl.radial_segments = 14
	mesh.mesh = cyl
	mesh.material_override = _material(color, SurfaceMaterial.Kind.PLASTER)
	mesh.position = pos
	mesh.rotation = rot
	parent.add_child(mesh)
	if collide:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = pos
		body.rotation = rot
		var shape := CollisionShape3D.new()
		var cyl_shape := CylinderShape3D.new()
		cyl_shape.radius = radius
		cyl_shape.height = height
		shape.shape = cyl_shape
		body.add_child(shape)
		parent.add_child(body)


func _sphere(parent: Node3D, radius: float, pos: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	mesh.mesh = sphere
	mesh.material_override = _material(color, SurfaceMaterial.Kind.PLASTER)
	mesh.position = pos
	parent.add_child(mesh)


## Rundes Fenster mit leuchtendem Meeresblau dahinter.
func _porthole(parent: Node3D, pos: Vector3, side: float) -> void:
	var rim := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.32
	torus.outer_radius = 0.44
	rim.mesh = torus
	rim.material_override = _material(Color(0.7, 0.55, 0.25), SurfaceMaterial.Kind.PLASTER)
	rim.position = pos
	rim.rotation.x = PI / 2.0
	parent.add_child(rim)
	var glass := MeshInstance3D.new()
	var disc := QuadMesh.new()
	disc.size = Vector2.ONE * 0.74 # die Ecken verdeckt der Rahmen
	glass.mesh = disc
	var sea := ShaderMaterial.new()
	sea.shader = SeaShader
	sea.set_shader_parameter(&"pick", float(_portholes))
	_portholes += 1
	glass.material_override = sea
	glass.position = pos - Vector3(0, 0, side * 0.012)
	glass.rotation.y = PI if side > 0 else 0.0
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(glass)


## Genietete Platten für alles Große aus Stahl.
func _plate(color: Color) -> ShaderMaterial:
	if not _materials.has(color):
		var mat := ShaderMaterial.new()
		mat.shader = PlateShader
		mat.set_shader_parameter(&"color", color)
		_materials[color] = mat
	return _materials[color]


## Farben über 1 leuchten (VisualStyle-Glow): dafür ein Material mit Emission, sonst die
## Oberflächen-Shader aus SurfaceMaterial.
func _material(color: Color, kind: SurfaceMaterial.Kind) -> Material:
	if color.r > 1.0 or color.g > 1.0 or color.b > 1.0:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(minf(color.r, 1.0), minf(color.g, 1.0), minf(color.b, 1.0))
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = maxf(color.r, maxf(color.g, color.b))
		return mat
	return SurfaceMaterial.make(color, kind)
