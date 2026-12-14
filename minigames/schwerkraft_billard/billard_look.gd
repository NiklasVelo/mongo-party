extends RefCounted
## Aussehen von Schwerkraft-Billard: Sonne (Lava-Shader, glüht), Sog-Ring, kreisende Planeten mit
## Bahnlinien, Bande als leuchtender Ring, Sterne und ein Nebelband. Alles aus Code, alle
## Materialien beim Laden (nie zur Laufzeit Features einschalten). Lage und Maße aus billard_space.gd.

const Space := preload("res://minigames/schwerkraft_billard/billard_space.gd")
const LavaShader := preload("res://core/shaders/lava.gdshader")

var planets: Array[Node3D] = []
var sun: MeshInstance3D
var _pull_ring: MeshInstance3D
var _pull_mat: StandardMaterial3D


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
	# Sonne mit Lava-Oberfläche, Licht aus der Mitte
	var mat := ShaderMaterial.new()
	mat.shader = LavaShader
	mat.set_shader_parameter("crust_color", Color(0.85, 0.32, 0.05))
	mat.set_shader_parameter("hot_color", Color(1.0, 0.7, 0.15))
	mat.set_shader_parameter("core_color", Color(1.0, 0.95, 0.7))
	mat.set_shader_parameter("cell_scale", 0.9)
	mat.set_shader_parameter("flow_speed", 0.25)
	mat.set_shader_parameter("glow_energy", 3.0)
	mat.set_shader_parameter("wave_height", 0.0)
	sun = sphere(world, Space.SUN_RADIUS, Vector3.ZERO, mat, 48)
	var corona := sphere(world, Space.SUN_RADIUS * 1.18, Vector3.ZERO, _transparent(Color(1.0, 0.6, 0.15, 0.22)), 32)
	corona.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.85, 0.6)
	light.light_energy = 2.5
	light.omni_range = 40.0
	light.omni_attenuation = 0.6
	light.position = Vector3(0.0, 2.5, 0.0)
	world.add_child(light)
	# Sog: hier kann kein Mond liegen bleiben
	_pull_mat = glow(Color(1.0, 0.45, 0.1), 1.3)
	_pull_ring = ring(world, Space.PULL_RADIUS, 0.12, -0.6, _pull_mat)
	var haze := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = Space.PULL_RADIUS
	disc.bottom_radius = Space.PULL_RADIUS
	disc.height = 0.02
	disc.radial_segments = 64
	haze.mesh = disc
	haze.material_override = _transparent(Color(1.0, 0.35, 0.08, 0.045))
	haze.position.y = -0.7
	world.add_child(haze)
	# Bande
	ring(world, Space.ARENA_RADIUS + 0.15, 0.3, 0.0, glow(Color(0.35, 0.75, 1.0), 1.6))
	ring(world, Space.ARENA_RADIUS + 0.15, 0.9, -0.15, flat(Color(0.18, 0.22, 0.32), 0.4))
	# Planeten mit Bahnlinien
	var orbit_mat := glow(Color(0.5, 0.6, 0.85), 0.45)
	for k in Space.PLANETS.size():
		var p: Dictionary = Space.PLANETS[k]
		ring(world, p["orbit"], 0.06, -0.7, orbit_mat)
		var holder := Node3D.new()
		world.add_child(holder)
		var body := sphere(holder, p["radius"], Vector3.ZERO, SurfaceMaterial.make(p["color"], SurfaceMaterial.Kind.STONE), 32)
		body.rotation.z = 0.3
		if k == 1: # mit Ring
			var band := ring(holder, p["radius"] * 1.6, p["radius"] * 0.5, 0.0, flat(Color(0.85, 0.8, 0.65), 0.5))
			band.rotation.z = 0.35
		if k == 2: # mit kleinem Begleiter
			sphere(holder, 0.22, Vector3(p["radius"] + 0.5, 0.4, 0.0), flat(Color(0.7, 0.7, 0.72)), 12)
		planets.append(holder)
	_build_stars(world)


## Planeten an ihre Plätze zur Spielzeit t, Sog-Ring pulsiert.
func animate(t: float, real_time: float) -> void:
	for k in planets.size():
		var pos := Space.planet_pos(k, t)
		planets[k].position = Vector3(pos.x, 0.0, pos.y)
		planets[k].rotation.y = -t * 0.6
	sun.rotation.y = real_time * 0.1
	var pulse := 1.0 + 0.4 * sin(real_time * 3.0)
	_pull_mat.albedo_color = Color(1.3 * pulse, 0.58 * pulse, 0.13 * pulse)


func _build_stars(world: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2812
	var mesh := SphereMesh.new()
	mesh.radius = 0.08
	mesh.height = 0.16
	mesh.radial_segments = 4
	mesh.rings = 2
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = 700
	for i in multi.instance_count:
		# Unter der Spielfläche und weit drumherum
		var at := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(4.0, 90.0)
		var pos := Vector3(at.x, rng.randf_range(-40.0, -4.0), at.y)
		if at.length() > 45.0:
			pos.y = rng.randf_range(-30.0, 25.0)
		var size := rng.randf_range(0.5, 2.2)
		multi.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), pos))
		var tint := Color(1.0, 1.0, 1.0).lerp(Color(0.6, 0.75, 1.0) if rng.randf() < 0.5 else Color(1.0, 0.85, 0.6), rng.randf() * 0.6)
		multi.set_instance_color(i, tint * rng.randf_range(1.0, 2.4))
	var stars := MultiMeshInstance3D.new()
	stars.multimesh = multi
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	stars.material_override = mat
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(stars)
	# Ein Nebelband tief unten
	for i in 7:
		var cloud := sphere(world, rng.randf_range(8.0, 14.0), Vector3(rng.randf_range(-40, 40), -45.0, rng.randf_range(-40, 20)),
				_transparent(Color(0.45, 0.25, 0.7, 0.04) if i % 2 == 0 else Color(0.2, 0.35, 0.75, 0.04)), 24)
		cloud.scale.y = 0.3
		cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _transparent(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	return mat


## Mond in Spielerfarbe mit ein paar Kratern.
static func moon(parent: Node3D, color: Color, seed_value: int) -> MeshInstance3D:
	var node := sphere(parent, Space.MOON_RADIUS, Vector3.ZERO, flat(color.lightened(0.15), 0.75), 24)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var crater_mat := flat(color.darkened(0.35), 0.9)
	for i in 6:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 1), rng.randf_range(-1, 1)).normalized()
		var c := sphere(node, rng.randf_range(0.12, 0.24), dir * Space.MOON_RADIUS * 0.93, crater_mat, 8)
		c.scale = Vector3(1.0, 1.0, 1.0) * 1.0
	return node
