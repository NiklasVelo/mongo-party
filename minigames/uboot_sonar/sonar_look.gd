extends RefCounted
## U-Boot im Dunkeln: alles Sichtbare aus Code (Meeresgrund, Felsen mit Sonar-Echo, Bojen und Netz am Rand, U-Boote,
## Torpedos, Sonar-Wellen, Echos, Fische, Schwebeteilchen). Nur Optik, keine Spielregeln.
## Es bleibt dunkel: Was hier nicht leuchtet, sieht man nur im eigenen Scheinwerfer. Leuchten dürfen nur Dinge, die man
## vorher auch sah (Rand, Wellen, Echos, Torpedospitzen) oder die zum eigenen Boot gehören. Deko am Grund bleibt unter
## DECOR_TOP, damit sie niemand für ein Hindernis hält.
## Material-Features werden nur beim Bau gesetzt (AGENTS.md); später ändern sich nur Farben und Stärken.

const Rules := preload("res://minigames/uboot_sonar/sonar_rules.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Beam := preload("res://minigames/shared/light_cone.gdshader")
const EchoShader := preload("res://minigames/uboot_sonar/echo.gdshader")
const WaveShader := preload("res://minigames/uboot_sonar/welle.gdshader")
const GroundShader := preload("res://minigames/uboot_sonar/meeresgrund.gdshader")
const NetShader := preload("res://minigames/uboot_sonar/netz.gdshader")
const FishShader := preload("res://minigames/uboot_sonar/fische.gdshader")

const SAND := Color(0.27, 0.255, 0.21)
const ROCK := Color(0.2, 0.22, 0.24)
## Sonar-Grün: Echos und die eigene Welle leuchten
const SONAR := Color(0.35, 1.0, 0.75)
const STEEL := Color(0.42, 0.45, 0.5)
const BRASS := Color(0.85, 0.62, 0.28)
const CREAM := Color(0.93, 0.88, 0.76)
const LAMP := Color(1.0, 0.82, 0.45)
const FLOOR_Y := -3.2
const DECOR_TOP := -1.5
## Eigene Ebene: Dieses Licht trifft nur das eigene (oder beobachtete) Boot, verrät also nichts von der Umgebung.
const OWN_LAYER := 1 << 10
## Fels von unten nach oben: Höhe und Anteil am Radius. In Tauchtiefe (y = 0) knapp breiter als der feste Kern
## (Rules.ROCK_SOLID_SHARE), geprüft in tools/uboot_sonar_test.gd.
const ROCK_PROFILE := [[-3.5, 1.2], [-2.7, 1.03], [-1.8, 0.91], [-1.0, 0.81], [-0.3, 0.75], [0.4, 0.73], [1.2, 0.68], [2.0, 0.6],
	[2.8, 0.5], [3.5, 0.34], [4.0, 0.16]]
const ROCK_SIDES := 9
## Deko in Kacheln, damit nur gezeichnet wird, was nah genug fürs Licht ist
const CELL := 20.0


## Meeresgrund, Felsen und Becken-Rand. Ergebnis: { "rock_echoes": Array[ShaderMaterial] je Fels,
## "rock_overlays": Array[MeshInstance3D], "ground", "net": ShaderMaterial }
static func build_world(parent: Node3D, arena: float, rocks: Array, seed_value: int) -> Dictionary:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(arena * 2.0 + 80.0, arena * 2.0 + 80.0)
	ground.mesh = plane
	var sand := ShaderMaterial.new()
	sand.shader = GroundShader
	sand.set_shader_parameter(&"sand", SAND)
	sand.set_shader_parameter(&"tint", SONAR)
	sand.set_shader_parameter(&"scan_speed", Rules.PING_SPEED)
	sand.set_shader_parameter(&"scan_range", Rules.PING_RANGE)
	sand.set_shader_parameter(&"arena", arena)
	ground.material_override = sand
	ground.position.y = FLOOR_Y
	parent.add_child(ground)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 17
	var stone := SurfaceMaterial.make(Color.WHITE, SurfaceMaterial.Kind.STONE, -10000.0, true)
	var echoes: Array = []
	var overlays: Array = []
	for rock: Array in rocks:
		var body := Node3D.new()
		body.name = "Fels%d" % echoes.size()
		body.position = rock[0]
		parent.add_child(body)
		var part := _build_rock(body, float(rock[1]), rng, stone)
		# Echo-Hülle: liegt über dem Fels und leuchtet, wenn eine Welle ihn trifft
		var echo := echo_material(SONAR)
		var overlay := MeshInstance3D.new()
		overlay.mesh = part.mesh
		overlay.material_override = echo
		overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		overlay.scale = Vector3.ONE * 1.02
		overlay.visible = false
		body.add_child(overlay)
		echoes.append(echo)
		overlays.append(overlay)
	_build_decor(parent, arena, rocks, rng)
	_build_fish(parent, rocks, rng)
	return { "rock_echoes": echoes, "rock_overlays": overlays, "ground": sand, "net": _build_rim(parent, arena) }


## Schroffe Säule aus einem Stück, unten breit, mit Gesteinsschichten und Algen auf den Kanten. Nicht heller als ROCK,
## sonst sähe man Felsen im Scheinwerfer weiter als gedacht. SurfaceMaterial nimmt Eckfarben linear.
static func _build_rock(body: Node3D, radius: float, rng: RandomNumberGenerator, stone: Material) -> MeshInstance3D:
	var poly := LowPoly.new()
	var rings: Array = []
	var turn := rng.randf() * TAU
	for level: Array in ROCK_PROFILE:
		var ring := PackedVector3Array()
		turn += rng.randf_range(-0.12, 0.12)
		for k in ROCK_SIDES:
			var a := turn + TAU * k / ROCK_SIDES
			var reach := radius * float(level[1]) * rng.randf_range(0.965, 1.06)
			ring.append(Vector3(cos(a) * reach, float(level[0]) + rng.randf_range(-0.16, 0.16), sin(a) * reach))
		rings.append(ring)
	for i in rings.size() - 1:
		var tone := ROCK.darkened(0.12 + 0.2 * float(rng.randi() % 3) / 2.0) if i % 3 else ROCK.lerp(Color(0.26, 0.19, 0.17), 0.45)
		for k in ROCK_SIDES:
			var n := (k + 1) % ROCK_SIDES
			var shade := tone.darkened(rng.randf() * 0.16)
			if rng.randf() < 0.2:
				shade = shade.lerp(Color(0.08, 0.26, 0.21), 0.55) # Algen
			poly.tri(rings[i][k], rings[i][n], rings[i + 1][n], shade.srgb_to_linear())
			poly.tri(rings[i][k], rings[i + 1][n], rings[i + 1][k], shade.darkened(0.06).srgb_to_linear())
	var top := Vector3(0, 4.15, 0)
	for k in ROCK_SIDES:
		poly.tri(rings[-1][k], rings[-1][(k + 1) % ROCK_SIDES], top, Color(0.09, 0.26, 0.22).srgb_to_linear())
	return poly.commit(body, false, stone)


# --- Deko am Grund -------------------------------------------------------------------------------

static func _build_decor(parent: Node3D, arena: float, rocks: Array, rng: RandomNumberGenerator) -> void:
	var meshes := _decor_meshes(rng)
	var share: Array[float] = [26.0, 44.0, 60.0, 34.0, 70.0] # m² je Stück
	var cells := {} # [Kachel, Art] -> Array[Transform3D]
	var limit := arena + 6.0
	for kind in meshes.size():
		for i in int(PI * limit * limit / share[kind]):
			var angle := rng.randf() * TAU
			var pos := Vector3(sin(angle), 0, cos(angle)) * sqrt(rng.randf()) * limit
			var size := rng.randf_range(0.75, 1.15)
			var turn := rng.randf() * TAU
			if kind == 1 and i % 2 == 0 and not rocks.is_empty(): # Korallen gern am Fuß der Felsen
				var home: Array = rocks[rng.randi() % rocks.size()]
				pos = home[0] + Vector3(sin(angle), 0, cos(angle)) * float(home[1]) * 1.25
			elif rocks.any(func(rock: Array) -> bool: return pos.distance_to(rock[0]) < float(rock[1]) * 1.2):
				continue
			pos.y = FLOOR_Y
			var key := [Vector2i(floori(pos.x / CELL), floori(pos.z / CELL)), kind]
			if not cells.has(key):
				cells[key] = []
			cells[key].append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), pos))
	for key: Array in cells:
		var middle := Vector3((key[0].x + 0.5) * CELL, FLOOR_Y, (key[0].y + 0.5) * CELL)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = meshes[key[1]]
		multi.instance_count = cells[key].size()
		for i in multi.instance_count:
			var at: Transform3D = cells[key][i]
			at.origin -= middle
			multi.set_instance_transform(i, at)
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		node.position = middle
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 30.0
		parent.add_child(node)
	# Ein Wrack und ein Anker zum Entdecken
	var poly := LowPoly.new()
	var wood := Color(0.36, 0.24, 0.16)
	for item in 2:
		var angle := rng.randf() * TAU
		var at := Vector3.ZERO
		for attempt in 30:
			angle = rng.randf() * TAU
			at = Vector3(sin(angle), 0, cos(angle)) * rng.randf_range(0.2, 0.8) * arena
			if rocks.all(func(rock: Array) -> bool: return at.distance_to(rock[0]) > float(rock[1]) + 4.0):
				break
		at.y = FLOOR_Y
		var place := Transform3D(Basis(Vector3.UP, angle), at)
		if item == 0: # Spanten eines alten Kahns
			poly.box(Vector3(0.3, 0.25, 6.4), place * Transform3D(Basis.IDENTITY, Vector3(0, 0.12, 0)), wood)
			for k in 6:
				var z := -2.6 + k * 1.05
				for side: float in [-1.0, 1.0]:
					poly.box(Vector3(0.18, 1.35 - 0.1 * absf(k - 2.5), 0.2), place * Transform3D(Basis(Vector3.BACK, -side * 0.55), Vector3(side * 0.95, 0.7, z)), wood.darkened(0.12 * (k % 2)))
			for k in 3:
				poly.box(Vector3(0.1, 0.24, 3.4), place * Transform3D(Basis(Vector3.BACK, -0.55), Vector3(0.72 + k * 0.17, 0.35 + k * 0.27, -0.6 * k)), wood.lightened(0.06))
			poly.box(Vector3(0.75, 0.5, 0.5), place * Transform3D(Basis(Vector3.UP, 0.5), Vector3(-2.2, 0.25, 0.8)), Color(0.45, 0.26, 0.12)) # Schatztruhe
			poly.box(Vector3(0.79, 0.08, 0.54), place * Transform3D(Basis(Vector3.UP, 0.5), Vector3(-2.2, 0.42, 0.8)), BRASS)
		else:
			poly.box(Vector3(0.2, 2.2, 0.2), place * Transform3D(Basis(Vector3.BACK, 1.35), Vector3(0, 0.25, 0)), STEEL.darkened(0.3))
			poly.box(Vector3(0.18, 0.18, 1.3), place * Transform3D(Basis.IDENTITY, Vector3(-0.8, 0.45, 0)), STEEL.darkened(0.3))
			for side: float in [-1.0, 1.0]:
				poly.box(Vector3(0.18, 0.2, 0.9), place * Transform3D(Basis(Vector3.UP, side * 0.8), Vector3(0.85, 0.16, side * 0.36)), STEEL.darkened(0.38))
	poly.commit(parent, false)


## Seegras, Korallen, Geröll, Seestern mit Muschel, Fass: Fuß im Ursprung, höchstens 1,3 m hoch.
static func _decor_meshes(rng: RandomNumberGenerator) -> Array[Mesh]:
	var list: Array[Mesh] = []
	var holder := Node3D.new()
	var weed := LowPoly.new()
	for k in 6:
		var a := TAU * k / 6.0
		var at := Vector3(cos(a), 0, sin(a)) * 0.2
		weed.cone(0.07, 0.0, rng.randf_range(0.6, 1.25), at, Color(0.2, 0.52, 0.3).lightened(0.08 * (k % 3)), 3, Vector3(sin(a) * 0.3, a, -cos(a) * 0.3))
	list.append(weed.commit(holder, false).mesh)
	var coral := LowPoly.new()
	for k in 7:
		var a := TAU * k / 7.0
		var tint := Color(0.95, 0.42, 0.42) if k % 2 else Color(0.98, 0.62, 0.32)
		var lean := Vector3(sin(a) * 0.55, 0, -cos(a) * 0.55)
		coral.cone(0.08, 0.05, 0.6, Vector3(cos(a), 0, sin(a)) * 0.08, tint, 5, lean)
		coral.rock(Vector3(0.09, 0.09, 0.09), Vector3(cos(a) * 0.38, 0.55, sin(a) * 0.38), tint.lightened(0.25), 0.0, 5)
	list.append(coral.commit(holder, false).mesh)
	var rubble := LowPoly.new()
	for k in 3:
		rubble.rock(Vector3(0.42, 0.26, 0.36) * (1.0 - 0.25 * k), Vector3(k * 0.42 - 0.35, 0.1, (k % 2) * 0.4), ROCK.lightened(0.12).darkened(0.1 * k), 0.2, 6)
	list.append(rubble.commit(holder, false).mesh)
	var small := LowPoly.new()
	for k in 5:
		var a := TAU * k / 5.0
		small.cone(0.09, 0.0, 0.3, Vector3(0, 0.05, 0), Color(0.98, 0.55, 0.25), 4, Vector3(sin(a) * PI / 2.0, 0, -cos(a) * PI / 2.0))
	for k in 5:
		small.block(Vector3(0.05, 0.05, 0.26), Vector3(0.75 + (k - 2) * 0.05, 0.05, 0.3), CREAM.darkened(0.08 * (k % 2)), Vector3(0.25, (k - 2) * 0.28, 0))
	list.append(small.commit(holder, false).mesh)
	var barrel := LowPoly.new()
	barrel.cone(0.27, 0.3, 0.4, Vector3(-0.4, 0.27, 0), Color(0.5, 0.33, 0.2), 9, Vector3(0, 0, -PI / 2.0))
	barrel.cone(0.3, 0.27, 0.4, Vector3(0, 0.27, 0), Color(0.46, 0.3, 0.18), 9, Vector3(0, 0, -PI / 2.0))
	for x: float in [-0.3, 0.22]:
		barrel.cone(0.31, 0.31, 0.07, Vector3(x, 0.27, 0), STEEL, 9, Vector3(0, 0, -PI / 2.0))
	list.append(barrel.commit(holder, false).mesh)
	holder.free()
	return list


## Kleine Schwärme, die dicht über dem Grund um die Felsen ziehen.
static func _build_fish(parent: Node3D, rocks: Array, rng: RandomNumberGenerator) -> void:
	var poly := LowPoly.new()
	poly.rock(Vector3(0.09, 0.17, 0.34), Vector3.ZERO, Color.WHITE, 0.0, 6)
	poly.tri(Vector3(0, 0, 0.26), Vector3(0, 0.2, 0.52), Vector3(0, -0.2, 0.52), Color(0.85, 0.85, 0.85))
	poly.tri(Vector3(0, 0, 0.26), Vector3(0, -0.2, 0.52), Vector3(0, 0.2, 0.52), Color(0.85, 0.85, 0.85))
	var holder := Node3D.new()
	var mesh := poly.commit(holder, false).mesh
	holder.free()
	var tones: Array[Color] = [Color(1.0, 0.6, 0.2), Color(0.35, 0.75, 1.0), Color(1.0, 0.85, 0.35)]
	for i in range(0, rocks.size(), 3):
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		multi.use_custom_data = true
		multi.mesh = mesh
		multi.instance_count = 9
		var start := rng.randf()
		for k in 9:
			multi.set_instance_transform(k, Transform3D(Basis.IDENTITY, Vector3(0, FLOOR_Y + rng.randf_range(0.6, 1.4), 0)))
			multi.set_instance_color(k, tones[(i / 3) % tones.size()])
			multi.set_instance_custom_data(k, Color(float(rocks[i][1]) * 1.1 + rng.randf_range(1.0, 2.2), start + rng.randf() * 0.16, 1.6, rng.randf_range(0.7, 1.1)))
		var material := ShaderMaterial.new()
		material.shader = FishShader
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		node.material_override = material
		node.position = rocks[i][0]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin = float(rocks[i][1]) + 3.0 # der Shader schwimmt mit ihnen im Kreis
		node.visibility_range_end = 30.0
		parent.add_child(node)


## Rand des Beckens: rot glimmendes Seil mit Bojen, darunter ein Netz, das man nur aus der Nähe sieht.
static func _build_rim(parent: Node3D, arena: float) -> ShaderMaterial:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = arena - 0.12
	torus.outer_radius = arena + 0.12
	torus.rings = 96
	torus.ring_segments = 4
	ring.mesh = torus
	ring.material_override = _glow_material(Color(1.3, 0.25, 0.2, 0.55))
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ring)
	var poly := LowPoly.new()
	var lamps := int(arena / 3.0)
	for i in lamps:
		var angle := TAU * i / lamps
		var at := Vector3(sin(angle) * arena, 0, cos(angle) * arena)
		var red := Color(0.85, 0.16, 0.12)
		poly.cone(0.3, 0.52, 0.4, at + Vector3(0, -0.75, 0), red, 10)
		poly.cone(0.52, 0.52, 0.18, at + Vector3(0, -0.35, 0), CREAM, 10)
		poly.cone(0.52, 0.26, 0.3, at + Vector3(0, -0.17, 0), red, 10)
		for k in 7: # Kette zum Grund
			poly.block(Vector3(0.05, 0.3, 0.16), at + Vector3(0, -0.95 - k * 0.33, 0), STEEL.darkened(0.2), Vector3(0, k * PI / 2.0, 0))
		poly.block(Vector3(0.8, 0.4, 0.8), at + Vector3(0, FLOOR_Y + 0.2, 0), STEEL.darkened(0.35), Vector3(0, angle, 0))
	poly.commit(parent, false)
	var bulbs := MeshInstance3D.new() # die Lichter getrennt: gleiche Farbe und Größe wie eh und je
	var glow := SurfaceTool.new()
	var ball := SphereMesh.new()
	ball.radius = 0.25
	ball.height = 0.5
	ball.radial_segments = 8
	ball.rings = 4
	for i in lamps:
		var angle := TAU * i / lamps
		glow.append_from(ball, 0, Transform3D(Basis.IDENTITY, Vector3(sin(angle) * arena, 0.4, cos(angle) * arena)))
	bulbs.mesh = glow.commit()
	bulbs.material_override = _glow_material(Color(2.2, 0.4, 0.3, 1.0))
	bulbs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(bulbs)
	var wall := CylinderMesh.new()
	wall.top_radius = arena
	wall.bottom_radius = arena
	wall.height = -FLOOR_Y
	wall.radial_segments = 96
	wall.rings = 1
	wall.cap_top = false
	wall.cap_bottom = false
	var net := ShaderMaterial.new()
	net.shader = NetShader
	net.set_shader_parameter(&"around", roundf(TAU * arena))
	var node := MeshInstance3D.new()
	node.mesh = wall
	node.material_override = net
	node.position.y = FLOOR_Y / 2.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return net


## Unbeleuchtetes, durchscheinendes Material (eine Variante, die shader_warmup schon kennt).
static func _glow_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	return mat


static func echo_material(color: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = EchoShader
	mat.set_shader_parameter(&"tint", color)
	mat.set_shader_parameter(&"power", 0.0)
	return mat


# --- U-Boot ---------------------------------------------------------------------------

## Kleines U-Boot in Spielerfarbe mit Glaskuppel (darin sitzt die Spielfigur), Turm, Schraube. Der Rumpf bleibt in der
## Kapsel aus den Regeln (HALF_LENGTH, HULL_RADIUS).
## Ergebnis: { "root", "body", "seat" (Node3D für die Figur), "screw", "dome", "lights", "windows" (Node3D),
## "flash" (ShaderMaterial) }
static func build_sub(color: Color) -> Dictionary:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var lacquer := StandardMaterial3D.new()
	lacquer.vertex_color_use_as_albedo = true
	lacquer.vertex_color_is_srgb = true
	lacquer.roughness = 0.35
	lacquer.metallic_specular = 0.6
	var poly := LowPoly.new()
	_build_hull(poly, color)
	# Turm mit Reling, Leiter und Sehrohr
	var tower := Vector3(0, 0.95, 0.75)
	poly.block(Vector3(0.6, 0.66, 1.1), tower, color.darkened(0.06))
	poly.block(Vector3(0.5, 0.68, 1.22), tower, color.darkened(0.06))
	poly.block(Vector3(0.68, 0.08, 1.26), tower + Vector3(0, 0.34, 0), BRASS)
	poly.block(Vector3(0.62, 0.14, 1.24), tower + Vector3(0, 0.06, 0), CREAM)
	for k in 3:
		poly.block(Vector3(0.24, 0.03, 0.05), tower + Vector3(0, -0.12 + k * 0.17, 0.64), STEEL)
	poly.cone(0.055, 0.055, 0.7, Vector3(0, 1.3, 0.95), STEEL, 8)
	poly.block(Vector3(0.12, 0.12, 0.26), Vector3(0, 1.97, 0.88), STEEL.lightened(0.1))
	poly.block(Vector3(0.02, 0.5, 0.02), Vector3(0, 1.55, 1.25), STEEL) # Wimpel
	poly.tri(Vector3(0, 1.8, 1.26), Vector3(0, 1.58, 1.26), Vector3(0, 1.69, 1.7), color.lightened(0.3))
	poly.tri(Vector3(0, 1.8, 1.26), Vector3(0, 1.69, 1.7), Vector3(0, 1.58, 1.26), color.lightened(0.3))
	# Messingring um die Kuppel
	for k in 14:
		var a := TAU * k / 14.0
		poly.block(Vector3(0.1, 0.12, 0.3), Vector3(cos(a) * 0.6, 0.84, -0.55 + sin(a) * 0.6), BRASS.darkened(0.1 * (k % 2)), Vector3(0, -a, 0))
	# Flossen und Ruder hinten, Schutzring um die Schraube
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.78, 0.07, 0.42), Vector3(side * 0.64, 0, 2.05), color.darkened(0.2), Vector3(0, -side * 0.25, 0))
		poly.block(Vector3(0.12, 0.1, 0.46), Vector3(side * 1.0, 0, 2.12), BRASS)
	for y: float in [-0.6, 0.6]:
		poly.block(Vector3(0.07, 0.5, 0.42), Vector3(0, y, 2.08), color.darkened(0.2))
	for k in 12:
		var a := TAU * k / 12.0
		poly.block(Vector3(0.05, 0.24, 0.22), Vector3(cos(a) * 0.42, sin(a) * 0.42, 2.5), BRASS, Vector3(0, 0, a))
	poly.commit(body, false, lacquer)
	# Glaskuppel vorn oben, die Figur sitzt darin
	var dome := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.62
	sphere.height = 1.24
	sphere.radial_segments = 16
	sphere.rings = 8
	dome.mesh = sphere
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.6, 0.85, 1.0, 0.2)
	glass.roughness = 0.1
	glass.metallic_specular = 0.9
	dome.material_override = glass
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome.position = Vector3(0, 0.75, -0.55)
	body.add_child(dome)
	var seat := Node3D.new()
	seat.position = Vector3(0, 0.2, -0.55)
	body.add_child(seat)
	var screw := Node3D.new()
	screw.position = Vector3(0, 0, Rules.HALF_LENGTH + Rules.HULL_RADIUS + 0.1)
	body.add_child(screw)
	var blades := LowPoly.new()
	for k in 4:
		var a := k * TAU / 4.0
		blades.block(Vector3(0.16, 0.34, 0.04), Vector3(-sin(a), cos(a), 0) * 0.2, BRASS.lightened(0.1), Vector3(0.0, 0.5, a))
	blades.cone(0.09, 0.03, 0.18, Vector3.ZERO, BRASS, 7, Vector3(PI / 2.0, 0, 0))
	blades.commit(screw, false, lacquer)
	# Echo-Blitz: leuchtende Hülle, wenn das Boot sich verrät (Ping, Abschuss)
	var flash := echo_material(color.lightened(0.35))
	var shell := MeshInstance3D.new()
	var big := CapsuleMesh.new()
	big.radius = Rules.HULL_RADIUS * 1.25
	big.height = Rules.HALF_LENGTH * 2.0 + Rules.HULL_RADIUS * 2.0 + 0.5
	big.radial_segments = 16
	big.rings = 5
	shell.name = "Echo"
	shell.mesh = big
	shell.material_override = flash
	shell.rotation.x = PI / 2.0
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(shell)
	# Leuchtende Bullaugen und Lampen: nur an, wenn man das Boot ohnehin klar sieht (uboot_sonar.gd)
	var windows := Node3D.new()
	body.add_child(windows)
	var glow := LowPoly.new()
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.7, 0.05, 0.8]:
			glow.block(Vector3(0.05, 0.17, 0.17), Vector3(side * 0.93, 0.26, z), LAMP, Vector3(0, 0, side * 0.28), true)
		glow.block(Vector3(0.05, 0.2, 0.2), tower + Vector3(side * 0.3, 0.16, -0.3), LAMP, Vector3.ZERO, true)
		glow.block(Vector3(0.2, 0.2, 0.05), Vector3(side * 0.34, 0.12, -2.41), Color(0.8, 0.98, 1.0), Vector3.ZERO, true)
	glow.block(Vector3(0.1, 0.1, 0.1), Vector3(0, 0.88, 1.98), Color(1.0, 0.25, 0.2), Vector3.ZERO, true)
	glow.commit(windows, false)
	return { "root": root, "body": body, "seat": seat, "screw": screw, "dome": dome, "windows": windows,
			"lights": _build_lights(body), "flash": flash }


## Rumpf aus Ringen entlang der Längsachse: oben Spielerfarbe, Bauch hell, dazwischen ein Zierstreifen.
static func _build_hull(poly: LowPoly, color: Color) -> void:
	const SIDES := 16
	var profile: Array = []
	for k in 6: # Bug: Viertelkreis der Kapsel
		var a := PI / 2.0 * k / 5.0
		profile.append(Vector2(-Rules.HALF_LENGTH - cos(a) * Rules.HULL_RADIUS, sin(a) * Rules.HULL_RADIUS))
	profile.append_array([Vector2(-0.5, 0.95), Vector2(0.6, 0.95), Vector2(1.4, 0.9), Vector2(1.95, 0.68), Vector2(2.3, 0.42), Vector2(2.44, 0.12)])
	for i in profile.size() - 1:
		for k in SIDES:
			var a := TAU * (k + 0.5) / SIDES
			var b := TAU * (k + 1.5) / SIDES
			var up := sin((a + b) / 2.0)
			var tone := color if up > -0.1 else CREAM.darkened(0.12)
			if up > -0.3 and up <= -0.1:
				tone = BRASS
			if i in [5, 7] and up > -0.1: # dunklere Platten
				tone = color.darkened(0.12)
			var p := func(at: Vector2, angle: float) -> Vector3: return Vector3(cos(angle) * at.y, sin(angle) * at.y, at.x)
			poly.quad(p.call(profile[i], b), p.call(profile[i], a), p.call(profile[i + 1], a), p.call(profile[i + 1], b), tone.darkened(0.04 * (k % 2)))
	for z: float in [-1.2, 1.2]: # Bänder mit Nieten
		for k in SIDES:
			var a := TAU * k / SIDES
			var r := 0.95 if z < 0.0 else 0.92
			poly.block(Vector3(0.07, 0.4, 0.13), Vector3(cos(a) * r, sin(a) * r, z), BRASS.darkened(0.1 * (k % 2)), Vector3(0, 0, a))
	for side: float in [-1.0, 1.0]: # Rahmen der Bullaugen und Bugaugen
		for z: float in [-0.7, 0.05, 0.8]:
			poly.block(Vector3(0.05, 0.3, 0.3), Vector3(side * 0.91, 0.26, z), BRASS, Vector3(0, 0, side * 0.28))
		poly.block(Vector3(0.3, 0.3, 0.22), Vector3(side * 0.34, 0.12, -2.29), BRASS)


## Scheinwerfer und schwaches Licht rundum: nur am eigenen (bzw. beobachteten) Boot an. Reichweite und Stärke bestimmen,
## was man sieht, also nicht ändern. Dazu ein Licht, das nur das eigene Boot trifft, und der sichtbare Lichtkegel.
static func _build_lights(body: Node3D) -> Node3D:
	var lights := Node3D.new()
	lights.visible = false
	body.add_child(lights)
	var spot := SpotLight3D.new()
	spot.light_color = Color(0.75, 0.95, 1.0)
	spot.light_energy = 6.0
	spot.spot_range = 16.0
	spot.spot_angle = 32.0
	spot.position = Vector3(0, 0.3, -2.3)
	spot.rotation.x = -0.12
	lights.add_child(spot)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.4, 0.75, 0.9)
	glow.light_energy = 1.4
	glow.omni_range = 7.0
	glow.position = Vector3(0, 2.0, 0)
	lights.add_child(glow)
	var own := OmniLight3D.new()
	own.light_color = Color(0.8, 0.93, 1.0)
	own.light_energy = 2.6
	own.omni_range = 7.0
	own.omni_attenuation = 0.6
	own.light_cull_mask = OWN_LAYER
	own.position = Vector3(1.6, 3.4, 2.4)
	lights.add_child(own)
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.22
	mesh.bottom_radius = 2.6
	mesh.height = 8.5
	mesh.cap_top = false
	mesh.cap_bottom = false
	mesh.radial_segments = 20
	mesh.rings = 1
	var light := ShaderMaterial.new()
	light.shader = Beam
	light.set_shader_parameter(&"tint", Color(0.6, 0.9, 1.0))
	light.set_shader_parameter(&"power", 0.1)
	var cone := MeshInstance3D.new()
	cone.mesh = mesh
	cone.material_override = light
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cone.rotation.x = PI / 2.0 - 0.12
	cone.position = Vector3(0, -0.4, -2.3 - 4.2)
	lights.add_child(cone)
	return lights


## Trifft das Licht fürs eigene Boot alle diese Teile?
static func set_own(meshes: Array, own: bool) -> void:
	for node: VisualInstance3D in meshes:
		node.layers = 1 | OWN_LAYER if own else 1


# --- Torpedo, Wellen, Echos ---------------------------------------------------------

## Torpedo: schlanker Rumpf mit rotem Kopf und Flossen, leuchtender Spitze und Blasenspur.
static func build_torpedo(color: Color) -> Node3D:
	var root := Node3D.new()
	var poly := LowPoly.new()
	var turn := Vector3(PI / 2.0, 0, 0)
	poly.cone(0.16, 0.16, 0.72, Vector3(0, 0, -0.34), STEEL.lightened(0.15), 9, turn)
	poly.cone(0.1, 0.16, 0.2, Vector3(0, 0, -0.54), Color(0.88, 0.2, 0.15), 9, turn)
	poly.cone(0.17, 0.17, 0.08, Vector3(0, 0, -0.2), CREAM, 9, turn)
	poly.cone(0.16, 0.06, 0.22, Vector3(0, 0, 0.38), BRASS, 9, turn)
	for k in 4:
		var a := TAU * k / 4.0 + PI / 4.0
		poly.block(Vector3(0.2, 0.03, 0.2), Vector3(cos(a), sin(a), 0) * 0.17 + Vector3(0, 0, 0.42), Color(0.88, 0.2, 0.15), Vector3(0, 0, a))
	poly.commit(root, false)
	var tip := MeshInstance3D.new()
	var dot := SphereMesh.new()
	dot.radius = 0.14
	dot.height = 0.28
	dot.radial_segments = 8
	dot.rings = 4
	tip.mesh = dot
	tip.material_override = _glow_material(Color(color.lightened(0.4) * 2.0, 1.0))
	tip.position.z = -0.6
	root.add_child(tip)
	var bubbles := _bubbles(24, 0.9, 0.06, 0.5)
	bubbles.name = "Trail"
	bubbles.position.z = 0.7
	root.add_child(bubbles)
	return root


## Blasen aus der Schraube des eigenen Boots (fremde Boote verraten sich nicht).
static func build_wake() -> CPUParticles3D:
	var wake := _bubbles(18, 1.1, 0.05, 0.45)
	wake.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	wake.emission_sphere_radius = 0.25
	wake.emitting = false
	return wake


static func _bubbles(amount: int, lifetime: float, radius: float, alpha: float) -> CPUParticles3D:
	var bubbles := CPUParticles3D.new()
	bubbles.amount = amount
	bubbles.lifetime = lifetime
	bubbles.local_coords = false
	bubbles.direction = Vector3.UP
	bubbles.spread = 30.0
	bubbles.initial_velocity_min = 0.3
	bubbles.initial_velocity_max = 0.8
	bubbles.gravity = Vector3(0, 0.6, 0)
	bubbles.scale_amount_min = 0.5
	bubbles.scale_amount_max = 1.0
	bubbles.mesh = _bubble_mesh(radius, Color(0.7, 0.9, 1.0, alpha))
	return bubbles


static func _bubble_mesh(radius: float, color: Color) -> SphereMesh:
	var bubble := SphereMesh.new()
	bubble.radius = radius
	bubble.height = radius * 2.0
	bubble.radial_segments = 6
	bubble.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	bubble.material = mat
	return bubble


## Sonar-Welle: Fläche mit Radius 1, die das Spiel jedes Bild größer macht und über power ausblendet.
static func build_wave(color: Color, own: bool) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2, 2)
	ring.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = WaveShader
	mat.set_shader_parameter(&"tint", color)
	mat.set_shader_parameter(&"trail", 1.0 if own else 0.0)
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring


## Echo eines fremden Boots: leuchtender Umriss an der Stelle, an der die Welle es traf. Vorn und hinten gleich, damit es
## nicht mehr verrät als Ort und Längsachse.
static func build_ghost() -> MeshInstance3D:
	var ghost := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = Rules.HULL_RADIUS * 1.1
	capsule.height = Rules.HALF_LENGTH * 2.0 + Rules.HULL_RADIUS * 2.2
	capsule.radial_segments = 16
	capsule.rings = 5
	ghost.mesh = capsule
	ghost.material_override = echo_material(SONAR)
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ghost


## Schwebeteilchen um die Kamera („Meeresschnee“): zeigen Bewegung, auch wenn man nichts sieht.
static func build_snow() -> CPUParticles3D:
	var snow := CPUParticles3D.new()
	snow.amount = 160
	snow.lifetime = 6.0
	snow.preprocess = 6.0
	snow.local_coords = false
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(22, 6, 22)
	snow.direction = Vector3.DOWN
	snow.spread = 20.0
	snow.initial_velocity_min = 0.05
	snow.initial_velocity_max = 0.25
	snow.gravity = Vector3(0, -0.05, 0)
	var dot := _bubble_mesh(0.035, Color(0.55, 0.75, 0.8, 0.55))
	dot.radial_segments = 4
	dot.rings = 2
	snow.mesh = dot
	return snow


## Blasenwolke (Treffer, Auftauchen).
static func bubble_burst(parent: Node3D, pos: Vector3, amount := 30) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false # erst am Zielort starten, sonst pufft es am Ursprung (Kartenmitte)
	p.explosiveness = 0.9
	p.amount = amount
	p.lifetime = 1.6
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.0
	p.gravity = Vector3(0, 1.5, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.2
	p.mesh = _bubble_mesh(0.1, Color(0.8, 0.95, 1.0, 0.6))
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)
