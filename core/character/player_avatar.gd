class_name PlayerAvatar
extends CharacterBody3D
## Steuerbare Spielfigur für Minispiele mit Laufen und Springen.
##
## - Lokale Figur (is_local): liest WASD/Leertaste, macht Physik selbst
##   (client-autoritativ) und bestimmt die Animation.
## - Fremde Figur: keine Physik, gleitet weich zur zuletzt empfangenen Position.
## Die Netzwerk-Übertragung erledigt AvatarSync.

const CmdLine := preload("res://core/cmdline.gd")

const SPEED := 6.5
const GROUND_ACCEL := 45.0
const AIR_ACCEL := 18.0
const JUMP_VELOCITY := 8.0
const GRAVITY := 24.0
const TURN_SPEED := 12.0
## Unterhalb dieser Höhe wird die Figur ausgeblendet (in den Abgrund gefallen).
const HIDE_BELOW_Y := -25.0

var player_id := 0
var is_local := false
## Darf der Spieler gerade steuern? (z. B. erst nach dem Countdown)
var controls_enabled := false
## Testbot: läuft zufällig herum (Kommandozeile --bot).
var bot := false
## Optional für Testbots: Funktion (Position -> Vector2 Weltrichtung x/z), mit der
## ein Minispiel den Bot sinnvoll steuern kann. Leer = zufällig herumlaufen.
var bot_brain: Callable
## Kann die bot_brain-Funktion setzen, damit der Bot springt.
var bot_wants_jump := false
## Kamerarichtung (Rotation um Y), damit W immer "von der Kamera weg" bedeutet.
var camera_yaw := 0.0
## Ego-Perspektive: Figur schaut immer in Kamerarichtung statt in Laufrichtung.
var face_camera := false
## Figur nie zeigen (z. B. die eigene in der Ego-Perspektive).
var hide_model := false
## Tempo-Faktor (z. B. langsamer mit Zielfernrohr).
var speed_factor := 1.0
## Überschreibt die automatische Animation, z. B. "cheer" für Gewinner.
var forced_anim := ""
## Blickrichtung der Figur (Rotation um Y).
var facing := 0.0
## Aktuelle Animation (lokal berechnet bzw. vom Netzwerk).
var anim := "idle"

var _target_position := Vector3.ZERO
var _target_facing := 0.0
var _bot_dir := Vector2.ZERO
var _bot_timer := 0.0

@onready var character: Character = $Character


func setup(id: int, local: bool, start_facing: float) -> void:
	player_id = id
	is_local = local
	facing = start_facing
	_target_position = global_position
	_target_facing = start_facing
	character.setup_for_player(id)
	character.rotation.y = facing
	bot = local and CmdLine.has_flag("bot")
	if not local:
		# Fremde Figuren kollidieren nicht (ihre Position ist leicht verzögert).
		collision_layer = 0
		collision_mask = 0


## Neuer Netzwerkzustand für eine fremde Figur.
func apply_remote(pos: Vector3, new_facing: float, new_anim: String) -> void:
	_target_position = pos
	_target_facing = new_facing
	anim = new_anim


func _physics_process(delta: float) -> void:
	if is_local:
		_local_physics(delta)
	else:
		_remote_update(delta)
	character.rotation.y = facing
	character.anim = forced_anim if forced_anim != "" else anim
	character.visible = global_position.y > HIDE_BELOW_Y and not hide_model


func _local_physics(delta: float) -> void:
	var input := Vector2.ZERO
	var wants_jump := false
	if controls_enabled:
		if bot:
			input = _bot_input(delta)
			wants_jump = bot_wants_jump if bot_brain.is_valid() else randf() < 0.01
			bot_wants_jump = false
		elif not GameManager.local_menu_open:
			input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
			wants_jump = Input.is_action_just_pressed("jump")

	var dir := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, camera_yaw)
	var accel := GROUND_ACCEL if is_on_floor() else AIR_ACCEL
	velocity.x = move_toward(velocity.x, dir.x * SPEED * speed_factor, accel * delta)
	velocity.z = move_toward(velocity.z, dir.z * SPEED * speed_factor, accel * delta)
	if is_on_floor():
		if wants_jump:
			velocity.y = JUMP_VELOCITY
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()

	# In Laufrichtung drehen
	if face_camera:
		facing = camera_yaw
	elif dir.length() > 0.1:
		facing = lerp_angle(facing, atan2(-dir.x, -dir.z), 1.0 - exp(-TURN_SPEED * delta))

	# Animation aus dem Bewegungszustand ableiten
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	character.move_speed = horizontal_speed / SPEED
	if is_on_floor():
		anim = "run" if horizontal_speed > 0.5 else "idle"
	else:
		anim = "jump" if velocity.y > 0.0 else "fall"


func _remote_update(delta: float) -> void:
	if global_position.distance_to(_target_position) > 6.0:
		global_position = _target_position # zu weit weg: direkt springen
	else:
		global_position = global_position.lerp(_target_position, 1.0 - exp(-15.0 * delta))
	facing = lerp_angle(facing, _target_facing, 1.0 - exp(-15.0 * delta))
	character.move_speed = 1.0


## Testbot: wechselt regelmäßig die Richtung und läuft eher zur Mitte zurück.
func _bot_input(delta: float) -> Vector2:
	_bot_timer -= delta
	if bot_brain.is_valid():
		var world_dir: Vector2 = bot_brain.call(global_position)
		return world_dir.rotated(camera_yaw)
	if _bot_timer <= 0.0:
		_bot_timer = randf_range(0.4, 1.5)
		var to_center := Vector2(-global_position.x, -global_position.z)
		if to_center.length() > 5.0 and randf() < 0.7:
			# Weltrichtung in Kamerarichtung umrechnen
			_bot_dir = to_center.normalized().rotated(camera_yaw)
		else:
			_bot_dir = Vector2.from_angle(randf() * TAU) if randf() < 0.85 else Vector2.ZERO
	return _bot_dir
