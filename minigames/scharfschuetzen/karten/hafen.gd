extends RefCounted
## Karte „Hafen“: Containergassen in der Abenddämmerung. Auf den Containern läuft eine zweite Ebene mit Stegen, im
## Norden steht der Kran mit Kabine an der Kaimauer, im Südosten die Lagerhalle mit Galerie.

const Bau := preload("res://minigames/scharfschuetzen/sniper_bau.gd")

const CONCRETE := Color(0.46, 0.46, 0.47)
const STEEL := Color(0.4, 0.42, 0.47)
const YELLOW := Color(0.95, 0.68, 0.14)
const LIGHT := Color(1.0, 0.76, 0.42)
const CRANE := Vector3(-2, 0, -29)
const HALL := Vector3(23, 0, 23)
## Containergröße: Breite, Höhe; Längen 6,06 und 12,19 m.
const BOX := Vector2(2.44, 2.59)
const SHORT := 6.06
const LONG := 12.19
const COLORS: Array[Color] = [Color(0.68, 0.22, 0.17), Color(0.16, 0.36, 0.56), Color(0.2, 0.46, 0.38), Color(0.86, 0.5, 0.14), Color(0.55, 0.57, 0.6), Color(0.42, 0.22, 0.42)]

const SPAWNS: Array[Vector3] = [
	Vector3(-38, 0, -36), Vector3(-17, 0, -38), Vector3(12, 0, -38), Vector3(38, 0, -36), Vector3(39, 0, -12), Vector3(39, 0, 12),
	Vector3(38, 0, 38), Vector3(10, 0, 38), Vector3(-15, 0, 39), Vector3(-38, 0, 38), Vector3(-39, 0, 14), Vector3(-39, 0, -12),
]

## [Mitte x, z, entlang z?, Ebene, lang?, Farbe]
const STACKS: Array = [
	[-34.0, -6.0, true, 0, true, 0], [-34.0, 9.5, true, 0, true, 4], [-34.0, 25.0, true, 0, false, 2], [-34.0, 11.0, true, 1, false, 1],
	[-27.0, 2.0, true, 0, true, 1], [-27.0, 20.0, true, 0, true, 3], [-27.0, 5.0, true, 1, false, 5],
	[-20.0, -7.0, true, 0, true, 2], [-20.0, 9.0, true, 0, false, 0], [-20.0, 24.0, true, 0, true, 1], [-20.0, 27.0, true, 1, false, 4],
	[-13.0, 3.0, true, 0, true, 5], [-13.0, 20.0, true, 0, false, 3], [-13.0, 6.0, true, 1, false, 0],
	[-27.0, 33.5, false, 0, true, 0], [-9.0, 34.0, false, 0, false, 2], [-27.0, -16.0, false, 0, false, 4],
	[-34.0, -24.0, false, 0, true, 5], [-34.0, -24.0, false, 1, false, 3], [-21.0, -26.0, true, 0, true, 0], [-21.0, -27.5, true, 1, false, 1],
	[13.0, -12.0, true, 0, true, 3], [13.0, -13.5, true, 1, false, 2], [24.0, -21.0, false, 0, true, 1], [31.0, -21.0, false, 1, false, 4],
	[33.0, -7.0, true, 0, true, 2], [22.0, -6.0, false, 0, false, 0], [15.0, -29.0, true, 0, true, 4], [26.0, -32.0, true, 0, true, 5],
	[4.0, 3.0, false, 0, false, 1], [4.0, 14.0, true, 0, true, 0], [4.0, 16.0, true, 1, false, 4], [-4.0, -10.0, false, 0, false, 2],
	[34.0, 3.0, false, 0, true, 3], [2.0, 30.0, true, 0, true, 5], [-4.0, 23.0, false, 0, false, 4], [24.0, 6.0, false, 0, true, 1],
	# quer zum Rand, zwischen je zwei Startplätzen
	[-38.9, 1.0, false, 0, false, 3], [-38.9, 26.0, false, 0, false, 5], [38.9, -24.0, false, 0, false, 0], [38.9, 25.0, false, 0, false, 4],
	[-15.6, -16.2, false, 0, false, 3], [-27.5, 38.9, true, 0, false, 1], [-2.6, 38.9, true, 0, false, 2], [23.0, 38.9, true, 0, false, 3],
]
## Durchgehbare Container: [x, z, entlang z?, Farbe].
const TUNNELS: Array = [[-4.0, 7.0, true, 3], [23.0, -13.5, false, 0]]


static func build(bau: Bau) -> void:
	bau.ground(CONCRETE, Bau.STONE, 42.0, 42.3)
	_yard(bau)
	for entry: Array in STACKS:
		container(bau, Vector3(entry[0], entry[3] * BOX.y, entry[1]), PI / 2.0 if entry[2] else 0.0, LONG if entry[4] else SHORT, COLORS[entry[5]])
	for entry: Array in TUNNELS:
		_tunnel(bau, Vector3(entry[0], 0, entry[1]), PI / 2.0 if entry[2] else 0.0, COLORS[entry[3]])
	_upper_level(bau)
	_crane(bau)
	_hall(bau)
	_clutter(bau)
	_border(bau)


static func container(bau: Bau, at: Vector3, turn: float, length: float, color: Color) -> void:
	var there := Transform3D(Basis(Vector3.UP, turn), at)
	var paint := color.lightened(bau.rng.randf_range(0.0, 0.08))
	bau.solid(there.translated_local(Vector3(0, BOX.y / 2.0, 0)), Vector3(length, BOX.y, BOX.x))
	bau.show(there.translated_local(Vector3(0, BOX.y / 2.0, 0)), Vector3(length - 0.1, BOX.y - 0.02, BOX.x - 0.1), paint.darkened(0.12), Bau.PLASTER)
	var ribs := int(length / 0.42)
	for i in ribs:
		bau.show(there.translated_local(Vector3((i + 0.5 - ribs / 2.0) * (length - 0.4) / ribs, BOX.y / 2.0, 0)), Vector3(0.2, BOX.y - 0.24, BOX.x - 0.02), paint)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			bau.show(there.translated_local(Vector3(x * (length - 0.16) / 2.0, BOX.y / 2.0, z * (BOX.x - 0.16) / 2.0)), Vector3(0.17, BOX.y, 0.17), paint.darkened(0.25))
	for y: float in [0.08, BOX.y - 0.08]:
		for z: float in [-1.0, 1.0]:
			bau.show(there.translated_local(Vector3(0, y, z * (BOX.x - 0.12) / 2.0)), Vector3(length, 0.16, 0.13), paint.darkened(0.25))
		for x: float in [-1.0, 1.0]:
			bau.show(there.translated_local(Vector3(x * (length - 0.12) / 2.0, y, 0)), Vector3(0.13, 0.16, BOX.x), paint.darkened(0.25))
	for z: float in [-0.75, -0.3, 0.3, 0.75]: # Türstangen
		bau.show(there.translated_local(Vector3(length / 2.0 + 0.01, BOX.y / 2.0, z)), Vector3(0.06, BOX.y - 0.3, 0.06), Color(0.75, 0.76, 0.78))
	for side: float in [-1.0, 1.0]: # Schriftfeld
		bau.show(there.translated_local(Vector3(length * 0.27, BOX.y * 0.68, side * (BOX.x / 2.0 - 0.005))), Vector3(length * 0.26, 0.5, 0.03), Color(0.93, 0.92, 0.88))
		bau.show(there.translated_local(Vector3(length * 0.27, BOX.y * 0.68, side * (BOX.x / 2.0))), Vector3(length * 0.2, 0.14, 0.035), paint.darkened(0.3))


static func _tunnel(bau: Bau, at: Vector3, turn: float, color: Color) -> void:
	var there := Transform3D(Basis(Vector3.UP, turn), at)
	for z: float in [-1.0, 1.0]:
		bau.solid(there.translated_local(Vector3(0, BOX.y / 2.0, z * (BOX.x - 0.12) / 2.0)), Vector3(LONG, BOX.y, 0.12))
		bau.show(there.translated_local(Vector3(0, BOX.y / 2.0, z * (BOX.x - 0.12) / 2.0)), Vector3(LONG, BOX.y, 0.1), color, Bau.PLASTER)
		for i in 28:
			bau.show(there.translated_local(Vector3((i - 13.5) * 0.43, BOX.y / 2.0, z * (BOX.x - 0.12) / 2.0)), Vector3(0.2, BOX.y - 0.2, 0.15), color.lightened(0.06))
		for x: float in [-1.0, 1.0]: # Türflügel stehen offen
			bau.show(there * Transform3D(Basis(Vector3.UP, x * z * 0.35), Vector3(x * (LONG / 2.0 + 0.55), BOX.y / 2.0, z * (BOX.x / 2.0 + 0.16))), Vector3(1.15, BOX.y - 0.1, 0.08), color.darkened(0.12))
	bau.solid(there.translated_local(Vector3(0, BOX.y - 0.06, 0)), Vector3(LONG, 0.12, BOX.x))
	bau.show(there.translated_local(Vector3(0, BOX.y - 0.05, 0)), Vector3(LONG, 0.1, BOX.x), color.darkened(0.1), Bau.PLASTER)
	bau.show(there.translated_local(Vector3(0, 0.02, 0)), Vector3(LONG, 0.05, BOX.x - 0.2), Color(0.45, 0.33, 0.22), Bau.WOOD)
	bau.show(there.translated_local(Vector3(0, BOX.y - 0.16, 0)), Vector3(0.5, 0.08, 0.2), LIGHT, Bau.PLAIN, true)
	bau.glow_light(there.origin + Vector3(0, 2.0, 0), 6.0, LIGHT, 1.2)


## Hallenboden: Fahrspuren, Schienen, Pfützen.
static func _yard(bau: Bau) -> void:
	for z: float in [-35.5, -22.5]: # Kranschienen
		for d: float in [-0.25, 0.25]:
			bau.deco(Vector3(0, 0.02, z + d), Vector3(84, 0.05, 0.08), Color(0.62, 0.63, 0.68))
	for i in 14:
		bau.deco(Vector3(-39 + i * 6.0, 0.012, -19.0), Vector3(3.0, 0.02, 0.22), Color(0.9, 0.86, 0.7))
		bau.deco(Vector3(9.0, 0.012, -36.0 + i * 5.6), Vector3(0.22, 0.02, 2.8), Color(0.9, 0.86, 0.7))
	for i in 28: # gelbe Kante am Kai
		bau.deco(Vector3(-40.5 + i * 3.0, 0.015, -40.6), Vector3(1.5, 0.03, 0.7), YELLOW, Bau.PLAIN, Vector3(0, 0.5, 0))
	for spot: Array in [[Vector3(-9, 0, 14), 2.2], [Vector3(9, 0, 27), 1.8], [Vector3(-30, 0, -11), 2.0], [Vector3(17, 0, -3), 2.4], [Vector3(-7, 0, -20), 2.6], [Vector3(29, 0, -13), 1.6]]:
		bau.water(spot[0] + Vector3(0, 0.03, 0), Vector2(spot[1], spot[1] * 0.7), Color(0.12, 0.13, 0.2), Color(0.3, 0.27, 0.34), 0.004, 14.0)


## Rampen hinauf auf die Container und Stege dazwischen.
static func _upper_level(bau: Bau) -> void:
	var top := BOX.y
	# Westen: Rampe auf -34, Osten: Rampe auf -13
	bau.stairs(Vector3(-34, 0, -17.6), Vector3(-34, top, -12.1), 1.7, STEEL, Bau.PLAIN, [Vector3(-34, 0, -18.8)],
			[Vector3(-34, top, -10.0), Vector3(-33.4, top, -7.0), Vector3(-33.4, top, -2.0), Vector3(-30.5, top, -2.0), Vector3(-27, top, -2.0), Vector3(-23.5, top, -2.4), Vector3(-20, top, -2.4)])
	bau.stairs(Vector3(-13, 0, 28.6), Vector3(-13, top, 23.05), 1.7, STEEL, Bau.PLAIN, [Vector3(-13, 0, 29.9)],
			[Vector3(-13, top, 21.5), Vector3(-16.5, top, 20.5), Vector3(-20, top, 20.5), Vector3(-23.5, top, 20.5), Vector3(-27, top, 20.5)])
	for plank: Array in [[-34.0, -27.0, -2.0], [-27.0, -20.0, -2.4], [-20.0, -13.0, -2.0], [-20.0, -13.0, 20.5], [-27.0, -20.0, 20.5]]:
		var a: float = plank[0] + BOX.x / 2.0
		var b: float = plank[1] - BOX.x / 2.0
		bau.solid(Transform3D(Basis.IDENTITY, Vector3((a + b) / 2.0, top - 0.09, plank[2])), Vector3(b - a + 0.1, 0.2, 1.3))
		for i in 4:
			bau.deco(Vector3((a + b) / 2.0, top - 0.02, plank[2] - 0.49 + i * 0.325), Vector3(b - a + 0.9, 0.08, 0.3), Color(0.55, 0.42, 0.28).darkened(0.07 * (i % 2)), Bau.WOOD)
		for z: float in [-0.6, 0.6]:
			bau.deco(Vector3((a + b) / 2.0, top - 0.14, plank[2] + z), Vector3(b - a, 0.16, 0.1), YELLOW)
	bau.crate(Vector3(-34.6, top, -5.0), 1.0, 0.2, Color(0.5, 0.4, 0.28))
	bau.crate(Vector3(-20, top, -9.5), 1.0, 0.1, Color(0.5, 0.4, 0.28))
	bau.crate(Vector3(-13.2, top, 0.0), 1.0, 0.5, Color(0.5, 0.4, 0.28))
	bau.crate(Vector3(-27.2, top, 17.5), 1.0, 0.3, Color(0.5, 0.4, 0.28))


## Portalkran: vier Beine, Ausleger übers Wasser, Kabine auf 5,2 m mit Fenstern nach allen Seiten.
static func _crane(bau: Bau) -> void:
	var c := CRANE
	for x: float in [-6.0, 6.0]:
		for z: float in [-6.5, 6.5]:
			bau.block(c + Vector3(x, 0, z), Vector3(1.0, 0.9, 1.6), STEEL)
			bau.block(c + Vector3(x, 0.9, z), Vector3(0.7, 11.1, 0.7), YELLOW)
			for k in 3:
				bau.deco(c + Vector3(x, 1.4 + k * 0.7, z), Vector3(0.74, 0.32, 0.74), Color(0.12, 0.12, 0.14))
		bau.block(c + Vector3(x, 12.0, 0), Vector3(0.9, 0.9, 14.0), YELLOW)
		for side: float in [-1.0, 1.0]:
			bau.show(Transform3D(Basis(Vector3.RIGHT, side * 0.72), c + Vector3(x, 9.6, side * 3.4)), Vector3(0.24, 0.24, 7.6), YELLOW.darkened(0.1))
	for z: float in [-6.5, 6.5]:
		bau.block(c + Vector3(0, 12.0, z), Vector3(12.0, 0.8, 0.8), YELLOW)
	for x: float in [-1.4, 1.4]: # Ausleger
		bau.deco(c + Vector3(x, 13.4, -9.0), Vector3(0.6, 0.9, 36.0), YELLOW)
	for i in 12:
		bau.deco(c + Vector3(0, 13.4, 7.5 - i * 3.0), Vector3(3.0, 0.24, 0.24), YELLOW.darkened(0.15))
	bau.deco(c + Vector3(0, 17.6, 0), Vector3(0.6, 8.0, 0.6), YELLOW)
	for z: float in [-24.0, 8.0]:
		var from := c + Vector3(0, 21.4, 0)
		var to := c + Vector3(0, 13.8, z)
		bau.show(Transform3D(Basis.looking_at(to - from), (from + to) / 2.0), Vector3(0.12, 0.12, from.distance_to(to)), STEEL)
	bau.deco(c + Vector3(0, 21.9, 0), Vector3(0.4, 0.4, 0.4), Color(1.0, 0.2, 0.15), Bau.PLAIN, Vector3.ZERO, true)
	# Kabine
	var floor_y := 5.2
	var cabin := c + Vector3(0, floor_y, 0)
	bau.block(cabin + Vector3(0, -0.25, 0), Vector3(4.2, 0.25, 4.2), STEEL)
	var corners := Bau.corners_of(cabin, Vector2(3.9, 3.9))
	for i in 4:
		var hole := [[1.95, 2.7, 1.0, 2.1]] if i != 3 else [[1.95, 1.4, 0.0, 2.2]]
		bau.wall(corners[i], corners[(i + 1) % 4], 2.5, hole, YELLOW, Bau.PLAIN, Color(0.2, 0.2, 0.24), Color.TRANSPARENT, 0.16)
	bau.block(cabin + Vector3(0, 2.5, 0), Vector3(4.4, 0.22, 4.4), Color(0.25, 0.26, 0.3))
	bau.deco(cabin + Vector3(0, 2.4, 0), Vector3(0.8, 0.08, 0.3), LIGHT, Bau.PLAIN, Vector3.ZERO, true)
	bau.glow_light(cabin + Vector3(0, 2.1, 0), 6.0, LIGHT, 1.4)
	bau.block(cabin + Vector3(1.2, 0, -1.3), Vector3(1.2, 0.85, 0.7), STEEL)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			bau.block(c + Vector3(x * 1.8, 0, z * 1.8), Vector3(0.3, 4.95, 0.3), STEEL)
			bau.deco(cabin + Vector3(x * 1.7, 4.7, z * 1.7), Vector3(0.2, 4.2, 0.2), STEEL)
	# Zwei Treppenläufe mit Podest
	var mid := 2.6
	bau.stairs(c + Vector3(-9.6, 0, 6.4), c + Vector3(-9.6, mid, 1.0), 1.5, STEEL, Bau.PLAIN, [c + Vector3(-9.6, 0, 7.6)], [])
	bau.climbs.pop_back()
	bau.block(c + Vector3(-9.35, mid - 0.2, 0), Vector3(2.1, 0.2, 2.1), STEEL)
	for z: float in [-0.9, 0.9]:
		bau.block(c + Vector3(-10.2, 0, z), Vector3(0.2, mid - 0.2, 0.2), STEEL)
	bau.rail(c + Vector3(-10.35, mid, -1.0), c + Vector3(-8.35, mid, -1.0), YELLOW, Bau.PLAIN)
	bau.rail(c + Vector3(-10.35, mid, -1.0), c + Vector3(-10.35, mid, 0.9), YELLOW, Bau.PLAIN)
	bau.stairs(c + Vector3(-8.3, mid, 0), c + Vector3(-3.1, floor_y, 0), 1.5, STEEL, Bau.PLAIN)
	bau.block(c + Vector3(-2.5, floor_y - 0.2, 0), Vector3(1.2, 0.2, 1.7), STEEL)
	bau.climbs.append(PackedVector3Array([c + Vector3(-9.6, 0, 7.6), c + Vector3(-9.6, 0, 6.4), c + Vector3(-9.6, mid, 1.0), c + Vector3(-9.5, mid, 0), c + Vector3(-8.3, mid, 0),
			c + Vector3(-3.1, floor_y, 0), c + Vector3(-1.4, floor_y, 0), c + Vector3(0, floor_y, 0.4)]))


## Lagerhalle: große Tore nach Norden und Westen, innen Regale und eine Galerie mit Fenstern nach Norden und Osten.
static func _hall(bau: Bau) -> void:
	var at := HALL
	var size := Vector3(17, 6.4, 14)
	bau.house(at, size, {
			"s": [[-4.5, 1.6, 0.0, 2.4], [3.0, 2.4, 4.4, 5.5]], "o": [[-3.0, 2.2, 4.4, 5.5], [3.6, 2.2, 4.4, 5.5]],
			"n": [[-4.2, 2.4, 4.4, 5.5], [3.6, 4.2, 0.0, 4.2]], "w": [[0.0, 4.2, 0.0, 4.2]] },
			{ "wall": Color(0.47, 0.53, 0.58), "kind": Bau.PLASTER, "trim": YELLOW, "roof": Color(0.33, 0.36, 0.42), "gable": Color(0.47, 0.53, 0.58), "along_x": true, "rise": 2.6, "ceiling": false, "chimney": false })
	for i in 4: # Blechrippen außen
		var corners := Bau.corners_of(at, Vector2(size.x + 0.34, size.z + 0.34))
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		for k in 30:
			var p := a.lerp(b, (k + 0.5) / 30.0)
			bau.deco(p + Vector3(0, 6.0, 0), Vector3(0.1, 0.7, 0.1), Color(0.4, 0.45, 0.5))
	bau.deco(at + Vector3(-2.6, 5.4, -7.2), Vector3(4.4, 1.0, 0.1), Color(0.13, 0.15, 0.22))
	for k in 3: # großes „3“ aus Balken: Halle 3
		bau.deco(at + Vector3(-2.6, 5.06 + k * 0.34, -7.27), Vector3(0.5, 0.09, 0.05), LIGHT, Bau.PLAIN, Vector3.ZERO, true)
	bau.deco(at + Vector3(-2.83, 5.4, -7.27), Vector3(0.09, 0.76, 0.05), LIGHT, Bau.PLAIN, Vector3.ZERO, true)
	# Galerie im Osten, Treppe an der Südwand
	var up := 3.4
	bau.block(at + Vector3(5.4, up - 0.2, 0), Vector3(5.8, 0.2, 13.6), STEEL)
	bau.rail(at + Vector3(2.55, up, -6.7), at + Vector3(2.55, up, 4.6), YELLOW, Bau.PLAIN)
	for z: float in [-6.4, -1.0, 4.4]:
		bau.block(at + Vector3(2.7, 0, z), Vector3(0.3, up - 0.2, 0.3), STEEL)
	bau.stairs(at + Vector3(-3.6, 0, 5.8), at + Vector3(2.45, up, 5.8), 1.6, STEEL, Bau.PLAIN, [at + Vector3(-4.9, 0, 5.4)],
			[at + Vector3(3.6, up, 5.8), at + Vector3(4.6, up, 0.0), at + Vector3(4.2, up, -5.0)])
	bau.crate(at + Vector3(7.2, up, 1.0), 1.1, 0.1)
	bau.crate(at + Vector3(7.0, up, -1.6), 1.1, 0.4)
	# Regale
	for x: float in [-5.6, -1.2]:
		var rack := at + Vector3(x, 0, -2.6 if x < -3.0 else 0.4)
		for level in 2:
			bau.block(rack + Vector3(0, level * 1.6 + 0.1, 0), Vector3(1.2, 1.3, 5.2), [Color(0.6, 0.47, 0.32), Color(0.5, 0.42, 0.34)][level], Bau.WOOD)
			bau.deco(rack + Vector3(0, level * 1.6 + 1.5, 0), Vector3(1.4, 0.12, 5.5), Color(0.85, 0.4, 0.12))
			for k in 4:
				bau.deco(rack + Vector3(0, level * 1.6 + 0.75, -1.95 + k * 1.3), Vector3(1.23, 1.28, 0.05), Color(0.34, 0.26, 0.18))
		for z: float in [-2.7, 0.0, 2.7]:
			for d: float in [-0.65, 0.65]:
				bau.deco(rack + Vector3(d, 1.65, z), Vector3(0.12, 3.3, 0.12), Color(0.2, 0.35, 0.6))
	for x: float in [-5.0, 1.0]:
		bau.deco(at + Vector3(x, 6.2, 0), Vector3(0.3, 0.12, 2.6), LIGHT, Bau.PLAIN, Vector3.ZERO, true)
	bau.glow_light(at + Vector3(-3, 5.4, 0), 13.0, LIGHT, 2.4)
	bau.glow_light(at + Vector3(5.4, 5.6, 0), 9.0, LIGHT, 1.4)


static func _clutter(bau: Bau) -> void:
	forklift(bau, Vector3(12.0, 0, 4.0), 0.7)
	forklift(bau, Vector3(-9.0, 0, -4.5), 2.4)
	for spot: Array in [[Vector3(-7.4, 0, 28.6), 0.2], [Vector3(-28.0, 0, 11.4), 0.0], [Vector3(27, 0, -1.6), 0.4], [Vector3(10.4, 0, 20), 0.1], [Vector3(37.6, 0, 22), 0.0], [Vector3(2.4, 0, -4.0), 0.5], [Vector3(-39.4, 0, 5.4), 0.1], [Vector3(20.6, 0, -34.0), 0.1], [Vector3(11, 0, 33.6), 0.2], [Vector3(-13.6, 0, -10.6), 0.3]]:
		bau.crate(spot[0], 1.6, spot[1], Color(0.56, 0.42, 0.27))
		bau.crate(spot[0] + Vector3(1.5, 0, 0.9), 1.2, spot[1] + 0.4, Color(0.62, 0.47, 0.3))
		bau.crate(spot[0] + Vector3(0.1, 1.6, 0), 1.2, spot[1] + 0.2, Color(0.62, 0.47, 0.3))
	for spot: Vector3 in [Vector3(-30.5, 0, 28.6), Vector3(18.6, 0, -9.6), Vector3(9.6, 0, -24.5), Vector3(-9.6, 0, 9.4), Vector3(33.6, 0, 33.4), Vector3(37.4, 0, -26.6), Vector3(-10.8, 0, -36.4), Vector3(-37.2, 0, 30.6)]:
		for k: Vector2 in [Vector2(0, 0), Vector2(0.86, 0.1), Vector2(0.4, 0.8)]:
			bau.barrel(spot + Vector3(k.x, 0, k.y), [Color(0.2, 0.4, 0.6), Color(0.7, 0.3, 0.15), Color(0.25, 0.45, 0.3)][int(absf(spot.x)) % 3])
	# Tank
	bau.roller(Transform3D(Basis.IDENTITY, Vector3(29, 0, 35.6 + 1.6)), 1.5, 6.0, Color(0.8, 0.81, 0.82), 14)
	bau.block(Vector3(29, 0, 37.2), Vector3(4.4, 1.0, 1.4), CONCRETE.darkened(0.2), Bau.STONE)
	# Kaimauer: Poller und Betonteile
	for x: float in [-30.0, -12.0, 6.0, 20.0, 34.0]:
		bau.cone(0.32, 0.26, 0.6, Vector3(x, 0, -40.2), Color(0.18, 0.18, 0.22), 8)
		bau.cone(0.4, 0.36, 0.16, Vector3(x, 0.6, -40.2), Color(0.18, 0.18, 0.22), 8)
	for spot: Array in [[Vector3(-27.6, 0, -38.2), 1.57], [Vector3(2.5, 0, -38.4), 1.57], [Vector3(31.5, 0, -38.2), 1.57], [Vector3(-6, 0, -14.4), 0.0], [Vector3(19.5, 0, 12.6), 0.0], [Vector3(-39.2, 0, -19), 0.0], [Vector3(38.2, 0, -1), 0.0]]:
		var there := Transform3D(Basis(Vector3.UP, spot[1]), spot[0])
		bau.block(spot[0], Vector3(5.0, 2.4, 0.7), Color(0.6, 0.6, 0.6), Bau.STONE, spot[1])
		bau.show(there.translated_local(Vector3(0, 0.2, 0)), Vector3(5.1, 0.4, 1.2), Color(0.55, 0.55, 0.56), Bau.STONE)
		for i in 5:
			bau.show(there.translated_local(Vector3(-2.0 + i, 2.15, 0)), Vector3(0.5, 0.3, 0.72), YELLOW if i % 2 == 0 else Color(0.14, 0.14, 0.16))
	for spot: Vector3 in [Vector3(-9.4, 0, 1.0), Vector3(9.0, 0, -8.4), Vector3(9.4, 0, 12.0), Vector3(-30.4, 0, 16.0), Vector3(17.6, 0, -23.8), Vector3(-9, 0, 22)]:
		bau.lamp(spot, 5.0, 11.0, LIGHT)
	for spot: Vector3 in [Vector3(-36.0, 0, -30), Vector3(34, 0, -14), Vector3(36, 0, 30), Vector3(-24, 0, 38), Vector3(13, 0, 36)]:
		bau.lamp(spot, 5.0, 0.0, LIGHT)


static func forklift(bau: Bau, at: Vector3, turn: float) -> void:
	var there := Transform3D(Basis(Vector3.UP, turn), at)
	for part: Array in [[Vector3(0.3, 0.75, 0), Vector3(2.0, 0.9, 1.2), YELLOW, true], [Vector3(1.0, 1.35, 0), Vector3(0.7, 0.5, 1.2), Color(0.2, 0.2, 0.24), true], [Vector3(0.2, 2.3, 0), Vector3(1.4, 0.1, 1.2), YELLOW, true],
			[Vector3(-1.0, 1.4, 0.4), Vector3(0.14, 2.6, 0.12), STEEL, true], [Vector3(-1.0, 1.4, -0.4), Vector3(0.14, 2.6, 0.12), STEEL, true], [Vector3(-1.6, 0.25, 0.35), Vector3(1.2, 0.08, 0.16), STEEL, false],
			[Vector3(-1.6, 0.25, -0.35), Vector3(1.2, 0.08, 0.16), STEEL, false], [Vector3(-0.45, 1.75, 0.54), Vector3(0.08, 1.1, 0.08), Color(0.2, 0.2, 0.24), false], [Vector3(-0.45, 1.75, -0.54), Vector3(0.08, 1.1, 0.08), Color(0.2, 0.2, 0.24), false]]:
		bau.show(there.translated_local(part[0]), part[1], part[2])
		if part[3]:
			bau.solid(there.translated_local(part[0]), part[1])
	for x: float in [-0.4, 1.0]:
		for z: float in [-0.55, 0.55]:
			bau.roller(there * Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(x, 0.33, z)), 0.33, 0.22, Color(0.12, 0.12, 0.13), 10, Bau.PLAIN, false)


## Landseite: Mauer aus gestapelten Containern mit Lücken aus Zaun; Kaiseite: Geländer.
static func _border(bau: Bau) -> void:
	for i in 3:
		bau.frame = Transform3D(Basis(Vector3.UP, (i - 1) * PI / 2.0), Vector3.ZERO)
		bau.solid(Transform3D(Basis.IDENTITY, Vector3(0, 1.3, 43.2)), Vector3(88, 2.6, 2.0))
		for k in 7:
			var x := -37.2 + k * 12.4
			for level in 1 + bau.rng.randi() % 3:
				var there := Vector3(x, level * BOX.y, 43.4)
				var paint: Color = COLORS[bau.rng.randi() % COLORS.size()].darkened(0.1)
				bau.deco(there + Vector3(0, BOX.y / 2.0, 0), Vector3(LONG, BOX.y - 0.02, BOX.x - 0.1), paint, Bau.PLASTER)
				for r in 24:
					bau.deco(there + Vector3((r - 11.5) * 0.5, BOX.y / 2.0, -BOX.x / 2.0 + 0.04), Vector3(0.24, BOX.y - 0.24, 0.08), paint.lightened(0.07))
				for y: float in [0.08, BOX.y - 0.08]:
					bau.deco(there + Vector3(0, y, -BOX.x / 2.0 + 0.03), Vector3(LONG, 0.16, 0.12), paint.darkened(0.25))
	bau.frame = Transform3D.IDENTITY
	for y: float in [0.55, 1.05]:
		bau.deco(Vector3(0, y, -41.8), Vector3(86, 0.07, 0.07), Color(0.8, 0.8, 0.82))
	for i in 30:
		bau.deco(Vector3(-42 + i * 2.9, 0.55, -41.8), Vector3(0.08, 1.1, 0.08), Color(0.8, 0.8, 0.82))
