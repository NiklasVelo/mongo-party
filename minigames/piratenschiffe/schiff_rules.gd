extends RefCounted
## Piratenschiffe: Regeln und Rechnungen ohne Szene (auf allen Rechnern gleich, gut testbar).
## Mannschaften, Startplätze, Fahrphysik der Schiffe, Flugbahn der Kanonenkugeln, Rumpftreffer.
##
## Richtungen wie in Godot: Gier (yaw) 0 = Bug zeigt nach -Z, positive Gier dreht nach links.
## Relative Gier einer Kanone: -PI/2 = Steuerbord (rechts, lokal +X), +PI/2 = Backbord (links).

# Seegebiet
const ISLAND_RADIUS := 9.0
## Schatzbucht: Wer allein in diesem Ring um die Insel liegt, holt Gold.
const ZONE_RADIUS := 24.0
## Rand des Seegebiets (Felsen) je nach Schiffszahl
const ARENA_BASE := 58.0
const ARENA_PER_SHIP := 5.0
## Startplätze liegen auf diesem Anteil des Randradius
const SPAWN_SHARE := 0.74

# Schiff
const HALF_LENGTH := 4.8
const HALF_WIDTH := 1.8
## Kollision: zwei Kreise auf der Längsachse
const CIRCLE_OFFSET := 2.4
const CIRCLE_RADIUS := 2.0
const MAX_SPEED := 6.5
const REVERSE_SHARE := 0.25
const ACCELERATION := 1.6
## Wie schnell das Segel (0..1) gesetzt bzw. gerefft wird, pro Sekunde
const SAIL_RATE := 0.7
const TURN_RATE := 0.62
const DECK_Y := 1.0
## Höhe der Kanonenmündung über dem Wasser und Abstand von der Mittellinie
const MUZZLE_Y := 1.55
const MUZZLE_SIDE := 2.05
const MAX_HP := 100.0

# Kanonen
const BALL_SPEED := 30.0
const GRAVITY := 9.8
const MIN_PITCH := 0.02
const MAX_PITCH := 0.48
## So weit (rad) darf eine Kanone von der Breitseite abweichen
const ARC := 0.7
const BALL_DAMAGE := 14.0
## Rumpfprüfung: so viel Spielraum um den Rumpf, bis zu dieser Höhe
const HIT_MARGIN := 0.35
const HIT_HEIGHT := 3.4

## Plätze auf dem Deck (lokal): Steuerrad hinten mittig, Kanoniere je eine eigene Längsposition,
## Enterer mittig. So stehen nie zwei Figuren auf einem Fleck.
const HELM_SPOT := Vector3(0, DECK_Y, 3.5)
const GUNNER_Z: Array[float] = [-2.6, -1.4, -0.2, 1.0, 2.2]
const GUNNER_X := 1.2
const BOARDER_Z: Array[float] = [-3.8, -2.8, -1.8, -0.8, 0.2, 1.2]


## Mannschaften: Array von Arrays mit Spieler-IDs, das erste Mitglied steuert.
## Teams vom Framework werden übernommen. Sonst (ungerade Zahl oder zu wenige) gilt: bis 3 Spieler
## je ein eigenes Schiff, 5 und 7 Spieler zwei Schiffe, 11 drei. Gleich auf allen Rechnern.
static func make_crews(players: Array, teams: Array) -> Array:
	var crews: Array = []
	if not teams.is_empty():
		for team: Array in teams:
			crews.append(team.duplicate())
		return crews
	var ids: Array = players.duplicate()
	ids.sort()
	if ids.size() <= 3:
		for id: int in ids:
			crews.append([id])
		return crews
	var count := 3 if ids.size() >= 10 else 2
	for i in count:
		crews.append([])
	for i in ids.size():
		crews[i % count].append(ids[i])
	return crews


static func arena_radius(ship_count: int) -> float:
	return ARENA_BASE + ARENA_PER_SHIP * ship_count


## Startplatz eines Schiffs: [Position, Gier]. Gleichmäßig verteilt, Bug zeigt an der Insel vorbei.
static func spawn(index: int, ship_count: int) -> Array:
	var angle := TAU * index / maxi(1, ship_count) + PI / 4.0
	var r := arena_radius(ship_count) * SPAWN_SHARE
	var pos := Vector3(sin(angle) * r, 0, cos(angle) * r)
	# Zur Mitte zeigen, dann 20° abdrehen, damit niemand frontal auf die Insel hält
	var yaw := atan2(pos.x, pos.z) + 0.35
	return [pos, wrapf(yaw, -PI, PI)]


## Schiffs-HP: Kleinere Mannschaften bekommen für jeden fehlenden Mann 20 % mehr.
static func max_hp(crew_size: int, biggest_crew: int) -> float:
	return MAX_HP * (1.0 + 0.2 * maxi(0, biggest_crew - crew_size))


static func forward(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


## Punkt aus Schiffskoordinaten in die Welt.
static func to_world(pos: Vector3, yaw: float, local: Vector3) -> Vector3:
	return pos + local.rotated(Vector3.UP, yaw)


static func to_local(pos: Vector3, yaw: float, world: Vector3) -> Vector3:
	return (world - pos).rotated(Vector3.UP, -yaw)


## Ein Schritt der Fahrphysik. ship: { "pos", "yaw", "speed", "sail" }, throttle -1..1 (Segel),
## rudder -1 (links) .. 1 (rechts). Kollisionen macht resolve().
static func step(ship: Dictionary, throttle: float, rudder: float, delta: float) -> void:
	var sail := clampf(float(ship["sail"]) + clampf(throttle, -1.0, 1.0) * SAIL_RATE * delta, -REVERSE_SHARE, 1.0)
	ship["sail"] = sail
	var target := sail * MAX_SPEED
	ship["speed"] = move_toward(float(ship["speed"]), target, ACCELERATION * delta)
	var speed: float = ship["speed"]
	# Langsam dreht ein Schiff schlechter, im Stand aber noch ein wenig
	var grip := clampf(0.35 + absf(speed) / MAX_SPEED, 0.0, 1.0)
	var turn := -clampf(rudder, -1.0, 1.0) * TURN_RATE * grip * (1.0 if speed >= -0.05 else -1.0)
	ship["yaw"] = wrapf(float(ship["yaw"]) + turn * delta, -PI, PI)
	ship["pos"] = (ship["pos"] as Vector3) + forward(ship["yaw"]) * speed * delta


## Mittelpunkte der beiden Kollisionskreise.
static func circles(pos: Vector3, yaw: float) -> Array[Vector3]:
	var f := forward(yaw) * CIRCLE_OFFSET
	return [pos + f, pos - f]


## Schiffe aus Insel, Rand und einander herausschieben. Liefert die Paare [a, b], die sich berührt haben.
static func resolve(ships: Array, arena: float) -> Array:
	var bumps: Array = []
	for ship: Dictionary in ships:
		for c in circles(ship["pos"], ship["yaw"]):
			var flat := Vector2(c.x, c.z)
			var d := flat.length()
			var push := Vector2.ZERO
			if d < ISLAND_RADIUS + CIRCLE_RADIUS:
				push = (flat / maxf(d, 0.01)) * (ISLAND_RADIUS + CIRCLE_RADIUS - d)
			elif d > arena - CIRCLE_RADIUS:
				push = -(flat / d) * (d - arena + CIRCLE_RADIUS)
			if push != Vector2.ZERO:
				ship["pos"] = (ship["pos"] as Vector3) + Vector3(push.x, 0, push.y)
				ship["speed"] = float(ship["speed"]) * 0.6
	for i in ships.size():
		for j in range(i + 1, ships.size()):
			var a: Dictionary = ships[i]
			var b: Dictionary = ships[j]
			# Nur das tiefste Kreispaar zählt, sonst schieben parallele Schiffe doppelt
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
				var push := normal * depth * 0.5
				a["pos"] = (a["pos"] as Vector3) + Vector3(push.x, 0, push.y)
				b["pos"] = (b["pos"] as Vector3) - Vector3(push.x, 0, push.y)
				a["speed"] = float(a["speed"]) * 0.8
				b["speed"] = float(b["speed"]) * 0.8
				bumps.append([i, j])
	return bumps


## Liegt dieser Punkt (Welt) im Rumpf des Schiffs?
static func hits_hull(pos: Vector3, yaw: float, point: Vector3) -> bool:
	if point.y < -0.6 or point.y > HIT_HEIGHT:
		return false
	var local := to_local(pos, yaw, point)
	# Rumpf als Raute mit abgeschrägtem Bug: vorn schmaler
	var half_w := HALF_WIDTH + HIT_MARGIN
	if local.z < -HALF_LENGTH * 0.4:
		half_w *= clampf(1.0 - (-local.z - HALF_LENGTH * 0.4) / (HALF_LENGTH * 0.75), 0.25, 1.0)
	return absf(local.x) < half_w and absf(local.z) < HALF_LENGTH + HIT_MARGIN


## Breitseite einer relativen Gier: -1 Steuerbord (rechts), +1 Backbord (links).
static func side_of(rel_yaw: float) -> int:
	return 1 if wrapf(rel_yaw, -PI, PI) > 0.0 else -1


## Relative Gier in den Schwenkbereich der passenden Breitseite holen.
static func clamp_aim(rel_yaw: float) -> float:
	var side := side_of(rel_yaw)
	var broadside := side * PI / 2.0
	return broadside + clampf(wrapf(rel_yaw - broadside, -PI, PI), -ARC, ARC)


static func aim_allowed(rel_yaw: float, pitch: float) -> bool:
	if not is_finite(rel_yaw) or not is_finite(pitch):
		return false
	var side := side_of(rel_yaw)
	return absf(wrapf(rel_yaw - side * PI / 2.0, -PI, PI)) <= ARC + 0.01 \
			and pitch >= MIN_PITCH - 0.001 and pitch <= MAX_PITCH + 0.001


## Mündung (Welt) eines Kanoniers am Längsplatz z (Schiffskoordinaten) für diese Zielrichtung.
static func muzzle(pos: Vector3, yaw: float, rel_yaw: float, z: float) -> Vector3:
	var side := side_of(rel_yaw)
	return to_world(pos, yaw, Vector3(-side * MUZZLE_SIDE, MUZZLE_Y, z))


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
	# y(t) = y0 + vy t - g/2 t² = 0
	var a := -GRAVITY / 2.0
	var b := vel.y
	var c := start.y
	var t := (-b - sqrt(maxf(0.0, b * b - 4.0 * a * c))) / (2.0 * a)
	return Vector3(start.x + vel.x * t, 0, start.z + vel.z * t)


## Flugzeit bis zur Wasserlinie.
static func flight_time(start_y: float, pitch: float) -> float:
	var vy := sin(pitch) * BALL_SPEED
	return (vy + sqrt(vy * vy + 2.0 * GRAVITY * start_y)) / GRAVITY


## Flacher Abschusswinkel für diese Entfernung (Höhe der Mündung eingerechnet, Ziel auf 1 m Höhe).
## NAN, wenn zu weit.
static func pitch_for(distance: float) -> float:
	# Höhe über dem Ziel wächst im flachen Bereich mit dem Winkel: abtasten, dann halbieren
	var low := MIN_PITCH
	if _height_at(low, distance) >= 1.0:
		return low
	for i in range(1, 41):
		var high := lerpf(MIN_PITCH, MAX_PITCH, i / 40.0)
		if _height_at(high, distance) >= 1.0:
			for k in 16:
				var mid := (low + high) / 2.0
				if _height_at(mid, distance) >= 1.0:
					high = mid
				else:
					low = mid
			return (low + high) / 2.0
		low = high
	return NAN


static func _height_at(pitch: float, distance: float) -> float:
	var t := distance / (cos(pitch) * BALL_SPEED)
	return MUZZLE_Y + sin(pitch) * BALL_SPEED * t - GRAVITY * t * t / 2.0


## Reichweite bei höchstem Winkel (für Bots: lohnt sich ein Schuss?)
static func max_range() -> float:
	var vx := cos(MAX_PITCH) * BALL_SPEED
	return vx * flight_time(MUZZLE_Y, MAX_PITCH)


## Abstand zweier Schiffe zum Entern: kleinster Abstand der Kollisionskreise.
static func ship_gap(a_pos: Vector3, a_yaw: float, b_pos: Vector3, b_yaw: float) -> float:
	var best := INF
	for ca in circles(a_pos, a_yaw):
		for cb in circles(b_pos, b_yaw):
			best = minf(best, Vector2(ca.x - cb.x, ca.z - cb.z).length())
	return best - CIRCLE_RADIUS * 2.0


## Platz eines Kanoniers (Index unter den Kanonieren) für eine Breitseite.
static func gunner_spot(index: int, side: int) -> Vector3:
	return Vector3(-side * GUNNER_X, DECK_Y, GUNNER_Z[index % GUNNER_Z.size()])


static func boarder_spot(index: int) -> Vector3:
	return Vector3(0, DECK_Y, BOARDER_Z[index % BOARDER_Z.size()])
