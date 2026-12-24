extends RefCounted
## Aussehen der Minigolf-Karte „Reichstag“: das heutige Gebäude mit Säulenportal, Ecktürmen und begehbarer
## Glaskuppel. Jede Bahn hat eine eigene Bühne (Kulissen in reichstag_kulisse.gd), zu sehen ist nur die der
## gespielten. Hier stehen die Teile, die der Ball berührt: Säulen, Treppe, Lichthöfe, Solarpaneele, Rollsteig,
## Rohrpost, Abstimmungstüren, Sesselreihen, Glocke, Wagen. Bunte Low-Poly-Formen aus Code, alle Materialien beim
## Laden. Keine Personen, Parteien oder Hoheitszeichen, nur die Farben Schwarz-Rot-Gold.

const Course := preload("res://minigames/chaos_minigolf/golf_course.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Scenery := preload("res://minigames/chaos_minigolf/reichstag_kulisse.gd")

const SAND := Color(0.87, 0.79, 0.64)
const TRIM := Color(0.96, 0.91, 0.8)
const GOLD := Color(1.0, 0.76, 0.26)
const RED := Color(0.88, 0.22, 0.24)
const BLACK := Color(0.12, 0.12, 0.15)
const SEAT := Color(0.34, 0.38, 0.86)
const WOOD := Color(0.6, 0.4, 0.25)
const STEEL := Color(0.72, 0.77, 0.82)
const LAMP := Color(1.9, 1.4, 0.75)
const WALL_HEIGHT := 0.3
const WALL_THICK := 0.18

## Farben je Bahn (Nummer auf der Karte): Bande, Kante, Rasen bzw. Teppich
const STYLES: Array = [
	{ "wall": Color(0.8, 0.7, 0.54), "rail": Color(1.0, 0.95, 0.84), "turf": Color(0.3, 0.6, 0.24) },
	{ "wall": Color(0.36, 0.5, 0.58), "rail": Color(1.0, 0.82, 0.36), "turf": Color(0.24, 0.56, 0.36) },
	{ "wall": Color(0.62, 0.68, 0.74), "rail": Color(1.0, 1.0, 1.0), "turf": Color(0.2, 0.5, 0.56) },
	{ "wall": Color(0.52, 0.33, 0.2), "rail": Color(1.0, 0.8, 0.36), "turf": Color(0.2, 0.44, 0.34) },
	{ "wall": Color(0.45, 0.27, 0.18), "rail": Color(1.0, 0.84, 0.45), "turf": Color(0.2, 0.31, 0.5) },
	{ "wall": Color(0.46, 0.49, 0.56), "rail": Color(0.96, 0.97, 1.0), "turf": Color(0.42, 0.46, 0.54) },
]
## Abstimmungstüren: Farben für JA, NEIN und ENTHALTUNG
const VOTES: Array[Color] = [Color(0.25, 0.68, 0.36), Color(0.86, 0.25, 0.27), Color(0.95, 0.72, 0.22)]
## Rohrpost: Farbe je Rohr (Saugöffnung und Auswurf gleich)
const TUBE_COLORS: Array[Color] = [Color(1.0, 0.72, 0.16), Color(0.24, 0.56, 0.95)]
const ARROW_GAP := 1.3

var _stages: Array[Node3D] = []
var _moving: Array[Dictionary] = [] # je Bahn: doors, rovers, bells (Knoten), arrows ([Knoten, Schräge, Lage])
var _tops: Array = [] # je Bahn: [[Knoten, Rect2]] hohe Teile, die verschwinden, wenn sie vor dem Ball stehen


func build(world: Node3D) -> void:
	# Sonne von schräg hinten: Die Front des Gebäudes liegt im Licht
	var sun := world.get_parent().get_node_or_null("Sun") as DirectionalLight3D
	if sun:
		sun.basis = Basis.looking_at(Vector3(0.45, -0.75, 0.6))
	for i in Course.HOLE_COUNT:
		var stage := Node3D.new()
		stage.visible = i == 0
		world.add_child(stage)
		_stages.append(stage)
		_moving.append({ "doors": [], "rovers": [], "bells": [], "arrows": [] })
		_tops.append([])
		if NetworkManager.is_dedicated_server():
			continue
		var scenery := Scenery.new()
		scenery.position.x = Course.origin_x(i)
		stage.add_child(scenery)
		scenery.build(Course.hole_number(i))
		if Course.hole_number(i) == 2:
			_tops[i].append([scenery.cone_top, Rect2(Course.origin_x(i) - 1.5, 15.5, 3.0, 3.0)])


## Bühne der Bahn index (Kulisse und Bahn hängen darunter).
func stage(index: int) -> Node3D:
	return _stages[index]


## Alles auf der Bahn außer Loch, Drehkreuz und Schild (die baut golf_look.gd).
func furnish(index: int, h: Dictionary, turf: Material) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var world := _stages[index]
	var number := Course.hole_number(index)
	var style: Dictionary = STYLES[number]
	if not h["deck"].is_empty():
		_deck(world, h, turf)
	var poly := LowPoly.new(700 + number)
	for i in h["walls"].size():
		if not h["masked"].has(i):
			_wall(poly, h["walls"][i][0], h["walls"][i][1], style)
	for r: Rect2 in h["lava"]:
		_shaft(poly, r, number)
	for p: Array in h["posts"]:
		_post(poly, p[0], p[1], number)
	for k in h["blocks"].size():
		_block(poly, h["blocks"][k][0], h["blocks"][k][1], number, k)
	for outline: PackedVector2Array in h["rows"]:
		_seat_row(poly, outline)
	for outline: PackedVector2Array in h["panels"]:
		_solar_panel(poly, outline)
	for ramp: Dictionary in h["ramps"]:
		_ramp(poly, world, index, ramp)
	for st: Dictionary in h["stompers"]:
		_warning_ring(poly, st["rect"].get_center(), 0.98)
	poly.commit(world)
	for k in h["doors"].size():
		_door(world, index, h["doors"][k], k)
	for k in h["tubes"].size():
		_tube(world, h["tubes"][k], TUBE_COLORS[k % TUBE_COLORS.size()])
	for rv: Dictionary in h["rovers"]:
		_moving[index]["rovers"].append(_rover(world, number))
	for st: Dictionary in h["stompers"]:
		_moving[index]["bells"].append(_bell(world, st["rect"].get_center()))


## Bewegliche Teile zur Bahnzeit t; nur die gespielte Bühne ist zu sehen.
func animate(index: int, t: float) -> void:
	for i in _stages.size():
		_stages[i].visible = i == index
	var h := Course.hole(index)
	var parts := _moving[index]
	for k in parts["doors"].size():
		var gap := Course.door_gap(h["doors"][k], t)
		for leaf: Node3D in parts["doors"][k]:
			leaf.scale.x = maxf(0.04, 1.0 - gap)
	for k in parts["rovers"].size():
		var at := Course.rover_pos(h["rovers"][k], t)
		var node: Node3D = parts["rovers"][k]
		node.position = Vector3(at.x, 0.0, at.y)
		node.rotation.z = 0.05 * sin(t * 9.0)
	for k in parts["bells"].size():
		var node: Node3D = parts["bells"][k]
		var high := Course.stomper_height(h["stompers"][k], t)
		node.position.y = high
		node.rotation.z = 0.1 * sin(t * 5.0) * high / Course.STOMP_UP
	for arrow: Array in parts["arrows"]:
		_place_arrow(arrow[0], arrow[1], arrow[2], t)
	for top: Array in _tops[index]:
		(top[0] as Node3D).visible = not _in_view(top[0], top[1])


## Steht das Teil zwischen Kamera und Ball? (Der Ball liegt gut 4 m vor der Kamera in Blickrichtung.)
func _in_view(node: Node3D, area: Rect2) -> bool:
	var camera := node.get_viewport().get_camera_3d()
	if camera == null:
		return false
	var from := Vector2(camera.global_position.x, camera.global_position.z)
	var ahead := Vector2(-camera.global_basis.z.x, -camera.global_basis.z.z).normalized()
	for k in 10:
		if area.grow(0.25).has_point(from + ahead * (k * 0.5)):
			return true
	return false


# --- Boden und Banden ------------------------------------------------------------------------------

static func _v(p: Vector2, y := 0.0) -> Vector3:
	return Vector3(p.x, y, p.y)


## Boden mit eigenem Umriss (Kuppel), ausgeschnitten an den Lichtöffnungen.
func _deck(world: Node3D, h: Dictionary, turf: Material) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	var b: Rect2 = h["bounds"]
	var zs: Array[float] = [b.position.y, b.end.y]
	for r: Rect2 in h["lava"]:
		for z: float in [r.position.y, r.end.y]:
			if not zs.has(z):
				zs.append(z)
	zs.sort()
	for k in zs.size() - 1:
		var xs: Array[float] = [b.position.x, b.end.x]
		var holes: Array = h["lava"].filter(func(r: Rect2) -> bool: return r.position.y < zs[k + 1] - 0.01 and r.end.y > zs[k] + 0.01)
		for r: Rect2 in holes:
			xs.append_array([r.position.x, r.end.x])
		xs.sort()
		for j in xs.size() - 1:
			var cell := Rect2(xs[j], zs[k], xs[j + 1] - xs[j], zs[k + 1] - zs[k])
			if holes.any(func(r: Rect2) -> bool: return r.has_point(cell.get_center())):
				continue
			var corners := PackedVector2Array([cell.position, Vector2(cell.end.x, cell.position.y), cell.end, Vector2(cell.position.x, cell.end.y)])
			for part: PackedVector2Array in Geometry2D.intersect_polygons(h["deck"][0], corners):
				var order := Geometry2D.triangulate_polygon(part)
				for n in range(0, order.size(), 3):
					var a := part[order[n]]
					var c := part[order[n + 1]]
					var d := part[order[n + 2]]
					# von oben im Uhrzeigersinn
					for p: Vector2 in ([a, c, d] if (c - a).cross(d - a) > 0.0 else [a, d, c]):
						tool.add_vertex(_v(p))
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = turf
	world.add_child(node)


func _wall(poly: LowPoly, a: Vector2, b: Vector2, style: Dictionary) -> void:
	var mid := (a + b) * 0.5
	var turn := Vector3(0.0, -(b - a).angle(), 0.0)
	var length := a.distance_to(b)
	poly.block(Vector3(length + WALL_THICK * 0.6, WALL_HEIGHT, WALL_THICK), _v(mid, WALL_HEIGHT * 0.5), style["wall"], turn)
	poly.block(Vector3(length + WALL_THICK * 0.8, 0.05, WALL_THICK + 0.05), _v(mid, WALL_HEIGHT + 0.02), style["rail"], turn)


## Öffnung im Boden: auf dem Dach ein Lichthof mit hellen Fenstern, in der Kuppel der Blick in den Plenarsaal.
## Ein rot-weißer Rand macht die Kante auch aus flachem Winkel sichtbar.
func _shaft(poly: LowPoly, r: Rect2, number: int) -> void:
	var deep := 7.0
	var p: Array[Vector2] = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	var paint := SAND.darkened(0.3) if number == 1 else Color(0.3, 0.34, 0.42)
	for i in 4:
		var a := p[i]
		var b := p[(i + 1) % 4]
		poly.quad(_v(a), _v(b), _v(b, -deep), _v(a, -deep), paint.darkened(0.12 * (i % 2)))
		var length := a.distance_to(b)
		var turn := Vector3(0.0, -(b - a).angle(), 0.0)
		var inward := (r.get_center() - (a + b) * 0.5).normalized()
		var windows := int(length / 1.1)
		for k in windows:
			for row in 3:
				var at := a.lerp(b, (k + 0.5) / windows) + inward * 0.03
				poly.block(Vector3(0.5, 0.95, 0.05), _v(at, -1.5 - row * 1.8), LAMP if (k + row + i) % 3 else Color(0.35, 0.5, 0.66), turn, (k + row + i) % 3 > 0)
		var bits := maxi(2, roundi(length / 0.4))
		for k in bits:
			poly.block(Vector3(length / bits, 0.035, 0.12), _v(a.lerp(b, (k + 0.5) / bits) - inward * 0.06, 0.012), RED if k % 2 else Color.WHITE, turn)
	poly.quad(_v(p[0], -deep), _v(p[1], -deep), _v(p[2], -deep), _v(p[3], -deep), Color(0.2, 0.3, 0.22) if number == 1 else SEAT.darkened(0.45))


# --- Hindernisse -----------------------------------------------------------------------------------

func _post(poly: LowPoly, center: Vector2, radius: float, number: int) -> void:
	var at := _v(center)
	match number:
		0:
			if radius < 0.3: # Mitte des Drehkreuzes
				poly.cone(radius, radius, 0.95, at, STEEL, 12)
				poly.rock(Vector3.ONE * 0.2, at + Vector3(0, 1.0, 0), RED, 0.0, 10)
			elif center.y < 20.0: # Blumenkübel
				poly.cone(radius * 0.85, radius, 0.5, at, TRIM, 12)
				poly.cone(radius * 1.04, radius * 1.04, 0.08, at + Vector3(0, 0.46, 0), SAND, 12)
				for k in 9:
					poly.rock(Vector3.ONE * 0.13, at + Vector3(cos(k * 2.4) * 0.07 * (k % 4), 0.62 + 0.05 * (k % 3), sin(k * 2.4) * 0.07 * (k % 4)),
							[RED, GOLD, Color.WHITE][k % 3], 0.1, 6)
			else: # Säule des Portals
				poly.cone(radius, radius, 0.16, at, TRIM, 16)
				poly.cone(radius, radius * 0.92, 0.2, at + Vector3(0, 0.16, 0), SAND, 16)
				for k in 12:
					var a := TAU * k / 12.0
					poly.block(Vector3(0.09, 3.9, 0.09), at + Vector3(cos(a) * radius * 0.8, 2.3, sin(a) * radius * 0.8), TRIM, Vector3(0, -a, 0))
				poly.cone(radius * 0.86, radius * 0.78, 3.9, at + Vector3(0, 0.35, 0), SAND, 16)
				poly.cone(radius * 0.8, radius * 1.15, 0.35, at + Vector3(0, 4.2, 0), TRIM, 12)
				poly.block(Vector3(1.0, 0.14, 1.0), at + Vector3(0, 4.6, 0), TRIM)
		1: # Lüfter auf dem Dach
			poly.cone(radius, radius, 0.7, at, STEEL, 14)
			poly.cone(radius * 1.02, radius * 1.02, 0.1, at + Vector3(0, 0.25, 0), GOLD, 14)
			poly.cone(radius * 1.25, radius * 0.2, 0.3, at + Vector3(0, 0.74, 0), STEEL.darkened(0.15), 14)
		2: # Fuß des Spiegelkegels (oben breiter: reichstag_kulisse.gd)
			poly.cone(radius, radius, 0.12, at, Color.WHITE, 24)
			poly.cone(radius * 0.96, radius * 0.96, 0.62, at + Vector3(0, 0.12, 0), STEEL, 24)
			poly.cone(radius, radius, 0.1, at + Vector3(0, 0.72, 0), GOLD, 24)
		3: # Messingpfosten mit Lampe
			poly.cone(radius, radius, 0.14, at, WOOD.darkened(0.3), 14)
			poly.cone(radius * 0.95, radius * 0.8, 0.5, at + Vector3(0, 0.14, 0), GOLD.darkened(0.15), 14)
			poly.cone(0.06, 0.06, 0.9, at + Vector3(0, 0.6, 0), GOLD, 8)
			poly.rock(Vector3(0.24, 0.2, 0.24), at + Vector3(0, 1.55, 0), Color(0.35, 0.75, 0.5), 0.0, 10)
		_: # Zählpult des Hammelsprungs
			poly.cone(radius, radius, 0.12, at, WOOD.darkened(0.35), 14)
			poly.cone(radius * 0.94, radius * 0.94, 0.66, at + Vector3(0, 0.12, 0), WOOD, 14)
			poly.cone(radius, radius, 0.08, at + Vector3(0, 0.78, 0), GOLD, 14)
			poly.block(Vector3(0.34, 0.03, 0.26), at + Vector3(0, 0.88, 0), Color.WHITE, Vector3(0, 0.4, 0))


func _block(poly: LowPoly, r: Rect2, lectern: bool, number: int, pick: int) -> void:
	var c := _v(r.get_center())
	var wide := Vector3(r.size.x + 0.06, 0.0, r.size.y + 0.06)
	if lectern: # Rednerpult
		poly.block(Vector3(wide.x, 1.0, wide.z), c + Vector3(0, 0.5, 0), WOOD)
		poly.block(Vector3(wide.x + 0.12, 0.08, wide.z + 0.1), c + Vector3(0, 1.02, 0), WOOD.darkened(0.3))
		for k in 3: # Farbband vorn, keine Zeichen
			poly.block(Vector3(wide.x * 0.7, 0.14, 0.03), c + Vector3(0, 0.66 - k * 0.14, -wide.z * 0.5 - 0.01), [BLACK, RED, GOLD][k])
		for x: float in [-0.25, 0.25]:
			poly.block(Vector3(0.03, 0.45, 0.03), c + Vector3(x, 1.26, -0.2), BLACK, Vector3(-0.35, 0, 0))
			poly.rock(Vector3.ONE * 0.06, c + Vector3(x, 1.48, -0.28), BLACK, 0.0, 6)
		return
	match number:
		0:
			if r.size.x < 1.0: # Treppenwange
				poly.block(Vector3(wide.x, 0.62, wide.z), c + Vector3(0, 0.31, 0), SAND)
				poly.block(Vector3(wide.x + 0.1, 0.1, wide.z + 0.1), c + Vector3(0, 0.66, 0), TRIM)
				for z: float in [-1.0, 1.0]:
					poly.rock(Vector3.ONE * 0.3, c + Vector3(0, 0.95, z * (r.size.y * 0.5 - 0.3)), TRIM, 0.0, 12)
			else: # Hecke
				poly.block(Vector3(wide.x, 0.5, wide.z), c + Vector3(0, 0.25, 0), Color(0.22, 0.46, 0.22))
				for k in 7:
					poly.rock(Vector3(0.3, 0.22, 0.34), c + Vector3(-0.55 + k * 0.18, 0.52, 0.15 * (k % 3 - 1)), Color(0.3, 0.58, 0.27), 0.15, 6)
		3:
			var high := 0.45 if r.size.y < 0.6 else 0.7
			poly.block(Vector3(wide.x, high, wide.z), c + Vector3(0, high * 0.5, 0), WOOD)
			poly.block(Vector3(wide.x + 0.1, 0.07, wide.z + 0.1), c + Vector3(0, high + 0.03, 0), WOOD.darkened(0.3))
			var fields := maxi(1, int(r.size.x / 0.9)) # Schubladen
			for k in fields:
				var x := -r.size.x * 0.5 + (k + 0.5) * r.size.x / fields
				poly.block(Vector3(r.size.x / fields - 0.14, high * 0.62, 0.04), c + Vector3(x, high * 0.48, -wide.z * 0.5), WOOD.lightened(0.16))
				poly.block(Vector3(0.2, 0.05, 0.05), c + Vector3(x, high * 0.5, -wide.z * 0.5 - 0.03), GOLD)
				if (k + pick) % 2 and r.size.y > 0.6: # Päckchen und Briefstapel
					poly.block(Vector3(0.42, 0.28, 0.4), c + Vector3(x, high + 0.2, 0), [Color(0.8, 0.6, 0.38), RED, TUBE_COLORS[1]][k % 3], Vector3(0, k, 0))
		_: # Wände der Abstimmung
			poly.block(Vector3(wide.x, 0.8, wide.z), c + Vector3(0, 0.4, 0), WOOD.darkened(0.12))
			poly.block(Vector3(wide.x + 0.08, 0.09, wide.z + 0.08), c + Vector3(0, 0.83, 0), GOLD.darkened(0.05))
			if r.size.x > 1.5 and r.size.y > 1.0:
				poly.block(Vector3(r.size.x - 0.5, 0.45, 0.05), c + Vector3(0, 0.42, -wide.z * 0.5), WOOD.lightened(0.12))


## Sesselreihe des Plenums: gebogenes Pult, dahinter blaue Sessel (alles innerhalb der Banden).
func _seat_row(poly: LowPoly, outline: PackedVector2Array) -> void:
	var half := outline.size() / 2
	for i in half - 1:
		var a := outline[i]
		var b := outline[i + 1]
		var c := outline[outline.size() - 2 - i]
		var d := outline[outline.size() - 1 - i]
		# Pult vorn, Sitzfläche dahinter
		var am := a.lerp(d, 0.45)
		var bm := b.lerp(c, 0.45)
		_slab(poly, a, b, bm, am, 0.62, Color(0.8, 0.82, 0.86), TRIM)
		_slab(poly, am, bm, c, d, 0.3, Color(0.42, 0.45, 0.52), SEAT.darkened(0.25))
		var seat := (am + bm + c + d) * 0.25
		var turn := Vector3(0, -(b - a).angle(), 0)
		poly.block(Vector3(0.62, 0.14, 0.36), _v(seat, 0.38), SEAT, turn)
		poly.block(Vector3(0.62, 0.62, 0.11), _v(c.lerp(d, 0.5).lerp(seat, 0.22), 0.72), SEAT.lightened(0.08), turn)


## Vierkantiger Klotz über dem Grundriss a-b-c-d (a-b vorn).
func _slab(poly: LowPoly, a: Vector2, b: Vector2, c: Vector2, d: Vector2, high: float, side: Color, top: Color) -> void:
	var p: Array[Vector2] = [a, b, c, d]
	if (b - a).cross(c - a) < 0.0:
		p.reverse()
	poly.quad(_v(p[0], high), _v(p[1], high), _v(p[2], high), _v(p[3], high), top)
	for i in 4:
		var q := p[i]
		var r := p[(i + 1) % 4]
		poly.quad(_v(q), _v(r), _v(r, high), _v(q, high), side.darkened(0.06 * i))


## Solarpaneel: blaue Felder auf einem Rahmen, nach vorn geneigt.
func _solar_panel(poly: LowPoly, outline: PackedVector2Array) -> void:
	var a := (outline[0] + outline[3]) * 0.5
	var b := (outline[1] + outline[2]) * 0.5
	var turn := Basis(Vector3.UP, -(b - a).angle())
	var length := a.distance_to(b)
	poly.box(Vector3(length, 0.3, 0.5), Transform3D(turn, _v((a + b) * 0.5, 0.15)), Color(0.5, 0.54, 0.6))
	var lean := turn * Basis(Vector3.RIGHT, 0.7 if b.x > a.x else -0.7)
	poly.box(Vector3(length, 0.06, 0.62), Transform3D(lean, _v((a + b) * 0.5, 0.52)), Color(0.93, 0.95, 0.98))
	for k in 5:
		for row: float in [-0.14, 0.14]:
			var at := a.lerp(b, (k + 0.5) / 5.0)
			poly.box(Vector3(length / 5.0 - 0.06, 0.08, 0.24), Transform3D(lean, _v(at, 0.53) + lean * Vector3(0, 0, row)), Color(0.12, 0.28, 0.66))


# --- Schrägen -------------------------------------------------------------------------------------

## Schräge: Stufen (Freitreppe), Rollsteig oder Rampe, dazu wandernde Pfeile in Rollrichtung.
func _ramp(poly: LowPoly, world: Node3D, index: int, ramp: Dictionary) -> void:
	if ramp.has("rect"):
		var r: Rect2 = ramp["rect"]
		var steps := 10
		for k in steps:
			var z := r.position.y + (k + 0.5) * r.size.y / steps
			poly.block(Vector3(r.size.x - 0.1, 0.012, r.size.y / steps - 0.02), Vector3(r.get_center().x, 0.004, z), SAND.lerp(TRIM, float(k) / steps))
			poly.block(Vector3(r.size.x - 0.1, 0.016, 0.07), Vector3(r.get_center().x, 0.006, z - r.size.y / steps * 0.5 + 0.03), SAND.darkened(0.45))
	else:
		var strong: bool = ramp["push"] > Course.ROLL_DECEL
		var bars := 26 if strong else 14
		for k in bars:
			var a0 := lerpf(ramp["a0"], ramp["a1"], float(k) / bars)
			var a1 := lerpf(ramp["a0"], ramp["a1"], (k + 0.86) / bars)
			var tone := Color(0.3, 0.34, 0.4).lightened(0.12 * (k % 2)) if strong else Color(0.84, 0.88, 0.92).darkened(0.1 * (k % 2))
			var p0 := Course._polar(ramp["c"], ramp["r0"] + 0.12, a0)
			var p1 := Course._polar(ramp["c"], ramp["r1"] - 0.12, a0)
			var q0 := Course._polar(ramp["c"], ramp["r0"] + 0.12, a1)
			var q1 := Course._polar(ramp["c"], ramp["r1"] - 0.12, a1)
			var flip := (p1 - p0).cross(q1 - p0) < 0.0
			if flip:
				poly.quad(_v(p0, 0.01), _v(q0, 0.01), _v(q1, 0.01), _v(p1, 0.01), tone)
			else:
				poly.quad(_v(p0, 0.01), _v(p1, 0.01), _v(q1, 0.01), _v(q0, 0.01), tone)
	# Pfeile: bei der Treppe zeigen sie bergab, auf dem Rollsteig nach vorn
	var tone := GOLD if float(_strength(ramp)) > Course.ROLL_DECEL else Color(0.4, 0.62, 0.86)
	var mesh := LowPoly.new(1)
	for s: float in [-1.0, 1.0]:
		mesh.block(Vector3(0.42, 0.012, 0.13), Vector3(s * 0.15, 0.03, 0.0), tone, Vector3(0, -s * 0.8, 0))
	var lanes := 3 if ramp.has("rect") else 2
	var count := int(_ramp_length(ramp) / ARROW_GAP)
	var first: MeshInstance3D = null
	for lane in lanes:
		for k in count:
			var node: MeshInstance3D
			if first == null:
				node = mesh.commit(world, false)
				first = node
			else:
				node = MeshInstance3D.new()
				node.mesh = first.mesh
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				world.add_child(node)
			_moving[index]["arrows"].append([node, ramp, Vector2((lane + 0.5) / lanes, float(k) / count)])


static func _strength(ramp: Dictionary) -> float:
	return ramp["push"].length() if ramp.has("rect") else float(ramp["push"])


static func _ramp_length(ramp: Dictionary) -> float:
	if ramp.has("rect"):
		return ramp["rect"].size.y
	return (float(ramp["a1"]) - float(ramp["a0"])) * (float(ramp["r0"]) + float(ramp["r1"])) * 0.5


## Pfeil an die Stelle spot (x = quer 0–1, y = Anteil des Wegs) setzen; er wandert in Rollrichtung.
func _place_arrow(node: Node3D, ramp: Dictionary, spot: Vector2, t: float) -> void:
	var f := fposmod(spot.y + t * 0.9 / _ramp_length(ramp), 1.0)
	if ramp.has("rect"): # Treppe: bergab, also gegen +z
		var r: Rect2 = ramp["rect"]
		node.position = Vector3(r.position.x + r.size.x * spot.x, 0.0, r.end.y - 0.2 - (r.size.y - 0.4) * f)
		node.rotation.y = 0.0
		return
	var a := lerpf(float(ramp["a0"]) + 0.03, float(ramp["a1"]) - 0.03, f)
	node.position = _v(Course._polar(ramp["c"], lerpf(ramp["r0"], ramp["r1"], spot.x), a))
	var way := Vector2(cos(a), -sin(a)) # Richtung wachsender Winkel
	node.rotation.y = atan2(-way.x, -way.y)


# --- Bewegliche Teile -----------------------------------------------------------------------------

## Abstimmungstür: farbiger Rahmen mit Aufschrift (verschwindet, wenn er vor dem Ball steht) und zwei Flügel, die
## zur Seite aufgehen. Die Flügel bleiben niedrig, damit man sieht, was dahinter liegt.
func _door(world: Node3D, index: int, door: Dictionary, pick: int) -> void:
	var a: Vector2 = door["a"]
	var b: Vector2 = door["b"]
	var middle := (a + b) * 0.5
	var color: Color = VOTES[pick]
	var poly := LowPoly.new(2)
	poly.block(Vector3(a.distance_to(b), 0.012, 1.3), _v(middle, 0.006), color.darkened(0.25)) # Schwelle
	poly.commit(world, false)
	var frame := Node3D.new()
	world.add_child(frame)
	var arch := LowPoly.new(3)
	for x: float in [a.x - 0.12, b.x + 0.12]:
		arch.block(Vector3(0.26, 2.5, 0.4), Vector3(x, 1.25, middle.y), color)
		arch.block(Vector3(0.34, 0.16, 0.48), Vector3(x, 2.5, middle.y), TRIM)
	arch.block(Vector3(2.7, 0.62, 0.34), _v(middle, 2.86), color.darkened(0.12))
	arch.block(Vector3(2.8, 0.1, 0.44), _v(middle, 3.2), GOLD)
	arch.commit(frame, false)
	var text := _text([Loc.t("JA"), Loc.t("NEIN"), Loc.t("ENTHALTUNG")][pick], 0.0052, Color.WHITE)
	text.position = _v(middle, 2.86) - Vector3(0, 0, 0.19)
	frame.add_child(text)
	_tops[index].append([frame, Rect2(a.x - 0.4, 12.0, 2.6, 1.4)])
	var leaves: Array = []
	for side: float in [-1.0, 1.0]:
		var leaf := Node3D.new() # Drehpunkt am Rahmen, schrumpft beim Öffnen dorthin
		leaf.position = _v(a if side < 0.0 else b)
		world.add_child(leaf)
		var part := LowPoly.new(4)
		part.block(Vector3(0.9, 0.86, 0.12), Vector3(-side * 0.45, 0.45, 0), color)
		part.block(Vector3(0.66, 0.5, 0.14), Vector3(-side * 0.45, 0.48, 0), color.lightened(0.25))
		part.block(Vector3(0.08, 0.2, 0.2), Vector3(-side * 0.8, 0.45, 0), GOLD)
		part.commit(leaf)
		leaves.append(leaf)
	_moving[index]["doors"].append(leaves)


static func _text(words: String, size: float, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = words
	label.font = PartyTheme.TitleFont
	label.font_size = 96
	label.outline_size = 18
	label.pixel_size = size
	label.modulate = color
	label.rotation.y = PI # zum Abschlag hin
	return label


## Rohrpost: Trichter über der Saugöffnung, Glasrohr mit Messingringen, bunter Auswurf mit Pfeil.
func _tube(world: Node3D, tube: Dictionary, color: Color) -> void:
	var poly := LowPoly.new(5)
	var from := _v(tube["in"])
	var to := _v(tube["out"])
	var high: float = tube["high"]
	poly.cone(Course.TUBE_RADIUS + 0.16, Course.TUBE_RADIUS + 0.16, 0.02, from, color, 24)
	poly.cone(Course.TUBE_RADIUS, Course.TUBE_RADIUS, 0.03, from, BLACK, 24)
	poly.cone(Course.TUBE_RADIUS + 0.16, Course.TUBE_RADIUS + 0.16, 0.02, to, color, 24)
	var dir: Vector2 = tube["dir"]
	for k in 3: # Pfeil: hier geht es hinaus
		poly.block(Vector3(0.34 - k * 0.09, 0.02, 0.2), to + _v(dir) * (0.75 + k * 0.22) + Vector3(0, 0.02, 0), color, Vector3(0, atan2(dir.x, dir.y), 0))
	for foot: Vector3 in [from, to]:
		poly.cone(0.44, 0.24, 0.45, foot + Vector3(0, 0.75, 0), color, 16)
		poly.cone(0.47, 0.47, 0.07, foot + Vector3(0, 0.7, 0), GOLD, 16)
		for k in 3: # dünne Beine
			var a := TAU * k / 3.0 + 0.5
			poly.block(Vector3(0.05, 0.75, 0.05), foot + Vector3(cos(a) * 0.46, 0.37, sin(a) * 0.46), GOLD.darkened(0.2))
	var glass := MeshInstance3D.new()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners: Array[Vector3] = [from + Vector3(0, 1.15, 0), from + Vector3(0, high, 0), to + Vector3(0, high, 0), to + Vector3(0, 1.15, 0)]
	for k in 3:
		_pipe(tool, corners[k], corners[k + 1], 0.24)
		var length := corners[k].distance_to(corners[k + 1])
		var rings := maxi(1, int(length / 1.5))
		var along := (corners[k + 1] - corners[k]).normalized()
		var basis := Basis(Quaternion(Vector3.UP, along))
		for n in rings + 1:
			poly.cone(0.28, 0.28, 0.09, corners[k].lerp(corners[k + 1], float(n) / rings) - along * 0.045, color if n % 2 else GOLD, 12, basis.get_euler())
	for k: int in [1, 2]:
		poly.rock(Vector3.ONE * 0.33, corners[k], GOLD, 0.0, 12)
	poly.commit(world)
	glass.mesh = tool.commit()
	glass.material_override = Scenery.glass(Color(0.75, 0.92, 1.0, 0.28))
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(glass)


static func _pipe(tool: SurfaceTool, a: Vector3, b: Vector3, radius: float) -> void:
	var basis := Basis(Quaternion(Vector3.UP, (b - a).normalized()))
	for i in 12:
		var u := basis * Vector3(cos(TAU * i / 12.0), 0, sin(TAU * i / 12.0))
		var v := basis * Vector3(cos(TAU * (i + 1) / 12.0), 0, sin(TAU * (i + 1) / 12.0))
		for p: Array in [[a, u], [b, v], [b, u], [a, u], [a, v], [b, v]]:
			tool.set_normal(p[1])
			tool.add_vertex(p[0] + p[1] * radius)


## Fahrender Wagen, Stoßring genau so breit wie das Hindernis: Putzroboter (Dach) oder Aktenwagen (Rohrpost).
func _rover(world: Node3D, number: int) -> Node3D:
	var root := Node3D.new()
	world.add_child(root)
	var poly := LowPoly.new(6)
	poly.cone(0.5, 0.5, 0.2, Vector3(0, 0.06, 0), BLACK, 18)
	if number == 1:
		poly.cone(0.47, 0.42, 0.22, Vector3(0, 0.26, 0), Color(0.97, 0.98, 1.0), 18)
		poly.cone(0.2, 0.17, 0.12, Vector3(0, 0.48, 0), Color(0.24, 0.6, 0.95), 14)
		for x: float in [-0.14, 0.14]: # Augen
			poly.block(Vector3(0.12, 0.12, 0.04), Vector3(x, 0.37, -0.44), Color(0.6, 1.6, 1.9), Vector3.ZERO, true)
		poly.block(Vector3(0.03, 0.4, 0.03), Vector3(0, 0.75, 0), STEEL)
		poly.block(Vector3.ONE * 0.1, Vector3(0, 0.98, 0), Color(1.9, 0.7, 0.3), Vector3(0.6, 0.6, 0), true)
	else:
		poly.block(Vector3(0.7, 0.08, 0.6), Vector3(0, 0.3, 0), WOOD)
		for k in 6:
			poly.block(Vector3(0.09, 0.42, 0.44), Vector3(-0.27 + k * 0.11, 0.55, 0), [RED, TUBE_COLORS[1], GOLD, Color(0.35, 0.7, 0.42)][k % 4], Vector3(0, 0, 0.06 * (k % 3 - 1)))
			poly.block(Vector3(0.05, 0.12, 0.02), Vector3(-0.27 + k * 0.11, 0.62, -0.225), Color.WHITE)
		for x: float in [-0.36, 0.36]:
			poly.block(Vector3(0.05, 0.7, 0.05), Vector3(x, 0.6, 0.27), GOLD)
		poly.block(Vector3(0.77, 0.05, 0.05), Vector3(0, 0.95, 0.27), GOLD)
	poly.commit(root)
	return root


## Präsidentenglocke: hängt am Seil, senkt sich vor dem Loch auf den Boden.
func _bell(world: Node3D, center: Vector2) -> Node3D:
	var root := Node3D.new()
	root.position = _v(center)
	world.add_child(root)
	var poly := LowPoly.new(7)
	var profile: Array = [[0.84, 0.84, 0.12], [0.84, 0.66, 0.2], [0.66, 0.54, 0.35], [0.54, 0.46, 0.3], [0.46, 0.2, 0.2], [0.12, 0.12, 0.16]]
	var y := 0.02
	for k in profile.size():
		poly.cone(profile[k][0], profile[k][1], profile[k][2], Vector3(0, y, 0), GOLD.darkened(0.12) if k == 0 else GOLD, 20)
		y += profile[k][2]
	poly.cone(0.57, 0.57, 0.05, Vector3(0, 0.62, 0), RED, 20)
	poly.block(Vector3(0.05, 8.0, 0.05), Vector3(0, y + 4.0, 0), RED.darkened(0.2))
	poly.commit(root)
	return root


## Gelb-schwarzer Ring auf dem Boden: Hier kommt gleich etwas herunter.
func _warning_ring(poly: LowPoly, c: Vector2, radius: float) -> void:
	for k in 24:
		var a := TAU * (k + 0.5) / 24.0
		poly.block(Vector3(0.24, 0.014, 0.14), _v(c, 0.01) + Vector3(cos(a), 0, sin(a)) * radius, GOLD if k % 2 else BLACK, Vector3(0, -a - PI / 2.0, 0))
