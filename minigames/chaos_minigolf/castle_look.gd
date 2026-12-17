extends RefCounted
## Aussehen der Minigolf-Karte „Bowsers Schloss“: eine finstere Burg auf Felsen mitten in einem Lavasee.
## Draußen Burgmauern mit Zinnen, Türme, Zugbrücke mit Ketten über dem Lavagraben, Torhaus mit
## Fallgitter und Lavaarme im Hof; drinnen hohe Hallen aus dunklem Stein mit Fackeln, roten Bannern,
## Feuerbalken, Stampfblöcken an Ketten und einem Thron. Eigene Formen aus Primitiven, keine fremden
## Modelle oder Zeichen. Alles aus Code, alle Materialien beim Laden (nie zur Laufzeit Features
## einschalten). Die Lage kommt aus golf_course.gd; golf_look.gd baut die Bahnen selbst und ruft für die
## Teile der Burg (Pfosten, Fallgitter, Feuerbalken, Stampfblöcke, Fahne am Loch) hierher.

const Course := preload("res://minigames/chaos_minigolf/golf_course.gd")
const LavaShader := preload("res://core/shaders/lava.gdshader")

## Fels unter den Bahnen, Lavasee darunter.
const ROCK_Y := -0.4
const LAVA_SEA_Y := -3.0
## Hallen: Höhe, halbe Breite, Abstand vor dem Abschlag und hinter dem Bahnende.
const HALL_HEIGHT := 7.0
const HALL_HALF := 11.0
const HALL_BEFORE := 9.0
const HALL_AFTER := 7.0
## Fallgitter: so hoch fährt es, wenn der Durchgang frei ist.
const GATE_LIFT := 2.1
const GATE_HEIGHT := 2.4
## Stampfblock: Höhe des Steins, Kettenlänge darüber.
const STOMP_BLOCK := 1.2
const STOMP_CHAIN := 4.6

var _rock: Material
var _wall: Material
var _dark: Material
var _tile: Material
var _wood: Material
var _iron: StandardMaterial3D
var _gold: StandardMaterial3D
var _banner: StandardMaterial3D
var _fire: StandardMaterial3D
var _ember: StandardMaterial3D
var _window: StandardMaterial3D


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


static func _sphere(parent: Node3D, radius: float, pos: Vector3, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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


## Höhe des Fallgitters zur Bahnzeit t: unten, solange der Durchgang zu ist (Regel der Windmühle),
## dazwischen schnell hoch und wieder herunter.
static func portcullis_lift(t: float) -> float:
	if Course.mill_blocked(t):
		return 0.0
	var a := fposmod(t * Course.MILL_SPEED, PI / 2.0)
	var edge := minf(a - Course.MILL_BLOCK, PI / 2.0 - Course.MILL_BLOCK - a)
	return GATE_LIFT * clampf(edge / 0.18, 0.0, 1.0)


func _init() -> void:
	_rock = SurfaceMaterial.make(Color(0.2, 0.17, 0.17), SurfaceMaterial.Kind.STONE)
	_wall = SurfaceMaterial.make(Color(0.33, 0.31, 0.32), SurfaceMaterial.Kind.STONE)
	_dark = SurfaceMaterial.make(Color(0.17, 0.16, 0.18), SurfaceMaterial.Kind.STONE)
	_tile = SurfaceMaterial.make(Color(0.26, 0.24, 0.25), SurfaceMaterial.Kind.STONE)
	_wood = SurfaceMaterial.make(Color(0.35, 0.22, 0.12), SurfaceMaterial.Kind.WOOD)
	_iron = _flat(Color(0.18, 0.18, 0.2), 0.45, 0.7)
	_gold = _flat(Color(0.85, 0.62, 0.2), 0.3, 0.8)
	_banner = _flat(Color(0.45, 0.04, 0.05), 0.85)
	_fire = _glow(Color(1.0, 0.55, 0.12), 4.0)
	_ember = _glow(Color(1.0, 0.3, 0.05), 2.5)
	_window = _glow(Color(1.0, 0.4, 0.1), 1.6)


## Materialien für die Bahnen selbst: [Belag, Bande, Kante der Bande].
func lane_materials(inside: bool) -> Array:
	if inside:
		return [SurfaceMaterial.make(Color(0.42, 0.06, 0.06), SurfaceMaterial.Kind.PLASTER), _dark, _gold]
	return [SurfaceMaterial.make(Color(0.36, 0.33, 0.32), SurfaceMaterial.Kind.STONE), _dark, _iron]


# --- Burg, Lavasee, Himmel ------------------------------------------------------------------------

## Stimmung, Lavasee, Felsen und Mauern um die Außenbahnen, Hallen für die gespielten Innenbahnen.
func build(world: Node3D) -> void:
	_set_mood(world)
	var first := Course.map_origin(Course.Map.CASTLE, 0)
	var last := Course.map_origin(Course.Map.CASTLE, Course.HOLE_NAMES[Course.Map.CASTLE].size() - 1)
	_lava(world, Rect2(first - 200.0, -200.0, last - first + 400.0, 460.0), LAVA_SEA_Y, 0.25, 0.08)
	_build_keep(world, Vector3((first + last) * 0.5, LAVA_SEA_Y, 95.0))
	for i in Course.HOLE_COUNT:
		var h := Course.hole(i)
		if h["inside"]:
			_build_hall(world, h)
		else:
			_build_yard(world, h)


## Nacht über dem Lavasee: dunkelroter Himmel, rötlicher Dunst, schwaches Mondlicht. Das Environment der
## Szene wird kopiert, damit die nächste Runde auf einer anderen Karte wieder Tag hat.
func _set_mood(world: Node3D) -> void:
	var root := world.get_parent()
	if root == null:
		return
	var env_node := root.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if env_node and env_node.environment:
		var env: Environment = env_node.environment.duplicate(true)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.6, 0.42, 0.42)
		env.ambient_light_energy = 0.55
		env.fog_light_color = Color(0.3, 0.1, 0.07)
		env.fog_density = maxf(env.fog_density, 0.006)
		var colors := {
			"top": Color(0.05, 0.02, 0.04), "horizon": Color(0.42, 0.11, 0.05),
			"ground_horizon": Color(0.42, 0.11, 0.05), "ground_bottom": Color(0.12, 0.03, 0.02) }
		if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
			var sky := env.sky.sky_material as ProceduralSkyMaterial
			sky.sky_top_color = colors["top"]
			sky.sky_horizon_color = colors["horizon"]
			sky.ground_horizon_color = colors["ground_horizon"]
			sky.ground_bottom_color = colors["ground_bottom"]
		elif env.sky and env.sky.sky_material is ShaderMaterial:
			var sky := env.sky.sky_material as ShaderMaterial
			sky.set_shader_parameter("top_color", colors["top"])
			sky.set_shader_parameter("horizon_color", colors["horizon"])
			sky.set_shader_parameter("ground_horizon_color", colors["ground_horizon"])
			sky.set_shader_parameter("ground_bottom_color", colors["ground_bottom"])
			sky.set_shader_parameter("cloud_color", Color(0.35, 0.2, 0.2))
		env_node.environment = env
	var sun := root.get_node_or_null("Sun") as DirectionalLight3D
	if sun:
		sun.light_color = Color(0.75, 0.6, 0.85)
		sun.light_energy = 0.35


## Fläche aus Lava (Lava-Shader) bei Höhe y.
func _lava(world: Node3D, r: Rect2, y: float, waves: float, cells: float) -> void:
	var c := r.get_center()
	var node := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = r.size
	plane.subdivide_width = mini(int(r.size.x * 0.5), 120)
	plane.subdivide_depth = mini(int(r.size.y * 0.5), 120)
	node.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = LavaShader
	mat.set_shader_parameter("wave_height", waves)
	mat.set_shader_parameter("cell_scale", cells)
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = Vector3(c.x, y, c.y)
	world.add_child(node)


## Hauptburg in der Ferne: Bergfried mit Türmen, glühende Fenster.
func _build_keep(world: Node3D, foot: Vector3) -> void:
	_box(world, Vector3(70.0, 14.0, 34.0), foot + Vector3(0.0, 7.0, 0.0), _rock)
	_box(world, Vector3(46.0, 26.0, 20.0), foot + Vector3(0.0, 27.0, 0.0), _wall)
	_crenels(world, foot + Vector3(0.0, 40.0, -10.0), 46.0, true)
	for side: float in [-1.0, 1.0]:
		_tower(world, foot + Vector3(side * 26.0, 14.0, -8.0), 5.0, 30.0)
	_tower(world, foot + Vector3(0.0, 40.0, 0.0), 6.0, 16.0)
	for row in 2:
		for k in 7:
			_box(world, Vector3(1.4, 2.8, 0.2), foot + Vector3(-18.0 + k * 6.0, 20.0 + row * 9.0, -10.1), _window)


## Rundturm mit Zinnenkranz und Spitzdach.
func _tower(world: Node3D, foot: Vector3, radius: float, height: float) -> void:
	_cylinder(world, radius, height, foot + Vector3(0.0, height * 0.5, 0.0), _wall, -1.0, 12)
	_cylinder(world, radius + 0.5, 1.2, foot + Vector3(0.0, height + 0.6, 0.0), _wall, -1.0, 12)
	_cylinder(world, 0.01, radius * 1.6, foot + Vector3(0.0, height + 1.2 + radius * 0.8, 0.0), _dark, radius + 0.3, 12)
	_box(world, Vector3(0.7, 1.6, 0.2), foot + Vector3(0.0, height * 0.7, -radius - 0.05), _window)


## Zinnen auf einer Mauerkrone der Länge length (in x, along_x) bzw. in z.
func _crenels(world: Node3D, at: Vector3, length: float, along_x: bool) -> void:
	var count := int(length / 1.6)
	for k in count:
		var f := (k + 0.5) * length / count - length * 0.5
		var pos := at + (Vector3(f, 0.45, 0.0) if along_x else Vector3(0.0, 0.45, f))
		_box(world, Vector3(0.8, 0.9, 0.8), pos, _wall)


## Außenbahn: Felsplateau über dem Lavasee, Mauern mit Zinnen links und rechts, Ecktürme.
func _build_yard(world: Node3D, h: Dictionary) -> void:
	var b: Rect2 = h["bounds"]
	var x0: float = h["x0"]
	var z0 := b.position.y - 10.0
	var z1 := b.end.y + 6.0
	var zc := (z0 + z1) * 0.5
	var half := b.size.x * 0.5 + 4.0
	_box(world, Vector3(half * 2.0, 8.0, z1 - z0), Vector3(x0, ROCK_Y - 4.0, zc), _rock)
	_box(world, Vector3(half * 2.0 - 0.6, 0.1, z1 - z0 - 0.6), Vector3(x0, ROCK_Y - 0.05, zc), _tile)
	for side: float in [-1.0, 1.0]:
		var wx := x0 + side * (half - 0.6)
		_box(world, Vector3(1.2, 3.2, z1 - z0), Vector3(wx, ROCK_Y + 1.6, zc), _wall)
		_crenels(world, Vector3(wx, ROCK_Y + 3.2, zc), z1 - z0, false)
		for z: float in [z0 + 1.0, z1 - 1.0]:
			_tower(world, Vector3(wx, ROCK_Y, z), 1.6, 5.5)
		# Fackeln an der Mauer
		for k in 3:
			var tz := b.position.y + 4.0 + k * (b.size.y - 8.0) * 0.5
			_wall_torch(world, Vector3(wx - side * 0.65, 1.8, tz), k == 1)
	# Lavaarme laufen auf dem Plateau weiter bis zur Mauer
	for r: Rect2 in h["lava"]:
		for side: float in [-1.0, 1.0]:
			var edge := b.position.x if side < 0.0 else b.end.x
			var touches := is_equal_approx(r.position.x if side < 0.0 else r.end.x, edge)
			if not touches:
				continue
			var reach := half - 1.2 - b.size.x * 0.5
			var x := edge + side * reach * 0.5
			_lava(world, Rect2(x - reach * 0.5, r.position.y, reach, r.size.y), -0.18, 0.05, 0.6)
			_box(world, Vector3(reach, 0.3, r.size.y), Vector3(x, -0.45, r.get_center().y), _flat(Color(0.12, 0.06, 0.04)))


## Halle für eine Innenbahn: dunkle Steinwände ohne Decke, Pfeiler, Fackeln, Banner, glühende Fenster.
func _build_hall(world: Node3D, h: Dictionary) -> void:
	var b: Rect2 = h["bounds"]
	var x0: float = h["x0"]
	var z0 := b.position.y - HALL_BEFORE
	var z1 := b.end.y + HALL_AFTER
	var zc := (z0 + z1) * 0.5
	var depth := z1 - z0
	var width := HALL_HALF * 2.0
	_box(world, Vector3(width + 4.0, 8.0, depth + 4.0), Vector3(x0, ROCK_Y - 4.0, zc), _rock)
	_box(world, Vector3(width, 0.1, depth), Vector3(x0, ROCK_Y - 0.05, zc), _tile)
	for side in 4:
		var along_x := side < 2
		var length := width if along_x else depth
		var pos := Vector3(x0, 0.0, z0 if side == 0 else z1) if along_x else Vector3(x0 + (-HALL_HALF if side == 2 else HALL_HALF), 0.0, zc)
		var size := Vector3(length + 1.0, HALL_HEIGHT, 1.0) if along_x else Vector3(1.0, HALL_HEIGHT, length + 1.0)
		_box(world, size, pos + Vector3(0.0, HALL_HEIGHT * 0.5 + ROCK_Y, 0.0), _wall)
		_crenels(world, pos + Vector3(0.0, HALL_HEIGHT + ROCK_Y, 0.0), length, along_x)
	# Pfeiler mit Fackeln an den Seitenwänden, dazwischen glühende Fenster und Banner
	var n := int(depth / 7.0)
	for side: float in [-1.0, 1.0]:
		var wx := x0 + side * (HALL_HALF - 0.5)
		for k in n + 1:
			var z := z0 + 1.0 + k * (depth - 2.0) / n
			_box(world, Vector3(1.0, HALL_HEIGHT, 1.0), Vector3(wx - side * 0.4, HALL_HEIGHT * 0.5 + ROCK_Y, z), _dark)
			if k < n:
				var mid := z + (depth - 2.0) / n * 0.5
				_box(world, Vector3(0.15, 2.6, 1.0), Vector3(wx - side * 0.02, 4.2, mid), _window)
				_box(world, Vector3(0.2, 0.2, 1.2), Vector3(wx - side * 0.05, 4.2, mid), _iron)
				_hanging_banner(world, Vector3(wx - side * 0.12, 2.4, mid), true)
			if k % 2 == 1:
				_wall_torch(world, Vector3(wx - side * 1.0, 2.2, z), true)
	# Banner an der Stirnwand hinter dem Loch
	for side: float in [-1.0, 1.0]:
		_hanging_banner(world, Vector3(x0 + side * 6.0, 3.4, z1 - 0.55), false)


## Fackel in einer Halterung an der Wand; mit light ein warmes Licht ohne Schatten.
func _wall_torch(world: Node3D, at: Vector3, light: bool) -> void:
	_box(world, Vector3(0.12, 0.12, 0.4), at + Vector3(0.0, -0.3, 0.0), _iron)
	_cylinder(world, 0.07, 0.6, at, _wood, 0.1, 8)
	_sphere(world, 0.16, at + Vector3(0.0, 0.42, 0.0), _fire)
	if light:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.55, 0.25)
		lamp.light_energy = 1.6
		lamp.omni_range = 9.0
		lamp.position = at + Vector3(0.0, 0.6, 0.0)
		world.add_child(lamp)


## Rotes Banner mit goldenem Rand und einer Flammenspitze (eigene Form, kein Wappen).
func _hanging_banner(world: Node3D, at: Vector3, along_z: bool) -> void:
	var size := Vector3(0.05, 2.4, 0.9) if along_z else Vector3(0.9, 2.4, 0.05)
	_box(world, size, at, _banner)
	var rod := Vector3(0.08, 0.08, 1.1) if along_z else Vector3(1.1, 0.08, 0.08)
	_box(world, rod, at + Vector3(0.0, 1.25, 0.0), _gold)
	var stripe := Vector3(0.06, 0.12, 0.9) if along_z else Vector3(0.9, 0.12, 0.06)
	_box(world, stripe, at + Vector3(0.0, -0.9, 0.0), _gold)
	var flame := _cylinder(world, 0.25, 0.7, at + Vector3(0.0, 0.1, 0.0), _gold, 0.0, 4)
	flame.scale = Vector3(1.0, 1.0, 0.2) if not along_z else Vector3(0.2, 1.0, 1.0)


# --- Teile der Bahnen ----------------------------------------------------------------------------

## Pfosten: draußen ein Torpfeiler bzw. eine Feuerschale, drinnen ein Steinpfeiler mit Eisenring.
func post(world: Node3D, center: Vector2, radius: float, inside: bool) -> void:
	var at := Vector3(center.x, 0.0, center.y)
	if inside:
		_cylinder(world, radius, 1.1, at + Vector3(0.0, 0.55, 0.0), _dark, -1.0, 8)
		_cylinder(world, radius + 0.04, 0.1, at + Vector3(0.0, 0.3, 0.0), _iron, -1.0, 8)
		_cylinder(world, radius * 0.7, 0.2, at + Vector3(0.0, 1.2, 0.0), _iron, radius + 0.05, 8)
		_sphere(world, radius * 0.5, at + Vector3(0.0, 1.35, 0.0), _ember)
		return
	if radius >= 0.45:
		# Torpfeiler: kantiger Turm mit Zinnen
		_box(world, Vector3(radius * 2.0, 2.6, radius * 2.0), at + Vector3(0.0, 1.3, 0.0), _wall)
		for k in 4:
			var off := Vector3(-1.0 if k % 2 == 0 else 1.0, 0.0, -1.0 if k < 2 else 1.0) * radius * 0.7
			_box(world, Vector3(0.3, 0.4, 0.3), at + off + Vector3(0.0, 2.8, 0.0), _wall)
		_box(world, Vector3(0.3, 0.6, 0.05), at + Vector3(0.0, 1.8, -radius - 0.01), _window)
		return
	# Feuerschale auf einem Steinsockel
	_cylinder(world, radius, 0.8, at + Vector3(0.0, 0.4, 0.0), _wall, -1.0, 8)
	_cylinder(world, radius * 1.3, 0.25, at + Vector3(0.0, 0.92, 0.0), _iron, radius * 0.8, 10)
	_sphere(world, radius * 0.75, at + Vector3(0.0, 1.1, 0.0), _fire)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.5, 0.2)
	lamp.light_energy = 1.2
	lamp.omni_range = 6.0
	lamp.position = at + Vector3(0.0, 1.5, 0.0)
	world.add_child(lamp)


## Torhaus mit Fallgitter über dem Durchgang (Regel der Windmühle). Gibt das Gitter zurück; seine Höhe
## kommt aus portcullis_lift.
func portcullis(world: Node3D, mill: Dictionary) -> Node3D:
	var x: float = mill["x"]
	var z: float = mill["z"]
	var half: float = mill["half"]
	var depth := 2.0
	var lane := 4.0
	for side: float in [-1.0, 1.0]:
		var w := lane - half + 0.4
		_box(world, Vector3(w, 4.2, depth), Vector3(x + side * (half + w * 0.5), 2.1, z + depth * 0.5), _wall)
		_crenels(world, Vector3(x + side * (half + w * 0.5), 4.2, z + depth * 0.5), w, true)
		_tower(world, Vector3(x + side * (lane + 1.4), ROCK_Y, z + depth * 0.5), 1.3, 6.0)
	_box(world, Vector3(half * 2.0, 4.2 - GATE_HEIGHT, depth), Vector3(x, (4.2 + GATE_HEIGHT) * 0.5, z + depth * 0.5), _wall)
	_crenels(world, Vector3(x, 4.2, z + depth * 0.5), half * 2.0, true)
	var gate := Node3D.new()
	gate.position = Vector3(x, 0.0, z + 0.12)
	world.add_child(gate)
	var bars := 7
	for k in bars:
		var bx := -half + (k + 0.5) * half * 2.0 / bars
		_box(gate, Vector3(0.07, GATE_HEIGHT, 0.07), Vector3(bx, GATE_HEIGHT * 0.5, 0.0), _iron)
		_cylinder(gate, 0.05, 0.16, Vector3(bx, 0.0, 0.0), _iron, 0.0, 6)
	for k in 4:
		_box(gate, Vector3(half * 2.0, 0.06, 0.09), Vector3(0.0, 0.35 + k * 0.6, 0.0), _iron)
	return gate


## Feuerbalken: Eisenstange mit glühenden Feuerkugeln, dreht um den Pfosten. Die Stange zeigt bei Winkel
## 0 nach +x (wie firebar_tip). Gibt die drehende Achse zurück.
func firebar(world: Node3D, f: Dictionary) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(f["c"].x, 0.0, f["c"].y)
	world.add_child(pivot)
	var length: float = f["len"]
	_box(pivot, Vector3(length, 0.05, 0.05), Vector3(length * 0.5, 0.2, 0.0), _iron)
	var count := int(length / 0.42)
	for k in count:
		var d := 0.45 + k * (length - 0.45) / maxf(count - 1, 1)
		_sphere(pivot, 0.16 if k % 2 == 0 else 0.13, Vector3(d, 0.2, 0.0), _fire if k % 2 == 0 else _ember)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.5, 0.15)
	lamp.light_energy = 1.4
	lamp.omni_range = 4.5
	lamp.position = Vector3(length * 0.6, 0.6, 0.0)
	pivot.add_child(lamp)
	return pivot


## Stampfblock: schwerer Steinblock mit Eisenbändern und Dornen unten, an zwei Ketten unter einem Balken.
## Der Balken liegt quer über der ganzen Bahn, seine Pfeiler stehen außerhalb der Banden.
## Gibt den Block zurück (Unterkante bei y = 0, golf_look stellt die Höhe).
func stomper(world: Node3D, st: Dictionary, h: Dictionary) -> Node3D:
	var r: Rect2 = st["rect"]
	var c := r.get_center()
	var x0: float = h["x0"]
	var reach := (h["bounds"] as Rect2).size.x * 0.5 + 0.8
	var beam_y := STOMP_BLOCK + STOMP_CHAIN + 0.4
	_box(world, Vector3(reach * 2.0 + 0.8, 2.4, 0.8), Vector3(x0, beam_y + 1.0, c.y), _dark)
	for side: float in [-1.0, 1.0]:
		_box(world, Vector3(0.8, beam_y + 2.2 - ROCK_Y, 0.8), Vector3(x0 + side * reach, (beam_y + 2.2 + ROCK_Y) * 0.5, c.y), _dark)
	var block := Node3D.new()
	block.position = Vector3(c.x, Course.STOMP_UP, c.y)
	world.add_child(block)
	var size := Vector3(r.size.x - 0.04, STOMP_BLOCK, r.size.y)
	_box(block, size, Vector3(0.0, STOMP_BLOCK * 0.5 + 0.05, 0.0), _wall)
	for k in 2:
		_box(block, Vector3(size.x + 0.04, 0.12, size.z + 0.04), Vector3(0.0, 0.3 + k * 0.6, 0.0), _iron)
	# Dornen an der Unterkante (nur ein Rand, damit der Ball darunter sichtbar bleibt)
	var spikes := int(size.x / 0.4)
	for k in spikes:
		var sx := -size.x * 0.5 + (k + 0.5) * size.x / spikes
		for sz: float in [-size.z * 0.5 + 0.08, size.z * 0.5 - 0.08]:
			var spike := _cylinder(block, 0.08, 0.12, Vector3(sx, 0.0, sz), _iron, 0.0, 6)
			spike.rotation.x = PI
	for side: float in [-1.0, 1.0]:
		_chain(block, Vector3(side * size.x * 0.3, STOMP_BLOCK + 0.05, 0.0), STOMP_CHAIN)
	return block


## Kette aus Gliedern senkrecht nach oben.
func _chain(parent: Node3D, foot: Vector3, length: float) -> void:
	var links := int(length / 0.22)
	for k in links:
		var link := _box(parent, Vector3(0.05, 0.2, 0.12) if k % 2 == 0 else Vector3(0.12, 0.2, 0.05),
				foot + Vector3(0.0, 0.11 + k * 0.22, 0.0), _iron)
		link.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Kette schräg von a nach b (Zugbrücke).
func _slant_chain(world: Node3D, a: Vector3, b: Vector3) -> void:
	var links := int(a.distance_to(b) / 0.22)
	var basis := Basis.looking_at((b - a).normalized(), Vector3.RIGHT if absf((b - a).normalized().y) > 0.99 else Vector3.UP)
	for k in links:
		var link := _box(world, Vector3(0.05, 0.12, 0.2) if k % 2 == 0 else Vector3(0.12, 0.05, 0.2),
				a + (b - a) * ((k + 0.5) / links), _iron)
		link.basis = basis
		link.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Was zu einer Bahn sonst noch gehört (nach Nummer auf der Karte).
func decorate(world: Node3D, number: int, h: Dictionary) -> void:
	var x0: float = h["x0"]
	match number:
		0: # Zugbrücke aus Bohlen mit Eisenbeschlägen, Ketten hoch zu den Torpfeilern
			var bridge: Rect2 = h["floors"][1]
			var planks := int(bridge.size.y / 0.5)
			for k in planks:
				var z := bridge.position.y + (k + 0.5) * bridge.size.y / planks
				_box(world, Vector3(bridge.size.x, 0.012, bridge.size.y / planks - 0.04), Vector3(bridge.get_center().x, 0.006, z), _wood)
			for side: float in [-1.0, 1.0]:
				var edge := Vector3(bridge.get_center().x + side * bridge.size.x * 0.5, 0.0, 0.0)
				_box(world, Vector3(0.08, 0.04, bridge.size.y), edge + Vector3(0.0, 0.02, bridge.get_center().y), _iron)
				_slant_chain(world, edge + Vector3(0.0, 0.05, bridge.position.y + 0.3), Vector3(x0 + side * 2.7, 2.4, 20.0))
		5: # Thron hinter dem Loch: Podest, dunkler Thron mit Dornen und Gold, Feuerschalen daneben
			var z := (h["bounds"] as Rect2).end.y + 3.0
			_box(world, Vector3(7.0, 0.9, 4.0), Vector3(x0, 0.05, z), _dark)
			_box(world, Vector3(5.0, 0.5, 3.0), Vector3(x0, 0.75, z + 0.3), _dark)
			_box(world, Vector3(2.4, 0.9, 1.6), Vector3(x0, 1.45, z + 0.4), _wall)
			_box(world, Vector3(2.4, 3.6, 0.5), Vector3(x0, 2.8, z + 1.0), _wall)
			_box(world, Vector3(2.6, 0.15, 0.6), Vector3(x0, 4.65, z + 1.0), _gold)
			for k in 5:
				_cylinder(world, 0.14, 0.8, Vector3(x0 - 1.0 + k * 0.5, 5.1, z + 1.0), _gold, 0.0, 6)
			for side: float in [-1.0, 1.0]:
				_box(world, Vector3(0.3, 1.3, 1.6), Vector3(x0 + side * 1.1, 1.55, z + 0.4), _gold)
				post(world, Vector2(x0 + side * 3.0, z - 1.2), 0.35, false)


## Fahne am Loch: dunkelrot mit goldenem Streifen.
func cup_flag(world: Node3D, cup: Vector2) -> void:
	_box(world, Vector3(0.7, 0.45, 0.02), Vector3(cup.x + 0.35, 1.75, cup.y), _banner)
	_box(world, Vector3(0.7, 0.08, 0.025), Vector3(cup.x + 0.35, 1.75, cup.y), _gold)
