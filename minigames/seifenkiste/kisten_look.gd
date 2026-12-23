extends RefCounted
## Karosserien der Seifenkisten: Holzkiste, Badewanne, Rennfass und Schuh. Welche ein Spieler fährt, folgt aus seiner
## Nummer im Rennen, also sieht sie auf jedem Rechner gleich aus. Farbe = Spielerfarbe. Alle passen auf dasselbe
## Fahrgestell (0,9 m breit, 2,2 m lang, vorn ist -Z), der Fahrer sitzt bei z = 0,3.

const LowPoly := preload("res://minigames/shared/low_poly.gd")

const WOOD := Color(0.74, 0.54, 0.35)
const DARK := Color(0.2, 0.19, 0.24)
const CREAM := Color(0.97, 0.94, 0.86)
const STEEL := Color(0.7, 0.74, 0.82)


static func body(parent: Node3D, style: int, color: Color) -> void:
	var poly := LowPoly.new(style + 1)
	poly.block(Vector3(0.86, 0.12, 2.3), Vector3(0, 0.34, 0), WOOD.darkened(0.35))
	for z: float in [-0.75, 0.75]:
		poly.block(Vector3(1.46, 0.09, 0.12), Vector3(0, 0.3, z), WOOD.darkened(0.45))
	match style % 4:
		0:
			_crate(poly, color)
		1:
			_tub(poly, color)
		2:
			_barrel(poly, color)
		_:
			_shoe(poly, color)
	# Lenkseil und Fähnchen
	poly.block(Vector3(0.6, 0.035, 0.035), Vector3(0, 0.68, -0.5), Color(0.86, 0.76, 0.55))
	poly.block(Vector3(0.035, 1.15, 0.035), Vector3(0.38, 1.1, 1.02), CREAM)
	poly.tri(Vector3(0.38, 1.66, 1.02), Vector3(0.38, 1.3, 1.02), Vector3(0.38, 1.48, 1.55), color.lightened(0.15))
	poly.tri(Vector3(0.38, 1.3, 1.02), Vector3(0.38, 1.66, 1.02), Vector3(0.38, 1.48, 1.55), color.lightened(0.15))
	poly.commit(parent)


static func _crate(poly: LowPoly, color: Color) -> void:
	for side: float in [-1.0, 1.0]:
		for k in 2:
			poly.block(Vector3(0.07, 0.17, 1.75), Vector3(side * 0.46, 0.46 + k * 0.19, 0.12), WOOD.lightened(0.08 * k))
		for z: float in [-0.65, 0.1, 0.85]:
			poly.block(Vector3(0.05, 0.42, 0.12), Vector3(side * 0.505, 0.55, z), WOOD.darkened(0.25))
		poly.block(Vector3(0.05, 0.09, 1.75), Vector3(side * 0.5, 0.74, 0.12), color)
	poly.block(Vector3(0.95, 0.5, 0.08), Vector3(0, 0.6, 1.0), color)
	poly.block(Vector3(0.88, 0.32, 0.6), Vector3(0, 0.52, -0.92), color)
	poly.block(Vector3(0.7, 0.14, 0.44), Vector3(0, 0.72, -0.9), color.lightened(0.12), Vector3(0.12, 0, 0))
	poly.cone(0.2, 0.2, 0.05, Vector3(0, 0.53, -1.22), CREAM, 12, Vector3(-PI / 2.0, 0, 0))
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.14, 0.14, 0.06), Vector3(side * 0.32, 0.54, -1.24), Color(1.9, 1.6, 0.9), Vector3.ZERO, true)


static func _tub(poly: LowPoly, color: Color) -> void:
	const SIDES := 16
	for i in SIDES: # Wanne, oben weiter als unten
		var a := TAU * i / SIDES
		var b := TAU * (i + 1) / SIDES
		var at := func(angle: float, y: float, grow: float) -> Vector3:
			return Vector3(cos(angle) * 0.46 * grow, y, sin(angle) * 1.18 * grow)
		var low0: Vector3 = at.call(a, 0.4, 0.82)
		var low1: Vector3 = at.call(b, 0.4, 0.82)
		var up0: Vector3 = at.call(a, 0.86, 1.05)
		var up1: Vector3 = at.call(b, 0.86, 1.05)
		poly.quad(low0, low1, up1, up0, color.lightened(0.04 * (i % 2)))
		poly.quad(low1, low0, up0, up1, CREAM)
		poly.quad(up0, up1, (up1 as Vector3) * Vector3(1.09, 1.03, 1.05), (up0 as Vector3) * Vector3(1.09, 1.03, 1.05), CREAM)
		poly.quad(up1, up0, (up0 as Vector3) * Vector3(1.09, 1.03, 1.05), (up1 as Vector3) * Vector3(1.09, 1.03, 1.05), CREAM)
	for i in 9: # Schaum
		poly.rock(Vector3.ONE * (0.13 + 0.03 * (i % 3)), Vector3(sin(i * 2.1) * 0.26, 0.86 + 0.04 * (i % 2), -0.95 + 0.09 * i), Color(0.95, 0.98, 1.0), 0.0, 7)
	poly.cone(0.05, 0.05, 0.42, Vector3(0, 0.84, -1.2), STEEL, 7)
	poly.block(Vector3(0.08, 0.08, 0.3), Vector3(0, 1.24, -1.08), STEEL)
	for side: float in [-1.0, 1.0]:
		poly.cone(0.07, 0.07, 0.07, Vector3(side * 0.15, 0.98, -1.2), [Color(0.9, 0.3, 0.26), Color(0.3, 0.5, 0.9)][int(side > 0.0)], 7)
	poly.rock(Vector3(0.13, 0.11, 0.16), Vector3(0.24, 1.02, -0.78), Color(1.0, 0.82, 0.24), 0.0, 8) # Quietscheente
	poly.rock(Vector3.ONE * 0.08, Vector3(0.24, 1.15, -0.86), Color(1.0, 0.82, 0.24), 0.0, 7)
	poly.block(Vector3(0.07, 0.03, 0.07), Vector3(0.24, 1.14, -0.96), Color(1.0, 0.5, 0.2))


static func _barrel(poly: LowPoly, color: Color) -> void:
	for k in 5: # Fass liegt längs, oben offen für den Fahrer
		var z := -1.15 + k * 0.26
		var wide: float = [0.24, 0.35, 0.43, 0.46, 0.47][k]
		var next: float = [0.35, 0.43, 0.46, 0.47, 0.47][k]
		poly.cone(wide, next, 0.27, Vector3(0, 0.62, z), color if k % 2 else color.lightened(0.14), 14, Vector3(PI / 2.0, 0, 0))
	poly.cone(0.02, 0.24, 0.2, Vector3(0, 0.62, -1.34), CREAM, 12, Vector3(PI / 2.0, 0, 0))
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.08, 0.42, 1.2), Vector3(side * 0.45, 0.6, 0.55), color)
		poly.block(Vector3(0.1, 0.08, 1.2), Vector3(side * 0.46, 0.8, 0.55), STEEL)
		poly.block(Vector3(0.06, 0.5, 0.5), Vector3(side * 0.56, 0.78, 1.0), CREAM, Vector3(0.3, side * -0.15, side * -0.35)) # Leitwerk
		poly.cone(0.1, 0.14, 0.4, Vector3(side * 0.24, 0.5, 1.1), DARK, 8, Vector3(PI / 2.0, 0, 0))
		poly.cone(0.1, 0.1, 0.03, Vector3(side * 0.24, 0.5, 1.5), Color(2.0, 0.9, 0.25) * 0.8, 8, Vector3(PI / 2.0, 0, 0))
	poly.block(Vector3(0.9, 0.46, 0.08), Vector3(0, 0.62, 1.12), color.darkened(0.12))
	poly.cone(0.19, 0.19, 0.03, Vector3(0, 1.02, -0.5), CREAM, 12, Vector3(0.3, 0, 0))


static func _shoe(poly: LowPoly, color: Color) -> void:
	poly.block(Vector3(0.98, 0.14, 2.42), Vector3(0, 0.42, -0.02), CREAM) # Sohle
	poly.rock(Vector3(0.48, 0.34, 0.52), Vector3(0, 0.6, -0.92), CREAM, 0.0, 12) # Kappe
	poly.rock(Vector3(0.47, 0.44, 0.6), Vector3(0, 0.62, -0.62), color, 0.0, 12)
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.1, 0.5, 1.5), Vector3(side * 0.44, 0.7, 0.3), color)
		poly.block(Vector3(0.04, 0.12, 0.9), Vector3(side * 0.505, 0.7, 0.15), CREAM, Vector3(0.32, 0, 0))
		poly.block(Vector3(0.12, 0.09, 1.0), Vector3(side * 0.44, 0.97, 0.52), color.lightened(0.2))
	poly.block(Vector3(0.96, 0.74, 0.14), Vector3(0, 0.82, 1.06), color.darkened(0.08))
	poly.block(Vector3(0.3, 0.3, 0.05), Vector3(0, 0.92, 1.15), CREAM)
	for k in 4: # Schnürsenkel
		poly.block(Vector3(0.56, 0.05, 0.07), Vector3(0, 0.98 + k * 0.035, -0.78 + k * 0.15), CREAM, Vector3(-0.2, 0.25 if k % 2 else -0.25, 0))
