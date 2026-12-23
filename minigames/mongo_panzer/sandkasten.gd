extends Node3D
## Kulisse der Mongo-Panzer: ein riesiger Sandkasten im Garten. Die Panzer sind Aufziehspielzeug, Mauern sind
## Bauklötze, der Rand ist der Holzrahmen, Kisten sind Pappkartons. Ringsum liegen Eimer, Schaufel, Ball und
## Gießkanne zwischen riesigen Grashalmen. Dazu Kettenspuren im Sand. Nur Optik (Kollision baut panzer_look.gd), auf dem
## dedizierten Server ohne Wirkung.

const Rules := preload("res://minigames/mongo_panzer/panzer_rules.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const SandShader := preload("res://minigames/mongo_panzer/sand.gdshader")

const FRAME := Color(0.62, 0.38, 0.22)
const BLOCK := Color(0.88, 0.7, 0.47)
## Bemalte Oberseiten der Bauklötze: blass, damit die Panzer in Spielerfarbe herausstechen
const PAINTS: Array[Color] = [Color(0.8, 0.42, 0.36), Color(0.36, 0.58, 0.72), Color(0.84, 0.66, 0.3), Color(0.42, 0.62, 0.4), Color(0.62, 0.46, 0.7)]
const CARD := Color(0.76, 0.55, 0.34)
const TAPE := Color(0.93, 0.84, 0.64)
const LAWN := Color(0.4, 0.66, 0.3)
const MARKS := 900
const MARK_STEP := 0.26

var _marks := MultiMesh.new()
var _next_mark := 0
var _last_mark: Dictionary = {} # Spieler -> letzter Ort

static var _crate_mesh: ArrayMesh
static var _sand: ShaderMaterial


## Garten um einen Sandkasten der Größe extent (Breite, Tiefe).
func build(extent: Vector2) -> void:
	if NetworkManager.is_dedicated_server():
		return
	_garden(extent)
	_toys(extent)
	_setup_marks()


# --- Kettenspuren ----------------------------------------------------------------------------

func _setup_marks() -> void:
	var poly := QuadMesh.new()
	poly.orientation = PlaneMesh.FACE_Y
	poly.size = Vector2(1.0, 0.12)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.4, 0.26, 0.13, 0.55)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 1.0
	poly.material = material
	_marks.transform_format = MultiMesh.TRANSFORM_3D
	_marks.mesh = poly
	_marks.instance_count = MARKS
	clear_tracks()
	var node := MultiMeshInstance3D.new()
	node.multimesh = _marks
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-60, -1, -60), Vector3(120, 2, 120))
	add_child(node)


## Neuer Durchgang: Der Sand ist wieder glatt.
func clear_tracks() -> void:
	_last_mark.clear()
	for i in _marks.instance_count:
		_marks.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -5, 0)))


## Jedes Bild für jeden fahrenden Panzer rufen; legt alle paar Zentimeter zwei Abdrücke.
func track(id: int, at: Vector3, yaw: float) -> void:
	if _marks.instance_count == 0:
		return
	if not _last_mark.has(id):
		_last_mark[id] = at
	if (_last_mark[id] as Vector3).distance_to(at) < MARK_STEP:
		return
	_last_mark[id] = at
	var turned := Basis(Vector3.UP, yaw)
	for side: float in [-0.5, 0.5]:
		_marks.set_instance_transform(_next_mark, Transform3D(turned * Basis.from_scale(Vector3(0.24, 1, 1)),
				Vector3(at.x, 0.014, at.z) + turned * Vector3(side, 0, 0.35)))
		_next_mark = (_next_mark + 1) % MARKS


# --- Arena -----------------------------------------------------------------------------------

## Sand, Holzrahmen und Bauklötze nach dem Raster.
static func dress_arena(parent: Node3D, rules: Rules, wall_height: float) -> void:
	var extent := rules.extent()
	if _sand == null:
		_sand = ShaderMaterial.new()
		_sand.shader = SandShader
	var plane := PlaneMesh.new()
	plane.size = extent
	var sand := MeshInstance3D.new()
	sand.mesh = plane
	sand.material_override = _sand
	sand.position.y = 0.005
	sand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(sand)
	var poly := LowPoly.new(rules.width * 100 + rules.height)
	var cell := Rules.CELL
	for z in rules.height:
		for x in rules.width:
			var c := Vector2i(x, z)
			if rules.get_cell(c) != Rules.Cell.WALL:
				continue
			var at := rules.cell_center(c)
			if x == 0 or z == 0 or x == rules.width - 1 or z == rules.height - 1:
				_frame_piece(poly, at, c, rules, wall_height)
			else:
				_block(poly, at, cell, wall_height, x * 7 + z * 13)
	poly.commit(parent)


## Rahmen aus dicken Brettern; oben eine Sitzleiste, in den Ecken gelbe Kappen.
static func _frame_piece(poly: LowPoly, at: Vector3, c: Vector2i, rules: Rules, height: float) -> void:
	var cell := Rules.CELL
	var corner := (c.x == 0 or c.x == rules.width - 1) and (c.y == 0 or c.y == rules.height - 1)
	var along_x := c.y == 0 or c.y == rules.height - 1
	var tone := FRAME.darkened(0.1 * (((c.x + c.y) / 3) % 2))
	poly.block(Vector3(cell, height, cell), at + Vector3(0, height / 2.0, 0), tone.darkened(0.12))
	if corner:
		poly.block(Vector3(cell + 0.16, 0.16, cell + 0.16), at + Vector3(0, height + 0.02, 0), Color(0.93, 0.74, 0.3))
		poly.cone(0.2, 0.2, 0.06, at + Vector3(0, height + 0.1, 0), Color(0.75, 0.75, 0.8), 8)
		return
	for k in 3: # drei Bretter nebeneinander
		var side := (k - 1) * cell / 3.0
		var size := Vector3(cell, 0.1, cell / 3.0 - 0.04) if along_x else Vector3(cell / 3.0 - 0.04, 0.1, cell)
		poly.block(size, at + Vector3(0 if along_x else side, height + 0.01, side if along_x else 0), tone.lightened(0.12 + 0.05 * k))
	if (c.x + c.y) % 3 == 0:
		for side: float in [-0.5, 0.0, 0.5]:
			poly.block(Vector3(0.09, 0.03, 0.09), at + Vector3(0.6 if along_x else side, height + 0.07, side if along_x else 0.6), Color(0.35, 0.3, 0.3))


## Bauklotz mit abgesetzter, bemalter Oberseite und einem hellen Zeichen.
static func _block(poly: LowPoly, at: Vector3, cell: float, height: float, pick: int) -> void:
	var paint: Color = PAINTS[pick % PAINTS.size()]
	poly.block(Vector3(cell - 0.04, height, cell - 0.04), at + Vector3(0, height / 2.0, 0), BLOCK.darkened(0.06 * (pick % 3)))
	poly.block(Vector3(cell - 0.02, 0.2, cell - 0.02), at + Vector3(0, height * 0.42, 0), paint.darkened(0.08))
	poly.block(Vector3(cell - 0.3, 0.05, cell - 0.3), at + Vector3(0, height + 0.02, 0), paint)
	var mark := BLOCK.lightened(0.45)
	var top := at + Vector3(0, height + 0.045, 0)
	match pick % 4:
		0:
			poly.cone(0.36, 0.36, 0.02, top, mark, 14)
		1:
			poly.cone(0.46, 0.46, 0.02, top, mark, 3)
		2:
			for i in 5:
				var a := TAU * i / 5.0
				var b := TAU * (i + 0.5) / 5.0
				var d := TAU * (i - 0.5) / 5.0
				var up := top + Vector3.UP * 0.02
				poly.quad(up, up + Vector3(cos(d), 0, sin(d)) * 0.19, up + Vector3(cos(a), 0, sin(a)) * 0.48, up + Vector3(cos(b), 0, sin(b)) * 0.19, mark)
		_:
			poly.block(Vector3(0.6, 0.03, 0.6), top, mark, Vector3(0, PI / 4.0, 0))


## Pappkarton mit Klebeband (Fuß im Ursprung).
static func crate_mesh(height: float) -> ArrayMesh:
	if _crate_mesh:
		return _crate_mesh
	var poly := LowPoly.new(9)
	var size := Rules.CELL - 0.1
	poly.block(Vector3(size, height, size), Vector3(0, height / 2.0, 0), CARD)
	for side: float in [-1.0, 1.0]: # Deckelklappen, einen Spalt offen
		poly.block(Vector3(size, 0.04, size / 2.0 - 0.03), Vector3(0, height + 0.03, side * size * 0.255), CARD.lightened(0.14), Vector3(side * 0.05, 0, 0))
		poly.block(Vector3(0.24, 0.3, 0.02), Vector3(0, height - 0.13, side * (size / 2.0 + 0.005)), TAPE)
		for x: float in [-0.42, 0.42]: # Pfeile „hier oben“
			poly.block(Vector3(0.05, 0.26, 0.02), Vector3(x, height * 0.42, side * (size / 2.0 + 0.005)), CARD.darkened(0.5))
			for tilt: float in [-0.7, 0.7]:
				poly.block(Vector3(0.05, 0.15, 0.02), Vector3(x + tilt * 0.075, height * 0.42 + 0.09, side * (size / 2.0 + 0.006)), CARD.darkened(0.5), Vector3(0, 0, tilt))
	poly.block(Vector3(0.24, 0.02, size + 0.02), Vector3(0, height + 0.065, 0), TAPE)
	var holder := Node3D.new()
	_crate_mesh = poly.commit(holder).mesh
	holder.free()
	return _crate_mesh


# --- Garten ----------------------------------------------------------------------------------

func _garden(extent: Vector2) -> void:
	var lawn := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(180, 140)
	lawn.mesh = plane
	lawn.position.y = -0.02
	lawn.material_override = SurfaceMaterial.make(LAWN.darkened(0.12), SurfaceMaterial.Kind.GRASS)
	add_child(lawn)
	var poly := LowPoly.new(4711)
	var rng := poly.rng
	var half := extent / 2.0
	for i in 620: # Grasbüschel, am Rahmen am dichtesten
		var far := pow(rng.randf(), 1.6) * 15.0 + 0.7
		var at := _around(half, far, rng)
		var tall := rng.randf_range(0.7, 1.7)
		var green := LAWN.lightened(rng.randf() * 0.18) if i % 3 else Color(0.32, 0.56, 0.26)
		for k in 3:
			var a := rng.randf() * TAU
			var out := Vector3(cos(a), 0, sin(a))
			var side := Vector3(-out.z, 0, out.x) * 0.1
			var middle := at + out * 0.18 + Vector3.UP * tall * 0.6
			var tip := at + out * 0.6 + Vector3.UP * tall
			for turn: float in [1.0, -1.0]:
				poly.tri(at - side * turn, middle, at + side * turn, green.darkened(0.12))
				poly.tri(at + side * turn, middle, tip, green)
	for i in 34: # Gänseblümchen und Klee
		var at := _around(half, rng.randf_range(1.4, 13.0), rng)
		var tall := rng.randf_range(0.9, 1.8)
		poly.cone(0.06, 0.05, tall, at, Color(0.36, 0.6, 0.28), 5)
		var top := at + Vector3.UP * tall
		var petal: Color = [Color(1, 1, 1), Color(1.0, 0.86, 0.35), Color(1.0, 0.7, 0.82)][i % 3]
		for k in 9:
			var a := TAU * k / 9.0
			poly.block(Vector3(0.42, 0.04, 0.17), top + Vector3(cos(a), 0, sin(a)) * 0.34, petal, Vector3(0, -a, 0.18))
		poly.rock(Vector3(0.19, 0.12, 0.19), top + Vector3.UP * 0.03, Color(1.0, 0.76, 0.2), 0.05, 8)
	poly.commit(self)


## Zufälliger Ort im Abstand far um das Rechteck half.
func _around(half: Vector2, far: float, rng: RandomNumberGenerator) -> Vector3:
	var along := rng.randf_range(-1.0, 1.0)
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	if rng.randf() < half.x / (half.x + half.y):
		return Vector3(along * (half.x + far), 0, side * (half.y + far))
	return Vector3(side * (half.x + far), 0, along * (half.y + far))


func _toys(extent: Vector2) -> void:
	var poly := LowPoly.new(12)
	var half := extent / 2.0
	# Eimer voll Sand mit Schaufel
	var pail := Vector3(-half.x - 3.0, 0, -half.y * 0.45)
	poly.cone(1.05, 1.45, 2.1, pail, Color(0.9, 0.3, 0.3), 16)
	poly.cone(1.55, 1.55, 0.2, pail + Vector3.UP * 2.05, Color(0.98, 0.92, 0.85), 16)
	poly.rock(Vector3(1.35, 0.55, 1.35), pail + Vector3.UP * 2.2, Color(0.94, 0.79, 0.54), 0.06, 12)
	poly.block(Vector3(0.24, 2.6, 0.24), pail + Vector3(0.35, 3.2, 0), Color(0.3, 0.6, 0.95), Vector3(0.2, 0, -0.35))
	poly.block(Vector3(0.95, 0.22, 0.3), pail + Vector3(0.82, 4.4, 0.26), Color(0.3, 0.6, 0.95), Vector3(0.2, 0, -0.35))
	# Sandburg
	var castle := Vector3(half.x + 3.3, 0, -half.y * 0.5)
	var sand := Color(0.93, 0.76, 0.5)
	poly.block(Vector3(3.0, 1.2, 2.6), castle + Vector3.UP * 0.6, sand.darkened(0.06))
	for x: float in [-1.4, 1.4]:
		for z: float in [-1.2, 1.2]:
			poly.cone(0.62, 0.52, 1.8, castle + Vector3(x, 0, z), sand, 9)
			poly.cone(0.62, 0.0, 0.7, castle + Vector3(x, 1.8, z), sand.darkened(0.12), 9)
	poly.cone(0.75, 0.6, 2.6, castle, sand.lightened(0.05), 10)
	poly.block(Vector3(0.07, 1.3, 0.07), castle + Vector3.UP * 3.1, Color(0.9, 0.9, 0.92))
	poly.block(Vector3(0.75, 0.45, 0.05), castle + Vector3(0.4, 3.5, 0), Color(1.0, 0.45, 0.4))
	# Ball mit Streifen
	var ball := Vector3(half.x + 2.9, 1.5, half.y * 0.35)
	for k in 8:
		var stripe: Color = [Color(1, 0.95, 0.9), Color(0.95, 0.4, 0.4), Color(1, 0.95, 0.9), Color(0.35, 0.65, 0.95)][k % 4]
		for r in 6:
			var corners: Array = []
			for pair: Array in [[r, k], [r, k + 1], [r + 1, k + 1], [r + 1, k]]:
				var v: float = PI * pair[0] / 6.0
				var u: float = TAU * pair[1] / 8.0
				corners.append(ball + Vector3(sin(v) * cos(u), cos(v), sin(v) * sin(u)).rotated(Vector3.RIGHT, 0.5) * 1.5)
			poly.quad(corners[0], corners[1], corners[2], corners[3], stripe)
	# Gießkanne
	var can := Vector3(-half.x - 3.2, 0, half.y * 0.45)
	var teal := Color(0.3, 0.72, 0.68)
	poly.cone(1.15, 1.0, 1.9, can, teal, 14)
	poly.cone(1.06, 1.06, 0.14, can + Vector3.UP * 1.85, teal.lightened(0.25), 14)
	poly.cone(0.26, 0.18, 2.2, can + Vector3(0.7, 0.5, 0), teal.darkened(0.1), 8, Vector3(0, 0, -0.75))
	poly.cone(0.2, 0.55, 0.4, can + Vector3(2.2, 2.1, 0), teal.lightened(0.25), 10, Vector3(0, 0, -0.75))
	for k in 6:
		var a := lerpf(-1.2, 1.2, k / 5.0)
		poly.block(Vector3(0.2, 0.55, 0.25), can + Vector3(-1.05 - cos(a) * 0.65, 1.1 + sin(a) * 0.8, 0), teal.darkened(0.1), Vector3(0, 0, a))
	# Lose Bauklötze hinten und vorn
	for i in 7:
		var x := lerpf(-half.x * 0.8, half.x * 0.8, i / 6.0) + poly.rng.randf_range(-0.8, 0.8)
		var at := Vector3(x, 0.55, -half.y - poly.rng.randf_range(2.0, 4.6))
		var paint: Color = PAINTS[i % PAINTS.size()].lightened(0.08)
		if i % 2:
			poly.block(Vector3.ONE * 1.1, at, paint, Vector3(0, i * 0.7, 0))
			poly.block(Vector3(0.7, 0.03, 0.7), at + Vector3.UP * 0.56, BLOCK.lightened(0.4), Vector3(0, i * 0.7, 0))
		else:
			poly.cone(0.62, 0.62, 1.2, at - Vector3.UP * 0.55, paint, 14)
	# Marienkäfer und Schnecke am Rahmen
	var bug := Vector3(half.x * 0.35, 0.3, half.y + 1.6)
	poly.rock(Vector3(0.62, 0.45, 0.75), bug, Color(0.92, 0.22, 0.2), 0.0, 12)
	poly.rock(Vector3(0.34, 0.3, 0.3), bug + Vector3(0, 0, -0.7), Color(0.1, 0.09, 0.12), 0.0, 8)
	poly.block(Vector3(0.05, 0.05, 1.2), bug + Vector3(0, 0.42, 0.05), Color(0.1, 0.09, 0.12))
	for spot: Vector2 in [Vector2(-0.3, -0.25), Vector2(0.3, -0.25), Vector2(-0.33, 0.25), Vector2(0.33, 0.25)]:
		poly.rock(Vector3(0.13, 0.05, 0.13), bug + Vector3(spot.x, 0.37, spot.y), Color(0.1, 0.09, 0.12), 0.0, 8)
	var snail := Vector3(-half.x * 0.5, 0, half.y + 1.5)
	poly.rock(Vector3(1.0, 0.2, 0.3), snail + Vector3(0, 0.18, 0), Color(0.85, 0.72, 0.52), 0.05, 9)
	poly.rock(Vector3(0.55, 0.55, 0.32), snail + Vector3(-0.15, 0.72, 0), Color(0.72, 0.45, 0.32), 0.0, 11)
	poly.rock(Vector3(0.3, 0.3, 0.36), snail + Vector3(-0.15, 0.72, 0), Color(0.93, 0.68, 0.42), 0.0, 9)
	for z: float in [-0.12, 0.12]:
		poly.block(Vector3(0.06, 0.5, 0.06), snail + Vector3(0.85, 0.5, z), Color(0.85, 0.72, 0.52), Vector3(0, 0, -0.25))
	poly.commit(self)
