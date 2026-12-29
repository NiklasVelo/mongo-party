extends RefCounted
## Wagen und Lok des Nachtzugs, gebaut in den Maßen der Kollision aus tung_map.gd: rundes Dach, Fahrwerk, Türen und
## Fenster mit Reisenden (zugfenster.gdshader). Der stehende Zug auf Gleis 1 und der durchfahrende (tung_zug.gd) sind
## dasselbe Modell in anderen Farben. Ursprung eines Wagens: seine Mitte auf Höhe des Bahnsteigs, vorn ist +x.

const Map := preload("res://minigames/tung_sahur/tung_map.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const WindowShader := preload("res://minigames/tung_sahur/zugfenster.gdshader")

const DARK := Color(0.09, 0.1, 0.14)
const METAL := Color(0.42, 0.44, 0.5)
const GOLD := Color(0.86, 0.64, 0.28)
const ROOF := Color(0.24, 0.26, 0.33)
const LENGTH := Map.WAGON.x
const HALF := Map.WAGON.y / 2.0
const TOP := Map.TRAIN_TOP
const FLOOR := -0.25
const WINDOW_Y := Vector2(1.22, 2.12)


## Viereck reihum, dessen Vorderseite nach toward zeigt.
static func _quad(poly: LowPoly, a: Vector3, b: Vector3, c: Vector3, d: Vector3, toward: Vector3, color: Color) -> void:
	if (c - a).cross(b - a).dot(toward) >= 0.0:
		poly.quad(a, b, c, d, color)
	else:
		poly.quad(d, c, b, a, color)


static func window_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = WindowShader
	return material


## body: Lack, trim: Streifen. loco: Lok mit Führerstand bei +x. Gibt den Knoten zurück, noch ohne Elternknoten.
static func wagon(body: Color, trim: Color, loco: bool, windows: Material, number := 0) -> Node3D:
	var root := Node3D.new()
	var poly := LowPoly.new(31 + number)
	_chassis(poly)
	_shell(poly, body, trim, loco)
	var panes := SurfaceTool.new()
	panes.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		var door_x := -3.45 if loco else 3.0
		_door(poly, side, door_x, body)
		if not loco:
			_door(poly, side, -3.0, body)
		var places: Array = [-1.75, 0.1] if loco else [-1.55, 0.0, 1.55]
		for i in places.size():
			_window(poly, panes, side, places[i], number * 13 + i + (5 if side > 0.0 else 0))
	if loco:
		_front(poly, body, trim)
	poly.commit(root)
	var glass := MeshInstance3D.new()
	glass.mesh = panes.commit()
	glass.material_override = windows
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(glass)
	return root


## Fahrgestell, Räder, Trittbretter, Puffer.
static func _chassis(poly: LowPoly) -> void:
	var low := Map.GROUND_Y
	poly.block(Vector3(LENGTH - 0.3, 0.45, 1.9), Vector3(0, low + 0.62, 0), DARK)
	poly.block(Vector3(2.0, 0.5, 2.3), Vector3(0, low + 0.55, 0), DARK.lightened(0.06)) # Batteriekasten
	for x: float in [-3.4, -2.1, 2.1, 3.4]:
		for side: float in [-1.0, 1.0]:
			# Rad: flacher Zylinder, Achse quer zum Gleis
			poly.cone(0.42, 0.42, 0.14, Vector3(x, low + 0.72, side * 0.72 - 0.07), METAL.darkened(0.35), 10, Vector3(PI / 2.0, 0, 0))
			poly.block(Vector3(0.3, 0.3, 0.1), Vector3(x, low + 0.72, side * 0.88), GOLD.darkened(0.35))
	for x: float in [-2.75, 2.75]:
		for side: float in [-1.0, 1.0]:
			poly.block(Vector3(2.1, 0.16, 0.12), Vector3(x, low + 0.78, side * 0.98), METAL.darkened(0.5))
	for end: float in [-1.0, 1.0]:
		for side: float in [-1.0, 1.0]:
			poly.block(Vector3(0.3, 0.2, 0.34), Vector3(end * (LENGTH / 2.0 - 0.06), low + 0.98, side * 0.85), METAL.darkened(0.3))


## Wagenkasten als Profil längs x: unten eingezogen, oben rund.
static func _shell(poly: LowPoly, body: Color, trim: Color, loco: bool) -> void:
	var profile: Array[Vector2] = [Vector2(1.24, FLOOR), Vector2(HALF, 0.15), Vector2(HALF, 0.34), Vector2(HALF, 0.58), Vector2(HALF, 2.3),
			Vector2(1.27, 2.58), Vector2(0.92, 2.86), Vector2(0.45, 3.01), Vector2(0.0, TOP)]
	var tones: Array[Color] = [body.darkened(0.3), body.darkened(0.12), trim, body, trim.darkened(0.15), ROOF, ROOF.lightened(0.05), ROOF.lightened(0.09)]
	var back := -LENGTH / 2.0
	var front := LENGTH / 2.0 - (0.95 if loco else 0.0)
	for side: float in [-1.0, 1.0]:
		for i in profile.size() - 1:
			var p := profile[i]
			var q := profile[i + 1]
			var a := Vector3(back, p.y, side * p.x)
			var b := Vector3(front, p.y, side * p.x)
			var c := Vector3(front, q.y, side * q.x)
			var d := Vector3(back, q.y, side * q.x)
			_quad(poly, a, b, c, d, Vector3(0, 0.3 if p.y > 2.0 else 0.0, side), tones[i])
		for end: float in ([back] if loco else [back, front]): # Stirnwand
			for i in profile.size() - 1:
				_quad(poly, Vector3(end, profile[i].y, side * profile[i].x), Vector3(end, profile[i + 1].y, side * profile[i + 1].x),
						Vector3(end, profile[i + 1].y, 0.0), Vector3(end, profile[i].y, 0.0), Vector3(end, 0, 0), body.darkened(0.3))
	# Übergang (Faltenbalg) und Dachlüfter
	if not loco:
		poly.block(Vector3(0.3, 2.1, 1.2), Vector3(LENGTH / 2.0 + 0.1, 1.0, 0), DARK)
	poly.block(Vector3(0.3, 2.1, 1.2), Vector3(back - 0.1, 1.0, 0), DARK)
	for x: float in [-2.6, 0.0, 2.2]:
		poly.block(Vector3(0.9, 0.16, 0.7), Vector3(x, TOP + 0.02, 0), ROOF.darkened(0.2))
	# Dachkante und Griffstangen in Messing
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(front - back, 0.05, 0.05), Vector3((front + back) / 2.0, 2.31, side * (HALF + 0.015)), GOLD)


static func _door(poly: LowPoly, side: float, x: float, body: Color) -> void:
	var z := side * (HALF + 0.015)
	poly.block(Vector3(0.96, 2.14, 0.05), Vector3(x, 1.13, z), GOLD.darkened(0.1))
	poly.block(Vector3(0.84, 2.04, 0.06), Vector3(x, 1.12, z), body.darkened(0.28))
	poly.block(Vector3(0.52, 0.8, 0.07), Vector3(x, 1.62, z), Color(0.75, 0.52, 0.26), Vector3.ZERO, true)
	poly.block(Vector3(0.05, 0.4, 0.12), Vector3(x + 0.32, 0.95, z), GOLD)
	poly.block(Vector3(1.0, 0.07, 0.34), Vector3(x, -0.02, side * (HALF - 0.05)), METAL)


static func _window(poly: LowPoly, panes: SurfaceTool, side: float, x: float, number: int) -> void:
	const WIDE := 0.62
	var middle := (WINDOW_Y.x + WINDOW_Y.y) / 2.0
	var tall := WINDOW_Y.y - WINDOW_Y.x
	poly.block(Vector3(WIDE * 2.0 + 0.16, tall + 0.16, 0.05), Vector3(x, middle, side * (HALF + 0.01)), GOLD.darkened(0.15))
	var z := side * (HALF + 0.045)
	var left := x - side * WIDE # von außen gesehen
	var right := x + side * WIDE
	var corners: Array[Vector3] = [Vector3(left, WINDOW_Y.y, z), Vector3(right, WINDOW_Y.y, z), Vector3(right, WINDOW_Y.x, z), Vector3(left, WINDOW_Y.x, z)]
	var uv: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for i: int in [0, 1, 2, 0, 2, 3]:
		panes.set_normal(Vector3(0, 0, side))
		panes.set_color(Color(fposmod(number * 0.137, 1.0), 0, 0))
		panes.set_uv(uv[i])
		panes.add_vertex(corners[i])


## Schräge Nase der Lok: Frontscheibe, Gesicht aus Lampen und Kühlergrill, Kuhfänger.
static func _front(poly: LowPoly, body: Color, trim: Color) -> void:
	var tip := LENGTH / 2.0
	var root := tip - 0.95
	var low: Array[Vector3] = [Vector3(tip, FLOOR, -1.2), Vector3(tip, FLOOR, 1.2)]
	var mid: Array[Vector3] = [Vector3(tip, 1.15, -1.2), Vector3(tip, 1.15, 1.2)]
	var high: Array[Vector3] = [Vector3(root + 0.12, 2.62, -1.12), Vector3(root + 0.12, 2.62, 1.12)]
	_quad(poly, low[1], mid[1], mid[0], low[0], Vector3.RIGHT, body)
	_quad(poly, mid[1], high[1], high[0], mid[0], Vector3.RIGHT, body.darkened(0.1))
	for side: float in [-1.0, 1.0]:
		var i := 1 if side > 0.0 else 0
		var a := Vector3(root, FLOOR, side * 1.24)
		var b := Vector3(root, 1.15, side * HALF)
		var c := Vector3(root, 2.3, side * HALF)
		var d := Vector3(root, 2.86, side * 0.92)
		var faces: Array = [[a, b, mid[i], low[i]], [b, c, high[i], mid[i]], [c, d, high[i], high[i]]]
		for f: Array in faces:
			_quad(poly, f[0], f[1], f[2], f[3], Vector3(0.2, 0.2, side), body.darkened(0.06))
	_quad(poly, high[1], Vector3(root, TOP, 0.05), Vector3(root, TOP, -0.05), high[0], Vector3.UP, ROOF)
	for side: float in [-1.0, 1.0]: # Lücke zwischen Dachbogen und Stirn
		_quad(poly, Vector3(root, 2.86, side * 0.92), Vector3(root, 3.01, side * 0.45), Vector3(root, TOP, 0.0), high[1 if side > 0.0 else 0], Vector3(0.6, 1, side * 0.2), ROOF)
	# Frontscheiben mit Mittelsteg, liegen auf der Schräge
	var lean := atan2(tip - root - 0.12, 2.62 - 1.15)
	for z: float in [-0.56, 0.56]:
		poly.block(Vector3(0.06, 1.0, 0.92), Vector3((tip + root + 0.12) / 2.0 + 0.02, 1.95, z), Color(0.75, 0.5, 0.24), Vector3(0, 0, lean), true)
	poly.block(Vector3(0.12, 0.22, 2.42), Vector3(tip + 0.02, 1.12, 0), trim)
	# Kühlergrill als breites Grinsen
	for i in 6:
		poly.block(Vector3(0.08, 0.34, 0.12), Vector3(tip + 0.03, 0.42, -0.5 + i * 0.2), DARK)
	poly.block(Vector3(0.06, 0.06, 1.3), Vector3(tip + 0.04, 0.62, 0), GOLD)
	poly.block(Vector3(0.06, 0.06, 1.3), Vector3(tip + 0.04, 0.22, 0), GOLD)
	for z: float in [-0.88, 0.88]:
		poly.cone(0.3, 0.26, 0.16, Vector3(tip - 0.02, 0.78, z), GOLD, 10, Vector3(0, 0, -PI / 2.0))
		poly.block(Vector3(0.06, 0.34, 0.34), Vector3(tip + 0.15, 0.78, z), Color(1.0, 0.93, 0.72), Vector3(PI / 4.0, 0, 0), true)
	# Kuhfänger
	for i in 5:
		var z := -0.96 + i * 0.48
		poly.block(Vector3(0.1, 0.75, 0.12), Vector3(tip + 0.02, -0.55, z), METAL.darkened(0.15), Vector3(0, 0, 0.35))
	poly.block(Vector3(0.14, 0.12, 2.3), Vector3(tip + 0.14, -0.86, 0), Color(0.85, 0.2, 0.14))
	# Hörner
	for z: float in [-0.4, 0.4]:
		poly.cone(0.05, 0.13, 0.5, Vector3(root - 0.4, TOP + 0.14, z), GOLD, 7, Vector3(0, 0, -PI / 2.0))
