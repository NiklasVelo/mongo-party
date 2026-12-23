extends RefCounted
## Optik von „Kaiju-Alarm“: Stadt, Basis, Flugfeld, Mecha und die Verkleidung des Monsters (Panzer:
## Panzer-Vorlage minigames/shared/tank/, Flugzeuge: Biplane aus „Flieger“). Alles aus einfachen
## Formen im Code (keine Dateien). Die Häuser bekommen einen Kollisionskasten auf Ebene HOUSE_LAYER: Soldaten laufen dagegen, Monster und Mecha hindurch.

const Rules := preload("res://minigames/kaiju_alarm/kaiju_rules.gd")
const City := preload("res://minigames/kaiju_alarm/hafenstadt.gd")
const Giants := preload("res://minigames/kaiju_alarm/riesen.gd")

## Kollisionsebene der Häuser (Bit 3). Der Boden und der Rand liegen auf Ebene 1.
const HOUSE_LAYER := 4
const HOUSE_COLORS: Array[Color] = [Color(0.93, 0.8, 0.62), Color(0.55, 0.72, 0.8), Color(0.88, 0.55, 0.45),
		Color(0.66, 0.78, 0.62), Color(0.95, 0.76, 0.45), Color(0.68, 0.58, 0.74)]
const STEEL := Color(0.55, 0.58, 0.62)
const DARK := Color(0.16, 0.17, 0.19)
## Name der angehängten Fahrzeug-Knoten an der Figur
const NODE_VEHICLE := &"KaijuVehicle"
const NODE_MONSTER := &"KaijuMonster"

static var _flat_cache := {}


## Einfaches Material ohne Shader-Spielereien (für Fenster, Metall, Effekte beim Laden).
static func flat(color: Color, unshaded := false) -> StandardMaterial3D:
	var key := "%s|%s" % [color.to_html(), unshaded]
	if _flat_cache.has(key):
		return _flat_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	if unshaded:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flat_cache[key] = mat
	return mat


static func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


static func cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, sides := 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


## Boden, Straßen, Gehwege, Platz, Basis, Flugfeld, Mecha-Plattform und Rand.
static func build_ground(root: Node3D, city: Array[Dictionary]) -> void:
	var ground := StaticBody3D.new()
	ground.collision_layer = 1
	var shape := CollisionShape3D.new()
	var shape_box := BoxShape3D.new()
	shape_box.size = Vector3(Rules.WORLD_HALF * 2.0 + 40.0, 2.0, Rules.WORLD_HALF * 2.0 + 40.0)
	shape.shape = shape_box
	shape.position = Vector3(0, -1.0, 0)
	ground.add_child(shape)
	root.add_child(ground)
	box(root, Vector3(Rules.WORLD_HALF * 2.0 + 40.0, 0.2, Rules.WORLD_HALF * 2.0 + 40.0), Vector3(0, -0.1, 0),
			SurfaceMaterial.make(Color(0.42, 0.6, 0.3), SurfaceMaterial.Kind.GRASS))
	# Asphalt der Stadt mit Gehwegen je Block
	box(root, Vector3(128, 0.06, 128), Vector3(0, 0.0, 0), SurfaceMaterial.make(Color(0.3, 0.31, 0.33), SurfaceMaterial.Kind.STONE))
	var walk := SurfaceMaterial.make(Color(0.66, 0.65, 0.62), SurfaceMaterial.Kind.STONE)
	var park := SurfaceMaterial.make(Color(0.45, 0.66, 0.32), SurfaceMaterial.Kind.GRASS)
	for bx in Rules.BLOCKS:
		for bz in Rules.BLOCKS:
			var center := Rules.block_center(Vector2i(bx, bz))
			box(root, Vector3(Rules.BLOCK_SIZE, 0.18, Rules.BLOCK_SIZE), center + Vector3(0, 0.06, 0), walk)
			box(root, Vector3(Rules.BLOCK_SIZE - 2.0, 0.2, Rules.BLOCK_SIZE - 2.0), center + Vector3(0, 0.07, 0), park)
	# Basis im Süden: Platte, Sandsäcke, Flagge
	box(root, Vector3(70, 0.1, 16), Vector3(0, 0.05, Rules.BASE_Z + 2.0), SurfaceMaterial.make(Color(0.5, 0.48, 0.4), SurfaceMaterial.Kind.DIRT))
	# Flugfeld im Westen: Piste mit Markierung
	box(root, Vector3(12, 0.1, 50), Vector3(-78, 0.05, 62), SurfaceMaterial.make(Color(0.27, 0.27, 0.29), SurfaceMaterial.Kind.STONE))
	# Mecha-Plattform: Ring in Warnfarben
	cylinder(root, Rules.MECHA_PAD_RADIUS, 0.16, Rules.MECHA_PAD + Vector3(0, 0.08, 0), flat(Color(0.95, 0.75, 0.1)), 24)
	cylinder(root, Rules.MECHA_PAD_RADIUS - 0.8, 0.18, Rules.MECHA_PAD + Vector3(0, 0.09, 0), flat(DARK), 24)
	# Rand: unsichtbare Wände
	for side in 4:
		var wall := StaticBody3D.new()
		wall.collision_layer = 1
		var col := CollisionShape3D.new()
		var wall_box := BoxShape3D.new()
		wall_box.size = Vector3(Rules.WORLD_HALF * 2.0 + 4.0, 60.0, 2.0)
		col.shape = wall_box
		wall.add_child(col)
		wall.rotation.y = side * PI / 2.0
		wall.position = Vector3(0, 30.0, 0) + Vector3(0, 0, Rules.WORLD_HALF + 1.0).rotated(Vector3.UP, side * PI / 2.0)
		root.add_child(wall)
	if not NetworkManager.is_dedicated_server():
		City.scenery(root, city)


## Ein Haus (Bild: hafenstadt.gd); Kollision auf HOUSE_LAYER.
static func make_building(building: Dictionary) -> Node3D:
	var root := Node3D.new()
	var size: Vector3 = building["size"]
	root.position = building["pos"]
	var color: Color = HOUSE_COLORS[int(building["color"]) % HOUSE_COLORS.size()]
	var body := StaticBody3D.new()
	body.name = "Body"
	body.collision_layer = HOUSE_LAYER
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = Vector3(0, size.y / 2.0, 0)
	body.add_child(col)
	root.add_child(body)
	if not NetworkManager.is_dedicated_server():
		City.house(root, size, color, _seed_of(building))
	return root


static func _seed_of(building: Dictionary) -> int:
	var pos: Vector3 = building["pos"]
	return absi(int(building["size"].y * 100.0) + int(pos.x * 7.0) * 31 + int(pos.z * 13.0))


## Trümmerhaufen, der nach dem Einsturz liegen bleibt.
static func make_rubble(building: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.position = building["pos"]
	City.rubble(root, HOUSE_COLORS[int(building["color"]) % HOUSE_COLORS.size()], _seed_of(building))
	return root


## Mecha (riesen.gd). Knoten „LegL“/„LegR“ und „ArmL“/„ArmR“ schwingen beim Laufen.
static func make_mecha(color: Color) -> Node3D:
	return Giants.mecha(color)


## Verkleidung des Monsters an der (riesigen) Figur: Korallen, Schwanzflosse, Klauen, Laterne.
## Mehrfaches Aufrufen schadet nicht.
static func dress_monster(character: Character, color: Color) -> void:
	var model: Node3D = character.get_node("Model")
	if model.has_node(NodePath(NODE_MONSTER)):
		return
	var root := Node3D.new()
	root.name = NODE_MONSTER
	model.add_child(root)
	if not NetworkManager.is_dedicated_server():
		Giants.monster(model, root, color)
