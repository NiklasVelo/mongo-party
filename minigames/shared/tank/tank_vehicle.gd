extends Node3D
## Panzer-Vorlage (Anleitung: docs/panzer.md): Modell, Lackierung, Fahrmodell und Effekte eines
## Panzers zum Wiederverwenden in Minispielen. Szene: tank_vehicle.tscn (instanziieren, build()).
##
## - Modell aus einfachen Formen, Blickrichtung -Z: Wanne mit Ketten und Laufrollen, Turm („Turret“)
##   mit Luke für die Spielfigur, Rohr („Barrel“, hebt und senkt sich).
## - drive (tank_drive.gd): Fahrmodell. Der eigene Rechner fährt den Panzer mit drive_body();
##   fremde Panzer zeigt man über Position/Drehung (z. B. AvatarSync) und set_aim().
## - animate(): Ketten, Laufrollen und Schaukeln der Wanne ergeben sich aus der Bewegung des Knotens,
##   wirken also bei eigenen und fremden Panzern gleich.
## - Lackierungen: tank_skins.gd. Spielerfarbe als Streifen am Turm.
## - highlight(): grünes Leuchten, z. B. „hier kannst du einsteigen“ (geht für jedes Modell).
##
## Material-Varianten entstehen nur beim Bauen (keine neuen Shader-Varianten im Spiel); das Leuchten
## nutzt eine Variante aus core/shader_warmup.gd (unshaded + durchsichtig).

const TankDrive := preload("res://minigames/shared/tank/tank_drive.gd")
const TankSkins := preload("res://minigames/shared/tank/tank_skins.gd")

const TRACK := Color(0.13, 0.13, 0.14)
const WHEEL := Color(0.24, 0.25, 0.27)
const METAL := Color(0.3, 0.31, 0.33)
## Höhe der Turmdrehachse und Lage des Sitzes in der Luke (im Turm)
const TURRET_POS := Vector3(0, 1.58, 0.35)
const SEAT_IN_TURRET := Vector3(0.42, 0.28, 0.42)
## Rohr: Drehpunkt im Turm, Länge
const BARREL_PIVOT := Vector3(0, 0.12, -0.95)
const BARREL_LENGTH := 3.1
## Kettenmaße für die Animation
const TRACK_X := 1.35
const TRACK_LENGTH := 4.5
const CLEATS := 10
const WHEEL_RADIUS := 0.36
## Kollision der Wanne (für drive_body)
const HULL_SHAPE := Vector3(2.9, 1.3, 4.5)
const HULL_SHAPE_Y := 0.95
const GRAVITY := 24.0

## Fahrmodell und Zustand (Tempo, Richtung, Turm, Rohr)
var drive := TankDrive.new()
## Gezeigte Lackierung und Spielerfarbe
var skin := "standard"
var color := Color(0.85, 0.8, 0.2)

var _body: Node3D # Wanne und Turm (schaukelt), ohne Ketten
var _turret: Node3D
var _barrel_pivot: Node3D
var _barrel: Node3D
var _flash: MeshInstance3D
var _cleats: Array[MeshInstance3D] = [] # erst links, dann rechts
var _wheels: Array[Node3D] = [] # erst links, dann rechts
var _track_offset := [0.0, 0.0]
var _last_transform := Transform3D()
var _has_last := false
var _sway := Vector2.ZERO # x = nicken, y = rollen
var _last_speed := 0.0
var _highlighted := false
var _engine: AudioStreamPlayer3D

static var _mats := {}
static var _glow: StandardMaterial3D


## Modell (neu) bauen: Spielerfarbe und Lackierung (Kennung aus tank_skins.gd).
func build(p_color: Color, p_skin := "standard") -> void:
	color = p_color
	skin = TankSkins.sanitize(p_skin)
	for child in get_children():
		if child == _engine:
			continue
		remove_child(child)
		child.queue_free()
	_cleats.clear()
	_wheels.clear()
	var base := TankSkins.base_color(skin, color)
	var paint := SurfaceMaterial.make(base, SurfaceMaterial.Kind.STONE)
	var dark := _mat(TRACK)
	# Ketten mit Laufrollen und Kettengliedern (schaukeln nicht mit)
	for side: float in [-1.0, 1.0]:
		var x := side * TRACK_X
		_box(self, Vector3(0.62, 0.5, TRACK_LENGTH), Vector3(x, 0.42, 0), dark)
		_box(self, Vector3(0.62, 0.3, 0.5), Vector3(x, 0.55, -TRACK_LENGTH * 0.5 - 0.1), dark).rotation.x = 0.6
		_box(self, Vector3(0.62, 0.3, 0.5), Vector3(x, 0.55, TRACK_LENGTH * 0.5 + 0.1), dark).rotation.x = -0.6
		for k in 5:
			var wheel := Node3D.new()
			wheel.position = Vector3(x + side * 0.05, WHEEL_RADIUS, lerpf(-1.75, 1.75, k / 4.0))
			add_child(wheel)
			var rim := _cylinder(wheel, WHEEL_RADIUS, 0.6, Vector3.ZERO, _mat(WHEEL), 10)
			rim.rotation.z = PI / 2.0
			_box(wheel, Vector3(0.64, 0.12, 0.5), Vector3.ZERO, _mat(METAL)) # Speiche: zeigt das Drehen
			_wheels.append(wheel)
		for k in CLEATS:
			_cleats.append(_box(self, Vector3(0.66, 0.06, 0.16), Vector3(x, 0.7, 0), _mat(TRACK.lightened(0.12))))
	# Wanne: unten schmal, oben breit mit schräger Front
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	_box(_body, Vector3(2.0, 0.55, 4.3), Vector3(0, 0.62, 0), paint)
	_box(_body, Vector3(3.0, 0.45, 3.9), Vector3(0, 1.1, 0.2), paint)
	_box(_body, Vector3(3.0, 0.4, 0.9), Vector3(0, 0.95, -2.0), paint).rotation.x = 0.45
	_box(_body, Vector3(0.9, 0.25, 0.6), Vector3(0.7, 1.4, 1.75), _mat(METAL)) # Motordeck
	_box(_body, Vector3(0.9, 0.25, 0.6), Vector3(-0.7, 1.4, 1.75), _mat(METAL))
	for side: float in [-1.0, 1.0]:
		_box(_body, Vector3(0.12, 0.12, 3.6), Vector3(side * 1.52, 1.25, 0.1), _mat(METAL)) # Kettenblech
	# Turm mit Luke und Rohr
	_turret = Node3D.new()
	_turret.name = "Turret"
	_turret.position = TURRET_POS
	_body.add_child(_turret)
	_box(_turret, Vector3(2.0, 0.62, 2.2), Vector3(0, 0, 0.1), paint)
	_box(_turret, Vector3(1.7, 0.5, 0.7), Vector3(0, -0.02, -1.0), paint).rotation.x = -0.35
	_box(_turret, Vector3(1.3, 0.35, 0.8), Vector3(0, 0.05, 1.45), paint) # Heckkorb
	_box(_turret, Vector3(2.02, 0.16, 0.55), Vector3(0, 0.22, 0.55), _mat(color)) # Spielerfarbe
	_cylinder(_turret, 0.36, 0.14, SEAT_IN_TURRET + Vector3(0, 0.05, 0), _mat(METAL), 10) # Lukenring
	var antenna := _cylinder(_turret, 0.025, 2.2, Vector3(-0.75, 1.2, 0.9), _mat(TRACK), 4)
	antenna.rotation.x = 0.15
	_barrel_pivot = Node3D.new()
	_barrel_pivot.name = "BarrelPivot"
	_barrel_pivot.position = BARREL_PIVOT
	_turret.add_child(_barrel_pivot)
	_barrel = Node3D.new()
	_barrel.name = "Barrel"
	_barrel_pivot.add_child(_barrel)
	var tube := _cylinder(_barrel, 0.13, BARREL_LENGTH, Vector3(0, 0, -BARREL_LENGTH * 0.5), _mat(METAL), 10)
	tube.rotation.x = PI / 2.0
	var sleeve := _cylinder(_barrel, 0.2, 0.7, Vector3(0, 0, -0.3), paint, 10)
	sleeve.rotation.x = PI / 2.0
	var brake_ := _cylinder(_barrel, 0.2, 0.35, Vector3(0, 0, -BARREL_LENGTH + 0.1), _mat(TRACK), 8)
	brake_.rotation.x = PI / 2.0
	_flash = MeshInstance3D.new()
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 0.55
	flash_mesh.height = 1.1
	flash_mesh.radial_segments = 8
	flash_mesh.rings = 4
	_flash.mesh = flash_mesh
	_flash.position = Vector3(0, 0, -BARREL_LENGTH - 0.4)
	_flash.material_override = _mat(Color(3.0, 1.9, 0.6), true)
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	_barrel.add_child(_flash)
	_paint_pattern(_body, _turret)
	_apply_pose()
	if _highlighted:
		highlight(self, true)


## Lackierung wechseln (baut das Modell neu, Turm und Rohr bleiben, wo sie sind).
func set_skin(p_skin: String) -> void:
	if TankSkins.sanitize(p_skin) != skin:
		build(color, p_skin)


## Turm (relativ zur Wanne) und Rohr direkt setzen, z. B. bei fremden Panzern aus dem Netz.
func set_aim(turret_yaw: float, barrel_pitch: float) -> void:
	if is_finite(turret_yaw):
		drive.turret_yaw = wrapf(turret_yaw, -PI, PI)
	if is_finite(barrel_pitch):
		drive.barrel_pitch = clampf(barrel_pitch, drive.pitch_min, drive.pitch_max)
	_apply_pose()


## Eigenen Panzer fahren: Fahrmodell rechnen und den Körper (z. B. PlayerAvatar) bewegen, mit
## Schwerkraft und Tempoverlust an Wänden. Dreht den Körper nicht selbst: Die Wannenrichtung steht in
## drive.hull_yaw (bei PlayerAvatar in facing übernehmen). Den Knoten selbst dreht animate()/rotation.
func drive_body(body: CharacterBody3D, delta: float, throttle: float, steer: float, aim_yaw: float, aim_pitch: float) -> void:
	drive.step(delta, throttle, steer, aim_yaw, aim_pitch)
	var v := drive.velocity()
	body.velocity.x = v.x
	body.velocity.z = v.z
	body.velocity.y = 0.0 if body.is_on_floor() else body.velocity.y - GRAVITY * delta
	body.move_and_slide()
	var real := body.get_real_velocity()
	drive.absorb_collision(Vector3(real.x, 0.0, real.z))
	_apply_pose()


## Kollisionsform der Wanne für einen CharacterBody3D (zusätzlich zu dessen eigener Form).
## Beim Aussteigen wieder entfernen (queue_free).
static func make_collision_shape() -> CollisionShape3D:
	var shape := BoxShape3D.new()
	shape.size = HULL_SHAPE
	var col := CollisionShape3D.new()
	col.name = "TankHull"
	col.shape = shape
	col.position = Vector3(0, HULL_SHAPE_Y, 0)
	return col


## Ketten, Laufrollen und Schaukeln aus der Bewegung des Knotens seit dem letzten Aufruf
## (jeden Frame aufrufen, egal ob eigener oder fremder Panzer).
func animate(delta: float) -> void:
	if delta <= 0.0 or _body == null:
		return
	var now := global_transform
	var speed := 0.0
	var turn := 0.0
	if _has_last and now.origin.distance_to(_last_transform.origin) < 6.0:
		var fwd := -now.basis.z
		fwd.y = 0.0
		var moved := now.origin - _last_transform.origin
		speed = moved.dot(fwd.normalized()) / delta if fwd.length() > 0.01 else 0.0
		var old_fwd := -_last_transform.basis.z
		turn = wrapf(atan2(-fwd.x, -fwd.z) - atan2(-old_fwd.x, -old_fwd.z), -PI, PI) / delta
	_last_transform = now
	_has_last = true
	# Ketten: außen schneller als innen in der Kurve
	for side in 2:
		var side_speed := speed + turn * TRACK_X * (1.0 if side == 0 else -1.0)
		_track_offset[side] = fposmod(_track_offset[side] + side_speed * delta, TRACK_LENGTH)
		for k in CLEATS:
			var cleat := _cleats[side * CLEATS + k]
			var z := fposmod(k * TRACK_LENGTH / CLEATS + _track_offset[side], TRACK_LENGTH) - TRACK_LENGTH * 0.5
			cleat.position.z = -z
		for k in 5:
			_wheels[side * 5 + k].rotation.x += side_speed * delta / WHEEL_RADIUS
	# Schaukeln: beim Anfahren/Bremsen nicken, in Kurven zur Seite legen
	var accel := (speed - _last_speed) / delta
	_last_speed = speed
	var goal := Vector2(clampf(accel * 0.006, -0.06, 0.06), clampf(turn * speed * 0.004, -0.05, 0.05))
	_sway = _sway.lerp(goal, 1.0 - exp(-6.0 * delta))
	_body.rotation = Vector3(_sway.x, 0.0, _sway.y)
	if _engine:
		_engine.pitch_scale = lerpf(0.55, 1.0, clampf((absf(speed) + absf(turn) * 2.0) / maxf(drive.max_forward, 1.0), 0.0, 1.0))
	_apply_pose()


## Motorgeräusch (Schleife), wird mit dem Tempo höher (animate()).
func add_engine_sound() -> void:
	if _engine == null:
		_engine = Sfx.attach_loop("kart_leerlauf", self, -9.0, 22.0)


## Schuss: Rohr fährt zurück, Mündungsfeuer.
func fire_fx() -> void:
	if _barrel == null or not is_inside_tree():
		return
	_barrel.position.z = 0.45
	_flash.visible = true
	_flash.scale = Vector3.ONE
	var tween := create_tween()
	tween.tween_property(_flash, "scale", Vector3.ONE * 0.2, 0.09)
	tween.tween_callback(_flash.hide)
	tween.parallel().tween_property(_barrel, "position:z", 0.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Mündung in der Welt (für Leuchtspuren und Effekte).
func muzzle_position() -> Vector3:
	if _barrel == null:
		return global_position + Vector3(0, TURRET_POS.y, 0)
	return _barrel_pivot.global_transform * Vector3(0, 0, -BARREL_LENGTH)


## Wo die Spielfigur in der Luke sitzt (relativ zum Panzer, ohne Schaukeln) und wohin sie schaut.
func seat_position() -> Vector3:
	return TURRET_POS + SEAT_IN_TURRET.rotated(Vector3.UP, drive.turret_yaw)


## Leuchten dieses Panzers an/aus (bleibt auch nach set_skin erhalten).
func set_highlight(on: bool) -> void:
	if on == _highlighted:
		return
	_highlighted = on
	highlight(self, on)


## Grünes Leuchten an/aus für alle Meshes unter node (z. B. „einsteigen möglich“), für jedes Modell.
static func highlight(node: Node, on: bool) -> void:
	var mat := glow_material() if on else null
	for child in node.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).material_overlay = mat


## Gemeinsames Leuchtmaterial (pulsieren lassen über pulse_glow()).
static func glow_material() -> StandardMaterial3D:
	if _glow == null:
		_glow = StandardMaterial3D.new()
		_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glow.albedo_color = Color(0.4, 1.25, 0.45, 0.16)
	return _glow


## Leuchten pulsieren lassen (einmal je Frame aus dem Minispiel, t = Zeit in s).
static func pulse_glow(t: float) -> void:
	glow_material().albedo_color.a = 0.1 + 0.14 * (0.5 + 0.5 * sin(t * 6.0))


func _apply_pose() -> void:
	if _turret:
		_turret.rotation.y = drive.turret_yaw
		_barrel_pivot.rotation.x = drive.barrel_pitch


## Tarnmuster: flache Flecken oben und an den Seiten (feste Saat je Lackierung).
func _paint_pattern(body: Node3D, turret: Node3D) -> void:
	var kind := TankSkins.pattern(skin)
	var colors := TankSkins.spot_colors(skin, color)
	if kind == "" or colors.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(skin)
	if kind == "stripes":
		for k in 7:
			var z := lerpf(-1.6, 1.9, k / 6.0)
			var mat := _mat(colors[0])
			_box(body, Vector3(3.02, 0.47, 0.16), Vector3(0, 1.1, z), mat).rotation.y = 0.25
		for k in 4:
			_box(turret, Vector3(2.02, 0.64, 0.14), Vector3(0, 0, lerpf(-0.7, 0.9, k / 3.0)), _mat(colors[0])).rotation.y = -0.25
		return
	for k in 14:
		var mat := _mat(colors[k % colors.size()])
		var size := Vector3(rng.randf_range(0.5, 1.1), 0.02, rng.randf_range(0.5, 1.2))
		_box(body, size, Vector3(rng.randf_range(-1.1, 1.1), 1.335, rng.randf_range(-1.6, 1.9)), mat).rotation.y = rng.randf() * TAU
	for k in 8:
		var mat := _mat(colors[(k + 1) % colors.size()])
		var side := -1.0 if k % 2 == 0 else 1.0
		_box(body, Vector3(0.02, rng.randf_range(0.25, 0.4), rng.randf_range(0.6, 1.1)),
				Vector3(side * 1.51, 1.1, rng.randf_range(-1.5, 1.8)), mat)
	for k in 6:
		var mat := _mat(colors[k % colors.size()])
		_box(turret, Vector3(rng.randf_range(0.4, 0.8), 0.02, rng.randf_range(0.4, 0.8)),
				Vector3(rng.randf_range(-0.7, 0.7), 0.32, rng.randf_range(-0.7, 0.9)), mat).rotation.y = rng.randf() * TAU


static func _mat(c: Color, unshaded := false) -> StandardMaterial3D:
	var key := "%s|%s" % [c.to_html(), unshaded]
	if _mats.has(key):
		return _mats[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.roughness = 0.7
	if unshaded:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mats[key] = mat
	return mat


static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


static func _cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, sides := 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi
