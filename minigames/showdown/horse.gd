extends Node3D
## Low-Poly-Pferd aus Quadern für die Showdown-Mutation „Zu Pferd“. Vorn ist -Z, die Hufe
## stehen bei y = 0, der Sattel ist 1,3 m hoch. Nur Optik; pose() bewegt es.

const BODY_HEIGHT := 1.0

var _body: Node3D
var _neck: Node3D
var _tail: Node3D
var _legs: Array = [] # [Oberschenkel, Unterschenkel, Versatz im Galopp]
var _blanket := _material(Color.WHITE)


func build(coat: Color, mane: Color) -> void:
	var fur := _material(coat)
	var dark := _material(mane)
	var light := _material(coat.lightened(0.25))
	var leather := _material(Color(0.34, 0.2, 0.11))
	var black := _material(Color(0.08, 0.07, 0.07))
	_body = _pivot(Vector3(0, BODY_HEIGHT, 0), self)
	_box(Vector3(0, 0, 0), Vector3(0.5, 0.52, 1.3), fur, _body)
	_box(Vector3(0, 0.02, -0.5), Vector3(0.54, 0.6, 0.44), fur, _body) # Brust
	_box(Vector3(0, 0.04, 0.5), Vector3(0.56, 0.58, 0.44), fur, _body) # Kruppe
	# Decke in Spielerfarbe, Sattel
	_box(Vector3(0, 0.27, 0.02), Vector3(0.58, 0.04, 0.72), _blanket, _body)
	for side in [-1, 1]:
		_box(Vector3(side * 0.285, 0.1, 0.02), Vector3(0.03, 0.36, 0.72), _blanket, _body)
	_box(Vector3(0, 0.31, 0.02), Vector3(0.42, 0.06, 0.5), leather, _body)
	_box(Vector3(0, 0.37, 0.27), Vector3(0.36, 0.14, 0.07), leather, _body)
	_box(Vector3(0, 0.37, -0.23), Vector3(0.12, 0.14, 0.07), leather, _body)
	# Hals, Mähne, Kopf
	_neck = _pivot(Vector3(0, 0.14, -0.6), _body)
	_box(Vector3(0, 0.32, 0), Vector3(0.24, 0.8, 0.36), fur, _neck)
	_box(Vector3(0, 0.38, 0.2), Vector3(0.1, 0.78, 0.12), dark, _neck)
	var head := _pivot(Vector3(0, 0.66, -0.02), _neck)
	head.rotation.x = 0.1
	_box(Vector3(0, 0.02, -0.16), Vector3(0.27, 0.3, 0.42), fur, head)
	_box(Vector3(0, -0.03, -0.46), Vector3(0.22, 0.22, 0.28), light, head)
	_box(Vector3(0, 0.2, -0.1), Vector3(0.1, 0.12, 0.26), dark, head)
	for side in [-1, 1]:
		_box(Vector3(side * 0.09, 0.25, 0.0), Vector3(0.07, 0.18, 0.07), fur, head) # Ohr
		_box(Vector3(side * 0.137, 0.07, -0.2), Vector3(0.02, 0.07, 0.07), black, head) # Auge
		_box(Vector3(side * 0.08, 0.02, -0.605), Vector3(0.04, 0.05, 0.02), black, head) # Nüster
	_box(Vector3(0, -0.02, -0.4), Vector3(0.26, 0.25, 0.04), leather, head) # Zaumzeug
	_tail = _pivot(Vector3(0, 0.2, 0.7), _body)
	_box(Vector3(0, -0.36, 0), Vector3(0.13, 0.76, 0.14), dark, _tail)
	# Beine: hinten stößt sich das Paar fast gleichzeitig ab, vorn einen halben Sprung später
	for leg: Array in [[-1, -0.5, 0.5], [1, -0.5, 0.64], [-1, 0.52, 0.0], [1, 0.52, 0.14]]:
		var upper := _pivot(Vector3(leg[0] * 0.18, -0.15, leg[1]), _body)
		_box(Vector3(0, -0.18, 0), Vector3(0.2, 0.5, 0.24), fur, upper)
		var lower := _pivot(Vector3(0, -0.4, 0), upper)
		_box(Vector3(0, -0.19, 0), Vector3(0.15, 0.4, 0.16), dark, lower)
		_box(Vector3(0, -0.4, -0.02), Vector3(0.19, 0.1, 0.21), black, lower) # Huf
		_legs.append([upper, lower, leg[2] * TAU])


func set_blanket(color: Color) -> void:
	_blanket.albedo_color = color


## phase = Schrittphase (rad), pace = 0 (steht) bis 1 (Galopp), bob = Auf und Ab (m)
func pose(phase: float, pace: float, bob: float) -> void:
	_body.position.y = BODY_HEIGHT + bob
	_body.rotation.x = 0.06 * sin(phase + 0.8) * pace
	_neck.rotation.x = -0.65 + 0.12 * sin(phase) * pace
	_tail.rotation.x = -0.35 - (0.45 + 0.12 * sin(phase)) * pace
	_tail.rotation.z = 0.15 * sin(phase * 0.5)
	for leg: Array in _legs:
		var p: float = phase + leg[2]
		(leg[0] as Node3D).rotation.x = 0.75 * sin(p) * pace
		(leg[1] as Node3D).rotation.x = -1.1 * maxf(0.0, sin(p + 1.9)) * pace


static func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	return mat


func _pivot(pos: Vector3, parent: Node3D) -> Node3D:
	var node := Node3D.new()
	node.position = pos
	parent.add_child(node)
	return node


func _box(pos: Vector3, size: Vector3, mat: Material, parent: Node3D) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
