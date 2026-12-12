extends Camera3D
## Kamera schräg von oben, folgt einer Figur. Mausrad zoomt in Grenzen.

const PITCH := deg_to_rad(55.0)
const DISTANCE := 22.0
const ZOOM_MIN := 0.6
const ZOOM_MAX := 1.4

var target: Node3D
var zoom := 1.0
var _focus := Vector3.ZERO


func _ready() -> void:
	fov = 45.0
	far = 250.0
	_place()


func zoom_by(step: float) -> void:
	zoom = clampf(zoom + step, ZOOM_MIN, ZOOM_MAX)


## Springt sofort zum Ziel (Leertaste, Wiederbelebung).
func snap() -> void:
	if target:
		_focus = target.global_position
	_place()


func _process(delta: float) -> void:
	if target:
		_focus = _focus.lerp(target.global_position, 1.0 - exp(-9.0 * delta))
	_place()


func _place() -> void:
	global_position = _focus + Vector3(0.0, sin(PITCH), cos(PITCH)) * DISTANCE * zoom
	look_at(_focus, Vector3.UP)
