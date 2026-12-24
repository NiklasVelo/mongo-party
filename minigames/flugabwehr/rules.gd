extends RefCounted
## Flugzeuge abschießen: Regeln ohne Szene. Aufstellung, Flugplan, Flugbahnen, Ballistik und
## Treffer hängen nur von Saat und Spielzeit ab: Server und Clients rechnen dasselbe, über das
## Netz gehen nur Richtungen, Schüsse und Abschüsse.
##
## Koordinaten: Alle Teams stehen als Gruppen auf einem Gelände um den Ursprung, zwischen Reichstag und
## Brandenburger Tor (berlin.gd). Norden ist -Z. Die Flugzeuge kreuzen das Gelände meist entlang X, y = Höhe.
## Jeder Spieler hat eine Flak; die Scheinwerfer ringsum richten sich von selbst (LIGHTS, light_target).

enum Kind { BOMBER, FIGHTER }

const ROUND_TIME := 150.0
## Vorbereitung: Alle laufen zu ihren Geräten, dann kommen die ersten Flugzeuge
const PREP_TIME := 20.0
## So nah (m) muss man an einem freien Gerät des eigenen Teams stehen, um sich mit E daran zu setzen
const SIT_RANGE := 3.4
## Halbe Größe des begehbaren Geländes (x, z)
const GROUND := Vector2(46.0, 62.0)
## Mitten der Team-Gruppen, je nach Zahl der Teams
const CENTERS := {
	1: [Vector3(0, 0, 0)],
	2: [Vector3(-24, 0, 6), Vector3(24, 0, 6)],
	3: [Vector3(-24, 0, 24), Vector3(24, 0, 24), Vector3(0, 0, -26)],
	4: [Vector3(-24, 0, 26), Vector3(24, 0, 26), Vector3(-24, 0, -26), Vector3(24, 0, -26)],
}
## Geschütze einer Gruppe stehen im Kreis, mindestens so weit auseinander
const GUN_SPACING := 11.0
## So weit streuen die Bahnen um die Mitte
const SPREAD := 170.0

# --- 2-cm-Flak 38 ---
## Kadenz 450 Schuss/min (die echte Flak 38 schoss 420–480)
const FIRE_INTERVAL := 60.0 / 450.0
const MAGAZINE := 25
const RELOAD_TIME := 3.0
## Mündungsgeschwindigkeit (echt rund 900 m/s; langsamer, damit Vorhalt zählt)
const SHELL_SPEED := 560.0
## Danach zerlegt sich die Granate selbst (Leuchtspur brennt aus)
const SHELL_LIFE := 2.6
const GRAVITY := 9.81
## Höhe der Schildzapfen (Drehpunkt des Rohrs) über dem Boden (Modell 1,25 m, vergrößert, siehe
## Flak38.SCALE)
const GUN_PIVOT_HEIGHT := 1.25 * 1.35
## Abstand Drehpunkt -> Mündung
const MUZZLE := 1.75 * 1.35
const FLAK_PITCH_MIN := -0.09
const FLAK_PITCH_MAX := 1.53

# --- Flakscheinwerfer 34 (150 cm) ---
const LIGHT_PIVOT_HEIGHT := 2.05
const BEAM_RANGE := 1700.0
## Halber Öffnungswinkel des Lichtkegels (echt etwa 1°, breiter, damit Suchen Spaß macht)
const BEAM_HALF_ANGLE := 0.028
const BEAM_START_RADIUS := 0.8
## Scheinwerfer rund um das Gelände, von Bots gerichtet
const LIGHTS: Array[Vector3] = [Vector3(-84, 0, -30), Vector3(-78, 0, 66), Vector3(20, 0, -88), Vector3(56, 0, 40),
	Vector3(126, 0, 108), Vector3(-170, 0, -110), Vector3(-30, 0, 128), Vector3(226, 0, 108)]
## So lange bleibt ein Scheinwerfer bei einem Ziel, bevor er weitersucht (s)
const LIGHT_HOLD := 9.0

## hp: Treffer bis zum Absturz. half: halbe Ausmaße der Trefferbox (Spannweite, Höhe, Länge).
const KINDS := { # loc: Flugzeug
	Kind.BOMBER: { "name": "Bomber", "hp": 10, "points": 3, "speed": Vector2(42, 52),
			"half": Vector3(12.5, 2.0, 9.0), "radius": 15.5 },
	Kind.FIGHTER: { "name": "Jäger", "hp": 4, "points": 4, "speed": Vector2(64, 76),
			"half": Vector3(6.5, 1.6, 5.5), "radius": 8.6 },
}
const CRASH_GRAVITY := 11.0

## [{ "id", "home", "team", "slot", "pos" }], gleiche Reihenfolge auf allen Rechnern.
## id: wer gerade daran sitzt (-1 = frei, setzt der Server). home: Vorschlag aus der Auslosung,
## danach laufen die Bots und dorthin setzt der Server, wer sich bis zum Ende der Vorbereitung
## nicht selbst hingesetzt hat (falls frei).
var stations: Array = []
## Spieler-ID -> Team
var team_of: Dictionary = {}
## Flugplan, siehe make_schedule()
var planes: Array = []
var team_count := 1


# --- Aufstellung ------------------------------------------------------------------------

## Jedes Team bekommt so viele Geräte, wie es Spieler hat. Wer sich an welches setzt, entscheiden
## die Spieler selbst; die Auslosung (Saat der Runde) liefert nur den Vorschlag "home". Ohne Teams
## spielt einer allein ein Team (nur beim Testen mit zu wenigen Spielern).
func build_stations(players: Array[int], teams: Array, seed_value: int) -> void:
	var groups: Array = teams.duplicate(true) if not teams.is_empty() else [players.duplicate()]
	team_count = groups.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	stations.clear()
	team_of.clear()
	for team in groups.size():
		var ids: Array = groups[team].duplicate()
		for id: int in ids:
			team_of[id] = team
		ids.sort()
		for i in range(ids.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp: int = ids[i]
			ids[i] = ids[j]
			ids[j] = tmp
		var center := group_center(team)
		var radius := group_radius(ids.size())
		for k in ids.size():
			var a := TAU * k / ids.size() + PI / 2.0 + 0.35 * team
			stations.append({ "id": -1, "home": ids[k], "team": team, "slot": k,
					"pos": center + Vector3(cos(a), 0.0, sin(a)) * (radius if ids.size() > 1 else 0.0) })


func group_center(team: int) -> Vector3:
	return CENTERS[clampi(team_count, 1, 4)][team]


static func group_radius(size: int) -> float:
	return maxf(7.0, size * GUN_SPACING / TAU)


## Startplätze: Jedes Team steht in der Mitte seiner Geräte im Kreis. id -> [Position, Blickrichtung]
func spawn_points() -> Dictionary:
	var result := {}
	for team in team_count:
		var members: Array = stations.filter(func(st: Dictionary) -> bool: return st["team"] == team)
		var center := group_center(team)
		if members.size() == 1:
			center += Vector3(0, 0, 6.0) # nicht im Geschütz stehen
		var radius := 1.3 + 0.3 * members.size()
		for k in members.size():
			var a := TAU * k / members.size()
			var pos := center + Vector3(cos(a) * radius, 0.0, sin(a) * radius)
			result[members[k]["home"]] = [pos, atan2(pos.x - center.x, pos.z - center.z)]
	return result


## Gerät, an dem id gerade sitzt, sonst -1
func station_of(id: int) -> int:
	for i in stations.size():
		if stations[i]["id"] == id:
			return i
	return -1


func home_of(id: int) -> int:
	for i in stations.size():
		if stations[i]["home"] == id:
			return i
	return -1


## Nächstes freies Gerät des Teams (Abstand am Boden), höchstens max_dist entfernt; sonst -1
func nearest_free(team: int, pos: Vector3, max_dist := INF) -> int:
	var best := -1
	var best_dist := max_dist
	for i in stations.size():
		var st: Dictionary = stations[i]
		if st["team"] != team or st["id"] >= 0:
			continue
		var d := Vector2(pos.x - st["pos"].x, pos.z - st["pos"].z).length()
		if d <= best_dist:
			best_dist = d
			best = i
	return best


# --- Flugplan ---------------------------------------------------------------------------

## Wellen: meist Bomberverbände im Keil, jede dritte Welle schnelle Jäger. Abwechselnd aus Ost
## und West, leicht schräg. Mehr Teams -> etwas größere Verbände.
func make_schedule(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7 + 13
	planes.clear()
	var half_width := SPREAD
	var reach := half_width + 700.0
	var t := PREP_TIME
	var wave := 0
	while t < ROUND_TIME - 16.0:
		var east := 1.0 if (wave + rng.randi_range(0, 1)) % 2 == 0 else -1.0
		var heading := rng.randf_range(-0.38, 0.38)
		var dir := Vector3(cos(heading) * east, 0.0, sin(heading))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var center := Vector3(rng.randf_range(-half_width * 0.55, half_width * 0.55), 0.0, rng.randf_range(-80.0, 80.0))
		var fighters := wave % 3 == 2
		var kind := Kind.FIGHTER if fighters else Kind.BOMBER
		var data: Dictionary = KINDS[kind]
		var count := rng.randi_range(1, 2) + (1 if team_count > 2 else 0) if fighters \
				else rng.randi_range(3, 4) + (1 if team_count > 2 else 0)
		# Zum Warmwerden: Die ersten beiden Wellen sind kleiner
		if wave < 2:
			count = maxi(1, count - 1)
		var speed := rng.randf_range(data["speed"].x, data["speed"].y)
		var alt := rng.randf_range(115.0, 200.0) if fighters else rng.randf_range(150.0, 250.0)
		for k in count:
			# Keil: Führer vorn, dann abwechselnd links und rechts nach hinten versetzt
			var rank := (k + 1) / 2
			var lateral := (rank * 30.0) * (1.0 if k % 2 == 1 else -1.0) if k > 0 else 0.0
			var back := rank * 26.0
			if fighters:
				lateral = rng.randf_range(-60.0, 60.0)
				back = k * rng.randf_range(40.0, 90.0)
			var origin := center - dir * (reach + back) + side * lateral
			origin.y = alt + rng.randf_range(-6.0, 6.0) + (rng.randf_range(-30.0, 30.0) if fighters else 0.0)
			planes.append({
				"kind": kind, "t0": t, "t1": t + (2.0 * reach + back) / speed,
				"origin": origin, "dir": dir, "speed": speed,
				"weave": rng.randf_range(18.0, 34.0) if fighters else rng.randf_range(0.0, 5.0),
				"freq": rng.randf_range(0.28, 0.45) if fighters else rng.randf_range(0.08, 0.15),
				"phase": rng.randf_range(0.0, TAU),
				"hp": data["hp"], "down_t": -1.0, "down_pos": Vector3.ZERO, "down_vel": Vector3.ZERO,
			})
		t += rng.randf_range(11.0, 15.5)
		wave += 1


static func points(kind: int) -> int:
	return KINDS[kind]["points"]


## Zusatzpunkt, wenn das Flugzeug beim Abschuss im Scheinwerferlicht war
const LIGHT_BONUS := 1


# --- Flugbahnen -------------------------------------------------------------------------

## Fliegt das Flugzeug zur Zeit t (und ist nicht abgeschossen)?
func is_flying(i: int, t: float) -> bool:
	var p: Dictionary = planes[i]
	return p["down_t"] < 0.0 and t >= p["t0"] and t <= p["t1"]


func position(i: int, t: float) -> Vector3:
	var p: Dictionary = planes[i]
	var s: float = t - p["t0"]
	var dir: Vector3 = p["dir"]
	var side := Vector3(-dir.z, 0.0, dir.x)
	var w: float = p["freq"] * s + p["phase"]
	return p["origin"] + dir * (p["speed"] * s) + side * (p["weave"] * sin(w)) + Vector3.UP * (2.5 * sin(0.37 * s + p["phase"]))


func velocity(i: int, t: float) -> Vector3:
	var p: Dictionary = planes[i]
	var s: float = t - p["t0"]
	var dir: Vector3 = p["dir"]
	var side := Vector3(-dir.z, 0.0, dir.x)
	var w: float = p["freq"] * s + p["phase"]
	return dir * p["speed"] + side * (p["weave"] * p["freq"] * cos(w)) + Vector3.UP * (2.5 * 0.37 * cos(0.37 * s + p["phase"]))


## Lage im Flug: Nase in Flugrichtung (-Z), in Kurven hängt es in der Kurve.
func basis(i: int, t: float) -> Basis:
	var p: Dictionary = planes[i]
	var s: float = t - p["t0"]
	var forward := velocity(i, t).normalized()
	var side_accel: float = -p["weave"] * p["freq"] * p["freq"] * sin(p["freq"] * s + p["phase"])
	var roll := atan2(side_accel, GRAVITY) * 1.4
	return Basis.looking_at(forward, Vector3.UP).rotated(forward, -roll)


## Abgeschossen: fällt mit dem letzten Schwung, immer steiler.
func crash_position(i: int, t: float) -> Vector3:
	var p: Dictionary = planes[i]
	var s := maxf(0.0, t - p["down_t"])
	return p["down_pos"] + p["down_vel"] * (s * 0.85) + Vector3.DOWN * (0.5 * CRASH_GRAVITY * s * s)


## Zeitpunkt des Aufschlags am Boden (y = 0)
func crash_ground_time(i: int) -> float:
	var p: Dictionary = planes[i]
	var vy: float = p["down_vel"].y * 0.85
	var y0: float = p["down_pos"].y
	var a := 0.5 * CRASH_GRAVITY
	return p["down_t"] + (vy + sqrt(vy * vy + 4.0 * a * y0)) / (2.0 * a)


func crash_basis(i: int, t: float) -> Basis:
	var p: Dictionary = planes[i]
	var s := maxf(0.0, t - p["down_t"])
	var vel: Vector3 = p["down_vel"] * 0.85 + Vector3.DOWN * (CRASH_GRAVITY * s)
	var forward := vel.normalized()
	var up := Vector3.UP if absf(forward.y) < 0.98 else Vector3.FORWARD
	return Basis.looking_at(forward, up).rotated(forward, s * (1.6 if i % 2 == 0 else -1.6))


## Abschuss festhalten (Server und Clients gleich)
func shoot_down(i: int, t: float) -> void:
	var p: Dictionary = planes[i]
	p["down_pos"] = position(i, t)
	p["down_vel"] = velocity(i, t)
	p["down_t"] = t
	p["hp"] = 0


# --- Richten, Ballistik, Treffer ------------------------------------------------------------

## Richtung aus Seite (yaw, 0 = -Z) und Höhe (pitch)
static func aim_dir(yaw: float, pitch: float) -> Vector3:
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


static func yaw_pitch(dir: Vector3) -> Vector2:
	return Vector2(atan2(-dir.x, -dir.z), asin(clampf(dir.y, -1.0, 1.0)))


func muzzle(station: int, dir: Vector3) -> Vector3:
	return stations[station]["pos"] + Vector3.UP * GUN_PIVOT_HEIGHT + dir * MUZZLE


static func light_origin(light: int) -> Vector3:
	return LIGHTS[light] + Vector3.UP * LIGHT_PIVOT_HEIGHT


## Wohin will Scheinwerfer light zur Zeit t? Richtung (Seite, Höhe). Alle rechnen dasselbe: Jeder sucht sich reihum
## ein fliegendes Flugzeug und zielt mit etwas Zittern; dazwischen und ohne Ziel schwenkt er über den Himmel.
func light_target(light: int, t: float) -> Vector2:
	var turn := int((t + light * 3.7) / LIGHT_HOLD)
	var origin := light_origin(light)
	var near: Array[int] = []
	for i in planes.size():
		if is_flying(i, t) and position(i, t).distance_to(origin) < 900.0:
			near.append(i)
	if near.is_empty() or (turn + light) % 4 == 0:
		var w := t * 0.22 + light * 1.9
		return Vector2(wrapf(sin(w) * 1.5 + light * TAU / LIGHTS.size(), -PI, PI), 0.75 + 0.3 * sin(w * 1.7))
	var aim := yaw_pitch((position(near[(turn * 3 + light) % near.size()], t) - origin).normalized())
	return aim + Vector2(sin(t * 1.3 + light * 2.0), cos(t * 1.1 + light)) * 0.014


static func shell_position(origin: Vector3, dir: Vector3, s: float) -> Vector3:
	return origin + dir * (SHELL_SPEED * s) + Vector3.DOWN * (0.5 * GRAVITY * s * s)


## Welches fliegende Flugzeug trifft die Strecke a->b zur Zeit t? -1 = keins.
func hit_test(a: Vector3, b: Vector3, t: float) -> int:
	var best := -1
	var best_along := INF
	for i in planes.size():
		if not is_flying(i, t):
			continue
		var data: Dictionary = KINDS[planes[i]["kind"]]
		var c := position(i, t)
		var closest := Geometry3D.get_closest_point_to_segment(c, a, b)
		if closest.distance_to(c) > data["radius"]:
			continue
		var inv := basis(i, t).inverse()
		var along := _segment_box(inv * (a - c), inv * (b - c), data["half"])
		if along >= 0.0 and along < best_along:
			best_along = along
			best = i
	return best


## Schnitt einer Strecke mit einem Quader um den Ursprung: Anteil der Strecke bis zum Eintritt
## (0..1) oder -1.
static func _segment_box(a: Vector3, b: Vector3, half: Vector3) -> float:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	for axis in 3:
		if absf(d[axis]) < 0.000001:
			if absf(a[axis]) > half[axis]:
				return -1.0
			continue
		var u := (-half[axis] - a[axis]) / d[axis]
		var v := (half[axis] - a[axis]) / d[axis]
		t0 = maxf(t0, minf(u, v))
		t1 = minf(t1, maxf(u, v))
		if t0 > t1:
			return -1.0
	return t0


## Wie hell steht ein Punkt (Flugzeug mit Radius radius) im Lichtkegel? 0..1
static func lit_amount(origin: Vector3, dir: Vector3, point: Vector3, radius: float) -> float:
	var v := point - origin
	var along := v.dot(dir)
	if along <= 0.0 or along > BEAM_RANGE:
		return 0.0
	var off := (v - dir * along).length()
	var beam := BEAM_START_RADIUS + along * tan(BEAM_HALF_ANGLE)
	return clampf((beam + radius * 0.45 - off) / (radius * 0.5), 0.0, 1.0)


## Vorhalt für Bots: Richtung, in die man schießen muss, um i zur Zeit t zu treffen.
func lead_dir(from: Vector3, i: int, t: float) -> Vector3:
	var flight := 0.0
	var target := position(i, t)
	for k in 4:
		target = position(i, t + flight)
		flight = from.distance_to(target) / SHELL_SPEED
	target.y += 0.5 * GRAVITY * flight * flight
	return (target - from).normalized()
