extends Node3D
## Kulissen der Jump-and-Run-Strecken: Wolkenreich mit Inseln und Ballons, Festung über der Lava, versunkener
## Dschungeltempel. Dazu das Beiwerk unter und an den Plattformen (underside, bar, gate). Nur Optik, feste Saat,
## auf dem dedizierten Server ohne Wirkung. Alles hält Abstand zur Strecke (x zwischen -CLEAR und CLEAR bleibt
## frei), damit man nichts davon für eine Plattform hält.

const LowPoly := preload("res://minigames/shared/low_poly.gd")

const CLEAR := 15.0
const STRETCH := 60.0 # so lang ist ein Stück mit eigenem Mesh

const CLOUD := Color(0.8, 0.84, 0.95)
const BASALT := Color(0.24, 0.21, 0.25)
const RUIN := Color(0.6, 0.57, 0.45)
const JUNGLE := Color(0.2, 0.46, 0.2)

var _floating: Array = [] # [Knoten, Grundhöhe, Versatz, Weite]
var _time := 0.0


func _process(delta: float) -> void:
	_time += delta
	for item: Array in _floating:
		var node: Node3D = item[0]
		node.position.y = item[1] + sin(_time * 0.5 + item[2]) * item[3]
		node.rotation.y += delta * 0.03


## style: clouds, lava oder water. length = Länge der Strecke, floor_y = Höhe von Lava/Wasser.
func build(style: String, length: float, floor_y: float) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var pieces := ceili((length + 40.0) / STRETCH)
	for i in pieces:
		var poly := LowPoly.new(100 + i)
		var from := 20.0 - i * STRETCH
		match style:
			"clouds": _sky_piece(poly, from, floor_y)
			"lava": _fortress_piece(poly, from, floor_y, i)
			_: _jungle_piece(poly, from, floor_y)
		poly.commit(self, style != "clouds")
	match style:
		"clouds": _sky_end(length)
		"lava": _fortress_end(length, floor_y)
		_: _jungle_end(length, floor_y)


# --- An den Plattformen ------------------------------------------------------------------------------

## Was unter einer Plattform hängt: Wolkenbausch, Basaltzapfen oder Wurzeln. half = halbe Größe.
static func underside(style: String, half: Vector3, number: int) -> Node3D:
	var root := Node3D.new()
	if NetworkManager.is_dedicated_server():
		return root
	var poly := LowPoly.new(number)
	var rng := poly.rng
	var y := -half.y
	match style:
		"clouds":
			for i in 3:
				var r := minf(half.x, half.z) * rng.randf_range(0.45, 0.7)
				poly.rock(Vector3(r * 1.3, r * 0.6, r), Vector3((i - 1) * half.x * 0.5, y - r * 0.15, rng.randf_range(-0.3, 0.3) * half.z),
						CLOUD.darkened(0.04 * i), 0.1, 7)
		"lava":
			for i in 4:
				var spot := Vector3((-0.5 if i % 2 else 0.5) * half.x, y + 0.02, (-0.5 if i < 2 else 0.5) * half.z)
				var r := minf(half.x, half.z) * 0.42
				poly.cone(r, 0.0, rng.randf_range(0.7, 2.0) * minf(1.0, half.x), spot, BASALT.lightened(rng.randf() * 0.08), 5, Vector3(PI, rng.randf(), 0))
		_:
			for i in 7:
				var side := -1.0 if i % 2 else 1.0
				var spot := Vector3(side * (half.x + 0.03), half.y - 0.12, rng.randf_range(-0.9, 0.9) * half.z)
				if i > 3:
					spot = Vector3(rng.randf_range(-0.9, 0.9) * half.x, half.y - 0.12, half.z + 0.03)
				var long := rng.randf_range(0.5, 1.7)
				poly.block(Vector3(0.07, long, 0.07), spot - Vector3(0, long / 2.0, 0), JUNGLE.darkened(0.2))
				for k in 3:
					poly.block(Vector3(0.24, 0.05, 0.18), spot - Vector3(0, long * (0.3 + k * 0.33), 0), JUNGLE.lightened(0.12 * (k % 2)),
							Vector3(0.5, k * 2.0 + i, 0.4))
	poly.commit(root)
	return root


## Drehbalken: Stamm mit Warnstreifen und Metallkappen. full = nach beiden Seiten.
static func bar(length: float, thick: float, color: Color, full: bool) -> Node3D:
	var root := Node3D.new()
	if NetworkManager.is_dedicated_server():
		return root
	var poly := LowPoly.new(1)
	var from := -length if full else 0.0
	var steps := roundi((length - from) / 0.55)
	var part := (length - from) / steps
	for i in steps:
		var x := from + (i + 0.5) * part
		poly.block(Vector3(part, thick, thick), Vector3(x, 0, 0), color if i % 2 == 0 else Color(0.98, 0.95, 0.88))
	for x: float in ([-length, length] if full else [length]):
		poly.block(Vector3(0.24, thick + 0.12, thick + 0.12), Vector3(x - signf(x) * 0.12, 0, 0), Color(0.3, 0.3, 0.36))
	poly.commit(root)
	return root


## Zielbogen: Türme, Schachbrett-Banner, Wimpel. at = Mitte der Oberseite in der Ziellinie.
func gate(at: Vector3, color: Color) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var poly := LowPoly.new(2)
	for side: float in [-1.0, 1.0]:
		var foot := at + Vector3(side * 4.3, 0, 0)
		poly.cone(0.55, 0.45, 4.2, foot, Color(0.95, 0.93, 0.9), 8)
		poly.cone(0.68, 0.62, 0.35, foot, color, 8)
		poly.cone(0.62, 0.62, 0.25, foot + Vector3(0, 4.1, 0), color, 8)
		poly.cone(0.7, 0.0, 1.1, foot + Vector3(0, 4.35, 0), color.darkened(0.15), 8)
		poly.block(Vector3(0.05, 0.9, 0.05), foot + Vector3(0, 5.8, 0), Color(0.9, 0.9, 0.9))
		var tip := foot + Vector3(0, 6.2, 0)
		for turn in 2:
			var a := tip + Vector3(0, 0, 0)
			var b := tip + Vector3(0.8, -0.2, 0)
			var c := tip + Vector3(0, -0.42, 0)
			if turn == 0:
				poly.tri(a, b, c, Color(1.0, 0.82, 0.25))
			else:
				poly.tri(c, b, a, Color(1.0, 0.82, 0.25))
	for row in 2:
		for i in 14:
			var black := (i + row) % 2 == 0
			poly.block(Vector3(0.56, 0.45, 0.16), at + Vector3(-3.64 + i * 0.56, 3.55 + row * 0.45, 0),
					Color(0.08, 0.07, 0.1) if black else Color(0.98, 0.98, 0.98))
	for i in 9:
		poly.block(Vector3(0.16, 0.16, 0.16), at + Vector3(-3.6 + i * 0.9, 4.65, 0), Color(1.0, 0.85, 0.4), Vector3(0.6, 0.6, 0), true)
	poly.commit(self)


# --- Wolkenreich ------------------------------------------------------------------------------------

func _sky_piece(poly: LowPoly, from: float, floor_y: float) -> void:
	var rng := poly.rng
	for i in 16: # Wolkenmeer tief unten
		_cloud(poly, Vector3(rng.randf_range(-75, 75), floor_y - 22.0 + rng.randf_range(-5, 3), from - rng.randf() * STRETCH), rng.randf_range(5.0, 11.0))
	for i in 5: # einzelne Wolken neben der Strecke
		var side := -1.0 if i % 2 else 1.0
		_cloud(poly, Vector3(side * rng.randf_range(32, 65), rng.randf_range(-2, 22), from - rng.randf() * STRETCH), rng.randf_range(3.0, 6.0))
	for side: float in [-1.0, 1.0]:
		var island := LowPoly.new(rng.randi())
		_island(island, rng.randf_range(4.0, 6.5), rng.randi() % 3)
		var node := island.commit(self, false)
		node.position = Vector3(side * rng.randf_range(CLEAR + 9.0, 36.0), rng.randf_range(-4.0, 7.0), from - rng.randf_range(12.0, STRETCH - 8.0))
		_floating.append([node, node.position.y, rng.randf() * TAU, 0.7])
	var balloon := LowPoly.new(rng.randi())
	_balloon(balloon)
	var ship := balloon.commit(self, false)
	ship.position = Vector3((-1.0 if rng.randf() < 0.5 else 1.0) * rng.randf_range(24.0, 44.0), rng.randf_range(6.0, 16.0), from - rng.randf() * STRETCH)
	_floating.append([ship, ship.position.y, rng.randf() * TAU, 1.6])


func _cloud(poly: LowPoly, at: Vector3, size: float) -> void:
	for i in 4:
		var r := size * poly.rng.randf_range(0.45, 0.8)
		poly.rock(Vector3(r * 1.35, r * 0.62, r), at + Vector3((i - 1.5) * size * 0.62, poly.rng.randf_range(-0.12, 0.16) * size, poly.rng.randf_range(-0.3, 0.3) * size),
				CLOUD.lerp(Color(0.95, 0.76, 0.84), poly.rng.randf() * 0.7), 0.08, 8)


func _island(poly: LowPoly, radius: float, look: int) -> void:
	var rng := poly.rng
	poly.cone(radius * 0.92, radius, 0.8, Vector3(0, -0.8, 0), Color(0.48, 0.74, 0.4), 9)
	poly.cone(radius * 0.96, 0.0, radius * 1.5, Vector3(0, -0.8, 0), Color(0.62, 0.53, 0.56), 9, Vector3(PI, 0, 0))
	match look:
		0: # Windrad-Häuschen
			poly.house(Vector3(0, 0, 0), Vector3(3.0, 2.0, 3.4), Color(0.96, 0.9, 0.82), Color(0.85, 0.42, 0.5), rng.randf() * TAU)
			for i in 3:
				poly.tree(Vector3.RIGHT.rotated(Vector3.UP, i * 2.1) * radius * 0.72, 2.8, Color(0.98, 0.68, 0.78))
		1: # Turm
			poly.cone(1.3, 1.0, 6.5, Vector3.ZERO, Color(0.95, 0.93, 0.98), 8)
			poly.cone(1.5, 1.5, 0.4, Vector3(0, 6.3, 0), Color(0.95, 0.72, 0.3), 8)
			poly.cone(1.6, 0.0, 2.6, Vector3(0, 6.7, 0), Color(0.45, 0.55, 0.9), 8)
			poly.block(Vector3(0.5, 0.8, 0.1), Vector3(0, 4.4, 1.12), LowPoly.LAMP_LIGHT, Vector3.ZERO, true)
			for i in 4:
				poly.bush(Vector3.RIGHT.rotated(Vector3.UP, i * 1.5) * radius * 0.7, 0.7)
		_: # Hain
			for i in 6:
				var tone: Color = [Color(0.98, 0.7, 0.8), Color(0.5, 0.78, 0.45), Color(0.98, 0.82, 0.45)][i % 3]
				poly.tree(Vector3.RIGHT.rotated(Vector3.UP, i * 1.05) * radius * rng.randf_range(0.2, 0.75), rng.randf_range(2.5, 4.2), tone)


func _balloon(poly: LowPoly) -> void:
	var tones: Array[Color] = [Color(0.95, 0.42, 0.45), Color(0.98, 0.86, 0.5), Color(0.4, 0.68, 0.95)]
	var tone: Color = tones[poly.rng.randi() % 3]
	const SIDES := 12
	const RINGS := 8
	for r in RINGS:
		for s in SIDES:
			var corner := func(ring: int, slot: int) -> Vector3:
				var v := PI * ring / RINGS
				var u := TAU * slot / SIDES
				var wide := sin(v) * (3.0 if ring < 5 else 3.0 - (ring - 4) * 0.28)
				return Vector3(cos(u) * wide, 3.4 + cos(v) * 3.3 - (0.7 if ring == RINGS else 0.0), sin(u) * wide)
			var shade := (tone if s % 2 == 0 else Color(0.98, 0.95, 0.9)).darkened(0.03 * r)
			if r > 0:
				poly.tri(corner.call(r, s), corner.call(r + 1, s + 1), corner.call(r, s + 1), shade)
			poly.tri(corner.call(r, s), corner.call(r + 1, s), corner.call(r + 1, s + 1), shade)
	poly.block(Vector3(1.2, 0.9, 1.2), Vector3(0, -2.2, 0), Color(0.62, 0.42, 0.25))
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		poly.block(Vector3(0.05, 2.2, 0.05), Vector3(corner.x * 0.55, -0.7, corner.y * 0.55), Color(0.4, 0.3, 0.25))


## Regenbogen hinter dem Ziel.
func _sky_end(length: float) -> void:
	var poly := LowPoly.new(3)
	var tones: Array[Color] = [Color(0.95, 0.4, 0.42), Color(0.98, 0.65, 0.35), Color(0.98, 0.88, 0.45), Color(0.5, 0.85, 0.5), Color(0.42, 0.68, 0.98), Color(0.7, 0.5, 0.92)]
	const STEPS := 30
	for band in tones.size():
		var outer := 46.0 - band * 2.2
		for i in STEPS:
			var a := PI * i / STEPS
			var b := PI * (i + 1) / STEPS
			var spot := func(angle: float, r: float) -> Vector3: return Vector3(cos(angle) * r, sin(angle) * r - 12.0, -length - 55.0)
			poly.quad(spot.call(b, outer), spot.call(a, outer), spot.call(a, outer - 2.2), spot.call(b, outer - 2.2), tones[band])
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.disable_fog = true # sonst bleibt auf die Entfernung nur ein weißer Bogen
	poly.commit(self, false, paint)
	var clouds := LowPoly.new(4)
	for side: float in [-1.0, 1.0]:
		for i in 3:
			_cloud(clouds, Vector3(side * (38.0 + i * 6.0), -12.0 + i, -length - 50.0 - i * 4.0), 9.0)
	clouds.commit(self, false)


# --- Festung über der Lava ----------------------------------------------------------------------------

func _fortress_piece(poly: LowPoly, from: float, floor_y: float, number: int) -> void:
	var rng := poly.rng
	for side: float in [-1.0, 1.0]:
		# Mauer mit Zinnen und einem Turm je Stück
		var x := side * 30.0
		var top := 7.0
		var tall := top - floor_y + 2.0
		poly.block(Vector3(3.0, tall, STRETCH + 0.1), Vector3(x, top - tall / 2.0, from - STRETCH / 2.0), BASALT.lightened(0.05))
		poly.block(Vector3(3.6, 0.8, STRETCH + 0.1), Vector3(x, top - 1.2, from - STRETCH / 2.0), BASALT.lightened(0.12))
		for i in 15:
			poly.block(Vector3(3.2, 1.5, 2.2), Vector3(x, top + 0.75, from - 2.0 - i * 4.0), BASALT.lightened(0.09 + 0.05 * (i % 2)))
		for i in 7: # Bogenfenster mit Glut dahinter
			var z := from - 5.0 - i * 8.4
			poly.block(Vector3(0.3, 2.2, 1.3), Vector3(x - side * 1.5, top - 5.0, z), Color(1.0, 0.45, 0.12), Vector3.ZERO, true)
			poly.block(Vector3(0.5, 0.35, 1.9), Vector3(x - side * 1.6, top - 3.7, z), BASALT.lightened(0.2))
			poly.block(Vector3(0.8, tall, 0.9), Vector3(x - side * 1.6, top - 1.6 - tall / 2.0, z + 4.2), BASALT.lightened(0.02))
		var tower := Vector3(x, floor_y - 1.0, from - (14.0 if side > 0.0 else 40.0))
		var height := 24.0 + (number % 3) * 4.0
		poly.cone(5.2, 4.0, height, tower, BASALT, 8)
		poly.cone(4.0, 5.2, 1.6, tower + Vector3(0, height, 0), BASALT.lightened(0.1), 8)
		poly.cone(5.0, 0.0, 7.0, tower + Vector3(0, height + 1.6, 0), Color(0.42, 0.13, 0.13), 8)
		for k in 3:
			for turn: float in [0.0, PI / 2.0, -PI / 2.0]:
				var out := Vector3(-side, 0, 0).rotated(Vector3.UP, turn)
				poly.block(Vector3(0.4, 1.8, 0.9), tower + out * (4.6 - k * 0.3) + Vector3(0, height * 0.45 + k * 4.2, 0), Color(1.0, 0.55, 0.18),
						Vector3(0, turn, 0), true)
		# Banner und Lavafall aus der Mauer
		var banner := Vector3(x - side * 1.75, top - 2.6, from - 26.0)
		poly.block(Vector3(0.12, 4.6, 2.2), banner, Color(0.62, 0.14, 0.14))
		poly.block(Vector3(0.16, 1.0, 1.0), banner, Color(0.95, 0.7, 0.25), Vector3(PI / 4.0, 0, 0))
		var spill := Vector3(x - side * 1.9, 0, from - 51.0)
		poly.block(Vector3(1.0, 0.7, 3.2), spill + Vector3(0, top - 4.2, 0), BASALT.lightened(0.18))
		poly.block(Vector3(0.5, top - 4.4 - floor_y, 2.0), spill + Vector3(-side * 0.5, (top - 4.4 + floor_y) / 2.0, 0), Color(1.0, 0.48, 0.1), Vector3.ZERO, true)
		poly.block(Vector3(0.6, top - 4.4 - floor_y, 0.7), spill + Vector3(-side * 0.55, (top - 4.4 + floor_y) / 2.0, 0.3), Color(1.0, 0.8, 0.3), Vector3.ZERO, true)
	# Basaltsäulen in Gruppen, unterhalb der Strecke
	for i in 12:
		var side := -1.0 if i % 2 else 1.0
		var spot := Vector3(side * rng.randf_range(CLEAR - 4.0, 25.0), floor_y - 1.0, from - rng.randf() * STRETCH)
		for k in 4:
			poly.cone(1.1, 1.05, rng.randf_range(1.2, 3.4), spot + Vector3((k % 2) * 1.8, 0, (k / 2) * 1.7 + (k % 2) * 0.9), BASALT.lightened(rng.randf() * 0.12), 6)


## Vulkan hinter dem Ziel, Glutflocken über der ganzen Strecke.
func _fortress_end(length: float, floor_y: float) -> void:
	var poly := LowPoly.new(9)
	var foot := Vector3(0, floor_y - 2.0, -length - 95.0)
	poly.cone(75.0, 14.0, 62.0, foot, Color(0.2, 0.15, 0.18), 13)
	for i in 5: # Lavaströme an der Flanke
		var a := PI / 2.0 + (i - 2) * 0.42
		var last := foot + Vector3(cos(a) * 14.0, 62.0, sin(a) * 14.0)
		for k in range(1, 6):
			var f := k / 5.0
			var bend := a + sin(k * 1.7 + i) * 0.07
			var r := lerpf(14.0, 75.0, f) + 1.0
			var here := foot + Vector3(cos(bend) * r, 62.0 * (1.0 - f), sin(bend) * r)
			var wide := Vector3(-sin(a), 0, cos(a)) * lerpf(1.6, 3.2, f)
			poly.quad(last - wide, last + wide, here + wide, here - wide, Color(1.0, 0.45, 0.1), true)
			poly.quad(here - wide, here + wide, last + wide, last - wide, Color(1.0, 0.45, 0.1), true)
			last = here
	poly.cone(14.5, 13.0, 2.0, foot + Vector3(0, 61.0, 0), Color(0.9, 0.35, 0.1), 13)
	for i in 9:
		poly.rock(Vector3(10 + i * 2.0, 6 + i, 9), foot + Vector3(sin(i * 2.4) * 9.0 + i * 3.0, 68.0 + i * 7.0, 0), Color(0.3, 0.2, 0.22).lightened(i * 0.02), 0.15, 8)
	poly.commit(self, false)
	for i in ceili(length / 45.0):
		_specks(Vector3(0, 2.0, -i * 45.0 - 10.0), Vector3(24, 9, 24), Color(1.0, 0.5, 0.15), 40, 0.07, 1.2)


# --- Versunkener Tempel ----------------------------------------------------------------------------------

func _jungle_piece(poly: LowPoly, from: float, floor_y: float) -> void:
	var rng := poly.rng
	for side: float in [-1.0, 1.0]:
		# Ufer mit Felswand und Wald
		for i in 6:
			var z := from - (i + 0.5) * STRETCH / 6.0
			poly.rock(Vector3(9.0, 5.0 + rng.randf() * 3.0, 8.0), Vector3(side * rng.randf_range(38, 42), floor_y, z), Color(0.36, 0.42, 0.3).lightened(rng.randf() * 0.06), 0.16, 8)
			poly.rock(Vector3(9.0, 12.0 + rng.randf() * 7.0, 8.0), Vector3(side * rng.randf_range(54, 60), floor_y, z), JUNGLE.darkened(0.25 + rng.randf() * 0.1), 0.18, 8)
		for i in 5:
			_giant(poly, Vector3(side * rng.randf_range(27, 38), floor_y - 0.5, from - (i + rng.randf()) * STRETCH / 5.0), rng.randf_range(15.0, 23.0))
		# Ruinen im Wasser: Säulen, manche umgekippt, und ein Steinkopf
		for i in 4:
			var spot := Vector3(side * rng.randf_range(CLEAR, 22.0), floor_y - 0.6, from - (i + rng.randf()) * STRETCH / 4.0)
			var height := rng.randf_range(2.0, 7.0)
			poly.cone(1.15, 1.15, 0.9, spot, RUIN.darkened(0.15), 8)
			poly.cone(0.8, 0.72, height, spot + Vector3(0, 0.9, 0), RUIN, 8, Vector3(0, 0, rng.randf_range(-0.12, 0.12)))
			if height > 5.0:
				poly.block(Vector3(2.2, 0.6, 2.2), spot + Vector3(0, height + 1.1, 0), RUIN.lightened(0.06))
				poly.rock(Vector3(1.4, 0.35, 1.3), spot + Vector3(0, height + 1.45, 0), JUNGLE.lightened(0.1), 0.2, 7)
		_idol(poly, Vector3(side * 21.0, floor_y - 0.5, from - (18.0 if side > 0.0 else 46.0)), -side)
		# Wasserfall über die Felsen
		var fall := Vector3(side * 33.0, floor_y, from - (44.0 if side > 0.0 else 16.0))
		poly.rock(Vector3(5.0, 13.0, 6.0), fall + Vector3(side * 5.0, 0, 0), Color(0.42, 0.44, 0.38), 0.12, 8)
		poly.block(Vector3(0.6, 11.5, 3.4), fall + Vector3(side * 0.2, 5.4, 0), Color(0.55, 0.84, 0.9), Vector3(0, 0, -side * 0.1))
		for k in 3:
			poly.block(Vector3(0.7, 11.5, 0.45), fall + Vector3(side * 0.12, 5.4, -1.1 + k * 1.1), Color(0.88, 0.97, 1.0), Vector3(0, 0, -side * 0.1))
		for k in 5:
			poly.rock(Vector3(1.2, 0.6, 1.0), fall + Vector3(-side * 0.8, 0.2, -2.0 + k), Color(0.93, 0.98, 1.0), 0.2, 6)
	for i in 14: # Seerosen
		var spot := Vector3((-1.0 if i % 2 else 1.0) * rng.randf_range(6.0, 20.0), floor_y + 0.5, from - rng.randf() * STRETCH)
		poly.cone(0.9, 0.9, 0.08, spot, JUNGLE.lightened(0.15 + rng.randf() * 0.1), 8)
		if i % 3 == 0:
			poly.cone(0.12, 0.4, 0.35, spot, Color(0.98, 0.6, 0.78), 6)


func _giant(poly: LowPoly, at: Vector3, height: float) -> void:
	var rng := poly.rng
	poly.cone(1.5, 0.8, height * 0.8, at, LowPoly.BARK.lightened(0.04), 7)
	for i in 4: # Brettwurzeln
		var turn := i * TAU / 4.0 + 0.4
		poly.cone(0.7, 0.1, 4.2, at + Vector3(cos(turn), 0, sin(turn)) * 1.9, LowPoly.BARK, 4, Vector3(-sin(turn) * 0.4, 0, cos(turn) * 0.4))
	for i in 4:
		var turn := i * 1.7 + rng.randf()
		var out := Vector3(cos(turn), 0, sin(turn)) * height * 0.2 * float(i > 0)
		poly.rock(Vector3(0.27, 0.13, 0.27) * height, at + out + Vector3(0, height * (0.78 + 0.06 * (i % 3)), 0), JUNGLE.lightened(rng.randf() * 0.16), 0.2, 8)
	for i in 5: # Lianen
		var turn := i * 1.3
		var spot := at + Vector3(cos(turn), 0, sin(turn)) * height * 0.21
		var long := rng.randf_range(3.0, height * 0.5)
		poly.block(Vector3(0.09, long, 0.09), spot + Vector3(0, height * 0.75 - long / 2.0, 0), JUNGLE.darkened(0.15))


## Steinkopf, schaut zur Strecke (face = Richtung auf x), Augen glimmen.
func _idol(poly: LowPoly, at: Vector3, face: float) -> void:
	var frame := Transform3D(Basis(Vector3.UP, face * PI / 2.0), at)
	var put := func(size: Vector3, pos: Vector3, color: Color, glow := false) -> void: poly.box(size, frame.translated_local(pos), color, glow)
	put.call(Vector3(5.0, 1.4, 4.4), Vector3(0, 0.7, 0), RUIN.darkened(0.2))
	put.call(Vector3(3.8, 5.0, 3.4), Vector3(0, 3.8, 0), RUIN)
	put.call(Vector3(4.4, 0.8, 3.9), Vector3(0, 6.2, 0), RUIN.lightened(0.07))
	put.call(Vector3(3.0, 0.9, 2.8), Vector3(0, 7.0, 0), RUIN.darkened(0.06))
	put.call(Vector3(3.4, 0.55, 0.6), Vector3(0, 5.2, 1.8), RUIN.lightened(0.05))
	put.call(Vector3(0.8, 1.7, 0.7), Vector3(0, 4.2, 1.9), RUIN.lightened(0.03))
	put.call(Vector3(2.2, 0.55, 0.5), Vector3(0, 2.4, 1.8), RUIN.darkened(0.4))
	for x: float in [-1.0, 1.0]:
		put.call(Vector3(0.8, 0.5, 0.2), Vector3(x, 4.6, 1.72), Color(0.5, 1.0, 0.75), true)
		put.call(Vector3(0.5, 1.6, 1.0), Vector3(x * 2.1, 4.2, 0), RUIN.darkened(0.12))
	poly.rock(Vector3(1.9, 0.4, 1.6), at + Vector3(0, 7.5, 0), JUNGLE.lightened(0.08), 0.2, 7)


## Stufenpyramide hinter dem Ziel, Glühwürmchen über der Strecke.
func _jungle_end(length: float, floor_y: float) -> void:
	var poly := LowPoly.new(11)
	var foot := Vector3(0, floor_y, -length - 58.0)
	for i in 7:
		var wide := 58.0 - i * 7.4
		poly.block(Vector3(wide, 5.0, wide), foot + Vector3(0, 2.5 + i * 5.0, 0), RUIN.darkened(0.04 * (i % 2)))
		poly.block(Vector3(wide + 0.8, 0.7, wide + 0.8), foot + Vector3(0, 4.8 + i * 5.0, 0), Color(0.4, 0.5, 0.3))
	for i in 35: # Treppe
		poly.block(Vector3(8.0, 1.0, 1.0), foot + Vector3(0, 0.5 + i, 30.0 - i * 0.75), RUIN.lightened(0.1))
	poly.block(Vector3(11.0, 6.0, 9.0), foot + Vector3(0, 38.0, 0), RUIN.lightened(0.04))
	poly.block(Vector3(12.6, 1.2, 10.6), foot + Vector3(0, 41.5, 0), RUIN.darkened(0.1))
	poly.block(Vector3(3.4, 4.2, 0.3), foot + Vector3(0, 37.2, 4.6), Color(0.55, 1.0, 0.75), Vector3.ZERO, true)
	poly.rock(Vector3(2.0, 2.0, 2.0), foot + Vector3(0, 44.5, 0), Color(0.95, 0.72, 0.28), 0.0, 8)
	for i in 14:
		_giant(poly, foot + Vector3((-1.0 if i % 2 else 1.0) * (36.0 + i * 2.2), 0, 14.0 - i * 3.0), 18.0 + (i % 4) * 2.5)
	poly.commit(self)
	for i in ceili(length / 45.0):
		_specks(Vector3(0, 1.5, -i * 45.0 - 10.0), Vector3(22, 5, 24), Color(0.8, 1.0, 0.5), 26, 0.06, 0.4)


func _specks(at: Vector3, extents: Vector3, color: Color, amount: int, size: float, speed: float) -> void:
	var specks := CPUParticles3D.new()
	specks.amount = amount
	specks.lifetime = 6.0
	specks.preprocess = 6.0
	specks.position = at
	specks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	specks.emission_box_extents = extents
	specks.direction = Vector3(0.3, 1, 0)
	specks.spread = 40.0
	specks.gravity = Vector3.ZERO
	specks.initial_velocity_min = speed * 0.4
	specks.initial_velocity_max = speed
	var fade := Curve.new()
	fade.add_point(Vector2(0, 0))
	fade.add_point(Vector2(0.3, 1))
	fade.add_point(Vector2(0.7, 1))
	fade.add_point(Vector2(1, 0))
	specks.scale_amount_curve = fade
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(color.r * 2.0, color.g * 2.0, color.b * 2.0)
	mesh.material = glow
	specks.mesh = mesh
	specks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(specks)
