extends Node3D
## Ego-Ansicht des Kar98k (alle Sniper-Modi): Gewehr mit beiden Händen vor der Kamera.
## Folgt einer BoltAction: Rückstoß, rechte Hand repetiert am Kammerstängel, Hülsen fliegen
## heraus, beim Nachladen wird das Gewehr gekantet und jede Patrone einzeln ins Magazin gedrückt.
## Zum Zielen hebt sich das Gewehr ans Auge, danach übernimmt das Zielfernrohr-Bild.
##
## Einbau: als Kind der Ego-Kamera, setup(Spielerfarbe, Effekt-Knoten), dann jedes Bild
## update(...). camera_kick/camera_roll zur Kameradrehung addieren, scope_offset() an das
## Zielfernrohr-Bild geben.

const Kar98k := preload("res://minigames/shared/kar98k.gd")
const BoltAction := preload("res://minigames/shared/bolt_action.gd")
const EjectedCase := preload("res://minigames/shared/ejected_case.gd")

## Gewehr in Hüftanschlag (rechts unten) und im Anschlag (Okular direkt vor dem Auge)
const HIP := Vector3(0.16, -0.17, -0.42)
const AIM := Vector3(0.0, -Kar98k.SCOPE_HEIGHT, -Kar98k.EYEPIECE_Z - 0.07)
## Ab so viel Anschlag zeigt das Spiel das Zielfernrohr-Bild
const SCOPE_SHOWN := 0.85
const AIM_TIME := 0.2

var model: Kar98k
## Kamera-Rückstoß (Bogenmaß), klingt von selbst ab: zur Kameradrehung addieren
var camera_kick := 0.0
var camera_roll := 0.0
## 0 = Hüfte, 1 = im Anschlag
var aim_blend := 0.0

var _effects: Node3D
var _recoil := 0.0
var _bob_time := 0.0
var _load_blend := 0.0
var _bolt_blend := 0.0
var _hand_r: MeshInstance3D
var _hand_l: MeshInstance3D
var _arm_r: MeshInstance3D
var _arm_l: MeshInstance3D


func setup(color: Color, effects: Node3D) -> void:
	_effects = effects
	model = Kar98k.new(true)
	add_child(model)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = color
	skin.roughness = 0.85
	_hand_r = _block(Vector3(0.045, 0.05, 0.065), skin, model)
	_hand_l = _block(Vector3(0.055, 0.05, 0.08), skin, model)
	_arm_r = _block(Vector3(0.045, 0.045, 1.0), skin, self)
	_arm_l = _block(Vector3(0.045, 0.045, 1.0), skin, self)
	position = HIP


## Zielfernrohr-Bild zeigen? (Gewehr ist dann ausgeblendet)
func scoped_view() -> bool:
	return aim_blend >= SCOPE_SHOWN


## Verschiebung des Zielfernrohr-Bilds in Pixeln (Rückstoß, Repetieren im Anschlag).
func scope_offset(height: float) -> Vector2:
	return Vector2(_bolt_blend * 0.02, _recoil * 0.09 + _bolt_blend * 0.03) * height


## Ein Bild weiter. bolt: Zustand des Gewehrs (Ereignisse werden hier verbraucht),
## aiming: Spieler will zielen, speed: Laufgeschwindigkeit, ground_y: Boden für Hülsen.
func update(delta: float, bolt: BoltAction, aiming: bool, speed: float, ground_y: float) -> void:
	for event in bolt.take_events():
		_on_event(event, ground_y)
	var pose := bolt.pose()
	model.set_bolt(pose.x, pose.y)
	var open := bolt.phase == BoltAction.Phase.LOAD or (pose.y > 0.6)
	model.set_magazine(bolt.mag > 0, open)
	model.set_loading(pose.z if bolt.phase == BoltAction.Phase.LOAD else -1.0)
	# Anteile: Hand am Kammerstängel, Gewehr zum Laden gekantet
	var on_bolt := bolt.phase != BoltAction.Phase.READY and not (
			bolt.phase == BoltAction.Phase.RECOIL and bolt.progress() < 0.45)
	var loading := bolt.is_loading() and bolt.phase in [BoltAction.Phase.PULL, BoltAction.Phase.LOAD]
	_bolt_blend = _approach(_bolt_blend, 1.0 if on_bolt else 0.0, delta, 0.08)
	_load_blend = _approach(_load_blend, 1.0 if loading else 0.0, delta, 0.15)
	aim_blend = move_toward(aim_blend, 1.0 if aiming and not loading else 0.0, delta / AIM_TIME)
	_recoil = move_toward(_recoil, 0.0, delta * 3.2)
	camera_kick = lerpf(camera_kick, 0.0, 1.0 - exp(-10.0 * delta))
	camera_roll = lerpf(camera_roll, 0.0, 1.0 - exp(-8.0 * delta))
	if speed > 0.5:
		_bob_time += delta * speed * 1.6
	_place(delta, speed)
	_place_hands(bolt, pose)


func _on_event(event: StringName, ground_y: float) -> void:
	match event:
		&"shot":
			_recoil = 1.0
			camera_kick = 0.045
			camera_roll = randf_range(-0.012, 0.012)
		&"lift":
			Sfx.play("kammer_auf", -7.0, 0.04)
		&"push":
			Sfx.play("kammer_zu", -7.0, 0.04)
		&"eject_case":
			_eject(true, ground_y)
		&"eject_round":
			_eject(false, ground_y)
		&"round_in":
			Sfx.play("patrone", -5.0, 0.06)
		&"dry":
			Sfx.play("patrone", -12.0, 0.0, null, 1.6)


func _place(delta: float, speed: float) -> void:
	var a := aim_blend * aim_blend * (3.0 - 2.0 * aim_blend)
	var bob_amount := 0.012 * (1.0 - a * 0.8) * clampf(speed / 4.0, 0.0, 1.0)
	var bob := Vector3(sin(_bob_time) * bob_amount, -absf(cos(_bob_time)) * bob_amount, 0)
	var pos := HIP.lerp(AIM, a) + bob
	var rot := Vector3(0, 0.02 * (1.0 - a), 0)
	# Rückstoß: zurück in die Schulter, Mündung steigt
	pos.z += 0.075 * _recoil
	rot.x += 0.2 * _recoil
	# Repetieren: leicht kanten und absenken; Laden: deutlich kanten, näher heran
	pos += Vector3(-0.01, -0.012, 0.01) * _bolt_blend * (1.0 - a)
	rot.z += 0.12 * _bolt_blend * (1.0 - a)
	pos += Vector3(-0.1, 0.02, 0.04) * _load_blend
	rot += Vector3(0.12, 0.12, 0.95) * _load_blend
	var k := 1.0 - exp(-22.0 * delta) if delta > 0.0 else 1.0
	position = position.lerp(pos, k)
	rotation = rotation.lerp(rot, k)


## Rechte Hand am Griff bzw. am Kammerstängel / an der Patrone, linke am Vorderschaft.
func _place_hands(bolt: BoltAction, pose: Vector3) -> void:
	var grip := Vector3(0.0, -0.06, 0.2)
	var target := grip
	if bolt.phase == BoltAction.Phase.LOAD:
		target = model.loading_round.position + Vector3(0.045, 0.02, 0.045)
	else:
		target = model.to_local(model.knob.global_position) + Vector3(0.018, -0.01, 0.012)
	_hand_r.position = grip.lerp(target, _bolt_blend)
	_hand_r.rotation = Vector3(-0.3 * _bolt_blend, 0, -0.5 * pose.x * _bolt_blend)
	_hand_l.position = Vector3(0.0, -0.048, -0.2)
	# Schultern liegen fest unter der Kamera (nicht mit dem Gewehr gekantet)
	var camera := get_parent() as Node3D
	var shoulder_r := to_local(camera.to_global(Vector3(0.3, -0.5, 0.2))) if camera else Vector3(0.3, -0.5, 0.2)
	var shoulder_l := to_local(camera.to_global(Vector3(-0.15, -0.55, 0.0))) if camera else Vector3(-0.15, -0.55, 0.0)
	_stretch(_arm_r, to_local(_hand_r.global_position), shoulder_r)
	_stretch(_arm_l, to_local(_hand_l.global_position), shoulder_l)


## Unterarm als Quader von der Hand nach hinten unten (aus dem Bild heraus).
func _stretch(arm: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	arm.position = (from + to) / 2.0
	arm.basis = Basis.looking_at(to - from, Vector3.UP) * Basis.from_scale(Vector3(1, 1, length))


func _eject(spent: bool, ground_y: float) -> void:
	if _effects == null or not is_inside_tree():
		return
	var case := EjectedCase.new(spent)
	var side := global_basis
	case.velocity = side * Vector3(randf_range(1.6, 2.2), randf_range(1.6, 2.2), randf_range(-0.1, 0.4))
	case.ground_y = ground_y
	_effects.add_child(case)
	case.global_position = model.to_global(Kar98k.EJECTION_PORT)
	case.global_basis = model.global_basis.orthonormalized()


func _block(size: Vector3, mat: Material, parent: Node3D) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


func _approach(value: float, target: float, delta: float, time: float) -> float:
	return move_toward(value, target, delta / time)
