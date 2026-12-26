extends RefCounted
## Nur Server: Kann eine Figur seit ihrer letzten Meldung wirklich so weit gekommen sein? (Task 3276, AvatarSync.limit_movement)
##
## Jeder Spieler sammelt Weg an: erlaubtes Tempo mal Zeit, höchstens für WINDOW Sekunden; jede Meldung verbraucht ihn. Kurze
## Aussetzer und Pakete in Schüben bleiben so folgenlos. Nach einem langen Aussetzer reicht der Vorrat nicht: Die Meldung
## gilt nicht, und der Spieler wird an seine letzte gültige Stelle gesetzt. Sprünge, die der Server selbst auslöst
## (Neueinstieg, neuer Durchgang), meldet das Minispiel vorher mit allow_jump() an.

## Spielraum auf das Tempo (Schräglauf an Kanten, schwankende Uhr)
const SLACK := 1.25
## So viele Sekunden Weg sammeln sich höchstens an.
const WINDOW := 1.0
## Steigen (Sprung 8 m/s) und fallen, m/s
const UP := 12.0
const DOWN := 45.0
## Angemeldeter Sprung: So nah am Ziel gilt er, und so lange (s) darf sich der Spieler noch vom alten Platz melden.
const JUMP_NEAR := 3.0
const JUMP_TIME := 3.0
## Höchstens so oft (s) wird zurückgesetzt.
const CORRECT_EVERY := 0.5

## speed(id) -> größtes waagerechtes Tempo in m/s
var speed: Callable
## Zusätzlicher Vorrat in Metern (Schubdüse, Rückstoß)
var extra := 0.0
## Abgelehnte Meldungen (für Tests und Log)
var rejected := 0

var _budget: Dictionary = {} # ID -> { "now", "side", "up", "down", "corrected" }
var _jumps: Dictionary = {} # ID -> { "to", "until" }


func _init(p_speed: Callable, p_extra := 0.0) -> void:
	speed = p_speed
	extra = p_extra


func allow_jump(id: int, to: Vector3, now: float) -> void:
	_jumps[id] = { "to": to, "until": now + JUMP_TIME }


func forget(id: int) -> void:
	_budget.erase(id)
	_jumps.erase(id)


## Der Server selbst stand: In der Zeit konnte niemand etwas melden, alle Pakete kommen jetzt auf einmal.
func forgive(seconds: float) -> void:
	for id: int in _budget:
		var b: Dictionary = _budget[id]
		b["side"] += float(speed.call(id)) * SLACK * seconds
		b["up"] += UP * seconds
		b["down"] += DOWN * seconds


## Darf der Spieler jetzt bei pos sein? Leer: ja. Sonst [Stelle, an der er bleibt].
func check(id: int, last: Vector3, pos: Vector3, now: float) -> Array:
	var side := float(speed.call(id)) * SLACK
	var full := { "side": side * WINDOW + extra, "up": UP * WINDOW, "down": DOWN * WINDOW }
	if not _budget.has(id):
		_budget[id] = full.merged({ "now": now, "corrected": -100.0 })
	var b: Dictionary = _budget[id]
	var dt := maxf(0.0, now - float(b["now"]))
	b["now"] = now
	for part: Array in [["side", side], ["up", UP], ["down", DOWN]]:
		b[part[0]] = maxf(b[part[0]], minf(b[part[0]] + dt * float(part[1]), full[part[0]]))
	if _jumps.has(id):
		var jump: Dictionary = _jumps[id]
		if _flat(jump["to"], pos) <= JUMP_NEAR + float(full["side"]) and absf(pos.y - jump["to"].y) <= JUMP_NEAR + float(full["up"]) \
				and (_flat(jump["to"], pos) <= JUMP_NEAR or not _reach(b, last, pos)):
			_jumps.erase(id)
			b.merge(full, true)
			return []
		if now > float(jump["until"]): # hätte längst dort sein müssen
			_jumps.erase(id)
			last = jump["to"]
	if _reach(b, last, pos):
		b["side"] -= _flat(last, pos)
		b["up"] -= maxf(0.0, pos.y - last.y)
		b["down"] -= maxf(0.0, last.y - pos.y)
		return []
	rejected += 1
	return [_jumps[id]["to"] if _jumps.has(id) else last]


## Soll dem Spieler jetzt gesagt werden, dass er zurück muss? (nicht bei jeder Meldung)
func may_correct(id: int, now: float) -> bool:
	if now - float(_budget[id]["corrected"]) < CORRECT_EVERY:
		return false
	_budget[id]["corrected"] = now
	return true


func _reach(b: Dictionary, last: Vector3, pos: Vector3) -> bool:
	return _flat(last, pos) <= float(b["side"]) and pos.y - last.y <= float(b["up"]) and last.y - pos.y <= float(b["down"])


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
