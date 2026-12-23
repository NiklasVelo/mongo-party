extends Node3D
## Kulisse des Ritterturniers: ein Fest vor der Burg im späten Nachmittagslicht. An der Bahn stehen Zuschauer hinter
## Zäunen und auf Tribünen, dazu Zelte, Marktbuden, wehende Fahnen und ein Dorf am Hang. Das Publikum geht mit, die Hufe
## wirbeln Staub auf. Nur Optik, auf dem dedizierten Server ohne Wirkung.

const Rules := preload("ritter_rules.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Crowd := preload("res://minigames/shared/crowd.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const BannerShader := preload("res://minigames/ritterturnier/banner.gdshader")

const STONE := Color(0.78, 0.7, 0.6)
const WOOD := Color(0.56, 0.37, 0.22)
const RED := Color(0.82, 0.2, 0.2)
const BLUE := Color(0.2, 0.38, 0.78)
const GOLD := Color(0.96, 0.76, 0.28)
const GREEN := Color(0.24, 0.58, 0.34)
const CREAM := Color(0.96, 0.91, 0.8)
const COLORS: Array[Color] = [RED, GOLD, BLUE, CREAM, GREEN]

var _crowd: Crowd
var _fx: Fx
var _cloth := SurfaceTool.new()
var _dust: Array[float] = [0.0, 0.0]


func build(game: Node) -> void:
	if NetworkManager.is_dedicated_server():
		return
	_fx = Fx.of(game)
	_cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ground()
	_lane()
	_castle()
	_country()
	_stands()
	_tents()
	_market()
	_people()
	var node := MeshInstance3D.new()
	node.mesh = _cloth.commit()
	var material := ShaderMaterial.new()
	material.shader = BannerShader
	node.material_override = material
	node.extra_cull_margin = 1.0
	add_child(node)


## Stimmung im Publikum, 0 = still, 1 = tobt.
func mood(value: float) -> void:
	if _crowd:
		_crowd.set_mood(value)


func cheer(seconds: float) -> void:
	if _crowd:
		_crowd.cheer(seconds)


func celebrate(at: Vector3) -> void:
	if _fx:
		_fx.confetti(at + Vector3.UP * 2.2, [RED, GOLD, BLUE, Color.WHITE], 44)


## Treffer: Lichtring und Funken am Schild.
func hit(at: Vector3, points: int) -> void:
	if _fx:
		_fx.ring(at, Color(1.0, 0.92, 0.6), 0.9 + points * 0.5, Vector3.BACK)
		_fx.splinters(at, GOLD, 5 + points * 4, 0.9)


## Hufstaub, jedes Bild rufen; pace 0..1.
func gallop(index: int, at: Vector3, pace: float, delta: float) -> void:
	if _fx == null or pace < 0.35:
		return
	_dust[index] -= delta * pace
	if _dust[index] <= 0.0:
		_dust[index] = 0.17
		_fx.dust(at + Vector3(0, 0.1, 0), 0.75, Color(0.86, 0.73, 0.52))


# --- Bausteine -------------------------------------------------------------------------------

## Wehendes Tuch: from = Ecke oben am Mast, along = Richtung und Länge, tall = Höhe nach unten. Zacken = Wimpel spitz.
func _flag(from: Vector3, along: Vector3, tall: float, color: Color, trim: Color, pointed := false) -> void:
	const STEPS := 6
	var phase := fposmod(from.x * 0.37 + from.z * 0.21, 1.0)
	var normal := along.cross(Vector3.UP).normalized()
	for i in STEPS:
		for band in 3: # oben, Mitte, unten: Streifen in zweiter Farbe
			var corners: Array = []
			for pair: Array in [[i, band], [i + 1, band], [i + 1, band + 1], [i, band + 1]]:
				var u := float(pair[0]) / STEPS
				var v: float = [0.0, 0.3, 0.7, 1.0][pair[1]]
				var middle := 0.5 + (v - 0.5) * (1.0 - u if pointed else 1.0)
				corners.append([from + along * u + Vector3.DOWN * tall * middle, Vector2(u, phase)])
			for k: int in [0, 1, 2, 0, 2, 3]:
				_cloth.set_normal(normal)
				_cloth.set_uv(corners[k][1])
				_cloth.set_color(trim if band == 1 else color)
				_cloth.add_vertex(corners[k][0])


## Hängendes Banner an einer Wand, unten mit zwei Zipfeln. Weht kaum (Alpha steuert die Stärke).
func _banner(top: Vector3, wide: float, tall: float, color: Color, trim: Color) -> void:
	var half := Vector3(wide / 2.0, 0, 0)
	var quads := [[top - half, top + half, top + half + Vector3.DOWN * tall, top - half + Vector3.DOWN * tall, color],
			[top - half * 0.3 + Vector3(0, -0.2, 0.03), top + half * 0.3 + Vector3(0, -0.2, 0.03), top + half * 0.3 + Vector3(0, -tall, 0.03), top - half * 0.3 + Vector3(0, -tall, 0.03), trim]]
	for quad: Array in quads:
		for k: int in [0, 1, 2, 0, 2, 3]:
			_cloth.set_normal(Vector3.BACK)
			_cloth.set_uv(Vector2(0.4 if k in [2, 3] else 0.0, fposmod(top.x * 0.17, 1.0)))
			_cloth.set_color(Color(quad[4], 0.7))
			_cloth.add_vertex(quad[k])
	for side: float in [-1.0, 1.0]:
		var a := top + Vector3(side * wide / 2.0, -tall, 0)
		var b := top + Vector3(0, -tall, 0)
		var tip := top + Vector3(side * wide * 0.36, -tall - wide * 0.45, 0)
		for corner: Vector3 in [a, b, tip]:
			_cloth.set_normal(Vector3.BACK)
			_cloth.set_uv(Vector2(0.4, fposmod(top.x * 0.17, 1.0)))
			_cloth.set_color(Color(color, 0.7))
			_cloth.add_vertex(corner)


func _pole(poly: LowPoly, at: Vector3, height: float, color: Color, trim: Color, way := Vector3.RIGHT, length := 1.7) -> void:
	poly.cone(0.075, 0.05, height, at, WOOD.darkened(0.15), 6)
	poly.rock(Vector3.ONE * 0.13, at + Vector3.UP * (height + 0.08), GOLD, 0.0, 7)
	_flag(at + Vector3.UP * height, way * length, 0.95, color, trim, true)


# --- Gelände ---------------------------------------------------------------------------------

func _ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(320, 320)
	var grass := MeshInstance3D.new()
	grass.mesh = plane
	grass.material_override = SurfaceMaterial.make(Color(0.46, 0.6, 0.27), SurfaceMaterial.Kind.GRASS)
	grass.position.y = -0.02
	add_child(grass)
	var sand := MeshInstance3D.new()
	var lane := BoxMesh.new()
	lane.size = Vector3(Rules.LANE_HALF * 2.0 + 14.0, 0.5, 6.0)
	sand.mesh = lane
	sand.position.y = -0.24
	sand.material_override = SurfaceMaterial.make(Color(0.84, 0.69, 0.46), SurfaceMaterial.Kind.DIRT)
	add_child(sand)


## Planke mit Tuch in Wappenfarben, niedrige Zäune mit Fahnen, Strohballen an den Enden.
func _lane() -> void:
	var poly := LowPoly.new(21)
	var length := Rules.LANE_HALF * 2.0 + 4.0
	var parts := 20
	var step := length / parts
	poly.block(Vector3(length, 0.14, 0.16), Vector3(0, 1.12, 0), WOOD.darkened(0.1))
	for i in parts + 1:
		var x := -length / 2.0 + i * step
		poly.block(Vector3(0.16, 1.15, 0.18), Vector3(x, 0.57, 0), WOOD.darkened(0.25))
		poly.rock(Vector3.ONE * 0.12, Vector3(x, 1.24, 0), GOLD, 0.0, 7)
	for i in parts:
		var x := -length / 2.0 + (i + 0.5) * step
		var color := RED if i % 2 else CREAM
		poly.block(Vector3(step - 0.17, 0.66, 0.05), Vector3(x, 0.74, 0), color)
		for z: float in [-0.032, 0.032]: # Raute als Wappenzeichen
			poly.block(Vector3(0.3, 0.3, 0.012), Vector3(x, 0.76, z), GOLD if i % 2 else BLUE, Vector3(0, 0, PI / 4.0))
		for k in 5: # Zackenrand
			poly.block(Vector3(0.17, 0.17, 0.045), Vector3(x + (k - 2) * step * 0.18, 0.42, 0), color.darkened(0.06), Vector3(0, 0, PI / 4.0))
	for side: float in [-1.0, 1.0]:
		# Zaun am Rand der Bahn; vor der eigenen Tribüne frei
		var from := -23.0
		while from < 23.0:
			if side < 0.0 or absf(from + 1.5) > 9.0:
				poly.fence(Vector3(from, 0, side * 3.5), Vector3(from + 3.0, 0, side * 3.5), CREAM.darkened(0.1), 0.8)
			from += 3.0
		for k in 8:
			var x := -21.0 + k * 6.0
			if side > 0.0 and absf(x) < 10.0:
				continue
			_pole(poly, Vector3(x, 0, side * 3.7), 3.7, COLORS[(k + int(side)) % 5], COLORS[(k + 2 + int(side)) % 5])
		for k in 4: # Strohballen
			var at := Vector3(side * 24.6, 0.42, -2.3 + k * 1.5)
			poly.block(Vector3(0.85, 0.84, 1.4), at, Color(0.93, 0.78, 0.4).darkened(0.06 * (k % 2)))
			for band: float in [-0.35, 0.35]:
				poly.block(Vector3(0.88, 0.87, 0.06), at + Vector3(0, 0, band), Color(0.7, 0.5, 0.25))
	poly.commit(self)


func _castle() -> void:
	var poly := LowPoly.new(22)
	var rng := poly.rng
	var z := -30.0
	var slate := Color(0.36, 0.42, 0.62)
	# Mauer mit Zinnen, Steinlagen und Schießscharten
	poly.block(Vector3(84, 9.0, 3.0), Vector3(0, 4.5, z), STONE)
	poly.block(Vector3(84.4, 0.5, 3.5), Vector3(0, 8.7, z), STONE.darkened(0.12))
	for i in 32:
		poly.block(Vector3(1.5, 1.3, 0.9), Vector3(-41.0 + i * 2.65, 9.6, z + 1.1), STONE.lightened(0.05 * (i % 2)))
	for i in 170:
		var x := rng.randf_range(-41, 41)
		poly.block(Vector3(rng.randf_range(0.7, 1.5), 0.42, 0.06), Vector3(x, rng.randf_range(0.6, 8.0), z + 1.52), STONE.darkened(rng.randf_range(0.04, 0.18)) if i % 3 else STONE.lightened(0.12))
	for i in 12:
		var x := -38.5 + i * 7.0
		poly.block(Vector3(0.3, 1.5, 0.08), Vector3(x, 5.6, z + 1.54), Color(0.14, 0.1, 0.13))
	# Efeu
	for i in 26:
		var x: float = [-24.0, 14.0, 33.0][i % 3] + rng.randf_range(-3.0, 3.0)
		var y := rng.randf_range(0.3, 6.0)
		poly.rock(Vector3(1.0, 0.8, 0.35) * rng.randf_range(0.6, 1.2), Vector3(x, y, z + 1.6), Color(0.3, 0.5, 0.24).lightened(rng.randf() * 0.12), 0.25, 6)
	# Rundtürme
	for spot: Array in [[-42.0, 15.0, 4.6], [-22.0, 13.0, 3.6], [22.0, 13.0, 3.6], [42.0, 15.0, 4.6]]:
		_tower(poly, Vector3(spot[0], 0, z), spot[1], spot[2], slate)
	# Torhaus mit Fallgitter
	for side: float in [-1.0, 1.0]:
		_tower(poly, Vector3(side * 5.4, 0, z + 1.0), 13.5, 2.7, RED.darkened(0.12))
	poly.block(Vector3(8.4, 11.0, 4.2), Vector3(0, 5.5, z + 0.6), STONE.darkened(0.05))
	for i in 4:
		poly.block(Vector3(1.2, 1.1, 0.8), Vector3(-3.0 + i * 2.0, 11.5, z + 2.3), STONE)
	poly.block(Vector3(4.2, 4.6, 0.2), Vector3(0, 2.3, z + 2.72), Color(0.16, 0.1, 0.12))
	poly.cone(2.1, 2.1, 0.2, Vector3(0, 4.6, z + 2.62), Color(0.16, 0.1, 0.12), 20, Vector3(PI / 2.0, 0, 0))
	for i in 6:
		poly.block(Vector3(0.14, 3.2, 0.1), Vector3(-1.75 + i * 0.7, 4.7, z + 2.86), Color(0.36, 0.33, 0.38))
	for i in 3:
		poly.block(Vector3(4.0, 0.12, 0.1), Vector3(0, 3.5 + i * 0.9, z + 2.9), Color(0.36, 0.33, 0.38))
	poly.block(Vector3(1.7, 2.0, 0.16), Vector3(0, 8.4, z + 2.74), RED)
	poly.block(Vector3(1.2, 1.2, 0.2), Vector3(0, 8.5, z + 2.76), GOLD, Vector3(0, 0, PI / 4.0))
	# Bergfried dahinter
	_tower(poly, Vector3(-9.0, 0, z - 13.0), 24.0, 5.2, slate)
	poly.block(Vector3(22, 14, 12), Vector3(8.0, 7.0, z - 12.0), STONE.darkened(0.08))
	for side: float in [-1.0, 1.0]:
		poly.quad(Vector3(-3.4, 14, z - 12.0 + side * 6.4), Vector3(-3.4, 19, z - 12), Vector3(19.4, 19, z - 12), Vector3(19.4, 14, z - 12.0 + side * 6.4), slate)
		poly.quad(Vector3(19.4, 14, z - 12.0 + side * 6.4), Vector3(19.4, 19, z - 12), Vector3(-3.4, 19, z - 12), Vector3(-3.4, 14, z - 12.0 + side * 6.4), slate)
	for i in 6:
		poly.block(Vector3(1.1, 2.2, 0.2), Vector3(-0.5 + i * 3.4, 11.4, z - 5.95), Color(1.5, 1.05, 0.5), Vector3.ZERO, true)
	poly.commit(self, false)
	for i in 8:
		var x: float = [-34.0, -28.5, -15.5, -10.5, 10.5, 15.5, 28.5, 34.0][i]
		_banner(Vector3(x, 7.7, z + 1.66), 2.1, 3.8, COLORS[i % 5], COLORS[(i + 3) % 5])


func _tower(poly: LowPoly, at: Vector3, height: float, radius: float, roof: Color) -> void:
	poly.cone(radius * 1.08, radius, height, at, STONE.darkened(0.04), 14)
	for y: float in [height * 0.42, height - 2.2]:
		poly.cone(radius * 1.1, radius * 1.1, 0.35, at + Vector3.UP * y, STONE.darkened(0.14), 14)
	poly.cone(radius * 1.16, radius * 1.16, 1.2, at + Vector3.UP * (height - 0.6), STONE, 14)
	for k in 9:
		var a := TAU * k / 9.0
		poly.block(Vector3(radius * 0.42, 0.9, 0.5), at + Vector3(cos(a) * radius * 1.08, height + 0.95, sin(a) * radius * 1.08), STONE.lightened(0.05), Vector3(0, PI / 2.0 - a, 0))
	poly.cone(radius * 1.12, 0.0, radius * 2.0, at + Vector3.UP * (height + 0.9), roof, 14)
	for k in 3:
		var a := PI / 2.0 + (k - 1) * 0.6
		poly.block(Vector3(0.55, 1.4, 0.3), at + Vector3(cos(a) * radius * 1.0, height * (0.62 + 0.1 * (k % 2)), sin(a) * radius * 1.0), Color(1.5, 1.05, 0.5), Vector3(0, PI / 2.0 - a, 0), true)
	var top := at + Vector3.UP * (height + 0.9 + radius * 2.0)
	poly.cone(0.09, 0.06, 2.4, top - Vector3.UP * 0.2, WOOD, 5)
	_flag(top + Vector3.UP * 2.1, Vector3(2.4, 0, 0.3), 1.2, RED if roof.b > roof.r else BLUE, GOLD, true)


## Hügel, Wald, Dorf am Hang und Wolkenschatten sind weit weg, alles in einem Mesh.
func _country() -> void:
	var poly := LowPoly.new(23)
	var rng := poly.rng
	for i in 15:
		var a := TAU * i / 15.0 + 0.2
		var far := rng.randf_range(96.0, 125.0)
		var size := rng.randf_range(24.0, 42.0)
		poly.rock(Vector3(size, rng.randf_range(9.0, 19.0), size * 0.7), Vector3(cos(a) * far, -2.0, sin(a) * far), Color(0.42, 0.57, 0.34).lerp(Color(0.6, 0.68, 0.66), rng.randf() * 0.5), 0.12, 9)
	for i in 10: # Dorf rechts und links der Burg
		var side := -1.0 if i % 2 else 1.0
		var at := Vector3(side * rng.randf_range(50.0, 74.0), 0.0, rng.randf_range(-34.0, 4.0))
		poly.house(at, Vector3(rng.randf_range(4.0, 6.0), rng.randf_range(2.8, 4.0), rng.randf_range(5.0, 7.0)), CREAM.darkened(rng.randf() * 0.12),
				[Color(0.75, 0.32, 0.22), Color(0.62, 0.38, 0.24), Color(0.5, 0.42, 0.4)][i % 3], -side * PI / 2.0 + rng.randf_range(-0.5, 0.5))
	for i in 90:
		var a := rng.randf() * TAU
		var far := rng.randf_range(34.0, 88.0)
		var at := Vector3(cos(a) * far * 1.15, 0, sin(a) * far)
		if at.z < -14.0 and absf(at.x) < 50.0 or absf(at.x) < 24.0 and at.z < 20.0:
			continue
		if i % 3 == 0:
			poly.pine(at, rng.randf_range(4.5, 8.0), Color(0.24, 0.44, 0.28))
		else:
			poly.tree(at, rng.randf_range(4.5, 7.5), [Color(0.44, 0.58, 0.26), Color(0.62, 0.6, 0.26), Color(0.78, 0.55, 0.24)][i % 3].lightened(rng.randf() * 0.08))
	for i in 130: # Blumen und Grasbüschel neben der Bahn
		var at := Vector3(rng.randf_range(-30, 30), 0, (-1.0 if i % 2 else 1.0) * rng.randf_range(4.0, 6.0))
		if at.z > 0.0 and absf(at.x) < 9.5:
			continue
		if i % 4:
			for k in 3:
				poly.cone(0.05, 0.0, rng.randf_range(0.2, 0.42), at + Vector3(k * 0.08, 0, 0), Color(0.42, 0.6, 0.26), 3, Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4)))
		else:
			poly.rock(Vector3.ONE * 0.09, at + Vector3.UP * 0.18, COLORS[i % 5].lightened(0.2), 0.1, 6)
	poly.commit(self, false)


# --- Fest ------------------------------------------------------------------------------------

## Tribüne der Spieler (Süden) mit gestreiftem Tuch und zwei Publikumstribünen daneben.
func _stands() -> void:
	var poly := LowPoly.new(24)
	for row in 3:
		var z := 6.0 + row * 1.4
		var y := 0.45 + row * 0.7
		poly.block(Vector3(16, y, 1.4), Vector3(0, y / 2.0, z), WOOD.darkened(0.1 * row))
		poly.block(Vector3(16, 0.1, 0.6), Vector3(0, y + 0.05, z + 0.25), WOOD.lightened(0.16))
		for i in 6: # Kissen auf den Plätzen
			poly.block(Vector3(0.95, 0.1, 0.58), Vector3(-6.25 + i * 2.5 + (row % 2) * 0.6, y + 0.13, z + 0.24), [RED, BLUE][(i + row) % 2])
	for i in 16: # Tuch an der Vorderkante
		var color := RED if i % 2 else CREAM
		poly.block(Vector3(1.0, 0.42, 0.04), Vector3(-7.5 + i, 0.24, 5.28), color)
		poly.block(Vector3(0.36, 0.36, 0.035), Vector3(-7.5 + i, 0.08, 5.28), color, Vector3(0, 0, PI / 4.0))
	for x: float in [-8.3, 8.3]:
		_pole(poly, Vector3(x, 0, 5.4), 4.6, RED if x < 0 else BLUE, GOLD, Vector3.RIGHT * signf(x), 1.9)
	# Überdachte Ehrenloge gegenüber
	var box := Vector3(0, 0, -7.6)
	poly.block(Vector3(7.0, 1.3, 3.0), box + Vector3(0, 0.65, 0), WOOD.darkened(0.12))
	poly.block(Vector3(7.2, 0.7, 0.12), box + Vector3(0, 1.65, 1.5), BLUE)
	for i in 7:
		poly.block(Vector3(0.36, 0.36, 0.14), box + Vector3(-3.0 + i, 1.66, 1.51), GOLD, Vector3(0, 0, PI / 4.0))
	for x: float in [-3.4, 3.4]:
		for z: float in [-1.4, 1.4]:
			poly.cone(0.1, 0.1, 4.2, box + Vector3(x, 1.3, z), CREAM, 8)
	for i in 8:
		var color := RED if i % 2 else CREAM
		var x := -3.5 + i
		poly.quad(box + Vector3(x, 4.9, 1.9), box + Vector3(x, 6.2, 0), box + Vector3(x + 1.0, 6.2, 0), box + Vector3(x + 1.0, 4.9, 1.9), color)
		poly.quad(box + Vector3(x + 1.0, 4.9, -1.9), box + Vector3(x + 1.0, 6.2, 0), box + Vector3(x, 6.2, 0), box + Vector3(x, 4.9, -1.9), color)
		poly.block(Vector3(1.0, 0.42, 0.05), box + Vector3(x + 0.5, 4.75, 1.9), color)
		poly.block(Vector3(0.36, 0.36, 0.045), box + Vector3(x + 0.5, 4.56, 1.9), color, Vector3(0, 0, PI / 4.0))
	for x: float in [-0.9, 0.9]: # zwei Throne
		poly.block(Vector3(1.0, 1.9, 0.2), box + Vector3(x, 2.25, -0.5), GOLD)
		poly.block(Vector3(0.8, 1.4, 0.22), box + Vector3(x, 2.2, -0.48), RED)
	poly.commit(self)


func _tents() -> void:
	var poly := LowPoly.new(25)
	for side: float in [-1.0, 1.0]:
		var color := BLUE if side < 0 else RED
		_tent(poly, Vector3(side * (Rules.LANE_HALF + 9.0), 0, side * 4.6), 3.0, color, CREAM)
		_tent(poly, Vector3(side * (Rules.LANE_HALF + 12.5), 0, -side * 3.4), 2.4, GOLD, color)
		_tent(poly, Vector3(side * 19.0, 0, -15.0), 2.6, GREEN if side < 0 else GOLD, CREAM)
		_tent(poly, Vector3(side * 27.0, 0, -13.0), 2.2, color, GOLD)
		# Ständer mit Lanzen und Schilden neben dem Startplatz
		var rack := Vector3(side * (Rules.LANE_HALF + 5.0), 0, side * 4.4)
		poly.block(Vector3(2.0, 0.1, 0.1), rack + Vector3(0, 1.3, 0), WOOD)
		for k in 4:
			var x := -0.75 + k * 0.5
			poly.cone(0.045, 0.02, 3.2, rack + Vector3(x, 0, 0.2), COLORS[k].lightened(0.1), 6, Vector3(-0.12, 0, 0))
		for k in 2:
			poly.block(Vector3(0.6, 0.75, 0.08), rack + Vector3(-0.5 + k, 0.5, 0.45), color if k else GOLD, Vector3(-0.2, 0, 0))
	poly.commit(self)


## Rundzelt mit Streifen, Zackenborte und Fähnchen.
func _tent(poly: LowPoly, at: Vector3, radius: float, color: Color, trim: Color) -> void:
	const SIDES := 16
	for i in SIDES:
		var a := TAU * i / SIDES
		var b := TAU * (i + 1) / SIDES
		var tone := color if i % 2 else trim
		var p := at + Vector3(cos(a), 0, sin(a)) * radius
		var q := at + Vector3(cos(b), 0, sin(b)) * radius
		var up := Vector3.UP * radius * 1.0
		poly.quad(q, p, p + up, q + up, tone)
		poly.quad(p, q, q + up, p + up, tone)
		var wide := 1.14
		var pr := at + Vector3(cos(a), 0, sin(a)) * radius * wide + up * 0.96
		var qr := at + Vector3(cos(b), 0, sin(b)) * radius * wide + up * 0.96
		var top := at + Vector3.UP * radius * 1.95
		poly.tri(qr, pr, top, tone.darkened(0.05))
		poly.tri(pr, qr, top, tone.darkened(0.05))
		var low := (pr + qr) / 2.0 + Vector3.DOWN * 0.42
		poly.tri(pr, qr, low, color)
		poly.tri(qr, pr, low, color)
	poly.block(Vector3(radius * 0.5, radius * 0.75, 0.1), at + Vector3(0, radius * 0.38, radius * 0.99), Color(0.2, 0.13, 0.14))
	poly.cone(0.06, 0.04, 1.3, at + Vector3.UP * radius * 1.9, WOOD, 5)
	_flag(at + Vector3.UP * (radius * 1.9 + 1.2), Vector3(1.2, 0, 0.2), 0.7, color, trim, true)


func _market() -> void:
	var poly := LowPoly.new(26)
	for i in 6:
		var x: float = [-14.5, -10.2, -5.9, 6.0, 10.3, 14.6][i]
		var at := Vector3(x, 0, -13.5 - 0.8 * (i % 2))
		var color := COLORS[i % 5]
		poly.block(Vector3(3.0, 0.95, 1.1), at + Vector3(0, 0.48, 0), WOOD)
		for side: float in [-1.4, 1.4]:
			poly.block(Vector3(0.1, 2.7, 0.1), at + Vector3(side, 1.35, -0.5), WOOD.darkened(0.2))
			poly.block(Vector3(0.1, 2.3, 0.1), at + Vector3(side, 1.15, 0.8), WOOD.darkened(0.2))
		for k in 6:
			poly.block(Vector3(0.52, 0.06, 1.9), at + Vector3(-1.3 + k * 0.52, 2.55, 0.15), color if k % 2 else CREAM, Vector3(0.28, 0, 0))
		for k in 9: # Äpfel, Brote, Krüge
			var spot := at + Vector3(-1.2 + (k % 5) * 0.58, 1.05, 0.25 - (k / 5) * 0.4)
			match i % 3:
				0: poly.rock(Vector3.ONE * 0.14, spot, [RED, GREEN, GOLD][k % 3], 0.05, 7)
				1: poly.rock(Vector3(0.24, 0.13, 0.15), spot, Color(0.82, 0.56, 0.28), 0.08, 7)
				_: poly.cone(0.14, 0.09, 0.32, spot - Vector3.UP * 0.1, Color(0.72, 0.4, 0.26), 8)
	# Wimpelketten von der Loge zu den Zelten
	for side: float in [-1.0, 1.0]:
		var from := Vector3(side * 3.5, 6.0, -7.6)
		var to := Vector3(side * 17.0, 4.6, -9.6)
		poly.cone(0.09, 0.06, 4.8, Vector3(to.x, 0, to.z), WOOD, 6)
		var last := from
		for k in range(1, 23):
			var t := k / 22.0
			var p := from.lerp(to, t) - Vector3.UP * sin(t * PI) * 1.1
			var span := p - last
			poly.box(Vector3(0.03, 0.03, span.length()), Transform3D(Basis.looking_at(span.normalized(), Vector3.UP), (last + p) / 2.0), CREAM)
			var middle := (last + p) / 2.0
			var along := span.normalized() * 0.2
			for turn: float in [1.0, -1.0]:
				poly.tri(middle - along * turn, middle + along * turn, middle + Vector3.DOWN * 0.46, COLORS[k % 5])
			last = p
	poly.commit(self)


func _people() -> void:
	_crowd = Crowd.new()
	add_child(_crowd)
	# Entlang der Bahn auf der Burgseite, links und rechts der Loge
	for side: float in [-1.0, 1.0]:
		_crowd.add_rows(Vector3(side * 4.6 if side > 0 else -21.0, 0, -4.6), Vector3(21.0 if side > 0 else -4.6, 0, -4.6), 4, Vector3(0, 0.38, -1.0),
				Color.TRANSPARENT, 0.86, WOOD.darkened(0.15))
		# Seitentribünen im Süden
		_crowd.add_rows(Vector3(-21.0 if side < 0 else 10.4, 0.2, 5.6), Vector3(-10.4 if side < 0 else 21.0, 0.2, 5.6), 3, Vector3(0, 0.5, 1.0), Color.TRANSPARENT, 0.86, WOOD.darkened(0.15))
	_crowd.set_mood(0.25)
	# Königspaar in der Loge
	var poly := LowPoly.new(27)
	for x: float in [-0.9, 0.9]:
		var at := Vector3(x, 1.3, -7.75)
		var robe := RED.darkened(0.2) if x < 0 else Color(0.5, 0.25, 0.6)
		poly.cone(0.46, 0.26, 1.0, at + Vector3(0, 0.45, 0.1), robe, 9)
		poly.block(Vector3(0.44, 0.44, 0.42), at + Vector3(0, 1.66, 0.1), Color(0.96, 0.78, 0.62))
		for eye: float in [-0.1, 0.1]:
			poly.block(Vector3(0.07, 0.09, 0.03), at + Vector3(eye, 1.7, 0.32), Color(0.1, 0.08, 0.1))
		if x < 0:
			poly.block(Vector3(0.46, 0.3, 0.1), at + Vector3(0, 1.48, 0.31), Color(0.55, 0.35, 0.2)) # Bart
		for k in 6:
			var a := TAU * k / 6.0
			poly.cone(0.07, 0.0, 0.24, at + Vector3(cos(a) * 0.2, 1.88, 0.1 + sin(a) * 0.2), GOLD, 4)
		poly.cone(0.25, 0.25, 0.1, at + Vector3(0, 1.86, 0.1), GOLD, 10)
	poly.commit(self)
