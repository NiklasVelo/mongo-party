extends "res://minigames/seifenkiste/renn_kulisse.gd"
## Umgebung rund um die Karten von „Verstecken“, nur Bild und ohne Kollision: Felder, Windmühlen und Hügel
## (Bauernhof), dichter Wald mit Bergen und Feuerwachturm (Wald), Häuserzeilen, Hochhäuser und Baukräne (Stadt).
## Alles steht einige Meter hinter dem Zaun, damit niemand es für ein Versteck auf der Karte hält. Einzelne
## Schauplätze kommen vom Seifenkistenrennen.

const GAP := 6.0

var _half := 0.0 # setzt build_around


func build_around(id: String, half: float) -> void:
	_half = half
	_rng.seed = 6400 + id.length()
	var ground: Color = { "wald": Color(0.3, 0.46, 0.22), "stadt": Color(0.5, 0.52, 0.5) }.get(id, Color(0.48, 0.67, 0.33))
	var plane := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(560, 1, 560)
	plane.mesh = mesh
	plane.material_override = SurfaceMaterial.make(ground, SurfaceMaterial.Kind.STONE if id == "stadt" else SurfaceMaterial.Kind.GRASS)
	plane.position.y = -0.56 # knapp unter dem Boden der Karte
	add_child(plane)
	match id:
		"wald":
			_forest()
		"stadt":
			_city()
		_:
			_farmland()


## Punkt außen: side 0 bis 3 (hinten, rechts, vorn, links), along entlang des Zauns, away Abstand vom Zaun.
func _outside(side: int, along: float, away: float) -> Vector3:
	return Basis(Vector3.UP, -side * PI / 2.0) * Vector3(along, 0, -_half - away)


## Schauplatz mit der Vorderseite zur Karte.
func _scene(maker: Callable, side: int, along: float, away: float) -> void:
	var root := Node3D.new()
	root.position = _outside(side, along, away) + Vector3(0, 0.5, 0)
	root.rotation.y = -side * PI / 2.0
	add_child(root)
	var poly := LowPoly.new(side * 100 + int(along) + 500)
	maker.call(poly, root)
	_commit(poly, root)


## Rundum etwas in der Ferne: maker(poly, Lage, Nummer)
func _far(radius: float, count: int, maker: Callable) -> void:
	var poly := LowPoly.new(int(radius))
	for i in count:
		var a := TAU * i / count + _rng.randf_range(-0.04, 0.04)
		var r := radius * _rng.randf_range(0.94, 1.08)
		maker.call(poly, Vector3(cos(a) * r, -1.5, sin(a) * r), i)
	poly.commit(self, false)


# --- Bauernhof --------------------------------------------------------------------------------

func _farmland() -> void:
	for side in 4:
		var poly := LowPoly.new(30 + side)
		var turn := Vector3(0, -side * PI / 2.0, 0)
		for k in 12: # Felder in zwei Reihen, der Weg in der Mitte bleibt frei
			var x := -67.0 + (k % 6) * 26.8
			var away := 32.0 + (k / 6) * 24.0
			var tint: Color = [Color(0.92, 0.78, 0.36), Color(0.5, 0.7, 0.32), Color(0.74, 0.54, 0.36), Color(0.68, 0.78, 0.38), Color(0.88, 0.7, 0.4)][(k + side * 2) % 5]
			poly.block(Vector3(23, 0.3, 21), _outside(side, x, away), tint, turn)
			for m in 7:
				poly.block(Vector3(1.0, 0.5, 20.4), _outside(side, x - 9.6 + m * 3.2, away) + Vector3(0, 0.15, 0), tint.darkened(0.12), turn)
		poly.block(Vector3(5.0, 0.06, 80), _outside(side, 0, 42), Color(0.68, 0.58, 0.42), turn) # Weg läuft weiter
		for k in 15: # Hecke mit Bäumen
			var x := -52.0 + k * 7.4
			if absf(x) < 5.0:
				continue
			var at := _outside(side, x, GAP + _rng.randf_range(1.0, 3.0))
			if k % 3 == 1:
				poly.tree(at, _rng.randf_range(5.0, 7.5), Color(0.42, 0.66, 0.3).lightened(_rng.randf() * 0.14))
			else:
				poly.bush(at, _rng.randf_range(1.0, 1.6), Color(0.38, 0.6, 0.28))
		for k in 9: # Strommasten am Weg
			poly.cone(0.16, 0.11, 6.4, _outside(side, 3.6, 8.0 + k * 9.0), WOOD, 6)
			poly.block(Vector3(1.8, 0.14, 0.14), _outside(side, 3.6, 8.0 + k * 9.0) + Vector3(0, 5.9, 0), WOOD, turn)
		_commit(poly)
	_scene(_windmill, 0, -26.0, 17.0)
	_scene(_barn, 0, 24.0, 16.0)
	_scene(_cows, 1, -22.0, 15.0)
	_scene(_orchard, 1, 24.0, 15.0)
	_scene(_sunflowers, 2, -22.0, 14.0)
	_scene(_windmill, 2, 27.0, 18.0)
	_scene(_balloon, 3, -18.0, 26.0)
	_scene(_sunflowers, 3, 24.0, 14.0)
	_scene(_balloon, 0, 6.0, 60.0)
	_far(175.0, 34, func(p: LowPoly, at: Vector3, i: int) -> void:
		p.rock(Vector3(p.rng.randf_range(26, 38), p.rng.randf_range(12, 26), p.rng.randf_range(26, 34)), at, Color(0.46, 0.66, 0.38).lerp(Color(0.56, 0.7, 0.66), 0.3 * (i % 3)), 0.12, 9))


# --- Wald -------------------------------------------------------------------------------------

func _forest() -> void:
	for side in 4:
		var poly := LowPoly.new(50 + side)
		for k in 62:
			var away := GAP + 1.0 + pow(_rng.randf(), 1.4) * 40.0
			var at := _outside(side, _rng.randf_range(-1.0, 1.0) * (_half + away), away)
			if side == 1 and Vector2(at.x - _half - 24.0, at.z + 8.0).length() < 8.0: # Platz für den Wachturm
				continue
			if k % 4 == 0:
				poly.tree(at, _rng.randf_range(6.0, 9.0), Color(0.3, 0.52, 0.24).lightened(_rng.randf() * 0.12))
			else:
				poly.pine(at, _rng.randf_range(7.0, 13.0), Color(0.16, 0.38, 0.24).lightened(_rng.randf() * 0.1))
			if k % 6 == 0:
				poly.rock(Vector3(1.4, 1.0, 1.2), at + Vector3(2.0, 0.2, 0.0), Color(0.5, 0.52, 0.5), 0.3, 7)
		_commit(poly)
	_watchtower(Vector3(_half + 24.0, 0, -8.0))
	_far(150.0, 26, func(p: LowPoly, at: Vector3, i: int) -> void:
		var tall := p.rng.randf_range(40, 72)
		p.cone(tall * 0.8, tall * 0.36, tall * 0.56, at, Color(0.36, 0.5, 0.42).lerp(Color(0.5, 0.58, 0.64), 0.5 * (i % 2)), 7, Vector3(0, i, 0))
		p.cone(tall * 0.37, 0.0, tall * 0.44, at + Vector3(0, tall * 0.555, 0), Color(0.93, 0.95, 0.98) if i % 3 else Color(0.6, 0.66, 0.68), 7, Vector3(0, i, 0)))


## Feuerwachturm, ragt über die Bäume.
func _watchtower(at: Vector3) -> void:
	var poly := LowPoly.new(61)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			poly.block(Vector3(0.4, 17.0, 0.4), at + Vector3(x * 2.2, 8.5, z * 2.2), WOOD, Vector3(z * -0.05, 0, x * 0.05))
	for k in 5:
		poly.block(Vector3(5.2, 0.25, 0.25), at + Vector3(0, 2.0 + k * 3.2, 2.2), WOOD.darkened(0.1), Vector3(0, 0, 0.5 if k % 2 else -0.5))
		poly.block(Vector3(0.25, 0.25, 5.2), at + Vector3(-2.2, 2.0 + k * 3.2, 0), WOOD.darkened(0.1), Vector3(0.5 if k % 2 else -0.5, 0, 0))
	poly.block(Vector3(6.6, 0.4, 6.6), at + Vector3(0, 17.0, 0), WOOD.lightened(0.1))
	poly.block(Vector3(4.4, 3.0, 4.4), at + Vector3(0, 18.7, 0), Color(0.72, 0.34, 0.26))
	poly.block(Vector3(4.5, 1.2, 4.5), at + Vector3(0, 19.1, 0), WARM * 0.8, Vector3.ZERO, true)
	poly.cone(4.4, 0.0, 2.4, at + Vector3(0, 20.2, 0), Color(0.26, 0.4, 0.34), 4, Vector3(0, PI / 4.0, 0))
	_commit(poly)


# --- Stadt ------------------------------------------------------------------------------------

func _city() -> void:
	var walls: Array[Color] = [Color(0.88, 0.76, 0.6), Color(0.78, 0.5, 0.42), Color(0.72, 0.78, 0.84), Color(0.9, 0.86, 0.76), Color(0.66, 0.74, 0.64), Color(0.86, 0.64, 0.46)]
	for side in 4:
		var poly := LowPoly.new(70 + side)
		var turn := Vector3(0, -side * PI / 2.0, 0)
		var basis := Basis(Vector3.UP, turn.y)
		poly.block(Vector3(150, 0.06, 8.0), _outside(side, 0, GAP), Color(0.3, 0.3, 0.33), turn) # Ringstraße
		poly.block(Vector3(8.0, 0.08, 90), _outside(side, 0, 50), Color(0.3, 0.3, 0.33), turn)
		for row in 3:
			var x := -72.0
			while x < 72.0:
				var wide := _rng.randf_range(9.0, 14.0)
				var tall := _rng.randf_range(8.0, 15.0) + row * _rng.randf_range(6.0, 15.0)
				var mid := x + wide / 2.0
				x += wide + 0.6
				if absf(mid) < wide / 2.0 + 5.0: # Straße nach draußen bleibt frei
					continue
				_block_house(poly, _outside(side, mid, 17.0 + row * 19.0), basis, Vector3(wide, tall, 10.0), walls[_rng.randi() % walls.size()], row)
		for k in 12: # Straßenlaternen und Bäume
			var along := -55.0 + k * 10.0
			if k % 2:
				poly.lamp(_outside(side, along, GAP + 5.0), 5.0)
			else:
				poly.tree(_outside(side, along, GAP + 5.0), 5.0, Color(0.42, 0.62, 0.34))
		_commit(poly)
	_crane(_outside(0, -30.0, 40.0), 0.6)
	_crane(_outside(1, 34.0, 38.0), 2.4)
	_radio_tower(_outside(3, -20.0, 62.0))
	_far(190.0, 44, func(p: LowPoly, at: Vector3, i: int) -> void:
		var tall := p.rng.randf_range(24, 66)
		p.block(Vector3(p.rng.randf_range(12, 20), tall, 14), at + Vector3(0, tall / 2.0, 0), Color(0.6, 0.66, 0.75).lightened(0.06 * (i % 3)), Vector3(0, i, 0)))


func _block_house(poly: LowPoly, at: Vector3, basis: Basis, size: Vector3, wall: Color, row: int) -> void:
	var put := func(part: Vector3, pos: Vector3, tint: Color, glow := false) -> void:
		poly.box(part, Transform3D(basis, at + basis * pos), tint, glow)
	var front := size.z / 2.0
	put.call(size, Vector3(0, size.y / 2.0, 0), wall)
	put.call(Vector3(size.x + 0.5, 0.5, size.z + 0.5), Vector3(0, size.y + 0.2, 0), wall.darkened(0.3))
	put.call(Vector3(size.x * 0.3, 1.8, 3.0), Vector3(size.x * 0.2, size.y + 1.2, -1.0), wall.darkened(0.15))
	var cols := int(size.x / 2.7)
	for level in int((size.y - 1.0) / 3.1):
		if level == 0 and row == 0: # Laden mit Markise
			put.call(Vector3(size.x - 1.6, 2.0, 0.1), Vector3(0, 1.4, front + 0.05), Color(0.4, 0.56, 0.66))
			for k in 7:
				put.call(Vector3((size.x - 1.2) / 7.0, 0.16, 1.4), Vector3((k - 3) * (size.x - 1.2) / 7.0, 2.8, front + 0.7), FLAGS[int(size.x * 7.0) % 4] if k % 2 else CREAM)
			continue
		for col in cols:
			var pos := Vector3((col - (cols - 1) / 2.0) * 2.6, 2.0 + level * 3.1, front + 0.05)
			if row == 0:
				put.call(Vector3(1.6, 2.0, 0.08), pos, CREAM)
			var lit := _rng.randf() < 0.16
			put.call(Vector3(1.3, 1.7, 0.14), pos, WARM * 0.7 if lit else Color(0.42, 0.58, 0.7), lit)


func _crane(at: Vector3, turn: float) -> void:
	var root := Node3D.new()
	root.position = at
	root.rotation.y = turn
	add_child(root)
	var poly := LowPoly.new(81)
	var yellow := Color(0.96, 0.76, 0.24)
	for k in 14:
		poly.block(Vector3(1.4, 0.3, 1.4), Vector3(0, 1.5 + k * 2.7, 0), yellow.darkened(0.1))
	for x: float in [-0.6, 0.6]:
		for z: float in [-0.6, 0.6]:
			poly.block(Vector3(0.24, 38.0, 0.24), Vector3(x, 19.0, z), yellow)
	poly.block(Vector3(2.2, 2.2, 2.2), Vector3(0, 38.5, 1.2), CREAM)
	poly.block(Vector3(1.0, 1.0, 34.0), Vector3(0, 40.4, 11.0), yellow)
	poly.block(Vector3(2.2, 2.4, 3.0), Vector3(0, 39.4, -5.0), Color(0.5, 0.5, 0.54))
	poly.block(Vector3(0.1, 14.0, 0.1), Vector3(0, 33.0, 20.0), DARK)
	poly.block(Vector3(3.4, 0.6, 1.6), Vector3(0, 25.8, 20.0), Color(0.72, 0.36, 0.3))
	_commit(poly, root)


func _radio_tower(at: Vector3) -> void:
	var poly := LowPoly.new(82)
	poly.cone(4.0, 1.7, 52.0, at, Color(0.86, 0.86, 0.88), 10)
	poly.cone(3.0, 7.0, 3.4, at + Vector3(0, 46.0, 0), Color(0.86, 0.86, 0.88), 12)
	poly.cone(7.0, 7.0, 2.4, at + Vector3(0, 49.4, 0), Color(0.4, 0.56, 0.7), 12)
	poly.cone(7.4, 3.4, 2.4, at + Vector3(0, 51.8, 0), Color(0.9, 0.36, 0.3), 12)
	for k in 5:
		poly.cone(0.9 - k * 0.14, 0.8 - k * 0.14, 4.0, at + Vector3(0, 54.0 + k * 4.0, 0), CREAM if k % 2 else Color(0.9, 0.36, 0.3), 8)
	_commit(poly)
