extends Node3D
## Seegebiet der Piratenschiffe, nur Bild: Meer mit Untiefen, Inseln mit eigenem Thema, Felsriff am Rand, ferne
## Inseln, Möwen, Delfine und ein Krake hinter dem Riff. Die Hügel haben genau die Höhen aus
## schiff_rules.gd (island_ground), denn darauf laufen die Figuren.

const Rules := preload("res://minigames/piratenschiffe/schiff_rules.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const SeaShader := preload("res://minigames/piratenschiffe/piratenmeer.gdshader")

const SAND := Color(0.96, 0.86, 0.62)
const GRASS := Color(0.42, 0.7, 0.32)
const ROCK := Color(0.52, 0.47, 0.5)
const WOOD := Color(0.55, 0.37, 0.22)
const CREAM := Color(0.96, 0.92, 0.83)
const FIRE := Color(2.0, 0.95, 0.25)

var _gulls: Array = [] # [Knoten, Mitte, Radius, Takt]
var _dolphins: Array = []
var _arms: Array = []
var _beam: Node3D
var _time := 0.0


func build(arena: float, island_list: Array) -> void:
	_sea(arena, island_list)
	for i in island_list.size():
		_island(island_list[i][0], island_list[i][1], i)
	_reef(arena)
	_far_islands(arena)
	for i in 9:
		var center: Vector2 = island_list[i % island_list.size()][0]
		_gulls.append([_gull(), Vector3(center.x, 17.0 + 3.0 * (i % 4), center.y), 9.0 + 4.0 * (i % 3), i * 1.9])
	for i in 5:
		_dolphins.append([_dolphin(), Vector3.ZERO, i * 0.55, arena])
	_kraken(arena)


func _process(delta: float) -> void:
	_time += delta
	for entry: Array in _gulls:
		var node: Node3D = entry[0]
		var a: float = _time * 0.35 + entry[3]
		var center: Vector3 = entry[1]
		node.position = center + Vector3(cos(a) * entry[2], sin(_time * 0.8 + entry[3]) * 1.2, sin(a) * entry[2])
		node.rotation = Vector3(0, -a + PI, 0.3)
		var flap := sin(_time * 7.0 + entry[3]) * 0.45 * float(fmod(_time + entry[3], 5.0) < 2.4)
		(node.get_child(0) as Node3D).rotation.z = 0.15 + flap
		(node.get_child(1) as Node3D).rotation.z = -0.15 - flap
	for i in _dolphins.size():
		var node: Node3D = _dolphins[i][0]
		var a: float = _time * 0.07 - _dolphins[i][2] * 0.06
		var way: float = _dolphins[i][3] * 0.86
		var beat: float = _time * 2.3 - _dolphins[i][2] * 2.0
		node.position = Vector3(sin(a) * (way + i % 2 * 3.0), sin(beat) * 1.7 - 0.9, cos(a) * (way + i % 2 * 3.0))
		node.rotation = Vector3(cos(beat) * 0.75, a - PI / 2.0, 0)
	for entry: Array in _arms:
		var joints: Array = entry[0]
		for k in joints.size():
			var bend := 0.1 + 0.15 * sin(_time * 0.9 + entry[1] - k * 0.55)
			(joints[k] as Node3D).rotation = Vector3(bend, 0, 0.1 * sin(_time * 0.6 + entry[1] * 2.0 - k * 0.4))
	if _beam:
		_beam.rotation.y = _time * 0.5


# --- Meer ------------------------------------------------------------------------------------

func _sea(arena: float, island_list: Array) -> void:
	var sea := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (arena * 2.0 + 500.0)
	plane.subdivide_width = 180
	plane.subdivide_depth = 180
	sea.mesh = plane
	var material := ShaderMaterial.new()
	material.shader = SeaShader
	var spots := PackedVector3Array()
	for i in mini(Rules.MAX_ISLANDS, island_list.size()):
		var center: Vector2 = island_list[i][0]
		spots.append(Vector3(center.x, center.y, float(island_list[i][1]) + 0.4))
	material.set_shader_parameter(&"island_count", spots.size())
	spots.resize(Rules.MAX_ISLANDS)
	material.set_shader_parameter(&"islands", spots)
	sea.material_override = material
	sea.position.y = -0.15
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)


# --- Inseln ----------------------------------------------------------------------------------

func _island(center: Vector2, radius: float, index: int) -> void:
	var root := Node3D.new()
	root.position = Vector3(center.x, 0, center.y)
	add_child(root)
	var poly := LowPoly.new(1720 + index * 37)
	var rng := poly.rng
	_hill(poly, radius)
	var palms := clampi(int(radius / 2.2), 3, 10)
	for i in palms:
		var angle := TAU * i / palms + rng.randf_range(-0.3, 0.3)
		_palm(poly, _on(angle, rng.randf_range(0.55, 0.84) * radius, radius), rng.randf_range(4.8, 7.6))
	for i in clampi(int(radius / 2.4), 3, 8):
		var angle := rng.randf() * TAU
		var d := rng.randf_range(0.96, 1.1) * radius
		var size := rng.randf_range(0.8, 1.9)
		poly.rock(Vector3(size, size * 1.2, size), Vector3(sin(angle) * d, 0.3, cos(angle) * d), ROCK.lightened(rng.randf() * 0.12), 0.35, 7)
	for i in int(radius * 2.2): # Büsche, Blumen und Muscheln
		var angle := rng.randf() * TAU
		var share := rng.randf_range(0.2, 0.93)
		var at := _on(angle, share * radius, radius)
		if share > 0.86:
			poly.rock(Vector3(0.22, 0.12, 0.2), at, [CREAM, Color(1, 0.7, 0.6), Color(0.95, 0.5, 0.35)][i % 3], 0.1, 5)
		elif i % 3 == 0:
			poly.rock(Vector3(0.8, 0.55, 0.8), at + Vector3(0, 0.2, 0), GRASS.darkened(0.15 + rng.randf() * 0.1), 0.25, 7)
		else:
			poly.cone(0.04, 0.03, 0.4, at, GRASS.darkened(0.25), 4)
			poly.rock(Vector3(0.17, 0.12, 0.17), at + Vector3(0, 0.45, 0), [Color(1.0, 0.45, 0.4), Color(1, 0.85, 0.35), Color(0.95, 0.6, 0.9)][i % 3], 0.0, 5)
	# Der Leuchtturm steht nur auf der großen Insel in der Mitte (manche Karten haben keine)
	match 0 if radius >= Rules.CENTER_ISLAND else 1 + (index + 5) % 6:
		0:
			_lighthouse(poly, root, radius)
		1:
			_hut(poly, _on(0.6, radius * 0.6, radius), 0.6)
		2:
			_wreck(poly, _on(2.4, radius * 0.86, radius), 2.0)
		3:
			_ruins(poly, radius)
		4:
			_camp(poly, _on(4.0, radius * 0.62, radius))
		5:
			_dig(poly, _on(1.2, radius * 0.7, radius))
		_:
			_idol(poly, _on(3.3, radius * 0.4, radius))
	poly.commit(root)


## Punkt auf der Insel im Abstand d, Höhe wie in den Regeln.
static func _on(angle: float, d: float, radius: float) -> Vector3:
	return Vector3(sin(angle) * d, Rules.island_ground(d, radius), cos(angle) * d)


## Hügel aus Ringen; die Knicke liegen genau da, wo die Regeln sie haben.
func _hill(poly: LowPoly, radius: float) -> void:
	const SIDES := 30
	var rng := poly.rng
	var shares: Array[float] = [0.0, 0.12, 0.28, 0.45, 0.58, 0.72, 0.88, 0.92]
	var rings: Array[float] = []
	for share in shares:
		rings.append(share * radius)
	rings.append(radius + 1.2)
	for r in rings.size() - 1:
		for s in SIDES:
			var a0 := TAU * s / SIDES
			var a1 := TAU * (s + 1) / SIDES
			var p := _on(a0, rings[r], radius)
			var q := _on(a1, rings[r], radius)
			var p2 := _on(a0, rings[r + 1], radius)
			var q2 := _on(a1, rings[r + 1], radius)
			var tone := SAND
			if r <= 5:
				tone = GRASS.lightened(0.1 - 0.03 * r)
				if r == 5 and rng.randf() < 0.45 or r == 4 and rng.randf() < 0.1:
					tone = SAND.lerp(GRASS, 0.7)
			tone = tone.lightened(rng.randf() * 0.07).darkened(rng.randf() * 0.07)
			if r > 0:
				poly.tri(p, q, q2, tone)
			poly.tri(p, q2, p2, tone.darkened(0.03))
	poly.cone(radius * 0.95, radius + 1.15, 1.6, Vector3(0, -3.1, 0), SAND.darkened(0.2), 20)


func _palm(poly: LowPoly, base: Vector3, height: float) -> void:
	var rng := poly.rng
	var lean := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * rng.randf_range(0.5, 1.8)
	var last := base - Vector3(0, 0.3, 0)
	for k in 6:
		var t := (k + 1) / 6.0
		var next := base + Vector3(0, height * t, 0) + lean * t * t
		var way := next - last
		var turn := Basis(Quaternion(Vector3.UP, way.normalized())).get_euler()
		poly.cone(0.34 - 0.035 * k, 0.24 - 0.03 * k, way.length() + 0.05, last, Color(0.62, 0.46, 0.3).darkened(0.1 * (k % 2)), 6, turn)
		last = next
	for k in 8:
		var a := TAU * k / 8.0 + rng.randf() * 0.3
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-sin(a), 0, cos(a))
		var tone := Color(0.26, 0.6, 0.27).lightened(rng.randf() * 0.14)
		var from := last
		for part in 3: # Wedel biegt sich nach unten
			var to := last + out * (1.15 * (part + 1)) + Vector3(0, [0.45, 0.25, -0.65][part], 0)
			var wide_a: float = [0.12, 0.5, 0.42][part]
			var wide_b: float = [0.5, 0.42, 0.02][part]
			var drop := Vector3(0, -0.16, 0)
			for hand: float in [-1.0, 1.0]:
				var a0 := from + side * hand * wide_a + drop
				var b0 := to + side * hand * wide_b + drop
				if hand > 0:
					poly.quad(from, to, b0, a0, tone)
					poly.quad(from, a0, b0, to, tone.darkened(0.25))
				else:
					poly.quad(from, a0, b0, to, tone.darkened(0.08))
					poly.quad(from, to, b0, a0, tone.darkened(0.25))
			from = to
	for k in 3:
		poly.rock(Vector3.ONE * 0.2, last + Vector3(cos(k * 2.1) * 0.28, -0.2, sin(k * 2.1) * 0.28), Color(0.45, 0.3, 0.18), 0.0, 6)


func _lighthouse(poly: LowPoly, root: Node3D, radius: float) -> void:
	var top := Rules.ISLAND_HEIGHT + 0.7
	for i in 9: # Felsfuß
		var a := TAU * i / 9.0
		poly.rock(Vector3(1.0, 0.9, 1.0), Vector3(cos(a) * 2.3, top + 0.1, sin(a) * 2.3), ROCK, 0.3, 7)
	for k in 7:
		poly.cone(2.25 - k * 0.17, 2.08 - k * 0.17, 2.3, Vector3(0, top + k * 2.3, 0), Color(0.86, 0.24, 0.2) if k % 2 == 0 else CREAM, 14)
	var crown := top + 16.1
	poly.block(Vector3(0.9, 1.7, 0.2), Vector3(0, top + 0.9, 2.15), WOOD)
	for k in 3:
		poly.block(Vector3(0.5, 0.7, 0.14), Vector3(0, top + 5.0 + k * 4.0, 1.95 - k * 0.3), Color(1.7, 1.2, 0.5), Vector3(-0.07, 0, 0), true)
	poly.cone(1.9, 1.9, 0.25, Vector3(0, crown, 0), Color(0.3, 0.28, 0.34), 14)
	for i in 14:
		var a := TAU * i / 14.0
		poly.block(Vector3(0.07, 0.8, 0.07), Vector3(cos(a) * 1.8, crown + 0.6, sin(a) * 1.8), CREAM)
	poly.cone(1.82, 1.82, 0.08, Vector3(0, crown + 1.0, 0), Color(0.86, 0.24, 0.2), 14)
	poly.block(Vector3(1.3, 1.7, 1.3), Vector3(0, crown + 1.1, 0), Color(2.2, 1.7, 0.8), Vector3(0, 0.4, 0), true)
	poly.cone(1.5, 0.1, 1.4, Vector3(0, crown + 2.0, 0), Color(0.86, 0.24, 0.2), 12)
	poly.rock(Vector3.ONE * 0.24, Vector3(0, crown + 3.5, 0), Color(1.0, 0.82, 0.3), 0.0, 7)
	_beam = Node3D.new() # der Lichtkopf dreht sich
	_beam.position = Vector3(0, crown + 1.1, 0)
	root.add_child(_beam)
	var lamp := LowPoly.new(3)
	for side: float in [-1.0, 1.0]:
		lamp.block(Vector3(0.9, 0.9, 0.3), Vector3(0, 0, side * 0.85), Color(3.0, 2.4, 1.2), Vector3.ZERO, true)
	lamp.commit(_beam, false)
	_hut(poly, _on(2.2, radius * 0.6, radius), 2.2)
	_chest(poly, _on(0.9, radius * 0.4, radius), 1.7)
	# Steg am Strand
	for i in 5:
		var at := Vector3(0.0, 0.95, -radius * 0.9 - i * 0.62)
		poly.block(Vector3(2.0, 0.12, 0.52), at, WOOD.lightened(0.1 * (i % 2)))
		if i % 4 == 0:
			for x: float in [-1.0, 1.0]:
				poly.cone(0.16, 0.14, 3.6, at + Vector3(x, -2.6, 0), WOOD.darkened(0.25), 6)


func _hut(poly: LowPoly, at: Vector3, turn: float) -> void:
	var basis := Basis(Vector3.UP, turn)
	var put := func(size: Vector3, pos: Vector3, color: Color, glow := false) -> void:
		poly.box(size, Transform3D(basis, at + basis * pos), color, glow)
	for x: float in [-1.6, 1.6]:
		for z: float in [-1.3, 1.3]:
			put.call(Vector3(0.22, 3.2, 0.22), Vector3(x, 0.4, z), WOOD.darkened(0.2))
	put.call(Vector3(3.8, 0.18, 3.2), Vector3(0, 0.75, 0), WOOD)
	for i in 6:
		put.call(Vector3(0.5, 1.5, 0.12), Vector3(-1.35 + i * 0.54, 1.55, -1.3), Color(0.8, 0.64, 0.4).darkened(0.08 * (i % 2)))
	for side: float in [-1.0, 1.0]:
		put.call(Vector3(0.12, 1.5, 2.6), Vector3(side * 1.6, 1.55, 0), Color(0.8, 0.64, 0.4))
	poly.cone(2.9, 0.15, 1.9, at + Vector3(0, 2.1, 0), Color(0.86, 0.7, 0.36), 9, Vector3(0, turn, 0))
	poly.cone(2.2, 0.1, 1.5, at + Vector3(0, 2.75, 0), Color(0.93, 0.78, 0.44), 9, Vector3(0, turn + 0.3, 0))
	put.call(Vector3(0.3, 0.4, 0.3), Vector3(0, 1.7, 0.9), FIRE, true)
	put.call(Vector3(1.6, 0.5, 0.5), Vector3(0.4, 1.1, -0.8), Color(0.86, 0.35, 0.3))


func _chest(poly: LowPoly, at: Vector3, size: float) -> void:
	poly.block(Vector3(1.0, 0.55, 0.7) * size, at + Vector3(0, 0.27, 0) * size, WOOD.darkened(0.1), Vector3(0, 0.6, 0))
	for i in 9:
		poly.rock(Vector3.ONE * 0.13 * size, at + Vector3(sin(i * 2.0) * 0.28, 0.58 + 0.03 * (i % 3), cos(i * 2.4) * 0.17) * size, Color(1.5, 1.05, 0.25), 0.0, 6)
	poly.box(Vector3(1.05, 0.12, 0.7) * size, Transform3D(Basis(Vector3.UP, 0.6) * Basis(Vector3.RIGHT, -1.1), at + Vector3(-0.2, 0.85, -0.38) * size), WOOD)
	for x: float in [-0.38, 0.38]:
		poly.box(Vector3(0.1, 0.57, 0.73) * size, Transform3D(Basis(Vector3.UP, 0.6), at + Basis(Vector3.UP, 0.6) * Vector3(x, 0.28, 0) * size), Color(0.9, 0.7, 0.25))


## Gestrandetes Wrack mit gebrochenem Mast.
func _wreck(poly: LowPoly, at: Vector3, turn: float) -> void:
	var basis := Basis(Vector3.UP, turn) * Basis(Vector3.FORWARD, 0.4)
	for i in 9: # Spanten
		var z := -4.0 + i
		var wide := 1.9 * sqrt(1.0 - pow(absf(z) / 5.2, 2.0))
		for side: float in [-1.0, 1.0]:
			poly.box(Vector3(0.22, 2.3 + 0.5 * (i % 3), 0.25), Transform3D(basis * Basis(Vector3.FORWARD, side * -0.35), at + basis * Vector3(side * wide, 0.9, z)), WOOD.darkened(0.3))
			if i < 8 and (i + int(side)) % 4 != 1:
				for h in 3:
					poly.box(Vector3(0.1, 0.42, 1.05), Transform3D(basis * Basis(Vector3.FORWARD, side * -0.35), at + basis * Vector3(side * (wide + 0.1 + h * 0.17), 0.3 + h * 0.5, z + 0.5)), WOOD.lightened(0.06 * h))
	poly.box(Vector3(0.3, 5.0, 0.3), Transform3D(basis * Basis(Vector3.RIGHT, 0.5), at + basis * Vector3(0, 2.4, 0.6)), WOOD.darkened(0.15))
	poly.box(Vector3(2.8, 1.9, 0.06), Transform3D(basis * Basis(Vector3.RIGHT, 0.5), at + basis * Vector3(0.2, 3.2, 0.95)), CREAM.darkened(0.12))
	_chest(poly, at + Vector3(-2.2, 0.1, 2.2), 1.2)


func _ruins(poly: LowPoly, radius: float) -> void:
	for i in 7:
		var at := _on(TAU * i / 7.0, radius * 0.42, radius)
		var tall := 1.6 + 1.3 * ((i * 3) % 4)
		poly.block(Vector3(1.5, 0.4, 1.5), at, CREAM.darkened(0.12), Vector3(0, i, 0))
		poly.cone(0.52, 0.46, tall, at + Vector3(0, 0.2, 0), CREAM.darkened(0.05 * (i % 3)), 9)
		if i % 2 == 0:
			poly.block(Vector3(1.3, 0.35, 1.3), at + Vector3(0, tall + 0.35, 0), CREAM, Vector3(0, i, 0))
	var middle := Vector3(0, Rules.ISLAND_HEIGHT + 0.7, 0)
	poly.block(Vector3(1.7, 0.8, 1.7), middle + Vector3(0, 0.4, 0), CREAM.darkened(0.15))
	poly.rock(Vector3(0.55, 0.75, 0.55), middle + Vector3(0, 1.5, 0), Color(0.5, 1.6, 1.3), 0.1, 6)


func _camp(poly: LowPoly, at: Vector3) -> void:
	for i in 6:
		poly.rock(Vector3(0.3, 0.22, 0.3), at + Vector3(cos(i * 1.05) * 0.8, 0.1, sin(i * 1.05) * 0.8), ROCK, 0.2, 6)
	for i in 4:
		poly.block(Vector3(0.3, 1.2 - 0.2 * i, 0.3), at + Vector3(cos(i * 1.6) * 0.22, 0.6, sin(i * 1.6) * 0.22), FIRE.lerp(Color(2.2, 1.7, 0.5), i * 0.25), Vector3(0.15, i, 0.2), true)
	for i in 3:
		var a := i * 2.1 + 0.5
		poly.cone(0.3, 0.3, 2.0, at + Vector3(cos(a) * 2.3, 0.35, sin(a) * 2.3) + Vector3(-sin(a), 0, cos(a)), WOOD, 7, Vector3(PI / 2.0, -a + PI, 0))
	for i in 5: # Fässer
		poly.cone(0.42, 0.42, 1.0, at + Vector3(3.0 + (i % 3) * 0.9, 0.0 + (1.0 if i > 2 else -0.2), -1.4 + (i / 3) * 0.4), WOOD.lightened(0.05 * i), 9)


func _dig(poly: LowPoly, at: Vector3) -> void:
	for turn: float in [0.8, -0.8]: # hier liegt was
		poly.block(Vector3(3.0, 0.14, 0.55), at + Vector3(0, 0.1, 0), Color(0.85, 0.2, 0.17), Vector3(0, turn, 0))
	poly.rock(Vector3(1.2, 0.7, 1.0), at + Vector3(2.6, 0.1, 0.6), SAND.darkened(0.1), 0.25, 8)
	poly.block(Vector3(0.12, 1.9, 0.12), at + Vector3(2.5, 1.3, 0.5), WOOD, Vector3(0.2, 0, 0.25))
	poly.block(Vector3(0.6, 0.7, 0.08), at + Vector3(2.75, 0.5, 0.35), Color(0.6, 0.63, 0.7), Vector3(0.2, 0, 0.25))
	_chest(poly, at + Vector3(-2.3, 0.0, 0.9), 1.2)


## Steinerner Kopf mit Blätterkrone.
func _idol(poly: LowPoly, at: Vector3) -> void:
	var stone := Color(0.62, 0.6, 0.62)
	poly.block(Vector3(2.4, 3.6, 2.0), at + Vector3(0, 1.6, 0), stone, Vector3(0, 3.3, 0))
	var basis := Basis(Vector3.UP, 3.3)
	for x: float in [-0.6, 0.6]:
		poly.box(Vector3(0.55, 0.5, 0.2), Transform3D(basis, at + basis * Vector3(x, 2.4, 1.0)), stone.darkened(0.55))
		poly.box(Vector3(0.24, 0.24, 0.24), Transform3D(basis, at + basis * Vector3(x, 2.35, 1.02)), Color(1.9, 1.3, 0.3), true)
	poly.box(Vector3(0.45, 0.9, 0.5), Transform3D(basis, at + basis * Vector3(0, 1.8, 1.1)), stone.lightened(0.1))
	poly.box(Vector3(1.5, 0.3, 0.2), Transform3D(basis, at + basis * Vector3(0, 0.9, 1.0)), stone.darkened(0.5))
	poly.box(Vector3(2.8, 0.5, 2.3), Transform3D(basis, at + basis * Vector3(0, 3.2, 0)), stone.lightened(0.08))
	for i in 7:
		poly.cone(0.28, 0.0, 1.5, at + Vector3(cos(i * 0.9) * 0.9, 3.4, sin(i * 0.9) * 0.8), GRASS.darkened(0.1 * (i % 2)), 4, Vector3(sin(i * 0.9) * 0.6, 0, -cos(i * 0.9) * 0.6))


# --- Rand ------------------------------------------------------------------------------------

## Riff rund um das Seegebiet (dahinter geht es nicht weiter), in Stücken, damit nur Sichtbares gezeichnet wird.
func _reef(arena: float) -> void:
	const PARTS := 10
	var count := int(TAU * arena / 7.5)
	for part in PARTS:
		var poly := LowPoly.new(900 + part)
		var rng := poly.rng
		for i in range(part * count / PARTS, (part + 1) * count / PARTS):
			var a := TAU * i / count + rng.randf_range(-0.01, 0.01)
			var r := arena + rng.randf_range(4.0, 8.0)
			var tall := rng.randf_range(2.6, 6.0) + 6.5 * maxf(0.0, sin(a * 7.0)) * rng.randf_range(0.5, 1.0)
			var tone := Color(0.56, 0.5, 0.54).lerp(Color(0.72, 0.6, 0.52), 0.5 + 0.5 * sin(a * 5.0)).darkened(rng.randf() * 0.1)
			var at := Vector3(sin(a) * r, 0, cos(a) * r)
			poly.rock(Vector3(rng.randf_range(3.8, 5.6), tall, rng.randf_range(3.6, 5.0)), at, tone, 0.35, 8)
			if tall > 5.5: # bewachsene Kuppen
				poly.rock(Vector3(3.0, 1.1, 2.8), at + Vector3(0, tall * 0.86, 0), GRASS.darkened(rng.randf() * 0.15), 0.25, 8)
				if i % 3 == 0:
					_palm(poly, at + Vector3(0, tall * 0.95, 0), rng.randf_range(4.0, 6.0))
			elif i % 4 == 0:
				poly.rock(Vector3(1.6, 1.0, 1.6), at - Vector3(sin(a), 0, cos(a)) * 4.6, tone.lightened(0.1), 0.35, 7)
		poly.commit(self, false)


func _far_islands(arena: float) -> void:
	var poly := LowPoly.new(990)
	var rng := poly.rng
	for i in 11:
		var a := TAU * i / 11.0 + rng.randf_range(-0.15, 0.15)
		var r := arena + rng.randf_range(80.0, 150.0)
		var at := Vector3(sin(a) * r, -4.0, cos(a) * r)
		var tall := rng.randf_range(26.0, 52.0)
		var tone := Color(0.42, 0.6, 0.55).lerp(Color(0.5, 0.62, 0.74), rng.randf() * 0.6)
		poly.cone(tall * 0.95, tall * 0.35, tall * 0.6, at, tone, 9, Vector3(0, a, 0))
		poly.cone(tall * 0.35, tall * (0.12 if i % 3 else 0.2), tall * 0.4, at + Vector3(0, tall * 0.6, 0), tone.lightened(0.08), 8, Vector3(0, a, 0))
		if i % 3 == 0: # Vulkan
			poly.cone(tall * 0.19, tall * 0.17, 0.6, at + Vector3(0, tall, 0), Color(1.8, 0.6, 0.15), 8)
			for k in 4:
				poly.rock(Vector3.ONE * (4.0 + k * 2.0), at + Vector3(k * 5.0, tall + 6.0 + k * 6.5, 0), Color(0.86, 0.84, 0.88), 0.2, 8)
		poly.rock(Vector3(tall * 0.5, tall * 0.25, tall * 0.5), at + Vector3(cos(a) * tall * 0.9, 2, -sin(a) * tall * 0.9), tone.darkened(0.06), 0.3, 8)
	poly.commit(self, false)


func _kraken(arena: float) -> void:
	var skin := Color(0.62, 0.3, 0.62)
	var angle := 2.5
	var center := Vector3(sin(angle), 0, cos(angle)) * (arena + 24.0)
	var head := LowPoly.new(5)
	head.rock(Vector3(6.0, 7.5, 6.0), Vector3(0, 4.0, 0), skin, 0.08, 12)
	for side: float in [-1.0, 1.0]:
		head.rock(Vector3(1.5, 1.7, 0.8), Vector3(side * 2.3, 5.4, 5.3), Color(1.0, 0.92, 0.6), 0.0, 9)
		head.rock(Vector3(0.6, 1.1, 0.5), Vector3(side * 2.2, 5.3, 6.0), Color(0.1, 0.06, 0.14), 0.0, 7)
		head.block(Vector3(3.0, 0.6, 1.0), Vector3(side * 2.4, 7.2, 5.2), skin.darkened(0.25), Vector3(0.2, 0, side * 0.35))
	var root := Node3D.new()
	root.position = center
	root.rotation.y = angle + PI
	add_child(root)
	head.commit(root, false)
	for i in 6:
		var base := Node3D.new()
		var a := (i - 2.5) * 0.62
		base.position = Vector3(sin(a) * 12.5, -2.0, cos(a) * 9.0)
		base.rotation.y = a
		root.add_child(base)
		var joints: Array = []
		var parent := base
		for k in 7:
			var joint := Node3D.new()
			joint.position.y = 0.0 if k == 0 else 2.5
			parent.add_child(joint)
			var wide := 1.35 - k * 0.17
			var poly := LowPoly.new(i * 10 + k)
			poly.cone(wide, wide - 0.17 if k < 6 else 0.05, 2.7, Vector3.ZERO, skin.lightened(0.04 * k), 8)
			for n in 2:
				poly.rock(Vector3(wide * 0.42, wide * 0.42, 0.22), Vector3(0, 0.7 + n * 1.2, wide * 0.9), Color(0.98, 0.78, 0.82), 0.0, 7)
			poly.commit(joint, false)
			joints.append(joint)
			parent = joint
		_arms.append([joints, i * 1.1])


func _gull() -> Node3D:
	var root := Node3D.new()
	root.scale = Vector3.ONE * 1.5
	add_child(root)
	for side: float in [-1.0, 1.0]: # zuerst die Flügel, _process dreht sie
		var wing := Node3D.new()
		root.add_child(wing)
		var poly := LowPoly.new(1)
		poly.block(Vector3(0.75, 0.04, 0.32), Vector3(side * 0.42, 0.04, 0), CREAM)
		poly.block(Vector3(0.45, 0.04, 0.24), Vector3(side * 0.98, 0.04, 0.05), Color(0.45, 0.47, 0.55))
		poly.commit(wing, false)
	var body := LowPoly.new(2)
	body.rock(Vector3(0.16, 0.15, 0.46), Vector3.ZERO, Color.WHITE, 0.0, 7)
	body.cone(0.05, 0.0, 0.2, Vector3(0, 0.03, -0.44), Color(1.0, 0.7, 0.2), 4, Vector3(-PI / 2.0, 0, 0))
	body.commit(root, false)
	return root


func _dolphin() -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var poly := LowPoly.new(1)
	var skin := Color(0.4, 0.54, 0.7)
	poly.rock(Vector3(0.55, 0.6, 1.7), Vector3.ZERO, skin, 0.0, 9)
	poly.rock(Vector3(0.42, 0.42, 1.4), Vector3(0, -0.2, -0.1), Color(0.88, 0.93, 0.97), 0.0, 8)
	poly.cone(0.2, 0.08, 0.7, Vector3(0, -0.08, -1.5), skin, 6, Vector3(-PI / 2.0, 0, 0))
	poly.cone(0.35, 0.0, 0.75, Vector3(0, 0.45, 0.1), skin.darkened(0.1), 4, Vector3(0.6, 0, 0))
	poly.block(Vector3(1.5, 0.08, 0.5), Vector3(0, 0, 1.75), skin.darkened(0.1))
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.8, 0.08, 0.35), Vector3(side * 0.65, -0.3, -0.4), skin.darkened(0.1), Vector3(0, side * -0.5, side * -0.4))
	poly.commit(root, false)
	return root
