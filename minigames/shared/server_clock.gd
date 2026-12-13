extends RefCounted
## Schätzt auf einem Client die Uhr des Servers (s). Der Client fragt ab und zu nach der
## Serverzeit; die schnellste der letzten Antworten zählt, der halbe Hin- und Rückweg wird
## dazugerechnet. Korrekturen fließen langsam ein, damit nichts springt.

const MAX_SAMPLES := 8
const SLEW := 0.05 # so viele Sekunden pro Sekunde wird nachgestellt
const JUMP := 0.25 # größere Fehler sofort

var _offset := 0.0
var _target := 0.0
var _samples: Array = [] # [Hin- und Rückweg, Versatz]; kein Vector2, das hat nur 32 Bit


static func local() -> float:
	return Time.get_ticks_usec() / 1000000.0


## Grober Anfangswert aus einer Nachricht des Servers, bis die erste Antwort da ist.
func guess(server_time: float, received: float) -> void:
	if _samples.is_empty():
		_offset = server_time - received
		_target = _offset


func add_sample(sent: float, server_time: float, received: float) -> void:
	var trip := received - sent
	if not is_finite(sent) or not is_finite(server_time) or trip < 0.0 or trip > 2.0:
		return
	var first := _samples.is_empty()
	_samples.append([trip, server_time + trip / 2.0 - received])
	if _samples.size() > MAX_SAMPLES:
		_samples.pop_front()
	var best: Array = _samples[0]
	for sample: Array in _samples:
		if sample[0] < best[0]:
			best = sample
	_target = best[1]
	if first or absf(_target - _offset) > JUMP:
		_offset = _target


## Genug Antworten für eine gute Schätzung?
func is_settled() -> bool:
	return _samples.size() >= MAX_SAMPLES


func tick(delta: float) -> void:
	_offset = move_toward(_offset, _target, delta * SLEW)


func now(local_time: float) -> float:
	return local_time + _offset
