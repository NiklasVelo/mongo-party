extends Node3D
## Kulisse von Stichfest: ein Schiff ankert in einer Tropenlagune. Bug bei -z; stichfest.gd dreht die ganze Kulisse
## so, dass der Bug vom eigenen Platz wegzeigt. Jeder sieht darum dasselbe Bild, und nie steht der Mast in der Kamera.
## Dazu der Tisch mit Windrose, Münzen für gewonnene Stiche und ein Leuchtbogen vor dem, der dran ist.
## Nur Optik, auf dem dedizierten Server ohne Wirkung.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const LagoonShader := preload("res://minigames/stichfest/lagune.gdshader")
const TableShader := preload("res://minigames/stichfest/kartentisch.gdshader")

const WOOD := Color(0.62, 0.4, 0.22)
const DARK := Color(0.34, 0.18, 0.1)
const PAINT := Color(0.72, 0.17, 0.2)
const CREAM := Color(0.95, 0.88, 0.72)
const GOLD := Color(1.0, 0.76, 0.24)
const SAND := Color(0.96, 0.84, 0.58)
const WATER_Y := -1.7
const HALF_WIDTH := 5.9
## Inseln: x, z, Radius am Wasser (auch für den Schaum im Shader)
const ISLANDS: Array[Vector3] = [Vector3(-13.5, -13.0, 3.6), Vector3(14.5, -15.0, 4.2), Vector3(-6.5, -27.0, 3.4),
		Vector3(9.5, -31.0, 4.4), Vector3(-26.0, -24.0, 5.0)]
const MAX_COINS := 10

var _fx: Fx
var _table := ShaderMaterial.new()
var _coins: Dictionary = {} # Spieler -> Array der Münzen
var _gulls: Array[Node3D] = []
var _dolphins: Array[Node3D] = []
var _crab: Node3D
var _time := 0.0


func build(game: Node, table_radius: float, table_top: float) -> void:
	if NetworkManager.is_dedicated_server():
		set_process(false)
		return
	_fx = Fx.of(game)
	_lagoon()
	_hull()
	_rigging()
	_props()
	_table_node(table_radius, table_top)
	for i in 3:
		_gulls.append(_gull())
	for i in 2:
		_dolphins.append(_dolphin())
	_crab = _make_crab()


## Halbe Breite des Decks an der Stelle z (wie hull_half im Shader).
static func half_width(z: float) -> float:
	var t := clampf((-2.0 - z) / 11.0, 0.0, 1.0)
	return HALF_WIDTH * sqrt(maxf(0.0, 1.0 - pow(t, 1.7)))


## Münzen für gewonnene Stiche, am Tischrand vor dem Platz (dir in Weltrichtung).
func add_seat(id: int, dir: Vector3, table_top: float) -> void:
	if _fx == null:
		return
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.105
	mesh.bottom_radius = 0.105
	mesh.height = 0.045
	mesh.radial_segments = 12
	var gold := StandardMaterial3D.new()
	gold.albedo_color = GOLD
	gold.metallic = 0.35
	gold.roughness = 0.35
	mesh.material = gold
	var list: Array = []
	for i in MAX_COINS:
		var coin := MeshInstance3D.new()
		coin.mesh = mesh
		var side := dir.cross(Vector3.UP) * (0.012 * sin(i * 2.3))
		get_parent().add_child(coin)
		coin.position = dir * 1.76 + side + Vector3.UP * (table_top + 0.025 + i * 0.047)
		coin.visible = false
		list.append(coin)
	_coins[id] = list


func set_tricks(id: int, count: int) -> void:
	for i in _coins.get(id, []).size():
		(_coins[id][i] as Node3D).visible = i < count


## Leuchtbogen vor dem Spieler, der dran ist (dir in Weltrichtung, NULL-Vektor = keiner).
func set_turn(dir: Vector3, seats: int) -> void:
	_table.set_shader_parameter(&"turn_on", 0.0 if dir == Vector3.ZERO else 1.0)
	_table.set_shader_parameter(&"width", minf(0.42, PI / maxi(1, seats) * 0.85))
	if dir != Vector3.ZERO:
		var local := dir.rotated(Vector3.UP, -rotation.y)
		_table.set_shader_parameter(&"turn", Vector2(local.x, local.z))


func celebrate(at: Vector3) -> void:
	if _fx:
		_fx.confetti(at + Vector3.UP * 1.6, [GOLD, GOLD.lightened(0.4), Color(1.0, 0.6, 0.2)], 26, 0.7)


func _process(delta: float) -> void:
	_time += delta
	for i in _gulls.size():
		var a := _time * (0.22 + 0.03 * i) + i * 2.1
		var gull := _gulls[i]
		gull.position = Vector3(cos(a) * (11.0 + i * 1.5), 1.2 + i * 0.5 + sin(_time * 0.6 + i) * 0.4, -13.0 + sin(a) * 6.5)
		gull.rotation = Vector3(0, -a + PI, 0.25)
		var flap := sin(_time * 7.0 + i * 1.7) * 0.45 * (0.35 + 0.65 * maxf(0.0, sin(_time * 0.8 + i * 2.0)))
		(gull.get_child(1) as Node3D).rotation.z = flap
		(gull.get_child(2) as Node3D).rotation.z = -flap
	for i in _dolphins.size():
		# Alle neun Sekunden ein Sprung, der zweite kurz nach dem ersten
		var k := (fposmod(_time - 2.0 - i * 0.45, 9.0)) / 1.5
		var dolphin := _dolphins[i]
		dolphin.visible = k < 1.0
		var side := -1.0 if int((_time - 2.0 - i * 0.45) / 9.0) % 2 == 0 else 1.0
		dolphin.position = Vector3(side * (9.5 + i * 1.2), WATER_Y - 0.7 + sin(k * PI) * 2.2, -4.0 - k * 5.0 - i * 0.8)
		dolphin.rotation.x = cos(k * PI) * 0.95
	if _crab:
		var walk := sin(_time * 0.35)
		_crab.position = Vector3(2.6 * walk, 0.0, -5.2 + 0.25 * sin(_time * 0.9))
		_crab.rotation.z = sin(_time * 16.0) * 0.07 * absf(cos(_time * 0.35))


func _lagoon() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(170, 170)
	var material := ShaderMaterial.new()
	material.shader = LagoonShader
	material.set_shader_parameter(&"islands", PackedVector3Array(ISLANDS))
	var sea := MeshInstance3D.new()
	sea.mesh = plane
	sea.material_override = material
	sea.position.y = WATER_Y
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)
	var poly := LowPoly.new(31)
	var rng := poly.rng
	for n in ISLANDS.size():
		var spot := ISLANDS[n]
		var at := Vector3(spot.x, WATER_Y, spot.y)
		poly.rock(Vector3(spot.z * 1.05, 0.9, spot.z * 1.05), at, SAND, 0.12, 12)
		poly.rock(Vector3(spot.z * 0.62, 1.5, spot.z * 0.6), at + Vector3(0.2, 0.15, -0.2), Color(0.42, 0.68, 0.3), 0.2, 9)
		for i in 4:
			var a := rng.randf() * TAU
			poly.rock(Vector3.ONE * rng.randf_range(0.25, 0.6), at + Vector3(cos(a), 0.2, sin(a)) * spot.z * 0.98, Color(0.6, 0.58, 0.6))
		for i in 3:
			var a := i * 2.1 + n
			_palm(poly, at + Vector3(cos(a) * spot.z * 0.42, 1.1, sin(a) * spot.z * 0.42), rng.randf_range(2.6, 3.8), a)
		for i in 3:
			var a := rng.randf() * TAU
			poly.bush(at + Vector3(cos(a) * spot.z * 0.55, 0.95, sin(a) * spot.z * 0.55), 0.55, Color(0.3, 0.6, 0.3))
	# Zwei Hütten auf Stelzen mit Steg
	for hut: Vector3 in [Vector3(-9.6, 0, -14.6), Vector3(10.0, 0, -17.0)]:
		var face := signf(hut.x)
		for x: float in [-0.8, 0.8]:
			for z: float in [-0.8, 0.8]:
				poly.cone(0.09, 0.09, 1.5, Vector3(hut.x + x, WATER_Y - 0.4, hut.z + z), DARK, 5)
		poly.block(Vector3(2.3, 0.14, 2.3), Vector3(hut.x, WATER_Y + 1.05, hut.z), WOOD)
		poly.block(Vector3(1.6, 1.1, 1.6), Vector3(hut.x, WATER_Y + 1.65, hut.z), CREAM.darkened(0.12))
		poly.block(Vector3(0.5, 0.75, 0.05), Vector3(hut.x, WATER_Y + 1.5, hut.z + 0.81), DARK)
		poly.cone(1.7, 0.1, 1.2, Vector3(hut.x, WATER_Y + 2.1, hut.z), Color(0.86, 0.66, 0.34), 6)
		for i in 5:
			poly.block(Vector3(0.45, 0.08, 0.8), Vector3(hut.x + face * (1.4 + i * 0.52), WATER_Y + 0.98 - i * 0.05, hut.z), WOOD.lightened(0.1 * (i % 2)))
	poly.commit(self)


func _palm(poly: LowPoly, foot: Vector3, height: float, turn: float) -> void:
	var lean := Vector3(cos(turn), 0, sin(turn)) * 0.28
	var at := foot
	for i in 5:
		poly.cone(0.17 - i * 0.02, 0.13 - i * 0.015, height / 5.0 + 0.05, at, Color(0.62, 0.44, 0.27).darkened(0.12 * (i % 2)), 6)
		at += Vector3.UP * height / 5.0 + lean * (0.4 + i * 0.25) * 0.6
	for i in 8:
		var a := TAU * i / 8.0 + turn
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x) * 0.3
		var middle := at + out * 0.85 + Vector3.UP * 0.32
		var tip := at + out * 1.75 - Vector3.UP * 0.45
		var green := Color(0.24, 0.62, 0.28).lightened(0.12 * (i % 2))
		# beide Seiten, von unten sieht man sie nie
		poly.tri(at, middle - side, middle + side, green)
		poly.tri(at, middle + side, middle - side, green)
		poly.tri(middle - side, tip, middle + side, green.darkened(0.12))
		poly.tri(middle + side, tip, middle - side, green.darkened(0.12))
	for i in 3:
		poly.rock(Vector3.ONE * 0.14, at + Vector3(cos(i * 2.1), -0.6, sin(i * 2.1)) * 0.2, DARK, 0.0, 6)


func _hull() -> void:
	var poly := LowPoly.new(32)
	var rng := poly.rng
	# Planken entlang des Schiffs, in Stücken mit Fugen
	var count := 26
	var wide := HALF_WIDTH * 2.0 / count
	for i in count:
		var x := -HALF_WIDTH + (i + 0.5) * wide
		var reach := minf(1.0, (absf(x) + wide * 0.5) / HALF_WIDTH)
		var front := -2.0 - 11.0 * pow(1.0 - reach * reach, 1.0 / 1.7)
		var z := 6.5
		var tone := rng.randf() * 0.12
		while z > front + 0.05:
			var long := minf(rng.randf_range(2.2, 4.4), z - front)
			poly.block(Vector3(wide - 0.03, 0.1, long - 0.03), Vector3(x, -0.05, z - long / 2.0), WOOD.darkened(tone + rng.randf() * 0.12))
			for end: float in [z - 0.14, z - long + 0.14]: # Nägel
				poly.block(Vector3(0.05, 0.012, 0.05), Vector3(x, 0.004, end), DARK)
			z -= long
	# Umriss: Bordwand, Farbstreifen, Handlauf
	var marks: Array[float] = [6.5, 4.4, 2.3, 0.2, -2.0, -4.0, -6.0, -8.0, -9.8, -11.3, -12.3, -12.85, -13.0]
	for side: float in [-1.0, 1.0]:
		for i in marks.size() - 1:
			var a := Vector3(side * half_width(marks[i]), 0, marks[i])
			var b := Vector3(side * half_width(marks[i + 1]), 0, marks[i + 1])
			var span := b - a
			var at := Transform3D(Basis.looking_at(span.normalized(), Vector3.UP), (a + b) / 2.0)
			var long := span.length()
			poly.box(Vector3(0.16, 2.2, long + 0.06), at.translated(Vector3(0, -1.0, 0)), DARK)
			poly.box(Vector3(0.2, 0.46, long + 0.08), at.translated(Vector3(0, 0.3, 0)), PAINT)
			poly.box(Vector3(0.24, 0.07, long + 0.08), at.translated(Vector3(0, 0.08, 0)), GOLD.darkened(0.1))
			poly.box(Vector3(0.3, 0.12, long + 0.1), at.translated(Vector3(0, 0.92, 0)), WOOD.lightened(0.18))
			var posts := maxi(1, roundi(long / 0.7))
			for k in posts:
				var p := a.lerp(b, float(k) / posts)
				poly.cone(0.075, 0.055, 0.4, p + Vector3.UP * 0.5, CREAM, 6)
	# Dunkler Grund unter den Fugen
	for i in marks.size() - 1:
		var a := half_width(marks[i])
		var b := half_width(marks[i + 1])
		var y := -0.075
		poly.quad(Vector3(-a, y, marks[i]), Vector3(-b, y, marks[i + 1]), Vector3(b, y, marks[i + 1]), Vector3(a, y, marks[i]), DARK.darkened(0.4))
	# Bugspriet
	poly.cone(0.2, 0.09, 4.2, Vector3(0, 0.7, -12.4), WOOD.darkened(0.15), 8, Vector3(-1.25, 0, 0))
	poly.commit(self)


func _rigging() -> void:
	var poly := LowPoly.new(33)
	var mast := Vector3(0, 0, -7.2)
	poly.cone(0.5, 0.44, 0.3, mast, DARK, 10)
	poly.cone(0.27, 0.2, 11.0, mast, WOOD.darkened(0.12), 10)
	for y: float in [0.9, 1.05, 2.4, 2.52]:
		poly.cone(0.29, 0.29, 0.08, mast + Vector3.UP * y, CREAM if y < 2.0 else GOLD, 10)
	# Eingerolltes Segel an der Rah
	poly.cone(0.1, 0.1, 8.6, mast + Vector3(-4.3, 3.7, 0.2), DARK, 6, Vector3(0, 0, -PI / 2.0))
	for i in 11:
		var x := (i - 5.0) * 0.76
		poly.rock(Vector3(0.46, 0.27 + 0.03 * (i % 2), 0.3), mast + Vector3(x, 3.44, 0.25), CREAM.darkened(0.04 * (i % 2)), 0.05, 8)
		poly.cone(0.3, 0.3, 0.06, mast + Vector3(x + 0.38, 3.44, 0.25), PAINT, 8, Vector3(0, 0, -PI / 2.0))
	# Wanten und Wimpelketten zur Reling
	var colors: Array[Color] = [PAINT, GOLD, CREAM, Color(0.2, 0.62, 0.66)]
	for side: float in [-1.0, 1.0]:
		for z: float in [-5.6, -8.6]:
			_rope(poly, Vector3(side * half_width(z), 0.95, z), mast + Vector3(0, 8.0, 0), 0.03)
		var from := Vector3(side * 5.8, 1.0, -1.6)
		var to := mast + Vector3(side * 0.2, 3.1, 0.1)
		var last := from
		for i in range(1, 13):
			var k := i / 12.0
			var p := from.lerp(to, k) - Vector3.UP * sin(k * PI) * 0.75
			_rope(poly, last, p, 0.015)
			var m := (last + p) / 2.0
			var along := (p - last).normalized() * 0.17
			var color := colors[i % 4]
			var down := Vector3(0, -0.36, 0.05)
			poly.tri(m - along, m + along, m + down, color)
			poly.tri(m + along, m - along, m + down, color)
			last = p
	poly.commit(self)


func _rope(poly: LowPoly, a: Vector3, b: Vector3, thick: float) -> void:
	var span := b - a
	poly.box(Vector3(thick * 2, thick * 2, span.length()), Transform3D(Basis.looking_at(span.normalized(), Vector3.UP), (a + b) / 2.0), Color(0.8, 0.68, 0.46))


func _props() -> void:
	var poly := LowPoly.new(34)
	for at: Vector3 in [Vector3(-4.75, 0, -4.4), Vector3(-3.9, 0, -5.4), Vector3(4.9, 0, 3.6)]:
		_barrel(poly, at)
	# Kisten
	poly.block(Vector3(0.95, 0.8, 0.95), Vector3(-2.3, 0.4, -8.3), WOOD.lightened(0.08), Vector3(0, 0.3, 0))
	poly.block(Vector3(0.7, 0.6, 0.7), Vector3(-1.5, 0.3, -9.2), WOOD.darkened(0.1), Vector3(0, -0.4, 0))
	for i in 4:
		poly.block(Vector3(1.0, 0.09, 1.0), Vector3(-2.3, 0.06 + i * 0.23, -8.3), DARK if i % 3 == 0 else WOOD, Vector3(0, 0.3, 0))
	# Kanonen an beiden Seiten
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.9, 2.2]:
			var at := Vector3(side * 5.0, 0, z)
			poly.block(Vector3(0.95, 0.26, 0.5), at + Vector3(0, 0.3, 0), PAINT.darkened(0.25))
			for x: float in [-0.3, 0.3]:
				for w: float in [-0.3, 0.3]:
					poly.cone(0.17, 0.17, 0.1, at + Vector3(x, 0.17, w - 0.05), DARK, 8, Vector3(PI / 2.0, 0, 0))
			poly.cone(0.24, 0.16, 1.25, at + Vector3(-side * 0.5, 0.55, 0), Color(0.2, 0.21, 0.27), 9, Vector3(0, 0, -side * PI / 2.0))
			poly.cone(0.21, 0.21, 0.14, at + Vector3(side * 0.62, 0.55, 0), GOLD.darkened(0.2), 9, Vector3(0, 0, -side * PI / 2.0))
			for k in 3:
				poly.rock(Vector3.ONE * 0.12, at + Vector3(-side * 0.1 + k * 0.22 * side - side * 0.2, 0.12, 0.62), Color(0.2, 0.21, 0.27), 0.0, 7)
	# Offene Truhe voller Münzen
	var chest := Transform3D(Basis(Vector3.UP, -0.6), Vector3(4.2, 0, -4.7))
	poly.box(Vector3(1.25, 0.6, 0.8), chest.translated_local(Vector3(0, 0.3, 0)), WOOD.darkened(0.2))
	poly.box(Vector3(1.3, 0.6, 0.12), chest.translated_local(Vector3(0, 0.85, -0.5)).rotated_local(Vector3.RIGHT, -0.35), WOOD.darkened(0.1))
	for x: float in [-0.5, 0.0, 0.5]:
		poly.box(Vector3(0.1, 0.64, 0.84), chest.translated_local(Vector3(x, 0.3, 0)), GOLD.darkened(0.12))
		poly.box(Vector3(0.1, 0.64, 0.15), chest.translated_local(Vector3(x, 0.85, -0.5)).rotated_local(Vector3.RIGHT, -0.35), GOLD.darkened(0.12))
	poly.rock(Vector3(0.52, 0.22, 0.32), chest * Vector3(0, 0.62, 0), GOLD, 0.15, 9)
	for i in 16:
		var a := poly.rng.randf() * TAU
		var far := poly.rng.randf_range(0.2, 1.0)
		var inside := i < 8
		var spot := Vector3(cos(a) * 0.42 * far, 0.82 - far * 0.12, sin(a) * 0.24 * far) if inside else Vector3(cos(a) * 0.9, 0.01, 0.5 + absf(sin(a)) * 0.45 * far)
		poly.cone(0.09, 0.09, 0.03, chest * spot, GOLD.lightened(0.2), 8, Vector3(poly.rng.randf() * 0.4, 0, 0) if inside else Vector3.ZERO)
	for i in 3: # Edelsteine
		poly.rock(Vector3.ONE * 0.1, chest * Vector3((i - 1) * 0.28, 0.84, 0.1), [Color(0.2, 0.9, 0.7), Color(1, 0.3, 0.45), Color(0.5, 0.5, 1.0)][i], 0.0, 5)
	# Aufgerolltes Tau
	for ring in 3:
		for i in 14:
			var a := TAU * i / 14.0
			var r := 0.5 - ring * 0.05
			poly.block(Vector3(0.11, 0.11, r * 0.48), Vector3(2.4 + cos(a) * r, 0.06 + ring * 0.1, -8.4 + sin(a) * r), Color(0.84, 0.72, 0.5).darkened(0.1 * (i % 2)), Vector3(0, -a, 0))
	poly.commit(self)


func _barrel(poly: LowPoly, at: Vector3) -> void:
	poly.cone(0.36, 0.46, 0.5, at, WOOD.darkened(0.08), 10)
	poly.cone(0.46, 0.36, 0.5, at + Vector3.UP * 0.5, WOOD.darkened(0.08), 10)
	for y: float in [0.12, 0.42, 0.8]:
		poly.cone(0.47 if y == 0.42 else 0.42, 0.47 if y == 0.42 else 0.42, 0.08, at + Vector3.UP * y, Color(0.3, 0.3, 0.36), 10)
	poly.cone(0.31, 0.31, 0.02, at + Vector3.UP * 1.0, WOOD.lightened(0.2), 10)


func _table_node(radius: float, top: float) -> void:
	_table.shader = TableShader
	_table.set_shader_parameter(&"turn_on", 0.0)
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.14
	mesh.radial_segments = 48
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _table
	node.position.y = top - 0.07
	add_child(node)
	# Fuß wie ein Ankerspill
	var poly := LowPoly.new(35)
	poly.cone(1.0, 0.8, 0.16, Vector3.ZERO, DARK, 12)
	poly.cone(0.55, 0.34, top - 0.3, Vector3(0, 0.16, 0), WOOD.darkened(0.2), 12)
	poly.commit(self)


func _gull() -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var white := Color(0.97, 0.97, 1.0)
	var body := LowPoly.new(1)
	body.rock(Vector3(0.14, 0.12, 0.36), Vector3.ZERO, white, 0.0, 7)
	body.rock(Vector3(0.1, 0.1, 0.12), Vector3(0, 0.06, -0.36), white, 0.0, 6)
	body.cone(0.05, 0.0, 0.16, Vector3(0, 0.04, -0.45), Color(1, 0.65, 0.2), 4, Vector3(-PI / 2.0, 0, 0))
	body.commit(root)
	for side: float in [-1.0, 1.0]:
		var wing := LowPoly.new(1)
		wing.block(Vector3(0.55, 0.03, 0.26), Vector3(side * 0.34, 0.03, 0), Color(0.74, 0.79, 0.87))
		wing.block(Vector3(0.36, 0.03, 0.18), Vector3(side * 0.76, 0.03, 0.05), white)
		wing.block(Vector3(0.12, 0.032, 0.14), Vector3(side * 0.97, 0.03, 0.07), Color(0.2, 0.2, 0.26))
		wing.commit(root)
	return root


func _dolphin() -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var poly := LowPoly.new(1)
	var gray := Color(0.42, 0.55, 0.72)
	poly.rock(Vector3(0.36, 0.38, 0.95), Vector3.ZERO, gray, 0.0, 10)
	poly.rock(Vector3(0.27, 0.24, 0.8), Vector3(0, -0.16, -0.05), Color(0.85, 0.9, 0.96), 0.0, 9)
	poly.rock(Vector3(0.12, 0.1, 0.3), Vector3(0, -0.04, -0.98), gray.lightened(0.1), 0.0, 7)
	poly.cone(0.24, 0.0, 0.42, Vector3(0, 0.28, 0.1), gray.darkened(0.1), 4, Vector3(0.6, 0, 0))
	poly.cone(0.22, 0.09, 0.6, Vector3(0, 0, 0.7), gray, 7, Vector3(PI / 2.0, 0, 0))
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.45, 0.05, 0.22), Vector3(side * 0.22, 0, 1.36), gray.darkened(0.1), Vector3(0, -side * 0.5, 0))
		poly.block(Vector3(0.42, 0.05, 0.2), Vector3(side * 0.42, -0.16, -0.3), gray.darkened(0.1), Vector3(0, -side * 0.5, -side * 0.4))
		poly.block(Vector3(0.03, 0.06, 0.06), Vector3(side * 0.24, 0.08, -0.72), Color(0.05, 0.05, 0.1))
	poly.commit(root)
	root.visible = false
	return root


func _make_crab() -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var poly := LowPoly.new(1)
	var red := Color(0.95, 0.4, 0.24)
	poly.rock(Vector3(0.26, 0.13, 0.2), Vector3(0, 0.17, 0), red, 0.0, 9)
	for side: float in [-1.0, 1.0]:
		for i in 3:
			poly.block(Vector3(0.22, 0.05, 0.05), Vector3(side * 0.31, 0.09, (i - 1) * 0.12), red.darkened(0.15), Vector3(0, 0, -side * 0.6))
		poly.rock(Vector3(0.11, 0.08, 0.13), Vector3(side * 0.3, 0.2, 0.24), red.lightened(0.1), 0.0, 6)
		poly.block(Vector3(0.05, 0.13, 0.05), Vector3(side * 0.09, 0.32, 0.12), red)
		poly.rock(Vector3.ONE * 0.05, Vector3(side * 0.09, 0.41, 0.13), Color.WHITE, 0.0, 6)
		poly.block(Vector3(0.035, 0.045, 0.02), Vector3(side * 0.09, 0.41, 0.185), Color(0.05, 0.03, 0.08))
	poly.commit(root)
	return root
