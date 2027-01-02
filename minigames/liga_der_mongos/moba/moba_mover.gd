extends RefCounted
## Führt die eigene Figur entlang eines Weges. `direction` ist als `bot_brain` des
## PlayerAvatar eingehängt (Variante A aus dem Plan: keine Änderung am Kern); die Figur läuft
## dadurch genau wie ein Bot, und WASD ist aus.

const MobaPathing := preload("res://minigames/liga_der_mongos/moba/moba_pathing.gd")

const REACHED := 0.2
const SLOW_DOWN_DISTANCE := 0.7

var pathing: MobaPathing
## Controller: läuft geradewegs in diese Richtung (x/z, Länge bis 1), statt einem Weg zu folgen
var stick := Vector2.ZERO
var _waypoints := PackedVector3Array()
var _index := 0


func _init(p_pathing: MobaPathing) -> void:
	pathing = p_pathing


## Neuen Weg zu `to` suchen. Gibt es keinen, bleibt die Figur stehen.
func move_to(from: Vector3, to: Vector3) -> void:
	_waypoints = pathing.find_path(from, to)
	_index = 0


func stop() -> void:
	_waypoints = PackedVector3Array()
	_index = 0


func is_moving() -> bool:
	return _index < _waypoints.size()


func destination() -> Vector3:
	return _waypoints[-1] if not _waypoints.is_empty() else Vector3.ZERO


## Laufrichtung (Weltrichtung x/z, Länge bis 1) für die Figur an pos.
func direction(pos: Vector3) -> Vector2:
	if stick != Vector2.ZERO:
		return stick
	while _index < _waypoints.size():
		var delta := _waypoints[_index] - pos
		var flat := Vector2(delta.x, delta.z)
		var last := _index == _waypoints.size() - 1
		if flat.length() < (REACHED * 0.6 if last else REACHED):
			_index += 1
			continue
		if last:
			return flat.normalized() * clampf(flat.length() / SLOW_DOWN_DISTANCE, 0.25, 1.0)
		return flat.normalized()
	return Vector2.ZERO
