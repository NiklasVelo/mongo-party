extends RefCounted
## Rennstrecke: geschlossene Kurve aus Kontrollpunkten (Catmull-Rom), flach auf y = 0.
## Liefert die Mittellinie als Stützpunkte (alle ~2 m) für Fortschritt, Bots und Minikarte
## und baut die Optik (Asphalt, Randsteine, Begrenzung, Start/Ziel, Boost-Felder, Bäume).
## Alles entsteht deterministisch, ist also auf allen Rechnern gleich.

## Halbe Fahrbahnbreite
const HALF_WIDTH := 6.5
## Ab hier (seitlicher Abstand zur Mitte) ist eine feste Begrenzung
const LIMIT := HALF_WIDTH + 6.0
const STEP := 2.0

const CONTROL: Array[Vector2] = [
	# Enge Kehren und Schikanen, damit sich Driften lohnt
	Vector2(0, -62), Vector2(50, -70), Vector2(84, -64), Vector2(94, -42), Vector2(76, -26),
	Vector2(42, -30), Vector2(24, -8), Vector2(42, 16), Vector2(80, 20), Vector2(98, 44),
	Vector2(88, 70), Vector2(58, 70), Vector2(34, 56), Vector2(8, 82), Vector2(-26, 96),
	Vector2(-56, 82), Vector2(-62, 56), Vector2(-38, 42), Vector2(-42, 18), Vector2(-76, 8),
	Vector2(-92, -22), Vector2(-72, -48), Vector2(-36, -64),
]
## Boost-Felder: [Anteil der Strecke 0..1, seitlicher Versatz]
const BOOSTS: Array = [[0.12, -2.0], [0.37, 2.0], [0.56, 0.0], [0.8, -2.5]]

var points := PackedVector2Array()
var tangents := PackedVector2Array()
var cum := PackedFloat32Array()
var length := 0.0
## Stützpunkt-Indizes der Boost-Felder und ihre Mittelpunkte
var boost_spots: Array[Vector2] = []


func _init() -> void:
	_sample()


func count() -> int:
	return points.size()


func normal(i: int) -> Vector2:
	var t := tangents[i]
	return Vector2(t.y, -t.x)


## Nächster Stützpunkt. hint >= 0: nur in der Nähe suchen (verhindert Sprünge an
## Stellen, an denen sich die Strecke nahe kommt).
func nearest(pos: Vector2, hint := -1, window := 30) -> int:
	var n := points.size()
	var best := 0
	var best_d := INF
	if hint < 0:
		for i in n:
			var d := points[i].distance_squared_to(pos)
			if d < best_d:
				best_d = d
				best = i
		return best
	for k in range(-window, window + 1):
		var i := posmod(hint + k, n)
		var d := points[i].distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = i
	return best


## Seitlicher Abstand von der Mittellinie (positiv = links in Fahrtrichtung).
func lateral(pos: Vector2, i: int) -> float:
	return (pos - points[i]).dot(normal(i))


func world(i: int, side := 0.0) -> Vector3:
	var p := points[posmod(i, points.size())] + normal(posmod(i, points.size())) * side
	return Vector3(p.x, 0, p.y)


## Fahrtrichtung am Stützpunkt als Rotation um Y (Vorne = -Z).
func heading(i: int) -> float:
	var t := tangents[posmod(i, points.size())]
	return atan2(-t.x, -t.y)


func _sample() -> void:
	var dense: Array[Vector2] = []
	var n := CONTROL.size()
	for i in n:
		var p0 := CONTROL[posmod(i - 1, n)]
		var p1 := CONTROL[i]
		var p2 := CONTROL[(i + 1) % n]
		var p3 := CONTROL[(i + 2) % n]
		for s in 40:
			var t := s / 40.0
			var t2 := t * t
			var t3 := t2 * t
			dense.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
					+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	# Gleichmäßig neu abtasten
	var total := 0.0
	var seg: Array[float] = []
	for i in dense.size():
		var d := dense[i].distance_to(dense[(i + 1) % dense.size()])
		seg.append(d)
		total += d
	var count_out := int(total / STEP)
	var step := total / count_out
	var j := 0
	var acc := 0.0
	for k in count_out:
		var target := k * step
		while acc + seg[j] < target:
			acc += seg[j]
			j += 1
		var f := (target - acc) / seg[j]
		points.append(dense[j].lerp(dense[(j + 1) % dense.size()], f))
		cum.append(target)
	length = total
	for i in points.size():
		var t := (points[(i + 1) % points.size()] - points[posmod(i - 1, points.size())]).normalized()
		tangents.append(t)
	for b: Array in BOOSTS:
		var i := int(b[0] * points.size())
		boost_spots.append(points[i] + normal(i) * float(b[1]))


# --- Optik -------------------------------------------------------------------------

func build(root: Node3D) -> void:
	var n := points.size()
	# Wiese
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(420, 420)
	ground.mesh = plane
	ground.position = Vector3(5, -0.02, 14)
	ground.material_override = SurfaceMaterial.make(Color(0.42, 0.62, 0.3), SurfaceMaterial.Kind.GRASS)
	root.add_child(ground)
	# Asphalt
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var k := (i + 1) % n
		_quad(st, world(i, HALF_WIDTH), world(i, -HALF_WIDTH), world(k, -HALF_WIDTH), world(k, HALF_WIDTH), 0.0)
	_add(root, st, SurfaceMaterial.make(Color(0.3, 0.3, 0.33), SurfaceMaterial.Kind.STONE))
	# Randsteine (rot/weiß), Mittellinie (gestrichelt), Kiesbett
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var k := (i + 1) % n
		var c := Color(0.85, 0.15, 0.12) if (i / 2) % 2 == 0 else Color(0.95, 0.95, 0.95)
		st.set_color(c)
		_quad(st, world(i, HALF_WIDTH + 0.9), world(i, HALF_WIDTH), world(k, HALF_WIDTH), world(k, HALF_WIDTH + 0.9), 0.02)
		_quad(st, world(i, -HALF_WIDTH), world(i, -HALF_WIDTH - 0.9), world(k, -HALF_WIDTH - 0.9), world(k, -HALF_WIDTH), 0.02)
		if i % 4 < 2:
			st.set_color(Color(0.95, 0.92, 0.8))
			_quad(st, world(i, 0.12), world(i, -0.12), world(k, -0.12), world(k, 0.12), 0.015)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.roughness = 0.7
	_add(root, st, paint)
	# Begrenzung: niedrige Mauer aus Reifenstapeln-Optik (rot/weiß)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var k := (i + 1) % n
		st.set_color(Color(0.8, 0.12, 0.1) if (i / 3) % 2 == 0 else Color(0.92, 0.92, 0.9))
		for side in [LIMIT, -LIMIT]:
			var a := world(i, side)
			var b := world(k, side)
			var up := Vector3(0, 0.9, 0)
			st.set_normal(Vector3.UP)
			for v in [a, b, b + up, a, b + up, a + up]:
				st.add_vertex(v)
	var wall := StandardMaterial3D.new()
	wall.vertex_color_use_as_albedo = true
	wall.cull_mode = BaseMaterial3D.CULL_DISABLED
	wall.roughness = 0.8
	_add(root, st, wall)
	_start_line(root)
	_boost_pads(root)
	_trees(root)


func _start_line(root: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 10
	for r in 2:
		for c in cols:
			st.set_color(Color.WHITE if (r + c) % 2 == 0 else Color(0.08, 0.08, 0.08))
			var s0 := lerpf(HALF_WIDTH, -HALF_WIDTH, float(c) / cols)
			var s1 := lerpf(HALF_WIDTH, -HALF_WIDTH, float(c + 1) / cols)
			var t := tangents[0]
			var off0 := Vector3(t.x, 0, t.y) * (r - 1) * 1.3
			var off1 := Vector3(t.x, 0, t.y) * r * 1.3
			_quad(st, world(0, s0) + off0, world(0, s1) + off0, world(0, s1) + off1, world(0, s0) + off1, 0.03)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	_add(root, st, mat)
	# Torbogen über Start/Ziel mit Leuchtband
	var h := heading(0)
	var gate := Node3D.new()
	gate.position = world(0)
	gate.rotation.y = h
	root.add_child(gate)
	for x in [-HALF_WIDTH - 1.2, HALF_WIDTH + 1.2]:
		_box(gate, Vector3(0.6, 5.5, 0.6), Vector3(x, 2.75, 0), Color(0.2, 0.2, 0.24))
	_box(gate, Vector3(HALF_WIDTH * 2 + 3.0, 1.2, 0.5), Vector3(0, 5.6, 0), Color(0.15, 0.15, 0.18))
	var glow := _box(gate, Vector3(HALF_WIDTH * 2 + 2.6, 0.25, 0.55), Vector3(0, 5.15, 0), Color(1, 0.8, 0.3))
	var mat2 := glow.material_override as StandardMaterial3D
	mat2.emission_enabled = true
	mat2.emission = Color(1, 0.75, 0.3)
	mat2.emission_energy_multiplier = 2.5
	# Schachbrett-Banner
	for c in 12:
		var col := Color.WHITE if c % 2 == 0 else Color(0.08, 0.08, 0.08)
		_box(gate, Vector3(1.0, 0.5, 0.52), Vector3(-5.5 + c, 5.85, 0), col)


func _boost_pads(root: Node3D) -> void:
	for spot in boost_spots:
		var i := nearest(spot)
		var pad := Node3D.new()
		pad.position = Vector3(spot.x, 0.03, spot.y)
		pad.rotation.y = heading(i)
		root.add_child(pad)
		var base := _box(pad, Vector3(3.0, 0.04, 4.0), Vector3.ZERO, Color(0.15, 0.1, 0.05))
		base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for k in 3:
			for side in [-1.0, 1.0]:
				var arrow := _box(pad, Vector3(1.3, 0.05, 0.35), Vector3(side * 0.55, 0.02, 1.0 - k * 1.0), Color(1, 0.6, 0.1))
				arrow.rotation.y = side * 0.6
				var m := arrow.material_override as StandardMaterial3D
				m.emission_enabled = true
				m.emission = Color(1, 0.55, 0.1)
				m.emission_energy_multiplier = 2.2
				arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _trees(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var trunk := SurfaceMaterial.make(Color(0.42, 0.3, 0.2), SurfaceMaterial.Kind.WOOD)
	var leaves := SurfaceMaterial.make(Color(0.28, 0.52, 0.24), SurfaceMaterial.Kind.FOLIAGE)
	var placed := 0
	var tries := 0
	while placed < 110 and tries < 3000:
		tries += 1
		var p := Vector2(rng.randf_range(-190, 200), rng.randf_range(-180, 210))
		var i := nearest(p)
		if points[i].distance_to(p) < LIMIT + 3.0:
			continue
		placed += 1
		var s := rng.randf_range(0.8, 1.5)
		var t := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(0.5, 2.4, 0.5) * s
		t.mesh = tm
		t.position = Vector3(p.x, 1.2 * s, p.y)
		t.material_override = trunk
		root.add_child(t)
		var c := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(2.4, 2.0, 2.4) * s
		c.mesh = cm
		c.position = Vector3(p.x, 3.1 * s, p.y)
		c.rotation.y = rng.randf() * TAU
		c.material_override = leaves
		root.add_child(c)


# --- Bausteine ------------------------------------------------------------------------

## Viereck a-b-c-d (Umlaufsinn egal): beide Dreiecke werden so sortiert, dass sie nach
## oben zeigen.
func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, y: float) -> void:
	var lift := Vector3(0, y, 0)
	_tri(st, a + lift, b + lift, c + lift)
	_tri(st, a + lift, c + lift, d + lift)


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.set_normal(Vector3.UP)
	st.set_uv(Vector2(a.x, a.z))
	if (b - a).cross(c - a).y < 0.0:
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)
	else:
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(b)


func _add(root: Node3D, st: SurfaceTool, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	root.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.7
	mi.material_override = mat
	parent.add_child(mi)
	return mi
