extends RefCounted
## U-Boot im Dunkeln: Regeln und Rechnungen ohne Szene (auf allen Rechnern gleich, gut testbar).
## Becken und Felsen, Startplätze, Fahrphysik, Sonar (wen und was ein Ping aufdeckt), Torpedos,
## Treffer und Wertung. Alles liegt flach auf Tauchtiefe y = 0.
##
## Richtungen wie in Godot: Gier (yaw) 0 = Bug zeigt nach -Z, positive Gier dreht nach links.

# Becken: wächst mit der Spielerzahl, die Fläche je Spieler bleibt etwa gleich (rund 1200 m²).
# Zu zweit (29 m) liegen sich die Startplätze näher gegenüber als die Ping-Reichweite, man findet
# sich also schnell; mit 12 Spielern (74 m) ist Platz zum Ausweichen.
const ARENA_BASE := 20.0
const ARENA_PER_PLAYER := 4.5
## Startplätze liegen auf diesem Anteil des Beckenradius
const SPAWN_SHARE := 0.72
## Felsen: so viele plus einer je ROCK_AREA m² Beckenfläche (gleich dicht in jeder Größe),
## Radius zufällig dazwischen
const ROCK_BASE := 4
const ROCK_AREA := 900.0
const ROCK_MIN := 1.6
const ROCK_MAX := 3.4
## So viel Platz lassen Felsen um Startplätze und untereinander
const ROCK_SPAWN_GAP := 6.0
const ROCK_GAP := 2.5
## Fester Kern eines Felsens für Boote und Torpedos, als Anteil seines Radius. Der sichtbare Fels ist in
## Tauchtiefe im Mittel nur rund 0,78 r breit, an der schmalsten Stelle gut 0,6 r (Brocken verjüngen sich
## nach oben, siehe Look.build_world); der Kern liegt ganz darin, damit niemand an unsichtbaren Rändern
## hängen bleibt (geprüft in tools/uboot_sonar_test.gd).
const ROCK_SOLID_SHARE := 0.6

# U-Boot (Kollision und Treffer: Kapsel entlang der Längsachse)
const HALF_LENGTH := 1.5
const HULL_RADIUS := 0.95
const MAX_SPEED := 7.0
const REVERSE_SHARE := 0.45
const ACCELERATION := 5.0
const TURN_RATE := 1.7
const MAX_HP := 2

# Torpedo
const TORPEDO_SPEED := 16.0
const TORPEDO_LIFE := 3.5
const TORPEDO_RADIUS := 0.3
const TORPEDO_COOLDOWN := 2.2
## Abschuss vor dem Bug
const TORPEDO_OFFSET := 3.0

# Sonar
## Die Welle läuft so schnell (m/s) und so weit (m).
const PING_SPEED := 30.0
const PING_RANGE := 46.0
const PING_COOLDOWN := 4.5
## So lange bleibt ein Echo (Fels, fremdes Boot) zu sehen.
const ECHO_TIME := 2.6
## So lange sehen alle anderen, wo jemand gepingt hat.
const SOURCE_TIME := 2.0
## So lange verrät ein Torpedo-Abschuss das Boot.
const LAUNCH_TIME := 0.8
## Ganz nah sieht man ein Boot auch ohne Sonar (im eigenen Scheinwerfer).
const NEAR_SIGHT := 9.0

# Versenkt
const RESPAWN_TIME := 3.0
const SHIELD_TIME := 2.0


## Beckenradius für so viele Spieler. Hängt nur an der Spielerzahl, die alle Rechner gleich kennen.
static func arena_radius(player_count: int) -> float:
	return ARENA_BASE + ARENA_PER_PLAYER * maxi(2, player_count)


## So viele Felsen will make_rocks in einem Becken dieser Größe setzen.
static func rock_count(arena: float) -> int:
	return ROCK_BASE + roundi(PI * arena * arena / ROCK_AREA)


static func forward(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


static func flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


## Startplätze: [Position, Gier] gleichmäßig auf einem Ring, Bug zeigt zur Mitte.
static func spawn_points(count: int, arena: float) -> Array:
	var list: Array = []
	for i in count:
		var angle := TAU * i / maxi(1, count) + 0.3
		var pos := Vector3(sin(angle), 0, cos(angle)) * arena * SPAWN_SHARE
		list.append([pos, wrapf(atan2(pos.x, pos.z), -PI, PI)])
	return list


## Felsen: Array von [Mitte (Vector3), Radius]. Gleich für dieselbe Saat; nie auf einem Start- oder
## Wiederauftauch-Platz (respawn_point).
static func make_rocks(seed_value: int, player_count: int, arena: float) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var spawns := spawn_points(player_count, arena) + spawn_points(maxi(player_count, 6), arena)
	var rocks: Array = []
	var wanted := rock_count(arena)
	var tries := 0
	while rocks.size() < wanted and tries < 2000:
		tries += 1
		var r := rng.randf_range(ROCK_MIN, ROCK_MAX)
		var angle := rng.randf() * TAU
		var dist := sqrt(rng.randf()) * (arena - r - 4.0)
		var pos := Vector3(sin(angle) * dist, 0, cos(angle) * dist)
		var free := true
		for spawn: Array in spawns:
			if pos.distance_to(spawn[0]) < r + ROCK_SPAWN_GAP:
				free = false
				break
		for rock: Array in rocks:
			if free and pos.distance_to(rock[0]) < r + float(rock[1]) + ROCK_GAP:
				free = false
		if free:
			rocks.append([pos, r])
	return rocks


## Ein Schritt der Fahrphysik. sub: { "pos", "yaw", "speed" }, throttle -1..1, rudder -1 (links) .. 1.
static func step(sub: Dictionary, throttle: float, rudder: float, delta: float) -> void:
	throttle = clampf(throttle, -1.0, 1.0)
	var target := throttle * MAX_SPEED * (REVERSE_SHARE if throttle < 0.0 else 1.0)
	sub["speed"] = move_toward(float(sub["speed"]), target, ACCELERATION * delta)
	# Im Stand dreht es sich langsamer, aber es dreht
	var grip := clampf(0.45 + absf(float(sub["speed"])) / MAX_SPEED, 0.0, 1.0)
	sub["yaw"] = wrapf(float(sub["yaw"]) - clampf(rudder, -1.0, 1.0) * TURN_RATE * grip * delta, -PI, PI)
	sub["pos"] = (sub["pos"] as Vector3) + forward(sub["yaw"]) * float(sub["speed"]) * delta


## Fester Radius eines Felsens (Kollision mit Booten und Torpedos), skaliert mit seiner Größe.
static func rock_radius(rock: Array) -> float:
	return float(rock[1]) * ROCK_SOLID_SHARE


## Boote aus Felsen, Beckenrand und einander herausschieben. Gegen Felsen zählt der ganze Rumpf
## (Kapsel), geschoben wird nur quer zur Wand: Streift man einen Fels, gleitet man an ihm entlang.
static func resolve(subs: Array, rocks: Array, arena: float) -> void:
	for sub: Dictionary in subs:
		var pos: Vector3 = sub["pos"]
		for rock: Array in rocks:
			var center := flat(rock[0])
			var axis := closest_on_axis(pos, float(sub["yaw"]), rock[0])
			var off := axis - center
			var reach := rock_radius(rock) + HULL_RADIUS
			if off.length() < reach:
				var normal := off.normalized() if off.length() > 0.01 else flat(pos) - center
				if normal.length() < 0.01:
					normal = Vector2.RIGHT
				normal = normal.normalized()
				var push := normal * (reach - off.length())
				pos += Vector3(push.x, 0.0, push.y)
				_brake(sub, normal)
		var limit := arena - HULL_RADIUS - 0.6
		if flat(pos).length() > limit:
			pos = pos.normalized() * limit
			_brake(sub, -flat(pos).normalized())
		pos.y = 0.0
		sub["pos"] = pos
	for i in subs.size():
		for j in range(i + 1, subs.size()):
			var a: Dictionary = subs[i]
			var b: Dictionary = subs[j]
			var off: Vector3 = (a["pos"] as Vector3) - (b["pos"] as Vector3)
			var depth := HULL_RADIUS * 2.4 - off.length()
			if depth > 0.0:
				var push := (off.normalized() if off.length() > 0.01 else Vector3.RIGHT) * depth * 0.5
				a["pos"] = (a["pos"] as Vector3) + push
				b["pos"] = (b["pos"] as Vector3) - push


## Bremsen an einer Wand (normal zeigt von ihr weg): Nur der Anteil der Fahrt in die Wand hinein
## geht verloren. Frontal steht man, streifend fährt man fast ungebremst weiter.
static func _brake(sub: Dictionary, normal: Vector2) -> void:
	var speed := float(sub["speed"])
	var heading := Vector2(-sin(float(sub["yaw"])), -cos(float(sub["yaw"]))) * signf(speed)
	var into := maxf(0.0, -heading.dot(normal))
	sub["speed"] = signf(speed) * minf(absf(speed), MAX_SPEED * (1.0 - into))


## Nächster Punkt (flach) der Längsachse des Boots zu point.
static func closest_on_axis(pos: Vector3, yaw: float, point: Vector3) -> Vector2:
	var f := forward(yaw) * HALF_LENGTH
	var a := flat(pos + f)
	var b := flat(pos - f)
	var ab := b - a
	var t := clampf((flat(point) - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return a + ab * t


## Abstand eines Punkts zur Längsachse des Boots.
static func hull_distance(pos: Vector3, yaw: float, point: Vector3) -> float:
	return flat(point).distance_to(closest_on_axis(pos, yaw, point))


## Trifft ein Torpedo an dieser Stelle das Boot?
static func hits_sub(pos: Vector3, yaw: float, point: Vector3) -> bool:
	return hull_distance(pos, yaw, point) < HULL_RADIUS + TORPEDO_RADIUS


static func hits_rock(point: Vector3, rocks: Array) -> bool:
	for rock: Array in rocks:
		if flat(point).distance_to(flat(rock[0])) < rock_radius(rock) + TORPEDO_RADIUS:
			return true
	return false


static func torpedo_start(pos: Vector3, yaw: float) -> Vector3:
	return pos + forward(yaw) * TORPEDO_OFFSET


## Torpedo: { "pos", "yaw", "age" } einen Schritt geradeaus.
static func torpedo_step(torpedo: Dictionary, delta: float) -> void:
	torpedo["pos"] = (torpedo["pos"] as Vector3) + forward(torpedo["yaw"]) * TORPEDO_SPEED * delta
	torpedo["age"] = float(torpedo["age"]) + delta


static func torpedo_range() -> float:
	return TORPEDO_SPEED * TORPEDO_LIFE


## Verdeckt ein Fels die Strecke von a nach b? (Sonar-Schatten)
static func blocked(a: Vector3, b: Vector3, rocks: Array) -> bool:
	var p := flat(a)
	var q := flat(b)
	var d := q - p
	for rock: Array in rocks:
		var c := flat(rock[0])
		var r := float(rock[1])
		# Liegt ein Endpunkt im Fels selbst (z. B. der Fels als Ziel), zählt er nicht als Schatten
		if c.distance_to(q) <= r + 0.05 or c.distance_to(p) <= r:
			continue
		var t := clampf((c - p).dot(d) / maxf(d.length_squared(), 0.0001), 0.0, 1.0)
		if (p + d * t).distance_to(c) < r * 0.9:
			return true
	return false


## Wann (Sekunden nach dem Ping) erreicht die Welle diesen Punkt? INF = nie (zu weit).
static func echo_time(origin: Vector3, target: Vector3) -> float:
	var dist := flat(origin).distance_to(flat(target))
	return dist / PING_SPEED if dist <= PING_RANGE else INF


## Deckt ein Ping von origin nach age Sekunden ein Boot an target auf?
## Nur innerhalb der Reichweite, erst wenn die Welle dort ist, und nicht hinter einem Fels.
static func ping_reveals(origin: Vector3, target: Vector3, age: float, rocks: Array) -> bool:
	return age >= echo_time(origin, target) and not blocked(origin, target, rocks)


## Ein Fels zeigt sich, sobald die Welle seinen Rand erreicht.
static func ping_reveals_rock(origin: Vector3, rock: Array, age: float) -> bool:
	var edge := maxf(0.0, flat(origin).distance_to(flat(rock[0])) - float(rock[1]))
	return edge <= PING_RANGE and age * PING_SPEED >= edge


## Wertung: Versenkte zählen, bei Gleichstand ist besser, wer seltener versenkt wurde.
static func score(kills: int, deaths: int) -> float:
	return kills * 1000.0 - deaths


## Wo taucht ein versenktes Boot wieder auf? Der Startplatz, der am weitesten von allen anderen liegt.
static func respawn_point(count: int, arena: float, others: Array) -> Array:
	var best: Array = []
	var best_gap := -1.0
	for spawn: Array in spawn_points(maxi(count, 6), arena):
		var gap := INF
		for other: Vector3 in others:
			gap = minf(gap, (spawn[0] as Vector3).distance_to(other))
		if gap > best_gap:
			best_gap = gap
			best = spawn
	return best


## Hilfe für Bots: Winkel (rad), um den sich ein Boot drehen muss, um auf target zu zeigen.
## Positiv = nach links.
static func turn_to(pos: Vector3, yaw: float, target: Vector3) -> float:
	var to := target - pos
	var want := atan2(-to.x, -to.z)
	return wrapf(want - yaw, -PI, PI)
