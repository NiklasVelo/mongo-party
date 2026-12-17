extends Node3D
## Bildprobe für das Kar98k: Modell von allen Seiten (Kammer zu und offen) und die Ego-Ansicht
## mit Händen (Hüfte, Anschlag, Schuss, Repetieren, Laden). Grelles Pink dahinter: Löcher im
## Modell fallen sofort auf.
##   godot --path . --resolution 960x540 res://tools/kar98k_bild.tscn -- --bilder ORDNER
## Ergebnis: modell_*.png und ego_*.png

const Kar98k := preload("res://minigames/shared/kar98k.gd")
const Kar98kView := preload("res://minigames/shared/kar98k_view.gd")
const BoltAction := preload("res://minigames/shared/bolt_action.gd")
const STEP := 1.0 / 60.0

## Name: Kamerastandort, Blickziel, Öffnungswinkel, Kammer (drehen, zurück)
const VIEWS := {
	"rechts": [Vector3(1.2, 0.0, -0.1), Vector3(0, -0.03, -0.1), 52.0, Vector2.ZERO],
	"links": [Vector3(-1.2, 0.0, -0.1), Vector3(0, -0.03, -0.1), 52.0, Vector2.ZERO],
	"huelse_rechts": [Vector3(0.36, 0.08, 0.06), Vector3(0, 0, 0.05), 45.0, Vector2.ZERO],
	"huelse_links": [Vector3(-0.36, 0.08, 0.06), Vector3(0, 0, 0.05), 45.0, Vector2.ZERO],
	"offen_rechts": [Vector3(0.28, 0.2, 0.2), Vector3(0, 0, 0.06), 45.0, Vector2.ONE],
	"offen_oben": [Vector3(0.1, 0.4, 0.12), Vector3(0, 0, 0.06), 45.0, Vector2.ONE],
	"unten": [Vector3(0.22, -0.4, 0.05), Vector3(0, -0.03, 0.03), 50.0, Vector2.ZERO],
	"kolben": [Vector3(0.4, 0.1, 0.75), Vector3(0, -0.08, 0.35), 45.0, Vector2.ZERO],
	"vorn": [Vector3(0.22, 0.12, -0.95), Vector3(0, 0, -0.5), 45.0, Vector2.ZERO],
	"vorderschaft": [Vector3(0.35, 0.12, -0.3), Vector3(0, -0.01, -0.28), 50.0, Vector2.ZERO],
}

var _dir := "user://kar98k"
var _camera := Camera3D.new()


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--bilder"):
		_dir = args[args.find("--bilder") + 1]
	DirAccess.make_dir_recursive_absolute(_dir)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(1.0, 0.1, 0.8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.8
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	sun.light_energy = 1.4
	add_child(sun)
	_camera.near = 0.02
	add_child(_camera)
	_camera.make_current()
	await _model_views()
	await _ego_views()
	get_tree().quit()


func _model_views() -> void:
	var gun := Kar98k.new(true)
	add_child(gun)
	for view: String in VIEWS:
		var v: Array = VIEWS[view]
		gun.set_bolt(v[3].x, v[3].y)
		gun.set_magazine(true, v[3].y > 0.6)
		_camera.fov = v[2]
		_camera.look_at_from_position(v[0], v[1])
		await _save("modell_" + view)
	gun.free()


func _ego_views() -> void:
	_camera.transform = Transform3D.IDENTITY
	_camera.position = Vector3(0, 1.6, 0)
	_camera.fov = 75.0
	var view := Kar98kView.new()
	_camera.add_child(view)
	view.setup(Color(0.25, 0.55, 0.95), self)
	var bolt := BoltAction.new()
	_run(view, bolt, 0.5)
	await _save("ego_huefte")
	_run(view, bolt, 0.12, true)
	await _save("ego_anschlag")
	_run(view, bolt, 0.5)
	bolt.fire()
	_run(view, bolt, STEP)
	await _save("ego_schuss")
	_run(view, bolt, 0.4)
	await _save("ego_kammer_hoch")
	_run(view, bolt, 0.15)
	await _save("ego_kammer_hinten")
	_run(view, bolt, 1.0)
	bolt.start_reload()
	_run(view, bolt, 0.6)
	await _save("ego_laden")


func _run(view: Kar98kView, bolt: BoltAction, seconds: float, aiming := false) -> void:
	for i in maxi(1, roundi(seconds / STEP)):
		bolt.tick(STEP)
		view.update(STEP, bolt, aiming, 0.0, 0.0)


func _save(file: String) -> void:
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join(file + ".png"))
