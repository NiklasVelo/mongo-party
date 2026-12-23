extends Node3D
## Kulisse der Kissenschlacht: ein riesiges Bett im Traumhimmel. Steppdecke mit Flicken, Wolkenmeer in der Tiefe,
## Mondsichel, Mobile und Schafe, die über einen Zaun springen. obstacle() zeichnet Kissenstapel und Teddys in
## den Maßen der Kollision. Nur Optik, feste Saat, auf dem dedizierten Server ohne Wirkung.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const QuiltShader := preload("res://minigames/kissenschlacht/steppdecke.gdshader")

const WOOD := Color(0.62, 0.4, 0.26)
const CLOUD := Color(0.52, 0.48, 0.78)
const SHEETS := Color(0.93, 0.92, 0.98)
const PASTEL: Array[Color] = [Color(0.95, 0.62, 0.7), Color(0.98, 0.82, 0.52), Color(0.6, 0.82, 0.78), Color(0.62, 0.7, 0.95), Color(0.8, 0.66, 0.94)]
const CLOUDS_Y := -34.0

var _sheep: Array = [] # [Knoten, Versatz]
var _track: Transform3D
var _mobile: Node3D
var _drift: Array = [] # [Knoten, Höhe, Versatz]
var _time := 0.0


func _ready() -> void:
	set_process(_mobile != null)


func build(half: float) -> void:
	if NetworkManager.is_dedicated_server():
		return
	_bed(half)
	_sky()
	_clouds(half)
	_build_sheep(half)
	_build_mobile(half)
	set_process(true)


func _process(delta: float) -> void:
	_time += delta
	# Schafe laufen in einer Reihe über den Wolkensteg und springen in der Mitte über den Zaun
	for item: Array in _sheep:
		var way := fposmod(_time * 0.09 + item[1], 1.0) * 2.0 - 1.0
		var hop := maxf(0.0, 1.0 - pow(way / 0.2, 2.0)) * 4.2 + absf(sin(_time * 7.0 + item[1] * 40.0)) * 0.3
		var node: Node3D = item[0]
		node.position = _track * Vector3(way * 22.0, hop, 0)
		node.rotation.x = clampf(way / 0.2, -1.0, 1.0) * (0.5 if absf(way) < 0.2 else 0.0)
		node.scale = Vector3.ONE * smoothstep(1.0, 0.85, absf(way)) * 1.5
	_mobile.rotation.y = _time * 0.12
	for item: Array in _drift:
		(item[0] as Node3D).position.y = item[1] + sin(_time * 0.6 + item[2]) * 0.8
		(item[0] as Node3D).rotation.y += delta * 0.1


## Matratze mit Steppdecke (Oberkante y = 0), darunter Gestell und Decke, die an den Seiten herunterhängt.
func _bed(half: float) -> void:
	var size := half * 2.0
	var top := PlaneMesh.new()
	top.size = Vector2(size, size)
	var quilt := ShaderMaterial.new()
	quilt.shader = QuiltShader
	quilt.set_shader_parameter(&"half_size", half)
	var cover := MeshInstance3D.new()
	cover.mesh = top
	cover.position.y = 0.012
	cover.material_override = quilt
	add_child(cover)
	var poly := LowPoly.new(17)
	var rng := poly.rng
	poly.block(Vector3(size, 0.3, size), Vector3(0, -0.15, 0), PASTEL[0].darkened(0.1))
	poly.block(Vector3(size - 0.25, 2.2, size - 0.25), Vector3(0, -1.4, 0), SHEETS)
	poly.block(Vector3(size + 0.2, 0.25, size + 0.2), Vector3(0, -1.3, 0), PASTEL[3])
	poly.block(Vector3(size + 0.9, 1.5, size + 0.9), Vector3(0, -3.2, 0), WOOD)
	poly.block(Vector3(size + 1.2, 0.3, size + 1.2), Vector3(0, -2.4, 0), WOOD.lightened(0.15))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var foot := Vector3(x * (half - 0.4), CLOUDS_Y, z * (half - 0.4))
			poly.cone(1.5, 1.1, 30.0, foot, WOOD.darkened(0.1), 8)
			poly.cone(1.7, 1.7, 0.8, foot + Vector3(0, 26.0, 0), PartyTheme.GOLD, 8)
			poly.rock(Vector3.ONE * 1.3, foot + Vector3(0, 31.0, 0), PartyTheme.GOLD, 0.0, 9)
	# Zipfel der Decke
	for k in 4:
		var turn := Basis(Vector3.UP, PI / 2.0 * k)
		var parts := int(size / 1.6)
		for i in parts:
			var x := (i + 0.5) * size / parts - half
			var long := 1.3 + 0.7 * sin(i * 0.9 + k) + rng.randf() * 0.3
			var a := turn * Vector3(x - size / parts / 2.0, -0.02, half + 0.02)
			var b := turn * Vector3(x + size / parts / 2.0, -0.02, half + 0.02)
			var out := 0.32 + 0.18 * (i % 2)
			var c := turn * Vector3(x + size / parts / 2.0, -long, half + 0.5 - out * 0.5)
			var d := turn * Vector3(x - size / parts / 2.0, -long, half + out)
			var tone := PASTEL[(i + k) % PASTEL.size()].darkened(0.12)
			poly.quad(a, b, c, d, tone)
			poly.quad(d, c, b, a, tone.darkened(0.3))
			poly.rock(Vector3(0.12, 0.2, 0.12), (c + d) / 2.0, PartyTheme.GOLD, 0.0, 6)
	poly.commit(self)


## Hindernis: tall = Teddy, sonst ein Stapel aus drei Kissen. center und size wie bei der Kollision.
func obstacle(center: Vector3, size: Vector3, tall: bool, number: int) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var poly := LowPoly.new(40 + number)
	if tall:
		_teddy(poly, Vector3(center.x, 0, center.z), size)
	else:
		for i in 3:
			var part := size.y / 3.0
			var at := center + Vector3(0, -size.y / 2.0 + part * (i + 0.5), 0)
			var tone := PASTEL[(number + i * 2) % PASTEL.size()]
			var turn := Vector3(0, poly.rng.randf_range(-0.05, 0.05), 0)
			poly.block(Vector3(size.x, part * 0.42, size.z), at, tone, turn)
			poly.block(Vector3(size.x * 0.95, part * 0.74, size.z * 0.95), at, tone.lightened(0.12), turn)
			poly.block(Vector3(size.x * 0.82, part * 1.0, size.z * 0.82), at, tone.lightened(0.2), turn)
			for x: float in [-1.0, 1.0]:
				for z: float in [-1.0, 1.0]:
					poly.rock(Vector3(0.09, 0.09, 0.09), at + Vector3(x * size.x * 0.5, 0, z * size.z * 0.5), PartyTheme.GOLD, 0.0, 6)
	poly.commit(self)


func _teddy(poly: LowPoly, at: Vector3, size: Vector3) -> void:
	var fur := Color(0.72, 0.48, 0.3)
	var pale := Color(0.93, 0.78, 0.58)
	var s := size.y / 1.5
	var side := -signf(at.x) # schaut zur Mitte
	var turn := Transform3D(Basis(Vector3.UP, side * PI / 2.0), at)
	var ball := func(radius: Vector3, pos: Vector3, color: Color) -> void:
		var r := radius if absf(turn.basis.x.x) > 0.5 else Vector3(radius.z, radius.y, radius.x)
		poly.rock(r * s, turn * (pos * s), color, 0.0, 9)
	ball.call(Vector3(0.4, 0.44, 0.36), Vector3(0, 0.44, 0), fur)
	ball.call(Vector3(0.27, 0.3, 0.12), Vector3(0, 0.44, 0.28), pale)
	ball.call(Vector3(0.36, 0.33, 0.33), Vector3(0, 1.08, 0), fur)
	ball.call(Vector3(0.17, 0.13, 0.13), Vector3(0, 1.0, 0.29), pale)
	ball.call(Vector3(0.06, 0.045, 0.05), Vector3(0, 1.06, 0.42), Color(0.15, 0.1, 0.1))
	for x: float in [-1.0, 1.0]:
		ball.call(Vector3(0.14, 0.14, 0.07), Vector3(x * 0.27, 1.36, 0), fur)
		ball.call(Vector3(0.08, 0.08, 0.05), Vector3(x * 0.27, 1.36, 0.05), pale)
		ball.call(Vector3(0.045, 0.05, 0.03), Vector3(x * 0.13, 1.14, 0.31), Color(0.1, 0.08, 0.1))
		ball.call(Vector3(0.13, 0.24, 0.13), Vector3(x * 0.38, 0.58, 0.08), fur.darkened(0.08))
		ball.call(Vector3(0.15, 0.15, 0.26), Vector3(x * 0.22, 0.14, 0.24), fur.darkened(0.05))
		ball.call(Vector3(0.1, 0.1, 0.04), Vector3(x * 0.22, 0.15, 0.48), pale)
	for x: float in [-1.0, 1.0]:
		ball.call(Vector3(0.13, 0.08, 0.05), Vector3(x * 0.12, 0.82, 0.3), Color(0.85, 0.25, 0.32))


func _sky() -> void:
	var poly := LowPoly.new(2)
	for i in 190:
		var way := Vector3(poly.rng.randfn(), poly.rng.randfn() * 0.7 + 0.35, poly.rng.randfn()).normalized()
		var tone := Color(1.0, 0.93, 0.72) if i % 3 == 0 else Color(0.85, 0.86, 1.0)
		poly.block(Vector3.ONE * poly.rng.randf_range(0.3, 1.0), way * 230.0, tone, Vector3(1, 1, 0), true)
	# Mondsichel mit Schlafmütze
	var out := Vector3(-0.55, 0.34, -0.8).normalized()
	var right := out.cross(Vector3.UP).normalized()
	var up := right.cross(out)
	var at := func(x: float, y: float) -> Vector3: return out * 215.0 + right * x + up * y
	const STEPS := 26
	for i in STEPS:
		var a := lerpf(-2.35, 0.95, float(i) / STEPS)
		var b := lerpf(-2.35, 0.95, float(i + 1) / STEPS)
		var outer := func(t: float) -> Vector3: return at.call(cos(t) * 21.0, sin(t) * 21.0)
		var inner := func(t: float) -> Vector3: return at.call(cos(t) * 17.0 - 8.0, sin(t) * 17.0 + 5.0)
		_both(poly, outer.call(a), outer.call(b), inner.call(b), Color(1.0, 0.9, 0.6))
		_both(poly, outer.call(a), inner.call(b), inner.call(a), Color(1.0, 0.9, 0.6))
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.albedo_color = Color(1.25, 1.25, 1.25)
	paint.disable_fog = true
	# Die Sterne stecken im leuchtenden Teil (eigenes Material), der Mond im gewöhnlichen
	poly.commit(self, false, paint)


func _both(poly: LowPoly, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	poly.tri(a, b, c, color)
	poly.tri(c, b, a, color)


func _clouds(half: float) -> void:
	var poly := LowPoly.new(3)
	var rng := poly.rng
	for i in 90:
		var a := rng.randf() * TAU
		var away := sqrt(rng.randf()) * 125.0
		var size := rng.randf_range(7.0, 15.0)
		var at := Vector3(cos(a) * away, CLOUDS_Y + rng.randf_range(-5.0, 1.5), sin(a) * away)
		for k in 3:
			var r := size * rng.randf_range(0.5, 0.85)
			poly.rock(Vector3(r * 1.35, r * 0.55, r), at + Vector3((k - 1) * size * 0.7, rng.randf_range(-0.1, 0.2) * size, rng.randf_range(-0.3, 0.3) * size),
					CLOUD.lerp(Color(0.85, 0.55, 0.8), rng.randf() * 0.6).darkened(rng.randf() * 0.15), 0.08, 8)
	poly.commit(self, false)
	for i in 7: # Wecker und Pantoffeln treiben vorbei
		var a := TAU * i / 7.0 + 0.4
		var thing := LowPoly.new(20 + i)
		if i % 2 == 0:
			_clock(thing, PASTEL[i % PASTEL.size()])
		else:
			_slipper(thing, PASTEL[(i + 2) % PASTEL.size()])
		var node := thing.commit(self, false)
		node.position = Vector3(cos(a) * (half + 17.0), rng.randf_range(-4.0, 5.0), sin(a) * (half + 17.0))
		node.rotation = Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, 0.2)
		_drift.append([node, node.position.y, rng.randf() * TAU])


func _clock(poly: LowPoly, tone: Color) -> void:
	poly.cone(2.2, 2.2, 1.3, Vector3(0, 0, -0.65), tone, 14, Vector3(PI / 2.0, 0, 0))
	poly.cone(1.85, 1.85, 0.08, Vector3(0, 0, 0.62), SHEETS, 14, Vector3(PI / 2.0, 0, 0))
	for i in 12:
		var a := TAU * i / 12.0
		poly.block(Vector3(0.14, 0.35, 0.06), Vector3(cos(a) * 1.55, sin(a) * 1.55, 0.74), Color(0.25, 0.2, 0.35), Vector3(0, 0, a + PI / 2.0))
	poly.block(Vector3(0.18, 1.3, 0.06), Vector3(0, 0.55, 0.78), Color(0.25, 0.2, 0.35))
	poly.block(Vector3(0.18, 0.9, 0.06), Vector3(0.35, 0.18, 0.78), Color(0.85, 0.25, 0.3), Vector3(0, 0, -1.1))
	for x: float in [-1.0, 1.0]:
		poly.rock(Vector3(0.8, 0.6, 0.6), Vector3(x * 1.15, 2.2, 0), PartyTheme.GOLD, 0.0, 8)
		poly.cone(0.2, 0.16, 0.9, Vector3(x * 1.2, -2.7, 0), PartyTheme.GOLD, 6)


func _slipper(poly: LowPoly, tone: Color) -> void:
	poly.rock(Vector3(1.3, 0.35, 2.7), Vector3.ZERO, tone.darkened(0.25), 0.0, 10)
	poly.rock(Vector3(1.3, 0.95, 1.5), Vector3(0, 0.5, 1.1), tone, 0.0, 10)
	poly.rock(Vector3(0.55, 0.5, 0.5), Vector3(0, 1.4, 1.5), SHEETS, 0.15, 8)


func _build_sheep(half: float) -> void:
	_track = Transform3D(Basis(Vector3.UP, 0.18), Vector3(6, 1.5, -(half + 26.0)))
	var path := LowPoly.new(5)
	for i in 15:
		path.rock(Vector3(3.0, 1.3, 2.6), _track * Vector3((i - 7) * 3.3, -1.5 - absf(i - 7) * 0.12, 0), CLOUD.lightened(0.3 + 0.08 * (i % 3)), 0.1, 8)
	for k in 5: # Zaun quer zum Weg
		path.box(Vector3(0.3, 2.4, 0.3), _track.translated_local(Vector3(0, 0.9, (k - 2) * 1.1)), WOOD.lightened(0.25))
	for y: float in [0.7, 1.5]:
		path.box(Vector3(0.22, 0.28, 5.4), _track.translated_local(Vector3(0, y, 0)), WOOD.lightened(0.35))
	path.commit(self, false)
	var wool := LowPoly.new(6)
	wool.rock(Vector3(0.72, 0.68, 1.0), Vector3(0, 1.0, 0), SHEETS, 0.14, 9)
	wool.rock(Vector3(0.36, 0.3, 0.32), Vector3(0, 1.62, -0.78), SHEETS, 0.12, 7)
	wool.rock(Vector3(0.27, 0.34, 0.4), Vector3(0, 1.32, -1.12), Color(0.24, 0.2, 0.28), 0.0, 7)
	for x: float in [-1.0, 1.0]:
		wool.rock(Vector3(0.2, 0.08, 0.1), Vector3(x * 0.36, 1.42, -0.98), Color(0.24, 0.2, 0.28), 0.0, 6)
		wool.block(Vector3(0.09, 0.09, 0.05), Vector3(x * 0.12, 1.42, -1.47), Color.WHITE)
		for z: float in [-1.0, 1.0]:
			wool.cone(0.11, 0.13, 0.6, Vector3(x * 0.34, 0.0, z * 0.5), Color(0.24, 0.2, 0.28), 6)
	var model := wool.commit(self, false)
	for i in 5:
		var node := MeshInstance3D.new()
		node.mesh = model.mesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.rotation.y = 0.18 - PI / 2.0
		add_child(node)
		_sheep.append([node, i / 5.0])
	model.queue_free()


## Mobile mit Sternen und Monden hoch über dem Bett.
func _build_mobile(half: float) -> void:
	var poly := LowPoly.new(7)
	for k in 2:
		poly.block(Vector3(half * 2.3, 0.18, 0.18), Vector3.ZERO, WOOD.lightened(0.2), Vector3(0, k * PI / 2.0, 0))
	for i in 8:
		var a := TAU * i / 8.0
		var at := Vector3(cos(a), 0, sin(a)) * half * (1.12 if i % 2 == 0 else 0.72)
		var long := 2.5 + (i * 3 % 4) * 0.9
		poly.block(Vector3(0.05, long, 0.05), at - Vector3(0, long / 2.0, 0), SHEETS)
		var hang := at - Vector3(0, long + 0.8, 0)
		for p in 5: # Stern aus fünf Zacken
			var b := TAU * p / 5.0
			poly.cone(0.42, 0.0, 1.0, hang + Vector3(sin(b), cos(b), 0) * 0.28, [PartyTheme.GOLD, PASTEL[3]][i % 2], 4, Vector3(0, 0, -b))
	_mobile = poly.commit(self, false)
	_mobile.position.y = 15.0
