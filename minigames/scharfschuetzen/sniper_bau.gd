extends RefCounted
## Baukasten für die Karten der Scharfschützen: setzt Kollision und Optik zusammen. Alles Feste ist ein Quader oder
## ein konvexer Körper, der genau so groß ist wie das, was man sieht: Was wie Deckung aussieht, hält auch Kugeln auf.
## Die Optik landet je Oberfläche und Kartenviertel in einem gemeinsamen Mesh (low_poly.gd).
##
##   var bau := Bau.new(parent)
##   bau.frame = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)   # alles Folgende gedreht (z. B. gespiegelte Hälfte)
##   bau.block(Vector3(3, 0, 4), Vector3(2, 1, 1), farbe, Bau.WOOD)
##   bau.finish()
##
## Ebenen: Festes liegt auf LEVEL, reiner Sichtschutz (Mais, Schilf) auf VEIL (nur die Bots fragen danach) und der
## unsichtbare Kartenrand auf BORDER: Der hält Figuren auf, aber keine Kugeln.

const LowPoly := preload("res://minigames/shared/low_poly.gd")

const LEVEL := 1
const VEIL := 32
const BORDER := 64

## Oberflächen: glatt oder eine Art aus SurfaceMaterial.
const PLAIN := -1
const GRASS := SurfaceMaterial.Kind.GRASS
const DIRT := SurfaceMaterial.Kind.DIRT
const STONE := SurfaceMaterial.Kind.STONE
const WOOD := SurfaceMaterial.Kind.WOOD
const PLASTER := SurfaceMaterial.Kind.PLASTER

const TIMBER := Color(0.36, 0.24, 0.16)
const SNOW := Color(0.93, 0.96, 1.0)

## Lage, in der die nächsten Teile stehen.
var frame := Transform3D.IDENTITY
## Fester Zufall der Karte: auf allen Rechnern gleich.
var rng := RandomNumberGenerator.new()
## Grundrisse für Wegesuche, Startplätze und Übersichtskarte: [Transform2D (Welt -> Teil), halbe Größe, unten, oben].
var footprints: Array = []
## Wege nach oben: PackedVector3Array vom Boden bis zum Platz oben.
var climbs: Array[PackedVector3Array] = []
## Schnee auf allem, was oben flach ist.
var snowy := false

var _root: Node3D
var _solid: StaticBody3D
var _veil: StaticBody3D
var _polys: Dictionary = {} # [Oberfläche, Viertel] -> LowPoly


func _init(root: Node3D, random_seed := 4711) -> void:
	_root = root
	rng.seed = random_seed
	_solid = _body(LEVEL)
	_veil = _body(VEIL)


## Hängt die gesammelte Optik ein.
func finish() -> void:
	for key: Array in _polys:
		var surface: Material = null
		if key[0] != PLAIN:
			surface = SurfaceMaterial.make(Color.WHITE, key[0], -10000.0, true)
		(_polys[key] as LowPoly).commit(_root, true, surface)
	_polys.clear()


# --- Grundformen -----------------------------------------------------------------------------------

## Fester Quader, bottom = Mitte der Unterkante. turn dreht um die Hochachse, tilt neigt um x.
func block(bottom: Vector3, size: Vector3, color: Color, kind := PLAIN, turn := 0.0, tilt := 0.0) -> void:
	var at := Transform3D(Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, tilt), bottom + Vector3(0, size.y / 2.0, 0))
	solid(at, size)
	show(at, size, color, kind)
	if snowy and tilt == 0.0 and minf(size.x, size.z) >= 0.5:
		cap(bottom + Vector3(0, size.y, 0), Vector2(size.x, size.z), turn)


## Schneehaube auf einer Fläche (nur Optik, flach genug zum Darüberschauen).
func cap(top: Vector3, size: Vector2, turn := 0.0) -> void:
	var at := Transform3D(Basis(Vector3.UP, turn), top + Vector3(0, 0.05, 0))
	show(at, Vector3(size.x + 0.1, 0.12, size.y + 0.1), SNOW, PLASTER)


## Nur Kollision (Mitte und Lage frei).
func solid(at: Transform3D, size: Vector3, record := true) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_add_shape(_solid, shape, frame * at)
	if record:
		_record(frame * at, size)


## Nur Optik.
func show(at: Transform3D, size: Vector3, color: Color, kind := PLAIN, glow := false) -> void:
	var world := frame * at
	poly(kind, world.origin).box(size, world, tone(color, kind), glow)


## Nur Optik, einfacher: Mitte, Größe, Drehung.
func deco(center: Vector3, size: Vector3, color: Color, kind := PLAIN, turn := Vector3.ZERO, glow := false) -> void:
	show(Transform3D(Basis.from_euler(turn), center), size, color, kind, glow)


## Konvexer Körper aus Punkten (nur Kollision).
func hull(points: PackedVector3Array) -> void:
	var world := PackedVector3Array()
	var box := AABB(frame * points[0], Vector3.ZERO)
	for p in points:
		world.append(frame * p)
		box = box.expand(frame * p)
	var shape := ConvexPolygonShape3D.new()
	shape.points = world
	_add_shape(_solid, shape, Transform3D.IDENTITY)
	_record(Transform3D(Basis.IDENTITY, box.get_center()), box.size)


## Kegelstumpf mit Kollision.
func cone(bottom: float, top: float, height: float, at: Vector3, color: Color, sides := 8, kind := PLAIN, is_solid := true) -> void:
	var world := frame * at
	var turn := frame.basis.get_euler().y
	poly(kind, world).cone(bottom, top, height, world, tone(color, kind), sides, Vector3(0, turn, 0))
	if is_solid:
		var points := PackedVector3Array()
		for i in sides:
			var a := TAU * i / sides
			var way := Vector3(cos(a), 0, sin(a))
			points.append(at + way * bottom)
			if top > 0.01:
				points.append(at + way * top + Vector3(0, height, 0))
		if top <= 0.01:
			points.append(at + Vector3(0, height, 0))
		hull(points)


## Verbeulter Brocken um die Mitte at.
func blob(radius: Vector3, at: Vector3, color: Color, kind := PLAIN, rough := 0.12, is_solid := true) -> void:
	var world := frame * at
	poly(kind, world).rock(radius, world, tone(color, kind), rough, 8)
	if is_solid:
		var points := PackedVector3Array([at + Vector3(0, radius.y, 0), at - Vector3(0, radius.y, 0)])
		for v: float in [PI * 0.25, PI * 0.5, PI * 0.75]:
			for s in 8:
				var u := TAU * s / 8.0
				points.append(at + frame.basis.inverse() * (Vector3(sin(v) * cos(u), cos(v), sin(v) * sin(u)) * radius))
		hull(points)


## Liegende Walze (Rundballen, Rad, Stamm): at = Mitte, Achse entlang x von at.
func roller(at: Transform3D, radius: float, length: float, color: Color, sides := 10, kind := PLAIN, is_solid := true) -> void:
	var world := frame * at * Transform3D(Basis(Vector3.BACK, -PI / 2.0), Vector3(-length / 2.0, 0, 0))
	poly(kind, world.origin).cone(radius, radius, length, world.origin, tone(color, kind), sides, world.basis.orthonormalized().get_euler())
	if is_solid:
		var points := PackedVector3Array()
		for i in sides:
			var a := TAU * i / sides
			for x: float in [-0.5, 0.5]:
				points.append(at * Vector3(x * length, cos(a) * radius, sin(a) * radius))
		hull(points)


## Wasserfläche mit Wellen (nur Optik, man kann durchwaten). reach: halbe Größe.
func water(at: Vector3, reach: Vector2, deep: Color, shallow: Color, waves := 0.04, wave_scale := 9.0) -> void:
	if NetworkManager.is_dedicated_server():
		return
	const SEGMENTS := 28
	var rings := 6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for r in rings:
		for i in SEGMENTS:
			var p: Array[Vector3] = []
			for k: Array in [[r, i], [r, i + 1], [r + 1, i], [r + 1, i + 1]]:
				var a: float = TAU * k[1] / SEGMENTS
				var wobble: float = (1.0 + 0.08 * sin(a * 3.0 + 1.0) + 0.05 * sin(a * 5.0)) * k[0] / rings
				p.append(Vector3(cos(a) * reach.x * wobble, 0, sin(a) * reach.y * wobble))
			for v: Vector3 in [p[0], p[2], p[3], p[0], p[3], p[1]]:
				st.add_vertex(v)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://minigames/flieger/water.gdshader")
	mat.set_shader_parameter(&"wave_scale", wave_scale)
	mat.set_shader_parameter(&"wave_height", waves)
	mat.set_shader_parameter(&"wave_speed", 1.0)
	mat.set_shader_parameter(&"deep_color", deep)
	mat.set_shader_parameter(&"shallow_color", shallow)
	mat.set_shader_parameter(&"sky_color", shallow.lightened(0.3))
	mat.set_shader_parameter(&"crest_color", shallow.lightened(0.5))
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.transform = frame * Transform3D(Basis.IDENTITY, at)
	_root.add_child(node)


## Boden bis weit hinter den Kartenrand und die unsichtbare Grenze für Figuren. north: So weit reicht der sichtbare
## Boden nach Norden (dahinter Wasser).
func ground(color: Color, kind: int, half: float, north := 160.0) -> void:
	solid(Transform3D(Basis.IDENTITY, Vector3(0, -0.5, 0)), Vector3(320, 1, 320), false)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var deep := 160.0 if z > 0.0 else north
			deco(Vector3(x * 80.0, -0.05, z * deep / 2.0), Vector3(160, 0.1, deep), color, kind)
	var edge := _body(BORDER)
	for i in 4:
		var shape := BoxShape3D.new()
		shape.size = Vector3(half * 2.0 + 4.0, 40.0, 2.0)
		_add_shape(edge, shape, Transform3D(Basis(Vector3.UP, i * PI / 2.0), Vector3(0, 19, 0)).translated_local(Vector3(0, 0, half + 1.0)))


## Flacher, unregelmäßiger Fleck am Boden (nur Optik).
func patch(at: Vector3, radii: Vector2, color: Color, kind := DIRT, lift := 0.02, wobble := 0.1) -> void:
	const STEPS := 24
	var ring: Array[Vector3] = []
	for i in STEPS:
		var a := TAU * i / STEPS
		var k := 1.0 + wobble * (sin(a * 3.0 + at.x) + 0.6 * sin(a * 5.0 + at.z))
		ring.append(frame * (at + Vector3(cos(a) * radii.x * k, lift, sin(a) * radii.y * k)))
	var middle := frame * (at + Vector3(0, lift, 0))
	var to := poly(kind, middle)
	for i in STEPS:
		to.tri(middle, ring[i], ring[(i + 1) % STEPS], tone(color, kind))


## Weg als Band durch die Punkte (nur Optik).
func road(points: Array, width: float, color: Color, kind := DIRT, lift := 0.015) -> void:
	for i in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var way := (b - a).normalized() * width * 0.3
		var side := way.normalized().cross(Vector3.UP) * width / 2.0
		var up := Vector3(0, lift + i * 0.002, 0)
		var corners: Array[Vector3] = [a - way - side + up, b + way - side + up, b + way + side + up, a - way + side + up]
		for k in 4:
			corners[k] = frame * corners[k]
		var to := poly(kind, corners[0])
		to.quad(corners[0], corners[1], corners[2], corners[3], tone(color, kind))


## Sichtschutz ohne Kollision für Figuren und Kugeln.
func veil(center: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_add_shape(_veil, shape, frame * Transform3D(Basis.IDENTITY, center))


## Steht an dieser Stelle (Welt) bisher nichts? Für Blumen und Ähnliches.
func is_open(world: Vector3) -> bool:
	return not footprints.any(func(entry: Array) -> bool:
		var local: Vector2 = entry[0] * Vector2(world.x, world.z)
		return absf(local.x) < entry[1].x + 0.3 and absf(local.y) < entry[1].y + 0.3)


## Der Baukasten für eine Stelle (Weltkoordinaten), für Formen, die es hier nicht gibt.
func poly(kind: int, world: Vector3) -> LowPoly:
	var key := [kind, int(world.x > 0.0) + 2 * int(world.z > 0.0)]
	if not _polys.has(key):
		_polys[key] = LowPoly.new(rng.randi())
	return _polys[key]


## Der Oberflächen-Shader nimmt Eckfarben unverändert, das glatte Material rechnet sie selbst um.
static func tone(color: Color, kind: int) -> Color:
	return color if kind == PLAIN else color.srgb_to_linear()


func _body(layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	_root.add_child(body)
	return body


func _add_shape(body: StaticBody3D, shape: Shape3D, at: Transform3D) -> void:
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = at
	body.add_child(node)


func _record(world: Transform3D, size: Vector3) -> void:
	# Grundriss: gedreht um die Hochachse; geneigte Teile werden zum umschließenden Rechteck
	var x := Vector2(world.basis.x.x, world.basis.x.z)
	var half := Vector2(size.x, size.z) / 2.0
	var tall := size.y / 2.0
	var tilt := world.basis.z.y
	if absf(tilt) > 0.01:
		tall = absf(tilt) * half.y + absf(world.basis.y.y) * size.y / 2.0
		half.y = absf(world.basis.y.y) * half.y + absf(tilt) * size.y / 2.0
	var there := Transform2D(x.angle(), Vector2(world.origin.x, world.origin.z))
	footprints.append([there.affine_inverse(), half, world.origin.y - tall, world.origin.y + tall])


# --- Wände, Dächer, Treppen ----------------------------------------------------------------------------

## Wand von a nach b (Fußpunkte), die Außenseite liegt rechts von a nach b. openings: [Mitte ab a, Breite, unten, oben]
## ab Wandfuß. trim: Farbe der Rahmen (durchsichtig = keine), shutters: Farbe der Fensterläden.
func wall(a: Vector3, b: Vector3, height: float, openings: Array, color: Color, kind := PLASTER, trim := Color.TRANSPARENT,
		shutters := Color.TRANSPARENT, thick := 0.3) -> void:
	var length := a.distance_to(b)
	var way := (b - a) / length
	var out := way.cross(Vector3.UP)
	var turn := atan2(-way.z, way.x)
	var piece := func(from: float, to: float, low: float, high: float) -> void:
		if to - from > 0.01 and high - low > 0.01:
			block(a + way * (from + to) / 2.0 + Vector3(0, low, 0), Vector3(to - from, high - low, thick), color, kind, turn)
	var was_snowy := snowy
	snowy = false
	var x := 0.0
	for hole: Array in openings:
		var left: float = hole[0] - hole[1] / 2.0
		var right: float = hole[0] + hole[1] / 2.0
		piece.call(x, left, 0.0, height)
		piece.call(left, right, 0.0, hole[2])
		piece.call(left, right, hole[3], height)
		x = right
		if trim.a > 0.0:
			var middle: Vector3 = a + way * hole[0]
			var tall: float = hole[3] - hole[2]
			for side: float in [-1.0, 1.0]:
				deco(middle + way * side * (hole[1] / 2.0 + 0.06) + Vector3(0, hole[2] + tall / 2.0, 0), Vector3(0.12, tall + 0.2, thick + 0.1), trim, WOOD, Vector3(0, turn, 0))
			deco(middle + Vector3(0, hole[3] + 0.06, 0), Vector3(hole[1] + 0.3, 0.13, thick + 0.12), trim, WOOD, Vector3(0, turn, 0))
			if hole[2] > 0.3: # Fensterbank
				deco(middle + Vector3(0, hole[2] - 0.04, 0), Vector3(hole[1] + 0.36, 0.09, thick + 0.26), trim, WOOD, Vector3(0, turn, 0))
		if shutters.a > 0.0 and hole[2] > 0.3:
			var wide := minf(hole[1] / 2.0, 0.62)
			for side: float in [-1.0, 1.0]:
				var at: Vector3 = a + way * (hole[0] + side * (hole[1] / 2.0 + 0.14 + wide / 2.0)) + out * (thick / 2.0 + 0.04) \
						+ Vector3(0, (hole[2] + hole[3]) / 2.0, 0)
				deco(at, Vector3(wide, hole[3] - hole[2] + 0.08, 0.06), shutters, WOOD, Vector3(0, turn, 0))
				deco(at + out * 0.035, Vector3(wide * 0.62, 0.07, 0.03), shutters.lightened(0.25), WOOD, Vector3(0, turn, 0))
	piece.call(x, length, 0.0, height)
	snowy = was_snowy


## Fachwerk auf der Außenseite einer Wand: Ständer, Riegel und Streben (nur Optik, 4 cm vor dem Putz).
func timbering(a: Vector3, b: Vector3, height: float, openings: Array, color := TIMBER, thick := 0.3) -> void:
	var length := a.distance_to(b)
	var way := (b - a) / length
	var out := way.cross(Vector3.UP) * (thick / 2.0 + 0.02)
	var turn := atan2(-way.z, way.x)
	for y: float in [0.12, height - 0.12]:
		deco(a + way * length / 2.0 + out + Vector3(0, y, 0), Vector3(length + 0.1, 0.2, 0.09), color, WOOD, Vector3(0, turn, 0))
	var posts: Array[float] = [0.1, length - 0.1]
	for hole: Array in openings:
		posts.append(hole[0] - hole[1] / 2.0 - 0.8)
		posts.append(hole[0] + hole[1] / 2.0 + 0.8)
	posts.sort()
	for i in posts.size():
		if posts[i] < 0.0 or posts[i] > length:
			continue
		deco(a + way * posts[i] + out + Vector3(0, height / 2.0, 0), Vector3(0.18, height, 0.1), color, WOOD, Vector3(0, turn, 0))
		if i == 0 or posts[i] - posts[i - 1] < 0.7 or openings.any(func(hole: Array) -> bool: return hole[0] > posts[i - 1] and hole[0] < posts[i]):
			continue
		var gap := posts[i] - posts[i - 1]
		var lean := atan2(height - 0.3, gap) * (1.0 if i % 2 == 0 else -1.0)
		show(Transform3D(Basis(Vector3.UP, turn) * Basis(Vector3.BACK, lean), a + way * (posts[i] + posts[i - 1]) / 2.0 + out + Vector3(0, height / 2.0, 0)),
				Vector3(Vector2(gap, height - 0.3).length() - 0.15, 0.15, 0.07), color, WOOD)


## Satteldach über einem Rechteck (Mitte at auf Höhe der Mauerkrone, Breite x, Tiefe z), First entlang z, mit along_x
## entlang x. Dachflächen und Giebel sind fest. gable: Farbe der Giebel, durchsichtig = offen.
func roof(at: Vector3, size: Vector2, rise: float, color: Color, gable: Color, along_x := false, kind := PLASTER, over := 0.45) -> void:
	var old := frame
	frame = frame * Transform3D(Basis(Vector3.UP, PI / 2.0 if along_x else 0.0), at)
	var wide := size.y if along_x else size.x
	var deep := size.x if along_x else size.y
	var half := wide / 2.0
	var slope := atan2(rise, half)
	var length := Vector2(half, rise).length() + over
	for side: float in [-1.0, 1.0]:
		var middle := Vector3(side * (half + over * cos(slope)) / 2.0, (rise - over * sin(slope)) / 2.0 + 0.09, 0)
		var lie := Transform3D(Basis(Vector3.BACK, -side * slope), middle)
		solid(lie, Vector3(length, 0.18, deep + over * 2.0), false)
		show(lie, Vector3(length, 0.18, deep + over * 2.0), color.darkened(0.05 * (side + 1.0)), WOOD)
		if snowy:
			show(lie.translated_local(Vector3(-side * 0.02, 0.15, 0)), Vector3(length + 0.02, 0.18, deep + over * 2.0 + 0.1), SNOW.darkened(0.02 * (side + 1.0)), PLASTER)
		else: # Ziegelreihen
			var rows := int(length / 0.6)
			for r in rows:
				show(lie.translated_local(Vector3(side * (r + 0.5 - rows / 2.0) * length / rows, 0.1, 0)), Vector3(0.07, 0.05, deep + over * 2.0), color.darkened(0.2), WOOD)
	deco(Vector3(0, rise + (0.32 if snowy else 0.2), 0), Vector3(0.3, 0.16, deep + over * 2.0 + 0.06), SNOW if snowy else color.darkened(0.25), WOOD)
	if gable.a > 0.0:
		for z: float in [-deep / 2.0 + 0.15, deep / 2.0 - 0.15]:
			var points := PackedVector3Array()
			for d: float in [-0.15, 0.15]:
				points.append_array([Vector3(-half, 0, z + d), Vector3(half, 0, z + d), Vector3(0, rise, z + d)])
			hull(points)
			footprints.pop_back()
			var to := poly(kind, frame.origin)
			var paint := tone(gable, kind)
			var p: Array[Vector3] = []
			for point in points:
				p.append(frame * point)
			to.tri(p[3], p[5], p[4], paint)
			to.tri(p[1], p[2], p[0], paint)
	frame = old


## Treppe von foot nach top (Fußpunkte auf beiden Ebenen): schräge Fläche mit Stufen darauf. before und after hängen
## Wegpunkte für die Bots an. rail: Geländer aus zwei dünnen Holmen (ohne Kollision).
func stairs(foot: Vector3, top: Vector3, width: float, color: Color, kind := WOOD, before: Array = [], after: Array = [], rail := true) -> void:
	var flat := Vector3(top.x - foot.x, 0, top.z - foot.z)
	var turn := atan2(-flat.x, -flat.z) # -z zeigt bergauf
	var tilt := atan2(top.y - foot.y, flat.length())
	var length := foot.distance_to(top) + 0.12
	var lie := Transform3D(Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, tilt), (foot + top) / 2.0).translated_local(Vector3(0, -0.13, -0.03))
	solid(lie, Vector3(width, 0.26, length))
	var count := maxi(2, roundi((top.y - foot.y) / 0.21))
	for i in count:
		var k := (i + 0.5) / count
		var at := foot.lerp(top, k)
		deco(at + Vector3(0, -0.06, 0), Vector3(width, 0.12, flat.length() / count + 0.05), color.darkened(0.06 * (i % 2)), kind, Vector3(0, turn, 0))
	for side: float in [-1.0, 1.0]:
		show(lie.translated_local(Vector3(side * (width / 2.0 - 0.02), -0.02, 0)), Vector3(0.12, 0.3, length), color.darkened(0.25), kind)
		if rail:
			show(lie.translated_local(Vector3(side * (width / 2.0 - 0.04), 1.05, 0)), Vector3(0.07, 0.07, length), color.darkened(0.2), kind)
			for i in 4:
				deco(foot.lerp(top, (i + 0.5) / 4.0) + Basis(Vector3.UP, turn) * Vector3(side * (width / 2.0 - 0.04), 0.45, 0), Vector3(0.07, 0.95, 0.07), color.darkened(0.2), kind, Vector3(0, turn, 0))
	var path := PackedVector3Array()
	for p: Vector3 in before:
		path.append(frame * p)
	path.append(frame * foot)
	path.append(frame * top)
	for p: Vector3 in after:
		path.append(frame * p)
	if not before.is_empty():
		climbs.append(path)


## Brüstung (fest, 1 m hoch, zum Ducken dahinter) von a nach b.
func rail(a: Vector3, b: Vector3, color: Color, kind := WOOD, height := 1.0) -> void:
	var was := snowy
	snowy = false
	var way := b - a
	var turn := atan2(-way.z, way.x)
	block((a + b) / 2.0, Vector3(way.length() + 0.12, height, 0.14), color, kind, turn)
	deco((a + b) / 2.0 + Vector3(0, height + 0.03, 0), Vector3(way.length() + 0.2, 0.09, 0.24), color.darkened(0.2), kind, Vector3(0, turn, 0))
	for i in maxi(2, int(way.length() / 0.5)): # Fugen zwischen den Brettern
		deco(a.lerp(b, (i + 0.5) / maxi(2, int(way.length() / 0.5))) + Vector3(0, height / 2.0, 0), Vector3(0.03, height - 0.06, 0.16), color.darkened(0.35), kind, Vector3(0, turn, 0))
	snowy = was


## Begehbares Haus. at = Mitte am Boden, size = Breite x, Wandhöhe, Tiefe z. sides: { "s": Öffnungen, … } mit
## s = +z, o = +x, n = -z, w = -x; Öffnungen wie bei wall(), aber von der Wandmitte gemessen (positiv = nach rechts,
## von außen gesehen links herum gezählt, siehe _side). look: "wall", "roof", "trim", "shutters", "timber", "floor",
## "kind", "along_x", "rise", "ceiling" (false = offen bis zum Dach), "chimney".
func house(at: Vector3, size: Vector3, sides: Dictionary, look: Dictionary) -> void:
	var paint: Color = look.get("wall", Color(0.88, 0.82, 0.7))
	var kind: int = look.get("kind", PLASTER)
	var corners := corners_of(at, Vector2(size.x, size.z))
	for i in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		var holes: Array = []
		for hole: Array in sides.get("sonw"[i], []):
			holes.append([hole[0] + a.distance_to(b) / 2.0, hole[1], hole[2], hole[3]])
		wall(a, b, size.y, holes, paint, kind, look.get("trim", Color(0.94, 0.92, 0.86)), look.get("shutters", Color.TRANSPARENT))
		if look.has("timber"):
			timbering(a, b, size.y, holes, look["timber"])
	if look.has("floor"):
		deco(at + Vector3(0, 0.02, 0), Vector3(size.x - 0.2, 0.05, size.z - 0.2), look["floor"], WOOD)
	if look.get("ceiling", true):
		solid(Transform3D(Basis.IDENTITY, at + Vector3(0, size.y + 0.05, 0)), Vector3(size.x, 0.12, size.z), false)
		deco(at + Vector3(0, size.y + 0.05, 0), Vector3(size.x, 0.12, size.z), Color(0.5, 0.38, 0.27), WOOD)
	if look.has("roof"):
		var along: bool = look.get("along_x", false)
		var rise: float = look.get("rise", (size.z if along else size.x) * 0.36)
		roof(at + Vector3(0, size.y, 0), Vector2(size.x + 0.3, size.z + 0.3), rise, look["roof"], look.get("gable", paint), along, kind)
		if look.get("chimney", true):
			var spot := at + (Vector3(size.x * 0.28, size.y, -size.z * 0.2) if along else Vector3(size.x * 0.2, size.y, -size.z * 0.28))
			block(spot, Vector3(0.7, rise + 0.5, 0.7), Color(0.55, 0.4, 0.36), STONE)
			footprints.pop_back()


## Ecken eines Rechtecks, so herum, dass wall() außen richtig liegt (s, o, n, w).
static func corners_of(at: Vector3, size: Vector2) -> Array[Vector3]:
	var h := size / 2.0
	return [at + Vector3(-h.x, 0, h.y), at + Vector3(h.x, 0, h.y), at + Vector3(h.x, 0, -h.y), at + Vector3(-h.x, 0, -h.y)]


# --- Natur und Kleinkram -----------------------------------------------------------------------------------

func tree(at: Vector3, height := 5.6, color := Color(0.34, 0.56, 0.26)) -> void:
	cone(height * 0.06, height * 0.04, height * 0.6, at, LowPoly.BARK, 6)
	blob(Vector3(0.27, 0.23, 0.27) * height, at + Vector3(0, height * 0.75, 0), color.lightened(0.05))
	var turn := rng.randf() * TAU
	for i in 2:
		var side := Vector3.FORWARD.rotated(Vector3.UP, turn + i * 2.4) * height * 0.19
		blob(Vector3.ONE * height * 0.18, at + side + Vector3(0, height * (0.58 + i * 0.07), 0), color.darkened(0.06 * i))


func pine(at: Vector3, height := 6.0, color := Color(0.15, 0.38, 0.25)) -> void:
	cone(height * 0.05, height * 0.04, height * 0.3, at, LowPoly.BARK, 6)
	for i in 3:
		var foot := at + Vector3(0, height * (0.17 + i * 0.2), 0)
		var wide := height * (0.26 - i * 0.06)
		cone(wide, 0.0, height * 0.43, foot, color.lightened(i * 0.05), 8)
		if snowy:
			cone(wide * 0.72, 0.0, height * 0.36, foot + Vector3(0, height * 0.085, 0), SNOW, 8, PLAIN, false)


## Büsche in Kastenform: feste Hecke.
func hedge(at: Vector3, size: Vector3, turn := 0.0, color := Color(0.27, 0.47, 0.22)) -> void:
	block(at, size, color, GRASS, turn)
	var there := Transform3D(Basis(Vector3.UP, turn), at)
	var count := int(maxf(size.x, size.z) / 0.75)
	for i in count:
		var along := ((i + 0.5) / count - 0.5) * maxf(size.x, size.z)
		var p := Vector3(along, size.y - 0.08, 0) if size.x > size.z else Vector3(0, size.y - 0.08, along)
		var world := frame * there * p
		poly(PLAIN, world).rock(Vector3(0.55, 0.22, 0.55), world, color.lightened(rng.randf_range(0.0, 0.12)), 0.2, 6)
		for side: float in [-1.0, 1.0]:
			var face := Vector3(along, rng.randf_range(0.4, size.y - 0.4), side * size.z / 2.0) if size.x > size.z \
					else Vector3(side * size.x / 2.0, rng.randf_range(0.4, size.y - 0.4), along)
			world = frame * there * face
			poly(PLAIN, world).rock(Vector3(0.4, 0.4, 0.4) - (Vector3(0, 0, 0.26) if size.x > size.z else Vector3(0.26, 0, 0)), world, color.lightened(rng.randf_range(0.0, 0.1)), 0.2, 6)


func rock(at: Vector3, radius: Vector3, color := Color(0.52, 0.51, 0.53)) -> void:
	blob(radius, at + Vector3(0, radius.y * 0.55, 0), color, STONE, 0.1)
	if snowy:
		var world := frame * (at + Vector3(0, radius.y * 1.18, 0))
		poly(PLASTER, world).rock(Vector3(0.75, 0.42, 0.75) * radius, world, tone(SNOW, PLASTER), 0.08, 8)


## Trockenmauer mit Decksteinen.
func stone_wall(at: Vector3, size: Vector3, turn := 0.0, color := Color(0.6, 0.57, 0.52)) -> void:
	block(at, size, color, STONE, turn)
	if snowy:
		return
	var there := Transform3D(Basis(Vector3.UP, turn), at)
	var long := size.x >= size.z
	var count := int(maxf(size.x, size.z) / 0.7)
	for i in count:
		var along := ((i + 0.5) / count - 0.5) * maxf(size.x, size.z)
		var lie := there.translated_local(Vector3(along, size.y + 0.03, 0) if long else Vector3(0, size.y + 0.03, along))
		show(lie, Vector3(0.62, 0.16, size.z + 0.14) if long else Vector3(size.x + 0.14, 0.16, 0.62), color.lightened(rng.randf_range(0.0, 0.14)), STONE)
	for i in count * 2: # einzelne Steine treten hervor
		var along := rng.randf_range(-0.47, 0.47) * maxf(size.x, size.z)
		var y := rng.randf_range(0.2, size.y - 0.3)
		show(there.translated_local(Vector3(along, y, 0) if long else Vector3(0, y, along)),
				Vector3(rng.randf_range(0.3, 0.6), 0.22, size.z + 0.08) if long else Vector3(size.x + 0.08, 0.22, rng.randf_range(0.3, 0.6)),
				color.darkened(rng.randf_range(0.04, 0.2)), STONE)


## Holzkiste mit Rahmen, Kante size.
func crate(at: Vector3, size := 1.6, turn := 0.0, color := Color(0.64, 0.46, 0.27)) -> void:
	block(at, Vector3.ONE * size, color, WOOD, turn)
	var there := Transform3D(Basis(Vector3.UP, turn), at + Vector3(0, size / 2.0, 0))
	var bar := size * 0.1
	for y: float in [-1.0, 1.0]:
		show(there.translated_local(Vector3(0, y * (size - bar) / 2.0, 0)), Vector3(size + 0.05, bar, size + 0.05), color.darkened(0.28), WOOD)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			show(there.translated_local(Vector3(x, 0, z) * (size - bar) / 2.0), Vector3(bar + 0.05, size, bar + 0.05), color.darkened(0.28), WOOD)
	show(there * Transform3D(Basis(Vector3.BACK, PI / 4.0), Vector3.ZERO), Vector3(size * 1.2, bar, size + 0.03), color.darkened(0.2), WOOD)


func barrel(at: Vector3, color := Color(0.5, 0.34, 0.2), height := 1.2) -> void:
	cone(height * 0.32, height * 0.32, height, at, color, 10, WOOD)
	for y: float in [0.14, 0.5, 0.86]:
		var world := frame * (at + Vector3(0, height * y - 0.04, 0))
		poly(PLAIN, world).cone(height * 0.335, height * 0.335, 0.08, world, Color(0.3, 0.3, 0.33), 10, Vector3(0, frame.basis.get_euler().y, 0))


## Gestapelte Scheite zwischen Pfosten, entlang x.
func wood_pile(at: Vector3, size: Vector3, turn := 0.0) -> void:
	var there := Transform3D(Basis(Vector3.UP, turn), at)
	solid(there.translated_local(Vector3(0, size.y / 2.0, 0)), size)
	show(there.translated_local(Vector3(0, size.y / 2.0, 0)), size - Vector3(0.08, 0.08, 0.16), TIMBER.darkened(0.4))
	var logs := maxi(1, int(size.x / 0.36))
	var rows := maxi(1, int(size.y / 0.34))
	for r in rows:
		for i in logs:
			var x := ((i + 0.5 + 0.25 * (r % 2)) / (logs + 0.25) - 0.5) * size.x
			roller(there * Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(x, (r + 0.5) * size.y / rows, 0)), 0.17, size.z,
					Color(0.74, 0.58, 0.38).darkened(rng.randf_range(0.0, 0.2)), 6, PLAIN, false)
	for side: float in [-1.0, 1.0]:
		show(there.translated_local(Vector3(side * size.x / 2.0, size.y / 2.0 + 0.1, 0)), Vector3(0.14, size.y + 0.3, size.z), TIMBER, WOOD)
	if snowy:
		cap(at + Vector3(0, size.y, 0), Vector2(size.x, size.z), turn)


## Laterne; light = echte Lichtquelle mit dieser Reichweite (0 = nur der helle Kopf).
func lamp(at: Vector3, height := 3.4, light := 0.0, color := Color(1.0, 0.82, 0.5)) -> void:
	var world := frame * at
	poly(PLAIN, world).lamp(world, height, Color(0.15, 0.16, 0.2), color)
	solid(Transform3D(Basis.IDENTITY, at + Vector3(0, height / 2.0, 0)), Vector3(0.14, height, 0.14))
	if light > 0.0:
		glow_light(at + Vector3(0, height, 0), light, color)


func glow_light(at: Vector3, reach: float, color: Color, energy := 2.2) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var node := OmniLight3D.new()
	node.light_color = color
	node.light_energy = energy
	node.omni_range = reach
	node.position = frame * at
	_root.add_child(node)


## Einrichtung einer Stube: Tisch mit Stühlen, Bett, Ofen und Regal an den Wänden (Mitte at, Raumgröße innen).
func furnish(at: Vector3, room: Vector2, blanket := Color(0.7, 0.25, 0.25)) -> void:
	var was := snowy
	snowy = false
	var h := room / 2.0
	# Bett in der Ecke
	var bed := at + Vector3(h.x - 0.65, 0, -h.y + 1.15)
	block(bed, Vector3(1.1, 0.5, 2.1), Color(0.5, 0.34, 0.2), WOOD)
	deco(bed + Vector3(0, 0.56, 0.2), Vector3(1.04, 0.16, 1.6), blanket, PLASTER)
	deco(bed + Vector3(0, 0.58, -0.8), Vector3(0.9, 0.18, 0.4), Color(0.95, 0.94, 0.9), PLASTER)
	deco(bed + Vector3(0, 0.5, -1.05), Vector3(1.14, 1.0, 0.1), Color(0.42, 0.28, 0.17), WOOD)
	# Regal
	var shelf := at + Vector3(-h.x + 0.25, 0, h.y - 0.9)
	block(shelf, Vector3(0.4, 1.9, 1.3), Color(0.46, 0.31, 0.19), WOOD)
	for i in 3:
		for k in 4:
			deco(shelf + Vector3(0.2, 0.42 + i * 0.55, -0.45 + k * 0.3), Vector3(0.08, rng.randf_range(0.2, 0.34), 0.2), Color.from_hsv(rng.randf(), 0.5, 0.75))
	# Ofen
	var stove := at + Vector3(-h.x + 0.5, 0, -h.y + 0.55)
	block(stove, Vector3(0.8, 1.15, 0.8), Color(0.24, 0.25, 0.28))
	deco(stove + Vector3(0.41, 0.5, 0), Vector3(0.04, 0.34, 0.42), Color(1.0, 0.55, 0.2), PLAIN, Vector3.ZERO, true)
	deco(stove + Vector3(0, 2.0, 0), Vector3(0.2, 1.8, 0.2), Color(0.2, 0.2, 0.22))
	snowy = was
