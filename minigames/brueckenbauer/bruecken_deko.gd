extends RefCounted
## Dekoration der ersten sechs Karten von „Brückenbauer“ (die übrigen: bruecken_biome.gd): Bäume, Berge, Wasserfälle, Vulkan, Eiskristalle, Kakteen, Wolken.
## Hohes steht hinter der letzten Brücke oder weit neben der Straße, zwischen den Spuren nur Niedriges.
## Was sich bewegt (Vögel, Wolken, Ballons), rückt animate(time) weiter.

const Rules := preload("res://minigames/brueckenbauer/bruecken_rules.gd")
const Poly := preload("res://minigames/brueckenbauer/bruecken_poly.gd")

var _land # bruecken_land.gd
var _world: Node3D
var _rng := RandomNumberGenerator.new()
var _span := 0.0
var _goal := 0.0
var _back := 0.0 # z der hintersten Brücke
var _front := 0.0
var _movers: Array = [] # [Knoten, Ausgangslage, Art, Phase]


func build(world: Node3D, land, lanes: int) -> void:
	_world = world
	_land = land
	_span = Rules.span(land.map)
	_goal = land.map["goal"] * Rules.STEP_Y
	_back = Rules.lane_z(0, lanes)
	_front = Rules.lane_z(lanes - 1, lanes)
	_rng.seed = 4711
	match land.map["id"]:
		"wald": _wood()
		"wasserfall": _falls()
		"vulkan": _volcano()
		"eis": _ice()
		"wueste": _desert()
		"himmel": _sky()
		_: _biome(land.map["id"])


## Die Karten aus bruecken_biome.gd.
func _biome(_id: String) -> void:
	pass


## Platz auf der Hochfläche: hinten beliebig nah an der Kante, neben den Brücken nur weit weg. y stimmt.
func _spot(near := 1.5) -> Vector3:
	var side := -1.0 if _rng.randf() < 0.5 else 1.0
	var z := _rng.randf_range(_back - 52.0, _front + 6.0)
	var far := _rng.randf_range(near, 30.0) if z < _back - 5.0 else _rng.randf_range(12.5, 30.0)
	return _on_top(side, far, z)


func _on_top(side: float, far: float, z: float) -> Vector3:
	var hill := maxf(far - 9.0, 0.0) * 0.09
	return Vector3(-far if side < 0.0 else _span + far, (0.0 if side < 0.0 else _goal) + hill * 0.6 - 0.1, z)


## Niedriges Zeug zwischen den Spuren.
func _low_spot() -> Vector3:
	var side := -1.0 if _rng.randf() < 0.5 else 1.0
	var lane := roundf(_rng.randf_range(_back, _front) / Rules.LANE_GAP) * Rules.LANE_GAP
	var middle := absf(fposmod(_back, Rules.LANE_GAP)) # Spuren liegen auf _back + k * LANE_GAP, dazwischen ist frei
	return _on_top(side, _rng.randf_range(0.8, 9.0), lane + middle + Rules.LANE_GAP / 2.0 + _rng.randf_range(-0.8, 0.8))


func _peaks(count: int, color: Color, cap: Color, size: float) -> void:
	var poly := Poly.new()
	for i in count:
		var x := lerpf(-75.0, _span + 75.0, (i + _rng.randf()) / count)
		var h := _rng.randf_range(0.6, 1.0) * size
		var z := _back - _rng.randf_range(72.0, 95.0)
		poly.cone(h * 0.75, h * 0.2, h * 0.72, Vector3(x, -8, z), color.darkened(_rng.randf_range(0.0, 0.12)), 7)
		poly.cone(h * 0.2, 0.0, h * 0.28, Vector3(x, -8 + h * 0.72, z), cap, 7)
	poly.commit(_world, false)


func _pine(poly: Poly, at: Vector3, h: float, green: Color) -> void:
	poly.cone(h * 0.05, h * 0.04, h * 0.3, at, Color(0.4, 0.27, 0.17), 5)
	for i in 3:
		poly.cone(h * (0.27 - i * 0.065), 0.0, h * 0.42, at + Vector3(0, h * (0.2 + i * 0.2), 0), green.lightened(i * 0.07), 7,
				Vector3(0, i * 0.6, 0))


func _bush(poly: Poly, at: Vector3, r: float, color: Color) -> void:
	poly.rock(Vector3(r, r * 0.75, r), at + Vector3(0, r * 0.4, 0), color, _rng, 0.18, 6)


func _wood() -> void:
	_peaks(9, Color(0.42, 0.52, 0.58), Color(0.95, 0.97, 1.0), 42.0)
	var poly := Poly.new()
	for i in 150:
		_pine(poly, _spot(), _rng.randf_range(3.0, 6.0), Color(0.16, 0.42, 0.22).lerp(Color(0.3, 0.52, 0.2), _rng.randf()))
	for i in 40:
		var at := _low_spot()
		if i % 3 == 0:
			_bush(poly, at, _rng.randf_range(0.25, 0.5), Color(0.28, 0.55, 0.24))
		elif i % 3 == 1: # Pilz
			poly.cone(0.07, 0.06, 0.25, at, Color(0.95, 0.9, 0.8), 5)
			poly.cone(0.22, 0.0, 0.2, at + Vector3(0, 0.22, 0), Color(0.9, 0.22, 0.18), 7)
		else:
			poly.rock(Vector3(0.35, 0.25, 0.3), at, Color(0.55, 0.52, 0.5), _rng)
	# Holzhütte mit Schornstein
	var hut := _on_top(1.0, 9.0, _back - 9.0)
	poly.block(Vector3(4.0, 2.2, 3.2), hut + Vector3(0, 1.1, 0), Color(0.55, 0.36, 0.22))
	for s: float in [-1.0, 1.0]:
		poly.block(Vector3(4.6, 0.2, 2.4), hut + Vector3(0, 2.75, s * 0.95), Color(0.7, 0.25, 0.2), Vector3(s * 0.62, 0, 0))
	poly.block(Vector3(0.5, 1.4, 0.5), hut + Vector3(1.2, 3.4, -0.6), Color(0.5, 0.48, 0.48))
	poly.block(Vector3(0.8, 1.4, 0.06), hut + Vector3(-0.8, 0.8, 1.62), Color(0.35, 0.2, 0.12))
	poly.block(Vector3(0.8, 0.7, 0.06), hut + Vector3(0.9, 1.3, 1.62), Color(1.0, 0.86, 0.45))
	_river_rocks(poly, 26)
	poly.commit(_world)
	_smoke(hut + Vector3(1.2, 4.2, -0.6), Color(0.9, 0.9, 0.92, 0.6), 0.35)
	_birds(5, 9.0)


func _river_rocks(poly: Poly, count: int) -> void:
	for i in count:
		var r := _rng.randf_range(0.3, 0.9)
		poly.rock(Vector3(r, r * 0.7, r), Vector3(_rng.randf_range(1.2, _span - 1.2), _land.fluid_y, _rng.randf_range(_back - 50.0, _front + 8.0)),
				_land.look["rock"][i % 2], _rng)


func _falls() -> void:
	_peaks(7, Color(0.3, 0.42, 0.44), Color(0.45, 0.6, 0.5), 46.0)
	var poly := Poly.new()
	# Felsriegel quer über die Schlucht, darüber stürzt das Wasser
	var z := _back - 16.0
	var top := maxf(_goal, 0.0) + 5.0
	for i in 16:
		var x := lerpf(-9.0, _span + 9.0, i / 15.0)
		var notch := 2.4 if absf(x - _span / 2.0) < 3.6 else 0.0
		poly.block(Vector3(2.4, top - _land.fluid_y + 1.0, 5.0), Vector3(x, (top + _land.fluid_y) / 2.0 - notch + _rng.randf_range(-0.6, 0.6), z - 2.5 + _rng.randf_range(-0.8, 0.8)),
				_land.look["rock"][i % 2], Vector3(0, _rng.randf_range(-0.25, 0.25), 0))
	for i in 90:
		_pine(poly, _spot(), _rng.randf_range(3.5, 7.0), Color(0.1, 0.36, 0.26).lerp(Color(0.22, 0.5, 0.26), _rng.randf()))
	for i in 46: # Farne und Blumen
		var at := _low_spot()
		if i % 2 == 0:
			for k in 5:
				poly.cone(0.06, 0.0, 0.55, at, Color(0.2, 0.6, 0.3), 3, Vector3(0.7 * cos(k * 1.26), 0, 0.7 * sin(k * 1.26)))
		else:
			poly.cone(0.03, 0.03, 0.35, at, Color(0.3, 0.55, 0.25), 4)
			poly.cone(0.02, 0.16, 0.14, at + Vector3(0, 0.33, 0), [Color(1, 0.5, 0.7), Color(1, 0.85, 0.3), Color(0.75, 0.6, 1)][i % 3], 5)
	_river_rocks(poly, 30)
	poly.commit(_world)
	_fall(Vector3(_span / 2.0, top - 2.6, z + 0.6), Vector2(6.4, top - 2.6 - _land.fluid_y))
	_fall(Vector3(_span + 0.35, _goal - 0.1, _back - 8.5), Vector2(2.4, _goal - _land.fluid_y), -PI / 2.0)
	for x: float in [_span / 2.0 - 2.0, _span / 2.0 + 2.0]:
		_smoke(Vector3(x, _land.fluid_y, z + 1.6), Color(1, 1, 1, 0.55), 1.3, 30)
	_birds(4, 11.0)


func _fall(top: Vector3, size: Vector2, turn := 0.0) -> void:
	var mesh := QuadMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _land.fluid_material(1.0)
	node.position = top - Vector3(0, size.y / 2.0, 0)
	node.rotation.y = turn
	_world.add_child(node)


func _volcano() -> void:
	_peaks(8, Color(0.24, 0.17, 0.21), Color(0.32, 0.24, 0.27), 34.0)
	var poly := Poly.new()
	var at := Vector3(_span / 2.0 - 13.0, -12, _back - 84.0)
	poly.cone(30.0, 6.5, 27.0, at, Color(0.23, 0.15, 0.18), 9)
	for i in 4: # Lavabahnen, die sich den Hang hinunterschlängeln
		var a := 0.75 + i * 0.52
		var last_a := a
		for k in 9:
			var next_a := a + sin(k * 1.3 + i * 2.0) * 0.07
			var up := 1.0 - k / 9.0
			var down := 1.0 - (k + 1) / 9.0
			var wide: float = 0.05 + 0.012 * k * (1.0 if i % 2 == 0 else -0.3)
			var spot := func(angle: float, h: float) -> Vector3:
				var r := lerpf(30.0, 6.5, h) + 0.35
				return at + Vector3(cos(angle) * r, h * 27.0 + 0.2, sin(angle) * r)
			poly.quad(spot.call(last_a + wide, up), spot.call(last_a - wide, up), spot.call(next_a - wide, down), spot.call(next_a + wide, down),
					Color(1.0, 0.45, 0.1).lerp(Color(1.0, 0.75, 0.2), up))
			last_a = next_a
	poly.cone(6.4, 5.6, 0.5, at + Vector3(0, 26.8, 0), Color(1.0, 0.7, 0.2), 9)
	for i in 70: # verkohlte Bäume und Basaltsäulen
		var p := _spot()
		if i % 2 == 0:
			poly.cone(0.16, 0.05, _rng.randf_range(2.0, 3.6), p, Color(0.13, 0.1, 0.11), 5, Vector3(_rng.randf_range(-0.15, 0.15), 0, _rng.randf_range(-0.2, 0.2)))
			for k in 3:
				poly.cone(0.07, 0.0, 1.1, p + Vector3(0, 1.0 + k * 0.5, 0), Color(0.13, 0.1, 0.11), 4, Vector3(0, k * 2.1, 0.9))
		else:
			for k in 4:
				poly.cone(0.5, 0.48, _rng.randf_range(0.8, 3.0), p + Vector3((k % 2) * 0.85, 0, (k / 2) * 0.8), Color(0.26, 0.22, 0.27), 6)
	for i in 34:
		var p := _low_spot()
		poly.rock(Vector3(0.4, 0.3, 0.35), p, Color(0.2, 0.15, 0.17), _rng)
		if i % 3 == 0:
			poly.cone(0.12, 0.0, 0.1, p + Vector3(0, 0.25, 0), Color(1.0, 0.5, 0.1), 5)
	_river_rocks(poly, 22)
	poly.commit(_world)
	_smoke(at + Vector3(0, 27.5, 0), Color(0.3, 0.22, 0.25, 0.8), 6.0, 26, 4.5)
	_embers()


func _ice() -> void:
	_peaks(10, Color(0.55, 0.7, 0.86), Color(1, 1, 1), 44.0)
	var poly := Poly.new()
	for i in 80:
		var p := _spot()
		if i % 2 == 0: # verschneite Tanne
			var h := _rng.randf_range(2.6, 5.0)
			_pine(poly, p, h, Color(0.2, 0.42, 0.42))
			poly.cone(h * 0.13, 0.0, h * 0.2, p + Vector3(0, h * 0.84, 0), Color.WHITE, 7)
		else: # Kristalle
			for k in 4:
				poly.cone(0.35, 0.0, _rng.randf_range(1.2, 3.4), p, Color(0.6, 0.86, 1.0).lerp(Color(0.78, 0.7, 1.0), _rng.randf()), 5,
						Vector3(_rng.randf_range(-0.5, 0.5), 0, _rng.randf_range(-0.5, 0.5)))
	for i in 34:
		var p := _low_spot()
		poly.rock(Vector3(0.6, 0.25, 0.5), p, Color(0.95, 0.98, 1.0), _rng, 0.12)
	# Schneemann
	var man := _on_top(1.0, 4.5, _back - 5.5)
	for k in 3:
		poly.rock(Vector3.ONE * (0.75 - k * 0.2), man + Vector3(0, 0.55 + k * 0.95 - k * k * 0.1, 0), Color.WHITE, _rng, 0.04, 9)
	poly.cone(0.09, 0.0, 0.5, man + Vector3(0, 2.15, 0.3), Color(1.0, 0.5, 0.15), 5, Vector3(PI / 2.0, 0, 0))
	poly.cone(0.35, 0.33, 0.45, man + Vector3(0, 2.45, 0), Color(0.12, 0.12, 0.15), 8)
	for i in 24: # Eisschollen
		var r := _rng.randf_range(0.5, 1.4)
		poly.cone(r, r * 0.92, 0.22, Vector3(_rng.randf_range(1.5, _span - 1.5), _land.fluid_y - 0.02, _rng.randf_range(_back - 45.0, _front + 6.0)), Color(0.9, 0.97, 1.0), 6)
	poly.commit(_world)
	_flakes(Color.WHITE, Vector3(0.5, -1.4, 0), 260)


func _desert() -> void:
	var poly := Poly.new()
	for i in 11: # Tafelberge
		var x := lerpf(-70.0, _span + 70.0, (i + _rng.randf() * 0.7) / 11.0)
		var h := _rng.randf_range(9.0, 24.0)
		var r := _rng.randf_range(5.0, 11.0)
		for k in 4:
			poly.cone(r * (1.0 - k * 0.09), r * (0.95 - k * 0.09), h / 4.0, Vector3(x, -3 + k * h / 4.0, _back - 75.0 - i % 3 * 6.0), _land.look["rock"][k % 2].lerp(_land.look["horizon"], 0.25), 9)
	for i in 80:
		var p := _spot()
		if i % 3 > 0:
			_cactus(poly, p, _rng.randf_range(1.6, 3.4))
		else:
			poly.rock(Vector3(_rng.randf_range(0.6, 1.6), 0.8, 1.0), p, _land.look["rock"][i % 2], _rng)
	for i in 34:
		var p := _low_spot()
		if i % 3 == 0:
			_cactus(poly, p, 0.7)
		else:
			poly.rock(Vector3(0.35, 0.22, 0.3), p, Color(0.8, 0.52, 0.32), _rng)
	# Rinderschädel und Wegweiser
	var sign := _on_top(-1.0, 3.0, _back - 4.5)
	poly.block(Vector3(0.18, 2.2, 0.18), sign + Vector3(0, 1.1, 0), Color(0.5, 0.33, 0.2))
	poly.block(Vector3(1.8, 0.5, 0.1), sign + Vector3(0.35, 1.8, 0.1), Color(0.66, 0.46, 0.28), Vector3(0, 0, 0.08))
	_river_rocks(poly, 22)
	poly.commit(_world)
	_birds(3, 12.0)
	_flakes(Color(0.95, 0.75, 0.5), Vector3(3.0, -0.15, 0), 70)


func _cactus(poly: Poly, at: Vector3, h: float) -> void:
	var green := Color(0.28, 0.55, 0.3)
	poly.cone(h * 0.11, h * 0.1, h, at, green, 7)
	poly.cone(h * 0.1, 0.0, h * 0.07, at + Vector3(0, h, 0), green, 7)
	for s: float in [-1.0, 1.0]:
		var y := h * (0.45 if s < 0.0 else 0.6)
		poly.cone(h * 0.06, h * 0.06, h * 0.26, at + Vector3(0, y, 0), green, 6, Vector3(0, 0, -s * PI / 2.0))
		poly.cone(h * 0.07, h * 0.05, h * 0.3, at + Vector3(s * h * 0.26, y - h * 0.03, 0), green.lightened(0.05), 6)
	poly.cone(0.03, h * 0.06, h * 0.05, at + Vector3(0, h * 1.05, 0), Color(1.0, 0.45, 0.6), 5)


func _sky() -> void:
	var poly := Poly.new()
	for i in 30: # Bäume und Blumen auf den Inseln
		var side := -1.0 if i % 2 == 0 else 1.0
		var p := _on_top(side, _rng.randf_range(12.5, 16.0), _rng.randf_range(_back - 2.0, _front + 2.0))
		p.y = 0.0 if side < 0.0 else _goal
		poly.cone(0.13, 0.1, 1.3, p, Color(0.5, 0.33, 0.24), 5)
		poly.rock(Vector3(0.95, 0.85, 0.95), p + Vector3(0, 1.9, 0), [Color(1.0, 0.62, 0.76), Color(0.98, 0.74, 0.85), Color(0.55, 0.8, 0.45)][i % 3], _rng, 0.15)
	for i in 26:
		var p := _low_spot()
		p.y = 0.0 if p.x < 0.0 else _goal
		_bush(poly, p, 0.28, Color(0.95, 0.6, 0.75) if i % 2 == 0 else Color(0.4, 0.7, 0.4))
	poly.commit(_world)
	for i in 9: # ferne kleine Inseln mit Wasserfall
		var island := Poly.new()
		var r := _rng.randf_range(2.0, 5.0)
		island.cone(r, r * 0.96, 0.6, Vector3.ZERO, _land.look["top"], 9)
		island.cone(0.2, r * 0.95, r * 1.5, Vector3(0, -r * 1.5, 0), _land.look["rock"][i % 2], 8)
		_pine(island, Vector3(r * 0.3, 0.6, 0), r * 0.9, Color(0.35, 0.65, 0.4))
		_bush(island, Vector3(-r * 0.4, 0.6, r * 0.2), r * 0.25, Color(1.0, 0.65, 0.78))
		var node := island.commit(_world, false)
		node.position = Vector3(lerpf(-38.0, _span + 38.0, i / 8.0), _rng.randf_range(-13.0, 10.0), _back - _rng.randf_range(18.0, 48.0))
		_movers.append([node, node.position, "float", _rng.randf() * TAU])
	for i in 26: # Wolken, viele unten als Wolkenmeer
		var cloud := Poly.new()
		for k in 4:
			var r := _rng.randf_range(1.2, 2.6)
			cloud.rock(Vector3(r * 1.5, r * 0.75, r), Vector3(k * 2.0 - 3.0, _rng.randf_range(-0.3, 0.4), _rng.randf_range(-0.8, 0.8)), Color(1.0, 0.97, 0.98), _rng, 0.08, 8)
		var node := cloud.commit(_world, false)
		var low := i % 3 > 0
		node.position = Vector3(_rng.randf_range(-45.0, _span + 45.0), _rng.randf_range(-18.0, -13.5) if low else _rng.randf_range(5.0, 14.0),
				_rng.randf_range(_back - 50.0, _front + 4.0) if low else _back - _rng.randf_range(12.0, 50.0))
		node.scale = Vector3.ONE * _rng.randf_range(0.9, 2.0)
		_movers.append([node, node.position, "drift", _rng.randf() * TAU])
	_birds(6, 7.0)


# --- Bewegtes -----------------------------------------------------------------------------

func _birds(count: int, height: float) -> void:
	for i in count:
		var poly := Poly.new()
		for s: float in [-1.0, 1.0]:
			poly.tri(Vector3(0.15, 0, 0), Vector3(-0.15, 0, 0), Vector3(-0.05, 0.22, s * 0.7), Color(0.2, 0.2, 0.25))
			poly.tri(Vector3(-0.15, 0, 0), Vector3(0.15, 0, 0), Vector3(-0.05, 0.22, s * 0.7), Color(0.2, 0.2, 0.25))
		var node := poly.commit(_world, false)
		_movers.append([node, Vector3(_span / 2.0, maxf(_goal, 0.0) + height + i * 0.7, _back - 12.0 - i * 2.0), "bird", i * 0.35])


func animate(time: float) -> void:
	for m: Array in _movers:
		var node: Node3D = m[0]
		var base: Vector3 = m[1]
		match m[2]:
			"bird":
				var a: float = time * 0.35 + m[3]
				node.position = base + Vector3(cos(a) * 14.0, sin(a * 3.0) * 0.6, sin(a) * 7.0)
				node.rotation.y = -a - PI / 2.0
				node.scale.y = 1.0 + sin(time * 9.0 + m[3] * 5.0) * 1.3 # Flügelschlag
			"float":
				node.position.y = base.y + sin(time * 0.5 + m[3]) * 0.5
			"drift":
				node.position.x = base.x + sin(time * 0.06 + m[3]) * 6.0


func _smoke(at: Vector3, color: Color, size: float, amount := 14, rise := 1.2) -> void:
	var smoke := CPUParticles3D.new()
	smoke.position = at
	smoke.amount = amount
	smoke.lifetime = 3.5
	smoke.preprocess = 3.5
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = size * 0.6
	smoke.direction = Vector3.UP
	smoke.spread = 14.0
	smoke.gravity = Vector3(0.25, 0.1, 0)
	smoke.initial_velocity_min = rise * 0.6
	smoke.initial_velocity_max = rise
	smoke.scale_amount_min = size * 0.6
	smoke.scale_amount_max = size * 1.3
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(color, 0.0), color, Color(color, 0.0)])
	fade.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	smoke.color_ramp = fade
	smoke.mesh = _puff()
	_world.add_child(smoke)


func _embers() -> void:
	var sparks := _flakes(Color(1.0, 0.55, 0.12), Vector3(0.3, 1.3, 0), 110)
	sparks.position.y = _land.fluid_y + 2.0


func _flakes(color: Color, velocity: Vector3, amount: int) -> CPUParticles3D:
	var flakes := CPUParticles3D.new()
	flakes.amount = amount
	flakes.lifetime = 9.0
	flakes.preprocess = 9.0
	flakes.position = Vector3(_span / 2.0, 6.0 if velocity.y < -1.0 else 1.0, (_back + _front) / 2.0 - 4.0)
	flakes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flakes.emission_box_extents = Vector3(_span, 5.0, (_front - _back) / 2.0 + 16.0)
	flakes.direction = velocity.normalized()
	flakes.spread = 18.0
	flakes.gravity = Vector3.ZERO
	flakes.initial_velocity_min = velocity.length() * 0.6
	flakes.initial_velocity_max = velocity.length() * 1.3
	flakes.color = color
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.07
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	mesh.material = material
	flakes.mesh = mesh
	_world.add_child(flakes)
	return flakes


func _puff() -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 7
	mesh.rings = 4
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = material
	return mesh
