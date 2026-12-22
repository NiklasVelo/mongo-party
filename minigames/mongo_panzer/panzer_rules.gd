extends RefCounted
## Mongo-Panzer: Karte (Raster aus Boden, Mauern und Kisten) und Flugbahn der Geschosse.
## Ohne Autoloads, damit Spiel, Bots und Tests dieselbe Rechnung benutzen.
## Einbinden per: const Rules := preload("res://minigames/mongo_panzer/panzer_rules.gd")
##
## Die Karte entsteht aus Spielerzahl und Saat auf allen Rechnern gleich (RandomNumberGenerator mit
## fester Saat) und ist punktsymmetrisch, damit keine Ecke im Vorteil ist. Startplätze liegen auf
## einer Ellipse um die Mitte, um jeden bleibt ein freies 3×3-Feld.
## Geschosse sind Punkte, die an den Kanten der Rasterzellen exakt abprallen (trace()).

const Self := preload("res://minigames/mongo_panzer/panzer_rules.gd")

enum Cell { FLOOR, WALL, CRATE }

## Kantenlänge einer Rasterzelle (m)
const CELL := 1.6
## Höhe der Geschosse über dem Boden
const BULLET_Y := 0.7
## So oft prallt ein Geschoss ab; beim nächsten Wandkontakt ist es weg.
const MAX_BOUNCES := 2
## ... mit der Mutation „Querschläger“
const WILD_BOUNCES := 5
## So viele Zellen liegen mindestens zwischen zwei Startplätzen (wenn es geht)
const MIN_SPAWN_GAP := 2.6
## Kleiner Zeitvergleich an Zellkanten (Ecke = beide Kanten gleichzeitig)
const EPS := 0.0001

var width := 0
var height := 0
## Zellen zeilenweise: index = z * width + x
var cells := PackedByteArray()
## Startplätze (Zellen), Reihenfolge rund um die Mitte
var spawns: Array[Vector2i] = []
var seed_value := 0
## Abpraller in dieser Runde (MAX_BOUNCES oder WILD_BOUNCES)
var max_bounces := MAX_BOUNCES


## Kartengröße (Zellen) je Spielerzahl
static func size_for(player_count: int) -> Vector2i:
	if player_count <= 4:
		return Vector2i(17, 11)
	if player_count <= 8:
		return Vector2i(21, 13)
	return Vector2i(25, 15)


## Neue Karte für so viele Spieler (mindestens 2 Startplätze).
static func generate(player_count: int, p_seed: int) -> Self:
	var rules := Self.new()
	rules._generate(maxi(2, player_count), p_seed)
	return rules


# --- Zellen und Welt ---------------------------------------------------------------

func index_of(c: Vector2i) -> int:
	return c.y * width + c.x


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < width and c.y < height


func get_cell(c: Vector2i) -> int:
	return cells[index_of(c)] if in_bounds(c) else Cell.WALL


## Prallen Geschosse hier ab? (Mauer oder Kiste; außerhalb immer)
func is_solid(c: Vector2i) -> bool:
	return get_cell(c) != Cell.FLOOR


## Kiste wegsprengen. true, wenn hier wirklich eine war.
func destroy_crate(c: Vector2i) -> bool:
	if get_cell(c) != Cell.CRATE:
		return false
	cells[index_of(c)] = Cell.FLOOR
	return true


## Breite und Tiefe der Arena in Metern
func extent() -> Vector2:
	return Vector2(width, height) * CELL


func cell_center(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5 - width / 2.0) * CELL, 0.0, (c.y + 0.5 - height / 2.0) * CELL)


func cell_of(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / CELL + width / 2.0), floori(pos.z / CELL + height / 2.0))


## Gegenüberliegende Zelle (Punktspiegelung an der Mitte)
func mirror(c: Vector2i) -> Vector2i:
	return Vector2i(width - 1 - c.x, height - 1 - c.y)


func spawn_position(index: int) -> Vector3:
	return cell_center(spawns[index]) + Vector3(0, 0.05, 0)


# --- Geschosse ---------------------------------------------------------------------

## Bewegt ein Geschoss um distance Meter. Es prallt an Mauern und Kisten ab, höchstens
## bounces_left Mal; der nächste Wandkontakt beendet es ("dead").
## Ergebnis: { "pos", "dir", "bounces" (in diesem Stück), "dead", "points" (Start, Abprallpunkte, Ende) }
func trace(start: Vector3, dir: Vector3, distance: float, bounces_left: int) -> Dictionary:
	var d := Vector2(dir.x, dir.z).normalized()
	var origin := Vector2(-width / 2.0, -height / 2.0) * CELL
	var p := Vector2(start.x, start.z) - origin
	var c := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	var y := start.y
	var points: Array[Vector3] = [start]
	var result := { "pos": start, "dir": Vector3(d.x, 0, d.y), "bounces": 0, "dead": false, "points": points }
	if is_solid(c) or d.length_squared() < 0.5:
		result["dead"] = true
		return result
	var remaining := distance
	var bounces := 0
	var guard := 0
	while remaining > 0.0 and guard < 4096:
		guard += 1
		var tx := INF
		var tz := INF
		if d.x > 1e-9:
			tx = ((c.x + 1) * CELL - p.x) / d.x
		elif d.x < -1e-9:
			tx = (c.x * CELL - p.x) / d.x
		if d.y > 1e-9:
			tz = ((c.y + 1) * CELL - p.y) / d.y
		elif d.y < -1e-9:
			tz = (c.y * CELL - p.y) / d.y
		tx = maxf(tx, 0.0)
		tz = maxf(tz, 0.0)
		var t := minf(tx, tz)
		if t >= remaining:
			p += d * remaining
			remaining = 0.0
			break
		p += d * t
		remaining -= t
		var sx := 1 if d.x > 0.0 else -1
		var sz := 1 if d.y > 0.0 else -1
		var flip_x := false
		var flip_z := false
		if absf(tx - tz) <= EPS:
			# Genau auf eine Ecke: beide Nachbarn und die Diagonale ansehen
			var solid_x := is_solid(Vector2i(c.x + sx, c.y))
			var solid_z := is_solid(Vector2i(c.x, c.y + sz))
			flip_x = solid_x
			flip_z = solid_z
			if not solid_x and not solid_z and is_solid(Vector2i(c.x + sx, c.y + sz)):
				flip_x = true
				flip_z = true
			if not flip_x:
				c.x += sx
			if not flip_z:
				c.y += sz
		elif tx < tz:
			if is_solid(Vector2i(c.x + sx, c.y)):
				flip_x = true
			else:
				c.x += sx
		else:
			if is_solid(Vector2i(c.x, c.y + sz)):
				flip_z = true
			else:
				c.y += sz
		if flip_x or flip_z:
			var hit := Vector3(p.x + origin.x, y, p.y + origin.y)
			points.append(hit)
			if bounces >= bounces_left:
				result["pos"] = hit
				result["dead"] = true
				result["bounces"] = bounces
				return result
			bounces += 1
			if flip_x:
				d.x = -d.x
			if flip_z:
				d.y = -d.y
	var end := Vector3(p.x + origin.x, y, p.y + origin.y)
	points.append(end)
	result["pos"] = end
	result["dir"] = Vector3(d.x, 0, d.y)
	result["bounces"] = bounces
	return result


## Vorschau der Flugbahn beim Zielen: dieselbe trace()-Rechnung wie beim echten Geschoss (also mit
## allen erlaubten Abprallern), dazu die Frage, ob der Weg den eigenen Panzer an own_pos trifft.
## Die ersten grace_distance Meter zählen nicht (wie OWN_GRACE beim Server: aus dem Rohr heraus
## trifft sich der Panzer nicht). Ergebnis: { "points" (Start, Abprallpunkte, Ende), "hits_self" }
func preview(start: Vector3, dir: Vector3, distance: float, own_pos: Vector3, hit_radius: float,
		grace_distance: float) -> Dictionary:
	var res := trace(start, dir, distance, max_bounces)
	var points: Array = res["points"]
	var hits_self := false
	var travelled := 0.0
	for k in points.size() - 1:
		var a: Vector3 = points[k]
		var b: Vector3 = points[k + 1]
		var length := Vector2(b.x - a.x, b.z - a.z).length()
		if travelled + length > grace_distance and length > 0.0:
			var skip := clampf((grace_distance - travelled) / length, 0.0, 1.0)
			if segment_distance(a.lerp(b, skip), b, own_pos) < hit_radius:
				hits_self = true
				break
		travelled += length
	return { "points": points, "hits_self": hits_self }


## Freie Schusslinie zwischen zwei Punkten (ohne Abprallen)?
func line_of_sight(a: Vector3, b: Vector3) -> bool:
	var flat := Vector3(b.x - a.x, 0, b.z - a.z)
	if flat.length() < 0.01:
		return true
	var res := trace(Vector3(a.x, BULLET_Y, a.z), flat, flat.length(), 0)
	return not res["dead"]


## Kürzester Abstand von p zur Strecke a–b (nur waagerecht)
static func segment_distance(a: Vector3, b: Vector3, p: Vector3) -> float:
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	var p2 := Vector2(p.x, p.z)
	var ab := b2 - a2
	var len_sq := ab.length_squared()
	var t := 0.0 if len_sq < 1e-9 else clampf((p2 - a2).dot(ab) / len_sq, 0.0, 1.0)
	return p2.distance_to(a2 + ab * t)


## Blickwinkel (wie PlayerAvatar.facing) zu einer Richtung und zurück
static func yaw_of(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)


static func dir_of(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


# --- Wege (Bots) -------------------------------------------------------------------

## Kürzester Weg über freie Zellen (4er-Nachbarschaft), ohne Start, mit Ziel. Leer = kein Weg.
func find_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if not in_bounds(from) or not in_bounds(to) or is_solid(to):
		return path
	var came := {}
	came[from] = from
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		if c == to:
			break
		for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := c + step
			if not came.has(n) and in_bounds(n) and not is_solid(n):
				came[n] = c
				queue.append(n)
	if not came.has(to):
		return path
	var c := to
	while c != from:
		path.push_front(c)
		c = came[c]
	return path


## Alle von from aus erreichbaren freien Zellen. through_crates: Kisten zählen als frei.
func reachable(from: Vector2i, through_crates := false) -> Dictionary:
	var seen := {}
	if not in_bounds(from):
		return seen
	seen[from] = true
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := c + step
			if seen.has(n) or not in_bounds(n):
				continue
			var kind := get_cell(n)
			if kind == Cell.FLOOR or (through_crates and kind == Cell.CRATE):
				seen[n] = true
				queue.append(n)
	return seen


# --- Erzeugen ----------------------------------------------------------------------

func _generate(player_count: int, p_seed: int) -> void:
	seed_value = p_seed
	var size := size_for(player_count)
	width = size.x
	height = size.y
	var rng := RandomNumberGenerator.new()
	rng.seed = p_seed
	for attempt in 40:
		_fill_border()
		_place_spawns(player_count, rng.randf() * TAU)
		_place_obstacles(rng)
		if _connected():
			_close_pockets()
			return
	# Notfall: nur Rand und Startplätze (kommt praktisch nie vor)
	_fill_border()
	_place_spawns(player_count, 0.0)


func _fill_border() -> void:
	cells.resize(width * height)
	for z in height:
		for x in width:
			var border := x == 0 or z == 0 or x == width - 1 or z == height - 1
			cells[z * width + x] = Cell.WALL if border else Cell.FLOOR


## Startplätze gleichmäßig auf einer Ellipse um die Mitte (mindestens 3 Zellen vom Rand weg
## gibt es nicht immer, deshalb 2), jeder auf einer eigenen Zelle.
func _place_spawns(count: int, offset: float) -> void:
	spawns.clear()
	var radius := Vector2(width / 2.0 - 2.5, height / 2.0 - 2.2)
	var center := Vector2((width - 1) / 2.0, (height - 1) / 2.0)
	for i in count:
		var angle := offset + TAU * i / count
		var want := center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y)
		var c := Vector2i(clampi(roundi(want.x), 2, width - 3), clampi(roundi(want.y), 2, height - 3))
		# Die nächste Zelle in der Nähe, die genug Abstand zu den anderen Startplätzen hat
		var best := c
		var best_d := INF
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				var n := Vector2i(clampi(c.x + dx, 2, width - 3), clampi(c.y + dz, 2, height - 3))
				if spawns.has(n):
					continue
				var dist := Vector2(n).distance_to(want)
				for s in spawns:
					if Vector2(n).distance_to(Vector2(s)) < MIN_SPAWN_GAP:
						dist += 100.0
				if dist < best_d:
					best_d = dist
					best = n
		spawns.append(best)


## Ist diese Zelle (oder ihr Spiegelbild) Teil eines Startfelds (3×3 um einen Startplatz)?
func _near_spawn(c: Vector2i) -> bool:
	var m := mirror(c)
	for s in spawns:
		if maxi(absi(s.x - c.x), absi(s.y - c.y)) <= 1 or maxi(absi(s.x - m.x), absi(s.y - m.y)) <= 1:
			return true
	return false


func _set_pair(c: Vector2i, kind: int) -> void:
	if c.x <= 0 or c.y <= 0 or c.x >= width - 1 or c.y >= height - 1 or _near_spawn(c):
		return
	cells[index_of(c)] = kind
	cells[index_of(mirror(c))] = kind


func _place_obstacles(rng: RandomNumberGenerator) -> void:
	# Gerade Mauerstücke (2 bis 4 Zellen), dazu Kistenreihen und einzelne Kisten; alles gespiegelt
	var segments := int(width * height / 30.0)
	for i in segments:
		var kind := Cell.WALL if rng.randf() < 0.65 else Cell.CRATE
		var start := Vector2i(rng.randi_range(2, width - 3), rng.randi_range(2, height - 3))
		var length := rng.randi_range(2, 4)
		var horizontal := rng.randf() < 0.5
		for k in length:
			_set_pair(start + (Vector2i(k, 0) if horizontal else Vector2i(0, k)), kind)
	for i in int(width * height / 45.0):
		_set_pair(Vector2i(rng.randi_range(1, width - 2), rng.randi_range(1, height - 2)), Cell.CRATE)
	# Ein Riegel in der Mitte, damit niemand quer über die ganze Karte schießt
	if rng.randf() < 0.7:
		var mid := Vector2i(width / 2, height / 2)
		for c: Vector2i in [mid + Vector2i(-1, 0), mid, mid + Vector2i(1, 0)]:
			_set_pair(c, Cell.WALL)


## Sind alle Startplätze ohne Kisten miteinander verbunden?
func _connected() -> bool:
	var seen := reachable(spawns[0])
	for s in spawns:
		if not seen.has(s):
			return false
	return true


## Freie Zellen, die man nie erreicht (auch nicht nach Sprengen der Kisten), werden Mauer.
func _close_pockets() -> void:
	var seen := reachable(spawns[0], true)
	for z in height:
		for x in width:
			var c := Vector2i(x, z)
			if get_cell(c) != Cell.WALL and not seen.has(c):
				cells[index_of(c)] = Cell.WALL
