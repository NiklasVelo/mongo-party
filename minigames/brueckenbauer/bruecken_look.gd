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

var wood_ok: Material
var wood_good: Material
var wood_warn: Material
var wood_bad: Material
var cut_material: Material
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
		box(lane, Vector3(0.5, 0.5, Rules.ROAD_WIDTH + 0.4), Vector3(span / 2.0 + side * (span / 2.0 + 0.25),
				-0.25, 0.0), stone)
	var post_material := _flat(color)
	for side: float in [-1.0, 1.0]:
		box(lane, Vector3(0.18, 1.1, 0.18), Vector3(-0.4, 0.55, side * (Rules.ROAD_WIDTH / 2.0 + 0.15)), post_material)
	return lane


## Ein Bauteil als Knoten (Mitte des Feldes ist der Ursprung).
func make_piece(row: int, col: int, part: int, sawn: bool) -> Node3D:
	var node := Node3D.new()
	var center := Rules.cell_center(row, col)
	node.position = Vector3(center.x, center.y, 0.0)
	var w := Rules.CELL - 0.04
	var h := Rules.CELL_H
	if row == 0:
		var thick := 0.42 if part == Rules.Part.BEAM else 0.2
		var top := h / 2.0
		box(node, Vector3(w, thick, Rules.ROAD_WIDTH), Vector3(0, top - thick / 2.0, 0), wood_ok)
		# Leitplanken-Pfosten an der Seite, damit man Bretter und Balken unterscheidet
		if part == Rules.Part.BEAM:
			for side: float in [-1.0, 1.0]:
				box(node, Vector3(w, 0.12, 0.1), Vector3(0, top + 0.25, side * (Rules.ROAD_WIDTH / 2.0 - 0.05)), wood_ok)
		if sawn:
			box(node, Vector3(0.12, thick + 0.04, Rules.ROAD_WIDTH + 0.04), Vector3(0.1, top - thick / 2.0, 0), cut_material)
	else:
		# Fachwerk: zwei Pfosten und eine Diagonale, vorn und hinten
		for side: float in [-1.0, 1.0]:
			var z := side * (Rules.ROAD_WIDTH / 2.0 - 0.15)
			box(node, Vector3(0.2, h, 0.2), Vector3(-w / 2.0 + 0.1, 0, z), wood_ok)
			box(node, Vector3(0.2, h, 0.2), Vector3(w / 2.0 - 0.1, 0, z), wood_ok)
			var diagonal := box(node, Vector3(0.18, sqrt(w * w + h * h) - 0.2, 0.16), Vector3(0, 0, z), wood_ok)
			diagonal.rotation.z = atan2(w, h) * side
		box(node, Vector3(w, 0.16, Rules.ROAD_WIDTH - 0.3), Vector3(0, h / 2.0 - 0.08, 0), wood_ok)
		if sawn:
			box(node, Vector3(w + 0.06, 0.14, Rules.ROAD_WIDTH + 0.06), Vector3(0, 0.05, 0), cut_material)
	return node


## Material für eine Belastung: bis WARN grün, bis 1 gelb, darüber rot; unter 0 naturfarben.
func stress_material(stress: float) -> Material:
	if stress < 0.0:
		return wood_ok
	if not Rules.holds(stress):
		return wood_bad
	return wood_warn if stress > Rules.WARN else wood_good


## Färbt die Holzteile eines Bauteils nach Belastung (siehe stress_material).
func tint_piece(node: Node3D, stress: float) -> void:
	_paint(node, stress_material(stress))


func _paint(node: Node3D, material: Material) -> void:
	for child in node.get_children():
		if child is MeshInstance3D and child.material_override != cut_material:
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
