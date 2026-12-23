extends RefCounted
## Die Spur eines Spielers in „Brückenbauer“: Brücke, Kolonne und Figur, dazu das Abspielen einer Fahrt aus dem
## Ergebnis der Statik (bruecken_statik.gd). Alles folgt allein aus der Zeit t, die Probefahrt beim Bauen und die
## Schlussfahrt laufen deshalb gleich, und jeder Rechner zeigt dasselbe.

const Rules := preload("res://minigames/brueckenbauer/bruecken_rules.gd")
const Statik := preload("res://minigames/brueckenbauer/bruecken_statik.gd")
const Look := preload("res://minigames/brueckenbauer/bruecken_look.gd")
const Vehicles := preload("res://minigames/brueckenbauer/bruecken_fahrzeuge.gd")
const Bike := Vehicles.Bike

const LEAD := 5.0 # Anlauf vor der Kante (m)
const SPEED := 5.2
const FALL := 11.0
const ROAD_TOP := 0.1
const AFTER_FALL := 2.2 # so lange dauert ein Absturz, bis die Spur fertig ist

signal started(index: int) # Fahrzeug rollt auf die Brücke zu
signal broke(at: Vector3) # ein Teil bricht
signal crashed(at: Vector3) # Fahrzeug stürzt ab
signal splashed(at: Vector3)
signal passed(index: int) # Fahrzeug ist drüben

var id := 0
var map: Dictionary
var node: Node3D
var bridge := Look.new()
var character: Character
var vehicles: Array[Node3D] = []
var plan := PackedInt32Array()
var result: Dictionary = {}
var crossed := 0 # bisher drüben, für die Anzeige
var down := false
var money := 0
var _broken: Dictionary = {}
var _splashed := false
var _started := -1 # letztes Fahrzeug, das losgefahren ist
var _floor := 0.0


func setup(p_map: Dictionary, p_node: Node3D, color: Color, floor_y: float) -> void:
	map = p_map
	node = p_node
	_floor = floor_y
	bridge.floor_y = floor_y
	node.add_child(bridge)
	for i in Rules.CONVOY.size():
		var vehicle := Vehicles.make(Rules.CONVOY[i], color)
		vehicle.visible = false
		node.add_child(vehicle)
		vehicles.append(vehicle)


static func leg(p_map: Dictionary) -> float:
	return (Rules.span(p_map) + LEAD * 2.0 + 1.5) / SPEED


## Sekunden, bis auf dieser Spur nichts mehr passiert.
func duration() -> float:
	if result.is_empty():
		return 0.0
	var k: int = result["crossed"]
	if k >= Rules.CONVOY.size():
		return k * leg(map)
	return k * leg(map) + (LEAD + maxf(result["runs"][k]["fail"], 0.0)) / SPEED + AFTER_FALL


func set_plan(p_plan: PackedInt32Array, fresh := false) -> void:
	plan = p_plan
	bridge.set_plan(plan, fresh)
	reset()


func reset() -> void:
	_broken.clear()
	_splashed = false
	_started = -1
	crossed = 0
	down = false
	bridge.rest()
	for v in vehicles:
		v.visible = false


## Fahrt zum Zeitpunkt t (0 = das erste Fahrzeug fährt an).
func animate(t: float) -> void:
	if result.is_empty():
		return
	for i: int in result["broken_first"]:
		_break(i)
	var length := leg(map)
	var current := clampi(int(t / length), 0, Rules.CONVOY.size() - 1)
	var last: int = result["runs"].size() - 1
	for k in vehicles.size():
		var v := vehicles[k]
		var x := -LEAD + (t - k * length) * SPEED
		if t < 0.0 or k == current + 1: # wartet vor der Brücke
			v.visible = (k == 0 or k == current + 1) and not (down and k > last)
			_stand(v, k, -LEAD - (4.6 if k == current + 1 and t >= 0.0 else 0.0))
			continue
		if k > current or k > last:
			v.visible = false
			continue
		if k == current and k > _started:
			_started = k
			started.emit(k)
		var run: Dictionary = result["runs"][k]
		var fail: float = run["fail"]
		if fail < 0.0:
			var end := Rules.span(map) + LEAD + 1.5
			v.visible = k == current and x < end + 1.0
			if k == current:
				_bend(run, x)
				_stand(v, k, x)
			if x > Rules.span(map) + float(Rules.CONVOY[k]["gap"]) and crossed <= k:
				crossed = k + 1
				passed.emit(k)
		elif k == last:
			v.visible = true
			if x < fail:
				_bend(run, x)
				_stand(v, k, x)
			else:
				_fall(run, v, k, x, fail)


func _break(index: int) -> void:
	if _broken.has(index):
		return
	_broken[index] = true
	bridge.drop(index)
	var p := Rules.part(plan, index)
	var middle := (Rules.world(p[1]) + Rules.world(p[2])) / 2.0
	broke.emit(node.position + Vector3(middle.x, middle.y, 0))


## Durchbiegung und Belastung an dieser Stelle, zwischen zwei gerechneten Stellungen gemischt.
func _bend(run: Dictionary, x: float) -> void:
	var samples: Array = run["samples"]
	if samples.is_empty():
		return
	var at := clampf(x / Statik.SAMPLE, 0.0, samples.size() - 1.0)
	var a: Dictionary = samples[int(at)]
	var b: Dictionary = samples[mini(int(at) + 1, samples.size() - 1)]
	var from: PackedVector2Array = a["disp"]
	var to: PackedVector2Array = b["disp"]
	var mixed := PackedVector2Array()
	mixed.resize(from.size())
	for i in from.size():
		mixed[i] = from[i].lerp(to[i], at - int(at))
	bridge.pose(result["nodes"], mixed, a["stress"])
	for entry: Array in run["breaks"]:
		if x >= float(entry[0]):
			_break(entry[1])


## Höhe der Fahrbahn bei x, samt Durchbiegung.
func road_y(x: float) -> float:
	if x <= 0.0:
		return 0.0
	if x >= Rules.span(map):
		return map["goal"] * Rules.STEP_Y
	for i: int in result["path"]:
		var p := Rules.part(plan, i)
		var a := bridge.node_at(p[1])
		var b := bridge.node_at(p[2])
		if x >= a.x and x <= b.x:
			return lerpf(a.y, b.y, (x - a.x) / maxf(b.x - a.x, 0.01))
	return 0.0


func _stand(v: Node3D, k: int, x: float) -> void:
	var gap: float = Rules.CONVOY[k]["gap"]
	var front := road_y(x)
	var back := road_y(x - gap)
	var hop := absf(sin(x * 3.1)) * (0.12 if _is_elephant(k) else 0.05) # Stampfen bzw. Holpern
	v.position = Vector3(x, front + ROAD_TOP + hop, 0)
	v.rotation = Vector3(0, 0, atan2(front - back, gap))
	_roll(v, x)


static func _is_elephant(k: int) -> bool:
	return Rules.CONVOY[k]["id"] == "elefant"


## Drehende Räder und Pedale; auch im Fallen dreht das Fahrrad weiter.
static func _roll(v: Node3D, x: float) -> void:
	if v is Bike:
		(v as Bike).roll(x)


func _fall(run: Dictionary, v: Node3D, k: int, x: float, fail: float) -> void:
	var t := (x - fail) / SPEED
	if not down:
		down = true
		for entry: Array in run["breaks"]:
			_break(entry[1])
		# Rund ums Fahrzeug stürzt alles mit
		for i in Rules.count(plan):
			var p := Rules.part(plan, i)
			var middle := (Rules.world(p[1]).x + Rules.world(p[2]).x) / 2.0
			if absf(middle - fail) < 2.6 and result["reason"] != "loch":
				bridge.drop(i, absf(middle - fail) * 0.09)
		crashed.emit(node.position + v.position)
	var start_y := road_y(fail)
	var y := start_y - 0.5 * FALL * t * t
	var forward := SPEED * (0.7 if result["reason"] == "loch" else 0.3)
	v.position = Vector3(minf(fail + forward * t, Rules.span(map) - 0.8), maxf(y, _floor - 2.6), 0)
	v.rotation.z = -minf(t * 1.5, 1.7) * (0.6 if _is_elephant(k) else 1.0)
	_roll(v, x)
	if y < _floor and not _splashed:
		_splashed = true
		splashed.emit(node.position + Vector3(v.position.x, _floor, 0))
	if y < _floor - 2.5:
		v.visible = false
