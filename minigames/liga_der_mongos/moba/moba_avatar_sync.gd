extends AvatarSync
## AvatarSync mit Bewegungsprüfung für die Klick-Bewegung (wie br_avatar_sync.gd im Battle Royale):
## Die Bewegung bleibt client-autoritativ, aber der Server nimmt eine gemeldete Position nur an,
## wenn der Champion so weit überhaupt laufen kann. Dafür sammelt jeder Spieler ein Wegstrecken-
## Guthaben an (Tempo × Zeit, gedeckelt), jede Meldung verbraucht es. Sprünge (Funkensprung,
## Wiederbelebung) meldet der Server vorher mit allow_jump() an. Unmögliche Meldungen werden
## verworfen (auch die anderen Clients sehen sie nicht) und der Spieler wird zurückgesetzt.

const SLACK := 1.25
## So viele Sekunden Laufweg darf sich ansammeln (Ruckler, gebündelte Pakete).
const WINDOW := 2.5
const JUMP_TOLERANCE := 3.0
const JUMP_TIME := 2.0
const CORRECT_INTERVAL := 0.5
const MAX_HEIGHT := 3.0

## Nur Server: max_speed(id) -> Meter pro Sekunde, correct(id, Position) setzt den Spieler zurück.
var max_speed: Callable
var correct: Callable
## Begehbare Fläche (x/z) samt etwas Spielraum.
var bounds := Rect2(-1000.0, -1000.0, 2000.0, 2000.0)

var _guard: Dictionary = {}
var _jumps: Dictionary = {}
## Zählt abgelehnte Meldungen (für Tests und das Protokoll).
var rejected := 0


## Nur Server: Ein Sprung nach `to` ist erlaubt (Meldung dort wird angenommen).
func allow_jump(id: int, to: Vector3) -> void:
	_jumps[id] = { "to": to, "until": _now() + JUMP_TIME }


## Zuletzt angenommene Position.
func position_of(id: int) -> Vector3:
	return _latest[id][0] if _latest.has(id) else Vector3.ZERO


func _store_state(id: int, pos: Vector3, facing: float, anim: String, time: float) -> void:
	if NetworkManager.is_server() and not _accept(id, pos, facing):
		return
	super._store_state(id, pos, facing, anim, time)


func _accept(id: int, pos: Vector3, facing: float) -> bool:
	if id == NetworkManager.local_id() or not _latest.has(id):
		return true # der Host spielt direkt
	if not (pos.is_finite() and is_finite(facing)):
		rejected += 1
		return false
	var now := _now()
	var last := position_of(id)
	if not _guard.has(id):
		_guard[id] = { "now": now, "budget": 2.0, "corrected": -10.0 }
	var g: Dictionary = _guard[id]
	var speed: float = max_speed.call(id) if max_speed.is_valid() else PlayerAvatar.SPEED
	g["budget"] = minf(g["budget"] + (now - g["now"]) * speed * SLACK, speed * WINDOW)
	g["now"] = now
	var jump: Dictionary = _jumps.get(id, {})
	if not jump.is_empty() and now <= jump["until"] and _flat(pos, jump["to"]) <= JUMP_TOLERANCE:
		_jumps.erase(id)
		return true
	if absf(pos.y) > MAX_HEIGHT or not bounds.has_point(Vector2(pos.x, pos.z)):
		return _reject(id, g, now, last)
	var step := _flat(pos, last)
	if step > g["budget"]:
		return _reject(id, g, now, last)
	g["budget"] -= step
	return true


func _reject(id: int, g: Dictionary, now: float, last: Vector3) -> bool:
	rejected += 1
	if now - g["corrected"] >= CORRECT_INTERVAL and correct.is_valid():
		g["corrected"] = now
		correct.call(id, last)
	return false


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0
