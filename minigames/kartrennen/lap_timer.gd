extends RefCounted
## Misst auf dem Server die Zeit jeder einzelnen Runde eines Spielers, von Ziellinie zu Ziellinie.
## Es zählt nur eine ganze Runde: alle Abschnitte der Reihe nach und immer innerhalb der
## Begrenzung. Wer rückwärts über die Linie fährt, fängt beim nächsten Überfahren neu an.

const Track := preload("res://minigames/kartrennen/track.gd")

const SECTORS := 8
## So weit darf man von der Mittellinie weg sein (etwas Luft hinter der Begrenzung)
const MAX_DISTANCE := Track.LIMIT + 2.0

var _track: Track
var _start: Dictionary = {} # Spieler -> Beginn der laufenden Runde; fehlt = keine gültige Runde
var _next: Dictionary = {} # Spieler -> Abschnitt, der als Nächstes kommen muss


func _init(track: Track) -> void:
	_track = track


## Neue Position (Stützpunkte vorher und jetzt, Uhrzeit in s). Liefert die Rundenzeit, wenn
## damit gerade eine gültige Runde fertig ist, sonst 0.
func update(id: int, old_idx: int, idx: int, pos: Vector2, now: float) -> float:
	var n := _track.count()
	if pos.distance_to(_track.points[idx]) > MAX_DISTANCE:
		_start.erase(id)
		return 0.0
	if old_idx > n * 0.75 and idx < n * 0.25: # vorwärts über die Linie
		var time := 0.0
		if _start.has(id) and _next[id] == SECTORS:
			time = now - float(_start[id])
		_start[id] = now
		_next[id] = 1
		return time
	if not _start.has(id):
		return 0.0
	var sector := idx * SECTORS / n
	if old_idx < n * 0.25 and idx > n * 0.75 or sector > _next[id]: # rückwärts oder abgekürzt
		_start.erase(id)
	elif sector == _next[id]:
		_next[id] += 1
	return 0.0
