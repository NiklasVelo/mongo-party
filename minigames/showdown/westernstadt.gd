extends Node3D
## Kulisse des Showdowns: Hauptstraße einer Westernstadt im Abendlicht. Holzhäuser mit Veranden, Balkonen und Laternen,
## am einen Ende die Kirche mit Glockenturm, am anderen Bahnhof, Wasserturm und Lok, ringsum Tafelberge. Zuschauer stehen
## auf den Veranden, Steppenläufer rollen quer durch, oben kreisen Geier. Nur Optik, auf dem dedizierten Server ohne
## Wirkung. In der Schusslinie (z = 0, zwischen den Duellanten) steht nichts.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Crowd := preload("res://minigames/shared/crowd.gd")
const Fx := preload("res://minigames/shared/fx.gd")

const WOOD := Color(0.56, 0.37, 0.23)
const DARK := Color(0.33, 0.21, 0.14)
const CREAM := Color(0.95, 0.87, 0.7)
const ROCK := Color(0.78, 0.42, 0.28)
const LAMP := Color(1.9, 1.25, 0.55)
const RED := Color(0.8, 0.22, 0.18)

var _crowd: Crowd
var _fx: Fx
var _weeds: Array = [] # [Knoten, Tempo, z, Versatz]
var _birds: Array[Node3D] = []
var _wheel: Node3D
var _bell: Node3D
var _ring := 0.0
var _time := 0.0
var _smoke: CPUParticles3D


func build(game: Node) -> void:
	if NetworkManager.is_dedicated_server():
		set_process(false)
		return
	_fx = Fx.of(game)
	_ground()
	_houses()
	_street()
	_tribune()
	_church(Vector3(47, 0, -1.0))
	_station(Vector3(-46, 0, 0))
	_desert()
	_people()
	for i in 4:
		_weeds.append([_weed(), 1.7 + 0.5 * i, [-4.4, 4.7, -13.8, 15.5][i], i * 19.0])
	for i in 3:
		_birds.append(_vulture())


func mood(value: float) -> void:
	if _crowd:
		_crowd.set_mood(value)


func cheer(seconds: float) -> void:
	if _crowd:
		_crowd.cheer(seconds)


## „ZIEH!“: Die Kirchenglocke schwingt.
func ring_bell() -> void:
	_ring = 2.5


func hit(at: Vector3) -> void:
	if _fx:
		_fx.dust(at + Vector3(0, 0.15, 0), 1.3, Color(0.88, 0.72, 0.48))


func celebrate(at: Vector3) -> void:
	if _fx:
		_fx.confetti(at + Vector3.UP * 2.0, [PartyTheme.GOLD, RED, CREAM], 40)


func _process(delta: float) -> void:
	_time += delta
	for weed: Array in _weeds:
		var node: Node3D = weed[0]
		var x := fposmod(_time * weed[1] + weed[3], 84.0) - 42.0
		var hop := absf(sin(x * 0.75))
		node.position = Vector3(x, 0.42 + hop * 0.5, weed[2] + sin(x * 0.2) * 0.5)
		node.rotation = Vector3(0.3, 0, -x * 1.6)
	for i in _birds.size():
		var a := _time * (0.16 + 0.03 * i) + i * 2.2
		_birds[i].position = Vector3(cos(a) * (15.0 + 4.0 * i) + 6.0, 24.0 + i * 2.5, -32.0 + sin(a) * 11.0)
		_birds[i].rotation = Vector3(0, -a + PI, 0.28)
	if _wheel:
		_wheel.rotation.z = _time * 0.8
	_ring = maxf(0.0, _ring - delta)
	if _bell:
		_bell.rotation.z = sin(_time * 9.0) * 0.55 * minf(1.0, _ring)


# --- Gelände und Straße ----------------------------------------------------------------------

func _ground() -> void:
	var sand := Color(0.86, 0.66, 0.42)
	for part: Array in [[Vector2(320, 320), -0.02, sand], [Vector2(96, 10.6), 0.0, sand.darkened(0.13)]]:
		var plane := PlaneMesh.new()
		plane.size = part[0]
		var node := MeshInstance3D.new()
		node.mesh = plane
		node.position.y = part[1]
		node.material_override = SurfaceMaterial.make(part[2], SurfaceMaterial.Kind.DIRT)
		add_child(node)


func _street() -> void:
	var poly := LowPoly.new(31)
	var rng := poly.rng
	# Wagenspuren und Hufabdrücke
	for z: float in [-2.6, -1.4, 2.0, 3.2]:
		for i in 60:
			poly.block(Vector3(1.52, 0.008, 0.13), Vector3(-44 + i * 1.5, 0.008, z + sin(i * 0.33) * 0.22), Color(0.7, 0.51, 0.32), Vector3(0, -cos(i * 0.33) * 0.05, 0))
	# Duellplätze: Kreis aus Steinen
	for x: float in [-7.0, 7.0]:
		for k in 14:
			var a := TAU * k / 14.0
			poly.rock(Vector3(0.12, 0.07, 0.1), Vector3(x + cos(a) * 0.95, 0.03, sin(a) * 0.95), Color(0.93, 0.88, 0.8), 0.2, 6)
	# Tränke, Anbindebalken, Fässer, Kisten, Laternen
	for x: float in [-27.0, -13.5, 4.5, 22.5]:
		poly.block(Vector3(2.4, 0.6, 0.8), Vector3(x, 0.3, -5.9), WOOD.darkened(0.1))
		poly.block(Vector3(2.15, 0.05, 0.58), Vector3(x, 0.58, -5.9), Color(0.35, 0.62, 0.72))
		poly.block(Vector3(2.8, 0.12, 0.12), Vector3(x + 3.4, 1.05, -5.8), WOOD)
		for s: float in [-1.2, 1.2]:
			poly.block(Vector3(0.14, 1.1, 0.14), Vector3(x + 3.4 + s, 0.55, -5.8), DARK)
	for i in 11:
		var x := -39.0 + i * 7.7 + rng.randf_range(-0.6, 0.6)
		var side := -5.7 if i % 2 else 5.4
		if side > 0.0 and absf(x) < 9.0:
			side = -5.6
		_barrel(poly, Vector3(x, 0, side))
		if i % 3 == 0:
			_barrel(poly, Vector3(x + 0.85, 0, side - 0.2))
			poly.block(Vector3(0.8, 0.8, 0.8), Vector3(x - 0.95, 0.4, side), WOOD.lightened(0.1), Vector3(0, 0.3, 0))
	for x: float in [-33.0, -18.0, 0.0, 18.0, 33.0]:
		for z: float in [-5.2, 5.2]:
			if z > 0.0 and absf(x) < 12.0:
				continue
			poly.lamp(Vector3(x, 0, z), 3.6, DARK.darkened(0.3), LAMP)
	# Planwagen
	_wagon(poly, Vector3(-30.5, 0, 5.4), 0.12)
	_wagon(poly, Vector3(30.0, 0, 5.6), PI - 0.1)
	poly.commit(self)


func _barrel(poly: LowPoly, at: Vector3) -> void:
	poly.cone(0.36, 0.45, 0.5, at, WOOD.darkened(0.06), 10)
	poly.cone(0.45, 0.36, 0.5, at + Vector3.UP * 0.5, WOOD.darkened(0.06), 10)
	for y: float in [0.13, 0.46, 0.8]:
		poly.cone(0.46 if y == 0.46 else 0.42, 0.46 if y == 0.46 else 0.42, 0.07, at + Vector3.UP * y, Color(0.32, 0.3, 0.32), 10)


func _wagon(poly: LowPoly, at: Vector3, turn: float) -> void:
	var base := Transform3D(Basis(Vector3.UP, turn), at)
	poly.box(Vector3(3.4, 0.6, 1.5), base * Transform3D(Basis(), Vector3(0, 1.15, 0)), WOOD.darkened(0.08))
	for i in 8: # Plane
		var a := PI * i / 7.0
		if i < 7:
			var b := PI * (i + 1) / 7.0
			var p := Vector2(cos(a) * 0.85, sin(a) * 1.05)
			var q := Vector2(cos(b) * 0.85, sin(b) * 1.05)
			var shade := CREAM.darkened(0.05 * (i % 2))
			var c0 := base * Vector3(-1.6, 1.45 + p.y, p.x)
			var c1 := base * Vector3(1.6, 1.45 + p.y, p.x)
			var c2 := base * Vector3(1.6, 1.45 + q.y, q.x)
			var c3 := base * Vector3(-1.6, 1.45 + q.y, q.x)
			poly.quad(c0, c1, c2, c3, shade)
			poly.quad(c3, c2, c1, c0, shade)
	for x: float in [-1.15, 1.15]:
		for z: float in [-0.85, 0.85]:
			var hub := Vector3(x, 0.62, z)
			for k in 12:
				var a := TAU * k / 12.0
				poly.box(Vector3(0.34, 0.09, 0.1), base * Transform3D(Basis(Vector3.BACK, a + PI / 2.0), hub + Vector3(cos(a), sin(a), 0) * 0.58), DARK)
			for k in 3:
				poly.box(Vector3(1.1, 0.06, 0.06), base * Transform3D(Basis(Vector3.BACK, PI * k / 3.0), hub), WOOD)


# --- Häuser ----------------------------------------------------------------------------------

func _houses() -> void:
	var paints: Array[Color] = [Color(0.74, 0.3, 0.22), Color(0.88, 0.74, 0.5), Color(0.34, 0.5, 0.56), Color(0.8, 0.5, 0.26), Color(0.5, 0.58, 0.4),
			Color(0.62, 0.42, 0.34), Color(0.86, 0.66, 0.38), Color(0.56, 0.36, 0.46)]
	var names := ["SCHNEIDER", "BÄCKER", "SALOON", "BANK", "SHERIFF", "HOTEL", "BARBIER", "SCHMIED", "ZEITUNG", "STALL"] # loc
	for i in names.size():
		_house(Vector3(-40.5 + i * 9.0, 0, -9.0), paints[i % 8], names[i], i, 0.0)
	var south := ["APOTHEKE", "LADEN", "POST", "TELEGRAF"] # loc
	for i in south.size():
		_house(Vector3([-29.0, -19.5, 19.5, 29.0][i], 0, 10.0), paints[(i * 3 + 1) % 8], south[i], i + 3, PI)


## Haus mit Scheinfassade: Bretter, Fenster mit Läden, Veranda, jedes zweite mit Balkon. Vorn ist +z (vor dem Drehen).
func _house(at: Vector3, paint: Color, sign_text: String, pick: int, turn: float) -> void:
	var poly := LowPoly.new(400 + pick + int(turn))
	var base := Transform3D(Basis(Vector3.UP, turn), at)
	var put := func(size: Vector3, pos: Vector3, color: Color, tilt := Vector3.ZERO, glow := false) -> void:
		poly.box(size, base * Transform3D(Basis.from_euler(tilt), pos), color, glow)
	var trim: Color = CREAM if pick % 3 else DARK.lightened(0.1)
	var tall: float = [7.4, 6.2, 8.2, 6.8][pick % 4]
	const W := 8.2
	put.call(Vector3(W - 0.4, tall - 1.2, 6.0), Vector3(0, (tall - 1.2) / 2.0, -3.1), paint.darkened(0.2))
	# Bretterfassade
	var boards := int(tall / 0.4)
	for k in boards:
		put.call(Vector3(W, 0.37, 0.2), Vector3(0, 0.2 + k * 0.4, 0), paint.darkened(0.05 + 0.07 * ((k * 5 + pick) % 3)))
	# Giebelform: Stufen, Bogen oder Gesims
	match pick % 3:
		0:
			put.call(Vector3(W * 0.62, 0.9, 0.2), Vector3(0, tall + 0.4, 0), paint)
			put.call(Vector3(W * 0.66, 0.18, 0.45), Vector3(0, tall + 0.9, 0.05), trim)
		1:
			for k in 5:
				put.call(Vector3(W * (0.86 - k * 0.15), 0.26, 0.2), Vector3(0, tall + 0.13 + k * 0.26, 0), paint)
		_:
			put.call(Vector3(W + 0.2, 0.5, 0.26), Vector3(0, tall + 0.2, 0), paint.darkened(0.1))
			for k in 9:
				put.call(Vector3(0.3, 0.36, 0.5), Vector3(-3.7 + k * 0.92, tall + 0.1, 0.1), trim)
	put.call(Vector3(W + 0.35, 0.2, 0.55), Vector3(0, tall, 0.08), trim)
	for x: float in [-W / 2.0, W / 2.0]:
		put.call(Vector3(0.24, tall, 0.34), Vector3(x, tall / 2.0, 0.04), trim)
	# Schild
	put.call(Vector3(6.0, 1.05, 0.14), Vector3(0, tall - 0.95, 0.24), DARK)
	put.call(Vector3(5.76, 0.82, 0.16), Vector3(0, tall - 0.95, 0.26), CREAM)
	# Fenster oben mit Läden
	if tall > 6.5:
		for x: float in [-2.5, 0.0, 2.5]:
			_window(put, Vector3(x, tall - 2.6, 0.12), 0.95, 1.05, trim, paint.darkened(0.35), (pick + int(x)) % 3 != 0)
	# Erdgeschoss
	if sign_text == "SALOON":
		put.call(Vector3(1.9, 2.5, 0.06), Vector3(0, 1.55, 0.12), Color(1.5, 0.85, 0.35), Vector3.ZERO, true)
		for s: float in [-0.46, 0.46]: # Schwingtür
			put.call(Vector3(0.84, 1.05, 0.08), Vector3(s, 1.35, 0.24), WOOD.lightened(0.1), Vector3(0, s * 0.5, 0))
			for k in 4:
				put.call(Vector3(0.66, 0.07, 0.1), Vector3(s, 1.0 + k * 0.22, 0.27), DARK, Vector3(0, s * 0.5, 0))
	else:
		put.call(Vector3(1.4, 2.4, 0.08), Vector3(0, 1.5, 0.12), trim)
		put.call(Vector3(1.15, 2.2, 0.1), Vector3(0, 1.42, 0.14), DARK)
		put.call(Vector3(0.75, 0.7, 0.12), Vector3(0, 1.95, 0.15), Color(1.4, 0.95, 0.45), Vector3.ZERO, true)
	for x: float in [-2.55, 2.55]:
		_window(put, Vector3(x, 1.75, 0.12), 1.35, 1.25, trim, paint.darkened(0.35), true)
	# Veranda
	put.call(Vector3(W, 0.3, 2.5), Vector3(0, 0.15, 1.35), WOOD.darkened(0.12))
	for k in 16:
		put.call(Vector3(0.48, 0.05, 2.5), Vector3(-3.84 + k * 0.512, 0.31, 1.35), WOOD.darkened(0.06 * (k % 3)))
	put.call(Vector3(2.0, 0.16, 0.5), Vector3(0, 0.08, 2.8), WOOD)
	var balcony := pick % 2 == 0 and tall > 6.5
	if balcony:
		put.call(Vector3(W, 0.18, 2.6), Vector3(0, 3.35, 1.35), WOOD.darkened(0.15))
		put.call(Vector3(W, 0.12, 0.12), Vector3(0, 4.35, 2.55), trim)
		for k in 21:
			put.call(Vector3(0.07, 0.9, 0.07), Vector3(-4.0 + k * 0.4, 3.9, 2.55), trim)
	else:
		for k in 16: # schräges Dach aus Latten oder Markise
			var color: Color = (paint.lightened(0.15) if k % 2 else CREAM) if pick % 3 == 1 else DARK.lightened(0.05 * (k % 3))
			put.call(Vector3(0.52, 0.09, 2.85), Vector3(-3.9 + k * 0.52, 3.3, 1.4), color, Vector3(0.16, 0, 0))
	for x: float in [-3.95, -1.35, 1.35, 3.95]:
		put.call(Vector3(0.17, 3.1, 0.17), Vector3(x, 1.75, 2.5), trim)
		for s: float in [-1.0, 1.0]:
			put.call(Vector3(0.6, 0.09, 0.1), Vector3(x + s * 0.24, 2.98, 2.5), trim, Vector3(0, 0, -s * 0.8))
	for side: float in [-1.0, 1.0]:
		put.call(Vector3(2.6, 0.1, 0.1), Vector3(side * 2.65, 1.15, 2.5), trim)
		for k in 6:
			put.call(Vector3(0.06, 0.8, 0.06), Vector3(side * 2.65 - 1.1 + k * 0.44, 0.72, 2.5), trim)
	put.call(Vector3(0.24, 0.34, 0.24), Vector3(-1.35, 2.35, 2.65), LAMP, Vector3.ZERO, true)
	# Zeichen des Ladens
	match sign_text:
		"SHERIFF":
			for k in 5:
				var a := TAU * k / 5.0 + PI / 2.0
				put.call(Vector3(0.42, 0.16, 0.08), Vector3(cos(a) * 0.3 + 3.0, tall - 0.95 + sin(a) * 0.3, 0.36), PartyTheme.GOLD, Vector3(0, 0, a))
		"BARBIER":
			for k in 6:
				put.call(Vector3(0.26, 0.22, 0.26), Vector3(1.75, 1.1 + k * 0.22, 2.65), [RED, CREAM, Color(0.25, 0.42, 0.75)][k % 3])
		"SCHMIED":
			put.call(Vector3(0.9, 0.3, 0.4), Vector3(-2.6, 0.95, 1.9), Color(0.25, 0.25, 0.3))
			put.call(Vector3(0.4, 0.6, 0.4), Vector3(-2.6, 0.6, 1.9), WOOD)
	poly.commit(self)
	var label := Label3D.new()
	label.text = sign_text
	label.font = PartyTheme.TitleFont
	label.font_size = 96
	label.pixel_size = 0.0078
	label.modulate = Color(0.42, 0.14, 0.09)
	label.outline_size = 0
	label.transform = base * Transform3D(Basis(), Vector3(0, tall - 0.95, 0.36))
	add_child(label)


func _window(put: Callable, at: Vector3, wide: float, tall: float, trim: Color, shutter: Color, lit: bool) -> void:
	put.call(Vector3(wide + 0.22, tall + 0.22, 0.08), at, trim)
	put.call(Vector3(wide, tall, 0.1), at + Vector3(0, 0, 0.02), Color(1.35, 0.9, 0.42) if lit else Color(0.26, 0.32, 0.4), Vector3.ZERO, lit)
	put.call(Vector3(0.06, tall, 0.13), at + Vector3(0, 0, 0.02), trim)
	put.call(Vector3(wide, 0.06, 0.13), at + Vector3(0, 0, 0.02), trim)
	for side: float in [-1.0, 1.0]:
		put.call(Vector3(0.32, tall + 0.1, 0.1), at + Vector3(side * (wide / 2.0 + 0.3), 0, 0.02), shutter)


# --- Enden der Straße -------------------------------------------------------------------------

func _church(at: Vector3) -> void:
	var poly := LowPoly.new(33)
	var white := Color(0.95, 0.91, 0.82)
	var roof := Color(0.42, 0.3, 0.34)
	poly.block(Vector3(12, 7.0, 9.0), at + Vector3(7.0, 3.5, 0), white.darkened(0.1))
	for side: float in [-1.0, 1.0]:
		poly.quad(at + Vector3(0.6, 6.8, side * 5.2), at + Vector3(0.6, 11.4, 0), at + Vector3(13.4, 11.4, 0), at + Vector3(13.4, 6.8, side * 5.2), roof)
		poly.quad(at + Vector3(13.4, 6.8, side * 5.2), at + Vector3(13.4, 11.4, 0), at + Vector3(0.6, 11.4, 0), at + Vector3(0.6, 6.8, side * 5.2), roof)
	poly.tri(at + Vector3(0.95, 6.9, 4.5), at + Vector3(0.95, 11.0, 0), at + Vector3(0.95, 6.9, -4.5), white.darkened(0.08))
	poly.tri(at + Vector3(0.95, 6.9, -4.5), at + Vector3(0.95, 11.0, 0), at + Vector3(0.95, 6.9, 4.5), white.darkened(0.08))
	# Turm mit offener Glockenstube
	poly.block(Vector3(3.6, 11.0, 3.6), at + Vector3(0, 5.5, 0), white)
	for x: float in [-1.6, 1.6]:
		for z: float in [-1.6, 1.6]:
			poly.block(Vector3(0.4, 2.6, 0.4), at + Vector3(x, 12.3, z), white)
	poly.block(Vector3(4.0, 0.3, 4.0), at + Vector3(0, 11.05, 0), DARK.lightened(0.2))
	poly.block(Vector3(4.0, 0.3, 4.0), at + Vector3(0, 13.6, 0), DARK.lightened(0.2))
	poly.cone(2.9, 0.0, 5.2, at + Vector3(0, 13.7, 0), roof, 4, Vector3(0, PI / 4.0, 0))
	poly.block(Vector3(0.12, 1.4, 0.12), at + Vector3(0, 19.3, 0), PartyTheme.GOLD)
	poly.block(Vector3(0.12, 0.12, 0.8), at + Vector3(0, 19.5, 0), PartyTheme.GOLD)
	# Uhr zur Straße (−x): zwölf Uhr mittags ist lange vorbei
	poly.cone(1.15, 1.15, 0.12, at + Vector3(-1.8, 8.9, 0), DARK, 20, Vector3(0, 0, PI / 2.0))
	poly.cone(1.0, 1.0, 0.14, at + Vector3(-1.82, 8.9, 0), CREAM, 20, Vector3(0, 0, PI / 2.0))
	poly.block(Vector3(0.05, 0.75, 0.1), at + Vector3(-1.98, 9.2, 0.1), DARK, Vector3(-0.3, 0, 0))
	poly.block(Vector3(0.05, 0.5, 0.13), at + Vector3(-1.98, 8.78, 0.18), DARK, Vector3(1.0, 0, 0))
	poly.block(Vector3(0.2, 3.0, 1.9), at + Vector3(-1.8, 1.5, 0), DARK)
	poly.block(Vector3(0.1, 1.7, 0.9), at + Vector3(-1.85, 5.4, 0), Color(1.4, 0.9, 0.45), Vector3.ZERO, true)
	for i in 5:
		poly.block(Vector3(0.6, 0.2, 3.4), at + Vector3(-2.2 - i * 0.35, 0.5 - i * 0.1, 0), Color(0.72, 0.62, 0.52))
	poly.commit(self, false)
	_bell = Node3D.new()
	_bell.position = at + Vector3(0, 13.3, 0)
	add_child(_bell)
	var bell := LowPoly.new(1)
	bell.cone(0.95, 0.4, 1.3, Vector3(0, -1.6, 0), PartyTheme.GOLD.darkened(0.1), 12)
	bell.rock(Vector3.ONE * 0.2, Vector3(0, -1.7, 0), DARK, 0.0, 7)
	bell.commit(_bell, false)


func _station(at: Vector3) -> void:
	var poly := LowPoly.new(34)
	# Bahnhof quer zur Straße, davor Gleis und Lok
	poly.block(Vector3(5.0, 4.6, 13.0), at + Vector3(-7.0, 2.3, 0), Color(0.72, 0.36, 0.26))
	poly.block(Vector3(7.6, 0.3, 14.4), at + Vector3(-5.8, 4.7, 0), DARK)
	poly.block(Vector3(6.6, 0.5, 14.0), at + Vector3(-5.4, 0.25, 0), WOOD)
	for z: float in [-4.4, 0.0, 4.4]:
		poly.block(Vector3(0.1, 1.5, 1.4), at + Vector3(-4.45, 2.3, z), Color(1.4, 0.92, 0.45), Vector3.ZERO, true)
		poly.block(Vector3(0.18, 4.4, 0.18), at + Vector3(-2.4, 2.4, z + 2.0), CREAM)
	for i in 44:
		poly.block(Vector3(2.4, 0.12, 0.34), at + Vector3(0.6, 0.06, -22.0 + i), DARK)
	for x: float in [-0.75, 0.75]:
		poly.block(Vector3(0.12, 0.14, 44), at + Vector3(0.6 + x, 0.18, 0), Color(0.5, 0.48, 0.52))
	var lok := at + Vector3(0.6, 0.0, 1.0)
	var iron := Color(0.2, 0.2, 0.26)
	poly.cone(0.85, 0.85, 4.4, lok + Vector3(0, 1.9, 2.2), iron, 14, Vector3(-PI / 2.0, 0, 0))
	poly.cone(0.9, 0.9, 0.16, lok + Vector3(0, 1.9, -2.2), PartyTheme.GOLD, 14, Vector3(-PI / 2.0, 0, 0))
	poly.block(Vector3(2.0, 2.6, 2.0), lok + Vector3(0, 2.4, 3.0), RED)
	poly.block(Vector3(2.3, 0.2, 2.5), lok + Vector3(0, 3.8, 3.0), iron)
	poly.cone(0.24, 0.55, 1.3, lok + Vector3(0, 2.7, -1.5), iron, 10)
	poly.cone(0.3, 0.3, 0.5, lok + Vector3(0, 2.7, 0.2), PartyTheme.GOLD, 10)
	poly.block(Vector3(1.7, 0.7, 0.9), lok + Vector3(0, 0.6, -2.9), RED.darkened(0.1), Vector3(0.5, 0, 0))
	for x: float in [-0.95, 0.95]:
		for z: float in [-1.5, -0.2, 1.1, 2.9]:
			poly.cone(0.55, 0.55, 0.14, lok + Vector3(x - 0.07, 0.68, z), RED, 12, Vector3(0, 0, -PI / 2.0))
			poly.cone(0.2, 0.2, 0.2, lok + Vector3(x - 0.1, 0.68, z), PartyTheme.GOLD, 8, Vector3(0, 0, -PI / 2.0))
	poly.block(Vector3(0.5, 0.5, 0.3), lok + Vector3(0, 3.0, -2.2), LAMP, Vector3.ZERO, true)
	# Wasserturm und Windrad
	var tower := at + Vector3(6.0, 0, -15.0)
	for x: float in [-1.4, 1.4]:
		for z: float in [-1.4, 1.4]:
			poly.block(Vector3(0.28, 7.2, 0.28), tower + Vector3(x, 3.6, z), DARK, Vector3(z * 0.04, 0, -x * 0.04))
	for y: float in [2.2, 4.8]:
		poly.block(Vector3(3.2, 0.16, 3.2), tower + Vector3(0, y, 0), WOOD.darkened(0.2))
	poly.cone(2.2, 2.0, 3.2, tower + Vector3(0, 7.2, 0), WOOD, 14)
	for y: float in [7.5, 8.7, 9.9]:
		poly.cone(2.24, 2.2, 0.14, tower + Vector3(0, y, 0), Color(0.3, 0.28, 0.3), 14)
	poly.cone(2.5, 0.0, 1.4, tower + Vector3(0, 10.4, 0), RED.darkened(0.2), 14)
	var mill := Vector3(38, 0, -21)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			poly.block(Vector3(0.2, 11.0, 0.2), mill + Vector3(x * 0.6, 5.5, z * 0.6), WOOD, Vector3(z * 0.07, 0, -x * 0.07))
	poly.block(Vector3(0.1, 1.1, 1.6), mill + Vector3(0, 11.2, -1.8), RED)
	poly.commit(self, false)
	_wheel = Node3D.new()
	_wheel.position = mill + Vector3(0, 11.2, 0.6)
	add_child(_wheel)
	var blades := LowPoly.new(1)
	for k in 12:
		var a := TAU * k / 12.0
		blades.block(Vector3(1.5, 0.5, 0.06), Vector3(cos(a), sin(a), 0) * 1.25, CREAM if k % 2 else RED, Vector3(0.5, 0, a))
	blades.commit(_wheel, false)
	# Dampf aus dem Schornstein
	_smoke = CPUParticles3D.new()
	_smoke.amount = 14
	_smoke.lifetime = 4.5
	_smoke.direction = Vector3.UP
	_smoke.spread = 12.0
	_smoke.gravity = Vector3(0.5, 0.15, 0)
	_smoke.initial_velocity_min = 0.9
	_smoke.initial_velocity_max = 1.6
	_smoke.scale_amount_min = 0.6
	_smoke.scale_amount_max = 1.5
	var puff := SphereMesh.new()
	puff.radius = 0.5
	puff.height = 0.9
	puff.radial_segments = 7
	puff.rings = 4
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.95, 0.9, 0.86)
	puff.material = material
	_smoke.mesh = puff
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.3))
	curve.add_point(Vector2(0.4, 1))
	curve.add_point(Vector2(1, 0))
	_smoke.scale_amount_curve = curve
	_smoke.position = lok + Vector3(0, 4.1, -1.5)
	add_child(_smoke)


func _desert() -> void:
	var poly := LowPoly.new(35)
	var rng := poly.rng
	# Tafelberge aus Gesteinsschichten
	for i in 13:
		var a := TAU * i / 13.0 + rng.randf_range(-0.1, 0.1)
		var far := rng.randf_range(88.0, 125.0)
		var at := Vector3(cos(a) * far, 0, sin(a) * far)
		var wide := rng.randf_range(9.0, 19.0)
		var tall := rng.randf_range(13.0, 30.0)
		var haze := Color(0.96, 0.66, 0.48)
		var mix := clampf((far - 80.0) / 70.0, 0.15, 0.6)
		var y := 0.0
		for k in 6:
			var part: float = tall * [0.26, 0.12, 0.2, 0.1, 0.22, 0.1][k]
			var r: float = wide * [1.35, 1.12, 1.0, 1.05, 0.9, 0.96][k]
			var color := (ROCK if k % 2 == 0 else Color(0.9, 0.6, 0.38)).lerp(haze, mix)
			poly.cone(r, r * 0.95, part, at + Vector3(0, y, 0), color, 9, Vector3(0, a + k * 0.1, 0))
			y += part
	# Kakteen, Steine, Büsche, Rinderschädel
	for i in 60:
		var a := rng.randf() * TAU
		var far := rng.randf_range(26.0, 74.0)
		var at := Vector3(cos(a) * far * 1.2, 0, sin(a) * far)
		if absf(at.z) < 20.0 and absf(at.x) < 60.0:
			continue
		match i % 4:
			0, 1:
				_cactus(poly, at, rng.randf_range(2.2, 4.4))
			2:
				poly.rock(Vector3(1.2, 0.8, 1.0) * rng.randf_range(0.5, 1.6), at + Vector3(0, 0.3, 0), ROCK, 0.25)
			_:
				poly.bush(at, rng.randf_range(0.5, 0.9), Color(0.56, 0.56, 0.3))
	for x: float in [-34.5, -23.0, 13.5, 24.5, 36.5]:
		_cactus(poly, Vector3(x, 0, 6.4), rng.randf_range(1.6, 2.6))
	poly.commit(self, false)


func _cactus(poly: LowPoly, at: Vector3, tall: float) -> void:
	var green := Color(0.34, 0.54, 0.3)
	poly.cone(0.27, 0.23, tall, at, green, 8)
	poly.rock(Vector3(0.24, 0.2, 0.24), at + Vector3.UP * tall, green.lightened(0.06), 0.0, 8)
	for side: float in [-1.0, 1.0]:
		var y := tall * (0.42 if side < 0 else 0.55)
		poly.cone(0.15, 0.15, 0.55, at + Vector3(0, y, 0), green, 7, Vector3(0, 0, -side * PI / 2.0))
		poly.cone(0.16, 0.13, tall * 0.32, at + Vector3(side * 0.58, y - 0.1, 0), green.lightened(0.04), 7)
	poly.rock(Vector3.ONE * 0.1, at + Vector3(0.05, tall + 0.2, 0), Color(1.0, 0.45, 0.55), 0.1, 6)


# --- Zuschauer -------------------------------------------------------------------------------

func _tribune() -> void:
	var poly := LowPoly.new(36)
	for row in 3:
		var z := 6.5 + row * 1.4
		var y := 0.45 + row * 0.7
		for k in 13:
			poly.block(Vector3(0.97, y, 1.4), Vector3(-6.0 + k, y / 2.0, z), WOOD.darkened(0.12 * row + 0.05 * (k % 3)))
		poly.block(Vector3(13, 0.1, 0.6), Vector3(0, y + 0.05, z + 0.25), WOOD.lightened(0.18))
	for x: float in [-6.4, 6.4]:
		for z: float in [5.9, 10.1]:
			poly.cone(0.12, 0.1, 5.0, Vector3(x, 0, z), DARK, 7)
		poly.block(Vector3(0.24, 0.34, 0.24), Vector3(x, 4.5, 5.72), LAMP, Vector3.ZERO, true)
	# Querbalken vorn (kein Dach, sonst sieht man von hinten das Duell nicht)
	poly.block(Vector3(13.0, 0.18, 0.18), Vector3(0, 4.95, 5.9), DARK)
	for i in 14:
		var color: Color = [RED, CREAM, Color(0.25, 0.42, 0.75)][i % 3]
		var x := -6.2 + i * 0.92
		for turn: float in [1.0, -1.0]:
			poly.tri(Vector3(x - 0.38 * turn, 4.86, 5.8), Vector3(x + 0.38 * turn, 4.86, 5.8), Vector3(x, 4.25, 5.8), color)
	poly.commit(self)


func _people() -> void:
	_crowd = Crowd.new()
	add_child(_crowd)
	# Auf den Veranden der Nordseite, die Mitte bleibt licht, damit man die Duellanten gut sieht
	for i in 10:
		var x := -40.5 + i * 9.0
		_crowd.add_rows(Vector3(x - 3.3, 0.33, -7.0), Vector3(x + 3.3, 0.33, -7.0), 1, Vector3(0, 0, -0.9), Color.TRANSPARENT, 0.35 if i in [4, 5] else 0.55)
	_crowd.set_mood(0.15)


func _weed() -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var poly := LowPoly.new(5)
	for k in 26:
		var a := poly.rng.randf() * TAU
		var b := poly.rng.randf() * TAU
		poly.block(Vector3(0.85, 0.03, 0.03), Vector3(poly.rng.randf_range(-0.12, 0.12), poly.rng.randf_range(-0.12, 0.12), poly.rng.randf_range(-0.12, 0.12)),
				Color(0.68, 0.5, 0.28).darkened(poly.rng.randf() * 0.25), Vector3(a, b, a * 1.7))
	poly.commit(root)
	return root


func _vulture() -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var poly := LowPoly.new(6)
	var black := Color(0.2, 0.15, 0.17)
	poly.rock(Vector3(0.3, 0.25, 0.7), Vector3.ZERO, black, 0.0, 7)
	poly.rock(Vector3(0.14, 0.14, 0.2), Vector3(0, 0, -0.8), Color(0.85, 0.5, 0.45), 0.0, 6)
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(1.5, 0.06, 0.6), Vector3(side * 0.9, 0.12, 0), black, Vector3(0, 0, side * 0.18))
		poly.block(Vector3(0.9, 0.05, 0.4), Vector3(side * 2.0, 0.28, 0.1), black.lightened(0.1), Vector3(0, -side * 0.2, side * 0.05))
	poly.commit(root, false)
	return root
