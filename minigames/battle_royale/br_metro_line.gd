extends RefCounted
## U-Bahn von Mongo Royale: Strecke, Haltestellen und Fahrplan. Reine Rechnung ohne Szene, überall gleich: Wo ein Zug steht und
## ob seine Türen offen sind, folgt allein aus der Spieluhr. Wer später dazukommt, sieht den Zug also gleich richtig.
##
## Die Linie ist ein Ring durch alle sechs Orte mit zwei Gleisen, je Richtung fährt ein Zug (rechts). Lage auf der Strecke: s in Metern
## ab der Mitte der ersten Haltestelle. Quer dazu u: nach rechts in Richtung wachsender s.
## Haltestellen haben eine eigene Achse (v längs, u quer, auf dem 2-m-Raster des Geländes, damit die Treppenlöcher passen).

## Bahnsteig, Gleisbett, Decke der Haltestellen und der Tunnel (y)
const PLATFORM := -6.2
const BED := -7.3
const CEILING := -1.6
const TUNNEL_TOP := -3.3
const RADIUS := 26.0
## Halbe Länge einer Haltestelle
const HALF_HALL := 18.0
## Abstand der Gleise von der Mitte: im Tunnel und am Mittelbahnsteig
const TRACK := 2.1
const TRACK_ISLAND := 4.55
const RAMP := 16.0 # auf so vielen Metern laufen die Gleise auseinander
const SIDE_ROOM := 1.9 # von der Gleismitte bis zur Tunnelwand
const EDGE := 1.55 # von der Gleismitte bis zur Bahnsteigkante

enum Kind { SIDE, ISLAND, MAIN }

## stairs: [Mitte quer (u), Richtung nach oben (v), Abstand des Fußes von der Mitte]. axis: v zeigt nach +x (0) oder +z (1).
## way: In dieser Richtung von v wächst s.
const STATIONS: Array[Dictionary] = [
	{ "place": "town", "kind": Kind.MAIN, "at": Vector2(0, 0), "axis": 0, "way": 1, "stairs": [[0.0, 1.0, 2.0], [0.0, -1.0, 2.0]] },
	{ "place": "harbor", "kind": Kind.SIDE, "at": Vector2(101, 48), "axis": 1, "way": -1, "stairs": [[-7.0, 1.0, 0.0], [7.0, 1.0, 0.0]] },
	{ "place": "mountain", "kind": Kind.SIDE, "at": Vector2(85, -32), "axis": 1, "way": -1, "stairs": [[-7.0, 1.0, 0.0], [7.0, 1.0, 0.0]] },
	{ "place": "lake", "kind": Kind.ISLAND, "at": Vector2(28, -88), "axis": 0, "way": -1, "stairs": [[0.0, -1.0, 0.0]] },
	{ "place": "forest", "kind": Kind.SIDE, "at": Vector2(-72, -45), "axis": 0, "way": -1, "stairs": [[-7.0, -1.0, 0.0], [7.0, -1.0, 0.0]] },
	{ "place": "western", "kind": Kind.ISLAND, "at": Vector2(-62, 58), "axis": 1, "way": -1, "stairs": [[0.0, 1.0, 0.0]] },
]
## Bögen nach jeder Haltestelle: Drehsinn beim Verlassen und vor der nächsten
const TURNS: Array = [[1, -1], [-1, 1], [-1, -1], [-1, 1], [-1, -1], [1, 1]]

const STAIR_RUN := 12.0
const STAIR_WIDE := 3.2
const HOLE_WIDE := 4.0
const HOLE_LONG := 10.0
## Halbe Breite der Halle je Art
const HALL_WIDE: Array[float] = [8.6, 6.45, 15.8]
## Bahnsteige je Art: [[u von, u bis], ...]
const PLATFORMS: Array = [[[-8.6, -3.65], [3.65, 8.6]], [[-3.0, 3.0]], [[-3.0, 3.0], [-9.4, -6.1], [6.1, 9.4]]]
## Hauptbahnhof: Gleise, die STUB Meter hinter der Halle enden (nur Kulisse), auf beiden Seiten
const DEAD_TRACKS: Array[float] = [10.95, 14.05]
const STUB := 12.0

# --- Züge ---
const TRAINS := 2
const WAGONS := 3
const PITCH := 10.5
const BOGIE := 3.6
const RAIL_STEP := 0.5
const SPEED := 18.0
const ACCEL := 4.2
const DWELL := 9.5
## Im Halt, Sekunden nach dem Anhalten: Türen öffnen, Warnton, Türen schließen; so lange sind sie unterwegs
const OPEN_AT := 0.7
const WARN_AT := 6.2
const CLOSE_AT := 7.4
const DOOR_TIME := 0.7

enum Step { DRIVE, BRAKE, STOPPED, OPEN, WARN, SHUT }

var length := 0.0
## s je Haltestelle
var stops: Array[float] = []
## Fahrplan je Richtung: [[Haltestelle, Ankunft, Abfahrt], ...] und Umlaufzeit
var plans: Array = []
var period := 0.0

var _rails := {} # Richtung -> [Punkte, Länge bis dorthin]
var _parts: Array = [] # [s von, Länge, Anfang, Winkel, Krümmung]


func _init() -> void:
	_build_path()
	_build_rails()
	for way: int in [1, -1]:
		var plan: Array = []
		var t := 0.0
		for i in STATIONS.size():
			var stop := posmod(i * way, STATIONS.size())
			plan.append([stop, t, t + DWELL])
			t += DWELL + _drive_time(leg_length(stop, way))
		period = t
		plans.append(plan)


# --- Strecke ------------------------------------------------------------------------------------------

## So weit ist die Strecke neben der Mitte einer Haltestelle gerade.
static func hall_reach(stop: int) -> float:
	return 33.0 if STATIONS[stop]["kind"] == Kind.MAIN else HALF_HALL + 2.0


## Richtung wachsender s an einer Haltestelle (Winkel in der Ebene x/z).
static func heading(stop: int) -> float:
	return (0.0 if STATIONS[stop]["axis"] == 0 else PI / 2.0) + (0.0 if STATIONS[stop]["way"] == 1 else PI)


## Mitten der Haltestellen verbinden: gerade hinaus, Bogen, Gerade, Bogen, gerade hinein.
func _build_path() -> void:
	for i in STATIONS.size():
		var next := (i + 1) % STATIONS.size()
		var a := heading(i)
		var b := heading(next)
		stops.append(length)
		var p := _add_part(STATIONS[i]["at"], a, 0.0, hall_reach(i))
		var q: Vector2 = STATIONS[next]["at"] - Vector2.from_angle(b) * hall_reach(next)
		var sa: int = TURNS[i][0]
		var sb: int = TURNS[i][1]
		var ca := p + Vector2(-sin(a), cos(a)) * RADIUS * sa
		var cb := q + Vector2(-sin(b), cos(b)) * RADIUS * sb
		var way := cb - ca
		var middle := way.angle()
		var straight := way.length()
		if sa != sb:
			middle += sa * asin(2.0 * RADIUS / straight)
			straight = sqrt(straight * straight - 4.0 * RADIUS * RADIUS)
		p = _add_part(p, a, sa / RADIUS, RADIUS * fposmod(sa * (middle - a), TAU))
		p = _add_part(p, middle, 0.0, straight)
		p = _add_part(p, middle, sb / RADIUS, RADIUS * fposmod(sb * (b - middle), TAU))
		_add_part(p, b, 0.0, hall_reach(next))


func _add_part(from: Vector2, angle: float, bend: float, long: float) -> Vector2:
	_parts.append([length, long, from, angle, bend])
	length += long
	return _on_part(_parts[-1], long)[0]


static func _on_part(part: Array, d: float) -> Array:
	var angle: float = part[3] + part[4] * d
	if part[4] == 0.0:
		return [part[2] + Vector2.from_angle(angle) * d, angle]
	var r: float = 1.0 / part[4]
	return [part[2] + Vector2(sin(angle) - sin(part[3]), cos(part[3]) - cos(angle)) * r, angle]


## Punkt auf der Mitte der Strecke: [Vector2(x, z), Winkel].
func at(s: float) -> Array:
	s = fposmod(s, length)
	for part: Array in _parts:
		if s <= part[0] + part[1]:
			return _on_part(part, s - part[0])
	return _on_part(_parts[-1], s - _parts[-1][0])


## Weg von der Haltestelle bis s, der kürzere (negativ: davor).
func from_stop(stop: int, s: float) -> float:
	return fposmod(s - stops[stop] + length / 2.0, length) - length / 2.0


## Abstand der Gleise von der Mitte an dieser Stelle.
func track_offset(s: float) -> float:
	var result := TRACK
	for i in STATIONS.size():
		if STATIONS[i]["kind"] != Kind.SIDE:
			var away := absf(from_stop(i, s))
			result = maxf(result, lerpf(TRACK_ISLAND, TRACK, smoothstep(0.0, 1.0, (away - HALF_HALL - 2.0) / RAMP)))
	return result


## Punkt neben der Mitte (u nach rechts).
func beside(s: float, u: float) -> Vector2:
	var p := at(s)
	return p[0] + Vector2(-sin(p[1]), cos(p[1])) * u


## Weg von einer Haltestelle zur nächsten in dieser Richtung.
func leg_length(stop: int, way: int) -> float:
	return fposmod((stops[posmod(stop + way, STATIONS.size())] - stops[stop]) * way, length)


# --- Fahrplan --------------------------------------------------------------------------------------------

static func _drive_time(d: float) -> float:
	return d / SPEED + SPEED / ACCEL


## Weg nach t Sekunden Fahrt über d Meter: [Meter, Tempo].
static func _driven(d: float, t: float) -> Array:
	var ramp := SPEED / ACCEL
	var whole := _drive_time(d)
	if t < ramp:
		return [ACCEL * t * t / 2.0, ACCEL * t]
	if t > whole - ramp:
		var left := maxf(0.0, whole - t)
		return [d - ACCEL * left * left / 2.0, ACCEL * left]
	return [SPEED * (t - ramp / 2.0), SPEED]


## Richtung des Zuges: 1 (wachsende s) oder -1.
static func way_of(train: int) -> int:
	return 1 if train % 2 == 0 else -1


func _plan(train: int) -> Array:
	return plans[0 if way_of(train) == 1 else 1]


## Zeit im Umlauf dieses Zuges. Versetzt, sonst stünden beide immer zugleich in der Stadt.
func _time(train: int, t: float) -> float:
	return fposmod(t + 30.0 + train * period * 0.43, period)


## Alles über einen Zug zur Zeit t: "s", "speed", "stop" (hier oder als Nächstes), "step" (Step), "held" (Sekunden im Halt,
## -1 = fährt), "door" (0 zu bis 1 offen), "eta" (Sekunden bis zur Ankunft, im Halt 0).
func train_at(train: int, t: float) -> Dictionary:
	var way := way_of(train)
	var plan := _plan(train)
	var time := _time(train, t)
	for i in plan.size():
		var arrive: float = plan[i + 1][1] if i + 1 < plan.size() else period
		if time >= arrive:
			continue
		var stop: int = plan[i][0]
		var held: float = time - plan[i][1]
		if held < DWELL:
			var door := clampf((held - OPEN_AT) / DOOR_TIME, 0.0, 1.0) * (1.0 - clampf((held - CLOSE_AT) / DOOR_TIME, 0.0, 1.0))
			var step := Step.STOPPED if held < OPEN_AT else Step.OPEN if held < WARN_AT else Step.WARN if held < CLOSE_AT else Step.SHUT
			return { "s": stops[stop], "speed": 0.0, "stop": stop, "step": step, "held": held, "door": door, "eta": 0.0 }
		var driven := _driven(leg_length(stop, way), held - DWELL)
		return { "s": fposmod(stops[stop] + way * driven[0], length), "speed": driven[1], "stop": plan[(i + 1) % plan.size()][0],
				"step": Step.BRAKE if arrive - time < SPEED / ACCEL else Step.DRIVE, "held": -1.0, "door": 0.0, "eta": arrive - time }
	return {}


## Sekunden, bis dieser Zug an der Haltestelle ankommt (0 = steht dort).
func wait_for(train: int, stop: int, t: float) -> float:
	var time := _time(train, t)
	for entry: Array in _plan(train):
		if entry[0] == stop:
			return 0.0 if time >= entry[1] and time < entry[2] else fposmod(entry[1] - time, period)
	return 0.0


## Lage eines Wagens (0 vorn): Boden in Höhe des Bahnsteigs, -Z zeigt in Fahrtrichtung.
func wagon_transform(train: int, wagon: int, s: float) -> Transform3D:
	var way := way_of(train)
	# Abstände auf dem eigenen Gleis messen: Innen im Bogen ist es kürzer als die Mitte, sonst schöben sich die Wagen ineinander
	var middle := _to_rail(s, way) + way * ((WAGONS - 1) / 2.0 - wagon) * PITCH
	var front := _on_rail(middle + way * BOGIE, way)
	var back := _on_rail(middle - way * BOGIE, way)
	var ahead := (front - back).normalized()
	var center := (front + back) / 2.0
	return Transform3D(Basis(Vector3.UP, atan2(-ahead.x, -ahead.y)), Vector3(center.x, PLATFORM, center.y))


func on_track(s: float, way: int) -> Vector2:
	return beside(s, way * track_offset(s))


## Beide Gleise in Stücken von rund RAIL_STEP m: Punkte und zurückgelegte Länge. Spart im Spiel das Rechnen auf den Bögen.
func _build_rails() -> void:
	for way: int in [1, -1]:
		var count := ceili(length / RAIL_STEP)
		var points := PackedVector2Array()
		var lengths := PackedFloat64Array()
		var total := 0.0
		for i in count + 1:
			points.append(on_track(length * i / count, way))
			if i > 0:
				total += points[i].distance_to(points[i - 1])
			lengths.append(total)
		_rails[way] = [points, lengths]


## Von der Mitte der Strecke (s) zur Länge auf dem Gleis.
func _to_rail(s: float, way: int) -> float:
	var lengths: PackedFloat64Array = _rails[way][1]
	var f := fposmod(s, length) / length * (lengths.size() - 1)
	var i := mini(int(f), lengths.size() - 2)
	return lerpf(lengths[i], lengths[i + 1], f - i)


func _on_rail(at_length: float, way: int) -> Vector2:
	var points: PackedVector2Array = _rails[way][0]
	var lengths: PackedFloat64Array = _rails[way][1]
	at_length = fposmod(at_length, lengths[-1])
	var i := clampi(lengths.bsearch(at_length) - 1, 0, points.size() - 2)
	return points[i].lerp(points[i + 1], (at_length - lengths[i]) / maxf(lengths[i + 1] - lengths[i], 0.0001))


# --- Haltestellen und Treppen --------------------------------------------------------------------------------

## Von u/v einer Haltestelle nach x/z.
static func place(stop: int, u: float, v: float) -> Vector2:
	return STATIONS[stop]["at"] + (Vector2(v, u) if STATIONS[stop]["axis"] == 0 else Vector2(-u, v))


## Von x/z nach Vector2(u, v) dieser Haltestelle.
static func local(stop: int, p: Vector2) -> Vector2:
	var d: Vector2 = p - STATIONS[stop]["at"]
	return Vector2(d.y, d.x) if STATIONS[stop]["axis"] == 0 else Vector2(-d.x, d.y)


static func rect(stop: int, u0: float, u1: float, v0: float, v1: float) -> Rect2:
	return Rect2(place(stop, u0, v0), Vector2.ZERO).expand(place(stop, u1, v1))


## Alle Treppen: [[Haltestelle, u, Richtung nach oben, v am Fuß, v am Kopf], ...]
static func stairs() -> Array:
	var result: Array = []
	for i in STATIONS.size():
		for stair: Array in STATIONS[i]["stairs"]:
			result.append([i, stair[0], stair[1], stair[1] * stair[2], stair[1] * (stair[2] + STAIR_RUN)])
	return result


## Loch im Gelände über einer Treppe (auf dem 2-m-Raster).
static func hole(stair: Array) -> Rect2:
	return rect(stair[0], stair[1] - HOLE_WIDE / 2.0, stair[1] + HOLE_WIDE / 2.0, stair[4] - stair[2] * HOLE_LONG, stair[4])


## Loch samt Platz vor der ersten Stufe: Hier steht oben nichts anderes.
static func entrance(stair: Array) -> Rect2:
	return rect(stair[0], stair[1] - 2.3, stair[1] + 2.3, stair[4] - stair[2] * (HOLE_LONG + 0.3), stair[4] + stair[2] * 2.5)


## Auf welchen Seiten eines Wagens ein Bahnsteig liegt: Vector2i(links, rechts), je 0 oder 1. Rechtsverkehr: am Mittelbahnsteig
## links, an Seitenbahnsteigen rechts, im Hauptbahnhof beide.
static func door_sides(stop: int) -> Vector2i:
	return [Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1)][STATIONS[stop]["kind"]]
