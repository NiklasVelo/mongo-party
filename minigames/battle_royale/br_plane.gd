extends Node3D
## Propellerflugzeug der 1930er: dreimotoriges Transportflugzeug aus einfachen Formen.
## Vorne ist -Z. Die Spieler sitzen auf den Tragflächen (SEATS). Propeller-Scheibe und
## Motorgeräusch kommen aus dem Flieger.

const PropellerShader := preload("res://minigames/flieger/propeller.gdshader")

## Sitzplätze (Füße der Figur), je sechs links und rechts.
const SEATS: Array[Vector3] = [
	Vector3(-2.6, 0.45, -0.4), Vector3(2.6, 0.45, -0.4), Vector3(-5.4, 0.55, -0.3), Vector3(5.4, 0.55, -0.3),
	Vector3(-7.0, 0.6, -0.2), Vector3(7.0, 0.6, -0.2), Vector3(-8.6, 0.65, -0.1), Vector3(8.6, 0.65, -0.1),
	Vector3(-4.0, 0.5, -0.35), Vector3(4.0, 0.5, -0.35), Vector3(-10.2, 0.7, 0.0), Vector3(10.2, 0.7, 0.0),
]

const BODY := Color(0.66, 0.68, 0.7)
const DARK := Color(0.18, 0.19, 0.21)
const TRIM := Color(0.62, 0.2, 0.16)
const GLASS := Color(0.35, 0.5, 0.6)

var _props: Array[ShaderMaterial] = []
var _phase := 0.0


func build() -> void:
	# Rumpf mit Wellblech-Rippen
	_box(Vector3(2.4, 2.5, 11.0), Vector3(0, 0, 0.5), BODY)
	for i in 9:
		_box(Vector3(2.48, 2.58, 0.12), Vector3(0, 0, -4.4 + i * 1.2), BODY.darkened(0.12))
	_box(Vector3(1.7, 1.8, 3.6), Vector3(0, 0.25, 7.4), BODY)
	_box(Vector3(2.0, 2.0, 1.2), Vector3(0, -0.1, -5.5), BODY.darkened(0.1))
	_box(Vector3(2.1, 0.8, 1.3), Vector3(0, 1.4, -4.2), GLASS) # Kanzel
	for i in 6:
		for s: float in [-1.0, 1.0]:
			_box(Vector3(0.06, 0.6, 0.7), Vector3(s * 1.23, 0.4, -2.6 + i * 1.4), GLASS)
	# Streifen und Tragflächen
	_box(Vector3(2.5, 0.25, 11.02), Vector3(0, -0.55, 0.5), TRIM)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(9.0, 0.35, 3.2), Vector3(s * 5.6, 0.0, -1.0), BODY.lightened(0.1), Vector3(0, s * -0.06, s * 0.04))
		_box(Vector3(2.2, 0.3, 2.3), Vector3(s * 10.8, 0.3, -0.6), TRIM, Vector3(0, s * -0.06, s * 0.04))
		_engine(Vector3(s * 4.0, -0.1, -2.6))
		# Fahrwerk
		_box(Vector3(0.15, 1.5, 0.15), Vector3(s * 2.2, -1.2, -1.6), DARK)
		_cylinder(0.55, 0.35, Vector3(s * 2.2, -1.9, -1.6), DARK, Vector3(0, 0, PI / 2.0))
	_engine(Vector3(0, -0.1, -6.2))
	# Leitwerk
	_box(Vector3(7.0, 0.2, 1.8), Vector3(0, 0.8, 8.5), BODY.lightened(0.1))
	_box(Vector3(0.2, 2.8, 2.0), Vector3(0, 2.0, 8.6), TRIM)
	Sfx.attach_loop("propeller", self, -6.0, 25.0)


func _process(delta: float) -> void:
	_phase = fmod(_phase + delta * 45.0, TAU * 100.0)
	for mat in _props:
		mat.set_shader_parameter("phase", _phase)


func _engine(pos: Vector3) -> void:
	_cylinder(0.75, 1.5, pos, DARK, Vector3(PI / 2.0, 0, 0))
	var disc := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(3.0, 3.0)
	disc.mesh = quad
	disc.position = pos + Vector3(0, 0, -0.85)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = PropellerShader
	mat.set_shader_parameter("blur", 0.9)
	disc.material_override = mat
	_props.append(mat)
	add_child(disc)


func _box(size: Vector3, pos: Vector3, color: Color, rot := Vector3.ZERO) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_mesh(mesh, pos, color, rot)


func _cylinder(radius: float, length: float, pos: Vector3, color: Color, rot: Vector3) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 10
	mesh.rings = 1
	_mesh(mesh, pos, color, rot)


func _mesh(mesh: Mesh, pos: Vector3, color: Color, rot: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	mi.material_override = mat
	add_child(mi)
