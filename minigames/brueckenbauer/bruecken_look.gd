extends RefCounted
## Aussehen von „Brückenbauer“, alles aus Code: Schlucht mit Fluss, Felskanten, je Spieler eine
## Fahrspur mit Brückenraster, Bauteile aus Holz und der Laster in Spielerfarbe.
## Alle Materialien entstehen beim Laden; später werden nur fertige Materialien getauscht.

const Rules := preload("res://minigames/brueckenbauer/bruecken_rules.gd")

## Der Fluss liegt so tief, Grund darunter.
const WATER_Y := -3.9
const GROUND_Y := -Rules.ROWS * Rules.CELL_H
## Laster: Länge, Mitte der Ladefläche hinter der Fahrerkabine.
const TRUCK_LENGTH := 3.6
## Bauteile: Fachwerk vorn/hinten so weit von der Mitte, Pfostenstärke, Größe der Knotenbleche
## (je Teil die Hälfte), Oberkante des Fachwerks direkt unter der Fahrbahn (reicht ins Brett).
const TRUSS_Z := Rules.ROAD_WIDTH / 2.0 - 0.15
const POST := 0.2
const JOINT := 0.26
const DECK_JOIN_Y := -0.15
## Widerlager am Ufer stehen so weit seitlich über die Fahrbahn hinaus.
const ABUTMENT_OVERHANG := 0.2

var wood_ok: Material
var wood_good: Material
var wood_warn: Material
var wood_bad: Material
var cut_material: Material
var metal_material: Material
var _metal_meshes: Dictionary = {} # Grundformen der Bleche und Bolzen (_MetalParts)
var grid_material: Material
var hover_material: Material
var hover_bad_material: Material
## Geisterbild beim Bauen: hält / wackelt / bricht / zu wenig Holz; Loch in der Fahrbahn.
var ghost_good: Material
var ghost_warn: Material
var ghost_bad: Material
var ghost_poor: Material
var hole_material: Material
var ghost_node: Node3D
var hole_marks: Array[MeshInstance3D] = []
var stone: Material
var grid_node: Node3D
var hover: MeshInstance3D
var water: MeshInstance3D
var width_z := 0.0


func _init() -> void:
	wood_ok = SurfaceMaterial.make(Color(0.62, 0.43, 0.24), SurfaceMaterial.Kind.WOOD)
	wood_good = SurfaceMaterial.make(Color(0.36, 0.72, 0.3), SurfaceMaterial.Kind.WOOD)
	wood_warn = SurfaceMaterial.make(Color(0.92, 0.76, 0.18), SurfaceMaterial.Kind.WOOD)
	wood_bad = SurfaceMaterial.make(Color(0.85, 0.25, 0.16), SurfaceMaterial.Kind.WOOD)
	cut_material = _flat(Color(0.12, 0.04, 0.03))
	var steel := _flat(Color(0.3, 0.31, 0.34))
	steel.metallic = 0.6
	steel.roughness = 0.45
	metal_material = steel
	stone = SurfaceMaterial.make(Color(0.5, 0.46, 0.42), SurfaceMaterial.Kind.STONE)
	grid_material = _clear(Color(1.0, 1.0, 1.0, 0.35))
	hover_material = _clear(Color(1.0, 0.9, 0.2, 0.35))
	hover_bad_material = _clear(Color(1.0, 0.2, 0.1, 0.35))
	ghost_good = _clear(Color(0.4, 1.0, 0.4, 0.5))
	ghost_warn = _clear(Color(1.0, 0.85, 0.2, 0.55))
	ghost_bad = _clear(Color(1.0, 0.25, 0.15, 0.55))
	ghost_poor = _clear(Color(0.6, 0.6, 0.6, 0.35))
	hole_material = _clear(Color(1.0, 0.15, 0.1, 0.3))


static func _flat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material


static func _clear(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


static func box(parent: Node3D, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	parent.add_child(node)
	return node


## Schlucht, Fluss, Felsen und Bäume. lanes: Anzahl der Brücken.
func build(world: Node3D, lanes: int) -> void:
	var span := Rules.COLS * Rules.CELL
	width_z = maxf(lanes, 1) * Rules.LANE_GAP + 140.0
	var grass := SurfaceMaterial.make(Color(0.36, 0.55, 0.25), SurfaceMaterial.Kind.GRASS)
	var dirt := SurfaceMaterial.make(Color(0.42, 0.34, 0.26), SurfaceMaterial.Kind.DIRT)
	# Zwei Felskanten mit Wiese oben, dazwischen der Fluss
	for side: float in [-1.0, 1.0]:
		var center_x := span / 2.0 + side * (span / 2.0 + 70.0)
		box(world, Vector3(140.0, 9.0, width_z), Vector3(center_x, -4.5 - 0.15, 0.0), stone)
		box(world, Vector3(140.0, 0.3, width_z), Vector3(center_x, -0.15, 0.0), grass)
	box(world, Vector3(span + 2.0, 1.0, width_z), Vector3(span / 2.0, GROUND_Y - 0.5, 0.0), dirt)
	var water_material := StandardMaterial3D.new()
	water_material.albedo_color = Color(0.16, 0.42, 0.6)
	water_material.roughness = 0.45
	water = box(world, Vector3(span + 0.2, 0.1, width_z), Vector3(span / 2.0, WATER_Y, 0.0), water_material)
	# Felsbrocken im Fluss und Bäume auf den Wiesen, überall gleich (feste Saat)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2127
	var leaves := SurfaceMaterial.make(Color(0.2, 0.42, 0.2), SurfaceMaterial.Kind.FOLIAGE)
	var bark := SurfaceMaterial.make(Color(0.35, 0.24, 0.15), SurfaceMaterial.Kind.WOOD)
	for i in int(width_z / 3.0):
		var z := -width_z / 2.0 + rng.randf() * width_z
		var size := rng.randf_range(0.5, 1.2)
		var rock_x := rng.randf_range(0.5, span - 0.5)
		var rock_turn := Vector3(rng.randf(), rng.randf() * TAU, rng.randf())
		if _on_road(rock_x, z, lanes):
			continue
		var rock := box(world, Vector3.ONE * size, Vector3(rock_x, GROUND_Y + 0.2, z), stone)
		rock.rotation = rock_turn
	for i in 260:
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := span / 2.0 + side * (span / 2.0 + rng.randf_range(4.0, 45.0))
		var z := rng.randf_range(-45.0, 45.0)
		if _on_road(x, z, lanes):
			continue
		var height := rng.randf_range(2.5, 4.5)
		var trunk := CylinderMesh.new()
		trunk.top_radius = 0.15
		trunk.bottom_radius = 0.2
		trunk.height = height * 0.4
		var trunk_node := MeshInstance3D.new()
		trunk_node.mesh = trunk
		trunk_node.material_override = bark
		trunk_node.position = Vector3(x, height * 0.2, z)
		world.add_child(trunk_node)
		var crown := CylinderMesh.new()
		crown.top_radius = 0.0
		crown.bottom_radius = height * 0.28
		crown.height = height * 0.75
		var crown_node := MeshInstance3D.new()
		crown_node.mesh = crown
		crown_node.material_override = leaves
		crown_node.position = Vector3(x, height * 0.4 + height * 0.37, z)
		world.add_child(crown_node)
	# Raster der gerade gezeigten Brücke (wird dorthin geschoben) und Markierung unter der Maus
	grid_node = Node3D.new()
	world.add_child(grid_node)
	var front := Rules.ROAD_WIDTH / 2.0 + 0.02
	for col in Rules.COLS + 1:
		box(grid_node, Vector3(0.03, Rules.ROWS * Rules.CELL_H, 0.03), Vector3(col * Rules.CELL,
				-Rules.ROWS * Rules.CELL_H / 2.0, front), grid_material)
	for row in Rules.ROWS + 1:
		box(grid_node, Vector3(span, 0.03, 0.03), Vector3(span / 2.0, -row * Rules.CELL_H, front), grid_material)
	# Löcher in der Fahrbahn: rote Platte, solange dort kein Brett liegt
	for col in Rules.COLS:
		var mark := box(grid_node, Vector3(Rules.CELL - 0.1, 0.06, Rules.ROAD_WIDTH), Vector3((col + 0.5) * Rules.CELL,
				-0.03, 0.0), hole_material)
		mark.visible = false
		hole_marks.append(mark)
	hover = box(world, Vector3(Rules.CELL, Rules.CELL_H, Rules.ROAD_WIDTH + 0.1), Vector3.ZERO, hover_material)
	hover.visible = false
	ghost_node = Node3D.new()
	world.add_child(ghost_node)


## Steht ein Baum hier auf einer Straße (oder neben ihr, wo die Laster fahren)?
static func _on_road(x: float, z: float, lanes: int) -> bool:
	if x > -16.0 and x < Rules.COLS * Rules.CELL + 16.0:
		for lane in lanes:
			if absf(z - Rules.lane_z(lane, lanes)) < Rules.ROAD_WIDTH:
				return true
	return false


## Fahrspur einer Brücke: Straße auf beiden Felskanten, Widerlager und ein Pfosten in Spielerfarbe.
func build_lane(world: Node3D, z: float, color: Color) -> Node3D:
	var lane := Node3D.new()
	lane.position.z = z
	world.add_child(lane)
	var span := Rules.COLS * Rules.CELL
	var asphalt := _flat(Color(0.25, 0.25, 0.27))
	for side: float in [-1.0, 1.0]:
		var x := span / 2.0 + side * (span / 2.0 + 7.0)
		box(lane, Vector3(14.0, 0.06, Rules.ROAD_WIDTH), Vector3(x, 0.03, 0.0), asphalt)
		box(lane, Vector3(0.5, 0.5, Rules.ROAD_WIDTH + ABUTMENT_OVERHANG * 2.0), Vector3(span / 2.0 + side * (span / 2.0 + 0.25),
				-0.25, 0.0), stone)
	var post_material := _flat(color)
	for side: float in [-1.0, 1.0]:
		box(lane, Vector3(0.18, 1.1, 0.18), Vector3(-0.4, 0.55, side * (Rules.ROAD_WIDTH / 2.0 + 0.15)), post_material)
	return lane


## Ein Bauteil als Knoten (Mitte des Feldes ist der Ursprung). Damit die Brücke wie ein Stück
## aussieht, reicht jedes Teil genau bis an die Rasterlinien: Bretter und Balken stoßen
## aneinander, Pfosten stehen mittig auf der Linie, das Fachwerk direkt unter der Fahrbahn reicht
## hinauf bis unter die Bretter. Jedes Teil trägt an seinen Ecken die eigene Hälfte (bzw. das
## eigene Viertel) eines Knotenblechs mit Bolzen; liegen Nachbarn an, ergeben die Stücke ein
## ganzes Blech. Am Ufer sitzen Laschen bzw. Felsanker, unten Fußplatten. Alles Metall hängt am
## Teil selbst, fällt also mit ihm.
func make_piece(row: int, col: int, part: int, sawn: bool) -> Node3D:
	var node := Node3D.new()
	var center := Rules.cell_center(row, col)
	node.position = Vector3(center.x, center.y, 0.0)
	var half := Rules.CELL / 2.0
	var h := Rules.CELL_H
	var metal := _MetalParts.new(_metal_meshes)
	var road := Rules.ROAD_WIDTH / 2.0
	if row == 0:
		var thick := 0.42 if part == Rules.Part.BEAM else 0.2
		var top := h / 2.0
		box(node, Vector3(Rules.CELL, thick, Rules.ROAD_WIDTH), Vector3(0, top - thick / 2.0, 0), wood_ok)
		# Leitplanke an der Seite, damit man Bretter und Balken unterscheidet; Pfosten tragen sie
		if part == Rules.Part.BEAM:
			for side: float in [-1.0, 1.0]:
				var rail_z := side * (road - 0.05)
				box(node, Vector3(Rules.CELL, 0.12, 0.1), Vector3(0, top + 0.25, rail_z), wood_ok)
				for end: float in [-1.0, 1.0]:
					box(node, Vector3(0.1, 0.3, 0.08), Vector3(end * (half - 0.12), top + 0.13, rail_z), wood_ok)
		if sawn:
			box(node, Vector3(0.12, thick + 0.04, Rules.ROAD_WIDTH + 0.04), Vector3(0.1, top - thick / 2.0, 0), cut_material)
		# Stoßlaschen an beiden Enden, außen an der Fahrbahn; am Ufer eine Lasche bis aufs Widerlager
		var plate_top := top + 0.02
		var plate_bottom := top - thick - 0.06
		var plate_y := (plate_top + plate_bottom) / 2.0
		for end: float in [-1.0, 1.0]:
			var shore := (end < 0.0 and col == 0) or (end > 0.0 and col == Rules.COLS - 1)
			for side: float in [-1.0, 1.0]:
				if shore:
					# Lasche umfasst das Fahrbahnende und ist außen am Widerlager festgeschraubt
					var depth := ABUTMENT_OVERHANG + 0.05
					var face := road + ABUTMENT_OVERHANG + 0.03
					metal.add(Vector3(0.75, plate_top - plate_bottom, depth),
							Vector3(end * (half + 0.075), plate_y, side * (face - depth / 2.0)))
					for bx: float in [half - 0.14, half + 0.25]:
						metal.bolt(Vector3(end * bx, plate_y, side * face), side)
				else:
					var face := road + 0.03
					metal.add(Vector3(JOINT, plate_top - plate_bottom, 0.03),
							Vector3(end * (half - JOINT / 2.0), plate_y, side * (face - 0.015)))
					metal.bolt(Vector3(end * (half - JOINT / 2.0), plate_y, side * face), side)
	else:
		# Fachwerk: Pfosten mittig auf beiden Rasterlinien, Gurte oben und unten, eine Diagonale;
		# vorn und hinten. Direkt unter der Fahrbahn reicht es bis unter die Bretter hinauf.
		var top := (DECK_JOIN_Y if row == 1 else -row * h) - center.y
		var bottom := -(row + 1) * h - center.y
		var height := top - bottom
		var mid := (top + bottom) / 2.0
		for side: float in [-1.0, 1.0]:
			var z := side * TRUSS_Z
			# Rechter Pfosten etwas tiefer, damit er sich nicht mit dem linken des Nachbarn deckt
			box(node, Vector3(POST, height, POST), Vector3(-half, mid, z), wood_ok)
			box(node, Vector3(POST, height, POST + 0.02), Vector3(half, mid, z), wood_ok)
			var diagonal := box(node, Vector3(0.18, sqrt(Rules.CELL * Rules.CELL + height * height) - 0.12, 0.16),
					Vector3(0, mid, z), wood_ok)
			diagonal.rotation.z = atan2(Rules.CELL, height) * side
		box(node, Vector3(Rules.CELL, 0.16, Rules.ROAD_WIDTH - 0.3), Vector3(0, top - 0.08, 0), wood_ok)
		box(node, Vector3(Rules.CELL, 0.14, Rules.ROAD_WIDTH - 0.34), Vector3(0, bottom + 0.07, 0), wood_ok)
		if sawn:
			box(node, Vector3(Rules.CELL + 0.06, 0.14, Rules.ROAD_WIDTH + 0.06), Vector3(0, 0.05, 0), cut_material)
		# Knotenbleche: je Ecke das eigene Viertel (außen auf dem Fachwerk) mit Bolzen
		var face := TRUSS_Z + POST / 2.0 + 0.04
		for end: float in [-1.0, 1.0]:
			for edge: float in [top, bottom]:
				var inward := -1.0 if edge == top else 1.0
				for side: float in [-1.0, 1.0]:
					metal.add(Vector3(JOINT, JOINT, 0.03),
							Vector3(end * (half - JOINT / 2.0), edge + inward * JOINT / 2.0, side * (face - 0.015)))
					metal.bolt(Vector3(end * (half - 0.11), edge + inward * 0.11, side * face), side)
		# Am Ufer: Ankerplatten am Fels, wo der Pfosten an der Felswand steht
		for end: float in [-1.0, 1.0]:
			if (end < 0.0 and col == 0) or (end > 0.0 and col == Rules.COLS - 1):
				for edge: float in [top - 0.25, bottom + 0.25]:
					for side: float in [-1.0, 1.0]:
						metal.add(Vector3(0.08, 0.42, POST + 0.3), Vector3(end * (half - 0.04), edge, side * TRUSS_Z))
		# Ganz unten: Fußplatten auf dem Grund
		if row == Rules.ROWS - 1:
			for end: float in [-1.0, 1.0]:
				for side: float in [-1.0, 1.0]:
					metal.add(Vector3(0.22, 0.06, 0.44), Vector3(end * (half - 0.11), bottom + 0.03, side * TRUSS_Z))
	metal.commit(node, metal_material)
	return node


## Sammelt die Metallteile eines Bauteils (Bleche, Bolzen) zu einem einzigen Mesh, damit die vielen
## kleinen Stücke nicht je einen eigenen Knoten brauchen.
## meshes: Ablage für die Grundformen (gehört dem Look, nicht statisch: sonst bleiben sie beim
## Beenden hängen).
class _MetalParts:
	var _meshes: Dictionary
	var _tool := SurfaceTool.new()
	var _empty := true

	func _init(meshes: Dictionary) -> void:
		_meshes = meshes
		_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	func add(size: Vector3, pos: Vector3) -> void:
		var key := "%.3f|%.3f|%.3f" % [size.x, size.y, size.z]
		if not _meshes.has(key):
			var mesh := BoxMesh.new()
			mesh.size = size
			_meshes[key] = mesh
		_tool.append_from(_meshes[key], 0, Transform3D(Basis.IDENTITY, pos))
		_empty = false

	## Bolzenkopf auf einer Fläche, die nach side (±1) in z zeigt.
	func bolt(pos: Vector3, side: float) -> void:
		if not _meshes.has("bolt"):
			var mesh := CylinderMesh.new()
			mesh.top_radius = 0.045
			mesh.bottom_radius = 0.045
			mesh.height = 0.05
			mesh.radial_segments = 6
			mesh.rings = 0
			_meshes["bolt"] = mesh
		_tool.append_from(_meshes["bolt"], 0, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), pos + Vector3(0, 0, side * 0.02)))
		_empty = false

	func commit(parent: Node3D, material: Material) -> void:
		if _empty:
			return
		var node := MeshInstance3D.new()
		node.mesh = _tool.commit()
		node.material_override = material
		node.set_meta("metal", true)
		parent.add_child(node)


## Material für eine Belastung: bis WARN grün, bis 1 gelb, darüber rot; unter 0 naturfarben.
func stress_material(stress: float) -> Material:
	if stress < 0.0:
		return wood_ok
	if not Rules.holds(stress):
		return wood_bad
	return wood_warn if stress > Rules.WARN else wood_good


## Färbt die Holzteile eines Bauteils nach Belastung (siehe stress_material).
## Bleche und Bolzen bleiben Metall.
func tint_piece(node: Node3D, stress: float) -> void:
	_paint(node, stress_material(stress), true)


func _paint(node: Node3D, material: Material, keep_metal := false) -> void:
	for child in node.get_children():
		if child is MeshInstance3D and child.material_override != cut_material \
				and not (keep_metal and child.has_meta("metal")):
			child.material_override = material


## Geisterbild: steps aus Rules.place_steps an der Brücke bei z, gefärbt nach der Belastung danach
## (stresses: je Schritt) oder grau, wenn das Holz nicht reicht. steps leer = keins.
func show_ghost(z: float, steps: Array, stresses: Array, affordable: bool) -> void:
	for child in ghost_node.get_children():
		child.queue_free()
	ghost_node.position.z = z
	for i in steps.size():
		var step: Array = steps[i]
		var piece := make_piece(step[0], step[1], step[2], false)
		piece.scale = Vector3(1.04, 1.04, 1.04)
		var material := ghost_poor
		if affordable:
			var stress: float = stresses[i]
			material = ghost_bad if not Rules.holds(stress) else (ghost_warn if stress > Rules.WARN else ghost_good)
		_paint(piece, material)
		ghost_node.add_child(piece)


## Rote Platten über den Löchern der gezeigten Fahrbahn (holes: je Spalte true/false).
func show_holes(holes: Array) -> void:
	for col in Rules.COLS:
		hole_marks[col].visible = col < holes.size() and holes[col]


## Raster und Markierung an eine Brücke schieben.
func show_grid(z: float, visible: bool) -> void:
	grid_node.position.z = z
	grid_node.visible = visible


func show_hover(z: float, row: int, col: int, bad: bool) -> void:
	if row < 0:
		hover.visible = false
		return
	var center := Rules.cell_center(row, col)
	hover.position = Vector3(center.x, center.y, z)
	hover.material_override = hover_bad_material if bad else hover_material
	hover.visible = true


## Laster in Spielerfarbe, Blick nach +x, Ursprung unten in der Mitte. Gibt [Laster, Sitzplatz].
func build_truck(color: Color) -> Array:
	var truck := Node3D.new()
	var paint := SurfaceMaterial.make(color, SurfaceMaterial.Kind.PLASTER)
	var dark := _flat(Color(0.12, 0.12, 0.14))
	var metal := _flat(Color(0.7, 0.7, 0.72))
	box(truck, Vector3(TRUCK_LENGTH, 0.3, 1.9), Vector3(0, 0.6, 0), dark)
	box(truck, Vector3(0.9, 0.8, 1.9), Vector3(1.3, 1.15, 0), paint) # Motorhaube
	box(truck, Vector3(1.9, 1.2, 2.0), Vector3(-0.85, 1.35, 0), paint) # Ladekiste
	box(truck, Vector3(0.12, 1.25, 1.9), Vector3(0.12, 1.35, 0), metal) # Rückwand der Kabine
	box(truck, Vector3(1.05, 0.12, 2.0), Vector3(0.62, 2.45, 0), paint) # Dach
	for side: float in [-1.0, 1.0]:
		box(truck, Vector3(0.1, 1.0, 0.1), Vector3(1.1, 1.95, side * 0.93), metal)
		box(truck, Vector3(0.1, 1.0, 0.1), Vector3(0.15, 1.95, side * 0.93), metal)
		box(truck, Vector3(0.1, 0.18, 0.3), Vector3(1.78, 1.05, side * 0.65), _flat(Color(1.0, 0.95, 0.6)))
		for x: float in [-1.1, 1.15]:
			var wheel := CylinderMesh.new()
			wheel.top_radius = 0.4
			wheel.bottom_radius = 0.4
			wheel.height = 0.32
			var node := MeshInstance3D.new()
			node.mesh = wheel
			node.material_override = dark
			node.rotation.x = PI / 2.0
			node.position = Vector3(x, 0.4, side * 0.95)
			truck.add_child(node)
	var seat := Node3D.new()
	seat.position = Vector3(0.6, 0.65, 0)
	truck.add_child(seat)
	return [truck, seat]
