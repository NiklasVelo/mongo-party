extends RefCounted
## Das Ausrüstungsteil jedes Champions, prozedural aus einfachen Körpern gebaut und an die
## Spielfigur gehängt (Schild, Schwert, Stab, Schleuder, Glocke). Die Figur bleibt die des Spielers.
## Nur Anzeige: auf dem dedizierten Server wird nichts gebaut.

const GEAR_NAME := "MobaGear" # noloc
const HAND := Vector3(0.0, -0.62, 0.0)

const STEEL := Color(0.8, 0.84, 0.92)
const WOOD := Color(0.5, 0.33, 0.18)


## Hängt das Teil von `champion_id` an die Figur (ein früheres wird ersetzt).
static func attach(character: Node3D, champion_id: String) -> void:
	for node_path in ["Model/ArmL", "Model/ArmR"]:
		var arm := character.get_node_or_null(node_path)
		if arm and arm.has_node(GEAR_NAME):
			var old := arm.get_node(GEAR_NAME)
			arm.remove_child(old)
			old.queue_free()
	match champion_id:
		"brocken":
			_shield(_holder(character, "Model/ArmL"))
		"saebel":
			_sword(_holder(character, "Model/ArmR"))
		"zunder":
			_fire_staff(_holder(character, "Model/ArmR"))
		"schleuder":
			_sling(_holder(character, "Model/ArmR"))
		"pflaster":
			_bell_staff(_holder(character, "Model/ArmR"))


static func _holder(character: Node3D, arm_path: String) -> Node3D:
	var gear := Node3D.new()
	gear.name = GEAR_NAME
	gear.position = HAND
	character.get_node(arm_path).add_child(gear)
	return gear


static func _shield(gear: Node3D) -> void:
	gear.position = Vector3(-0.2, -0.5, -0.05)
	_box(gear, Vector3.ZERO, Vector3(0.14, 1.0, 0.8), Color(0.5, 0.56, 0.66), SurfaceMaterial.Kind.STONE)
	_box(gear, Vector3(-0.09, 0.0, 0.0), Vector3(0.08, 0.9, 0.12), Color(0.85, 0.7, 0.3), SurfaceMaterial.Kind.PLASTER)
	_box(gear, Vector3(-0.09, 0.0, 0.0), Vector3(0.08, 0.12, 0.7), Color(0.85, 0.7, 0.3), SurfaceMaterial.Kind.PLASTER)
	_sphere(gear, Vector3(-0.12, 0.0, 0.0), 0.12, Color(0.85, 0.7, 0.3), SurfaceMaterial.Kind.PLASTER)


static func _sword(gear: Node3D) -> void:
	gear.rotation.x = -PI * 0.5 # zeigt nach vorn
	_box(gear, Vector3(0.0, 0.7, 0.0), Vector3(0.16, 1.2, 0.06), STEEL, SurfaceMaterial.Kind.STONE)
	_box(gear, Vector3(0.0, 0.1, 0.0), Vector3(0.5, 0.08, 0.1), Color(0.85, 0.7, 0.3), SurfaceMaterial.Kind.PLASTER)
	_box(gear, Vector3(0.0, -0.1, 0.0), Vector3(0.08, 0.3, 0.08), Color(0.45, 0.15, 0.15), SurfaceMaterial.Kind.WOOD)


static func _fire_staff(gear: Node3D) -> void:
	_cylinder(gear, Vector3(0.0, 0.35, 0.0), 0.05, 1.9, WOOD, SurfaceMaterial.Kind.WOOD)
	# Farben über 1 glühen über das Glow aus VisualStyle
	_sphere(gear, Vector3(0.0, 1.35, 0.0), 0.2, Color(3.0, 1.1, 0.25), SurfaceMaterial.Kind.PLASTER)


static func _sling(gear: Node3D) -> void:
	_cylinder(gear, Vector3(0.0, 0.2, 0.0), 0.05, 0.7, WOOD, SurfaceMaterial.Kind.WOOD)
	for side in [-1.0, 1.0]:
		var prong := _box(gear, Vector3(side * 0.12, 0.65, 0.0), Vector3(0.07, 0.4, 0.07), WOOD, SurfaceMaterial.Kind.WOOD)
		prong.rotation.z = -side * 0.35
	# der große Stein in der Gabel
	_sphere(gear, Vector3(0.0, 0.78, 0.0), 0.2, Color(0.62, 0.6, 0.55), SurfaceMaterial.Kind.STONE)


static func _bell_staff(gear: Node3D) -> void:
	_cylinder(gear, Vector3(0.0, 0.35, 0.0), 0.05, 1.8, Color(0.85, 0.85, 0.9), SurfaceMaterial.Kind.PLASTER)
	var bell := _cylinder(gear, Vector3(0.0, 1.2, 0.0), 0.2, 0.32, Color(1.7, 1.35, 0.4), SurfaceMaterial.Kind.PLASTER)
	(bell.mesh as CylinderMesh).top_radius = 0.06
	_sphere(gear, Vector3(0.0, 1.02, 0.0), 0.07, Color(0.9, 0.9, 0.95), SurfaceMaterial.Kind.PLASTER)


static func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, kind: SurfaceMaterial.Kind) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _instance(parent, mesh, pos, color, kind)


static func _cylinder(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color, kind: SurfaceMaterial.Kind) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 10
	return _instance(parent, mesh, pos, color, kind)


static func _sphere(parent: Node3D, pos: Vector3, radius: float, color: Color, kind: SurfaceMaterial.Kind) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	return _instance(parent, mesh, pos, color, kind)


static func _instance(parent: Node3D, mesh: Mesh, pos: Vector3, color: Color, kind: SurfaceMaterial.Kind) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.material_override = SurfaceMaterial.make(color, kind)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node
