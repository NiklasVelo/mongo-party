class_name ThirdPersonCamera
extends Node3D
## Third-Person-Kamera, die einem Ziel folgt und sich mit der Maus drehen lässt.
## Klick ins Spiel fängt die Maus (nur während das Minispiel läuft), ESC gibt sie
## über das Pausenmenü wieder frei.

## Figur, der die Kamera folgt.
var target: Node3D
var distance := 7.0
## Höhe des Blickpunkts über dem Ziel.
var height := 1.6
var mouse_sensitivity := 0.003
## Kamera rückt näher, wenn Level-Geometrie im Weg ist (vor add_child setzen).
var collide_with_level := true
## Drehung um Y (links/rechts) und X (hoch/runter).
var yaw := 0.0
var pitch := -0.45

var camera: Camera3D
var _arm: SpringArm3D


func _ready() -> void:
	_arm = SpringArm3D.new()
	_arm.spring_length = distance
	_arm.collision_mask = 1 if collide_with_level else 0 # nur Level, keine Spieler
	_arm.margin = 0.2
	add_child(_arm)
	camera = Camera3D.new()
	camera.fov = 70.0
	_arm.add_child(camera)
	camera.make_current()
	top_level = true


func _process(delta: float) -> void:
	if target and is_instance_valid(target):
		var goal := target.global_position + Vector3.UP * height
		if global_position.distance_to(goal) > 15.0:
			global_position = goal
		else:
			global_position = global_position.lerp(goal, 1.0 - exp(-12.0 * delta))
	rotation = Vector3(pitch, yaw, 0.0)


## Sofort zum Ziel springen (z. B. beim Wechsel des Zuschauer-Ziels).
func snap_to_target() -> void:
	if target:
		global_position = target.global_position + Vector3.UP * height


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * mouse_sensitivity
		pitch = clampf(pitch - event.relative.y * mouse_sensitivity, -1.3, 0.4)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and can_capture():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()


func can_capture() -> bool:
	return GameManager.phase == GameManager.Phase.PLAYING and not GameManager.local_menu_open
