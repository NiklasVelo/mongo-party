extends RefCounted
## Verwandlung in Tung Tung Tung Sahur: Wer der Jäger ist, bekommt einen Holzklotz als Körper (Rinde, Jahresringe,
## Astloch, ein Zweig mit Blättern), dünne Stockbeine und -arme mit Zweigfingern und das Holzgesicht (dieselbe Datei wie die Kosmetik „Triple-T“,
## assets/kosmetik/triple_t.json). Nur Optik, läuft auf jedem Rechner aus der Jäger-Angabe, die
## ohnehin alle bekommen. Ohne Autoloads und ohne Netzwerk, damit tools/tung_sahur_test.gd es prüft.

const CosmeticMesh := preload("res://core/cosmetics/cosmetic_mesh.gd")

const FACE_ID := "triple_t"
const WOOD := Color(0.72, 0.5, 0.25)
const BARK := Color(0.42, 0.27, 0.13)
const NODE_BODY := &"TungBody"
const NODE_FACE := &"TungFace"
const NODE_TWIGS := &"TungTwigs"
const Outline := preload("res://core/character/outline.gdshader")
const LEAF := Color(0.35, 0.56, 0.22)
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
		model.get_node(path).get_parent().add_child(_make_hand())
	for path in ["LegL/Mesh", "LegR/Mesh"]:
		(model.get_node(path) as Node3D).scale = Vector3(0.5, 1.0, 0.5)
		_show_shoes(model.get_node(path), false)
		model.get_node(path).get_parent().add_child(_make_root())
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
		_drop(model.get_node(path).get_parent(), NODE_TWIGS)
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


## Knarzender Gang: Der Klotz wiegt sich beim Laufen und zieht sich beim Trommeln zusammen. Jedes Bild aufrufen, wer mag;
## ohne bleibt er steif. speed 0 bis 1, beat 0 bis 1 (Trommelschlag). glow färbt den Stamm wie Character.set_glow.
static func sway(character: Character, time: float, speed: float, beat: float, glow: Color) -> void:
	var body := character.get_node_or_null(^"Model/TungBody") as Node3D
	if body == null:
		return
	var step := sin(time * 11.0) * speed
	body.rotation = Vector3(-0.05 * speed, step * 0.12, step * 0.07 + sin(time * 1.3) * 0.015)
	body.scale = Vector3(1.0 + 0.1 * beat, 1.0 - 0.12 * beat, 1.0 + 0.1 * beat)
	var mesh := body.get_child(0) as MeshInstance3D
	(mesh.material_override as StandardMaterial3D).emission = glow


## Sammelt Klötzchen mit Eckfarben zu einem Mesh.
class Carver:
	var tool := SurfaceTool.new()

	func _init() -> void:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
		var normal := (c - a).cross(b - a).normalized()
		for p: Vector3 in [a, b, c, a, c, d]:
			tool.set_normal(normal)
			tool.set_color(color)
			tool.add_vertex(p)

	## Ring aus sides Flächen zwischen zwei Höhen; tone(i) -> Farbe der Fläche i.
	func ring(y0: float, r0: float, y1: float, r1: float, sides: int, tone: Callable) -> void:
		for i in sides:
			var a := TAU * i / sides
			var b := TAU * (i + 1) / sides
			quad(Vector3(sin(a) * r1, y1, cos(a) * r1), Vector3(sin(b) * r1, y1, cos(b) * r1),
					Vector3(sin(b) * r0, y0, cos(b) * r0), Vector3(sin(a) * r0, y0, cos(a) * r0), tone.call(i))

	func stick(from: Vector3, to: Vector3, thick: float, thin: float, color: Color) -> void:
		var way := (to - from).normalized()
		var side := way.cross(Vector3.FORWARD if absf(way.z) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(way)
		var ends: Array = []
		for i in 5:
			var out := side * cos(TAU * i / 5.0) + up * sin(TAU * i / 5.0)
			ends.append([from + out * thick, to + out * thin])
		for i in 5:
			var n := (i + 1) % 5
			quad(ends[i][1], ends[i][0], ends[n][0], ends[n][1], color.darkened(0.08 * (i % 2)))
		quad(ends[0][1], ends[1][1], ends[2][1], ends[3][1], color.lightened(0.2))

	func node() -> MeshInstance3D:
		var result := MeshInstance3D.new()
		result.mesh = tool.commit()
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 0.85
		mat.emission_enabled = true # nur der Wert ändert sich im Spiel (sway)
		mat.emission = Color.BLACK
		var line := ShaderMaterial.new()
		line.shader = Outline
		line.set_shader_parameter(&"width", 0.016)
		mat.next_pass = line
		result.material_override = mat
		return result


## Der Holzklotz: ein Stamm (Torso sitzt bei y 1.0, 0.7 hoch), vorn geschält mit Maserung, hinten und unten noch Rinde,
## Bänder, Astloch, Riss, oben Jahresringe und an der Schulter ein Zweig.
static func _make_body() -> Node3D:
	var root := Node3D.new()
	root.name = NODE_BODY
	root.position = Vector3(0, 1.0, 0)
	const SIDES := 16
	var carver := Carver.new()
	var grain := func(i: int) -> Color:
		return WOOD.lightened(0.1) if i % 5 == 1 else (WOOD.darkened(0.13) if i % 3 == 0 else WOOD)
	# Fläche i = 8 liegt vorn (-Z); dort bleibt das helle Holz frei
	var shell := func(i: int) -> Color:
		return BARK.lightened(0.05 * (i % 3)) if absi(i - 8) > 4 else grain.call(i)
	var levels: Array[Vector2] = [Vector2(-0.42, 0.33), Vector2(-0.36, 0.37), Vector2(-0.12, 0.352), Vector2(0.12, 0.35), Vector2(0.34, 0.368), Vector2(0.41, 0.34)]
	for i in levels.size() - 1:
		carver.ring(levels[i].x, levels[i].y, levels[i + 1].x, levels[i + 1].y, SIDES, shell)
	# Schnittflächen mit Jahresringen
	var radii: Array[float] = [0.34, 0.27, 0.2, 0.13, 0.06, 0.0]
	for i in radii.size() - 1:
		var tone := WOOD.lightened(0.28) if i % 2 == 0 else WOOD.darkened(0.08)
		carver.ring(0.41, radii[i], 0.412, radii[i + 1], SIDES, func(_i: int) -> Color: return tone)
	carver.ring(-0.421, 0.0, -0.42, 0.33, SIDES, func(_i: int) -> Color: return BARK.darkened(0.2))
	# Rindenzacken am Übergang, zwei Bänder mit Nägeln
	for side: float in [-1.0, 1.0]:
		for k in 4:
			var a := PI + side * (TAU * 4.5 / SIDES - 0.1 - 0.09 * (k % 2))
			var y := -0.3 + k * 0.19
			carver.stick(Vector3(sin(a) * 0.35, y - 0.09, cos(a) * 0.35), Vector3(sin(a) * 0.356, y + 0.09, cos(a) * 0.356), 0.025, 0.012, BARK)
	for y: float in [-0.27, 0.27]:
		carver.ring(y - 0.035, 0.376, y + 0.035, 0.376, SIDES, func(i: int) -> Color: return BARK.darkened(0.25 if i % 4 else 0.05))
		carver.ring(y + 0.035, 0.376, y + 0.036, 0.34, SIDES, func(_i: int) -> Color: return BARK)
		carver.ring(y - 0.036, 0.34, y - 0.035, 0.376, SIDES, func(_i: int) -> Color: return BARK.darkened(0.3))
	# Astloch vorn links, Riss vorn rechts, ein paar Kerben
	var hole := func(radius: float, z: float, color: Color) -> void:
		var middle := Vector3(-0.13, 0.02, z)
		for i in 8:
			var a := TAU * i / 8.0
			var b := TAU * (i + 1) / 8.0
			carver.quad(middle, middle + Vector3(cos(a), sin(a), 0) * radius, middle + Vector3(cos(b), sin(b), 0) * radius, middle, color)
	hole.call(0.085, -0.345, BARK)
	hole.call(0.055, -0.35, WOOD.darkened(0.3))
	hole.call(0.03, -0.355, BARK.darkened(0.5))
	var crack: Array[Vector3] = [Vector3(0.12, 0.2, -0.335), Vector3(0.15, 0.08, -0.325), Vector3(0.11, -0.02, -0.34), Vector3(0.14, -0.15, -0.33)]
	for i in crack.size() - 1:
		carver.stick(crack[i], crack[i + 1], 0.012, 0.009, BARK.darkened(0.4))
	# Zweig an der Schulter
	carver.stick(Vector3(0.22, 0.38, 0.12), Vector3(0.34, 0.56, 0.16), 0.03, 0.018, BARK)
	for leaf: Array in [[Vector3(0.34, 0.56, 0.16), Vector3(0.46, 0.64, 0.12)], [Vector3(0.32, 0.53, 0.16), Vector3(0.3, 0.66, 0.24)]]:
		var from: Vector3 = leaf[0]
		var to: Vector3 = leaf[1]
		var wide := (to - from).cross(Vector3.FORWARD).normalized() * 0.045
		var middle := (from + to) / 2.0
		carver.quad(from, middle + wide, to, middle - wide, LEAF)
		carver.quad(from, middle - wide, to, middle + wide, LEAF.darkened(0.15))
	root.add_child(carver.node())
	return root


## Zweigfinger am Ende des Arms, dazu ein Astknoten am Ellbogen. Hängt am Gelenk, nicht am schmalen Arm.
static func _make_hand() -> Node3D:
	var carver := Carver.new()
	for k in 3:
		var side := (k - 1) * 0.05
		carver.stick(Vector3(side * 0.6, -0.55, 0), Vector3(side * 1.7, -0.68, -0.03 - 0.02 * (k % 2)), 0.022, 0.01, BARK)
	carver.stick(Vector3(0, -0.3, 0.04), Vector3(0, -0.33, 0.12), 0.035, 0.02, BARK)
	carver.ring(-0.34, 0.075, -0.27, 0.075, 8, func(i: int) -> Color: return WOOD.darkened(0.1 * (i % 3)))
	return _named(carver)


## Wurzelfuß: drei Zehen nach vorn, eine nach hinten. Die Sohle liegt wie bei der Figur 0,65 unter dem Gelenk.
static func _make_root() -> Node3D:
	var carver := Carver.new()
	for k in 3:
		carver.stick(Vector3(0, -0.58, 0), Vector3((k - 1) * 0.09, -0.625, -0.17), 0.045, 0.02, BARK.lightened(0.04))
	carver.stick(Vector3(0, -0.58, 0), Vector3(0, -0.625, 0.11), 0.045, 0.02, BARK)
	carver.ring(-0.36, 0.085, -0.29, 0.085, 8, func(i: int) -> Color: return WOOD.darkened(0.25 + 0.08 * (i % 3)))
	return _named(carver)


static func _named(carver: Carver) -> Node3D:
	var node := carver.node()
	node.name = NODE_TWIGS
	return node
