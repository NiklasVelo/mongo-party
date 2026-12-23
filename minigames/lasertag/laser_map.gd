extends RefCounted
## Lasertag-Arena aus Zellen von 6 m, punktsymmetrisch zur Mitte. Die Größe richtet sich nach
## der Spielerzahl (cells_for): 8 x 8 Zellen (48 m) bis 4 Spieler, 10 x 10 (60 m) bis 8, sonst
## 12 x 12 (72 m).
## Zwischen je zwei Zellen steht ein Wandstück (siehe Edge): massiv, mit Fenstern, mit Tür,
## halb, niedrig oder gar keins. Alles entsteht aus einer festen Saat, also auf jedem Rechner
## gleich. Jede Zelle hat mindestens zwei begehbare Seiten, und alle sind verbunden.
## In der Mitte steht ein Podest mit zwei Rampen.

enum Edge { OPEN, HALF, DOOR, WINDOW, SOLID, LOW }

const WallShader := preload("res://minigames/lasertag/wand.gdshader")
const CarpetShader := preload("res://minigames/lasertag/teppich.gdshader")
const CeilingShader := preload("res://minigames/lasertag/hallendecke.gdshader")

const CEILING_Y := 9.0
const CELL := 6.0
## Zellen je Seite nach Spielerzahl: [höchstens so viele Spieler, Zellen]
const SIZES := [[4, 8], [8, 10]]
const MAX_CELLS := 12
const SEED := 4711
const WALL_HEIGHT := 3.2
const WALL_THICK := 0.3
const OUTER_HEIGHT := 5.0
const DOOR_WIDTH := 2.0
const DOOR_HEIGHT := 2.5
## Fenster: zu niedrig zum Durchklettern, aber auf Augenhöhe
const WINDOW_BOTTOM := 1.05
const WINDOW_TOP := 2.15
const LOW_HEIGHT := 1.0
const PODIUM_HEIGHT := 1.5

const WALL_COLOR := Color(0.2, 0.17, 0.33)
const OUTER_COLOR := Color(0.16, 0.14, 0.3)
const PROP_COLOR := Color(0.36, 0.3, 0.56)
## Neonfarbe je Viertel der Arena (zur Orientierung)
const NEON: Array[Color] = [
	Color(0.1, 0.9, 1.0), Color(1.0, 0.2, 0.75), Color(0.45, 1.0, 0.25), Color(1.0, 0.55, 0.1),
]

## Zellen je Seite (gerade Zahl, die Mitte liegt auf einer Zellgrenze) und halbe Kantenlänge
var cells := MAX_CELLS
var half_size := MAX_CELLS * CELL / 2.0
## Startplätze (Mitten freier Zellen)
var spawn_points: Array[Vector3] = []

## Vector2i(x, z) -> Edge: _v zwischen (x, z) und (x+1, z), _h zwischen (x, z) und (x, z+1)
var _v: Dictionary = {}
var _h: Dictionary = {}
## Halbe Wände: auf welcher Seite die Wand steht (+1/-1); zweite Fensterform usw.
var _side: Dictionary = {} # [waagerecht, Vector2i] -> int
var _props: Dictionary = {} # Vector2i -> [Art, Drehung]
var _rng := RandomNumberGenerator.new()
var _body: StaticBody3D
var _tools: Dictionary = {} # Materialschlüssel -> SurfaceTool
var _materials: Dictionary = {}
var _visual := true
var _astar := AStar2D.new()


## Zellen je Seite für eine Spielerzahl. Hängt nur von der Spielerliste ab, die alle Rechner
## gleich kennen, also bauen alle dieselbe Arena.
static func cells_for(player_count: int) -> int:
	for size: Array in SIZES:
		if player_count <= int(size[0]):
			return int(size[1])
	return MAX_CELLS


func _init(player_count := 12) -> void:
	cells = cells_for(player_count)
	half_size = cells * CELL / 2.0


func build(parent: Node3D, visual: bool) -> void:
	_visual = visual
	_rng.seed = SEED
	_generate()
	_body = StaticBody3D.new()
	_body.collision_layer = 1
	_body.collision_mask = 0
	parent.add_child(_body)
	_build_floor()
	_build_outer()
	_build_edges()
	_build_props()
	_build_podium()
	if _visual:
		for key: String in _tools:
			var mi := MeshInstance3D.new()
			mi.mesh = (_tools[key] as SurfaceTool).commit()
			mi.material_override = _materials[key]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mi)
		_build_lights(parent)
		_build_ceiling(parent)
	_tools.clear()
	_build_graph()


# --- Grundriss würfeln -----------------------------------------------------------------

func _generate() -> void:
	for x in cells - 1:
		for z in cells:
			_set_edge(false, Vector2i(x, z), _random_edge(), 1 if _rng.randf() < 0.5 else -1)
	for x in cells:
		for z in cells - 1:
			_set_edge(true, Vector2i(x, z), _random_edge(), 1 if _rng.randf() < 0.5 else -1)
	# Mitte frei (Podest), auch vor den Rampen
	var a := cells / 2 - 1
	var b := cells / 2
	for cell: Vector2i in [Vector2i(a, a), Vector2i(a, b)]:
		_set_edge(false, cell, Edge.OPEN, 1)
	for cell: Vector2i in [Vector2i(a, a), Vector2i(b, a), Vector2i(a, a - 1), Vector2i(b, a - 1)]:
		_set_edge(true, cell, Edge.OPEN, 1)
	# Keine Sackgassen: mindestens zwei begehbare Seiten je Zelle
	for x in cells:
		for z in cells:
			var edges := _edges_of(Vector2i(x, z))
			var closed := edges.filter(func(e: Array) -> bool: return not _walkable(e))
			while edges.size() - closed.size() < 2 and not closed.is_empty():
				var pick: Array = closed.pop_at(_rng.randi() % closed.size())
				_set_edge(pick[0], pick[1], Edge.DOOR, 1)
	# Alles verbinden: Solange eine Zelle unerreichbar ist, eine Tür zu ihr öffnen
	while true:
		var reached := _reachable()
		if reached.size() == cells * cells:
			break
		var opened := false
		for cell: Vector2i in reached:
			for e: Array in _edges_of(cell):
				if not opened and not _walkable(e) and not reached.has(_other_cell(e, cell)):
					_set_edge(e[0], e[1], Edge.DOOR, 1)
					opened = true
	# Hindernisse in den Zellen
	for x in cells:
		for z in cells:
			var cell := Vector2i(x, z)
			if _is_center(cell) or _props.has(cell):
				continue
			if _rng.randf() < 0.5:
				var kind := _rng.randi_range(0, 3)
				var turn := _rng.randf_range(0.0, PI)
				_props[cell] = [kind, turn]
				_props[Vector2i(cells - 1 - x, cells - 1 - z)] = [kind, turn + PI]
	for x in cells:
		for z in cells:
			var cell := Vector2i(x, z)
			if not _props.has(cell) and not _is_center(cell):
				spawn_points.append(cell_center(cell) + Vector3(0, 0.05, 0))


func _random_edge() -> Edge:
	var r := _rng.randf()
	if r < 0.2:
		return Edge.SOLID
	if r < 0.44:
		return Edge.WINDOW
	if r < 0.49:
		return Edge.LOW
	if r < 0.64:
		return Edge.DOOR
	if r < 0.83:
		return Edge.HALF
	return Edge.OPEN


## Kante samt Spiegelbild setzen.
func _set_edge(horizontal: bool, at: Vector2i, kind: Edge, side: int) -> void:
	var mirror := Vector2i(cells - 1 - at.x, cells - 2 - at.y) if horizontal \
			else Vector2i(cells - 2 - at.x, cells - 1 - at.y)
	var list := _h if horizontal else _v
	list[mirror] = kind
	list[at] = kind
	_side[[horizontal, mirror]] = -side
	_side[[horizontal, at]] = side


## Kanten einer Zelle als [waagerecht, Vector2i].
func _edges_of(cell: Vector2i) -> Array:
	var result: Array = []
	for e: Array in [[false, cell], [false, cell + Vector2i(-1, 0)], [true, cell], [true, cell + Vector2i(0, -1)]]:
		if (_h if e[0] else _v).has(e[1]):
			result.append(e)
	return result


func _walkable(e: Array) -> bool:
	return (_h if e[0] else _v)[e[1]] in [Edge.OPEN, Edge.HALF, Edge.DOOR]


func _other_cell(e: Array, cell: Vector2i) -> Vector2i:
	var a: Vector2i = e[1]
	var b := a + (Vector2i(0, 1) if e[0] else Vector2i(1, 0))
	return b if a == cell else a


func _reachable() -> Dictionary:
	var seen := { Vector2i.ZERO: true }
	var todo: Array[Vector2i] = [Vector2i.ZERO]
	while not todo.is_empty():
		var cell: Vector2i = todo.pop_back()
		for e: Array in _edges_of(cell):
			var next := _other_cell(e, cell)
			if _walkable(e) and not seen.has(next):
				seen[next] = true
				todo.append(next)
	return seen


func _is_center(cell: Vector2i) -> bool:
	return cell.x in [cells / 2 - 1, cells / 2] and cell.y in [cells / 2 - 1, cells / 2]


func cell_center(cell: Vector2i) -> Vector3:
	return Vector3((cell.x + 0.5) * CELL - half_size, 0, (cell.y + 0.5) * CELL - half_size)


func cell_of(pos: Vector3) -> Vector2i:
	return Vector2i(clampi(floori((pos.x + half_size) / CELL), 0, cells - 1),
			clampi(floori((pos.z + half_size) / CELL), 0, cells - 1))


## Mitte der Kante am Boden.
func _edge_center(horizontal: bool, at: Vector2i) -> Vector3:
	return cell_center(at) + (Vector3(0, 0, CELL / 2.0) if horizontal else Vector3(CELL / 2.0, 0, 0))


# --- Wegenetz (für Testbots) --------------------------------------------------------------

func _build_graph() -> void:
	for x in cells:
		for z in cells:
			var c := cell_center(Vector2i(x, z))
			_astar.add_point(z * cells + x, Vector2(c.x, c.z))
	var next_id := cells * cells
	for horizontal: bool in [false, true]:
		var list := _h if horizontal else _v
		for at: Vector2i in list:
			if not _walkable([horizontal, at]):
				continue
			if not horizontal and at in [Vector2i(cells / 2 - 1, cells / 2 - 1), Vector2i(cells / 2 - 1, cells / 2)]:
				continue # hier steht eine Rampe
			var p := _edge_center(horizontal, at)
			if list[at] == Edge.HALF:
				var along := -float(_side[[horizontal, at]]) * CELL / 4.0
				p += Vector3(along, 0, 0) if horizontal else Vector3(0, 0, along)
			_astar.add_point(next_id, Vector2(p.x, p.z))
			var b := at + (Vector2i(0, 1) if horizontal else Vector2i(1, 0))
			_astar.connect_points(next_id, at.y * cells + at.x)
			_astar.connect_points(next_id, b.y * cells + b.x)
			next_id += 1


## Nächster Punkt auf dem Weg von from nach to.
func next_waypoint(from: Vector3, to: Vector3) -> Vector3:
	var a := cell_of(from)
	var b := cell_of(to)
	var path := _astar.get_point_path(a.y * cells + a.x, b.y * cells + b.x)
	for i in range(1, path.size()):
		if path[i].distance_to(Vector2(from.x, from.z)) > 0.5:
			return Vector3(path[i].x, 0, path[i].y)
	return to


# --- Bauen ------------------------------------------------------------------------------

func _build_floor() -> void:
	var size := half_size * 2.0 + 2.0
	_block(Vector3(0, -0.25, 0), Vector3(size, 0.5, size), "floor")


func _build_outer() -> void:
	for s: float in [-1.0, 1.0]:
		var p := s * (half_size + 0.25)
		_block(Vector3(p, OUTER_HEIGHT / 2.0, 0), Vector3(0.5, OUTER_HEIGHT, half_size * 2.0 + 1.0), "outer")
		_block(Vector3(0, OUTER_HEIGHT / 2.0, p), Vector3(half_size * 2.0 + 1.0, OUTER_HEIGHT, 0.5), "outer")
		for half: float in [-1.0, 1.0]:
			var c := half * half_size / 2.0
			for y: float in [0.4, 4.2]:
				_deco(Vector3(s * half_size, y, c), Vector3(0.06, 0.08, half_size), _neon_key(Vector3(s, 0, half)))
				_deco(Vector3(c, y, s * half_size), Vector3(half_size, 0.08, 0.06), _neon_key(Vector3(half, 0, s)))


func _build_edges() -> void:
	var posts := {}
	for horizontal: bool in [false, true]:
		var list := _h if horizontal else _v
		for at: Vector2i in list:
			var kind: Edge = list[at]
			if kind == Edge.OPEN:
				continue
			_build_edge(horizontal, _edge_center(horizontal, at), kind, _side[[horizontal, at]])
			for s: float in [-1.0, 1.0]:
				if kind == Edge.HALF and s != float(_side[[horizontal, at]]):
					continue
				var end := _edge_center(horizontal, at) + _along(horizontal, s * CELL / 2.0)
				posts[Vector2i(roundi(end.x), roundi(end.z))] = true
	# Pfosten an den Wandenden, mit Leuchtkappe
	for p: Vector2i in posts:
		if maxi(absi(p.x), absi(p.y)) >= int(half_size):
			continue
		var pos := Vector3(p.x, 0, p.y)
		_block(pos + Vector3(0, WALL_HEIGHT / 2.0 + 0.1, 0), Vector3(0.5, WALL_HEIGHT + 0.2, 0.5), "outer")
		_deco(pos + Vector3(0, WALL_HEIGHT + 0.26, 0), Vector3(0.4, 0.12, 0.4), _neon_key(pos))


func _along(horizontal: bool, d: float) -> Vector3:
	return Vector3(d, 0, 0) if horizontal else Vector3(0, 0, d)


## Ein Wandstück: d = Lage längs der Wand, unten/oben = Höhen.
func _build_edge(horizontal: bool, center: Vector3, kind: Edge, side: int) -> void:
	match kind:
		Edge.SOLID:
			_wall(horizontal, center, 0.0, CELL, 0.0, WALL_HEIGHT)
		Edge.LOW:
			_wall(horizontal, center, 0.0, CELL, 0.0, LOW_HEIGHT)
		Edge.HALF:
			_wall(horizontal, center, side * CELL / 4.0, CELL / 2.0, 0.0, WALL_HEIGHT)
		Edge.DOOR:
			_wall_with_holes(horizontal, center, [[0.0, DOOR_WIDTH]], 0.0, DOOR_HEIGHT)
		Edge.WINDOW:
			# Ein breites oder zwei schmale Fenster
			var holes: Array = [[0.0, 2.8]] if absi(roundi(center.x + center.z)) % 4 < 2 else [[-1.5, 1.3], [1.5, 1.3]]
			_wall_with_holes(horizontal, center, holes, WINDOW_BOTTOM, WINDOW_TOP)


## holes: [[Mitte längs, Breite]], alle zwischen den Höhen bottom und top.
func _wall_with_holes(horizontal: bool, center: Vector3, holes: Array, bottom: float, top: float) -> void:
	if bottom > 0.0:
		_wall(horizontal, center, 0.0, CELL, 0.0, bottom, false)
	_wall(horizontal, center, 0.0, CELL, top, WALL_HEIGHT)
	var from := -CELL / 2.0
	for hole: Array in holes:
		var start: float = hole[0] - hole[1] / 2.0
		_wall(horizontal, center, (from + start) / 2.0, start - from, bottom, top, false)
		from = start + hole[1]
		# Leuchtender Rahmen
		var key := _neon_key(center)
		_strip(horizontal, center, hole[0], hole[1], top, key)
		if bottom > 0.0:
			_strip(horizontal, center, hole[0], hole[1], bottom, key)
	_wall(horizontal, center, (from + CELL / 2.0) / 2.0, CELL / 2.0 - from, bottom, top, false)


func _wall(horizontal: bool, center: Vector3, d: float, length: float, bottom: float, top: float, cap := true) -> void:
	var size := Vector3(length, top - bottom, WALL_THICK) if horizontal else Vector3(WALL_THICK, top - bottom, length)
	_block(center + _along(horizontal, d) + Vector3(0, (bottom + top) / 2.0, 0), size, "wall")
	if cap:
		_strip(horizontal, center, d, length, top, _neon_key(center))


func _strip(horizontal: bool, center: Vector3, d: float, length: float, y: float, key: String) -> void:
	if y < 1.5: # von oben zu sehen: zwei schmale Kanten statt einer blendenden Fläche
		for s: float in [-1.0, 1.0]:
			var edge := s * (WALL_THICK / 2.0)
			_deco(center + _along(horizontal, d) + Vector3(0 if horizontal else edge, y, edge if horizontal else 0),
					Vector3(length, 0.06, 0.06) if horizontal else Vector3(0.06, 0.06, length), key)
		return
	var size := Vector3(length, 0.06, WALL_THICK + 0.06) if horizontal else Vector3(WALL_THICK + 0.06, 0.06, length)
	_deco(center + _along(horizontal, d) + Vector3(0, y, 0), size, key)


func _build_props() -> void:
	for cell: Vector2i in _props:
		var pos := cell_center(cell)
		var turn: float = _props[cell][1]
		var key := _neon_key(pos)
		match int(_props[cell][0]):
			0: # Säule
				_block(pos + Vector3(0, WALL_HEIGHT / 2.0, 0), Vector3(1.1, WALL_HEIGHT, 1.1), "prop", turn)
				_deco(pos + Vector3(0, 1.6, 0), Vector3(1.16, 0.1, 1.16), key, turn)
			1: # Kistenstapel
				var side := Vector3(1.3, 0, 0).rotated(Vector3.UP, turn)
				_block(pos + Vector3(0, 0.6, 0), Vector3(1.2, 1.2, 1.2), "prop", turn)
				_block(pos + side + Vector3(0, 0.6, 0), Vector3(1.2, 1.2, 1.2), "prop", turn)
				_block(pos + Vector3(0, 2.0, 0), Vector3(1.1, 1.6, 1.1), "prop", turn + 0.3) # zu hoch zum Draufspringen
				_deco(pos + Vector3(0, 1.2, 0), Vector3(1.24, 0.06, 1.24), key, turn)
			2: # Deckung: Winkel aus zwei hüfthohen Mauern
				var arm := Vector3(1.1, 0, 0).rotated(Vector3.UP, turn)
				var arm2 := Vector3(0, 0, 1.1).rotated(Vector3.UP, turn)
				_block(pos + arm + Vector3(0, 0.65, 0), Vector3(2.2, 1.3, 0.35), "prop", turn)
				_block(pos + arm2 + Vector3(0, 0.65, 0), Vector3(0.35, 1.3, 2.2), "prop", turn)
				for s: float in [-0.175, 0.175]:
					_deco(pos + arm + Vector3(0, 1.3, s).rotated(Vector3.UP, turn), Vector3(2.2, 0.06, 0.06), key, turn)
					_deco(pos + arm2 + Vector3(s, 1.3, 0).rotated(Vector3.UP, turn), Vector3(0.06, 0.06, 2.2), key, turn)
			3: # Freistehende Wand
				_block(pos + Vector3(0, WALL_HEIGHT / 2.0, 0), Vector3(2.8, WALL_HEIGHT, 0.35), "prop", turn)
				_deco(pos + Vector3(0, WALL_HEIGHT, 0), Vector3(2.8, 0.08, 0.4), key, turn)


## Podest in der Mitte: zwei Rampen (Nord/Süd), Brüstung an den Seiten, Säule mittendrauf.
func _build_podium() -> void:
	const R := 2.0
	const RUN := 3.4
	_block(Vector3(0, PODIUM_HEIGHT / 2.0, 0), Vector3(R * 2.0, PODIUM_HEIGHT, R * 2.0), "prop")
	var slope := sqrt(RUN * RUN + PODIUM_HEIGHT * PODIUM_HEIGHT)
	var tilt := atan2(PODIUM_HEIGHT, RUN)
	for s: float in [-1.0, 1.0]:
		# Oberkante der Rampe geht genau von der Podestkante zum Boden
		var basis := Basis(Vector3.RIGHT, s * tilt)
		var mid := Vector3(0, PODIUM_HEIGHT / 2.0, s * (R + RUN / 2.0)) - basis.y * 0.1
		_add_box(Transform3D(basis, mid), Vector3(2.4, 0.2, slope), "prop", true)
		_block(Vector3(s * (R - 0.15), PODIUM_HEIGHT + 0.5, 0), Vector3(0.3, 1.0, R * 2.0), "wall")
		_deco(Vector3(s * (R - 0.15), PODIUM_HEIGHT + 1.0, 0), Vector3(0.36, 0.08, R * 2.0), _neon_key(Vector3(s, 0, s)))
	_block(Vector3(0, PODIUM_HEIGHT + 1.2, 0), Vector3(0.9, 2.4, 0.9), "outer")
	_deco(Vector3(0, PODIUM_HEIGHT + 2.44, 0), Vector3(0.95, 0.12, 0.95), "neon0")


func _build_lights(parent: Node3D) -> void:
	var spacing := half_size * 2.0 / 3.0
	for x in range(-1, 2):
		for z in range(-1, 2):
			var light := OmniLight3D.new()
			light.position = Vector3(x * spacing, 4.5, z * spacing)
			light.light_color = NEON[int(_neon_key(light.position).right(1))].lerp(Color.WHITE, 0.2)
			light.light_energy = 2.2
			light.omni_range = 20.0
			parent.add_child(light)


## Hallendecke mit Schwarzlichtröhren und eine Spiegelkugel über dem Podest (nur Optik).
func _build_ceiling(parent: Node3D) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (half_size * 2.0 + 40.0)
	var ceiling := MeshInstance3D.new()
	ceiling.mesh = plane
	var material := ShaderMaterial.new()
	material.shader = CeilingShader
	ceiling.material_override = material
	ceiling.position.y = CEILING_Y
	ceiling.rotation.x = PI # Vorderseite nach unten
	ceiling.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ceiling)
	parent.add_child(MirrorBall.new())


func _neon_key(pos: Vector3) -> String:
	return "neon%d" % ((0 if pos.x < 0.0 else 1) + (0 if pos.z < 0.0 else 2))


## Block mit Kollision.
func _block(center: Vector3, size: Vector3, key: String, turn := 0.0) -> void:
	_add_box(Transform3D(Basis(Vector3.UP, turn), center), size, key, true)


## Nur Optik.
func _deco(center: Vector3, size: Vector3, key: String, turn := 0.0) -> void:
	_add_box(Transform3D(Basis(Vector3.UP, turn), center), size, key, false)


## Alle Blöcke eines Materials landen in einem gemeinsamen Mesh (wenige Zeichenaufrufe).
func _add_box(xf: Transform3D, size: Vector3, key: String, solid: bool) -> void:
	if solid:
		var shape := BoxShape3D.new()
		shape.size = size
		var col := CollisionShape3D.new()
		col.shape = shape
		col.transform = xf
		_body.add_child(col)
	if not _visual:
		return
	if not _tools.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = st
		_materials[key] = _make_material(key)
	var mesh := BoxMesh.new()
	mesh.size = size
	(_tools[key] as SurfaceTool).append_from(mesh, 0, xf)


func _make_material(key: String) -> Material:
	match key:
		"wall":
			return _painted(WALL_COLOR, 1.0, 1.0)
		"outer":
			return _painted(OUTER_COLOR, 0.8, 0.8)
		"floor":
			var carpet := ShaderMaterial.new()
			carpet.shader = CarpetShader
			carpet.set_shader_parameter(&"cell_size", CELL)
			carpet.set_shader_parameter(&"half_size", half_size)
			return carpet
		"prop":
			return _painted(PROP_COLOR, 0.7, 1.7)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var c := NEON[int(key.right(1))] * 1.7 # über 1: leuchtet (Glow)
	mat.albedo_color = Color(c.r, c.g, c.b)
	return mat


## Wandmaterial mit Leuchtbildern: paint = Stärke, scale > 1 = kleinere Bilder.
func _painted(color: Color, paint: float, scale: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = WallShader
	mat.set_shader_parameter(&"base", color)
	mat.set_shader_parameter(&"paint", paint)
	mat.set_shader_parameter(&"scale", scale)
	return mat


## Spiegelkugel mit vier farbigen Lichtstrahlen, dreht sich langsam.
class MirrorBall extends Node3D:
	const Beam := preload("res://minigames/shared/light_cone.gdshader")

	func _ready() -> void:
		position = Vector3(0, 6.6, 0)
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		for r in 9:
			for s in 18:
				var corners: Array = []
				for pair: Array in [[r, s], [r, s + 1], [r + 1, s + 1], [r + 1, s]]:
					var v: float = PI * pair[0] / 9.0
					var u: float = TAU * pair[1] / 18.0
					corners.append(Vector3(sin(v) * cos(u), cos(v), sin(v) * sin(u)) * 0.85)
				var tone: Color = LaserMapColors.pick(rng)
				tool.set_color(tone)
				tool.set_normal((corners[0] + corners[2]).normalized())
				for k: int in [0, 1, 2, 0, 2, 3]:
					tool.add_vertex(corners[k])
		var ball := MeshInstance3D.new()
		ball.mesh = tool.commit()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		ball.material_override = mat
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ball)
		for i in 4:
			var cone := CylinderMesh.new()
			cone.top_radius = 0.1
			cone.bottom_radius = 1.5
			cone.height = 14.0
			cone.cap_top = false
			cone.cap_bottom = false
			cone.radial_segments = 16
			var light := ShaderMaterial.new()
			light.shader = Beam
			light.set_shader_parameter(&"tint", NEON[i])
			light.set_shader_parameter(&"power", 0.22)
			var joint := Node3D.new()
			joint.rotation = Vector3(0, TAU * i / 4.0, 1.25)
			var node := MeshInstance3D.new()
			node.mesh = cone
			node.material_override = light
			node.position.y = -7.0
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			joint.add_child(node)
			add_child(joint)

	func _process(delta: float) -> void:
		rotation.y += delta * 0.35


class LaserMapColors:
	## Farbe eines Spiegelplättchens: meist silbern, manche in Neon.
	static func pick(rng: RandomNumberGenerator) -> Color:
		var silver := Color(0.55, 0.55, 0.8) * rng.randf_range(0.5, 1.5)
		return silver if rng.randf() < 0.6 else NEON[rng.randi() % NEON.size()].lerp(Color.WHITE, 0.25) * rng.randf_range(0.7, 1.4)
