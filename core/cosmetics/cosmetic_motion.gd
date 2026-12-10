extends Node3D
## Bewegliche Gruppe einer Kosmetik: wippt gefedert mit (Zöpfe, Bart) oder dreht sich
## (Propeller). Nur Optik, jeder Rechner rechnet für sich.

## Stärke des Wippens (0 = aus, negativ = neigt sich andersherum, für stehende Ohren).
@export var swing := 0.0
## Drehung um die Hochachse in Grad pro Sekunde.
@export var spin := 0.0

const STIFFNESS := 90.0
const DAMPING := 9.0
const MAX_ANGLE := 0.6

var _last := Vector3.ZERO
var _has_last := false
var _angle := Vector2.ZERO # x: vor/zurück, y: seitlich
var _speed := Vector2.ZERO
var _time := randf() * 10.0


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_has_last = false
		return
	if spin != 0.0:
		rotate_y(deg_to_rad(spin) * delta)
		return
	_time += delta
	var now := global_position
	var velocity := Vector3.ZERO
	if _has_last and delta > 0.0:
		velocity = (now - _last) / delta
		if velocity.length() > 40.0: # Teleport
			velocity = Vector3.ZERO
	_last = now
	_has_last = true
	# Geschwindigkeit aus Sicht des Kopfes: Beim Vorwärtslaufen (-Z) hängen Zöpfe nach hinten,
	# beim Fallen fliegen sie nach außen.
	var local := (get_parent() as Node3D).global_basis.orthonormalized().inverse() * velocity
	var side := signf(position.x) if absf(position.x) > 0.05 else 0.0
	var target := Vector2(
			local.z * 0.045 + sin(_time * 2.1) * 0.03,
			-local.x * 0.045 + side * clampf(-local.y * 0.05, -0.1, 0.5) + sin(_time * 1.6) * 0.02)
	target = target.clampf(-MAX_ANGLE, MAX_ANGLE)
	var dt := minf(delta, 0.033)
	_speed += ((target - _angle) * STIFFNESS - _speed * DAMPING) * dt
	_angle = (_angle + _speed * dt).clampf(-MAX_ANGLE, MAX_ANGLE)
	rotation = Vector3(_angle.x, 0.0, _angle.y) * swing
