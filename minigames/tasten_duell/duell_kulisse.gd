extends Node3D
## Kulisse des Tasten-Duells: Hintergrund, der mit der Höhe wechselt, Dachterrasse, Höhenmarken, Ballons. Nur Optik.

const Backdrop := preload("res://minigames/tasten_duell/hoehe.gdshader")
const MARK_STEP := 5
const BALLOON_COLORS: Array[Color] = [Color(0.95, 0.35, 0.35), Color(0.3, 0.7, 0.95), Color(0.98, 0.8, 0.25), Color(0.6, 0.45, 0.95)]

var _camera: Camera3D
var _wall: MeshInstance3D
var _balloons: Array[Node3D] = []
var _time := 0.0


## width = Breite der Säulenreihe, top = so hoch reichen die Marken
func build(camera: Camera3D, width: float, top: float) -> void:
	_camera = camera
	if NetworkManager.is_dedicated_server():
		return
	var plane := QuadMesh.new()
	plane.size = Vector2(230, 200)
	_wall = MeshInstance3D.new()
	_wall.mesh = plane
	var material := ShaderMaterial.new()
	material.shader = Backdrop
	_wall.material_override = material
	_wall.position.z = -45.0
	add_child(_wall)
	# Dachterrasse mit Geländer und Lichterkette
	var deck := SurfaceMaterial.make(Color(0.36, 0.27, 0.42), SurfaceMaterial.Kind.STONE)
	var rail := SurfaceMaterial.make(Color(0.2, 0.14, 0.28), SurfaceMaterial.Kind.PLASTER)
	var half := width / 2.0 + 3.5
	_box(Vector3(half * 2.0, 12.0, 8.0), Vector3(0, -6.02, 0), deck)
	_box(Vector3(half * 2.0, 0.12, 0.16), Vector3(0, 1.1, -3.8), rail)
	var bulb := _glow(Color(2.2, 1.6, 0.7))
	var count := int(half * 2.0 / 1.2)
	for i in count + 1:
		var x := -half + i * half * 2.0 / count
		_box(Vector3(0.1, 1.1, 0.1), Vector3(x, 0.55, -3.8), rail)
		_ball(Vector3(x, 1.3 + 0.12 * (i % 2), -3.8), 0.09, bulb)
	# Höhenmarken links und rechts
	var line := _glow(Color(1.1, 0.95, 1.5))
	for meters in range(MARK_STEP, int(top) + MARK_STEP, MARK_STEP):
		for side: float in [-1.0, 1.0]:
			var x := side * (width / 2.0 + 1.9)
			_box(Vector3(1.1, 0.05, 0.05), Vector3(x, meters, -1.0), line)
			var label := Label3D.new()
			label.text = "%d m" % meters
			label.font = PartyTheme.TitleFont
			label.font_size = 64
			label.pixel_size = 0.0075
			label.outline_size = 16
			label.outline_modulate = PartyTheme.INK
			label.modulate = PartyTheme.GOLD if meters % 10 == 0 else Color(0.85, 0.8, 1.0)
			label.position = Vector3(x, meters + 0.4, -1.0)
			add_child(label)
	for i in 7:
		var balloon := _make_balloon(BALLOON_COLORS[i % BALLOON_COLORS.size()])
		balloon.position = Vector3((-1.0 if i % 2 else 1.0) * (9.0 + i * 1.7), 5.0 + i * 4.5, -14.0 - (i % 3) * 5.0)
		balloon.set_meta("home", balloon.position)
		_balloons.append(balloon)


func _process(delta: float) -> void:
	_time += delta
	if _wall == null:
		return
	_wall.position.x = _camera.position.x
	_wall.position.y = _camera.position.y
	for i in _balloons.size():
		var home: Vector3 = _balloons[i].get_meta("home")
		_balloons[i].position = home + Vector3(sin(_time * 0.2 + i) * 1.6, sin(_time * 0.5 + i * 2.0) * 0.5, 0)


func _make_balloon(color: Color) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var skin := SurfaceMaterial.make(color, SurfaceMaterial.Kind.PLASTER)
	var stripe := SurfaceMaterial.make(Color(0.97, 0.95, 0.9), SurfaceMaterial.Kind.PLASTER)
	var hull := _ball(Vector3.ZERO, 1.7, skin, root)
	hull.scale.y = 1.12
	var belt := _ball(Vector3.ZERO, 1.73, stripe, root)
	belt.scale.y = 0.24
	var cone := CylinderMesh.new()
	cone.top_radius = 1.25
	cone.bottom_radius = 0.35
	cone.height = 1.2
	cone.radial_segments = 14
	var skirt := MeshInstance3D.new()
	skirt.mesh = cone
	skirt.material_override = skin
	skirt.position.y = -1.75
	root.add_child(skirt)
	_box(Vector3(0.7, 0.5, 0.7), Vector3(0, -3.1, 0), SurfaceMaterial.make(Color(0.5, 0.33, 0.2), SurfaceMaterial.Kind.WOOD), root)
	for x: float in [-0.3, 0.3]:
		_box(Vector3(0.04, 0.6, 0.04), Vector3(x, -2.6, 0), stripe, root)
	return root


static func _glow(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material


func _box(size: Vector3, at: Vector3, material: Material, parent: Node3D = self) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _put(mesh, at, material, parent)


func _ball(at: Vector3, radius: float, material: Material, parent: Node3D = self) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 14
	mesh.rings = 7
	return _put(mesh, at, material, parent)


func _put(mesh: Mesh, at: Vector3, material: Material, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node
