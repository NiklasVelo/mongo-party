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
## So weit kann man nach oben schauen.
var pitch_max := 0.4
## Versatz der Kamera gegenüber dem Ziel (z. B. Blick über die Schulter).
var arm_offset := Vector3.ZERO
## So schnell zieht die Kamera der Figur nach (1/s); in der Ich-Sicht höher, sonst hinge der Blick hinterher.
var follow := 12.0

var camera: Camera3D
var _arm: SpringArm3D
## Wackeln (0..1, klingt ab) und Sichtfeld-Stoß in Grad (klingt ab)
var _shake := 0.0
var _fov_kick := 0.0
var _base_fov := 70.0
## Die gerade aktive Kamera (für Stöße von außen, z. B. PlayerAvatar.knockback)
static var current: ThirdPersonCamera


func _ready() -> void:
	_arm = SpringArm3D.new()
	_arm.spring_length = distance
	_arm.collision_mask = 1 if collide_with_level else 0 # nur Level, keine Spieler
	_arm.margin = 0.2
	add_child(_arm)
	camera = Camera3D.new()
	camera.fov = _base_fov
	_arm.add_child(camera)
	camera.make_current()
	current = self
	top_level = true


func _process(delta: float) -> void:
	if target and is_instance_valid(target):
		var goal := target.global_position + Vector3.UP * height
		if global_position.distance_to(goal) > 15.0:
			global_position = goal
		else:
			global_position = global_position.lerp(goal, 1.0 - exp(-follow * delta))
	rotation = Vector3(pitch, yaw, 0.0)
	_arm.position = _arm.position.lerp(arm_offset, 1.0 - exp(-10.0 * delta))
	# Wackeln und Sichtfeld-Stoß abklingen lassen
	_shake = maxf(0.0, _shake - delta * 2.5)
	_fov_kick = lerpf(_fov_kick, 0.0, 1.0 - exp(-6.0 * delta))
	var t := Time.get_ticks_msec() / 1000.0
	var amount := _shake * _shake * 0.25
	camera.h_offset = sin(t * 37.0) * amount
	camera.v_offset = cos(t * 29.0) * amount
	camera.fov = _base_fov + _fov_kick


## Kurzer Stoß: Wackeln (strength 0..1) und optional weiteres Sichtfeld.
func kick(strength: float, fov := 0.0) -> void:
	_shake = clampf(_shake + strength, 0.0, 1.0)
	_fov_kick += fov


func _exit_tree() -> void:
	if current == self:
		current = null


## Sofort zum Ziel springen (z. B. beim Wechsel des Zuschauer-Ziels).
func snap_to_target() -> void:
	if target:
		global_position = target.global_position + Vector3.UP * height


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := mouse_sensitivity * Settings.mouse("third_person")
		yaw -= event.relative.x * sens
		pitch = clampf(pitch - event.relative.y * sens, -1.3, pitch_max)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and can_capture():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()


func can_capture() -> bool:
	return GameManager.phase == GameManager.Phase.PLAYING and not GameManager.local_menu_open
