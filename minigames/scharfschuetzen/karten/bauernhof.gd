extends RefCounted
## Karte „Bauernhof“: Sommertag, zwei gespiegelte Hälften mit denselben Mauern, Hecken und Höfen. Das Windrad mit
## Plattform steht im Osten, die Scheune mit Heuboden im Westen; dazwischen verdecken Maisfelder die Sicht.

const Bau := preload("res://minigames/scharfschuetzen/sniper_bau.gd")

const GRASS := Color(0.4, 0.56, 0.27)
const EARTH := Color(0.58, 0.45, 0.3)
const STONE := Color(0.62, 0.58, 0.51)
const HAY := Color(0.88, 0.74, 0.36)
const BARN := Color(0.62, 0.17, 0.13)
const WHITE := Color(0.95, 0.93, 0.87)
const PLANK := Color(0.55, 0.4, 0.26)
const PUMP := Vector3(29.9, 0, 8)
const CORN := Rect2(21.5, -21.5, 13.0, 10.0)

const SPAWNS: Array[Vector3] = [
	Vector3(-34, 0, 37), Vector3(34, 0, -37), Vector3(-14, 0, 38), Vector3(14, 0, -38), Vector3(12, 0, 39), Vector3(-12, 0, -39),
	Vector3(36, 0, 38), Vector3(-36, 0, -38), Vector3(-39, 0, 14), Vector3(39, 0, -14), Vector3(39, 0, 15), Vector3(-39, 0, -15),
]


static func build(bau: Bau) -> void:
	bau.ground(GRASS, Bau.GRASS, 42.0)
	_paths(bau)
	_well(bau)
	_windpump(bau)
	_barn(bau, Vector3(-29, 0, -8))
	for i in 2:
		bau.frame = Transform3D(Basis(Vector3.UP, PI * i), Vector3.ZERO)
		_half(bau, i == 1)
		_border(bau)
		bau.frame = bau.frame * Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3.ZERO)
		_border(bau)
	bau.frame = Transform3D.IDENTITY


static func _paths(bau: Bau) -> void:
	bau.patch(Vector3.ZERO, Vector2(8.5, 8.5), EARTH, Bau.DIRT, 0.03)
	for turn: float in [0.0, PI]:
		bau.frame = Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO)
		bau.road([Vector3(6, 0, 3), Vector3(16, 0, 3.6), Vector3(26, 0, -2), Vector3(29.9, 0, -4)], 3.0, EARTH)
		bau.road([Vector3(-5, 0, 6), Vector3(-7.2, 0, 14), Vector3(-19, 0, 17), Vector3(-24, 0, 21)], 2.6, EARTH, Bau.DIRT, 0.022)
		bau.road([Vector3(4, 0, 7), Vector3(5, 0, 20), Vector3(6, 0, 31), Vector3(17, 0, 31)], 2.6, EARTH, Bau.DIRT, 0.018)
		bau.patch(Vector3(12, 0, 28), Vector2(4.2, 3.0), EARTH.darkened(0.12), Bau.DIRT, 0.034)
	bau.frame = Transform3D.IDENTITY


static func _half(bau: Bau, west: bool) -> void:
	# Trockenmauern
	bau.stone_wall(Vector3(-12.5, 0, 14), Vector3(7, 2.5, 0.6), 0.0, STONE)
	bau.stone_wall(Vector3(-2.0, 0, 14), Vector3(6, 2.5, 0.6), 0.0, STONE)
	bau.stone_wall(Vector3(18, 0, 0), Vector3(0.6, 2.5, 6), 0.0, STONE)
	bau.stone_wall(Vector3(0, 0, 9.5), Vector3(4, 2.1, 0.5), 0.0, STONE)
	# Hecken
	for hedge: Array in [[Vector3(9, 0, 18), Vector3(1.2, 2.6, 7)], [Vector3(-7, 0, 31), Vector3(9, 2.6, 1.2)], [Vector3(38, 0, 30), Vector3(1.2, 2.6, 7)],
			[Vector3(20, 0, 12), Vector3(6, 2.6, 1.2)], [Vector3(-1, 0, 38.6), Vector3(1.2, 2.6, 5.6)], [Vector3(24, 0, 38), Vector3(1.2, 2.6, 5)],
			[Vector3(39.2, 0, 2.2), Vector3(5, 2.6, 1.2)], [Vector3(38.8, 0, 25.4), Vector3(5.6, 2.6, 1.2)]]:
		bau.hedge(hedge[0], hedge[1])
	# Kisten und Strohballen
	bau.crate(Vector3(2, 0, 24))
	bau.crate(Vector3(3.7, 0, 24.2), 1.6, 0.3)
	bau.crate(Vector3(2.4, 1.6, 24.1), 1.5, 0.15)
	bau.crate(Vector3(-34, 0, 5.8))
	bau.crate(Vector3(-34, 0, 7.5), 1.6, 0.2)
	bau.crate(Vector3(-34, 1.6, 6.6), 1.5)
	bale_stack(bau, Vector3(14.6, 0, 6.2), 0.15)
	bale_stack(bau, Vector3(-27, 0, 4.2), 0.1)
	bale_stack(bau, Vector3(10.2, 0, 34.6), 0.1)
	bale_stack(bau, Vector3(34.6, 0, 16.4), 1.2)
	for bale: Array in [[Vector3(31, 0, 25.4), 0.2], [Vector3(32.8, 0, 26.2), -0.5], [Vector3(26, 0, 23), 1.1], [Vector3(-20, 0, 33), 0.8], [Vector3(3.5, 0, 29.5), 0.4]]:
		round_bale(bau, bale[0], bale[1])
	# Felsen und Bäume
	bau.rock(Vector3(-16, 0, 5), Vector3(2.7, 2.1, 2.0))
	bau.rock(Vector3(36, 0, 21), Vector3(1.8, 1.8, 3.0))
	bau.rock(Vector3(-37, 0, 29), Vector3(2.3, 2.1, 2.2))
	bau.rock(Vector3(-9.6, 0, 1), Vector3(1.8, 1.7, 1.5))
	for spot: Vector3 in [Vector3(-6, 0, 21), Vector3(25, 0, 18), Vector3(-31, 0, 20), Vector3(12, 0, 34), Vector3(-14, 0, 27), Vector3(37, 0, 11)]:
		bau.tree(spot, bau.rng.randf_range(5.2, 6.4), Color(0.36, 0.58, 0.24).lerp(Color(0.5, 0.6, 0.2), bau.rng.randf()))
	# Heuwagen, Futterwagen, Silos, Traktor
	hay_wagon(bau, Vector3(-16, 0, 20), 0.2)
	hay_wagon(bau, Vector3(36, 0, -3), PI / 2.0)
	for z: float in [34.4, 38.4]:
		bau.cone(1.9, 1.9, 7.0, Vector3(-25.5, 0, z), Color(0.72, 0.74, 0.76), 12)
		bau.cone(2.0, 0.3, 1.5, Vector3(-25.5, 7.0, z), Color(0.5, 0.52, 0.56), 12)
		for y: float in [1.4, 2.8, 4.2, 5.6]:
			bau.cone(1.95, 1.95, 0.1, Vector3(-25.5, y, z), Color(0.55, 0.57, 0.6), 12, Bau.PLAIN, false)
	tractor(bau, Vector3(12, 0, 28), 0.4, Color(0.2, 0.45, 0.22) if west else Color(0.75, 0.2, 0.14))
	# Schuppen, Fässer
	bau.block(Vector3(-9, 0, 8), Vector3(4, 2.4, 3), PLANK.darkened(0.1), Bau.WOOD)
	bau.roof(Vector3(-9, 2.4, 8), Vector2(4, 3), 1.1, Color(0.5, 0.3, 0.24), PLANK, true, Bau.WOOD, 0.3)
	bau.deco(Vector3(-9, 1.0, 9.52), Vector3(1.0, 2.0, 0.08), PLANK.darkened(0.35), Bau.WOOD)
	for spot: Vector3 in [Vector3(6, 0, 10), Vector3(6.9, 0, 10.4), Vector3(6.4, 0, 11.3), Vector3(6.5, 1.2, 10.6)]:
		bau.barrel(spot)
	for spot: Vector3 in [Vector3(5, 0, 5), Vector3(-5, 0, 5)]: # Torpfeiler am Hofplatz
		bau.block(spot, Vector3(1.1, 3.4, 1.1), Color(0.6, 0.36, 0.28), Bau.STONE)
		bau.deco(spot + Vector3(0, 3.5, 0), Vector3(1.4, 0.24, 1.4), STONE, Bau.STONE)
	# Höfe
	var red := Color(0.7, 0.29, 0.2)
	var slate := Color(0.4, 0.38, 0.42)
	var window := [1.5, 1.1, 2.1]
	var pair := [[-2.3] + window, [2.3] + window]
	bau.house(Vector3(-24, 0, 26), Vector3(9, 3, 8), { "n": [[0.0, 1.6, 0.0, 2.3]], "s": pair, "o": [[0.0] + window], "w": [[0.0] + window] },
			{ "wall": Color(0.93, 0.88, 0.76), "roof": red, "along_x": true, "shutters": Color(0.24, 0.42, 0.3), "timber": Bau.TIMBER, "floor": PLANK })
	bau.furnish(Vector3(-24, 0, 26), Vector2(8.4, 7.4))
	bau.house(Vector3(22, 0, 30), Vector3(8, 3, 8), { "w": [[0.0, 1.6, 0.0, 2.3]], "s": [[0.0] + window], "o": [[0.0] + window], "n": [[0.0] + window] },
			{ "wall": Color(0.68, 0.38, 0.3), "kind": Bau.STONE, "roof": slate, "shutters": WHITE, "floor": PLANK })
	bau.furnish(Vector3(22, 0, 30), Vector2(7.4, 7.4), Color(0.25, 0.4, 0.65))
	bau.house(Vector3(4, 0, 36), Vector3(6, 3, 5), { "n": [[0.0, 1.5, 0.0, 2.3]], "s": [[0.0] + window], "o": [[0.0] + window], "w": [[0.0] + window] },
			{ "wall": Color(0.86, 0.78, 0.6), "roof": red.darkened(0.15), "shutters": Color(0.35, 0.5, 0.65), "floor": PLANK, "chimney": false })
	bau.crate(Vector3(5.6, 0, 37.2), 1.1, 0.2)
	corn_field(bau, CORN)
	_pond(bau, Vector3(18, 0, 20), Vector2(5, 4))
	# Blumen und Grasbüschel (nur Optik)
	for i in 70:
		var at := Vector3(bau.rng.randf_range(-41, 41), 0, bau.rng.randf_range(0, 41))
		var world := bau.frame * at
		if not bau.is_open(world):
			continue
		var to := bau.poly(Bau.PLAIN, world)
		if i % 3 == 0:
			to.cone(0.02, 0.02, 0.3, world, Color(0.35, 0.55, 0.25), 3)
			to.cone(0.03, 0.12, 0.08, world + Vector3(0, 0.28, 0), [Color(0.95, 0.35, 0.3), Color(1, 0.9, 0.4), WHITE][bau.rng.randi() % 3], 5)
		else:
			for k in 4:
				to.cone(0.04, 0.0, bau.rng.randf_range(0.25, 0.45), world, Color(0.42, 0.62, 0.26), 3, Vector3(cos(k * 1.7) * 0.4, 0, sin(k * 1.7) * 0.4))


## Bretterzaun an einer Seite, dahinter Büsche.
static func _border(bau: Bau) -> void:
	bau.solid(Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 42.3)), Vector3(86, 2.2, 0.3))
	for i in 5:
		bau.deco(Vector3(0, 0.25 + i * 0.44, 42.3), Vector3(86, 0.4, 0.1), PLANK.lightened(0.05 * (i % 2)), Bau.WOOD)
	for i in 30:
		bau.deco(Vector3(-42 + i * 2.9, 1.2, 42.18), Vector3(0.2, 2.5, 0.2), PLANK.darkened(0.25), Bau.WOOD)
		var world := bau.frame * Vector3(-42 + i * 2.9 + bau.rng.randf_range(-1, 1), 0, 44.0 + bau.rng.randf_range(0, 1.5))
		bau.poly(Bau.PLAIN, world).bush(world, bau.rng.randf_range(1.2, 2.2), Color(0.28, 0.5, 0.22).lightened(bau.rng.randf_range(0, 0.1)))


static func _well(bau: Bau) -> void:
	bau.cone(2.0, 1.9, 1.0, Vector3.ZERO, STONE, 10, Bau.STONE)
	bau.cone(1.5, 1.5, 0.04, Vector3(0, 1.0, 0), Color(0.12, 0.25, 0.34), 10, Bau.PLAIN, false)
	for x: float in [-1.55, 1.55]:
		bau.block(Vector3(x, 0.9, 0), Vector3(0.28, 2.0, 0.28), PLANK.darkened(0.2), Bau.WOOD)
	bau.roof(Vector3(0, 2.9, 0), Vector2(3.8, 2.4), 1.0, Color(0.7, 0.29, 0.2), PLANK, true, Bau.WOOD, 0.3)
	bau.roller(Transform3D(Basis.IDENTITY, Vector3(0, 2.3, 0)), 0.18, 3.0, PLANK, 8, Bau.PLAIN, false)
	bau.deco(Vector3(0.3, 1.75, 0), Vector3(0.03, 1.1, 0.03), Color(0.8, 0.75, 0.6))
	bau.barrel(Vector3(0.3, 1.02, 0), PLANK, 0.4)


## Windrad: Gerüst mit Plattform auf 3,65 m, oben dreht sich das Rad (Kulisse).
static func _windpump(bau: Bau) -> void:
	var at := PUMP
	for x: float in [-1.9, 1.9]:
		for z: float in [-1.9, 1.9]:
			bau.block(at + Vector3(x, 0, z), Vector3(0.36, 3.4, 0.36), PLANK.darkened(0.15), Bau.WOOD)
			# Streben laufen oben zusammen
			var foot := at + Vector3(x, 3.6, z)
			var head := at + Vector3(x * 0.18, 10.6, z * 0.18)
			bau.show(Transform3D(Basis.looking_at(head - foot, Vector3.RIGHT), (foot + head) / 2.0), Vector3(0.18, 0.18, foot.distance_to(head)), PLANK.darkened(0.1), Bau.WOOD)
	for k: Array in [[6.0, 1.32], [8.0, 0.84]]:
		for i in 4:
			var side := Basis(Vector3.UP, i * PI / 2.0) * Vector3(0, 0, k[1])
			bau.deco(at + Vector3(0, k[0], 0) + side, Vector3(k[1] * 2.1, 0.12, 0.12), PLANK.darkened(0.2), Bau.WOOD, Vector3(0, i * PI / 2.0, 0))
	bau.block(at + Vector3(0, 3.4, 0), Vector3(4.4, 0.25, 4.4), PLANK, Bau.WOOD)
	bau.rail(at + Vector3(-2.1, 3.65, 2.1), at + Vector3(2.1, 3.65, 2.1), PLANK)
	bau.rail(at + Vector3(-2.1, 3.65, -2.1), at + Vector3(-2.1, 3.65, 2.1), PLANK)
	bau.rail(at + Vector3(2.1, 3.65, -2.1), at + Vector3(2.1, 3.65, 2.1), PLANK)
	bau.rail(at + Vector3(-2.1, 3.65, -2.1), at + Vector3(-0.95, 3.65, -2.1), PLANK)
	bau.rail(at + Vector3(0.95, 3.65, -2.1), at + Vector3(2.1, 3.65, -2.1), PLANK)
	bau.stairs(at + Vector3(0, 0, -9.0), at + Vector3(0, 3.65, -2.2), 1.7, PLANK, Bau.WOOD, [at + Vector3(0, 0, -10.0)], [at + Vector3(0, 3.65, -0.2)])
	bau.crate(at + Vector3(1.4, 3.65, 1.4), 0.9, 0.2)
	bau.cone(1.1, 1.2, 1.1, at + Vector3(0, 0, 0.6), Color(0.5, 0.53, 0.56), 10)


## Scheune: Tore im Süden und Osten, Heuboden über der Nordhälfte mit Luken nach Norden, Osten und Westen.
static func _barn(bau: Bau, at: Vector3) -> void:
	var size := Vector3(11, 5.4, 13)
	bau.house(at, size, { "s": [[0.0, 3.6, 0.0, 3.4]], "o": [[-3.4, 1.8, 0.0, 2.6], [3.0, 1.8, 3.9, 5.1]], "n": [[0.0, 2.0, 3.9, 5.1]], "w": [[-3.0, 1.8, 3.9, 5.1]] },
			{ "wall": BARN, "kind": Bau.WOOD, "trim": WHITE, "roof": Color(0.4, 0.3, 0.27), "gable": BARN, "rise": 3.4, "ceiling": false, "chimney": false })
	for side: float in [-1.0, 1.0]: # offene Torflügel mit weißem Kreuz
		var leaf := at + Vector3(side * 2.8, 1.65, 6.62)
		bau.deco(leaf, Vector3(1.8, 3.3, 0.1), BARN.darkened(0.12), Bau.WOOD)
		for turn: float in [-1.07, 1.07]:
			bau.show(Transform3D(Basis(Vector3.BACK, turn), leaf + Vector3(0, 0, 0.07)), Vector3(3.5, 0.16, 0.05), WHITE, Bau.WOOD)
		bau.deco(at + Vector3(side * 5.5, 2.7, 6.62), Vector3(0.22, 5.4, 0.1), WHITE, Bau.WOOD)
	bau.deco(at + Vector3(0, 6.9, 6.62), Vector3(1.4, 1.4, 0.1), WHITE, Bau.WOOD)
	bau.deco(at + Vector3(0, 6.9, 6.66), Vector3(1.1, 1.1, 0.1), Color(0.2, 0.12, 0.1), Bau.WOOD)
	bau.deco(at + Vector3(0, 0.02, 0), Vector3(10.6, 0.06, 12.6), EARTH.lightened(0.12), Bau.DIRT)
	# Heuboden
	bau.block(at + Vector3(0, 2.9, -3.2), Vector3(10.7, 0.2, 6.3), PLANK, Bau.WOOD)
	bau.rail(at + Vector3(-3.5, 3.1, -0.15), at + Vector3(5.2, 3.1, -0.15), PLANK)
	for x: float in [-1.2, 5.0]:
		bau.block(at + Vector3(x, 0, -0.3), Vector3(0.3, 2.9, 0.3), PLANK.darkened(0.2), Bau.WOOD)
	bau.stairs(at + Vector3(-4.5, 0, 4.7), at + Vector3(-4.5, 3.1, 0.0), 1.5, PLANK, Bau.WOOD, [at + Vector3(-4.5, 0, 5.6)], [at + Vector3(-4.4, 3.1, -1.2), at + Vector3(0, 3.1, -3.2)])
	for bale: Array in [[Vector3(3.8, 3.1, -2.0), 0.1], [Vector3(-2.6, 3.1, -5.4), 0.0], [Vector3(3.9, 0, -5.2), 0.0], [Vector3(3.9, 1.0, -5.2), 0.1], [Vector3(2.0, 0, -5.4), -0.1], [Vector3(-4.4, 0, -5.7), 0.0]]:
		square_bale(bau, at + bale[0], bale[1])
	bau.patch(at + Vector3(0.5, 0, -3.0), Vector2(2.6, 2.0), HAY, Bau.DIRT, 0.07)
	bau.patch(at + Vector3(1.5, 3.1, -3.4), Vector2(2.2, 1.6), HAY, Bau.DIRT, 0.03)


static func square_bale(bau: Bau, at: Vector3, turn := 0.0) -> void:
	bau.block(at, Vector3(1.8, 1.0, 1.2), HAY, Bau.DIRT, turn)
	for x: float in [-0.5, 0.5]:
		bau.show(Transform3D(Basis(Vector3.UP, turn), at + Vector3(0, 0.5, 0)).translated_local(Vector3(x, 0, 0)), Vector3(0.05, 1.03, 1.23), Color(0.55, 0.32, 0.2))


static func bale_stack(bau: Bau, at: Vector3, turn: float) -> void:
	for part: Array in [[Vector3(-0.95, 0, 0), 0.0], [Vector3(0.95, 0, 0.1), 0.06], [Vector3(0, 1.0, 0.05), -0.05]]:
		square_bale(bau, at + Basis(Vector3.UP, turn) * part[0], turn + part[1])


static func round_bale(bau: Bau, at: Vector3, turn: float) -> void:
	bau.roller(Transform3D(Basis(Vector3.UP, turn), at + Vector3(0, 0.82, 0)), 0.85, 1.4, HAY, 12)
	for x: float in [-0.42, 0.42]:
		bau.roller(Transform3D(Basis(Vector3.UP, turn), at + Vector3(0, 0.82, 0)).translated_local(Vector3(x, 0, 0)), 0.865, 0.06, HAY.darkened(0.25), 12, Bau.PLAIN, false)


static func hay_wagon(bau: Bau, at: Vector3, turn: float) -> void:
	var there := Transform3D(Basis(Vector3.UP, turn), at)
	bau.block(at + Vector3(0, 0.75, 0), Vector3(6, 0.2, 2.3), PLANK, Bau.WOOD, turn)
	bau.block(at + Vector3(0, 0.95, 0), Vector3(5.5, 1.4, 2.2), HAY, Bau.DIRT, turn)
	for i in 14:
		var world := bau.frame * there * Vector3(bau.rng.randf_range(-2.5, 2.5), 2.35, bau.rng.randf_range(-0.8, 0.8))
		bau.poly(Bau.PLAIN, world).rock(Vector3(0.7, 0.3, 0.5), world, HAY.lightened(bau.rng.randf_range(0, 0.12)), 0.2, 6)
	for x: float in [-2.9, 2.9]:
		for z: float in [-1.0, 0.0, 1.0]:
			bau.show(there.translated_local(Vector3(x, 1.5, z)), Vector3(0.12, 1.5, 0.12), PLANK.darkened(0.2), Bau.WOOD)
	for x: float in [-1.9, 1.9]:
		for z: float in [-1.0, 1.0]:
			var wheel := there * Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(x, 0.5, z))
			bau.roller(wheel, 0.5, 0.24, Color(0.16, 0.15, 0.16), 10)
			bau.roller(wheel, 0.2, 0.28, Color(0.8, 0.65, 0.2), 8, Bau.PLAIN, false)


static func tractor(bau: Bau, at: Vector3, turn: float, color: Color) -> void:
	var there := Transform3D(Basis(Vector3.UP, turn), at)
	var part := func(center: Vector3, size: Vector3, tint: Color, is_solid := true) -> void:
		bau.show(there.translated_local(center), size, tint)
		if is_solid:
			bau.solid(there.translated_local(center), size)
	part.call(Vector3(-0.9, 1.15, 0), Vector3(2.4, 0.9, 1.0), color)
	part.call(Vector3(-2.13, 1.1, 0), Vector3(0.08, 0.7, 0.8), Color(0.2, 0.2, 0.22), false)
	part.call(Vector3(0.2, 0.7, 0), Vector3(3.8, 0.4, 0.8), Color(0.22, 0.22, 0.25))
	part.call(Vector3(1.1, 1.2, 0), Vector3(1.5, 0.6, 1.3), color.darkened(0.1))
	part.call(Vector3(1.1, 2.55, 0), Vector3(1.7, 0.12, 1.5), color)
	for x: float in [0.4, 1.8]:
		for z: float in [-0.62, 0.62]:
			part.call(Vector3(x, 2.0, z), Vector3(0.09, 1.1, 0.09), Color(0.2, 0.2, 0.22), false)
	part.call(Vector3(-1.4, 2.0, 0.25), Vector3(0.12, 0.9, 0.12), Color(0.2, 0.2, 0.22), false)
	for z: float in [-0.25, 0.25]:
		part.call(Vector3(-2.16, 1.45, z), Vector3(0.1, 0.18, 0.18), Color(1.0, 0.95, 0.75), false)
	for wheel: Array in [[1.2, 0.82, 0.88], [-1.5, 0.52, 0.7]]:
		for z: float in [-1.0, 1.0]:
			var lie := there * Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(wheel[0], wheel[1], z * wheel[2]))
			bau.roller(lie, wheel[1], 0.42, Color(0.14, 0.14, 0.15), 14)
			bau.roller(lie, wheel[1] * 0.5, 0.46, Color(0.9, 0.75, 0.2), 10, Bau.PLAIN, false)


## Mais: Man kann hindurchlaufen und hindurchschießen, aber nicht hindurchsehen.
static func corn_field(bau: Bau, area: Rect2) -> void:
	var middle := area.get_center()
	bau.patch(Vector3(middle.x, 0, middle.y), area.size * 0.54, EARTH, Bau.DIRT, 0.04, 0.04)
	bau.veil(Vector3(middle.x, 1.15, middle.y), Vector3(area.size.x, 2.3, area.size.y))
	var rows := int(area.size.y / 0.62)
	var count := int(area.size.x / 0.46)
	for r in rows:
		for i in count:
			var at := Vector3(area.position.x + (i + bau.rng.randf_range(0.2, 0.8)) * 0.46, 0, area.position.y + (r + 0.5) * 0.62 + bau.rng.randf_range(-0.1, 0.1))
			var world := bau.frame * at
			var to := bau.poly(Bau.PLAIN, world)
			var tall := bau.rng.randf_range(2.0, 2.6)
			var green := Color(0.33, 0.55, 0.19).lerp(Color(0.62, 0.66, 0.25), bau.rng.randf() * 0.6)
			to.cone(0.035, 0.02, tall, world, green.darkened(0.1), 3)
			var turn := bau.rng.randf() * TAU
			for k in 6:
				var a := turn + k * 2.4
				var way := Vector3(cos(a), 0, sin(a))
				var side := Vector3(-way.z, 0, way.x) * 0.075
				var foot := world + Vector3(0, 0.25 + k * tall * 0.13, 0)
				var knee := foot + way * 0.34 + Vector3(0, 0.34, 0)
				var tip := foot + way * 0.72 + Vector3(0, 0.12, 0)
				var tint := green.lightened(k * 0.025)
				to.quad(foot - side * 0.4, foot + side * 0.4, knee + side, knee - side, tint)
				to.quad(foot - side * 0.4, knee - side, knee + side, foot + side * 0.4, tint)
				to.tri(knee - side, knee + side, tip, tint)
				to.tri(knee + side, knee - side, tip, tint)
			if i % 2 == 0:
				to.cone(0.06, 0.03, 0.28, world + Vector3(cos(turn) * 0.07, tall * 0.55, sin(turn) * 0.07), Color(0.95, 0.78, 0.25), 5)
			to.cone(0.05, 0.0, 0.3, world + Vector3(0, tall - 0.05, 0), Color(0.85, 0.72, 0.4), 4)


static func _pond(bau: Bau, at: Vector3, radii: Vector2) -> void:
	bau.patch(at, radii + Vector2(1.2, 1.2), Color(0.7, 0.62, 0.42), Bau.DIRT, 0.03)
	bau.water(at + Vector3(0, 0.09, 0), radii, Color(0.14, 0.36, 0.5), Color(0.26, 0.54, 0.66))
	for i in 26:
		var a := bau.rng.randf_range(-0.9, 1.4)
		var world := bau.frame * (at + Vector3(cos(a) * radii.x, 0, sin(a) * radii.y) * bau.rng.randf_range(0.85, 1.08))
		var tall := bau.rng.randf_range(0.8, 1.5)
		bau.poly(Bau.PLAIN, world).cone(0.03, 0.02, tall, world, Color(0.42, 0.58, 0.25), 3, Vector3(bau.rng.randf_range(-0.15, 0.15), 0, bau.rng.randf_range(-0.15, 0.15)))
		if i % 2 == 0:
			bau.poly(Bau.PLAIN, world).cone(0.055, 0.055, 0.24, world + Vector3(0, tall - 0.1, 0), Color(0.4, 0.26, 0.16), 5)
	bau.rock(at + Vector3(-radii.x - 0.6, 0, -1.2), Vector3(0.9, 0.7, 0.8))
	bau.rock(at + Vector3(radii.x * 0.3, 0, -radii.y - 0.8), Vector3(0.9, 0.7, 0.8))
	for i in 3: # Enten
		var duck := bau.frame * (at + Vector3(-1.5 + i * 1.3, 0.12, -0.8 + (i % 2) * 1.5))
		var to := bau.poly(Bau.PLAIN, duck)
		to.rock(Vector3(0.2, 0.15, 0.3), duck, WHITE, 0.0, 6)
		to.rock(Vector3(0.11, 0.11, 0.11), duck + Vector3(0, 0.24, -0.24), WHITE, 0.0, 6)
		to.block(Vector3(0.08, 0.04, 0.12), duck + Vector3(0, 0.22, -0.38), Color(1, 0.6, 0.15))
