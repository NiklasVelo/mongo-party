extends AvatarSync
## AvatarSync mit Prüfung: Der Server nimmt eine gemeldete Position nur an, wenn check sie
## erlaubt. Abgelehnte Meldungen sehen auch die anderen Clients nicht.

## Nur Server: check(id, Position, Blickrichtung, Animation, Zeit) -> bool
var check: Callable


func _store_state(id: int, pos: Vector3, facing: float, anim: String, time: float) -> void:
	if NetworkManager.is_server() and check.is_valid() and not check.call(id, pos, facing, anim, time):
		return
	super._store_state(id, pos, facing, anim, time)


## Zuletzt angenommene Position (der Server rechnet damit, nicht mit der geglätteten Figur).
func position_of(id: int) -> Vector3:
	return _latest[id][0] if _latest.has(id) else Vector3.ZERO


## Nur Server: Position festlegen (Absprung, Korrektur).
func force_position(id: int, pos: Vector3) -> void:
	if _latest.has(id):
		_latest[id][0] = pos
		_pending.erase(id)
