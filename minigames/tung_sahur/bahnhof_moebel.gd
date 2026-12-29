extends RefCounted
## Einrichtung des Nachtbahnhofs: Säulen, Bänke, Automaten, Kiosk, Gepäckwagen, Aufzüge, Mülleimer. Jedes Stück füllt genau
## die Kollision aus tung_map.gd; was darüber hinausragt (Markise, Kapitelle), liegt über den Köpfen. Nur Optik.

const Map := preload("res://minigames/tung_sahur/tung_map.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")

const IRON := Color(0.16, 0.27, 0.32)
const IRON_LIGHT := Color(0.26, 0.41, 0.45)
const BRASS := Color(0.85, 0.62, 0.27)
const WOOD := Color(0.56, 0.36, 0.22)
const CREAM := Color(0.86, 0.8, 0.66)
const WINE := Color(0.55, 0.14, 0.17)
const WARM := Color(1.0, 0.74, 0.4)
const COOL := Color(0.62, 0.86, 0.95)
const MACHINE_COLORS: Array[Color] = [Color(0.2, 0.38, 0.62), Color(0.66, 0.2, 0.2), Color(0.18, 0.5, 0.36), Color(0.78, 0.5, 0.16), Color(0.42, 0.28, 0.58)]
const CASES: Array[Color] = [Color(0.5, 0.25, 0.16), Color(0.22, 0.36, 0.42), Color(0.68, 0.48, 0.22), Color(0.4, 0.18, 0.28)]


static func build(poly: LowPoly) -> void:
	for at in Map.columns():
		column(poly, at)
	canopy(poly)
	for b in Map.BENCHES:
		bench(poly, Transform3D(Basis(Vector3.UP, b[2]), Vector3(b[0], 0.0, b[1])))
	for i in Map.MACHINES.size():
		var at := Map.MACHINES[i]
		machine(poly, Transform3D(Basis(Vector3.UP, PI if at.y > 0.0 else 0.0), Vector3(at.x, 0.0, at.y)), MACHINE_COLORS[i])
	for at in Map.BINS:
		bin(poly, Vector3(at.x, 0.0, at.y))
	for i in Map.CARTS.size():
		cart(poly, Vector3(Map.CARTS[i].x, 0.0, Map.CARTS[i].y), i)
	for at in Map.LIFTS:
		lift(poly, Transform3D(Basis(Vector3.UP, PI if at.y > 0.0 else 0.0), Vector3(at.x, 0.0, at.y)))
	kiosk(poly, Vector3(Map.KIOSK.x, 0.0, Map.KIOSK.y))


## Gusseiserne Säule, 6 m: Sockel, achteckiger Schaft mit Ringen, Kapitell. Warnstreifen in Kopfhöhe des Rempelns.
static func column(poly: LowPoly, at: Vector3) -> void:
	var wide := Map.COLUMN
	poly.block(Vector3(wide, 0.5, wide), at + Vector3(0, 0.25, 0), IRON)
	poly.block(Vector3(wide + 0.06, 0.08, wide + 0.06), at + Vector3(0, 0.52, 0), BRASS)
	poly.cone(0.37, 0.33, 4.7, at + Vector3(0, 0.56, 0), IRON_LIGHT, 8, Vector3(0, PI / 8.0, 0))
	for i in 4: # gelb-schwarzer Ring
		poly.cone(0.385, 0.385, 0.1, at + Vector3(0, 0.95 + i * 0.1, 0), BRASS.lightened(0.1) if i % 2 == 0 else Color(0.12, 0.12, 0.14), 8, Vector3(0, PI / 8.0, 0))
	poly.cone(0.4, 0.4, 0.09, at + Vector3(0, 2.7, 0), BRASS, 8, Vector3(0, PI / 8.0, 0))
	poly.cone(0.34, 0.56, 0.5, at + Vector3(0, 5.2, 0), IRON, 8, Vector3(0, PI / 8.0, 0))
	poly.block(Vector3(1.05, 0.14, 1.05), at + Vector3(0, 5.75, 0), BRASS)
	for side: float in [-1.0, 1.0]: # Streben zum Längsträger
		poly.block(Vector3(1.5, 0.1, 0.12), at + Vector3(side * 0.82, 5.3, 0), IRON, Vector3(0, 0, side * 0.8))


## Offenes Eisengerüst über dem Bahnsteig, trägt Lampen und Schilder.
static func canopy(poly: LowPoly) -> void:
	for z: float in [-Map.COLUMN_Z, Map.COLUMN_Z]:
		for y: float in [5.92, 6.5]:
			poly.block(Vector3(56.0, 0.12, 0.16), Vector3(0, y, z), IRON)
		for i in 28:
			poly.block(Vector3(0.08, 0.98, 0.07), Vector3(-27.0 + i * 2.0, 6.2, z), IRON_LIGHT, Vector3(0, 0, 0.95 if i % 2 == 0 else -0.95))
	for i in 7:
		var x := -27.0 + i * 9.0
		poly.block(Vector3(0.14, 0.14, 8.2), Vector3(x, 5.96, 0), IRON)
		for z: float in [-4.1, 4.1]:
			poly.cone(0.0, 0.16, 0.4, Vector3(x, 5.5, z), BRASS, 6)


static func _put(poly: LowPoly, base: Transform3D, size: Vector3, pos: Vector3, color: Color, turn := Vector3.ZERO, glow := false) -> void:
	poly.box(size, base * Transform3D(Basis.from_euler(turn), pos), color, glow)


static func bench(poly: LowPoly, at: Transform3D) -> void:
	for i in 3:
		_put(poly, at, Vector3(2.4, 0.07, 0.15), Vector3(0, 0.45, -0.17 + i * 0.18), WOOD.lightened(0.05 * i))
	for i in 2:
		_put(poly, at, Vector3(2.4, 0.15, 0.06), Vector3(0, 0.63 + i * 0.2, -0.25 - i * 0.015), WOOD.lightened(0.04 * i))
	for x: float in [-1.06, 0.0, 1.06]:
		_put(poly, at, Vector3(0.09, 0.44, 0.09), Vector3(x, 0.22, 0.2), IRON)
		_put(poly, at, Vector3(0.09, 0.9, 0.09), Vector3(x, 0.45, -0.24), IRON)
		_put(poly, at, Vector3(0.1, 0.06, 0.56), Vector3(x, 0.4, 0), IRON)
	for x: float in [-1.16, 1.16]:
		_put(poly, at, Vector3(0.08, 0.06, 0.5), Vector3(x, 0.68, 0), BRASS)


## Automat, vorn ist +z: beleuchtete Fächer mit Ware, Münzfach, Ausgabe.
static func machine(poly: LowPoly, at: Transform3D, color: Color) -> void:
	var s := Map.MACHINE_SIZE
	_put(poly, at, s - Vector3(0, 0.12, 0.05), Vector3(0, s.y / 2.0, -0.025), color)
	_put(poly, at, Vector3(s.x + 0.06, 0.12, s.z + 0.04), Vector3(0, 0.06, 0), IRON)
	_put(poly, at, Vector3(s.x + 0.06, 0.1, s.z + 0.04), Vector3(0, s.y - 0.03, 0), BRASS)
	_put(poly, at, Vector3(0.96, 0.24, 0.05), Vector3(0, 1.86, s.z / 2.0 - 0.03), WARM, Vector3.ZERO, true)
	_put(poly, at, Vector3(0.72, 1.06, 0.04), Vector3(-0.12, 1.16, s.z / 2.0 - 0.04), COOL * 0.62, Vector3.ZERO, true)
	for row in 3:
		_put(poly, at, Vector3(0.74, 0.04, 0.1), Vector3(-0.12, 0.76 + row * 0.33, s.z / 2.0), IRON)
		for k in 4:
			var tone := CASES[(row + k) % 4].lightened(0.25) if (row * 3 + k) % 5 else CREAM
			_put(poly, at, Vector3(0.11, 0.2, 0.08), Vector3(-0.39 + k * 0.18, 0.88 + row * 0.33, s.z / 2.0), tone)
	_put(poly, at, Vector3(0.18, 0.5, 0.06), Vector3(0.41, 1.25, s.z / 2.0 - 0.02), IRON)
	_put(poly, at, Vector3(0.07, 0.07, 0.05), Vector3(0.41, 1.4, s.z / 2.0 + 0.02), Color(0.4, 1.0, 0.55), Vector3.ZERO, true)
	_put(poly, at, Vector3(0.7, 0.2, 0.06), Vector3(-0.12, 0.36, s.z / 2.0 - 0.02), Color(0.07, 0.08, 0.1))


static func bin(poly: LowPoly, at: Vector3) -> void:
	poly.cone(0.27, 0.32, 0.8, at, IRON_LIGHT, 10)
	poly.cone(0.34, 0.34, 0.07, at + Vector3(0, 0.78, 0), BRASS, 10)
	poly.cone(0.33, 0.12, 0.16, at + Vector3(0, 0.85, 0), IRON, 10)


## Gepäckwagen voller Koffer.
static func cart(poly: LowPoly, at: Vector3, number: int) -> void:
	poly.block(Vector3(1.6, 0.1, 0.9), at + Vector3(0, 0.3, 0), WOOD)
	for x: float in [-0.76, 0.76]:
		for z: float in [-0.4, 0.4]:
			poly.block(Vector3(0.06, 0.72, 0.06), at + Vector3(x, 0.64, z), BRASS)
		poly.block(Vector3(0.06, 0.06, 0.86), at + Vector3(x, 0.98, 0), BRASS)
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.36, 0.36]:
			poly.cone(0.16, 0.16, 0.08, at + Vector3(x, 0.16, z - 0.04), IRON, 8, Vector3(PI / 2.0, 0, 0))
	_case(poly, at + Vector3(-0.38, 0.65, 0.02), Vector3(0.7, 0.6, 0.78), CASES[number % 4])
	_case(poly, at + Vector3(0.38, 0.58, 0.02), Vector3(0.7, 0.46, 0.8), CASES[(number + 1) % 4])
	_case(poly, at + Vector3(0.36, 0.9, 0.0), Vector3(0.66, 0.18, 0.7), CASES[(number + 2) % 4])
	_case(poly, at + Vector3(0.0, 1.19, 0.0), Vector3(0.96, 0.4, 0.62), CASES[(number + 3) % 4])


static func _case(poly: LowPoly, at: Vector3, size: Vector3, color: Color) -> void:
	poly.block(size, at, color)
	for x: float in [-0.3, 0.3]:
		poly.block(Vector3(0.07, size.y + 0.02, size.z + 0.02), at + Vector3(x * size.x, 0, 0), color.darkened(0.4))
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.12, 0.08, 0.03), at + Vector3(0, size.y * 0.1, side * (size.z / 2.0 + 0.01)), BRASS)


## Aufzug aus Stahl und Milchglas, Türen bei +z.
static func lift(poly: LowPoly, at: Transform3D) -> void:
	var s := Map.LIFT_SIZE
	_put(poly, at, Vector3(s.x - 0.1, s.y - 0.2, s.z - 0.1), Vector3(0, s.y / 2.0, 0), IRON.darkened(0.2))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			_put(poly, at, Vector3(0.18, s.y, 0.18), Vector3(x * (s.x / 2.0 - 0.09), s.y / 2.0, z * (s.z / 2.0 - 0.09)), IRON_LIGHT)
	for y: float in [0.12, 2.6, s.y - 0.1]:
		_put(poly, at, Vector3(s.x, 0.2, s.z), Vector3(0, y, 0), IRON_LIGHT if y != 2.6 else BRASS)
	for turn: float in [PI / 2.0, -PI / 2.0, PI]: # Milchglas an drei Seiten
		var wall := at * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO)
		for x: float in [-0.52, 0.52]:
			_put(poly, wall, Vector3(0.94, 2.1, 0.03), Vector3(x, 1.38, s.z / 2.0 - 0.04), Color(0.2, 0.36, 0.42))
			_put(poly, wall, Vector3(0.94, 0.95, 0.03), Vector3(x, 3.22, s.z / 2.0 - 0.04), Color(0.26, 0.42, 0.47))
	for x: float in [-0.46, 0.46]:
		_put(poly, at, Vector3(0.88, 2.2, 0.05), Vector3(x, 1.32, s.z / 2.0 - 0.04), Color(0.5, 0.55, 0.6))
		_put(poly, at, Vector3(0.3, 1.1, 0.05), Vector3(x, 1.55, s.z / 2.0 - 0.02), Color(0.7, 0.56, 0.36), Vector3.ZERO, true)
	_put(poly, at, Vector3(0.7, 0.4, 0.05), Vector3(0, 3.1, s.z / 2.0 - 0.02), Color(0.08, 0.09, 0.12))
	_put(poly, at, Vector3(0.26, 0.05, 0.05), Vector3(0, 3.02, s.z / 2.0 + 0.01), Color(1.0, 0.4, 0.2), Vector3.ZERO, true)
	_put(poly, at, Vector3(0.05, 0.22, 0.05), Vector3(0, 3.12, s.z / 2.0 + 0.01), Color(1.0, 0.4, 0.2), Vector3.ZERO, true)


## Kiosk: Holztheke, helles Schaufenster an beiden Längsseiten, gestreifte Markise. Der Verkäufer schläft (bahnhof.gd).
static func kiosk(poly: LowPoly, at: Vector3) -> void:
	var s := Map.KIOSK_SIZE
	var h := s / 2.0
	var back := Color(0.36, 0.22, 0.16)
	poly.block(Vector3(s.x, 0.16, s.z), at + Vector3(0, 0.08, 0), IRON)
	poly.block(Vector3(s.x - 0.1, 1.0, s.z - 0.1), at + Vector3(0, 0.6, 0), WINE)
	poly.block(Vector3(s.x + 0.04, 0.09, s.z + 0.04), at + Vector3(0, 1.12, 0), WOOD.lightened(0.12))
	poly.block(Vector3(s.x, 0.62, s.z), at + Vector3(0, 2.69, 0), WINE) # Kopf mit Schild
	poly.block(Vector3(s.x + 0.3, 0.16, s.z + 0.3), at + Vector3(0, 3.06, 0), BRASS)
	poly.block(Vector3(s.x - 0.3, 0.14, s.z - 0.3), at + Vector3(0, 3.2, 0), IRON)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			poly.block(Vector3(0.18, 1.3, 0.18), at + Vector3(x * (h.x - 0.09), 1.76, z * (h.z - 0.09)), BRASS)
		# Stirnseiten: Zeitungen und Plakate
		poly.block(Vector3(0.05, 1.22, s.z - 0.36), at + Vector3(x * (h.x - 0.06), 1.78, 0), back)
		for row in 2:
			for k in 4:
				poly.block(Vector3(0.05, 0.42, 0.42), at + Vector3(x * (h.x - 0.02), 1.5 + row * 0.54, -0.84 + k * 0.56),
						[CREAM, Color(0.62, 0.74, 0.78), Color(0.86, 0.62, 0.42), Color(0.8, 0.8, 0.84)][(row * 3 + k) % 4])
				poly.block(Vector3(0.06, 0.1, 0.34), at + Vector3(x * (h.x - 0.015), 1.6 + row * 0.54, -0.84 + k * 0.56), WINE.darkened(0.3))
	# Innenraum: helle Rückwand in der Mitte, Regale davor, von beiden Seiten zu sehen
	poly.block(Vector3(s.x - 0.4, 1.24, 0.06), at + Vector3(0, 1.78, 0), Color(0.86, 0.56, 0.26), Vector3.ZERO, true)
	for side: float in [-1.0, 1.0]:
		for row in 2:
			var y := 1.52 + row * 0.5
			poly.block(Vector3(s.x - 0.5, 0.05, 0.3), at + Vector3(0, y, side * 0.34), WOOD)
			for k in 11:
				var x := -2.05 + k * 0.41
				if side > 0.0 and absf(x - 1.2) < 0.7: # hier sitzt der Verkäufer
					continue
				var tall := 0.16 + 0.13 * fposmod(k * 0.618 + row * 0.3, 1.0)
				var tone: Color = MACHINE_COLORS[(k + row * 2) % 5].lightened(0.2)
				if k % 3 == 0:
					poly.cone(0.09, 0.06, tall + 0.08, at + Vector3(x, y + 0.03, side * 0.36), tone, 6)
				else:
					poly.block(Vector3(0.24, tall, 0.2), at + Vector3(x, y + 0.03 + tall / 2.0, side * 0.36), tone)
		# Markise über den Köpfen, Streifen und Volant
		for i in 10:
			var tone := CREAM if i % 2 == 0 else WINE.lightened(0.12)
			var x := -h.x + (i + 0.5) * s.x / 10.0
			poly.block(Vector3(s.x / 10.0, 0.06, 1.0), at + Vector3(x, 2.42, side * (h.z + 0.42)), tone, Vector3(side * 0.42, 0, 0))
			poly.block(Vector3(s.x / 10.0, 0.18, 0.05), at + Vector3(x, 2.13, side * (h.z + 0.88)), tone.darkened(0.08))
		# Auslage auf der Theke
		for k in 5:
			poly.block(Vector3(0.36, 0.12, 0.26), at + Vector3(-1.7 + k * 0.5, 1.22, side * (h.z - 0.2)), CASES[k % 4].lightened(0.15))
		poly.cone(0.12, 0.12, 0.22, at + Vector3(1.9, 1.17, side * (h.z - 0.22)), CREAM, 8)
	# Kaffeetasse auf dem Dach
	poly.cone(0.42, 0.56, 0.8, at + Vector3(-1.5, 3.26, 0), CREAM, 10)
	poly.cone(0.5, 0.5, 0.04, at + Vector3(-1.5, 4.02, 0), Color(0.3, 0.17, 0.1), 10)
	poly.block(Vector3(0.12, 0.44, 0.12), at + Vector3(-0.78, 3.68, 0), CREAM)
	for y: float in [3.46, 3.9]:
		poly.block(Vector3(0.24, 0.12, 0.12), at + Vector3(-0.94, y, 0), CREAM)
