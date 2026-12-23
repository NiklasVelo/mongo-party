extends RefCounted
## Die Fahrzeuge von „Brückenbauer“ (Rules.VEHICLES) als Low-Poly-Modelle in Spielerfarbe. Welche davon fahren, steht in
## Rules.CONVOY. Ursprung: Vorderachse auf der Straße, Blick nach +x; die Hinterachse liegt gap dahinter.

const Rules := preload("res://minigames/brueckenbauer/bruecken_rules.gd")
const Poly := preload("res://minigames/brueckenbauer/bruecken_poly.gd")
const Bike := preload("res://minigames/brueckenbauer/bruecken_fahrrad.gd")

const DARK := Color(0.15, 0.14, 0.18)
const GLASS := Color(0.62, 0.85, 0.95)
const LAMP := Color(1.0, 0.95, 0.65)
const CHROME := Color(0.8, 0.82, 0.86)


## vehicle: Eintrag aus Rules.VEHICLES.
static func make(vehicle: Dictionary, color: Color) -> Node3D:
	var gap: float = vehicle["gap"]
	if vehicle["id"] == "fahrrad":
		var bike := Bike.new()
		bike.setup(gap, color)
		return bike
	var poly := Poly.new()
	match vehicle["id"]:
		"roller": _scooter(poly, gap, color)
		"auto": _car(poly, gap, color)
		"laster": _truck(poly, gap, color)
		"panzer": _tank(poly, gap, color)
		"elefant": _elephant(poly, gap, color)
	var node := Node3D.new()
	poly.commit(node)
	return node


static func _wheel(poly: Poly, x: float, z: float, r: float, wide: float) -> void:
	poly.cone(r, r, wide, Vector3(x, r, z - wide / 2.0), DARK, 9, Vector3(PI / 2.0, 0, 0))
	poly.cone(r * 0.5, r * 0.5, wide + 0.04, Vector3(x, r, z - wide / 2.0 - 0.02), CHROME, 7, Vector3(PI / 2.0, 0, 0))


static func _scooter(poly: Poly, gap: float, color: Color) -> void:
	_wheel(poly, 0.0, 0.0, 0.24, 0.14)
	_wheel(poly, -gap, 0.0, 0.24, 0.14)
	poly.block(Vector3(gap * 0.7, 0.1, 0.36), Vector3(-gap * 0.45, 0.3, 0), color)
	poly.block(Vector3(0.45, 0.4, 0.34), Vector3(-gap * 0.95, 0.5, 0), color)
	poly.block(Vector3(0.6, 0.12, 0.32), Vector3(-gap * 0.9, 0.76, 0), DARK)
	poly.block(Vector3(0.1, 0.85, 0.34), Vector3(-0.12, 0.72, 0), color, Vector3(0, 0, 0.25))
	poly.block(Vector3(0.08, 0.08, 0.7), Vector3(-0.24, 1.16, 0), DARK)
	poly.block(Vector3(0.1, 0.16, 0.18), Vector3(-0.1, 1.02, 0), LAMP)
	# Pizzakarton hinten drauf
	poly.block(Vector3(0.5, 0.42, 0.5), Vector3(-gap * 1.2, 1.05, 0), Color(0.95, 0.92, 0.85))
	poly.block(Vector3(0.52, 0.08, 0.52), Vector3(-gap * 1.2, 1.12, 0), Color(0.9, 0.25, 0.2))


static func _car(poly: Poly, gap: float, color: Color) -> void:
	var middle := -gap / 2.0
	for x: float in [0.0, -gap]:
		for s: float in [-1.0, 1.0]:
			_wheel(poly, x, s * 0.62, 0.3, 0.22)
	poly.block(Vector3(gap + 1.0, 0.45, 1.35), Vector3(middle, 0.55, 0), color)
	poly.block(Vector3(gap * 0.95, 0.5, 1.15), Vector3(middle - 0.12, 1.0, 0), GLASS)
	poly.block(Vector3(gap * 0.85, 0.1, 1.25), Vector3(middle - 0.12, 1.28, 0), color.lightened(0.1))
	poly.block(Vector3(0.1, 0.5, 1.2), Vector3(middle - 0.1, 1.0, 0), color)
	for s: float in [-1.0, 1.0]:
		poly.block(Vector3(0.08, 0.16, 0.24), Vector3(0.52, 0.62, s * 0.45), LAMP)
		poly.block(Vector3(0.08, 0.14, 0.24), Vector3(-gap - 0.52, 0.62, s * 0.45), Color(0.9, 0.15, 0.12))
	# Urlaubskoffer auf dem Dach
	poly.block(Vector3(0.7, 0.26, 0.5), Vector3(middle, 1.46, -0.2), Color(0.62, 0.4, 0.25))
	poly.block(Vector3(0.5, 0.2, 0.36), Vector3(middle - 0.1, 1.43, 0.32), Color(0.95, 0.75, 0.25))


static func _truck(poly: Poly, gap: float, color: Color) -> void:
	for x: float in [0.0, -gap, -gap + 0.75]:
		for s: float in [-1.0, 1.0]:
			_wheel(poly, x, s * 0.78, 0.38, 0.26)
	poly.block(Vector3(gap + 1.5, 0.2, 1.3), Vector3(-gap / 2.0, 0.62, 0), DARK)
	poly.block(Vector3(1.15, 1.35, 1.65), Vector3(0.12, 1.35, 0), color)
	poly.block(Vector3(0.1, 0.55, 1.4), Vector3(0.68, 1.62, 0), GLASS)
	poly.block(Vector3(0.6, 0.45, 1.7), Vector3(0.2, 1.65, 0), GLASS)
	poly.block(Vector3(0.12, 0.3, 1.5), Vector3(0.7, 0.85, 0), CHROME)
	for s: float in [-1.0, 1.0]:
		poly.block(Vector3(0.1, 0.2, 0.26), Vector3(0.74, 1.08, s * 0.55), LAMP)
		poly.cone(0.06, 0.06, 1.1, Vector3(-0.52, 1.4, s * 0.72), CHROME, 6)
	# Ladung: Baumstämme zwischen Rungen
	for i in 5:
		var row := i / 3
		poly.cone(0.27, 0.27, gap + 0.3, Vector3(-gap - 0.75, 1.05 + row * 0.46, (i % 3 - 1 + row * 0.5) * 0.54), Color(0.6, 0.4, 0.24), 7, Vector3(0, 0, -PI / 2.0))
	for x: float in [-0.75, -gap - 0.55]:
		for s: float in [-1.0, 1.0]:
			poly.block(Vector3(0.1, 1.2, 0.1), Vector3(x, 1.3, s * 0.85), DARK)


static func _tank(poly: Poly, gap: float, color: Color) -> void:
	var green := Color(0.42, 0.5, 0.3)
	var middle := -gap / 2.0
	for s: float in [-1.0, 1.0]:
		poly.block(Vector3(gap + 0.7, 0.62, 0.42), Vector3(middle, 0.4, s * 0.8), DARK)
		poly.block(Vector3(gap + 1.1, 0.24, 0.42), Vector3(middle, 0.45, s * 0.8), DARK)
		for i in 5:
			poly.cone(0.2, 0.2, 0.06, Vector3(middle + (i - 2) * gap * 0.25, 0.36, s * 1.02 - 0.03), green.darkened(0.2), 7, Vector3(PI / 2.0, 0, 0))
	poly.block(Vector3(gap + 0.9, 0.55, 1.35), Vector3(middle, 0.95, 0), green)
	poly.block(Vector3(0.7, 0.45, 1.35), Vector3(0.45, 0.9, 0), green.darkened(0.08), Vector3(0, 0, -0.45))
	poly.cone(0.85, 0.65, 0.55, Vector3(middle - 0.1, 1.2, 0), green.lightened(0.05), 8)
	poly.cone(0.28, 0.28, 0.14, Vector3(middle - 0.35, 1.72, 0.1), green.darkened(0.15), 7)
	poly.cone(0.1, 0.08, 1.9, Vector3(middle + 0.45, 1.45, 0), green.darkened(0.2), 7, Vector3(0, 0, -PI / 2.0 + 0.1))
	poly.block(Vector3(0.3, 0.2, 0.2), Vector3(middle + 2.35, 1.64, 0), DARK)
	# Streifen und Fähnchen in Spielerfarbe
	poly.block(Vector3(0.35, 0.02, 1.37), Vector3(middle - 1.1, 1.24, 0), color)
	poly.block(Vector3(0.04, 1.0, 0.04), Vector3(middle - 0.8, 2.1, -0.4), CHROME)
	poly.block(Vector3(0.5, 0.3, 0.03), Vector3(middle - 1.07, 2.45, -0.4), color)


static func _elephant(poly: Poly, gap: float, color: Color) -> void:
	var skin := Color(0.6, 0.6, 0.68)
	var light := skin.lightened(0.12)
	for x: float in [0.0, -gap]:
		for s: float in [-1.0, 1.0]:
			poly.cone(0.34, 0.3, 1.3, Vector3(x, 0, s * 0.5), skin.darkened(0.08), 7)
			for t in 3: # Zehen
				poly.block(Vector3(0.1, 0.12, 0.12), Vector3(x + 0.32, 0.07, s * 0.5 + (t - 1) * 0.16), Color(0.95, 0.92, 0.85))
	poly.block(Vector3(gap + 0.7, 1.35, 1.5), Vector3(-gap / 2.0, 1.85, 0), skin)
	poly.block(Vector3(gap + 0.3, 0.3, 1.2), Vector3(-gap / 2.0, 2.62, 0), light)
	poly.block(Vector3(0.95, 1.05, 1.05), Vector3(0.75, 2.4, 0), light)
	poly.block(Vector3(0.6, 0.25, 0.8), Vector3(0.7, 3.0, 0), light)
	for s: float in [-1.0, 1.0]: # Ohren, Augen, Stoßzähne
		poly.block(Vector3(0.12, 1.05, 0.85), Vector3(0.45, 2.4, s * 0.9), skin.darkened(0.05), Vector3(0, s * 0.45, 0))
		poly.block(Vector3(0.05, 0.75, 0.55), Vector3(0.53, 2.36, s * 0.92), Color(0.9, 0.62, 0.66), Vector3(0, s * 0.45, 0))
		poly.block(Vector3(0.06, 0.2, 0.16), Vector3(1.24, 2.62, s * 0.3), Color.WHITE)
		poly.block(Vector3(0.08, 0.12, 0.08), Vector3(1.26, 2.6, s * 0.3), DARK)
		poly.cone(0.09, 0.02, 0.75, Vector3(1.15, 2.02, s * 0.34), Color(0.98, 0.95, 0.85), 6, Vector3(0, 0, -1.25))
	var trunk: Array[Vector2] = [Vector2(1.25, 2.3), Vector2(1.55, 1.85), Vector2(1.62, 1.35), Vector2(1.5, 0.9), Vector2(1.68, 0.6)]
	for i in trunk.size() - 1:
		var d := trunk[i + 1] - trunk[i]
		var r := 0.21 - i * 0.03
		poly.cone(r, r * 0.9, d.length() + 0.08, Vector3(trunk[i].x, trunk[i].y, 0), skin, 7, Vector3(0, 0, d.angle() - PI / 2.0))
	poly.cone(0.05, 0.04, 0.9, Vector3(-gap - 0.36, 2.3, 0), skin.darkened(0.1), 5, Vector3(0, 0, 2.7))
	# Zirkusdecke und Hütchen in Spielerfarbe
	poly.block(Vector3(1.3, 0.1, 1.62), Vector3(-gap / 2.0 - 0.1, 2.8, 0), color)
	for s: float in [-1.0, 1.0]:
		poly.block(Vector3(1.3, 0.85, 0.08), Vector3(-gap / 2.0 - 0.1, 2.4, s * 0.8), color)
		poly.block(Vector3(1.3, 0.12, 0.1), Vector3(-gap / 2.0 - 0.1, 2.0, s * 0.8), Color(1.0, 0.82, 0.25))
	poly.cone(0.32, 0.0, 0.7, Vector3(0.65, 3.1, 0), color, 8)
	poly.rock(Vector3.ONE * 0.12, Vector3(0.65, 3.82, 0), Color(1.0, 0.82, 0.25), RandomNumberGenerator.new(), 0.0, 6)
