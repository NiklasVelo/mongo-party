extends Node3D
## Kulisse der Karte „Wiese“: ein Minigolfpark mit drei Welten, je Bahn eine. Windmühle: Tulpenfelder am Kanal.
## Looping: Rummelplatz mit Riesenrad, Zelten und Lichterketten. Lava: Vulkaninsel mit Palmen und rauchendem Berg.
## Alles steht außerhalb der Banden (nur Optik, keine Kollision); die Bahnen selbst baut golf_look.gd. Auf dem
## dedizierten Server ohne Wirkung.

const Course := preload("res://minigames/chaos_minigolf/golf_course.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Crowd := preload("res://minigames/shared/crowd.gd")
const WaterShader := preload("res://minigames/flieger/water.gdshader")

const GROUND := -0.4
const RED := Color(0.9, 0.26, 0.28)
const CREAM := Color(0.98, 0.94, 0.84)
const GOLD := Color(1.0, 0.78, 0.28)
const BLUE := Color(0.26, 0.55, 0.88)
const PINK := Color(1.0, 0.55, 0.7)
const WOOD := Color(0.56, 0.37, 0.23)
const LEAF := Color(0.32, 0.62, 0.28)
const ROCK := Color(0.4, 0.33, 0.36)
const LAMP := Color(1.9, 1.35, 0.65)

## Farbe der Banden, der Pfosten und des Rasens je Bahn
const STYLES: Array = [
	{ "wall": Color(0.27, 0.47, 0.78), "rail": Color(0.98, 0.97, 0.93), "post": Color(0.95, 0.35, 0.32), "turf": Color(0.32, 0.62, 0.22) },
	{ "wall": Color(0.84, 0.24, 0.3), "rail": Color(1.0, 0.85, 0.4), "post": Color(0.98, 0.72, 0.2), "turf": Color(0.26, 0.54, 0.3) },
	{ "wall": Color(0.42, 0.32, 0.32), "rail": Color(0.93, 0.6, 0.28), "post": Color(0.75, 0.42, 0.3), "turf": Color(0.42, 0.58, 0.2) },
]

var _wheel: Node3D
var _cabins: Array[Node3D] = []
var _boats: Array[Node3D] = []
var _balloons: Array[Node3D] = []
var _birds: Array[Node3D] = []
var _time := 0.0


func build() -> void:
	if NetworkManager.is_dedicated_server():
		set_process(false)
		return
	_ground()
	_tulips(Course.origin_x(0))
	_fair(Course.origin_x(1))
	_volcano(Course.origin_x(2))
	_paths()
	_far()
	for i in 5:
		_birds.append(_bird())


func _process(delta: float) -> void:
	_time += delta
	if _wheel:
		_wheel.rotation.z = _time * 0.16
		for cabin in _cabins:
			cabin.global_rotation = Vector3.ZERO
	for i in _boats.size():
		var x := fposmod(_time * 0.55 + i * 9.0, 24.0) - 12.0
		_boats[i].position.x = x + Course.origin_x(0)
		_boats[i].rotation.z = 0.05 * sin(_time * 1.3 + i)
	for i in _balloons.size():
		_balloons[i].position.y = 13.0 + i * 3.5 + sin(_time * 0.4 + i * 2.0) * 1.2
		_balloons[i].rotation.y = _time * 0.1 + i
	for i in _birds.size():
		var a := _time * (0.2 + 0.02 * i) + i * 1.3
		_birds[i].position = Vector3(26.0 + cos(a) * (24.0 + i * 3.0), 14.0 + i * 1.3 + sin(_time + i), 30.0 + sin(a) * 18.0)
		_birds[i].rotation = Vector3(0, -a + PI, 0.25)


func _ground() -> void:
	var span := Course.HOLE_COUNT * Course.HOLE_SPACING
	for i in 3:
		var plane := PlaneMesh.new()
		var wide := Course.HOLE_SPACING if i == 1 else Course.HOLE_SPACING + 70.0
		plane.size = Vector2(wide, 170)
		var node := MeshInstance3D.new()
		node.mesh = plane
		node.position = Vector3(Course.origin_x(i) + [-35.0, 0.0, 35.0][i], GROUND, 20.0)
		var color: Color = [Color(0.42, 0.66, 0.3), Color(0.5, 0.68, 0.32), Color(0.86, 0.72, 0.48)][i]
		node.material_override = SurfaceMaterial.make(color, SurfaceMaterial.Kind.GRASS if i < 2 else SurfaceMaterial.Kind.DIRT)
		add_child(node)


## Kieswege zwischen den Bahnen mit Hecken, Bänken und Laternen.
func _paths() -> void:
	var poly := LowPoly.new(50)
	var rng := poly.rng
	for x: float in [-8.5, 13.0, 39.0, 60.5]:
		poly.block(Vector3(2.4, 0.03, 52), Vector3(x, GROUND + 0.015, 14), Color(0.87, 0.78, 0.62))
		for side: float in [-1.3, 1.3]:
			for k in 34:
				poly.rock(Vector3(0.2, 0.14, 0.26), Vector3(x + side, GROUND + 0.05, -11.0 + k * 1.52), Color(0.94, 0.92, 0.88).darkened(rng.randf() * 0.15), 0.2, 6)
		for k in 5:
			poly.lamp(Vector3(x + 1.7, GROUND, -7.0 + k * 10.0), 3.4, Color(0.2, 0.26, 0.3), LAMP)
		for k in 3: # Bank
			var at := Vector3(x - 1.75, GROUND, -2.0 + k * 13.0)
			poly.block(Vector3(0.55, 0.08, 1.7), at + Vector3(0, 0.5, 0), WOOD.lightened(0.15))
			poly.block(Vector3(0.08, 0.5, 1.7), at + Vector3(-0.28, 0.85, 0), WOOD.lightened(0.1))
			for z: float in [-0.65, 0.65]:
				poly.block(Vector3(0.5, 0.5, 0.1), at + Vector3(0, 0.25, z), Color(0.25, 0.28, 0.3))
	poly.block(Vector3(75, 0.03, 3.0), Vector3(26, GROUND + 0.02, -9.0), Color(0.87, 0.78, 0.62))
	# Eingangstor hinter den Abschlägen
	poly.commit(self)


# --- Windmühle: Tulpenland -------------------------------------------------------------------

func _tulips(ox: float) -> void:
	var poly := LowPoly.new(51)
	var rng := poly.rng
	var rows: Array[Color] = [RED, GOLD, PINK, Color(0.65, 0.35, 0.8), CREAM, Color(1.0, 0.5, 0.2)]
	# Beete längs der Bahn und das große Feld dahinter
	for side: float in [-1.0, 1.0]:
		for r in 2:
			var x := ox + side * (4.9 + r * 0.75)
			poly.block(Vector3(0.6, 0.12, 27.0), Vector3(x, GROUND + 0.06, 15), Color(0.4, 0.26, 0.18))
			for k in 46:
				_tulip(poly, Vector3(x + rng.randf_range(-0.12, 0.12), GROUND + 0.1, 2.0 + k * 0.58), rows[(k / 8 + r * 3) % 6], rng.randf_range(0.42, 0.62))
	for r in 12:
		var z := 42.0 + r * 1.7
		poly.block(Vector3(38, 0.1, 1.0), Vector3(ox - 5, GROUND + 0.05, z), Color(0.36, 0.5, 0.24))
		poly.block(Vector3(38, 0.34, 0.72), Vector3(ox - 5, GROUND + 0.42, z), rows[r % 6])
		for k in 44:
			poly.rock(Vector3(0.3, 0.2, 0.3), Vector3(ox - 23.5 + k * 0.86, GROUND + 0.6, z + rng.randf_range(-0.15, 0.15)), rows[r % 6].lightened(rng.randf() * 0.2), 0.15, 5)
	# Kanal quer hinter der Bahn mit Zugbrücke
	for z: float in [34.6, 39.4]:
		poly.block(Vector3(44, 0.5, 0.5), Vector3(ox - 6, GROUND + 0.1, z), Color(0.7, 0.42, 0.34))
	var bridge := Vector3(ox, GROUND, 37.0)
	poly.block(Vector3(2.6, 0.18, 5.6), bridge + Vector3(0, 0.55, 0), WOOD)
	for x: float in [-1.3, 1.3]:
		for z: float in [-2.6, 2.6]:
			poly.block(Vector3(0.22, 3.4, 0.22), bridge + Vector3(x, 1.7, z), CREAM)
		poly.block(Vector3(0.14, 0.14, 5.6), bridge + Vector3(x, 1.3, 0), CREAM)
		poly.block(Vector3(0.18, 0.18, 6.6), bridge + Vector3(x, 3.5, 0), RED)
	poly.block(Vector3(2.9, 0.18, 0.18), bridge + Vector3(0, 3.4, -2.6), RED)
	poly.block(Vector3(2.9, 0.18, 0.18), bridge + Vector3(0, 3.4, 2.6), RED)
	# Giebelhäuser am Ufer
	for i in 7:
		var at := Vector3(ox - 26.0 + i * 3.3, GROUND, 31.0) if i < 5 else Vector3(ox + 7.4 + (i - 5) * 3.3, GROUND, 31.4)
		var paint: Color = [BLUE, CREAM, Color(0.75, 0.32, 0.28), GOLD, Color(0.4, 0.62, 0.5), PINK, Color(0.55, 0.42, 0.7)][i]
		var tall := 3.8 + (i * 7 % 3) * 0.7
		poly.block(Vector3(3.0, tall, 3.2), at + Vector3(0, tall / 2.0, 0), paint)
		for k in 4: # Treppengiebel
			poly.block(Vector3(3.0 - k * 0.72, 0.5, 0.3), at + Vector3(0, tall + 0.25 + k * 0.5, -1.5), paint.lightened(0.1))
		poly.block(Vector3(2.4, 1.6, 2.9), at + Vector3(0, tall + 0.5, 0.1), Color(0.5, 0.28, 0.24))
		for y in 2:
			for x: float in [-0.75, 0.75]:
				poly.block(Vector3(0.75, 0.95, 0.08), at + Vector3(x, 1.2 + y * 1.6, -1.62), CREAM)
				poly.block(Vector3(0.58, 0.78, 0.1), at + Vector3(x, 1.2 + y * 1.6, -1.63), LAMP.darkened(0.2) if (i + y) % 2 else Color(0.3, 0.42, 0.52), Vector3.ZERO, (i + y) % 2 == 1)
	# Riesige Holzschuhe und Käseräder als Deko am Rand
	for spot: Array in [[Vector3(ox - 6.6, GROUND, -3.4), 0.5], [Vector3(ox + 6.8, GROUND, -3.0), -0.6]]:
		var base := Transform3D(Basis(Vector3.UP, spot[1]), spot[0])
		for s: float in [-0.42, 0.42]:
			poly.rock(Vector3(0.36, 0.32, 0.75), base * Vector3(s, 0.32, 0), GOLD, 0.0, 9)
			poly.rock(Vector3(0.22, 0.3, 0.26), base * Vector3(s, 0.5, 0.66), GOLD, 0.0, 7)
			poly.rock(Vector3(0.24, 0.12, 0.36), base * Vector3(s, 0.58, -0.25), Color(0.5, 0.3, 0.15), 0.0, 8)
			poly.block(Vector3(0.16, 0.05, 0.16), base * Vector3(s, 0.62, 0.32), RED, Vector3(0, PI / 4.0, 0))
	for i in 3:
		poly.cone(0.75, 0.75, 0.42, Vector3(ox + 7.0, GROUND + i * 0.43, 7.0), [GOLD, RED, GOLD][i], 16)
	for i in 9:
		poly.tree(Vector3(ox - 14.0 - (i % 3) * 4.0, GROUND, -6.0 + i * 4.6), rng.randf_range(4.2, 6.2), LEAF.lightened(rng.randf() * 0.12))
	poly.commit(self)
	var water := PlaneMesh.new()
	water.size = Vector2(44, 4.4)
	water.subdivide_width = 40
	water.subdivide_depth = 6
	var material := ShaderMaterial.new()
	material.shader = WaterShader
	material.set_shader_parameter(&"wave_height", 0.06)
	material.set_shader_parameter(&"wave_scale", 5.0)
	var canal := MeshInstance3D.new()
	canal.mesh = water
	canal.material_override = material
	canal.position = Vector3(ox - 6, GROUND + 0.14, 37.0)
	canal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(canal)
	for i in 2:
		var boat := Node3D.new()
		boat.position = Vector3(ox, GROUND + 0.3, 36.2 + i * 1.6)
		add_child(boat)
		var hull := LowPoly.new(1)
		hull.rock(Vector3(1.2, 0.36, 0.5), Vector3.ZERO, [RED, BLUE][i], 0.0, 10)
		hull.block(Vector3(0.9, 0.3, 0.6), Vector3(-0.2, 0.35, 0), CREAM)
		hull.block(Vector3(0.06, 1.0, 0.06), Vector3(0.6, 0.7, 0), WOOD)
		hull.block(Vector3(0.45, 0.28, 0.03), Vector3(0.38, 1.05, 0), GOLD)
		hull.commit(boat)
		_boats.append(boat)


func _tulip(poly: LowPoly, at: Vector3, color: Color, tall: float) -> void:
	poly.block(Vector3(0.035, tall, 0.035), at + Vector3(0, tall / 2.0, 0), LEAF)
	poly.block(Vector3(0.03, tall * 0.6, 0.1), at + Vector3(0.05, tall * 0.3, 0), LEAF.lightened(0.1), Vector3(0, 0, -0.3))
	poly.cone(0.06, 0.11, 0.15, at + Vector3(0, tall, 0), color, 6)
	poly.cone(0.11, 0.05, 0.09, at + Vector3(0, tall + 0.15, 0), color.lightened(0.1), 6)


# --- Looping: Rummelplatz --------------------------------------------------------------------

func _fair(ox: float) -> void:
	var poly := LowPoly.new(52)
	# Lichterketten an Masten beidseits der Bahn
	for side: float in [-1.0, 1.0]:
		var last := Vector3.ZERO
		for k in 8:
			var foot := Vector3(ox + side * 4.9, GROUND, 0.5 + k * 4.8)
			for r in 6:
				poly.cone(0.09, 0.09, 0.72, foot + Vector3(0, r * 0.72, 0), RED if r % 2 else CREAM, 8)
			poly.rock(Vector3.ONE * 0.17, foot + Vector3(0, 4.4, 0), GOLD, 0.0, 8)
			var top := foot + Vector3(0, 4.25, 0)
			if k > 0:
				for s in 9:
					var t := (s + 0.5) / 9.0
					var p := last.lerp(top, t) - Vector3.UP * sin(t * PI) * 0.8
					poly.rock(Vector3.ONE * 0.09, p, CREAM, 0.0, 5)
					poly.block(Vector3.ONE * 0.12, p - Vector3.UP * 0.1, [LAMP, Color(1.8, 0.6, 0.9), Color(0.5, 1.2, 1.9)][s % 3], Vector3(0.6, 0.6, 0), true)
			last = top
	# Zelte und Buden
	_tent(poly, Vector3(ox - 7.4, GROUND, 41.0), 3.6, RED)
	_tent(poly, Vector3(ox + 9.4, GROUND, 44.0), 4.4, BLUE)
	_tent(poly, Vector3(ox - 9.2, GROUND, 5.0), 2.0, GOLD)
	_tent(poly, Vector3(ox + 9.2, GROUND, 21.0), 2.0, Color(0.55, 0.4, 0.8))
	for i in 4:
		var side := -1.0 if i % 2 else 1.0
		_booth(poly, Vector3(ox + side * 8.6, GROUND, 9.0 + (i / 2) * 18.0 + (3.0 if side < 0 else 0.0)), side, [PINK, GOLD, BLUE, RED][i], i)
	# Achterbahn im Hintergrund: Auf und Ab auf Stützen
	var before := Vector3.ZERO
	for k in 49:
		var t := k / 48.0
		var p := Vector3(ox - 17.0 + t * 34.0, 4.6 + 3.6 * sin(t * 15.0) * (0.5 + 0.5 * t) + 1.4 * sin(t * 6.0), 55.0 + 2.0 * sin(t * 7.0))
		if k > 0:
			var span := p - before
			var basis := Basis.looking_at(span.normalized(), Vector3.UP)
			for r: float in [-0.5, 0.5]:
				poly.box(Vector3(0.13, 0.13, span.length() + 0.05), Transform3D(basis, (before + p) / 2.0 + basis.x * r), RED)
			poly.box(Vector3(1.2, 0.07, 0.12), Transform3D(basis, p), CREAM)
			if k % 3 == 0:
				poly.block(Vector3(0.16, p.y - GROUND, 0.16), Vector3(p.x, (p.y + GROUND) / 2.0, p.z), CREAM)
		before = p
	poly.commit(self)
	_ferris(Vector3(ox + 1.0, GROUND, 49.0))
	var crowd := Crowd.new()
	add_child(crowd)
	for side: float in [-1.0, 1.0]:
		crowd.add_rows(Vector3(ox + side * 6.4, GROUND, 14.0 if side < 0 else 28.0), Vector3(ox + side * 6.4, GROUND, 28.0 if side < 0 else 14.0), 1, Vector3(side * 0.9, 0, 0), Color.TRANSPARENT, 0.45)
	crowd.set_mood(0.35)
	for i in 2:
		_balloons.append(_hot_air(Vector3(ox + [-16.0, 19.0][i], 14.0, 64.0 + i * 8.0), [RED, BLUE][i]))


func _tent(poly: LowPoly, at: Vector3, radius: float, color: Color) -> void:
	const SIDES := 16
	for i in SIDES:
		var a := TAU * i / SIDES
		var b := TAU * (i + 1) / SIDES
		var tone := color if i % 2 else CREAM
		var p := at + Vector3(cos(a), 0, sin(a)) * radius
		var q := at + Vector3(cos(b), 0, sin(b)) * radius
		var up := Vector3.UP * radius * 0.85
		poly.quad(p, q, q + up, p + up, tone)
		var pr := at + Vector3(cos(a), 0, sin(a)) * radius * 1.12 + up
		var qr := at + Vector3(cos(b), 0, sin(b)) * radius * 1.12 + up
		poly.tri(pr, qr, at + Vector3.UP * radius * 1.8, tone)
		poly.tri(qr, pr, at + Vector3.UP * radius * 1.8, tone)
	poly.block(Vector3(radius * 0.6, radius * 0.7, 0.1), at + Vector3(0, radius * 0.35, -radius * 0.99), Color(0.2, 0.12, 0.16))
	poly.block(Vector3(0.08, 1.1, 0.08), at + Vector3.UP * (radius * 1.8 + 0.4), WOOD)
	poly.block(Vector3(0.7, 0.4, 0.04), at + Vector3(0.38, radius * 1.8 + 0.75, 0), GOLD)


## Bude mit gestreifter Markise; side = -1 links, 1 rechts der Bahn, die Theke zeigt zur Bahn.
func _booth(poly: LowPoly, at: Vector3, side: float, color: Color, kind: int) -> void:
	var out := -side
	poly.block(Vector3(1.8, 2.6, 3.0), at + Vector3(side * 0.9, 1.3, 0), color.darkened(0.12))
	poly.block(Vector3(0.1, 1.1, 2.4), at + Vector3(-side * 0.02, 1.75, 0), LAMP.darkened(0.25), Vector3.ZERO, true)
	poly.block(Vector3(0.7, 0.12, 3.0), at + Vector3(out * 0.25, 1.12, 0), CREAM)
	for k in 8:
		poly.block(Vector3(1.5, 0.08, 0.38), at + Vector3(out * 0.5, 2.6, -1.33 + k * 0.38), color if k % 2 else CREAM, Vector3(0, 0, side * 0.35))
	match kind:
		0: # Zuckerwatte
			for k in 3:
				var spot := at + Vector3(out * 0.3, 1.25, -0.8 + k * 0.8)
				poly.block(Vector3(0.05, 0.5, 0.05), spot + Vector3(0, 0.1, 0), CREAM)
				poly.rock(Vector3(0.3, 0.32, 0.3), spot + Vector3(0, 0.55, 0), [PINK, Color(0.6, 0.85, 1.0), PINK][k], 0.12, 8)
		1: # Popcorn
			poly.cone(0.35, 0.5, 0.8, at + Vector3(side * 0.6, 2.7, 0), RED, 8)
			for k in 12:
				poly.rock(Vector3.ONE * 0.17, at + Vector3(side * 0.6 + cos(k * 2.4) * 0.32, 3.55 + 0.08 * (k % 3), sin(k * 2.4) * 0.32), CREAM, 0.2, 5)
		2: # Luftballons
			for k in 9:
				var top := at + Vector3(side * 0.6 + cos(k * 2.1) * 0.6, 4.2 + 0.3 * (k % 3), sin(k * 2.1) * 0.7)
				poly.rock(Vector3(0.26, 0.33, 0.26), top, [RED, GOLD, BLUE, PINK][k % 4], 0.0, 8)
				poly.block(Vector3(0.02, 1.4, 0.02), top - Vector3(0, 0.95, 0), CREAM)
		_: # Eis
			poly.cone(0.1, 0.42, 1.0, at + Vector3(side * 0.6, 2.7, 0), Color(0.85, 0.6, 0.32), 9)
			for k in 3:
				poly.rock(Vector3.ONE * 0.4, at + Vector3(side * 0.6 + [-0.22, 0.22, 0.0][k], 3.85 + (0.4 if k == 2 else 0.0), 0), [PINK, CREAM, Color(0.6, 0.4, 0.28)][k], 0.05, 9)


func _ferris(at: Vector3) -> void:
	const R := 6.6
	var frame := LowPoly.new(53)
	for z: float in [-0.9, 0.9]:
		for side: float in [-1.0, 1.0]:
			var foot := at + Vector3(side * 3.4, 0, z * 1.5)
			var top := at + Vector3(0, R + 1.6, z)
			var span := top - foot
			frame.box(Vector3(0.26, 0.26, span.length()), Transform3D(Basis.looking_at(span.normalized(), Vector3.BACK), (foot + top) / 2.0), CREAM)
	frame.block(Vector3(8.0, 0.4, 3.6), at + Vector3(0, 0.2, 0), WOOD)
	frame.commit(self)
	_wheel = Node3D.new()
	_wheel.position = at + Vector3(0, R + 1.6, 0)
	add_child(_wheel)
	var poly := LowPoly.new(54)
	for z: float in [-0.6, 0.6]:
		for k in 32:
			var a := TAU * k / 32.0
			poly.block(Vector3(1.32, 0.15, 0.12), Vector3(cos(a), sin(a), 0) * R + Vector3(0, 0, z), RED if k % 2 else GOLD, Vector3(0, 0, a + PI / 2.0))
			if k % 2 == 0:
				poly.block(Vector3.ONE * 0.2, Vector3(cos(a), sin(a), 0) * (R + 0.18) + Vector3(0, 0, z * 1.15), LAMP, Vector3(0, 0, a), true)
		for k in 6:
			poly.block(Vector3(R * 2.0, 0.1, 0.08), Vector3(0, 0, z), CREAM, Vector3(0, 0, PI * k / 6.0))
	poly.cone(0.6, 0.6, 1.7, Vector3(0, 0, -0.85), GOLD, 14, Vector3(PI / 2.0, 0, 0))
	poly.commit(_wheel)
	var car := LowPoly.new(55)
	car.cone(0.42, 0.66, 0.65, Vector3(0, -1.35, 0), Color.WHITE, 10)
	car.block(Vector3(0.06, 0.95, 0.06), Vector3(0, -0.4, 0), CREAM)
	car.cone(0.82, 0.05, 0.45, Vector3(0, -0.2, 0), CREAM, 10)
	var mesh := car.commit(_wheel)
	for k in 12:
		var a := TAU * k / 12.0
		var cabin := Node3D.new()
		cabin.position = Vector3(cos(a), sin(a), 0) * R
		_wheel.add_child(cabin)
		var node := MeshInstance3D.new()
		node.mesh = mesh.mesh
		cabin.add_child(node)
		var paint := LowPoly.new(1)
		paint.cone(0.68, 0.7, 0.14, Vector3(0, -0.78, 0), [RED, GOLD, BLUE, PINK][k % 4], 10)
		paint.cone(0.84, 0.06, 0.46, Vector3(0, -0.19, 0), [RED, GOLD, BLUE, PINK][k % 4], 10)
		paint.commit(cabin)
		_cabins.append(cabin)
	mesh.queue_free()


func _hot_air(at: Vector3, color: Color) -> Node3D:
	var root := Node3D.new()
	root.position = at
	add_child(root)
	var poly := LowPoly.new(56)
	for k in 12:
		var tone := color if k % 2 else CREAM
		for r in 7:
			var corners: Array = []
			for pair: Array in [[r, k], [r, k + 1], [r + 1, k + 1], [r + 1, k]]:
				var v: float = PI * pair[0] / 7.6
				var u: float = TAU * pair[1] / 12.0
				var pinch := 1.0 - 0.35 * maxf(0.0, float(pair[0]) - 4.0) / 3.0
				corners.append(Vector3(sin(v) * cos(u) * 3.0 * pinch, cos(v) * 3.4, sin(v) * sin(u) * 3.0 * pinch))
			poly.quad(corners[0], corners[1], corners[2], corners[3], tone)
	poly.block(Vector3(1.1, 0.9, 1.1), Vector3(0, -5.0, 0), WOOD)
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			poly.block(Vector3(0.05, 1.7, 0.05), Vector3(x, -3.9, z), WOOD.darkened(0.3))
	poly.commit(root, false)
	return root


# --- Lava: Vulkaninsel -----------------------------------------------------------------------

func _volcano(ox: float) -> void:
	var poly := LowPoly.new(57)
	var rng := poly.rng
	var at := Vector3(ox + 2.0, GROUND, 60.0)
	# Berg aus Stufen mit glühenden Rinnen
	var radii := [19.0, 15.0, 11.5, 8.4, 6.0, 4.6]
	for k in 5:
		poly.cone(radii[k], radii[k + 1], 3.4, at + Vector3(0, k * 3.4, 0), ROCK.lightened(0.05 * (k % 2)), 13, Vector3(0, k * 0.2, 0))
	for k in 9:
		var a := -PI / 2.0 + (k - 4) * 0.3 + rng.randf_range(-0.08, 0.08)
		var last := at + Vector3(cos(a) * 4.7, 17.1, sin(a) * 4.7)
		for s in 1 + k % 4:
			var next := at + Vector3(cos(a) * (radii[4 - s] + 0.2), 17.0 - (s + 1) * 3.4, sin(a) * (radii[4 - s] + 0.2))
			var span := next - last
			poly.box(Vector3(0.7 - s * 0.1, 0.3, span.length() + 0.3), Transform3D(Basis.looking_at(span.normalized(), Vector3.UP), (last + next) / 2.0), Color(2.0, 0.75, 0.18), true)
			last = next
	poly.cone(4.2, 4.2, 0.3, at + Vector3(0, 16.9, 0), Color(1.0, 0.45, 0.12), 13)
	# Palmen, Farne, Felsen, Steinköpfe am Bahnrand
	for i in 16:
		var side := -1.0 if i % 2 else 1.0
		var spot := Vector3(ox + side * rng.randf_range(6.4, 9.6), GROUND, -5.0 + i * 2.5)
		if side < 0.0 and spot.x > ox - 7.0:
			spot.x -= 0.8
		_palm(poly, spot, rng.randf_range(3.2, 5.2), rng.randf() * TAU)
	for i in 44:
		var side := -1.0 if i % 2 else 1.0
		var spot := Vector3(ox + side * rng.randf_range(5.2, 6.4), GROUND, rng.randf_range(-3.0, 34.0))
		if i % 3 == 0:
			poly.rock(Vector3(0.5, 0.4, 0.45) * rng.randf_range(0.6, 1.4), spot + Vector3(0, 0.15, 0), ROCK, 0.3, 7)
		else:
			for k in 7:
				var a := TAU * k / 7.0
				poly.block(Vector3(0.7, 0.04, 0.15), spot + Vector3(cos(a) * 0.3, 0.26, sin(a) * 0.3), LEAF.lightened(rng.randf() * 0.15), Vector3(0, -a, 0.6))
	for i in 4:
		_idol(poly, Vector3(ox + (-7.2 if i % 2 else 7.2), GROUND, 6.0 + i * 7.5), -1.0 if i % 2 else 1.0, i)
	# Knochen eines Urtiers am Weg
	var bones := Vector3(ox + 11.5, GROUND, 16.0)
	for k in 7:
		var tall := 1.6 - absf(k - 3.0) * 0.25
		for s: float in [-1.0, 1.0]:
			poly.block(Vector3(0.12, tall, 0.12), bones + Vector3(s * 0.7, tall / 2.0, k * 0.65), CREAM, Vector3(0, 0, s * 0.35))
		poly.rock(Vector3(0.2, 0.18, 0.25), bones + Vector3(0, tall + 0.05, k * 0.65), CREAM, 0.05, 7)
	poly.rock(Vector3(0.6, 0.5, 0.85), bones + Vector3(0, 0.6, -1.3), CREAM, 0.05, 9)
	for s: float in [-0.28, 0.28]:
		poly.rock(Vector3(0.14, 0.15, 0.1), bones + Vector3(s, 0.75, -1.98), Color(0.15, 0.1, 0.12), 0.0, 7)
	poly.commit(self)
	# Rauchsäule
	var smoke := CPUParticles3D.new()
	smoke.amount = 18
	smoke.lifetime = 7.0
	smoke.preprocess = 6.0
	smoke.direction = Vector3.UP
	smoke.spread = 9.0
	smoke.gravity = Vector3(0.35, 0.1, 0)
	smoke.initial_velocity_min = 1.8
	smoke.initial_velocity_max = 2.8
	smoke.scale_amount_min = 1.4
	smoke.scale_amount_max = 3.0
	var puff := SphereMesh.new()
	puff.radius = 0.9
	puff.height = 1.6
	puff.radial_segments = 8
	puff.rings = 4
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.55, 0.48, 0.52)
	puff.material = material
	smoke.mesh = puff
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.35))
	curve.add_point(Vector2(0.5, 1))
	curve.add_point(Vector2(1, 0))
	smoke.scale_amount_curve = curve
	smoke.position = at + Vector3(0, 17.6, 0)
	add_child(smoke)


func _palm(poly: LowPoly, foot: Vector3, height: float, turn: float) -> void:
	var lean := Vector3(cos(turn), 0, sin(turn)) * 0.24
	var at := foot
	for i in 6:
		poly.cone(0.2 - i * 0.02, 0.15 - i * 0.015, height / 6.0 + 0.05, at, Color(0.62, 0.44, 0.27).darkened(0.12 * (i % 2)), 6)
		at += Vector3.UP * height / 6.0 + lean * (0.4 + i * 0.2) * 0.6
	for i in 8:
		var a := TAU * i / 8.0 + turn
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x) * 0.32
		var middle := at + out * 0.9 + Vector3.UP * 0.35
		var tip := at + out * 1.9 - Vector3.UP * 0.5
		var green := LEAF.lightened(0.12 * (i % 2))
		for flip: float in [1.0, -1.0]:
			poly.tri(at, middle - side * flip, middle + side * flip, green)
			poly.tri(middle - side * flip, tip, middle + side * flip, green.darkened(0.12))
	for i in 3:
		poly.rock(Vector3.ONE * 0.16, at + Vector3(cos(i * 2.1) * 0.2, -0.12, sin(i * 2.1) * 0.2), Color(0.45, 0.28, 0.16), 0.0, 6)


## Lustige Steinfigur mit Glühaugen, schaut zur Bahn.
func _idol(poly: LowPoly, at: Vector3, side: float, pick: int) -> void:
	var stone := ROCK.lightened(0.22)
	var out := -side
	poly.block(Vector3(1.1, 0.4, 1.3), at + Vector3(0, 0.2, 0), stone.darkened(0.2))
	poly.block(Vector3(0.9, 1.9, 1.05), at + Vector3(0, 1.3, 0), stone)
	poly.block(Vector3(1.05, 0.3, 1.2), at + Vector3(0, 2.35, 0), [RED, GOLD, BLUE, PINK][pick].darkened(0.15))
	for z: float in [-0.27, 0.27]:
		poly.block(Vector3(0.08, 0.28, 0.28), at + Vector3(out * 0.45, 1.75, z), CREAM)
		poly.block(Vector3(0.1, 0.16, 0.16), at + Vector3(out * 0.47, 1.75, z), Color(2.0, 0.8, 0.25), Vector3.ZERO, true)
		poly.block(Vector3(0.3, 0.5, 0.18), at + Vector3(0, 1.7, z * 2.3), stone.darkened(0.1))
	poly.block(Vector3(0.14, 0.45, 0.2), at + Vector3(out * 0.5, 1.42, 0), stone.lightened(0.1))
	poly.block(Vector3(0.08, 0.26, 0.7), at + Vector3(out * 0.45, 0.95, 0), Color(0.2, 0.13, 0.14))
	for k in 4:
		poly.block(Vector3(0.1, 0.13, 0.12), at + Vector3(out * 0.46, 1.0 if k % 2 else 0.9, -0.25 + k * 0.17), CREAM)


# --- Ferne -----------------------------------------------------------------------------------

func _far() -> void:
	var poly := LowPoly.new(58)
	var rng := poly.rng
	for i in 14:
		var x := -70.0 + i * 15.0
		poly.rock(Vector3(rng.randf_range(14, 24), rng.randf_range(6, 14), 14), Vector3(x, -3.0, 100.0 + rng.randf_range(-8, 14)), Color(0.45, 0.64, 0.42).lerp(Color(0.68, 0.8, 0.86), rng.randf_range(0.25, 0.6)), 0.12, 9)
	for i in 60:
		var x := rng.randf_range(-60, 112)
		var z := rng.randf_range(66, 88) if i % 3 else rng.randf_range(-34, -14)
		if x > 38.0 and z > 40.0:
			continue
		if i % 2:
			poly.tree(Vector3(x, GROUND, z), rng.randf_range(4.5, 8.0), LEAF.lightened(rng.randf() * 0.1))
		else:
			poly.pine(Vector3(x, GROUND, z), rng.randf_range(5.0, 8.5))
	poly.commit(self, false)


func _bird() -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var poly := LowPoly.new(1)
	poly.rock(Vector3(0.14, 0.12, 0.4), Vector3.ZERO, Color.WHITE, 0.0, 6)
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.7, 0.03, 0.26), Vector3(side * 0.4, 0.06, 0), Color(0.92, 0.94, 1.0), Vector3(0, 0, side * 0.3))
	poly.commit(root, false)
	return root
