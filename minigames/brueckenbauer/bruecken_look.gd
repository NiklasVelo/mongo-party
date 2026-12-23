extends Node3D
## Eine Brücke von „Brückenbauer“ als Bild: alle Bauteile in einem einzigen MultiMesh (auch zwölf Brücken bleiben
## so günstig). Zeigt Durchbiegung und Belastung aus der Statik und lässt gebrochene Teile fallen.

const Rules := preload("res://minigames/brueckenbauer/bruecken_rules.gd")

const PER_PART := 3 # Quader je Bauteil (Platte und zwei Leitplanken bzw. zwei Balken und ein Querholz)
const SIDE_Z := Rules.ROAD_WIDTH / 2.0 - 0.12
const COLORS: Array[Color] = [Color(0.36, 0.34, 0.4), Color(0.76, 0.5, 0.27), Color(0.55, 0.63, 0.74), Color(0.93, 0.87, 0.7)]
const THICK: Array[float] = [0.18, 0.2, 0.16, 0.07]
const GREEN := Color(0.35, 0.85, 0.35)
const YELLOW := Color(1.0, 0.82, 0.15)
const RED := Color(1.0, 0.16, 0.1)
const FALL := 13.0

var plan := PackedInt32Array()
## Hier tauchen fallende Teile unter.
var floor_y := -10.0
var _multi := MultiMesh.new()
var _nodes: Array[Vector2i] = []
var _index: Dictionary = {} # Punkt -> Nummer
var _ends: Array = [] # je Teil [Nummer a, Nummer b, Baustoff]
var _disp := PackedVector2Array()
var _stress := PackedFloat32Array()
var _falling: Dictionary = {} # Teil -> [Startzeit, Drehung, Schubs]
var _pop: Dictionary = {} # Teil -> Zeit seit dem Setzen (Aufploppen)
var _time := 0.0
var _dirty := true

static var _material: StandardMaterial3D


func _init() -> void:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 0.8
	var mesh := BoxMesh.new()
	mesh.material = _material
	_multi.transform_format = MultiMesh.TRANSFORM_3D
	_multi.use_colors = true
	_multi.mesh = mesh
	var node := MultiMeshInstance3D.new()
	node.multimesh = _multi
	# Feste Hülle: Die Teile bewegen sich, Godot soll nicht bei jeder Änderung neu messen
	node.custom_aabb = AABB(Vector3(-4, -25, -4), Vector3(30, 45, 8))
	add_child(node)


## Neuer Bauplan. fresh: neue Teile ploppen auf (beim Bauen).
func set_plan(p_plan: PackedInt32Array, fresh := false) -> void:
	var old := plan
	plan = p_plan
	_nodes.clear()
	_index.clear()
	_ends.clear()
	_falling.clear()
	_pop.clear()
	for i in Rules.count(plan):
		var p := Rules.part(plan, i)
		for point: Vector2i in [p[1], p[2]]:
			if not _index.has(point):
				_index[point] = _nodes.size()
				_nodes.append(point)
		_ends.append([_index[p[1]], _index[p[2]], p[0]])
		if fresh:
			var before := Rules.find(old, p[1], p[2])
			if before < 0 or Rules.part(old, before)[0] != p[0]:
				_pop[i] = 0.0
	_disp = PackedVector2Array()
	_disp.resize(_nodes.size())
	_stress = PackedFloat32Array()
	_multi.instance_count = _ends.size() * PER_PART + _nodes.size() * 2
	_dirty = true
	# Sofort füllen: Der neue Speicher ist unbeschrieben, und unser _process war in diesem Bild oft schon dran
	_draw_parts()


## Zustand aus der Statik: nodes ist deren Punktliste (andere Reihenfolge), stress je Teil; leer = naturfarben.
func pose(nodes: Array, disp: PackedVector2Array, stress: PackedFloat32Array) -> void:
	for i in nodes.size():
		if _index.has(nodes[i]) and i < disp.size():
			_disp[_index[nodes[i]]] = disp[i]
	_stress = stress
	_dirty = true


func tint(stress: PackedFloat32Array) -> void:
	_stress = stress
	_dirty = true


func rest() -> void:
	_disp.fill(Vector2.ZERO)
	_falling.clear()
	_dirty = true


func drop(part_index: int, delay := 0.0) -> void:
	if _falling.has(part_index) or part_index >= _ends.size():
		return
	var spin := fposmod(part_index * 0.618, 1.0) * 2.0 - 1.0
	_falling[part_index] = [_time + delay, spin * 2.6, fposmod(part_index * 0.377, 1.0) - 0.5]


func is_down(part_index: int) -> bool:
	return _falling.has(part_index)


## Stelle eines Punkts mit Durchbiegung.
func node_at(point: Vector2i) -> Vector2:
	var pos := Rules.world(point)
	return pos + _disp[_index[point]] if _index.has(point) else pos


func _process(delta: float) -> void:
	_time += delta
	for i: int in _pop.keys():
		_pop[i] += delta
		if _pop[i] > 0.4:
			_pop.erase(i)
		_dirty = true
	if visible and (_dirty or not _falling.is_empty()):
		_dirty = false
		_draw_parts()


func _color_of(i: int, kind: int) -> Color:
	var color := COLORS[kind]
	if i < _stress.size():
		var s := _stress[i]
		var heat := GREEN.lerp(YELLOW, clampf((s - 0.35) / 0.4, 0.0, 1.0)).lerp(RED, clampf((s - 0.75) / 0.25, 0.0, 1.0))
		color = color.lerp(heat, 0.72)
	return color


func _draw_parts() -> void:
	var hidden := Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -100, 0))
	var used := {}
	for i in _ends.size():
		var e: Array = _ends[i]
		var kind: int = e[2]
		var a := Rules.world(_nodes[e[0]]) + _disp[e[0]]
		var b := Rules.world(_nodes[e[1]]) + _disp[e[1]]
		var middle := Vector3((a.x + b.x) / 2.0, (a.y + b.y) / 2.0, 0)
		var angle := (b - a).angle()
		var long := a.distance_to(b)
		var roll := 0.0
		if _falling.has(i):
			var f: Array = _falling[i]
			var t := maxf(_time - f[0], 0.0)
			middle += Vector3(f[2] * t, -0.5 * FALL * t * t, f[2] * t * 0.8)
			angle += f[1] * t
			roll = f[1] * t * 0.4
			if middle.y < floor_y - 1.5:
				for k in PER_PART:
					_multi.set_instance_transform(i * PER_PART + k, hidden)
				continue
		else:
			used[e[0]] = true
			used[e[1]] = true
		var grow := 1.0
		if _pop.has(i):
			var t: float = _pop[i] / 0.4
			grow = 1.0 + sin(t * PI * 2.0) * 0.5 * (1.0 - t)
		var basis := Basis(Vector3.BACK, angle) * Basis(Vector3.RIGHT, roll)
		var at := Transform3D(basis, middle)
		var color := _color_of(i, kind)
		var k := i * PER_PART
		var thick := THICK[kind] * grow
		if kind == Rules.Kind.ROAD:
			_put(k, at, Vector3(0, 0, 0), Vector3(long + 0.04, thick, Rules.ROAD_WIDTH), color)
			for s in 2:
				_put(k + 1 + s, at, Vector3(0, 0.24, (s * 2 - 1) * (Rules.ROAD_WIDTH / 2.0 - 0.05)), Vector3(long, 0.06, 0.06), Color(0.95, 0.93, 0.9))
		else:
			for s in 2:
				_put(k + s, at, Vector3(0, 0, (s * 2 - 1) * SIDE_Z), Vector3(long, thick, thick), color)
			if kind == Rules.Kind.ROPE:
				_multi.set_instance_transform(k + 2, hidden)
			else:
				_put(k + 2, at, Vector3.ZERO, Vector3(thick * 0.8, thick * 0.8, SIDE_Z * 2.0), color.darkened(0.15))
	var base := _ends.size() * PER_PART
	for n in _nodes.size():
		var pos := Rules.world(_nodes[n]) + _disp[n]
		for s in 2:
			if used.has(n):
				_put(base + n * 2 + s, Transform3D(Basis(Vector3.BACK, PI / 4.0), Vector3(pos.x, pos.y, 0)),
						Vector3(0, 0, (s * 2 - 1) * (SIDE_Z + 0.08)), Vector3(0.26, 0.26, 0.12), Color(0.32, 0.31, 0.36))
			else:
				_multi.set_instance_transform(base + n * 2 + s, hidden)


func _put(index: int, at: Transform3D, offset: Vector3, size: Vector3, color: Color) -> void:
	_multi.set_instance_transform(index, Transform3D(at.basis * Basis.from_scale(size), at * offset))
	_multi.set_instance_color(index, color)
