extends "res://minigames/seifenkiste/renn_kulisse.gd"
## Landschaft hinter den Bahnen von „Schleuder-Mongos“, nur Bild: Flusstal mit Viadukt und Dampfzug (Wiese),
## Eisbucht mit Forschungsschiff und gefrorenem Wasserfall (Gletscher), Schlucht mit Felsbogen, Oase und Säulenruine
## (Wüste). Einzelne Schauplätze wie Windmühle oder Iglus kommen vom Seifenkistenrennen. Hinter den Bauwerken
## (x 11 bis 29) bleibt es niedrig und ruhig, damit man die Teile gut erkennt. Dazu eine Tribüne, die bei Pokalen jubelt.

const Rules := preload("res://minigames/schleuder_mongos/schleuder_rules.gd")

var _movers: Array = [] # [Knoten, Tempo in m/s, von x, bis x]


## z: Ebene hinter der letzten Bahn, ab hier darf etwas stehen. lanes: Zahl der Bahnen (für den Vordergrund).
func build_valley(map: int, z: float, lanes: int) -> void:
	_rng.seed = 5100 + map
	_crowd = Crowd.new()
	add_child(_crowd)
	_stand(z + 5.0, map)
	match map:
		Rules.Map.GLACIER:
			_bay(z)
		Rules.Map.DESERT:
			_canyon(z)
		_:
			_river_valley(z)
	_tufts(map, z, lanes)
	_crowd.set_mood(0.35)


func _process(delta: float) -> void:
	super(delta)
	for entry: Array in _movers:
		var node: Node3D = entry[0]
		node.position.x += float(entry[1]) * delta
		if node.position.x > float(entry[3]):
			node.position.x = entry[2]


## Schauplatz an x (Vorderseite zur Kamera).
func _place_at(maker: Callable, x: float, z: float, size := 1.0) -> void:
	var root := Node3D.new()
	root.position = Vector3(x, 0.55 * size, z)
	root.scale = Vector3.ONE * size
	add_child(root)
	var poly := LowPoly.new(int(x * 7.0) + 900)
	maker.call(poly, root)
	_commit(poly, root)


## Tribüne zwischen Schleudern und Bauwerken.
func _stand(z: float, map: int) -> void:
	var poly := LowPoly.new(12)
	var tint: Color = [FLAGS[0], FLAGS[2], Color(0.2, 0.62, 0.62)][map]
	for block in 2:
		var x0 := -9.0 + block * 10.5
		for row in 4:
			var h := 0.7 + row * 0.6
			var at := Vector3(x0 + 4.5, h / 2.0, z - row * 1.0)
			poly.block(Vector3(9.0, h, 1.0), at, CREAM.darkened(0.1) if row % 2 else tint)
			for seat in 10:
				if _rng.randf() < 0.88:
					_crowd.add_person(Transform3D(Basis(Vector3.UP, PI), Vector3(x0 + 0.5 + seat * 0.89, h, z - row)), FLAGS[_rng.randi() % 5], 1)
		for x: float in [0.1, 8.9]:
			poly.block(Vector3(0.2, 5.6, 0.2), Vector3(x0 + x, 2.8, z - 3.7), WOOD)
		for k in 9: # gestreiftes Dach
			poly.block(Vector3(1.0, 0.14, 4.4), Vector3(x0 + 0.5 + k, 5.5, z - 1.9), tint if k % 2 else CREAM, Vector3(0.12, 0, 0))
			poly.cone(0.0, 0.42, 0.6, Vector3(x0 + 0.5 + k, 4.65, z + 0.3), tint if k % 2 else CREAM, 4)
	_commit(poly)


## Boden im Vordergrund und zwischen den Bahnen, höchstens kniehoch.
func _tufts(map: int, z: float, lanes: int) -> void:
	var poly := LowPoly.new(40 + map)
	for i in 150 + lanes * 14:
		var lane := _rng.randi_range(-1, lanes)
		# Mitte zwischen zwei Bahnen, damit nichts auf der Flugebene liegt
		var at := Vector3(_rng.randf_range(-22, 62), 0, Rules.lane_z(lane) + 4.5 + _rng.randf_range(-1.6, 1.6))
		if at.z < z + 2.0:
			continue
		match map:
			Rules.Map.GLACIER:
				if i % 3:
					poly.rock(Vector3(_rng.randf_range(0.5, 1.3), 0.16, 0.6), at, Color(0.95, 0.97, 1.0), 0.15, 7)
				else:
					poly.cone(0.16, 0.0, _rng.randf_range(0.3, 0.6), at, Color(0.55, 0.8, 0.96), 5, Vector3(0.2, i, 0.15))
			Rules.Map.DESERT:
				if i % 3 == 0:
					poly.rock(Vector3(0.4, 0.25, 0.35) * _rng.randf_range(0.6, 1.3), at, Color(0.72, 0.5, 0.36), 0.3, 6)
				else:
					for k in 4:
						poly.cone(0.05, 0.0, 0.45, at, Color(0.7, 0.62, 0.32), 3, Vector3(0.45 * cos(k * 1.6), k, 0.45 * sin(k * 1.6)))
			_:
				for k in 3:
					poly.cone(0.06, 0.0, 0.42, at, Color(0.36, 0.62, 0.27), 3, Vector3(0.4 * cos(k * 2.1), k, 0.4 * sin(k * 2.1)))
				if i % 2:
					var bloom: Color = [Color(0.95, 0.35, 0.4), Color(1.0, 0.85, 0.35), Color(0.75, 0.5, 0.95), CREAM][i / 2 % 4]
					for k in 3:
						var head := at + Vector3(0.35 * cos(k * 2.4), 0.34 + 0.05 * k, 0.35 * sin(k * 2.4))
						poly.block(Vector3(0.03, 0.34, 0.03), head - Vector3(0, 0.17, 0), Color(0.3, 0.52, 0.24))
						poly.rock(Vector3(0.11, 0.08, 0.11), head, bloom, 0.0, 5)
	_commit(poly)


## Halbkreis aus Bergen: links, hinten und rechts. maker(poly, Lage, Nummer)
func _ring(z: float, radius: float, count: int, maker: Callable) -> void:
	var poly := LowPoly.new(60 + int(radius))
	for i in count:
		var a := lerpf(-0.25, PI + 0.35, float(i) / (count - 1))
		var r := radius * _rng.randf_range(0.93, 1.07)
		maker.call(poly, Vector3(25.0 + cos(a) * r, -1.5, z + 10.0 - sin(a) * r), i)
	poly.commit(self, false)


# --- Wiese: Flusstal --------------------------------------------------------------------------

func _river_valley(z: float) -> void:
	var poly := LowPoly.new(21)
	# Fluss mit hellem Ufer
	poly.block(Vector3(420, 0.06, 13.0), Vector3(25, 0.03, z - 20.0), Color(0.85, 0.8, 0.56))
	poly.block(Vector3(420, 0.06, 10.6), Vector3(25, 0.07, z - 20.0), Color(0.3, 0.66, 0.86))
	for k in 46:
		poly.block(Vector3(_rng.randf_range(1.5, 4.0), 0.02, 0.12), Vector3(_rng.randf_range(-110, 150), 0.12, z - 20.0 + _rng.randf_range(-4.5, 4.5)), Color(0.75, 0.92, 0.98))
	# Bunte Felder am Gegenhang
	for k in 26:
		var field: Color = [Color(0.93, 0.8, 0.36), Color(0.5, 0.72, 0.32), Color(0.66, 0.5, 0.76), Color(0.72, 0.8, 0.4), Color(0.8, 0.52, 0.34)][k % 5]
		var at := Vector3(-95 + (k % 13) * 19.0, 1.3 + (k / 13) * 3.1, z - 36.0 - (k / 13) * 14.0)
		poly.block(Vector3(18.0, 0.5, 14.6), at, field, Vector3(0.22, 0, 0))
		for m in 5:
			poly.block(Vector3(0.7, 0.4, 14.2), at + Vector3(-7.2 + m * 3.6, 0.35, 0), field.darkened(0.14), Vector3(0.22, 0, 0))
	# Viadukt hinter den Feldern
	var top := 15.0
	var far := z - 58.0
	var stone := Color(0.8, 0.72, 0.62)
	poly.block(Vector3(330, 1.6, 4.4), Vector3(25, top, far), stone)
	poly.block(Vector3(330, 0.5, 5.0), Vector3(25, top + 1.0, far), stone.lightened(0.2))
	for k in 28:
		var x := -137.0 + k * 12.0
		poly.block(Vector3(2.4, top, 3.6), Vector3(x, top / 2.0, far), stone.darkened(0.06))
		for m in 7: # Bogen
			var a := PI * (m + 0.5) / 7.0
			poly.block(Vector3(2.7, 1.3, 3.8), Vector3(x + 6.0 + cos(a) * 5.3, top - 5.6 + sin(a) * 5.0, far), stone.darkened(0.05 * (m % 2)), Vector3(0, 0, a - PI / 2.0))
	# Dorf am Ufer
	var walls: Array[Color] = [CREAM, Color(0.95, 0.8, 0.6), Color(0.8, 0.88, 0.9)]
	for k in 7:
		poly.house(Vector3(33.0 + k * 6.6, 0, z - 9.5 - 2.4 * (k % 2)), Vector3(4.0, 2.8 + 0.8 * (k % 3), 4.4), walls[k % 3], [Color(0.78, 0.32, 0.25), Color(0.36, 0.5, 0.66)][k % 2])
	poly.block(Vector3(3.4, 9.0, 3.4), Vector3(56.0, 4.5, z - 5.5), CREAM) # Kirchturm
	poly.cone(2.9, 0.0, 6.0, Vector3(56.0, 9.0, z - 5.5), Color(0.36, 0.5, 0.66), 4, Vector3(0, PI / 4.0, 0))
	poly.cone(1.0, 1.0, 0.2, Vector3(56.0, 7.2, z - 3.8), Color(0.98, 0.98, 0.94), 12, Vector3(PI / 2.0, 0, 0))
	poly.block(Vector3(0.12, 0.8, 0.1), Vector3(56.0, 7.5, z - 3.52), DARK)
	for k in 70:
		var at := Vector3(_rng.randf_range(-100, 150), 0, z - _rng.randf_range(4.0, 11.0))
		if at.x > -12.0 and at.x < 84.0 and (at.x < 13.0 or at.x > 30.0):
			continue
		if at.x > 11.0 and at.x < 30.0:
			poly.bush(at, 0.8, Color(0.36, 0.6, 0.28))
		else:
			poly.tree(at, _rng.randf_range(4.0, 7.0), Color(0.4, 0.66, 0.3).lightened(_rng.randf() * 0.15))
	_commit(poly)
	_place_at(_windmill, -20.0, z - 6.0)
	_place_at(_sunflowers, 90.0, z - 6.0)
	_place_at(_barn, 104.0, z - 8.0)
	_place_at(_orchard, -48.0, z - 6.0)
	_place_at(_balloon, -2.0, z - 34.0, 1.3)
	_place_at(_balloon, 44.0, z - 40.0, 1.5)
	_place_at(_balloon, 92.0, z - 36.0, 1.3)
	_train(top + 1.2, far)
	_ring(z, 150.0, 26, func(p: LowPoly, at: Vector3, i: int) -> void:
		p.rock(Vector3(p.rng.randf_range(24, 34), p.rng.randf_range(20, 36), 24), at, Color(0.42, 0.64, 0.4).lerp(Color(0.5, 0.68, 0.72), 0.25 + 0.4 * (i % 2)), 0.12, 10))


func _train(y: float, z: float) -> void:
	var root := Node3D.new()
	root.position = Vector3(-40.0, y, z)
	add_child(root)
	var poly := LowPoly.new(5)
	var red := Color(0.8, 0.24, 0.22)
	poly.block(Vector3(5.6, 0.6, 2.2), Vector3(0, 0.7, 0), DARK)
	poly.cone(1.0, 1.0, 3.8, Vector3(-1.0, 1.9, 0), red, 10, Vector3(0, 0, -PI / 2.0))
	poly.block(Vector3(1.9, 2.8, 2.2), Vector3(-1.8, 2.3, 0), red)
	poly.block(Vector3(2.3, 0.3, 2.6), Vector3(-1.8, 3.8, 0), DARK)
	poly.block(Vector3(0.9, 0.9, 0.1), Vector3(-1.8, 2.8, 1.12), WARM, Vector3.ZERO, true)
	poly.cone(0.25, 0.45, 1.4, Vector3(2.0, 2.7, 0), DARK, 8)
	for k in 4:
		poly.cone(0.55, 0.55, 0.2, Vector3(-2.0 + k * 1.35, 0.5, 1.1), Color(0.85, 0.7, 0.35), 10, Vector3(PI / 2.0, 0, 0))
	for k in 5: # Dampf zieht nach hinten
		poly.rock(Vector3.ONE * (0.5 + k * 0.24), Vector3(1.6 - k * 1.7, 4.7 + k * 0.42, 0), Color(0.97, 0.97, 1.0), 0.15, 7)
	for k in 4:
		var x := -6.6 - k * 6.4
		poly.block(Vector3(5.8, 2.5, 2.2), Vector3(x, 2.0, 0), FLAGS[k])
		poly.block(Vector3(6.0, 0.3, 2.5), Vector3(x, 3.4, 0), CREAM)
		for m in 3:
			poly.block(Vector3(1.1, 0.9, 0.1), Vector3(x - 1.8 + m * 1.8, 2.4, 1.12), WARM, Vector3.ZERO, true)
		for side: float in [-1.8, 1.8]:
			poly.cone(0.5, 0.5, 0.2, Vector3(x + side, 0.5, 1.1), DARK, 10, Vector3(PI / 2.0, 0, 0))
	_commit(poly, root)
	_movers.append([root, 5.0, -130.0, 210.0])


# --- Gletscher: Eisbucht ----------------------------------------------------------------------

func _bay(z: float) -> void:
	var poly := LowPoly.new(22)
	var snow := Color(0.95, 0.97, 1.0)
	var deep := Color(0.36, 0.6, 0.82)
	# Offenes Wasser mit Eisschollen
	poly.block(Vector3(440, 0.06, 26.0), Vector3(25, 0.03, z - 25.0), Color(0.16, 0.42, 0.6))
	for k in 60:
		var at := Vector3(_rng.randf_range(-120, 170), 0.1, z - 25.0 + _rng.randf_range(-11.5, 11.5))
		poly.cone(_rng.randf_range(1.0, 3.0), _rng.randf_range(0.8, 2.4), 0.3, at, snow, 6, Vector3(0, k, 0))
	# Gletscherwand: senkrechte Säulen, unten blau, oben Schnee
	for k in 62:
		var x := -145.0 + k * 5.5
		var fall := absf(x - 47.0) < 7.0
		var calm := x > 8.0 and x < 32.0
		var h := _rng.randf_range(11, 17) * (0.62 if calm else 1.0)
		var at := Vector3(x, 0, z - 41.0 - _rng.randf_range(0, 4.0) - (3.0 if fall else 0.0))
		poly.block(Vector3(6.2, h, 7.0), at + Vector3(0, h / 2.0, 0), deep.lerp(Color(0.62, 0.82, 0.95), _rng.randf()), Vector3(0, _rng.randf_range(-0.3, 0.3), 0))
		poly.block(Vector3(6.6, 1.3, 7.4), at + Vector3(0, h + 0.4, 0), snow, Vector3(0, _rng.randf_range(-0.3, 0.3), 0))
		if fall: # gefrorener Wasserfall
			for m in 5:
				var long := _rng.randf_range(7.0, h)
				poly.cone(0.0, 0.75, long, at + Vector3(-2.4 + m * 1.2, h - long + 0.4, 4.2 + 0.3 * (m % 2)), Color(0.75, 0.94, 1.0), 6)
		else:
			for m in 3:
				var long := _rng.randf_range(1.5, 4.0)
				poly.cone(0.0, 0.35, long, at + Vector3(-2.0 + m * 2.0, h - long, 3.7), Color(0.82, 0.95, 1.0), 5)
	_ship(poly, Vector3(-3.0, 0, z - 24.0))
	for k in 60:
		var at := Vector3(_rng.randf_range(-100, 150), 0, z - _rng.randf_range(3.0, 10.0))
		if at.x > -30.0 and at.x < 88.0:
			continue
		poly.pine(at, _rng.randf_range(4.0, 7.5), Color(0.2, 0.42, 0.4))
	for k in 11: # Eisbrocken am Ufer
		poly.rock(Vector3(1.5, _rng.randf_range(0.5, 1.3), 1.2), Vector3(11.0 + k * 1.9, 0.2, z - 9.0 - k % 3), Color(0.68, 0.87, 0.98), 0.3, 7)
	_commit(poly)
	_place_at(_igloos, 38.0, z - 5.0)
	_place_at(_chalet, -22.0, z - 5.0)
	_place_at(_giant_snowman, 55.0, z - 4.0, 0.9)
	_place_at(_ice_castle, 76.0, z - 7.0)
	_ring(z, 135.0, 24, func(p: LowPoly, at: Vector3, i: int) -> void:
		var tall := p.rng.randf_range(38, 66)
		p.cone(tall * 0.7, tall * 0.3, tall * 0.58, at, Color(0.45, 0.5, 0.7).lightened(0.08 * (i % 3)), 7, Vector3(0, i, 0))
		p.cone(tall * 0.31, 0.0, tall * 0.45, at + Vector3(0, tall * 0.575, 0), Color(1.0, 0.95, 0.95), 7, Vector3(0, i, 0)))


## Forschungsschiff mit Wimpeln.
func _ship(poly: LowPoly, at: Vector3) -> void:
	var red := Color(0.86, 0.3, 0.24)
	for k in 5: # Rumpf, zum Bug hin schmaler und höher
		poly.block(Vector3(4.2, 3.0 + 0.35 * k, 6.0 - k * 1.05), at + Vector3(-7.0 + k * 3.9, 1.6 + 0.17 * k, 0), red)
		poly.block(Vector3(4.2, 0.4, 6.2 - k * 1.05), at + Vector3(-7.0 + k * 3.9, 3.2 + 0.35 * k, 0), CREAM)
	poly.block(Vector3(7.0, 2.8, 4.6), at + Vector3(-4.0, 4.7, 0), CREAM)
	poly.block(Vector3(4.6, 2.2, 4.0), at + Vector3(-3.4, 7.1, 0), CREAM)
	for k in 4:
		poly.block(Vector3(0.9, 0.9, 0.1), at + Vector3(-6.6 + k * 1.7, 4.9, 2.34), WARM, Vector3.ZERO, true)
	poly.block(Vector3(3.8, 0.8, 0.1), at + Vector3(-3.4, 7.3, 2.04), WARM, Vector3.ZERO, true)
	poly.cone(0.9, 0.75, 3.0, at + Vector3(-5.2, 7.6, 0), FLAGS[1], 10)
	poly.cone(0.92, 0.9, 0.7, at + Vector3(-5.2, 9.2, 0), DARK, 10)
	poly.block(Vector3(0.25, 8.0, 0.25), at + Vector3(4.0, 7.0, 0), WOOD)
	for k in 6:
		poly.block(Vector3(0.6, 0.45, 0.05), at + Vector3(-1.0 + k * 0.95, 8.6 + 0.42 * k, 0), FLAGS[k % 5])


# --- Wüste: Schlucht --------------------------------------------------------------------------

func _canyon(z: float) -> void:
	var poly := LowPoly.new(23)
	var red := Color(0.8, 0.46, 0.3)
	var pale := Color(0.96, 0.76, 0.52)
	for k in 26: # Dünen
		var at := Vector3(-110 + k * 11.0, -1.4, z - 26.0 - 5.0 * (k % 3))
		poly.rock(Vector3(_rng.randf_range(11, 17), _rng.randf_range(3.0, 4.6), 8.0), at, Color(0.93, 0.76, 0.48).darkened(0.05 * (k % 2)), 0.06, 11)
	for k in 14: # gestreifte Tafelberge, hinter den Bauwerken eine Lücke
		var x := -112.0 + k * 21.0 + _rng.randf_range(-3, 3)
		if x > 3.0 and x < 34.0:
			continue
		_mesa(poly, Vector3(x, -1.0, z - 56.0 - _rng.randf_range(0, 12)), _rng.randf_range(8, 13), _rng.randf_range(15, 25), red, pale)
	# Felsbogen
	var arch := Vector3(56.0, 0, z - 30.0)
	for m in 13:
		var a := PI * m / 12.0
		var thick := 4.6 - 1.7 * sin(a)
		poly.rock(Vector3(thick, 2.7, thick * 0.9), arch + Vector3(cos(a) * 11.0, sin(a) * 14.0, 0), red.lerp(pale, 0.5 * (m % 2)), 0.16, 8)
	# Oase
	poly.cone(8.6, 8.0, 0.12, Vector3(-19.0, 0, z - 6.0), Color(0.55, 0.7, 0.34), 16)
	poly.cone(6.2, 6.2, 0.08, Vector3(-19.0, 0.09, z - 6.0), Color(0.2, 0.68, 0.72), 16)
	for k in 9:
		var a := TAU * k / 9.0
		_palm(poly, Vector3(-19.0 + cos(a) * 7.4, 0, z - 6.0 + sin(a) * 5.0), _rng.randf_range(4.0, 6.6))
	for k in 3: # Zelte
		var at := Vector3(-44.0 + k * 6.0, 0, z - 8.0 - k % 2 * 3.0)
		poly.cone(2.9, 2.6, 1.6, at, CREAM, 8)
		poly.cone(3.2, 0.0, 2.2, at + Vector3(0, 1.6, 0), FLAGS[k], 8)
		poly.block(Vector3(1.0, 1.4, 0.2), at + Vector3(0, 0.7, 2.7), DARK)
	# Säulenruine
	var heights: Array[int] = [4, 4, 2, 4, 4, 1, 3, 4]
	for k in heights.size():
		var at := Vector3(33.0 + k * 2.6, 0.6, z - 7.0)
		for m in heights[k]:
			poly.cone(0.62, 0.62, 1.4, at + Vector3(0.06 * (m % 2), m * 1.42, 0), pale.lightened(0.12 - 0.06 * (m % 2)), 9)
	poly.block(Vector3(23.0, 0.6, 5.0), Vector3(42.0, 0.3, z - 7.0), pale.darkened(0.08))
	for x: float in [34.3, 42.1]:
		poly.block(Vector3(4.6, 0.9, 1.7), Vector3(x, 6.7, z - 7.0), pale)
	poly.rock(Vector3(1.6, 0.8, 1.0), Vector3(39.5, 0.8, z - 4.2), pale, 0.3)
	for k in 40: # Kakteen
		var at := Vector3(_rng.randf_range(-90, 140), 0, z - _rng.randf_range(3.0, 17.0))
		if (at.x > -48.0 and at.x < -6.0) or (at.x > 28.0 and at.x < 57.0) or absf(at.x - 74.0) < 9.0 or absf(at.x - 96.0) < 9.0:
			continue
		var h := _rng.randf_range(1.0, 1.7) if at.x > 9.0 and at.x < 30.0 else _rng.randf_range(2.0, 3.8)
		_cactus(poly, at, h)
	_commit(poly)
	_place_at(_balanced_rocks, 74.0, z - 9.0)
	_place_at(_bones, 96.0, z - 6.0)
	_caravan(z - 16.0)
	_ring(z, 140.0, 22, func(p: LowPoly, at: Vector3, _i: int) -> void:
		_mesa(p, at, p.rng.randf_range(15, 21), p.rng.randf_range(24, 40), Color(0.78, 0.52, 0.46), Color(0.92, 0.72, 0.6)))


func _mesa(poly: LowPoly, at: Vector3, wide: float, tall: float, low: Color, high: Color) -> void:
	var step := tall / 5.0
	for k in 5:
		var r := wide * (1.0 - k * 0.07 - 0.05 * (k % 2))
		poly.cone(r * 1.05, r, step, at + Vector3(0, k * step, 0), low.lerp(high, [0.0, 0.55, 0.15, 0.75, 0.35][k]), 9, Vector3(0, at.x, 0))


func _palm(poly: LowPoly, at: Vector3, tall: float) -> void:
	var lean := _rng.randf_range(-0.12, 0.12)
	for k in 4:
		poly.cone(0.24 - k * 0.03, 0.27 - k * 0.03, tall / 4.0, at + Vector3(lean * k * k * 0.6, k * tall / 4.0, 0), Color(0.6, 0.44, 0.3).lightened(0.08 * (k % 2)), 6)
	var top := at + Vector3(lean * 9.0 * 0.6, tall, 0)
	for k in 7:
		var turn := Basis(Vector3.UP, TAU * k / 7.0 + at.x)
		var green := Color(0.3, 0.6, 0.3).lightened(0.1 * (k % 2))
		poly.box(Vector3(0.55, 0.08, 1.5), Transform3D(turn * Basis(Vector3.RIGHT, -0.25), top + turn * Vector3(0, 0.18, 0.7)), green)
		poly.box(Vector3(0.4, 0.08, 1.4), Transform3D(turn * Basis(Vector3.RIGHT, 0.6), top + turn * Vector3(0, -0.05, 1.9)), green.darkened(0.1))


func _cactus(poly: LowPoly, at: Vector3, tall: float) -> void:
	var green := Color(0.32, 0.58, 0.34)
	poly.cone(0.3, 0.26, tall, at, green, 8)
	poly.rock(Vector3(0.27, 0.2, 0.27), at + Vector3(0, tall, 0), green, 0.0, 8)
	if tall < 1.9: # klein und mit Blüte
		poly.rock(Vector3(0.14, 0.12, 0.14), at + Vector3(0, tall + 0.2, 0), Color(0.95, 0.4, 0.55), 0.0, 6)
		return
	for side: float in [-1.0, 1.0]:
		var y := tall * (0.42 + 0.1 * side)
		poly.block(Vector3(0.7, 0.3, 0.3), at + Vector3(side * 0.5, y, 0), green)
		poly.cone(0.18, 0.16, 1.0, at + Vector3(side * 0.78, y - 0.1, 0), green.lightened(0.05), 7)


## Kamele ziehen langsam vor den Dünen entlang.
func _caravan(z: float) -> void:
	var root := Node3D.new()
	root.position = Vector3(-30.0, 0.0, z)
	add_child(root)
	var poly := LowPoly.new(8)
	var fur := Color(0.8, 0.6, 0.38)
	for k in 4:
		var at := Vector3(-k * 5.0, 0, 0.5 * (k % 2))
		for x: float in [-0.8, 0.8]:
			for side: float in [-0.35, 0.35]:
				poly.block(Vector3(0.22, 1.6, 0.22), at + Vector3(x, 0.8, side), fur.darkened(0.12))
		poly.rock(Vector3(1.3, 0.62, 0.6), at + Vector3(0, 1.95, 0), fur, 0.05, 8)
		poly.rock(Vector3(0.45, 0.6, 0.4), at + Vector3(-0.1, 2.6, 0), fur.darkened(0.06), 0.05, 7)
		poly.block(Vector3(0.9, 0.5, 1.4), at + Vector3(-0.1, 2.25, 0), FLAGS[k])
		poly.block(Vector3(0.32, 1.4, 0.3), at + Vector3(1.45, 2.5, 0), fur, Vector3(0, 0, -0.45))
		poly.block(Vector3(0.8, 0.36, 0.36), at + Vector3(1.95, 3.2, 0), fur)
	_commit(poly, root)
	_movers.append([root, 0.7, -70.0, 130.0])
