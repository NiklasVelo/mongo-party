extends Node3D
## Einzelne, detaillierte Ruinen für alles, was man vom Flakgelände aus nah sieht (berlin.gd ruft house() und street()):
## Fassade mit Fensterlöchern, Rahmenresten, Balkonen und Läden; wo sie fehlt, sieht man in die Zimmer mit Tapeten,
## Öfen und Möbeln. Dazu Brandmauern, verkohlte Dachstühle, Schornsteine und Schuttberge. Feste Saat, nur Optik.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const SOOT := Color(0.14, 0.125, 0.12)
const CHAR := Color(0.07, 0.06, 0.055)
const BRICK := Color(0.36, 0.21, 0.16)
const IRON := Color(0.17, 0.13, 0.12)
const GLOW := Color(0.95, 0.36, 0.08)
const PLASTER: Array[Color] = [Color(0.5, 0.44, 0.35), Color(0.44, 0.41, 0.37), Color(0.5, 0.37, 0.28), Color(0.4, 0.39, 0.36), Color(0.47, 0.45, 0.33)]
const PAPER: Array[Color] = [Color(0.4, 0.45, 0.36), Color(0.5, 0.36, 0.32), Color(0.36, 0.4, 0.48), Color(0.52, 0.46, 0.33), Color(0.44, 0.35, 0.42)]

var _rng := RandomNumberGenerator.new()
var _poly: LowPoly


## Haus um at, Front nach lokal +Z (turn dreht um die Hochachse). damage 0..1.
func house(at: Vector3, turn: float, size: Vector3, floors: int, seed_value: int, damage: float) -> void:
	_rng.seed = seed_value * 97 + 5
	_poly = LowPoly.new(seed_value)
	var h := size.y / floors
	var bays := maxi(3, roundi(size.x / 3.8))
	var w := size.x / bays
	var wall := PLASTER[seed_value % PLASTER.size()]
	# Höhe der Front je Achse (in Geschossen): ein Loch, dessen Lage die Saat bestimmt
	var hole := _rng.randf_range(0.15, 0.85) * bays
	var reach := bays * (0.18 + 0.4 * damage)
	var front: Array[int] = []
	for i in bays:
		var away := absf(i + 0.5 - hole)
		var top := floors if away > reach else int(floors * away / reach * 0.8)
		front.append(clampi(top - (1 if _rng.randf() < damage * 0.5 else 0), 0, floors))
	_shell(size, floors, h, wall, damage)
	for i in bays:
		var x := (i + 0.5) * w - size.x / 2.0
		for f in floors:
			var y := f * h
			if f < front[i]:
				_bay(Vector3(x, y, size.z / 2.0), w, h, f, floors, wall, seed_value)
			elif f == front[i]: # gezackter Rest über der letzten ganzen Achse
				for side: float in [-1.0, 1.0]:
					var rest := h * _rng.randf_range(0.1, 0.75)
					_box(Vector3(w * 0.24, rest, 0.6), Vector3(x + side * w * 0.38, y + rest / 2.0, size.z / 2.0), wall.lerp(BRICK, 0.55))
			_room(Vector3(x, y, 0), w, h, size.z, f, i, f >= front[i], damage)
	_roof(size, damage)
	var heap := hole * w - size.x / 2.0
	_rubble(Vector3(heap, 0, size.z / 2.0 + 2.5), reach * w * 0.95, 3.2 + 2.6 * damage)
	_rubble(Vector3(-heap, 0, size.z / 2.0 + 1.2), size.x * 0.3, 1.2)
	var node := Node3D.new()
	node.position = at
	node.rotation.y = turn
	add_child(node)
	_poly.commit(node)


## Rückwand und Brandmauern mit Giebel; oben ausgebrochen.
func _shell(size: Vector3, floors: int, h: float, wall: Color, damage: float) -> void:
	var steps := 7
	for side: float in [-1.0, 1.0]:
		for k in steps:
			var z := (k + 0.5) / steps * size.z - size.z / 2.0
			var gable := (1.0 - absf(z) / (size.z / 2.0)) * h * 1.1
			var top := size.y + gable - _rng.randf_range(0.0, damage) * h * 1.6
			_box(Vector3(0.6, top, size.z / steps + 0.02), Vector3(side * (size.x / 2.0 - 0.3), top / 2.0, z), BRICK.lerp(SOOT, _rng.randf_range(0.25, 0.6)))
		for f in range(1, floors): # Putzreste und Balkenköpfe des verschwundenen Nachbarn
			if _rng.randf() < 0.6:
				_box(Vector3(0.08, h * 0.7, size.z * 0.3), Vector3(side * (size.x / 2.0 + 0.03), f * h + h * 0.45, _rng.randf_range(-0.25, 0.25) * size.z),
						PAPER[_rng.randi() % PAPER.size()].lerp(SOOT, 0.35))
	var parts := 6
	for k in parts:
		var top := size.y * (1.0 - _rng.randf_range(0.0, damage) * 0.45)
		_box(Vector3(size.x / parts + 0.02, top, 0.5), Vector3((k + 0.5) / parts * size.x - size.x / 2.0, top / 2.0, -size.z / 2.0), wall.lerp(SOOT, 0.55))


## Eine Fensterachse eines Geschosses, pos = Mitte unten auf der Front.
func _bay(pos: Vector3, w: float, h: float, f: int, floors: int, wall: Color, style: int) -> void:
	var c := wall.lerp(SOOT, _rng.randf_range(0.12, 0.42))
	var light := wall.lerp(SOOT, 0.12)
	var ground := f == 0
	for side: float in [-1.0, 1.0]:
		_box(Vector3(w * 0.26, h, 0.6), pos + Vector3(side * w * 0.37, h / 2.0, 0), c)
	var sill := 0.12 if ground else 0.26
	_box(Vector3(w * 0.48, h * sill, 0.5), pos + Vector3(0, h * sill / 2.0, 0), c)
	_box(Vector3(w * 0.48, h * 0.17, 0.6), pos + Vector3(0, h * 0.915, 0), c)
	_box(Vector3(w, 0.28, 0.4), pos + Vector3(0, h - 0.14, 0.42), light)
	# Rußfahne über dem Fenster
	if _rng.randf() < 0.65:
		_box(Vector3(w * _rng.randf_range(0.3, 0.46), h * 0.2, 0.05), pos + Vector3(0, h * 0.91, 0.32), CHAR)
	# Rest des Fensterrahmens
	if _rng.randf() < 0.55:
		_box(Vector3(0.07, h * 0.55, 0.07), pos + Vector3(_rng.randf_range(-0.1, 0.1), h * 0.55, 0.05), CHAR, Vector3(0, 0, _rng.randf_range(-0.2, 0.2)))
		_box(Vector3(w * 0.46, 0.07, 0.07), pos + Vector3(0, h * 0.62, 0.05), CHAR, Vector3(0, 0, _rng.randf_range(-0.12, 0.12)))
	if _rng.randf() < 0.07:
		_box(Vector3(w * 0.46, h * 0.5, 0.06), pos + Vector3(0, h * 0.55, -1.2), GLOW, Vector3.ZERO, true)
	if ground:
		if style % 2 == 0: # Laden: zerrissener Markisenrahmen und leeres Schild
			_box(Vector3(w * 0.9, 0.5, 0.12), pos + Vector3(0, h * 0.93, 0.7), Color(0.2, 0.18, 0.14), Vector3(0, 0, _rng.randf_range(-0.1, 0.1)))
			for side: float in [-1.0, 1.0]:
				_box(Vector3(0.06, 0.06, 1.5), pos + Vector3(side * w * 0.4, h * 0.72, 1.1), IRON, Vector3(0.45, 0, 0))
		else: # Bossenquader
			for k in 3:
				_box(Vector3(w * 0.24, 0.07, 0.1), pos + Vector3(w * 0.37, h * (0.25 + 0.25 * k), 0.32), CHAR)
		return
	_box(Vector3(w * 0.58, 0.16, 0.4), pos + Vector3(0, h * 0.26, 0.4), light)
	if f < floors - 1: # Verdachung, jede dritte als Giebel
		if (f + style) % 3 == 0:
			for side: float in [-1.0, 1.0]:
				_box(Vector3(w * 0.34, 0.16, 0.4), pos + Vector3(side * w * 0.15, h * 0.93, 0.44), light, Vector3(0, 0, -side * 0.42))
		else:
			_box(Vector3(w * 0.62, 0.2, 0.45), pos + Vector3(0, h * 0.86, 0.42), light)
	else: # Hauptgesims mit Konsolen
		_box(Vector3(w, 0.45, 1.1), pos + Vector3(0, h - 0.1, 0.5), light)
		for k in 3:
			_box(Vector3(0.2, 0.35, 0.7), pos + Vector3((k - 1) * w * 0.33, h - 0.5, 0.5), c)
	if f < 3 and _rng.randf() < 0.24:
		_balcony(pos, w, h)
	for k in 2: # Einschüsse bis auf den Ziegel
		if _rng.randf() < 0.5:
			var hit := pos + Vector3((1.0 if _rng.randf() < 0.5 else -1.0) * w * 0.37, _rng.randf_range(0.15, 0.85) * h, 0.3)
			_box(Vector3(_rng.randf_range(0.2, 0.6), _rng.randf_range(0.2, 0.7), 0.06), hit, BRICK.darkened(0.2), Vector3(0, 0, _rng.randf()))


func _balcony(pos: Vector3, w: float, h: float) -> void:
	var sag := _rng.randf_range(0.0, 0.35)
	_box(Vector3(w * 0.8, 0.18, 1.2), pos + Vector3(0, h * 0.1 - sag * 0.4, 0.85), Color(0.3, 0.28, 0.25), Vector3(sag, 0, sag * 0.3))
	for k in 7:
		if _rng.randf() < 0.75:
			_box(Vector3(0.05, 0.95, 0.05), pos + Vector3((k - 3) * w * 0.12, h * 0.1 + 0.5 - sag, 1.4), IRON, Vector3(sag + _rng.randf_range(-0.2, 0.2), 0, _rng.randf_range(-0.2, 0.2)))
	_box(Vector3(w * 0.8, 0.06, 0.06), pos + Vector3(0, h * 0.1 + 1.0 - sag, 1.45), IRON, Vector3(0, 0, sag * 0.4))


## Zimmer hinter einer Achse: Decke mit Balken, Tapete, Trennwand; open = Front fehlt, dann mit Einrichtung.
func _room(pos: Vector3, w: float, h: float, depth: float, f: int, i: int, open: bool, damage: float) -> void:
	if f > 0 and _rng.randf() > damage * 0.45: # Boden dieses Geschosses, vorn abgebrochen
		var deep := depth * (_rng.randf_range(0.45, 0.8) if open else 0.93)
		var tilt := _rng.randf_range(0.0, 0.14) if open else 0.0
		_box(Vector3(w, 0.3, deep), pos + Vector3(0, 0, (deep - depth) / 2.0 + 0.3), Color(0.25, 0.2, 0.16), Vector3(tilt, 0, 0))
		if open:
			for k in 3: # herausragende Balkenköpfe
				_box(Vector3(0.2, 0.24, _rng.randf_range(0.8, 2.4)), pos + Vector3((k - 1) * w * 0.32, -0.1, deep - depth / 2.0 + 0.6), CHAR, Vector3(_rng.randf_range(0.0, 0.5), 0, 0))
	if not open:
		return
	var paper := PAPER[(f * 2 + i / 2) % PAPER.size()].lerp(SOOT, _rng.randf_range(0.1, 0.4))
	var back := -depth * 0.18
	if _rng.randf() < 0.85:
		var door := (i + f) % 3 == 0
		var tall := h * (1.0 if _rng.randf() < 0.7 else 0.6)
		for side: float in [-1.0, 1.0]:
			_box(Vector3(w * (0.34 if door else 0.5), tall, 0.2), pos + Vector3(side * w * (0.33 if door else 0.25), tall / 2.0, back), paper)
		if door:
			_box(Vector3(w * 0.33, tall * 0.25, 0.2), pos + Vector3(0, tall * 0.875, back), paper)
		_box(Vector3(w, 0.18, 0.24), pos + Vector3(0, 0.24, back + 0.02), Color(0.4, 0.37, 0.31))
	if i % 2 == 0:
		var cut := _rng.randf_range(0.5, 1.0)
		_box(Vector3(0.16, h * cut, depth * 0.42), pos + Vector3(-w / 2.0, h * cut / 2.0, back + depth * 0.2), paper.darkened(0.15))
	if f == 0:
		return
	var floor_y := pos + Vector3(0, 0.15, back + 0.8)
	match _rng.randi() % 7:
		0: # Kachelofen
			_box(Vector3(0.9, 2.0, 0.7), floor_y + Vector3(w * 0.3, 1.0, -0.2), Color(0.34, 0.42, 0.36))
			_box(Vector3(1.0, 0.15, 0.8), floor_y + Vector3(w * 0.3, 2.05, -0.2), Color(0.42, 0.48, 0.42))
			_box(Vector3(0.3, 0.3, 0.05), floor_y + Vector3(w * 0.3, 0.6, 0.17), CHAR)
		1: # Eisenbett
			_box(Vector3(1.9, 0.2, 0.9), floor_y + Vector3(0, 0.5, 0.2), Color(0.45, 0.42, 0.37), Vector3(0, 0, 0.08))
			for side: float in [-1.0, 1.0]:
				_box(Vector3(0.07, 1.1, 0.95), floor_y + Vector3(side * 0.98, 0.55, 0.2), IRON)
		2: # Schrank, Tür offen
			_box(Vector3(1.3, 2.1, 0.6), floor_y + Vector3(-w * 0.2, 1.05, 0), Color(0.27, 0.18, 0.12))
			_box(Vector3(0.06, 1.9, 0.6), floor_y + Vector3(-w * 0.2 + 0.65, 1.05, 0.55), Color(0.22, 0.15, 0.1), Vector3(0, 0.5, 0))
		3: # Tisch und umgefallener Stuhl
			_box(Vector3(1.3, 0.1, 0.8), floor_y + Vector3(0, 0.8, 0.5), Color(0.3, 0.21, 0.14))
			for side: float in [-1.0, 1.0]:
				_box(Vector3(0.09, 0.8, 0.7), floor_y + Vector3(side * 0.55, 0.4, 0.5), Color(0.25, 0.17, 0.11))
			_box(Vector3(0.45, 0.45, 0.08), floor_y + Vector3(1.0, 0.25, 0.9), Color(0.25, 0.17, 0.11), Vector3(0.4, 0.8, 0))
		4: # Badewanne
			_box(Vector3(1.6, 0.55, 0.75), floor_y + Vector3(0.1, 0.4, 0.2), Color(0.52, 0.52, 0.49), Vector3(0, 0, 0.1))
			_box(Vector3(1.4, 0.05, 0.55), floor_y + Vector3(0.1, 0.68, 0.2), CHAR, Vector3(0, 0, 0.1))
			_box(Vector3(0.05, h * 0.8, 0.05), floor_y + Vector3(1.1, h * 0.4, -0.5), IRON)
		5: # Bild und hängende Lampe
			_box(Vector3(0.8, 0.6, 0.06), pos + Vector3(w * 0.1, h * 0.6, back + 0.14), Color(0.42, 0.33, 0.17), Vector3(0, 0, 0.18))
			_box(Vector3(0.05, 1.0, 0.05), pos + Vector3(-w * 0.15, h - 0.6, back + 1.6), IRON, Vector3(0.12, 0, 0))
			_poly.cone(0.35, 0.08, 0.25, pos + Vector3(-w * 0.15, h - 1.3, back + 1.6), Color(0.38, 0.35, 0.28), 8)
	if _rng.randf() < 0.3: # Vorhang- oder Teppichfetzen über der Kante
		_box(Vector3(_rng.randf_range(0.5, 1.1), _rng.randf_range(1.0, 2.0), 0.05), pos + Vector3(_rng.randf_range(-0.3, 0.3) * w, -0.7, depth * 0.24), paper.lightened(0.05), Vector3(0.1, 0, 0.1))


## Verkohlter Dachstuhl, Schornsteine und Blechreste.
func _roof(size: Vector3, damage: float) -> void:
	var rise := size.z * 0.36
	var count := int(size.x / 1.9)
	for k in count:
		if _rng.randf() < 0.25 + damage * 0.5:
			continue
		var x := (k + 0.5) / count * size.x - size.x / 2.0
		for side: float in [-1.0, 1.0]:
			var part := _rng.randf_range(0.45, 1.0)
			var foot := Vector3(x, size.y, side * size.z * 0.48)
			_beam(foot, foot.lerp(Vector3(x, size.y + rise, 0), part), 0.24, CHAR)
		if _rng.randf() < 0.4:
			_beam(Vector3(x, size.y + rise * 0.5, -size.z * 0.24), Vector3(x, size.y + rise * 0.5, size.z * 0.24), 0.18, CHAR)
	for k in 3:
		var from := Vector3(_rng.randf_range(-0.45, 0.1) * size.x, size.y + rise * _rng.randf_range(0.3, 0.95), 0)
		_beam(from, from + Vector3(size.x * _rng.randf_range(0.15, 0.4), _rng.randf_range(-1.0, 0.4), 0), 0.2, CHAR)
	for k in 2 + int(size.x / 16.0): # Schornsteine stehen oft als Letztes
		var tall := rise * _rng.randf_range(0.9, 1.5)
		var at := Vector3(_rng.randf_range(-0.42, 0.42) * size.x, size.y + tall / 2.0 - 1.0, _rng.randf_range(-0.3, 0.1) * size.z)
		_box(Vector3(1.5, tall + 2.0, 0.8), at, BRICK.lerp(SOOT, 0.3))
		_box(Vector3(1.7, 0.25, 1.0), at + Vector3.UP * (tall / 2.0 + 0.9), BRICK.lerp(SOOT, 0.55))


## Schutthaufen: Ziegelbrocken, Balken, Träger, Putzplatten.
func _rubble(at: Vector3, reach: float, height: float) -> void:
	for k in int(16 + reach * 3.0):
		var side := _rng.randf_range(-1, 1)
		var up := height * (1.0 - absf(side)) * _rng.randf_range(0.0, 0.75)
		var r := _rng.randf_range(0.35, 1.25)
		_poly.rock(Vector3(r, r * 0.6, r * 0.85), at + Vector3(side * reach, up * 0.7, _rng.randf_range(-2.6, 3.4) * (1.0 - up / (height + 1.0))),
				[BRICK, PLASTER[k % 5], SOOT][k % 3].lerp(SOOT, _rng.randf_range(0.1, 0.45)), 0.35, 6)
	for k in int(6 + reach):
		var p := at + Vector3(_rng.randf_range(-1, 1) * reach, _rng.randf_range(0.3, height * 0.6), _rng.randf_range(-1.5, 3.0))
		var tilt := Vector3(_rng.randf_range(-0.7, 0.7), _rng.randf() * TAU, _rng.randf_range(-0.3, 0.3))
		match k % 4:
			0, 1: _box(Vector3(0.22, 0.24, _rng.randf_range(2.0, 5.0)), p, CHAR, tilt)
			2: _box(Vector3(0.3, 0.06, _rng.randf_range(2.5, 5.0)), p, IRON.lightened(0.05), tilt)
			3: _box(Vector3(_rng.randf_range(0.8, 1.8), 0.16, _rng.randf_range(0.8, 1.6)), p, PLASTER[k % 5].lerp(SOOT, 0.3), tilt)


# --- Straße ------------------------------------------------------------------------------------------

## Straße vor der Ostzeile und Pariser Platz: ausgebrannte Straßenbahn, Litfaßsäulen, Laternen, Oberleitung, Barrikade.
func street() -> void:
	_rng.seed = 815
	_poly = LowPoly.new(500)
	_tram(Vector3(67, 0, -34), 0.16)
	_tram(Vector3(136, 0, 92), 1.35)
	for at: Vector3 in [Vector3(56, 0, -14), Vector3(76, 0, 62), Vector3(98, 0, 82), Vector3(158, 0, 134)]:
		_poly.cone(0.75, 0.75, 3.1, at, Color(0.42, 0.39, 0.33), 14)
		_poly.cone(0.95, 0.85, 0.25, at + Vector3.UP * 3.1, Color(0.24, 0.26, 0.24), 14)
		_poly.cone(0.75, 0.1, 0.5, at + Vector3.UP * 3.35, Color(0.24, 0.26, 0.24), 14)
		for k in 7: # abgerissene, unlesbare Plakate
			var a := TAU * k / 7.0
			_box(Vector3(0.55, _rng.randf_range(0.5, 1.0), 0.03), at + Vector3(sin(a) * 0.76, _rng.randf_range(0.8, 2.4), cos(a) * 0.76), PAPER[k % 5].lightened(0.1), Vector3(0, a, _rng.randf_range(-0.15, 0.15)))
	var before := Vector3.INF
	for k in 9: # Kandelaber entlang der Straße, dazwischen durchhängende Leitung
		var at := Vector3(55.5, 0, -118 + k * 20.0)
		if k % 4 == 2: # umgeknickt
			_beam(at, at + Vector3(-1.2, 2.2, 0.4), 0.2, IRON)
			_beam(at + Vector3(-1.2, 2.2, 0.4), at + Vector3(-5.2, 0.2, 1.6), 0.16, IRON)
			before = Vector3.INF
			continue
		_poly.cone(0.28, 0.16, 1.0, at, IRON, 8)
		_beam(at, at + Vector3(_rng.randf_range(-0.4, 0.4), 6.8, 0), 0.15, IRON)
		_beam(at + Vector3.UP * 6.6, at + Vector3(1.6, 7.0, 0), 0.1, IRON)
		var top := at + Vector3(1.6, 6.9, 0)
		if before != Vector3.INF:
			var last := before
			for s in range(1, 6):
				var t := s / 5.0
				var p := before.lerp(top, t) + Vector3.DOWN * sin(t * PI) * 1.4
				_beam(last, p, 0.05, CHAR)
				last = p
		before = top
	for k in 26: # Barrikade aus Pflastersteinen, Möbeln und Balken
		var p := Vector3(57.0 + _rng.randf_range(0.0, 17.0), _rng.randf_range(0.2, 1.5), -72 + _rng.randf_range(-1.2, 1.2))
		_box(Vector3(_rng.randf_range(0.5, 1.8), _rng.randf_range(0.3, 0.9), _rng.randf_range(0.4, 1.0)), p,
				[Color(0.3, 0.3, 0.31), Color(0.27, 0.19, 0.13), BRICK][k % 3].lerp(SOOT, 0.2), Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf() * TAU, _rng.randf_range(-0.4, 0.4)))
	for k in 60: # aufgerissenes Pflaster am Bordstein
		var p := Vector3(_rng.randf_range(55, 78), 0.08, _rng.randf_range(-120, 60))
		_box(Vector3(0.35, 0.22, 0.35), p, Color(0.27, 0.27, 0.28), Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf() * TAU, 0.2))
	_poly.commit(self)
	_embers()


func _tram(at: Vector3, turn: float) -> void:
	var saved := _poly
	_poly = LowPoly.new(510)
	var paint := Color(0.4, 0.34, 0.2).lerp(SOOT, 0.35)
	_box(Vector3(2.3, 0.35, 10.5), Vector3(0, 0.85, 0), IRON)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(0.1, 1.0, 10.0), Vector3(side * 1.12, 1.5, 0), paint)
		for k in 9:
			_box(Vector3(0.12, 1.15, 0.14), Vector3(side * 1.12, 2.55, (k - 4) * 1.22), CHAR, Vector3(0, 0, _rng.randf_range(-0.08, 0.08)))
		for z: float in [-1.6, 1.6]:
			_poly.cone(0.42, 0.42, 0.14, Vector3(side * 0.85 - 0.07, 0.42, z), IRON, 12, Vector3(0, 0, -PI / 2.0))
		_box(Vector3(2.2, 1.0, 0.12), Vector3(0, 1.5, side * 5.1), paint, Vector3(side * 0.05, 0, 0))
	_box(Vector3(2.4, 0.16, 6.2), Vector3(0, 3.2, 1.8), SOOT, Vector3(0.03, 0, 0.05)) # vorn ist das Dach eingebrochen
	_box(Vector3(2.3, 0.14, 4.0), Vector3(0.1, 2.3, -3.0), SOOT, Vector3(-0.42, 0, 0.12))
	for k in 5:
		_box(Vector3(1.9, 0.45, 0.35), Vector3(0, 1.3, (k - 2) * 1.8), Color(0.2, 0.14, 0.09))
	_beam(Vector3(0, 3.3, 2.0), Vector3(0.5, 4.6, 0.4), 0.06, IRON)
	var node := Node3D.new()
	node.position = at
	node.rotation = Vector3(0, turn, 0.05)
	add_child(node)
	_poly.commit(node)
	_poly = saved


## Funkenflug über dem Gelände.
func _embers() -> void:
	var sparks := CPUParticles3D.new()
	sparks.amount = 110
	sparks.lifetime = 7.0
	sparks.preprocess = 7.0
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	sparks.emission_box_extents = Vector3(60, 5, 70)
	sparks.position = Vector3(6, 5, 0)
	sparks.direction = Vector3(-1, 0.5, 0.3)
	sparks.spread = 35.0
	sparks.gravity = Vector3(-0.15, 0.12, 0)
	sparks.initial_velocity_min = 0.6
	sparks.initial_velocity_max = 2.2
	sparks.scale_amount_min = 0.5
	sparks.scale_amount_max = 1.3
	var dot := BoxMesh.new()
	dot.size = Vector3.ONE * 0.05
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(2.4, 0.9, 0.25)
	dot.material = material
	sparks.mesh = dot
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sparks)


# --- Bausteine -----------------------------------------------------------------------------------------

func _box(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, glow := false) -> void:
	_poly.block(size, at, color, turn, glow)


func _beam(a: Vector3, b: Vector3, thick: float, color: Color) -> void:
	var along := (b - a).normalized()
	var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
	_poly.box(Vector3(thick, a.distance_to(b), thick), Transform3D(Basis(side, along, side.cross(along)), (a + b) / 2.0), color)
