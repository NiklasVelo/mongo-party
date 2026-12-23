extends RefCounted
## Aussehen von Chaos-Minigolf: Bahnen, Banden, Windmühle, Looping, Lava, Drehbalken, Loch mit
## Fahne. Alles aus Code, alle Materialien beim Laden (nie zur Laufzeit Features
## einschalten). Die Lage kommt aus golf_course.gd. Auf der Karte „Reichstag“ kommen Gebäude, Räume
## und die Reichstag-Teile der Bahnen aus reichstag_look.gd, auf „Drachenschloss“ Burg, Hallen,
## Fallgitter, Feuerbalken und Stampfblöcke aus castle_look.gd, auf „Wiese“ der Park aus minigolfpark.gd.

const Course := preload("res://minigames/chaos_minigolf/golf_course.gd")
const LavaShader := preload("res://core/shaders/lava.gdshader")
const ReichstagLook := preload("res://minigames/chaos_minigolf/reichstag_look.gd")
const CastleLook := preload("res://minigames/chaos_minigolf/castle_look.gd")
const ParkLook := preload("res://minigames/chaos_minigolf/minigolfpark.gd")
const TurfShader := preload("res://minigames/chaos_minigolf/rasen.gdshader")
const LowPoly := preload("res://minigames/shared/low_poly.gd")

const WALL_HEIGHT := 0.3
const WALL_THICK := 0.18
const MILL_HUB_Y := 2.2
const BLADE_LENGTH := 2.05
## Breite der Looping-Bahn (der Ball fährt im Looping zur Mitte)
const TRACK_WIDTH := 0.7

## Drehende Teile je Bahn: Flügel der Windmühle, Drehbalken
var mill_hubs: Dictionary = {} # Bahn -> Node3D
var sweepers: Dictionary = {} # Bahn -> Node3D
var doors: Dictionary = {} # Bahn -> Node3D (Drehtür im Reichstag, dreht um die Senkrechte)
var gates: Dictionary = {} # Bahn -> Node3D (Fallgitter im Schloss, hebt und senkt sich)
var firebars: Dictionary = {} # Bahn -> [Node3D] (Feuerbalken im Schloss)
var stompers: Dictionary = {} # Bahn -> [Node3D] (Stampfblöcke im Schloss)

var _wood: Material
var _rail: StandardMaterial3D
var _plastic: StandardMaterial3D
var _reichstag: ReichstagLook # nur auf der Karte „Reichstag“
var _castle: CastleLook # nur auf der Karte „Drachenschloss“
var _mill_tops: Dictionary = {} # Bahn -> Node3D (Turm über dem Durchgang, wird ausgeblendet, wenn er im Bild steht)
var _style: Dictionary = {} # Farben der gerade gebauten Bahn im Park (Karte „Wiese“)


static func box(parent: Node3D, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	parent.add_child(node)
	return node


static func cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	parent.add_child(node)
	return node


static func flat(color: Color, roughness := 0.6) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	return mat


func build(world: Node3D) -> void:
	_wood = SurfaceMaterial.make(Color(0.55, 0.38, 0.22), SurfaceMaterial.Kind.WOOD)
	_rail = flat(Color(0.95, 0.95, 0.92), 0.4)
	_plastic = flat(Color(0.9, 0.25, 0.2), 0.35)
	if Course.current_map() == Course.Map.REICHSTAG:
		_reichstag = ReichstagLook.new()
		_reichstag.build(world)
		for i in Course.HOLE_COUNT:
			_build_hole(world, i)
		return
	if Course.current_map() == Course.Map.CASTLE:
		_castle = CastleLook.new()
		_castle.build(world)
		for i in Course.HOLE_COUNT:
			_build_hole(world, i)
		return
	var park := ParkLook.new()
	world.add_child(park)
	park.build()
	for i in Course.HOLE_COUNT:
		_style = ParkLook.STYLES[i]
		_build_hole(world, i)


func _build_hole(world: Node3D, index: int) -> void:
	var h := Course.hole(index)
	var turf: Material = null
	var wall_mat: Material = _wood
	var rail_mat: Material = _rail
	if _reichstag:
		var lane: Array = _reichstag.lane_materials(h["inside"])
		turf = lane[0]
		wall_mat = lane[1]
		rail_mat = lane[2]
	elif _castle:
		var lane: Array = _castle.lane_materials(h["inside"])
		turf = lane[0]
		wall_mat = lane[1]
		rail_mat = lane[2]
	else:
		var grass := ShaderMaterial.new()
		grass.shader = TurfShader
		grass.set_shader_parameter(&"color", _style["turf"])
		turf = grass
		wall_mat = SurfaceMaterial.make(_style["wall"], SurfaceMaterial.Kind.WOOD)
		rail_mat = flat(_style["rail"], 0.4)
	# Rasen (Oberkante y = 0) und ein Sockel darunter
	for r: Rect2 in h["floors"]:
		var c := r.get_center()
		box(world, Vector3(r.size.x, 0.4, r.size.y), Vector3(c.x, -0.2, c.y), turf)
	var bounds: Rect2 = h["bounds"]
	var ox := Course.origin_x(index)
	if _reichstag or _castle:
		# Abschlag: Messingleiste quer über die Bahn
		box(world, Vector3(bounds.size.x - 0.2, 0.02, 0.08), Vector3(ox, 0.01, 4.6), rail_mat)
	# Banden
	for w: Array in h["walls"]:
		_wall(world, w[0], w[1], wall_mat, rail_mat)
	for p: Array in h["posts"]:
		if _reichstag:
			_reichstag.post(world, p[0], p[1], h["inside"])
			continue
		if _castle:
			_castle.post(world, p[0], p[1], h["inside"])
			continue
		_bumper(world, p[0], p[1])
	for k: Array in h["blocks"]:
		_reichstag.block(world, k[0], k[1])
	# Lava unter dem Rasen, darüber glüht es; auf dem Dach stattdessen Lichtschächte
	for r: Rect2 in h["lava"]:
		if h["hazard"] == "drop":
			_reichstag.shaft(world, r)
			continue
		var c := r.get_center()
		var lava := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = r.size
		plane.subdivide_width = int(r.size.x * 2.0)
		plane.subdivide_depth = int(r.size.y * 2.0)
		lava.mesh = plane
		var mat := ShaderMaterial.new()
		mat.shader = LavaShader
		mat.set_shader_parameter("wave_height", 0.05)
		mat.set_shader_parameter("cell_scale", 0.6)
		lava.material_override = mat
		lava.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lava.position = Vector3(c.x, -0.18, c.y)
		world.add_child(lava)
		box(world, Vector3(r.size.x, 0.3, r.size.y), Vector3(c.x, -0.45, c.y), flat(Color(0.12, 0.06, 0.04)))
	if not h["lava"].is_empty() and h["hazard"] == "lava":
		var glow := OmniLight3D.new()
		glow.light_color = Color(1.0, 0.45, 0.15)
		glow.light_energy = 2.5
		glow.omni_range = 9.0
		glow.position = Vector3(ox, 1.2, 14.0)
		world.add_child(glow)
	_build_cup(world, h["cup"])
	if not h["mill"].is_empty():
		if _reichstag:
			doors[index] = _reichstag.door(world, h["mill"])
		elif _castle:
			gates[index] = _castle.portcullis(world, h["mill"])
		else:
			_build_mill(world, index, h["mill"])
	if not h["loop"].is_empty():
		_build_loop(world, h["loop"])
	if not h["sweeper"].is_empty():
		_build_sweeper(world, index, h["sweeper"])
	if _castle:
		firebars[index] = h["firebars"].map(func(f: Dictionary) -> Node3D: return _castle.firebar(world, f))
		stompers[index] = h["stompers"].map(func(st: Dictionary) -> Node3D: return _castle.stomper(world, st, h))
		_castle.decorate(world, Course.hole_number(index), h)
	# Schild am Abschlag
	var sign := Label3D.new()
	sign.text = "Bahn %d · %s" % [index + 1, Course.hole_name(index)]
	sign.font = PartyTheme.TitleFont
	sign.font_size = 96
	sign.outline_size = 24
	sign.pixel_size = 0.01
	sign.modulate = Color(1.0, 0.92, 0.55)
	sign.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	# hinter dem Loch, vom Abschlag aus zu sehen
	var back := bounds.end.y + 1.5
	sign.position = Vector3(ox, 3.75, back)
	world.add_child(sign)
	box(world, Vector3(0.15, 3.2, 0.15), Vector3(ox - 2.2, 1.6, back), wall_mat)
	box(world, Vector3(0.15, 3.2, 0.15), Vector3(ox + 2.2, 1.6, back), wall_mat)
	box(world, Vector3(4.8, 0.14, 0.14), Vector3(ox, 3.2, back), wall_mat)


func _wall(world: Node3D, a: Vector2, b: Vector2, material: Material, rail: Material) -> void:
	var length := a.distance_to(b) + WALL_THICK
	var mid := (a + b) * 0.5
	var node := box(world, Vector3(length, WALL_HEIGHT, WALL_THICK), Vector3(mid.x, WALL_HEIGHT * 0.5, mid.y), material)
	node.rotation.y = -(b - a).angle()
	var top := box(world, Vector3(length, 0.04, WALL_THICK + 0.04), Vector3(mid.x, WALL_HEIGHT + 0.02, mid.y), rail)
	top.rotation.y = node.rotation.y


func _build_cup(world: Node3D, cup: Vector2) -> void:
	cylinder(world, Course.CUP_RADIUS, 0.02, Vector3(cup.x, 0.005, cup.y), flat(Color(0.03, 0.03, 0.03), 1.0))
	cylinder(world, Course.CUP_RADIUS + 0.06, 0.01, Vector3(cup.x, 0.003, cup.y), _rail)
	cylinder(world, 0.03, 2.0, Vector3(cup.x, 1.0, cup.y), _rail)
	if _reichstag:
		_reichstag.cup_flag(world, cup)
		return
	if _castle:
		_castle.cup_flag(world, cup)
		return
	var flag := box(world, Vector3(0.7, 0.45, 0.02), Vector3(cup.x + 0.35, 1.75, cup.y), flat(Color(1.0, 0.2, 0.25), 0.5))
	flag.name = "Flag"


## Windmühle: weiße Seitenteile um den Durchgang (wie die Banden), darüber der achteckige Turm mit Galerie und Kappe.
func _build_mill(world: Node3D, index: int, mill: Dictionary) -> void:
	var x: float = mill["x"]
	var z0: float = mill["z"]
	var half: float = mill["half"]
	var depth := 1.6
	var hub := Node3D.new()
	hub.position = Vector3(x, MILL_HUB_Y, z0 - 0.15)
	world.add_child(hub)
	mill_hubs[index] = hub
	if NetworkManager.is_dedicated_server():
		return
	var poly := LowPoly.new(4)
	var white := Color(0.97, 0.94, 0.87)
	var brick := Color(0.74, 0.36, 0.28)
	var blue := Color(0.27, 0.47, 0.78)
	var middle := Vector3(x, 0, z0 + depth * 0.5)
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(1.0, 1.0, depth), middle + Vector3(side * (half + 0.5), 0.5, 0), brick)
		for k in 10:
			poly.block(Vector3(0.3, 0.13, 0.03), middle + Vector3(side * (half + 0.2 + (k % 3) * 0.3), 0.14 + (k / 3) * 0.24, -depth * 0.5 - 0.01), brick.lightened(0.1 + 0.05 * (k % 2)))
		poly.block(Vector3(0.14, 1.0, depth + 0.1), middle + Vector3(side * (half + 0.05), 0.5, 0), white) # Laibung
	for k in 7: # Bogen über dem Durchgang
		var a := PI * (k + 0.5) / 7.0
		poly.block(Vector3(0.5, 0.2, depth + 0.12), middle + Vector3(cos(a) * half, 0.72 + sin(a) * 0.42, 0), white if k % 2 else blue, Vector3(0, 0, a + PI / 2.0))
	poly.block(Vector3(half * 2.0 + 2.1, 0.5, depth + 0.1), middle + Vector3(0, 1.38, 0), brick)
	poly.commit(world)
	poly = LowPoly.new(6)
	poly.block(Vector3(half * 2.0 + 2.6, 0.14, depth + 0.9), middle + Vector3(0, 1.68, 0), Color(0.55, 0.38, 0.24)) # Galerie
	for k in 13:
		poly.block(Vector3(0.06, 0.4, 0.06), middle + Vector3(-2.2 + k * 0.367, 1.92, depth * 0.5 + 0.35), white)
	poly.block(Vector3(half * 2.0 + 2.6, 0.07, 0.07), middle + Vector3(0, 2.14, depth * 0.5 + 0.35), white)
	poly.cone(1.5, 1.05, 2.5, middle + Vector3(0, 1.7, 0.1), white, 8, Vector3(0, PI / 8.0, 0))
	for k in 3:
		poly.cone(1.46 - k * 0.15, 1.44 - k * 0.15, 0.1, middle + Vector3(0, 2.0 + k * 0.8, 0.1), blue, 8, Vector3(0, PI / 8.0, 0))
	poly.cone(1.25, 0.0, 1.2, middle + Vector3(0, 4.2, 0.1), brick.darkened(0.12), 8, Vector3(0, PI / 8.0, 0))
	poly.block(Vector3(0.06, 0.8, 0.06), middle + Vector3(0, 5.6, 0.1), white)
	poly.block(Vector3(0.5, 0.26, 0.03), middle + Vector3(0.28, 5.85, 0.1), Color(0.95, 0.35, 0.32))
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.05, 0.6, 0.5), middle + Vector3(side * 1.16, 2.9, 0.1), Color(1.7, 1.2, 0.55), Vector3(0, 0, side * 0.17), true)
	_mill_tops[index] = poly.commit(world)
	# Flügel vor der Fassade: Gitter mit Tuch
	var wings := LowPoly.new(5)
	wings.cone(0.2, 0.14, 0.26, Vector3(0, 0, 0.1), Color(0.95, 0.35, 0.32), 10, Vector3(-PI / 2.0, 0, 0))
	for k in 4:
		var arm := Transform3D(Basis(Vector3.BACK, k * PI / 2.0), Vector3.ZERO)
		wings.box(Vector3(0.09, BLADE_LENGTH, 0.07), arm * Transform3D(Basis(), Vector3(0.0, -BLADE_LENGTH * 0.5, 0.0)), Color(0.5, 0.33, 0.2))
		wings.box(Vector3(0.4, BLADE_LENGTH * 0.75, 0.025), arm * Transform3D(Basis(), Vector3(0.25, -BLADE_LENGTH * 0.55, 0.03)), white)
		for r in 6:
			wings.box(Vector3(0.44, 0.035, 0.05), arm * Transform3D(Basis(), Vector3(0.25, -0.42 - r * 0.3, 0.0)), Color(0.95, 0.35, 0.32))
		wings.box(Vector3(0.035, BLADE_LENGTH * 0.75, 0.05), arm * Transform3D(Basis(), Vector3(0.46, -BLADE_LENGTH * 0.55, 0.0)), Color(0.95, 0.35, 0.32))
	wings.commit(hub)


func _build_loop(world: Node3D, lp: Dictionary) -> void:
	# Reichstag: Kuppelbogen aus Stahl (die Bahn) mit Messinggeländer
	var track: Material = _plastic if not _reichstag else flat(Color(0.25, 0.3, 0.3), 0.45)
	var bright: Material = flat(Color(1.0, 0.85, 0.4), 0.35) # im Park abwechselnd rot und gelb
	var x: float = lp["x"]
	var z0: float = lp["z"]
	var r := Course.LOOP_RADIUS
	var segments := 28
	var seg_len := TAU * r / segments + 0.04
	for s in segments:
		var a := (s + 0.5) / segments * TAU
		if a < 0.35 or a > TAU - 0.35:
			continue # unten liegt der Rasen
		# Bahn innen (Lauffläche) und zwei Geländer
		var pos := Vector3(x, r - cos(a) * r, z0 + sin(a) * r)
		var piece := box(world, Vector3(TRACK_WIDTH, 0.06, seg_len), pos, bright if not _style.is_empty() and s % 2 else track)
		piece.rotation.x = -a
		for side: float in [-1.0, 1.0]:
			var rail := box(world, Vector3(0.05, 0.09, seg_len), pos + Vector3(side * TRACK_WIDTH * 0.5, 0.0, 0.0) \
					+ Vector3(0.0, cos(a), -sin(a)) * 0.05, _rail)
			rail.rotation.x = -a
	# Stützen
	for side: float in [-1.0, 1.0]:
		box(world, Vector3(0.12, r * 1.2, 0.12), Vector3(x + side * (TRACK_WIDTH * 0.5 + 0.12), r * 0.6, z0), _rail)


func _build_sweeper(world: Node3D, index: int, sw: Dictionary) -> void:
	var pivot := Node3D.new()
	pivot.position = Vector3(sw["c"].x, 0.0, sw["c"].y)
	world.add_child(pivot)
	# Reichstag: Drehkreuz aus Messing mit Holzgriffen
	var stripes := flat(Color(1.0, 0.78, 0.1), 0.4) if not _reichstag else flat(Color(0.85, 0.66, 0.3), 0.3)
	var marks := flat(Color(0.12, 0.12, 0.12)) if not _reichstag else flat(Color(0.27, 0.16, 0.09), 0.7)
	box(pivot, Vector3(float(sw["half"]) * 2.0, 0.24, 0.16), Vector3(0.0, 0.16, 0.0), stripes)
	for k in 5:
		var f := (k - 2) / 2.0 * float(sw["half"]) * 0.8
		box(pivot, Vector3(0.18, 0.25, 0.17), Vector3(f, 0.16, 0.0), marks)
	sweepers[index] = pivot


## Pfosten im Park: runder Poller mit Streifen und Leuchtkuppel, so breit wie der Stoßkreis.
func _bumper(world: Node3D, at: Vector2, radius: float) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var poly := LowPoly.new(3)
	var base := Vector3(at.x, 0, at.y)
	var color: Color = _style["post"]
	poly.cone(radius, radius, 0.1, base, Color(0.96, 0.95, 0.92), 18)
	poly.cone(radius * 0.94, radius * 0.94, 0.12, base + Vector3(0, 0.1, 0), color, 18)
	poly.cone(radius, radius, 0.1, base + Vector3(0, 0.22, 0), Color(0.96, 0.95, 0.92), 18)
	poly.cone(radius * 0.94, radius * 0.7, 0.14, base + Vector3(0, 0.32, 0), color, 18)
	poly.rock(Vector3(radius * 0.55, 0.16, radius * 0.55), base + Vector3(0, 0.46, 0), Color(1.0, 0.88, 0.45), 0.0, 12)
	poly.commit(world)


## Drehende Teile zur Bahnzeit t stellen.
func animate(index: int, t: float) -> void:
	if mill_hubs.has(index):
		mill_hubs[index].rotation.z = Course.mill_angle(t)
		if _mill_tops.has(index):
			var hidden := _mill_in_view(index)
			(_mill_tops[index] as Node3D).visible = not hidden
			(mill_hubs[index] as Node3D).visible = not hidden
	if doors.has(index):
		doors[index].rotation.y = Course.mill_angle(t)
	if sweepers.has(index):
		sweepers[index].rotation.y = -Course.sweeper_angle(Course.hole(index), t)
	if gates.has(index):
		gates[index].position.y = CastleLook.portcullis_lift(t)
	if firebars.has(index):
		var bars: Array = Course.hole(index)["firebars"]
		for k in bars.size():
			firebars[index][k].rotation.y = -Course.firebar_angle(bars[k], t)
	if stompers.has(index):
		var blocks: Array = Course.hole(index)["stompers"]
		for k in blocks.size():
			stompers[index][k].position.y = Course.stomper_height(blocks[k], t)


## Steht die Mühle zwischen Kamera und Ball? (Der Ball liegt etwa 4 m vor der Kamera in Blickrichtung.)
func _mill_in_view(index: int) -> bool:
	var camera := (_mill_tops[index] as Node3D).get_viewport().get_camera_3d()
	if camera == null:
		return false
	var mill: Dictionary = Course.hole(index)["mill"]
	var from := Vector2(camera.global_position.x, camera.global_position.z)
	var ahead := -camera.global_basis.z
	var way := Vector2(ahead.x, ahead.z).normalized()
	for k in 9:
		var p := from + way * (k * 0.45)
		if absf(p.x - float(mill["x"])) < 1.9 and p.y > float(mill["z"]) - 0.3 and p.y < float(mill["z"]) + 2.0:
			return true
	return false
