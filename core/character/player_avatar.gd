class_name PlayerAvatar
extends CharacterBody3D
## Steuerbare Spielfigur für Minispiele mit Laufen und Springen.
##
## - Lokale Figur (is_local): liest WASD/Leertaste, macht Physik selbst
##   (client-autoritativ) und bestimmt die Animation.
## - Fremde Figur: keine Physik, gleitet weich zur zuletzt empfangenen Position.
## Die Netzwerk-Übertragung erledigt AvatarSync.

const CmdLine := preload("res://core/cmdline.gd")
const RemoteMotion := preload("res://core/remote_motion.gd")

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
## Darf die Figur ducken (Taste "crouch")? Geduckt: langsamer, kein Sprung.
var can_crouch := false
var crouching := false
## Faktor für die Beschleunigung am Boden (< 1 = rutschig, z. B. auf Eis).
var accel_factor := 1.0
## Faktor für die Absprunggeschwindigkeit (1.2 -> ca. 1,44-fache Sprunghöhe).
var jump_factor := 1.0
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
## Zeit seit dem Verlassen des Bodens (Springen kurz danach ist noch erlaubt).
var _air_time := 0.0
## Zeit seit dem letzten Sprung-Tastendruck (kurz vor der Landung gedrückt zählt auch).
var _jump_buffer := 1.0
## Nach einem Stoß (knockback) kurz weniger Kontrolle.
var _knock_time := 0.0
var _dust: CPUParticles3D
var _land_dust: CPUParticles3D
var _was_airborne := false
var _step_timer := 0.0
## Schrittgeräusch (Name in Sfx.SOUNDS), je nach Boden des Minispiels.
var step_sound := "schritt"
## Schritte und Landung lauter/leiser (dB), -6 = halb so laut.
var step_volume_db := 0.0

## Abstand zwischen zwei Schrittgeräuschen beim Rennen (s)
const STEP_INTERVAL := 0.3

## Kurz nach dem Verlassen einer Kante darf man noch springen ...
const COYOTE_TIME := 0.1
## ... und ein Tastendruck kurz vor der Landung wird gemerkt.
const JUMP_BUFFER_TIME := 0.12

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


## Puffer für fremde Figuren: [Zeit des Absenders, Position, Blickrichtung, Animation].
## Die Figur wird leicht verzögert zwischen zwei Zuständen abgespielt. So bleibt sie auch
## flüssig, wenn Pakete in Schüben ankommen (z. B. Fenster des Spielers im Hintergrund,
## Windows bremst es dann aus).
var _snapshots: Array = []
## Fremde Figur: Absenderzeit des gerade gezeigten Bilds (LagFair), INF = noch keins
var shown_time := INF
var _clock_offset := INF # Ortszeit - Absenderzeit (kleinster beobachteter Wert, driftet nach oben)
var _last_arrival := -1.0
var _gap := 0.05 # größter Abstand zwischen Paketen in letzter Zeit
var _delay := 0.1
## Netz-Sync (Tickets 1997, 2099): Ist das gesetzt und für sein Minispiel ein Modus an, spielt
## RemoteMotion die fremde Figur ab statt des Puffers hier. Aus = alles wie bisher.
var remote_motion: RemoteMotion = null
## Fremde Figur auf bewegtem Boden (U-Bahn in Mongo Royale): rechnet Positionen aus dem Netz in die Welt um. Abgespielt und
## geglättet wird davor, in net_position. Leer = beides ist dasselbe.
var from_net: Callable
var net_position := Vector3.ZERO


## Neuer Netzwerkzustand für eine fremde Figur. sender_time < 0: ohne Puffer.
func apply_remote(pos: Vector3, new_facing: float, new_anim: String, sender_time := -1.0) -> void:
	_target_position = pos
	_target_facing = new_facing
	if sender_time < 0.0:
		anim = new_anim
		return
	if remote_motion:
		remote_motion.push(sender_time, pos, new_facing, new_anim)
	var now := Time.get_ticks_usec() / 1000000.0
	_clock_offset = minf(_clock_offset, now - sender_time)
	if _last_arrival >= 0.0:
		_gap = maxf(now - _last_arrival, _gap * 0.97)
	_last_arrival = now
	_delay = clampf(0.05 + _gap, 0.1, 0.6)
	if not _snapshots.is_empty() and sender_time <= float(_snapshots.back()[0]):
		return
	_snapshots.append([sender_time, pos, new_facing, new_anim])
	if _snapshots.size() > 60:
		_snapshots.pop_front()


func _physics_process(delta: float) -> void:
	if is_local:
		_local_physics(delta)
	elif from_net.is_valid():
		global_position = net_position
		_remote_update(delta)
		net_position = global_position
		global_position = from_net.call(net_position)
	else:
		_remote_update(delta)
	character.rotation.y = facing
	character.anim = forced_anim if forced_anim != "" else anim
	character.visible = global_position.y > HIDE_BELOW_Y and not hide_model
	_update_dust(delta)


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
	crouching = can_crouch and controls_enabled and is_on_floor() and not bot \
			and not GameManager.local_menu_open and Input.is_action_pressed("crouch")
	if crouching:
		input *= 0.45
		wants_jump = false

	var dir := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, camera_yaw)
	var accel := GROUND_ACCEL * accel_factor if is_on_floor() else AIR_ACCEL
	if _knock_time > 0.0:
		_knock_time -= delta
		accel = AIR_ACCEL * 0.25
	velocity.x = move_toward(velocity.x, dir.x * SPEED * speed_factor, accel * delta)
	velocity.z = move_toward(velocity.z, dir.z * SPEED * speed_factor, accel * delta)
	_air_time = 0.0 if is_on_floor() else _air_time + delta
	_jump_buffer = 0.0 if wants_jump else _jump_buffer + delta
	if _jump_buffer <= JUMP_BUFFER_TIME and _air_time <= COYOTE_TIME and velocity.y <= 0.5:
		velocity.y = JUMP_VELOCITY * jump_factor
		_jump_buffer = 1.0
		_air_time = 1.0
	elif not is_on_floor():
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
	if is_on_floor() and crouching:
		anim = "crouch_walk" if horizontal_speed > 0.5 else "crouch"
	elif is_on_floor():
		anim = "run" if horizontal_speed > 0.5 else "idle"
	else:
		anim = "jump" if velocity.y > 0.0 else "fall"


## Staub: Wölkchen beim Rennen und beim Landen (für alle Figuren, auch fremde).
func _update_dust(delta: float) -> void:
	if _dust == null:
		if NetworkManager.is_dedicated_server():
			return
		_dust = _make_dust(10, 0.5, false)
		_land_dust = _make_dust(14, 0.6, true)
	var shown := character.visible
	var current := forced_anim if forced_anim != "" else anim
	var grounded := current in ["idle", "run", "crouch", "crouch_walk", "cheer"]
	_dust.emitting = shown and current == "run"
	_update_steps(delta, current, grounded)
	if shown and grounded and _was_airborne:
		_land_dust.restart()
	_was_airborne = current in ["jump", "fall"]


## Schritte und Landung. Versteckte fremde Figuren (hide_model, z. B. Verstecken) bleiben
## stumm, sonst würden sie sich verraten; die eigenen Schritte hört man immer.
func _update_steps(delta: float, current: String, grounded: bool) -> void:
	if not is_visible_in_tree() or not (character.visible or is_local):
		return
	if grounded and _was_airborne:
		Sfx.play_at(step_sound, global_position, -6.0 + step_volume_db, 3.0, 0.05, 0.75)
	if current != "run":
		_step_timer = 0.0
		return
	_step_timer -= delta
	if _step_timer <= 0.0:
		_step_timer = STEP_INTERVAL
		Sfx.play_at(step_sound, global_position, -12.0 + step_volume_db, 3.0, 0.1)


func _make_dust(amount: int, lifetime: float, burst: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.local_coords = false
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = burst
	p.explosiveness = 0.9 if burst else 0.0
	p.emitting = false
	p.position.y = 0.05
	p.direction = Vector3.UP
	p.spread = 80.0 if burst else 40.0
	p.flatness = 0.6 if burst else 0.0
	p.initial_velocity_min = 1.2 if burst else 0.3
	p.initial_velocity_max = 2.4 if burst else 0.8
	p.gravity = Vector3(0, 0.6, 0)
	p.damping_min = 3.0
	p.damping_max = 4.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(1, 1.4))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	p.color_ramp = ramp
	var mesh := SphereMesh.new()
	mesh.radius = 0.09
	mesh.height = 0.18
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.85, 0.82, 0.76)
	mesh.material = mat
	p.mesh = mesh
	add_child(p)
	return p


## Stoß von außen (z. B. ein Drehbalken). Kurz danach wenig Kontrolle.
func knockback(impulse: Vector3) -> void:
	velocity = impulse
	if is_local and ThirdPersonCamera.current and ThirdPersonCamera.current.target == self:
		ThirdPersonCamera.current.kick(clampf(impulse.length() / 20.0, 0.2, 0.7), 6.0)
	_knock_time = 0.35
	_air_time = 1.0


## Sofort an eine Stelle setzen (z. B. zurück zum Checkpoint).
func teleport(pos: Vector3, new_facing: float) -> void:
	global_position = pos
	net_position = pos
	velocity = Vector3.ZERO
	facing = new_facing
	_knock_time = 0.0


## Standbild (Kugelkamera der Scharfschützen): Die Figur steht sofort genau so da und rührt sich nicht mehr, weder durch
## eigene Physik noch durch Netz-Zustände (die kommen weiter an), bis release_pose(). Auch die eigene Figur ist zu sehen.
func hold_pose(pos: Vector3, new_facing: float, new_anim: String) -> void:
	set_physics_process(false)
	teleport(pos, new_facing)
	character.stop_emote()
	character.rotation.y = new_facing
	character.anim = new_anim
	character.visible = true
	character._process(1.0) # Überblenden überspringen: die Haltung gilt schon in diesem Bild
	character.set_process(false)
	if _dust:
		_dust.emitting = false


func release_pose() -> void:
	set_physics_process(true)
	character.set_process(true)


func _remote_update(delta: float) -> void:
	if remote_motion and not remote_motion.is_empty():
		var shown := remote_motion.sample(delta) # auch im Aus-Modus, für die Messwerte
		if RemoteMotion.is_active(remote_motion.game_id):
			shown_time = remote_motion.view_time(RemoteMotion.clock())
			global_position = shown[0]
			facing = shown[1]
			anim = shown[2]
			character.move_speed = 1.0
			return
	if not _snapshots.is_empty():
		_play_snapshots(delta)
		return
	if global_position.distance_to(_target_position) > 6.0:
		global_position = _target_position # zu weit weg: direkt springen
	else:
		global_position = global_position.lerp(_target_position, 1.0 - exp(-15.0 * delta))
	facing = lerp_angle(facing, _target_facing, 1.0 - exp(-15.0 * delta))
	character.move_speed = 1.0


func _play_snapshots(delta: float) -> void:
	# Versatz langsam nach oben treiben, damit er sich an höhere Laufzeiten anpasst
	_clock_offset += 0.1 * delta
	var render_time := Time.get_ticks_usec() / 1000000.0 - _clock_offset - _delay
	shown_time = render_time
	while _snapshots.size() >= 2 and float(_snapshots[1][0]) <= render_time:
		_snapshots.pop_front()
	var a: Array = _snapshots[0]
	var pos: Vector3 = a[1]
	var new_facing: float = a[2]
	if _snapshots.size() >= 2 and float(a[0]) <= render_time:
		var b: Array = _snapshots[1]
		var f := clampf((render_time - float(a[0])) / maxf(0.001, float(b[0]) - float(a[0])), 0.0, 1.0)
		if (a[1] as Vector3).distance_to(b[1]) < 6.0: # sonst Teleport: nicht durch die Welt gleiten
			pos = (a[1] as Vector3).lerp(b[1], f)
			new_facing = lerp_angle(a[2], b[2], f)
	if global_position.distance_to(pos) > 6.0:
		global_position = pos
	else:
		global_position = global_position.lerp(pos, 1.0 - exp(-30.0 * delta))
	facing = lerp_angle(facing, new_facing, 1.0 - exp(-30.0 * delta))
	anim = a[3]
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
