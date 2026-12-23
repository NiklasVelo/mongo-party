extends RefCounted
## Schmuck der Piratenschiffe: Planken, Heckspiegel mit Fenstern, Galionsfigur, gewölbte Segel, Wanten, Wimpel und
## Kielwasser. Nur Bild; alles steht außerhalb der Lauffläche an Deck. Teile in Mannschaftsfarbe bekommen das
## Material paint oder stripe, damit die Eroberung sie umfärben kann (schiff_look.gd, recolor).

const Rules := preload("res://minigames/piratenschiffe/schiff_rules.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const WakeShader := preload("res://minigames/piratenschiffe/kielwasser.gdshader")

const WOOD := Color(0.56, 0.37, 0.22)
const DARK := Color(0.32, 0.2, 0.14)
const GOLD := Color(0.96, 0.74, 0.28)
const CREAM := Color(0.97, 0.93, 0.83)
const BACK := 0.06 # Dicke der Segel
const WINDOW := Color(1.9, 1.25, 0.5)


## outline: Umriss des Decks (schiff_look.gd, hull_outline).
static func dress(body: Node3D, outline: PackedVector2Array, paint: Material, stripe: Material) -> void:
	var poly := LowPoly.new(11)
	var painted := LowPoly.new(12)
	var flags := LowPoly.new(13)
	_hull(poly, painted, outline)
	_deck(poly)
	_stern(poly, painted)
	_bow(poly)
	_rigging(poly)
	_bunting(poly, flags)
	_jib(body, stripe)
	poly.commit(body)
	painted.commit(body).material_override = paint
	var cloth := flags.commit(body, false)
	cloth.material_override = stripe


static func _hull(poly: LowPoly, painted: LowPoly, outline: PackedVector2Array) -> void:
	var rng := poly.rng
	for k in outline.size():
		var p0 := outline[k]
		var p1 := outline[(k + 1) % outline.size()]
		if absf(p0.y - 11.0) < 0.01 and absf(p1.y - 11.0) < 0.01:
			continue
		var pieces := maxi(1, int(p0.distance_to(p1) / 3.0))
		var angle := atan2(p1.x - p0.x, p1.y - p0.y)
		for row in 6: # Planken, Reihe für Reihe
			var y := 0.0 + row * 0.33
			var scale := lerpf(0.83, 1.0, clampf(y / 2.0, 0.0, 1.0))
			for n in pieces:
				var mid := p0.lerp(p1, (n + 0.5) / pieces)
				var at := Vector3(mid.x * scale, y, mid.y)
				var size := Vector3(0.14, 0.29, p0.distance_to(p1) / pieces - 0.03)
				if row == 4:
					painted.block(size + Vector3(0.06, 0.04, 0.03), at, Color.WHITE, Vector3(0, angle, 0))
				else:
					poly.block(size, at, (WOOD if row % 2 else WOOD.darkened(0.14)).lightened(rng.randf() * 0.07), Vector3(0, angle, 0))
		var middle := (p0 + p1) / 2.0
		poly.block(Vector3(0.3, 0.09, p0.distance_to(p1) + 0.1), Vector3(middle.x, 1.98, middle.y), GOLD, Vector3(0, angle, 0))
		poly.block(Vector3(0.36, 0.05, p0.distance_to(p1) + 0.1), Vector3(middle.x, 2.98, middle.y), GOLD.darkened(0.1), Vector3(0, angle, 0))
		# Pfosten der Reling
		for n in pieces * 2 + 1:
			var spot := p0.lerp(p1, float(n) / (pieces * 2))
			poly.block(Vector3(0.28, 0.92, 0.16), Vector3(spot.x, 2.46, spot.y), WOOD.darkened(0.1), Vector3(0, angle, 0))
	for i in Rules.STATIONS.size(): # Rahmen der Stückpforten
		if Rules.station_kind(i) != Rules.Kind.CANNON:
			continue
		var side := -float(Rules.station_side(i))
		var z: float = (Rules.STATIONS[i]["pos"] as Vector3).z
		var x := side * (Rules.deck_half_width(z) + 0.42)
		for turn: float in [-0.55, 0.55]:
			poly.block(Vector3(0.12, 1.1, 0.14), Vector3(x, 2.55, z + turn), GOLD)
		poly.block(Vector3(0.12, 0.14, 1.24), Vector3(x, 3.08, z), GOLD)


## Dielen, Gräting und Taurollen; flach, nichts steht im Laufweg.
static func _deck(poly: LowPoly) -> void:
	var rng := poly.rng
	for i in 13:
		var x := (i - 6) * 0.52
		var z := 10.6
		while z > -10.0:
			var long := rng.randf_range(2.6, 4.4)
			var middle := z - long / 2.0
			if absf(x) < Rules.deck_half_width(middle - long / 2.0) + 0.15 and middle - long / 2.0 > -10.4:
				poly.block(Vector3(0.49, 0.012, long - 0.04), Vector3(x, Rules.DECK_Y + 0.026, middle), Color(0.77, 0.59, 0.39).lightened(rng.randf() * 0.1).darkened(rng.randf() * 0.1))
			z -= long
	for x in 5: # Gräting über dem Laderaum
		poly.block(Vector3(0.08, 0.02, 1.9), Vector3(-0.7 + x * 0.35, Rules.DECK_Y + 0.045, -4.3), DARK)
		poly.block(Vector3(1.5, 0.02, 0.08), Vector3(0, Rules.DECK_Y + 0.045, -5.1 + x * 0.4), DARK)
	# Heckkante hinter dem Steuermann: Fässer und Kiste, außerhalb der Lauffläche
	for x: float in [-2.7, -2.0, 2.5]:
		poly.cone(0.3, 0.3, 0.8, Vector3(x, Rules.DECK_Y, 10.35), WOOD.lightened(0.08), 9)
		for y: float in [0.16, 0.56]:
			poly.cone(0.32, 0.32, 0.07, Vector3(x, Rules.DECK_Y + y, 10.35), Color(0.3, 0.3, 0.35), 9)
	poly.block(Vector3(0.9, 0.5, 0.55), Vector3(1.4, Rules.DECK_Y + 0.25, 10.4), WOOD.darkened(0.15))
	poly.block(Vector3(0.94, 0.12, 0.6), Vector3(1.4, Rules.DECK_Y + 0.52, 10.4), GOLD)


static func _stern(poly: LowPoly, painted: LowPoly) -> void:
	var back := 11.22
	painted.block(Vector3(6.1, 1.5, 0.3), Vector3(0, 0.45, 11.05), Color.WHITE)
	poly.block(Vector3(6.6, 0.16, 0.5), Vector3(0, 1.22, 11.1), GOLD)
	poly.block(Vector3(6.2, 0.14, 0.45), Vector3(0, -0.24, 11.08), GOLD)
	for i in 4: # Kajütfenster
		var x := -2.1 + i * 1.4
		poly.block(Vector3(0.98, 1.06, 0.1), Vector3(x, 0.5, back), DARK)
		poly.block(Vector3(0.8, 0.88, 0.1), Vector3(x, 0.5, back + 0.03), WINDOW, Vector3.ZERO, true)
		poly.block(Vector3(0.06, 0.88, 0.1), Vector3(x, 0.5, back + 0.06), DARK)
		poly.block(Vector3(0.8, 0.06, 0.1), Vector3(x, 0.6, back + 0.06), DARK)
	for i in 5:
		poly.cone(0.12, 0.1, 1.3, Vector3(-2.8 + i * 1.4, -0.18, back + 0.02), GOLD, 7)
	# Wappen: gekreuzte Säbel auf goldener Scheibe
	poly.cone(0.62, 0.62, 0.12, Vector3(0, 2.35, back - 0.02), GOLD, 14, Vector3(PI / 2.0, 0, 0))
	poly.cone(0.5, 0.5, 0.15, Vector3(0, 2.35, back - 0.02), DARK, 14, Vector3(PI / 2.0, 0, 0))
	for turn: float in [-0.75, 0.75]:
		poly.block(Vector3(0.1, 0.92, 0.05), Vector3(0, 2.38, back + 0.16), Color(0.9, 0.93, 0.98), Vector3(0, 0, turn))
		poly.block(Vector3(0.3, 0.08, 0.07), Vector3(sin(turn) * 0.27, 2.12, back + 0.17), GOLD, Vector3(0, 0, turn))
	for side: float in [-1.0, 1.0]:
		for k in 3: # Schnecken an den Seiten
			poly.cone(0.3 - k * 0.08, 0.3 - k * 0.08, 0.1, Vector3(side * 2.1, 2.35, back - 0.04 + k * 0.05), GOLD if k % 2 == 0 else DARK, 10, Vector3(PI / 2.0, 0, 0))
		poly.block(Vector3(0.12, 0.7, 0.12), Vector3(side * 3.2, 3.4, 11.0), DARK)
		poly.cone(0.3, 0.12, 0.28, Vector3(side * 3.2, 4.02, 11.0), GOLD, 7)
		poly.block(Vector3(0.12, 3.0, 0.5), Vector3(side * 0.0, -0.6, 11.45), DARK) # Ruderblatt


## Bug mit goldenem Seepferd als Galionsfigur.
static func _bow(poly: LowPoly) -> void:
	var last := Vector3(0, 0.9, -11.6)
	for k in 7:
		var t := k / 6.0
		var next := Vector3(0, 1.1 + t * 1.75, -11.8 - sin(t * PI) * 0.75 - t * 0.25)
		poly.rock(Vector3(0.24 + 0.1 * sin(t * PI), 0.3, 0.28 + 0.1 * sin(t * PI)), next, GOLD, 0.0, 8)
		poly.block(Vector3(0.05, 0.22, 0.24), next + Vector3(0, 0.05, 0.36), GOLD.darkened(0.18), Vector3(0.6, 0, 0))
		last = next
	poly.rock(Vector3(0.25, 0.27, 0.36), last + Vector3(0, 0.25, -0.12), GOLD, 0.0, 8)
	poly.cone(0.12, 0.08, 0.5, last + Vector3(0, 0.22, -0.35), GOLD, 6, Vector3(-PI / 2.0 - 0.3, 0, 0))
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.05, 0.09, 0.09), last + Vector3(side * 0.22, 0.34, -0.22), DARK)
		poly.cone(0.3, 0.3, 0.12, Vector3(side * 0.95, 1.4, -10.75), Color(0.24, 0.24, 0.28), 8, Vector3(0, 0, PI / 2.0)) # Ankerklüse
		poly.block(Vector3(0.12, 1.4, 0.12), Vector3(side * 1.25, 0.75, -10.6), Color(0.24, 0.24, 0.28))
		poly.block(Vector3(0.12, 0.14, 0.9), Vector3(side * 1.25, 0.1, -10.6), Color(0.24, 0.24, 0.28))


static func _line(poly: LowPoly, a: Vector3, b: Vector3, thick := 0.05, color := Color(0.4, 0.31, 0.2)) -> void:
	var way := b - a
	poly.box(Vector3(thick, way.length(), thick), Transform3D(Basis(Quaternion(Vector3.UP, way.normalized())), (a + b) / 2.0), color)


static func _rigging(poly: LowPoly) -> void:
	var top := Vector3(0, Rules.NEST_Y - 1.0, Rules.MAST_Z)
	for side: float in [-1.0, 1.0]:
		var a := top + Vector3(side * 1.1, 0, 0)
		var front := Vector3(side * (Rules.HALF_WIDTH - 0.15), 2.9, Rules.MAST_Z - 2.0)
		var back := Vector3(side * (Rules.HALF_WIDTH - 0.15), 2.9, Rules.MAST_Z + 1.5)
		for k in range(6, 15): # Webeleinen erst weit oben, sonst versperren sie an der Kanone die Sicht
			var t := k / 15.0
			_line(poly, front.lerp(a, t), back.lerp(a, t), 0.04)
		var middle := (front + back) / 2.0
		_line(poly, middle, a)
	var mast_top := Vector3(0, Rules.NEST_Y + 3.6, Rules.MAST_Z)
	_line(poly, mast_top, Vector3(0, 3.6, -14.6), 0.06)
	for y: float in [6.0, 12.0]: # Eisenringe am Mast
		poly.cone(0.46, 0.46, 0.22, Vector3(0, y, Rules.MAST_Z), Color(0.28, 0.28, 0.33), 9)
	poly.rock(Vector3.ONE * 0.36, Vector3(0, Rules.NEST_Y + 4.1, Rules.MAST_Z), GOLD, 0.0, 8)


## Vorsegel am Bugspriet: Bahnen vom Fuß zur Spitze, jede zweite in Mannschaftsfarbe. Ohne Schatten, der
## läge fast in der Fläche und gäbe Flecken.
static func _jib(body: Node3D, stripe: Material) -> void:
	var cloth := LowPoly.new(14)
	var band := LowPoly.new(15)
	var tip := Vector3(0, 3.4, -14.2)
	var high := Vector3(0, 13.6, -4.9)
	var low := Vector3(0, 4.8, -4.7)
	const ROWS := 7
	for k in ROWS:
		var tool := band if k % 3 == 1 else cloth
		var tint := Color.WHITE if k % 3 == 1 else CREAM
		var edge: Array[Vector3] = []
		for t: float in [float(k) / ROWS, float(k + 1) / ROWS]:
			var a := tip.lerp(high, t)
			var b := low.lerp(high, t)
			edge.append_array([a, (a + b) / 2.0 + Vector3(0.7 * sin((1.0 - t) * PI * 0.8), 0, 0), b])
		for n in 2:
			var back := Vector3(BACK, 0, 0)
			tool.quad(edge[n], edge[n + 1], edge[n + 4], edge[n + 3], tint)
			tool.quad(edge[n + 1] - back, edge[n] - back, edge[n + 3] - back, edge[n + 4] - back, tint)
	cloth.commit(body, false)
	band.commit(body, false).material_override = stripe


## Wimpelkette vom Masttopp zum Heck, abwechselnd hell und in Mannschaftsfarbe.
static func _bunting(poly: LowPoly, flags: LowPoly) -> void:
	var from := Vector3(0, Rules.NEST_Y + 3.4, Rules.MAST_Z)
	for side: float in [-1.0, 1.0]:
		var to := Vector3(side * 3.2, 4.0, 11.0)
		var last := from
		for k in range(1, 17):
			var t := k / 16.0
			var at := from.lerp(to, t) - Vector3(0, sin(t * PI) * 1.6, 0)
			_line(poly, last, at, 0.035)
			var tool := flags if k % 2 else poly
			var tint := Color.WHITE if k % 2 else CREAM
			var a := last.lerp(at, 0.15)
			var b := last.lerp(at, 0.75)
			var c := (a + b) / 2.0 - Vector3(0, 0.75, 0)
			tool.tri(a, b, c, tint)
			tool.tri(b, a, c, tint)
			last = at


## Gewölbtes Segel (oben bei y = 0, height nach unten); Streifen in Mannschaftsfarbe, Naht und Zierrand.
static func sail(parent: Node3D, width: float, height: float, stripe: Material) -> void:
	var cloth := LowPoly.new(21)
	var band := LowPoly.new(22)
	const ACROSS := 8
	const DOWN := 9
	var points: Array = []
	for y in DOWN + 1:
		var row: Array[Vector3] = []
		for x in ACROSS + 1:
			var u := float(x) / ACROSS * 2.0 - 1.0
			var v := float(y) / DOWN
			var bulge := (1.0 - u * u * 0.8) * sin(clampf(v * 0.92 + 0.08, 0.0, 1.0) * PI) * 1.15
			var wide := width / 2.0 * (0.94 + 0.06 * v)
			row.append(Vector3(u * wide, -v * height + u * u * 0.22 * v, -bulge))
		points.append(row)
	for y in DOWN:
		for x in ACROSS:
			var coloured := y == 3 or y == 4 or y == 7
			var tool := band if coloured else cloth
			var tint := Color.WHITE if coloured else CREAM.darkened(0.05 * ((x + 1) % 2))
			var a: Vector3 = points[y][x]
			var b: Vector3 = points[y][x + 1]
			var c: Vector3 = points[y + 1][x + 1]
			var d: Vector3 = points[y + 1][x]
			tool.quad(a, b, c, d, tint)
			var back := Vector3(0, 0, BACK) # Rückseite mit Abstand, sonst flimmern beide ineinander
			tool.quad(b + back, a + back, d + back, c + back, tint)
	for x in ACROSS + 1: # Schlaufen an der Rah
		cloth.block(Vector3(0.1, 0.3, 0.34), (points[0][x] as Vector3) + Vector3(0, 0.05, 0.05), Color(0.45, 0.34, 0.2))
	cloth.commit(parent)
	band.commit(parent).material_override = stripe


## Schaumspur auf dem Wasser; hängt am Schiff, aber nicht am schaukelnden Rumpf. Liefert ihr Material.
static func wake(root: Node3D) -> ShaderMaterial:
	var node := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(17, 52)
	node.mesh = plane
	node.position = Vector3(0, 0.24, 14.0)
	var material := ShaderMaterial.new()
	material.shader = WakeShader
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)
	return material
