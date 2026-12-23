extends RefCounted
## Baut eine Jump-and-Run-Strecke aus Abschnitten. Die Strecke verläuft Richtung -Z:
## Start bei z = 0, das Ziel liegt bei finish_z. Zwischen den Abschnitten liegt jeweils
## eine Checkpoint-Plattform mit Fahne.
##
## Abschnitte (siehe Courses):
##   ["steps", Anzahl, Anstieg, Seitenversatz]       Trittsteine
##   ["pillars", Anzahl, Seitenversatz]               schmale Säulen im Zickzack
##   ["movers_x", Anzahl, Weite, Periode]             seitlich fahrende Plattformen
##   ["movers_y", Anzahl, Weite, Periode]             Aufzüge (hoch/runter)
##   ["beam", Länge, Drehbalken]                      schmaler Steg mit Drehbalken
##   ["sweeper", Radius, Tempo, Balken]               runde Plattform mit Kreiselbalken
##   ["crumble", Anzahl]                              Platten, die nach Betreten wegfallen
##   ["stairs", Anzahl, Anstieg]                      Treppe aus Blöcken
##   ["tiny", Anzahl, Seitenversatz]                  sehr kleine Säulen (kaum Standfläche)
##   ["orbit", Radius, Tempo, Plattformen]            Plattformen kreisen um eine Mittelsäule

const Scenery := preload("res://minigames/jump_and_run/kulisse.gd")
const PlateShader := preload("res://minigames/jump_and_run/platte.gdshader")

## Aussehen einer Plattform (platte.gdshader, kind)
enum Look { FIXED, MOVING, CRUMBLING }

## Abstand zwischen zwei Plattformen (Kante zu Kante)
const GAP := 2.2
## Höhe der Drehbalken über der Lauffläche (zum Drüberspringen)
const BAR_HEIGHT := 0.5
const BAR_THICK := 0.35
## Dicke der hellen Deckplatte auf jeder Plattform
const CAP := 0.14
## Höhenversatz der Säulen im Zickzack
const PILLAR_DY: Array[float] = [0.0, 0.5, -0.3, 0.6, 0.0, -0.4]

# --- Ergebnis (wird von der Minispiel-Szene gelesen) ---------------------------------
## Checkpoints: [{ "pos": Vector3 (Mitte Oberseite), "rect": Rect2 (x/z), "flag": Node3D }]
var checkpoints: Array = []
## Mittelpunkte aller Plattformen in Laufrichtung (für Testbots)
var path: Array[Vector3] = []
## Bewegte Plattformen: [{ "body": AnimatableBody3D, "base": Vector3, "axis": Vector3, "amp", "period", "phase" }]
## oder kreisend: [{ "body", "center": Vector3, "radius", "speed" (rad/s), "phase" }]
var movers: Array = []
## Drehbalken: [{ "node": Node3D, "center": Vector3 (Höhe Balken), "length", "speed", "angle0" }]
var spinners: Array = []
## Bröckelnde Platten: [{ "body": StaticBody3D, "rect": Rect2, "top": float }]
var crumbles: Array = []
var finish_rect := Rect2()
var finish_y := 0.0
var finish_z := 0.0
## Mitte der Ziellinie (Oberseite), dort steht der Zielbogen der Kulisse
var finish_line := Vector3.ZERO
## Tiefster Punkt der Strecke (Oberseite)
var min_y := 0.0

var _parent: Node3D
var _theme: Dictionary
var _z := 0.0
var _y := 0.0
var _x := 0.0
var _count := 0
var _materials: Dictionary = {}
var _undersides := 0


func build(parent: Node3D, course: Dictionary) -> void:
	_parent = parent
	_theme = course
	# Start
	_platform(Vector3(0, 0, -1), Vector3(9, 1, 8), _theme["accent"])
	_z = -5.0
	_checkpoint_marker(Vector3(0, 0, -1), Rect2(-4.5, -5, 9, 8), false)
	var sections: Array = course["sections"]
	for i in sections.size():
		_section(sections[i])
		if i < sections.size() - 1:
			_rest_platform()
	_finish()


func _section(s: Array) -> void:
	match s[0]:
		"steps": _steps(s[1], s[2], s[3])
		"pillars": _pillars(s[1], s[2])
		"movers_x": _movers(s[1], s[2], s[3], Vector3.RIGHT)
		"movers_y": _movers(s[1], s[2], s[3], Vector3.UP)
		"beam": _beam(s[1], s[2])
		"sweeper": _sweeper(s[1], s[2], s[3])
		"crumble": _crumble(s[1])
		"stairs": _stairs(s[1], s[2])
		"tiny": _tiny_pillars(s[1], s[2])
		"orbit": _orbit(s[1], s[2], s[3])


# --- Abschnitte --------------------------------------------------------------------------

func _steps(count: int, rise: float, shift: float) -> void:
	for i in count:
		var size := Vector3(3, 0.8, 3)
		var side := 1.0 if i % 2 == 0 else -1.0
		_y += rise
		_place(Vector3(_x + side * shift, _y, 0), size, GAP)


func _pillars(count: int, shift: float) -> void:
	for i in count:
		var side := 1.0 if i % 2 == 0 else -1.0
		var dy := PILLAR_DY[i % PILLAR_DY.size()]
		_place(Vector3(_x + side * shift, _y + dy, 0), Vector3(1.8, 6.0, 1.8), 2.0)
	_y += PILLAR_DY[(count - 1) % PILLAR_DY.size()]


func _movers(count: int, amp: float, period: float, axis: Vector3) -> void:
	for i in count:
		var size := Vector3(3, 0.6, 3)
		var center_z := _z - GAP - size.z / 2.0
		var base := Vector3(_x, _y, center_z)
		var body := AnimatableBody3D.new()
		body.sync_to_physics = true
		_add_shape(body, size, _theme["accent"] if i % 2 == 0 else _theme["main"], Look.MOVING)
		body.position = base - Vector3(0, size.y / 2.0, 0)
		_parent.add_child(body)
		movers.append({ "body": body, "base": body.position, "axis": axis, "amp": amp,
				"period": period, "phase": PI * i })
		path.append(base)
		_z = center_z - size.z / 2.0
		min_y = minf(min_y, _y - (amp if axis == Vector3.UP else 0.0))


func _beam(length: float, bar_count: int) -> void:
	var start_z := _z - GAP
	var center := Vector3(_x, _y, start_z - length / 2.0)
	_platform(center, Vector3(1.3, 0.6, length), _theme["main"])
	for i in bar_count:
		var z := start_z - length * (i + 1) / (bar_count + 1)
		_spinner(Vector3(_x, _y, z), 2.6, 1.8 if i % 2 == 0 else -2.1, float(i))
	path.append(Vector3(_x, _y, start_z - 1.0))
	path.append(Vector3(_x, _y, start_z - length + 1.0))
	_z = start_z - length


func _sweeper(radius: float, speed: float, bars: int) -> void:
	var center := Vector3(_x, _y, _z - GAP - radius)
	var body := _round_platform(center, radius)
	body.name = "Sweeper"
	# Mittelsäule
	_platform(center + Vector3(0, 2.2, 0), Vector3(0.9, 2.2, 0.9), _theme["accent"], false)
	for i in bars:
		_spinner(center, radius, speed, TAU * i / bars, false)
	path.append(center + Vector3(0, 0, radius * 0.5))
	path.append(center + Vector3(0, 0, -radius * 0.5))
	_z = center.z - radius


func _crumble(count: int) -> void:
	for i in count:
		var side := 1.0 if i % 2 == 0 else -1.0
		var size := Vector3(2.6, 0.5, 2.6)
		var center := Vector3(_x + side * 1.1, _y, _z - 1.4 - size.z / 2.0)
		var body := _platform(center, size, _theme["crumble"], true, Look.CRUMBLING)
		crumbles.append({ "body": body, "top": _y,
				"rect": Rect2(center.x - size.x / 2.0, center.z - size.z / 2.0, size.x, size.z) })
		_z = center.z - size.z / 2.0


func _stairs(count: int, rise: float) -> void:
	for i in count:
		_y += rise
		_place(Vector3(_x, _y, 0), Vector3(3.2, 1.0 + _y - min_y, 2.0), 1.2)


## Sehr kleine Säulen: nur eine Handbreit Standfläche, leichter Zickzack.
func _tiny_pillars(count: int, shift: float) -> void:
	for i in count:
		var side := 0.0 if i % 3 == 0 else (1.0 if i % 3 == 1 else -1.0)
		var dy := 0.25 if i % 2 == 1 else 0.0
		_place(Vector3(_x + side * shift, _y + dy, 0), Vector3(0.75, 7.0, 0.75), 1.7)


## Plattformen, die waagerecht um eine Mittelsäule kreisen. Man springt vorn auf, fährt
## mit und springt hinten wieder ab. Die Mittelsäule ist selbst begehbar (Zwischenstopp).
func _orbit(radius: float, speed: float, count: int) -> void:
	var size := Vector3(2.6, 0.6, 2.6)
	var center := Vector3(_x, _y, _z - GAP - size.z / 2.0 - radius)
	var hub := _round_platform(center, 1.3)
	hub.name = "OrbitHub"
	_deco_box(center + Vector3(0, -3.0, 0), Vector3(0.8, 6.0, 0.8), _theme["accent"])
	for i in count:
		var body := AnimatableBody3D.new()
		body.sync_to_physics = true
		_add_shape(body, size, _theme["accent"] if i % 2 == 0 else _theme["main2"], Look.MOVING)
		var phase := TAU * i / count
		body.position = center + Vector3(cos(phase), 0, sin(phase)) * radius - Vector3(0, size.y / 2.0, 0)
		_parent.add_child(body)
		movers.append({ "body": body, "center": center - Vector3(0, size.y / 2.0, 0),
				"radius": radius, "speed": speed, "phase": phase })
	path.append(center + Vector3(0, 0, radius))
	path.append(center)
	path.append(center + Vector3(0, 0, -radius))
	_z = center.z - radius - size.z / 2.0


## Plattform mit Abstand gap hinter die letzte setzen (pos.z wird ignoriert).
func _place(pos: Vector3, size: Vector3, gap: float) -> void:
	var center := Vector3(pos.x, pos.y, _z - gap - size.z / 2.0)
	_platform(center, size, _theme["main"] if _count % 2 == 0 else _theme["main2"])
	_z = center.z - size.z / 2.0


func _rest_platform() -> void:
	var size := Vector3(6, 1, 5)
	var center := Vector3(_x, _y, _z - GAP - size.z / 2.0)
	_platform(center, size, _theme["accent"])
	_checkpoint_marker(center, Rect2(center.x - size.x / 2.0, center.z - size.z / 2.0, size.x, size.z), true)
	_z = center.z - size.z / 2.0


func _finish() -> void:
	var size := Vector3(10, 1, 9)
	var center := Vector3(_x, _y, _z - GAP - size.z / 2.0)
	_platform(center, size, _theme["accent"])
	finish_rect = Rect2(center.x - size.x / 2.0, center.z - size.z / 2.0 - 0.5, size.x, size.z - 2.0)
	finish_y = _y
	finish_z = center.z + size.z / 2.0 - 2.0
	finish_line = center + Vector3(0, 0, size.z / 2.0 - 2.0)
	path.append(center)


# --- Bausteine ------------------------------------------------------------------------------

## Begehbarer Quader. pos = Mitte der Oberseite.
func _platform(top_center: Vector3, size: Vector3, color: Color, record := true, look := Look.FIXED) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_mask = 0
	_add_shape(body, size, color, look)
	body.position = top_center - Vector3(0, size.y / 2.0, 0)
	_parent.add_child(body)
	if record:
		path.append(top_center)
		min_y = minf(min_y, top_center.y)
		_count += 1
	return body


func _round_platform(top_center: Vector3, radius: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_mask = 0
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius * 0.85
	mesh.height = 0.8
	mesh.radial_segments = 32
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _plate((_theme["main"] as Color).darkened(0.15), Vector3(radius, 0.4, radius), Look.FIXED, true)
	body.add_child(mi)
	var top := MeshInstance3D.new()
	var top_mesh := CylinderMesh.new()
	top_mesh.top_radius = radius + 0.04
	top_mesh.bottom_radius = radius + 0.04
	top_mesh.height = CAP
	top_mesh.radial_segments = 32
	top.mesh = top_mesh
	top.position.y = 0.4 - CAP / 2.0 + 0.01
	top.material_override = _plate(_theme["main"], Vector3(radius + 0.04, CAP / 2.0, radius + 0.04), Look.FIXED, true)
	body.add_child(top)
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = 0.8
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	body.position = top_center - Vector3(0, 0.4, 0)
	_parent.add_child(body)
	min_y = minf(min_y, top_center.y)
	return body


## Drehbalken (ohne Kollision; der Stoß wird im Minispiel berechnet).
## Ein Balken der Länge 2 * length, der um center kreist.
## full: Balken über die ganze Länge (Steg), sonst nur von der Mitte nach außen (Kreisel).
func _spinner(floor_center: Vector3, length: float, speed: float, angle0: float, full := true) -> void:
	var height := BAR_HEIGHT
	var pivot := Node3D.new()
	pivot.position = floor_center + Vector3(0, height + BAR_THICK / 2.0, 0)
	_parent.add_child(pivot)
	pivot.add_child(Scenery.bar(length, BAR_THICK, _theme["hazard"], full))
	if full:
		_deco_box(floor_center + Vector3(0, height / 2.0, 0), Vector3(0.3, height, 0.3), _theme["accent"], pivot.get_parent())
	spinners.append({ "node": pivot, "center": pivot.position, "length": length, "speed": speed,
			"angle0": angle0, "full": full })


func _checkpoint_marker(top_center: Vector3, rect: Rect2, is_checkpoint: bool) -> void:
	var flag := Node3D.new()
	flag.position = top_center + Vector3(rect.size.x / 2.0 - 0.6, 0, 0)
	_parent.add_child(flag)
	_deco_box(Vector3(0, 1.3, 0), Vector3(0.12, 2.6, 0.12), Color(0.9, 0.9, 0.9), flag)
	var cloth := _deco_box(Vector3(-0.45, 2.25, 0), Vector3(0.8, 0.55, 0.06), Color(1, 0.8, 0.2), flag)
	cloth.name = "Cloth"
	# Eigenes Material mit Emission schon beim Laden (aus): Beim Erreichen werden nur Werte
	# geändert. Ein Feature erst zur Laufzeit einzuschalten erzeugt eine neue Shader-Variante,
	# deren Kompilierung unter Windows (D3D12) das Bild kurz einfriert.
	var cloth_mat := _material(Color(1, 0.8, 0.2)).duplicate() as StandardMaterial3D
	cloth_mat.emission_enabled = true
	cloth_mat.emission = Color.BLACK
	cloth.material_override = cloth_mat
	flag.visible = is_checkpoint
	checkpoints.append({ "pos": top_center, "rect": rect, "flag": flag })


func _deco_box(pos: Vector3, size: Vector3, color: Color, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = _material(color)
	(parent if parent else _parent).add_child(mi)
	return mi


## Kollision und Optik eines Quaders. Optik: dunklere Seiten plus eine etwas
## überstehende, helle Deckplatte, damit man Kanten auch bei hellen Farben gut sieht.
## Die Optik hängt unter einem Knoten "Visual" (erstes Kind, z. B. zum Wackeln).
func _add_shape(body: CollisionObject3D, size: Vector3, color: Color, look := Look.FIXED) -> void:
	body.collision_layer = 1
	var visual := Node3D.new()
	visual.name = "Visual"
	body.add_child(visual)
	var side := MeshInstance3D.new()
	var side_mesh := BoxMesh.new()
	side_mesh.size = size - Vector3(0, CAP, 0)
	side.mesh = side_mesh
	side.position.y = -CAP / 2.0
	side.material_override = _plate(color.darkened(0.12), side_mesh.size / 2.0, look)
	visual.add_child(side)
	var cap := MeshInstance3D.new()
	var cap_mesh := BoxMesh.new()
	cap_mesh.size = Vector3(size.x + 0.06, CAP, size.z + 0.06)
	cap.mesh = cap_mesh
	cap.position.y = size.y / 2.0 - CAP / 2.0
	cap.material_override = _plate(color, cap_mesh.size / 2.0, look)
	visual.add_child(cap)
	_undersides += 1
	visual.add_child(Scenery.underside(_theme["floor"], size / 2.0, _undersides))
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)


func _material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.85
		_materials[color] = mat
	return _materials[color]


## Material einer Plattform: gleiche Farbe, Größe und Art teilen sich eines.
func _plate(color: Color, half: Vector3, look: Look, is_round := false) -> ShaderMaterial:
	var key := "%s|%s|%d|%s" % [color.to_html(), half, look, is_round]
	if not _materials.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = PlateShader
		mat.set_shader_parameter(&"tint", color)
		mat.set_shader_parameter(&"half_size", half)
		mat.set_shader_parameter(&"style", ["clouds", "lava", "water"].find(_theme["floor"]))
		mat.set_shader_parameter(&"kind", int(look))
		mat.set_shader_parameter(&"round_top", is_round)
		_materials[key] = mat
	return _materials[key]
