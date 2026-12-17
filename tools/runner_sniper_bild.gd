extends Node3D
## Bildprobe der Strecke „Sniper vs Runner“ (ohne Spieler), aus festen Blickwinkeln:
##   godot --path . --resolution 1280x720 res://tools/runner_sniper_bild.tscn -- --bilder ORDNER

const Course := preload("res://minigames/runner_sniper/course.gd")
const GameScene := preload("res://minigames/runner_sniper/runner_sniper.tscn")

## Name: Standort, Blickziel, Öffnungswinkel
const VIEWS := {
	"turm_links": [Vector3(0, 10, -41), Vector3(-50, 1, 8), 70.0],
	"turm_mitte": [Vector3(0, 10, -41), Vector3(0, 1, 8), 70.0],
	"turm_rechts": [Vector3(0, 10, -41), Vector3(52, 1, 8), 70.0],
	"markt": [Vector3(-76, 4, 1), Vector3(-50, 0.5, 8), 70.0],
	"markt_sprung": [Vector3(-66, 4.6, 20.8), Vector3(-48, 0.5, 18.6), 70.0],
	"bahnhof": [Vector3(-30, 4, 1), Vector3(-5, 0.5, 8), 70.0],
	"bahnhof_sprung": [Vector3(-23, 4.6, 20.8), Vector3(-5, 0.5, 18.6), 70.0],
	"baustelle": [Vector3(17, 4, 1), Vector3(42, 0.5, 8), 70.0],
	"baustelle_sprung": [Vector3(20, 4.6, 20.8), Vector3(38, 0.5, 18.6), 70.0],
	"ziel_vorn": [Vector3(50, 7, -6), Vector3(70, 1, 11), 65.0],
	"ziel_eingang": [Vector3(57, 5, 20.5), Vector3(68, 1, 14), 65.0],
	"oben": [Vector3(0, 95, 30), Vector3(0, 0, 4), 75.0],
}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := args[args.find("--bilder") + 1] if args.has("--bilder") else "user://runner_sniper"
	DirAccess.make_dir_recursive_absolute(dir)
	var scene := GameScene.instantiate()
	for path: String in ["WorldEnvironment", "Sun"]: # nur Licht und Himmel des Spiels
		var node := scene.get_node(path)
		scene.remove_child(node)
		add_child(node)
	scene.free()
	var course := Course.new()
	course.build(self)
	course.update(4.0)
	var camera := Camera3D.new()
	camera.far = 300.0
	add_child(camera)
	camera.make_current()
	for view: String in VIEWS:
		camera.fov = VIEWS[view][2]
		camera.look_at_from_position(VIEWS[view][0], VIEWS[view][1])
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join(view + ".png"))
	print("Figuren: %d Objekte, %d Zeichenaufrufe" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	get_tree().quit()
