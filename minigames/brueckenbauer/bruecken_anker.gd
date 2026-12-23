extends RefCounted
## Was in „Brückenbauer“ ab der siebten Karte die Anker in der Schlucht trägt: Urwaldriesen und Tempelstumpf, Tropfsteine,
## Korallen, Riesenpilze, Pfähle, Kran, Zuckerstangen und Torte, Mondfels, Marmorsäulen. Alles steht in der Spur
## eines Spielers (z = 0 ist deren Mitte). Anker über der Straße hängen an etwas, das hinter der Fahrbahn steht.

const Poly := preload("res://minigames/brueckenbauer/bruecken_poly.gd")

const BEHIND := -2.55 # hinter der Fahrbahn, vor der nächsten Spur
const WIDE := 2.5 # so breit liegt der Anker quer zur Fahrbahn


## Baut den Träger des Ankers bei at. poly: beleuchtet, glow: leuchtet. false = diese Karte hat keinen eigenen.
static func build(poly: Poly, glow: Poly, land, at: Vector2, rng: RandomNumberGenerator) -> bool:
	var ground: float = land.fluid_y - 1.5
	var high := at.y > 0.0
	match land.map["id"]:
		"dschungel":
			if high:
				_giant_tree(poly, at, ground, rng)
			else:
				_temple_stump(poly, at, ground, rng)
		"magma": _dripstone(poly, glow, at, ground, land.look["rock"], rng)
		"riff": _coral(poly, at, ground, rng)
		"pilze": _mushroom(poly, glow, at, ground, rng)
		"moor": _piles(poly, glow, at, ground, rng)
		"stadt": _crane(poly, glow, at, land)
		"zucker":
			if high:
				_candy_cane(poly, at, ground)
			else:
				_cake(poly, at, ground, rng)
		"mond": _moon_rock(poly, glow, at, ground, land.look["rock"], rng)
		"tempel": _column(poly, at, ground)
		_: return false
	return true


## Querbalken, an dem die Seile bzw. Stützen sitzen.
static func _bar(poly: Poly, at: Vector2, color: Color, thick := 0.3) -> void:
	poly.block(Vector3(thick, thick, WIDE), Vector3(at.x, at.y, 0), color)


## Stück von a nach b, rund, unten r0 und oben r1 dick.
static func limb(poly: Poly, a: Vector3, b: Vector3, r0: float, r1: float, color: Color, sides := 6) -> void:
	if b.y < a.y: # Kegel stehen immer aufrecht: von unten nach oben bauen
		limb(poly, b, a, r1, r0, color, sides)
		return
	var d := b - a
	var turn := Basis(Quaternion(Vector3.UP, d.normalized())).get_euler()
	poly.cone(r0, r1, d.length(), a, color, sides, turn)


static func _giant_tree(poly: Poly, at: Vector2, ground: float, rng: RandomNumberGenerator) -> void:
	var bark := Color(0.4, 0.29, 0.19)
	var foot := Vector3(at.x, ground, BEHIND)
	var fork := Vector3(at.x, at.y - 0.9, BEHIND)
	limb(poly, foot, fork, 0.75, 0.42, bark, 8)
	for i in 4: # Brettwurzeln
		var a := TAU * i / 4.0 + 0.5
		limb(poly, foot + Vector3(cos(a) * 1.3, 0.4, sin(a) * 0.7), foot + Vector3(0, 3.2, 0), 0.3, 0.12, bark.darkened(0.1), 4)
	# Ast über die Fahrbahn: daran hängt der Anker
	limb(poly, fork, Vector3(at.x, at.y + 0.25, 1.35), 0.36, 0.2, bark, 6)
	limb(poly, fork, Vector3(at.x - 0.3, at.y + 2.0, BEHIND - 0.3), 0.36, 0.2, bark, 6)
	_bar(poly, at, bark.lightened(0.15), 0.32)
	for i in 5: # Krone hinter und über dem Ast
		var a := TAU * i / 5.0
		var r := rng.randf_range(0.85, 1.15)
		poly.rock(Vector3(r * 1.3, r * 0.75, r * 0.9), Vector3(at.x + cos(a) * 1.25, at.y + 1.75 + sin(i * 2.2) * 0.35, BEHIND + sin(a) * 0.7),
				Color(0.16, 0.44, 0.15).lerp(Color(0.34, 0.6, 0.2), rng.randf()), rng, 0.16, 7)
	for i in 4: # Lianen am Stamm
		var x := at.x + rng.randf_range(-1.7, 1.7)
		poly.block(Vector3(0.06, rng.randf_range(1.4, 3.0), 0.06), Vector3(x, at.y + 0.3, BEHIND + 0.5), Color(0.3, 0.52, 0.2))


static func _temple_stump(poly: Poly, at: Vector2, ground: float, rng: RandomNumberGenerator) -> void:
	var stone := Color(0.62, 0.6, 0.46)
	var y := at.y
	var wide := 1.6
	var step := 0
	poly.block(Vector3(1.9, 0.2, 2.6), Vector3(at.x, y - 0.1, 0), Color(0.36, 0.56, 0.24)) # Moos
	y -= 0.2
	while y > ground:
		var high := 0.75
		poly.block(Vector3(wide, high, wide + 0.9), Vector3(at.x, y - high / 2.0, 0), stone.darkened(0.12 * (step % 2)))
		if step == 1: # Maske mit Augen und Zähnen
			for s: float in [-1.0, 1.0]:
				poly.block(Vector3(0.34, 0.24, 0.1), Vector3(at.x + s * 0.42, y - 0.25, (wide + 0.9) / 2.0 + 0.03), Color(0.16, 0.15, 0.12))
			poly.block(Vector3(0.9, 0.14, 0.1), Vector3(at.x, y - 0.6, (wide + 0.9) / 2.0 + 0.03), Color(0.16, 0.15, 0.12))
		y -= high
		wide += 0.22
		step += 1
	for i in 3:
		poly.rock(Vector3(0.4, 0.18, 0.35), Vector3(at.x + rng.randf_range(-0.8, 0.8), at.y - 0.95, 1.4), Color(0.32, 0.54, 0.22), rng)


## Felsbogen hinter der Fahrbahn; vorn hängt ein Tropfstein mit glühender Spitze.
static func _dripstone(poly: Poly, glow: Poly, at: Vector2, ground: float, rock: Array, rng: RandomNumberGenerator) -> void:
	var points: Array[Vector3] = [Vector3(at.x, ground, BEHIND), Vector3(at.x + 0.2, at.y - 2.0, BEHIND - 0.1), Vector3(at.x, at.y + 0.9, BEHIND + 0.2),
			Vector3(at.x, at.y + 1.75, -0.9), Vector3(at.x, at.y + 1.75, 0.6)]
	var thick: Array[float] = [1.0, 0.62, 0.6, 0.62, 0.66]
	for i in points.size() - 1:
		limb(poly, points[i], points[i + 1], thick[i], thick[i + 1], rock[i % 2].lightened(0.08), 7)
	poly.cone(0.3, 0.75, 1.55, Vector3(at.x, at.y + 0.2, 0), rock[0].lightened(0.14), 7)
	_bar(poly, at, rock[0].lightened(0.3), 0.34)
	glow.cone(0.0, 0.16, 0.5, Vector3(at.x, at.y - 0.62, 0), Color(1.0, 0.55, 0.12), 6)
	for i in 5: # glühende Adern im Pfeiler
		var y := rng.randf_range(ground + 2.0, at.y - 2.2)
		glow.block(Vector3(0.09, rng.randf_range(0.5, 1.3), 0.06), Vector3(at.x + rng.randf_range(-0.35, 0.45), y, BEHIND + 0.72), Color(1.0, 0.45, 0.1),
				Vector3(0, 0, rng.randf_range(-0.6, 0.6)))


static func _coral(poly: Poly, at: Vector2, ground: float, rng: RandomNumberGenerator) -> void:
	var colors: Array[Color] = [Color(1.0, 0.45, 0.42), Color(1.0, 0.65, 0.3), Color(0.86, 0.42, 0.75), Color(0.98, 0.82, 0.4)]
	poly.cone(1.7, 1.15, at.y - ground, Vector3(at.x, ground, 0), Color(0.88, 0.62, 0.58), 9)
	poly.cone(1.3, 1.15, 0.24, Vector3(at.x, at.y - 0.2, 0), Color(1.0, 0.8, 0.74), 9)
	for i in 9: # Äste rundum, bleiben unter dem Anker
		var a := TAU * i / 9.0 + rng.randf_range(-0.2, 0.2)
		var base := Vector3(at.x + cos(a) * 1.35, at.y - 0.95, sin(a) * 1.45)
		var color := colors[i % 4]
		for k in 3:
			var tip := base + Vector3(cos(a + k - 1.0) * 0.45, rng.randf_range(0.45, 0.8), sin(a + k - 1.0) * 0.45)
			limb(poly, base, tip, 0.13, 0.08, color, 5)
			poly.rock(Vector3.ONE * 0.12, tip, color.lightened(0.25), rng, 0.1, 5)


static func _mushroom(poly: Poly, glow: Poly, at: Vector2, ground: float, rng: RandomNumberGenerator) -> void:
	var cap := Color(0.9, 0.26, 0.32) if at.x < 6.0 else Color(0.35, 0.5, 0.95)
	limb(poly, Vector3(at.x + 0.35, ground, 0), Vector3(at.x, at.y - 0.75, 0), 0.75, 0.46, Color(0.93, 0.88, 0.8), 8)
	poly.cone(0.5, 0.95, 0.24, Vector3(at.x, at.y - 1.45, 0), Color(0.86, 0.78, 0.74), 9)
	glow.cone(0.5, 1.72, 0.12, Vector3(at.x, at.y - 0.98, 0), Color(0.45, 0.95, 0.85), 11) # leuchtende Lamellen
	poly.cone(1.8, 1.55, 0.36, Vector3(at.x, at.y - 0.86, 0), cap, 11)
	poly.cone(1.55, 0.75, 0.42, Vector3(at.x, at.y - 0.5, 0), cap.lightened(0.08), 11)
	for i in 8:
		var a := TAU * i / 8.0 + rng.randf_range(-0.2, 0.2)
		var r := 1.62 if i % 2 == 0 else 1.2
		poly.rock(Vector3(0.24, 0.12, 0.24), Vector3(at.x + cos(a) * r, at.y - (0.6 if i % 2 == 0 else 0.26), sin(a) * r), Color(1.0, 0.96, 0.88), rng, 0.08, 6)


static func _piles(poly: Poly, glow: Poly, at: Vector2, ground: float, rng: RandomNumberGenerator) -> void:
	var wood := Color(0.42, 0.34, 0.26)
	for z: float in [-0.95, 0.0, 0.95]:
		var foot := Vector3(at.x + rng.randf_range(-0.55, 0.55), ground, z * 1.25)
		limb(poly, foot, Vector3(at.x + rng.randf_range(-0.08, 0.08), at.y - 0.1, z), 0.24, 0.2, wood.darkened(rng.randf_range(0.0, 0.2)), 6)
	poly.block(Vector3(0.12, 0.2, 2.6), Vector3(at.x + 0.25, at.y - 0.75, 0), wood.lightened(0.1), Vector3(0.18, 0, 0))
	_bar(poly, at, wood.lightened(0.12), 0.34)
	# Irrlicht-Laterne am Balkenende
	poly.block(Vector3(0.05, 0.5, 0.05), Vector3(at.x, at.y - 0.3, 1.42), Color(0.16, 0.16, 0.18))
	glow.block(Vector3(0.24, 0.3, 0.24), Vector3(at.x, at.y - 0.66, 1.42), Color(0.5, 1.0, 0.55))


## Baukran auf dem rechten Dach, sein Haken hängt über der Straßenschlucht.
static func _crane(poly: Poly, glow: Poly, at: Vector2, land) -> void:
	var yellow := Color(1.0, 0.75, 0.12)
	var x: float = land.map["cols"] * 1.5 + 3.4
	var y: float = land.map["goal"] * 0.5
	var top := at.y + 1.5
	poly.block(Vector3(1.5, 0.4, 1.3), Vector3(x, y + 0.2, BEHIND), Color(0.5, 0.5, 0.54))
	_lattice(poly, Vector3(x, y, BEHIND), Vector3(x, top + 0.5, BEHIND), yellow)
	_lattice(poly, Vector3(x + 2.6, top, BEHIND), Vector3(at.x - 0.9, top, BEHIND), yellow)
	poly.block(Vector3(1.2, 0.9, 0.9), Vector3(x + 2.3, top - 0.5, BEHIND), Color(0.45, 0.45, 0.5)) # Gegengewicht
	poly.block(Vector3(0.8, 0.8, 0.8), Vector3(x - 0.75, top - 0.65, BEHIND + 0.1), Color(0.95, 0.95, 1.0)) # Kabine
	glow.block(Vector3(0.6, 0.45, 0.05), Vector3(x - 0.75, top - 0.6, BEHIND + 0.52), Color(1.0, 0.86, 0.5))
	poly.block(Vector3(0.26, 0.26, 3.7), Vector3(at.x, top - 0.1, -0.75), yellow.darkened(0.1)) # Ausleger quer über die Fahrbahn
	for z: float in [-0.95, 0.95]:
		poly.block(Vector3(0.06, 1.4, 0.06), Vector3(at.x, at.y + 0.7, z), Color(0.2, 0.2, 0.24))
	_bar(poly, at, Color(0.95, 0.3, 0.2), 0.34)
	glow.block(Vector3(0.2, 0.2, 0.2), Vector3(at.x - 0.9, top + 0.4, BEHIND), Color(1.0, 0.2, 0.15))


static func _lattice(poly: Poly, a: Vector3, b: Vector3, color: Color) -> void:
	var d := (b - a).normalized()
	var side := d.cross(Vector3.BACK).normalized() * 0.26
	for s: float in [-1.0, 1.0]:
		limb(poly, a + side * s, b + side * s, 0.07, 0.07, color, 4)
	var count := maxi(1, roundi(a.distance_to(b) / 0.7))
	for i in count:
		var s := 1.0 if i % 2 == 0 else -1.0
		limb(poly, a.lerp(b, float(i) / count) + side * s, a.lerp(b, float(i + 1) / count) - side * s, 0.045, 0.045, color.darkened(0.12), 4)


static func _candy_cane(poly: Poly, at: Vector2, ground: float) -> void:
	var points: Array[Vector3] = []
	var y := ground
	while y < at.y + 0.6:
		points.append(Vector3(at.x, y, BEHIND))
		y += 0.8
	for i in 7: # Bogen nach vorn über die Fahrbahn
		var a := PI * i / 6.0
		points.append(Vector3(at.x, at.y + 0.7 + sin(a) * 1.35, BEHIND / 2.0 + cos(a) * BEHIND / 2.0))
	points.append(Vector3(at.x, at.y + 0.05, 0))
	for i in points.size() - 1:
		limb(poly, points[i], points[i + 1], 0.34, 0.34, Color(0.95, 0.2, 0.26) if i % 2 == 0 else Color(1.0, 0.97, 0.95), 8)
	_bar(poly, at, Color(1.0, 0.86, 0.5), 0.34)


static func _cake(poly: Poly, at: Vector2, ground: float, rng: RandomNumberGenerator) -> void:
	var y := at.y
	var wide := 1.1
	var step := 0
	while y > ground:
		poly.cone(wide + 0.08, wide, 0.28, Vector3(at.x, y - 0.28, 0), Color(1.0, 0.94, 0.9), 12)
		for i in 9: # Sahnetropfen
			var a := TAU * i / 9.0
			poly.rock(Vector3(0.13, 0.24, 0.13), Vector3(at.x + cos(a) * wide, y - 0.32, sin(a) * wide), Color(1.0, 0.94, 0.9), rng, 0.05, 5)
		poly.cone(wide, wide, 0.75, Vector3(at.x, y - 1.0, 0), [Color(0.98, 0.6, 0.72), Color(0.6, 0.36, 0.22), Color(0.98, 0.86, 0.5)][step % 3], 12)
		y -= 1.0
		wide += 0.3
		step += 1
	for i in 5: # Kirschen am Rand
		var a := TAU * i / 5.0
		poly.rock(Vector3.ONE * 0.17, Vector3(at.x + cos(a) * 0.85, at.y + 0.05, sin(a) * 0.95), Color(0.9, 0.1, 0.18), rng, 0.05, 6)


## Zentralberg des Kraters mit Messgerät und Blinklicht.
static func _moon_rock(poly: Poly, glow: Poly, at: Vector2, ground: float, rock: Array, rng: RandomNumberGenerator) -> void:
	var height := at.y - ground
	poly.cone(3.2, 1.5, height * 0.62, Vector3(at.x, ground, 0), rock[1], 9)
	poly.cone(1.5, 1.05, height * 0.38, Vector3(at.x, ground + height * 0.62, 0), rock[0], 8)
	for i in 5:
		var a := TAU * i / 5.0
		poly.rock(Vector3.ONE * rng.randf_range(0.4, 0.8), Vector3(at.x + cos(a) * 2.2, ground + 1.7, sin(a) * 1.7), rock[i % 2].lightened(0.05), rng, 0.2, 6)
	poly.cone(1.1, 1.05, 0.14, Vector3(at.x, at.y - 0.12, 0), Color(0.9, 0.7, 0.25), 8)
	poly.block(Vector3(0.05, 0.5, 0.05), Vector3(at.x, at.y - 0.25, 1.25), Color(0.8, 0.8, 0.85))
	glow.block(Vector3(0.16, 0.16, 0.16), Vector3(at.x, at.y + 0.02, 1.25), Color(1.0, 0.3, 0.2))


## Marmorsäule mit Rillen, Trommeln, Fuß und Kapitell; der Anker liegt oben auf.
static func _column(poly: Poly, at: Vector2, ground: float) -> void:
	var marble := Color(0.97, 0.95, 0.9)
	poly.block(Vector3(2.0, 0.3, 2.5), Vector3(at.x, at.y - 0.15, 0), marble)
	poly.cone(0.72, 0.98, 0.42, Vector3(at.x, at.y - 0.72, 0), marble.darkened(0.06), 12)
	var y := at.y - 0.72
	var drum := 0
	while y > ground:
		var high := 1.15
		poly.cone(0.75, 0.73, high - 0.05, Vector3(at.x, y - high + 0.05, 0), marble.darkened(0.03 * (drum % 2)), 12)
		poly.cone(0.66, 0.66, 0.06, Vector3(at.x, y - high, 0), marble.darkened(0.3), 12)
		for i in 12: # Rillen
			var a := TAU * (i + 0.5) / 12.0
			poly.block(Vector3(0.07, high - 0.12, 0.07), Vector3(at.x + cos(a) * 0.72, y - high / 2.0, sin(a) * 0.72), marble.darkened(0.22), Vector3(0, -a, 0))
		y -= high
		drum += 1
