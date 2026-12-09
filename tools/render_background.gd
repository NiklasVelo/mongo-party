extends Node
## Rendert das Hintergrundbild für Lobby und Zwischenstand nach
## assets/backgrounds/party.png (2560x1440).
##
## Aufruf:  godot --path . res://tools/render_background.tscn
## Danach einmal `godot --headless --import`, damit Godot das Bild importiert.

const OUTPUT := "res://assets/backgrounds/party.png"
const SIZE := Vector2i(2560, 1440)
const CharacterScene := preload("res://core/character/character.tscn")
const PlayerColors := preload("res://core/player_colors.gd")

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 4242
	var viewport := SubViewport.new()
	viewport.size = SIZE
	viewport.msaa_3d = Viewport.MSAA_8X
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var world := Node3D.new()
	viewport.add_child(world)
	_build(world)
	var camera := Camera3D.new()
	camera.fov = 55.0
	world.add_child(camera)
	camera.look_at_from_position(Vector3(0, 3.2, 15.5), Vector3(0, 3.4, 0))
	for i in 30:
		await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/backgrounds"))
	var image := viewport.get_texture().get_image()
	image.save_png(ProjectSettings.globalize_path(OUTPUT))
	print("Gespeichert: ", OUTPUT)
	get_tree().quit()


func _build(world: Node3D) -> void:
	# Abendhimmel in Lila/Pink
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.12, 0.07, 0.3)
	sky_mat.sky_horizon_color = Color(0.85, 0.4, 0.55)
	sky_mat.ground_horizon_color = Color(0.85, 0.4, 0.55)
	sky_mat.ground_bottom_color = Color(0.1, 0.05, 0.18)
	sky_mat.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.45, 0.65)
	env.fog_enabled = true
	env.fog_light_color = Color(0.6, 0.35, 0.55)
	env.fog_density = 0.012
	env.fog_sky_affect = 0.0
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	world.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, 0.5, 0)
	sun.light_color = Color(1.0, 0.85, 0.7)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	world.add_child(sun)
	for side in [-1.0, 1.0]:
		var spot := OmniLight3D.new()
		spot.position = Vector3(side * 7.0, 5.0, 4.0)
		spot.light_color = Color(0.4, 0.7, 1.0) if side < 0 else Color(1.0, 0.45, 0.8)
		spot.light_energy = 2.5
		spot.omni_range = 14.0
		world.add_child(spot)

	# Bühne: Schachbrett aus bunten Plattformen, nach hinten abgestuft
	var tile_colors := [Color(0.45, 0.62, 0.85), Color(0.45, 0.78, 0.45), Color(0.68, 0.5, 0.85),
			Color(0.95, 0.75, 0.35), Color(0.9, 0.45, 0.45)]
	for x in range(-9, 10):
		for z in range(-6, 6):
			if Vector2(x, minf(z, 0) * 1.4).length() > 10.5:
				continue
			var color: Color = tile_colors[posmod(x * 3 + z * 7, tile_colors.size())]
			if (x + z) % 2 == 0:
				color = color.darkened(0.15)
			var h := 0.4 + maxf(0.0, -z - 2) * 0.35 + _rng.randf() * 0.1
			_box(world, Vector3(1.9, h, 1.9), Vector3(x * 2.1, h / 2.0 - 0.4, z * 2.1), color)

	# Figuren in allen Spielerfarben, links und rechts (Mitte bleibt ruhiger für die UI)
	var poses := [
		[Vector3(-8.0, 0.1, 0.5), "cheer", 0.5], [Vector3(-5.6, 1.2, -1.2), "jump", 0.3],
		[Vector3(-3.6, 0.1, 2.4), "run", 0.9], [Vector3(-10.2, 0.6, -3.5), "idle", 0.6],
		[Vector3(8.2, 0.1, 0.4), "cheer", -0.5], [Vector3(5.4, 1.4, -1.6), "fall", -0.2],
		[Vector3(3.8, 0.1, 2.6), "crouch", -0.8], [Vector3(10.0, 0.6, -3.2), "run", -1.2],
	]
	for i in poses.size():
		var c: Character = CharacterScene.instantiate()
		world.add_child(c)
		c.position = poses[i][0]
		c.rotation.y = PI + poses[i][2] # zur Kamera
		c.anim = poses[i][1]
		c.set_color(PlayerColors.get_color(i))
		c.set_name_visible(false)
		if i == 3:
			c.holds_item = true

	# Ballons (Kugel + Schnur)
	for i in 9:
		var side := -1.0 if i % 2 == 0 else 1.0
		var pos := Vector3(side * _rng.randf_range(5.0, 12.0), _rng.randf_range(4.5, 9.0), _rng.randf_range(-7.0, 0.0))
		var color := PlayerColors.get_color(_rng.randi_range(0, 7))
		var ball := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.55
		sphere.height = 1.3
		sphere.radial_segments = 10
		sphere.rings = 6
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.3
		sphere.material = mat
		ball.mesh = sphere
		ball.position = pos
		world.add_child(ball)
		_box(world, Vector3(0.02, 1.6, 0.02), pos + Vector3(0, -1.4, 0), Color(0.9, 0.9, 0.9))

	# Doppeldecker oben rechts
	var plane := Biplane.new()
	world.add_child(plane)
	plane.build(0, Color(0.88, 0.2, 0.18))
	plane.position = Vector3(9.0, 10.5, -14.0)
	plane.rotation = Vector3(0.1, 2.3, -0.35)
	plane.scale = Vector3.ONE * 0.9

	# Konfetti
	for i in 260:
		var piece := Vector3(_rng.randf_range(-16, 16), _rng.randf_range(0.5, 12), _rng.randf_range(-12, 6))
		var color := PlayerColors.get_color(_rng.randi_range(0, 7)).lightened(0.15)
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.16, 0.02, 0.1)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		box.material = mat
		mesh.mesh = box
		mesh.position = piece
		mesh.rotation = Vector3(_rng.randf() * TAU, _rng.randf() * TAU, _rng.randf() * TAU)
		world.add_child(mesh)


func _box(parent: Node3D, size: Vector3, center: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.7
	box.material = mat
	mesh.mesh = box
	mesh.position = center
	parent.add_child(mesh)
