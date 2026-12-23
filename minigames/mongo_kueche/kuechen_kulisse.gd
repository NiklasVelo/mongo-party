extends Node3D
## Umgebung und Einrichtung der Mongo-Küche, nur Bild: Landstraße für den Imbisslaster, Eismeer für die Schollen,
## Gartenlokal für die feste Küche. Kollision und Stationen kommen weiter aus kueche_look.gd. Auf dem dedizierten
## Server ohne Wirkung.

const R := preload("res://minigames/mongo_kueche/kueche_rules.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Crowd := preload("res://minigames/shared/crowd.gd")
const WaterShader := preload("res://minigames/mongo_kueche/eiswasser.gdshader")

const PERIOD := 48.0 # so oft wiederholt sich die Landschaft an der Straße
const SPEED := 14.0
const CREAM := Color(0.95, 0.9, 0.8)
const WOOD := Color(0.6, 0.42, 0.27)
const SNOW := Color(0.93, 0.97, 1.0)
const LEAF := Color(0.4, 0.62, 0.3)
const WARM := Color(1.9, 1.35, 0.6)

var _variant := 0
var _scrolls: Array[Node3D] = []
var _crowd: Crowd
var _penguins: Array = [] # [Knoten, Küche, Takt]
var _cheer: Array[float] = []
var _time := 0.0


func build(variant: int, count: int, environment: WorldEnvironment, sun: DirectionalLight3D) -> void:
	_variant = variant
	_cheer.resize(count)
	_cheer.fill(0.0)
	if NetworkManager.is_dedicated_server():
		set_process(false)
		return
	# Eigene Kopie: Das Environment der Szene teilen sich alle späteren Runden
	var env: Environment = environment.environment.duplicate()
	environment.environment = env
	env.ambient_light_energy = 0.85
	match variant:
		R.Kitchen.TRUCK:
			for k in count:
				_countryside(R.kitchen_origin(k, count), k == 0)
		R.Kitchen.FLOES:
			env.ambient_light_color = Color(0.7, 0.78, 0.92)
			sun.light_color = Color(1.0, 0.93, 0.86)
			_sea(count)
			for k in count:
				_ice_world(R.kitchen_origin(k, count), k)
		_:
			env.ambient_light_color = Color(0.82, 0.7, 0.72)
			sun.light_color = Color(1.0, 0.82, 0.62)
			_crowd = Crowd.new()
			add_child(_crowd)
			for k in count:
				_garden(R.kitchen_origin(k, count), k)
			_crowd.set_mood(0.05)


## Gericht serviert: Gäste und Pinguine dieser Küche freuen sich.
func cheer(k: int) -> void:
	if _crowd:
		_crowd.cheer(1.8, k)
	if k >= 0 and k < _cheer.size():
		_cheer[k] = 1.8


## clock = Spielzeit; die Straße fährt mit derselben Geschwindigkeit wie die Streifen.
func drive(clock: float) -> void:
	for scroll in _scrolls:
		scroll.position.x = fposmod(clock * SPEED, PERIOD)


func _process(delta: float) -> void:
	_time += delta
	for k in _cheer.size():
		_cheer[k] = maxf(0.0, _cheer[k] - delta)
	for entry: Array in _penguins:
		var node: Node3D = entry[0]
		var happy: bool = _cheer[entry[1]] > 0.0
		var beat: float = _time * (11.0 if happy else 2.2) + entry[2]
		node.position.y = entry[3] + (absf(sin(beat)) * 0.45 if happy else 0.0)
		node.rotation.z = sin(beat) * (0.2 if happy else 0.06)


# --- Einrichtung einer Küche -----------------------------------------------------------------

## Bodenbelag einer Küchenhälfte (side -1/1) oder des ganzen Raums (0), hängt am beweglichen Körper.
static func floor_pattern(body: Node3D, side: int, variant: int) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var poly := LowPoly.new(31 + side)
	var rng := poly.rng
	var w := R.HALF_W + 0.4
	var d := R.HALF_D + 0.4
	var x0 := -w if side <= 0 else 0.0
	var x1 := w if side >= 0 else 0.0
	if variant == R.Kitchen.FLOES:
		# Holzdielen auf Schnee, zum Spalt hin bleibt blankes Eis
		var from := x0 + 0.35 if side < 0 else 0.55
		var to := -0.55 if side < 0 else x1 - 0.35
		for i in 18:
			var z := -d + 0.55 + i * (d * 2.0 - 1.1) / 17.0
			var cut := rng.randf_range(0.3, 0.7)
			var tone := Color(0.74, 0.56, 0.39).darkened(rng.randf() * 0.12)
			var joint := lerpf(from, to, cut)
			poly.block(Vector3(joint - from - 0.03, 0.012, 0.53), Vector3((from + joint) / 2.0, 0.006, z), tone)
			poly.block(Vector3(to - joint - 0.03, 0.012, 0.53), Vector3((joint + to) / 2.0, 0.006, z), tone.lightened(0.05))
		for i in 26: # Schneewehen am Rand, außerhalb der Laufwege
			var outer := i % 2 == 0
			var at := Vector3(x0 if side < 0 else x1, -0.12, rng.randf_range(-d, d)) if outer else Vector3(rng.randf_range(x0, x1), -0.12, -d if i % 4 == 1 else d)
			poly.rock(Vector3(rng.randf_range(0.4, 0.9), 0.24, rng.randf_range(0.3, 0.6)), at, SNOW, 0.15, 7)
		for i in 12: # Eiszapfen und gebrochene Kante unten
			poly.rock(Vector3(0.5, 0.5, 0.5), Vector3(rng.randf_range(x0, x1), -0.55, d), Color(0.6, 0.82, 0.95), 0.3, 6)
		for i in 9:
			poly.rock(Vector3(0.22, 0.35, 0.6), Vector3(0.0 if side < 0 else 0.0, -0.42, -d + 0.6 + i * 1.2), Color(0.62, 0.86, 1.0), 0.25, 6)
	else:
		var light := Color(0.93, 0.92, 0.86) if variant == R.Kitchen.TRUCK else Color(0.94, 0.88, 0.77)
		var dark := Color(0.5, 0.72, 0.72) if variant == R.Kitchen.TRUCK else Color(0.8, 0.52, 0.4)
		var cell := Vector2(w * 2.0 / 16.0, d * 2.0 / 12.0)
		for x in 16:
			for z in 12:
				var tone := light if (x + z) % 2 else dark
				poly.block(Vector3(cell.x - 0.03, 0.012, cell.y - 0.03), Vector3(-w + (x + 0.5) * cell.x, 0.006, -d + (z + 0.5) * cell.y), tone.darkened(rng.randf() * 0.05))
	poly.commit(body)


## Laster rund um die Ladefläche: Führerhaus vorn (-x), Markise und Lichterkette hinten.
static func truck(parent: Node3D, color: Color) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var poly := LowPoly.new(41)
	var w := R.HALF_W + 0.4
	var d := R.HALF_D + 0.4
	var dark := Color(0.16, 0.16, 0.2)
	var chrome := Color(0.8, 0.84, 0.9)
	var paint := color.lerp(Color(0.9, 0.85, 0.8), 0.12)
	poly.block(Vector3(w * 2.0 + 0.4, 0.4, d * 2.0 + 0.2), Vector3(0, -0.6, 0), dark)
	poly.block(Vector3(w * 2.0 + 0.5, 0.12, d * 2.0 + 0.5), Vector3(0, -0.36, 0), chrome.darkened(0.2))
	for x: float in [-5.5, -3.8, 3.8, 5.5]:
		for z: float in [-d + 0.35, d - 0.35]:
			_wheel(poly, Vector3(x, -1.05, z))
	# Bordwände mit Streifen
	poly.block(Vector3(w * 2.0 + 0.4, 0.62, 0.2), Vector3(0, 0.2, -d - 0.1), paint)
	poly.block(Vector3(w * 2.0 + 0.42, 0.12, 0.24), Vector3(0, 0.3, -d - 0.1), CREAM)
	poly.block(Vector3(0.2, 0.62, d * 2.0 + 0.4), Vector3(w + 0.1, 0.2, 0), paint)
	poly.block(Vector3(0.24, 0.12, d * 2.0 + 0.42), Vector3(w + 0.1, 0.3, 0), CREAM)
	poly.block(Vector3(w * 2.0 + 0.4, 0.34, 0.2), Vector3(0, -0.2, d + 0.12), paint)
	poly.block(Vector3(w * 2.0 + 0.42, 0.08, 0.24), Vector3(0, -0.16, d + 0.12), CREAM)
	for i in 9:
		poly.block(Vector3(0.22, 0.1, 0.04), Vector3(-w + 0.8 + i * (w * 2.0 - 1.6) / 8.0, -0.3, d + 0.25), Color(1.9, 0.9, 0.25), Vector3.ZERO, true)
	# Markise über der Rückseite, kippt nach außen
	for x: float in [-w + 0.1, -2.5, 2.5, w - 0.1]:
		poly.cone(0.07, 0.07, 2.7, Vector3(x, 0.3, -d - 0.1), chrome, 7)
	var stripes := 18
	for i in stripes:
		var wide := w * 2.0 / stripes
		var tone := CREAM if i % 2 else paint
		var x := -w + (i + 0.5) * wide
		poly.block(Vector3(wide, 0.06, 1.5), Vector3(x, 2.72, -d - 0.75), tone, Vector3(-0.35, 0, 0))
		poly.block(Vector3(wide * 0.94, 0.26, 0.05), Vector3(x, 2.86, -d - 0.04), tone)
		poly.cone(0.0, wide * 0.47, 0.16, Vector3(x, 2.58, -d - 0.04), tone, 8)
	_bulbs(poly, Vector3(-w, 2.5, -d + 0.1), Vector3(w, 2.5, -d + 0.1), 16, 0.35)
	_shelf(poly, Vector3(-1.0, 1.75, -d + 0.05), 4.0)
	# Führerhaus
	var x := -w - 2.0
	poly.block(Vector3(3.2, 1.5, d * 1.62), Vector3(x, -0.1, 0), paint)
	poly.block(Vector3(3.24, 0.22, d * 1.64), Vector3(x, 0.25, 0), CREAM)
	poly.block(Vector3(2.5, 1.35, d * 1.5), Vector3(x + 0.3, 1.3, 0), paint.darkened(0.05))
	poly.block(Vector3(2.6, 0.2, d * 1.56), Vector3(x + 0.3, 2.05, 0), CREAM)
	poly.block(Vector3(0.08, 1.0, d * 1.36), Vector3(x - 0.98, 1.3, 0), Color(0.42, 0.66, 0.85), Vector3(0, 0, -0.12))
	poly.block(Vector3(0.1, 0.12, d * 1.3), Vector3(x - 1.06, 1.62, 0), Color(0.85, 0.95, 1.0), Vector3(0, 0, -0.12))
	for z: float in [-1.0, 1.0]:
		poly.block(Vector3(1.5, 0.8, 0.06), Vector3(x + 0.2, 1.35, z * d * 0.755), Color(0.42, 0.66, 0.85))
		poly.block(Vector3(0.12, 0.5, 0.3), Vector3(x - 1.2, 1.2, z * d * 0.9), dark)
		poly.cone(0.12, 0.12, 2.3, Vector3(x + 1.5, 0.6, z * d * 0.68), chrome, 8)
		poly.block(Vector3(0.12, 0.36, 0.9), Vector3(x - 1.63, 0.05, z * d * 0.6), Color(1.9, 1.7, 1.1), Vector3.ZERO, true)
		_wheel(poly, Vector3(x + 0.2, -1.05, z * d * 0.72))
	for i in 6:
		poly.block(Vector3(0.08, 0.07, 3.6), Vector3(x - 1.64, -0.4 + i * 0.13, 0), chrome)
	poly.block(Vector3(0.4, 0.34, d * 1.7), Vector3(x - 1.7, -0.75, 0), chrome)
	for i in 5:
		poly.block(Vector3(0.2, 0.12, 0.3), Vector3(x - 0.7, 2.2, (i - 2) * 1.3), Color(2.0, 1.1, 0.3), Vector3.ZERO, true)
	# Riesenburger auf dem Dach
	var top := Vector3(x + 0.4, 2.2, 0)
	poly.cone(1.15, 1.2, 0.4, top, Color(0.88, 0.62, 0.32), 12)
	poly.cone(1.32, 1.32, 0.12, top + Vector3(0, 0.4, 0), Color(0.45, 0.75, 0.25), 9)
	poly.cone(1.22, 1.22, 0.28, top + Vector3(0, 0.52, 0), Color(0.42, 0.24, 0.15), 12)
	poly.block(Vector3(2.0, 0.08, 2.0), top + Vector3(0, 0.84, 0), Color(1.0, 0.8, 0.2), Vector3(0, 0.5, 0))
	poly.cone(1.2, 1.2, 0.14, top + Vector3(0, 0.88, 0), Color(0.88, 0.22, 0.16), 12)
	poly.rock(Vector3(1.25, 0.75, 1.25), top + Vector3(0, 1.05, 0), Color(0.92, 0.66, 0.35), 0.0, 14)
	for i in 14:
		var a := i * 2.4
		var r := 0.25 + 0.055 * i
		poly.rock(Vector3(0.07, 0.05, 0.05), top + Vector3(cos(a) * r, 1.05 + 0.75 * sqrt(maxf(0.0, 1.0 - r * r / 1.56)), sin(a) * r), CREAM, 0.0, 5)
	poly.commit(parent)


static func _wheel(poly: LowPoly, at: Vector3) -> void:
	poly.cone(0.75, 0.75, 0.5, at - Vector3(0, 0, 0.25), Color(0.13, 0.13, 0.15), 14, Vector3(PI / 2.0, 0, 0))
	poly.cone(0.38, 0.38, 0.56, at - Vector3(0, 0, 0.28), Color(0.8, 0.84, 0.9), 10, Vector3(PI / 2.0, 0, 0))


static func _bulbs(poly: LowPoly, from: Vector3, to: Vector3, count: int, sag: float) -> void:
	var tints: Array[Color] = [WARM, Color(1.9, 0.6, 0.4), Color(0.6, 1.5, 0.8), Color(0.6, 1.1, 1.9)]
	var last := from
	for i in count + 1:
		var t := float(i) / count
		var at := from.lerp(to, t) - Vector3(0, sag * absf(sin(t * PI * 3.0)), 0)
		if i > 0:
			var way := at - last
			poly.box(Vector3(0.02, 0.02, way.length()), Transform3D(Basis.looking_at(way), (at + last) / 2.0), Color(0.15, 0.13, 0.18))
		poly.block(Vector3.ONE * 0.11, at - Vector3(0, 0.08, 0), tints[i % 4], Vector3(0.6, 0.6, 0), true)
		last = at


## Wandbord mit Gläsern, Tellern und Flaschen; at = Mitte des Bretts.
static func _shelf(poly: LowPoly, at: Vector3, width: float) -> void:
	var rng := poly.rng
	var tints: Array[Color] = [Color(0.85, 0.3, 0.2), Color(0.95, 0.75, 0.3), Color(0.4, 0.62, 0.3), Color(0.55, 0.35, 0.6), Color(0.9, 0.88, 0.8)]
	poly.block(Vector3(width, 0.07, 0.36), at, WOOD.darkened(0.1))
	var x := -width / 2.0 + 0.2
	while x < width / 2.0 - 0.15:
		var spot := at + Vector3(x, 0.035, 0)
		var tint: Color = tints[rng.randi() % tints.size()]
		match rng.randi() % 3:
			0:
				poly.cone(0.12, 0.12, 0.26, spot, tint, 8)
				poly.cone(0.13, 0.12, 0.06, spot + Vector3(0, 0.26, 0), WOOD, 8)
			1:
				poly.cone(0.09, 0.08, 0.26, spot, tint.darkened(0.2), 7)
				poly.cone(0.04, 0.03, 0.16, spot + Vector3(0, 0.26, 0), tint.darkened(0.3), 6)
			_:
				for i in 4:
					poly.cone(0.14, 0.17, 0.035, spot + Vector3(0, i * 0.045, 0), CREAM.darkened(0.03 * i), 9)
		x += rng.randf_range(0.3, 0.42)


## Wände der festen Küche: Fliesen, Borde, Fenster, Dunstabzug; links bleibt die Tür frei.
static func room(parent: Node3D, color: Color) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var poly := LowPoly.new(42)
	var rng := poly.rng
	var w := R.HALF_W + 0.4
	var back := -R.HALF_D - 0.55
	var wall := Color(0.93, 0.87, 0.76)
	var tile := Color(0.36, 0.6, 0.62)
	poly.block(Vector3(w * 2.0 + 0.4, 0.55, R.HALF_D * 2.0 + 1.3), Vector3(0, -0.31, 0), Color(0.6, 0.5, 0.45)) # Sockel
	poly.block(Vector3(w * 2.0, 2.8, 0.2), Vector3(0, 1.4, back), wall)
	poly.block(Vector3(0.2, 2.8, 4.8), Vector3(-w - 0.1, 1.4, -2.8), wall)
	poly.block(Vector3(0.2, 2.8, 4.8), Vector3(-w - 0.1, 1.4, 2.8), wall)
	poly.block(Vector3(0.24, 0.4, 1.0), Vector3(-w - 0.1, 2.6, 0), color)
	poly.block(Vector3(0.2, 2.8, R.HALF_D * 2.0 + 0.8), Vector3(w + 0.1, 1.4, 0), wall)
	for z: float in [-0.44, 0.44]: # Türrahmen
		poly.block(Vector3(0.3, 2.4, 0.1), Vector3(-w - 0.1, 1.2, z), WOOD.darkened(0.15))
	# Mauerkrone in Farbe der Küche
	poly.block(Vector3(w * 2.0 + 0.5, 0.14, 0.36), Vector3(0, 2.87, back), color)
	poly.block(Vector3(0.36, 0.14, R.HALF_D * 2.0 + 0.9), Vector3(w + 0.1, 2.87, 0), color)
	poly.block(Vector3(0.36, 0.14, R.HALF_D * 2.0 + 0.9), Vector3(-w - 0.1, 2.87, 0), color)
	# Fliesenspiegel
	for x in 30:
		for y in 3:
			var tone := tile.lightened(rng.randf() * 0.22)
			poly.block(Vector3(0.45, 0.2, 0.03), Vector3(-w + 0.27 + x * 0.4925, 1.1 + y * 0.225, back + 0.115), tone)
	for z in 20:
		for y in 3:
			poly.block(Vector3(0.03, 0.2, 0.45), Vector3(w - 0.015, 1.1 + y * 0.225, -4.8 + z * 0.4925), tile.lightened(rng.randf() * 0.22))
	# Fenster mit Abendlicht
	poly.block(Vector3(2.0, 0.95, 0.08), Vector3(-0.6, 2.2, back + 0.1), WOOD)
	for i in 2:
		poly.block(Vector3(0.86, 0.77, 0.04), Vector3(-1.06 + i * 0.92, 2.2, back + 0.14), Color(1.5, 0.95, 0.5), Vector3.ZERO, true)
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.36, 0.95, 0.06), Vector3(-0.6 + side * 0.98, 2.2, back + 0.17), color.lightened(0.15))
	_shelf(poly, Vector3(-4.6, 2.0, back + 0.28), 4.6)
	# Dunstabzug aus Kupfer über den Herden, daneben hängen Pfannen
	var copper := Color(0.85, 0.5, 0.32)
	poly.block(Vector3(3.3, 0.22, 0.9), Vector3(2.5, 2.05, back + 0.5), copper.darkened(0.15))
	poly.block(Vector3(2.7, 0.25, 0.7), Vector3(2.5, 2.28, back + 0.42), copper)
	poly.block(Vector3(1.9, 0.25, 0.5), Vector3(2.5, 2.52, back + 0.34), copper)
	poly.block(Vector3(0.9, 0.9, 0.4), Vector3(2.5, 3.0, back + 0.25), copper.lightened(0.1))
	poly.block(Vector3(2.4, 0.03, 0.12), Vector3(2.5, 1.93, back + 0.8), WARM, Vector3.ZERO, true)
	poly.block(Vector3(2.4, 0.05, 0.05), Vector3(5.9, 2.4, back + 0.2), Color(0.3, 0.3, 0.34))
	for i in 5:
		var at := Vector3(4.95 + i * 0.47, 2.36, back + 0.2)
		poly.block(Vector3(0.04, 0.3, 0.03), at - Vector3(0, 0.15, 0), Color(0.3, 0.3, 0.34))
		poly.cone(0.2 - 0.02 * i, 0.2 - 0.02 * i, 0.06, at + Vector3(0, -0.42, 0), copper if i % 2 else Color(0.3, 0.32, 0.36), 10, Vector3(PI / 2.0, 0, 0))
	# Uhr
	poly.cone(0.34, 0.34, 0.06, Vector3(w - 0.02, 2.25, -1.0), color, 14, Vector3(0, 0, PI / 2.0))
	poly.cone(0.27, 0.27, 0.08, Vector3(w - 0.02, 2.25, -1.0), CREAM, 14, Vector3(0, 0, PI / 2.0))
	_bulbs(poly, Vector3(-w, 3.1, -R.HALF_D - 0.3), Vector3(w, 3.1, -R.HALF_D - 0.3), 18, 0.25)
	poly.commit(parent)


# --- Umgebungen ------------------------------------------------------------------------------

## Landschaft an der Straße. Ein Abschnitt wird mehrfach aneinandergesetzt und läuft endlos durch.
func _countryside(origin: Vector3, last: bool) -> void:
	var poly := LowPoly.new(51)
	_road_side(poly, -13.0)
	_road_side(poly, 13.0)
	if last: # hinter der letzten Straße ist mehr Platz
		_farmland(poly)
	var scroll := Node3D.new()
	scroll.position = origin
	add_child(scroll)
	var first := poly.commit(scroll)
	first.position = Vector3(-PERIOD * 2.0, -1.9, 0)
	for i in 3:
		var copy := first.duplicate() as Node3D
		copy.position.x = -PERIOD * (1.0 - i)
		scroll.add_child(copy)
	_scrolls.append(scroll)


func _road_side(poly: LowPoly, z: float) -> void:
	var rng := poly.rng
	for i in 9:
		var at := Vector3(rng.randf() * PERIOD, 0, z + rng.randf_range(-2.0, 2.0))
		if i % 3 == 0:
			poly.pine(at, rng.randf_range(3.0, 4.4))
		else:
			poly.tree(at, rng.randf_range(2.8, 4.0), LEAF.lightened(rng.randf() * 0.15))
	for i in 14:
		poly.bush(Vector3(rng.randf() * PERIOD, 0, z + rng.randf_range(-2.8, 2.8)), rng.randf_range(0.4, 0.8), LEAF.darkened(rng.randf() * 0.1))
	for i in 60: # Blumen
		var at := Vector3(rng.randf() * PERIOD, 0.1, z + rng.randf_range(-3.0, 3.0))
		poly.rock(Vector3.ONE * 0.13, at, [Color(1, 0.85, 0.3), Color(1, 0.5, 0.5), Color(0.98, 0.96, 0.9)][i % 3], 0.0, 5)
	for i in 5:
		var at := Vector3(4.0 + i * 9.6, 0, z + 2.4)
		poly.cone(0.55, 0.55, 1.0, at, Color(0.9, 0.74, 0.36), 10, Vector3(PI / 2.0, 0, 0)) # Strohballen
	poly.fence(Vector3(0, 0, z - 3.2), Vector3(PERIOD, 0, z - 3.2))


func _farmland(poly: LowPoly) -> void:
	var rng := poly.rng
	for f in 4: # Felder in Streifen
		var tone: Color = [Color(0.86, 0.72, 0.32), Color(0.5, 0.66, 0.3), Color(0.62, 0.46, 0.3), Color(0.72, 0.76, 0.34)][f]
		for row in 9:
			poly.block(Vector3(10.6, 0.3 + 0.1 * (row % 2), 0.75), Vector3(6.0 + f * 12.0, 0.1, -20.0 - row * 1.5), tone.lightened(0.08 * (row % 2)))
	poly.house(Vector3(12, 0, -36), Vector3(5, 3, 6), CREAM, Color(0.75, 0.3, 0.24))
	poly.house(Vector3(36, 0, -37), Vector3(7, 4, 6), Color(0.75, 0.25, 0.2), Color(0.35, 0.3, 0.32))
	for i in 7: # Schafe
		var at := Vector3(rng.randf_range(14, 34), 0.75, rng.randf_range(-18.6, -17.4))
		poly.rock(Vector3(0.6, 0.45, 0.42), at, Color(0.96, 0.95, 0.9), 0.15, 8)
		poly.rock(Vector3(0.22, 0.24, 0.2), at + Vector3(-0.62, 0.12, 0), Color(0.22, 0.2, 0.22), 0.0, 6)
		for leg in 4:
			poly.block(Vector3(0.09, 0.4, 0.09), at + Vector3(0.3 if leg < 2 else -0.3, -0.52, 0.18 if leg % 2 else -0.18), Color(0.22, 0.2, 0.22))


func _sea(count: int) -> void:
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(240, 60 + count * R.KITCHEN_SPACING)
	water.mesh = plane
	water.position.y = -0.4
	var material := ShaderMaterial.new()
	material.shader = WaterShader
	water.material_override = material
	add_child(water)


func _ice_world(origin: Vector3, k: int) -> void:
	var poly := LowPoly.new(61 + k)
	var rng := poly.rng
	for i in 34: # Treibeis links, rechts und dahinter, nie an der Kante der Küche
		var at := Vector3(rng.randf_range(-24, 24), -0.38, rng.randf_range(-18.5, 6.5))
		if absf(at.x) < 11.0 and at.z > -8.0:
			continue
		var size := rng.randf_range(0.6, 1.6)
		poly.cone(size, size * 0.92, 0.22, at, SNOW.darkened(rng.randf() * 0.06), 7, Vector3(0, rng.randf() * TAU, 0))
	# Insel hinten mit Iglus und Tannen, darauf das Publikum
	poly.cone(8.5, 7.8, 0.6, Vector3(-9, -0.45, -14), SNOW, 13)
	poly.cone(7.0, 6.4, 0.6, Vector3(10, -0.45, -13.4), SNOW, 12)
	poly.cone(4.4, 4.0, 0.6, Vector3(16.5, -0.45, -1), SNOW, 10)
	poly.cone(4.2, 3.8, 0.6, Vector3(-16.5, -0.45, 0), SNOW, 10)
	_igloo(poly, Vector3(-12, 0.1, -15.5))
	_igloo(poly, Vector3(12.5, 0.1, -15))
	for spot: Vector3 in [Vector3(-6.5, 0, -17.5), Vector3(-15, 0, -12), Vector3(-3.5, 0, -15.5), Vector3(7, 0, -16), Vector3(16, 0, -12.5), Vector3(-18, 0, -1.5), Vector3(18, 0, -2.4)]:
		poly.pine(spot + Vector3(0, 0.1, 0), rng.randf_range(2.6, 4.0), Color(0.24, 0.48, 0.46))
		poly.cone(0.7, 0.0, 0.8, spot + Vector3(0, 2.6, 0), SNOW, 7)
	for i in 5: # Eisberge
		var at := Vector3([-22, 23, -21, 24, 1][i], -0.6, [-7, -8, 5, 5, -17.6][i])
		var tall := rng.randf_range(2.0, 4.2)
		poly.rock(Vector3(tall * 0.8, tall, tall * 0.7), at, Color(0.7, 0.88, 0.98), 0.35, 7)
		poly.rock(Vector3(tall * 0.5, tall * 0.75, tall * 0.45), at + Vector3(tall * 0.6, 0, 0.4), Color(0.8, 0.93, 1.0), 0.35, 7)
	# Lagerfeuerkorb und Fischstand
	for x: float in [-7.6, 8.4]:
		var at := Vector3(x, 0.15, -11.0)
		poly.cone(0.5, 0.35, 0.4, at, WOOD.darkened(0.3), 7)
		for i in 3:
			poly.block(Vector3(0.2, 0.55 - 0.1 * i, 0.2), at + Vector3((i - 1) * 0.16, 0.6, 0), Color(2.0, 0.9 + 0.2 * i, 0.2), Vector3(0, i, 0.3 * (i - 1)), true)
	poly.block(Vector3(2.0, 0.8, 0.9), Vector3(16.6, 0.55, -1.4), WOOD)
	for i in 5:
		poly.rock(Vector3(0.12, 0.08, 0.3), Vector3(15.9 + i * 0.35, 1.02, -1.3), Color(0.5, 0.68, 0.82), 0.0, 6)
	add_child(_at(poly, origin))
	var spots: Array[Vector3] = [Vector3(-9.5, 0.15, -9.6), Vector3(-10.9, 0.15, -10.2), Vector3(-6.4, 0.15, -9.9), Vector3(-5.0, 0.15, -11.2), Vector3(-12.6, 0.15, -9.4),
			Vector3(7.0, 0.15, -9.8), Vector3(9.8, 0.15, -9.3), Vector3(11.4, 0.15, -10.0), Vector3(-14.4, 0.15, 1.2), Vector3(-15.6, 0.15, 2.0), Vector3(14.2, 0.15, 0.6), Vector3(15.2, 0.15, 1.6)]
	for i in spots.size():
		var penguin := Node3D.new()
		penguin.position = origin + spots[i]
		var aim := -spots[i]
		penguin.rotation.y = atan2(-aim.x, -aim.z)
		penguin.scale = Vector3.ONE * (0.75 + 0.1 * (i % 4))
		add_child(penguin)
		_penguin(penguin, i)
		_penguins.append([penguin, k, i * 1.3, penguin.position.y])


func _at(poly: LowPoly, origin: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = origin
	poly.commit(root)
	return root


func _igloo(poly: LowPoly, at: Vector3) -> void:
	for ring in 4:
		var r := 1.9 * cos(ring * 0.36)
		poly.cone(r, 1.9 * cos((ring + 1) * 0.36), 0.5, at + Vector3(0, ring * 0.5, 0), SNOW.darkened(0.04 + 0.05 * (ring % 2)), 12, Vector3(0, ring * 0.26, 0))
	poly.cone(0.27, 0.0, 0.1, at + Vector3(0, 2.0, 0), SNOW, 12)
	poly.block(Vector3(1.2, 1.1, 1.0), at + Vector3(0, 0.55, 2.0), SNOW.darkened(0.08))
	poly.block(Vector3(0.8, 0.85, 0.06), at + Vector3(0, 0.42, 2.51), Color(1.5, 0.9, 0.4), Vector3.ZERO, true)


func _penguin(root: Node3D, i: int) -> void:
	var poly := LowPoly.new(70 + i)
	var coat := Color(0.17, 0.19, 0.27)
	poly.rock(Vector3(0.36, 0.55, 0.32), Vector3(0, 0.55, 0), coat, 0.0, 9)
	poly.rock(Vector3(0.27, 0.43, 0.2), Vector3(0, 0.5, -0.16), Color(0.97, 0.97, 1.0), 0.0, 8)
	poly.rock(Vector3(0.25, 0.24, 0.24), Vector3(0, 1.15, 0), coat, 0.0, 8)
	poly.cone(0.08, 0.0, 0.2, Vector3(0, 1.13, -0.2), Color(1.0, 0.62, 0.15), 5, Vector3(-PI / 2.0, 0, 0))
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.07, 0.07, 0.03), Vector3(side * 0.1, 1.22, -0.22), Color.WHITE)
		poly.block(Vector3(0.1, 0.5, 0.2), Vector3(side * 0.38, 0.62, 0), coat.lightened(0.05), Vector3(0, 0, side * 0.35))
		poly.block(Vector3(0.18, 0.06, 0.28), Vector3(side * 0.15, 0.03, -0.1), Color(1.0, 0.62, 0.15))
	if i % 3 != 2: # Schal oder Kochmütze
		poly.cone(0.27, 0.27, 0.1, Vector3(0, 0.93, 0), [Color(0.88, 0.28, 0.25), Color(0.3, 0.65, 0.9)][i % 2], 9)
	else:
		poly.cone(0.17, 0.17, 0.16, Vector3(0, 1.34, 0), CREAM, 9)
		poly.rock(Vector3(0.24, 0.13, 0.24), Vector3(0, 1.56, 0), Color.WHITE, 0.1, 8)
	poly.commit(root)


## Gartenlokal um die feste Küche: Tische mit Gästen, Hecken, Laternen, Lichterketten.
func _garden(origin: Vector3, k: int) -> void:
	var poly := LowPoly.new(81 + k)
	var rng := poly.rng
	const GROUND := -0.5
	poly.block(Vector3(48, 0.06, 26), Vector3(0, GROUND, 0), Color(0.6, 0.5, 0.44))
	for i in 230: # Pflaster
		var at := Vector3(rng.randf_range(-23, 23), GROUND + 0.03, rng.randf_range(-13, 13))
		if absf(at.x) < 7.0 and absf(at.z) < 5.0:
			continue
		poly.cone(rng.randf_range(0.5, 0.9), rng.randf_range(0.5, 0.85), 0.025, at, Color(0.7, 0.58, 0.5).lightened(rng.randf() * 0.14), 6, Vector3(0, rng.randf() * TAU, 0))
	for x in 15: # Hecke zwischen den Lokalen
		poly.rock(Vector3(1.9, 0.9, 0.7), Vector3(-22 + x * 3.15, 0.1, -13), LEAF.darkened(0.12 + rng.randf() * 0.1), 0.2, 8)
	var tables: Array[Vector3] = []
	for x: float in [-17.0, -11.5, -5.5, 0.5, 6.5, 12.5, 18.0]:
		tables.append(Vector3(x, GROUND, -9.7))
	for side: float in [-1.0, 1.0]:
		for z: float in [-5.2, 4.2]:
			tables.append(Vector3(side * 12.4, GROUND, z))
		tables.append(Vector3(side * 17.5, GROUND, -1.0))
	var cloths: Array[Color] = [Color(0.86, 0.28, 0.25), Color(0.96, 0.93, 0.86), Color(0.3, 0.52, 0.66)]
	for i in tables.size():
		var at := tables[i]
		poly.cone(0.12, 0.12, 0.8, at, WOOD.darkened(0.3), 6)
		poly.cone(0.95, 0.9, 0.12, at + Vector3(0, 0.78, 0), cloths[i % 3], 12)
		poly.cone(1.0, 0.95, 0.2, at + Vector3(0, 0.6, 0), cloths[i % 3].darkened(0.12), 12)
		poly.cone(0.07, 0.06, 0.22, at + Vector3(0, 0.9, 0), CREAM, 6)
		poly.block(Vector3(0.06, 0.13, 0.06), at + Vector3(0, 1.18, 0), WARM, Vector3.ZERO, true)
		for s in 3:
			var a := TAU * s / 3.0 + i
			var out := Vector3(cos(a), 0, sin(a))
			poly.cone(0.24, 0.27, 0.03, at + out * 0.55 + Vector3(0, 0.9, 0), Color.WHITE, 9)
			var seat := at + out * 1.45
			poly.block(Vector3(0.6, 0.08, 0.6), seat + Vector3(0, 0.45, 0), WOOD, Vector3(0, -a, 0))
			poly.block(Vector3(0.08, 0.7, 0.6), seat + out * 0.3 + Vector3(0, 0.8, 0), WOOD.darkened(0.1), Vector3(0, -a, 0))
			if rng.randf() < 0.82:
				var person := Transform3D(Basis.looking_at(-out), origin + seat + Vector3(0, 0.05, 0))
				_crowd.add_person(person, [Color(0.9, 0.45, 0.35), Color(0.35, 0.6, 0.85), Color(0.95, 0.78, 0.35), Color(0.5, 0.72, 0.42), Color(0.7, 0.5, 0.8)][rng.randi() % 5], k)
		if i % 3 == 1: # Sonnenschirm
			poly.cone(0.06, 0.06, 2.9, at, CREAM, 6)
			poly.cone(1.75, 0.0, 0.65, at + Vector3(0, 2.5, 0), cloths[(i + 1) % 3], 8)
	var posts: Array[Vector3] = [Vector3(-20, GROUND, -7), Vector3(-9.6, GROUND, -7.3), Vector3(9.6, GROUND, -7.3), Vector3(20, GROUND, -7)]
	for i in posts.size():
		poly.lamp(posts[i], 4.0)
		if i > 0 and i != 2:
			_bulbs(poly, posts[i - 1] + Vector3(0, 3.6, 0), posts[i] + Vector3(0, 3.6, 0), 14, 0.5)
	for i in 10: # Kübelpflanzen an der Küchenwand
		var side := -1.0 if i % 2 else 1.0
		var at := Vector3(side * 8.6, GROUND, -4.6 + (i / 2) * 2.2)
		if side < 0.0 and absf(at.z) < 1.6:
			continue # Sahurs Eingang bleibt frei
		poly.cone(0.3, 0.42, 0.55, at, Color(0.78, 0.42, 0.3), 8)
		poly.bush(at + Vector3(0, 0.5, 0), 0.5, LEAF.lightened(0.05))
	add_child(_at(poly, origin))
