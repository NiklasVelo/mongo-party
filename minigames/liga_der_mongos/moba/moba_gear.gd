extends RefCounted
## Die Ausrüstung jedes Champions, prozedural gebaut und an die Spielfigur gehängt: Waffe in der Hand, Schulterstücke in
## den Farben des Champions und ein Umhang in Teamfarbe (von schräg oben das Größte an der Figur). Die Figur selbst bleibt
## die des Spielers. Nur Anzeige: auf dem dedizierten Server wird nichts gebaut.
##
## Je Körperteil entsteht ein einziges Netz (low_poly.gd). Die einzelnen Körper unten (_box, _cylinder, _sphere) benutzt
## Mongo-Taktik für seine eigenen Einheiten (taktik_gear.gd).

const LowPoly := preload("res://minigames/shared/low_poly.gd")

const GEAR_NAME := "MobaGear" # noloc
const HAND := Vector3(0.0, -0.62, 0.0)
const PARTS: Array[String] = ["Model/ArmL", "Model/ArmR", "Model/Torso"]

const STEEL := Color(0.8, 0.84, 0.92)
const WOOD := Color(0.5, 0.33, 0.18)
const GOLD := Color(0.95, 0.74, 0.28)
const LEATHER := Color(0.42, 0.26, 0.16)


## Hängt die Teile von `champion_id` an die Figur (frühere werden ersetzt). Ohne team_color nur die Waffe (so tragen sie
## Piratenschiffe und Mongo-Taktik), mit team_color dazu Schulterstücke und Umhang.
static func attach(character: Node3D, champion_id: String, team_color := Color.TRANSPARENT) -> void:
	for node_path in PARTS:
		var part := character.get_node_or_null(node_path)
		if part and part.has_node(GEAR_NAME):
			var old := part.get_node(GEAR_NAME)
			part.remove_child(old)
			old.queue_free()
	var body := LowPoly.new(5)
	match champion_id:
		"brocken":
			var shield := LowPoly.new(1)
			_shield(shield)
			_put(character, "Model/ArmL", shield, Vector3(-0.2, -0.5, -0.05))
			_pads(body, Color(0.58, 0.63, 0.72), GOLD, 1.35)
			body.block(Vector3(0.72, 0.16, 0.5), Vector3(0, -0.22, 0), LEATHER)
			body.block(Vector3(0.24, 0.2, 0.08), Vector3(0, -0.22, -0.25), GOLD)
		"saebel":
			var sword := LowPoly.new(1)
			_sword(sword)
			_put(character, "Model/ArmR", sword, HAND, Vector3(-PI * 0.5, 0, 0)) # zeigt nach vorn
			_pads(body, Color(0.72, 0.16, 0.2), STEEL, 1.0)
			body.block(Vector3(0.7, 0.13, 0.46), Vector3(0, 0.05, 0), Color(0.72, 0.16, 0.2), Vector3(0, 0, 0.55)) # Schärpe
		"zunder":
			var staff := LowPoly.new(1)
			_fire_staff(staff)
			_put(character, "Model/ArmR", staff, HAND)
			_pads(body, Color(0.36, 0.14, 0.12), Color(1.0, 0.55, 0.15), 0.95)
			for x: float in [-1.0, 1.0]: # Flammen auf den Schultern
				body.cone(0.1, 0.0, 0.3, Vector3(x * 0.42, 0.42, 0), Color(1.0, 0.6, 0.2), 4, Vector3(0, 0, -x * 0.25))
		"schleuder":
			var sling := LowPoly.new(1)
			_sling(sling)
			_put(character, "Model/ArmR", sling, HAND)
			_pads(body, Color(0.32, 0.5, 0.2), LEATHER, 0.85)
			body.block(Vector3(0.7, 0.1, 0.46), Vector3(0, 0.05, 0), LEATHER, Vector3(0, 0, -0.6)) # Gurt mit Kieseln
			for k in 3:
				body.rock(Vector3.ONE * 0.09, Vector3(-0.16 + k * 0.16, 0.13 - k * 0.11, -0.26), Color(0.72, 0.7, 0.64), 0.1, 6)
		"pflaster":
			var staff := LowPoly.new(1)
			_bell_staff(staff)
			_put(character, "Model/ArmR", staff, HAND)
			_pads(body, Color(0.96, 0.94, 0.97), Color(0.95, 0.5, 0.68), 0.9)
			body.block(Vector3(0.12, 0.34, 0.05), Vector3(0, 0.03, -0.23), Color(0.95, 0.3, 0.42)) # Kreuz auf der Brust
			body.block(Vector3(0.34, 0.12, 0.05), Vector3(0, 0.03, -0.23), Color(0.95, 0.3, 0.42))
		_:
			return
	if team_color.a > 0.0:
		_cape(body, team_color)
		_put(character, "Model/Torso", body, Vector3.ZERO)


static func _put(character: Node3D, path: String, poly: LowPoly, at: Vector3, turn := Vector3.ZERO) -> void:
	var node := poly.commit(character.get_node(path), false)
	node.name = GEAR_NAME
	node.material_override = LowPoly.material()
	node.position = at
	node.rotation = turn


## Schulterstücke: gewölbte Platte mit Rand.
static func _pads(poly: LowPoly, color: Color, trim: Color, size: float) -> void:
	for x: float in [-1.0, 1.0]:
		var at := Vector3(x * 0.42, 0.31, 0)
		var tilt := Vector3(0, 0, -x * 0.28)
		poly.block(Vector3(0.3, 0.13, 0.42) * size, at, color, tilt)
		poly.block(Vector3(0.22, 0.09, 0.32) * size, at + Vector3(-x * 0.02, 0.1 * size, 0), color.lightened(0.14), tilt)
		poly.block(Vector3(0.05, 0.16, 0.45) * size, at + Vector3(x * 0.15 * size, -0.05 * size, 0), trim, tilt)


## Umhang in Teamfarbe: oben schmal, unten breit und nach hinten gewölbt, mit hellem Saum.
static func _cape(poly: LowPoly, color: Color) -> void:
	var rows := [[0.27, 0.36, 0.2], [0.34, 0.12, 0.27], [0.4, -0.2, 0.31], [0.47, -0.52, 0.4]] # halbe Breite, Höhe, Tiefe
	for i in 3:
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		for k in 4: # vier Bahnen, abwechselnd vor und zurück: Falten statt eines Bretts
			var left := lerpf(-1.0, 1.0, k / 4.0)
			var right := lerpf(-1.0, 1.0, (k + 1) / 4.0)
			var fold_l: float = 0.07 * i * (1.0 if k % 2 == 0 else 0.0)
			var fold_r: float = 0.07 * i * (0.0 if k % 2 == 0 else 1.0)
			var low_l: float = 0.07 * (i + 1) * (1.0 if k % 2 == 0 else 0.0)
			var low_r: float = 0.07 * (i + 1) * (0.0 if k % 2 == 0 else 1.0)
			var tone := color.lightened(0.18 if k % 2 == 0 else 0.02)
			var p := [Vector3(a[0] * left, a[1], a[2] + fold_l), Vector3(a[0] * right, a[1], a[2] + fold_r),
					Vector3(b[0] * right, b[1], b[2] + low_r), Vector3(b[0] * left, b[1], b[2] + low_l)]
			poly.quad(p[0], p[1], p[2], p[3], tone if i < 2 else tone.lightened(0.25)) # außen (hinten), unten ein heller Saum
			poly.quad(p[1], p[0], p[3], p[2], tone.darkened(0.3))
	poly.block(Vector3(0.6, 0.12, 0.12), Vector3(0, 0.36, 0.19), Color.WHITE.lerp(color, 0.25))


static func _shield(poly: LowPoly) -> void:
	poly.block(Vector3(0.14, 0.86, 0.82), Vector3(0, 0.1, 0), Color(0.5, 0.57, 0.7))
	poly.block(Vector3(0.14, 0.5, 0.58), Vector3(0, -0.36, 0), Color(0.46, 0.53, 0.66), Vector3(PI / 4.0, 0, 0))
	for z: float in [-1.0, 1.0]:
		poly.block(Vector3(0.18, 0.88, 0.09), Vector3(-0.01, 0.1, z * 0.4), GOLD)
	poly.block(Vector3(0.18, 0.1, 0.88), Vector3(-0.01, 0.53, 0), GOLD)
	poly.block(Vector3(0.1, 0.7, 0.13), Vector3(-0.09, 0.02, 0), GOLD.lightened(0.1))
	poly.block(Vector3(0.1, 0.13, 0.62), Vector3(-0.09, 0.12, 0), GOLD.lightened(0.1))
	poly.rock(Vector3(0.1, 0.17, 0.17), Vector3(-0.13, 0.12, 0), STEEL, 0.0, 8)


static func _sword(poly: LowPoly) -> void:
	poly.block(Vector3(0.24, 1.15, 0.07), Vector3(0, 0.72, 0), STEEL)
	poly.block(Vector3(0.07, 1.1, 0.1), Vector3(0, 0.7, 0), Color(0.6, 0.66, 0.78))
	poly.cone(0.17, 0.0, 0.32, Vector3(0, 1.29, 0), STEEL.lightened(0.2), 4)
	poly.block(Vector3(0.58, 0.1, 0.14), Vector3(0, 0.1, 0), GOLD)
	for x: float in [-1.0, 1.0]:
		poly.block(Vector3(0.1, 0.18, 0.14), Vector3(x * 0.28, 0.16, 0), GOLD)
	poly.block(Vector3(0.09, 0.3, 0.09), Vector3(0, -0.1, 0), Color(0.45, 0.15, 0.15))
	poly.rock(Vector3.ONE * 0.09, Vector3(0, -0.28, 0), Color(0.95, 0.25, 0.3), 0.0, 6)


static func _fire_staff(poly: LowPoly) -> void:
	poly.cone(0.06, 0.05, 1.85, Vector3(0, -0.55, 0), WOOD, 6)
	poly.cone(0.09, 0.09, 0.1, Vector3(0, 1.02, 0), GOLD, 6)
	for k in 4: # Krallen um die Glut
		var turn := TAU * k / 4.0
		poly.block(Vector3(0.06, 0.4, 0.06), Vector3(sin(turn) * 0.19, 1.27, cos(turn) * 0.19), Color(0.32, 0.2, 0.16), Vector3(cos(turn) * 0.3, 0, -sin(turn) * 0.3))
	poly.rock(Vector3.ONE * 0.19, Vector3(0, 1.36, 0), Color(1.0, 0.55, 0.16), 0.05, 7)
	poly.cone(0.17, 0.0, 0.42, Vector3(0, 1.38, 0), Color(1.0, 0.72, 0.25), 5)


static func _sling(poly: LowPoly) -> void:
	poly.cone(0.07, 0.06, 0.75, Vector3(0, -0.18, 0), WOOD, 6)
	poly.cone(0.085, 0.085, 0.16, Vector3(0, 0.05, 0), Color(0.75, 0.25, 0.2), 6)
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.09, 0.5, 0.09), Vector3(side * 0.16, 0.74, 0), WOOD, Vector3(0, 0, -side * 0.4))
		poly.block(Vector3(0.12, 0.08, 0.12), Vector3(side * 0.25, 0.95, 0), Color(0.75, 0.25, 0.2), Vector3(0, 0, -side * 0.4))
		poly.block(Vector3(0.24, 0.04, 0.05), Vector3(side * 0.16, 0.92, 0.1), Color(0.2, 0.16, 0.14), Vector3(0, side * 0.6, 0))
	poly.rock(Vector3(0.21, 0.19, 0.2), Vector3(0, 0.92, 0.14), Color(0.68, 0.66, 0.6), 0.18, 7)


static func _bell_staff(poly: LowPoly) -> void:
	poly.cone(0.055, 0.05, 1.75, Vector3(0, -0.55, 0), Color(0.88, 0.88, 0.94), 6)
	poly.block(Vector3(0.5, 0.07, 0.07), Vector3(0.12, 1.42, 0), Color(0.95, 0.5, 0.68))
	poly.block(Vector3(0.07, 0.3, 0.07), Vector3(0, 1.3, 0), Color(0.95, 0.5, 0.68))
	poly.cone(0.24, 0.17, 0.12, Vector3(0.28, 0.98, 0), GOLD, 8)
	poly.cone(0.17, 0.07, 0.26, Vector3(0.28, 1.1, 0), GOLD.lightened(0.1), 8)
	poly.rock(Vector3.ONE * 0.075, Vector3(0.28, 0.95, 0), Color(0.55, 0.35, 0.2), 0.0, 6)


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
