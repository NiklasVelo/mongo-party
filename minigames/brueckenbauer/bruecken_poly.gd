extends RefCounted
## Baukasten für „Brückenbauer“: sammelt bunte Low-Poly-Formen (Quader, Kegel, Brocken, Flächen) in einem einzigen
## Mesh mit Farben an den Ecken und harten Kanten. So braucht eine ganze Landschaft nur wenige Knoten.

var _tool := SurfaceTool.new()
var _empty := true

static var _material: StandardMaterial3D


func _init() -> void:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)


static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 0.9
	return _material


## Dreieck, von vorn gesehen im Uhrzeigersinn (Godot), mit eigener Normale.
func tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	for p: Vector3 in [a, b, c]:
		_tool.set_normal(normal)
		_tool.set_color(color)
		_tool.add_vertex(p)
	_empty = false


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	tri(a, b, c, color)
	tri(a, c, d, color)


func box(size: Vector3, at: Transform3D, color: Color) -> void:
	var h := size / 2.0
	var p: Array[Vector3] = []
	for i in 8:
		p.append(at * Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
	quad(p[3], p[7], p[6], p[2], color) # oben
	quad(p[4], p[5], p[1], p[0], color.darkened(0.25))
	quad(p[6], p[7], p[5], p[4], color) # vorn (+z)
	quad(p[3], p[2], p[0], p[1], color)
	quad(p[7], p[3], p[1], p[5], color.darkened(0.08))
	quad(p[2], p[6], p[4], p[0], color.darkened(0.08))


func block(size: Vector3, pos: Vector3, color: Color, turn := Vector3.ZERO) -> void:
	box(size, Transform3D(Basis.from_euler(turn), pos), color)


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
		tri(p0, q1, q0, shade)
		if top > 0.01:
			tri(q0, q1, at * Vector3(0, height, 0), color.lightened(0.06))
		if bottom > 0.01:
			tri(p1, p0, at * Vector3.ZERO, color.darkened(0.3))


## Unregelmäßiger Brocken: Kugel aus wenigen Flächen, mit rng verbeult.
func rock(radius: Vector3, pos: Vector3, color: Color, rng: RandomNumberGenerator, rough := 0.25, sides := 7) -> void:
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


## surface: anderes Material mit Eckfarben, z. B. LowPoly.glow_material() für alles, was leuchtet.
func commit(parent: Node3D, shadow := true, surface: Material = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	if not _empty:
		node.mesh = _tool.commit()
	node.material_override = surface if surface else material()
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node
