extends Node3D
## Kulissen der Minigolf-Karte „Reichstag“, je Bahn eine (Nummer auf der Karte): Westportal mit Vorplatz,
## Dachterrasse mit der Glaskuppel und Blick über Berlin, das Innere der Kuppel, Poststelle, Abstimmungshalle,
## Plenarsaal. Ursprung = Mitte des Abschlags, gespielt wird nach +z. Alles steht außerhalb der Banden (nur Optik),
## die Plätze derer, die schon eingelocht haben (bei +x neben dem Loch), bleiben frei. Böden liegen knapp unter dem
## Rasen. Achtung: Blick nach +z heißt, +x liegt im Bild links.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Crowd := preload("res://minigames/shared/crowd.gd")

const FLOOR := -0.05
const SAND := Color(0.87, 0.79, 0.64)
const TRIM := Color(0.96, 0.91, 0.8)
const PATH := Color(0.88, 0.82, 0.7)
const GOLD := Color(1.0, 0.76, 0.26)
const RED := Color(0.88, 0.22, 0.24)
const BLACK := Color(0.12, 0.12, 0.15)
const SEAT := Color(0.34, 0.38, 0.86)
const WOOD := Color(0.6, 0.4, 0.25)
const STEEL := Color(0.78, 0.83, 0.88)
const LAWN := Color(0.42, 0.66, 0.3)
const LEAF := Color(0.32, 0.6, 0.28)
const PATINA := Color(0.42, 0.66, 0.58)
const PANE := Color(0.34, 0.5, 0.64)
const LAMP := Color(1.9, 1.4, 0.75)
const CITY_Y := -24.0
## So viele Ringe hoch ist der Eingang der Kuppel (Bahn Glaskuppel)
const DOOR_RINGS := 3

## Oberer Teil des Spiegelkegels (Bahn Glaskuppel); reichstag_look.gd blendet ihn aus, wenn er vor dem Ball steht.
var cone_top: Node3D

static var _glass: Dictionary = {}


func build(number: int) -> void:
	match number:
		0: _forecourt()
		1: _roof()
		2: _dome_inside()
		3: _post_room()
		4: _vote_hall()
		5: _plenary()


## Durchsichtiges Glas, je Farbe ein Material.
static func glass(color: Color) -> StandardMaterial3D:
	if not _glass.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 0.12
		_glass[color] = mat
	return _glass[color]


# --- Bausteine -------------------------------------------------------------------------------------

func _plate(poly: LowPoly, r: Rect2, y: float, color: Color) -> void:
	poly.quad(Vector3(r.position.x, y, r.position.y), Vector3(r.end.x, y, r.position.y), Vector3(r.end.x, y, r.end.y),
			Vector3(r.position.x, y, r.end.y), color)


## Boden als Rahmen um die Bahn herum (unter der Bahn bleibt frei, dort sind Öffnungen).
func _floor_around(poly: LowPoly, outer: Rect2, lane: Rect2, y: float, color: Color) -> void:
	_plate(poly, Rect2(outer.position, Vector2(outer.size.x, lane.position.y - outer.position.y)), y, color)
	_plate(poly, Rect2(outer.position.x, lane.end.y, outer.size.x, outer.end.y - lane.end.y), y, color)
	_plate(poly, Rect2(outer.position.x, lane.position.y, lane.position.x - outer.position.x, lane.size.y), y, color)
	_plate(poly, Rect2(lane.end.x, lane.position.y, outer.end.x - lane.end.x, lane.size.y), y, color)


## Fahnenmast mit wehender Fahne in Schwarz-Rot-Gold.
func _flag(poly: LowPoly, foot: Vector3, high: float, wide: float) -> void:
	poly.cone(0.05 + high * 0.008, 0.04, high, foot, Color(0.94, 0.95, 0.97), 8)
	poly.rock(Vector3.ONE * (0.08 + high * 0.012), foot + Vector3(0, high, 0), GOLD, 0.0, 8)
	const BITS := 6
	var stripe := wide * 0.2
	var down := Vector3(0, -stripe, 0)
	for row in 3:
		var edge: Array[Vector3] = []
		for k in BITS + 1:
			var x := wide * k / BITS
			edge.append(foot + Vector3(0.06 + x, high - 0.15 - row * stripe - x * 0.06, sin(k * 1.1) * 0.05 * x))
		for k in BITS:
			var tone: Color = [BLACK, RED, GOLD][row]
			poly.quad(edge[k], edge[k + 1], edge[k + 1] + down, edge[k] + down, tone)
			poly.quad(edge[k + 1], edge[k], edge[k] + down, edge[k + 1] + down, tone)


## Publikum: je Reihe [von, bis, Reihen, Versatz, Anteil besetzter Plätze].
func _crowd(rows: Array, mood := 0.3) -> void:
	var crowd := Crowd.new()
	add_child(crowd)
	for row: Array in rows:
		crowd.add_rows(row[0], row[1], row[2], row[3], Color.TRANSPARENT, row[4])
	crowd.set_mood(mood)


func _light(at: Vector3, energy: float, reach: float, color := Color(1.0, 0.86, 0.66)) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	add_child(light)


## Balken von a nach b.
func _beam(poly: LowPoly, a: Vector3, b: Vector3, thick: float, color: Color) -> void:
	var span := b - a
	var up := Vector3.UP if absf(span.normalized().y) < 0.98 else Vector3.RIGHT
	poly.box(Vector3(thick, thick, span.length() + thick * 0.4), Transform3D(Basis.looking_at(span.normalized(), up), (a + b) * 0.5), color)


## Fenster in einer Wand, die nach -z schaut: Rahmen, Scheibe, Sprossen, darüber Bogen oder kleiner Giebel.
func _window(poly: LowPoly, at: Vector3, wide: float, high: float, arched: bool, lit: bool) -> void:
	poly.block(Vector3(wide + 0.3, high + 0.25, 0.12), at + Vector3(0, high * 0.5, -0.04), TRIM)
	poly.block(Vector3(wide, high, 0.1), at + Vector3(0, high * 0.5, -0.1), LAMP.darkened(0.2) if lit else PANE, Vector3.ZERO, lit)
	poly.block(Vector3(0.07, high, 0.06), at + Vector3(0, high * 0.5, -0.17), TRIM)
	poly.block(Vector3(wide, 0.07, 0.06), at + Vector3(0, high * 0.62, -0.17), TRIM)
	poly.block(Vector3(wide + 0.55, 0.14, 0.3), at + Vector3(0, -0.1, -0.12), TRIM)
	if arched:
		for k in 5:
			var a := PI * (k + 0.5) / 5.0
			poly.block(Vector3(wide * 0.38, 0.16, 0.22), at + Vector3(cos(a) * wide * 0.56, high + 0.02 + sin(a) * wide * 0.36, -0.1),
					TRIM, Vector3(0, 0, a + PI / 2.0))
	else:
		for s: float in [-1.0, 1.0]:
			poly.block(Vector3(wide * 0.72, 0.13, 0.3), at + Vector3(s * wide * 0.3, high + 0.38, -0.1), TRIM, Vector3(0, 0, -s * 0.42))


## Giebel des Portals: Satteldreieck nach -z mit Tiefe depth.
func _gable(poly: LowPoly, base: Vector3, wide: float, high: float, depth: float, color: Color) -> void:
	var a := base + Vector3(-wide * 0.5, 0, 0)
	var b := base + Vector3(wide * 0.5, 0, 0)
	var top := base + Vector3(0, high, 0)
	var back := Vector3(0, 0, depth)
	poly.tri(b, top, a, color.darkened(0.08))
	poly.quad(a, top, top + back, a + back, PATINA)
	poly.quad(top, b, b + back, top + back, PATINA)
	var slope := atan2(high, wide * 0.5)
	var run := Vector2(wide * 0.5, high).length()
	for s: float in [-1.0, 1.0]:
		poly.block(Vector3(run + 0.3, 0.24, 0.5), base + Vector3(s * wide * 0.25, high * 0.5 + 0.08, -0.1), TRIM, Vector3(0, 0, -s * slope))
	poly.block(Vector3(wide + 0.5, 0.24, 0.5), base + Vector3(0, 0, -0.1), TRIM)
	# Schmuck im Feld: nur Kugeln und Blätter, kein Wappen
	for k in 9:
		var x := (k - 4) * wide * 0.082
		var tall := high * (0.62 - absf(k - 4.0) * 0.12)
		poly.rock(Vector3(0.24, tall * 0.42, 0.16), base + Vector3(x, tall * 0.55, -0.04), TRIM if k % 2 else SAND.lightened(0.12), 0.08, 8)


## Eckturm mit Pfeilern, Fenstern, Türmchen und Fahne; wide breit, bis Höhe top.
func _tower(poly: LowPoly, foot: Vector3, wide: float, top: float) -> void:
	poly.block(Vector3(wide, top, wide), foot + Vector3(0, top * 0.5, 0), SAND)
	for y: float in [0.0, top * 0.62, top - 0.5]:
		poly.block(Vector3(wide + 0.5, 0.35, wide + 0.5), foot + Vector3(0, y + 0.2, 0), TRIM)
	for s: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var corner := foot + Vector3(s * wide * 0.42, top, z * wide * 0.42)
			poly.block(Vector3(0.8, top, 0.8), foot + Vector3(s * wide * 0.47, top * 0.5, z * wide * 0.47), TRIM.darkened(0.05))
			poly.cone(0.5, 0.42, 1.1, corner, TRIM, 8)
			poly.cone(0.55, 0.0, 0.8, corner + Vector3(0, 1.1, 0), PATINA, 8)
	for k in 2:
		var x := (k - 0.5) * wide * 0.38
		_window(poly, foot + Vector3(x, top * 0.24, -wide * 0.5), 0.95, top * 0.22, true, k == 0)
		_window(poly, foot + Vector3(x, top * 0.7, -wide * 0.5), 0.8, top * 0.14, false, k == 1)
	poly.block(Vector3(wide * 0.72, 0.5, wide * 0.72), foot + Vector3(0, top + 0.2, 0), PATINA)
	_flag(poly, foot + Vector3(0, top + 0.4, 0), 4.6, 2.8)


# --- Glaskuppel -----------------------------------------------------------------------------------

## Punkt auf der Kuppelhaut: a = Winkel, v = 0 unten bis 1 am offenen Ring oben.
static func _dome_at(foot: Vector3, radius: float, high: float, a: float, v: float) -> Vector3:
	var u := v * PI * 0.44
	return foot + Vector3(sin(a) * cos(u) * radius, sin(u) * high, cos(a) * cos(u) * radius)


## Stahlgerippe: 24 Rippen, 9 Ringe. door: unten bleibt zum Abschlag hin (-z) ein Eingang frei.
func _dome_ribs(poly: LowPoly, foot: Vector3, radius: float, high: float, door := false) -> void:
	var thick := 0.012 * radius + 0.04
	for k in 24:
		for r in 9:
			var a := _dome_at(foot, radius, high, TAU * k / 24.0, r / 9.0)
			var b := _dome_at(foot, radius, high, TAU * k / 24.0, (r + 1) / 9.0)
			var c := _dome_at(foot, radius, high, TAU * (k + 1) / 24.0, (r + 1) / 9.0)
			var open := door and r < DOOR_RINGS
			if not (open and k == 12):
				_beam(poly, a, b, thick, Color(0.93, 0.96, 1.0))
			if not (open and r < DOOR_RINGS - 1 and (k == 11 or k == 12)):
				_beam(poly, b, c, thick * (1.8 if r == 8 else 0.75), STEEL)


func _dome_glass(foot: Vector3, radius: float, high: float, color: Color, door := false) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 24:
		for r in 9:
			if door and r < DOOR_RINGS and (k == 11 or k == 12):
				continue
			var a := _dome_at(foot, radius, high, TAU * k / 24.0, r / 9.0)
			var b := _dome_at(foot, radius, high, TAU * (k + 1) / 24.0, r / 9.0)
			var c := _dome_at(foot, radius, high, TAU * (k + 1) / 24.0, (r + 1) / 9.0)
			var d := _dome_at(foot, radius, high, TAU * k / 24.0, (r + 1) / 9.0)
			tool.set_normal(((a + c) * 0.5 - foot).normalized())
			for p: Vector3 in [a, c, b, a, d, c]: # von außen zu sehen
				tool.add_vertex(p)
			tool.set_normal((foot - (a + c) * 0.5).normalized())
			for p: Vector3 in [a, b, c, a, c, d]: # von innen
				tool.add_vertex(p)
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = glass(color)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## Wendelrampe innen an der Kuppel mit Geländer und Besuchern; turns Umdrehungen (negativ: andersherum).
func _spiral(poly: LowPoly, foot: Vector3, radius: float, high: float, start: float, wide: float, turns: float) -> void:
	const STEPS := 72
	var edges: Array = []
	for s in STEPS + 1:
		var f := float(s) / STEPS
		var a := start + f * TAU * turns
		var r := radius * cos(asin(f * 0.78)) # oben enger, weil die Kuppel zuläuft
		var way := Vector3(sin(a), 0, cos(a))
		var lift := Vector3(0, 0.1 + f * high * 0.74, 0)
		edges.append([foot + way * r + lift, foot + way * (r - wide) + lift])
	for k in STEPS:
		var out0: Vector3 = edges[k][0]
		var in0: Vector3 = edges[k][1]
		var out1: Vector3 = edges[k + 1][0]
		var in1: Vector3 = edges[k + 1][1]
		var tone := Color(0.95, 0.96, 0.98).darkened(0.06 * (k % 2))
		poly.quad(out0, out1, in1, in0, tone)
		poly.quad(in0, in1, out1, out0, tone.darkened(0.12))
		var rail := Vector3(0, 0.55, 0)
		_beam(poly, in0 + rail, in1 + rail, 0.06, GOLD)
		if k % 2 == 0:
			_beam(poly, in0, in0 + rail, 0.04, STEEL)
		if k % 5 == 2: # Besucher
			var at := (out0 + in0) * 0.5
			var shirt: Color = [RED, GOLD, SEAT, Color(0.4, 0.75, 0.5), Color.WHITE][(k / 5) % 5]
			poly.block(Vector3(0.26, 0.62, 0.2), at + Vector3(0, 0.36, 0), shirt)
			poly.rock(Vector3.ONE * 0.15, at + Vector3(0, 0.82, 0), Color(0.9, 0.7, 0.55), 0.0, 7)


## Die ganze Kuppel von außen: Tambour, Gerippe, Glas, innen zwei Wendelrampen und der Spiegelkegel.
func _dome(base: Vector3, radius: float) -> void:
	var poly := LowPoly.new(61)
	poly.cone(radius * 1.12, radius * 1.12, 0.5, base, TRIM, 32)
	poly.cone(radius * 1.04, radius * 1.04, 0.7, base + Vector3(0, 0.5, 0), STEEL, 32)
	var foot := base + Vector3(0, 1.2, 0)
	var high := radius * 0.98
	_dome_ribs(poly, foot, radius, high)
	_spiral(poly, foot, radius * 0.95, high, 0.0, 1.0, 1.4)
	_spiral(poly, foot, radius * 0.95, high, PI, 1.0, 1.4)
	poly.cone(radius * 0.14, radius * 0.38, high * 0.86, foot, Color(0.86, 0.94, 1.0), 16)
	for k in 16: # Spiegelstreifen
		var way := Vector3(sin(TAU * k / 16.0), 0, cos(TAU * k / 16.0)) * radius
		_beam(poly, foot + way * 0.145, foot + way * 0.385 + Vector3(0, high * 0.86, 0), 0.12, Color(0.55, 0.72, 0.86))
	poly.commit(self)
	_dome_glass(foot, radius, high, Color(0.7, 0.9, 1.0, 0.2))


## Berlin rundum, weit unten: Tiergarten, Spree, Häuserblocks, Fernsehturm, Brandenburger Tor.
func _city(ground: float) -> void:
	var poly := LowPoly.new(62)
	var rng := poly.rng
	_plate(poly, Rect2(-260, -220, 520, 312), ground, LAWN.darkened(0.08))
	_plate(poly, Rect2(-260, 92, 520, 14), ground, Color(0.3, 0.58, 0.78)) # Spree
	_plate(poly, Rect2(-260, 106, 520, 190), ground, Color(0.62, 0.62, 0.6))
	for x: float in [-60.0, 0.0, 70.0]: # Brücken und Straßen
		_plate(poly, Rect2(x - 4.0, 72, 8, 200), ground + 0.4, Color(0.72, 0.7, 0.66))
	_plate(poly, Rect2(-260, 68, 520, 8), ground + 0.3, Color(0.72, 0.7, 0.66))
	for i in 130:
		var at := Vector3(rng.randf_range(-150, 150), ground, rng.randf_range(112, 210))
		var size := Vector3(rng.randf_range(7, 14), rng.randf_range(7, 17), rng.randf_range(7, 13))
		var wall: Color = [Color(0.93, 0.85, 0.7), Color(0.9, 0.68, 0.52), Color(0.82, 0.86, 0.88), Color(0.96, 0.92, 0.82), Color(0.78, 0.5, 0.42)][i % 5]
		poly.block(size, at + Vector3(0, size.y * 0.5, 0), wall)
		poly.block(Vector3(size.x * 0.92, 1.6, size.z * 0.92), at + Vector3(0, size.y + 0.7, 0), Color(0.68, 0.34, 0.28).darkened(rng.randf() * 0.3))
		for row in int(size.y / 3.2):
			poly.block(Vector3(size.x * 0.86, 1.1, 0.2), at + Vector3(0, 2.0 + row * 3.1, -size.z * 0.5), PANE if (i + row) % 3 else GOLD.darkened(0.1))
	# Fernsehturm
	var tv := Vector3(48, ground, 175)
	poly.cone(4.0, 1.5, 58.0, tv, Color(0.86, 0.88, 0.9), 12)
	poly.rock(Vector3.ONE * 6.0, tv + Vector3(0, 61, 0), STEEL, 0.0, 14)
	poly.cone(1.2, 0.8, 9.0, tv + Vector3(0, 66, 0), Color(0.9, 0.92, 0.94), 8)
	for k in 8:
		poly.cone(0.7 - k * 0.06, 0.66 - k * 0.06, 2.4, tv + Vector3(0, 75 + k * 2.4, 0), RED if k % 2 == 0 else Color.WHITE, 8)
	# Brandenburger Tor
	var gate := Vector3(-62, ground, 84)
	for k in 6:
		poly.cone(1.1, 1.0, 12.0, gate + Vector3((k - 2.5) * 4.2, 0, 0), SAND, 10)
	poly.block(Vector3(26, 3.4, 7), gate + Vector3(0, 13.6, 0), SAND)
	poly.block(Vector3(16, 2.4, 6), gate + Vector3(0, 16.4, 0), TRIM)
	for k in 4: # Gespann
		poly.rock(Vector3(0.6, 1.2, 1.5), gate + Vector3((k - 1.5) * 1.6, 18.8, -1.0), PATINA, 0.1, 7)
	poly.rock(Vector3(1.0, 2.0, 0.9), gate + Vector3(0, 19.6, 1.4), PATINA, 0.05, 8)
	poly.commit(self, false)
	poly = LowPoly.new(63)
	for i in 150: # Tiergarten
		var a := poly.rng.randf() * TAU
		var far := poly.rng.randf_range(46, 120)
		var tall := poly.rng.randf_range(7.0, 12.0)
		var at := Vector3(cos(a) * far, ground, 20.0 + sin(a) * far)
		if at.z < 62.0:
			poly.tree(at, tall, LEAF.lightened(poly.rng.randf() * 0.14))
	poly.commit(self, false)


# --- 0 Westportal ----------------------------------------------------------------------------------

func _forecourt() -> void:
	var poly := LowPoly.new(64)
	var rng := poly.rng
	_plate(poly, Rect2(-120, -90, 240, 230), FLOOR - 0.06, LAWN)
	_plate(poly, Rect2(-12, -14, 24, 34), FLOOR - 0.01, PATH)
	_plate(poly, Rect2(-46, -14, 92, 5), FLOOR - 0.02, PATH)
	_plate(poly, Rect2(-34, 19, 68, 24), FLOOR, SAND.darkened(0.08)) # Vorplatz des Gebäudes
	for side: float in [-1.0, 1.0]:
		for k in 5: # Mähstreifen
			_plate(poly, Rect2(side * 26.0 - 9.0, -8.0 + k * 5.2, 18, 2.6), FLOOR - 0.03, LAWN.lightened(0.1))
		poly.block(Vector3(0.9, 0.8, 26), Vector3(side * 12.8, 0.35, 5.5), Color(0.24, 0.5, 0.24))
		for k in 40: # Hecke
			poly.rock(Vector3(0.5, 0.3, 0.42), Vector3(side * 12.8 + rng.randf_range(-0.12, 0.12), 0.75, -7.0 + k * 0.64), LEAF.lightened(rng.randf() * 0.1), 0.12, 6)
		poly.block(Vector3(1.3, 0.14, 26), Vector3(side * 14.3, 0.02, 5.5), Color(0.42, 0.28, 0.2))
		for k in 60: # Blumenbeet
			var tone: Color = [RED, GOLD, Color.WHITE][(k / 5) % 3]
			poly.rock(Vector3(0.24, 0.2, 0.24), Vector3(side * 14.3 + rng.randf_range(-0.45, 0.45), 0.25, -7.2 + k * 0.43), tone, 0.12, 5)
		for k in 4:
			poly.lamp(Vector3(side * 11.4, FLOOR, -8.0 + k * 9.0), 3.6, Color(0.22, 0.27, 0.32), LAMP)
		_flag(poly, Vector3(side * 17.0 - 1.5, FLOOR, 13.0), 9.5, 4.2)
		for k in 3: # Bänke
			var at := Vector3(side * 10.6, FLOOR, -3.5 + k * 9.0)
			poly.block(Vector3(0.55, 0.09, 1.8), at + Vector3(0, 0.5, 0), WOOD.lightened(0.12))
			poly.block(Vector3(0.09, 0.5, 1.8), at + Vector3(side * 0.28, 0.85, 0), WOOD.lightened(0.05))
			for z: float in [-0.7, 0.7]:
				poly.block(Vector3(0.5, 0.5, 0.1), at + Vector3(0, 0.25, z), BLACK)
		for k in 16:
			poly.tree(Vector3(side * rng.randf_range(22, 44), FLOOR, rng.randf_range(-34, 26)), rng.randf_range(5.0, 8.0), LEAF.lightened(rng.randf() * 0.14))
	for k in 26:
		poly.tree(Vector3(-52 + k * 4.2 + rng.randf_range(-1, 1), FLOOR, -34 + rng.randf_range(-8, 6)), rng.randf_range(6.0, 9.0), LEAF.lightened(rng.randf() * 0.1))
	poly.commit(self)
	_facade()
	_dome(Vector3(0, 9.6, 58), 11.0)
	_crowd([[Vector3(8.8, FLOOR, 4), Vector3(8.8, FLOOR, 17), 1, Vector3(0.9, 0, 0), 0.6],
			[Vector3(-8.0, FLOOR, 18), Vector3(-8.0, FLOOR, 3), 2, Vector3(-0.9, 0, 0), 0.55]])


## Westfront: Portal mit sechs Säulen (die stehen auf der Bahn), Giebel und Inschrift, Seitenflügel, Ecktürme.
func _facade() -> void:
	const Z := 34.0
	# Gebälk, Giebel und Decke über den Säulen werfen keinen Schatten auf das Loch
	var poly := LowPoly.new(65)
	poly.block(Vector3(12.8, 1.0, 1.3), Vector3(0, 5.2, 20.5), SAND)
	poly.block(Vector3(13.3, 0.2, 1.6), Vector3(0, 5.8, 20.5), TRIM)
	_gable(poly, Vector3(0, 6.0, 19.9), 13.0, 2.1, 14.0, SAND)
	for x: float in [-6.2, 6.2]:
		poly.block(Vector3(0.5, 1.0, 13.0), Vector3(x, 5.2, 27.3), SAND)
	poly.block(Vector3(12.4, 0.2, 13.0), Vector3(0, 4.8, 27.3), TRIM)
	for k in 5:
		poly.block(Vector3(12.0, 0.14, 0.3), Vector3(0, 4.65, 22.6 + k * 2.4), SAND.darkened(0.12))
	poly.commit(self, false)
	poly = LowPoly.new(66)
	# Mittelbau: drei Portale hinter dem Loch
	poly.block(Vector3(15.0, 9.2, 6.0), Vector3(0, 4.6, Z + 3.0), SAND)
	for k in 3:
		var x := (k - 1) * 4.4
		poly.block(Vector3(2.7, 3.7, 0.2), Vector3(x, 1.85, Z - 0.05), TRIM)
		poly.block(Vector3(2.2, 3.3, 0.2), Vector3(x, 1.65, Z - 0.14), WOOD.darkened(0.25))
		for s: float in [-0.5, 0.5]:
			poly.block(Vector3(0.75, 2.4, 0.1), Vector3(x + s, 1.75, Z - 0.26), LAMP.darkened(0.15), Vector3.ZERO, true)
			poly.block(Vector3(0.08, 0.5, 0.1), Vector3(x + s * 0.2, 1.4, Z - 0.3), GOLD)
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.9, 4.7, 0.5), Vector3(side * 6.7, 2.35, Z - 0.2), TRIM)
		# Seitenflügel: Quadersockel, hohe Bogenfenster, Halbsäulen, Obergeschoss, Balustrade
		var middle := side * 16.0
		poly.block(Vector3(17.5, 8.4, 6.0), Vector3(middle, 4.2, Z + 4.0), SAND)
		poly.block(Vector3(17.7, 1.5, 6.3), Vector3(middle, 0.75, Z + 4.0), SAND.darkened(0.16))
		for row in 3:
			poly.block(Vector3(17.8, 0.05, 6.4), Vector3(middle, 0.4 + row * 0.42, Z + 4.0), SAND.darkened(0.3))
		for y: float in [5.55, 8.3]:
			poly.block(Vector3(17.9, 0.3, 6.6), Vector3(middle, y, Z + 4.0), TRIM)
		for k in 5:
			var x := middle + (k - 2) * 3.2
			_window(poly, Vector3(x, 2.0, Z + 1.0), 1.5, 2.6, true, k % 3 == 0)
			_window(poly, Vector3(x, 6.15, Z + 1.0), 1.2, 1.3, false, k % 2 == 0)
		for k in 6:
			var x := middle + (k - 2.5) * 3.2
			poly.cone(0.3, 0.26, 3.7, Vector3(x, 1.6, Z + 0.85), TRIM, 10)
			poly.block(Vector3(0.8, 0.2, 0.6), Vector3(x, 5.35, Z + 0.8), TRIM)
			poly.block(Vector3(0.45, 0.9, 0.45), Vector3(x, 8.9, Z + 1.0), TRIM)
		for k in 26:
			poly.cone(0.1, 0.1, 0.55, Vector3(middle - 8.0 + k * 0.64, 8.45, Z + 1.0), TRIM, 5)
		poly.block(Vector3(17.6, 0.16, 0.4), Vector3(middle, 9.1, Z + 1.0), TRIM)
		_tower(poly, Vector3(side * 28.6, FLOOR, Z + 3.6), 7.6, 12.0)
		# Podeste mit Buchskugeln neben dem Portal
		poly.block(Vector3(2.8, 0.9, 1.2), Vector3(side * 10.8, 0.4, 20.5), TRIM)
		poly.rock(Vector3(0.9, 0.8, 0.9), Vector3(side * 10.8, 1.5, 20.5), LEAF, 0.12, 8)
	poly.block(Vector3(60, 0.3, 26), Vector3(0, 8.3, Z + 18.0), Color(0.6, 0.64, 0.62)) # Dach
	poly.block(Vector3(26, 1.2, 26), Vector3(0, 9.0, 58), SAND)
	poly.commit(self)
	# Die bekannte Inschrift im Gebälk
	var words := Label3D.new()
	words.text = "DEM DEUTSCHEN VOLKE"
	words.font = PartyTheme.TitleFont
	words.font_size = 96
	words.outline_size = 0
	words.pixel_size = 0.0068
	words.modulate = Color(0.32, 0.24, 0.16)
	words.position = Vector3(0, 5.2, 19.83)
	words.rotation.y = PI
	add_child(words)
	_light(Vector3(0, 3.8, 27), 1.4, 11.0)


# --- 1 Dachterrasse --------------------------------------------------------------------------------

func _roof() -> void:
	var poly := LowPoly.new(67)
	var roof := Rect2(-30, -16, 60, 84)
	const SEAM := Color(0.64, 0.62, 0.58)
	_floor_around(poly, roof, Rect2(-6, 0, 12, 31), FLOOR, Color(0.8, 0.78, 0.72))
	for side: float in [-1.0, 1.0]:
		for k in 14: # Plattenfugen
			_plate(poly, Rect2(side * 18.2 - 11.8, -13.0 + k * 6.0, 23.6, 0.08), FLOOR + 0.012, SEAM)
		for k in 8:
			_plate(poly, Rect2(side * (7.0 + k * 3.0), roof.position.y, 0.08, roof.size.y), FLOOR + 0.012, SEAM)
		# Außenmauer und Brüstung mit Balustern
		poly.block(Vector3(0.6, 24, 84), Vector3(side * 30.0, -12.1, 26), SAND)
		poly.block(Vector3(0.5, 0.18, 84), Vector3(side * 29.7, 1.05, 26), TRIM)
		for k in 60:
			poly.cone(0.14, 0.14, 1.0, Vector3(side * 29.7, 0, -15 + k * 1.38), TRIM, 5)
		for z: float in [-11.0, 62.0]:
			_tower(poly, Vector3(side * 25.0, FLOOR, z), 8.0, 7.0)
		for k in 6: # Solarfelder in Reihen
			var field := Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(side * 17.5, 0.76, 1.0 + k * 4.4))
			poly.box(Vector3(8.4, 0.12, 2.2), field, Color(0.93, 0.95, 0.98))
			for n in 6:
				for row: float in [-0.5, 0.5]:
					poly.box(Vector3(1.26, 0.14, 0.92), field * Transform3D(Basis(), Vector3(-3.45 + n * 1.38, 0.01, row)), Color(0.12, 0.28, 0.66).lightened(0.06 * (n % 2)))
			for x: float in [-3.6, 3.6]:
				poly.block(Vector3(0.12, 0.7, 0.12), Vector3(side * 17.5 + x, 0.35, 1.0 + k * 4.4), STEEL.darkened(0.3))
		for k in 3: # Dachcafé: Sonnenschirme und Tische
			_parasol(poly, Vector3(side * 10.2, FLOOR, (1.0 if side > 0.0 else 3.0) + k * 7.5), [RED, GOLD, SEAT][k])
	for z: float in [-15.7, 67.7]:
		poly.block(Vector3(60, 0.18, 0.5), Vector3(0, 1.05, z), TRIM)
		for k in 43:
			poly.cone(0.14, 0.14, 1.0, Vector3(-29 + k * 1.38, 0, z), TRIM, 5)
	poly.block(Vector3(60, 24, 0.6), Vector3(0, -12.1, 68), SAND)
	poly.commit(self)
	_dome(Vector3(0, FLOOR, 47.0), 11.5)
	_city(CITY_Y)
	_crowd([[Vector3(8.6, FLOOR, 8), Vector3(8.6, FLOOR, 20), 1, Vector3(0.9, 0, 0), 0.4],
			[Vector3(-8.0, FLOOR, 26), Vector3(-8.0, FLOOR, 10), 1, Vector3(-0.9, 0, 0), 0.5]])


func _parasol(poly: LowPoly, at: Vector3, color: Color) -> void:
	poly.cone(0.05, 0.05, 2.3, at, Color.WHITE, 6)
	for n in 8:
		var p := at + Vector3(cos(TAU * n / 8.0) * 1.3, 2.0, sin(TAU * n / 8.0) * 1.3)
		var q := at + Vector3(cos(TAU * (n + 1) / 8.0) * 1.3, 2.0, sin(TAU * (n + 1) / 8.0) * 1.3)
		var tone := color if n % 2 else Color.WHITE
		poly.tri(p, q, at + Vector3(0, 2.55, 0), tone)
		poly.tri(q, p, at + Vector3(0, 2.5, 0), tone.darkened(0.2))
	poly.cone(0.5, 0.5, 0.06, at + Vector3(0, 0.75, 0), Color.WHITE, 12)
	for s: float in [-0.85, 0.85]:
		poly.block(Vector3(0.42, 0.45, 0.42), at + Vector3(s, 0.22, 0), WOOD.lightened(0.1))
		poly.cone(0.06, 0.07, 0.14, at + Vector3(s * 0.3, 0.81, 0.1), RED if s < 0.0 else Color.WHITE, 8)


# --- 2 Glaskuppel ----------------------------------------------------------------------------------

func _dome_inside() -> void:
	const R := 15.0
	var c := Vector3(0, FLOOR, 17)
	var poly := LowPoly.new(68)
	# Boden als Ringe um die Bahn: heller Umgang in der Kuppel, draußen die Dachterrasse
	for k in 48:
		var a := Vector3(sin(TAU * k / 48.0), 0, cos(TAU * k / 48.0))
		var b := Vector3(sin(TAU * (k + 1) / 48.0), 0, cos(TAU * (k + 1) / 48.0))
		for ring: Array in [[8.4, 12.4, Color(0.9, 0.92, 0.95)], [12.4, R, Color(0.74, 0.78, 0.84)], [R, 46.0, Color(0.8, 0.78, 0.72)]]:
			poly.quad(c + a * ring[0], c + b * ring[0], c + b * ring[1], c + a * ring[1], (ring[2] as Color).darkened(0.04 * (k % 2)))
	for k: int in [-5, -4, -2, 0, 2, 4, 5]: # Bänke im Umgang
		var turn := Basis(Vector3.UP, k * 0.42)
		var at := c + turn * Vector3(0, 0, 11.3)
		if at.x > 0.0 and at.z > 17.0 and at.z < 27.0:
			continue # hier stehen die, die schon eingelocht haben
		poly.box(Vector3(1.9, 0.14, 0.55), Transform3D(turn, at + Vector3(0, 0.45, 0)), WOOD.lightened(0.2))
		for s: float in [-0.7, 0.7]:
			poly.box(Vector3(0.12, 0.42, 0.45), Transform3D(turn, at + turn * Vector3(s, 0.2, 0)), STEEL.darkened(0.3))
	_dome_ribs(poly, c, R, 13.5, true)
	_spiral(poly, c, R - 0.5, 14.5, deg_to_rad(150.0), 1.5, -0.95)
	for side: float in [-1.0, 1.0]: # Ecktürme draußen
		_tower(poly, Vector3(side * 27.0, FLOOR, -12.0), 8.0, 7.0)
		_tower(poly, Vector3(side * 27.0, FLOOR, 50.0), 8.0, 7.0)
	poly.commit(self)
	_dome_glass(c, R + 0.1, 13.6, Color(0.7, 0.9, 1.0, 0.14), true)
	# Spiegelkegel über dem Pfosten in der Mitte, nach oben breiter
	cone_top = Node3D.new()
	cone_top.position = c
	add_child(cone_top)
	var cone := LowPoly.new(69)
	for r in 7:
		var y := 0.85 + r * 1.5
		var low := 1.05 + r * r * 0.055
		var top := 1.05 + (r + 1) * (r + 1) * 0.055
		for k in 20:
			var a := Vector3(sin(TAU * k / 20.0), 0, cos(TAU * k / 20.0))
			var b := Vector3(sin(TAU * (k + 1) / 20.0), 0, cos(TAU * (k + 1) / 20.0))
			var tone: Color = [Color(0.95, 0.98, 1.0), Color(0.68, 0.84, 0.95), Color(0.82, 0.92, 1.0)][(k + r) % 3]
			var up := Vector3(0, y, 0)
			var higher := Vector3(0, y + 1.44, 0)
			cone.quad(a * low + up, a * top + higher, b * top + higher, b * low + up, tone)
	cone.commit(cone_top)
	_city(CITY_Y + 10.0) # höher, damit die Dächer über die Dachkante schauen
	_crowd([[Vector3(-10.6, FLOOR, 22), Vector3(-10.6, FLOOR, 12), 1, Vector3(-0.9, 0, 0), 0.5]])
	# Licht aus dem Plenarsaal unter den Öffnungen
	_light(Vector3(-3.2, -2.5, 17), 1.6, 6.0)
	_light(Vector3(3.2, -2.5, 17), 1.6, 6.0)


# --- Räume drinnen ---------------------------------------------------------------------------------

## Raum um die Bahn: Boden, Wände mit Sockel und Pfeilern. Wände und Decke werfen keinen Schatten, es bleibt taghell.
func _room(lane: Rect2, half: float, high: float, wall: Color, panel: Color, ground: Color) -> Rect2:
	var room := Rect2(-half, -10.0, half * 2.0, lane.size.y + 19.0)
	var mid := room.get_center().y
	var brass := GOLD.darkened(0.06)
	var poly := LowPoly.new(70)
	_floor_around(poly, room, lane, FLOOR, ground)
	for side: float in [-1.0, 1.0]:
		for k in int(half): # Streifen im Boden
			var x := side * (lane.end.x + 0.6 + k * 1.2)
			if absf(x) < half - 0.4:
				_plate(poly, Rect2(x - 0.3, room.position.y, 0.6, room.size.y), FLOOR + 0.012, ground.darkened(0.08))
		poly.block(Vector3(0.4, high, room.size.y), Vector3(side * (half + 0.2), high * 0.5, mid), wall)
		poly.block(Vector3(0.55, 1.5, room.size.y), Vector3(side * (half + 0.15), 0.75, mid), panel)
		poly.block(Vector3(0.7, 0.12, room.size.y), Vector3(side * (half + 0.15), 1.52, mid), brass)
		poly.block(Vector3(0.9, 0.4, room.size.y), Vector3(side * half, high - 0.2, mid), TRIM)
		var count := int(room.size.y / 6.0)
		for k in count + 1:
			poly.block(Vector3(0.7, high, 0.9), Vector3(side * (half - 0.05), high * 0.5, room.position.y + 0.5 + k * (room.size.y - 1.0) / count), TRIM)
	for z: float in [room.position.y, room.end.y]:
		poly.block(Vector3(half * 2.0, high, 0.4), Vector3(0, high * 0.5, z), wall)
		poly.block(Vector3(half * 2.0, 1.5, 0.55), Vector3(0, 0.75, z), panel)
		poly.block(Vector3(half * 2.0, 0.12, 0.7), Vector3(0, 1.52, z), brass)
	poly.commit(self, false)
	return room


## Decke mit Balken und Lichtfeldern.
func _ceiling(room: Rect2, high: float, color: Color) -> void:
	var poly := LowPoly.new(71)
	poly.block(Vector3(room.size.x, 0.3, room.size.y), Vector3(0, high + 0.15, room.get_center().y), color)
	for k in int(room.size.y / 5.0):
		var z := room.position.y + 2.5 + k * 5.0
		poly.block(Vector3(room.size.x, 0.35, 0.35), Vector3(0, high - 0.12, z + 2.5), color.darkened(0.12))
		for x: float in [-0.31, 0.0, 0.31]:
			poly.block(Vector3(2.4, 0.08, 1.4), Vector3(x * room.size.x, high - 0.05, z), LAMP, Vector3.ZERO, true)
	poly.commit(self, false)
	for k in 3:
		_light(Vector3(0, high - 1.0, room.position.y + room.size.y * (k + 0.5) / 3.0), 1.3, 15.0)


## Hohes Fenster in der Seitenwand (side -1 links, 1 rechts).
func _side_window(poly: LowPoly, x: float, z: float, side: float, low: float, high: float) -> void:
	poly.block(Vector3(0.16, high + 0.3, 2.3), Vector3(x, low + high * 0.5, z), TRIM)
	poly.block(Vector3(0.2, high, 2.0), Vector3(x - side * 0.02, low + high * 0.5, z), Color(0.72, 1.0, 1.35), Vector3.ZERO, true)
	poly.block(Vector3(0.26, high, 0.09), Vector3(x - side * 0.03, low + high * 0.5, z), TRIM)
	for k: float in [0.33, 0.66]:
		poly.block(Vector3(0.26, 0.09, 2.0), Vector3(x - side * 0.03, low + high * k, z), TRIM)


# --- 3 Rohrpost ------------------------------------------------------------------------------------

func _post_room() -> void:
	var room := _room(Rect2(-6, 0, 12, 30), 11.5, 6.4, Color(0.95, 0.88, 0.7), WOOD, Color(0.72, 0.5, 0.32))
	_ceiling(room, 6.4, Color(0.96, 0.93, 0.86))
	var poly := LowPoly.new(72)
	var pipes: Array[Color] = [Color(1.0, 0.72, 0.16), Color(0.24, 0.56, 0.95), RED]
	for side: float in [-1.0, 1.0]:
		for n in 4:
			_letter_shelf(poly, Vector3(side * 11.0, 0, -2.5 + n * 9.2), side)
		for n in 5: # Pakettürme und Postsäcke (bei +x neben dem Loch bleibt frei)
			var at := Vector3(side * 8.9, FLOOR, 1.5 + n * 4.6)
			if side > 0.0 and at.z > 19.0:
				continue
			for k in 3:
				if n % 2:
					var spot := at + Vector3(0.3 * (k - 1), 0.45, 0.5 * (k - 1))
					poly.rock(Vector3(0.55, 0.6, 0.5), spot, Color(0.85, 0.76, 0.56).darkened(0.06 * k), 0.1, 8)
					poly.cone(0.14, 0.22, 0.2, spot + Vector3(0, 0.53, 0), Color(0.85, 0.76, 0.56), 7)
				else:
					var size := 1.15 - k * 0.28
					var spot := at + Vector3(0, 0.3 + k * 0.6, 0)
					var turn := Vector3(0, k * 0.4 + n, 0)
					poly.block(Vector3(size, 0.6, size), spot, [Color(0.82, 0.6, 0.38), GOLD, RED][(k + n) % 3], turn)
					poly.block(Vector3(size + 0.03, 0.61, 0.12), spot, Color(0.98, 0.95, 0.88), turn)
		for k in 4: # Rohrbündel an der Wand
			for n in 3:
				var foot := Vector3(side * 10.9, 0, room.position.y + 3.0 + k * 13.0 + n * 0.45)
				poly.cone(0.16, 0.16, 6.4, foot, pipes[n], 10)
				for y in 4:
					poly.cone(0.21, 0.21, 0.12, foot + Vector3(0, 0.8 + y * 1.6, 0), GOLD, 10)
	for n in 3: # Rohre quer unter der Decke
		for z: float in [-4.0, 9.0, 22.0, 35.0]:
			poly.cone(0.16, 0.16, 22.0, Vector3(11.0, 5.5, z + n * 0.45), pipes[n], 10, Vector3(0, 0, PI / 2.0))
	# Schalttafeln und Uhr an der Stirnwand
	var back := room.end.y - 0.4
	poly.cone(1.15, 1.15, 0.2, Vector3(0, 4.3, back), GOLD, 24, Vector3(-PI / 2.0, 0, 0))
	poly.cone(1.0, 1.0, 0.08, Vector3(0, 4.3, back - 0.2), Color(0.99, 0.98, 0.94), 24, Vector3(-PI / 2.0, 0, 0))
	for k in 12:
		var a := TAU * k / 12.0
		poly.block(Vector3(0.06, 0.16, 0.05), Vector3(sin(a) * 0.82, 4.3 + cos(a) * 0.82, back - 0.3), BLACK, Vector3(0, 0, -a))
	poly.block(Vector3(0.08, 0.6, 0.05), Vector3(0.17, 4.55, back - 0.33), BLACK, Vector3(0, 0, -0.6))
	poly.block(Vector3(0.06, 0.78, 0.05), Vector3(-0.31, 4.52, back - 0.35), RED, Vector3(0, 0, 0.95))
	for k in 6:
		var x := (k - 2.5) * 2.6
		poly.block(Vector3(2.3, 2.2, 0.5), Vector3(x, 1.1, back - 0.1), WOOD.darkened(0.1))
		for n in 6:
			poly.block(Vector3(0.2, 0.2, 0.1), Vector3(x - 0.7 + (n % 3) * 0.7, 1.3 + (n / 3) * 0.45, back - 0.4),
					[Color(0.5, 1.8, 0.7), LAMP, Color(1.9, 0.6, 0.5)][(n + k) % 3], Vector3.ZERO, true)
	poly.commit(self)


## Sortierregal voller Briefe an der Seitenwand.
func _letter_shelf(poly: LowPoly, at: Vector3, side: float) -> void:
	var paper: Array[Color] = [Color(0.98, 0.96, 0.9), Color(0.96, 0.82, 0.5), Color(0.62, 0.78, 0.96), Color(0.95, 0.62, 0.58)]
	poly.block(Vector3(0.7, 3.4, 5.4), at + Vector3(0, 1.7, 0), WOOD.darkened(0.2))
	poly.block(Vector3(0.85, 0.12, 5.6), at + Vector3(0, 3.45, 0), GOLD.darkened(0.1))
	for row in 5:
		for k in 7:
			var spot := at + Vector3(-side * 0.33, 0.45 + row * 0.62, -2.3 + k * 0.76)
			poly.block(Vector3(0.1, 0.5, 0.64), spot, WOOD.darkened(0.5))
			for m in poly.rng.randi_range(0, 4):
				poly.block(Vector3(0.3, 0.3 + 0.08 * (m % 2), 0.05), spot + Vector3(-side * 0.02, -0.06, -0.2 + m * 0.1), paper[(k + m + row) % 4], Vector3(0.12 * (m % 2), 0, 0))


# --- 4 Hammelsprung --------------------------------------------------------------------------------

func _vote_hall() -> void:
	var room := _room(Rect2(-6, 0, 12, 32), 12.5, 7.4, Color(0.97, 0.93, 0.84), WOOD.darkened(0.15), Color(0.86, 0.8, 0.7))
	_ceiling(room, 7.4, Color(0.98, 0.96, 0.9))
	var poly := LowPoly.new(73)
	for side: float in [-1.0, 1.0]:
		for k in 7:
			_side_window(poly, side * 12.45, room.position.y + 3.6 + k * 7.1, side, 2.0, 4.2)
		for k in 7: # Kordel, dahinter warten die Schafe
			var at := Vector3(side * 8.5, FLOOR, 1.0 + k * 3.4)
			poly.cone(0.2, 0.2, 0.06, at, GOLD, 12)
			poly.cone(0.05, 0.05, 0.95, at, GOLD, 8)
			poly.rock(Vector3.ONE * 0.1, at + Vector3(0, 1.0, 0), GOLD, 0.0, 8)
			for n in (6 if k < 6 else 0):
				var f := (n + 0.5) / 6.0
				poly.rock(Vector3(0.06, 0.06, 0.32), at + Vector3(0, 0.88 - sin(f * PI) * 0.28, f * 3.4), RED, 0.0, 6)
		for k in 6:
			_sheep(poly, Vector3(side * (10.0 + 0.7 * (k % 2)), FLOOR, 2.4 + k * 3.1), side * (0.9 + 0.25 * (k % 3)), k)
		# Wahlurnen neben den Türen
		var urn := Vector3(side * 7.4, FLOOR, 12.7)
		poly.block(Vector3(1.0, 1.0, 1.0), urn + Vector3(0, 0.5, 0), Color(0.8, 0.84, 0.9))
		poly.block(Vector3(1.1, 0.12, 1.1), urn + Vector3(0, 1.05, 0), SEAT)
		poly.block(Vector3(0.6, 0.02, 0.1), urn + Vector3(0, 1.12, 0), BLACK)
		poly.block(Vector3(0.4, 0.3, 0.02), urn + Vector3(0, 1.22, 0), Color.WHITE, Vector3(0.1, 0, 0.1))
		_flag(poly, Vector3(side * 8.4, FLOOR, 38.6), 5.0, 2.4)
	# Goldener Hammel auf einem Sockel hinter dem Loch
	var ram := Vector3(4.6, FLOOR, 36.6)
	poly.block(Vector3(2.6, 1.0, 3.0), ram + Vector3(0, 0.5, 0), TRIM)
	poly.block(Vector3(2.8, 0.14, 3.2), ram + Vector3(0, 1.05, 0), GOLD)
	_sheep(poly, ram + Vector3(0, 1.1, 0), 0.4, 0, 1.7, true)
	poly.commit(self)


## Schaf, schaut nach -z (turn dreht nach links); golden = Hammel mit Hörnern als Standbild.
func _sheep(poly: LowPoly, at: Vector3, turn: float, pick: int, size := 1.0, golden := false) -> void:
	var base := Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), at)
	var wool := GOLD if golden else Color(0.98, 0.97, 0.93)
	var face := GOLD.darkened(0.2) if golden else Color(0.25, 0.22, 0.24)
	for k in 11:
		var a := k * 2.4
		poly.rock(Vector3(0.3, 0.28, 0.3) * size, base * Vector3(cos(a) * 0.24, 0.72 + 0.13 * sin(a * 1.7), -0.36 + k * 0.075), wool, 0.12, 7)
	for x: float in [-0.2, 0.2]:
		for z: float in [-0.3, 0.32]:
			poly.box(Vector3(0.12, 0.5, 0.12), base * Transform3D(Basis(), Vector3(x, 0.25, z)), face)
		poly.box(Vector3(0.24, 0.08, 0.12), base * Transform3D(Basis(Vector3.BACK, -x * 1.6), Vector3(x * 1.35, 1.04, -0.62)), face)
		poly.box(Vector3(0.09, 0.1, 0.04), base * Transform3D(Basis(), Vector3(x * 0.5, 1.04, -0.9)), Color.WHITE)
		poly.box(Vector3(0.045, 0.06, 0.05), base * Transform3D(Basis(), Vector3(x * 0.5, 1.03, -0.91)), BLACK)
		if golden:
			for k in 6:
				var a := k * 0.8
				poly.rock(Vector3.ONE * (0.11 - k * 0.01) * size, base * Vector3(x * (1.5 + k * 0.12), 1.12 + sin(a) * 0.17, -0.5 + (1.0 - cos(a)) * 0.15), TRIM, 0.0, 7)
	poly.rock(Vector3(0.17, 0.2, 0.27) * size, base * Vector3(0, 0.98, -0.66), face, 0.0, 8)
	poly.rock(Vector3(0.2, 0.14, 0.18) * size, base * Vector3(0, 1.17, -0.56), wool, 0.12, 7)
	if not golden and pick % 3 == 0: # Schleife
		poly.box(Vector3(0.3, 0.12, 0.06), base * Transform3D(Basis(), Vector3(0, 0.76, -0.76)), RED if pick else SEAT)


# --- 5 Plenarsaal ----------------------------------------------------------------------------------

func _plenary() -> void:
	const GREY := Color(0.5, 0.53, 0.6)
	const DESK := Color(0.86, 0.87, 0.9)
	var room := _room(Rect2(-8, 0, 16, 27.6), 17.0, 9.0, Color(0.86, 0.88, 0.9), Color(0.62, 0.65, 0.7), Color(0.56, 0.59, 0.65))
	var poly := LowPoly.new(74)
	for side: float in [-1.0, 1.0]:
		# Sesselblöcke, steigen nach außen an und folgen der Rundung um das Rednerpult
		for row in 16:
			var r := 31.0 - row * 1.5
			for k in 40:
				var a := side * (PI - deg_to_rad(12.0) - k * 1.02 / r)
				var turn := Basis(Vector3.UP, a)
				var at := Vector3(0, FLOOR, 27.0) + turn * Vector3(0, 0, r)
				if absf(at.x) < 10.9 or absf(at.x) > 15.9 or at.z < -5.0 or at.z > 22.0 or row % 5 == 4:
					continue
				var lift := (absf(at.x) - 10.9) * 0.16
				poly.box(Vector3(1.04, lift + 0.12, 1.5), Transform3D(turn, at + Vector3(0, lift * 0.5, 0)), GREY)
				poly.box(Vector3(0.6, 0.14, 0.5), Transform3D(turn, at + Vector3(0, lift + 0.45, 0)), SEAT)
				poly.box(Vector3(0.6, 0.75, 0.12), Transform3D(turn, at + turn * Vector3(0, lift + 0.85, 0.28)), SEAT.lightened(0.08))
				poly.box(Vector3(1.0, 0.08, 0.4), Transform3D(turn, at + turn * Vector3(0, lift + 0.78, -0.5)), DESK)
		# Bänke links und rechts vom Präsidium
		for row in 2:
			for k in 5:
				var at := Vector3(side * (6.4 + k * 1.5), FLOOR, 30.4 + row * 2.2 - k * 0.12)
				var lift := row * 0.45
				poly.block(Vector3(1.5, lift + 0.1, 2.0), at + Vector3(0, lift * 0.5, 0.3), GREY)
				poly.block(Vector3(1.4, 0.75, 0.12), at + Vector3(0, lift + 0.4, -0.5), WOOD)
				poly.block(Vector3(1.45, 0.07, 0.5), at + Vector3(0, lift + 0.8, -0.4), DESK)
				poly.block(Vector3(0.65, 1.15, 0.14), at + Vector3(0, lift + 0.65, 0.6), SEAT)
		_flag(poly, Vector3(side * 3.6 - 1.0, FLOOR + 0.9, 35.2), 5.2, 2.3)
		# Besuchertribünen über den Seiten
		poly.block(Vector3(2.8, 0.35, 34.0), Vector3(side * 15.6, 4.3, 12.0), Color(0.8, 0.83, 0.87))
		poly.block(Vector3(0.1, 0.1, 34.0), Vector3(side * 14.2, 5.35, 12.0), GOLD)
		for k in 12:
			poly.block(Vector3(0.08, 0.95, 0.08), Vector3(side * 14.2, 4.9, -4.5 + k * 3.0), STEEL)
	# Präsidium hinter dem Loch: Podest, langes Pult, hohe Sessel
	poly.block(Vector3(9.6, 0.9, 5.0), Vector3(0, 0.42, 33.4), Color(0.7, 0.73, 0.78))
	for k in 3:
		poly.block(Vector3(9.6, 0.05, 0.1), Vector3(0, 0.2 + k * 0.26, 30.88), Color(0.95, 0.96, 0.98))
	poly.block(Vector3(8.4, 0.85, 0.7), Vector3(0, 1.3, 31.9), WOOD)
	poly.block(Vector3(8.7, 0.09, 1.0), Vector3(0, 1.76, 31.9), WOOD.darkened(0.3))
	for k in 5:
		poly.block(Vector3(0.85, 1.6, 0.18), Vector3((k - 2) * 1.6, 1.9, 33.4), SEAT.lightened(0.05))
		poly.block(Vector3(0.05, 0.4, 0.05), Vector3((k - 2) * 1.6 + 0.3, 2.0, 31.7), BLACK, Vector3(-0.3, 0, 0))
	for k in 21: # Stirnwand aus hellen Lamellen
		poly.block(Vector3(0.5, 7.2, 0.3), Vector3((k - 10) * 1.3, 5.2, room.end.y - 0.4), Color(0.93, 0.94, 0.96).darkened(0.05 * (k % 2)))
	poly.commit(self)
	# Glasdach mit der Kuppel darüber: Tageslicht, der Himmel ist zu sehen
	var top := LowPoly.new(75)
	for k in 9:
		top.block(Vector3(34, 0.35, 0.3), Vector3(0, 9.0, room.position.y + 2.0 + k * 5.2), Color(0.93, 0.95, 0.98))
	for k in 7:
		top.block(Vector3(0.3, 0.35, room.size.y), Vector3((k - 3) * 5.2, 9.0, room.get_center().y), Color(0.93, 0.95, 0.98))
	_dome_ribs(top, Vector3(0, 9.0, 17.0), 13.0, 12.0)
	top.cone(0.5, 5.0, 11.0, Vector3(0, 8.4, 17.0), Color(0.84, 0.93, 1.0), 20)
	top.commit(self, false)
	_dome_glass(Vector3(0, 9.0, 17.0), 13.1, 12.1, Color(0.7, 0.9, 1.0, 0.16))
	_crowd([[Vector3(-14.8, 4.5, 28), Vector3(-14.8, 4.5, -4), 2, Vector3(-0.85, 0.3, 0), 0.75],
			[Vector3(14.8, 4.5, -4), Vector3(14.8, 4.5, 28), 2, Vector3(0.85, 0.3, 0), 0.75]], 0.35)
	for z: float in [0.0, 13.0, 26.0]:
		_light(Vector3(0, 7.0, z), 0.9, 15.0, Color(1.0, 0.96, 0.9))
