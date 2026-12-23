extends Node3D
## Leben am Boden der Flieger-Karte, nur Bild: Dörfer mit Straßen und Brücken, Ackerfurchen, Heuballen, Schafe, Boote,
## Wasserfälle in den Bergen und Schmuck an Burg und Viadukt. Alles Freistehende bleibt unter 9 Metern, weil es keine
## Kollision hat: So tief fliegt man nur kurz vor dem Aufschlag. Höher ragt allein, was flach an einem Wahrzeichen
## liegt. Feste Saat, auf jedem Rechner gleich.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Terrain := preload("res://minigames/flieger/terrain.gd")
const Flak := preload("res://minigames/flieger/flak.gd")

const LOW := 7.5
const SIGHT := 950.0 # weiter weg wird nichts mehr gezeichnet
const CREAM := Color(0.97, 0.93, 0.84)
const ROAD := Color(0.74, 0.66, 0.5)
const ROOFS: Array[Color] = [Color(0.78, 0.32, 0.24), Color(0.68, 0.26, 0.22), Color(0.84, 0.45, 0.28), Color(0.4, 0.46, 0.56)]
const WALLS: Array[Color] = [Color(0.97, 0.93, 0.84), Color(0.95, 0.84, 0.66), Color(0.86, 0.9, 0.9), Color(0.93, 0.76, 0.66)]

var _terrain: Terrain
var _rng := RandomNumberGenerator.new()
var _villages: Array[Vector2] = []


func build(terrain: Terrain) -> void:
	_terrain = terrain
	_rng.seed = 1920
	_find_villages()
	_roads()
	for i in _villages.size():
		_village(_villages[i], i)
	_furrows()
	_meadows()
	_boats()
	_waterfalls()
	_castle()
	_viaduct()


func _commit(poly: LowPoly, shadow := false) -> void:
	poly.commit(self, shadow).visibility_range_end = SIGHT


## Höhe des gezeichneten Bodens (Terrain.height liegt zwischen den Eckpunkten etwas daneben).
func _ground(x: float, z: float) -> float:
	var step := Terrain.HALF_SIZE * 2.0 / Terrain.CELLS
	var fx := (x + Terrain.HALF_SIZE) / step
	var fz := (z + Terrain.HALF_SIZE) / step
	var x0 := floorf(fx) * step - Terrain.HALF_SIZE
	var z0 := floorf(fz) * step - Terrain.HALF_SIZE
	fx -= floorf(fx)
	fz -= floorf(fz)
	var b := _terrain.height(x0 + step, z0)
	var c := _terrain.height(x0, z0 + step)
	if fx + fz < 1.0:
		var a := _terrain.height(x0, z0)
		return a + (b - a) * fx + (c - a) * fz
	var d := _terrain.height(x0 + step, z0 + step)
	return d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)


func _at(p: Vector2, lift := 0.0) -> Vector3:
	return Vector3(p.x, _ground(p.x, p.y) + lift, p.y)


## Trockener Platz ohne Baum und Wahrzeichen?
func _is_free(p: Vector2, margin: float) -> bool:
	var at := _at(p, 3.0)
	return at.y > 5.0 and not _terrain.hits_tree(at, margin) and not _terrain.landmarks.hits(at, margin + 2.0)


# --- Dörfer und Straßen -----------------------------------------------------------------------

func _find_villages() -> void:
	for attempt in 600:
		if _villages.size() >= 9:
			return
		var p := Vector2(_rng.randf_range(-560, 560), _rng.randf_range(-560, 560))
		if Flak.SPOTS.any(func(s: Vector2) -> bool: return s.distance_to(p) < 80.0): # dort stehen die Geschütze
			continue
		if not _is_free(p, 8.0) or _villages.any(func(v: Vector2) -> bool: return v.distance_to(p) < 260.0):
			continue
		var low := INF
		var high := -INF
		for k in 8:
			var y := _ground(p.x + cos(k * PI / 4.0) * 40.0, p.y + sin(k * PI / 4.0) * 40.0)
			low = minf(low, y)
			high = maxf(high, y)
		if low > 3.0 and high - low < 9.0:
			_villages.append(p)


func _village(center: Vector2, number: int) -> void:
	var poly := LowPoly.new(200 + number)
	# Platz mit Brunnen, Kirche mit kurzem Turm
	poly.cone(9.0, 9.0, 1.4, _at(center, -1.0), Color(0.8, 0.74, 0.62), 12)
	poly.cone(2.2, 2.2, 1.0, _at(center, 0.3), Color(0.7, 0.7, 0.7), 8)
	poly.cone(1.7, 1.7, 0.1, _at(center, 1.3), Color(0.35, 0.65, 0.85), 8)
	var placed: Array[Vector2] = []
	for i in 60:
		if placed.size() >= 15:
			break
		var a := _rng.randf() * TAU
		var p := center + Vector2.from_angle(a) * (15.0 + 38.0 * sqrt(_rng.randf()))
		if not _is_free(p, 4.0) or _near_road(p, 6.5) or placed.any(func(o: Vector2) -> bool: return o.distance_to(p) < 12.5):
			continue
		_house(poly, p, atan2(center.x - p.x, center.y - p.y), placed.size() == 0)
		placed.append(p)
	for i in 26: # Gärten
		var p := center + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(14, 58)
		if _is_free(p, 2.0) and not _near_road(p, 4.0) and not placed.any(func(o: Vector2) -> bool: return o.distance_to(p) < 7.0):
			poly.rock(Vector3(1.5, 1.4, 1.5), _at(p, 0.8), Color(0.36, 0.58, 0.28).lightened(_rng.randf() * 0.15), 0.2, 6)
	_commit(poly, true)


func _house(poly: LowPoly, p: Vector2, turn: float, church: bool) -> void:
	var basis := Basis(Vector3.UP, turn)
	var size := Vector3(6.4, 3.4, 12.0) if church else Vector3(_rng.randf_range(5.0, 6.4), _rng.randf_range(2.6, 3.4), _rng.randf_range(6.0, 8.5))
	var at := _at(p)
	var wall: Color = CREAM if church else WALLS[_rng.randi() % WALLS.size()]
	var roof: Color = ROOFS[3] if church else ROOFS[_rng.randi() % 3]
	var rise := 2.4
	poly.box(size + Vector3(0, 3.0, 0), Transform3D(basis, at + Vector3(0, size.y / 2.0 - 1.5, 0)), wall) # reicht in den Hang
	var hx := size.x / 2.0
	var hz := size.z / 2.0
	for z: float in [-hz, hz]:
		var a := at + basis * Vector3(-hx, size.y, z)
		var b := at + basis * Vector3(hx, size.y, z)
		var top := at + basis * Vector3(0, size.y + rise, z)
		if z > 0.0:
			poly.tri(a, top, b, wall)
		else:
			poly.tri(b, top, a, wall)
	var slope := atan2(rise, hx)
	for side: float in [-1.0, 1.0]:
		poly.box(Vector3(Vector2(hx, rise).length() + 0.5, 0.3, size.z + 1.0),
				Transform3D(basis * Basis(Vector3.BACK, -side * slope), at + basis * Vector3(side * hx * 0.52, size.y + rise * 0.48 + 0.1, 0)), roof.darkened(0.05 * (side + 1.0)))
	for z: float in [-hz * 0.5, hz * 0.5]:
		for side: float in [-1.0, 1.0]:
			poly.box(Vector3(0.1, 1.1, 1.0), Transform3D(basis, at + basis * Vector3(side * (hx + 0.03), size.y * 0.55, z)), Color(0.36, 0.46, 0.56))
	poly.box(Vector3(1.2, 2.0, 0.1), Transform3D(basis, at + basis * Vector3(0, 1.0, hz + 0.04)), Color(0.42, 0.28, 0.2))
	if church:
		poly.box(Vector3(3.2, LOW + 1.0, 3.2), Transform3D(basis, at + basis * Vector3(0, (LOW - 3.0) / 2.0, hz + 1.2)), wall)
		poly.cone(2.6, 0.0, 2.4, at + basis * Vector3(0, LOW - 1.0, hz + 1.2), roof, 4, Vector3(0, turn + PI / 4.0, 0))
	else:
		poly.box(Vector3(0.8, 1.6, 0.8), Transform3D(basis, at + basis * Vector3(hx * 0.4, size.y + rise * 0.75, -hz * 0.4)), Color(0.6, 0.5, 0.46))


## Jedes Dorf hat eine Straße zu den zwei nächsten Nachbarn.
func _links() -> Array:
	var links: Array = []
	for i in _villages.size():
		var order := range(_villages.size())
		order.sort_custom(func(a: int, b: int) -> bool: return _villages[a].distance_to(_villages[i]) < _villages[b].distance_to(_villages[i]))
		for k in range(1, mini(3, order.size())):
			var pair := [mini(i, order[k]), maxi(i, order[k])]
			if not links.has(pair):
				links.append(pair)
	return links


func _road_point(link: Array, t: float) -> Vector2:
	var a := _villages[link[0]]
	var b := _villages[link[1]]
	var side := (b - a).orthogonal().normalized()
	return a.lerp(b, t) + side * sin(t * PI) * 26.0 * sin(t * 9.0 + link[0]) # Kurven, an den Enden gerade


func _near_road(p: Vector2, gap: float) -> bool:
	for link: Array in _links():
		for k in 25:
			if _road_point(link, k / 24.0).distance_to(p) < gap + 3.0:
				return true
	return false


func _roads() -> void:
	for link: Array in _links():
		var poly := LowPoly.new(300)
		var count := int(_villages[link[0]].distance_to(_villages[link[1]]) / 6.0)
		var last: Array = []
		for k in count + 1:
			var p := _road_point(link, float(k) / count)
			var ahead := (_road_point(link, minf(1.0, float(k + 1) / count)) - _road_point(link, maxf(0.0, float(k - 1) / count))).normalized()
			var side := ahead.orthogonal() * 2.4
			var y := maxf(maxf(_ground(p.x, p.y), _ground(p.x + side.x, p.y + side.y)), _ground(p.x - side.x, p.y - side.y)) + 0.45
			var wet := y < 2.6
			y = maxf(y, 2.6) # flache Holzbrücke über Fluss und See
			var row := [Vector3(p.x - side.x, y, p.y - side.y), Vector3(p.x + side.x, y, p.y + side.y), wet]
			if not last.is_empty() and not _terrain.landmarks.hits(Vector3(p.x, y, p.y), 3.0):
				var tint := Color(0.56, 0.4, 0.26).lightened(0.08 * (k % 2)) if wet else ROAD
				poly.quad(last[0], last[1], row[1], row[0], tint)
				poly.quad(last[1], last[0], row[0], row[1], tint)
				if wet and k % 2 == 0:
					for edge: Vector3 in [row[0], row[1]]:
						poly.block(Vector3(0.5, 7.0, 0.5), edge - Vector3(0, 2.6, 0), Color(0.42, 0.3, 0.2))
			last = row
		_commit(poly)


# --- Felder und Wiesen ------------------------------------------------------------------------

## Dunklere Furchen auf den Feldern (gleiches Raster wie Terrain._ground_color).
func _furrows() -> void:
	var polys: Array = []
	for k in 9:
		polys.append(LowPoly.new(400 + k))
	for fx in range(27, 40):
		for fz in range(34, 52):
			var hash := (fx * 73856093) ^ (fz * 19349663)
			if posmod(hash, 5) >= 3:
				continue
			var origin := Vector2(fx * 90.0 - 3000.0, fz * 70.0 - 3000.0)
			if absf(origin.x + 45.0) > 640.0 or absf(origin.y + 35.0) > 640.0:
				continue
			var tint: Color = Terrain.FIELD_COLORS[posmod(hash >> 3, 4)].darkened(0.13)
			var poly: LowPoly = polys[clampi(int((origin.x + 640.0) / 427.0), 0, 2) * 3 + clampi(int((origin.y + 640.0) / 427.0), 0, 2)]
			for row in 7:
				for k in 6:
					var a := origin + Vector2(14.0 + row * 10.0, 10.0 + k * 8.5)
					var b := a + Vector2(0, 8.5)
					if not _is_field(a) or not _is_field(b) or _near_village(a):
						continue
					poly.quad(_at(a, 0.35), _at(a + Vector2(1.7, 0), 0.35), _at(b + Vector2(1.7, 0), 0.35), _at(b, 0.35), tint)
	for poly: LowPoly in polys:
		_commit(poly)


func _is_field(p: Vector2) -> bool:
	return Terrain.FIELD_COLORS.has(_terrain._ground_color(p.x, p.y, _ground(p.x, p.y)))


func _near_village(p: Vector2) -> bool:
	return _villages.any(func(v: Vector2) -> bool: return v.distance_to(p) < 62.0)


func _meadows() -> void:
	var poly := LowPoly.new(500)
	for i in 420:
		var p := Vector2(_rng.randf_range(-640, 640), _rng.randf_range(-640, 640))
		if not _is_free(p, 2.0) or _near_village(p):
			continue
		if _is_field(p):
			if i % 2: # Rundballen
				poly.cone(1.3, 1.3, 2.2, _at(p, 1.3), Color(0.93, 0.8, 0.42), 9, Vector3(PI / 2.0, _rng.randf() * PI, 0))
		elif i % 5 == 0: # Schafherde
			for k in 7:
				var q := p + Vector2(_rng.randf_range(-9, 9), _rng.randf_range(-9, 9))
				poly.rock(Vector3(1.2, 0.8, 0.8), _at(q, 1.0), CREAM, 0.1, 6)
				poly.block(Vector3(0.5, 0.5, 0.5), _at(q, 1.3) + Vector3(1.3, 0, 0), Color(0.22, 0.2, 0.22))
		else:
			poly.rock(Vector3(1.8, 1.3, 1.8), _at(p, 0.6), Color(0.36, 0.56, 0.28), 0.2, 6)
	_commit(poly)


# --- Wasser -----------------------------------------------------------------------------------

func _boats() -> void:
	var poly := LowPoly.new(600)
	var made := 0
	for attempt in 500:
		if made >= 22:
			break
		var p := Vector2(_rng.randf_range(-600, 600), _rng.randf_range(-600, 600))
		if _ground(p.x, p.y) > -2.5 or _terrain.landmarks.hits(Vector3(p.x, 3.0, p.y), 8.0):
			continue
		var basis := Basis(Vector3.UP, _rng.randf() * TAU)
		var at := Vector3(p.x, 0.5, p.y)
		var tint: Color = [Color(0.82, 0.3, 0.26), Color(0.3, 0.5, 0.72), Color(0.55, 0.38, 0.24)][made % 3]
		poly.box(Vector3(2.4, 1.4, 5.0), Transform3D(basis, at), tint)
		poly.box(Vector3(1.6, 1.3, 1.6), Transform3D(basis * Basis(Vector3.UP, PI / 4.0), at + basis * Vector3(0, 0.05, 2.5)), tint)
		poly.box(Vector3(2.7, 0.25, 5.1), Transform3D(basis, at + Vector3(0, 0.75, 0)), CREAM)
		poly.box(Vector3(0.2, 6.0, 0.2), Transform3D(basis, at + Vector3(0, 3.5, 0)), Color(0.5, 0.36, 0.24))
		var a := at + basis * Vector3(0, 1.4, 0.2)
		var b := at + Vector3(0, 6.3, 0)
		var c := at + basis * Vector3(0.5, 1.4, -2.9)
		poly.tri(a, b, c, CREAM)
		poly.tri(b, a, c, CREAM.darkened(0.06))
		made += 1
	_commit(poly)


## Wasserfälle im Bergring, außerhalb des Spielbereichs.
func _waterfalls() -> void:
	var poly := LowPoly.new(620)
	for fall: Array in [[Vector2(-420, -1), -1.0], [Vector2(330, -1), -1.0], [Vector2(-140, 1), 1.0]]:
		var x: float = (fall[0] as Vector2).x
		var last: Array = []
		for k in 34:
			var z: float = float(fall[1]) * (960.0 - k * 7.0)
			var wide := 4.0 + k * 0.22
			var mid := x + sin(k * 0.45) * 4.0
			var y := maxf(_ground(mid - wide, z), maxf(_ground(mid + wide, z), _ground(mid, z))) + 1.2
			var row := [Vector3(mid - wide, y, z), Vector3(mid + wide, y, z)]
			if not last.is_empty():
				var tint := Color(0.86, 0.95, 1.0) if k % 3 else Color(0.62, 0.82, 0.95)
				poly.quad(last[0], last[1], row[1], row[0], tint)
				poly.quad(last[1], last[0], row[0], row[1], tint)
			last = row
	poly.commit(self, false)


# --- Schmuck an den Wahrzeichen (liegt flach auf ihren Wänden, siehe landmarks.gd) -------------

func _castle() -> void:
	var c := Vector3(-300, _terrain.height(-300, -180) - 6.0 + 46.0, -180)
	var poly := LowPoly.new(700)
	var stone := Landmarks.STONE
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI / 2.0)
		for k in 9: # Zinnen
			poly.box(Vector3(4.6, 3.0, 4.2), Transform3D(turn, c + turn * Vector3(-32.0 + k * 8.0, 17.4, 42.0)), stone.lightened(0.08))
		for x: float in [-22.0, 22.0]: # Banner
			var tint: Color = [Color(0.8, 0.24, 0.24), Color(0.95, 0.74, 0.26)][i % 2]
			poly.box(Vector3(5.0, 11.0, 0.4), Transform3D(turn, c + turn * Vector3(x, 8.5, 44.2)), tint)
			poly.box(Vector3(2.4, 2.4, 0.5), Transform3D(turn * Basis(Vector3.BACK, PI / 4.0), c + turn * Vector3(x, 9.5, 44.3)), CREAM)
		for level in 5: # Fenster am Bergfried
			for x: float in [-6.0, 6.0]:
				poly.box(Vector3(2.2, 4.2, 0.4), Transform3D(turn, c + Vector3(-8, 0, 6) + turn * Vector3(x, 14.0 + level * 9.0, 12.1)), Color(1.6, 1.15, 0.5) if (level + i) % 2 else Color(0.2, 0.2, 0.26), (level + i) % 2 == 1)
		poly.box(Vector3(26.0, 2.0, 1.2), Transform3D(turn, c + Vector3(-8, 0, 6) + turn * Vector3(0, 58.0, 12.3)), stone.darkened(0.2))
	for sx: float in [-1.0, 1.0]: # Ringe an den Ecktürmen
		for sz: float in [-1.0, 1.0]:
			for y: float in [20.0, 29.5]:
				poly.cone(8.5, 8.5, 1.6, c + Vector3(sx * 42.0, y, sz * 42.0), stone.darkened(0.18), 8)
	poly.box(Vector3(11.0, 12.0, 0.6), Transform3D(Basis.IDENTITY, c + Vector3(0, 6.0, 44.2)), Color(0.36, 0.24, 0.16)) # Tor
	for x: float in [-6.2, 6.2]:
		poly.block(Vector3(1.6, 13.0, 0.9), c + Vector3(x, 6.5, 44.3), stone.lightened(0.15))
	poly.commit(self)


func _viaduct() -> void:
	var poly := LowPoly.new(710)
	for i in 8: # Pfeiler mit Kämpfern und Eckquadern
		var x := -100.0 + i * 50.0
		for y: float in [18.0, 38.0, 54.0]:
			poly.block(Vector3(9.0, 1.6, 13.0), Vector3(x, y, 150.0), Color(0.72, 0.69, 0.62))
		for side: float in [-1.0, 1.0]:
			poly.block(Vector3(3.0, 5.0, 0.5), Vector3(x, 70.0, 150.0 + side * 6.2), Color(0.8, 0.3, 0.26))
	for i in 7:
		for side: float in [-1.0, 1.0]: # Schlussstein über jedem Bogen
			poly.block(Vector3(5.0, 5.0, 0.5), Vector3(-75.0 + i * 50.0, 69.0, 150.0 + side * 5.8), Color(0.78, 0.74, 0.66))
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(360.0, 0.7, 0.5), Vector3(75.0, 72.4, 150.0 + side * 6.2), Color(0.78, 0.74, 0.66))
	for i in 3: # Fenster und helle Dachkante an den Wagen
		var x := 107.0 + i * 13.0
		for side: float in [-1.0, 1.0]:
			for k in 4:
				poly.block(Vector3(1.8, 1.8, 0.2), Vector3(x - 4.2 + k * 2.8, 78.6, 150.0 + side * 1.92), Color(1.7, 1.25, 0.6), Vector3.ZERO, true)
		poly.block(Vector3(12.3, 0.5, 4.2), Vector3(x, 80.7, 150.0), CREAM)
	poly.commit(self)
