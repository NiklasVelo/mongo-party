extends RefCounted
## Baukasten für Landschaften: sammelt bunte Low-Poly-Formen in einem einzigen Mesh mit Farben an den Ecken und
## harten Kanten. So braucht eine ganze Kulisse nur wenige Knoten. Grundformen nach
## minigames/brueckenbauer/bruecken_poly.gd, dazu Bäume, Busch, Haus, Zaun und Laterne.
##
##   const LowPoly := preload("res://minigames/shared/low_poly.gd")
##   var poly := LowPoly.new(7)                         # Saat: überall dieselbe Landschaft
##   for i in 40:
##       poly.pine(Vector3(poly.rng.randf_range(-30, 30), 0, -20), 4.0)
##   poly.house(Vector3(6, 0, -8), Vector3(4, 2.4, 5))
##   poly.commit(self)                                   # erst jetzt entsteht der Knoten
##
## Nur Optik, ohne Kollision. Weit auseinanderliegende Teile auf mehrere Baukästen verteilen, sonst zeichnet
## die Grafikkarte immer alles. Alle Lagen meinen den Fuß der Form (Ausnahme: box, block und rock die Mitte).
## Auf dem dedizierten Server entsteht nur ein leerer Knoten; der Zufall (rng) läuft dort gleich weiter.

const LEAF := Color(0.3, 0.56, 0.26)
const NEEDLE := Color(0.18, 0.44, 0.24)
const BARK := Color(0.42, 0.28, 0.18)
const STONE := Color(0.56, 0.54, 0.56)
const LAMP_LIGHT := Color(1.0, 0.86, 0.5)

## Eigener Zufall des Baukastens, auch für die Lagen im Minispiel gedacht.
var rng := RandomNumberGenerator.new()

var _tool := SurfaceTool.new()
var _glow := SurfaceTool.new()
var _empty := true
var _dark := true # noch nichts Leuchtendes
var _quiet := false

static var _material: StandardMaterial3D
static var _glow_material: StandardMaterial3D


func _init(random_seed := 4711) -> void:
	rng.seed = random_seed
	_quiet = NetworkManager.is_dedicated_server()
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_glow.begin(Mesh.PRIMITIVE_TRIANGLES)


static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 0.9
	return _material


## Für Fenster und Lampen: unbeleuchtet und heller als 1, glüht dadurch im Glow.
static func glow_material() -> StandardMaterial3D:
	if _glow_material == null:
		_glow_material = StandardMaterial3D.new()
		_glow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glow_material.vertex_color_use_as_albedo = true
		_glow_material.vertex_color_is_srgb = true
		_glow_material.albedo_color = Color(1.7, 1.7, 1.7)
	return _glow_material


## Baut den Knoten. surface: eigenes Material statt des gemeinsamen, z. B.
## SurfaceMaterial.make(Color.WHITE, SurfaceMaterial.Kind.WOOD, -10000.0, true).
func commit(parent: Node3D, shadow := true, surface: Material = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	if not _empty:
		_tool.set_material(surface if surface else material())
		node.mesh = _tool.commit()
	if not _dark:
		_glow.set_material(glow_material())
		node.mesh = _glow.commit(node.mesh)
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


# --- Grundformen ---------------------------------------------------------------------------------

## Dreieck, von vorn gesehen im Uhrzeigersinn (Godot), mit eigener Normale. glow: leuchtet (glow_material).
func tri(a: Vector3, b: Vector3, c: Vector3, color: Color, glow := false) -> void:
	if _quiet:
		return
	var tool := _glow if glow else _tool
	var normal := (c - a).cross(b - a).normalized()
	for p: Vector3 in [a, b, c]:
		tool.set_normal(normal)
		tool.set_color(color)
		tool.add_vertex(p)
	if glow:
		_dark = false
	else:
		_empty = false


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, glow := false) -> void:
	tri(a, b, c, color, glow)
	tri(a, c, d, color, glow)


func box(size: Vector3, at: Transform3D, color: Color, glow := false) -> void:
	var h := size / 2.0
	var p: Array[Vector3] = []
	for i in 8:
		p.append(at * Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
	quad(p[3], p[7], p[6], p[2], color, glow) # oben
	quad(p[4], p[5], p[1], p[0], color.darkened(0.25), glow)
	quad(p[6], p[7], p[5], p[4], color, glow) # vorn (+z)
	quad(p[3], p[2], p[0], p[1], color, glow)
	quad(p[7], p[3], p[1], p[5], color.darkened(0.08), glow)
	quad(p[2], p[6], p[4], p[0], color.darkened(0.08), glow)


func block(size: Vector3, pos: Vector3, color: Color, turn := Vector3.ZERO, glow := false) -> void:
	box(size, Transform3D(Basis.from_euler(turn), pos), color, glow)


## Kegelstumpf (oben 0 = Spitze) auf pos stehend, sides Ecken. turn kippt ihn um den Fuß.
func cone(bottom: float, top: float, height: float, pos: Vector3, color: Color, sides := 6, turn := Vector3.ZERO) -> void:
	var at := Transform3D(Basis.from_euler(turn), pos)
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var p0 := at * Vector3(cos(a) * bottom, 0, sin(a) * bottom)
		var p1 := at * Vector3(cos(b) * bottom, 0, sin(b) * bottom)
		var q0 := at * Vector3(cos(a) * top, height, sin(a) * top)
		var q1 := at * Vector3(cos(b) * top, height, sin(b) * top)
		var shade := color.darkened(0.06 * (i % 3))
		tri(p0, p1, q1, shade)
		if top > 0.01:
			tri(p0, q1, q0, shade)
			tri(q0, q1, at * Vector3(0, height, 0), color.lightened(0.06))
		if bottom > 0.01:
			tri(p1, p0, at * Vector3.ZERO, color.darkened(0.3))


## Unregelmäßiger Brocken um pos: Kugel aus wenigen Flächen, verbeult (rough 0 = glatt).
func rock(radius: Vector3, pos: Vector3, color := STONE, rough := 0.25, sides := 7) -> void:
	const RINGS := 4
	var points: Array = []
	for r in RINGS + 1:
		var row: Array[Vector3] = []
		var v := PI * r / RINGS
		for s in sides:
			var u := TAU * s / sides + r * 0.4
			var k := 1.0 + rng.randf_range(-rough, rough)
			if r == 0 or r == RINGS:
				k = 1.0
			row.append(pos + Vector3(sin(v) * cos(u) * radius.x, cos(v) * radius.y, sin(v) * sin(u) * radius.z) * k)
		points.append(row)
	for r in RINGS:
		for s in sides:
			var n := (s + 1) % sides
			var a: Vector3 = points[r][s]
			var b: Vector3 = points[r][n]
			var c: Vector3 = points[r + 1][n]
			var d: Vector3 = points[r + 1][s]
			var shade := color.lightened(rng.randf_range(0.0, 0.1)).darkened(0.09 * r)
			if r > 0:
				tri(a, c, b, shade)
			if r < RINGS - 1:
				tri(a, d, c, shade)


# --- Fertige Stücke --------------------------------------------------------------------------------

## Nadelbaum, height hoch.
func pine(at: Vector3, height := 4.5, color := NEEDLE) -> void:
	cone(height * 0.05, height * 0.04, height * 0.3, at, BARK, 5)
	for i in 3:
		cone(height * (0.27 - i * 0.065), 0.0, height * 0.42, at + Vector3(0, height * (0.2 + i * 0.2), 0),
				color.lightened(i * 0.07), 7, Vector3(0, i * 0.6, 0))


## Laubbaum mit drei Kronen-Brocken, height hoch.
func tree(at: Vector3, height := 4.5, color := LEAF) -> void:
	var turn := rng.randf() * TAU
	cone(height * 0.055, height * 0.035, height * 0.6, at, BARK, 6)
	cone(height * 0.025, height * 0.012, height * 0.28, at + Vector3(0, height * 0.34, 0), BARK, 4, Vector3(0.0, turn, 0.75))
	rock(Vector3(0.25, 0.23, 0.25) * height, at + Vector3(0, height * 0.75, 0), color.lightened(0.06), 0.14)
	for i in 2:
		var side := Vector3.FORWARD.rotated(Vector3.UP, turn + i * 2.4) * height * 0.17
		rock(Vector3.ONE * height * 0.17, at + side + Vector3(0, height * (0.58 + i * 0.07), 0), color.darkened(0.05 * i), 0.14)


func bush(at: Vector3, radius := 0.6, color := LEAF) -> void:
	rock(Vector3(1.0, 0.75, 1.0) * radius, at + Vector3(0, radius * 0.4, 0), color, 0.18, 6)
	var side := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * radius * 0.7
	rock(Vector3(0.65, 0.5, 0.65) * radius, at + side + Vector3(0, radius * 0.25, 0), color.darkened(0.07), 0.18, 6)


## Haus mit Satteldach (First entlang z), Tür vorn (+z), Fenster und Schornstein. size = Wände (Breite, Höhe,
## Tiefe). lit: Die Fenster leuchten.
func house(at: Vector3, size := Vector3(4.0, 2.4, 5.0), wall := Color(0.9, 0.84, 0.72), roof := Color(0.72, 0.27, 0.22),
		turn := 0.0, lit := true) -> void:
	var base := Transform3D(Basis(Vector3.UP, turn), at)
	var put := func(part: Vector3, pos: Vector3, color: Color, tilt := 0.0, glow := false) -> void:
		box(part, base * Transform3D(Basis(Vector3.BACK, tilt), pos), color, glow)
	var h := size / 2.0
	var rise := size.x * 0.42 # Dachhöhe
	put.call(size, Vector3(0, h.y, 0), wall)
	put.call(Vector3(size.x + 0.12, 0.3, size.z + 0.12), Vector3(0, 0.15, 0), STONE)
	for z: float in [-h.z, h.z]: # Giebel
		var a := base * Vector3(-h.x, size.y, z)
		var b := base * Vector3(h.x, size.y, z)
		var top := base * Vector3(0, size.y + rise, z)
		if z > 0.0:
			tri(a, top, b, wall)
		else:
			tri(b, top, a, wall)
	var slope := atan2(rise, h.x)
	var length := Vector2(h.x, rise).length() + 0.35
	for side: float in [-1.0, 1.0]:
		var middle := Vector3(side * (h.x + 0.35 * cos(slope)) / 2.0, size.y + (rise - 0.35 * sin(slope)) / 2.0 + 0.08, 0)
		put.call(Vector3(length, 0.16, size.z + 0.6), middle, roof.darkened(0.06 * (side + 1.0)), -side * slope)
	put.call(Vector3(0.24, 0.16, size.z + 0.64), Vector3(0, size.y + rise + 0.14, 0), roof.darkened(0.2))
	put.call(Vector3(0.45, 1.3, 0.45), Vector3(h.x * 0.5, size.y + rise * 0.5 + 0.55, -h.z * 0.4), STONE.darkened(0.1))
	# Tür und Fenster
	var frame := wall.lightened(0.5)
	put.call(Vector3(0.95, 1.65, 0.08), Vector3(0, 0.95, h.z + 0.02), frame)
	put.call(Vector3(0.75, 1.5, 0.1), Vector3(0, 0.9, h.z + 0.04), BARK)
	var glass := LAMP_LIGHT if lit else Color(0.45, 0.6, 0.72)
	var spots: Array = [] # [Lage, liegt an der Seitenwand]
	for x: float in [-1.0, 1.0]:
		if h.x > 1.3:
			spots.append([Vector3(x * (h.x + 0.5) / 2.0, size.y * 0.58, h.z + 0.02), false])
		for z: float in [-0.5, 0.5]:
			spots.append([Vector3(x * (h.x + 0.02), size.y * 0.58, z * h.z), true])
	for spot: Array in spots:
		var wide := Vector3(0.08, 0.78, 0.78) if spot[1] else Vector3(0.78, 0.78, 0.08)
		var pane := Vector3(0.12, 0.6, 0.6) if spot[1] else Vector3(0.6, 0.6, 0.12)
		put.call(wide, spot[0], frame)
		put.call(pane, spot[0], glass, 0.0, lit)
		put.call(Vector3(0.14, 0.6, 0.06) if spot[1] else Vector3(0.06, 0.6, 0.14), spot[0], frame)


## Lattenzaun von from nach to (Fußpunkte; darf ansteigen).
func fence(from: Vector3, to: Vector3, color := Color(0.86, 0.8, 0.7), height := 0.9) -> void:
	var way := to - from
	var flat := Vector3(way.x, 0, way.z)
	if flat.length() < 0.1:
		return
	var turn := atan2(-flat.z, flat.x)
	var lift := atan2(way.y, flat.length())
	var tilted := Basis(Vector3.UP, turn) * Basis(Vector3.BACK, lift)
	for k: float in [0.35, 0.75]:
		box(Vector3(way.length(), 0.09, 0.05), Transform3D(tilted, from + way / 2.0 + Vector3(0, height * k, 0)), color.darkened(0.12))
	var count := maxi(2, roundi(flat.length() / 0.4) + 1)
	for i in count:
		var post := i % 5 == 0 or i == count - 1
		var tall := height * (1.12 if post else rng.randf_range(0.92, 1.0))
		var out := Basis(Vector3.UP, turn) * Vector3(0, 0, 0.0 if post else 0.05)
		box(Vector3(0.14, tall, 0.12) if post else Vector3(0.13, tall, 0.04),
				Transform3D(Basis(Vector3.UP, turn), from + way * (float(i) / (count - 1)) + out + Vector3(0, tall / 2.0, 0)),
				color.darkened(0.2) if post else color)


## Straßenlaterne mit leuchtendem Kopf (ohne echte Lichtquelle; die setzt das Minispiel, wo sie sich lohnt:
## lamp_spot(at, height) liefert die Lage).
func lamp(at: Vector3, height := 3.2, color := Color(0.16, 0.17, 0.22), light := LAMP_LIGHT) -> void:
	cone(0.17, 0.12, 0.35, at, color, 6)
	cone(0.06, 0.05, height - 0.5, at + Vector3(0, 0.3, 0), color, 5)
	var head := lamp_spot(at, height)
	block(Vector3(0.36, 0.06, 0.36), head - Vector3(0, 0.22, 0), color)
	block(Vector3(0.26, 0.36, 0.26), head, light, Vector3.ZERO, true)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		block(Vector3(0.04, 0.4, 0.04), head + Vector3(corner.x * 0.15, 0, corner.y * 0.15), color)
	cone(0.27, 0.0, 0.22, head + Vector3(0, 0.19, 0), color, 4, Vector3(0, PI / 4.0, 0))


static func lamp_spot(at: Vector3, height := 3.2) -> Vector3:
	return at + Vector3(0, height, 0)
