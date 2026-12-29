extends RefCounted
## Regeln von „Brückenbauer“ ohne Szene: Karten, Baustoffe, Bauplan, Prüfung, Fahrweg und Wertung.
## Die Statik (was hält, was bricht) steht in bruecken_statik.gd.
##
## Raster: Punkt (x, y) in ganzen Zahlen, x je STEP_X nach rechts, y je STEP_Y nach oben. (0, 0) ist die Kante am
## Start, (cols, goal) die am Ziel; das Ziel kann höher oder tiefer liegen.
## Bauplan: PackedInt32Array, je Bauteil fünf Zahlen [Baustoff, ax, ay, bx, by], a immer links (bzw. unten) von b.
## Anker sind feste Punkte im Fels; jedes Bauteil muss an einem Anker oder einem vorhandenen Punkt beginnen.

enum Kind { ROAD, WOOD, STEEL, ROPE }

const STEP_X := 1.5
const STEP_Y := 0.5
const ROAD_WIDTH := 2.4
const LANE_GAP := 5.5
const FIELDS := 5 # Zahlen je Bauteil im Bauplan
const MAX_PARTS := 150
const BUILD_TIME := 90.0

const KINDS: Array[int] = [Kind.ROAD, Kind.WOOD, Kind.STEEL, Kind.ROPE]
const NAMES: Array[String] = ["Straße", "Holz", "Stahl", "Seil"] # loc
const INFOS: Array[String] = ["hier wird gefahren", "günstig", "stark, aber teuer", "hält nur auf Zug"] # loc
## Preis je Meter und größte Länge eines Bauteils (m).
const PRICES: Array[int] = [100, 50, 130, 40]
const MAX_LENGTH: Array[float] = [3.3, 3.45, 5.1, 9.5]
const MIN_PIECE := 1.4
## Steiler geht die Straße nicht (Höhe je Meter).
const MAX_SLOPE := 0.7

## Sprung über eine Lücke: Jede Achse folgt derselben Wurfparabel, so viel fällt sie je Meter² (halbiert: s·d − DROP/2·d²).
## Alle Fahrzeuge fliegen gleich weit; schwere belasten die Landung stärker.
const JUMP_DROP := 0.3
## So viel tiefer (m) darf die Fahrbahn drüben noch getroffen werden: Das Rad springt über die Kante.
const JUMP_LIP := 0.2
## Knick zwischen Flugbahn und Fahrbahn (Steigung), ab dem die Landung schiefgeht, und wie stark er die Achslast erhöht.
const JUMP_HARD := 0.95
const JUMP_IMPACT := 1.0
const JUMP_IMPACT_LENGTH := 1.0 # so lange (m) wirkt der Stoß nach der Landung
const JUMP_ROOM := 5.0 # so weit (m) hinter der Kante am Ziel darf man noch aufkommen
const JUMP_CLEAR := 1.3 # so hoch ist ein Fahrzeug: Darunter durch passt es nur mit so viel Luft

## Mutation „Termiten“: Holz trägt nur noch so viel, Stahl kostet nur noch so viel.
const TERMITE_WOOD := 0.5
const TERMITE_STEEL_PRICE := 0.6

## Alle Fahrzeuge, die es gibt. gap = Achsabstand (m).
const BIKE := { "id": "fahrrad", "name": "Fahrrad", "weight": 0.5, "gap": 1.15 } # loc
const SCOOTER := { "id": "roller", "name": "Roller", "weight": 1.0, "gap": 0.9 } # loc
const CAR := { "id": "auto", "name": "Auto", "weight": 2.5, "gap": 1.5 } # loc
const TRUCK := { "id": "laster", "name": "Laster", "weight": 5.0, "gap": 2.4 } # loc
const TANK := { "id": "panzer", "name": "Panzer", "weight": 8.5, "gap": 2.4 } # loc
const ELEPHANT := { "id": "elefant", "name": "Elefant", "weight": 13.0, "gap": 1.8 } # loc
const VEHICLES := [BIKE, SCOOTER, CAR, TRUCK, TANK, ELEPHANT]

## Die Kolonne: immer schwerer. VERSUCH: vorn das Fahrrad, hinten kein Elefant. Zurückdrehen nur in dieser Zeile:
## const CONVOY := [SCOOTER, CAR, TRUCK, TANK, ELEPHANT]
## Anzeigen, Statik, Bots und Rekorde richten sich danach.
const CONVOY := [BIKE, SCOOTER, CAR, TRUCK, TANK]

## bottom: Punkte müssen darüber liegen (y), top: höchster Punkt. anchors ohne Start (0, 0) und Ziel.
## blocked (nur manche Karten): Bereiche [x0, y0, x1, y1], durch die kein Bauteil gehen darf, weil dort etwas fährt oder
## spuckt; am Rand entlang ist erlaubt. blocked_text sagt beim Bauen, warum.
const MAPS := [ # loc
	{ "id": "wald", "name": "Waldschlucht", "cols": 8, "goal": 0, "budget": 3500, "bottom": -9, "top": 6,
		"anchors": [[0, -3], [0, -6], [8, -3], [8, -6], [4, -6]] },
	{ "id": "wasserfall", "name": "Wasserfall", "cols": 8, "goal": 8, "budget": 4100, "bottom": -9, "top": 13,
		"anchors": [[0, -3], [0, -6], [8, 5], [8, 2], [8, -1], [4, -2]] },
	{ "id": "vulkan", "name": "Lavaspalte", "cols": 10, "goal": -5, "budget": 3800, "bottom": -14, "top": 5,
		"anchors": [[0, -3], [0, -6], [10, -8], [10, -11], [3, -8], [7, -10]] },
	{ "id": "eis", "name": "Eisbogen", "cols": 10, "goal": 0, "budget": 4200, "bottom": -12, "top": 11,
		"anchors": [[0, -3], [10, -3], [2, 9], [5, 11], [8, 9]] },
	{ "id": "wueste", "name": "Wüstencanyon", "cols": 12, "goal": 6, "budget": 5800, "bottom": -13, "top": 11,
		"anchors": [[0, -3], [0, -6], [12, 3], [12, 0], [4, -5], [8, -3]] },
	{ "id": "himmel", "name": "Himmelsinseln", "cols": 10, "goal": -10, "budget": 4300, "bottom": -17, "top": 5,
		"anchors": [[0, -3], [10, -13], [5, -11], [3, 4], [7, 1]] },
	{ "id": "dschungel", "name": "Dschungeltal", "cols": 12, "goal": 6, "budget": 4600, "bottom": -12, "top": 14,
		"anchors": [[0, -3], [12, 3], [2, 9], [10, 14], [7, -8]] },
	{ "id": "magma", "name": "Magmahöhle", "cols": 12, "goal": -3, "budget": 4600, "bottom": -12, "top": 7,
		"anchors": [[0, -3], [12, -6], [2, 6], [10, 4]],
		"blocked": [[5, -12, 8, -2]], "blocked_text": "da spuckt der Geysir" },
	{ "id": "riff", "name": "Korallenriff", "cols": 14, "goal": 0, "budget": 4600, "bottom": -5, "top": 6,
		"anchors": [[0, -3], [14, -3], [4, -4], [9, -3]] },
	{ "id": "pilze", "name": "Pilzwald", "cols": 10, "goal": 10, "budget": 4400, "bottom": -10, "top": 14,
		"anchors": [[0, -3], [10, 7], [3, -5], [6, -1]] },
	{ "id": "kirsch", "name": "Kirschgarten", "cols": 10, "goal": 0, "budget": 4800, "bottom": -11, "top": 9,
		"anchors": [[0, -3], [0, -6], [10, -3], [10, -6]],
		"blocked": [[3, -11, 7, -2]], "blocked_text": "da fahren Boote" },
	{ "id": "moor", "name": "Geistermoor", "cols": 12, "goal": -2, "budget": 3600, "bottom": -10, "top": 6,
		"anchors": [[0, -3], [12, -5], [3, -7], [5, -5], [9, -8]] },
	{ "id": "stadt", "name": "Wolkenkratzer", "cols": 11, "goal": 9, "budget": 4600, "bottom": -14, "top": 15,
		"anchors": [[0, -3], [0, -6], [11, 6], [11, 3], [7, 15]],
		"blocked": [[3, -14, 7, 0]], "blocked_text": "da fährt die Hochbahn" },
	{ "id": "zucker", "name": "Zuckerland", "cols": 12, "goal": -9, "budget": 4600, "bottom": -17, "top": 5,
		"anchors": [[0, -3], [12, -12], [3, 5], [7, -12]] },
	{ "id": "mond", "name": "Mondkrater", "cols": 15, "goal": 4, "budget": 6700, "bottom": -13, "top": 12,
		"anchors": [[0, -3], [0, -6], [15, 1], [15, -2], [7, -4]] },
	{ "id": "tempel", "name": "Tempelküste", "cols": 13, "goal": -6, "budget": 5000, "bottom": -16, "top": 6,
		"anchors": [[0, -3], [13, -9], [3, -6], [8, -10]] },
]


# --- Karte ----------------------------------------------------------------------------

static func map_index(seed_value: int, wanted := "") -> int:
	for i in MAPS.size():
		if MAPS[i]["id"] == wanted:
			return i
	return posmod(seed_value, MAPS.size())


static func span(map: Dictionary) -> float:
	return map["cols"] * STEP_X


static func start_point() -> Vector2i:
	return Vector2i.ZERO


static func goal_point(map: Dictionary) -> Vector2i:
	return Vector2i(map["cols"], map["goal"])


static func anchors(map: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = [start_point(), goal_point(map)]
	for a: Array in map["anchors"]:
		result.append(Vector2i(a[0], a[1]))
	return result


static func world(point: Vector2i) -> Vector2:
	return Vector2(point.x * STEP_X, point.y * STEP_Y)


## Nächster Rasterpunkt zu einer Stelle in Metern.
static func nearest(pos: Vector2) -> Vector2i:
	return Vector2i(roundi(pos.x / STEP_X), roundi(pos.y / STEP_Y))


## Darf hier ein Punkt der Brücke liegen? Nur in der Lücke, nicht im Fels.
static func inside(map: Dictionary, p: Vector2i) -> bool:
	if anchors(map).has(p):
		return true
	return p.x > 0 and p.x < map["cols"] and p.y > map["bottom"] and p.y <= map["top"]


## Führt die Strecke a–b durch einen gesperrten Bereich der Karte? Nur am Rand entlang zählt nicht.
static func blocked(map: Dictionary, a: Vector2i, b: Vector2i) -> bool:
	for r: Array in map.get("blocked", []):
		var from := 0.0
		var to := 1.0
		for axis in 2:
			var d := b[axis] - a[axis]
			if d == 0:
				if a[axis] <= r[axis] or a[axis] >= r[axis + 2]:
					to = -1.0
				continue
			var t0 := float(r[axis] - a[axis]) / d
			var t1 := float(r[axis + 2] - a[axis]) / d
			from = maxf(from, minf(t0, t1))
			to = minf(to, maxf(t0, t1))
		if from < to - 0.0001:
			return true
	return false


static func in_blocked(map: Dictionary, p: Vector2i) -> bool:
	return map.get("blocked", []).any(func(r: Array) -> bool: return p.x > r[0] and p.x < r[2] and p.y > r[1] and p.y < r[3])


static func lane_z(index: int, count_all: int) -> float:
	return (index - (count_all - 1) / 2.0) * LANE_GAP


# --- Bauplan ---------------------------------------------------------------------------

static func count(plan: PackedInt32Array) -> int:
	return plan.size() / FIELDS


static func part(plan: PackedInt32Array, i: int) -> Array:
	var k := i * FIELDS
	return [plan[k], Vector2i(plan[k + 1], plan[k + 2]), Vector2i(plan[k + 3], plan[k + 4])]


static func length(a: Vector2i, b: Vector2i) -> float:
	return world(a).distance_to(world(b))


static func price(kind: int, a: Vector2i, b: Vector2i, termites := false) -> int:
	var each := float(PRICES[kind])
	if termites and kind == Kind.STEEL:
		each *= TERMITE_STEEL_PRICE
	return roundi(length(a, b) * each / 10.0) * 10


static func cost(plan: PackedInt32Array, termites := false) -> int:
	var sum := 0
	for i in count(plan):
		var p := part(plan, i)
		sum += price(p[0], p[1], p[2], termites)
	return sum


## Bauteil zwischen zwei Punkten (egal welcher Baustoff) oder -1.
static func find(plan: PackedInt32Array, a: Vector2i, b: Vector2i) -> int:
	for i in count(plan):
		var p := part(plan, i)
		if (p[1] == a and p[2] == b) or (p[1] == b and p[2] == a):
			return i
	return -1


static func without(plan: PackedInt32Array, index: int) -> PackedInt32Array:
	var result := plan.slice(0, index * FIELDS)
	result.append_array(plan.slice((index + 1) * FIELDS))
	return result


## Bauteil anhängen; ein anderes zwischen denselben Punkten wird ersetzt.
static func with(plan: PackedInt32Array, kind: int, a: Vector2i, b: Vector2i) -> PackedInt32Array:
	if b.x < a.x or (b.x == a.x and b.y < a.y):
		var swap := a
		a = b
		b = swap
	var old := find(plan, a, b)
	var result := without(plan, old) if old >= 0 else plan.duplicate()
	result.append_array(PackedInt32Array([kind, a.x, a.y, b.x, b.y]))
	return result


## Alle Punkte, an denen etwas hängt, samt Ankern.
static func joints(map: Dictionary, plan: PackedInt32Array) -> Array[Vector2i]:
	var result := anchors(map)
	for i in count(plan):
		var p := part(plan, i)
		for point: Vector2i in [p[1], p[2]]:
			if not result.has(point):
				result.append(point)
	return result


## Warum dieses Bauteil nicht geht, "" = es geht (ohne Geld und Anschluss).
static func problem(map: Dictionary, kind: int, a: Vector2i, b: Vector2i) -> String:
	if a == b:
		return "zu kurz" # loc
	if not inside(map, a) or not inside(map, b):
		return "da ist Fels" # loc
	if length(a, b) > MAX_LENGTH[kind] + 0.001:
		return "zu lang" # loc
	if blocked(map, a, b):
		return map["blocked_text"]
	if kind == Kind.ROAD:
		var d := world(b) - world(a)
		if absf(d.x) < 0.1 or absf(d.y / d.x) > MAX_SLOPE:
			return "zu steil" # loc
	return ""


## Eine gezogene Linie in Bauteile zerlegen: [[a, b], …]. Liegen Rasterpunkte auf der Linie, wird dort geteilt (so
## entstehen Anschlüsse); sonst folgt die Kette der Linie so gut es geht. Ein Seil bleibt ein Stück.
static func chain(kind: int, a: Vector2i, b: Vector2i) -> Array:
	if a == b:
		return []
	if kind == Kind.ROPE:
		return [[a, b]]
	var d := b - a
	var g := _gcd(absi(d.x), absi(d.y))
	for n in range(g, 0, -1):
		if g % n != 0:
			continue
		var piece := length(a, a + d / n)
		if piece >= MIN_PIECE and piece <= MAX_LENGTH[kind]:
			var result: Array = []
			for i in n:
				result.append([a + d / n * i, a + d / n * (i + 1)])
			return result
	if length(a, b) <= MAX_LENGTH[kind]:
		return [[a, b]]
	# Kein gemeinsamer Teiler: Punkte entlang der Linie runden
	var steps := maxi(absi(d.x), ceili(length(a, b) / MAX_LENGTH[kind]))
	var pieces: Array = []
	var last := a
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var next := Vector2i(roundi(a.x + d.x * t), roundi(a.y + d.y * t))
		if next != last:
			pieces.append([last, next])
			last = next
	return pieces


static func _gcd(a: int, b: int) -> int:
	while b != 0:
		var r := a % b
		a = b
		b = r
	return a


## Server: aus dem, was ein Client schickt, nur das übernehmen, was erlaubt und bezahlt ist.
static func clean(map: Dictionary, plan: PackedInt32Array, termites := false) -> PackedInt32Array:
	var result := PackedInt32Array()
	var money: int = map["budget"]
	for i in mini(count(plan), MAX_PARTS):
		var p := part(plan, i)
		var kind: int = p[0]
		if not KINDS.has(kind) or problem(map, kind, p[1], p[2]) != "" or find(result, p[1], p[2]) >= 0:
			continue
		var c := price(kind, p[1], p[2], termites)
		if c > money:
			continue
		money -= c
		result = with(result, kind, p[1], p[2])
	return result


## Team-Modus: eine Änderung am gemeinsamen Bauplan, [ADD oder REMOVE, danach je Teil FIELDS Zahlen]. Ganz oder gar nicht: Ist etwas
## verboten, zu teuer oder zu viel, bleibt der Plan, wie er ist. Client (sofort zu sehen) und Server rechnen dasselbe.
const ADD := 1
const REMOVE := 0


static func edited(map: Dictionary, plan: PackedInt32Array, edit: PackedInt32Array, termites := false) -> PackedInt32Array:
	if edit.size() <= FIELDS or edit.size() % FIELDS != 1 or edit.size() > MAX_PARTS * FIELDS + 1 or not edit[0] in [ADD, REMOVE]:
		return plan
	var parts := edit.slice(1)
	var result := plan
	for i in count(parts):
		var p := part(parts, i)
		if edit[0] == REMOVE:
			var at := find(result, p[1], p[2])
			result = without(result, at) if at >= 0 else result
		elif not KINDS.has(p[0]) or problem(map, p[0], p[1], p[2]) != "":
			return plan
		else:
			result = with(result, p[0], p[1], p[2])
	if edit[0] == ADD and (count(result) > MAX_PARTS or cost(result, termites) > map["budget"]):
		return plan
	return result


# --- Fahrweg und Wertung ---------------------------------------------------------------------

## Straße vom Start (oder von from) aus: [Index des Bauteils, …] von links nach rechts. Führt keine bis zum Ziel, dann
## der Weg, der am weitesten kommt. alive: je Bauteil 0 = gebrochen (leer = alle heil).
static func road_path(map: Dictionary, plan: PackedInt32Array, alive := PackedByteArray(), from := Vector2i.ZERO) -> Array[int]:
	var next: Dictionary = {} # Punkt -> [Bauteil, …]
	for i in count(plan):
		var p := part(plan, i)
		if p[0] == Kind.ROAD and (alive.is_empty() or alive[i] != 0):
			if not next.has(p[1]):
				next[p[1]] = []
			next[p[1]].append(i)
	var goal := goal_point(map)
	var came: Dictionary = { from: -1 }
	var queue: Array[Vector2i] = [from]
	var best := from
	while not queue.is_empty():
		var at: Vector2i = queue.pop_front()
		if at.x > best.x:
			best = at
		if at == goal:
			best = at
			break
		for i: int in next.get(at, []):
			var to: Vector2i = part(plan, i)[2]
			if not came.has(to):
				came[to] = i
				queue.append(to)
	var path: Array[int] = []
	while came[best] >= 0:
		path.push_front(came[best])
		best = part(plan, came[best])[1]
	return path


static func reaches_goal(map: Dictionary, plan: PackedInt32Array, path: Array[int]) -> bool:
	return not path.is_empty() and part(plan, path[-1])[2] == goal_point(map)


## Ganzer Fahrweg samt Sprüngen. Führt die Straße durch, gibt es keinen Sprung; sonst fliegt das Fahrzeug am Ende der
## Straße geradeaus weiter und landet vielleicht auf dem nächsten Stück oder drüben. Allein aus dem Bauplan, ohne Durchbiegung.
##   path: Bauteile der Straße, jumps: gelungene Flüge (flight), whole: kommt bis zum Ziel, miss: der letzte Flug, der
##   nirgends ankommt (leer, wenn whole), jump: Sprungbrücke, also ein Sprung oder ein Ende, das nach oben über das Ziel zeigt
static func route(map: Dictionary, plan: PackedInt32Array, alive := PackedByteArray()) -> Dictionary:
	var path := road_path(map, plan, alive)
	var result := { "path": path, "jumps": [], "whole": reaches_goal(map, plan, path), "miss": {}, "jump": false }
	while not result["whole"]:
		var from := Vector2.ZERO
		var slope := 0.0
		if not path.is_empty():
			var last := part(plan, path[-1])
			from = world(last[2])
			slope = (from.y - world(last[1]).y) / (from.x - world(last[1]).x)
		var jump := flight(map, plan, alive, from, slope)
		if not jump["lands"]:
			result["miss"] = jump
			var goal := world(goal_point(map))
			result["jump"] = not result["jumps"].is_empty() or slope > maxf((goal.y - from.y) / (goal.x - from.x), 0.0) + 0.05
			break
		result["jump"] = true
		result["jumps"].append(jump)
		var on: int = jump["part"]
		if on < 0:
			result["whole"] = true
			break
		path.append(on)
		path.append_array(road_path(map, plan, alive, part(plan, on)[2]))
		result["whole"] = reaches_goal(map, plan, path)
	return result


## Höhe über dem Absprung nach d Metern.
static func arc(slope: float, d: float) -> float:
	return slope * d - JUMP_DROP / 2.0 * d * d


## Strecke, nach der ein Flug mit dieser Steigung um drop Meter tiefer ist als am Absprung.
static func reach(slope: float, drop: float) -> float:
	return (slope + sqrt(maxf(slope * slope + 2.0 * JUMP_DROP * drop, 0.0))) / JUMP_DROP


## Flug von einem Straßenende: { from, slope, to: Aufprall oder Landung, lands, part: Bauteil der Landung (-1 = Boden am
## Ziel), hard: Knick bei der Landung }. Es zählt, was die Flugbahn zuerst trifft.
static func flight(map: Dictionary, plan: PackedInt32Array, alive: PackedByteArray, from: Vector2, slope: float) -> Dictionary:
	# Ohne Treffer endet der Flug unten in der Schlucht
	var drop := maxf(from.y - map["bottom"] * STEP_Y, 0.0)
	var result := { "from": from, "slope": slope, "to": from + Vector2(reach(slope, drop), -drop), "lands": false, "part": -1, "hard": 0.0 }
	var goal := world(goal_point(map))
	_meet(result, goal, goal + Vector2(100.0, 0.0), -1)
	if result["to"].x >= goal.x and not result["lands"]: # gegen die Felswand
		result["to"] = Vector2(goal.x, from.y + arc(slope, goal.x - from.x))
	for i in count(plan):
		var p := part(plan, i)
		if p[0] == Kind.ROAD and (alive.is_empty() or alive[i] != 0):
			_meet(result, world(p[1]), world(p[2]), i)
	return result


## Trifft der Flug das Straßenstück a–b früher als alles bisher? Von oben ist es eine Landung, von vorn oder unten ein Aufprall.
static func _meet(result: Dictionary, a: Vector2, b: Vector2, index: int) -> void:
	var from: Vector2 = result["from"]
	var slope: float = result["slope"]
	if b.x <= from.x + 0.001:
		return
	var tilt := (b.y - a.y) / (b.x - a.x)
	var start := maxf(a.x - from.x, 0.0)
	var over := from.y + arc(slope, start) - (a.y + tilt * (from.x + start - a.x)) # so hoch über der Fahrbahn
	var at := -1.0
	var lands := false
	if over >= -JUMP_LIP and over <= 0.001 and a.x > from.x: # genau auf der Kante
		at = start
		lands = true
	elif over > 0.0: # Schnittpunkt der Parabel mit der Fahrbahn
		var lean := slope - tilt - JUMP_DROP * start
		at = start + (lean + sqrt(lean * lean + 2.0 * JUMP_DROP * over)) / JUMP_DROP
		lands = true
	elif a.x > from.x and over > -JUMP_CLEAR:
		at = start
	else: # drunter: stößt er von unten an?
		var lean := slope - tilt - JUMP_DROP * start
		var root := lean * lean + 2.0 * JUMP_DROP * over
		if lean > 0.0 and root >= 0.0:
			at = start + (lean - sqrt(root)) / JUMP_DROP
	var x := from.x + at
	# Nahtstelle zweier Stücke: Das rechte zählt
	if at < 0.0 or x >= b.x - 0.001 or x > result["to"].x + 0.001 and (result["lands"] or index >= 0):
		return
	result["to"] = Vector2(x, a.y + tilt * (x - a.x) if lands else from.y + arc(slope, at))
	result["lands"] = lands
	result["part"] = index if lands else -1
	result["hard"] = maxf(tilt - slope + JUMP_DROP * at, 0.0) + maxf(-over, 0.0) if lands else 0.0


## Geht diese Landung schief, egal wie stark gebaut ist?
static func too_hard(map: Dictionary, jump: Dictionary) -> bool:
	return jump["hard"] > JUMP_HARD or jump["to"].x > span(map) + JUMP_ROOM


## Wonach der Rekord getrennt ist: je Karte, und je schwerstem Fahrzeug. Mit dem Elefanten heißt er wie immer nur nach der
## Karte; ohne ihn ist alles leichter, solche Rekorde dürfen die alten nicht verdrängen.
static func record_variant(map: Dictionary) -> String:
	return Loc.german(record_label(map))


## Dasselbe als Servernachricht
static func record_label(map: Dictionary) -> Dictionary:
	var last: Dictionary = CONVOY[-1]
	var place := Loc.msg(map["name"])
	return place if last["id"] == ELEPHANT["id"] else Loc.msg("%s, bis %s", [place, Loc.msg(last["name"])])


## Punktzahl: erst wie viele Fahrzeuge drüben sind, dann wie weit das nächste kam, dann das gesparte Geld.
static func score(crossed: int, progress: float, money_left: int, built: bool) -> int:
	if not built:
		return 0
	return crossed * 1000000 + int(clampf(progress, 0.0, 0.99) * 20.0) * 10000 + clampi(money_left, 0, 9999) + 1


# --- Baupläne der Bots -------------------------------------------------------------------------

## Fachwerkbrücke: Straße von Kante zu Kante, darunter ein Untergurt mit Diagonalen, Stützen zu den Ankern.
## level 0 = nur Straße mit ein paar Stützen, 1 = Holz, 2 = Holz mit Stahl in der Mitte. Baut nur, was das Geld hergibt.
static func bot_plan(map: Dictionary, level: int, termites := false) -> PackedInt32Array:
	var plan := PackedInt32Array()
	var deck: Array[Vector2i] = [start_point()]
	for piece: Array in chain(Kind.ROAD, start_point(), goal_point(map)):
		plan = with(plan, Kind.ROAD, piece[0], piece[1])
		deck.append(piece[1])
	var wanted: Array = []
	var fixed := anchors(map)
	# Stützen und Aufhängungen zu Ankern in der Mitte zuerst: Sie bringen am meisten
	for a: Vector2i in fixed:
		if a.x <= 0 or a.x >= map["cols"]:
			continue
		for p in deck:
			var kind := Kind.ROPE if a.y > p.y else (Kind.STEEL if length(a, p) > MAX_LENGTH[Kind.WOOD] else Kind.WOOD)
			if absi(p.x - a.x) <= (3 if kind == Kind.ROPE else 1) and p.x > 0 and p.x < map["cols"]:
				wanted.append([kind, a, p])
	for a: Vector2i in fixed:
		if a.x > 0 and a.x < map["cols"]:
			continue
		for p in deck:
			if absi(p.x - a.x) in [1, 2] and a.y < p.y and length(a, p) <= MAX_LENGTH[Kind.WOOD]:
				wanted.append([Kind.WOOD, a, p])
				break
	if level > 0:
		# Untergurt drei Rasterpunkte unter der Straße
		var low: Array[Vector2i] = []
		for i in range(1, deck.size() - 1):
			low.append(deck[i] - Vector2i(0, 3))
		for i in low.size():
			var middle := absf(i - (low.size() - 1) / 2.0) < low.size() * 0.25
			var strong := Kind.STEEL if level > 1 and middle else Kind.WOOD
			wanted.append([Kind.WOOD, low[i], deck[i + 1]])
			if i + 1 < low.size():
				wanted.append([strong, low[i], low[i + 1]])
				wanted.append([Kind.WOOD, low[i], deck[i + 2]] if i < low.size() / 2 else [Kind.WOOD, low[i + 1], deck[i + 1]])
		for a: Vector2i in fixed:
			if a == Vector2i(0, -3):
				wanted.append([Kind.WOOD, a, low[0]])
			elif a == Vector2i(map["cols"], map["goal"] - 3):
				wanted.append([Kind.WOOD, a, low[-1]])
	for w: Array in wanted:
		if problem(map, w[0], w[1], w[2]) == "" and find(plan, w[1], w[2]) < 0 \
				and cost(plan, termites) + price(w[0], w[1], w[2], termites) <= map["budget"]:
			plan = with(plan, w[0], w[1], w[2])
	return plan
