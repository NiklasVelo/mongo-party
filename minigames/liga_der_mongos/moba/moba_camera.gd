extends Camera3D
## Kamera schräg von oben, folgt einer Figur. Mausrad zoomt in Grenzen. Dazu Erschütterungen (shake) und eine ruhige
## Fahrt zu einer Stelle, die gerade alle sehen sollen (look_to, z. B. der zerbrechende Kern).

const PITCH := deg_to_rad(55.0)
const DISTANCE := 22.0
const ZOOM_MIN := 0.6
const ZOOM_MAX := 1.4
## Weiter weg spürt man nichts mehr (m).
const SHAKE_REACH := 20.0
const SHAKE_FADE := 5.0

var target: Node3D
var zoom := 1.0
var _focus := Vector3.ZERO
var _shake := 0.0
var _time := 0.0
var _spot := Vector3.INF
var _spot_zoom := 1.0


func _ready() -> void:
	fov = 45.0
	far = 250.0
	_place()


func zoom_by(step: float) -> void:
	zoom = clampf(zoom + step, ZOOM_MIN, ZOOM_MAX)


## Springt sofort zum Ziel (Leertaste, Wiederbelebung).
func snap() -> void:
	if target and not _spot.is_finite():
		_focus = target.global_position
	_place()


## Erschütterung an einer Stelle; power 1 = kräftiger Einschlag.
func shake(at: Vector3, power: float) -> void:
	var near := 1.0 - Vector2(at.x - _focus.x, at.z - _focus.z).length() / SHAKE_REACH
	if near > 0.0:
		_shake = minf(1.6, maxf(_shake, power * near))


## Fährt zu einer Stelle und bleibt dort (bis zum Ende der Runde).
func look_to(at: Vector3, p_zoom := 0.8) -> void:
	_spot = Vector3(at.x, 0.0, at.z)
	_spot_zoom = p_zoom


func _process(delta: float) -> void:
	_time += delta
	_shake = maxf(0.0, _shake - _shake * SHAKE_FADE * delta - 0.05 * delta)
	if _spot.is_finite():
		_focus = _focus.lerp(_spot, 1.0 - exp(-3.5 * delta))
		zoom = lerpf(zoom, _spot_zoom, 1.0 - exp(-2.5 * delta))
	elif target:
		_focus = _focus.lerp(target.global_position, 1.0 - exp(-9.0 * delta))
	_place()


func _place() -> void:
	global_position = _focus + Vector3(0.0, sin(PITCH), cos(PITCH)) * DISTANCE * zoom
	look_at(_focus, Vector3.UP)
	if _shake > 0.01:
		h_offset = sin(_time * 47.0) * 0.16 * _shake
		v_offset = cos(_time * 39.0) * 0.16 * _shake
	else:
		h_offset = 0.0
		v_offset = 0.0
