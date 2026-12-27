extends RefCounted
## Statik von „Brückenbauer“: rechnet aus, wie sich eine Brücke unter jedem Fahrzeug der Kolonne biegt, welches
## Bauteil wie stark belastet ist und was bricht. Reine Rechnung ohne Szene und Zufall: Gleicher Bauplan gibt auf
## jedem Rechner dasselbe Ergebnis. Läuft in einem Hintergrund-Thread (Job), braucht also keine Knoten.
##
## Verfahren: ebener Stabwerksrahmen (Verschiebungsmethode). Jeder Punkt hat drei Freiheitsgrade (x, y, Drehung),
## Straße, Holz und Stahl sind an den Punkten fest verbunden und biegen sich, Seile ziehen nur. Weil sich alles linear
## verhält, wird je Zustand der Brücke einmal zerlegt und je Straßenpunkt eine Einheitslast gelöst; jede Stellung
## jedes Fahrzeugs ist dann nur noch eine Summe daraus. Schlaffe Seile werden je Stellung herausgenommen.
## Bricht ein Teil, wird mit dem Rest neu gerechnet, bis es hält oder das Fahrzeug abstürzt.

const Rules := preload("res://minigames/brueckenbauer/bruecken_rules.gd")

## Je Baustoff (Rules.Kind): Dehn- und Biegesteifigkeit, Eigengewicht je Meter, Grenzen für Zug, Druck und Biegung.
const EA: Array[float] = [900.0, 1000.0, 2600.0, 900.0]
const EI: Array[float] = [22.0, 14.0, 45.0, 0.0]
const WEIGHT: Array[float] = [0.10, 0.03, 0.06, 0.01]
const PULL: Array[float] = [17.0, 13.0, 34.0, 17.0]
const PUSH: Array[float] = [17.0, 13.0, 34.0, 0.0]
const BEND: Array[float] = [2.4, 1.5, 4.5, 1.0]
## Lange Teile knicken unter Druck leichter: ab dieser Länge (m) sinkt die Grenze.
const BUCKLE_LENGTH := 2.4
const ANCHOR_SPRING := 6.0 # Anker halten auch etwas gegen Verdrehen
const MAX_SAG := 1.0 # biegt sie sich weiter durch, stürzt sie ein
const SAMPLE := 0.5 # Abstand der gerechneten Stellungen (m)
const MAX_BREAKS := 7 # so viele Brüche an einer Stelle, dann ist alles hin
const SLACK := 0.0001


## Rechnung im Hintergrund: start(), dann done() abfragen und result lesen.
class Job:
	var result: Dictionary = {}
	var _task := -1

	func start(map: Dictionary, plan: PackedInt32Array, termites: bool) -> void:
		_task = WorkerThreadPool.add_task(func() -> void: result = new_run(map, plan, termites))

	func done() -> bool:
		if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
		return _task < 0

	func wait() -> void:
		if _task >= 0:
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1

	static func new_run(map: Dictionary, plan: PackedInt32Array, termites: bool) -> Dictionary:
		return load("res://minigames/brueckenbauer/bruecken_statik.gd").new().run(map, plan, termites)


var _count := 0
var _kind := PackedInt32Array()
var _a := PackedInt32Array()
var _b := PackedInt32Array()
var _len := PackedFloat64Array()
var _cos := PackedFloat64Array()
var _sin := PackedFloat64Array()
var _pull := PackedFloat64Array()
var _push := PackedFloat64Array()
var _nodes: Array[Vector2i] = []
var _pos := PackedVector2Array()
var _dof := PackedInt32Array() # je Punkt 3: Nummer des Freiheitsgrads oder -1 (fest)
var _dofs := 0
var _alive := PackedByteArray()
var _jumps: Array = [] # gelungene Flüge der Fahrbahn (Rules.flight)
var _states: Dictionary = {} # Schlüssel (lebende Teile, schlaffe Seile) -> gelöster Zustand


## Ganze Kolonne über diese Brücke. Ergebnis:
##   crossed: Fahrzeuge drüben, progress: wie weit (0..1) das nächste kam, reason: "", "loch", "bruch",
##     "sprung" (Sprung kommt nirgends an) oder "hart" (Landung am Ziel zu hart)
##   nodes: Punkte, path: Straße, broken_first: Teile, die schon ohne Fahrzeug fallen
##   runs: je Fahrzeug { "samples": [{ "x", "disp", "stress" }], "breaks": [[x, Teil], …], "fail": x oder -1 }
##   jump: Sprungbrücke, jumps und miss: die Flüge (Rules.route)
##   worst: größte Belastung je Teil über alles (über 1 = gebrochen)
func run(map: Dictionary, plan: PackedInt32Array, termites := false) -> Dictionary:
	_prepare(map, plan, termites)
	var worst := PackedFloat32Array()
	worst.resize(_count)
	var result := { "crossed": 0, "progress": 0.0, "reason": "", "nodes": _nodes, "path": [], "broken_first": [], "runs": [],
			"worst": worst, "jump": false, "jumps": [], "miss": {}, "cost": Rules.cost(plan, termites) }
	_drop_loose(result["broken_first"])
	# Hält sie sich selbst?
	for i in MAX_BREAKS:
		var rest := _evaluate({})
		_note(worst, rest["stress"])
		if rest["max"] <= 1.0 and rest["sag"] <= MAX_SAG:
			break
		_break(rest["worst"], result["broken_first"])
	var route := Rules.route(map, plan, _alive)
	var path: Array[int] = route["path"]
	for key: String in ["path", "jump", "jumps", "miss"]:
		result[key] = route[key]
	_jumps = route["jumps"]
	var span := Rules.span(map)
	var road_end := 0.0
	if not path.is_empty():
		road_end = _pos[_b[path[-1]]].x
	var whole: bool = route["whole"]
	# Wer weit hinter der Kante aufkommt, ist erst dort drüben
	var landed: float = _jumps[-1]["to"].x if not _jumps.is_empty() else 0.0
	for vehicle: Dictionary in Rules.CONVOY:
		var run_info := { "samples": [], "breaks": [], "fail": -1.0 }
		result["runs"].append(run_info)
		var gap: float = vehicle["gap"]
		var axle: float = vehicle["weight"] / 2.0
		var x := 0.0
		while x <= maxf(span + gap, landed + SAMPLE) + 0.01:
			if not whole and x >= road_end - 0.01:
				run_info["fail"] = road_end
				result["reason"] = "sprung" if result["jump"] else "loch"
				break
			var hard := _hard_landing(map, x)
			if hard >= 0 and _jumps[hard]["part"] < 0:
				run_info["fail"] = _jumps[hard]["to"].x
				result["reason"] = "hart"
				break
			var tries := 0
			var failed := false
			while true:
				var loads := {}
				_load(loads, path, x, axle)
				_load(loads, path, x - gap, axle)
				var state := _evaluate(loads)
				_note(worst, state["stress"])
				var collapse: bool = state["sag"] > MAX_SAG
				if hard >= 0: # Der Aufprall schlägt das Straßenstück durch
					state["worst"] = _jumps[hard]["part"]
				elif state["max"] <= 1.0 and not collapse:
					run_info["samples"].append({ "x": x, "disp": state["disp"], "stress": state["stress"] })
					break
				tries += 1
				var lost: Array = []
				_break(state["worst"], lost)
				for index: int in lost:
					run_info["breaks"].append([x, index])
				if collapse or tries >= MAX_BREAKS or lost.any(func(index: int) -> bool: return path.has(index)):
					run_info["samples"].append({ "x": x, "disp": state["disp"], "stress": state["stress"] })
					failed = true
					break
			if failed:
				run_info["fail"] = minf(x, span)
				result["reason"] = "bruch"
				break
			x += SAMPLE
		if run_info["fail"] >= 0.0:
			result["progress"] = clampf(run_info["fail"] / span, 0.0, 0.99)
			break
		result["crossed"] += 1
	return result


## Sprung, nach dem die Vorderachse bei x gerade zu hart aufgekommen ist, sonst -1.
func _hard_landing(map: Dictionary, x: float) -> int:
	for i in _jumps.size():
		if x >= _jumps[i]["to"].x and Rules.too_hard(map, _jumps[i]):
			return i
	return -1


func _note(worst: PackedFloat32Array, stress: PackedFloat32Array) -> void:
	for i in _count:
		worst[i] = maxf(worst[i], stress[i])


func _prepare(map: Dictionary, plan: PackedInt32Array, termites: bool) -> void:
	_count = Rules.count(plan)
	_states.clear()
	_nodes.clear()
	var fixed := Rules.anchors(map)
	# Nur Punkte, an denen etwas hängt, von links nach rechts: Das hält die Matrix schmal
	for i in _count:
		var p := Rules.part(plan, i)
		for point: Vector2i in [p[1], p[2]]:
			if not _nodes.has(point):
				_nodes.append(point)
	_nodes.sort_custom(func(p: Vector2i, q: Vector2i) -> bool: return p.x < q.x if p.x != q.x else p.y < q.y)
	var index := {}
	_dofs = 0
	for i in _nodes.size():
		index[_nodes[i]] = i
		_pos.append(Rules.world(_nodes[i]))
		if fixed.has(_nodes[i]):
			_dof.append_array(PackedInt32Array([-1, -1, _dofs]))
			_dofs += 1
		else:
			_dof.append_array(PackedInt32Array([_dofs, _dofs + 1, _dofs + 2]))
			_dofs += 3
	_alive.resize(_count)
	_alive.fill(1)
	for i in _count:
		var p := Rules.part(plan, i)
		var kind: int = p[0]
		var a: int = index[p[1]]
		var b: int = index[p[2]]
		var dx := float(_pos[b].x) - float(_pos[a].x)
		var dy := float(_pos[b].y) - float(_pos[a].y)
		var l := sqrt(dx * dx + dy * dy)
		_kind.append(kind)
		_a.append(a)
		_b.append(b)
		_len.append(l)
		_cos.append(dx / l)
		_sin.append(dy / l)
		var weak := Rules.TERMITE_WOOD if termites and kind == Rules.Kind.WOOD else 1.0
		_pull.append(PULL[kind] * weak)
		_push.append(PUSH[kind] * weak * minf(1.0, (BUCKLE_LENGTH / l) * (BUCKLE_LENGTH / l)))


## Fahrzeugachse bei x auf die beiden Punkte des Straßenstücks darunter verteilen. Im Flug trägt nichts, nach der Landung
## drückt sie kurz stärker.
func _load(loads: Dictionary, path: Array[int], x: float, weight: float) -> void:
	for jump: Dictionary in _jumps:
		if absf(x - jump["from"].x) < 0.01: # genau auf der Absprungkante
			for i in path:
				if absf(_pos[_b[i]].x - x) < 0.01:
					loads[_b[i]] = loads.get(_b[i], 0.0) + weight
			return
		if x > jump["from"].x and x < jump["to"].x:
			return
		if x >= jump["to"].x and x < jump["to"].x + Rules.JUMP_IMPACT_LENGTH:
			weight *= 1.0 + Rules.JUMP_IMPACT * jump["hard"]
	for i in path:
		var x0 := _pos[_a[i]].x
		var x1 := _pos[_b[i]].x
		if x >= x0 and x < x1:
			var t := (x - x0) / (x1 - x0)
			loads[_a[i]] = loads.get(_a[i], 0.0) + weight * (1.0 - t)
			loads[_b[i]] = loads.get(_b[i], 0.0) + weight * t
			return


## Teil bricht; alles, was danach an keinem Anker mehr hängt, fällt mit.
func _break(index: int, lost: Array) -> void:
	if index < 0:
		return
	_alive[index] = 0
	lost.append(index)
	_drop_loose(lost)


func _drop_loose(lost: Array) -> void:
	var held := PackedByteArray()
	held.resize(_nodes.size())
	for i in _nodes.size():
		held[i] = 1 if _dof[i * 3] < 0 else 0
	var changed := true
	while changed:
		changed = false
		for i in _count:
			if _alive[i] != 0 and held[_a[i]] != held[_b[i]]:
				held[_a[i]] = 1
				held[_b[i]] = 1
				changed = true
	for i in _count:
		if _alive[i] != 0 and held[_a[i]] == 0:
			_alive[i] = 0
			lost.append(i)


## Verschiebung und Belastung unter diesen Lasten { Punkt: Gewicht } samt Eigengewicht.
func _evaluate(loads: Dictionary) -> Dictionary:
	var slack := PackedByteArray()
	slack.resize(_count)
	var state: Dictionary
	var disp: PackedFloat64Array
	var forces: PackedFloat64Array
	for attempt in 7:
		state = _state(slack)
		disp = state["dead"].duplicate()
		forces = state["dead_forces"].duplicate()
		for node: int in loads:
			if _dof[node * 3 + 1] < 0:
				continue # Last auf einem Anker trägt der Fels
			var unit := _unit(state, node)
			var w: float = loads[node]
			var unit_disp: PackedFloat64Array = unit[0]
			var unit_forces: PackedFloat64Array = unit[1]
			for i in _dofs:
				disp[i] += unit_disp[i] * w
			for i in forces.size():
				forces[i] += unit_forces[i] * w
		# Seile, die gedrückt würden, hängen durch; schlaffe, die gezogen würden, greifen wieder
		var changed := false
		for i in _count:
			if _kind[i] != Rules.Kind.ROPE or _alive[i] == 0:
				continue
			var loose := 1 if _stretch(i, disp) < -SLACK * (1.0 if slack[i] == 0 else -1.0) else 0
			if loose != slack[i]:
				slack[i] = loose
				changed = true
		if not changed:
			break
	var stress := PackedFloat32Array()
	stress.resize(_count)
	var worst := -1
	var highest := 0.0
	for i in _count:
		if _alive[i] == 0 or slack[i] != 0:
			continue
		var n := forces[i * 3]
		var limit := _pull[i] if n >= 0.0 else _push[i]
		var s := absf(n) / maxf(limit, 0.01)
		if _kind[i] == Rules.Kind.ROPE:
			s = maxf(n, 0.0) / _pull[i]
		else:
			s += maxf(absf(forces[i * 3 + 1]), absf(forces[i * 3 + 2])) / BEND[_kind[i]]
		stress[i] = s
		if s > highest:
			highest = s
			worst = i
	var shown := PackedVector2Array()
	shown.resize(_nodes.size())
	var sag := 0.0
	for i in _nodes.size():
		if _dof[i * 3] >= 0:
			var u := disp[_dof[i * 3]]
			var v := disp[_dof[i * 3 + 1]]
			sag = maxf(sag, maxf(absf(u), absf(v)))
			shown[i] = Vector2(clampf(u, -1.5, 1.5), clampf(v, -1.5, 1.5))
	return { "disp": shown, "stress": stress, "max": highest, "worst": worst, "sag": sag }


func _stretch(i: int, disp: PackedFloat64Array) -> float:
	var ends := 0.0
	var a := _a[i] * 3
	var b := _b[i] * 3
	if _dof[b] >= 0:
		ends += disp[_dof[b]] * _cos[i] + disp[_dof[b + 1]] * _sin[i]
	if _dof[a] >= 0:
		ends -= disp[_dof[a]] * _cos[i] + disp[_dof[a + 1]] * _sin[i]
	return ends


## Gelöster Zustand für die lebenden Teile ohne die schlaffen Seile (zwischengespeichert).
func _state(slack: PackedByteArray) -> Dictionary:
	var used := _alive.duplicate()
	for i in _count:
		if slack[i] != 0:
			used[i] = 0
	var key := used.hex_encode()
	if _states.has(key):
		return _states[key]
	var state := _factor(used)
	state["used"] = used
	var load_vector := PackedFloat64Array()
	load_vector.resize(_dofs)
	for i in _count: # Eigengewicht auch der schlaffen Seile
		if _alive[i] == 0:
			continue
		var half := WEIGHT[_kind[i]] * _len[i] / 2.0
		for node: int in [_a[i], _b[i]]:
			if _dof[node * 3 + 1] >= 0:
				load_vector[_dof[node * 3 + 1]] -= half
	state["dead"] = _solve(state, load_vector)
	state["dead_forces"] = _forces(state["dead"], used)
	state["units"] = {}
	_states[key] = state
	return state


## Einheitslast nach unten an einem Punkt: [Verschiebungen, Kräfte].
func _unit(state: Dictionary, node: int) -> Array:
	var units: Dictionary = state["units"]
	if not units.has(node):
		var load_vector := PackedFloat64Array()
		load_vector.resize(_dofs)
		load_vector[_dof[node * 3 + 1]] = -1.0
		var disp := _solve(state, load_vector)
		units[node] = [disp, _forces(disp, state["used"])]
	return units[node]


## Steifigkeitsmatrix aufstellen und zerlegen (Cholesky, nur der belegte Streifen links der Diagonale).
func _factor(used: PackedByteArray) -> Dictionary:
	var first := PackedInt32Array()
	first.resize(_dofs)
	for i in _dofs:
		first[i] = i
	for m in _count:
		if used[m] == 0:
			continue
		var low := _dofs
		for node: int in [_a[m], _b[m]]:
			for k in 3:
				if _dof[node * 3 + k] >= 0:
					low = mini(low, _dof[node * 3 + k])
		for node: int in [_a[m], _b[m]]:
			for k in 3:
				var d := _dof[node * 3 + k]
				if d >= 0:
					first[d] = mini(first[d], low)
	# Zeile i liegt ab start[i] - first[i]: Element (i, j) steht bei row[i] + j
	var row := PackedInt32Array()
	row.resize(_dofs)
	var total := 0
	for i in _dofs:
		row[i] = total - first[i]
		total += i - first[i] + 1
	var k_matrix := PackedFloat64Array()
	k_matrix.resize(total)
	for i in _dofs:
		k_matrix[row[i] + i] = 0.000001
	for i in _nodes.size():
		if _dof[i * 3] < 0:
			k_matrix[row[_dof[i * 3 + 2]] + _dof[i * 3 + 2]] += ANCHOR_SPRING
	for m in _count:
		if used[m] != 0:
			_add_stiffness(m, k_matrix, row)
	for i in _dofs:
		var row_i := row[i]
		var first_i := first[i]
		for j in range(first_i, i):
			var row_j := row[j]
			var sum := k_matrix[row_i + j]
			for k in range(maxi(first_i, first[j]), j):
				sum -= k_matrix[row_i + k] * k_matrix[row_j + k]
			k_matrix[row_i + j] = sum / k_matrix[row_j + j]
		var diagonal := k_matrix[row_i + i]
		for k in range(first_i, i):
			var v := k_matrix[row_i + k]
			diagonal -= v * v
		k_matrix[row_i + i] = sqrt(maxf(diagonal, 0.0000001))
	return { "l": k_matrix, "row": row, "first": first }


func _add_stiffness(m: int, k_matrix: PackedFloat64Array, row: PackedInt32Array) -> void:
	var c := _cos[m]
	var s := _sin[m]
	var l := _len[m]
	var axial := EA[_kind[m]] / l
	var ei := EI[_kind[m]]
	var k12 := 12.0 * ei / (l * l * l)
	var k6 := 6.0 * ei / (l * l)
	var k4 := 4.0 * ei / l
	var k2 := 2.0 * ei / l
	var xx := axial * c * c + k12 * s * s
	var xy := (axial - k12) * c * s
	var yy := axial * s * s + k12 * c * c
	var e: Array[float] = [
		xx, xy, -k6 * s, -xx, -xy, -k6 * s,
		xy, yy, k6 * c, -xy, -yy, k6 * c,
		-k6 * s, k6 * c, k4, k6 * s, -k6 * c, k2,
		-xx, -xy, k6 * s, xx, xy, k6 * s,
		-xy, -yy, -k6 * c, xy, yy, -k6 * c,
		-k6 * s, k6 * c, k2, k6 * s, -k6 * c, k4]
	var d: Array[int] = []
	for node: int in [_a[m], _b[m]]:
		for k in 3:
			d.append(_dof[node * 3 + k])
	for i in 6:
		if d[i] < 0:
			continue
		for j in 6:
			if d[j] >= 0 and d[j] <= d[i]:
				k_matrix[row[d[i]] + d[j]] += e[i * 6 + j]


func _solve(state: Dictionary, load_vector: PackedFloat64Array) -> PackedFloat64Array:
	var l: PackedFloat64Array = state["l"]
	var row: PackedInt32Array = state["row"]
	var first: PackedInt32Array = state["first"]
	var x := load_vector
	for i in _dofs:
		var sum := x[i]
		var row_i := row[i]
		for k in range(first[i], i):
			sum -= l[row_i + k] * x[k]
		x[i] = sum / l[row_i + i]
	for i in range(_dofs - 1, -1, -1):
		var row_i := row[i]
		x[i] /= l[row_i + i]
		var v := x[i]
		for k in range(first[i], i):
			x[k] -= l[row_i + k] * v
	return x


## Je Teil drei Werte: Längskraft (Zug > 0) und Biegemoment an beiden Enden.
func _forces(disp: PackedFloat64Array, used: PackedByteArray) -> PackedFloat64Array:
	var result := PackedFloat64Array()
	result.resize(_count * 3)
	for m in _count:
		if used[m] == 0:
			continue
		var c := _cos[m]
		var s := _sin[m]
		var l := _len[m]
		var a := _a[m] * 3
		var b := _b[m] * 3
		var ua := 0.0
		var va := 0.0
		var ub := 0.0
		var vb := 0.0
		if _dof[a] >= 0:
			ua = disp[_dof[a]]
			va = disp[_dof[a + 1]]
		if _dof[b] >= 0:
			ub = disp[_dof[b]]
			vb = disp[_dof[b + 1]]
		var ta := disp[_dof[a + 2]]
		var tb := disp[_dof[b + 2]]
		result[m * 3] = EA[_kind[m]] / l * ((ub - ua) * c + (vb - va) * s)
		var ei := EI[_kind[m]]
		if ei > 0.0:
			var across := (vb - va) * c - (ub - ua) * s
			result[m * 3 + 1] = ei / l * (4.0 * ta + 2.0 * tb - 6.0 * across / l)
			result[m * 3 + 2] = ei / l * (2.0 * ta + 4.0 * tb - 6.0 * across / l)
	return result
