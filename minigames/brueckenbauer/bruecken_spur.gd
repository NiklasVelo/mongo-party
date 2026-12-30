extends RefCounted
## Die Spur eines Spielers (im Team-Modus: eines Teams) in „Brückenbauer“: Brücke, Kolonne und Figur, dazu das Abspielen einer Fahrt aus dem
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
## Plätze der Figuren: Abstand von der Kante und z; die erste steht, wo solo der Erbauer steht
const STANDS: Array[Vector2] = [Vector2(1.5, -1.95), Vector2(0.6, -2.7), Vector2(2.4, -2.7), Vector2(1.5, -3.4), Vector2(0.6, -4.1), Vector2(2.4, -4.1)]
const NAME_SIZE := 34 # Schrift der Namen, wenn mehrere an einer Brücke stehen
const NAME_LINE := 44.0 # und so hoch liegen sie dann übereinander
const NAME_EDGE := 12.0 # so viel Luft bleibt zum Bildrand (Bildpunkte)
const AFTER_FALL := 2.2 # so lange dauert ein Absturz, bis die Spur fertig ist

signal started(index: int) # Fahrzeug rollt auf die Brücke zu
signal broke(at: Vector3) # ein Teil bricht
signal crashed(at: Vector3) # Fahrzeug stürzt ab
signal splashed(at: Vector3)
signal passed(index: int) # Fahrzeug ist drüben
signal jumped(at: Vector3) # Fahrzeug hebt von einer Rampe ab
signal landed(at: Vector3, index: int) # und kommt wieder auf

var id := 0 # Spieler, im Team-Modus Index des Teams
var map: Dictionary
var node: Node3D
var bridge := Look.new()
var characters: Dictionary = {} # Spieler -> Figur, die daneben steht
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
var _air := false # das Fahrzeug, das gerade fährt, fliegt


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


## Figur eines Erbauers neben die Spur stellen, number zählt ab 0: abwechselnd vor und hinter der Schlucht.
func add_character(player: int, character: Character, number: int) -> void:
	node.add_child(character)
	character.setup_for_player(player)
	var spot := STANDS[number / 2 % STANDS.size()]
	if number % 2 == 0:
		character.position = Vector3(-spot.x, 0.0, spot.y)
		character.rotation.y = -PI * 0.72
	else:
		character.position = Vector3(Rules.span(map) + spot.x, map["goal"] * Rules.STEP_Y, spot.y)
		character.rotation.y = PI * 0.72
	characters[player] = character


## Mehrere Namen dicht beieinander: kleiner und gestaffelt, damit sie nicht übereinander liegen.
func stagger_names() -> void:
	var number := 0
	for character: Character in characters.values():
		var tag: Label3D = character.get_node("Model/NameTag")
		tag.font_size = NAME_SIZE
		tag.offset.y = NAME_LINE * (number / 2)
		number += 1


func show_names(on: bool) -> void:
	for character: Character in characters.values():
		character.set_name_visible(on)


## Die Figuren stehen auf manchen Karten nah am Bildrand: lange Namen so weit zur Mitte schieben, dass sie ganz zu lesen sind.
func keep_names_in(camera: Camera3D, screen: Vector2) -> void:
	for character: Character in characters.values():
		var tag: Label3D = character.get_node("Model/NameTag")
		if not tag.is_visible_in_tree():
			continue
		var letter := tag.pixel_size * screen.y / (2.0 * tan(deg_to_rad(camera.fov / 2.0))) # Bildpunkte je Schriftpunkt (feste Größe)
		var font := tag.font if tag.font else ThemeDB.fallback_font
		var half := font.get_string_size(tag.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tag.font_size).x * letter / 2.0 + NAME_EDGE
		var x := camera.unproject_position(tag.global_position).x
		tag.offset.x = (clampf(x, half, maxf(half, screen.x - half)) - x) / letter


## Alle, die an dieser Brücke gebaut haben, jubeln oder ducken sich.
func react(anim: String) -> void:
	for character: Character in characters.values():
		character.anim = anim


static func leg(p_map: Dictionary) -> float:
	return (Rules.span(p_map) + LEAD * 2.0 + 1.5) / SPEED


## Sekunden, bis auf dieser Spur nichts mehr passiert.
func duration() -> float:
	if result.is_empty():
		return 0.0
	var k: int = result["crossed"]
	if k >= Rules.CONVOY.size():
		return k * leg(map)
	var end := maxf(result["runs"][k]["fail"], 0.0)
	if result["reason"] == "sprung":
		end = maxf(end, result["miss"]["to"].x)
	return k * leg(map) + (LEAD + end) / SPEED + AFTER_FALL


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
	_air = false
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
			_air = false
			started.emit(k)
		var run: Dictionary = result["runs"][k]
		var fail: float = run["fail"]
		if fail < 0.0:
			var end := Rules.span(map) + LEAD + 1.5
			v.visible = k == current and x < end + 1.0
			if k == current:
				_bend(run, x)
				_stand(v, k, x)
			var over := Rules.span(map) + float(Rules.CONVOY[k]["gap"])
			if not result["jumps"].is_empty():
				over = maxf(over, result["jumps"][-1]["to"].x)
			if x > over and crossed <= k:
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


## Flug, in dem eine Achse bei x gerade steckt, sonst leer.
func flight_at(x: float) -> Dictionary:
	for jump: Dictionary in result["jumps"]:
		if x > jump["from"].x and x < jump["to"].x:
			return jump
	return result["miss"] if result["reason"] == "sprung" and x > result["miss"]["from"].x else {}


## Höhe der Fahrbahn bei x, samt Durchbiegung; über einer Lücke die der Flugbahn.
func road_y(x: float) -> float:
	var jump := flight_at(x)
	if not jump.is_empty():
		var from: Vector2 = jump["from"]
		var to: Vector2 = jump["to"]
		var y := bridge.node_at(Rules.nearest(from)).y + Rules.arc(jump["slope"], x - from.x)
		if jump["lands"]: # Durchbiegung und Kante drüben unmerklich ausgleichen
			var end := bridge.node_at(Rules.nearest(from)).y + Rules.arc(jump["slope"], to.x - from.x)
			y += (_ground_y(to.x) - end) * (x - from.x) / (to.x - from.x)
		return y
	return _ground_y(x)


func _ground_y(x: float) -> float:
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
	var flying := not result.is_empty() and not flight_at(x).is_empty()
	v.position = Vector3(x, front + ROAD_TOP + (0.0 if flying else hop), 0)
	v.rotation = Vector3(0, 0, atan2(front - back, gap))
	_roll(v, x)
	if flying != _air and x > 0.0:
		_air = flying
		if flying:
			jumped.emit(node.position + v.position)
		else:
			landed.emit(node.position + v.position, k)


static func _is_elephant(k: int) -> bool:
	return Rules.CONVOY[k]["id"] == "elefant"


## Drehende Räder und Pedale; auch im Fallen dreht das Fahrrad weiter.
static func _roll(v: Node3D, x: float) -> void:
	if v is Bike:
		(v as Bike).roll(x)


func _fall(run: Dictionary, v: Node3D, k: int, x: float, fail: float) -> void:
	if result["reason"] == "sprung":
		_fly(v, k, x)
		return
	var t := (x - fail) / SPEED
	if not down:
		down = true
		for entry: Array in run["breaks"]:
			_break(entry[1])
		# Rund ums Fahrzeug stürzt alles mit
		for i in Rules.count(plan):
			var p := Rules.part(plan, i)
			var middle := (Rules.world(p[1]).x + Rules.world(p[2]).x) / 2.0
			if absf(middle - fail) < 2.6 and result["reason"] == "bruch":
				bridge.drop(i, absf(middle - fail) * 0.09)
		crashed.emit(node.position + v.position)
	if result["reason"] == "hart":
		_wreck(v, x, fail)
		return
	var start_y := road_y(fail)
	var y := start_y - 0.5 * FALL * t * t
	var forward := SPEED * (0.7 if result["reason"] == "loch" else 0.3)
	v.position = Vector3(minf(fail + forward * t, Rules.span(map) - 0.8), maxf(y, _floor - 2.6), 0)
	v.rotation.z = -minf(t * 1.5, 1.7) * (0.6 if _is_elephant(k) else 1.0)
	_roll(v, x)
	_sink(v, y)


## Verfehlter Sprung: Das Fahrzeug fliegt weiter, bis es gegen Fels oder Straße prallt oder unten aufschlägt.
func _fly(v: Node3D, k: int, x: float) -> void:
	var to: Vector2 = result["miss"]["to"]
	var wall: bool = to.y > map["bottom"] * Rules.STEP_Y + 0.01
	if x < to.x or not wall:
		_stand(v, k, x)
		if v.position.y > _floor:
			return
	if not down:
		down = true
		crashed.emit(node.position + v.position)
	if wall:
		var t := (x - to.x) / SPEED
		v.position = Vector3(to.x - 0.4 - minf(t, 1.0) * 0.7, maxf(to.y + ROAD_TOP - 0.5 * FALL * t * t, _floor - 2.6), 0)
		v.rotation = Vector3(0, 0, lerpf(_pitch(result["miss"]), -1.7, minf(t * 1.2, 1.0)))
	_sink(v, v.position.y)


## Neigung am Ende eines Flugs.
static func _pitch(jump: Dictionary) -> float:
	return atan(jump["slope"] - Rules.JUMP_DROP * (jump["to"].x - jump["from"].x))


## Zu harte Landung am Ziel: Das Fahrzeug kippt um und rutscht aus.
func _wreck(v: Node3D, x: float, fail: float) -> void:
	var t := (x - fail) / SPEED
	var slide := 1.6 * (1.0 - exp(-2.5 * t))
	v.position = Vector3(fail + slide, map["goal"] * Rules.STEP_Y + ROAD_TOP + absf(sin(minf(t * 5.0, TAU))) * 0.35 * exp(-t * 2.0) + minf(t * 2.0, 1.0) * 0.3, 0)
	v.rotation = Vector3(minf(t * 3.5, 1.35), 0, _pitch(result["jumps"][-1]) * exp(-8.0 * t))
	_roll(v, fail)


## Eintauchen und verschwinden.
func _sink(v: Node3D, y: float) -> void:
	if y < _floor and not _splashed:
		_splashed = true
		splashed.emit(node.position + Vector3(v.position.x, _floor, 0))
	if y < _floor - 2.5:
		v.visible = false
