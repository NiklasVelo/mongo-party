extends Node3D
## Läuferin des Pferderennens: Pferdemädchen mit Ohren und Schweif, eigene Figuren aus einfachen Formen.
## Nur Optik. Blick nach -Z, Füße bei y = 0, gut 1,8 m groß (mit Ohren 2,1 m). Alle Teile eines Gelenks mit
## demselben Material werden zu einem Mesh zusammengefasst.
##   var girl := RaceGirl.new(); add_child(girl); girl.build(0); girl.pose(phase, tempo, delta)

const Outline := preload("res://minigames/pferderennen/umriss.gdshader")

## hair/tip = Haare und Spitzen, top/trim/shorts/sock/shoe = Outfit, style = Frisur
const LOOKS: Array[Dictionary] = [
	{ "style": "zopf", "skin": Color(0.98, 0.8, 0.68), "hair": Color(0.86, 0.17, 0.2), "tip": Color(1.0, 0.55, 0.3),
		"eye": Color(0.2, 0.62, 0.35), "top": Color(0.13, 0.12, 0.16), "trim": Color(1.0, 0.62, 0.15),
		"shorts": Color(0.75, 0.13, 0.17), "sock": Color(0.13, 0.12, 0.16), "shoe": Color(1.0, 0.62, 0.15) },
	{ "style": "zwei_zoepfe", "skin": Color(0.72, 0.47, 0.33), "hair": Color(0.16, 0.55, 0.9), "tip": Color(0.6, 0.93, 1.0),
		"eye": Color(0.95, 0.6, 0.12), "top": Color(0.96, 0.95, 0.9), "trim": Color(0.98, 0.42, 0.35),
		"shorts": Color(0.1, 0.25, 0.5), "sock": Color(0.96, 0.95, 0.9), "shoe": Color(0.98, 0.42, 0.35) },
	{ "style": "igel", "skin": Color(1.0, 0.86, 0.74), "hair": Color(0.99, 0.8, 0.18), "tip": Color(1.0, 0.97, 0.7),
		"eye": Color(0.15, 0.4, 0.85), "top": Color(0.17, 0.2, 0.42), "trim": Color(0.99, 0.85, 0.2),
		"shorts": Color(0.93, 0.93, 0.96), "sock": Color(0.99, 0.85, 0.2), "shoe": Color(0.17, 0.2, 0.42) },
	{ "style": "locken", "skin": Color(0.47, 0.3, 0.22), "hair": Color(0.7, 0.45, 0.93), "tip": Color(0.95, 0.75, 1.0),
		"eye": Color(0.1, 0.7, 0.7), "top": Color(0.08, 0.5, 0.5), "trim": Color(0.96, 0.9, 0.78),
		"shorts": Color(0.3, 0.16, 0.42), "sock": Color(0.96, 0.9, 0.78), "shoe": Color(0.08, 0.5, 0.5) },
	{ "style": "knoten", "skin": Color(0.95, 0.77, 0.6), "hair": Color(0.25, 0.8, 0.52), "tip": Color(0.8, 1.0, 0.72),
		"eye": Color(0.75, 0.25, 0.5), "top": Color(0.98, 0.6, 0.72), "trim": Color(1.0, 1.0, 0.97),
		"shorts": Color(0.4, 0.23, 0.17), "sock": Color(1.0, 1.0, 0.97), "shoe": Color(0.4, 0.23, 0.17) },
]
const HIP := 0.88

static var _materials: Dictionary = {}
static var _outline: ShaderMaterial

var _look: Dictionary
var _body: Node3D
var _head: Node3D
var _arms: Array = [] # [Oberarm, Unterarm]
var _legs: Array = [] # [Oberschenkel, Unterschenkel, Fuß]
var _ears: Array[Node3D] = []
var _tail: Array[Node3D] = []
var _locks: Array = [] # wehende Haare: [Gelenk, Grundneigung, Versatz]
var _batches: Dictionary = {}
var _time := 0.0


func build(index: int) -> void:
	_look = LOOKS[index]
	_time = index * 1.7
	_body = _pivot(self, Vector3(0, HIP, 0))
	_build_body(index)
	_head = _pivot(_body, Vector3(0, 0.66, 0))
	_build_head()
	_build_hair()
	_build_tail()
	_commit()
	pose(0.0, 0.0, 0.0)


## phase = Schrittphase (rad), pace = 0 (steht) bis 1 (Sprint)
func pose(phase: float, pace: float, delta: float, cheer := false) -> void:
	_time += delta
	var breath := sin(_time * 2.4) * (1.0 - pace)
	_body.position.y = HIP + absf(sin(phase)) * 0.13 * pace - 0.05 * pace + breath * 0.008
	_body.rotation = Vector3(-0.36 * pace, sin(phase) * 0.14 * pace, 0.0)
	_head.rotation = Vector3(0.28 * pace + breath * 0.02, -sin(phase) * 0.1 * pace, sin(_time * 1.1) * 0.04 * (1.0 - pace))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var p := phase + (0.0 if i == 0 else PI)
		var leg: Array = _legs[i]
		leg[0].rotation.x = (0.3 + 0.95 * sin(p)) * pace
		leg[1].rotation.x = -(0.25 + 1.45 * maxf(0.0, cos(p))) * pace
		leg[2].rotation.x = -0.35 * maxf(0.0, -sin(p)) * pace
		var arm: Array = _arms[i]
		if cheer:
			arm[0].rotation = Vector3(0.0, 0.0, side * (2.65 + 0.18 * sin(_time * 9.0 + i)))
			arm[1].rotation.x = 0.25
		else:
			arm[0].rotation = Vector3(-0.95 * sin(p) * pace, 0.0, side * (0.14 + 0.1 * pace))
			arm[1].rotation.x = 0.15 + 1.35 * pace
		_ears[i].rotation = Vector3(0.5 * pace + 0.06 * sin(_time * 3.0 + i), 0.0, -side * (0.2 + 0.05 * sin(_time * 1.7 + i * 2.0)))
	if cheer:
		_body.position.y += absf(sin(_time * 7.0)) * 0.12
	for i in _tail.size():
		var wave := sin(_time * (2.0 + 7.0 * pace) - i * 0.8)
		if i == 0:
			_tail[i].rotation = Vector3(-0.5 - 0.8 * pace + 0.05 * wave, 0.0, 0.16 * wave)
		else:
			_tail[i].rotation = Vector3(0.12 + 0.06 * wave * pace, 0.0, (0.1 + 0.06 * pace) * wave)
	for lock: Array in _locks:
		var sway := sin(_time * (1.8 + 8.0 * pace) + lock[2])
		(lock[0] as Node3D).rotation.x = -lock[1] - 0.95 * pace + sway * (0.03 + 0.08 * pace)


# --- Aufbau ---------------------------------------------------------------------------

func _build_body(index: int) -> void:
	var skin := _mat(_look["skin"])
	var top := _mat(_look["top"])
	var trim := _mat(_look["trim"])
	var shorts := _mat(_look["shorts"])
	_ball(_body, Vector3(0, 0.02, 0), Vector3(0.17, 0.13, 0.135), shorts)
	_tube(_body, Vector3(0, 0.06, 0), Vector3(0, 0.36, 0), 0.135, 0.165, top)
	_ball(_body, Vector3(0, 0.36, 0), Vector3(0.175, 0.12, 0.13), top)
	_tube(_body, Vector3(0, 0.075, 0), Vector3(0, 0.12, 0), 0.146, 0.146, trim)
	_tube(_body, Vector3(0, 0.44, 0), Vector3(0, 0.49, 0), 0.085, 0.07, trim) # Kragen
	_tube(_body, Vector3(0, 0.44, 0), Vector3(0, 0.56, 0), 0.05, 0.05, skin)
	# Startnummer vorn und hinten
	for z: float in [-1.0, 1.0]:
		_box(_body, Vector3(0, 0.29, z * 0.155), Vector3(0.2, 0.16, 0.02), _mat(Color(0.98, 0.98, 0.96), false))
		var number := Label3D.new()
		number.text = str(index + 1)
		number.font_size = 64
		number.pixel_size = 0.0021
		number.outline_size = 0
		number.modulate = Color(0.1, 0.1, 0.14)
		number.position = Vector3(0, 0.29, z * 0.168)
		number.rotation.y = PI if z < 0.0 else 0.0
		_body.add_child(number)
	for side: float in [-1.0, 1.0]:
		var arm := _pivot(_body, Vector3(side * 0.185, 0.4, 0))
		_ball(arm, Vector3.ZERO, Vector3(0.07, 0.075, 0.07), top)
		_tube(arm, Vector3.ZERO, Vector3(0, -0.1, 0), 0.066, 0.07, top)
		_tube(arm, Vector3(0, -0.1, 0), Vector3(0, -0.12, 0), 0.073, 0.073, trim)
		_tube(arm, Vector3(0, -0.1, 0), Vector3(0, -0.25, 0), 0.045, 0.04, skin)
		var fore := _pivot(arm, Vector3(0, -0.25, 0))
		_ball(fore, Vector3.ZERO, Vector3.ONE * 0.042, skin)
		_tube(fore, Vector3.ZERO, Vector3(0, -0.2, 0), 0.04, 0.033, skin)
		_tube(fore, Vector3(0, -0.15, 0), Vector3(0, -0.2, 0), 0.043, 0.043, trim) # Schweißband
		_ball(fore, Vector3(0, -0.25, 0), Vector3(0.042, 0.055, 0.045), skin)
		_arms.append([arm, fore])
		var thigh := _pivot(self, Vector3(side * 0.09, HIP, 0))
		_tube(thigh, Vector3(0, 0.03, 0), Vector3(0, -0.17, 0), 0.098, 0.1, shorts)
		_tube(thigh, Vector3(0, -0.15, 0), Vector3(0, -0.175, 0), 0.104, 0.104, trim)
		_tube(thigh, Vector3(0, -0.12, 0), Vector3(0, -0.4, 0), 0.08, 0.06, skin)
		var shin := _pivot(thigh, Vector3(0, -0.4, 0))
		var sock := _mat(_look["sock"])
		_ball(shin, Vector3.ZERO, Vector3.ONE * 0.061, skin)
		_tube(shin, Vector3.ZERO, Vector3(0, -0.12, 0), 0.058, 0.06, skin)
		_tube(shin, Vector3(0, -0.1, 0), Vector3(0, -0.4, 0), 0.064, 0.046, sock)
		_tube(shin, Vector3(0, -0.1, 0), Vector3(0, -0.13, 0), 0.068, 0.068, trim)
		var foot := _pivot(shin, Vector3(0, -0.4, 0))
		var shoe := _mat(_look["shoe"])
		_ball(foot, Vector3(0, -0.02, 0.0), Vector3(0.062, 0.06, 0.075), shoe)
		_ball(foot, Vector3(0, -0.035, -0.08), Vector3(0.06, 0.045, 0.1), shoe)
		_box(foot, Vector3(0, -0.068, -0.05), Vector3(0.115, 0.03, 0.25), _mat(Color(0.97, 0.97, 0.97)))
		_legs.append([thigh, shin, foot])


func _build_head() -> void:
	var skin := _mat(_look["skin"])
	var ink := _mat(Color(0.12, 0.08, 0.12), false)
	var white := _mat(Color(1, 1, 1), false)
	var iris := _mat(_look["eye"], false)
	var iris_light := _mat((_look["eye"] as Color).lightened(0.45), false)
	_ball(_head, Vector3(0, 0.12, 0), Vector3(0.27, 0.26, 0.26), skin)
	_ball(_head, Vector3(0, -0.02, -0.05), Vector3(0.17, 0.12, 0.17), skin) # Kinn
	for side: float in [-1.0, 1.0]:
		# Große Augen in flachen Schichten: Lidstrich, Weiß, Iris, Pupille, Glanz
		var eye := _pivot(_head, Vector3(side * 0.112, 0.095, -0.232))
		eye.rotation.y = -side * 0.42
		_ball(eye, Vector3(0, 0.012, 0.004), Vector3(0.066, 0.079, 0.012), ink)
		_ball(eye, Vector3(0, 0, 0), Vector3(0.058, 0.07, 0.014), white)
		_ball(eye, Vector3(0, -0.002, -0.006), Vector3(0.042, 0.06, 0.012), iris)
		_ball(eye, Vector3(0, -0.028, -0.011), Vector3(0.03, 0.026, 0.009), iris_light)
		_ball(eye, Vector3(0, 0.004, -0.012), Vector3(0.02, 0.032, 0.009), ink)
		_ball(eye, Vector3(-0.016, 0.028, -0.017), Vector3(0.014, 0.017, 0.006), white)
		var brow := _pivot(_head, Vector3(side * 0.115, 0.205, -0.225))
		brow.rotation = Vector3(0.3, -side * 0.42, -side * 0.1)
		_box(brow, Vector3.ZERO, Vector3(0.085, 0.014, 0.02), _mat((_look["hair"] as Color).darkened(0.45), false))
		_ball(_head, Vector3(side * 0.165, 0.005, -0.185), Vector3(0.036, 0.018, 0.012),
				_mat((_look["skin"] as Color).lerp(Color(1.0, 0.35, 0.35), 0.4), false))
	_ball(_head, Vector3(0, 0.035, -0.262), Vector3(0.012, 0.01, 0.014), _mat((_look["skin"] as Color).darkened(0.12), false))
	var mouth := _mat(Color(0.62, 0.15, 0.2), false)
	_ball(_head, Vector3(0, -0.038, -0.214), Vector3(0.03, 0.014, 0.012), mouth)
	for side: float in [-1.0, 1.0]:
		_ball(_head, Vector3(side * 0.032, -0.03, -0.211), Vector3(0.012, 0.008, 0.01), mouth)
	# Pferdeohren
	for side: float in [-1.0, 1.0]:
		var ear := _pivot(_head, Vector3(side * 0.14, 0.33, 0.02))
		_ball(ear, Vector3(0, 0.11, 0), Vector3(0.058, 0.15, 0.04), _mat(_look["hair"]))
		_ball(ear, Vector3(0, 0.1, -0.018), Vector3(0.034, 0.11, 0.03), _mat(Color(1.0, 0.75, 0.74)))
		_ball(ear, Vector3(0, 0.235, 0), Vector3(0.022, 0.045, 0.02), _mat(_look["tip"]))
		_ears.append(ear)


func _build_hair() -> void:
	var hair := _mat(_look["hair"])
	var tip := _mat(_look["tip"])
	var trim := _mat(_look["trim"])
	_ball(_head, Vector3(0, 0.17, 0.065), Vector3(0.3, 0.285, 0.275), hair)
	match _look["style"]:
		"zopf": # hoher Pferdeschwanz, schräger Pony
			_bangs([[-0.2, 0.17, -0.35], [-0.09, 0.15, -0.3], [0.03, 0.13, -0.25], [0.14, 0.14, -0.2], [0.22, 0.2, 0.1]], hair)
			_tube(_head, Vector3(0, 0.33, 0.26), Vector3(0, 0.36, 0.32), 0.07, 0.07, trim)
			_lock(Vector3(0, 0.36, 0.33), 0.62, 0.115, 0.35, hair, tip)
		"zwei_zoepfe": # zwei Zöpfe mit Schleifen, gerader Pony
			_bangs([[-0.2, 0.13, -0.05], [-0.1, 0.12, 0.0], [0.0, 0.12, 0.0], [0.1, 0.12, 0.0], [0.2, 0.13, 0.05]], hair)
			for side: float in [-1.0, 1.0]:
				_ball(_head, Vector3(side * 0.28, 0.24, 0.12), Vector3(0.05, 0.07, 0.07), trim)
				for up: float in [-1.0, 1.0]:
					_ball(_head, Vector3(side * 0.32, 0.24 + up * 0.075, 0.12), Vector3(0.03, 0.06, 0.05), trim)
				_lock(Vector3(side * 0.32, 0.22, 0.13), 0.58, 0.085, 0.15, hair, tip)
		"igel": # kurz und wild, Stirnband
			_bangs([[-0.21, 0.13, -0.5], [-0.12, 0.14, 0.35], [-0.01, 0.15, -0.3], [0.1, 0.13, 0.4], [0.2, 0.14, 0.5]], hair)
			for i in 9:
				var a := PI * (i / 8.0) - PI / 2.0
				var out := Vector3(sin(a), 0.1 + 0.25 * (i % 2), cos(a))
				_spike(_head, Vector3(0, 0.13 - 0.05 * (i % 2), 0.07) + out * 0.22, out, 0.24, 0.085, hair if i % 3 else tip)
			for side: float in [-1.0, 1.0]:
				_spike(_head, Vector3(side * 0.05, 0.4, 0.1), Vector3(side * 0.4, 0.7, 0.6), 0.2, 0.07, hair)
			_band(trim)
		"locken": # lange, wehende Locken mit Haarreif
			_bangs([[-0.21, 0.19, 0.25], [-0.11, 0.13, 0.3], [0.1, 0.13, -0.3], [0.21, 0.19, -0.25]], hair)
			for i in 5:
				var a := (i - 2) * 0.55
				_lock(Vector3(sin(a) * 0.24, 0.1, 0.09 + cos(a) * 0.17), 0.6 - absf(i - 2) * 0.05, 0.1, 0.08, hair, tip)
			_band(trim)
		"knoten": # zwei Haarknoten hinter den Ohren, dicker Zopf im Nacken, Blume
			_bangs([[-0.2, 0.18, 0.12], [-0.08, 0.12, 0.35], [0.03, 0.13, 0.3], [0.13, 0.14, 0.25], [0.22, 0.17, 0.15]], hair)
			for side: float in [-1.0, 1.0]:
				_ball(_head, Vector3(side * 0.2, 0.37, 0.19), Vector3.ONE * 0.105, hair)
				_ball(_head, Vector3(side * 0.225, 0.41, 0.2), Vector3.ONE * 0.075, tip)
			_lock(Vector3(0, 0.0, 0.3), 0.5, 0.075, 0.1, hair, tip)
			for i in 5:
				var a := TAU * i / 5.0
				_ball(_head, Vector3(0.265 + 0.012, 0.23 + cos(a) * 0.045, 0.0 + sin(a) * 0.045), Vector3(0.018, 0.034, 0.034), trim)
			_ball(_head, Vector3(0.285, 0.23, 0.0), Vector3.ONE * 0.026, _mat(Color(1.0, 0.8, 0.2)))


## Ponysträhnen: [x, Länge, Neigung]
func _bangs(strands: Array, material: Material) -> void:
	for strand: Array in strands:
		var x: float = strand[0]
		var node := _pivot(_head, Vector3(x, 0.31, -0.17 + absf(x) * 0.42))
		node.rotation = Vector3(0.22, -x * 1.7, strand[2])
		_ball(node, Vector3(0, -strand[1] * 0.42, 0), Vector3(0.068, strand[1] * 0.75, 0.036), material)


## Haarreif oder Stirnband rund um den Kopf.
func _band(material: Material) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 0.285
	ring.outer_radius = 0.325
	ring.rings = 24
	ring.ring_segments = 6
	_add(_head, ring, Transform3D(Basis.from_euler(Vector3(0.5, 0, 0)), Vector3(0, 0.23, 0.06)), material)


## Wehende Strähne, die am Punkt hängt und zur Spitze hin schmaler und heller wird.
func _lock(at: Vector3, length: float, radius: float, tilt: float, hair: Material, tip: Material) -> void:
	var node := _pivot(_head, at)
	for i in 6:
		var t := i / 5.0
		var width := radius * (0.75 + 0.6 * sin(t * PI * 0.75)) * (1.0 - 0.6 * t * t)
		_ball(node, Vector3(sin(t * 5.0) * 0.02, -length * t, sin(t * 3.0) * 0.05), Vector3(width, length * 0.15, width * 0.85),
				tip if i >= 4 else hair)
	_locks.append([node, tilt, at.x * 6.0 + _locks.size()])


func _build_tail() -> void:
	var parent := _pivot(_body, Vector3(0, 0.07, 0.12))
	_ball(parent, Vector3.ZERO, Vector3.ONE * 0.045, _mat(_look["trim"]))
	for i in 5:
		_tail.append(parent)
		var t := i / 4.0
		var width := 0.05 + 0.055 * sin(t * PI * 0.8)
		_ball(parent, Vector3(0, -0.075, 0), Vector3(width, 0.115, width), _mat(_look["tip"] if i == 4 else _look["hair"]))
		if i < 4:
			parent = _pivot(parent, Vector3(0, -0.135, 0))


# --- Bausteine ------------------------------------------------------------------------

static func _mat(color: Color, outlined := true) -> StandardMaterial3D:
	var key := "%s|%s" % [color.to_html(), outlined]
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.75
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		if outlined:
			if _outline == null:
				_outline = ShaderMaterial.new()
				_outline.shader = Outline
			mat.next_pass = _outline
		_materials[key] = mat
	return _materials[key]


func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	parent.add_child(node)
	return node


func _ball(parent: Node3D, at: Vector3, radii: Vector3, material: Material) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	_add(parent, mesh, Transform3D(Basis.from_scale(radii), at), material)


func _box(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add(parent, mesh, Transform3D(Basis.IDENTITY, at), material)


## Rohr von a nach b mit eigenem Radius an beiden Enden.
func _tube(parent: Node3D, a: Vector3, b: Vector3, radius_a: float, radius_b: float, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius_a
	mesh.top_radius = radius_b
	mesh.height = a.distance_to(b)
	mesh.radial_segments = 14
	mesh.rings = 1
	_add(parent, mesh, Transform3D(_basis_along(b - a), (a + b) / 2.0), material)


func _spike(parent: Node3D, at: Vector3, direction: Vector3, length: float, radius: float, material: Material) -> void:
	_tube(parent, at, at + direction.normalized() * length, radius, 0.0, material)


static func _basis_along(direction: Vector3) -> Basis:
	var up := direction.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	return Basis(side, up, side.cross(up))


func _add(parent: Node3D, mesh: Mesh, at: Transform3D, material: Material) -> void:
	if not _batches.has(parent):
		_batches[parent] = {}
	var tools: Dictionary = _batches[parent]
	if not tools.has(material):
		tools[material] = SurfaceTool.new()
		tools[material].begin(Mesh.PRIMITIVE_TRIANGLES)
	(tools[material] as SurfaceTool).append_from(mesh, 0, at)


func _commit() -> void:
	for parent: Node3D in _batches:
		for material: Material in _batches[parent]:
			var node := MeshInstance3D.new()
			node.set_meta("glatt", true) # keine Struktur auf Haut und Haaren
			node.mesh = (_batches[parent][material] as SurfaceTool).commit()
			node.material_override = material
			parent.add_child(node)
	_batches.clear()
