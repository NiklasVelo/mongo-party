extends Node3D
## Details auf den Straßen rund um das Flakgelände: Gehwegplatten, Bordsteine, Schlaglöcher mit aufgeworfenem Pflaster,
## verbogene Gleise, ausgebrannte Autos und ein Bus, Kanaldeckel, Koffer, Handkarren, Pumpen, Schilder und Splitt.
## Belag: pflaster.gdshader (in berlin.gd). Fahrzeuge sind eigene Entwürfe. Feste Saat, nur Optik.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const CURB := Color(0.36, 0.35, 0.33)
const COBBLE := Color(0.24, 0.24, 0.26)
const RUST := Color(0.25, 0.15, 0.1)
const BURNT := Color(0.085, 0.078, 0.075)
const IRON := Color(0.16, 0.14, 0.135)

var _rng := RandomNumberGenerator.new()


func build() -> void:
	_rng.seed = 2701
	_pavements()
	_holes()
	_rails()
	_vehicles()
	_things()
	_grit()


## Frei von Tor, Straßenbahn und Barrikade?
static func _free(p: Vector3) -> bool:
	return not (p.x > 50.0 and p.x < 78.0 and p.z > 72.0 and p.z < 144.0) and p.distance_to(Vector3(67, 0, -34)) > 7.5 \
			and p.distance_to(Vector3(136, 0, 92)) > 7.5 and absf(p.z + 72.0) > 3.0


func _pavements() -> void:
	var slabs: Array = []
	var curbs: Array = []
	var z := -200.0
	while z < 260.0: # Straße am Gelände, beide Seiten
		if _free(Vector3(66, 0, z)):
			for side: float in [-1.0, 1.0]:
				for k in 2:
					if _rng.randf() < 0.86:
						var lift := _rng.randf_range(0.0, 0.05) + (_rng.randf_range(0.05, 0.2) if _rng.randf() < 0.08 else 0.0)
						slabs.append(Transform3D(Basis.from_euler(Vector3(lift * 1.4, _rng.randf_range(-0.03, 0.03), _rng.randf_range(-0.03, 0.03))),
								Vector3(66.0 + side * (10.4 - k * 1.02), 0.16 + lift, z)))
				if _rng.randf() < 0.9:
					curbs.append(Transform3D(Basis.from_euler(Vector3(0, _rng.randf_range(-0.05, 0.05), 0)), Vector3(66.0 + side * 8.75, 0.15, z)))
		z += 1.02
	var along_x := Basis(Vector3.UP, PI / 2.0)
	for i in 300: # Bordsteine an der Chaussee und an den Linden
		for side: float in [-1.0, 1.0]:
			if _rng.randf() < 0.85:
				curbs.append(Transform3D(along_x.rotated(Vector3.UP, _rng.randf_range(-0.06, 0.06)), Vector3(38.0 - i * 1.02, 0.17, 108.0 + side * 16.6)))
			if _rng.randf() < 0.85:
				curbs.append(Transform3D(along_x, Vector3(190.0 + i * 1.02, 0.17, 108.0 + side * 8.5)))
	var slab := LowPoly.new(800)
	slab.block(Vector3(0.98, 0.14, 0.98), Vector3.ZERO, Color(0.34, 0.32, 0.3))
	_many(_mesh_of(slab), slabs, 190.0)
	var curb := LowPoly.new(801)
	curb.block(Vector3(0.26, 0.26, 0.98), Vector3.ZERO, CURB)
	_many(_mesh_of(curb), curbs, 190.0)


## Bombentrichter in der Straße: dunkle Mulde, Kranz aus Pflastersteinen, gebrochenes Rohr.
func _holes() -> void:
	var poly := LowPoly.new(810)
	var places: Array = [[Vector3(63, 0, -8), 2.6], [Vector3(69, 0, 26), 1.9], [Vector3(62, 0, -56), 3.1], [Vector3(70, 0, -96), 2.4], [Vector3(61, 0, 58), 1.6],
			[Vector3(-18, 0, 103), 2.8], [Vector3(-62, 0, 114), 2.2], [Vector3(-108, 0, 104), 3.2], [Vector3(-160, 0, 112), 2.5],
			[Vector3(104, 0, 122), 2.6], [Vector3(150, 0, 112), 2.0], [Vector3(218, 0, 94), 2.8]]
	for i in places.size():
		var at: Vector3 = places[i][0]
		var r: float = places[i][1]
		poly.cone(r, r, 0.03, at + Vector3.UP * 0.16, Color(0.1, 0.085, 0.07), 14)
		poly.cone(r * 0.62, r * 0.62, 0.03, at + Vector3.UP * 0.18, Color(0.035, 0.032, 0.03), 12)
		for k in int(r * 26):
			var a := _rng.randf() * TAU
			var away := r * (0.92 + 0.55 * _rng.randf() * _rng.randf())
			var s := _rng.randf_range(0.16, 0.27)
			poly.block(Vector3(s, s * 0.85, s * 1.2), at + Vector3(cos(a) * away, 0.2 + 0.3 * maxf(0.0, 1.2 - away / r), sin(a) * away),
					COBBLE.lightened(_rng.randf_range(0.0, 0.15)), Vector3(_rng.randf_range(-0.9, 0.9), _rng.randf() * TAU, _rng.randf_range(-0.9, 0.9)))
		for k in 9:
			var a := TAU * k / 9.0
			poly.rock(Vector3(r * 0.32, 0.22, r * 0.26), at + Vector3(cos(a), 0.05, sin(a)) * r * 1.03, Color(0.2, 0.17, 0.135), 0.35, 6)
		if i % 2 == 0:
			_beam(poly, at + Vector3(-r * 0.8, 0.2, 0.3), at + Vector3(r * 0.35, 0.42, -0.2), 0.24, RUST)
	poly.commit(self)


func _rails() -> void:
	var poly := LowPoly.new(820)
	for spot: Array in [[Vector3(63.5, 0.1, -13), 1.0], [Vector3(65.0, 0.1, -13), 0.7], [Vector3(68.5, 0.1, 21), 1.3], [Vector3(64.3, 0.1, -62), 0.9]]:
		var last: Vector3 = spot[0]
		for k in range(1, 9): # hochgebogenes Schienenende
			var t := k / 8.0
			var p: Vector3 = spot[0] + Vector3(sin(t * 2.0) * 0.8, t * t * 2.3 * spot[1], t * 4.6)
			_beam(poly, last, p, 0.1, Color(0.27, 0.22, 0.19))
			last = p
	for at: Vector3 in [Vector3(64, 0, 4), Vector3(68, 0, -20), Vector3(65, 0, 46), Vector3(66, 0, -84), Vector3(-40, 0, 110), Vector3(118, 0, 108)]:
		poly.cone(0.42, 0.42, 0.05, at + Vector3.UP * 0.12, IRON, 14) # Kanaldeckel, jeder zweite offen
		if int(at.z) % 4 == 0:
			poly.cone(0.42, 0.42, 0.03, at + Vector3(0.75, 0.13, 0.3), IRON.lightened(0.06), 14)
			poly.cone(0.36, 0.36, 0.03, at + Vector3.UP * 0.16, Color(0.01, 0.01, 0.01), 14)
	poly.commit(self)


# --- Fahrzeuge ---------------------------------------------------------------------------------------

func _vehicles() -> void:
	var cars: Array = [[Vector3(60, 0, 12), 0.3, 0], [Vector3(71, 0, 4), 2.9, 1], [Vector3(60.5, 0, -44), -0.2, 2], [Vector3(71, 0, -62), 1.2, 0], [Vector3(70, 0, 48), 0.1, 1],
			[Vector3(-46, 0, 98), 1.5, 2], [Vector3(-88, 0, 119), 1.9, 0], [Vector3(-134, 0, 99), 1.4, 1], [Vector3(90, 0, 112), 0.8, 2], [Vector3(162, 0, 122), 2.2, 0]]
	for i in cars.size():
		var poly := LowPoly.new(830 + i)
		_car(poly, cars[i][2], [Color(0.2, 0.23, 0.25), Color(0.27, 0.19, 0.15), Color(0.22, 0.24, 0.18), Color(0.25, 0.24, 0.22)][i % 4])
		_place(poly, cars[i][0], cars[i][1], 0.06 * (i % 3 - 1))
	var bus := LowPoly.new(850)
	_bus(bus)
	_place(bus, Vector3(-70, 0, 105), 1.42, 0.1)


func _place(poly: LowPoly, at: Vector3, turn: float, lean: float) -> void:
	var node := Node3D.new()
	node.position = at + Vector3.UP * 0.1
	node.rotation = Vector3(0, turn, lean)
	add_child(node)
	poly.commit(node)


## Ausgebrannter Wagen. shape: 0 Limousine, 1 aufs Dach gerollt, 2 offener Wagen mit Kofferraumklappe
func _car(poly: LowPoly, shape: int, paint: Color) -> void:
	var skin := paint.lerp(BURNT, 0.45)
	var over := Transform3D(Basis(Vector3.BACK, PI - 0.15), Vector3(0, 1.55, 0)) if shape == 1 else Transform3D.IDENTITY
	var part := func(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO) -> void:
		poly.box(size, over * Transform3D(Basis.from_euler(turn), at), color)
	part.call(Vector3(1.35, 0.25, 3.7), Vector3(0, 0.42, 0), RUST)
	part.call(Vector3(0.95, 0.5, 1.4), Vector3(0, 0.82, -1.15), skin, Vector3(0.05, 0, 0))
	part.call(Vector3(0.8, 0.62, 0.08), Vector3(0, 0.78, -1.88), IRON)
	for k in 5: # Kühlergrill
		part.call(Vector3(0.05, 0.5, 0.05), Vector3((k - 2) * 0.15, 0.78, -1.94), Color(0.3, 0.28, 0.26))
	part.call(Vector3(1.4, 0.6, 1.9), Vector3(0, 0.82, 0.55), skin)
	for sx: float in [-1.0, 1.0]:
		part.call(Vector3(0.34, 0.08, 1.2), Vector3(sx * 0.72, 0.86, -1.15), skin.darkened(0.15), Vector3(0.12, 0, 0)) # Kotflügel
		part.call(Vector3(0.34, 0.08, 1.0), Vector3(sx * 0.76, 0.84, 1.25), skin.darkened(0.15), Vector3(-0.1, 0, 0))
		part.call(Vector3(0.24, 0.05, 1.2), Vector3(sx * 0.8, 0.45, 0.05), IRON)
		part.call(Vector3(0.18, 0.18, 0.16), Vector3(sx * 0.5, 0.98, -1.8), Color(0.35, 0.33, 0.3))
		for z: float in [-1.2, 1.25]:
			if sx > 0.0 and z > 0.0 and shape == 0:
				continue # Rad fehlt
			var hub := over * Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(sx * 0.72 + 0.09, 0.36, z))
			for k in 10:
				var a := TAU * k / 10.0
				poly.box(Vector3(0.18, 0.17, 0.24), over * Transform3D(Basis(Vector3.RIGHT, -a), Vector3(sx * 0.72, 0.36, z) + Vector3(0, sin(a), cos(a)) * 0.29), Color(0.05, 0.05, 0.05))
			poly.box(Vector3(0.3, 0.12, 0.3), hub, RUST)
		if shape != 2:
			for z: float in [-0.35, 0.5, 1.35]:
				part.call(Vector3(0.07, 0.62, 0.07), Vector3(sx * 0.63, 1.4, z), BURNT, Vector3(0.12 if z < 0.0 else 0.0, 0, 0))
	if shape != 2:
		part.call(Vector3(1.36, 0.07, 1.85), Vector3(0, 1.72, 0.5), skin, Vector3(0, 0, 0.04))
		part.call(Vector3(0.05, 0.75, 0.85), Vector3(0.98, 0.95, 0.3), skin.darkened(0.1), Vector3(0, 0.9, 0)) # offene Tür
	else:
		part.call(Vector3(1.2, 0.06, 0.8), Vector3(0, 1.45, 1.75), skin, Vector3(-1.1, 0, 0))
		part.call(Vector3(1.25, 0.4, 0.06), Vector3(0, 1.3, -0.4), IRON, Vector3(0.35, 0, 0))
	for k in 2:
		part.call(Vector3(1.1, 0.5, 0.12), Vector3(0, 1.05, 0.1 + k * 0.85), Color(0.12, 0.095, 0.08), Vector3(-0.15, 0, 0))
	for k in 5: # Durchschüsse
		part.call(Vector3(0.09, 0.09, 0.09), Vector3(0.68 * (1 if k % 2 else -1), 0.65 + 0.08 * k, -0.1 + 0.3 * k), Color(0.01, 0.01, 0.01))


## Doppeldeckerbus, das Oberdeck ist zur Hälfte eingestürzt.
func _bus(poly: LowPoly) -> void:
	var skin := Color(0.36, 0.31, 0.19).lerp(BURNT, 0.4)
	poly.block(Vector3(2.3, 0.4, 8.6), Vector3(0, 0.75, 0), IRON)
	poly.block(Vector3(1.6, 0.9, 1.3), Vector3(0, 1.3, -4.8), skin)
	for sx: float in [-1.0, 1.0]:
		poly.block(Vector3(0.1, 0.9, 8.4), Vector3(sx * 1.12, 1.35, 0), skin)
		poly.block(Vector3(0.1, 0.5, 8.4), Vector3(sx * 1.12, 2.95, 0), skin.darkened(0.1))
		for k in 8:
			poly.block(Vector3(0.1, 1.0, 0.14), Vector3(sx * 1.12, 2.3, (k - 3.5) * 1.15), BURNT)
			if k > 2:
				poly.block(Vector3(0.1, 1.2, 0.12), Vector3(sx * 1.1, 3.75, (k - 3.5) * 1.15), BURNT, Vector3(0, 0, _rng.randf_range(-0.12, 0.12)))
		for z: float in [-3.2, 2.7]:
			poly.cone(0.5, 0.5, 0.3, Vector3(sx * 0.95 - 0.15, 0.5, z), Color(0.05, 0.05, 0.05), 14, Vector3(0, 0, -PI / 2.0))
	poly.block(Vector3(2.2, 0.12, 8.4), Vector3(0, 2.75, 0), Color(0.16, 0.13, 0.11))
	poly.block(Vector3(2.3, 0.12, 4.6), Vector3(0, 4.35, 1.9), skin, Vector3(0.04, 0, 0.05))
	poly.block(Vector3(2.2, 0.1, 2.8), Vector3(0.2, 3.3, -2.0), skin.darkened(0.2), Vector3(-0.5, 0.1, 0.2))
	for k in 12:
		poly.block(Vector3(0.85, 0.5, 0.1), Vector3(0.52 if k % 2 else -0.52, 1.7 if k < 6 else 3.15, (k % 6 - 1.0) * 1.05), Color(0.2, 0.14, 0.09), Vector3(-0.12, 0, 0))
	for k in 5: # Treppe am Heck
		poly.block(Vector3(0.7, 0.06, 0.3), Vector3(0.7, 1.0 + k * 0.38, 4.6 - k * 0.18), IRON)


# --- Kleinteile -----------------------------------------------------------------------------------------

func _things() -> void:
	var poly := LowPoly.new(860)
	for i in 44:
		var p := _street_point()
		var turn := _rng.randf() * TAU
		match i % 8:
			0, 1: _suitcase(poly, p, turn, i)
			2: _cart(poly, p, turn)
			3: # Verkehrsschild ohne Aufschrift, umgeknickt
				_beam(poly, p, p + Vector3(0.5, 1.9, 0.2), 0.07, IRON)
				poly.block(Vector3(0.7, 0.7, 0.04), p + Vector3(0.55, 2.1, 0.2), Color(0.5, 0.47, 0.4), Vector3(0.2, turn, 0.5))
			4: # Straßenpumpe
				poly.cone(0.26, 0.2, 1.3, p, Color(0.18, 0.24, 0.2), 9)
				poly.cone(0.24, 0.05, 0.4, p + Vector3.UP * 1.3, Color(0.18, 0.24, 0.2), 9)
				_beam(poly, p + Vector3(0, 0.95, 0), p + Vector3(cos(turn) * 0.5, 0.85, sin(turn) * 0.5), 0.1, IRON)
				_beam(poly, p + Vector3(0, 1.25, 0), p - Vector3(cos(turn) * 0.7, -0.6, sin(turn) * 0.7), 0.05, IRON)
			5: # Kabeltrommel
				for side: float in [-0.35, 0.35]:
					poly.cone(0.65, 0.65, 0.08, p + Vector3(side - 0.04, 0.68, 0), Color(0.29, 0.21, 0.14), 14, Vector3(0, 0, -PI / 2.0))
				poly.cone(0.32, 0.32, 0.6, p + Vector3(-0.3, 0.68, 0), BURNT, 10, Vector3(0, 0, -PI / 2.0))
			6: # Fahrrad
				for side: float in [-0.52, 0.52]:
					for k in 12:
						var a := TAU * k / 12.0
						var b := TAU * (k + 1) / 12.0
						var hub := Vector3(side, 0.08, 0)
						var ring := func(w: float) -> Vector3: return p + (hub + Vector3(cos(w), 0.1 * sin(w), sin(w)) * 0.34).rotated(Vector3.UP, turn)
						_beam(poly, ring.call(a), ring.call(b), 0.035, IRON)
				for bar: Array in [[Vector3(-0.52, 0.1, 0), Vector3(0, 0.14, 0.35)], [Vector3(0, 0.14, 0.35), Vector3(0.45, 0.14, 0.3)], [Vector3(0.52, 0.1, 0), Vector3(0.42, 0.16, 0.5)], [Vector3(-0.52, 0.1, 0), Vector3(-0.2, 0.16, 0.5)]]:
					_beam(poly, p + (bar[0] as Vector3).rotated(Vector3.UP, turn), p + (bar[1] as Vector3).rotated(Vector3.UP, turn), 0.04, RUST)
			7: # Stapel Pflastersteine
				for k in 12:
					poly.block(Vector3(0.24, 0.2, 0.3), p + Vector3((k % 3) * 0.28, 0.1 + (k / 6) * 0.21, (k / 3 % 2) * 0.34), COBBLE.lightened(0.05 * (k % 3)), Vector3(0, _rng.randf_range(-0.2, 0.2), 0))
	poly.commit(self)


func _street_point() -> Vector3:
	for attempt in 30:
		var p := Vector3(_rng.randf_range(56, 76), 0.1, _rng.randf_range(-110, 66))
		var pick := _rng.randf()
		if pick < 0.3:
			p = Vector3(_rng.randf_range(-180, 36), 0.12, _rng.randf_range(93, 123))
		elif pick < 0.5:
			p = Vector3(_rng.randf_range(82, 184), 0.15, _rng.randf_range(54, 162))
		if _free(p):
			return p
	return Vector3(60, 0.1, 30)


func _suitcase(poly: LowPoly, p: Vector3, turn: float, i: int) -> void:
	var leather: Color = [Color(0.3, 0.2, 0.13), Color(0.22, 0.2, 0.17), Color(0.33, 0.28, 0.18)][i % 3]
	poly.block(Vector3(0.75, 0.22, 0.48), p + Vector3.UP * 0.11, leather, Vector3(0, turn, 0))
	if i % 2: # aufgesprungen, Kleider quellen heraus
		poly.block(Vector3(0.75, 0.1, 0.48), p + Vector3(0, 0.36, 0) - Vector3(sin(turn), 0, cos(turn)) * 0.3, leather.lightened(0.05), Vector3(-1.2, turn, 0))
		for k in 3:
			poly.rock(Vector3(0.26, 0.09, 0.18), p + Vector3(_rng.randf_range(-0.5, 0.5), 0.2 if k == 0 else 0.05, _rng.randf_range(-0.5, 0.5)),
					[Color(0.42, 0.4, 0.36), Color(0.3, 0.33, 0.38), Color(0.4, 0.28, 0.26)][k], 0.4, 6)


func _cart(poly: LowPoly, p: Vector3, turn: float) -> void:
	var at := Transform3D(Basis.from_euler(Vector3(0.22, turn, 0.05)), p + Vector3.UP * 0.55)
	var wood := Color(0.28, 0.21, 0.14)
	poly.box(Vector3(1.0, 0.07, 1.7), at, wood)
	for sx: float in [-0.5, 0.5]:
		poly.box(Vector3(0.05, 0.35, 1.7), at * Transform3D(Basis(), Vector3(sx, 0.2, 0)), wood.darkened(0.12))
		poly.box(Vector3(0.06, 0.06, 1.3), at * Transform3D(Basis(), Vector3(sx * 0.8, 0.02, 1.4)), wood)
		for k in 10:
			var a := TAU * k / 10.0
			poly.box(Vector3(0.07, 0.07, 0.31), at * Transform3D(Basis(Vector3.RIGHT, a), Vector3(sx * 1.2, -0.08, 0) + Vector3(0, cos(a), sin(a)) * 0.45), IRON)
			if k % 2 == 0:
				poly.box(Vector3(0.05, 0.45, 0.05), at * Transform3D(Basis(Vector3.RIGHT, a), Vector3(sx * 1.2, -0.08, 0) + Vector3(0, cos(a), sin(a)) * 0.22), wood)
	poly.box(Vector3(0.7, 0.35, 0.6), at * Transform3D(Basis(Vector3.UP, 0.2), Vector3(0.05, 0.22, -0.3)), Color(0.33, 0.3, 0.24))
	poly.box(Vector3(0.5, 0.3, 0.5), at * Transform3D(Basis(Vector3.UP, -0.3), Vector3(-0.1, 0.2, 0.4)), Color(0.27, 0.19, 0.13))


## Splitt, lose Steine, Glas und Papier auf allen nahen Straßen.
func _grit() -> void:
	var stuff: Array = [[], [], []]
	for i in 3600:
		var p := _street_point()
		stuff[[0, 0, 1, 0, 2][i % 5]].append(Transform3D(Basis.from_euler(Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf() * TAU, _rng.randf_range(-0.3, 0.3))).scaled(Vector3.ONE * _rng.randf_range(0.6, 1.5)), p + Vector3.UP * 0.03))
	var stones := LowPoly.new(870)
	stones.block(Vector3(0.22, 0.17, 0.26), Vector3.ZERO, COBBLE)
	stones.block(Vector3(0.2, 0.11, 0.16), Vector3(0.35, 0, 0.12), Color(0.37, 0.33, 0.28), Vector3(0.4, 0.8, 0.2))
	stones.block(Vector3(0.12, 0.07, 0.13), Vector3(-0.1, 0, 0.35), Color(0.33, 0.2, 0.15), Vector3(0.2, 0.3, 0.6))
	_many(_mesh_of(stones), stuff[0], 95.0)
	var glass := LowPoly.new(871)
	for k in 5:
		glass.block(Vector3(0.1 + 0.03 * k, 0.01, 0.07), Vector3(sin(k * 2.2) * 0.3, 0.01, cos(k * 1.7) * 0.3), Color(0.42, 0.47, 0.48), Vector3(0.1 * k, k * 1.3, 0.05))
	_many(_mesh_of(glass), stuff[1], 70.0)
	var paper := LowPoly.new(872)
	paper.block(Vector3(0.21, 0.006, 0.3), Vector3.ZERO, Color(0.52, 0.5, 0.44))
	paper.block(Vector3(0.2, 0.006, 0.28), Vector3(0.4, 0.03, -0.2), Color(0.46, 0.43, 0.37), Vector3(0.3, 0.7, 0))
	_many(_mesh_of(paper), stuff[2], 80.0)


# --- Kleinkram ---------------------------------------------------------------------------------------------

func _beam(poly: LowPoly, a: Vector3, b: Vector3, thick: float, color: Color) -> void:
	var along := (b - a).normalized()
	var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
	poly.box(Vector3(thick, a.distance_to(b), thick), Transform3D(Basis(side, along, side.cross(along)), (a + b) / 2.0), color)


func _mesh_of(poly: LowPoly) -> Mesh:
	var node := poly.commit(self)
	var mesh := node.mesh
	node.queue_free()
	return mesh


func _many(mesh: Mesh, spots: Array, reach: float) -> void:
	var tiles := {}
	for t: Transform3D in spots:
		var key := Vector2i(floori(t.origin.x / 40.0), floori(t.origin.z / 40.0))
		if not tiles.has(key):
			tiles[key] = []
		tiles[key].append(t)
	for list: Array in tiles.values():
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.instance_count = list.size()
		for i in list.size():
			multi.set_instance_transform(i, list[i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		node.material_override = LowPoly.material()
		node.visibility_range_end = reach
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
