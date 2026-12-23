extends Node3D
## Marktplatz rund um die Buden des Mongo-Imbiss, nur Bild: Pflaster in Ringen, Brunnen, Fachwerkhäuser mit
## Blumenkästen und Ladenschildern, Laternen, Bäume, eine zweite Häuserreihe mit Kirchturm und Hügel dahinter.
## Auf dem Platz selbst (Radius PLAZA) und auf den Wegen liegt außer dem Brunnen nur flaches Pflaster, dort laufen die Kunden.

const LowPoly := preload("res://minigames/shared/low_poly.gd")

const CREAM := Color(0.97, 0.93, 0.84)
const BEAM := Color(0.6, 0.45, 0.34) # nicht dunkler, sonst gehen Namen und Budenschilder davor unter
const WARM := Color(1.8, 1.3, 0.6)
const WALLS: Array[Color] = [Color(0.9, 0.76, 0.54), Color(0.84, 0.56, 0.45), Color(0.6, 0.72, 0.83), Color(0.88, 0.84, 0.75), Color(0.66, 0.79, 0.58), Color(0.86, 0.65, 0.67)]
const ROOFS: Array[Color] = [Color(0.72, 0.3, 0.23), Color(0.42, 0.38, 0.46), Color(0.8, 0.42, 0.26)]
const BLOOMS: Array[Color] = [Color(0.93, 0.3, 0.36), Color(1.0, 0.8, 0.3), Color(0.8, 0.5, 0.9), Color(1.0, 0.6, 0.7)]

var _rng := RandomNumberGenerator.new()
var _plaza := 12.5
var _center := Vector3.ZERO
var _jets: Array[MeshInstance3D] = []
var _time := 0.0


## center: Mitte des Platzes, arc: Radius der Budenreihe, entry: hier kommen die Kunden (links und rechts).
func build(center: Vector3, arc: float, entry: Vector3) -> void:
	_center = center
	_plaza = arc + 3.5
	_rng.seed = 2133
	_ground(entry)
	_fountain()
	var poly := LowPoly.new(2)
	for i in 11:
		var angle := deg_to_rad(-112.5 + i * 22.5)
		_house(poly, angle, arc + 7.5, i)
	poly.commit(self)
	_furniture(arc)
	_backdrop(arc)


func _process(delta: float) -> void:
	_time += delta
	for i in _jets.size():
		_jets[i].scale.y = 1.0 + 0.16 * sin(_time * 5.0 + i * 1.3)


## Lage auf einem Kreis um den Platz, angle 0 = hinten; basis schaut mit +Z zur Mitte.
func _spot(angle: float, radius: float, y := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -angle), _center + Vector3(sin(angle) * radius, y, -cos(angle) * radius))


func _ground(entry: Vector3) -> void:
	var lawn := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(220, 0.2, 180)
	lawn.mesh = mesh
	lawn.material_override = SurfaceMaterial.make(Color(0.42, 0.64, 0.3), SurfaceMaterial.Kind.GRASS)
	lawn.position = Vector3(0, -0.1, -20)
	add_child(lawn)
	var poly := LowPoly.new(1)
	var base := Color(0.66, 0.6, 0.54)
	poly.cone(_plaza + 5.0, _plaza + 5.0, 0.02, _center, base.darkened(0.16), 40)
	poly.cone(_plaza + 0.3, _plaza + 0.3, 0.035, _center, base.darkened(0.3), 40)
	for ring in 12: # Pflastersteine in Ringen, jeder dritte Ring rötlich
		var r := 1.95 + ring * 0.95
		var count := int(TAU * r / 1.15)
		for k in count:
			var stone := base.lightened(_rng.randf_range(0.0, 0.16))
			if ring % 3 == 1:
				stone = stone.lerp(Color(0.76, 0.5, 0.4), 0.4)
			poly.box(Vector3(TAU * r / count - 0.07, 0.03, 0.88), _spot(TAU * k / count + ring * 0.3, r, 0.045), stone)
	for side: float in [-1.0, 1.0]: # Wege, auf denen die Kunden kommen
		for k in 14:
			for m in 5:
				var x := side * (_plaza - 2.2 + k * 0.95)
				if Vector2(x - _center.x, entry.z - 1.9 + m * 0.95 - _center.z).length() < _plaza + 0.4:
					continue
				poly.block(Vector3(0.88, 0.05, 0.88), Vector3(x, 0.03, entry.z - 1.9 + m * 0.95), base.lightened(_rng.randf_range(0.0, 0.14)))
	poly.commit(self, false)


func _fountain() -> void:
	var poly := LowPoly.new(3)
	var stone := Color(0.8, 0.76, 0.7)
	poly.cone(1.6, 1.5, 0.5, _center, stone, 12)
	poly.cone(1.62, 1.62, 0.12, _center + Vector3(0, 0.42, 0), stone.lightened(0.2), 12)
	poly.cone(1.34, 1.34, 0.02, _center + Vector3(0, 0.54, 0), Color(0.3, 0.68, 0.9), 12)
	poly.cone(0.3, 0.18, 1.1, _center + Vector3(0, 0.5, 0), stone, 8)
	poly.cone(0.2, 0.68, 0.22, _center + Vector3(0, 1.4, 0), stone.lightened(0.1), 12)
	poly.cone(0.58, 0.58, 0.02, _center + Vector3(0, 1.62, 0), Color(0.5, 0.82, 1.0), 12)
	poly.rock(Vector3.ONE * 0.2, _center + Vector3(0, 1.8, 0), Color(0.96, 0.76, 0.32), 0.0, 8)
	poly.commit(self)
	for k in 6: # Wasserstrahlen, wippen in _process
		var jet := LowPoly.new(10 + k)
		var a := TAU * k / 6.0
		for m in 5:
			var t := m / 4.0
			jet.rock(Vector3(0.05, 0.1, 0.05), Vector3(cos(a) * (0.6 + t * 0.45), 0.18 * sin(t * PI) - t * 0.95 + 1.0, sin(a) * (0.6 + t * 0.45)), Color(0.8, 0.94, 1.0), 0.0, 5)
		var node := jet.commit(self, false)
		node.position = _center + Vector3(0, 0.6, 0)
		_jets.append(node)


## Fachwerkhaus, Vorderseite zum Platz.
func _house(poly: LowPoly, angle: float, radius: float, number: int) -> void:
	var at := _spot(angle, radius)
	var w := _rng.randf_range(4.2, 5.2)
	var h := _rng.randf_range(4.6, 6.8)
	var wall := WALLS[number % WALLS.size()]
	var roof := ROOFS[number % 3]
	var put := func(size: Vector3, pos: Vector3, color: Color, tilt := 0.0, glow := false) -> void:
		poly.box(size, at * Transform3D(Basis(Vector3.BACK, tilt), pos), color, glow)
	put.call(Vector3(w, h, 4.0), Vector3(0, h / 2.0, 0), wall)
	put.call(Vector3(w + 0.14, 0.6, 4.14), Vector3(0, 0.3, 0), Color(0.6, 0.57, 0.54))
	# Giebel zum Platz, Dach mit Überstand
	var rise := w * 0.5
	for z: float in [-2.0, 2.0]:
		var a := at * Vector3(-w / 2.0, h, z)
		var b := at * Vector3(w / 2.0, h, z)
		var top := at * Vector3(0, h + rise, z)
		if z > 0.0:
			poly.tri(a, top, b, wall)
		else:
			poly.tri(b, top, a, wall)
	for side: float in [-1.0, 1.0]:
		put.call(Vector3(w * 0.707 + 0.45, 0.2, 4.8), Vector3(side * (w * 0.25 + 0.1), h + rise * 0.5, 0), roof.darkened(0.06 * (side + 1.0)), -side * PI / 4.0)
		for m in 4: # Ziegelreihen
			var t := (m + 0.6) / 4.4
			put.call(Vector3(0.1, 0.12, 4.86), Vector3(side * (w * 0.5 * t + 0.1), h + rise * (1.0 - t) + 0.1, 0), roof.darkened(0.2), -side * PI / 4.0)
	put.call(Vector3(0.6, 1.5, 0.6), Vector3(w * 0.25, h + rise * 0.9, -0.8), Color(0.62, 0.5, 0.46))
	# Balken
	var front := 2.03
	for x: float in [-w / 2.0 + 0.1, w / 2.0 - 0.1]:
		put.call(Vector3(0.2, h, 0.1), Vector3(x, h / 2.0, front), BEAM)
	for y: float in [h * 0.36, h * 0.68, h - 0.08]:
		put.call(Vector3(w, 0.2, 0.1), Vector3(0, y, front), BEAM)
	put.call(Vector3(0.18, h * 0.32, 0.1), Vector3(0, h * 0.84, front), BEAM)
	put.call(Vector3(0.16, rise * 0.8, 0.1), Vector3(0, h + rise * 0.4, front), BEAM)
	for side: float in [-1.0, 1.0]:
		put.call(Vector3(0.15, h * 0.36, 0.08), Vector3(side * w * 0.42, h * 0.52, front), BEAM, side * 0.22)
	# Fenster mit Läden und Blumenkasten
	for y: float in [h * 0.52, h * 0.84]:
		for x: float in [-w * 0.25, w * 0.25]:
			var lit := (number + int(y * 3.0) + int(x > 0.0)) % 4 == 0
			put.call(Vector3(0.86, 0.96, 0.1), Vector3(x, y, front), CREAM)
			put.call(Vector3(0.68, 0.78, 0.14), Vector3(x, y, front), WARM * 0.75 if lit else Color(0.36, 0.52, 0.64), 0.0, lit)
			put.call(Vector3(0.06, 0.78, 0.18), Vector3(x, y, front), CREAM)
			for side: float in [-1.0, 1.0]:
				put.call(Vector3(0.24, 0.96, 0.12), Vector3(x + side * 0.56, y, front), roof.lightened(0.05))
			put.call(Vector3(0.96, 0.2, 0.3), Vector3(x, y - 0.6, front + 0.14), BEAM.lightened(0.1))
			for m in 4:
				poly.rock(Vector3.ONE * 0.13, at * Vector3(x - 0.36 + m * 0.24, y - 0.44, front + 0.18), BLOOMS[(number + m) % 4], 0.1, 5)
	# Laden: Schaufenster, Tür, Markise, Schild
	var tint := BLOOMS[number % 4].darkened(0.12)
	put.call(Vector3(1.0, 1.9, 0.12), Vector3(-w * 0.27, 0.95, front), BEAM.darkened(0.1))
	put.call(Vector3(1.7, 1.1, 0.12), Vector3(w * 0.18, 1.1, front), WARM * 0.7, 0.0, true)
	for k in 6:
		put.call(Vector3(0.34, 0.1, 0.8), Vector3(w * 0.18 + (k - 2.5) * 0.34, 1.85, front + 0.4), CREAM if k % 2 else tint)
	put.call(Vector3(0.7, 0.08, 0.08), Vector3(-w * 0.44, h * 0.36 + 0.35, front + 0.3), BEAM)
	put.call(Vector3(0.6, 0.6, 0.1), Vector3(-w * 0.44, h * 0.36, front + 0.5), tint, PI / 4.0)


## Laternen, Blumenkübel, Bänke und Fässer zwischen den Häusern und dem Platz, dazu die Bäume.
func _furniture(arc: float) -> void:
	var poly := LowPoly.new(5)
	for i in 10:
		var angle := deg_to_rad(-101.25 + i * 22.5)
		var at := _spot(angle, arc + 4.6)
		if i % 2 == 0:
			poly.lamp(at.origin, 3.0)
		else:
			poly.cone(0.5, 0.6, 0.6, at.origin, Color(0.72, 0.46, 0.34), 8)
			poly.rock(Vector3(0.6, 0.5, 0.6), at.origin + Vector3(0, 0.85, 0), Color(0.36, 0.6, 0.3), 0.2, 6)
			for k in 5:
				poly.rock(Vector3.ONE * 0.14, at.origin + Vector3(cos(k * 1.26) * 0.42, 1.12, sin(k * 1.26) * 0.42), BLOOMS[(i + k) % 4], 0.1, 5)
	for side: float in [-1.0, 1.0]:
		for spot: Vector3 in [Vector3(15, 0, 3.2), Vector3(16.5, 0, 11), Vector3(20.5, 0, 3.0), Vector3(21.5, 0, 11.5)]:
			poly.tree(Vector3(spot.x * side, 0, spot.z), 4.6, Color(0.42, 0.66, 0.3).lightened(_rng.randf() * 0.12))
		for k in 3: # Fässer und Kisten am Weg
			poly.cone(0.38, 0.38, 0.9, Vector3(side * (17.0 + k * 0.85), 0, 4.0), Color(0.6, 0.4, 0.25).lightened(0.06 * k), 9)
			poly.block(Vector3(0.8, 0.7, 0.8), Vector3(side * (18.2 + k * 0.95), 0.35, 10.2), Color(0.76, 0.56, 0.34).darkened(0.07 * k), Vector3(0, k * 0.4, 0))
			poly.rock(Vector3(0.34, 0.2, 0.34), Vector3(side * (18.2 + k * 0.95), 0.78, 10.2), [Color(0.9, 0.3, 0.25), Color(0.5, 0.74, 0.32), Color(0.98, 0.7, 0.25)][k], 0.15, 6)
	poly.commit(self)


## Zweite Häuserreihe, Kirche und Hügel.
func _backdrop(arc: float) -> void:
	var poly := LowPoly.new(6)
	for i in 15:
		var angle := deg_to_rad(-105.0 + i * 15.0)
		var at := _spot(angle, arc + 15.0 + 3.0 * (i % 2))
		poly.house(at.origin, Vector3(5.6, _rng.randf_range(5.0, 8.0), 6.0), WALLS[(i * 2 + 1) % WALLS.size()].darkened(0.05), ROOFS[(i + 1) % 3], -angle, i % 3 == 0)
	var church := _spot(deg_to_rad(-20.0), arc + 24.0).origin
	poly.block(Vector3(5.0, 17.0, 5.0), church + Vector3(0, 8.5, 0), CREAM)
	poly.block(Vector3(5.5, 0.5, 5.5), church + Vector3(0, 13.0, 0), Color(0.76, 0.7, 0.62))
	poly.cone(1.5, 1.5, 0.2, church + Vector3(0, 15.0, 2.5), Color(0.98, 0.97, 0.92), 14, Vector3(PI / 2.0, 0, 0))
	poly.block(Vector3(0.16, 1.1, 0.12), church + Vector3(0, 15.4, 2.8), BEAM)
	poly.block(Vector3(0.8, 0.16, 0.12), church + Vector3(0.35, 15.0, 2.8), BEAM)
	poly.cone(4.0, 0.0, 9.0, church + Vector3(0, 17.0, 0), Color(0.36, 0.5, 0.56), 4, Vector3(0, PI / 4.0, 0))
	for i in 16:
		var angle := deg_to_rad(-110.0 + i * 14.6)
		poly.rock(Vector3(16, _rng.randf_range(9, 16), 13), _spot(angle, arc + 52.0, -2.0).origin, Color(0.44, 0.64, 0.38).lerp(Color(0.54, 0.7, 0.66), 0.4 * (i % 2)), 0.12, 9)
	for i in 34:
		poly.pine(_spot(deg_to_rad(_rng.randf_range(-105, 105)), arc + _rng.randf_range(25, 36)).origin, _rng.randf_range(4.5, 7.5))
	poly.commit(self, false)
