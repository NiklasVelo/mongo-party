extends RefCounted
## Karte „Bergdorf“: verschneites Dorf am Hang. Die Kirche mit begehbarem Glockenturm steht im Nordwesten, der
## Gasthof mit Balkon im Nordosten, im Südosten liegt der zugefrorene Teich (glatt).

const Bau := preload("res://minigames/scharfschuetzen/sniper_bau.gd")

const SNOW := Bau.SNOW
const STONE := Color(0.5, 0.5, 0.54)
const PLANK := Color(0.45, 0.31, 0.2)
const PLASTER := Color(0.92, 0.87, 0.76)
const ROOF := Color(0.42, 0.24, 0.2)
const TOWER := Vector3(-3.7, 0, -14)
const INN := Vector3(22, 0, -16)
const POND := Vector3(16, 0, 16)
const POND_RADII := Vector2(9.0, 7.0)
const FIR := Vector3(5, 0, -1)

const SPAWNS: Array[Vector3] = [
	Vector3(-38, 0, -37), Vector3(-16, 0, -38), Vector3(14, 0, -38), Vector3(38, 0, -36), Vector3(39, 0, -10), Vector3(39, 0, 15),
	Vector3(38, 0, 38), Vector3(12, 0, 38), Vector3(-15, 0, 38), Vector3(-38, 0, 38), Vector3(-39, 0, 15), Vector3(-39, 0, -12),
]


static func build(bau: Bau) -> void:
	bau.snowy = true
	bau.ground(SNOW, Bau.PLASTER, 42.0)
	_ways(bau)
	_church(bau)
	_inn(bau)
	_pond(bau)
	_houses(bau)
	_cover(bau)
	for i in 4:
		bau.frame = Transform3D(Basis(Vector3.UP, i * PI / 2.0), Vector3.ZERO)
		_border(bau)
	bau.frame = Transform3D.IDENTITY


static func _ways(bau: Bau) -> void:
	var trod := Color(0.72, 0.74, 0.79)
	bau.patch(Vector3(4, 0, 0), Vector2(9.5, 7.5), trod, Bau.STONE, 0.03)
	bau.road([Vector3(-38, 0, -4), Vector3(-22, 0, -4.5), Vector3(-6, 0, -3), Vector3(4, 0, 0)], 2.8, trod, Bau.STONE)
	bau.road([Vector3(4, 0, 0), Vector3(18, 0, -5), Vector3(38, 0, -6)], 2.8, trod, Bau.STONE, 0.018)
	bau.road([Vector3(2, 0, 2), Vector3(-1, 0, 15), Vector3(1, 0, 28), Vector3(-2, 0, 40)], 2.6, trod, Bau.STONE, 0.021)
	bau.road([Vector3(6, 0, -6), Vector3(8, 0, -20), Vector3(5, 0, -27), Vector3(16, 0, -34)], 2.4, trod, Bau.STONE, 0.024)
	bau.road([Vector3(-6, 0, 4), Vector3(-19, 0, 7)], 2.2, trod, Bau.STONE, 0.027)


## Kirche: Schiff mit drei Türen, Turm mit Durchgang unten und Glockenstube auf 5 m. Die Treppe liegt außen an der
## Nordwand, wer hinaufsteigt, ist also zu sehen.
static func _church(bau: Bau) -> void:
	var nave := Vector3(-12, 0, -14)
	var high := [1.0, 1.2, 3.3]
	bau.house(nave, Vector3(12, 4.6, 8), {
			"s": [[-3.6] + high, [0.0, 1.5, 0.0, 2.5], [3.6] + high], "w": [[0.0, 1.8, 0.0, 2.7]], "n": [[-3.6] + high, [0.0] + high, [3.6] + high], "o": [[0.0, 1.6, 0.0, 2.5]] },
			{ "wall": Color(0.94, 0.91, 0.84), "roof": Color(0.35, 0.33, 0.38), "along_x": true, "rise": 4.0, "chimney": false, "trim": STONE, "floor": Color(0.5, 0.42, 0.36) })
	bau.snowy = false
	for x: float in [-15.6, -13.6, -11.6]:
		for z: float in [-15.9, -12.1]:
			bau.block(Vector3(x, 0, z), Vector3(0.5, 0.5, 2.4), PLANK, Bau.WOOD)
			bau.block(Vector3(x - 0.22, 0.5, z), Vector3(0.1, 0.5, 2.4), PLANK.darkened(0.15), Bau.WOOD)
	bau.block(Vector3(-7.6, 0, -16.2), Vector3(1.0, 1.1, 1.8), STONE, Bau.STONE)
	for z: float in [-16.7, -15.7]:
		bau.deco(Vector3(-7.6, 1.35, z), Vector3(0.1, 0.45, 0.1), Color(0.95, 0.93, 0.85))
		bau.deco(Vector3(-7.6, 1.62, z), Vector3(0.07, 0.12, 0.07), Color(1.0, 0.75, 0.3), Bau.PLAIN, Vector3.ZERO, true)
	# Turm
	var low := Bau.corners_of(TOWER, Vector2(4.6, 4.6))
	for i in 4:
		var door := [[2.3, 1.5, 0.0, 2.5]] if i != 2 else []
		if i == 3: # zum Schiff: dieselbe Öffnung wie dort
			door = [[2.3, 1.6, 0.0, 2.5]]
		bau.wall(low[i], low[(i + 1) % 4], 5.0, door, STONE, Bau.STONE, Color(0.36, 0.35, 0.38), Color.TRANSPARENT, 0.36)
		var up := Vector3(0, 5.0, 0)
		var hole := [[2.3, 2.2, 1.0, 3.1]] if i != 2 else [[2.3, 1.7, 0.0, 2.6]]
		bau.wall(low[i] + up, low[(i + 1) % 4] + up, 3.9, hole, Color(0.94, 0.91, 0.84), Bau.PLASTER, STONE, Color.TRANSPARENT, 0.36)
	bau.block(TOWER + Vector3(0, 4.78, 0), Vector3(4.3, 0.22, 4.3), PLANK, Bau.WOOD)
	bau.deco(TOWER + Vector3(0, 5.0, 0), Vector3(5.1, 0.25, 5.1) - Vector3(0, 0, 0.01), Color(0.4, 0.39, 0.42), Bau.STONE)
	bau.deco(TOWER + Vector3(0, 5.02, 0), Vector3(4.24, 0.24, 4.24), PLANK, Bau.WOOD)
	bau.solid(Transform3D(Basis.IDENTITY, TOWER + Vector3(0, 9.0, 0)), Vector3(5.0, 0.2, 5.0), false)
	bau.deco(TOWER + Vector3(0, 9.0, 0), Vector3(5.2, 0.24, 5.2), STONE, Bau.STONE)
	bau.frame = Transform3D(Basis(Vector3.UP, PI / 4.0), TOWER + Vector3(0, 9.1, 0))
	bau.cone(3.7, 0.0, 7.0, Vector3.ZERO, Color(0.24, 0.42, 0.4), 4)
	bau.cone(2.2, 0.0, 4.3, Vector3(0, 2.95, 0), SNOW, 4, Bau.PLAIN, false)
	bau.frame = Transform3D.IDENTITY
	bau.deco(TOWER + Vector3(0, 16.6, 0), Vector3(0.12, 1.5, 0.12), Color(0.95, 0.75, 0.3))
	bau.deco(TOWER + Vector3(0, 16.7, 0), Vector3(0.8, 0.12, 0.12), Color(0.95, 0.75, 0.3))
	# Glocke am Joch
	bau.deco(TOWER + Vector3(0, 8.6, 0), Vector3(0.24, 0.24, 4.2), PLANK, Bau.WOOD)
	bau.cone(0.62, 0.3, 0.8, TOWER + Vector3(0, 7.65, 0), Color(0.86, 0.62, 0.24), 10)
	bau.cone(0.7, 0.62, 0.12, TOWER + Vector3(0, 7.55, 0), Color(0.72, 0.5, 0.2), 10, Bau.PLAIN, false)
	bau.deco(TOWER + Vector3(0, 7.5, 0), Vector3(0.12, 0.3, 0.12), Color(0.25, 0.22, 0.2))
	for i in 4: # Turmuhr über den Öffnungen
		var face := TOWER + Vector3(0, 8.55, 0) + Basis(Vector3.UP, i * PI / 2.0) * Vector3(0, 0, 2.5)
		bau.deco(face, Vector3(0.66, 0.66, 0.06), Color(0.95, 0.75, 0.3), Bau.PLAIN, Vector3(0, i * PI / 2.0, 0))
		bau.deco(face, Vector3(0.52, 0.52, 0.1), Color(0.12, 0.14, 0.2), Bau.PLAIN, Vector3(0, i * PI / 2.0, 0))
		bau.deco(face + Vector3(0, 0.09, 0), Vector3(0.05, 0.24, 0.14), Color.WHITE, Bau.PLAIN, Vector3(0, i * PI / 2.0, 0))
	# Außentreppe mit Podest
	bau.stairs(Vector3(-16.4, 0, -19.15), Vector3(-7.2, 5.0, -19.15), 1.5, PLANK, Bau.WOOD, [Vector3(-17.6, 0, -19.15)],
			[Vector3(-6.2, 5, -19.1), Vector3(-3.7, 5, -18.2), Vector3(-3.7, 5, -14.2)])
	bau.block(Vector3(-4.35, 4.75, -18.15), Vector3(5.7, 0.25, 3.5), PLANK, Bau.WOOD)
	bau.rail(Vector3(-7.3, 5, -19.85), Vector3(-1.65, 5, -19.85), PLANK)
	bau.rail(Vector3(-1.65, 5, -19.85), Vector3(-1.65, 5, -16.5), PLANK)
	bau.rail(Vector3(-7.25, 5, -18.2), Vector3(-7.25, 5, -16.5), PLANK)
	for post: Vector3 in [Vector3(-7.0, 0, -19.7), Vector3(-1.9, 0, -19.7)]:
		bau.block(post, Vector3(0.3, 4.75, 0.3), PLANK.darkened(0.15), Bau.WOOD)
	bau.snowy = true


## Gasthof: Stube unten, Gastzimmer oben; hinauf geht es außen über Treppe und Balkon.
static func _inn(bau: Bau) -> void:
	var window := [1.4, 1.0, 2.1]
	var look := { "wall": PLASTER, "timber": Bau.TIMBER, "shutters": Color(0.6, 0.2, 0.17), "floor": PLANK, "trim": Color(0.9, 0.86, 0.76) }
	bau.house(INN, Vector3(10, 3.1, 9), { "s": [[-2.8] + window, [0.4, 1.5, 0.0, 2.4], [3.4] + window], "o": [[0.0] + window], "n": [[0.0, 1.5, 0.0, 2.4]], "w": [[1.6] + window] }, look)
	bau.block(INN + Vector3(0, 3.1, 0), Vector3(10.3, 0.2, 9.3), PLANK, Bau.WOOD)
	look.merge({ "roof": ROOF, "along_x": true, "rise": 3.1, "shutters": Color(0.24, 0.42, 0.34) }, true)
	bau.house(INN + Vector3(0, 3.3, 0), Vector3(10, 2.7, 9), { "s": [[-2.6] + window, [0.4, 1.5, 0.0, 2.25], [3.4] + window], "o": [[0.0] + window], "n": [[-2.6] + window, [2.6] + window], "w": [[-1.8] + window] }, look)
	bau.snowy = false
	bau.block(INN + Vector3(-6.0, 3.05, 2.8), Vector3(1.8, 0.25, 3.7), PLANK, Bau.WOOD)
	bau.block(INN + Vector3(-0.9, 3.05, 5.55), Vector3(12.0, 0.25, 1.9), PLANK, Bau.WOOD)
	bau.rail(INN + Vector3(-6.85, 3.3, 6.45), INN + Vector3(5.05, 3.3, 6.45), PLANK)
	bau.rail(INN + Vector3(-6.85, 3.3, 1.0), INN + Vector3(-6.85, 3.3, 6.45), PLANK)
	bau.rail(INN + Vector3(5.05, 3.3, 4.7), INN + Vector3(5.05, 3.3, 6.45), PLANK)
	for x: float in [-6.7, -1.0, 4.9]:
		bau.block(INN + Vector3(x, 0, 6.3), Vector3(0.26, 3.05, 0.26), PLANK.darkened(0.15), Bau.WOOD)
	bau.stairs(INN + Vector3(-6.0, 0, -5.6), INN + Vector3(-6.0, 3.3, 0.9), 1.6, PLANK, Bau.WOOD, [INN + Vector3(-6.0, 0, -6.8)],
			[INN + Vector3(-6.0, 3.3, 2.0), INN + Vector3(-6.0, 3.3, 5.5), INN + Vector3(0.4, 3.3, 5.5), INN + Vector3(0.4, 3.3, 2.0)])
	for i in 9: # Blumenkästen und Lichterkette
		bau.deco(INN + Vector3(-5.6 + i * 1.25, 4.1, 6.62), Vector3(0.9, 0.2, 0.2), Color(0.3, 0.5, 0.3))
		bau.deco(INN + Vector3(-6.2 + i * 1.35, 3.0, 6.55), Vector3(0.12, 0.16, 0.12), [Color(1, 0.8, 0.4), Color(1, 0.5, 0.35)][i % 2], Bau.PLAIN, Vector3.ZERO, true)
	bau.deco(INN + Vector3(2.4, 2.5, 5.2), Vector3(0.08, 0.7, 1.0), Color(0.95, 0.75, 0.3), Bau.WOOD) # Wirtshausschild
	bau.block(INN + Vector3(-3.4, 0, -2.6), Vector3(2.6, 1.1, 0.8), PLANK.darkened(0.1), Bau.WOOD) # Theke
	bau.block(INN + Vector3(2.8, 0, 0.6), Vector3(1.6, 0.85, 1.0), PLANK, Bau.WOOD)
	bau.furnish(INN + Vector3(0, 3.3, 0), Vector2(9.4, 8.4), Color(0.25, 0.45, 0.65))
	bau.snowy = true


## Teich: glattes Eis, darauf Schneemann, Anglerhütte und Schneewehen.
static func _pond(bau: Bau) -> void:
	bau.patch(POND, POND_RADII + Vector2(1.6, 1.6), Color(0.84, 0.89, 0.96), Bau.PLASTER, 0.025)
	if not NetworkManager.is_dedicated_server():
		var ice := StandardMaterial3D.new()
		ice.albedo_color = Color(0.55, 0.74, 0.86)
		ice.roughness = 0.12
		ice.metallic = 0.15
		var tool := Bau.LowPoly.new(3)
		var ring := 32
		for i in ring:
			var p := func(k: int) -> Vector3:
				var a := TAU * k / ring
				return POND + Vector3(cos(a) * POND_RADII.x, 0.045, sin(a) * POND_RADII.y) * (Vector3.ONE + Vector3(1, 0, 1) * 0.05 * sin(a * 3.0))
			tool.tri(POND + Vector3(0, 0.045, 0), p.call(i), p.call((i + 1) % ring), Color.WHITE)
		tool.commit(bau._root, false, ice)
		for i in 9: # Schlittschuhspuren
			var a := bau.rng.randf() * TAU
			bau.poly(Bau.PLAIN, POND).block(Vector3(bau.rng.randf_range(2.0, 4.5), 0.01, 0.05), POND + Vector3(cos(a) * 4.5, 0.055, sin(a) * 3.6), Color(0.86, 0.94, 1.0), Vector3(0, bau.rng.randf() * PI, 0))
	else:
		for i in 18:
			bau.rng.randf() # gleicher Zufall wie bei den Spielern
	snowman(bau, POND + Vector3(-1.5, 0, 0.5))
	bau.block(POND + Vector3(4.6, 0, -2.6), Vector3(2.2, 2.2, 2.2), Color(0.35, 0.5, 0.6), Bau.WOOD, 0.3)
	bau.deco(POND + Vector3(4.25, 0.9, -1.5), Vector3(0.8, 1.6, 0.1), PLANK, Bau.WOOD, Vector3(0, 0.3, 0))
	drift(bau, POND + Vector3(-5.0, 0, -4.2), Vector3(2.6, 1.7, 1.2))
	drift(bau, POND + Vector3(2.0, 0, 4.6), Vector3(2.8, 1.7, 1.1))


static func _houses(bau: Bau) -> void:
	var w := [1.4, 1.1, 2.1]
	var door := [0.0, 1.6, 0.0, 2.3]
	var list := [
		[Vector3(-26, 0, 6), Vector3(9, 3, 8), "o", PLASTER, Color(0.25, 0.42, 0.55), false],
		[Vector3(-8, 0, 24), Vector3(8, 3, 8), "n", Color(0.86, 0.72, 0.5), Color(0.55, 0.22, 0.18), true],
		[Vector3(32, 0, 3), Vector3(8, 3, 8), "w", Color(0.78, 0.84, 0.82), Color(0.6, 0.24, 0.2), false],
		[Vector3(-29, 0, -28), Vector3(8, 3, 8), "s", Color(0.9, 0.8, 0.62), Color(0.26, 0.42, 0.3), true],
		[Vector3(3, 0, -32), Vector3(9, 3, 7), "s", PLASTER, Color(0.55, 0.22, 0.18), true],
		[Vector3(29, 0, 32), Vector3(8, 3, 8), "w", Color(0.88, 0.78, 0.66), Color(0.26, 0.42, 0.3), true],
		[Vector3(-27, 0, 31), Vector3(9, 3, 7), "o", Color(0.8, 0.84, 0.88), Color(0.25, 0.42, 0.55), false],
	]
	for i in list.size():
		var entry: Array = list[i]
		var sides := {}
		for side: String in ["s", "o", "n", "w"]:
			var wide: float = entry[1].x if side in ["s", "n"] else entry[1].z
			sides[side] = [door] if side == entry[2] else ([[-2.2] + w, [2.2] + w] if wide > 8.5 else [[0.0] + w])
		bau.house(entry[0], entry[1], sides, { "wall": entry[3], "roof": ROOF.lightened(0.05 * (i % 3)), "along_x": entry[5], "shutters": entry[4],
				"timber": Bau.TIMBER, "floor": PLANK, "rise": 3.2 })
		bau.furnish(entry[0], Vector2(entry[1].x - 0.6, entry[1].z - 0.6), Color.from_hsv(i * 0.14, 0.5, 0.65))


static func _cover(bau: Bau) -> void:
	# Dorftanne mit Lichtern, Brunnen
	bau.pine(FIR, 11.0, Color(0.12, 0.34, 0.22))
	for i in 46:
		var k := i / 46.0
		var a := i * 2.4
		var r := lerpf(2.9, 0.5, k) * 0.9
		bau.deco(FIR + Vector3(cos(a) * r, 2.4 + k * 7.6, sin(a) * r), Vector3.ONE * 0.2, [Color(1, 0.75, 0.3), Color(1, 0.35, 0.3), Color(0.45, 0.75, 1.0)][i % 3], Bau.PLAIN, Vector3(1, 1, 0), true)
	bau.deco(FIR + Vector3(0, 11.0, 0), Vector3(0.6, 0.6, 0.12), Color(1.0, 0.85, 0.35), Bau.PLAIN, Vector3(0, 0, PI / 4.0), true)
	bau.cone(1.7, 1.6, 0.9, Vector3(-3, 0, 4.5), STONE, 8, Bau.STONE)
	bau.cone(1.35, 1.35, 0.05, Vector3(-3, 0.9, 4.5), Color(0.6, 0.78, 0.88), 8, Bau.PLAIN, false)
	bau.cone(0.3, 0.22, 2.1, Vector3(-3, 0.9, 4.5), STONE, 6, Bau.STONE)
	# Mauern
	for wall: Array in [[Vector3(-14, 0, 4), Vector3(0.6, 2.4, 7), 0.0], [Vector3(-20, 0, -8.6), Vector3(0.6, 2.4, 6), 0.0], [Vector3(12, 0, 5.4), Vector3(8, 2.2, 0.6), 0.0],
			[Vector3(8, 0, -11), Vector3(0.6, 2.4, 8), 0.0], [Vector3(27, 0, 13), Vector3(0.6, 2.4, 7), 0.0], [Vector3(-18, 0, 17), Vector3(8, 2.4, 0.6), 0.0],
			[Vector3(-8, 0, -28), Vector3(8, 2.4, 0.6), 0.0], [Vector3(20, 0, -28), Vector3(8, 2.4, 0.6), 0.0],
			# Gartenmauern bis an die Palisade: zwischen je zwei Startplätzen
			[Vector3(-38.8, 0, -25), Vector3(6.4, 2.4, 0.6), 0.0], [Vector3(-38.8, 0, 1.6), Vector3(6.4, 2.4, 0.6), 0.0], [Vector3(-38.8, 0, 26.5), Vector3(6.4, 2.4, 0.6), 0.0],
			[Vector3(38.8, 0, -23), Vector3(6.4, 2.4, 0.6), 0.0], [Vector3(38.8, 0, 3), Vector3(6.4, 2.4, 0.6), 0.0], [Vector3(38.8, 0, 26.8), Vector3(6.4, 2.4, 0.6), 0.0],
			[Vector3(-26.5, 0, -38.8), Vector3(0.6, 2.4, 6.4), 0.0], [Vector3(-3, 0, -38.8), Vector3(0.6, 2.4, 6.4), 0.0], [Vector3(26, 0, -38.8), Vector3(0.6, 2.4, 6.4), 0.0],
			[Vector3(-25.5, 0, 38.8), Vector3(0.6, 2.4, 6.4), 0.0], [Vector3(-1.5, 0, 38.8), Vector3(0.6, 2.4, 6.4), 0.0], [Vector3(24.5, 0, 38.8), Vector3(0.6, 2.4, 6.4), 0.0]]:
		bau.stone_wall(wall[0], wall[1], wall[2], STONE)
	# Schneewehen
	for spot: Array in [[Vector3(-31, 0, -9), Vector3(2.8, 1.9, 1.4)], [Vector3(-6, 0, 12), Vector3(3.0, 1.8, 1.4)], [Vector3(20, 0, -3), Vector3(2.8, 1.8, 1.3)], [Vector3(-34, 0, 22), Vector3(3.2, 2.0, 1.6)],
			[Vector3(4, 0, 27), Vector3(1.4, 1.9, 3.0)], [Vector3(-20, 0, -33), Vector3(1.5, 2.0, 3.4)], [Vector3(33, 0, -27), Vector3(3.2, 2.0, 1.5)], [Vector3(35, 0, 23), Vector3(3.4, 2.0, 1.5)], [Vector3(-34, 0, -2.6), Vector3(1.5, 2.0, 2.6)]]:
		drift(bau, spot[0], spot[1])
	# Holzstapel
	for pile: Array in [[Vector3(-19.5, 0, 26), 1.57], [Vector3(15, 0, 25.4), 0.4], [Vector3(31, 0, -18), 1.57], [Vector3(-16, 0, -24), 0.0], [Vector3(-33, 0, 14.5), 0.2], [Vector3(12, 0, -27), 1.4]]:
		bau.wood_pile(pile[0], Vector3(3.4, 1.9, 1.1), pile[1])
	# Tannen und Felsen
	for spot: Vector3 in [Vector3(-36, 0, 31), Vector3(-33, 0, -18), Vector3(-22, 0, -20), Vector3(-21.5, 0, 38), Vector3(-6, 0, 37), Vector3(4, 0, 36), Vector3(20, 0, 38), Vector3(24, 0, 24), Vector3(37, 0, 27),
			Vector3(36, 0, 10), Vector3(33, 0, -5), Vector3(37, 0, -21), Vector3(28, 0, -34), Vector3(23, 0, -38), Vector3(-9, 0, -37), Vector3(-29.5, 0, -38), Vector3(-36, 0, 4.4), Vector3(-37, 0, -24), Vector3(10, 0, 32), Vector3(-26, 0, -14)]:
		bau.pine(spot, bau.rng.randf_range(5.5, 8.0))
	for spot: Array in [[Vector3(-15, 0, 32), Vector3(2.2, 2.0, 1.8)], [Vector3(36, 0, -30), Vector3(1.8, 1.9, 2.0)], [Vector3(-28, 0, 15), Vector3(1.9, 1.8, 1.6)], [Vector3(24, 0, 5), Vector3(1.7, 1.8, 1.7)], [Vector3(20, 0, 32.5), Vector3(1.8, 1.9, 2.2)]]:
		bau.rock(spot[0], spot[1], STONE)
	sledge(bau, Vector3(8.5, 0, 9), 0.6)
	sledge(bau, Vector3(-17.4, 0, 10), -0.4)
	snowman(bau, Vector3(-20, 0, 1))
	for spot: Vector3 in [Vector3(-1.5, 0, -6.5), Vector3(12, 0, -5), Vector3(-10, 0, 1), Vector3(1, 0, 10)]:
		bau.lamp(spot, 3.2, 6.0)


static func drift(bau: Bau, at: Vector3, radius: Vector3) -> void:
	bau.blob(radius, at + Vector3(0, 0.1, 0), SNOW, Bau.PLASTER, 0.06)


static func snowman(bau: Bau, at: Vector3) -> void:
	bau.blob(Vector3(0.95, 0.85, 0.95), at + Vector3(0, 0.7, 0), SNOW, Bau.PLAIN, 0.03)
	bau.blob(Vector3(0.68, 0.62, 0.68), at + Vector3(0, 1.8, 0), SNOW, Bau.PLAIN, 0.03)
	bau.blob(Vector3(0.45, 0.43, 0.45), at + Vector3(0, 2.6, 0), SNOW, Bau.PLAIN, 0.03)
	bau.cone(0.62, 0.62, 0.06, at + Vector3(0, 2.92, 0), Color(0.12, 0.12, 0.15), 10, Bau.PLAIN, false)
	bau.cone(0.38, 0.36, 0.5, at + Vector3(0, 2.95, 0), Color(0.12, 0.12, 0.15), 10, Bau.PLAIN, false)
	bau.cone(0.52, 0.48, 0.18, at + Vector3(0, 2.18, 0), Color(0.8, 0.2, 0.2), 8, Bau.PLAIN, false)
	bau.deco(at + Vector3(0.1, 2.58, 0.6), Vector3(0.1, 0.1, 0.5), Color(1.0, 0.55, 0.15))
	for x: float in [-0.16, 0.16]:
		bau.deco(at + Vector3(x, 2.72, 0.42), Vector3(0.09, 0.09, 0.06), Color(0.08, 0.08, 0.1))
		bau.deco(at + Vector3(x * 6.0, 1.95, 0), Vector3(0.9, 0.07, 0.07), PLANK, Bau.WOOD, Vector3(0, 0, signf(x) * 0.5))


static func sledge(bau: Bau, at: Vector3, turn: float) -> void:
	var there := Transform3D(Basis(Vector3.UP, turn), at)
	bau.solid(there.translated_local(Vector3(0, 0.5, 0)), Vector3(1.3, 1.0, 2.4))
	for x: float in [-0.5, 0.5]:
		bau.show(there.translated_local(Vector3(x, 0.08, 0)), Vector3(0.08, 0.12, 2.6), PLANK.darkened(0.2), Bau.WOOD)
		for z: float in [-0.8, 0.8]:
			bau.show(there.translated_local(Vector3(x, 0.25, z)), Vector3(0.08, 0.3, 0.08), PLANK.darkened(0.2), Bau.WOOD)
	bau.show(there.translated_local(Vector3(0, 0.42, 0)), Vector3(1.2, 0.08, 2.3), PLANK, Bau.WOOD)
	for part: Array in [[Vector3(-0.2, 0.72, -0.5), Vector3(0.8, 0.52, 0.9), Color(0.65, 0.25, 0.2)], [Vector3(0.15, 0.7, 0.5), Vector3(0.9, 0.5, 0.8), Color(0.3, 0.45, 0.3)]]:
		bau.show(there.translated_local(part[0]), part[1], part[2], Bau.PLASTER)
		bau.show(there.translated_local(part[0]), part[1] * Vector3(1.03, 1.03, 0.12), Color(0.9, 0.8, 0.5))


## Palisade mit Schneehauben, dahinter eine Tannenreihe.
static func _border(bau: Bau) -> void:
	bau.solid(Transform3D(Basis.IDENTITY, Vector3(0, 1.2, 42.4)), Vector3(86, 2.4, 0.4))
	for i in 144:
		var x := -42.6 + i * 0.6
		var tall := bau.rng.randf_range(2.2, 2.6)
		var world := bau.frame * Vector3(x, 0, 42.4)
		var to := bau.poly(Bau.PLAIN, world)
		to.cone(0.3, 0.28, tall, world, PLANK.lightened(bau.rng.randf_range(0, 0.1)), 6)
		to.cone(0.32, 0.0, 0.34, world + Vector3(0, tall, 0), SNOW, 6)
	for i in 22:
		var at := Vector3(-43 + i * 4.1, 0, 46.5 + bau.rng.randf_range(0, 5.0))
		var world := bau.frame * at
		bau.poly(Bau.PLAIN, world).pine(world, bau.rng.randf_range(6.0, 11.0), Color(0.3, 0.46, 0.44))
