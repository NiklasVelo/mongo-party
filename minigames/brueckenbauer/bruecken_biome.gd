extends "res://minigames/brueckenbauer/bruecken_deko.gd"
## Dekoration der Karten sieben bis sechzehn von „Brückenbauer“: Dschungel, Magmahöhle, Riff, Pilzwald, Kirschgarten,
## Geistermoor, Großstadt, Zuckerland, Mond und Marmorküste. Es gelten dieselben Regeln wie in bruecken_deko.gd. Boote, Bahnen und
## Geysire fahren bzw. spucken genau dort, wo Rules.MAPS „blocked“ setzt.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Anker := preload("res://minigames/brueckenbauer/bruecken_anker.gd")

## Näher als so weit vor der Kamera (m) verschwindet Fahrendes, sonst stünde es vor der gezeigten Brücke.
const HIDE_NEAR := 17.0

var _glow := Poly.new() # alles Leuchtende einer Karte
var _riders: Array = [] # [Knoten, Ausgangslage, z von, z bis, m/s, Versatz, Schaukeln]
var _jets: Array = [] # [Knoten, Phase]


func _biome(id: String) -> void:
	match id:
		"dschungel": _jungle()
		"magma": _magma()
		"riff": _reef()
		"pilze": _mushrooms()
		"kirsch": _blossom()
		"moor": _swamp()
		"stadt": _city()
		"zucker": _candy()
		"mond": _moon()
		"tempel": _coast()
	_glow.commit(_world, false, LowPoly.glow_material())


func animate(time: float) -> void:
	super(time)
	var camera := _world.get_viewport().get_camera_3d()
	var near := camera.global_position.z - HIDE_NEAR if camera else INF
	for r: Array in _riders:
		var node: Node3D = r[0]
		var way: float = r[3] - r[2]
		var z: float = r[2] + fposmod(r[5] + time * r[4], absf(way)) * signf(way)
		node.position = r[1] + Vector3(0, sin(time * 1.3 + r[5]) * r[6], z)
		node.rotation.z = sin(time * 0.9 + r[5]) * r[6] * 0.5
		node.visible = z < near
	for j: Array in _jets:
		var node: Node3D = j[0]
		var beat := 0.5 + 0.5 * sin(time * 2.1 + j[1]) # schwillt an und ab, reicht nie über den gesperrten Bereich
		node.scale = Vector3(1.1 - beat * 0.25, 0.62 + beat * 0.38, 1.1 - beat * 0.25)
		node.rotation.y = time * 0.8 + j[1]
		node.visible = node.position.z < near


func _lanes() -> Array[float]:
	var result: Array[float] = []
	var z := _back
	while z < _front + 0.1:
		result.append(z)
		z += Rules.LANE_GAP
	return result


func _pick(colors: Array) -> Color:
	return colors[_rng.randi() % colors.size()]


## Offenes Meer hinter der Schlucht.
func _sea() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(420, 170)
	mesh.subdivide_width = 24
	mesh.subdivide_depth = 12
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _land.fluid_material(0.0)
	node.position = Vector3(_span / 2.0, _land.fluid_y - 0.12, _land.back_z - 82.0)
	_world.add_child(node)


## Etwas, das die Schlucht entlangfährt: Knoten und Fahrt anmelden.
func _ride(poly: Poly, glow: Poly, at: Vector3, from: float, to: float, speed: float, offset: float, sway := 0.0) -> void:
	var node := poly.commit(_world)
	if glow:
		glow.commit(node, false, LowPoly.glow_material())
	_riders.append([node, at, from, to, speed, offset, sway])


# --- Dschungel ----------------------------------------------------------------------------------

func _jungle() -> void:
	_peaks(8, Color(0.24, 0.46, 0.34), Color(0.36, 0.58, 0.36), 40.0)
	var poly := Poly.new()
	for i in 105:
		var at := _spot(2.0)
		if i % 3 == 0:
			_palm(poly, at, _rng.randf_range(3.6, 6.4), Color(0.24, 0.6, 0.2))
		else:
			_jungle_tree(poly, at, _rng.randf_range(5.0, 9.0))
	for i in 54:
		var at := _low_spot()
		if i % 3 == 0: # Blüte
			poly.cone(0.03, 0.03, 0.35, at, Color(0.24, 0.5, 0.2), 4)
			poly.cone(0.03, 0.22, 0.18, at + Vector3(0, 0.33, 0), _pick([Color(1.0, 0.3, 0.45), Color(1.0, 0.6, 0.15), Color(0.8, 0.4, 1.0)]), 6)
		else:
			_fern(poly, at, _rng.randf_range(0.5, 0.95), Color(0.2, 0.58, 0.22))
	for i in 26: # Ranken an den Felswänden hinter den Brücken
		var left := i % 2 == 0
		var top := 0.0 if left else _goal
		var z := _back - _rng.randf_range(4.0, 40.0)
		poly.block(Vector3(0.12, _rng.randf_range(1.6, 4.5), 0.3), Vector3(0.12 if left else _span - 0.12, top - 1.4, z), Color(0.22, 0.52, 0.18))
	# Stufentempel, aus dem Wald ragend
	var stone := Color(0.66, 0.63, 0.48)
	var temple := Vector3(_span / 2.0 + 2.0, _land.fluid_y, _back - 33.0)
	for k in 7:
		var wide := 19.0 - k * 2.3
		poly.block(Vector3(wide, 2.1, wide * 0.8), temple + Vector3(0, 1.05 + k * 2.1, 0), stone.darkened(0.07 * (k % 2)))
		poly.block(Vector3(wide + 0.3, 0.3, wide * 0.8 + 0.3), temple + Vector3(0, 2.0 + k * 2.1, 0), Color(0.4, 0.58, 0.28))
		poly.block(Vector3(3.0, 2.1, 1.3), temple + Vector3(0, 1.05 + k * 2.1, wide * 0.4 + 0.3), stone.lightened(0.12))
	poly.block(Vector3(4.2, 2.8, 3.4), temple + Vector3(0, 16.1, 0), stone)
	poly.block(Vector3(1.3, 2.0, 0.2), temple + Vector3(0, 15.7, 1.72), Color(0.12, 0.12, 0.1))
	poly.block(Vector3(5.2, 0.6, 4.4), temple + Vector3(0, 17.7, 0), stone.darkened(0.15))
	_river_rocks(poly, 24)
	poly.commit(_world)
	_fall(Vector3(0.4, -0.1, _back - 11.0), Vector2(2.6, -_land.fluid_y), PI / 2.0)
	_parrots()
	_flakes(Color(0.95, 1.0, 0.6), Vector3(0.35, 0.12, 0), 70)


func _palm(poly: Poly, at: Vector3, h: float, green: Color) -> void:
	var lean := Vector3(_rng.randf_range(-0.25, 0.25), 0, _rng.randf_range(-0.2, 0.2)) * h
	var last := at
	for k in 4:
		var t := (k + 1) / 4.0
		var next := at + lean * t * t + Vector3(0, h * t, 0)
		Anker.limb(poly, last, next, h * 0.045 * (1.15 - t * 0.4), h * 0.045 * (0.95 - t * 0.4), Color(0.6, 0.46, 0.3).darkened(0.08 * (k % 2)), 5)
		last = next
	for k in 7: # Wedel: erst hoch, dann hängend
		var a := TAU * k / 7.0 + _rng.randf() * 0.4
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x) * h * 0.075
		var middle := last + out * h * 0.24 + Vector3(0, h * 0.09, 0)
		var tip := last + out * h * 0.46 - Vector3(0, h * 0.12, 0)
		var tint := green.lightened(_rng.randf_range(0.0, 0.14))
		for turn in 2: # beide Seiten sichtbar
			var s := side if turn == 0 else -side
			poly.quad(last, middle + s, tip, middle - s, tint)
	for k in 3:
		poly.rock(Vector3.ONE * h * 0.035, last + Vector3(cos(k * 2.1), -0.6, sin(k * 2.1)) * h * 0.05, Color(0.42, 0.27, 0.16), _rng, 0.05, 5)


func _jungle_tree(poly: Poly, at: Vector3, h: float) -> void:
	Anker.limb(poly, at, at + Vector3(0, h * 0.72, 0), h * 0.055, h * 0.035, Color(0.42, 0.32, 0.22), 6)
	var green := Color(0.14, 0.42, 0.16).lerp(Color(0.34, 0.62, 0.2), _rng.randf())
	for k in 3:
		var a := k * 2.1 + _rng.randf()
		var r := h * (0.24 - k * 0.03)
		poly.rock(Vector3(r * 1.25, r * 0.6, r * 1.25), at + Vector3(cos(a) * h * 0.13, h * (0.68 + k * 0.13), sin(a) * h * 0.13), green.lightened(k * 0.06), _rng, 0.15, 7)


func _fern(poly: Poly, at: Vector3, r: float, green: Color) -> void:
	for k in 6:
		var a := TAU * k / 6.0
		var out := Vector3(cos(a), 0, sin(a)) * r
		var side := Vector3(-out.z, 0, out.x) * 0.22
		var middle := at + out * 0.55 + Vector3(0, r * 0.55, 0)
		for turn in 2:
			var s := side if turn == 0 else -side
			poly.quad(at, middle + s, at + out + Vector3(0, r * 0.2, 0), middle - s, green.darkened(0.1 * (k % 2)))


## Bunte Papageien statt grauer Vögel.
func _parrots() -> void:
	for i in 5:
		var poly := Poly.new()
		var color: Color = [Color(0.95, 0.2, 0.16), Color(0.15, 0.5, 0.95), Color(1.0, 0.75, 0.1)][i % 3]
		for s: float in [-1.0, 1.0]:
			poly.tri(Vector3(0.2, 0, 0), Vector3(-0.2, 0, 0), Vector3(-0.05, 0.22, s * 0.75), color)
			poly.tri(Vector3(-0.2, 0, 0), Vector3(0.2, 0, 0), Vector3(-0.05, 0.22, s * 0.75), color.darkened(0.15))
		poly.block(Vector3(0.6, 0.14, 0.14), Vector3(-0.15, 0, 0), color.lightened(0.15))
		_movers.append([poly.commit(_world, false), Vector3(_span / 2.0, _goal + 5.0 + i * 0.8, _back - 12.0 - i * 2.0), "bird", i * 0.4])


# --- Magmahöhle ----------------------------------------------------------------------------------

func _magma() -> void:
	var poly := Poly.new()
	var dark: Color = _land.look["rock"][0]
	var z := _back - 46.0
	# Rückwand und Höhlendecke, erst hinter den Brücken, damit sie nie die Sicht nimmt
	for i in 26:
		var x := lerpf(-52.0, _span + 52.0, i / 25.0)
		var h := _rng.randf_range(26.0, 34.0)
		poly.cone(_rng.randf_range(3.4, 5.0), _rng.randf_range(2.4, 3.6), h, Vector3(x, -9.0, z - _rng.randf_range(0.0, 7.0)), dark.darkened(_rng.randf_range(0.0, 0.25)), 7)
	for i in 95:
		var at := Vector3(_rng.randf_range(-45.0, _span + 45.0), _rng.randf_range(15.0, 18.0), _rng.randf_range(z, _back - 13.0))
		var long := _rng.randf_range(2.0, 9.0)
		poly.cone(0.0, _rng.randf_range(0.6, 1.7), long, at - Vector3(0, long, 0), dark.lightened(_rng.randf_range(0.0, 0.12)), 6)
	poly.block(Vector3(_span + 110.0, 3.0, 34.0), Vector3(_span / 2.0, 18.5, _back - 30.0), dark.darkened(0.2))
	# Kristalle und Basaltstümpfe
	for i in 66:
		var p := _spot(1.8)
		if i % 3 == 0:
			for k in 4:
				_glow.cone(0.24, 0.0, _rng.randf_range(0.9, 2.4), p, Color(0.62, 0.22, 0.75).lerp(Color(0.95, 0.35, 0.5), _rng.randf()), 5,
						Vector3(_rng.randf_range(-0.5, 0.5), 0, _rng.randf_range(-0.5, 0.5)))
		else:
			for k in 5:
				poly.cone(0.55, 0.52, _rng.randf_range(0.5, 3.4), p + Vector3((k % 3) * 0.92, 0, (k / 3) * 0.85), dark.lightened(_rng.randf_range(0.04, 0.16)), 6)
	for i in 40:
		var p := _low_spot()
		poly.rock(Vector3(0.42, 0.3, 0.36), p, dark.lightened(0.1), _rng)
		if i % 4 == 0:
			_glow.cone(0.1, 0.0, 0.5, p + Vector3(0.3, 0, 0), Color(0.9, 0.35, 0.6), 5, Vector3(0.2, 0, -0.3))
	for i in 34: # glühende Risse in den Hochflächen
		var p := _spot(1.0)
		_glow.block(Vector3(_rng.randf_range(0.8, 2.6), 0.05, 0.12), p + Vector3(0, 0.16, 0), Color(1.0, 0.42, 0.08), Vector3(0, _rng.randf() * PI, 0))
	_river_rocks(poly, 26)
	poly.commit(_world)
	# Lavafälle aus der Rückwand und über die Kanten
	for x: float in [-13.0, _span / 2.0 - 3.5, _span + 11.0]:
		_fall(Vector3(x, 13.0, z + 5.4), Vector2(3.6, 13.0 - _land.fluid_y))
	_fall(Vector3(0.4, -0.1, _back - 9.0), Vector2(3.0, -_land.fluid_y), PI / 2.0)
	_fall(Vector3(_span - 0.4, _goal - 0.1, _back - 14.0), Vector2(3.0, _goal - _land.fluid_y), -PI / 2.0)
	# Geysire: je Spur zwei, sie füllen den gesperrten Bereich
	var area: Array = _land.map["blocked"][0]
	var high: float = area[3] * Rules.STEP_Y - 0.25 - _land.fluid_y
	for z_lane in _lanes():
		for k in 2:
			var jet := Poly.new()
			var tall := high * (1.0 if k == 0 else 0.78)
			jet.cone(0.85, 0.42, tall * 0.55, Vector3.ZERO, Color(1.0, 0.42, 0.06), 7)
			jet.cone(0.42, 0.62, tall * 0.33, Vector3(0, tall * 0.55, 0), Color(1.0, 0.52, 0.08), 7)
			jet.cone(0.62, 0.0, tall * 0.12, Vector3(0, tall * 0.88, 0), Color(1.0, 0.7, 0.2), 7)
			for d in 9: # Tropfen rundum
				var a := TAU * d / 9.0
				jet.rock(Vector3.ONE * _rng.randf_range(0.09, 0.2), Vector3(cos(a) * _rng.randf_range(0.5, 0.95), tall * _rng.randf_range(0.45, 0.93), sin(a) * 0.7),
						Color(1.0, 0.7, 0.2), _rng, 0.1, 5)
			var node := jet.commit(_world, false, LowPoly.glow_material())
			node.position = Vector3(lerpf(area[0], area[2], 0.33 if k == 0 else 0.7) * Rules.STEP_X, _land.fluid_y, z_lane)
			_jets.append([node, z_lane * 0.7 + k * 2.4])
	_embers()


# --- Korallenriff ----------------------------------------------------------------------------------

func _reef() -> void:
	_sea()
	var poly := Poly.new()
	for i in 74:
		var at := _spot(1.6)
		if i % 4 < 3:
			_palm(poly, at, _rng.randf_range(3.2, 5.6), Color(0.3, 0.68, 0.26))
		else:
			_bush(poly, at, _rng.randf_range(0.5, 1.0), Color(0.36, 0.68, 0.3))
	for i in 46: # Muscheln, Seesterne, Steine
		var at := _low_spot()
		match i % 3:
			0:
				for k in 5:
					poly.cone(0.09, 0.0, 0.34, at + Vector3(0, 0.12, 0), Color(1.0, 0.5, 0.35), 4, Vector3(PI / 2.0, TAU * k / 5.0, 0))
			1: poly.cone(0.2, 0.0, 0.3, at + Vector3(0, 0.05, 0), Color(1.0, 0.85, 0.82), 6, Vector3(0.9, _rng.randf() * TAU, 0))
			_: poly.rock(Vector3(0.3, 0.2, 0.26), at, Color(0.85, 0.75, 0.66), _rng)
	for i in 60: # Korallen dicht unter und über der Oberfläche
		var at := Vector3(_rng.randf_range(1.2, _span - 1.2), _land.fluid_y - 0.25, _back - _rng.randf_range(3.5, 46.0))
		var color := _pick([Color(1.0, 0.45, 0.42), Color(1.0, 0.65, 0.3), Color(0.86, 0.42, 0.75), Color(0.98, 0.82, 0.4)])
		if i % 2 == 0:
			for k in 4:
				Anker.limb(poly, at, at + Vector3(cos(k * 1.6) * 0.5, _rng.randf_range(0.5, 1.0), sin(k * 1.6) * 0.5), 0.15, 0.08, color, 5)
		else:
			poly.rock(Vector3(0.75, 0.42, 0.7), at, color, _rng, 0.12, 8)
	# Strandhütten auf Stelzen und Sonnenschirme
	for i in 4:
		_hut(poly, _on_top(-1.0 if i % 2 == 0 else 1.0, 4.0 + i * 1.8, _back - 9.0 - i * 7.0))
	for i in 5:
		var at := _on_top(1.0 if i % 2 == 0 else -1.0, 2.6 + (i % 3) * 2.6, _back - 5.0 - i * 1.3)
		var stripe := _pick([Color(0.95, 0.3, 0.3), Color(0.2, 0.6, 0.95), Color(1.0, 0.75, 0.2)])
		poly.cone(0.05, 0.05, 1.9, at, Color(0.95, 0.95, 0.95), 5)
		poly.cone(1.15, 0.0, 0.5, at + Vector3(0, 1.7, 0), stripe, 8)
		poly.block(Vector3(0.7, 0.1, 1.7), at + Vector3(1.2, 0.25, 0.3), Color.WHITE)
	poly.commit(_world)
	for i in 4: # Segelboote draußen auf dem Meer
		var boat := Poly.new()
		_sailboat(boat, Color(0.95, 0.95, 0.98), 5.0 + i % 2, _pick([Color(1.0, 0.4, 0.35), Color.WHITE, Color(1.0, 0.8, 0.3)]))
		var node := boat.commit(_world, false)
		node.rotation.y = PI / 2.0
		node.scale = Vector3.ONE * 1.8
		node.position = Vector3(_span / 2.0 - 34.0 + i * 24.0, _land.fluid_y, _land.back_z - 14.0 - i * 9.0)
		_movers.append([node, node.position, "drift", i * 1.7])
	_birds(6, 6.0)


func _hut(poly: Poly, at: Vector3) -> void:
	for x: float in [-1.2, 1.2]:
		for z: float in [-1.0, 1.0]:
			poly.cone(0.12, 0.1, 1.0, at + Vector3(x, 0, z), Color(0.5, 0.36, 0.24), 5)
	poly.block(Vector3(3.2, 0.2, 2.9), at + Vector3(0, 1.0, 0), Color(0.66, 0.48, 0.3))
	poly.block(Vector3(2.4, 1.5, 2.1), at + Vector3(0, 1.8, -0.1), Color(0.86, 0.7, 0.44))
	poly.block(Vector3(0.7, 1.2, 0.1), at + Vector3(0, 1.7, 0.98), Color(0.36, 0.24, 0.16))
	poly.cone(2.3, 0.0, 1.5, at + Vector3(0, 2.5, 0), Color(0.8, 0.62, 0.3), 8)


## Boot mit Mast, Bug nach +z. mast: Höhe über dem Wasser.
func _sailboat(poly: Poly, hull: Color, mast: float, sail: Color) -> void:
	poly.block(Vector3(1.5, 0.6, 3.0), Vector3(0, 0.25, 0), hull)
	poly.block(Vector3(1.7, 0.14, 3.2), Vector3(0, 0.6, 0), Color(0.6, 0.4, 0.24))
	for s: float in [-1.0, 1.0]: # Bug
		var side := [Vector3(s * 0.75, 0.55, 1.5), Vector3(s * 0.75, -0.05, 1.5), Vector3(0, 0.1, 2.5), Vector3(0, 0.75, 2.7)]
		if s > 0.0:
			poly.quad(side[0], side[3], side[2], side[1], hull)
		else:
			poly.quad(side[0], side[1], side[2], side[3], hull)
	poly.tri(Vector3(-0.75, 0.66, 1.5), Vector3(0, 0.76, 2.7), Vector3(0.75, 0.66, 1.5), Color(0.6, 0.4, 0.24))
	poly.cone(0.08, 0.06, mast - 0.6, Vector3(0, 0.6, 0.2), Color(0.45, 0.3, 0.2), 5)
	var top := Vector3(0, mast - 0.15, 0.2)
	for s: float in [-0.04, 0.04]: # Rahsegel, quer, damit man es von vorn sieht
		var a := Vector3(-1.05, 1.15, 0.35 + s)
		var b := Vector3(1.05, 1.15, 0.35 + s)
		var c := Vector3(0.85, top.y, 0.35 + s)
		var d := Vector3(-0.85, top.y, 0.35 + s)
		if s > 0.0:
			poly.quad(d, c, b, a, sail)
		else:
			poly.quad(c, d, a, b, sail)
	poly.block(Vector3(2.2, 0.1, 0.1), Vector3(0, 1.12, 0.35), Color(0.45, 0.3, 0.2))
	poly.block(Vector3(1.8, 0.1, 0.1), Vector3(0, top.y, 0.35), Color(0.45, 0.3, 0.2))


# --- Pilzwald ----------------------------------------------------------------------------------------

func _mushrooms() -> void:
	_peaks(9, Color(0.26, 0.2, 0.42), Color(0.42, 0.32, 0.6), 40.0)
	var poly := Poly.new()
	var caps := [Color(0.92, 0.28, 0.34), Color(0.36, 0.5, 0.96), Color(0.75, 0.36, 0.85), Color(1.0, 0.6, 0.25), Color(0.25, 0.75, 0.68)]
	for i in 82:
		var at := _spot(2.4)
		_toadstool(poly, at, _rng.randf_range(2.2, 7.5) if at.z < _back - 9.0 else _rng.randf_range(1.6, 3.6), _pick(caps))
	for i in 60:
		var at := _low_spot()
		if i % 3 == 0:
			_toadstool(poly, at, _rng.randf_range(0.35, 0.75), _pick(caps))
		elif i % 3 == 1: # leuchtende Gräser
			for k in 4:
				_glow.cone(0.035, 0.0, _rng.randf_range(0.3, 0.6), at + Vector3(k * 0.09, 0, 0), Color(0.25, 0.75, 0.62), 3, Vector3(0.25 * cos(k), 0, 0.3 * sin(k * 2.0)))
		else:
			_bush(poly, at, 0.3, Color(0.2, 0.46, 0.48))
	for i in 60: # Leuchtpilzchen an den Wänden
		var left := i % 2 == 0
		var top := 0.0 if left else _goal
		var at := Vector3(0.1 if left else _span - 0.1, lerpf(_land.fluid_y + 1.0, top - 0.8, _rng.randf()), _rng.randf_range(_back - 40.0, _back - 3.0))
		_glow.cone(0.3, 0.12, 0.14, at, _pick([Color(0.3, 0.9, 0.8), Color(0.8, 0.45, 1.0)]), 6)
	_river_rocks(poly, 22)
	poly.commit(_world)
	_flakes(Color(0.7, 1.0, 0.75), Vector3(0.2, 0.5, 0), 130) # Glühsporen


func _toadstool(poly: Poly, at: Vector3, h: float, cap: Color) -> void:
	var r := h * _rng.randf_range(0.36, 0.5)
	poly.cone(h * 0.1, h * 0.075, h * 0.75, at, Color(0.92, 0.87, 0.8), 7)
	_glow.cone(h * 0.08, r * 0.94, h * 0.07, at + Vector3(0, h * 0.63, 0), cap.lerp(Color(0.5, 1.0, 0.9), 0.65).darkened(0.25), 9)
	poly.cone(r, r * 0.82, h * 0.13, at + Vector3(0, h * 0.7, 0), cap, 9)
	poly.cone(r * 0.82, r * 0.3, h * 0.17, at + Vector3(0, h * 0.83, 0), cap.lightened(0.07), 9)
	if h > 1.4:
		for k in 6:
			var a := TAU * k / 6.0 + 0.3
			poly.rock(Vector3(0.14, 0.09, 0.14) * r, at + Vector3(cos(a) * r * 0.66, h * 0.92, sin(a) * r * 0.66), Color(1.0, 0.96, 0.9), _rng, 0.05, 5)


# --- Kirschgarten ------------------------------------------------------------------------------------

func _blossom() -> void:
	_peaks(5, Color(0.55, 0.62, 0.78), Color(1.0, 1.0, 1.0), 52.0)
	var poly := Poly.new()
	for i in 84:
		_cherry(poly, _spot(2.6), _rng.randf_range(3.2, 5.6))
	for i in 46:
		var at := _low_spot()
		match i % 3:
			0: _bush(poly, at, _rng.randf_range(0.25, 0.45), Color(0.4, 0.62, 0.32))
			1: # Steinlaterne
				poly.cone(0.2, 0.16, 0.16, at, Color(0.62, 0.62, 0.64), 6)
				poly.cone(0.09, 0.09, 0.4, at + Vector3(0, 0.15, 0), Color(0.66, 0.66, 0.68), 6)
				_glow.block(Vector3(0.2, 0.18, 0.2), at + Vector3(0, 0.64, 0), Color(1.0, 0.8, 0.45))
				poly.cone(0.32, 0.05, 0.2, at + Vector3(0, 0.72, 0), Color(0.55, 0.55, 0.58), 4)
			_: # Blütenteppich
				poly.cone(0.7, 0.66, 0.05, at + Vector3(0, 0.09, 0), Color(1.0, 0.76, 0.86), 9)
	# Pagode rechts, rotes Tor links
	_pagoda(poly, _on_top(1.0, 9.5, _back - 17.0))
	_gate(poly, _on_top(-1.0, 7.0, _back - 7.5), 1.0)
	_gate(poly, _on_top(-1.0, 7.0, _back - 13.0), 1.12)
	for i in 30: # Seerosen am Ufer
		var left := i % 2 == 0
		var at := Vector3(_rng.randf_range(1.0, 2.6), _land.fluid_y + 0.12, _rng.randf_range(_back - 40.0, _front + 5.0))
		if not left:
			at.x = _span - at.x
		poly.cone(0.42, 0.4, 0.05, at, Color(0.3, 0.6, 0.32), 8)
		if i % 3 == 0:
			poly.cone(0.06, 0.2, 0.16, at + Vector3(0, 0.05, 0), Color(1.0, 0.7, 0.82), 6)
	poly.commit(_world)
	# Boote mit hohen Masten: Unter der Mitte der Brücke muss Platz bleiben
	var area: Array = _land.map["blocked"][0]
	var mast: float = area[3] * Rules.STEP_Y - 0.25 - _land.fluid_y
	for i in 5:
		var boat := Poly.new()
		_sailboat(boat, _pick([Color(0.5, 0.24, 0.18), Color(0.3, 0.24, 0.3)]), mast, _pick([Color(1.0, 0.95, 0.86), Color(0.92, 0.3, 0.28), Color(0.98, 0.76, 0.84)]))
		var x := lerpf(area[0], area[2], 0.32 if i % 2 == 0 else 0.68) * Rules.STEP_X
		_ride(boat, null, Vector3(x, _land.fluid_y, 0), _back - 48.0, _front + 14.0, 2.6, i * 14.0, 0.05)
	_flakes(Color(1.0, 0.74, 0.85), Vector3(0.8, -1.1, 0), 260)
	_birds(4, 9.0)


func _cherry(poly: Poly, at: Vector3, h: float) -> void:
	var bark := Color(0.36, 0.25, 0.24)
	var fork := at + Vector3(_rng.randf_range(-0.12, 0.12) * h, h * 0.45, 0)
	Anker.limb(poly, at, fork, h * 0.065, h * 0.045, bark, 6)
	for k in 4:
		var a := k * 1.7 + _rng.randf()
		var tip := fork + Vector3(cos(a) * h * 0.24, h * (0.2 + 0.06 * k), sin(a) * h * 0.24)
		Anker.limb(poly, fork, tip, h * 0.035, h * 0.02, bark, 5)
		var r := h * _rng.randf_range(0.18, 0.25)
		poly.rock(Vector3(r * 1.2, r * 0.75, r * 1.2), tip, Color(1.0, 0.66, 0.79).lerp(Color(1.0, 0.86, 0.92), _rng.randf()), _rng, 0.14, 7)


func _pagoda(poly: Poly, at: Vector3) -> void:
	for k in 5:
		var wide := 5.4 - k * 0.75
		var y := k * 2.3
		poly.block(Vector3(wide * 0.72, 1.7, wide * 0.72), at + Vector3(0, y + 0.85, 0), Color(0.95, 0.9, 0.82))
		for s: float in [-1.0, 1.0]:
			for t: float in [-1.0, 1.0]:
				poly.block(Vector3(0.22, 1.7, 0.22), at + Vector3(s * wide * 0.36, y + 0.85, t * wide * 0.36), Color(0.78, 0.2, 0.18))
		_glow.block(Vector3(wide * 0.22, 0.8, 0.06), at + Vector3(0, y + 0.8, wide * 0.36 + 0.02), Color(1.0, 0.78, 0.42))
		poly.cone(wide * 0.86, wide * 0.42, 0.75, at + Vector3(0, y + 1.65, 0), Color(0.28, 0.32, 0.42), 4, Vector3(0, PI / 4.0, 0))
	poly.cone(0.12, 0.02, 2.2, at + Vector3(0, 11.6, 0), Color(1.0, 0.8, 0.35), 5)


func _gate(poly: Poly, at: Vector3, k: float) -> void:
	var red := Color(0.86, 0.24, 0.17)
	for s: float in [-1.0, 1.0]:
		poly.cone(0.24 * k, 0.2 * k, 4.4 * k, at + Vector3(s * 1.9 * k, 0, 0), red, 8)
		poly.cone(0.32 * k, 0.3 * k, 0.4 * k, at + Vector3(s * 1.9 * k, 0, 0), Color(0.2, 0.18, 0.2), 8)
	poly.block(Vector3(4.6, 0.32, 0.3) * k, at + Vector3(0, 3.4 * k, 0), red)
	poly.block(Vector3(5.8, 0.36, 0.5) * k, at + Vector3(0, 4.4 * k, 0), red)
	poly.block(Vector3(6.2, 0.2, 0.62) * k, at + Vector3(0, 4.68 * k, 0), Color(0.2, 0.18, 0.22))


# --- Geistermoor --------------------------------------------------------------------------------------

func _swamp() -> void:
	_peaks(7, Color(0.36, 0.43, 0.4), Color(0.42, 0.5, 0.46), 28.0)
	var poly := Poly.new()
	for i in 88:
		var at := _spot(1.8)
		if i % 5 < 3:
			_dead_tree(poly, at, _rng.randf_range(2.8, 6.0))
		elif i % 5 == 3:
			_grave(poly, at)
		else:
			_bush(poly, at, _rng.randf_range(0.5, 1.0), Color(0.28, 0.36, 0.2))
	for i in 50:
		var at := _low_spot()
		if i % 3 == 0:
			_grave(poly, at, 0.6)
		elif i % 3 == 1: # Kürbis mit leuchtendem Gesicht
			poly.rock(Vector3(0.3, 0.24, 0.3), at + Vector3(0, 0.22, 0), Color(0.92, 0.48, 0.12), _rng, 0.05, 8)
			poly.cone(0.04, 0.03, 0.16, at + Vector3(0, 0.42, 0), Color(0.3, 0.42, 0.18), 4)
			for s: float in [-0.1, 0.1]:
				_glow.block(Vector3(0.08, 0.08, 0.05), at + Vector3(s, 0.28, 0.29), Color(1.0, 0.85, 0.3))
			_glow.block(Vector3(0.2, 0.05, 0.05), at + Vector3(0, 0.15, 0.29), Color(1.0, 0.85, 0.3))
		else:
			for k in 5:
				poly.cone(0.03, 0.0, _rng.randf_range(0.4, 0.8), at + Vector3(k * 0.08, 0, 0), Color(0.42, 0.46, 0.24), 3, Vector3(0.2 * cos(k * 2.0), 0, 0.25 * sin(k * 3.0)))
	for i in 40: # Schilf und Baumstümpfe im Wasser
		var at := Vector3(_rng.randf_range(0.8, _span - 0.8), _land.fluid_y - 0.2, _back - _rng.randf_range(3.0, 44.0))
		if i % 4 == 0:
			_dead_tree(poly, at, _rng.randf_range(2.0, 4.6))
		else:
			for k in 5:
				var reed := at + Vector3(_rng.randf_range(-0.4, 0.4), 0, _rng.randf_range(-0.4, 0.4))
				var h := _rng.randf_range(0.9, 1.7)
				poly.cone(0.03, 0.02, h, reed, Color(0.42, 0.48, 0.24), 3)
				poly.cone(0.07, 0.06, 0.28, reed + Vector3(0, h, 0), Color(0.36, 0.23, 0.14), 5)
	_spook_house(poly, _on_top(-1.0, 8.0, _back - 15.0))
	poly.commit(_world)
	# Vollmond
	_glow.rock(Vector3.ONE * 4.2, Vector3(_span / 2.0 + 15.0, 19.0, _back - 88.0), Color(0.86, 0.92, 0.76), _rng, 0.02, 14)
	for i in 7: # Gespenster und Irrlichter
		var ghost := Poly.new()
		ghost.rock(Vector3(0.42, 0.42, 0.36), Vector3(0, 0.95, 0), Color(0.82, 0.95, 0.9), _rng, 0.03, 9)
		ghost.cone(0.55, 0.38, 0.95, Vector3.ZERO, Color(0.74, 0.9, 0.85), 9)
		for s: float in [-0.14, 0.14]:
			ghost.block(Vector3(0.1, 0.16, 0.06), Vector3(s, 1.0, 0.35), Color(0.1, 0.12, 0.14))
		var node := ghost.commit(_world, false)
		node.position = Vector3(_rng.randf_range(1.5, _span - 1.5), _rng.randf_range(-2.0, 3.5), _back - 6.0 - i * 4.0)
		_movers.append([node, node.position, "float" if i % 2 == 0 else "drift", i * 1.1])
	for i in 30:
		_glow.rock(Vector3.ONE * 0.12, Vector3(_rng.randf_range(0.5, _span - 0.5), _land.fluid_y + _rng.randf_range(0.5, 2.2), _back - _rng.randf_range(3.0, 36.0)),
				Color(0.5, 1.0, 0.5), _rng, 0.05, 6)
	for i in 5: # Nebelschwaden über dem Wasser, hinter den Brücken
		_smoke(Vector3(_span * (i + 0.5) / 5.0, _land.fluid_y + 0.4, _back - 7.0 - (i % 3) * 7.0), Color(0.72, 0.82, 0.74, 0.22), 3.6, 9, 0.25)


func _dead_tree(poly: Poly, at: Vector3, h: float) -> void:
	var bark := Color(0.27, 0.23, 0.21).lightened(_rng.randf_range(0.0, 0.08))
	var fork := at + Vector3(_rng.randf_range(-0.15, 0.15) * h, h * 0.55, 0)
	Anker.limb(poly, at, fork, h * 0.07, h * 0.045, bark, 6)
	for k in 4:
		var a := k * 1.6 + _rng.randf()
		var tip := fork + Vector3(cos(a) * h * 0.26, h * _rng.randf_range(0.18, 0.42), sin(a) * h * 0.26)
		Anker.limb(poly, fork, tip, h * 0.035, h * 0.015, bark, 4)
		Anker.limb(poly, tip, tip + Vector3(cos(a + 0.8) * h * 0.13, h * 0.1, sin(a + 0.8) * h * 0.13), h * 0.015, 0.0, bark, 4)


func _grave(poly: Poly, at: Vector3, k := 1.0) -> void:
	var stone := Color(0.52, 0.55, 0.54).darkened(_rng.randf_range(0.0, 0.15))
	var tilt := Vector3(_rng.randf_range(-0.15, 0.1), _rng.randf_range(-0.3, 0.3), _rng.randf_range(-0.16, 0.16))
	if _rng.randf() < 0.5:
		poly.block(Vector3(0.7, 1.0, 0.2) * k, at + Vector3(0, 0.45 * k, 0), stone, tilt)
		poly.block(Vector3(0.5, 0.2, 0.2) * k, at + Vector3(0, 1.02 * k, 0), stone, tilt)
	else:
		poly.block(Vector3(0.2, 1.3, 0.18) * k, at + Vector3(0, 0.6 * k, 0), stone, tilt)
		poly.block(Vector3(0.75, 0.2, 0.18) * k, at + Vector3(0, 0.85 * k, 0), stone, tilt)


func _spook_house(poly: Poly, at: Vector3) -> void:
	var wall := Color(0.34, 0.31, 0.38)
	poly.block(Vector3(5.0, 4.2, 4.0), at + Vector3(0, 2.1, 0), wall)
	poly.cone(4.0, 0.3, 2.4, at + Vector3(0, 4.2, 0), Color(0.2, 0.18, 0.24), 4, Vector3(0, PI / 4.0, 0))
	poly.block(Vector3(1.9, 7.0, 1.9), at + Vector3(2.4, 3.5, 0.8), wall.lightened(0.05), Vector3(0, 0, -0.04))
	poly.cone(1.75, 0.0, 2.8, at + Vector3(2.65, 6.9, 0.8), Color(0.2, 0.18, 0.24), 4, Vector3(0, PI / 4.0, 0))
	poly.block(Vector3(1.0, 1.8, 0.1), at + Vector3(-0.4, 0.9, 2.02), Color(0.14, 0.11, 0.12))
	for spot: Vector3 in [Vector3(-1.6, 2.9, 2.03), Vector3(0.6, 2.9, 2.03), Vector3(2.4, 5.2, 1.8)]:
		_glow.block(Vector3(0.6, 0.85, 0.06), at + spot, Color(0.75, 1.0, 0.4))
		poly.block(Vector3(0.07, 0.85, 0.08), at + spot, wall.darkened(0.4))


# --- Großstadt -----------------------------------------------------------------------------------------

func _city() -> void:
	var poly := Poly.new()
	var street: float = _land.fluid_y
	var front: float = _land.front_z
	var walls := [Color(0.56, 0.4, 0.38), Color(0.44, 0.44, 0.56), Color(0.64, 0.55, 0.46), Color(0.38, 0.46, 0.52)]
	for side: float in [-1.0, 1.0]:
		var top := 0.0 if side < 0.0 else _goal
		var edge := 0.0 if side < 0.0 else _span
		# Das Dach, von dem gebaut wird
		_tower(poly, Vector3(edge + side * 11.0, 0, (front + _back - 6.0) / 2.0), Vector3(22.0, top - street, front - _back + 6.0), street, walls[0 if side < 0.0 else 1], side)
		poly.block(Vector3(22.0, 0.16, front - _back + 6.0), Vector3(edge + side * 11.0, top - 0.08, (front + _back - 6.0) / 2.0), _land.look["top"])
		# Häuserzeile dahinter, unterschiedlich hoch
		var z := _back - 12.5
		var k := 0
		while z > _back - 62.0:
			var deep := _rng.randf_range(8.0, 11.0)
			for row in 2:
				var h := top - street + (_rng.randf_range(-5.0, 5.0) if row == 0 else _rng.randf_range(4.0, 15.0))
				_tower(poly, Vector3(edge + side * (8.0 + row * 16.5), 0, z - deep / 2.0), Vector3(15.0, h, deep - 0.8), street, walls[(k + row) % 4], side)
				if row == 0:
					_roof_stuff(poly, Vector3(edge + side * 8.0, street + h, z - deep / 2.0))
			z -= deep
			k += 1
		for i in 7: # auf dem eigenen Dach
			_roof_stuff(poly, Vector3(edge + side * _rng.randf_range(13.5, 19.0), top, lerpf(_back - 2.0, _front + 4.0, i / 6.0)))
	for i in 34: # Lüfter und Blumenkübel zwischen den Spuren
		var at := _low_spot()
		at.y = 0.0 if at.x < 0.0 else _goal
		if i % 2 == 0:
			poly.block(Vector3(0.9, 0.5, 0.7), at + Vector3(0, 0.25, 0), Color(0.7, 0.72, 0.76))
			poly.cone(0.26, 0.26, 0.08, at + Vector3(0, 0.5, 0), Color(0.3, 0.3, 0.35), 8)
		else:
			poly.block(Vector3(0.8, 0.35, 0.5), at + Vector3(0, 0.17, 0), Color(0.55, 0.36, 0.26))
			_bush(poly, at + Vector3(0, 0.3, 0), 0.32, Color(0.35, 0.6, 0.32))
	for i in 17: # Silhouette am Horizont
		var h := _rng.randf_range(26.0, 52.0)
		var x := lerpf(-62.0, _span + 62.0, i / 16.0)
		_tower(poly, Vector3(x, 0, _back - 78.0 - (i % 3) * 6.0), Vector3(_rng.randf_range(7.0, 10.0), h, 6.0), street - 4.0, Color(0.36, 0.32, 0.5), 0.0)
	# Straße mit Mittelstreifen und Laternen
	poly.block(Vector3(_span, 0.4, front - _back + 70.0), Vector3(_span / 2.0, street - 0.6, (front + _back - 70.0) / 2.0), Color(0.2, 0.2, 0.25))
	var line := _back - 66.0
	while line < front:
		poly.block(Vector3(0.22, 0.05, 1.8), Vector3(_span / 2.0, street - 0.36, line), Color(0.95, 0.92, 0.75))
		_glow.block(Vector3(0.4, 0.3, 0.4), Vector3(1.6, street + 4.0, line), Color(1.0, 0.82, 0.5))
		poly.block(Vector3(0.12, 4.2, 0.12), Vector3(1.6, street + 1.8, line), Color(0.2, 0.2, 0.25))
		line += 6.0
	# Hochbahn auf Stelzen, mitten durch den gesperrten Bereich
	var area: Array = _land.map["blocked"][0]
	var x_rail: float = (area[0] + area[2]) / 2.0 * Rules.STEP_X
	var top_rail: float = area[3] * Rules.STEP_Y - 2.6
	poly.block(Vector3(3.6, 0.5, front - _back + 60.0), Vector3(x_rail, top_rail - 0.25, (front + _back - 60.0) / 2.0), Color(0.42, 0.44, 0.5))
	for s: float in [-1.0, 1.0]:
		poly.block(Vector3(0.12, 0.14, front - _back + 60.0), Vector3(x_rail + s * 0.7, top_rail + 0.05, (front + _back - 60.0) / 2.0), Color(0.75, 0.76, 0.8))
		poly.block(Vector3(0.14, 0.45, front - _back + 60.0), Vector3(x_rail + s * 1.75, top_rail + 0.15, (front + _back - 60.0) / 2.0), Color(0.32, 0.5, 0.48))
	var pier := _back - 58.0
	while pier < front:
		poly.cone(0.7, 0.6, top_rail - street, Vector3(x_rail, street - 0.4, pier), Color(0.46, 0.47, 0.52), 8)
		pier += 9.0
	poly.commit(_world)
	for train in 2:
		for i in 4:
			var car := Poly.new()
			var light := Poly.new()
			car.block(Vector3(2.4, 1.9, 5.6), Vector3(0, 1.15, 0), Color(0.95, 0.76, 0.2) if train == 0 else Color(0.85, 0.3, 0.28))
			car.block(Vector3(2.2, 0.16, 5.4), Vector3(0, 2.15, 0), Color(0.85, 0.85, 0.9))
			car.block(Vector3(2.46, 0.3, 5.64), Vector3(0, 0.5, 0), Color(0.24, 0.25, 0.32))
			for s: float in [-1.0, 1.0]:
				for k in 3:
					light.block(Vector3(0.05, 0.7, 1.3), Vector3(s * 1.21, 1.45, -1.75 + k * 1.75), Color(1.0, 0.92, 0.68))
				light.block(Vector3(1.7, 0.7, 0.05), Vector3(0, 1.45, s * 2.81), Color(1.0, 0.92, 0.68))
			_ride(car, light, Vector3(x_rail, top_rail, 0), _back - 58.0, front + 24.0, 9.0, train * 62.0 + i * 6.0)
	for i in 14: # Autos tief unten
		var car := Poly.new()
		var light := Poly.new()
		car.block(Vector3(1.6, 0.6, 3.2), Vector3(0, 0.5, 0), _pick([Color(0.9, 0.3, 0.3), Color(0.95, 0.95, 0.98), Color(0.3, 0.5, 0.9), Color(1.0, 0.8, 0.2)]))
		car.block(Vector3(1.4, 0.5, 1.7), Vector3(0, 1.0, -0.2), Color(0.2, 0.24, 0.32))
		var there := i % 2 == 0
		light.block(Vector3(1.3, 0.2, 0.05), Vector3(0, 0.55, 1.62), Color(1.0, 0.95, 0.75) if there else Color(1.0, 0.2, 0.15))
		var x := _span * (0.28 if there else 0.72)
		if there:
			_ride(car, light, Vector3(x, street - 0.35, 0), _back - 60.0, front, 7.0, i * 11.0)
		else:
			_ride(car, light, Vector3(x, street - 0.35, 0), front, _back - 60.0, 7.0, i * 11.0)
	_birds(3, 6.0)


## Haus mit Fensterreihen: at.x/z Mitte, size Maße, foot Fuß. side: Seite der Schlucht (0 = nur Vorderseite).
func _tower(poly: Poly, at: Vector3, size: Vector3, foot: float, color: Color, side: float) -> void:
	poly.block(size, Vector3(at.x, foot + size.y / 2.0, at.z), color)
	poly.block(Vector3(size.x + 0.15, 0.35, size.z + 0.15), Vector3(at.x, foot + size.y - 0.4, at.z), color.lightened(0.18))
	var lit := Color(1.0, 0.8, 0.45)
	var dark := Color(0.24, 0.27, 0.4)
	var y := foot + size.y - 2.0
	while y > foot + 1.0:
		if side != 0.0: # zur Schlucht hin
			var n := maxi(1, int(size.z / 2.2))
			for i in n:
				var at_wall := Vector3(at.x - side * size.x / 2.0, y, at.z + (i - (n - 1) / 2.0) * 2.2)
				if _rng.randf() < 0.45:
					_glow.block(Vector3(0.08, 0.95, 1.1), at_wall, lit.darkened(_rng.randf_range(0.1, 0.4)))
				else:
					poly.block(Vector3(0.08, 0.95, 1.1), at_wall, dark)
		if at.z + size.z / 2.0 < _back - 10.0: # Vorderseite, sonst nie zu sehen
			var n := maxi(1, int(size.x / 2.0))
			for i in n:
				var at_wall := Vector3(at.x + (i - (n - 1) / 2.0) * 2.0, y, at.z + size.z / 2.0)
				if _rng.randf() < 0.42:
					_glow.block(Vector3(1.0, 0.95, 0.08), at_wall, lit.darkened(_rng.randf_range(0.1, 0.4)))
				else:
					poly.block(Vector3(1.0, 0.95, 0.08), at_wall, dark)
		y -= 2.1


func _roof_stuff(poly: Poly, at: Vector3) -> void:
	match _rng.randi() % 3:
		0: # Wasserturm
			for x: float in [-0.7, 0.7]:
				for z: float in [-0.7, 0.7]:
					poly.block(Vector3(0.14, 1.5, 0.14), at + Vector3(x, 0.75, z), Color(0.3, 0.28, 0.3))
			poly.cone(1.15, 1.1, 1.8, at + Vector3(0, 1.4, 0), Color(0.56, 0.38, 0.27), 9)
			poly.cone(1.3, 0.0, 0.8, at + Vector3(0, 3.2, 0), Color(0.4, 0.27, 0.22), 9)
		1: # Antenne
			poly.cone(0.12, 0.05, 4.5, at, Color(0.7, 0.7, 0.76), 5)
			for k in 3:
				poly.block(Vector3(1.4 - k * 0.35, 0.06, 0.06), at + Vector3(0, 2.4 + k * 0.7, 0), Color(0.7, 0.7, 0.76))
			_glow.block(Vector3(0.2, 0.2, 0.2), at + Vector3(0, 4.6, 0), Color(1.0, 0.2, 0.15))
		_: # Treppenhaus
			poly.block(Vector3(2.6, 2.0, 2.2), at + Vector3(0, 1.0, 0), Color(0.6, 0.58, 0.62))
			poly.block(Vector3(0.9, 1.5, 0.08), at + Vector3(0, 0.75, 1.12), Color(0.3, 0.42, 0.5))


# --- Zuckerland --------------------------------------------------------------------------------------------

func _candy() -> void:
	_peaks(8, Color(0.98, 0.72, 0.84), Color(1.0, 0.98, 0.96), 38.0)
	var poly := Poly.new()
	var sweets := [Color(1.0, 0.35, 0.5), Color(0.4, 0.8, 1.0), Color(1.0, 0.82, 0.3), Color(0.55, 0.9, 0.5), Color(0.76, 0.5, 1.0)]
	for i in 92:
		var at := _spot(1.8)
		match i % 4:
			0, 1: _lollipop(poly, at, _rng.randf_range(2.4, 5.2), _pick(sweets))
			2: # Zuckertanne mit Guss
				var h := _rng.randf_range(2.4, 4.6)
				_pine(poly, at, h, Color(0.42, 0.82, 0.66))
				poly.cone(h * 0.13, 0.0, h * 0.2, at + Vector3(0, h * 0.84, 0), Color.WHITE, 7)
			_: # Zuckerstange
				var h := _rng.randf_range(1.6, 3.0)
				for k in 6:
					poly.cone(0.14, 0.14, h / 6.0, at + Vector3(0, k * h / 6.0, 0), Color(0.95, 0.22, 0.28) if k % 2 == 0 else Color.WHITE, 7)
				for k in 4:
					var a := PI * k / 3.0
					poly.rock(Vector3.ONE * 0.19, at + Vector3(0.32 - cos(a) * 0.32, h + sin(a) * 0.32, 0), Color(0.95, 0.22, 0.28) if k % 2 == 0 else Color.WHITE, _rng, 0.04, 6)
	for i in 60:
		var at := _low_spot()
		if i % 2 == 0: # Gummidrops
			poly.cone(0.27, 0.16, 0.36, at, _pick(sweets), 8)
		else: # Streusel
			for k in 5:
				poly.block(Vector3(0.24, 0.07, 0.07), at + Vector3(_rng.randf_range(-0.8, 0.8), 0.13, _rng.randf_range(-0.5, 0.5)), _pick(sweets), Vector3(0, _rng.randf() * TAU, 0))
	_gingerbread(poly, _on_top(1.0, 8.5, _back - 12.0), sweets)
	for i in 5: # Eistüten, kopfüber im Boden
		var at := _on_top(-1.0 if i % 2 == 0 else 1.0, _rng.randf_range(14.0, 24.0), _back - 18.0 - i * 7.0)
		poly.cone(0.3, 1.5, 3.4, at, Color(0.88, 0.62, 0.32), 9)
		for k in 3:
			poly.rock(Vector3.ONE * (1.6 - k * 0.3), at + Vector3(0, 3.9 + k * 1.4, 0), [Color(1.0, 0.62, 0.75), Color(1.0, 0.95, 0.8), Color(0.5, 0.3, 0.2)][(i + k) % 3], _rng, 0.06, 9)
	for i in 16: # Marshmallows und Kekse im Schokoladenfluss
		var at := Vector3(_rng.randf_range(1.5, _span - 1.5), _land.fluid_y - 0.1, _back - _rng.randf_range(3.0, 40.0))
		if i % 2 == 0:
			poly.cone(0.45, 0.45, 0.5, at, Color(1.0, 0.97, 0.97), 9)
		else:
			poly.cone(0.75, 0.72, 0.22, at, Color(0.8, 0.56, 0.32), 10)
	poly.commit(_world)
	_fall(Vector3(0.4, -0.1, _back - 10.0), Vector2(3.0, -_land.fluid_y), PI / 2.0)
	for i in 9: # Zuckerwatte am Himmel
		var cloud := Poly.new()
		var color := Color(1.0, 0.74, 0.87) if i % 2 == 0 else Color(0.76, 0.88, 1.0)
		for k in 4:
			var r := _rng.randf_range(1.2, 2.2)
			cloud.rock(Vector3(r * 1.4, r * 0.8, r), Vector3(k * 1.8 - 2.7, _rng.randf_range(-0.3, 0.4), 0), color, _rng, 0.1, 8)
		var node := cloud.commit(_world, false)
		node.position = Vector3(lerpf(-34.0, _span + 34.0, i / 8.0), _rng.randf_range(8.0, 15.0), _back - _rng.randf_range(26.0, 50.0))
		_movers.append([node, node.position, "drift", i * 0.9])


func _lollipop(poly: Poly, at: Vector3, h: float, color: Color) -> void:
	poly.cone(h * 0.025, h * 0.025, h * 0.75, at, Color.WHITE, 5)
	var r := h * 0.24
	var middle := at + Vector3(0, h * 0.75 + r * 0.6, 0)
	for k in 3: # Scheiben von vorn: außen bunt, innen weiß, Mitte bunt
		var wide := r * (1.0 - k * 0.33)
		poly.cone(wide, wide, 0.2 + k * 0.1, middle + Vector3(0, 0, -0.1 - k * 0.05), color if k != 1 else Color(1.0, 0.98, 0.98), 11, Vector3(PI / 2.0, 0, 0))


func _gingerbread(poly: Poly, at: Vector3, sweets: Array) -> void:
	var dough := Color(0.74, 0.46, 0.25)
	poly.block(Vector3(5.0, 3.0, 4.2), at + Vector3(0, 1.5, 0), dough)
	for s: float in [-1.0, 1.0]:
		poly.block(Vector3(3.7, 0.35, 4.9), at + Vector3(s * 1.45, 3.95, 0), Color(1.0, 0.97, 0.97), Vector3(0, 0, -s * 0.72))
		for k in 8: # Drops auf dem Dach
			var t := 0.2 + (k % 4) * 0.22
			poly.rock(Vector3.ONE * 0.22, at + Vector3(s * 3.0 * t, 5.35 - t * 2.55, -1.4 + (k / 4) * 2.8), sweets[k % 5], _rng, 0.05, 6)
	for z: float in [-2.1, 2.1]: # Giebel
		var a := at + Vector3(-2.5, 3.0, z)
		var b := at + Vector3(2.5, 3.0, z)
		var top := at + Vector3(0, 5.2, z)
		if z > 0.0:
			poly.tri(a, top, b, dough)
		else:
			poly.tri(b, top, a, dough)
	poly.block(Vector3(1.1, 1.9, 0.12), at + Vector3(0, 0.95, 2.14), Color(0.95, 0.3, 0.42))
	for x: float in [-1.65, 1.65]:
		poly.block(Vector3(1.0, 1.0, 0.08), at + Vector3(x, 1.8, 2.12), Color(1.0, 0.97, 0.97))
		_glow.block(Vector3(0.75, 0.75, 0.1), at + Vector3(x, 1.8, 2.14), Color(1.0, 0.85, 0.5))


# --- Mond ---------------------------------------------------------------------------------------------------

func _moon() -> void:
	var poly := Poly.new()
	var grey: Color = _land.look["rock"][0]
	for i in 11: # runde graue Berge
		var r := _rng.randf_range(9.0, 17.0)
		poly.rock(Vector3(r * 1.3, r * 0.75, r), Vector3(lerpf(-72.0, _span + 72.0, i / 10.0), -5.0, _back - 74.0 - (i % 3) * 7.0), grey.darkened(0.12), _rng, 0.13, 10)
	for i in 34:
		_crater(poly, _spot(3.0), _rng.randf_range(0.9, 2.6))
	for i in 40:
		var at := _spot(1.4)
		var r := _rng.randf_range(0.4, 1.4)
		poly.rock(Vector3(r, r * 0.75, r), at, grey.lightened(_rng.randf_range(0.0, 0.1)), _rng)
	for i in 46:
		var at := _low_spot()
		if i % 3 == 0:
			_crater(poly, at, _rng.randf_range(0.35, 0.6))
		else:
			poly.rock(Vector3(0.3, 0.2, 0.26), at, grey, _rng)
	for i in 22: # Steine und kleine Krater am Grund
		var at := Vector3(_rng.randf_range(2.5, _span - 2.5), _land.fluid_y + 0.05, _rng.randf_range(_back - 45.0, _front + 6.0))
		if i % 2 == 0:
			_crater(poly, at, _rng.randf_range(0.6, 1.5))
		else:
			poly.rock(Vector3(0.6, 0.45, 0.55), at, grey, _rng)
	_lander(poly, _on_top(-1.0, 7.0, _back - 9.0))
	_dome(poly, _on_top(1.0, 9.0, _back - 13.0))
	_dome(poly, _on_top(1.0, 17.0, _back - 19.0))
	# Fahne
	var flag := _on_top(-1.0, 2.8, _back - 5.5)
	poly.cone(0.05, 0.05, 2.8, flag, Color(0.9, 0.9, 0.95), 5)
	poly.block(Vector3(1.5, 0.9, 0.05), flag + Vector3(0.78, 2.3, 0), Color(0.62, 0.36, 1.0))
	poly.block(Vector3(1.5, 0.2, 0.07), flag + Vector3(0.78, 2.3, 0), Color(1.0, 0.8, 0.3))
	poly.commit(_world)
	# Erde und Sterne leuchten, der Himmel bleibt schwarz
	var earth := Vector3(_span / 2.0 - 13.0, 21.0, _back - 100.0)
	_glow.rock(Vector3.ONE * 6.2, earth, Color(0.16, 0.36, 0.72), _rng, 0.0, 18)
	for i in 9:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(0.5, 4.4)
		_glow.rock(Vector3(_rng.randf_range(0.9, 1.9), _rng.randf_range(0.5, 1.2), 0.6), earth + Vector3(cos(a) * r, sin(a) * r, sqrt(maxf(36.0 - r * r, 0.0)) + 0.1),
				Color(0.22, 0.52, 0.26) if i % 3 > 0 else Color(0.78, 0.82, 0.86), _rng, 0.22, 7)
	for i in 240:
		var at := Vector3(_rng.randf_range(-105.0, _span + 105.0), _rng.randf_range(2.0, 62.0), _back - 112.0)
		_glow.block(Vector3.ONE * _rng.randf_range(0.12, 0.36), at, Color(1.0, 1.0, 1.0).lerp(_pick([Color(0.7, 0.8, 1.0), Color(1.0, 0.85, 0.65)]), 0.5), Vector3(0, 0, PI / 4.0))


## Ringwall mit dunkler Mulde.
func _crater(poly: Poly, at: Vector3, r: float) -> void:
	var color: Color = _land.look["top"]
	const SIDES := 11
	for i in SIDES:
		var a := TAU * i / SIDES
		var b := TAU * (i + 1) / SIDES
		var ring := func(angle: float, radius: float, y: float) -> Vector3: return at + Vector3(cos(angle) * radius, y, sin(angle) * radius)
		var high := r * 0.22 + 0.12
		poly.quad(ring.call(a, r * 0.8, high), ring.call(b, r * 0.8, high), ring.call(b, r * 1.25, 0.0), ring.call(a, r * 1.25, 0.0), color.lightened(0.08))
		poly.quad(ring.call(a, r * 0.45, 0.13), ring.call(b, r * 0.45, 0.13), ring.call(b, r * 0.8, high), ring.call(a, r * 0.8, high), color.darkened(0.3))
		poly.tri(ring.call(a, r * 0.45, 0.13), at + Vector3(0, 0.13, 0), ring.call(b, r * 0.45, 0.13), color.darkened(0.38))


func _lander(poly: Poly, at: Vector3) -> void:
	var gold := Color(0.95, 0.72, 0.25)
	poly.cone(1.6, 1.6, 1.1, at + Vector3(0, 1.2, 0), gold, 8)
	poly.cone(1.15, 0.8, 1.5, at + Vector3(0, 2.3, 0), Color(0.86, 0.87, 0.92), 8)
	poly.cone(0.5, 0.8, 0.6, at + Vector3(0, 0.6, 0), Color(0.3, 0.3, 0.35), 8)
	for k in 4:
		var a := PI / 4.0 + k * PI / 2.0
		var foot := at + Vector3(cos(a) * 2.6, 0.1, sin(a) * 2.6)
		Anker.limb(poly, foot, at + Vector3(cos(a) * 1.4, 2.0, sin(a) * 1.4), 0.09, 0.09, Color(0.75, 0.76, 0.8), 5)
		poly.cone(0.42, 0.36, 0.12, foot, gold, 8)
	_glow.block(Vector3(0.6, 0.45, 0.06), at + Vector3(0, 3.0, 0.98), Color(0.5, 0.85, 1.0))
	poly.cone(0.04, 0.04, 1.2, at + Vector3(0.3, 3.8, 0), Color(0.8, 0.8, 0.85), 4)
	poly.cone(0.1, 0.5, 0.25, at + Vector3(0.3, 4.9, 0), Color(0.9, 0.9, 0.95), 9)


func _dome(poly: Poly, at: Vector3) -> void:
	poly.cone(3.0, 3.0, 0.7, at, Color(0.82, 0.83, 0.88), 14)
	poly.rock(Vector3(2.8, 2.6, 2.8), at + Vector3(0, 0.6, 0), Color(0.88, 0.9, 0.96), _rng, 0.0, 14)
	for k in 5:
		var a := PI * (k + 0.5) / 5.0
		_glow.block(Vector3(0.7, 0.5, 0.1), at + Vector3(cos(a) * 2.75, 1.25, sin(a) * 2.75), Color(0.55, 0.85, 1.0), Vector3(0, PI / 2.0 - a, 0))
	poly.block(Vector3(1.5, 1.6, 1.4), at + Vector3(-0.6, 0.8, 2.9), Color(0.72, 0.74, 0.8))
	_glow.block(Vector3(0.8, 1.1, 0.06), at + Vector3(-0.6, 0.75, 3.62), Color(1.0, 0.75, 0.35))


# --- Marmorküste --------------------------------------------------------------------------------------------

func _coast() -> void:
	_sea()
	var poly := Poly.new()
	for i in 80:
		var at := _spot(1.8)
		if i % 2 == 0: # Zypresse
			var h := _rng.randf_range(3.0, 6.0)
			poly.cone(h * 0.04, h * 0.04, h * 0.15, at, Color(0.42, 0.32, 0.22), 5)
			poly.cone(h * 0.11, h * 0.13, h * 0.3, at + Vector3(0, h * 0.12, 0), Color(0.2, 0.42, 0.24), 7)
			poly.cone(h * 0.13, 0.0, h * 0.6, at + Vector3(0, h * 0.42, 0), Color(0.22, 0.46, 0.26), 7)
		else: # Olivenbaum
			var h := _rng.randf_range(2.2, 3.4)
			Anker.limb(poly, at, at + Vector3(h * 0.1, h * 0.5, 0), h * 0.09, h * 0.06, Color(0.5, 0.42, 0.34), 6)
			for k in 3:
				poly.rock(Vector3(0.3, 0.2, 0.3) * h, at + Vector3(cos(k * 2.1) * 0.2, 0.62 + k * 0.08, sin(k * 2.1) * 0.2) * h, Color(0.5, 0.6, 0.38), _rng, 0.14, 7)
	var marble := Color(0.96, 0.94, 0.88)
	for i in 44:
		var at := _low_spot()
		match i % 4:
			0: poly.cone(0.3, 0.29, _rng.randf_range(0.3, 0.9), at, marble, 10) # Säulenstumpf
			1: poly.cone(0.27, 0.27, 0.9, at + Vector3(0, 0.27, 0), marble.darkened(0.05), 10, Vector3(PI / 2.0, _rng.randf() * TAU, 0))
			2: # Amphore
				poly.cone(0.1, 0.24, 0.32, at, Color(0.82, 0.45, 0.28), 8)
				poly.cone(0.24, 0.08, 0.26, at + Vector3(0, 0.32, 0), Color(0.86, 0.5, 0.32), 8)
				poly.cone(0.13, 0.13, 0.07, at + Vector3(0, 0.57, 0), Color(0.7, 0.36, 0.22), 8)
			_: _bush(poly, at, 0.32, Color(0.62, 0.5, 0.78)) # Lavendel
	_temple(poly, _on_top(-1.0, 9.0, _back - 13.0))
	# Weißes Dorf mit blauen Kuppeln am rechten Hang
	for i in 13:
		var at := _on_top(1.0, 2.5 + (i % 4) * 4.4 + _rng.randf_range(0.0, 1.0), _back - 7.5 - (i / 4) * 8.0 - (i % 2) * 2.4)
		var size := Vector3(_rng.randf_range(2.4, 3.6), _rng.randf_range(1.9, 3.6), 2.8)
		poly.block(size, at + Vector3(0, size.y / 2.0, 0), Color(0.98, 0.98, 0.99))
		poly.block(Vector3(size.x + 0.16, 0.2, size.z + 0.16), at + Vector3(0, size.y, 0), Color(0.9, 0.92, 0.95))
		if i % 3 == 0:
			poly.rock(Vector3(1.15, 1.1, 1.15), at + Vector3(0, size.y, 0), Color(0.14, 0.38, 0.82), _rng, 0.0, 11)
			poly.block(Vector3(0.07, 0.6, 0.07), at + Vector3(0, size.y + 1.35, 0), Color(1.0, 0.85, 0.4))
		poly.block(Vector3(0.65, 1.2, 0.07), at + Vector3(-size.x * 0.2, 0.6, 1.42), Color(0.16, 0.42, 0.82))
		poly.block(Vector3(0.5, 0.55, 0.07), at + Vector3(size.x * 0.25, size.y * 0.6, 1.42), Color(0.16, 0.42, 0.82))
	_river_rocks(poly, 20)
	# Felsinseln im Meer
	for i in 6:
		var r := _rng.randf_range(4.0, 9.0)
		poly.rock(Vector3(r * 1.5, r * 0.6, r), Vector3(-50.0 + i * 24.0, _land.fluid_y, _land.back_z - 26.0 - (i % 3) * 14.0), Color(0.72, 0.72, 0.62), _rng, 0.16, 9)
	poly.commit(_world)
	for i in 3:
		var boat := Poly.new()
		_sailboat(boat, Color(0.6, 0.36, 0.22), 5.5, _pick([Color(1.0, 0.98, 0.94), Color(0.92, 0.35, 0.28)]))
		var node := boat.commit(_world, false)
		node.scale = Vector3.ONE * 2.0
		node.rotation.y = 0.9
		node.position = Vector3(_span / 2.0 - 12.0 + i * 13.0, _land.fluid_y, _land.back_z - 6.0 - i * 8.0)
		_movers.append([node, node.position, "drift", i * 2.0])
	_birds(6, 7.0)


func _temple(poly: Poly, at: Vector3) -> void:
	var marble := Color(0.97, 0.95, 0.9)
	for k in 3:
		poly.block(Vector3(11.0 - k * 0.7, 0.35, 7.4 - k * 0.7), at + Vector3(0, 0.17 + k * 0.35, 0), marble.darkened(0.05 * (k % 2)))
	poly.block(Vector3(6.4, 3.8, 3.4), at + Vector3(0, 2.9, -0.4), marble.darkened(0.12))
	poly.block(Vector3(1.5, 2.8, 0.1), at + Vector3(0, 2.4, 1.32), Color(0.3, 0.24, 0.22))
	for i in 6:
		for z: float in [-2.7, 2.7]:
			var foot := at + Vector3(-4.25 + i * 1.7, 1.05, z)
			poly.cone(0.38, 0.32, 3.7, foot, marble, 10)
			poly.block(Vector3(0.95, 0.24, 0.95), foot + Vector3(0, 3.8, 0), marble)
	poly.block(Vector3(10.2, 0.7, 6.7), at + Vector3(0, 5.2, 0), marble)
	for z: float in [-3.35, 3.35]: # Giebel
		var a := at + Vector3(-5.4, 5.55, z)
		var b := at + Vector3(5.4, 5.55, z)
		var top := at + Vector3(0, 7.5, z)
		if z > 0.0:
			poly.tri(a, top, b, marble.darkened(0.05))
		else:
			poly.tri(b, top, a, marble.darkened(0.05))
	for s: float in [-1.0, 1.0]:
		poly.block(Vector3(5.9, 0.25, 7.2), at + Vector3(s * 2.75, 6.6, 0), Color(0.84, 0.46, 0.32), Vector3(0, 0, -s * 0.345))
