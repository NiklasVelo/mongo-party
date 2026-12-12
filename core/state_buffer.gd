class_name StateBuffer
extends RefCounted
## Gleichmäßiges Abspielen fremder Fahrzeuge (Kart, Seifenkiste): Der Absender stempelt
## jeden Zustand mit seiner eigenen Uhr. Hier wird der Uhrversatz geschätzt (kleinster
## gesehener Versatz = schnellstes Paket, wächst langsam nach) und der Zustand von
## "jetzt - DELAY" zwischen den zwei umgebenden Paketen interpoliert. So zittern die Fahrzeuge
## nicht, auch wenn Pakete unregelmäßig ankommen oder der Server sie gebündelt weiterleitet.
## Läuft der Puffer leer, wird bis zu MAX_EXTRAPOLATE weitergerechnet.

const DELAY := 0.12
const MAX_EXTRAPOLATE := 0.25
const MAX_ITEMS := 40

var _items: Array = [] # [zeit, position, gier, daten]
var _offset := INF


static func clock() -> float:
	return Time.get_ticks_usec() / 1000000.0


## now nur für Tests (feste Uhr)
func push(time: float, pos: Vector3, yaw: float, data: Variant = null, now := -1.0) -> void:
	var off := (clock() if now < 0.0 else now) - time
	# kleinster Versatz gewinnt; langsam nachwachsen lassen (Uhrdrift, Neustart)
	_offset = minf(_offset + 0.0004, off)
	if not _items.is_empty() and time <= float(_items[-1][0]):
		return
	_items.append([time, pos, yaw, data])
	if _items.size() > MAX_ITEMS:
		_items.pop_front()


func is_empty() -> bool:
	return _items.is_empty()


## [position, gier, daten] zur Abspielzeit; leer, wenn noch nichts da ist.
func sample(now := -1.0) -> Array:
	if _items.is_empty():
		return []
	var t := (clock() if now < 0.0 else now) - _offset - DELAY
	while _items.size() > 2 and float(_items[1][0]) <= t:
		_items.pop_front()
	var a: Array = _items[0]
	if _items.size() == 1 or t <= float(a[0]):
		return [a[1], a[2], a[3]]
	var b: Array = _items[1]
	var ta := float(a[0])
	var tb := float(b[0])
	if t >= tb:
		var vel: Vector3 = (b[1] - a[1]) / maxf(tb - ta, 0.001)
		return [b[1] + vel * minf(t - tb, MAX_EXTRAPOLATE), b[2], b[3]]
	var f := (t - ta) / maxf(tb - ta, 0.001)
	return [(a[1] as Vector3).lerp(b[1], f), lerp_angle(float(a[2]), float(b[2]), f), b[3]]
