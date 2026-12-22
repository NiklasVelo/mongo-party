extends Node3D
## Prüfbild der Läuferinnen im Pferderennen: alle fünf im Stand, von hinten, im Sprint und nah.
##   DISPLAY=:99 godot --path . --fixed-fps 20 res://tools/renn_schau.tscn -- --bilder ORDNER

const CmdLine := preload("res://core/cmdline.gd")
const RaceGirl := preload("res://minigames/pferderennen/race_girl.gd")

var _girls: Array = []


func _ready() -> void:
	get_tree().node_added.connect(VisualStyle.on_node_added)
	var dir := CmdLine.get_value("bilder", "user://schau")
	DirAccess.make_dir_recursive_absolute(dir)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.6, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.7)
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 2.6, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	ground.mesh = plane
	ground.material_override = SurfaceMaterial.make(Color(0.3, 0.55, 0.28), SurfaceMaterial.Kind.GRASS)
	add_child(ground)
	for i in RaceGirl.LOOKS.size():
		var girl := RaceGirl.new()
		girl.position.x = (i - 2) * 1.15
		add_child(girl)
		girl.build(i)
		_girls.append(girl)
	var camera := Camera3D.new()
	camera.fov = 35.0
	add_child(camera)
	camera.make_current()
	await _shot(camera, dir, "vorn", Vector3(0, 1.5, -5.6), Vector3(0, 1.05, 0), 0.0)
	await _shot(camera, dir, "hinten", Vector3(0, 1.7, 5.6), Vector3(0, 1.05, 0), 0.0)
	await _shot(camera, dir, "sprint", Vector3(-6.0, 1.6, -1.2), Vector3(0, 1.0, 0), 1.0)
	await _shot(camera, dir, "nah", Vector3(0.6, 1.75, -2.6), Vector3(0.6, 1.6, 0), 0.0)
	get_tree().quit()


func _shot(camera: Camera3D, dir: String, what: String, from: Vector3, to: Vector3, pace: float) -> void:
	camera.look_at_from_position(from, to)
	for i in _girls.size():
		_girls[i].pose(0.6 + i * 1.25, pace, 0.1)
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, what])
