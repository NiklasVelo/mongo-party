extends Node3D
## Kulisse der Heißen Kartoffel: Erntefest in der Dämmerung. Kartoffeläcker, Hof mit Windmühle, Lichterketten,
## Glühwürmchen. dress() kleidet die Hindernisse der Arena ein (ihre Kollision baut hot_potato.gd). Nur Optik,
## feste Saat, auf dem dedizierten Server ohne Wirkung.

const LowPoly := preload("res://minigames/shared/low_poly.gd")

const WOOD := Color(0.5, 0.33, 0.2)
const WOOD_LIGHT := Color(0.78, 0.6, 0.38)
const SOIL := Color(0.36, 0.23, 0.17)
const HERB := Color(0.33, 0.55, 0.27)
const POTATO := Color(0.8, 0.6, 0.34)
const STRAW := Color(0.88, 0.7, 0.32)
const PUMPKIN := Color(0.93, 0.48, 0.14)
const BULBS: Array[Color] = [Color(1.0, 0.8, 0.42), Color(1.0, 0.55, 0.35), Color(0.6, 0.9, 0.7), Color(0.98, 0.7, 0.8)]
const TENTS: Array[Color] = [Color(0.8, 0.26, 0.24), Color(0.2, 0.48, 0.66), Color(0.86, 0.62, 0.2)]

var _blades: Node3D
var _flames: Array[Node3D] = []
var _time := 0.0


func _process(delta: float) -> void:
	if _blades:
		_blades.rotate_object_local(Vector3.BACK, delta * 0.45)
	_time += delta
	for i in _flames.size():
		var flicker := sin(_time * (7.0 + i * 2.3) + i * 1.9) * 0.5 + sin(_time * (13.0 + i) + i) * 0.5
		_flames[i].scale = Vector3(1.0 - flicker * 0.08, 1.0 + flicker * 0.16, 1.0 - flicker * 0.08)
		_flames[i].rotation = Vector3(0, i * 1.3 + _time * 0.6, flicker * 0.05)


func build(radius: float) -> void:
	if NetworkManager.is_dedicated_server():
		return
	_fields(radius)
	_farm()
	_lights(radius)
	_hills()
	_campfire()
	_fireflies(radius)


## Hindernisse einkleiden. props: [Art, Körper, Größe]; der Körper steht schon an seinem Platz.
func dress(props: Array) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var poly := LowPoly.new(12)
	for prop: Array in props:
		var body: Node3D = prop[1]
		var size: Vector3 = prop[2]
		var at := body.transform
		match prop[0]:
			&"log":
				_log(poly, at, size)
			&"post":
				poly.cone(0.17, 0.14, size.y + 0.12, at.origin - Vector3(0, size.y / 2.0, 0), WOOD, 6)
				poly.cone(0.2, 0.0, 0.14, at.origin + Vector3(0, size.y / 2.0 + 0.1, 0), WOOD_LIGHT, 6)
			&"rail":
				poly.box(size, at, WOOD_LIGHT.darkened(0.15))
				poly.box(size * Vector3(0.8, 0.8, 1.0), at.translated(Vector3(0, -0.42, 0)), WOOD_LIGHT.darkened(0.25))
			&"stone":
				poly.box(size, at, LowPoly.STONE.darkened(poly.rng.randf() * 0.25))
			&"rock":
				_boulder(poly, at, size)
			&"crate":
				_crate(poly, at, size)
			&"tent":
				_tent(poly, at, TENTS[int(size.x)])
	poly.commit(self)


# --- Hindernisse ---------------------------------------------------------------------------------

## Rundholz in den Maßen der Kiste, längste Seite ist die Achse; helle Schnittflächen.
func _log(poly: LowPoly, at: Transform3D, size: Vector3) -> void:
	var along_x := size.x > size.z
	var length := maxf(size.x, size.z)
	var r := size.y / 2.0 * 1.06
	var axis := at * Transform3D(Basis(Vector3.UP, PI / 2.0 if along_x else 0.0), Vector3.ZERO)
	var tint := WOOD.lightened(poly.rng.randf() * 0.1)
	const SIDES := 8
	for i in SIDES:
		var a := TAU * i / SIDES
		var b := TAU * (i + 1) / SIDES
		var p := Vector3(cos(a) * r, sin(a) * r, length / 2.0)
		var q := Vector3(cos(b) * r, sin(b) * r, length / 2.0)
		var p2 := p * Vector3(1, 1, -1)
		var q2 := q * Vector3(1, 1, -1)
		poly.quad(axis * p, axis * q, axis * q2, axis * p2, tint.darkened(0.08 * (i % 2)))
		for end: float in [1.0, -1.0]:
			var middle := Vector3(0, 0, length / 2.0 * end)
			var u := p if end > 0.0 else q2
			var v := q if end > 0.0 else p2
			poly.tri(axis * middle, axis * v, axis * u, WOOD_LIGHT.lightened(0.15))
			var lift := Vector3(0, 0, 0.012 * end)
			poly.tri(axis * (middle + lift), axis * (v.lerp(middle, 0.5) + lift), axis * (u.lerp(middle, 0.5) + lift), WOOD_LIGHT.darkened(0.15))


## Findling, etwas größer als seine Kiste, damit niemand in der Luft hängen bleibt.
func _boulder(poly: LowPoly, at: Transform3D, size: Vector3) -> void:
	poly.rock(size * 0.66, at.origin, Color(0.5, 0.48, 0.52).lightened(poly.rng.randf() * 0.14), 0.1, 8)
	poly.rock(size * Vector3(0.4, 0.12, 0.36), at.origin + Vector3(0.05, size.y * 0.58, 0), Color(0.38, 0.52, 0.28), 0.2, 6) # Moos


## Lattenkiste, oben voller Kartoffeln.
func _crate(poly: LowPoly, at: Transform3D, size: Vector3) -> void:
	var h := size / 2.0
	poly.box(size * 0.93, at, SOIL.darkened(0.2))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			poly.box(Vector3(0.13, size.y, 0.13), at.translated_local(Vector3(x * (h.x - 0.065), 0, z * (h.z - 0.065))), WOOD)
	for k in 3:
		var y := -h.y + size.y * (0.18 + k * 0.32)
		for side: float in [-1.0, 1.0]:
			var tint := WOOD_LIGHT.darkened(poly.rng.randf() * 0.14)
			poly.box(Vector3(size.x, size.y * 0.24, 0.05), at.translated_local(Vector3(0, y, side * (h.z - 0.01))), tint)
			poly.box(Vector3(0.05, size.y * 0.24, size.z), at.translated_local(Vector3(side * (h.x - 0.01), y, 0)), tint.darkened(0.05))
	for i in 9:
		var spot := Vector3((i % 3 - 1) * 0.27, h.y - 0.03, (i / 3 - 1) * 0.27) * Vector3(size.x, 1.0, size.z)
		poly.rock(Vector3(0.17, 0.12, 0.14), at * spot, POTATO.darkened(poly.rng.randf() * 0.2), 0.12, 6)


## Festzelt mit Streifen, Stangen und Wimpel. at steht auf dem Boden, Eingang bei +z.
func _tent(poly: LowPoly, at: Transform3D, color: Color) -> void:
	const HALF := 1.62
	const TOP := 1.98
	var cream := Color(0.96, 0.9, 0.78)
	for side: float in [-1.0, 1.0]:
		for i in 6:
			var z0 := -HALF + i * HALF / 3.0
			var z1 := z0 + HALF / 3.0
			var tint := color if i % 2 == 0 else cream
			var a := at * Vector3(0, TOP, z0)
			var b := at * Vector3(0, TOP, z1)
			var c := at * Vector3(side * 1.45, 0.05, z1)
			var d := at * Vector3(side * 1.45, 0.05, z0)
			poly.quad(a, b, c, d, tint if side > 0.0 else tint.darkened(0.3))
			poly.quad(d, c, b, a, tint.darkened(0.3) if side > 0.0 else tint)
			# Volant über dem Boden, abwechselnd versetzt
			poly.box(Vector3(0.06, 0.16, HALF / 3.0), at * Transform3D(Basis.IDENTITY, Vector3(side * 1.46, 0.12, (z0 + z1) / 2.0)),
					cream if i % 2 == 0 else color)
	for z: float in [-HALF + 0.05, HALF - 0.05]:
		var wall := color.darkened(0.35)
		var left := at * Vector3(-1.38, 0.05, z)
		var right := at * Vector3(1.38, 0.05, z)
		var peak := at * Vector3(0, TOP - 0.06, z)
		poly.tri(left, peak, right, wall)
		poly.tri(right, peak, left, wall)
	# Zurückgeschlagener Eingang, drinnen brennt Licht
	var glow := Color(1.0, 0.72, 0.38)
	poly.tri(at * Vector3(-0.5, 0.05, HALF), at * Vector3(0, 1.35, HALF), at * Vector3(0.5, 0.05, HALF), glow.darkened(0.25), true)
	poly.box(Vector3(0.09, 0.09, HALF * 2.0 + 0.3), at.translated_local(Vector3(0, TOP, 0)), WOOD_LIGHT)
	for z: float in [-HALF - 0.1, HALF + 0.1]:
		poly.box(Vector3(0.09, TOP + 0.7, 0.09), at.translated_local(Vector3(0, (TOP + 0.7) / 2.0, z)), WOOD_LIGHT)
	var tip := Vector3(0, TOP + 0.66, HALF + 0.1)
	poly.tri(at * tip, at * (tip + Vector3(0.62, -0.17, 0)), at * (tip + Vector3(0, -0.36, 0)), color)
	poly.tri(at * (tip + Vector3(0, -0.36, 0)), at * (tip + Vector3(0.62, -0.17, 0)), at * tip, color)


# --- Umgebung ------------------------------------------------------------------------------------

## Vier Äcker mit Dämmen und Kartoffelkraut, dazwischen Wege.
func _fields(radius: float) -> void:
	for quarter in 4:
		var poly := LowPoly.new(30 + quarter)
		var turn := Basis(Vector3.UP, PI / 2.0 * quarter)
		for row in 9:
			var x := 4.0 + row * 2.3
			# Der Damm beginnt erst hinter dem Zaun
			var from := sqrt(maxf(0.0, (radius + 2.6) * (radius + 2.6) - x * x)) if x < radius + 2.6 else 3.0
			var to := 39.0
			var middle := turn * Vector3(x, 0.0, (from + to) / 2.0)
			var at := Transform3D(turn, middle)
			poly.box(Vector3(1.5, 0.3, to - from), at, SOIL)
			poly.box(Vector3(0.9, 0.55, to - from), at, SOIL.lightened(0.07))
			var z := from + 0.8
			while z < to - 0.5:
				var spot := turn * Vector3(x + poly.rng.randf_range(-0.12, 0.12), 0.3, z)
				var tall := poly.rng.randf_range(0.3, 0.55)
				poly.rock(Vector3(0.5, tall, 0.5), spot + Vector3(0, tall * 0.4, 0), HERB.darkened(poly.rng.randf() * 0.2), 0.3, 5)
				if poly.rng.randf() < 0.3:
					poly.block(Vector3(0.14, 0.14, 0.14), spot + Vector3(0.1, tall * 1.45, 0.1), Color(0.95, 0.9, 1.0), Vector3(0.6, 0.6, 0))
				z += poly.rng.randf_range(1.3, 1.9)
		poly.commit(self, false)


func _farm() -> void:
	var poly := LowPoly.new(5)
	poly.house(Vector3(-2, 0, -31), Vector3(7.5, 4.0, 9.0), Color(0.62, 0.22, 0.18), Color(0.3, 0.24, 0.3), 0.15)
	poly.house(Vector3(-13, 0, -35), Vector3(5.5, 2.8, 6.0), Color(0.93, 0.85, 0.7), Color(0.55, 0.28, 0.2), 0.5)
	poly.house(Vector3(33, 0, 3), Vector3(5.0, 2.8, 6.0), Color(0.9, 0.82, 0.68), Color(0.36, 0.3, 0.42), -PI / 2.0)
	# Windmühle, die Flügel drehen sich
	var mill := Vector3(9, 0, -33)
	poly.cone(3.0, 1.9, 9.0, mill, Color(0.92, 0.86, 0.76), 8)
	poly.cone(3.2, 3.0, 0.7, mill, LowPoly.STONE, 8)
	poly.cone(2.3, 0.0, 2.4, mill + Vector3(0, 9, 0), Color(0.5, 0.25, 0.22), 8)
	poly.block(Vector3(0.9, 1.1, 0.12), mill + Vector3(0, 5.4, 2.42), LowPoly.LAMP_LIGHT, Vector3(-0.12, 0, 0), true)
	poly.block(Vector3(1.2, 2.2, 0.2), mill + Vector3(0, 1.1, 2.9), WOOD)
	poly.block(Vector3(0.4, 0.4, 1.4), mill + Vector3(0, 8.4, 2.2), WOOD)
	# Strohballen, Kürbisse, Karren mit Kartoffeln am Zaun
	for spot: Vector3 in [Vector3(-3, 0, -22.4), Vector3(-1.2, 0, -22.6), Vector3(22.5, 0, 1.8), Vector3(1.6, 0, 22.8), Vector3(-22.6, 0, -1.4)]:
		_bale(poly, spot + Vector3(0, 0.75, 0), poly.rng.randf() * TAU)
	_bale(poly, Vector3(-2.1, 2.1, -22.5), 0.1)
	for i in 22:
		var side := Basis(Vector3.UP, PI / 2.0 * (i % 4))
		var spot := side * Vector3(poly.rng.randf_range(-2.6, 2.6), 0, poly.rng.randf_range(20.4, 26.0))
		var r := poly.rng.randf_range(0.25, 0.5)
		poly.rock(Vector3(r, r * 0.78, r), spot + Vector3(0, r * 0.7, 0), PUMPKIN.darkened(poly.rng.randf() * 0.15), 0.06, 8)
		poly.cone(r * 0.16, r * 0.1, r * 0.5, spot + Vector3(0, r * 1.35, 0), HERB.darkened(0.3), 4)
	var cart := Transform3D(Basis(Vector3.UP, 0.5), Vector3(-1.2, 0, 21.8))
	poly.box(Vector3(3.0, 0.2, 1.6), cart.translated_local(Vector3(0, 0.75, 0)), WOOD)
	for z: float in [-0.8, 0.8]:
		poly.box(Vector3(3.0, 0.5, 0.08), cart.translated_local(Vector3(0, 1.05, z)), WOOD_LIGHT)
		poly.cone(0.62, 0.62, 0.14, cart * Vector3(0.2, 0.62, z * 1.15 - 0.07), WOOD, 10, Vector3(PI / 2.0, 0.5, 0))
	for i in 26:
		var spot := cart * Vector3(poly.rng.randf_range(-1.3, 1.3), 1.05 + poly.rng.randf() * 0.35, poly.rng.randf_range(-0.6, 0.6))
		poly.rock(Vector3(0.24, 0.17, 0.2), spot, POTATO.darkened(poly.rng.randf() * 0.25), 0.12, 6)
	_scarecrow(poly, Vector3(12.0, 0.4, 24.0), PI)
	_scarecrow(poly, Vector3(-25.0, 0.4, 9.0), PI / 2.0)
	_scarecrow(poly, Vector3(-9.0, 0.4, -24.5), 0.0)
	poly.commit(self)
	var sails := LowPoly.new(6)
	for i in 4:
		var turn := Basis(Vector3.BACK, PI / 2.0 * i)
		sails.box(Vector3(0.18, 6.4, 0.16), Transform3D(turn, turn * Vector3(0, 3.2, 0)), WOOD)
		sails.box(Vector3(1.3, 4.6, 0.06), Transform3D(turn, turn * Vector3(0.62, 4.0, 0.0)), Color(0.95, 0.88, 0.76))
		for k in 5:
			sails.box(Vector3(1.4, 0.08, 0.12), Transform3D(turn, turn * Vector3(0.6, 1.9 + k * 1.05, 0.0)), WOOD)
	sails.rock(Vector3.ONE * 0.42, Vector3.ZERO, WOOD, 0.0, 8)
	_blades = sails.commit(self)
	_blades.position = mill + Vector3(0, 8.4, 3.0)


func _bale(poly: LowPoly, at: Vector3, yaw: float) -> void:
	var frame := Transform3D(Basis(Vector3.UP, yaw), at)
	for i in 5:
		poly.box(Vector3(1.9, 1.5 * cos(i * PI / 10.0 - PI / 5.0) * 0.98, 1.5 * absf(sin(i * PI / 10.0 - PI / 5.0)) + 0.5), frame,
				STRAW.darkened(0.03 * i))
	for x: float in [-0.5, 0.5]:
		poly.box(Vector3(0.08, 1.52, 0.56), frame.translated_local(Vector3(x, 0, 0)), Color(0.55, 0.3, 0.2))


func _scarecrow(poly: LowPoly, at: Vector3, yaw: float) -> void:
	var frame := Transform3D(Basis(Vector3.UP, yaw), at)
	var put := func(size: Vector3, pos: Vector3, color: Color) -> void: poly.box(size, frame.translated_local(pos), color)
	put.call(Vector3(0.12, 2.4, 0.12), Vector3(0, 1.0, 0), WOOD)
	put.call(Vector3(2.0, 0.1, 0.1), Vector3(0, 1.65, 0), WOOD)
	put.call(Vector3(0.7, 0.85, 0.34), Vector3(0, 1.35, 0), Color(0.3, 0.42, 0.68))
	for x: float in [-1.0, 1.0]:
		put.call(Vector3(0.6, 0.26, 0.3), Vector3(x * 0.6, 1.65, 0), Color(0.3, 0.42, 0.68))
		put.call(Vector3(0.26, 0.2, 0.24), Vector3(x * 1.0, 1.63, 0), STRAW)
		put.call(Vector3(0.1, 0.1, 0.04), Vector3(x * 0.12, 2.14, 0.26), Color(0.15, 0.1, 0.1))
	put.call(Vector3(0.5, 0.5, 0.48), Vector3(0, 2.08, 0), Color(0.9, 0.76, 0.52))
	put.call(Vector3(0.26, 0.05, 0.04), Vector3(0, 1.96, 0.26), Color(0.15, 0.1, 0.1))
	put.call(Vector3(1.0, 0.07, 1.0), Vector3(0, 2.36, 0), STRAW.darkened(0.15))
	put.call(Vector3(0.52, 0.32, 0.52), Vector3(0, 2.54, 0), STRAW.darkened(0.15))
	put.call(Vector3(0.55, 0.09, 0.55), Vector3(0, 2.44, 0), Color(0.75, 0.25, 0.22))


## Masten mit Lichterketten, so weit außen, dass sie nie vor der Kamera hängen (sie folgt mit 9 m Abstand).
func _lights(radius: float) -> void:
	const POLES := 14
	var poly := LowPoly.new(8)
	var ring := radius + 9.5
	for i in POLES:
		var a := TAU * i / POLES + 0.13
		var b := TAU * (i + 1) / POLES + 0.13
		var from := Vector3(cos(a) * ring, 5.6, sin(a) * ring)
		var to := Vector3(cos(b) * ring, 5.6, sin(b) * ring)
		poly.cone(0.13, 0.08, 5.8, from * Vector3(1, 0, 1), WOOD, 5)
		poly.rock(Vector3.ONE * 0.16, from + Vector3(0, 0.3, 0), STRAW, 0.0, 6)
		var last := from
		const STEPS := 10
		for k in range(1, STEPS + 1):
			var f := float(k) / STEPS
			var here := from.lerp(to, f) - Vector3(0, 1.1 * 4.0 * f * (1.0 - f), 0)
			var way := here - last
			poly.box(Vector3(0.03, 0.03, way.length()), Transform3D(Basis.looking_at(way, Vector3.UP), (here + last) / 2.0), Color(0.15, 0.12, 0.16))
			if k < STEPS:
				var bulb := BULBS[(i + k) % BULBS.size()]
				poly.block(Vector3(0.24, 0.28, 0.24), here - Vector3(0, 0.18, 0), bulb, Vector3(0, k, 0), true)
			last = here
	poly.commit(self, false)


func _hills() -> void:
	var poly := LowPoly.new(9)
	for i in 16:
		var a := TAU * i / 16.0 + poly.rng.randf_range(-0.1, 0.1)
		var away := poly.rng.randf_range(66.0, 84.0)
		var wide := poly.rng.randf_range(16.0, 26.0)
		poly.rock(Vector3(wide, poly.rng.randf_range(6.0, 13.0), wide), Vector3(cos(a) * away, -2.0, sin(a) * away),
				Color(0.34, 0.4, 0.42).lerp(Color(0.5, 0.38, 0.52), poly.rng.randf()), 0.08, 9)
	for i in 34:
		var a := TAU * i / 34.0 + poly.rng.randf_range(-0.07, 0.07)
		var spot := Vector3(cos(a), 0, sin(a)) * poly.rng.randf_range(42.0, 52.0)
		if i % 3 == 0:
			poly.pine(spot, poly.rng.randf_range(6.0, 9.0))
		else:
			var autumn: Color = [Color(0.36, 0.54, 0.26), Color(0.84, 0.5, 0.2), Color(0.72, 0.3, 0.2), Color(0.86, 0.68, 0.26)][i % 4]
			poly.tree(spot, poly.rng.randf_range(5.0, 7.5), autumn)
	poly.commit(self, false)
	# Weite Wiese bis zu den Hügeln und ein großer Mond
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(240, 240)
	ground.mesh = plane
	ground.position.y = -0.06
	ground.material_override = SurfaceMaterial.make(Color(0.36, 0.5, 0.27), SurfaceMaterial.Kind.GRASS)
	add_child(ground)
	var sky := LowPoly.new(3)
	var out := Vector3(0.45, 0.3, -1.0).normalized()
	var side := out.cross(Vector3.UP).normalized()
	var up := side.cross(out)
	for i in 28:
		var a := TAU * i / 28.0
		var b := TAU * (i + 1) / 28.0
		sky.tri(out * 190.0, out * 190.0 + (side * cos(a) + up * sin(a)) * 11.0, out * 190.0 + (side * cos(b) + up * sin(b)) * 11.0,
				Color(1.0, 0.93, 0.76), true)
		sky.tri(out * 190.0, out * 190.0 + (side * cos(b) + up * sin(b)) * 11.0, out * 190.0 + (side * cos(a) + up * sin(a)) * 11.0,
				Color(1.0, 0.93, 0.76), true)
	sky.commit(self, false)


## Scheite im Steinkreis und Funken über dem Feuer.
func _campfire() -> void:
	var poly := LowPoly.new(4)
	for i in 6:
		var a := TAU * i / 6.0
		var foot := Vector3(cos(a), 0.05, sin(a)) * 0.85
		poly.cone(0.13, 0.1, 1.35, foot, WOOD.darkened(0.35), 6, Vector3(-sin(a) * 0.62, 0, cos(a) * 0.62))
	poly.cone(0.95, 0.6, 0.12, Vector3.ZERO, Color(1.0, 0.35, 0.1).darkened(0.5), 9)
	poly.commit(self)
	var colors: Array[Color] = [Color(0.95, 0.26, 0.05), Color(1.0, 0.5, 0.1), Color(1.0, 0.85, 0.35)]
	for i in 3: # drei Zungenkränze, innen heller und höher
		var tongue := LowPoly.new(50 + i)
		for k in 5 - i:
			var a := TAU * k / (5 - i) + i
			var foot := Vector3(cos(a), 0.0, sin(a)) * (0.46 - i * 0.16)
			tongue.cone(0.3 - i * 0.05, 0.0, 0.95 + i * 0.5 + tongue.rng.randf() * 0.3, foot, colors[i], 5, Vector3(-sin(a), 0, cos(a)) * 0.16)
		var node := tongue.commit(self, false, LowPoly.glow_material())
		node.position.y = 0.12
		_flames.append(node)
	add_child(_specks(26, Color(1.0, 0.62, 0.2), 0.05, 2.6, Vector3(0.5, 0.2, 0.5), Vector3(0, 0.8, 0), 1.2, 2.6))


func _fireflies(radius: float) -> void:
	add_child(_specks(46, Color(0.9, 1.0, 0.45), 0.035, 5.0, Vector3(radius + 5.0, 1.2, radius + 5.0), Vector3(0, 1.8, 0), 0.1, 0.5))


func _specks(amount: int, color: Color, size: float, lifetime: float, extents: Vector3, at: Vector3, slow: float, fast: float) -> CPUParticles3D:
	var specks := CPUParticles3D.new()
	specks.amount = amount
	specks.lifetime = lifetime
	specks.preprocess = lifetime
	specks.position = at
	specks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	specks.emission_box_extents = extents
	specks.direction = Vector3.UP
	specks.spread = 40.0
	specks.gravity = Vector3.ZERO
	specks.initial_velocity_min = slow
	specks.initial_velocity_max = fast
	var fade := Curve.new()
	fade.add_point(Vector2(0, 0))
	fade.add_point(Vector2(0.3, 1))
	fade.add_point(Vector2(0.7, 1))
	fade.add_point(Vector2(1, 0))
	specks.scale_amount_curve = fade
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(color.r * 2.2, color.g * 2.2, color.b * 2.2)
	mesh.material = glow
	specks.mesh = mesh
	specks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return specks
