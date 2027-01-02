extends RefCounted
## Baukasten für die Insel von Mongo Royale: sammelt Flächen je Kachel in wenigen Netzen mit einem gemeinsamen Material
## (br_surface.gdshader). Was eine Fläche ist (Putz, Dachziegel, Container …), steht je Ecke in UV2.x (Kind), die Höhe
## über dem Fuß in UV2.y (Schatten am Boden, Wind), UV in Metern. So kostet eine ganze Kachel einen Zeichenaufruf.
##
##   var part := Mesher.Part.new()              # ein Netz
##   part.box(Transform3D(...), Vector3(2, 1, 2), Color.RED, Mesher.Kind.WOOD)
##   part.stamp(vorlage, Transform3D(...))      # fertige Vorlage (Baum …) schnell hineinkopieren
##
## Farben als sRGB angeben. alpha steuert die Haube auf der Oberseite: 1 = keine, CAP_MOSS, CAP_SNOW.

const SurfaceShader := preload("res://minigames/battle_royale/br_surface.gdshader")

enum Kind { PLAIN, PLASTER, WOOD, ROCK, LEAF, ROOF, RIBS, CRATE, BRICK, GLOW, METAL, FLOOR, BARK, ICE, STRIPES, LAVA, MUD }

const CAP_MOSS := 0.6
const CAP_SNOW := 0.2

static var _noise: ImageTexture
static var _material: ShaderMaterial


class Part:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()

	func is_empty() -> bool:
		return verts.is_empty()

	func triangles() -> int:
		return verts.size() / 3

	## Dreieck, von vorn im Uhrzeigersinn. base: Höhe des Fußes (für den Schatten am Boden).
	func tri(a: Vector3, b: Vector3, c: Vector3, color: Color, kind: int, ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO, base := 0.0) -> void:
		var n := (c - a).cross(b - a).normalized()
		var linear := color.srgb_to_linear()
		linear.a = color.a
		verts.push_back(a)
		verts.push_back(b)
		verts.push_back(c)
		uvs.push_back(ua)
		uvs.push_back(ub)
		uvs.push_back(uc)
		uv2s.push_back(Vector2(kind, a.y - base))
		uv2s.push_back(Vector2(kind, b.y - base))
		uv2s.push_back(Vector2(kind, c.y - base))
		for i in 3:
			normals.push_back(n)
			colors.push_back(linear)

	## Dreieck, dessen Vorderseite von inside weg zeigt (Reihenfolge der Ecken egal).
	func tri_out(a: Vector3, b: Vector3, c: Vector3, inside: Vector3, color: Color, kind: int, base := 0.0) -> void:
		if (c - a).cross(b - a).dot(a - inside) < 0.0:
			tri(a, c, b, color, kind, _flat(a), _flat(c), _flat(b), base)
		else:
			tri(a, b, c, color, kind, _flat(a), _flat(b), _flat(c), base)

	static func _flat(p: Vector3) -> Vector2:
		return Vector2(p.x + p.z, p.y)

	## Viereck a b c d, von vorn im Uhrzeigersinn; size = Breite (a-b) und Höhe (a-d) in Metern für das Muster.
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, kind: int, size := Vector2.ONE, base := 0.0) -> void:
		tri(a, b, c, color, kind, Vector2(0, size.y), size, Vector2(size.x, 0), base)
		tri(a, c, d, color, kind, Vector2(0, size.y), Vector2(size.x, 0), Vector2.ZERO, base)

	## Quader um den Mittelpunkt von at. skip: Bits der Seiten, die man nie sieht (1 oben, 2 unten, 4 +z, 8 -z, 16 +x, 32 -x).
	func box(at: Transform3D, size: Vector3, color: Color, kind: int, base := INF, skip := 0) -> void:
		var h := size / 2.0
		if base == INF:
			base = at.origin.y - h.y
		var p: Array[Vector3] = []
		for i in 8:
			p.push_back(at * Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
		var crate := kind == 7
		var one := Vector2.ONE
		if not skip & 1:
			quad(p[2], p[3], p[7], p[6], color, kind, one if crate else Vector2(size.x, size.z), base)
		if not skip & 2:
			quad(p[4], p[5], p[1], p[0], color.darkened(0.2), kind, one if crate else Vector2(size.x, size.z), base)
		if not skip & 4:
			quad(p[6], p[7], p[5], p[4], color, kind, one if crate else Vector2(size.x, size.y), base)
		if not skip & 8:
			quad(p[3], p[2], p[0], p[1], color, kind, one if crate else Vector2(size.x, size.y), base)
		if not skip & 16:
			quad(p[7], p[3], p[1], p[5], color, kind, one if crate else Vector2(size.z, size.y), base)
		if not skip & 32:
			quad(p[2], p[6], p[4], p[0], color, kind, one if crate else Vector2(size.z, size.y), base)

	func block(size: Vector3, pos: Vector3, color: Color, kind: int, turn := Vector3.ZERO, base := INF, skip := 0) -> void:
		box(Transform3D(Basis.from_euler(turn), pos), size, color, kind, base, skip)

	## Kegelstumpf, steht auf pos (turn kippt um den Fuß).
	func cone(bottom: float, top: float, height: float, pos: Vector3, color: Color, kind: int, sides := 6, turn := Vector3.ZERO, base := INF) -> void:
		var at := Transform3D(Basis.from_euler(turn), pos)
		if base == INF:
			base = pos.y
		var step := TAU / sides
		var wide := step * maxf(bottom, top)
		for i in sides:
			var a := step * i
			var b := step * (i + 1)
			var p0 := at * Vector3(cos(a) * bottom, 0, sin(a) * bottom)
			var p1 := at * Vector3(cos(b) * bottom, 0, sin(b) * bottom)
			var q0 := at * Vector3(cos(a) * top, height, sin(a) * top)
			var q1 := at * Vector3(cos(b) * top, height, sin(b) * top)
			tri(p0, p1, q1, color, kind, Vector2(i * wide, 0), Vector2((i + 1) * wide, 0), Vector2((i + 1) * wide, height), base)
			if top > 0.01:
				tri(p0, q1, q0, color, kind, Vector2(i * wide, 0), Vector2((i + 1) * wide, height), Vector2(i * wide, height), base)
				tri(q0, q1, at * Vector3(0, height, 0), color, kind, Vector2(q0.x, q0.z), Vector2(q1.x, q1.z), Vector2(pos.x, pos.z), base)
			if bottom > 0.01:
				tri(p1, p0, at * Vector3.ZERO, color.darkened(0.25), kind, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, base)

	## Brocken: Kugel aus wenigen Flächen, verbeult.
	func rock(radius: Vector3, pos: Vector3, color: Color, kind: int, rng: RandomNumberGenerator, rough := 0.2, sides := 6, rings := 4, base := INF) -> void:
		if base == INF:
			base = pos.y - radius.y
		var points: Array = []
		for r in rings + 1:
			var row: Array[Vector3] = []
			var v := PI * r / rings
			for s in sides:
				var u := TAU * s / sides + r * 0.4
				var k := 1.0 if r == 0 or r == rings else 1.0 + rng.randf_range(-rough, rough)
				row.push_back(pos + Vector3(sin(v) * cos(u) * radius.x, cos(v) * radius.y, sin(v) * sin(u) * radius.z) * k)
			points.push_back(row)
		for r in rings:
			for s in sides:
				var n := (s + 1) % sides
				var a: Vector3 = points[r][s]
				var b: Vector3 = points[r][n]
				var c: Vector3 = points[r + 1][n]
				var d: Vector3 = points[r + 1][s]
				var shade := color.lightened(rng.randf_range(0.0, 0.08))
				shade.a = color.a
				if r > 0:
					tri(a, c, b, shade, kind, _flat(a), _flat(c), _flat(b), base)
				if r < rings - 1:
					tri(a, d, c, shade, kind, _flat(a), _flat(d), _flat(c), base)

	## Kopiert eine Vorlage hinein (gleichmäßig vergrößert). tint färbt alle Ecken nach.
	func stamp(other: Part, at: Transform3D, tint := Color.WHITE) -> void:
		verts.append_array(at * other.verts)
		var turn := Transform3D(at.basis.orthonormalized(), Vector3.ZERO)
		normals.append_array(turn * other.normals)
		if tint == Color.WHITE:
			colors.append_array(other.colors)
		else:
			for c in other.colors:
				colors.push_back(Color(c.r * tint.r, c.g * tint.g, c.b * tint.b, c.a))
		uvs.append_array(other.uvs)
		uv2s.append_array(other.uv2s)

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = uv2s
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh

	## Fertiger Knoten mit dem gemeinsamen Material.
	func node(shadow := true) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = commit()
		mi.material_override = load("res://minigames/battle_royale/br_mesher.gd").material()
		if not shadow:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return mi


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SurfaceShader
		_material.set_shader_parameter(&"noise_tex", noise())
	return _material


## Nahtloses Rauschen für alle Shader der Insel (einmal gerechnet).
static func noise() -> ImageTexture:
	if _noise == null:
		var source := FastNoiseLite.new()
		source.seed = 3464
		source.frequency = 0.03
		source.fractal_octaves = 4
		var image := source.get_seamless_image(256, 256)
		image.generate_mipmaps()
		_noise = ImageTexture.create_from_image(image)
	return _noise
