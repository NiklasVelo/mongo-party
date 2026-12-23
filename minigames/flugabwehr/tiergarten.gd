extends Node3D
## Zerschossener Tiergarten nahe am Flakgelände: verzweigte und zersplitterte Bäume, umgestürzte Stämme, Stümpfe,
## Unterholz, Waldboden mit Fußweg, Bänke, Gräben, Teich und schwelende Stümpfe. Ab FAR stehen die einfachen
## Bäume aus berlin.gd. Feste Saat, nur Optik.

const Rules := preload("rules.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const FloorShader := preload("waldboden.gdshader")
const GrassShader := preload("gras.gdshader")
const FireShader := preload("brand.gdshader")

const MIDDLE := Vector3(-20, 0, 60)
const FAR := 250.0
const POND := Vector3(-128, 0, 236)
const BARK: Array[Color] = [Color(0.17, 0.145, 0.12), Color(0.2, 0.18, 0.155), Color(0.13, 0.115, 0.105)]
const SPLINTER := Color(0.46, 0.36, 0.23)
const CHAR := Color(0.06, 0.053, 0.05)
const STONE := Color(0.4, 0.38, 0.35)

var _rng := RandomNumberGenerator.new()


## Mitte des Fußwegs (z) bei x, auch in waldboden.gdshader
static func path_z(x: float) -> float:
	return 190.0 + 22.0 * sin(x * 0.02)


func build() -> void:
	_rng.seed = 1818
	_floor()
	_trees()
	_undergrowth()
	_fallen_trunks()
	_furniture()
	_trenches()
	_pond()


## Steht p im Wald (nicht auf Chaussee, Weg, Teich, Scheinwerfer oder im Flakgelände)?
func _wooded(p: Vector3, path := 3.0) -> bool:
	if p.distance_to(MIDDLE) > FAR or p.x > 46.0 or absf(p.z - 108.0) < 20.5:
		return false
	if p.x > -80.0 and p.z < 88.0 or p.z < -60.0:
		return false
	if absf(p.z - path_z(p.x)) < path or Vector2(p.x - POND.x, (p.z - POND.z) * 1.6).length() < 23.0:
		return false
	for light in Rules.LIGHTS:
		if p.distance_to(light) < 7.0:
			return false
	return true


func _pick(path := 3.0) -> Vector3:
	for attempt in 40:
		var p := Vector3(_rng.randf_range(-270, 46), 0, _rng.randf_range(-60, 310))
		if _wooded(p, path):
			return p
	return Vector3.INF


# --- Boden ---------------------------------------------------------------------------------

func _floor() -> void:
	var material := ShaderMaterial.new()
	material.shader = FloorShader
	for area: Rect2 in [Rect2(-340, 125, 395, 215), Rect2(-340, -62, 286, 153), Rect2(-54, 72, 108, 19)]:
		var mesh := PlaneMesh.new()
		mesh.size = area.size
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = material
		node.position = Vector3(area.get_center().x, 0.05, area.get_center().y)
		add_child(node)


# --- Bäume ---------------------------------------------------------------------------------------

func _trees() -> void:
	var spots: Array = [[], [], [], [], [], [], []]
	for i in 460:
		var p := _pick()
		if p != Vector3.INF:
			var s := _rng.randf_range(0.7, 1.35)
			spots[i % 7].append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.9, 1.2), s)), p))
	for kind in 7:
		var poly := LowPoly.new(700 + kind)
		_tree(poly, kind)
		_many(_mesh_of(poly), spots[kind], LowPoly.material(), true, 340.0)


## kind 0 bis 2: kahl, 3: mit Resten von Laub, 4: Krone abgeschossen, 5: gespalten, 6: verkohlt
func _tree(poly: LowPoly, kind: int) -> void:
	var bark: Color = CHAR if kind == 6 else BARK[kind % 3]
	var tall: float = [8.5, 10.5, 7.5, 9.0, 5.5, 6.5, 7.0][kind]
	for k in 5: # Wurzelanläufe
		var a := TAU * k / 5.0 + 0.3
		_limb(poly, Vector3(cos(a) * 1.0, -0.05, sin(a) * 1.0), Vector3(cos(a) * 0.15, 0.9, sin(a) * 0.15), 0.1, 0.22, bark.darkened(0.15))
	var bend := Vector3(_rng.randf_range(-0.7, 0.7), 0, _rng.randf_range(-0.7, 0.7))
	var from := Vector3.ZERO
	var parts := 4
	for k in parts:
		var t := float(k + 1) / parts
		var to := Vector3.UP * tall * t + bend * sin(t * 2.6)
		_limb(poly, from, to, lerpf(0.42, 0.17, float(k) / parts), lerpf(0.42, 0.17, t), bark.darkened(0.06 * (k % 2)))
		if k > 0:
			for b in (2 if kind < 4 else 1):
				var a := _rng.randf() * TAU
				_branch(poly, to, Vector3(cos(a), _rng.randf_range(0.35, 0.9), sin(a)).normalized(), tall * _rng.randf_range(0.26, 0.4), 0.13, 3 if kind < 4 else 2, bark, kind == 3)
		from = to
	if kind < 4:
		for b in 3:
			var a := TAU * b / 3.0 + _rng.randf()
			_branch(poly, from, Vector3(cos(a) * 0.6, 1.0, sin(a) * 0.6).normalized(), tall * 0.3, 0.13, 3, bark, kind == 3)
	else: # helles, zersplittertes Holz an der Bruchstelle
		for k in 7:
			var a := TAU * k / 7.0
			var foot := from + Vector3(cos(a), 0, sin(a)) * 0.12
			_limb(poly, foot, foot + Vector3(cos(a) * 0.15, _rng.randf_range(0.5, 1.6), sin(a) * 0.15), 0.08, 0.0, CHAR if kind == 6 else SPLINTER)
		if kind != 6: # abgeknickte Krone hängt herunter
			var a := _rng.randf() * TAU
			var tip := from + Vector3(cos(a) * tall * 0.55, -tall * 0.75, sin(a) * tall * 0.55)
			_limb(poly, from, tip, 0.2, 0.12, bark)
			for b in 4:
				_branch(poly, from.lerp(tip, 0.4 + 0.2 * b), Vector3(_rng.randf_range(-1, 1), 0.3, _rng.randf_range(-1, 1)).normalized(), 1.8, 0.08, 2, bark, false)
	for k in 3: # Splitterwunden im Stamm
		var a := _rng.randf() * TAU
		poly.rock(Vector3(0.13, 0.28, 0.13), Vector3(cos(a) * 0.32, _rng.randf_range(1.0, tall * 0.5), sin(a) * 0.32), SPLINTER.darkened(0.15), 0.4, 5)


func _branch(poly: LowPoly, from: Vector3, dir: Vector3, length: float, thick: float, depth: int, bark: Color, leaves: bool) -> void:
	var to := from + dir * length
	_limb(poly, from, to, thick, thick * 0.55, bark)
	if depth <= 1:
		if leaves and _rng.randf() < 0.6:
			var size := clampf(length * 0.3, 0.08, 0.3)
			for k in 4:
				var at := to + Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.6, 0.6), _rng.randf_range(-1, 1)) * size * 1.6
				var turn := Basis.from_euler(Vector3(_rng.randf() * 3.0, _rng.randf() * TAU, 0))
				var a := at + turn * Vector3(-size, 0, 0)
				var b := at + turn * Vector3(size * 0.4, 0, size)
				var c := at + turn * Vector3(size * 0.6, 0, -size)
				var green := Color(0.19, 0.23, 0.1).darkened(_rng.randf_range(0.0, 0.35))
				poly.tri(a, b, c, green)
				poly.tri(a, c, b, green)
		return
	for k in 2:
		var turn := Vector3(_rng.randf_range(-0.8, 0.8), _rng.randf_range(-0.1, 0.55), _rng.randf_range(-0.8, 0.8))
		var start := to if k == 0 else from.lerp(to, 0.6)
		_branch(poly, start, (dir + turn).normalized(), length * _rng.randf_range(0.55, 0.78), thick * 0.55, depth - 1, bark, leaves)


## Sich verjüngender Ast mit vier Seiten; Enden bleiben offen.
func _limb(poly: LowPoly, a: Vector3, b: Vector3, ra: float, rb: float, color: Color) -> void:
	var along := (b - a).normalized()
	var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
	var other := side.cross(along)
	for k in 4:
		var s := TAU * k / 4.0
		var t := TAU * (k + 1) / 4.0
		var u := side * cos(s) + other * sin(s)
		var v := side * cos(t) + other * sin(t)
		var shade := color.darkened(0.1 * (k % 2))
		poly.tri(a + u * ra, a + v * ra, b + v * rb, shade)
		if rb > 0.001:
			poly.tri(a + u * ra, b + v * rb, b + u * rb, shade)


# --- Unterholz ---------------------------------------------------------------------------------------

func _undergrowth() -> void:
	for kind in 2: # kahle Sträucher, einer davon mit etwas Grün
		var poly := LowPoly.new(720 + kind)
		for k in 8:
			var a := TAU * k / 8.0 + _rng.randf_range(-0.3, 0.3)
			_branch(poly, Vector3(cos(a), 0, sin(a)) * 0.12, Vector3(cos(a) * 0.6, 1.0, sin(a) * 0.6).normalized(), _rng.randf_range(0.6, 1.0), 0.035, 2, BARK[1], kind == 1 and k % 2 == 0)
		var spots: Array = []
		for i in 260:
			var p := _pick(2.6)
			if p != Vector3.INF:
				spots.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.9)), p))
		_many(_mesh_of(poly), spots, LowPoly.material(), false, 150.0)
	var tuft := SurfaceTool.new()
	tuft.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 8:
		var a := TAU * k / 8.0
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-sin(a), 0, cos(a)) * 0.05
		for v: Array in [[out * 0.05 - side, 0.0], [out * (0.32 + 0.12 * (k % 2)) + Vector3.UP * (0.3 + 0.13 * (k % 3)), 1.0], [out * 0.05 + side, 0.0]]:
			tuft.set_color(Color(v[1], 0, 0))
			tuft.set_normal(Vector3.UP)
			tuft.add_vertex(v[0])
	var blades: Array = []
	for i in 9000:
		var p := _pick(2.2)
		if p != Vector3.INF:
			blades.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.7, 1.7)), p))
	var grass := ShaderMaterial.new()
	grass.shader = GrassShader
	_many(tuft.commit(), blades, grass, false, 110.0)
	# Abgerissene Äste am Boden
	var stick := LowPoly.new(723)
	_branch(stick, Vector3(-0.9, 0.08, 0), Vector3(1, 0.03, 0.1).normalized(), 1.3, 0.05, 3, BARK[0], false)
	var sticks: Array = []
	for i in 700:
		var p := _pick(1.0)
		if p != Vector3.INF:
			sticks.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.5, 1.6)), p))
	_many(_mesh_of(stick), sticks, LowPoly.material(), false, 120.0)


func _fallen_trunks() -> void:
	var poly := LowPoly.new(730)
	for i in 34:
		var p := _pick()
		if p == Vector3.INF:
			continue
		var bark := BARK[i % 3]
		var a := _rng.randf() * TAU
		var dir := Vector3(cos(a), 0, sin(a))
		if i % 3 == 0: # Stumpf mit Splittern
			_limb(poly, p, p + Vector3.UP * 0.9, 0.5, 0.42, bark)
			poly.cone(0.42, 0.36, 0.04, p + Vector3.UP * 0.88, SPLINTER, 8)
			for k in 6:
				var b := TAU * k / 6.0
				_limb(poly, p + Vector3(cos(b) * 0.3, 0.85, sin(b) * 0.3), p + Vector3(cos(b) * 0.36, _rng.randf_range(1.1, 1.9), sin(b) * 0.36), 0.1, 0.0, SPLINTER)
			if i % 6 == 0:
				_flame(p + Vector3.UP * 0.8, Vector2(1.1, 1.5), 0, i)
				_flame(p + Vector3.UP * 1.0, Vector2(9.0, 18.0), 1, i * 1.3)
			continue
		var length := _rng.randf_range(5.0, 9.5) # ganzer Baum mit Wurzelteller
		var end := p + dir * length + Vector3.UP * 0.7
		_limb(poly, p + Vector3.UP * 0.55, end, 0.42, 0.2, bark)
		for k in 9:
			var b := TAU * k / 9.0
			var side := dir.cross(Vector3.UP)
			_limb(poly, p + Vector3.UP * 0.55, p + Vector3.UP * 0.55 - dir * 0.6 + (side * cos(b) + Vector3.UP * sin(b)) * _rng.randf_range(0.8, 1.7), 0.14, 0.02, bark.darkened(0.2))
		poly.rock(Vector3(1.1, 0.35, 1.1), p - dir * 0.9, Color(0.16, 0.12, 0.09), 0.4, 8)
		for k in 6:
			_branch(poly, p.lerp(end, 0.5 + 0.09 * k), (dir * 0.6 + Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.1, 1.0), _rng.randf_range(-1, 1))).normalized(), 1.9, 0.09, 2, bark, false)
	poly.commit(self)


# --- Wege, Gräben, Teich ---------------------------------------------------------------------------------

func _furniture() -> void:
	var poly := LowPoly.new(740)
	var iron := Color(0.15, 0.14, 0.14)
	for i in 14:
		var x := -236.0 + i * 20.0
		var side := 1.0 if i % 2 else -1.0
		var at := Transform3D(Basis(Vector3.UP, 0.0 if side < 0.0 else PI), Vector3(x, 0.05, path_z(x) + side * 3.2))
		if i % 5 == 3:
			at = at * Transform3D(Basis(Vector3.RIGHT, -1.45), Vector3(0, 0.4, 0)) # umgeworfen
		for sx: float in [-0.85, 0.85]:
			poly.box(Vector3(0.07, 0.45, 0.5), at * Transform3D(Basis(), Vector3(sx, 0.22, 0)), iron)
			poly.box(Vector3(0.07, 0.6, 0.07), at * Transform3D(Basis(Vector3.RIGHT, -0.2), Vector3(sx, 0.72, -0.27)), iron)
		for k in 5:
			if _rng.randf() < 0.78: # Latten fehlen, wurden verheizt
				var y: float = [0.47, 0.47, 0.47, 0.7, 0.9][k]
				var z: float = [-0.17, 0.0, 0.17, -0.27, -0.31][k]
				poly.box(Vector3(1.95, 0.05, 0.12) if k < 3 else Vector3(1.95, 0.12, 0.04), at * Transform3D(Basis(Vector3.BACK, _rng.randf_range(-0.04, 0.04)), Vector3(0, y, z)), Color(0.27, 0.2, 0.13))
	for i in 7: # leere und beschädigte Steinsockel an der Chaussee
		var at := Vector3(-36.0 - i * 32.0, 0, 129.0 if i % 2 else 87.0)
		poly.block(Vector3(2.6, 0.4, 2.6), at + Vector3.UP * 0.2, STONE)
		poly.block(Vector3(1.8, 1.9, 1.8), at + Vector3.UP * 1.3, STONE.darkened(0.1))
		poly.block(Vector3(2.2, 0.25, 2.2), at + Vector3.UP * 2.35, STONE)
		if i % 3 != 1: # Rest einer Figur: Gewandfalten ohne Kopf
			poly.cone(0.62, 0.36, 1.7, at + Vector3.UP * 2.45, STONE.lightened(0.08), 9)
			poly.rock(Vector3(0.42, 0.45, 0.32), at + Vector3.UP * 4.3, STONE.lightened(0.05), 0.35, 7)
		for k in 6:
			poly.rock(Vector3(0.3, 0.2, 0.26), at + Vector3(_rng.randf_range(-2.4, 2.4), 0.1, _rng.randf_range(-2.2, 2.2)), STONE.darkened(0.15), 0.4, 6)
	poly.commit(self)


## Schützengräben: gezackte Erdwälle mit dunkler Sohle, Bohlen und Sandsäcken.
func _trenches() -> void:
	var poly := LowPoly.new(750)
	var soil := Color(0.21, 0.165, 0.12)
	for line: Array in [[Vector3(-26, 0, 146), Vector3(-1, 0, 0.12), 9], [Vector3(-104, 0, 60), Vector3(-0.1, 0, -1), 8]]:
		var from: Vector3 = line[0]
		var step: Vector3 = (line[1] as Vector3).normalized() * 5.0
		var side := step.normalized().cross(Vector3.UP)
		for k: int in line[2]:
			var a := from + step * k + side * (1.8 if k % 2 else 0.0)
			var b := from + step * (k + 1) + side * (0.0 if k % 2 else 1.8)
			var turn := Basis.looking_at(b - a, Vector3.UP)
			var mid := (a + b) / 2.0
			poly.box(Vector3(1.5, 0.06, a.distance_to(b) + 0.6), Transform3D(turn, mid + Vector3.UP * 0.05), Color(0.045, 0.04, 0.036))
			for s: float in [-1.0, 1.0]:
				for r in 5:
					var p := a.lerp(b, (r + 0.5) / 5.0) + turn.x * s * _rng.randf_range(1.15, 1.6)
					poly.rock(Vector3(0.95, _rng.randf_range(0.4, 0.75), 0.85), p, soil.darkened(_rng.randf_range(0.0, 0.25)), 0.35, 7)
				if k % 3 == 0:
					for r in 4:
						poly.rock(Vector3(0.38, 0.17, 0.22), a.lerp(b, r / 4.0) + turn.x * s * 1.15 + Vector3.UP * 0.75, Color(0.4, 0.36, 0.27), 0.12, 7)
			if k % 2: # Bohlensteg
				for r in 3:
					poly.box(Vector3(0.24, 0.07, 3.0), Transform3D(turn * Basis(Vector3.UP, PI / 2.0 + 0.1 * r), mid + (b - a).normalized() * (r - 1) * 0.4 + Vector3.UP * 0.75), Color(0.24, 0.18, 0.12))
	poly.commit(self)


func _pond() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = 20.0
	disc.bottom_radius = 20.0
	disc.height = 0.02
	disc.radial_segments = 36
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.03, 0.04, 0.045)
	water.roughness = 0.06
	water.metallic = 0.45
	var pool := MeshInstance3D.new()
	pool.mesh = disc
	pool.material_override = water
	pool.position = POND + Vector3.UP * 0.1
	pool.scale.z = 0.62
	add_child(pool)
	var poly := LowPoly.new(760)
	for k in 60:
		var a := TAU * k / 60.0
		var p := POND + Vector3(cos(a) * 20.4, 0, sin(a) * 12.7)
		poly.rock(Vector3(1.3, 0.3, 1.0), p, Color(0.17, 0.15, 0.1), 0.4, 6)
		for r in 4 if k % 3 else 0: # Schilf
			var foot := p + Vector3(_rng.randf_range(-0.8, 0.8), 0, _rng.randf_range(-0.8, 0.8))
			_limb(poly, foot, foot + Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf_range(1.0, 1.9), _rng.randf_range(-0.3, 0.3)), 0.025, 0.005, Color(0.34, 0.31, 0.17))
	# Gekentertes Ruderboot
	poly.block(Vector3(1.4, 0.35, 3.6), POND + Vector3(6, 0.3, 3), Color(0.3, 0.24, 0.17), Vector3(0.05, 0.8, 0.5))
	poly.block(Vector3(0.9, 0.3, 1.0), POND + Vector3(7.5, 0.35, 1.5), Color(0.27, 0.21, 0.15), Vector3(0.1, 0.8, 0.5))
	poly.commit(self, false)


# --- Kleinkram ----------------------------------------------------------------------------------------------

func _flame(at: Vector3, size: Vector2, kind: int, seed_value: float) -> void:
	var quad := QuadMesh.new()
	quad.size = size
	quad.center_offset = Vector3(0, size.y / 2.0, 0)
	var material := ShaderMaterial.new()
	material.shader = FireShader
	material.set_shader_parameter(&"kind", kind)
	material.set_shader_parameter(&"seed", seed_value)
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.material_override = material
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _mesh_of(poly: LowPoly) -> Mesh:
	var node := poly.commit(self)
	var mesh := node.mesh
	node.queue_free()
	return mesh


## Viele gleiche Teile, in Kacheln, damit nur die sichtbaren gezeichnet werden; ab reach (m) gar nicht
func _many(mesh: Mesh, spots: Array, material: Material, shadow: bool, reach: float) -> void:
	var tiles := {}
	for t: Transform3D in spots:
		var key := Vector2i(floori(t.origin.x / 56.0), floori(t.origin.z / 56.0))
		if not tiles.has(key):
			tiles[key] = []
		tiles[key].append(t)
	for list: Array in tiles.values():
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.instance_count = list.size()
		for i in list.size():
			multi.set_instance_transform(i, list[i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		node.material_override = material
		node.visibility_range_end = reach
		if not shadow:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
