extends RefCounted
## Bauteile für beschädigte und eingestürzte Häuser von „Kaiju-Alarm“ (kaiju_schaden.gd). Jedes Netz entsteht einmal beim
## Laden und wird über MultiMesh für alle Häuser benutzt. Alpha der Eckfarbe: 1 = wird in der Hausfarbe eingefärbt,
## RAW = Farbe wie sie ist, EMBER = Glut (shader/truemmer.gdshader).

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const RAW := 0.5
const EMBER := 0.0
const WOOD := Color(0.5, 0.35, 0.24, RAW)
const CONCRETE := Color(0.62, 0.6, 0.58, RAW)
const RUST := Color(0.5, 0.29, 0.21, RAW)
const SOOT := Color(0.13, 0.11, 0.11, RAW)


static func _mesh(poly: LowPoly) -> Mesh:
	var holder := Node3D.new()
	var mesh := poly.commit(holder, false).mesh
	holder.free()
	return mesh


## Aufgerissene Hausecke im Einheitswürfel: innen bei (0,0,0), offen nach +x, +z und oben. Wird auf die Größe der
## herausgebrochenen Ecke gestreckt; man schaut in Zimmer mit Boden, Zwischendecke und Türen.
static func corner() -> Mesh:
	var poly := LowPoly.new(31)
	var rng := poly.rng
	var paper := Color(0.72, 0.66, 0.6)
	poly.block(Vector3(1.0, 0.05, 1.0), Vector3(0.5, 0.0, 0.5), WOOD)
	for i in 2: # zwei Stockwerke mit verschiedenen Tapeten
		var y := 0.25 + i * 0.5
		var tone := paper if i == 0 else Color(0.62, 0.7, 0.68, RAW)
		poly.block(Vector3(0.03, 0.5, 1.0), Vector3(0.0, y, 0.5), tone.darkened(0.25))
		poly.block(Vector3(1.0, 0.5, 0.03), Vector3(0.5, y, 0.0), tone.darkened(0.35))
		poly.block(Vector3(0.02, 0.3, 0.2), Vector3(0.02, y - 0.08, 0.32 + 0.3 * i), SOOT)
		poly.block(Vector3(0.2, 0.3, 0.02), Vector3(0.66 - 0.3 * i, y - 0.08, 0.02), SOOT)
	# Reste der Zwischendecke mit Trägern
	poly.block(Vector3(0.34, 0.05, 0.96), Vector3(0.17, 0.5, 0.48), CONCRETE)
	poly.block(Vector3(0.5, 0.05, 0.3), Vector3(0.55, 0.5, 0.15), CONCRETE.darkened(0.08))
	poly.block(Vector3(0.22, 0.05, 0.2), Vector3(0.42, 0.47, 0.42), CONCRETE.darkened(0.15), Vector3(0.2, 0.3, -0.35))
	for i in 5:
		poly.block(Vector3(0.24, 0.012, 0.018), Vector3(0.44, 0.5, 0.3 + 0.14 * i), RUST, Vector3(0, rng.randf_range(-0.4, 0.4), rng.randf_range(-0.5, 0.1)))
	poly.block(Vector3(0.34, 0.13, 0.2), Vector3(0.24, 0.09, 0.2), Color(0.72, 0.28, 0.26, RAW)) # Sofa
	poly.block(Vector3(0.34, 0.12, 0.06), Vector3(0.24, 0.19, 0.12), Color(0.64, 0.23, 0.22, RAW))
	# Bröckelnde Kanten in der Hausfarbe und Schutt auf dem Boden
	for i in 9:
		var y := 0.05 + i * 0.11
		poly.block(Vector3(0.05 + rng.randf() * 0.12, 0.09, 0.07), Vector3(0.05, y, 0.965), Color.WHITE.darkened(rng.randf() * 0.2))
		poly.block(Vector3(0.07, 0.09, 0.05 + rng.randf() * 0.12), Vector3(0.965, y, 0.05), Color.WHITE.darkened(rng.randf() * 0.2))
	for i in 6:
		var size := rng.randf_range(0.06, 0.14)
		poly.rock(Vector3(size, size * 0.7, size), Vector3(rng.randf_range(0.4, 0.92), 0.05, rng.randf_range(0.4, 0.92)),
				Color.WHITE.darkened(0.15 + 0.1 * (i % 3)) if i % 2 else CONCRETE.darkened(0.25), 0.3, 5)
	return _mesh(poly)


## Loch in einer Wand, rund 2,6 m breit, Wand bei z = 0, außen +z.
static func hole() -> Mesh:
	var poly := LowPoly.new(47)
	var rng := poly.rng
	var rim: Array[Vector3] = []
	for i in 9:
		var a := -TAU * i / 9.0
		rim.append(Vector3(cos(a) * rng.randf_range(0.95, 1.45), sin(a) * rng.randf_range(0.8, 1.25), 0.0))
	for i in 9:
		var a := rim[i]
		var b := rim[(i + 1) % 9]
		poly.tri(Vector3.ZERO, a, b, SOOT)
		var out := (a + b) / 2.0
		if i % 3 != 2:
			var turn := atan2(b.y - a.y, b.x - a.x)
			poly.block(Vector3(a.distance_to(b) * 0.8, rng.randf_range(0.2, 0.36), 0.2), out * 1.05, Color.WHITE.darkened(rng.randf_range(0.1, 0.35)), Vector3(0, 0, turn))
		var tip := a * rng.randf_range(1.5, 2.1) # Riss nach außen
		var wide := a.normalized().cross(Vector3.BACK) * 0.13
		poly.tri(a - wide, tip, a + wide, SOOT)
		poly.tri(a + wide, tip, a - wide, SOOT)
	poly.block(Vector3(1.7, 0.12, 0.3), Vector3(0.05, -0.25, 0.02), CONCRETE.darkened(0.2), Vector3(0, 0, 0.06)) # Decke dahinter
	for i in 4:
		poly.block(Vector3(0.06, 0.06, 0.8), Vector3(-0.6 + i * 0.4, -0.22, 0.35), RUST, Vector3(rng.randf_range(0.0, 0.6), rng.randf_range(-0.4, 0.4), 0))
	return _mesh(poly)


## Schutthaufen eines eingestürzten Hauses mit 6,4 m Grundriss, höchstens rund 1,7 m hoch.
static func rubble(variant: int) -> Mesh:
	var poly := LowPoly.new(61 + variant)
	var rng := poly.rng
	for i in 6: # Kern
		var a := TAU * i / 6.0 + rng.randf() * 0.6
		var far := 0.3 if i == 0 else rng.randf_range(1.1, 2.0)
		poly.rock(Vector3(rng.randf_range(1.2, 1.7), rng.randf_range(0.8, 1.35), rng.randf_range(1.2, 1.7)), Vector3(cos(a) * far, 0.05, sin(a) * far),
				[Color.WHITE.darkened(0.42), CONCRETE.darkened(0.35), Color.WHITE.darkened(0.55)][i % 3], 0.3, 6)
	for i in 5: # schräge Deckenplatten
		var a := TAU * i / 5.0 + variant
		poly.block(Vector3(rng.randf_range(1.5, 2.4), 0.2, rng.randf_range(1.1, 1.7)), Vector3(cos(a) * 1.5, rng.randf_range(0.75, 1.25), sin(a) * 1.5),
				CONCRETE.darkened(0.08 * (i % 3)), Vector3(rng.randf_range(-0.45, 0.45), rng.randf() * TAU, rng.randf_range(-0.45, 0.45)))
	for i in 3: # Wandstücke mit Fensterrahmen
		var a := TAU * i / 3.0 + 0.7 + variant * 0.5
		var turn := Basis.from_euler(Vector3(rng.randf_range(-1.15, -0.85), -a + PI / 2.0, 0))
		var at := Vector3(cos(a) * 1.9, 0.75, sin(a) * 1.9)
		poly.box(Vector3(2.0, 1.7, 0.24), Transform3D(turn, at), Color.WHITE.darkened(0.12))
		poly.box(Vector3(0.95, 0.95, 0.3), Transform3D(turn, at), Color.WHITE.lightened(0.0))
		poly.box(Vector3(0.75, 0.75, 0.34), Transform3D(turn, at), SOOT)
	for i in 2: # stehengebliebene Mauerecken
		var at := Vector3(2.75 if i else -2.75, 0, 2.75 if (i + variant) % 2 else -2.75)
		var tall := rng.randf_range(1.0, 1.6)
		poly.block(Vector3(0.45, tall, 1.5), at + Vector3(0, tall / 2.0, -signf(at.z) * 0.5), Color.WHITE.darkened(0.1))
		poly.block(Vector3(1.3, tall * 0.6, 0.45), at + Vector3(-signf(at.x) * 0.8, tall * 0.3, 0), Color.WHITE.darkened(0.2))
	for i in 5:
		poly.block(Vector3(0.15, 0.15, rng.randf_range(2.2, 3.8)), Vector3(rng.randf_range(-1.5, 1.5), 0.95, rng.randf_range(-1.5, 1.5)), RUST if i % 2 else WOOD, Vector3(rng.randf_range(-0.6, 0.6), rng.randf() * TAU, 0))
	for i in 10: # Brocken am Rand
		var a := rng.randf() * TAU
		var size := rng.randf_range(0.2, 0.5)
		poly.block(Vector3(size, size * 0.7, size * 1.2), Vector3(cos(a), 0, sin(a)) * rng.randf_range(2.4, 3.3) + Vector3(0, size * 0.3, 0),
				Color.WHITE.darkened(rng.randf_range(0.1, 0.4)), Vector3(rng.randf() * 0.6, rng.randf() * TAU, 0))
	for i in 5:
		poly.block(Vector3(0.5, 0.14, 0.34), Vector3(rng.randf_range(-1.7, 1.7), rng.randf_range(0.75, 1.0), rng.randf_range(-1.7, 1.7)), Color(1.0, 0.36, 0.08, EMBER), Vector3(0.2, i, 0.2))
	return _mesh(poly)


## Flammenzunge, 1 m hoch.
static func flame() -> Mesh:
	var poly := LowPoly.new(5)
	poly.cone(0.16, 0.24, 0.28, Vector3.ZERO, Color.WHITE, 5)
	poly.cone(0.24, 0.0, 0.72, Vector3(0, 0.28, 0), Color.WHITE, 5)
	return _mesh(poly)


## Wolke mit Radius 1 (Rauch und Staub), rund schattiert.
static func puff() -> Mesh:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 9
	ball.rings = 5
	return ball


## Fliegender Brocken, rund 1 m.
static func lump() -> Mesh:
	var poly := LowPoly.new(12)
	poly.block(Vector3(1.0, 0.55, 0.75), Vector3.ZERO, Color.WHITE)
	poly.block(Vector3(0.5, 0.5, 0.6), Vector3(0.35, 0.25, 0.1), Color(0.8, 0.8, 0.8), Vector3(0.3, 0.4, 0.5))
	return _mesh(poly)


## Winziges Netz mit denselben zwei Flächen wie ein Haus (Wand und Licht), zum Vorwärmen der Shader.
static func sample() -> Mesh:
	var poly := LowPoly.new(1)
	poly.block(Vector3.ONE * 0.05, Vector3.ZERO, Color.WHITE)
	poly.block(Vector3.ONE * 0.05, Vector3(0.1, 0, 0), Color.WHITE, Vector3.ZERO, true)
	return _mesh(poly)
