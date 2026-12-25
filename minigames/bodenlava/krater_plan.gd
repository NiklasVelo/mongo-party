extends RefCounted
## Bauplan des Kraters der Bodenlava: welche Blöcke wo schweben. Entsteht ganz aus der Saat der Runde, ist also auf
## allen Rechnern gleich und in jeder Runde anders. Reine Rechnung ohne Knoten, damit Tests viele Saaten prüfen können.
##
## Zusagen (tools/bodenlava_test.gd prüft sie über viele Saaten):
##   - Es gibt LEVELS Ebenen, mehr als jemand in einer Runde schafft: Einen Gipfel zum Ausruhen gibt es nicht.
##   - Von jedem Block erreicht man mit einem normalen Sprung mindestens einen der nächsten Ebene, meist mehrere.
##   - Nach oben werden die Lücken weiter, die Blöcke kleiner und mehr davon bewegt oder bröckelnd.

const LEVELS := 150
const LEVEL_HEIGHT := 1.05
const RADIUS := 15.0
const THICKNESS := 0.6
## Ab dieser Ebene ist es so schwer, wie es wird
const HARD_LEVEL := 55.0
## Weitester Abstand der Kanten, unten und oben. Der Sprung trägt aus dem Lauf 3,8 m, auch auf einen 1,35 m höheren Block.
const REACH_EASY := 2.0
const REACH_HARD := 2.8
const RISE_MIN := 0.4
const RISE_MAX := 1.35
const MIN_PATHS := 4
const MAX_PATHS := 9
const CHOICES := 4
## So viel Luft braucht ein Block über und unter sich
const HEADROOM := 4.2

## { pos (Mitte der Oberseite in Ruhe), size, kind ("static"/"move"/"crumble"), level, axis, amp, period, phase }
var blocks: Array[Dictionary] = []
## Ebene -> Nummern ihrer Blöcke (Ebene 0 bleibt leer, das ist der Kraterboden)
var levels: Array[PackedInt32Array] = []
## Block -> erreichbare Blöcke der nächsten Ebene
var next: Array[PackedInt32Array] = []

var _rng := RandomNumberGenerator.new()


func _init(round_seed: int) -> void:
	_rng.seed = hash("Bodenlava %d" % round_seed)
	var rows: Array = [[], _entries()]
	var retries := 0
	while rows.size() <= LEVELS:
		var row := _grow(rows)
		if row.size() < 2: # zugebaut: ein Stück zurück und anders weiter
			retries += 1
			rows.resize(maxi(2, rows.size() - 1 - mini(retries, 6)))
			continue
		rows.append(row)
	_finish(rows)


## 0 unten bis 1 ab HARD_LEVEL
static func difficulty(level: int) -> float:
	return clampf((level - 1) / (HARD_LEVEL - 1.0), 0.0, 1.0)


static func reach(level: int) -> float:
	return lerpf(REACH_EASY, REACH_HARD, difficulty(level))


## Kann man von a nach b springen? Gerechnet mit der ungünstigsten Lage bewegter Blöcke.
static func reachable(a: Dictionary, b: Dictionary) -> bool:
	var rise: float = b["pos"].y - a["pos"].y
	return rise >= RISE_MIN and rise <= RISE_MAX and gap(a, b) + float(a["amp"]) + float(b["amp"]) <= reach(b["level"])


## Abstand der Kanten in der Ruhelage
static func gap(a: Dictionary, b: Dictionary) -> float:
	var sa: Vector2 = a["size"]
	var sb: Vector2 = b["size"]
	return Vector2(maxf(0.0, absf(b["pos"].x - a["pos"].x) - (sa.x + sb.x) / 2.0),
			maxf(0.0, absf(b["pos"].z - a["pos"].z) - (sa.y + sb.y) / 2.0)).length()


## Mitte der Oberseite zur Zeit clock (bewegte Blöcke pendeln)
func top(index: int, clock: float) -> Vector3:
	var b: Dictionary = blocks[index]
	if b["kind"] != "move":
		return b["pos"]
	return b["pos"] + b["axis"] * (sin(TAU * clock / b["period"] + b["phase"]) * b["amp"])


## Block, auf dem jemand an dieser Stelle steht, sonst -1
func under(at: Vector3, clock: float, slack := 0.2) -> int:
	var guess := roundi(at.y / LEVEL_HEIGHT)
	for level in range(maxi(1, guess - 1), mini(LEVELS, guess + 1) + 1):
		for index in levels[level]:
			var spot := top(index, clock)
			var size: Vector2 = blocks[index]["size"]
			if absf(at.y - spot.y) < 0.35 and absf(at.x - spot.x) < size.x / 2.0 + slack and absf(at.z - spot.z) < size.y / 2.0 + slack:
				return index
	return -1


# --- Erzeugung ---------------------------------------------------------------------------------

## Ebene 1: ein Ring aus Einstiegen, vom Kraterboden aus überall erreichbar
func _entries() -> Array:
	var row: Array = []
	for k in 8:
		for attempt in 12: # ein großer Nachbar kann im Weg sein
			var angle := TAU * k / 8.0 + _rng.randf_range(-0.25, 0.25)
			var block := _random_block(1, false)
			_place(block, Vector2.from_angle(angle) * _rng.randf_range(5.0, 11.5))
			if _is_free(block, row):
				row.append(block)
				break
	return row


## Nächste Ebene: Jeder Weg bekommt möglichst einen eigenen Block, damit mehrere nebeneinander nach oben führen.
func _grow(rows: Array) -> Array:
	var level := rows.size()
	var below: Array = rows[level - 1].duplicate()
	_shuffle(below)
	var near: Array = [] # alle Blöcke, denen ein neuer in die Quere kommen kann
	for lower in range(maxi(1, level - 4), level):
		near.append_array(rows[lower])
	var row: Array = []
	for parent: Dictionary in below:
		if row.size() < MAX_PATHS and _place_child(parent, level, row, near, below, 30, false):
			continue
		if _exits(parent, row) == 0:
			_place_child(parent, level, row, near, below, 150, true) # klein und fest, jede Richtung
	# Zweiter Ausweg: Ist ein Block gerade weggebrochen, soll es daneben weitergehen
	for parent: Dictionary in below:
		if row.size() < MIN_PATHS or row.size() < MAX_PATHS and _exits(parent, row) < 2:
			_place_child(parent, level, row, near, below, 60, true)
	return row


static func _exits(parent: Dictionary, row: Array) -> int:
	var count := 0
	for block: Dictionary in row:
		count += int(reachable(parent, block))
	return count


## Setzt einen Block, den man von parent aus erreicht. Unter mehreren Plätzen nimmt er den, der den meisten anderen
## Blöcken von below einen weiteren Ausweg gibt. near enthält auch row, sobald ein Block dazukommt.
func _place_child(parent: Dictionary, level: int, row: Array, near: Array, below: Array, attempts: int, small: bool) -> bool:
	var from := Vector2(parent["pos"].x, parent["pos"].z)
	var limit := reach(level)
	var best := {}
	var best_score := -1
	var found := 0
	for attempt in attempts:
		var angle := _rng.randf() * TAU
		if not small:
			angle = lerp_angle(angle, from.angle() + PI / 2.0, 0.35) # grob im Kreis um die Mitte, die Wege bleiben verteilt
		if from.length() > RADIUS - 4.0:
			angle = lerp_angle(angle, (-from).angle(), 0.5)
		var block := _random_block(level, level > 2 and not small)
		if small:
			block["size"] = Vector2(_rng.randf_range(1.4, 1.9), _rng.randf_range(1.4, 1.9))
		var space := _rng.randf_range(limit * 0.25, limit * 0.95)
		_place(block, from + Vector2.from_angle(angle) * (_half(parent, angle) + _half(block, angle) + space))
		if Vector2(block["pos"].x, block["pos"].z).length() > RADIUS or not reachable(parent, block):
			continue
		if not _is_free(block, near):
			continue
		var score := 0
		for other: Dictionary in below:
			score += int(reachable(other, block))
		if score > best_score:
			best = block
			best_score = score
		found += 1
		if found >= CHOICES:
			break
	if best.is_empty():
		return false
	row.append(best)
	near.append(best)
	return true


func _place(block: Dictionary, at: Vector2) -> void:
	block["pos"] = Vector3(at.x, block["level"] * LEVEL_HEIGHT + _rng.randf_range(-0.12, 0.08), at.y)


## Größe (klein, mittel, groß, langer Steg) und Art (fest, bewegt, bröckelnd)
func _random_block(level: int, allow_special: bool) -> Dictionary:
	var hard := difficulty(level)
	var size: Vector2
	var roll := _rng.randf()
	if roll < 0.25:
		size = Vector2(_rng.randf_range(1.5, 2.0), _rng.randf_range(1.5, 2.0))
	elif roll < 0.7:
		size = Vector2(_rng.randf_range(2.2, 3.2), _rng.randf_range(2.2, 3.2))
	elif roll < 0.85:
		size = Vector2(_rng.randf_range(3.6, 4.6), _rng.randf_range(3.2, 4.2))
	else:
		size = Vector2(_rng.randf_range(4.0, 5.2), _rng.randf_range(1.5, 1.8))
		if _rng.randf() < 0.5:
			size = Vector2(size.y, size.x)
	size *= lerpf(0.9, 0.7, hard)
	var kind := "static"
	var special := _rng.randf() / lerpf(0.2, 0.55, hard)
	if allow_special and special < 0.5:
		kind = "move"
	elif allow_special and special < 1.0:
		kind = "crumble"
	var angle := _rng.randf() * TAU
	return { "pos": Vector3.ZERO, "size": size, "kind": kind, "level": level, "axis": Vector3(cos(angle), 0, sin(angle)),
			"amp": _rng.randf_range(0.7, 1.2) if kind == "move" else 0.0, "period": _rng.randf_range(3.5, 6.0), "phase": _rng.randf() * TAU }


## Halbe Ausdehnung in Richtung angle samt Pendelweg
static func _half(block: Dictionary, angle: float) -> float:
	var size: Vector2 = block["size"]
	return absf(cos(angle)) * size.x / 2.0 + absf(sin(angle)) * size.y / 2.0 + float(block["amp"])


## Keine Überschneidung und genug Kopffreiheit gegenüber den Blöcken in near?
static func _is_free(block: Dictionary, near: Array) -> bool:
	var p: Vector3 = block["pos"]
	var size: Vector2 = block["size"]
	var amp: float = block["amp"]
	for other: Dictionary in near:
		var q: Vector3 = other["pos"]
		var s: Vector2 = other["size"]
		var margin: float = 0.4 + float(other["amp"]) + amp
		if absf(q.x - p.x) < (s.x + size.x) / 2.0 + margin and absf(q.z - p.z) < (s.y + size.y) / 2.0 + margin and absf(q.y - p.y) < HEADROOM:
			return false
	return true


## Sackgassen von oben nach unten entfernen, dann durchnummerieren
func _finish(rows: Array) -> void:
	for level in range(LEVELS - 1, 0, -1):
		rows[level] = rows[level].filter(func(block: Dictionary) -> bool: return _exits(block, rows[level + 1]) > 0)
	for row: Array in rows:
		var numbers := PackedInt32Array()
		for block: Dictionary in row:
			numbers.append(blocks.size())
			blocks.append(block)
		levels.append(numbers)
	for block in blocks:
		var ways := PackedInt32Array()
		if block["level"] < LEVELS:
			for index in levels[block["level"] + 1]:
				if reachable(block, blocks[index]):
					ways.append(index)
		next.append(ways)


func _shuffle(list: Array) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := _rng.randi() % (i + 1)
		var kept: Variant = list[i]
		list[i] = list[j]
		list[j] = kept
