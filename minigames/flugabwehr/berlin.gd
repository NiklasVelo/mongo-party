extends Node3D
## Zerstörte Berliner Innenstadt bei Nacht, aus Code. Norden ist -Z, Osten +X, Maßstab 1:1 (Lage der Bauten
## zueinander nach dem Stadtplan). Mitte = Flakgelände zwischen Reichstag und Brandenburger Tor.
##   Reichstag nordwestlich, Tor südöstlich mit Pariser Platz und Unter den Linden dahinter, Tiergarten im Westen
##   und Süden, Spree im Norden, in der Ferne Dom, Schlosskuppel, Gendarmenmarkt und Siegessäule.
## Nur Optik, feste Saat. Häuserzeilen sind wenige Ruinen-Muster als MultiMesh. Keine Hoheitszeichen der NS-Zeit.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const FireShader := preload("res://minigames/flugabwehr/brand.gdshader")
const Park := preload("res://minigames/flugabwehr/tiergarten.gd")
const Street := preload("res://minigames/flugabwehr/strasse.gd")
const PavingShader := preload("res://minigames/flugabwehr/pflaster.gdshader")
const Ruins := preload("res://minigames/flugabwehr/ruinen.gd")

## Halbe Größe der Aussparung für das Flakgelände (wie HALF in schlachtfeld.gd)
const INNER := Vector2(54.0, 72.0)
const REICHSTAG := Vector3(-60, 0, -150)
const GATE := Vector3(62, 0, 108)
const SAND := Color(0.5, 0.45, 0.38)
const SOOT := Color(0.17, 0.155, 0.15)
const STEEL := Color(0.16, 0.13, 0.12)
const WALLS: Array[Color] = [Color(0.46, 0.4, 0.33), Color(0.4, 0.37, 0.34), Color(0.47, 0.34, 0.27), Color(0.36, 0.34, 0.33)]
## Brände: Ort, Größe der Flammen (m), Höhe der Rauchsäule (0 = keine)
const FIRES: Array = [
	[Vector3(-60, 26, -150), 16.0, 260.0], [Vector3(-30, 2, -84), 6.0, 0.0], [Vector3(118, 8, 34), 11.0, 190.0],
	[Vector3(150, 12, 186), 15.0, 240.0], [Vector3(330, 10, 60), 16.0, 260.0], [Vector3(300, 8, 175), 12.0, 0.0],
	[Vector3(-250, 8, -170), 15.0, 230.0], [Vector3(-150, 0, 150), 7.0, 120.0], [Vector3(560, 12, 190), 22.0, 320.0],
	[Vector3(130, 10, -190), 14.0, 220.0], [Vector3(-420, 5, 120), 16.0, 280.0], [Vector3(60, 8, -430), 20.0, 300.0],
	[Vector3(250, 10, 420), 20.0, 300.0], [Vector3(820, 14, 60), 28.0, 380.0],
]

var _rng := RandomNumberGenerator.new()
var _lamps: Array[OmniLight3D] = []
var _time := 0.0


func build() -> void:
	_rng.seed = 1945
	_ground()
	_reichstag()
	_gate()
	_square()
	_streets()
	_tiergarten()
	_details()
	_skyline()
	_fires()


func _process(delta: float) -> void:
	_time += delta
	for i in _lamps.size(): # Feuerschein flackert
		_lamps[i].light_energy = 5.0 + 1.6 * sin(_time * 7.0 + i * 2.1) + 1.1 * sin(_time * 13.0 + i)


# --- Boden, Straßen, Fluss --------------------------------------------------------------------

func _ground() -> void:
	# Ebene ringsum; in der Mitte liegt der geformte Boden aus schlachtfeld.gd
	var earth := SurfaceMaterial.make(Color(0.2, 0.18, 0.15), SurfaceMaterial.Kind.DIRT)
	for side: float in [-1.0, 1.0]:
		_plane(Vector2(5000, 2500.0 - INNER.y), Vector3(0, 0, side * (1250.0 + INNER.y / 2.0)), earth)
		_plane(Vector2(2500.0 - INNER.x, INNER.y * 2.0), Vector3(side * (1250.0 + INNER.x / 2.0), 0, 0), earth)
	_plane(Vector2(120, 120), Vector3(128, 0.14, 108), _paving(Vector2(1, 0), Vector2(128, 108), 1)) # Pariser Platz
	_plane(Vector2(1400, 60), Vector3(888, 0.11, 108), _paving(Vector2(1, 0), Vector2(888, 108), 0)) # Unter den Linden
	_plane(Vector2(1400, 34), Vector3(-645, 0.11, 108), _paving(Vector2(1, 0), Vector2(-645, 108), 0)) # Chaussee durch den Tiergarten
	_plane(Vector2(22, 900), Vector3(66, 0.08, -20), _paving(Vector2(0, 1), Vector2(66, -20), 0, true)) # Straße am Tor entlang nach Norden
	_plane(Vector2(150, 190), Vector3(-200, 0.11, -150), _paving(Vector2(1, 0), Vector2(-200, -150), 1)) # Platz vor dem Reichstag
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.03, 0.045, 0.06)
	water.roughness = 0.12
	water.metallic = 0.4
	_plane(Vector2(1500, 48), Vector3(-30, 0.17, -275), water).rotation.y = 0.12
	# Bombentrichter und Trümmer rund ums Gelände
	var poly := LowPoly.new(31)
	for i in 26:
		var a := _rng.randf() * TAU
		var at := Vector3(cos(a) * _rng.randf_range(74, 120), 0, sin(a) * _rng.randf_range(76, 110))
		if _in_building(at):
			continue
		var r := _rng.randf_range(2.5, 6.0)
		for k in 11:
			var b := TAU * k / 11.0
			poly.rock(Vector3(r * 0.42, r * 0.2, r * 0.42), at + Vector3(cos(b), 0, sin(b)) * r, Color(0.25, 0.21, 0.17))
		poly.cone(r * 0.9, r * 0.9, 0.06, at, Color(0.07, 0.065, 0.06), 11)
	poly.commit(self, false)


## Belag aus pflaster.gdshader: along = Fahrtrichtung, kind 0 Kopfsteinpflaster, 1 Platten
func _paving(along: Vector2, origin: Vector2, kind: int, rails := false) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = PavingShader
	material.set_shader_parameter(&"along", along)
	material.set_shader_parameter(&"origin", origin)
	material.set_shader_parameter(&"kind", kind)
	material.set_shader_parameter(&"rails", rails)
	return material


func _in_building(p: Vector3) -> bool:
	return Rect2(-118, -224, 116, 148).has_point(Vector2(p.x, p.z)) or Rect2(50, 68, 24, 80).has_point(Vector2(p.x, p.z)) or p.x > 78.0


# --- Bausteine der Ruinen ---------------------------------------------------------------------------

## Wand mit echten Fensterlöchern entlang der lokalen X-Achse, Vorderseite +Z. heights: Höhe je Geschoss.
## ruin 0..1: wie viel oben fehlt. columns: Halbsäulen zwischen den Fenstern ab dem ersten Obergeschoss.
func _facade(poly: LowPoly, at: Transform3D, width: float, bays: int, heights: Array, color: Color, ruin: float,
		columns := false, burning := 0.0) -> void:
	var w := width / bays
	var full := 0.0
	for h: float in heights:
		full += h
	var phase := _rng.randf() * TAU
	for i in bays:
		var x := (i + 0.5) * w - width / 2.0
		var wave := 0.5 + 0.5 * sin(i * 0.9 + phase)
		var top := full * (1.0 - ruin * (0.75 * wave + 0.45 * _rng.randf()))
		var y := 0.0
		for f in heights.size():
			var h: float = heights[f]
			if y >= top - 0.8:
				break
			var here := minf(h, top - y)
			var shade := color.lerp(SOOT, clampf(0.12 + 0.35 * _rng.randf() + 0.3 * float(f) / heights.size(), 0.0, 0.8))
			for side: float in [-1.0, 1.0]: # Pfeiler
				var tall := here if here == h else here * _rng.randf_range(0.6, 1.0)
				poly.box(Vector3(w * 0.25, tall, 0.9), at * Transform3D(Basis(), Vector3(x + side * w * 0.375, y + tall / 2.0, 0)), shade)
			poly.box(Vector3(w * 0.5, h * 0.24, 0.7), at * Transform3D(Basis(), Vector3(x, y + h * 0.12, 0)), shade)
			if here == h:
				poly.box(Vector3(w * 0.5, h * 0.16, 0.9), at * Transform3D(Basis(), Vector3(x, y + h * 0.92, 0)), shade)
				poly.box(Vector3(w * 0.62, 0.3, 0.5), at * Transform3D(Basis(), Vector3(x, y + h * 0.85, 0.55)), color.lerp(SOOT, 0.25))
				poly.box(Vector3(w * 0.6, 0.22, 0.4), at * Transform3D(Basis(), Vector3(x, y + h * 0.24, 0.5)), color.lerp(SOOT, 0.3))
				poly.box(Vector3(w, 0.45, 0.6), at * Transform3D(Basis(), Vector3(x, y + h - 0.2, 0.45)), color.lerp(SOOT, 0.2))
				if _rng.randf() < burning: # Glut hinter dem Fenster
					poly.box(Vector3(w * 0.5, h * 0.55, 0.1), at * Transform3D(Basis(), Vector3(x, y + h * 0.52, -1.6)),
							Color(0.95, 0.36, 0.08), true)
				if columns and f > 0 and i > 0:
					poly.box(Vector3(w * 0.13, h, 0.9), at * Transform3D(Basis(), Vector3(x - w / 2.0, y + h / 2.0, 0.75)), color.lerp(SOOT, 0.15))
			y += h


## Ausgebranntes Haus um den Ursprung: vier Wände, Reste der Decken, Schornsteine, Schuttkegel.
func _ruin(poly: LowPoly, size: Vector3, floors: int, color: Color, ruin: float, burning := 0.06) -> void:
	var heights: Array = []
	for f in floors:
		heights.append(size.y / floors * (1.2 if f == 0 else 0.95))
	for side in 4:
		var long := side % 2 == 0
		var width := size.x if long else size.z
		var away := (size.z if long else size.x) / 2.0
		var turn := Basis(Vector3.UP, side * PI / 2.0)
		_facade(poly, Transform3D(turn, turn * Vector3(0, 0, away)), width, maxi(3, roundi(width / 4.2)), heights, color, ruin, false, burning)
	for f in range(1, floors):
		if _rng.randf() < 0.7:
			var part := Vector3(size.x * _rng.randf_range(0.25, 0.5), 0.35, size.z * 0.86)
			poly.block(part, Vector3((size.x - part.x) * _rng.randf_range(-0.42, 0.42), size.y * f / floors, 0), SOOT,
					Vector3(0, 0, _rng.randf_range(-0.12, 0.12)))
	for k in 2:
		poly.block(Vector3(1.6, size.y * _rng.randf_range(0.9, 1.15), 1.1),
				Vector3(size.x * _rng.randf_range(-0.3, 0.3), size.y * 0.5, size.z * _rng.randf_range(-0.2, 0.2)), Color(0.35, 0.22, 0.17))
	_rubble(poly, Vector3.ZERO, Vector2(size.x * 0.55, size.z * 0.6), 16, 2.6)


func _rubble(poly: LowPoly, at: Vector3, reach: Vector2, count: int, big: float) -> void:
	for i in count:
		var p := at + Vector3(_rng.randf_range(-reach.x, reach.x), 0, _rng.randf_range(-reach.y, reach.y))
		var r := _rng.randf_range(0.3, 1.0) * big
		poly.rock(Vector3(r, r * 0.55, r * _rng.randf_range(0.7, 1.3)), p, WALLS[i % 4].lerp(SOOT, _rng.randf_range(0.2, 0.6)), 0.35, 6)
		if i % 4 == 0: # Balken und Träger
			poly.block(Vector3(0.25, 0.25, _rng.randf_range(3.0, 7.0)), p + Vector3.UP * r * 0.6, STEEL,
					Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf() * TAU, 0))


## Säule mit Basis, Kanneluren (Kantenzahl) und Kapitell.
func _column(poly: LowPoly, at: Vector3, radius: float, height: float, color: Color) -> void:
	poly.block(Vector3(radius * 2.7, height * 0.03, radius * 2.7), at + Vector3.UP * height * 0.015, color)
	poly.cone(radius * 1.2, radius * 1.05, height * 0.03, at + Vector3.UP * height * 0.03, color, 14)
	poly.cone(radius, radius * 0.84, height * 0.88, at + Vector3.UP * height * 0.06, color, 14)
	poly.cone(radius * 0.86, radius * 1.2, height * 0.03, at + Vector3.UP * height * 0.94, color, 14)
	poly.block(Vector3(radius * 2.6, height * 0.03, radius * 2.6), at + Vector3.UP * height * 0.985, color)


## Giebeldreieck, Breite entlang x, Tiefe entlang z.
func _gable(poly: LowPoly, at: Transform3D, width: float, height: float, depth: float, color: Color) -> void:
	var a := at * Vector3(-width / 2.0, 0, depth / 2.0)
	var b := at * Vector3(width / 2.0, 0, depth / 2.0)
	var c := at * Vector3(0, height, depth / 2.0)
	var d := at * Vector3(-width / 2.0, 0, -depth / 2.0)
	var e := at * Vector3(width / 2.0, 0, -depth / 2.0)
	var f := at * Vector3(0, height, -depth / 2.0)
	poly.tri(a, c, b, color)
	poly.tri(e, f, d, color)
	poly.quad(a, d, f, c, color.darkened(0.2))
	poly.quad(b, c, f, e, color.darkened(0.2))


## Einfache Fassung für ferne Blocks: volle Wände mit aufgesetzten dunklen Fenstern, gezackte Oberkante.
func _far_ruin(poly: LowPoly, size: Vector3, floors: int, color: Color, ruin: float) -> void:
	for side in 4:
		var long := side % 2 == 0
		var width := size.x if long else size.z
		var turn := Basis(Vector3.UP, side * PI / 2.0)
		var at := Transform3D(turn, turn * Vector3(0, 0, (size.z if long else size.x) / 2.0))
		var bays := maxi(3, roundi(width / 4.8))
		var w := width / bays
		var h := size.y / floors
		var phase := _rng.randf() * TAU
		for i in bays:
			var x := (i + 0.5) * w - width / 2.0
			var top := size.y * (1.0 - ruin * (0.75 * (0.5 + 0.5 * sin(i * 0.9 + phase)) + 0.45 * _rng.randf()))
			poly.box(Vector3(w, top, 0.8), at * Transform3D(Basis(), Vector3(x, top / 2.0, 0)), color.lerp(SOOT, _rng.randf_range(0.2, 0.5)))
			for f in floors:
				var y := f * h + h * 0.3
				if y + h * 0.5 > top:
					break
				var burning := _rng.randf() < 0.05
				poly.quad(at * Vector3(x - w * 0.24, y, 0.45), at * Vector3(x - w * 0.24, y + h * 0.5, 0.45),
						at * Vector3(x + w * 0.24, y + h * 0.5, 0.45), at * Vector3(x + w * 0.24, y, 0.45),
						Color(0.95, 0.36, 0.08) if burning else Color(0.05, 0.045, 0.045), burning)


# --- Reichstag ------------------------------------------------------------------------------------------

func _reichstag() -> void:
	var root := _node(REICHSTAG)
	var hx := 52.0
	var hz := 68.5
	var heights: Array = [7.0, 12.5, 7.5]
	var walls := LowPoly.new(1)
	# Fronten: Süden (zum Flakgelände), Osten, Norden, Westen
	for side in 4:
		var long := side % 2 == 1
		var turn := Basis(Vector3.UP, side * PI / 2.0)
		var width := (hz if long else hx) * 2.0 - 32.0
		_facade(walls, Transform3D(turn, turn * Vector3(0, 0, hx if long else hz)), width, 13 if long else 9, heights, SAND, 0.16, true, 0.16)
		# Mittelrisalit mit freistehenden Säulen und Attika
		var out := (hx if long else hz) + 2.6
		var middle := 34.0 if side == 3 else 24.0
		var grid := Transform3D(turn, turn * Vector3(0, 0, out))
		for i in 6:
			var p := grid * Vector3((i - 2.5) * middle / 5.4, 7.0, 0)
			if not (side == 0 and i == 4): # eine Säule ist weggeschossen
				_column(walls, p, 1.15, 16.5, SAND.lerp(SOOT, 0.22))
		walls.box(Vector3(middle + 3.0, 7.0, 6.0), grid * Transform3D(Basis(), Vector3(0, 3.5, -0.6)), SAND.lerp(SOOT, 0.35))
		walls.box(Vector3(middle + 3.0, 3.4, 5.4), grid * Transform3D(Basis(), Vector3(0, 25.2, -0.6)), SAND.lerp(SOOT, 0.3))
		if side == 3: # Westportal: Freitreppe und Giebel
			_gable(walls, grid * Transform3D(Basis(), Vector3(0, 26.9, -0.6)), middle + 4.0, 7.5, 5.6, SAND.lerp(SOOT, 0.25))
			for s in 9:
				walls.box(Vector3(middle + 8.0, 0.75, 2.0), grid * Transform3D(Basis(), Vector3(0, 6.6 - s * 0.75, 3.4 + s * 2.0)), SAND.lerp(SOOT, 0.4))
			var words := Label3D.new()
			words.text = "DEM DEUTSCHEN VOLKE"
			words.font_size = 96
			words.pixel_size = 0.016
			words.modulate = Color(0.2, 0.17, 0.12)
			words.outline_size = 0
			words.transform = grid * Transform3D(Basis(), Vector3(0, 25.3, 2.15))
			root.add_child(words)
	# Balustrade mit Lücken
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI / 2.0)
		var away := hx if side % 2 == 1 else hz
		var span := (hz if side % 2 == 1 else hx) - 17.0
		var x := -span
		while x < span:
			if _rng.randf() < 0.55:
				walls.box(Vector3(2.2, 1.6, 0.8), Transform3D(turn, turn * Vector3(x, 27.6, away)), SAND.lerp(SOOT, 0.35))
			x += 2.6
	walls.commit(root)
	# Vier Ecktürme
	var towers := LowPoly.new(2)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var c := Vector3(sx * (hx - 7.0), 0, sz * (hz - 7.0))
			for side in 4:
				var turn := Basis(Vector3.UP, side * PI / 2.0)
				_facade(towers, Transform3D(turn, c + turn * Vector3(0, 0, 8.6)), 17.2, 3, [7.0, 12.5, 8.0, 10.5], SAND, 0.1 if sx * sz > 0 else 0.3, true, 0.05)
			for kx: float in [-1.0, 1.0]:
				for kz: float in [-1.0, 1.0]:
					var corner := c + Vector3(kx * 8.4, 0, kz * 8.4)
					towers.block(Vector3(2.4, 38.0, 2.4), corner + Vector3.UP * 19.0, SAND.lerp(SOOT, 0.3))
					towers.cone(1.0, 0.7, 3.4, corner + Vector3.UP * 40.0, SAND.lerp(SOOT, 0.45), 6) # Reste der Figuren
			towers.block(Vector3(20.0, 1.5, 20.0), c + Vector3.UP * 38.9, SAND.lerp(SOOT, 0.3))
	towers.commit(root)
	# Kuppel: gemauerter Sockel, darüber das nackte, verbogene Stahlgerippe mit Laterne
	var dome := LowPoly.new(3)
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI / 2.0)
		_facade(dome, Transform3D(turn, turn * Vector3(0, 27.0, 18.0)), 36.0, 7, [9.0], SAND, 0.15, true, 0.3)
	const RINGS := 7
	const RIBS := 20
	var ring_at := func(level: int, rib: int) -> Vector3:
		var t := float(level) / RINGS
		var a := TAU * rib / RIBS
		var square := maxf(absf(cos(a)), absf(sin(a)))
		var r := 17.5 * cos(t * 1.32) / lerpf(square, 1.0, t)
		return Vector3(cos(a) * r, 36.0 + 27.0 * sin(t * PI / 2.0), sin(a) * r)
	for rib in RIBS:
		var broken := RINGS - (3 if rib in [3, 4, 5] else 0)
		for level in broken:
			_beam(dome, ring_at.call(level, rib), ring_at.call(level + 1, rib), 0.55, STEEL)
			if (rib + level * 3) % 7 != 0:
				_beam(dome, ring_at.call(level + 1, rib), ring_at.call(level + 1, (rib + 1) % RIBS), 0.32, STEEL)
	for i in 8:
		var a := TAU * i / 8.0
		dome.block(Vector3(0.6, 7.0, 0.6), Vector3(cos(a) * 3.2, 66.0, sin(a) * 3.2), STEEL)
	dome.cone(4.2, 1.0, 3.0, Vector3(0, 69.5, 0), STEEL, 8)
	dome.cone(0.4, 0.1, 3.0, Vector3(0, 72.5, 0), STEEL, 6)
	dome.block(Vector3(84.0, 0.8, 116.0), Vector3(0, 25.6, 0), SOOT)
	_rubble(dome, Vector3(0, 0, hz + 9.0), Vector2(48, 6), 46, 2.4)
	_rubble(dome, Vector3(hx + 8.0, 0, 0), Vector2(5, 60), 34, 2.4)
	_rubble(dome, Vector3(-hx - 24.0, 0, 0), Vector2(8, 60), 26, 2.0)
	dome.commit(root)


func _beam(poly: LowPoly, a: Vector3, b: Vector3, thick: float, color: Color) -> void:
	var along := (b - a).normalized()
	var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
	poly.box(Vector3(thick, a.distance_to(b), thick), Transform3D(Basis(side, along, side.cross(along)), (a + b) / 2.0), color)


# --- Brandenburger Tor -------------------------------------------------------------------------------------

## Lokal: Breite entlang x, stadteinwärts ist -z; danach gedreht, sodass das Tor nach Westen und Osten schaut.
func _gate() -> void:
	var root := _node(GATE)
	root.rotation.y = -PI / 2.0
	var poly := LowPoly.new(4)
	var stone := Color(0.55, 0.49, 0.4)
	var dark := stone.lerp(SOOT, 0.35)
	# Sechs Mauern mit je zwei Säulen; mittlere Durchfahrt 5,65 m, die anderen 3,80 m
	var walls: Array[float] = []
	var half := 5.65 / 2.0 + 0.9
	for k in 3:
		walls.append_array([-half - k * 5.6, half + k * 5.6])
	for x in walls:
		poly.block(Vector3(1.5, 13.5, 7.0), Vector3(x, 6.75, 0), dark)
		for z: float in [-4.6, 4.6]:
			_column(poly, Vector3(x, 0, z), 0.87, 13.5, stone.lerp(SOOT, _rng.randf_range(0.1, 0.35)))
		for k in 5: # Einschüsse
			poly.rock(Vector3(0.45, 0.4, 0.2), Vector3(x + _rng.randf_range(-0.5, 0.5), _rng.randf_range(2, 12), 5.45), SOOT, 0.4, 5)
	var wide := 2.0 * (half + 11.2) + 3.0
	poly.block(Vector3(wide, 1.3, 11.0), Vector3(0, 14.15, 0), stone)
	poly.block(Vector3(wide - 0.3, 1.5, 10.6), Vector3(0, 15.5, 0), dark)
	var n := 33
	for i in n: # Triglyphen und Metopen
		if _rng.randf() < 0.9:
			for z: float in [-5.4, 5.4]:
				poly.block(Vector3(0.42, 1.4, 0.3), Vector3((i - (n - 1) / 2.0) * wide / n, 15.5, z), stone)
	poly.block(Vector3(wide + 1.4, 0.6, 12.2), Vector3(0, 16.5, 0), stone)
	poly.block(Vector3(wide - 1.0, 1.9, 9.6), Vector3(0, 17.7, 0), dark)
	for s in 3: # Stufen zur Mitte
		poly.block(Vector3(17.0 - s * 3.2, 0.7, 8.6 - s), Vector3(0, 18.9 + s * 0.65, 0), stone)
	poly.commit(root)
	_quadriga(root)
	# Torhäuser: kleine Tempel links und rechts, vorgezogen zur Stadt, eins halb eingestürzt
	for side: float in [-1.0, 1.0]:
		var wing := LowPoly.new(5)
		var at := Vector3(side * 25.4, 0, -4.0)
		wing.block(Vector3(8.0, 7.6, 17.0), at + Vector3(0, 3.8, 0), dark)
		for i in 6:
			if side < 0.0 and i > 3:
				continue
			for sx: float in [-1.0, 1.0]:
				_column(wing, at + Vector3(sx * 5.4, 0, (i - 2.5) * 3.3), 0.5, 7.6, stone.lerp(SOOT, 0.25))
		var length := 20.0 if side > 0.0 else 13.0
		var shift := Vector3(0, 0, 0 if side > 0.0 else -3.5)
		wing.block(Vector3(12.6, 1.5, length), at + shift + Vector3(0, 8.35, 0), stone)
		_gable(wing, Transform3D(Basis(), at + shift + Vector3(0, 9.1, 0)), 13.0, 2.7, length + 0.6, dark)
		_rubble(wing, at + Vector3(0, 0, 9.0), Vector2(7, 5), 18, 1.4)
		wing.commit(root)


## Quadriga: vier Pferde, Streitwagen und Lenkerin, stark beschädigt (ein Pferd liegt, der Stab ist abgebrochen).
func _quadriga(root: Node3D) -> void:
	var poly := LowPoly.new(6)
	var copper := Color(0.24, 0.33, 0.29)
	var y := 20.6
	for i in 4: # Blick stadteinwärts (-z)
		var x := (i - 1.5) * 1.55
		var c := copper.lerp(SOOT, 0.12 * i)
		if i == 3:
			poly.block(Vector3(0.9, 0.9, 2.6), Vector3(x + 0.7, y + 0.45, -2.2), c, Vector3(0.2, 0.7, 0.4))
			continue
		poly.block(Vector3(0.85, 1.05, 2.5), Vector3(x, y + 2.0, -2.0), c, Vector3(0.06, 0, 0))
		poly.block(Vector3(0.5, 1.6, 0.75), Vector3(x, y + 3.0, -3.3), c, Vector3(-0.5, 0, 0))
		poly.block(Vector3(0.42, 0.48, 1.1), Vector3(x, y + 3.7, -3.95), c, Vector3(-0.35, 0, 0))
		poly.block(Vector3(0.14, 0.8, 0.5), Vector3(x, y + 3.5, -3.0), c.darkened(0.3), Vector3(-0.5, 0, 0))
		for sx: float in [-0.28, 0.28]:
			poly.block(Vector3(0.24, 1.7, 0.28), Vector3(x + sx, y + 0.85, -1.0), c)
			var lifted := sx > 0.0
			poly.block(Vector3(0.24, 1.5, 0.28), Vector3(x + sx, y + (1.3 if lifted else 0.8), -3.2 if lifted else -2.9), c,
					Vector3(0.9 if lifted else 0.0, 0, 0))
		poly.block(Vector3(0.2, 1.2, 0.22), Vector3(x, y + 1.7, -0.6), c.darkened(0.25), Vector3(0.35, 0, 0))
	# Wagen mit zwei Speichenrädern
	poly.block(Vector3(2.0, 1.3, 1.7), Vector3(0, y + 1.5, 1.2), copper)
	for sx: float in [-1.0, 1.0]:
		for k in 10:
			var a := TAU * k / 10.0
			var b := TAU * (k + 1) / 10.0
			var hub := Vector3(sx * 1.25, y + 0.9, 1.3)
			_beam(poly, hub + Vector3(0, sin(a), cos(a)) * 0.85, hub + Vector3(0, sin(b), cos(b)) * 0.85, 0.16, copper.darkened(0.2))
			if k % 2 == 0:
				_beam(poly, hub, hub + Vector3(0, sin(a), cos(a)) * 0.85, 0.1, copper.darkened(0.2))
	# Lenkerin mit Gewand, einem Flügel und dem Stumpf des Stabs
	poly.cone(0.65, 0.32, 2.0, Vector3(0, y + 1.9, 1.2), copper.lightened(0.06), 9)
	poly.rock(Vector3(0.24, 0.3, 0.26), Vector3(0, y + 4.2, 1.15), copper.lightened(0.06), 0.05, 8)
	poly.block(Vector3(0.18, 1.0, 0.18), Vector3(0.45, y + 3.6, 0.8), copper, Vector3(-0.9, 0, -0.4))
	poly.block(Vector3(0.12, 2.2, 0.9), Vector3(-0.45, y + 3.7, 1.75), copper.darkened(0.1), Vector3(0.45, 0, 0.3))
	_beam(poly, Vector3(0.7, y + 2.6, 0.5), Vector3(0.75, y + 5.0, 0.35), 0.1, STEEL)
	poly.commit(root)


# --- Pariser Platz und Straßenzüge ------------------------------------------------------------------------------

func _square() -> void:
	# Platzwände: im Norden und Süden je drei Palais, im Osten zwei Eckbauten; Mitte offen zu den Linden
	var plots: Array = [
		[Vector3(92, 0, 36), Vector3(36, 19, 22), 4], [Vector3(130, 0, 36), Vector3(36, 21, 22), 4], [Vector3(168, 0, 36), Vector3(36, 20, 22), 4],
		[Vector3(92, 0, 180), Vector3(36, 20, 22), 4], [Vector3(130, 0, 180), Vector3(36, 19, 22), 4],
		[Vector3(182, 0, 178), Vector3(58, 25, 40), 6], # großes Hotel an der Ecke
		[Vector3(202, 0, 62), Vector3(28, 21, 26), 5],
	]
	var ruins := Ruins.new()
	add_child(ruins)
	for i in plots.size():
		var at: Vector3 = plots[i][0]
		var turn := 0.0 if at.z < 100.0 else PI
		var size: Vector3 = plots[i][1]
		if i == plots.size() - 1: # Ostseite schaut nach Westen
			turn = -PI / 2.0
			size = Vector3(size.z, size.y, size.x)
		ruins.house(at, turn, size, plots[i][2], 40 + i, 0.35 + 0.15 * (i % 3))
	# Geschlossene Zeile an der Ostseite der Straße, gegenüber dem Flakgelände
	var z := -128.0
	for i in 8:
		var width: float = [17.0, 20.0, 15.0, 19.0, 21.0, 16.0, 19.0, 15.0][i]
		z += width / 2.0
		if i != 2: # Lücke: nur noch Schutt und eine Brandmauer
			ruins.house(Vector3(86.0, 0, z), -PI / 2.0, Vector3(width, 17.5 + (i * 5) % 4 * 1.6, 14.0), 4 + i % 2, 60 + i, 0.3 + 0.2 * (i % 4))
		z += width / 2.0 + 0.4
	for i in 4: # dieselbe Straße südlich des Platzes
		ruins.house(Vector3(87.0, 0, 206.0 + i * 21.0), -PI / 2.0, Vector3(20.0, 18.0 + i % 2 * 2.0, 14.0), 4 + i % 2, 75 + i, 0.4 + 0.15 * (i % 3))
	# Palais östlich des Reichstags und Reste im Norden
	ruins.house(Vector3(34, 0, -166), -0.35, Vector3(34, 19, 20), 4, 90, 0.6)
	ruins.house(Vector3(36, 0, -206), PI, Vector3(30, 18, 16), 4, 91, 0.8)
	ruins.street()
	# Zerstörte Straßenbahnmasten, Panzersperren, umgestürzte Wagen
	var extra := LowPoly.new(60)
	for i in 16:
		var at := Vector3(84 + (i % 8) * 13.0, 0, 84.0 if i < 8 else 132.0)
		if i % 5 == 2:
			_beam(extra, at, at + Vector3(4.5, 0.4, 2.0), 0.18, STEEL)
		else:
			extra.lamp(at, 6.0, STEEL, Color(0.1, 0.1, 0.1))
	for i in 12: # Sperren aus gekreuzten Trägern vor dem Tor
		var at := Vector3(46.0 + (i % 2) * 2.0, 0.9, 84.0 + i * 4.4)
		for axis: Vector3 in [Vector3(1, 1, 0.2), Vector3(-1, 1, 0.2), Vector3(0.1, 0.9, 1.0)]:
			_beam(extra, at - axis * 0.9, at + axis * 0.9, 0.2, Color(0.24, 0.15, 0.1))
	for i in 4:
		var at := Vector3([98.0, 140.0, 165.0, 40.0][i], 0, [100.0, 118.0, 92.0, 150.0][i])
		extra.block(Vector3(2.0, 0.8, 4.4), at + Vector3.UP * 0.8, SOOT, Vector3(0, i * 1.3, 0.35 * (i % 2)))
		extra.block(Vector3(1.8, 0.8, 2.0), at + Vector3.UP * 1.5, SOOT.darkened(0.3), Vector3(0, i * 1.3, 0.35 * (i % 2)))
	extra.commit(self)


## Häuserblocks der Dorotheen- und Friedrichstadt aus zwölf Mustern, dazu die Kroll-Seite im Westen.
func _streets() -> void:
	# Muster 0 bis 5 mit echten Fensterlöchern für die Nähe, 6 bis 11 einfach für die Ferne
	var places: Array = []
	for k in 12:
		places.append([])
	var add := func(at: Vector3, turn: float) -> void:
		var basis := Basis(Vector3.UP, turn).scaled(Vector3(1.0, _rng.randf_range(0.85, 1.2), 1.0))
		var far := Vector2(at.x, at.z).length() > 290.0
		places[_rng.randi() % 6 + (6 if far else 0)].append(Transform3D(basis, at))
	# Unter den Linden: geschlossene Zeilen, Querstraßen alle 110 m
	for i in 30:
		if i % 4 == 3:
			continue
		var x := 236.0 + i * 28.0
		add.call(Vector3(x, 0, 62), 0.0)
		add.call(Vector3(x, 0, 154), PI)
		for row in 5: # Blocks dahinter
			if _rng.randf() < 0.82:
				add.call(Vector3(x, 0, 12.0 - row * 52.0), PI * (row % 2))
			if _rng.randf() < 0.82:
				add.call(Vector3(x, 0, 212.0 + row * 52.0), PI * (row % 2))
	for i in 5: # zwischen Platz und Spree, südlich des Platzes
		for row in 3:
			add.call(Vector3(118 + i * 28, 0, -30.0 - row * 56.0), PI * (row % 2))
			if i > 0: # davor steht die Zeile aus _near_houses
				add.call(Vector3(94 + i * 28, 0, 236.0 + row * 56.0), PI * (row % 2))
	for i in 26: # jenseits der Spree
		add.call(Vector3(-330 + i * 30, 0, -345.0 - 45.0 * (i % 3)), 0.0)
	for i in 5: # Westseite des Platzes vor dem Reichstag
		add.call(Vector3(-292, 0, -210 + i * 29), PI / 2.0)
	for k in 12:
		var poly := LowPoly.new(80 + k)
		var size := Vector3(27, 17.0 + k % 4 * 2.0, 15)
		if k < 6:
			_ruin(poly, size, 4 + k % 2, WALLS[k % 4], 0.22 + 0.09 * (k % 5), 0.05)
		else:
			_far_ruin(poly, size, 4 + k % 2, WALLS[k % 4], 0.22 + 0.09 * (k % 5))
		var source := poly.commit(self)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = source.mesh
		multi.instance_count = places[k].size()
		for i in places[k].size():
			multi.set_instance_transform(i, places[k][i])
		source.queue_free()
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)


## Straßen und Wald in der Nähe
func _details() -> void:
	var park := Park.new()
	add_child(park)
	park.build()
	var street := Street.new()
	add_child(street)
	street.build()


# --- Tiergarten: zersplitterte Bäume, Alleestümpfe ------------------------------------------------------------------

func _tiergarten() -> void:
	var spots: Array[Transform3D] = []
	for i in 900:
		var p := Vector3(_rng.randf_range(-620, 44), 0, _rng.randf_range(86, 520)) if i % 3 else Vector3(_rng.randf_range(-620, -84), 0, _rng.randf_range(-60, 90))
		if absf(p.z - 108.0) < 20.0 or (p.x > -80.0 and p.z < 86.0) or p.distance_to(Park.MIDDLE) < Park.FAR:
			continue
		spots.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.6, 1.5)), p))
	for i in 60: # Lindenreihen
		for z: float in [96.0, 120.0]:
			if _rng.randf() < 0.6:
				spots.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * 0.7), Vector3(210 + i * 13, 0, z)))
	for variant in 3:
		var poly := LowPoly.new(90 + variant)
		var bark := Color(0.13, 0.11, 0.1)
		poly.cone(0.42, 0.24, 5.0 + variant * 1.5, Vector3.ZERO, bark, 6)
		for k in 3 + variant:
			var a := TAU * k / (3.0 + variant)
			var from := Vector3(0, 3.0 + k * 0.7, 0)
			var tip := from + Vector3(cos(a) * 1.8, 2.0 + 0.4 * k, sin(a) * 1.8)
			_beam(poly, from, tip, 0.16, bark)
			_beam(poly, tip, tip + Vector3(cos(a + 0.8), 1.1, sin(a + 0.8)), 0.08, bark)
		var source := poly.commit(self)
		var mine := spots.filter(func(t: Transform3D) -> bool: return int(absf(t.origin.x * 7.0)) % 3 == variant)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = source.mesh
		multi.instance_count = mine.size()
		for i in mine.size():
			multi.set_instance_transform(i, mine[i])
		source.queue_free()
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)


# --- Fernsicht ---------------------------------------------------------------------------------------------------------

func _skyline() -> void:
	var poly := LowPoly.new(70)
	var far := Color(0.13, 0.12, 0.13)
	# Dom und Schloss am Ende der Linden
	_church(poly, Vector3(1330, 0, 40), 30.0, 72.0, far, true)
	poly.block(Vector3(150, 30, 90), Vector3(1330, 15, 190), far)
	_church(poly, Vector3(1270, 18, 190), 15.0, 48.0, far, false)
	# Die beiden Türme am Gendarmenmarkt und die runde Kirche am Opernplatz
	for z: float in [480.0, 640.0]:
		_church(poly, Vector3(800, 0, z), 12.0, 58.0, far, false)
	_church(poly, Vector3(1010, 0, 190), 20.0, 30.0, far, false)
	# Siegessäule im Westen
	poly.cone(14, 12, 9, Vector3(-1500, 0, 108), far, 12)
	poly.cone(4.0, 3.4, 48, Vector3(-1500, 9, 108), far, 10)
	poly.cone(1.8, 0.4, 9, Vector3(-1500, 57, 108), far, 6)
	for i in 70: # Dächerkante ringsum
		var a := TAU * i / 70.0
		var r := _rng.randf_range(1000, 1300)
		if absf(sin(a)) < 0.12:
			continue
		poly.block(Vector3(_rng.randf_range(60, 120), _rng.randf_range(14, 30), 30), Vector3(cos(a) * r, 8, sin(a) * r), far, Vector3(0, -a + PI / 2.0, 0))
	poly.commit(self, false)


func _church(poly: LowPoly, at: Vector3, radius: float, height: float, color: Color, towers: bool) -> void:
	poly.block(Vector3(radius * 2.6, height * 0.45, radius * 2.6), at + Vector3.UP * height * 0.22, color)
	poly.cone(radius, radius, height * 0.2, at + Vector3.UP * height * 0.45, color, 16)
	for k in 5:
		var a := k / 5.0 * PI / 2.0
		var b := (k + 1) / 5.0 * PI / 2.0
		poly.cone(radius * cos(a), maxf(0.6, radius * cos(b)), height * 0.3 * (sin(b) - sin(a)), at + Vector3.UP * (height * 0.65 + height * 0.3 * sin(a)), color, 16)
	poly.cone(radius * 0.12, 0.2, height * 0.16, at + Vector3.UP * height * 0.94, color, 6)
	if towers:
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var p := at + Vector3(sx, 0, sz) * radius * 1.3
				poly.block(Vector3(8, height * 0.62, 8), p + Vector3.UP * height * 0.31, color)
				poly.cone(4.5, 0.4, height * 0.14, p + Vector3.UP * height * 0.62, color, 8)


# --- Feuer ----------------------------------------------------------------------------------------------------------------

func _fires() -> void:
	for i in FIRES.size():
		var at: Vector3 = FIRES[i][0]
		var size: float = FIRES[i][1]
		for k in 3:
			_sheet(at + Vector3((k - 1) * size * 0.5, 0, _rng.randf_range(-0.3, 0.3) * size), Vector2(size * 0.9, size * _rng.randf_range(0.8, 1.3)), 0, i * 3.1 + k)
		if FIRES[i][2] > 0.0:
			_sheet(at + Vector3.UP * size * 0.3, Vector2(FIRES[i][2] * 0.62, FIRES[i][2]), 1, i * 5.7)
		if i < 5: # nur die nahen Brände leuchten wirklich
			var lamp := OmniLight3D.new()
			lamp.light_color = Color(1.0, 0.46, 0.16)
			lamp.omni_range = 75.0
			lamp.light_energy = 5.0
			lamp.position = at + Vector3(0, size * 0.6, 14.0 if i < 2 else 0.0)
			add_child(lamp)
			_lamps.append(lamp)


func _sheet(at: Vector3, size: Vector2, kind: int, seed_value: float) -> void:
	var quad := QuadMesh.new()
	quad.size = size
	quad.center_offset = Vector3(0, size.y / 2.0, 0)
	var material := ShaderMaterial.new()
	material.shader = FireShader
	material.set_shader_parameter(&"kind", kind)
	material.set_shader_parameter(&"seed", seed_value)
	material.render_priority = -1 if kind == 1 else 0
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.material_override = material
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = size.x
	add_child(node)


# --- Kleinkram ----------------------------------------------------------------------------------------------------------------

func _node(at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	add_child(node)
	return node


func _plane(size: Vector2, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := PlaneMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	add_child(node)
	return node
