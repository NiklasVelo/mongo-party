extends RefCounted
## Piratenschiffe: Regeln und Rechnungen ohne Szene (auf allen Rechnern gleich, gut testbar).
## Mannschaften, Seekarte (Inseln, Startplätze), Fahrphysik der großen Schiffe, das begehbare Deck mit
## seinen Stationen (Steuer, Mast, Kanonen), Flugbahn der Kanonenkugeln, Rumpftreffer und Wertung.
##
## Richtungen wie in Godot: Gier (yaw) 0 = Bug zeigt nach -Z, positive Gier dreht nach links.
## Schiffskoordinaten: x nach Steuerbord (rechts), z nach achtern (hinten), y nach oben.
## Relative Gier einer Kanone: -PI/2 = Steuerbord (rechts, lokal +X), +PI/2 = Backbord (links).

# Seekarte
## Rand des Seegebiets (Felsen) je nach Schiffszahl
const ARENA_BASE := 150.0
const ARENA_PER_SHIP := 15.0
## Startplätze liegen auf diesem Anteil des Randradius
const SPAWN_SHARE := 0.7
## Ab diesem Radius trägt eine Insel den Leuchtturm (nur die in der Mitte ist so groß)
const CENTER_ISLAND := 20.0
const ISLAND_HEIGHT := 7.0
const ISLAND_SEED := 5813
## Mehr Inseln kennt das Wasser nicht (piratenmeer.gdshader)
const MAX_ISLANDS := 10
## Freies Wasser zwischen zwei Inseln und zum Rand (die Bots halten je Insel gut 11 m Abstand) und um jeden Startplatz
const ISLAND_GAP := 30.0
const SPAWN_CLEAR := 40.0
## Karte „Lagune“: Abstand der großen Inseln von der Mitte
const LAGOON: Array[float] = [55.0, 68.0]
## Karten; welche drankommt, entscheidet die Saat der Runde (islands). center: Radius der Insel in der Mitte (0 = offenes Wasser),
## count: Inseln je Schiff nach Schiffszahl, radius: von/bis, ring: Radius der ersten, die dann auf LAGOON liegt.
const MAPS: Array[Dictionary] = [ # noloc
	{ "name": "Archipel", "center": 20.0, "count": { 2: 3, 3: 2, 4: 2 }, "radius": [7.0, 12.0] },
	{ "name": "Große Insel", "center": 28.0, "count": { 2: 2, 3: 2, 4: 1 }, "radius": [7.0, 11.0] },
	{ "name": "Lagune", "center": 0.0, "count": { 2: 4, 3: 3, 4: 2 }, "radius": [6.0, 10.0], "ring": [13.0, 17.0] },
	{ "name": "Riffe", "center": 20.0, "count": { 2: 4, 3: 3, 4: 2 }, "radius": [5.0, 7.0] },
]

# Schiff
const HALF_LENGTH := 11.0
const HALF_WIDTH := 3.6
## Kollision: Kreise auf der Längsachse
const CIRCLE_OFFSETS: Array[float] = [-7.2, -2.4, 2.4, 7.2]
const CIRCLE_RADIUS := 3.3
const MAX_SPEED := 9.0
const REVERSE_SHARE := 0.2
const ACCELERATION := 1.5
## Wie schnell das Segel (0..1) gesetzt bzw. gerefft wird, pro Sekunde
const SAIL_RATE := 0.5
const TURN_RATE := 0.34
## So schnell geht das Ruder von selbst in die Mitte, wenn niemand am Steuer steht (pro Sekunde)
const RUDDER_RETURN := 0.8
const DECK_Y := 2.0
## Höhe der Kanonenmündung über dem Wasser und Abstand von der Mittellinie
const MUZZLE_Y := 2.6
const MUZZLE_SIDE := 4.2

# Leben
## Grundleben plus Leben je Mann der größten Mannschaft; kleinere Mannschaften bekommen je fehlendem
## Mann 20 % mehr (ein Alleinsegler muss zwischen Steuer und Kanonen laufen).
const HP_BASE := 50.0
const HP_PER_CREW := 12.0
const BALL_DAMAGE := 6.0
## Rammen: ab dieser Annäherung (m/s) gibt es Schaden, je m/s darüber so viel
const RAM_SPEED := 3.0
const RAM_DAMAGE := 1.2

# Kanonen
const BALL_SPEED := 42.0
const GRAVITY := 9.8
const MIN_PITCH := 0.0
const MAX_PITCH := 0.32
## So weit (rad) darf eine Kanone von der Breitseite abweichen
const ARC := 0.6
const RELOAD_TIME := 3.0
## Rumpfprüfung: so viel Spielraum um den Rumpf, bis zu dieser Höhe
const HIT_MARGIN := 0.4
const HIT_HEIGHT := 4.6

# Deck und Stationen
const WALK_SPEED := 5.0
## So nah muss man an einer Station stehen, um sie zu benutzen
const USE_RANGE := 1.9
## Vorne wird das Deck schmal (Bug), hinten endet es vor dem Heck
const DECK_FRONT := -10.0
const DECK_BACK := 9.6
const DECK_TAPER_FROM := -4.5
const DECK_EDGE := 0.45
const MAST_Z := -1.0
const MAST_RADIUS := 0.5
## Höhe des Ausgucks über dem Wasser
const NEST_Y := 17.0
## Wer im Ausguck sitzt, sieht Gegner bis zu dieser Entfernung (und markiert sie für die Mannschaft)
const LOOKOUT_RANGE := 260.0
## Vom Deck aus erkennt man Gegner nur bis hierher (Nebel)
const DECK_SIGHT := 95.0

# Entern
## Berühren sich zwei Rümpfe, hängen Enterhaken die Schiffe so lange aneinander (s); jede neue
## Berührung frischt das auf.
const HOOK_TIME := 8.0
## Verhakte Schiffe fahren höchstens so schnell (m/s) und werden mit höchstens HOOK_PULL m/s auf diesen
## Spalt zwischen den Kollisionskreisen gebracht (m; der Rumpf ist etwas breiter, so liegen sie gut einen
## halben Meter auseinander längsseits).
const HOOK_SPEED := 2.0
const HOOK_GAP := 1.2
const HOOK_PULL := 1.5
## Werden die Rümpfe weiter als das (m) auseinandergerissen, reißen die Leinen.
const HOOK_BREAK := 6.0
## Ohne Haken springt man noch hinüber, solange die Rümpfe so nah sind (m Spalt).
const NEAR_GAP := 2.0
## So weit (m) darf man vom fremden Deck entfernt stehen, um hinüberzuspringen (an der Reling).
const BOARD_REACH := 2.6
## Schubsen: Reichweite (m), Stoßweite (m), so lange (s) nimmt der Geschubste keine Station und
## springt nicht, und so oft (s) darf man schubsen.
const SHOVE_RANGE := 1.9
const SHOVE_PUSH := 2.2
const SHOVE_STUN := 1.2
const SHOVE_COOLDOWN := 0.9

# Schwertkampf, Inseln, Wasser
## Leben einer Figur in Schwerthieben; ein Hieb wirft auch von der Station und sperrt kurz (s) Stationen
## und Sprünge (zurückschlagen geht).
const SWORD_HP := 3
const SWORD_RANGE := 2.2
const SWORD_COOLDOWN := 0.55
const SWORD_STUN := 0.5
## Direkter Kanonentreffer: so nah (m) muss die Kugel an der Körpermitte vorbeifliegen (tötet sofort).
const BALL_HIT_RADIUS := 1.0
## Höhe der Körpermitte über den Füßen
const BODY_MID := 0.9
## Von der Reling auf eine Insel springen: so weit (m) darf der Inselrand höchstens weg sein
const ISLAND_REACH := 2.6
## Begehbarer Anteil des Inselradius (außen ist der Strand schon unter Wasser) und Abstand zum
## Leuchtturm in der Mitte der großen Insel
const ISLAND_WALK := 0.95
const LIGHTHOUSE_CLEAR := 2.8
## Ins Wasser springen geht nur ganz an der Reling (so weit, m, von der Deckkante)
const RAIL_ZONE := 0.35

enum Kind { HELM, MAST, CANNON }
## Stationen auf jedem Schiff: Steuer hinten, Mast mittig, je drei Kanonen an jeder Bordwand.
## side: -1 Steuerbord (rechts, +X), +1 Backbord (links, -X); pos: wo man steht (lokal, Deckhöhe).
const STATIONS: Array[Dictionary] = [ # noloc
	{ "kind": Kind.HELM, "pos": Vector3(0, DECK_Y, 7.6), "side": 0, "name": "Steuer" },
	{ "kind": Kind.MAST, "pos": Vector3(0, DECK_Y, MAST_Z + 1.1), "side": 0, "name": "Mast" },
	{ "kind": Kind.CANNON, "pos": Vector3(2.3, DECK_Y, -4.6), "side": -1, "name": "Kanone" },
	{ "kind": Kind.CANNON, "pos": Vector3(2.5, DECK_Y, 0.6), "side": -1, "name": "Kanone" },
	{ "kind": Kind.CANNON, "pos": Vector3(2.5, DECK_Y, 4.4), "side": -1, "name": "Kanone" },
	{ "kind": Kind.CANNON, "pos": Vector3(-2.3, DECK_Y, -4.6), "side": 1, "name": "Kanone" },
	{ "kind": Kind.CANNON, "pos": Vector3(-2.5, DECK_Y, 0.6), "side": 1, "name": "Kanone" },
	{ "kind": Kind.CANNON, "pos": Vector3(-2.5, DECK_Y, 4.4), "side": 1, "name": "Kanone" },
]
const HELM := 0
const MAST := 1


## Mannschaften: Array von Arrays mit Spieler-IDs. Teams vom Framework werden übernommen. Sonst
## (das Framework gibt bei 2 und 3 Spielern keine Teams) segelt jeder allein; mehr Spieler ohne Teams
## (nur in Tests oder mit --mode solo) teilen sich drei bis vier Schiffe. Gleich auf allen Rechnern.
static func make_crews(players: Array, teams: Array) -> Array:
	var crews: Array = []
	if not teams.is_empty():
		for team: Array in teams:
			crews.append(team.duplicate())
		return crews
	var ids: Array = players.duplicate()
	ids.sort()
	if ids.size() <= 4:
		for id: int in ids:
			crews.append([id])
		return crews
	var count := 3 if ids.size() <= 9 else 4
	for i in count:
		crews.append([])
	for i in ids.size():
		crews[i % count].append(ids[i])
	return crews


static func arena_radius(ship_count: int) -> float:
	return ARENA_BASE + ARENA_PER_SHIP * ship_count


## Startplatz eines Schiffs: [Position, Gier]. Gleichmäßig verteilt, Bug zeigt an der Mittelinsel vorbei.
static func spawn(index: int, ship_count: int) -> Array:
	var angle := TAU * index / maxi(1, ship_count) + PI / 4.0
	var r := arena_radius(ship_count) * SPAWN_SHARE
	var pos := Vector3(sin(angle) * r, 0, cos(angle) * r)
	var yaw := atan2(pos.x, pos.z) + 0.3
	return [pos, wrapf(yaw, -PI, PI)]


## Welche Karte und welche Anordnung diese Saat ergibt (gleich auf allen Rechnern).
static func _map_rng(ship_count: int, saat: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = ISLAND_SEED + ship_count + saat * 8
	return rng


## Karte (Index in MAPS) zur Saat der Runde.
static func map_index(ship_count: int, saat: int) -> int:
	return _map_rng(ship_count, saat).randi() % MAPS.size()


## Inseln zur Saat der Runde: Array von [Mittelpunkt (Vector2 x/z), Radius]. Jede Insel gibt es so oft wie Schiffe, um die
## Mitte gedreht: Von jedem Startplatz aus sieht die Karte also genau gleich aus. Nur in der Mitte liegt (auf manchen Karten)
## eine einzelne, sie steht dann vorn in der Liste. Nie nah an einem Startplatz, und zwischen zwei Inseln und zum Rand
## bleibt immer eine Durchfahrt (ISLAND_GAP).
static func islands(ship_count: int, saat := 0) -> Array:
	var rng := _map_rng(ship_count, saat)
	var map: Dictionary = MAPS[rng.randi() % MAPS.size()]
	var turns := maxi(1, ship_count)
	var arena := arena_radius(ship_count)
	var spawns: Array[Vector2] = []
	for i in turns:
		var s: Vector3 = spawn(i, ship_count)[0]
		spawns.append(Vector2(s.x, s.z))
	var result: Array = []
	if float(map["center"]) > 0.0:
		result.append([Vector2.ZERO, float(map["center"])])
	var wanted := mini(int((map["count"] as Dictionary).get(ship_count, 2)), (MAX_ISLANDS - result.size()) / turns)
	var placed := 0
	for attempt in 600:
		if placed >= wanted:
			break
		var ring: Array = map["ring"] if placed == 0 and map.has("ring") else map["radius"]
		var radius := rng.randf_range(ring[0], ring[1])
		var nearest := float(map["center"]) + radius + ISLAND_GAP
		var r := rng.randf_range(nearest, arena - ISLAND_GAP - radius)
		if placed == 0 and map.has("ring"):
			r = rng.randf_range(LAGOON[0], LAGOON[1])
		var angle := rng.randf() * TAU
		var group: Array = []
		for k in turns:
			var a := angle + TAU * k / turns
			group.append([Vector2(sin(a), cos(a)) * r, radius])
		if _fits(group, result, spawns):
			result.append_array(group)
			placed += 1
	return result


static func _fits(group: Array, others: Array, spawns: Array[Vector2]) -> bool:
	for i in group.size():
		var c: Vector2 = group[i][0]
		var radius: float = group[i][1]
		for s in spawns:
			if c.distance_to(s) < radius + SPAWN_CLEAR:
				return false
		for other: Array in others + group.slice(0, i):
			if c.distance_to(other[0]) < radius + float(other[1]) + ISLAND_GAP:
				return false
	return true


## Leben eines Schiffs.
static func max_hp(crew_size: int, biggest_crew: int) -> float:
	return (HP_BASE + HP_PER_CREW * biggest_crew) * (1.0 + 0.2 * maxi(0, biggest_crew - crew_size))


static func forward(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


## Punkt aus Schiffskoordinaten in die Welt.
static func to_world(pos: Vector3, yaw: float, local: Vector3) -> Vector3:
	return pos + local.rotated(Vector3.UP, yaw)


static func to_local(pos: Vector3, yaw: float, world: Vector3) -> Vector3:
	return (world - pos).rotated(Vector3.UP, -yaw)


## Ein Schritt der Fahrphysik. ship: { "pos", "yaw", "speed", "sail", "rudder" }, throttle -1..1
## (Segel setzen/reffen). Das Ruder steht in ship["rudder"]. Kollisionen macht resolve().
static func step(ship: Dictionary, throttle: float, delta: float) -> void:
	var sail := clampf(float(ship["sail"]) + clampf(throttle, -1.0, 1.0) * SAIL_RATE * delta, -REVERSE_SHARE, 1.0)
	ship["sail"] = sail
	ship["speed"] = move_toward(float(ship["speed"]), sail * MAX_SPEED, ACCELERATION * delta)
	var speed: float = ship["speed"]
	# Langsam dreht ein Schiff schlechter, im Stand aber noch ein wenig
	var grip := clampf(0.3 + absf(speed) / MAX_SPEED, 0.0, 1.0)
	var turn := -clampf(float(ship["rudder"]), -1.0, 1.0) * TURN_RATE * grip * (1.0 if speed >= -0.05 else -1.0)
	ship["yaw"] = wrapf(float(ship["yaw"]) + turn * delta, -PI, PI)
	ship["pos"] = (ship["pos"] as Vector3) + forward(ship["yaw"]) * speed * delta


## Mittelpunkte der Kollisionskreise.
static func circles(pos: Vector3, yaw: float) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var f := forward(yaw)
	for offset in CIRCLE_OFFSETS:
		result.append(pos - f * offset)
	return result


## Schiffe aus Inseln, Rand und einander herausschieben. Liefert die Zusammenstöße zweier Schiffe als
## [a, b, Annäherung in m/s] (Indizes in ships).
static func resolve(ships: Array, arena: float, island_list: Array) -> Array:
	var bumps: Array = []
	for ship: Dictionary in ships:
		for c in circles(ship["pos"], ship["yaw"]):
			var flat := Vector2(c.x, c.z)
			var push := Vector2.ZERO
			for island: Array in island_list:
				var off: Vector2 = flat - island[0]
				var d := off.length()
				var reach: float = float(island[1]) + CIRCLE_RADIUS
				if d < reach:
					push += (off / maxf(d, 0.01)) * (reach - d)
			var r := flat.length()
			if r > arena - CIRCLE_RADIUS:
				push -= (flat / r) * (r - arena + CIRCLE_RADIUS)
			if push != Vector2.ZERO:
				ship["pos"] = (ship["pos"] as Vector3) + Vector3(push.x, 0, push.y)
				ship["speed"] = float(ship["speed"]) * 0.7
	for i in ships.size():
		for j in range(i + 1, ships.size()):
			var a: Dictionary = ships[i]
			var b: Dictionary = ships[j]
			# Nur das tiefste Kreispaar zählt, sonst schieben parallele Schiffe mehrfach
			var depth := 0.0
			var normal := Vector2.RIGHT
			for ca in circles(a["pos"], a["yaw"]):
				for cb in circles(b["pos"], b["yaw"]):
					var off := Vector2(ca.x - cb.x, ca.z - cb.z)
					var d := off.length()
					if CIRCLE_RADIUS * 2.0 - d > depth:
						depth = CIRCLE_RADIUS * 2.0 - d
						normal = off / d if d > 0.01 else Vector2.RIGHT
			if depth > 0.0:
				var va := forward(a["yaw"]) * float(a["speed"])
				var vb := forward(b["yaw"]) * float(b["speed"])
				var closing := maxf(0.0, -Vector2(va.x - vb.x, va.z - vb.z).dot(normal))
				var push := normal * depth * 0.5
				a["pos"] = (a["pos"] as Vector3) + Vector3(push.x, 0, push.y)
				b["pos"] = (b["pos"] as Vector3) - Vector3(push.x, 0, push.y)
				a["speed"] = float(a["speed"]) * 0.8
				b["speed"] = float(b["speed"]) * 0.8
				bumps.append([i, j, closing])
	return bumps


## Spalt zwischen zwei Rümpfen (m, negativ = sie überlappen) und Richtung von b nach a (Vector2 x/z),
## gemessen am nächsten Paar der Kollisionskreise: [Spalt, Richtung].
static func hull_gap(a_pos: Vector3, a_yaw: float, b_pos: Vector3, b_yaw: float) -> Array:
	var best := INF
	var normal := Vector2.RIGHT
	for ca in circles(a_pos, a_yaw):
		for cb in circles(b_pos, b_yaw):
			var off := Vector2(ca.x - cb.x, ca.z - cb.z)
			var d := off.length()
			if d < best:
				best = d
				normal = off / d if d > 0.01 else Vector2.RIGHT
	return [best - CIRCLE_RADIUS * 2.0, normal]


## Entern: Wohin landet, wer auf dem Schiff (from_pos, from_yaw) an Deckpunkt deck steht und auf
## das Schiff (to_pos, to_yaw) springt? Deckpunkt dort (lokal x/z), ein Stück hinter der Reling, oder
## Vector2.INF, wenn das fremde Deck weiter als reach entfernt ist.
static func board_spot(from_pos: Vector3, from_yaw: float, deck: Vector2, to_pos: Vector3, to_yaw: float,
		reach := BOARD_REACH) -> Vector2:
	return deck_spot_from(to_world(from_pos, from_yaw, Vector3(deck.x, DECK_Y, deck.y)), to_pos, to_yaw, reach)


## Schaden durch Rammen bei dieser Annäherung (m/s).
static func ram_damage(closing: float) -> float:
	return maxf(0.0, closing - RAM_SPEED) * RAM_DAMAGE


## Liegt dieser Punkt (Welt) im Rumpf des Schiffs?
static func hits_hull(pos: Vector3, yaw: float, point: Vector3) -> bool:
	if point.y < -0.8 or point.y > HIT_HEIGHT:
		return false
	var local := to_local(pos, yaw, point)
	var half_w := HALF_WIDTH + HIT_MARGIN
	# Vorn wird der Rumpf schmaler (Bug)
	if local.z < -HALF_LENGTH * 0.45:
		half_w *= clampf(1.0 - (-local.z - HALF_LENGTH * 0.45) / (HALF_LENGTH * 0.7), 0.2, 1.0)
	return absf(local.x) < half_w and absf(local.z) < HALF_LENGTH + HIT_MARGIN


## Trifft ein Punkt (Welt) eine Insel?
static func hits_island(point: Vector3, island_list: Array) -> bool:
	if point.y > ISLAND_HEIGHT + 1.0:
		return false
	var flat := Vector2(point.x, point.z)
	for island: Array in island_list:
		# Die Inseln sind Hügel: am Rand flacher
		var d := flat.distance_to(island[0])
		var r: float = island[1]
		if d < r and point.y < ISLAND_HEIGHT * (1.0 - d / r) + 1.0:
			return true
	return false


## Liegt eine Insel zwischen zwei Punkten (für Bots: freie Schusslinie)?
static func island_between(a: Vector3, b: Vector3, island_list: Array) -> bool:
	var p := Vector2(a.x, a.z)
	var q := Vector2(b.x, b.z)
	var seg := q - p
	for island: Array in island_list:
		var c: Vector2 = island[0]
		var t := clampf((c - p).dot(seg) / maxf(seg.length_squared(), 0.001), 0.0, 1.0)
		if (p + seg * t).distance_to(c) < float(island[1]) * 0.8:
			return true
	return false


# --- Deck ---------------------------------------------------------------------------------

## Halbe begehbare Breite des Decks an der Längsposition z.
static func deck_half_width(z: float) -> float:
	var full := HALF_WIDTH - DECK_EDGE
	if z >= DECK_TAPER_FROM:
		return full
	return lerpf(full, 0.9, clampf((DECK_TAPER_FROM - z) / (DECK_TAPER_FROM - DECK_FRONT), 0.0, 1.0))


## Punkt (lokal x/z) aufs begehbare Deck holen: innerhalb der Reling, nicht im Mast.
static func clamp_deck(p: Vector2) -> Vector2:
	if not p.is_finite():
		return deck_start(0)
	var z := clampf(p.y, DECK_FRONT, DECK_BACK)
	var hw := deck_half_width(z)
	var result := Vector2(clampf(p.x, -hw, hw), z)
	var off := result - Vector2(0, MAST_Z)
	if off.length() < MAST_RADIUS + 0.3:
		var dir := off / off.length() if off.length() > 0.01 else Vector2.RIGHT
		result = Vector2(0, MAST_Z) + dir * (MAST_RADIUS + 0.3)
	return result


## Startplätze der Figuren auf dem Deck (lokal x/z), je Mannschaftsmitglied ein anderer.
static func deck_start(index: int) -> Vector2:
	var spots: Array[Vector2] = [Vector2(0, 6.0), Vector2(1.4, 2.2), Vector2(-1.4, 2.2), Vector2(1.4, -3.4),
			Vector2(-1.4, -3.4), Vector2(0, 4.0), Vector2(1.6, 6.2), Vector2(-1.6, 6.2), Vector2(0, -6.0)]
	return spots[index % spots.size()]


## Nächste Station in Reichweite von Deckpunkt p (lokal x/z) oder -1. taken: belegte Stationen.
static func station_near(p: Vector2, taken: Array = []) -> int:
	var best := -1
	var best_d := USE_RANGE
	for i in STATIONS.size():
		if taken.has(i):
			continue
		var s: Vector3 = STATIONS[i]["pos"]
		var d := p.distance_to(Vector2(s.x, s.z))
		if d <= best_d:
			best_d = d
			best = i
	return best


static func station_kind(index: int) -> int:
	return int(STATIONS[index]["kind"]) if index >= 0 and index < STATIONS.size() else -1


static func station_side(index: int) -> int:
	return int(STATIONS[index]["side"]) if index >= 0 and index < STATIONS.size() else 0


static func station_spot(index: int) -> Vector2:
	var s: Vector3 = STATIONS[index]["pos"]
	return Vector2(s.x, s.z)


## Kanonen-Stationen einer Seite (-1 Steuerbord, +1 Backbord).
static func cannons_on(side: int) -> Array[int]:
	var result: Array[int] = []
	for i in STATIONS.size():
		if STATIONS[i]["kind"] == Kind.CANNON and int(STATIONS[i]["side"]) == side:
			result.append(i)
	return result


# --- Kanonen ------------------------------------------------------------------------------

## Breitseite einer relativen Gier: -1 Steuerbord (rechts), +1 Backbord (links).
static func side_of(rel_yaw: float) -> int:
	return 1 if wrapf(rel_yaw, -PI, PI) > 0.0 else -1


## Relative Gier in den Schwenkbereich einer Kanone der Seite side holen.
static func clamp_aim(rel_yaw: float, side: int) -> float:
	var broadside := side * PI / 2.0
	return broadside + clampf(wrapf(rel_yaw - broadside, -PI, PI), -ARC, ARC)


static func aim_allowed(rel_yaw: float, pitch: float, side: int) -> bool:
	if not is_finite(rel_yaw) or not is_finite(pitch) or side == 0:
		return false
	return absf(wrapf(rel_yaw - side * PI / 2.0, -PI, PI)) <= ARC + 0.01 \
			and pitch >= MIN_PITCH - 0.001 and pitch <= MAX_PITCH + 0.001


## Mündung (Welt) der Kanone an Station station.
static func muzzle(pos: Vector3, yaw: float, station: int) -> Vector3:
	var s: Vector3 = STATIONS[station]["pos"]
	var side: int = STATIONS[station]["side"]
	return to_world(pos, yaw, Vector3(-side * MUZZLE_SIDE, MUZZLE_Y, s.z))


## Anfangsgeschwindigkeit einer Kugel.
static func ball_velocity(yaw: float, rel_yaw: float, pitch: float) -> Vector3:
	var dir := forward(yaw + rel_yaw)
	return dir * cos(pitch) * BALL_SPEED + Vector3.UP * sin(pitch) * BALL_SPEED


## Kugel einen Schritt weiter (ohne Luftwiderstand, auf allen Rechnern gleich).
static func ball_step(ball: Dictionary, delta: float) -> void:
	var vel: Vector3 = ball["vel"]
	ball["last"] = ball["pos"]
	ball["pos"] = (ball["pos"] as Vector3) + vel * delta + Vector3.DOWN * GRAVITY * delta * delta * 0.5
	ball["vel"] = vel + Vector3.DOWN * GRAVITY * delta


## Wo landet eine Kugel (Wasserhöhe 0)? Für die Zielanzeige.
static func landing(start: Vector3, vel: Vector3) -> Vector3:
	var a := -GRAVITY / 2.0
	var b := vel.y
	var c := start.y
	var t := (-b - sqrt(maxf(0.0, b * b - 4.0 * a * c))) / (2.0 * a)
	return Vector3(start.x + vel.x * t, 0, start.z + vel.z * t)


## Flugzeit bis zur Wasserlinie.
static func flight_time(start_y: float, pitch: float) -> float:
	var vy := sin(pitch) * BALL_SPEED
	return (vy + sqrt(vy * vy + 2.0 * GRAVITY * start_y)) / GRAVITY


## Flacher Abschusswinkel für diese Entfernung (Ziel auf 1,5 m Höhe). NAN, wenn zu weit.
static func pitch_for(distance: float) -> float:
	var low := MIN_PITCH
	if _height_at(low, distance) >= 1.5:
		return low
	for i in range(1, 41):
		var high := lerpf(MIN_PITCH, MAX_PITCH, i / 40.0)
		if _height_at(high, distance) >= 1.5:
			for k in 16:
				var mid := (low + high) / 2.0
				if _height_at(mid, distance) >= 1.5:
					high = mid
				else:
					low = mid
			return (low + high) / 2.0
		low = high
	return NAN


static func _height_at(pitch: float, distance: float) -> float:
	var t := distance / (cos(pitch) * BALL_SPEED)
	return MUZZLE_Y + sin(pitch) * BALL_SPEED * t - GRAVITY * t * t / 2.0


## Reichweite bei höchstem Winkel.
static func max_range() -> float:
	return cos(MAX_PITCH) * BALL_SPEED * flight_time(MUZZLE_Y, MAX_PITCH)


# --- Inseln, Reling, Treffer auf Figuren -------------------------------------------------

## Bodenhöhe einer Insel (Radius radius) im Abstand d von ihrer Mitte, wie schiff_look.gd sie baut:
## Sandstrand (flach, außen abfallend), Wiese, Kuppe.
static func island_ground(d: float, radius: float) -> float:
	var h := ISLAND_HEIGHT
	if d >= radius * 0.92:
		return 0.7 - (d - radius * 0.92) / (radius * 0.08 + 1.2) * 2.2
	if d >= radius * 0.88:
		return 0.7
	if d >= radius * 0.45:
		return 0.7 + h * 0.6 * (radius * 0.88 - d) / (radius * 0.43)
	if d >= radius * 0.12:
		return 0.7 + h * 0.6 + h * 0.4 * (radius * 0.45 - d) / (radius * 0.33)
	return 0.7 + h


## Punkt (Welt x/z) auf den begehbaren Teil der Insel holen (nicht ins Wasser, nicht in den Leuchtturm).
static func clamp_island(p: Vector2, island: Array) -> Vector2:
	var c: Vector2 = island[0]
	var r: float = island[1]
	if not p.is_finite():
		return c + Vector2(0, r * 0.7)
	var off := p - c
	var d := off.length()
	var dir := off / d if d > 0.01 else Vector2.DOWN
	var inner := LIGHTHOUSE_CLEAR if r >= CENTER_ISLAND else 0.0
	return c + dir * clampf(d, inner, r * ISLAND_WALK)


## Welt-Höhe der Füße auf der Insel.
static func island_height(p: Vector2, island: Array) -> float:
	return island_ground(p.distance_to(island[0]), island[1])


## Steht man an Deckpunkt p (lokal) direkt an der Reling (oder am Bug/Heck)?
static func at_rail(p: Vector2) -> bool:
	var z := clampf(p.y, DECK_FRONT, DECK_BACK)
	return absf(p.x) >= deck_half_width(z) - RAIL_ZONE or p.y <= DECK_FRONT + RAIL_ZONE or p.y >= DECK_BACK - RAIL_ZONE


## Von der Reling auf eine Insel: Landepunkt (Welt x/z) auf der Insel, oder Vector2.INF, wenn keine
## Insel nah genug ist. Liefert [Insel-Index, Landepunkt].
static func island_spot(world: Vector3, island_list: Array, reach := ISLAND_REACH) -> Array:
	var flat := Vector2(world.x, world.z)
	for k in island_list.size():
		var island: Array = island_list[k]
		var c: Vector2 = island[0]
		var r: float = island[1]
		var d := flat.distance_to(c)
		if d - r > reach:
			continue
		# Ein Stück hinter dem Strand landen
		var dir := (flat - c) / maxf(d, 0.01)
		return [k, clamp_island(c + dir * minf(d, r * ISLAND_WALK - 1.2), island)]
	return [-1, Vector2.INF]


## Von einem Weltpunkt (z. B. Strand) auf das Deck eines Schiffs: Deckpunkt dort oder Vector2.INF.
static func deck_spot_from(world: Vector3, to_pos: Vector3, to_yaw: float, reach := BOARD_REACH) -> Vector2:
	var local := to_local(to_pos, to_yaw, world)
	var p := Vector2(local.x, local.z)
	var edge := clamp_deck(p)
	if p.distance_to(edge) > reach:
		return Vector2.INF
	var inward := Vector2(0, edge.y) - edge
	if inward.length() > 1.0:
		edge += inward.normalized() * 0.8
	return clamp_deck(edge)


## Fliegt eine Kugel auf dem Stück from → to direkt durch eine Figur, deren Körpermitte bei body liegt?
static func ball_hits_body(from: Vector3, to: Vector3, body: Vector3) -> bool:
	return Geometry3D.get_closest_point_to_segment(body, from, to).distance_to(body) <= BALL_HIT_RADIUS


# --- Wertung ------------------------------------------------------------------------------

## Wert einer Mannschaft für die Rangliste (höher = besser): Wer noch Leute hat, liegt vor allen
## Ausgeschiedenen, untereinander nach dem Anteil Lebender (ganze Prozent), dann nach dem heilsten
## eigenen Rumpf (Prozent, auf eine Stelle; 0 ohne Schiff). Ausgeschiedene nach der Reihenfolge
## (zuletzt ausgeschieden = besser). out_order: -1 noch dabei, sonst 0, 1, 2 …
static func rank_value(alive_share: float, hull_share: float, out_order: int) -> float:
	if out_order >= 0:
		return float(out_order + 1)
	return 1000.0 + roundf(clampf(alive_share, 0.0, 1.0) * 100.0) * 1000.0 \
			+ roundf(clampf(hull_share, 0.0, 1.0) * 1000.0) / 10.0
