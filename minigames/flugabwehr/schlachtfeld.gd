extends Node3D
## Boden des Flakgeländes: aufgewühlte Erde mit echten Kratern (auch zum Hineinlaufen), Gras, Wracks, Trümmerteile,
## Stacheldraht und Gefallene (ohne Blut, teils zugedeckt). Alles hält Abstand zu Geschützen und Laufwegen.
## Feste Saat: überall gleich. Fahrzeuge sind eigene Entwürfe ohne Hoheitszeichen.

const Rules := preload("rules.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const GrassShader := preload("gras.gdshader")
const FireShader := preload("brand.gdshader")

## Halbe Größe des geformten Bodens; außerhalb liegt die flache Ebene aus berlin.gd
const HALF := Vector2(54.0, 72.0)
const EARTH := Color(0.2, 0.18, 0.15)
const RUST := Color(0.25, 0.15, 0.1)
const BURNT := Color(0.085, 0.078, 0.075)
const PAINT: Array[Color] = [Color(0.24, 0.24, 0.17), Color(0.27, 0.25, 0.21), Color(0.18, 0.2, 0.17)]
const CLOTH: Array[Color] = [Color(0.25, 0.27, 0.24), Color(0.3, 0.27, 0.2), Color(0.23, 0.23, 0.26)]

var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _rules: Rules
var _craters: Array = [] # [Mitte, Radius, Tiefe]
var _wrecks: Array = [] # [Ort, Drehung]
var _bodies: Array[Vector3] = [] # Gefallene, für die Prüfbilder
var _taken: Array = [] # [Ort, Radius] belegter Flächen


func build(rules: Rules) -> void:
	_rules = rules
	_rng.seed = 4711
	_noise.seed = 9
	_noise.frequency = 0.045
	_plan()
	_ground()
	_wreckage()
	_fallen()
	_grass()
	_litter()
	_wire()


# --- Planung -----------------------------------------------------------------------------------

## Abstand zum nächsten Bereich, der frei bleiben muss (Gruppen mit ihren Laufwegen, Rand); negativ = darin
func _clearance(p: Vector3) -> float:
	var free := 1000.0
	for team in _rules.team_count:
		var members := _rules.stations.filter(func(st: Dictionary) -> bool: return st["team"] == team).size()
		free = minf(free, p.distance_to(_rules.group_center(team)) - Rules.group_radius(members) - 3.6)
	return free


## Freier Platz mit Radius r auf dem Gelände (inside) oder im Streifen darum herum; INF, wenn keiner zu finden ist
func _spot(r: float, inside: bool) -> Vector3:
	for attempt in 80:
		var p := Vector3.ZERO
		if inside:
			p = Vector3(_rng.randf_range(-1, 1) * (Rules.GROUND.x - r - 1.5), 0, _rng.randf_range(-1, 1) * (Rules.GROUND.y - r - 1.5))
		else:
			p = Vector3(_rng.randf_range(-112, 52), 0, _rng.randf_range(-70, 90))
			if absf(p.x) < Rules.GROUND.x + r + 1.0 and absf(p.z) < Rules.GROUND.y + r + 1.0:
				continue
		if _clearance(p) < r or _near_light(p, r + 4.5):
			continue
		if _taken.any(func(t: Array) -> bool: return p.distance_to(t[0]) < r + t[1]):
			continue
		_taken.append([p, r])
		return p
	return Vector3.INF


static func _near_light(p: Vector3, away: float) -> bool:
	for light in Rules.LIGHTS:
		if p.distance_to(light) < away:
			return true
	return false


func _plan() -> void:
	# Wracks zuerst, sie brauchen den meisten Platz
	for i in 13:
		var at := _spot(4.6, i < 5)
		if at != Vector3.INF:
			_wrecks.append([at, _rng.randf() * TAU])
	for i in 46:
		var r := _rng.randf_range(2.6, 4.4) if i < 12 else _rng.randf_range(1.0, 2.4)
		var at := _spot(r + 0.3, true)
		if at != Vector3.INF:
			_craters.append([at, r, r * _rng.randf_range(0.24, 0.32)])


## Bodenhöhe: sanfte Wellen, Krater mit aufgeworfenem Rand; an Geschützen und am Rand flach
func height(x: float, z: float) -> float:
	if absf(x) >= HALF.x or absf(z) >= HALF.y:
		return 0.0
	var p := Vector3(x, 0, z)
	var edge := clampf(minf(HALF.x - absf(x), HALF.y - absf(z)) / 5.0, 0.0, 1.0)
	var h := _noise.get_noise_2d(x * 3.0, z * 3.0) * 0.16 * clampf(_clearance(p) / 4.0, 0.0, 1.0) * edge
	for c: Array in _craters:
		var d: float = p.distance_to(c[0]) / c[1]
		if d < 1.0:
			h += -c[2] * (1.0 - d * d) + 0.2 * c[2] * d * d
		elif d < 1.5:
			h += 0.2 * c[2] * (1.5 - d) * 2.0
	return h


func _on_ground(p: Vector3) -> Vector3:
	return Vector3(p.x, height(p.x, p.z), p.z)


# --- Boden ----------------------------------------------------------------------------------------

func _ground() -> void:
	var nx := int(HALF.x * 2.0)
	var nz := int(HALF.y * 2.0)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in nz + 1:
		for i in nx + 1:
			var p := Vector3(i - HALF.x, 0, k - HALF.y)
			tool.set_color(_soil(p).srgb_to_linear()) # der Shader rechnet linear
			tool.add_vertex(_on_ground(p))
	for k in nz:
		for i in nx:
			var a := k * (nx + 1) + i
			for corner: int in [a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1]:
				tool.add_index(corner)
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = SurfaceMaterial.make(Color.WHITE, SurfaceMaterial.Kind.DIRT, -10000.0, true)
	add_child(node)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var faces: ConcavePolygonShape3D = node.mesh.create_trimesh_shape()
	faces.backface_collision = true
	shape.shape = faces
	body.add_child(shape)
	add_child(body)
	# Pfützen in den tieferen Kratern
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.05, 0.05, 0.055)
	water.roughness = 0.08
	water.metallic = 0.5
	for c: Array in _craters:
		if c[1] < 2.6:
			continue
		var disc := CylinderMesh.new()
		disc.top_radius = c[1] * 0.52
		disc.bottom_radius = disc.top_radius
		disc.height = 0.02
		disc.radial_segments = 18
		var pool := MeshInstance3D.new()
		pool.mesh = disc
		pool.material_override = water
		pool.position = c[0] + Vector3.UP * (-c[2] * 0.72)
		add_child(pool)


## Farbe der Erde: Matsch, Grasnarbe, Asche und Brandflecken
func _soil(p: Vector3) -> Color:
	var n := _noise.get_noise_2d(p.x, p.z)
	var fine := _noise.get_noise_2d(p.x * 6.0 + 40.0, p.z * 6.0)
	var color := EARTH.lerp(Color(0.27, 0.22, 0.16), clampf(0.4 + fine, 0.0, 1.0))
	color = color.lerp(Color(0.17, 0.2, 0.1), clampf(n * 4.0 + 0.3, 0.0, 0.9))
	color = color.lerp(Color(0.3, 0.29, 0.28), clampf(-n * 3.0 - 0.35, 0.0, 0.6)) # Schuttstaub
	for c: Array in _craters:
		var d: float = p.distance_to(c[0]) / c[1]
		if d < 2.1:
			color = color.lerp(Color(0.09, 0.08, 0.07), clampf(1.25 - d * 0.6, 0.0, 0.85) * (0.7 + 0.3 * absf(fine)))
	for w: Array in _wrecks:
		var d := p.distance_to(w[0])
		if d < 6.5:
			color = color.lerp(BURNT, clampf(1.3 - d / 5.5, 0.0, 0.85))
	var edge := clampf(minf(HALF.x - absf(p.x), HALF.y - absf(p.z)) / 4.0, 0.0, 1.0)
	# Heller als die Ebene ringsum, sonst versinken Krater und Teile in der Nacht
	return EARTH.lerp(color * 1.55, edge)


# --- Wracks -----------------------------------------------------------------------------------------

func _wreckage() -> void:
	for i in _wrecks.size():
		var node := Node3D.new()
		node.position = _on_ground(_wrecks[i][0])
		node.rotation = Vector3(_rng.randf_range(-0.07, 0.07), _wrecks[i][1], _rng.randf_range(-0.09, 0.09))
		add_child(node)
		var poly := LowPoly.new(200 + i)
		var size := Vector3(3.0, 2.4, 6.0)
		match [0, 1, 0, 2, 3, 0, 1, 0, 4, 0, 2, 0, 1][i]:
			0: _tank(poly, PAINT[i % 3], i % 3)
			1: _truck(poly, PAINT[(i + 1) % 3])
			2:
				_gun(poly, PAINT[i % 3])
				size = Vector3(2.4, 1.6, 4.4)
			3: _half_track(poly, PAINT[2])
			4:
				_aircraft(poly)
				size = Vector3(2.4, 2.4, 6.0)
		poly.commit(node)
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		shape.position.y = size.y / 2.0
		body.add_child(shape)
		node.add_child(body)
		if i % 4 == 0: # ein paar brennen noch
			_flame(node.position + Vector3(0, 1.3, 0), Vector2(2.0, 2.6), 0, i * 2.3)
			_flame(node.position + Vector3(0, 1.8, 0), Vector2(16.0, 30.0), 1, i * 1.7)


## Ausgebrannter Panzer. variant: 0 Turm verdreht, 1 Turm abgesprengt daneben, 2 Kette abgerissen, Rohr hängt
func _tank(poly: LowPoly, paint: Color, variant: int) -> void:
	var skin := paint.lerp(BURNT, 0.4)
	var dark := paint.lerp(BURNT, 0.75)
	poly.block(Vector3(1.9, 0.8, 5.4), Vector3(0, 0.85, 0), dark)
	poly.block(Vector3(3.0, 0.55, 5.0), Vector3(0, 1.45, 0.2), skin)
	poly.block(Vector3(2.9, 0.12, 1.7), Vector3(0, 1.35, -2.8), skin, Vector3(-0.75, 0, 0)) # Bugplatte
	poly.block(Vector3(2.7, 0.3, 1.4), Vector3(0, 1.8, 1.9), RUST) # Motordeck
	for k in 5:
		poly.block(Vector3(2.3, 0.06, 0.1), Vector3(0, 1.98, 1.4 + k * 0.25), BURNT)
	for sx: float in [-1.0, 1.0]:
		var x := sx * 1.28
		for k in 6: # Laufrollen
			poly.cone(0.42, 0.42, 0.34, Vector3(x - 0.17, 0.48, -2.0 + k * 0.8), RUST.lerp(BURNT, 0.3 * (k % 2)), 10, Vector3(0, 0, -PI / 2.0))
		for end: float in [-2.65, 2.65]:
			poly.cone(0.34, 0.34, 0.36, Vector3(x - 0.18, 0.8, end), RUST, 9, Vector3(0, 0, -PI / 2.0))
		var torn := variant == 2 and sx > 0.0
		for k in 17: # Kettenglieder unten und oben
			var z := -2.6 + k * 0.325
			poly.block(Vector3(0.52, 0.08, 0.27), Vector3(x, 0.05, z), BURNT.lerp(RUST, 0.3 * (k % 3)))
			if not torn:
				poly.block(Vector3(0.52, 0.08, 0.27), Vector3(x, 1.12, z), BURNT.lerp(RUST, 0.3 * (k % 3)))
		if torn: # Kette liegt ausgerollt daneben
			for k in 15:
				poly.block(Vector3(0.52, 0.08, 0.27), Vector3(x + 0.75 + sin(k * 0.5) * 0.18, 0.06, -2.6 + k * 0.42), RUST, Vector3(0, sin(k * 0.6) * 0.3, 0))
		poly.block(Vector3(0.66, 0.07, 4.6), Vector3(x, 1.24, 0.1), skin.darkened(0.15))
		poly.block(Vector3(0.4, 0.35, 0.8), Vector3(x, 1.45, 1.6 * sx), dark)
	var at := Transform3D(Basis(Vector3.UP, 0.7), Vector3(0, 1.75, -0.4))
	if variant == 1:
		at = Transform3D(Basis.from_euler(Vector3(0.25, 1.2, 2.7)), Vector3(3.1, 0.75, 1.2))
		poly.cone(0.95, 0.95, 0.06, Vector3(0, 1.74, -0.4), Color(0.03, 0.03, 0.03), 14)
	elif variant == 2:
		at = Transform3D(Basis.from_euler(Vector3(0.05, -0.4, 0.06)), Vector3(0, 1.75, -0.4))
	poly.box(Vector3(1.9, 0.75, 2.2), at * Transform3D(Basis(), Vector3(0, 0.38, 0.1)), skin)
	poly.box(Vector3(1.4, 0.65, 0.5), at * Transform3D(Basis(), Vector3(0, 0.38, -1.15)), dark)
	poly.box(Vector3(1.5, 0.45, 0.7), at * Transform3D(Basis(), Vector3(0, 0.45, 1.45)), skin.darkened(0.15))
	poly.box(Vector3(0.75, 0.25, 0.75), at * Transform3D(Basis(), Vector3(-0.4, 0.85, 0.4)), dark)
	poly.box(Vector3(0.7, 0.06, 0.7), at * Transform3D(Basis(Vector3.RIGHT, 1.2), Vector3(0.45, 1.05, 0.75)), dark) # offene Luke
	var droop := -0.16 if variant == 2 else 0.05
	var barrel := at * Transform3D(Basis(Vector3.RIGHT, droop), Vector3(0, 0.4, -1.3))
	poly.box(Vector3(0.24, 0.24, 1.6), barrel * Transform3D(Basis(), Vector3(0, 0, -0.8)), dark)
	poly.box(Vector3(0.17, 0.17, 1.7), barrel * Transform3D(Basis(), Vector3(0, 0, -2.4)), dark)
	poly.box(Vector3(0.28, 0.28, 0.4), barrel * Transform3D(Basis(), Vector3(0, 0, -3.3)), BURNT)
	for k in 3: # Einschüsse
		poly.rock(Vector3(0.16, 0.16, 0.05), Vector3(-0.8 + k * 0.7, 1.45, -2.32 + 0.02 * k), Color(0.02, 0.02, 0.02), 0.3, 6)


func _truck(poly: LowPoly, paint: Color) -> void:
	var skin := paint.lerp(BURNT, 0.45)
	poly.block(Vector3(0.9, 0.2, 5.8), Vector3(0, 0.7, 0), RUST)
	poly.block(Vector3(1.3, 0.8, 1.3), Vector3(0, 1.15, -2.3), skin)
	poly.block(Vector3(2.0, 0.6, 1.3), Vector3(0, 1.1, -1.0), skin)
	for sx: float in [-1.0, 1.0]: # Kabine ohne Scheiben
		for z: float in [-1.6, -0.4]:
			poly.block(Vector3(0.1, 0.9, 0.1), Vector3(sx * 0.95, 1.8, z), BURNT)
	poly.block(Vector3(2.05, 0.08, 1.4), Vector3(0, 2.25, -1.0), skin, Vector3(0.05, 0, 0.12))
	poly.block(Vector3(2.2, 0.12, 3.2), Vector3(0, 1.0, 1.4), Color(0.16, 0.12, 0.09))
	for sx: float in [-1.0, 1.0]:
		poly.block(Vector3(0.08, 0.5, 3.2), Vector3(sx * 1.1, 1.3, 1.4), skin, Vector3(0, 0, sx * 0.1))
		for k in 3: # Planenbügel
			poly.block(Vector3(0.06, 1.4, 0.06), Vector3(sx * 1.05, 2.0, 0.2 + k * 1.2), RUST, Vector3(0.15 * k, 0, 0))
	for k in 6:
		var x := -1.0 if k % 2 else 1.0
		var z: float = [-2.2, 1.1, 2.2][k / 2]
		if k == 3: # ein Rad liegt daneben
			poly.cone(0.46, 0.46, 0.26, Vector3(2.2, 0.03, 0.6), Color(0.06, 0.06, 0.06), 12)
			continue
		poly.cone(0.46, 0.46, 0.28, Vector3(x * 0.92 - 0.14, 0.46, z), Color(0.06, 0.06, 0.06), 12, Vector3(0, 0, -PI / 2.0))
		poly.cone(0.2, 0.2, 0.32, Vector3(x * 0.92 - 0.16, 0.46, z), RUST, 8, Vector3(0, 0, -PI / 2.0))


func _half_track(poly: LowPoly, paint: Color) -> void:
	var skin := paint.lerp(BURNT, 0.35)
	poly.block(Vector3(1.9, 0.5, 5.4), Vector3(0, 0.85, 0), skin.darkened(0.2))
	for sx: float in [-1.0, 1.0]:
		poly.block(Vector3(0.1, 0.9, 3.6), Vector3(sx * 0.95, 1.5, 0.9), skin, Vector3(0, 0, sx * 0.22))
		for k in 5:
			poly.cone(0.36, 0.36, 0.3, Vector3(sx * 1.0 - 0.15, 0.4, -0.4 + k * 0.7), RUST, 10, Vector3(0, 0, -PI / 2.0))
		for k in 13:
			poly.block(Vector3(0.38, 0.07, 0.25), Vector3(sx * 1.0, 0.04, -0.7 + k * 0.29), BURNT)
			poly.block(Vector3(0.38, 0.07, 0.25), Vector3(sx * 1.0, 0.8, -0.7 + k * 0.29), BURNT)
		poly.cone(0.42, 0.42, 0.24, Vector3(sx * 0.9 - 0.12, 0.42, -2.1), Color(0.06, 0.06, 0.06), 12, Vector3(0, 0, -PI / 2.0))
	poly.block(Vector3(1.5, 0.6, 1.6), Vector3(0, 1.3, -1.9), skin, Vector3(-0.12, 0, 0))
	poly.block(Vector3(1.7, 0.8, 0.08), Vector3(0, 1.75, -0.95), skin, Vector3(0.35, 0, 0))
	poly.block(Vector3(0.1, 0.1, 1.3), Vector3(0.1, 2.0, -1.2), BURNT, Vector3(0.3, 0.4, 0))


## Zerschossenes Feldgeschütz, ein Rad fehlt
func _gun(poly: LowPoly, paint: Color) -> void:
	var skin := paint.lerp(BURNT, 0.3)
	poly.block(Vector3(1.7, 1.1, 0.07), Vector3(0, 1.0, -0.5), skin, Vector3(-0.2, 0, 0.18))
	poly.block(Vector3(0.26, 0.26, 1.0), Vector3(0, 0.9, 0.1), skin, Vector3(0.12, 0.05, 0))
	poly.block(Vector3(0.14, 0.14, 2.4), Vector3(0.06, 1.05, -1.6), BURNT, Vector3(0.1, 0.05, 0))
	for sx: float in [-1.0, 1.0]:
		poly.block(Vector3(0.14, 0.14, 2.8), Vector3(sx * 0.55, 0.3, 1.6), skin.darkened(0.2), Vector3(0.14, sx * 0.22, 0))
	poly.cone(0.52, 0.52, 0.18, Vector3(-1.0, 0.52, 0), RUST, 12, Vector3(0, 0, -PI / 2.0))
	poly.cone(0.52, 0.52, 0.18, Vector3(1.5, 0.02, 0.9), RUST, 12)


## Heck eines abgestürzten Flugzeugs, steckt schräg im Boden
func _aircraft(poly: LowPoly) -> void:
	var skin := Color(0.2, 0.21, 0.22)
	var turn := Vector3(0.45, 0, 0.1)
	var at := Transform3D(Basis.from_euler(turn), Vector3(0, 0.9, 0))
	for k in 5:
		var w := 1.7 - k * 0.24
		poly.box(Vector3(w, w * 1.05, 1.25), at * Transform3D(Basis(), Vector3(0, 0, -2.2 + k * 1.2)), skin.lerp(BURNT, 0.6 - k * 0.12))
	poly.box(Vector3(0.12, 2.0, 1.2), at * Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3(0, 1.3, 2.9)), skin)
	poly.box(Vector3(4.2, 0.12, 1.1), at * Transform3D(Basis(Vector3.FORWARD, 0.12), Vector3(0.2, 0.3, 2.7)), skin.darkened(0.1))
	poly.block(Vector3(4.6, 0.14, 1.8), Vector3(3.6, 0.3, -1.2), skin.darkened(0.2), Vector3(0.05, 0.6, 0.1))
	for k in 6:
		poly.block(Vector3(_rng.randf_range(0.3, 1.0), 0.05, _rng.randf_range(0.3, 0.9)), Vector3(_rng.randf_range(-3, 3), 0.08, _rng.randf_range(-4, 1)),
				skin.darkened(0.25), Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf() * TAU, 0))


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


# --- Gefallene ------------------------------------------------------------------------------------------

## Reglose Figuren im Klotzstil, dazu mit Planen Zugedeckte. Kein Blut, keine Abzeichen.
func _fallen() -> void:
	var poly := LowPoly.new(300)
	for i in 24:
		var spot := _spot(1.3, i < 15)
		if spot == Vector3.INF:
			continue
		_bodies.append(spot)
		var at := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), _on_ground(spot))
		var cloth := CLOTH[i % 3]
		if i % 3 == 0:
			_covered(poly, at)
			continue
		var face_down := i % 2 == 0
		var skin := Color(0.5, 0.42, 0.36)
		poly.box(Vector3(0.6, 0.3, 0.72), at * Transform3D(Basis(), Vector3(0, 0.16, 0)), cloth)
		poly.box(Vector3(0.62, 0.32, 0.1), at * Transform3D(Basis(), Vector3(0, 0.16, 0.3)), cloth.darkened(0.5)) # Koppel
		poly.box(Vector3(0.36, 0.34, 0.36), at * Transform3D(Basis(Vector3.UP, 0.35), Vector3(0.05, 0.18, -0.56)), skin if not face_down else Color(0.16, 0.12, 0.09))
		for sx: float in [-1.0, 1.0]:
			var spread := _rng.randf_range(0.1, 0.9)
			var arm := at * Transform3D(Basis(Vector3.UP, sx * spread), Vector3(sx * 0.4, 0.1, -0.28))
			poly.box(Vector3(0.17, 0.17, 0.55), arm * Transform3D(Basis(), Vector3(0, 0, 0.26 if sx > 0.0 else -0.26)), cloth.darkened(0.1))
			poly.box(Vector3(0.13, 0.12, 0.14), arm * Transform3D(Basis(), Vector3(0, 0, 0.58 if sx > 0.0 else -0.58)), skin)
			var leg := at * Transform3D(Basis(Vector3.UP, sx * _rng.randf_range(0.02, 0.35)), Vector3(sx * 0.16, 0.12, 0.38))
			poly.box(Vector3(0.23, 0.22, 0.6), leg * Transform3D(Basis(), Vector3(0, 0, 0.3)), cloth.darkened(0.2))
			poly.box(Vector3(0.23, 0.24, 0.3), leg * Transform3D(Basis(), Vector3(0, 0.01, 0.72)), Color(0.07, 0.06, 0.055))
		_helmet(poly, at * Vector3(_rng.randf_range(-0.9, 0.9), 0.0, -1.1))
		if i % 2:
			_rifle(poly, at * Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(0.95, 0.05, 0.1)))
	poly.commit(self)


func _covered(poly: LowPoly, at: Transform3D) -> void:
	var tarp := Color(0.3, 0.29, 0.22)
	var ring: Array = [[-1.0, 0.1], [-0.65, 0.34], [-0.1, 0.36], [0.5, 0.26], [1.0, 0.28], [1.15, 0.05]]
	for k in ring.size() - 1:
		var z0: float = ring[k][0]
		var z1: float = ring[k + 1][0]
		var a: float = ring[k][1]
		var b: float = ring[k + 1][1]
		var shade := tarp.darkened(0.08 * (k % 2))
		for sx: float in [-1.0, 1.0]:
			var outer0 := at * Vector3(sx * 0.62, 0.02, z0)
			var outer1 := at * Vector3(sx * 0.62, 0.02, z1)
			var inner0 := at * Vector3(sx * 0.24, a, z0)
			var inner1 := at * Vector3(sx * 0.24, b, z1)
			if sx > 0.0:
				poly.quad(inner0, outer0, outer1, inner1, shade.darkened(0.12))
			else:
				poly.quad(outer0, inner0, inner1, outer1, shade.darkened(0.12))
		poly.quad(at * Vector3(-0.24, a, z0), at * Vector3(0.24, a, z0), at * Vector3(0.24, b, z1), at * Vector3(-0.24, b, z1), shade)
	for sx: float in [-1.0, 1.0]:
		poly.box(Vector3(0.2, 0.24, 0.2), at * Transform3D(Basis(), Vector3(sx * 0.13, 0.12, 1.25)), Color(0.07, 0.06, 0.055))


func _helmet(poly: LowPoly, at: Vector3) -> void:
	poly.cone(0.25, 0.2, 0.07, at, Color(0.2, 0.22, 0.19), 10)
	poly.cone(0.2, 0.09, 0.14, at + Vector3.UP * 0.07, Color(0.22, 0.24, 0.21), 10)


func _rifle(poly: LowPoly, at: Transform3D) -> void:
	poly.box(Vector3(0.06, 0.07, 0.85), at, Color(0.24, 0.15, 0.09))
	poly.box(Vector3(0.035, 0.035, 0.6), at * Transform3D(Basis(), Vector3(0, 0.02, -0.65)), Color(0.1, 0.1, 0.11))


# --- Gras ------------------------------------------------------------------------------------------------------

func _grass() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 7:
		var a := TAU * k / 7.0
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-sin(a), 0, cos(a)) * 0.035
		var foot := out * 0.07
		var tip := out * (0.16 + 0.05 * (k % 3)) + Vector3.UP * (0.34 + 0.09 * (k % 4))
		for v: Array in [[foot - side, 0.0], [tip, 1.0], [foot + side, 0.0]]:
			tool.set_color(Color(v[1], 0, 0))
			tool.set_normal(Vector3.UP)
			tool.add_vertex(v[0])
	var spots: Array[Transform3D] = []
	for i in 60000:
		var p := Vector3(_rng.randf_range(-112, 54), 0, _rng.randf_range(-72, 90))
		if _noise.get_noise_2d(p.x, p.z) < _rng.randf_range(-0.16, 0.12):
			continue
		var bare := false
		for c: Array in _craters:
			bare = bare or p.distance_to(c[0]) < c[1] * 1.15
		for w: Array in _wrecks:
			bare = bare or p.distance_to(w[0]) < 3.4
		for st: Dictionary in _rules.stations:
			bare = bare or p.distance_to(st["pos"]) < 3.0
		if bare or _near_light(p, 3.2):
			continue
		var s := _rng.randf_range(0.45, 1.05)
		spots.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.7, 1.4), s)), _on_ground(p)))
	var material := ShaderMaterial.new()
	material.shader = GrassShader
	_many(tool.commit(), spots, material, false)


# --- Kleinteile ------------------------------------------------------------------------------------------------

func _litter() -> void:
	var stuff: Array = []
	for k in 6:
		stuff.append([])
	for i in 5200:
		var p := Vector3(_rng.randf_range(-100, 53), 0, _rng.randf_range(-71, 86))
		if _clearance(p) < -3.0 and i % 3: # bei den Geschützen nur wenig
			continue
		var kind: int = [0, 0, 0, 1, 1, 2, 3, 4, 5, 0][i % 10]
		var tilt := Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf() * TAU, _rng.randf_range(-0.35, 0.35))
		var s := _rng.randf_range(0.7, 1.5)
		stuff[kind].append(Transform3D(Basis.from_euler(tilt if kind != 5 else Vector3(0, tilt.y, 0)).scaled(Vector3.ONE * s), _on_ground(p) + Vector3.UP * 0.05))
	# Hülsen rund um die Geschütze
	for st: Dictionary in _rules.stations:
		for k in 26:
			var a := _rng.randf() * TAU
			var p: Vector3 = st["pos"] + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(1.5, 4.4)
			stuff[4].append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), p + Vector3.UP * 0.03))
	for kind in 6:
		var poly := LowPoly.new(320 + kind)
		match kind:
			0: # Ziegel, einzeln und als Brocken
				poly.block(Vector3(0.25, 0.09, 0.12), Vector3.ZERO, Color(0.36, 0.2, 0.15))
				poly.block(Vector3(0.24, 0.1, 0.13), Vector3(0.22, 0.02, 0.15), Color(0.31, 0.18, 0.14), Vector3(0.2, 0.7, 0))
			1:
				poly.rock(Vector3(0.24, 0.15, 0.2), Vector3.ZERO, Color(0.36, 0.34, 0.31), 0.35, 6)
			2: # Bretter
				poly.block(Vector3(0.16, 0.04, 1.5), Vector3.ZERO, Color(0.24, 0.18, 0.12))
				poly.block(Vector3(0.14, 0.04, 0.9), Vector3(0.25, 0.03, 0.2), Color(0.17, 0.13, 0.1), Vector3(0, 0.8, 0))
			3: # verbogene Blechteile
				poly.block(Vector3(0.6, 0.03, 0.45), Vector3.ZERO, RUST, Vector3(0.15, 0, 0.2))
				poly.block(Vector3(0.35, 0.03, 0.45), Vector3(0.42, 0.1, 0), RUST.lerp(BURNT, 0.5), Vector3(0, 0, 0.7))
			4: # Hülsen
				poly.cone(0.03, 0.025, 0.2, Vector3.ZERO, Color(0.62, 0.46, 0.2), 6, Vector3(PI / 2.0, 0, 0))
				poly.cone(0.03, 0.025, 0.2, Vector3(0.12, 0, 0.09), Color(0.55, 0.4, 0.18), 6, Vector3(PI / 2.0, 0.9, 0))
			5: # Papier
				poly.block(Vector3(0.21, 0.006, 0.29), Vector3.ZERO, Color(0.55, 0.53, 0.47))
				poly.block(Vector3(0.21, 0.006, 0.29), Vector3(0.3, 0.004, 0.16), Color(0.48, 0.46, 0.4), Vector3(0, 0.6, 0))
		_many(_mesh_of(poly), _typed(stuff[kind]), LowPoly.material(), false)
	# Größere Einzelstücke: Kisten, Fässer, Räder, Helme
	var big := LowPoly.new(330)
	for i in 34:
		var spot := _spot(0.9, i % 3 != 0)
		if spot == Vector3.INF:
			continue
		var at := _on_ground(spot)
		var turn := _rng.randf() * TAU
		match i % 5:
			0:
				big.block(Vector3(0.95, 0.4, 0.5), at + Vector3.UP * 0.2, Color(0.25, 0.24, 0.16), Vector3(0, turn, 0))
				big.block(Vector3(0.95, 0.05, 0.5), at + Vector3(0.1, 0.5, 0.35), Color(0.22, 0.21, 0.14), Vector3(0.9, turn, 0))
			1: big.cone(0.3, 0.3, 0.9, at + Vector3.UP * 0.3, RUST, 12, Vector3(PI / 2.0, turn, 0))
			2: big.cone(0.46, 0.46, 0.24, at, Color(0.06, 0.06, 0.06), 12, Vector3(0.12, turn, 0))
			3: _helmet(big, at)
			4:
				big.block(Vector3(0.22, 0.22, 3.4), at + Vector3.UP * 0.2, RUST, Vector3(0.08, turn, 0))
				big.block(Vector3(0.5, 0.05, 3.4), at + Vector3.UP * 0.33, RUST.darkened(0.2), Vector3(0.08, turn, 0))
	big.commit(self)


## Stacheldraht zwischen Holzpfählen, entlang des Randes
func _wire() -> void:
	var poly := LowPoly.new(340)
	var wood := Color(0.2, 0.15, 0.1)
	var steel := Color(0.24, 0.2, 0.18)
	for line: Array in [[Vector3(-50, 0, -40), Vector3(-50, 0, 22)], [Vector3(-34, 0, 66.5), Vector3(24, 0, 66.5)], [Vector3(-40, 0, -66.5), Vector3(8, 0, -66.5)]]:
		var from: Vector3 = line[0]
		var to: Vector3 = line[1]
		var count := int(from.distance_to(to) / 3.6)
		var before := Vector3.INF
		for k in count + 1:
			var p := _on_ground(from.lerp(to, float(k) / count))
			var lean := Vector3(_rng.randf_range(-0.22, 0.22), _rng.randf(), _rng.randf_range(-0.22, 0.22))
			poly.block(Vector3(0.12, 1.4, 0.12), p + Vector3.UP * 0.6, wood, lean)
			if before != Vector3.INF and _rng.randf() < 0.85:
				for y: float in [0.45, 0.85, 1.15]:
					var middle := (before + p) / 2.0 + Vector3.UP * (y - 0.12)
					for part: Array in [[before + Vector3.UP * y, middle], [middle, p + Vector3.UP * y]]:
						var a: Vector3 = part[0]
						var b: Vector3 = part[1]
						poly.box(Vector3(0.025, 0.025, a.distance_to(b)), Transform3D(Basis.looking_at(b - a, Vector3.UP), (a + b) / 2.0), steel)
						poly.box(Vector3(0.16, 0.02, 0.02), Transform3D(Basis.from_euler(Vector3(0.4, k, 0.8)), (a + b) / 2.0), steel)
			before = p
	poly.commit(self, false)


# --- Kleinkram ---------------------------------------------------------------------------------------------------

func _mesh_of(poly: LowPoly) -> Mesh:
	var node := poly.commit(self)
	var mesh := node.mesh
	node.queue_free()
	return mesh


static func _typed(list: Array) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	result.assign(list)
	return result


## Viele gleiche Teile, in Kacheln aufgeteilt, damit die Grafikkarte nur die sichtbaren zeichnet
func _many(mesh: Mesh, spots: Array[Transform3D], material: Material, shadow: bool) -> void:
	var tiles := {}
	for t in spots:
		var key := Vector2i(floori(t.origin.x / 36.0), floori(t.origin.z / 36.0))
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
		node.visibility_range_end = 95.0
		if not shadow:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
