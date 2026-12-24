extends RefCounted
## Verwandlung in Tung Tung Tung Sahur: Wer der Jäger ist, bekommt einen Holzklotz als Körper,
## dünne Stockbeine und -arme und das Holzgesicht (dieselbe Datei wie die Kosmetik „Triple-T“,
## assets/kosmetik/triple_t.json). Nur Optik, läuft auf jedem Rechner aus der Jäger-Angabe, die
## ohnehin alle bekommen. Ohne Autoloads und ohne Netzwerk, damit tools/tung_sahur_test.gd es prüft.

const CosmeticMesh := preload("res://core/cosmetics/cosmetic_mesh.gd")

const FACE_ID := "triple_t"
const WOOD := Color(0.72, 0.5, 0.25)
const BARK := Color(0.42, 0.27, 0.13)
const NODE_BODY := &"TungBody"
const NODE_FACE := &"TungFace"
const META_ON := &"tung_look"


## Ob die Figur gerade Tung Tung Tung Sahur ist.
static func is_active(character: Character) -> bool:
	return character.has_meta(META_ON)


## Macht aus der Figur Tung Tung Tung Sahur (mehrfaches Aufrufen schadet nicht).
static func apply(character: Character) -> void:
	if is_active(character):
		return
	character.set_meta(META_ON, true)
	var model: Node3D = character.get_node("Model")
	# Körperfarbe in Holz; Kopf und Beine leiten sich daraus ab
	character.set_color(WOOD)
	(model.get_node("Torso") as Node3D).visible = false
	model.add_child(_make_body())
	for path in ["ArmL/Mesh", "ArmR/Mesh"]:
		(model.get_node(path) as Node3D).scale = Vector3(0.55, 1.0, 0.55)
		_show_sleeves(model.get_node(path), false)
	for path in ["LegL/Mesh", "LegR/Mesh"]:
		(model.get_node(path) as Node3D).scale = Vector3(0.5, 1.0, 0.5)
		_show_shoes(model.get_node(path), false)
	var head: Node3D = model.get_node("Head")
	var worn := head.get_node_or_null("Cosmetics")
	if worn:
		worn.visible = false
	for path in ["EyeL", "EyeR"]: # noloc
		(head.get_node(path) as Node3D).visible = false
	if DisplayServer.get_name() != "headless":
		var face := CosmeticMesh.make_node({ "face": FACE_ID })
		face.name = NODE_FACE
		head.add_child(face)


## Zurück zur normalen Figur in Spielerfarbe mit der eigenen Kosmetik.
static func revert(character: Character, original_color: Color) -> void:
	if not is_active(character):
		return
	character.remove_meta(META_ON)
	var model: Node3D = character.get_node("Model")
	character.set_color(original_color)
	(model.get_node("Torso") as Node3D).visible = true
	_drop(model, NODE_BODY)
	for path in ["ArmL/Mesh", "ArmR/Mesh", "LegL/Mesh", "LegR/Mesh"]:
		(model.get_node(path) as Node3D).scale = Vector3.ONE
	for path in ["ArmL/Mesh", "ArmR/Mesh"]:
		_show_sleeves(model.get_node(path), true)
	for path in ["LegL/Mesh", "LegR/Mesh"]:
		_show_shoes(model.get_node(path), true)
	var head: Node3D = model.get_node("Head")
	_drop(head, NODE_FACE)
	var worn := head.get_node_or_null("Cosmetics")
	if worn:
		worn.visible = true
	for path in ["EyeL", "EyeR"]: # noloc
		(head.get_node(path) as Node3D).visible = true


## Schuhe (Kosmetik) am Bein zeigen oder verstecken: Der Holzklotz ist barfuß.
static func _show_shoes(leg: Node, value: bool) -> void:
	var shoes := leg.get_node_or_null("Shoes") as Node3D
	if shoes:
		shoes.visible = value


## Ärmel der Kleidung (Kosmetik) am Arm zeigen oder verstecken: Der Holzklotz hat keine.
static func _show_sleeves(arm: Node, value: bool) -> void:
	var sleeves := arm.get_node_or_null("Sleeves") as Node3D
	if sleeves:
		sleeves.visible = value


static func _drop(parent: Node, node_name: StringName) -> void:
	var node := parent.get_node_or_null(NodePath(node_name))
	if node:
		parent.remove_child(node)
		node.queue_free()


## Der Holzklotz: ein Stamm (Torso sitzt bei y 1.0, 0.7 hoch) mit Jahresringen oben, Rindenstreifen
## und einem Gürtel aus dunklem Holz.
static func _make_body() -> Node3D:
	var root := Node3D.new()
	root.name = NODE_BODY
	root.position = Vector3(0, 1.0, 0)
	var wood := _mat(WOOD)
	var bark := _mat(BARK)
	var log_mesh := CylinderMesh.new()
	log_mesh.top_radius = 0.36
	log_mesh.bottom_radius = 0.36
	log_mesh.height = 0.82
	log_mesh.radial_segments = 14
	_add(root, log_mesh, wood, Vector3(0, 0.0, 0))
	for y in [-0.3, 0.3]:
		var band := CylinderMesh.new()
		band.top_radius = 0.375
		band.bottom_radius = 0.375
		band.height = 0.07
		band.radial_segments = 14
		_add(root, band, bark, Vector3(0, y, 0))
	for i in 5:
		var angle := TAU * i / 5.0 + 0.4
		var stripe := BoxMesh.new()
		stripe.size = Vector3(0.04, 0.5, 0.03)
		var holder := _add(root, stripe, bark, Vector3(sin(angle) * 0.355, 0.02, cos(angle) * 0.355))
		holder.rotation.y = angle
	return root


static func _add(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = mat
	instance.position = pos
	parent.add_child(instance)
	return instance


static func _mat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	return mat
