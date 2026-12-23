extends RefCounted
## Aussehen von Schwerkraft-Billard: Sonne mit Strahlenkranz, Spielfläche als Schwerkraft-Netz, das sich zu Sonne und
## Planeten biegt, Bande mit Lauflichtern, Sternennebel, Asteroiden, eine Raumstation und Zuschauer in Untertassen.
## Alles aus Code, alle Materialien beim Laden (nie zur Laufzeit Features einschalten). Lage und Maße aus
## billard_space.gd. Auf dem dedizierten Server ohne Wirkung.

const Space := preload("res://minigames/schwerkraft_billard/billard_space.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const SunShader := preload("res://minigames/schwerkraft_billard/sonne.gdshader")
const CoronaShader := preload("res://minigames/schwerkraft_billard/sonnenkranz.gdshader")
const FieldShader := preload("res://minigames/schwerkraft_billard/schwerefeld.gdshader")
const RimShader := preload("res://minigames/schwerkraft_billard/bande.gdshader")
const BodyShader := preload("res://minigames/schwerkraft_billard/himmelskoerper.gdshader")
const NebulaShader := preload("res://minigames/schwerkraft_billard/sternennebel.gdshader")
const ReloadShader := preload("res://minigames/schwerkraft_billard/ladering.gdshader")

const CORONA_SIZE := 6.6 # halbe Kantenlänge
const TRAIL_POINTS := 12
const TRAIL_STEP := 0.05

var planets: Array[Node3D] = []
var sun: MeshInstance3D
var _sun_mat := ShaderMaterial.new()
var _corona_mat := ShaderMaterial.new()
var _field_mat := ShaderMaterial.new()
var _rim_mat := ShaderMaterial.new()
var _flash := 0.0
var _hits: Array[Vector4] = [Vector4(0, 9, 0, 0), Vector4(0, 9, 0, 0), Vector4(0, 9, 0, 0), Vector4(0, 9, 0, 0)]
var _next_hit := 0
var _belt: Node3D
var _station: Node3D
var _saucers: Array[Node3D] = []
var _cheer := 0.0
var _trail_mesh := ImmediateMesh.new()
var _trails: Array = [] # je Mond die letzten Orte, neuester zuerst
var _trail_wait := 0.0
var _last_time := 0.0
var _reload_ring: MeshInstance3D
var _reload_mat := ShaderMaterial.new()


static func sphere(parent: Node3D, radius: float, pos: Vector3, material: Material, segments := 24) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = segments / 2
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	parent.add_child(node)
	return node


## Flacher Ring in der XZ-Ebene (Bahnlinie, Bande, Sog).
static func ring(parent: Node3D, radius: float, width: float, y: float, material: Material) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - width * 0.5
	mesh.outer_radius = radius + width * 0.5
	mesh.rings = 96
	mesh.ring_segments = 6
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = Vector3(0.0, y, 0.0)
	node.scale = Vector3(1.0, 0.25, 1.0)
	parent.add_child(node)
	return node


static func flat(color: Color, roughness := 0.6) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	return mat


## Leuchtet ohne Licht (Farbe > 1 glüht über das Glow aus VisualStyle).
static func glow(color: Color, energy := 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(color.r * energy, color.g * energy, color.b * energy)
	return mat


func build(world: Node3D) -> void:
	if NetworkManager.is_dedicated_server():
		return
	_sun_mat.shader = SunShader
	sun = sphere(world, Space.SUN_RADIUS, Vector3.ZERO, _sun_mat, 48)
	sun.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_corona_mat.shader = CoronaShader
	_corona_mat.set_shader_parameter(&"core", Space.SUN_RADIUS / CORONA_SIZE)
	var corona := _quad(world, CORONA_SIZE, Vector3.ZERO, _corona_mat, false)
	corona.extra_cull_margin = CORONA_SIZE
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.85, 0.6)
	light.light_energy = 2.5
	light.omni_range = 40.0
	light.omni_attenuation = 0.6
	light.position = Vector3(0.0, 2.5, 0.0)
	world.add_child(light)
	# Spielfläche; der Sog darin ist genau der aus den Regeln
	_field_mat.shader = FieldShader
	_field_mat.render_priority = -2
	_field_mat.set_shader_parameter(&"arena", Space.ARENA_RADIUS)
	_field_mat.set_shader_parameter(&"pull", Space.PULL_RADIUS)
	_disc(world, 0.0, Space.ARENA_RADIUS + 0.1, -0.8, _field_mat)
	# Bande
	ring(world, Space.ARENA_RADIUS + 0.15, 0.3, 0.0, glow(Color(0.35, 0.75, 1.0), 1.6))
	_rim_mat.shader = RimShader
	_rim_mat.set_shader_parameter(&"inner", Space.ARENA_RADIUS + 0.25)
	_rim_mat.set_shader_parameter(&"outer", Space.ARENA_RADIUS + 1.5)
	_disc(world, Space.ARENA_RADIUS + 0.25, Space.ARENA_RADIUS + 1.5, -0.12, _rim_mat)
	for k in Space.PLANETS.size():
		var p: Dictionary = Space.PLANETS[k]
		var holder := Node3D.new()
		world.add_child(holder)
		var body := sphere(holder, p["radius"], Vector3.ZERO, _body(p["color"], k, 0.35), 32)
		body.rotation.z = 0.3
		if k == 1: # mit Ring
			for band: Array in [[1.5, 0.22, Color(0.95, 0.88, 0.7)], [1.78, 0.2, Color(0.6, 0.72, 0.9)]]:
				ring(holder, p["radius"] * band[0], p["radius"] * band[1], 0.0, flat(band[2], 0.5)).rotation.z = 0.35
		if k == 2: # mit kleinem Begleiter
			sphere(holder, 0.22, Vector3(p["radius"] + 0.5, 0.4, 0.0), flat(Color(0.7, 0.7, 0.72)), 12)
		planets.append(holder)
	var nebula := ShaderMaterial.new()
	nebula.shader = NebulaShader
	_quad(world, 170.0, Vector3(0, -36.0, 0), nebula, true)
	_asteroids(world)
	_station = _build_station(world)
	# Zuschauer; oben links liegt die Rangliste
	var out := Space.ARENA_RADIUS + 1.5
	for spot: Array in [[-8.0, 1.0, Color(0.5, 0.9, 0.4)], [-10.5, 8.5, Color(1.0, 0.5, 0.75)], [7.0, 6.5, Color(1.0, 0.75, 0.3)],
			[10.5, 0.5, Color(0.45, 0.8, 1.0)], [5.5, -13.0, Color(0.8, 0.55, 1.0)]]:
		var saucer := _saucer(spot[2])
		world.add_child(saucer)
		saucer.position = Vector3(signf(spot[0]) * out * cos(spot[1] / out * 0.6) + spot[0] * 0.75, 0.0, spot[1])
		_saucers.append(saucer)
	var trails := MeshInstance3D.new()
	trails.mesh = _trail_mesh
	var trail_mat := StandardMaterial3D.new()
	trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_mat.vertex_color_use_as_albedo = true
	trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	trail_mat.render_priority = -1
	trails.material_override = trail_mat
	trails.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trails.custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 10, 120))
	world.add_child(trails)
	_reload_mat.shader = ReloadShader
	_reload_ring = _quad(world, 1.45, Vector3.ZERO, _reload_mat, true)
	_reload_ring.visible = false


## Planeten an ihre Plätze zur Spielzeit t; der Rest lebt in echter Zeit.
func animate(t: float, real_time: float) -> void:
	if sun == null:
		return
	var delta := clampf(real_time - _last_time, 0.0, 0.1)
	_last_time = real_time
	var masses := PackedVector4Array([Vector4(0, 0, 5.0, 0)])
	for k in planets.size():
		var pos := Space.planet_pos(k, t)
		planets[k].position = Vector3(pos.x, 0.0, pos.y)
		planets[k].rotation.y = -t * 0.6
		masses.append(Vector4(pos.x, pos.y, 1.2 + 0.4 * k, Space.PLANETS[k]["orbit"]))
	_field_mat.set_shader_parameter(&"masses", masses)
	sun.rotation.y = real_time * 0.1
	_flash = maxf(0.0, _flash - delta * 1.3)
	sun.scale = Vector3.ONE * (1.0 + 0.16 * sin(_flash * PI))
	_sun_mat.set_shader_parameter(&"flash", _flash)
	_corona_mat.set_shader_parameter(&"flash", _flash)
	for i in _hits.size():
		_hits[i].y += delta
	_rim_mat.set_shader_parameter(&"hits", PackedVector4Array(_hits))
	_belt.rotation.y = real_time * 0.012
	_station.rotation.y = real_time * 0.25
	_cheer = maxf(0.0, _cheer - delta)
	for i in _saucers.size():
		var saucer := _saucers[i]
		var wild := minf(1.0, _cheer)
		saucer.position.y = 0.3 + 0.35 * sin(real_time * 1.3 + i * 1.9) + wild * absf(sin(real_time * 7.0 + i)) * 1.1
		saucer.rotation = Vector3(0.06 * sin(real_time * 1.1 + i), real_time * 0.5 + i, wild * 0.2 * sin(real_time * 9.0 + i))


## Ein Mond ist verglüht: Die Sonne flammt auf, die Untertassen hüpfen.
func swallow() -> void:
	_flash = 1.0
	_cheer = 1.8


func wall_hit(at: Vector2) -> void:
	_hits[_next_hit] = Vector4(at.angle(), 0.0, 0.0, 0.0)
	_next_hit = (_next_hit + 1) % _hits.size()


## Leuchtspuren hinter den Monden. moons: je Mond [Ort, Farbe, sichtbar].
func draw_trails(moons: Array, delta: float) -> void:
	_trail_wait -= delta
	var step := _trail_wait <= 0.0
	if step:
		_trail_wait = TRAIL_STEP
	while _trails.size() < moons.size():
		_trails.append([])
	_trail_mesh.clear_surfaces()
	var started := false
	for i in moons.size():
		var points: Array = _trails[i]
		var at: Vector3 = moons[i][0]
		# Nach einem Sprung (Rückkehr) keine Linie quer übers Feld
		if not moons[i][2] or not points.is_empty() and (points[0] as Vector3).distance_to(at) > 3.0:
			points.clear()
			continue
		if step:
			points.push_front(at)
			if points.size() > TRAIL_POINTS:
				points.pop_back()
		if points.size() < 3 or (points[-1] as Vector3).distance_to(at) < 0.5:
			continue
		if not started:
			started = true
			_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		var color := (moons[i][1] as Color).lightened(0.2)
		var line: Array = [at] + points
		for k in line.size() - 1:
			_trail_piece(line, k, color)
	if started:
		_trail_mesh.surface_end()


func _trail_piece(line: Array, k: int, color: Color) -> void:
	var corners: Array = []
	for n: int in [k, k + 1]:
		var along: Vector3 = (line[maxi(0, n - 1)] as Vector3) - (line[mini(line.size() - 1, n + 1)] as Vector3)
		var share := 1.0 - float(n) / (line.size() - 1)
		var side := along.cross(Vector3.UP).normalized() * Space.MOON_RADIUS * 0.85 * share
		corners.append([(line[n] as Vector3) + side + Vector3.DOWN * 0.3, (line[n] as Vector3) - side + Vector3.DOWN * 0.3, Color(color, 0.85 * share * share)])
	for part: Array in [[0, 0], [0, 1], [1, 0], [0, 1], [1, 1], [1, 0]]:
		_trail_mesh.surface_set_color(corners[part[0]][2])
		_trail_mesh.surface_add_vertex(corners[part[0]][part[1]])


## Ring unter dem eigenen Mond; ready 0..1 = Nachladen.
func show_reload(at: Vector3, ready: float, shown: bool) -> void:
	_reload_ring.visible = shown
	_reload_ring.position = at + Vector3.DOWN * 0.72
	_reload_mat.set_shader_parameter(&"ready", ready)


## Quadrat mit halber Kante half; lying = liegt in der XZ-Ebene.
static func _quad(parent: Node3D, half: float, pos: Vector3, material: Material, lying: bool) -> MeshInstance3D:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE * half * 2.0
	mesh.orientation = PlaneMesh.FACE_Y if lying else PlaneMesh.FACE_Z
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


## Flache Scheibe oder Ring (inner > 0).
static func _disc(parent: Node3D, inner: float, outer: float, y: float, material: Material) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for i in 96:
		var a := TAU * i / 96.0
		var b := TAU * (i + 1) / 96.0
		var p := [Vector3(cos(a), 0, sin(a)), Vector3(cos(b), 0, sin(b))]
		for corner: Vector3 in [p[0] * inner, p[0] * outer, p[1] * outer, p[0] * inner, p[1] * outer, p[1] * inner]:
			tool.add_vertex(corner)
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = material
	node.position.y = y
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)


static func _body(color: Color, kind: int, night: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = BodyShader
	mat.set_shader_parameter(&"color", color)
	mat.set_shader_parameter(&"kind", kind)
	mat.set_shader_parameter(&"night", night)
	return mat


func _asteroids(world: Node3D) -> void:
	_belt = Node3D.new()
	world.add_child(_belt)
	var poly := LowPoly.new(2812)
	var rng := poly.rng
	for i in 150:
		var a := rng.randf() * TAU
		var r := Space.ARENA_RADIUS + rng.randf_range(4.0, 24.0)
		var size := rng.randf_range(0.2, 0.75) * (1.6 if i % 12 == 0 else 1.0)
		poly.rock(Vector3(size, size * 0.75, size * rng.randf_range(0.7, 1.2)), Vector3(cos(a) * r, rng.randf_range(-9.0, -4.0), sin(a) * r),
				[Color(0.46, 0.4, 0.52), Color(0.58, 0.48, 0.46), Color(0.36, 0.36, 0.5)][i % 3], 0.35, 6)
	poly.commit(_belt, false)


## Radförmige Raumstation oben rechts.
func _build_station(world: Node3D) -> Node3D:
	var root := Node3D.new()
	var poly := LowPoly.new(5)
	var white := Color(0.8, 0.82, 0.92)
	for i in 16:
		var a := TAU * i / 16.0
		var at := Vector3(cos(a), 0, sin(a)) * 3.6
		poly.block(Vector3(0.95, 0.8, 1.5), at, white if i % 2 else white.darkened(0.15), Vector3(0, -a, 0))
		poly.block(Vector3(0.5, 0.1, 0.8), at + Vector3.UP * 0.42, Color(1.0, 0.8, 0.4) if i % 2 else Color(0.4, 0.85, 1.0), Vector3(0, -a, 0), true)
	for i in 4:
		var a := TAU * i / 4.0
		poly.block(Vector3(3.2, 0.3, 0.35), Vector3(cos(a), 0, sin(a)) * 1.9, white.darkened(0.3), Vector3(0, -a, 0))
	poly.cone(0.9, 0.9, 1.0, Vector3(0, -0.5, 0), white, 10)
	poly.cone(0.75, 0.2, 0.6, Vector3(0, 0.5, 0), Color(0.95, 0.45, 0.35), 10)
	poly.block(Vector3(0.06, 1.4, 0.06), Vector3(0, 1.6, 0), white)
	poly.block(Vector3.ONE * 0.2, Vector3(0, 2.3, 0), Color(1, 0.3, 0.3), Vector3.ZERO, true)
	poly.commit(root, false)
	world.add_child(root)
	root.position = Vector3(Space.ARENA_RADIUS + 12.0, -3.0, -11.0)
	return root


## Untertasse mit einem Zuschauer unter der Glaskuppel.
func _saucer(color: Color) -> Node3D:
	var root := Node3D.new()
	var poly := LowPoly.new(6)
	poly.cone(0.6, 1.7, 0.35, Vector3(0, -0.35, 0), color.darkened(0.35), 14)
	poly.cone(1.7, 0.95, 0.4, Vector3.ZERO, color.darkened(0.08), 14)
	for i in 8:
		var a := TAU * i / 8.0
		poly.block(Vector3.ONE * 0.2, Vector3(cos(a) * 1.52, 0.12, sin(a) * 1.52), Color(1.0, 0.9, 0.5) if i % 2 else Color(1, 1, 1), Vector3(0, -a, 0), true)
	var skin := color.lightened(0.35)
	for i in 3: # drei Köpfe schauen in alle Richtungen, so sieht man immer ein Gesicht
		var a := TAU * i / 3.0
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x)
		poly.rock(Vector3(0.27, 0.36, 0.27), out * 0.4 + Vector3.UP * 0.75, skin, 0.0, 8)
		for s: float in [-0.12, 0.12]:
			poly.rock(Vector3(0.09, 0.12, 0.09), out * 0.62 + side * s + Vector3.UP * 0.84, Color(0.05, 0.03, 0.1), 0.0, 6)
		poly.block(Vector3(0.04, 0.3, 0.04), out * 0.4 + Vector3.UP * 1.2, skin.darkened(0.2))
		poly.rock(Vector3.ONE * 0.08, out * 0.4 + Vector3.UP * 1.38, Color(1.0, 0.85, 0.3), 0.0, 6)
	poly.commit(root, false)
	var dome := sphere(root, 0.98, Vector3(0, 0.32, 0), _transparent(Color(0.75, 0.92, 1.0, 0.16)), 16)
	dome.scale.y = 1.25
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


static func _transparent(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	return mat


## Mond in Spielerfarbe mit Kratern; auch auf der Nachtseite hell genug, um die Farbe zu erkennen.
static func moon(parent: Node3D, color: Color, seed_value: int) -> MeshInstance3D:
	var node := sphere(parent, Space.MOON_RADIUS, Vector3.ZERO, _body(color, 3, 0.62), 24)
	node.rotation = Vector3(seed_value * 0.7, seed_value * 1.3, 0.0) # jeder zeigt andere Krater
	return node
