extends RefCounted
## Rennstrecke: geschlossene Kurve aus Kontrollpunkten (Catmull-Rom), flach auf y = 0.
## Liefert die Mittellinie als Stützpunkte (alle ~2 m) für Fortschritt, Bots und Minikarte
## und baut die Optik (Asphalt, Randsteine, Begrenzung, Start/Ziel, Boost-Felder, Deko).
## Alles entsteht deterministisch, ist also auf allen Rechnern gleich.
## Es gibt mehrere Strecken (LAYOUTS); jede Runde wählt der Server über die Rundensaat eine aus.

## Halbe Fahrbahnbreite
const HALF_WIDTH := 6.5
## Ab hier (seitlicher Abstand zur Mitte) ist eine feste Begrenzung
const LIMIT := HALF_WIDTH + 6.0
const STEP := 2.0
## Sicherheitsnetz: Wer so weit von der Mittellinie weg ist (hinter der Begrenzung) oder so tief
## unter der Fahrbahn, gilt als verloren und kommt an den letzten Kontrollpunkt zurück.
const LOST_DISTANCE := LIMIT + 4.0
const LOST_DEPTH := -2.0

## Die Strecken. Getrennte Streckenteile liegen mindestens 2 · LIMIT + 6 m auseinander, sonst
## sucht nearest() am falschen Teil (tools/kart_strecken_test.tscn prüft das).
## Felder: name, control (Kontrollpunkte), boosts ([Anteil 0..1, seitlicher Versatz]), Farben der
## Umgebung (ground, road, kerb, wall, wall_height, sky_top, sky_horizon, fog), deco und seed.
const LAYOUTS: Array[Dictionary] = [
	{
		"name": "Wiesenring",
		# Enge Kehren und Schikanen, damit sich Driften lohnt
		"control": [
			Vector2(0, -62), Vector2(50, -70), Vector2(84, -64), Vector2(94, -42), Vector2(76, -26),
			Vector2(42, -30), Vector2(24, -8), Vector2(42, 16), Vector2(80, 20), Vector2(98, 44),
			Vector2(88, 70), Vector2(58, 70), Vector2(34, 56), Vector2(8, 82), Vector2(-26, 96),
			Vector2(-56, 82), Vector2(-62, 56), Vector2(-38, 42), Vector2(-42, 18), Vector2(-76, 8),
			Vector2(-92, -22), Vector2(-72, -48), Vector2(-36, -64),
		],
		"boosts": [[0.12, -2.0], [0.37, 2.0], [0.56, 0.0], [0.8, -2.5]],
		"ground": Color(0.42, 0.62, 0.3), "ground_kind": SurfaceMaterial.Kind.GRASS,
		"road": Color(0.3, 0.3, 0.33),
		"kerb": [Color(0.85, 0.15, 0.12), Color(0.95, 0.95, 0.95)],
		"wall": [Color(0.8, 0.12, 0.1), Color(0.92, 0.92, 0.9)], "wall_height": 0.9,
		"sky_top": Color(0.3, 0.52, 0.88), "sky_horizon": Color(0.78, 0.86, 0.95), "fog": 0.004,
		"deco": "trees", "seed": 4242,
	},
	{
		"name": "Wüstencanyon",
		# Lange Gerade, weite Bögen und eine Kehre um einen Tafelberg
		"control": [
			Vector2(0, -80), Vector2(60, -82), Vector2(100, -70), Vector2(118, -40), Vector2(100, -14),
			Vector2(70, -20), Vector2(52, 4), Vector2(70, 30), Vector2(110, 40), Vector2(120, 75),
			Vector2(95, 100), Vector2(50, 96), Vector2(20, 70), Vector2(-10, 96), Vector2(-50, 100),
			Vector2(-80, 80), Vector2(-70, 50), Vector2(-100, 30), Vector2(-118, -5), Vector2(-105, -45),
			Vector2(-70, -72), Vector2(-36, -80),
		],
		"boosts": [[0.1, 1.5], [0.33, -2.0], [0.6, 2.0], [0.84, 0.0]],
		"ground": Color(0.86, 0.72, 0.5), "ground_kind": SurfaceMaterial.Kind.DIRT,
		"road": Color(0.36, 0.33, 0.31),
		"kerb": [Color(0.92, 0.5, 0.12), Color(0.96, 0.93, 0.85)],
		"wall": [Color(0.78, 0.5, 0.3), Color(0.88, 0.7, 0.48)], "wall_height": 1.2,
		"sky_top": Color(0.32, 0.55, 0.9), "sky_horizon": Color(0.96, 0.86, 0.7), "fog": 0.003,
		"deco": "desert", "seed": 1717,
	},
	{
		"name": "Schneepass",
		# Fließende Kurven mit einer Haarnadel im Tal
		"control": [
			Vector2(0, -70), Vector2(50, -74), Vector2(90, -60), Vector2(105, -25), Vector2(85, 5),
			Vector2(95, 40), Vector2(80, 80), Vector2(40, 95), Vector2(5, 75), Vector2(-15, 40),
			Vector2(-45, 30), Vector2(-60, 65), Vector2(-95, 70), Vector2(-115, 35), Vector2(-100, -5),
			Vector2(-115, -40), Vector2(-85, -68), Vector2(-40, -72),
		],
		"boosts": [[0.14, -1.5], [0.4, 2.0], [0.62, -2.0], [0.86, 1.0]],
		"ground": Color(0.9, 0.93, 0.97), "ground_kind": SurfaceMaterial.Kind.PLASTER,
		"road": Color(0.27, 0.29, 0.33),
		"kerb": [Color(0.2, 0.45, 0.9), Color(0.96, 0.97, 1.0)],
		"wall": [Color(0.94, 0.96, 1.0), Color(0.62, 0.8, 0.95)], "wall_height": 1.1,
		"sky_top": Color(0.42, 0.56, 0.78), "sky_horizon": Color(0.86, 0.9, 0.96), "fog": 0.006,
		"deco": "winter", "seed": 9090,
	},
]

## Die gewählte Strecke (Index in LAYOUTS) und ihre Daten
var index := 0
var layout: Dictionary
var points := PackedVector2Array()
var tangents := PackedVector2Array()
var cum := PackedFloat32Array()
var length := 0.0
## Stützpunkt-Indizes der Boost-Felder und ihre Mittelpunkte
var boost_spots: Array[Vector2] = []


func _init(p_index := 0) -> void:
	index = clampi(p_index, 0, LAYOUTS.size() - 1)
	layout = LAYOUTS[index]
	_sample()


## Strecke einer Runde aus der Rundensaat (auf allen Rechnern gleich).
static func pick(round_seed: int) -> int:
	return posmod(round_seed, LAYOUTS.size())


## Ist ein Kart hier verloren (hinter der Begrenzung, unter der Fahrbahn oder ungültig)?
## Sucht über die ganze Strecke, damit ein falscher Suchhinweis nicht täuscht.
func is_lost(pos: Vector3) -> bool:
	if not pos.is_finite() or pos.y < LOST_DEPTH:
		return true
	var p := Vector2(pos.x, pos.z)
	return points[nearest(p)].distance_to(p) > LOST_DISTANCE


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
	var control: Array = layout["control"]
	var n := control.size()
	for i in n:
		var p0: Vector2 = control[posmod(i - 1, n)]
		var p1: Vector2 = control[i]
		var p2: Vector2 = control[(i + 1) % n]
		var p3: Vector2 = control[(i + 2) % n]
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
	for b: Array in layout["boosts"]:
		var i := int(b[0] * points.size())
		boost_spots.append(points[i] + normal(i) * float(b[1]))


# --- Optik -------------------------------------------------------------------------

func build(root: Node3D) -> void:
	var n := points.size()
	# Boden (Wiese, Sand, Schnee)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(420, 420)
	ground.mesh = plane
	ground.position = Vector3(5, -0.02, 14)
	ground.material_override = SurfaceMaterial.make(layout["ground"], layout["ground_kind"])
	root.add_child(ground)
	# Asphalt
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var k := (i + 1) % n
		_quad(st, world(i, HALF_WIDTH), world(i, -HALF_WIDTH), world(k, -HALF_WIDTH), world(k, HALF_WIDTH), 0.0)
	_add(root, st, SurfaceMaterial.make(layout["road"], SurfaceMaterial.Kind.STONE))
	# Randsteine (rot/weiß), Mittellinie (gestrichelt), Kiesbett
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var k := (i + 1) % n
		var c: Color = layout["kerb"][(i / 2) % 2]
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
	# Begrenzung: durchgehende niedrige Mauer (Reifenstapel, Sandstein, Schneewall). Die eigentliche
	# Kollision ist unsichtbar: kartrennen.gd hält jedes Kart innerhalb von LIMIT.
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var k := (i + 1) % n
		st.set_color(layout["wall"][(i / 3) % 2])
		for side in [LIMIT, -LIMIT]:
			var a := world(i, side)
			var b := world(k, side)
			var up := Vector3(0, float(layout["wall_height"]), 0)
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
	match layout["deco"]:
		"desert":
			_desert(root)
		"winter":
			_winter(root)
		_:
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
		# Drei Winkel in Fahrtrichtung (vorne = -Z): innen vorn, die Außenenden weiter hinten
		for k in 3:
			for side in [-1.0, 1.0]:
				var arrow := _box(pad, Vector3(1.3, 0.05, 0.35), Vector3(side * 0.55, 0.02, 1.0 - k * 1.0), Color(1, 0.6, 0.1))
				arrow.rotation.y = -side * 0.6
				var m := arrow.material_override as StandardMaterial3D
				m.emission_enabled = true
				m.emission = Color(1, 0.55, 0.1)
				m.emission_energy_multiplier = 2.2
				arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _trees(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = layout["seed"]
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


## Wüste: Kakteen, Felsbrocken, Sanddünen und Tafelberge in der Ferne.
func _desert(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = layout["seed"]
	var cactus := SurfaceMaterial.make(Color(0.3, 0.52, 0.28), SurfaceMaterial.Kind.GRASS)
	var rock := SurfaceMaterial.make(Color(0.72, 0.45, 0.28), SurfaceMaterial.Kind.STONE)
	var sand := SurfaceMaterial.make(Color(0.82, 0.66, 0.44), SurfaceMaterial.Kind.DIRT)
	var layers: Array[Material] = [SurfaceMaterial.make(Color(0.7, 0.38, 0.22), SurfaceMaterial.Kind.STONE),
			SurfaceMaterial.make(Color(0.8, 0.52, 0.32), SurfaceMaterial.Kind.STONE),
			SurfaceMaterial.make(Color(0.88, 0.66, 0.44), SurfaceMaterial.Kind.STONE)]
	# Tafelberge: weit draußen, Schichten aus Sandstein
	for k in 10:
		var angle := TAU * k / 10.0 + rng.randf_range(-0.2, 0.2)
		var center := Vector2(cos(angle), sin(angle)) * rng.randf_range(175, 215) + Vector2(5, 14)
		var width := rng.randf_range(18, 34)
		var height := rng.randf_range(12, 26)
		var y := 0.0
		for layer in 3:
			var h := height / 3.0
			var size := Vector3(width, h, width * rng.randf_range(0.6, 1.0)) * (1.0 - layer * 0.12)
			var mi := _mesh_box(root, size, Vector3(center.x, y + h / 2.0, center.y), layers[layer])
			mi.rotation.y = angle
			y += h
	# Dünen
	for k in 26:
		var p := _free_spot(rng, LIMIT + 14.0)
		if not p.is_finite():
			continue
		var dune := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 1.0
		sphere.height = 2.0
		dune.mesh = sphere
		dune.scale = Vector3(rng.randf_range(7, 12), rng.randf_range(1.2, 2.6), rng.randf_range(7, 12))
		dune.position = Vector3(p.x, -0.3, p.y)
		dune.rotation.y = rng.randf() * TAU
		dune.material_override = sand
		root.add_child(dune)
	# Kakteen mit Armen
	for k in 70:
		var p := _free_spot(rng, LIMIT + 3.0)
		if not p.is_finite():
			continue
		var s := rng.randf_range(0.8, 1.4)
		var height := 3.2 * s
		_mesh_cylinder(root, 0.35 * s, height, Vector3(p.x, height / 2.0, p.y), cactus)
		for arm in rng.randi_range(0, 2):
			var dir := Vector2.from_angle(rng.randf() * TAU)
			var y := height * rng.randf_range(0.4, 0.6)
			var reach := 0.8 * s
			var mid := Vector3(p.x + dir.x * reach * 0.5, y, p.y + dir.y * reach * 0.5)
			_mesh_box(root, Vector3(reach, 0.4 * s, 0.4 * s), mid, cactus).rotation.y = -dir.angle()
			_mesh_cylinder(root, 0.25 * s, 1.2 * s, Vector3(p.x + dir.x * reach, y + 0.5 * s, p.y + dir.y * reach), cactus)
	# Felsbrocken
	for k in 45:
		var p := _free_spot(rng, LIMIT + 4.0)
		if not p.is_finite():
			continue
		var size := Vector3(rng.randf_range(1.2, 4.0), rng.randf_range(0.8, 3.0), rng.randf_range(1.2, 4.0))
		var mi := _mesh_box(root, size, Vector3(p.x, size.y / 2.0 - 0.2, p.y), rock)
		mi.rotation = Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2))


## Winter: verschneite Tannen, Schneemänner, Felsen und Berge in der Ferne.
func _winter(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = layout["seed"]
	var trunk := SurfaceMaterial.make(Color(0.36, 0.25, 0.18), SurfaceMaterial.Kind.WOOD)
	var needles := SurfaceMaterial.make(Color(0.16, 0.36, 0.24), SurfaceMaterial.Kind.FOLIAGE)
	var snow := SurfaceMaterial.make(Color(0.95, 0.97, 1.0), SurfaceMaterial.Kind.PLASTER)
	var stone := SurfaceMaterial.make(Color(0.5, 0.52, 0.56), SurfaceMaterial.Kind.STONE)
	var carrot := SurfaceMaterial.make(Color(0.95, 0.48, 0.12), SurfaceMaterial.Kind.PLASTER)
	var coal := SurfaceMaterial.make(Color(0.08, 0.08, 0.09), SurfaceMaterial.Kind.STONE)
	# Berge mit Schneekappe
	for k in 12:
		var angle := TAU * k / 12.0 + rng.randf_range(-0.15, 0.15)
		var center := Vector2(cos(angle), sin(angle)) * rng.randf_range(185, 225) + Vector2(5, 14)
		var radius := rng.randf_range(30, 50)
		var height := rng.randf_range(35, 60)
		_mesh_cone(root, radius, height, Vector3(center.x, height / 2.0 - 1.0, center.y), stone)
		var cap := height * 0.35
		_mesh_cone(root, radius * 0.36, cap, Vector3(center.x, height - cap / 2.0 - 0.6, center.y), snow)
	# Tannen: zwei Stufen, oben Schnee
	for k in 100:
		var p := _free_spot(rng, LIMIT + 3.0)
		if not p.is_finite():
			continue
		var s := rng.randf_range(0.8, 1.5)
		_mesh_box(root, Vector3(0.45, 1.6, 0.45) * s, Vector3(p.x, 0.8 * s, p.y), trunk)
		_mesh_cone(root, 2.0 * s, 2.6 * s, Vector3(p.x, 2.5 * s, p.y), needles)
		_mesh_cone(root, 1.4 * s, 2.2 * s, Vector3(p.x, 3.9 * s, p.y), needles)
		_mesh_cone(root, 0.75 * s, 1.0 * s, Vector3(p.x, 4.75 * s, p.y), snow)
	# Schneemänner am Rand
	for k in 8:
		var p := _free_spot(rng, LIMIT + 3.0, LIMIT + 10.0)
		if not p.is_finite():
			continue
		var i := nearest(p)
		var face := points[i] - p # zur Strecke schauen
		var man := Node3D.new()
		man.position = Vector3(p.x, 0, p.y)
		man.rotation.y = atan2(-face.x, -face.y)
		root.add_child(man)
		for ball: Array in [[0.9, 0.8], [0.65, 2.1], [0.45, 3.0]]:
			_mesh_sphere(man, ball[0], Vector3(0, ball[1], 0), snow)
		_mesh_cone(man, 0.09, 0.6, Vector3(0, 3.0, -0.65), carrot).rotation.x = -PI / 2.0
		for x in [-0.17, 0.17]:
			_mesh_sphere(man, 0.07, Vector3(x, 3.15, -0.4), coal)
	# Felsen mit Schnee obendrauf
	for k in 35:
		var p := _free_spot(rng, LIMIT + 4.0)
		if not p.is_finite():
			continue
		var size := Vector3(rng.randf_range(1.2, 3.5), rng.randf_range(0.8, 2.4), rng.randf_range(1.2, 3.5))
		var rot := rng.randf() * TAU
		_mesh_box(root, size, Vector3(p.x, size.y / 2.0 - 0.2, p.y), stone).rotation.y = rot
		_mesh_box(root, Vector3(size.x * 0.9, 0.25, size.z * 0.9), Vector3(p.x, size.y - 0.1, p.y), snow).rotation.y = rot


## Zufälliger Platz neben der Strecke, mindestens clearance (und höchstens max_distance) von der
## Mittellinie weg; Vector2.INF, wenn es nach vielen Versuchen keinen gibt.
func _free_spot(rng: RandomNumberGenerator, clearance: float, max_distance := INF) -> Vector2:
	for attempt in 60:
		var p := Vector2(rng.randf_range(-190, 200), rng.randf_range(-180, 210))
		var d := points[nearest(p)].distance_to(p)
		if d >= clearance and d <= max_distance:
			return p
	return Vector2.INF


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


func _mesh_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(parent, mesh, pos, mat)


func _mesh_cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	return _mesh(parent, mesh, pos, mat)


## Kegel (Tannen, Berge, Karottennase)
func _mesh_cone(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 1
	return _mesh(parent, mesh, pos, mat)


func _mesh_sphere(parent: Node3D, radius: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	return _mesh(parent, mesh, pos, mat)


func _mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi
