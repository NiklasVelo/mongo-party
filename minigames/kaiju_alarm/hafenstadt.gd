extends RefCounted
## Stadtbild von Kaiju-Alarm, nur Bild: Hafenstadt am Abend mit Läden, Hochhäusern und Dachgärten, Basis mit Zelten,
## Flugfeld mit Hangar, Hafen und Berge am Rand. Kollision und Lage der Häuser kommen aus kaiju_look.gd und
## kaiju_rules.gd. Auf dem dedizierten Server ohne Wirkung.

const Rules := preload("res://minigames/kaiju_alarm/kaiju_rules.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")

const CREAM := Color(0.96, 0.91, 0.8)
const STONE := Color(0.7, 0.67, 0.66)
const GLASS := Color(0.24, 0.36, 0.5)
const LIT := Color(1.5, 1.05, 0.5)
const LEAF := Color(0.42, 0.64, 0.32)
const WOOD := Color(0.56, 0.4, 0.27)
const STEEL := Color(0.5, 0.54, 0.62)
const DARK := Color(0.2, 0.2, 0.26)
const SIGNS: Array[Color] = [Color(0.9, 0.32, 0.28), Color(0.25, 0.62, 0.7), Color(0.96, 0.72, 0.26), Color(0.55, 0.42, 0.75), Color(0.4, 0.66, 0.4)]


# --- Häuser ----------------------------------------------------------------------------------

## Rechteck flach auf dem Boden (Markierungen, Platten).
static func _flat(poly: LowPoly, size: Vector2, at: Vector3, color: Color) -> void:
	var x := Vector3(size.x / 2.0, 0, 0)
	var z := Vector3(0, 0, size.y / 2.0)
	poly.quad(at - x - z, at + x - z, at + x + z, at - x + z, color)


## Ein Haus in root (Fuß im Ursprung), bleibt im Grundriss seines Kollisionskastens (Gesimse ragen etwas vor).
static func house(root: Node3D, size: Vector3, color: Color, random_seed: int) -> void:
	var poly := LowPoly.new(random_seed)
	var rng := poly.rng
	var style := rng.randi() % 3 if size.y < 15.0 else 3 + rng.randi() % 2
	var sign: Color = SIGNS[rng.randi() % SIGNS.size()]
	var w := size.x
	var h := size.y
	poly.block(Vector3(w, h, w), Vector3(0, h / 2.0, 0), color)
	var trim := color.lightened(0.35) if style != 4 else color.darkened(0.35)
	# Erdgeschoss: Laden mit Schaufenstern, Tür und Markise an zwei Seiten
	poly.block(Vector3(w + 0.12, 0.4, w + 0.12), Vector3(0, 0.2, 0), color.darkened(0.4))
	poly.block(Vector3(w + 0.22, 0.28, w + 0.22), Vector3(0, 3.15, 0), trim)
	for side in 4:
		var turn := side * PI / 2.0
		var basis := Basis(Vector3.UP, turn)
		var put := func(box: Vector3, at: Vector3, tint: Color, glow := false) -> void:
			poly.box(box, Transform3D(basis, basis * at), tint, glow)
		# Fenster sind nur Flächen vor der Wand, keine Quader: Die Stadt hat davon Tausende
		var pane := func(box: Vector3, at: Vector3, tint: Color, glow := false) -> void:
			var front := at + Vector3(0, 0, box.z / 2.0)
			var x := Vector3(box.x / 2.0, 0, 0)
			var y := Vector3(0, box.y / 2.0, 0)
			poly.quad(basis * (front - x + y), basis * (front + x + y), basis * (front + x - y), basis * (front - x - y), tint, glow)
		var face := w / 2.0
		if side % 2 == random_seed % 2:
			pane.call(Vector3(w * 0.52, 1.7, 0.08), Vector3(-w * 0.16, 1.45, face), LIT.lerp(Color(1.0, 0.9, 0.7), 0.3), true)
			put.call(Vector3(w * 0.03, 1.7, 0.12), Vector3(-w * 0.16, 1.45, face), trim)
			put.call(Vector3(1.1, 2.2, 0.1), Vector3(w * 0.3, 1.2, face), sign.darkened(0.35))
			put.call(Vector3(w * 0.8, 0.5, 0.14), Vector3(0, 2.75, face), sign)
			for i in 6: # Markise
				var x := -w * 0.36 + i * w * 0.08
				poly.box(Vector3(w * 0.08, 0.07, 1.0), Transform3D(basis * Basis(Vector3.RIGHT, 0.45), basis * Vector3(x, 2.35, face + 0.42)), sign if i % 2 else CREAM)
		else:
			for x: float in [-w * 0.27, w * 0.27]:
				pane.call(Vector3(w * 0.26, 1.3, 0.07), Vector3(x, 1.6, face), GLASS)
		_windows(poly, put, pane, style, w, h, face, trim)
	_roof(poly, style, w, h, color, trim, sign)
	poly.commit(root)


static func _windows(poly: LowPoly, put: Callable, pane: Callable, style: int, w: float, h: float, face: float, trim: Color) -> void:
	var rng := poly.rng
	var y := 4.7
	var across := 3
	while y < h - 1.0:
		match style:
			3: # Bürohaus: Glasbänder mit einzelnen hellen Büros
				pane.call(Vector3(w * 0.9, 1.6, 0.06), Vector3(0, y, face), GLASS.lightened(rng.randf() * 0.08))
				for i in 5:
					if rng.randf() < 0.26:
						pane.call(Vector3(w * 0.16, 1.4, 0.08), Vector3((i - 2) * w * 0.18, y, face), LIT, true)
				put.call(Vector3(w * 0.96, 0.14, 0.2), Vector3(0, y - 1.05, face), trim)
			_:
				for i in across:
					var x := (i - (across - 1) / 2.0) * w * 0.3
					var lit := rng.randf() < 0.3
					pane.call(Vector3(w * 0.19, 1.55, 0.05), Vector3(x, y, face), trim)
					pane.call(Vector3(w * 0.145, 1.3, 0.09), Vector3(x, y, face), LIT if lit else GLASS, lit)
					if style == 1 and i != 1: # Blumenkästen
						put.call(Vector3(w * 0.2, 0.2, 0.3), Vector3(x, y - 0.85, face + 0.1), WOOD)
						put.call(Vector3(w * 0.18, 0.16, 0.24), Vector3(x, y - 0.7, face + 0.1), [LEAF, Color(0.95, 0.5, 0.5), Color(1, 0.8, 0.35)][rng.randi() % 3])
				if style == 2: # Balkon
					put.call(Vector3(w * 0.32, 0.12, 0.7), Vector3(0, y - 0.95, face + 0.3), trim)
					put.call(Vector3(w * 0.32, 0.55, 0.06), Vector3(0, y - 0.6, face + 0.62), trim.darkened(0.2))
				elif style == 4:
					put.call(Vector3(0.3, 3.0, 0.16), Vector3(-w * 0.44, y, face), trim)
					put.call(Vector3(0.3, 3.0, 0.16), Vector3(w * 0.44, y, face), trim)
		y += 3.0


static func _roof(poly: LowPoly, style: int, w: float, h: float, color: Color, trim: Color, sign: Color) -> void:
	var rng := poly.rng
	if style == 0: # Satteldach
		var r := w / 2.0 + 0.3
		var top := Vector3(0, h + 2.4, 0)
		var tile := Color(0.76, 0.36, 0.28).lerp(sign, 0.25)
		var a := Vector3(-r, h, r)
		var b := Vector3(r, h, r)
		var c := Vector3(r, h, -r)
		var d := Vector3(-r, h, -r)
		var front := top + Vector3(0, 0, r)
		var back := top - Vector3(0, 0, r)
		poly.quad(a, front, back, d, tile)
		poly.quad(b, c, back, front, tile.darkened(0.1))
		poly.tri(a, b, front, color.lightened(0.08))
		poly.tri(b, a, front, color.lightened(0.08))
		poly.tri(c, d, back, color)
		poly.tri(d, c, back, color)
		poly.block(Vector3(0.8, 2.0, 0.8), Vector3(w * 0.22, h + 1.6, -w * 0.2), color.darkened(0.3))
		return
	poly.block(Vector3(w + 0.4, 0.4, w + 0.4), Vector3(0, h + 0.05, 0), trim)
	poly.block(Vector3(w - 0.4, 0.1, w - 0.4), Vector3(0, h + 0.27, 0), color.darkened(0.45))
	match rng.randi() % 4:
		0: # Wasserturm
			for i in 4:
				poly.block(Vector3(0.14, 1.5, 0.14), Vector3(-1.2 + 1.5 * (i % 2), h + 1.0, -1.2 + 1.5 * (i / 2)), DARK)
			poly.cone(1.1, 1.1, 1.8, Vector3(-0.45, h + 1.7, -0.45), WOOD, 10)
			poly.cone(1.25, 0.0, 0.9, Vector3(-0.45, h + 3.5, -0.45), WOOD.darkened(0.3), 10)
		1: # Dachgarten
			poly.block(Vector3(w - 1.4, 0.2, w - 1.4), Vector3(0, h + 0.35, 0), LEAF)
			for i in 3:
				poly.tree(Vector3((i - 1) * 1.7, h + 0.4, 0.8 - (i % 2) * 1.6), 2.6, LEAF.lightened(0.08 * i))
			poly.block(Vector3(1.4, 0.1, 0.5), Vector3(0, h + 0.8, 1.6), WOOD)
		2: # Leuchtreklame
			poly.block(Vector3(0.15, 2.4, 0.15), Vector3(-1.4, h + 1.4, 0), DARK)
			poly.block(Vector3(0.15, 2.4, 0.15), Vector3(1.4, h + 1.4, 0), DARK)
			poly.block(Vector3(4.2, 1.7, 0.24), Vector3(0, h + 2.4, 0), DARK)
			poly.block(Vector3(3.9, 1.4, 0.3), Vector3(0, h + 2.4, 0), sign.lightened(0.1) * 1.25, Vector3.ZERO, true)
			poly.cone(0.46, 0.46, 0.4, Vector3(-1.1, h + 2.4, -0.2), CREAM * 1.3, 10, Vector3(PI / 2.0, 0, 0))
			for i in 2:
				poly.block(Vector3(1.7, 0.24, 0.36), Vector3(0.7, h + 2.65 - i * 0.5, 0), CREAM * 1.3, Vector3.ZERO, true)
		_: # Lüfter und Antenne
			for i in 3:
				poly.block(Vector3(1.1, 0.8, 0.9), Vector3(-1.6 + i * 1.5, h + 0.7, 1.2 - i % 2 * 2.0), STONE.darkened(0.1 * i))
			poly.block(Vector3(1.8, 1.6, 1.8), Vector3(0.8, h + 1.1, 0.9), color.darkened(0.15))
	if h > 18.0:
		poly.cone(0.18, 0.05, 5.0, Vector3(0.2, h + 0.3, 0.2), STEEL, 5)
		poly.rock(Vector3.ONE * 0.24, Vector3(0.2, h + 5.4, 0.2), Color(2.4, 0.4, 0.3), 0.0, 6)


## Trümmer eines Hauses: Mauerreste, Stahlträger, Schutt und Glut.
static func rubble(root: Node3D, color: Color, random_seed: int) -> void:
	var poly := LowPoly.new(random_seed)
	var rng := poly.rng
	for i in 4: # stehengebliebene Ecken
		var at := Vector3(2.5 if i % 2 else -2.5, 0, 2.5 if i / 2 else -2.5)
		var tall := rng.randf_range(0.8, 2.6)
		poly.block(Vector3(0.5, tall, 1.6), at + Vector3(0, tall / 2.0, 0), color.darkened(0.15), Vector3(0, 0, rng.randf_range(-0.12, 0.12)))
		poly.block(Vector3(1.4, tall * 0.6, 0.5), at * Vector3(0.75, 1, 1) + Vector3(0, tall * 0.3, 0), color.darkened(0.25))
	for i in 13:
		var size := rng.randf_range(0.5, 1.35)
		poly.rock(Vector3(size, size * 0.6, size), Vector3(rng.randf_range(-2.5, 2.5), 0.25, rng.randf_range(-2.5, 2.5)), [color.darkened(0.2), STONE.darkened(0.25), color.darkened(0.4)][i % 3], 0.45, 6)
	for i in 4:
		poly.block(Vector3(0.16, 0.16, rng.randf_range(2.5, 4.5)), Vector3(rng.randf_range(-1.6, 1.6), 1.0, rng.randf_range(-1.6, 1.6)), Color(0.55, 0.3, 0.22), Vector3(rng.randf_range(-0.7, 0.7), rng.randf() * TAU, 0))
	for i in 5:
		poly.block(Vector3(0.4, 0.12, 0.3), Vector3(rng.randf_range(-2.2, 2.2), 0.5, rng.randf_range(-2.2, 2.2)), Color(1.9, 0.6, 0.15), Vector3(0.2, i, 0.2), true)
	poly.commit(root)


# --- Straßen, Basis, Umland ------------------------------------------------------------------

static func scenery(root: Node3D, city: Array[Dictionary]) -> void:
	_streets(root)
	_blocks(root, city)
	_plaza(root)
	_base(root)
	_airfield(root)
	_surroundings(root)


static func _streets(root: Node3D) -> void:
	var poly := LowPoly.new(301)
	var line := Color(0.95, 0.9, 0.72)
	for s in Rules.STREETS:
		for k in range(-28, 29, 2):
			_flat(poly, Vector2(0.25, 1.6), Vector3(s, 0.055, k * 2.2), line)
			_flat(poly, Vector2(1.6, 0.25), Vector3(k * 2.2, 0.055, s), line)
		for t in Rules.STREETS: # Zebrastreifen an jeder Kreuzung
			for i in 6:
				for side: float in [-1.0, 1.0]:
					_flat(poly, Vector2(0.55, 1.7), Vector3(s - 2.9 + i * 1.16, 0.065, t + side * 5.0), CREAM)
					_flat(poly, Vector2(1.7, 0.55), Vector3(s + side * 5.0, 0.065, t - 2.9 + i * 1.16), CREAM)
	poly.commit(root, false)


static func _blocks(root: Node3D, city: Array[Dictionary]) -> void:
	var taken := {}
	for b in city:
		taken[Vector2i(roundi(b["pos"].x), roundi(b["pos"].z))] = true
	for bx in Rules.BLOCKS:
		var poly := LowPoly.new(320 + bx) # je Streifen ein Mesh, damit nur Sichtbares gezeichnet wird
		var rng := poly.rng
		for bz in Rules.BLOCKS:
			var center := Rules.block_center(Vector2i(bx, bz))
			var half := Rules.BLOCK_SIZE / 2.0
			for i in 9: # Gehwegplatten
				var t := -half + 0.9 + i * (Rules.BLOCK_SIZE - 1.8) / 8.0
				for side: float in [-1.0, 1.0]:
					_flat(poly, Vector2(1.6, 0.9), center + Vector3(t, 0.175, side * (half - 0.5)), STONE.lightened(0.05 + 0.08 * (i % 2)))
					_flat(poly, Vector2(0.9, 1.6), center + Vector3(side * (half - 0.5), 0.175, t), STONE.lightened(0.05 + 0.08 * (i % 2)))
			if bx == 2 and bz == 2:
				continue
			for corner in 4: # Laternen und Straßenbäume
				var out := Vector3(1 if corner % 2 else -1, 0, 1 if corner / 2 else -1)
				if corner == 0 or corner == 3:
					poly.lamp(center + out * (half - 0.6), 4.4)
				else:
					poly.tree(center + out * (half - 0.8), rng.randf_range(3.0, 4.2), LEAF.lightened(rng.randf() * 0.14))
			for lx in 2:
				for lz in 2:
					var lot := center + Vector3((lx - 0.5) * Rules.LOT, 0.18, (lz - 0.5) * Rules.LOT)
					if taken.has(Vector2i(roundi(lot.x), roundi(lot.z))):
						continue
					poly.block(Vector3(6.2, 0.06, 6.2), lot, LEAF) # Grünfläche: kleiner Park
					poly.tree(lot + Vector3(-1.6, 0, -1.4), 5.0, LEAF.lightened(0.1))
					poly.tree(lot + Vector3(1.7, 0, 1.3), 4.0, Color(0.93, 0.6, 0.35))
					poly.block(Vector3(1.8, 0.12, 0.5), lot + Vector3(1.4, 0.5, -1.4), WOOD)
					poly.block(Vector3(1.8, 0.5, 0.1), lot + Vector3(1.4, 0.85, -1.66), WOOD)
					for i in 7:
						poly.rock(Vector3(0.22, 0.18, 0.22), lot + Vector3(rng.randf_range(-2.8, 2.8), 0.12, rng.randf_range(-2.8, 2.8)), SIGNS[i % 5], 0.0, 5)
			for i in 2: # geparkte Autos am Bordstein
				if rng.randf() < 0.75:
					var side := 1.0 if rng.randf() < 0.5 else -1.0
					_car(poly, center + Vector3(side * (half + 1.1), 0.05, rng.randf_range(-5.0, 5.0)), 0.0, SIGNS[rng.randi() % 5])
		poly.commit(root)


static func _car(poly: LowPoly, at: Vector3, turn: float, color: Color) -> void:
	var basis := Basis(Vector3.UP, turn)
	poly.box(Vector3(1.6, 0.6, 3.6), Transform3D(basis, at + Vector3(0, 0.6, 0)), color)
	poly.box(Vector3(1.4, 0.55, 1.9), Transform3D(basis, at + basis * Vector3(0, 1.15, 0.15)), GLASS)
	poly.box(Vector3(1.42, 0.1, 1.7), Transform3D(basis, at + basis * Vector3(0, 1.46, 0.15)), color.lightened(0.1))
	for x: float in [-0.75, 0.75]:
		for z: float in [-1.15, 1.15]:
			poly.box(Vector3(0.24, 0.62, 0.62), Transform3D(basis, at + basis * Vector3(x, 0.32, z)), DARK)
		poly.box(Vector3(0.32, 0.2, 0.06), Transform3D(basis, at + basis * Vector3(x * 0.7, 0.68, -1.82)), LIT, true)


## Platz in der Mitte: Brunnen mit steinernem Fisch, Beete, Bänke.
static func _plaza(root: Node3D) -> void:
	var poly := LowPoly.new(340)
	for ring in 3:
		for i in 18:
			var a := TAU * i / 18.0 + ring * 0.17
			var r := 4.9 + ring * 1.15
			poly.block(Vector3(1.05, 0.03, 1.2 + ring * 0.35), Vector3(cos(a) * r, 0.18, sin(a) * r), STONE.lightened(0.14 if (i + ring) % 2 else 0.02), Vector3(0, -a, 0))
	poly.cone(4.0, 4.0, 0.8, Vector3.ZERO, STONE, 16)
	poly.cone(4.2, 4.2, 0.2, Vector3(0, 0.72, 0), CREAM, 16)
	poly.cone(3.5, 3.5, 0.03, Vector3(0, 0.92, 0), Color(0.35, 0.72, 0.86), 16)
	poly.cone(0.9, 0.55, 1.8, Vector3(0, 0.8, 0), CREAM, 9)
	poly.cone(0.7, 1.7, 0.35, Vector3(0, 2.6, 0), CREAM, 12)
	poly.rock(Vector3(0.55, 1.05, 0.7), Vector3(0, 3.9, 0), Color(0.45, 0.68, 0.66), 0.0, 9)
	poly.block(Vector3(0.12, 0.9, 1.2), Vector3(0, 4.95, 0.2), Color(0.4, 0.6, 0.6), Vector3(0.6, 0, 0))
	for i in 8:
		var a := TAU * i / 8.0
		poly.cone(0.07, 0.03, 1.5, Vector3(cos(a) * 1.5, 2.6, sin(a) * 1.5), Color(0.75, 0.93, 1.0), 4, Vector3(sin(a) * 0.5, 0, -cos(a) * 0.5))
	for i in 4:
		var out := Vector3(1 if i % 2 else -1, 0, 1 if i / 2 else -1) * 6.6
		poly.cone(1.1, 1.1, 0.5, out + Vector3(0, 0.15, 0), STONE, 8)
		poly.tree(out + Vector3(0, 0.5, 0), 4.4, Color(0.95, 0.66, 0.42))
	poly.commit(root)


static func _base(root: Node3D) -> void:
	var poly := LowPoly.new(350)
	var rng := poly.rng
	var z := Rules.BASE_Z
	var olive := Color(0.48, 0.55, 0.36)
	for x: float in [-30.0, -14.0, 14.0, 26.0]: # Sandsäcke
		for row in 3:
			for i in 7 - row:
				poly.rock(Vector3(0.5, 0.2, 0.42), Vector3(x - 2.7 + i * 0.9 + row * 0.45, 0.2 + row * 0.32, z - 6.5), Color(0.82, 0.72, 0.5).darkened(rng.randf() * 0.1), 0.08, 7)
	for i in 3: # Zelte hinter der Basis
		var at := Vector3(-14.0 + i * 9.0, 0.1, z + 9.5)
		for side: float in [-1.0, 1.0]:
			poly.block(Vector3(3.9, 0.12, 5.2), at + Vector3(side * 1.45, 1.5, 0), olive.lightened(0.05 * i), Vector3(0, 0, side * -0.95))
		poly.block(Vector3(3.6, 1.6, 0.1), at + Vector3(0, 0.8, -2.3), olive.darkened(0.2))
		poly.block(Vector3(1.0, 1.7, 0.14), at + Vector3(0, 0.85, -2.34), LIT, Vector3.ZERO, true)
	poly.cone(0.12, 0.1, 9.0, Vector3(12, 0, z + 6), STEEL, 6) # Fahne
	for k in 4:
		poly.block(Vector3(0.62, 1.4, 0.06), Vector3(12.4 + k * 0.6, 8.2 + 0.08 * sin(k * 1.6), z + 6 + 0.12 * sin(k * 1.3)), Color(0.3, 0.6, 0.62) if k % 2 else CREAM)
	# Radar
	poly.block(Vector3(2.4, 2.4, 2.4), Vector3(20, 1.2, z + 9), olive)
	poly.cone(0.2, 0.2, 1.4, Vector3(20, 2.4, z + 9), STEEL, 6)
	poly.cone(0.4, 2.0, 0.9, Vector3(20, 3.8, z + 9), CREAM, 12, Vector3(-0.8, 0.4, 0))
	for i in 9: # Kisten und Fässer
		var at := Vector3(-22.0 + (i % 3) * 1.3, 0.55 + (i / 6) * 1.0, z + 8.0 + (i / 3 % 2) * 1.3)
		poly.block(Vector3(1.15, 1.0, 1.15), at, WOOD.lightened(rng.randf() * 0.12))
	# Gerüst um die Mecha-Plattform, nach vorn (Stadt) offen
	var pad := Rules.MECHA_PAD
	for side: float in [-1.0, 1.0]:
		for y in 5:
			poly.block(Vector3(0.24, 0.24, 4.4), pad + Vector3(side * 6.6, 1.5 + y * 2.6, 3.4), Color(0.95, 0.72, 0.2))
			poly.block(Vector3(0.18, 3.0, 0.18), pad + Vector3(side * 6.6, 1.5 + y * 2.6, 3.4), Color(0.95, 0.72, 0.2), Vector3(0.95 if y % 2 else -0.95, 0, 0))
		for dz: float in [1.2, 5.6]:
			poly.block(Vector3(0.34, 13.0, 0.34), pad + Vector3(side * 6.6, 6.5, dz), Color(0.95, 0.72, 0.2))
		poly.block(Vector3(0.6, 0.6, 0.6), pad + Vector3(side * 6.6, 13.3, 1.2), Color(2.4, 0.5, 0.2), Vector3.ZERO, true)
	poly.block(Vector3(13.6, 0.4, 0.4), pad + Vector3(0, 12.9, 5.6), Color(0.95, 0.72, 0.2))
	for i in 20: # Warnstreifen rund um die Plattform
		var a := TAU * i / 20.0
		poly.block(Vector3(0.75, 0.03, 0.8), pad + Vector3(cos(a) * 4.6, 0.19, sin(a) * 4.6), DARK if i % 2 else Color(0.98, 0.78, 0.2), Vector3(0, -a, 0))
	poly.commit(root)


static func _airfield(root: Node3D) -> void:
	var poly := LowPoly.new(360)
	for k in range(-5, 6):
		poly.block(Vector3(0.4, 0.02, 2.5), Vector3(-74, 0.12, 62 + k * 4.5), CREAM)
		for x: float in [-83.6, -72.4]:
			poly.block(Vector3(0.3, 0.3, 0.3), Vector3(x, 0.25, 62 + k * 4.5), Color(0.6, 1.3, 2.0), Vector3.ZERO, true)
	# Hangar hinter der Piste, offen zu den Flugzeugen
	for i in 9:
		var a := PI * i / 8.0
		poly.block(Vector3(0.3, 2.9, 13.0), Vector3(-89.5 + cos(a) * 0.5, 0, 58) + Vector3(0, sin(a) * 6.4 + 0.4, 0) + Vector3(cos(a) * 5.0, 0, 0), Color(0.68, 0.72, 0.76).darkened(0.06 * (i % 2)), Vector3(0, 0, a - PI))
	poly.block(Vector3(1.6, 5.0, 1.6), Vector3(-68, 2.5, 82), CREAM) # Tower
	poly.block(Vector3(3.2, 1.7, 3.2), Vector3(-68, 5.8, 82), GLASS)
	poly.block(Vector3(3.6, 0.3, 3.6), Vector3(-68, 6.8, 82), SIGNS[0])
	poly.cone(0.06, 0.06, 5.0, Vector3(-70, 0, 38), STEEL, 5) # Windsack
	for k in 4:
		poly.cone(0.42 - k * 0.07, 0.36 - k * 0.07, 0.7, Vector3(-70 + k * 0.68, 4.8 - k * 0.08, 38), SIGNS[0] if k % 2 == 0 else CREAM, 8, Vector3(0, 0, -PI / 2.0))
	poly.commit(root)


## Wiesen mit Bäumen und Höfen am Stadtrand, Hafen im Osten, Berge ringsum.
static func _surroundings(root: Node3D) -> void:
	var near := LowPoly.new(4711)
	var rng := near.rng
	for i in 95:
		var angle := rng.randf() * TAU
		var dist := rng.randf_range(69.0, 104.0)
		var at := Vector3(cos(angle) * dist, 0, sin(angle) * dist)
		if maxf(absf(at.x), absf(at.z)) < 67.0 or at.distance_to(Vector3(0, 0, Rules.BASE_Z)) < 40.0 or at.distance_to(Rules.MECHA_PAD) < 13.0 \
				or Vector2(at.x + 78.0, at.z - 62.0).length() < 30.0 or at.distance_to(Rules.MONSTER_SPAWN) < 14.0 or at.x > 90.0:
			continue
		if i % 9 == 0:
			near.house(at, Vector3(5, 3, 6), [CREAM, Color(0.9, 0.7, 0.55), Color(0.72, 0.82, 0.85)][i % 3], Color(0.75, 0.36, 0.28))
		elif i % 3 == 0:
			near.pine(at, rng.randf_range(4.5, 7.5))
		else:
			near.tree(at, rng.randf_range(4.0, 6.5), LEAF.lightened(rng.randf() * 0.16))
	near.commit(root)
	var far := LowPoly.new(372)
	var random := far.rng
	# Hafen im Osten: Kai, Wasser, Kräne, Frachter
	far.block(Vector3(110, 0.12, 260), Vector3(155, 0.02, 0), Color(0.26, 0.5, 0.62))
	for i in 60:
		far.block(Vector3(random.randf_range(3, 8), 0.02, 0.3), Vector3(random.randf_range(106, 170), 0.1, random.randf_range(-100, 100)), Color(0.72, 0.8, 0.8))
	far.block(Vector3(5, 1.2, 230), Vector3(100.5, 0.3, 0), STONE.darkened(0.12))
	for i in 4:
		var at := Vector3(101.0, 0.9, -66.0 + i * 42.0)
		var tint: Color = SIGNS[i % 5]
		for z: float in [-3.0, 3.0]:
			far.block(Vector3(0.7, 17.0, 0.7), at + Vector3(0, 8.5, z), tint)
		far.block(Vector3(24.0, 0.9, 1.4), at + Vector3(6, 17.0, 0), tint)
		far.block(Vector3(2.4, 2.0, 2.4), at + Vector3(0, 15.4, 0), CREAM)
		far.block(Vector3(0.1, 7.0, 0.1), at + Vector3(13, 13.0, 0), DARK)
		far.block(Vector3(2.2, 2.0, 4.6), at + Vector3(13, 8.6, 0), SIGNS[(i + 2) % 5])
	for i in 2:
		var at := Vector3(124.0, 0.0, -45.0 + i * 88.0)
		far.block(Vector3(11, 5.0, 46), at + Vector3(0, 1.8, 0), [Color(0.62, 0.24, 0.24), Color(0.22, 0.36, 0.5)][i])
		far.block(Vector3(11.4, 0.6, 46.4), at + Vector3(0, 4.4, 0), CREAM)
		far.block(Vector3(8, 9, 6), at + Vector3(0, 9.0, 17), CREAM)
		far.block(Vector3(8.2, 1.1, 6.2), at + Vector3(0, 11.0, 17), GLASS)
		far.cone(1.4, 1.2, 4.0, at + Vector3(0, 13.4, 18), SIGNS[i], 9)
		for n in 18:
			far.block(Vector3(2.8, 2.4, 6.0), at + Vector3((n % 3 - 1) * 3.0, 6.0 + (n / 9) * 2.5, -17.0 + (n / 3 % 3) * 8.0), SIGNS[(n * 7 + i) % 5].darkened(random.randf() * 0.15))
	for i in 34: # Berge, zum Hafen hin offen
		var a := lerpf(0.55, TAU - 0.55, i / 33.0)
		for ring in 2:
			var r := 140.0 + ring * 34.0 + random.randf_range(-7, 7)
			var tall := random.randf_range(18, 32) + ring * 24.0
			var tone := Color(0.45, 0.58, 0.42).lerp(Color(0.6, 0.52, 0.66), 0.35 + ring * 0.4).lightened(random.randf() * 0.06)
			var at := Vector3(cos(a + ring * 0.09) * r, -1.0, sin(a + ring * 0.09) * r)
			far.cone(tall * 0.95, tall * 0.4, tall * 0.62, at, tone, 7, Vector3(0, i, 0))
			far.cone(tall * 0.4, 0.0, tall * 0.45, at + Vector3(0, tall * 0.62, 0), Color(0.97, 0.9, 0.88) if ring else tone.lightened(0.1), 7, Vector3(0, i, 0))
	far.commit(root, false)
