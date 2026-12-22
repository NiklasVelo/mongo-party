extends Node3D
## Theater um die Lampenwand: Samtvorhang, Dielenbühne, Scheinwerfer, Lichterrahmen und Publikum. Nur Optik.
## set_mood() färbt die Scheinwerfer, blink() lässt das Rahmenlicht aufblitzen.

const Velvet := preload("res://minigames/lampenfieber/samt.gdshader")
const Beam := preload("res://minigames/lampenfieber/lichtkegel.gdshader")
const WARM := Color(1.0, 0.82, 0.5)
const FRAME := 2.78 # halbe Kantenlänge des Lichterrahmens

var _bulbs: Array[StandardMaterial3D] = []
var _beams: Array = [] # [Gelenk, Material, Grundneigung]
var _heads: Array[Node3D] = []
var _color := WARM
var _goal := WARM
var _flash := 0.0
var _cheer := 0.0
var _time := 0.0


func build(wall: Node3D) -> void:
	_curtain(Vector3(0, 5.2, -4.2), Vector2(26, 11.5), 70.0, Color(0.5, 0.04, 0.12))
	for side: float in [-1.0, 1.0]:
		_curtain(Vector3(side * 8.6, 5.2, -1.6), Vector2(4.6, 11.5), 22.0, Color(0.68, 0.06, 0.14))
	_curtain(Vector3(0, 9.35, -0.9), Vector2(26, 2.6), 90.0, Color(0.68, 0.06, 0.14))
	# Bühne aus Dielen mit Goldkante
	for i in 30:
		var shade := 0.85 + 0.15 * ((i * 7) % 3) / 2.0
		_box(self, Vector3(0.78, 0.1, 9.0), Vector3(-11.6 + i * 0.8, -0.04, 0.3),
				SurfaceMaterial.make(Color(0.5, 0.3, 0.17) * shade, SurfaceMaterial.Kind.WOOD))
	_box(self, Vector3(24.0, 0.22, 0.2), Vector3(0, -0.05, 4.85), SurfaceMaterial.make(Color(0.85, 0.6, 0.2), SurfaceMaterial.Kind.PLASTER))
	# Rahmen mit Glühbirnen um die Lampenwand
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.88, 0.62, 0.2)
	gold.metallic = 0.5
	gold.roughness = 0.35
	for side: float in [-1.0, 1.0]:
		_box(wall, Vector3(0.42, FRAME * 2.0 + 0.42, 0.5), Vector3(side * FRAME, 3.0, 0.04), gold)
		_box(wall, Vector3(FRAME * 2.0 + 0.42, 0.42, 0.5), Vector3(0, 3.0 + side * FRAME, 0.04), gold)
	var per_side := 10
	for i in per_side * 4:
		var t := float(i % per_side) / per_side * 2.0 - 1.0
		var at := Vector2.ZERO
		match i / per_side:
			0: at = Vector2(t, 1)
			1: at = Vector2(1, -t)
			2: at = Vector2(-t, -1)
			3: at = Vector2(-1, t)
		var glass := StandardMaterial3D.new()
		glass.emission_enabled = true
		glass.albedo_color = WARM
		_ball(wall, Vector3(at.x * FRAME, 3.0 + at.y * FRAME, 0.32), 0.11, glass)
		_bulbs.append(glass)
	# Scheinwerfer von oben
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.1, 0.1, 0.12)
	_box(self, Vector3(20.0, 0.14, 0.14), Vector3(0, 7.75, 1.2), black)
	for i in 4:
		var x := -6.3 + i * 4.2
		var lamp := Node3D.new()
		lamp.position = Vector3(x, 7.6, 1.2)
		add_child(lamp)
		var tilt := -x * 0.075
		var can := CylinderMesh.new()
		can.top_radius = 0.2
		can.bottom_radius = 0.32
		can.height = 0.6
		_put(lamp, can, Vector3.ZERO, black)
		var cone := CylinderMesh.new()
		cone.top_radius = 0.25
		cone.bottom_radius = 1.7
		cone.height = 7.8
		cone.cap_top = false
		cone.cap_bottom = false
		cone.radial_segments = 24
		var light := ShaderMaterial.new()
		light.shader = Beam
		_put(lamp, cone, Vector3(0, -4.0, 0), light)
		_beams.append([lamp, light, tilt])
	# Publikum als dunkle Reihe am unteren Bildrand
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.07, 0.04, 0.1)
	for i in 19:
		var person := Node3D.new()
		person.position = Vector3(-6.2 + i * 0.7 + rng.randf_range(-0.08, 0.08), 0.72 + rng.randf_range(0.0, 0.16), 6.3 + (i % 2) * 0.35)
		add_child(person)
		_box(person, Vector3(0.42, 0.4, 0.38), Vector3(0, 0.86, 0), dark)
		_box(person, Vector3(0.58, 0.8, 0.36), Vector3(0, 0.25, 0), dark)
		person.set_meta("home", person.position.y)
		_heads.append(person)


## Stimmung der Scheinwerfer: Farbe, und ob das Publikum jubelt.
func set_mood(color: Color, cheer := false) -> void:
	_goal = color
	_cheer = 1.6 if cheer else 0.0


func blink() -> void:
	_flash = 1.0


func _process(delta: float) -> void:
	_time += delta
	_flash = maxf(0.0, _flash - delta * 3.0)
	_cheer = maxf(0.0, _cheer - delta)
	_color = _color.lerp(_goal, 1.0 - exp(-5.0 * delta))
	for i in _bulbs.size():
		var on := 1.0 if (i + int(_time * 6.0)) % 4 == 0 else 0.25
		_bulbs[i].emission = _color
		_bulbs[i].emission_energy_multiplier = on * 1.5 + _flash * 1.6
	for i in _beams.size():
		(_beams[i][0] as Node3D).rotation.z = _beams[i][2] + sin(_time * 0.6 + i * 1.6) * 0.07
		(_beams[i][1] as ShaderMaterial).set_shader_parameter(&"tint", _color)
		(_beams[i][1] as ShaderMaterial).set_shader_parameter(&"power", 0.2 + 0.12 * _flash)
	for i in _heads.size():
		_heads[i].position.y = float(_heads[i].get_meta("home")) + absf(sin(_time * 8.0 + i * 1.9)) * 0.25 * minf(_cheer, 1.0)


func _curtain(at: Vector3, size: Vector2, folds: float, velvet: Color) -> void:
	var plane := QuadMesh.new()
	plane.size = size
	plane.subdivide_width = int(folds * 2.0)
	var material := ShaderMaterial.new()
	material.shader = Velvet
	material.set_shader_parameter(&"folds", folds)
	material.set_shader_parameter(&"velvet", velvet)
	_put(self, plane, at, material)


func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_put(parent, mesh, at, material)


func _ball(parent: Node3D, at: Vector3, radius: float, material: Material) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	_put(parent, mesh, at, material)


func _put(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
