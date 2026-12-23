extends Node3D
## Umland von Sniper vs Runner, nur Bild: Oasenstadt und Berge hinter der Strecke, Zeltlager, Palmen und Dünen hinter dem
## Turm, Ballons am Himmel. Alles liegt weit außerhalb des Laufbereichs (Course.FIELD) und ist blasser als die Strecke,
## damit der Sniper die Runner davor gut erkennt. Deckungen und Schusslinien ändert hier nichts.

const LowPoly := preload("res://minigames/shared/low_poly.gd")

const SAND := Color(0.9, 0.78, 0.56)
const CREAM := Color(0.96, 0.9, 0.78)
const WOOD := Color(0.6, 0.43, 0.29)
const LEAF := Color(0.46, 0.62, 0.36)
const WARM := Color(1.7, 1.2, 0.6)
const TINTS: Array[Color] = [Color(0.84, 0.46, 0.38), Color(0.42, 0.64, 0.7), Color(0.94, 0.76, 0.42), Color(0.6, 0.52, 0.72)]

var _balloons: Array = [] # [Knoten, Mitte, Takt]
var _time := 0.0


func build(tower: Vector3) -> void:
	_mountains()
	_town()
	_dunes(tower)
	_camp(tower)
	for i in 4:
		_balloons.append([_balloon(i), Vector3([-70.0, 20.0, 95.0, -120.0][i], [42.0, 54.0, 38.0, 50.0][i], [105.0, 130.0, 95.0, -60.0][i]), i * 1.7])


func _process(delta: float) -> void:
	_time += delta
	for entry: Array in _balloons:
		var middle: Vector3 = entry[1]
		(entry[0] as Node3D).position = middle + Vector3(sin(_time * 0.07 + entry[2]) * 9.0, sin(_time * 0.4 + entry[2]) * 1.5, 0)


func _mountains() -> void:
	var poly := LowPoly.new(11)
	var rng := poly.rng
	for ring in 2:
		for i in 30:
			var a := TAU * i / 30.0 + ring * 0.1 + rng.randf_range(-0.05, 0.05)
			var r := 172.0 + ring * 42.0 + rng.randf_range(-8, 8)
			var tall := rng.randf_range(15, 30) + ring * 22.0
			var at := Vector3(cos(a) * r, -2.0, 4.0 + sin(a) * r)
			# Geschichteter Fels: nach hinten bläulicher
			var tone := Color(0.84, 0.62, 0.47).lerp(Color(0.68, 0.64, 0.78), 0.25 + ring * 0.45)
			for k in 3:
				var low := tall * 1.05 * (1.0 - k * 0.27)
				poly.cone(low, low * 0.78, tall * 0.34, at + Vector3(0, tall * 0.33 * k, 0), tone.lightened(0.07 * k) if k % 2 == 0 else tone.lerp(CREAM, 0.25), 8, Vector3(0, i + k * 0.2, 0))
	poly.commit(self, false)


## Kuppeln, Türme und Flachdächer hinter der ersten Häuserreihe.
func _town() -> void:
	var poly := LowPoly.new(12)
	var rng := poly.rng
	for i in 46:
		var at := Vector3(-118.0 + i * 5.2, 0, 42.0 + (i % 3) * 11.0 + rng.randf_range(-2, 2))
		var size := Vector3(rng.randf_range(5, 8), rng.randf_range(6, 13) + (i % 3) * 2.5, rng.randf_range(5, 8))
		var wall := CREAM.lerp(Color(0.86, 0.68, 0.54), rng.randf()).darkened(0.05)
		poly.block(size, at + Vector3(0, size.y / 2.0, 0), wall)
		poly.block(Vector3(size.x + 0.5, 0.5, size.z + 0.5), at + Vector3(0, size.y, 0), wall.darkened(0.15))
		for y in int(size.y / 3.4):
			for x in 2:
				poly.block(Vector3(0.9, 1.4, 0.1), at + Vector3(-1.3 + x * 2.6, 2.2 + y * 3.2, -size.z / 2.0 - 0.02), Color(0.5, 0.42, 0.44))
		match i % 6:
			0: # Kuppel
				poly.rock(Vector3(2.4, 2.6, 2.4), at + Vector3(0, size.y + 0.2, 0), TINTS[i % 4].lerp(CREAM, 0.3), 0.0, 12)
				poly.cone(0.12, 0.0, 1.6, at + Vector3(0, size.y + 2.7, 0), WARM * 0.7, 5)
			2: # schlanker Turm
				poly.cone(1.4, 1.1, 13.0, at + Vector3(2, size.y - 1.0, 1), wall.lightened(0.08), 9)
				poly.cone(1.7, 1.7, 0.5, at + Vector3(2, size.y + 9.0, 1), wall.darkened(0.15), 9)
				poly.cone(1.4, 0.0, 3.0, at + Vector3(2, size.y + 12.0, 1), TINTS[(i / 2) % 4], 9)
			4: # Sonnensegel
				poly.block(Vector3(size.x * 0.8, 0.1, size.z * 0.6), at + Vector3(0, size.y + 2.2, 0), TINTS[i % 4].lerp(CREAM, 0.2), Vector3(0.12, 0, 0.1))
				for x: float in [-1.0, 1.0]:
					poly.block(Vector3(0.14, 2.2, 0.14), at + Vector3(x * size.x * 0.36, size.y + 1.1, 0), WOOD)
	for i in 34: # Palmen dazwischen
		_palm(poly, Vector3(rng.randf_range(-125, 125), 0, rng.randf_range(37, 74)), rng.randf_range(7, 12))
	poly.commit(self, false)


func _dunes(tower: Vector3) -> void:
	var poly := LowPoly.new(13)
	var rng := poly.rng
	for i in 60:
		var a := rng.randf_range(PI * 0.92, PI * 2.08)
		var r := rng.randf_range(72, 150)
		var at := Vector3(cos(a) * r * 1.15, -1.0, tower.z + 14.0 + sin(a) * r)
		if at.z > -58.0 and absf(at.x) < 96.0:
			continue
		poly.rock(Vector3(rng.randf_range(12, 26), rng.randf_range(2.5, 6.5), rng.randf_range(8, 16)), at, SAND.lightened(rng.randf() * 0.08), 0.1, 9)
	# Oase links hinter dem Turm
	var pond := Vector3(-46, 0.02, tower.z - 26.0)
	poly.cone(13.0, 12.6, 0.06, pond, SAND.darkened(0.12), 14)
	poly.cone(10.5, 10.5, 0.1, pond, Color(0.36, 0.7, 0.76), 14)
	for i in 13:
		var a := TAU * i / 13.0
		_palm(poly, pond + Vector3(cos(a) * 13.5, 0, sin(a) * 12.0), rng.randf_range(6, 10))
		poly.bush(pond + Vector3(cos(a + 0.2) * 11.8, 0, sin(a + 0.2) * 11.0), 1.0, LEAF)
	poly.commit(self, false)


## Lager der Turmwache: Zelte, Wasserturm, Feuerstelle, Fahnen. Hinter dem Turm, also nie in der Schusslinie.
func _camp(tower: Vector3) -> void:
	var poly := LowPoly.new(14)
	for i in 5:
		var at := Vector3(-20.0 + i * 10.0, 0, tower.z - 14.0 - 4.0 * (i % 2))
		for k in 10: # gestreiftes Rundzelt
			var a0 := TAU * k / 10.0
			var a1 := TAU * (k + 1) / 10.0
			var tint := TINTS[i % 4] if k % 2 else CREAM
			var p0 := at + Vector3(cos(a0) * 3.1, 2.3, sin(a0) * 3.1)
			var p1 := at + Vector3(cos(a1) * 3.1, 2.3, sin(a1) * 3.1)
			poly.quad(p1, p0, p0 - Vector3(0, 2.3, 0), p1 - Vector3(0, 2.3, 0), tint.darkened(0.06))
			poly.tri(p0, p1, at + Vector3(0, 5.2, 0), tint)
		poly.block(Vector3(1.4, 2.0, 0.2), at + Vector3(0, 1.0, 3.05), WOOD.darkened(0.45))
		poly.cone(0.06, 0.04, 1.6, at + Vector3(0, 5.1, 0), WOOD, 5)
		poly.block(Vector3(1.0, 0.5, 0.05), at + Vector3(0.55, 6.4, 0), TINTS[(i + 1) % 4])
	var tank := Vector3(28, 0, tower.z - 9.0) # Wasserturm
	for corner in 4:
		poly.block(Vector3(0.35, 8.0, 0.35), tank + Vector3(1.7 if corner % 2 else -1.7, 4.0, 1.7 if corner / 2 else -1.7), WOOD)
	for y: float in [2.6, 5.4]:
		poly.block(Vector3(4.8, 0.2, 0.2), tank + Vector3(0, y, 1.75), WOOD, Vector3(0, 0, 0.55))
		poly.block(Vector3(4.8, 0.2, 0.2), tank + Vector3(0, y, 1.75), WOOD, Vector3(0, 0, -0.55))
	poly.cone(2.7, 2.7, 4.0, tank + Vector3(0, 8.0, 0), WOOD.lightened(0.12), 12)
	poly.cone(3.0, 0.2, 1.7, tank + Vector3(0, 12.0, 0), TINTS[0], 12)
	for y: float in [8.6, 11.2]:
		poly.cone(2.78, 2.78, 0.2, tank + Vector3(0, y, 0), Color(0.4, 0.4, 0.46), 12)
	for side: float in [-1.0, 1.0]: # Fahnenmasten neben dem Turm
		for k in 3:
			var foot := Vector3(side * (8.0 + k * 5.0), 0, tower.z - 3.0)
			poly.cone(0.1, 0.07, 6.5, foot, CREAM, 6)
			for n in 3:
				poly.block(Vector3(0.6, 1.1 - 0.16 * n, 0.05), foot + Vector3(0.35 + n * 0.58, 5.8, 0.12 * sin(n * 1.6)), TINTS[k])
	poly.commit(self)


func _palm(poly: LowPoly, at: Vector3, height: float) -> void:
	var lean := Vector3(poly.rng.randf_range(-1, 1), 0, poly.rng.randf_range(-1, 1)) * 0.9
	var last := at
	for k in 4:
		var t := (k + 1) / 4.0
		var next := at + Vector3(0, height * t, 0) + lean * t * t
		var way := next - last
		poly.cone(0.34 - 0.05 * k, 0.28 - 0.05 * k, way.length(), last, Color(0.66, 0.5, 0.36), 5, Basis(Quaternion(Vector3.UP, way.normalized())).get_euler())
		last = next
	for k in 7:
		var a := TAU * k / 7.0
		poly.block(Vector3(2.4, 0.08, 0.6), last + Vector3(cos(a) * 1.0, 0.15, sin(a) * 1.0), LEAF.lightened(0.08 * (k % 2)), Vector3(0, -a, -0.2))
		poly.block(Vector3(1.5, 0.08, 0.45), last + Vector3(cos(a) * 2.6, -0.6, sin(a) * 2.6), LEAF, Vector3(0, -a, -0.85))


func _balloon(index: int) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var poly := LowPoly.new(20 + index)
	for k in 12:
		var tint := TINTS[(index + k / 2) % 4] if k % 2 else CREAM
		for r in 6:
			var ring := func(a: float, t: float) -> Vector3:
				return Vector3(cos(a) * sin(t) * 5.0, cos(t) * 5.8, sin(a) * sin(t) * 5.0)
			var a0 := TAU * k / 12.0
			var a1 := TAU * (k + 1) / 12.0
			var t0 := PI * r / 6.6
			var t1 := PI * (r + 1) / 6.6
			poly.quad(ring.call(a0, t0), ring.call(a1, t0), ring.call(a1, t1), ring.call(a0, t1), tint)
	poly.block(Vector3(1.9, 1.4, 1.9), Vector3(0, -9.0, 0), WOOD)
	for k in 4:
		poly.block(Vector3(0.07, 3.4, 0.07), Vector3(0.8 if k % 2 else -0.8, -6.8, 0.8 if k / 2 else -0.8), WOOD.darkened(0.4))
	poly.commit(root, false)
	return root
