extends RefCounted
## Schwerkraft-Billard: Arena und Physik (ohne Autoloads, deshalb auch im Skript-Test nutzbar).
## Alles liegt flach in der XZ-Ebene; ein Vector2 ist (x, z). In der Mitte die Sonne bei (0, 0),
## drumherum kreisen drei Planeten, außen ein Ring als Bande. Jeder Spieler hat einen Mond.
##
## Schwerkraft: Sonne und Planeten ziehen jeden fliegenden Mond an (wie echte Schwerkraft, 1/r²).
## Dazu bremst der „Sternenstaub“ (fest + mit dem Tempo). Außerhalb des Sogs fängt der Staub einen
## langsamen Mond ab, ganz still liegt er aber nicht: Er driftet langsam zur Sonne (sun_creep), und
## zwar umso schneller, je näher er ihr ist. Im Sog (dort zieht die Sonne stärker, als der Staub
## bremst) wird er immer schneller und verglüht in der Sonne, wenn sein Besitzer ihn nicht
## rechtzeitig herausschießt. So wirkt die Sonne auf der ganzen Karte.
##
## Der Server rechnet mit step(..., true) auch die Regeln (Sonne); die Clients rechnen mit
## step(..., false) nur die Bewegung voraus und bekommen das Verglühen vom Server.
## Einbinden per: const Space := preload("res://minigames/schwerkraft_billard/billard_space.gd")

## Arena: Bande (Innenradius), Abprall. Maße mit „static var“ hängen von der Spielerzahl ab
## (configure); die Werte hier gelten ab 5 Spielern.
const BASE_ARENA_RADIUS := 18.0
static var ARENA_RADIUS := BASE_ARENA_RADIUS
## Die Bande federt: Sie wirft einen Mond mit 115 % seines Tempos senkrecht zur Bande zurück und
## immer mindestens mit WALL_KICK. Schneller als MAX_SPEED (bzw. als er vorher war) wird er dabei
## nie, also schaukelt sich nichts auf; der Sternenstaub bremst ihn danach wie sonst.
const WALL_BOUNCE := 1.15
const WALL_KICK := 3.0
## Sonne: Radius, Stärke (Beschleunigung = SUN_PULL / r²).
const SUN_RADIUS := 2.2
const BASE_SUN_PULL := 150.0
static var SUN_PULL := BASE_SUN_PULL
## Mond: Radius, Höchsttempo eines Schusses, Bremsen (fest + mit dem Tempo), ab wann er liegt.
const MOON_RADIUS := 0.7
const MAX_SPEED := 18.0
const MIN_SPEED := 3.0
const DUST_DECEL := 1.4
const DUST_DRAG := 0.45
const STOP_SPEED := 0.3
const MOON_BOUNCE := 0.95
## Rückstoß: Der Angestoßene (touched_by) bekommt so viel mal so viel Schwung, wie ein echter Stoß
## gäbe; der Stoßende verliert nur sein normales Tempo, wird also nicht mit weggeschleudert. MAX_SPEED
## gilt nur für Schüsse. Der Verstärker endet bei KICK_MAX_SPEED: Ohne diesen Deckel schaukeln sich
## Monde in einem Haufen gegenseitig auf (in der Simulation bis über 500 m/s).
const HIT_KICK := 2.0
const KICK_MAX_SPEED := 30.0
const SUBSTEPS := 4
## Sog: innerhalb dieses Abstands zieht die Sonne stärker als der Staub bremst (kein Liegenbleiben).
static var PULL_RADIUS := sqrt(SUN_PULL / DUST_DECEL)
## Drift außerhalb des Sogs: Ein Mond, den der Staub abgefangen hat, kriecht mit
## SUN_CREEP × Anziehung der Sonne (also SUN_CREEP × SUN_PULL / r², Mindestabstand SUN_RADIUS) auf
## sie zu, höchstens mit SUN_CREEP_MAX. Mit SUN_PULL 150: an der Bande (18 m) 0,07 m/s, auf dem
## Startring (12,5 m) 0,14 m/s, am Sog-Rand immer 0,147 × 1,4 = 0,21 m/s; vom Startring bis zum Sog
## rund 13 s, von der Bande rund 70 s. Langsamer als STOP_SPEED, also nie ein „richtiger“ Flug.
const SUN_CREEP := 0.147
const SUN_CREEP_MAX := 0.29
## Startring der Monde und Abstand der Rückkehrplätze.
static var START_RADIUS := 12.5
static var RESPAWN_RADII: Array[float] = [12.5, 16.0, 14.2]

## Planeten: Bahnradius, Radius, Stärke, Umlaufzeit in s (negativ = andersherum), Startwinkel, Farbe.
const BASE_PLANETS: Array[Dictionary] = [
	{ "orbit": 5.0, "radius": 0.75, "pull": 6.0, "period": 16.0, "phase": 0.6, "color": Color(0.75, 0.62, 0.5) },
	{ "orbit": 10.4, "radius": 1.15, "pull": 14.0, "period": 44.0, "phase": 2.4, "color": Color(0.3, 0.55, 0.95) },
	{ "orbit": 15.2, "radius": 1.3, "pull": 16.0, "period": -60.0, "phase": 4.4, "color": Color(0.85, 0.45, 0.3) },
]
## Die Planeten dieser Runde (BASE_PLANETS, für kleine Runden verkleinert).
static var PLANETS: Array[Dictionary] = BASE_PLANETS.duplicate(true)

## Kleine Runden: Mit wenigen Monden in der großen Arena treffen sie sich zu selten (2 Spieler:
## ca. 2 Abschüsse pro Runde). Deshalb schrumpft das Sonnensystem: Spielerzahl -> [Maßstab,
## Sonnenstärke]. Mond, Sonnenkugel und Schusstempo bleiben gleich groß, also liegen die Monde
## dichter beieinander und der Sonne näher. Die Sonne zieht etwas schwächer, sonst läge der Startring
## fast am Sog: Zwischen beiden bleiben mindestens 1,6 m (mehr als ein Mond breit ist).
const SMALL_ROUNDS := { 2: [0.75, 0.59], 3: [0.78, 0.64], 4: [0.85, 0.71] }


## Werte für eine Runde mit count Spielern einstellen (vor dem Aufbau, auf allen Rechnern gleich).
static func configure(count: int) -> void:
	var small: Array = SMALL_ROUNDS.get(count, [1.0, 1.0])
	apply_scale(small[0], small[1])


## Sonnensystem um den Faktor k verkleinern (1 = groß), Sonnenstärke mal pull.
## Mond- und Sonnengröße und Schusstempo bleiben; die Bahn zwischen äußerstem Planeten und Bande
## bleibt so breit wie im großen System (sonst klemmt ein Mond dort fest).
static func apply_scale(k: float, pull: float) -> void:
	PLANETS = BASE_PLANETS.duplicate(true)
	for p: Dictionary in PLANETS:
		p["orbit"] *= k
		p["radius"] *= k
		p["pull"] *= k * k
	var outer: Dictionary = BASE_PLANETS[BASE_PLANETS.size() - 1]
	ARENA_RADIUS = (outer["orbit"] + outer["radius"]) * k + 1.5
	SUN_PULL = BASE_SUN_PULL * pull
	PULL_RADIUS = sqrt(SUN_PULL / DUST_DECEL)
	# Startring mittig zwischen den Bahnen der beiden äußeren Planeten (etwas Luft zum Mond)
	START_RADIUS = 12.5 * k + 0.8 * (1.0 - k)
	RESPAWN_RADII = [START_RADIUS, ARENA_RADIUS - 2.0, 14.2 * k]


enum State { FLY, DEAD, GONE }


## Ein Mond. version zählt Schüsse und Rückkehren (ältere Zustände vom Server werden verworfen).
class Moon:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var state := 0
	var version := 0
	## Platz in der Liste (für touched_by)
	var index := -1
	## Wer ihn zuletzt angestoßen hat (Index, -1 = niemand) und wann (Spielzeit).
	var touched_by := -1
	var touched_at := -100.0

	func resting() -> bool:
		return state == State.FLY and vel == Vector2.ZERO

	func active() -> bool:
		return state == State.FLY


## Mittelpunkt von Planet k zur Spielzeit t.
static func planet_pos(k: int, t: float) -> Vector2:
	var p: Dictionary = PLANETS[k]
	var angle: float = p["phase"] + TAU * t / p["period"]
	return Vector2.from_angle(angle) * p["orbit"]


## Tempo von Planet k zur Spielzeit t.
static func planet_vel(k: int, t: float) -> Vector2:
	var p: Dictionary = PLANETS[k]
	var w: float = TAU / p["period"]
	var angle: float = p["phase"] + w * t
	return Vector2.from_angle(angle + PI / 2.0) * p["orbit"] * w


## Anziehung an der Stelle pos (Sonne und Planeten).
static func gravity(pos: Vector2, t: float) -> Vector2:
	var acc := Vector2.ZERO
	var r := pos.length()
	if r > 0.01:
		acc -= pos / r * SUN_PULL / maxf(r * r, SUN_RADIUS * SUN_RADIUS)
	for k in PLANETS.size():
		var to := planet_pos(k, t) - pos
		var d := to.length()
		if d > 0.01:
			var p: Dictionary = PLANETS[k]
			acc += to / d * p["pull"] / maxf(d * d, p["radius"] * p["radius"])
	return acc


## Darf hier ein Mond liegen bleiben? (außerhalb des Sogs; dort driftet er nur noch langsam, sun_creep)
static func can_rest(pos: Vector2) -> bool:
	return pos.length() >= PULL_RADIUS


## Drift-Tempo eines abgefangenen Monds an der Stelle pos: zur Sonne hin, SUN_CREEP × ihre
## Anziehung (1/r², Mindestabstand SUN_RADIUS), höchstens SUN_CREEP_MAX. Wirkt in jeder Entfernung.
static func sun_creep(pos: Vector2) -> Vector2:
	var r := pos.length()
	if r < 0.01:
		return Vector2.ZERO
	var speed := minf(SUN_CREEP * SUN_PULL / maxf(r * r, SUN_RADIUS * SUN_RADIUS), SUN_CREEP_MAX)
	return -pos / r * speed


## Driftet der Mond nur (vom Staub abgefangen, außerhalb des Sogs)? Dann zählt er nicht als Stoß.
static func creeping(m: Moon) -> bool:
	return m.state == State.FLY and can_rest(m.pos) and m.vel.length() <= SUN_CREEP_MAX + 0.001


## Tempo eines Schusses: Richtung (Winkel in der XZ-Ebene, wie Vector2.from_angle) und Kraft 0..1.
static func shot_velocity(angle: float, power: float) -> Vector2:
	return Vector2.from_angle(angle) * lerpf(MIN_SPEED, MAX_SPEED, clampf(power, 0.0, 1.0))


## Startplätze: gleichmäßig auf dem Startring, mit Abstand zu den Planeten zur Zeit 0.
static func start_spots(count: int) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	for i in count:
		spots.append(Vector2.from_angle(TAU * i / count - PI / 2.0) * START_RADIUS)
	return spots


## Freier Platz für einen zurückkehrenden Mond: am weitesten weg von anderen Monden und Planeten.
static func respawn_spot(moons: Array, skip: int, t: float) -> Vector2:
	var best := Vector2(0.0, START_RADIUS)
	var best_gap := -1.0
	for radius in RESPAWN_RADII:
		for k in 36:
			var spot := Vector2.from_angle(TAU * k / 36.0) * radius
			var gap := 99.0
			for j in moons.size():
				var m: Moon = moons[j]
				if j != skip and m.state == State.FLY:
					gap = minf(gap, spot.distance_to(m.pos) - MOON_RADIUS * 2.0)
			for p in PLANETS.size():
				# Wo der Planet in den nächsten Sekunden ist, zählt mit
				for ahead in [0.0, 1.5, 3.0]:
					gap = minf(gap, spot.distance_to(planet_pos(p, t + ahead)) - PLANETS[p]["radius"] - MOON_RADIUS)
			if gap > best_gap + 0.01:
				best_gap = gap
				best = spot
		if best_gap > 3.0:
			break # auf dem Startring ist genug Platz
	return best


## Rechnet alle Monde um delta weiter (t = Spielzeit am Ende des Schritts). Mit rules=true verglühen
## Monde in der Sonne (Zustand DEAD); dann kommt ["sun", Index] zurück. Stöße zwischen Monden
## merken sich, wer wen angestoßen hat (touched_by), Ereignis ["hit", a, b, Wucht].
static func step(moons: Array, t: float, delta: float, rules: bool, substeps := SUBSTEPS) -> Array:
	var events: Array = []
	var h := delta / substeps
	for s in substeps:
		var now := t - delta + h * (s + 1)
		for i in moons.size():
			var m: Moon = moons[i]
			if m.state != State.FLY:
				continue
			if creeping(m):
				# Vom Staub abgefangen: driftet langsam zur Sonne (bis in den Sog)
				m.vel = sun_creep(m.pos)
				m.pos += m.vel * h
				_bounce_planets(m, now) # ein Planet kann ihn wegschubsen
				continue
			m.vel += gravity(m.pos, now) * h
			var speed := m.vel.length()
			var slow := (DUST_DECEL + DUST_DRAG * speed) * h
			if speed <= slow or speed < STOP_SPEED and can_rest(m.pos):
				m.vel = sun_creep(m.pos) if can_rest(m.pos) else Vector2.ZERO
			else:
				m.vel -= m.vel / speed * slow
			m.pos += m.vel * h
			_bounce_wall(m)
			_bounce_planets(m, now)
			# Sonne
			if m.pos.length() < SUN_RADIUS + MOON_RADIUS * 0.4:
				if rules:
					m.state = State.DEAD
					m.vel = Vector2.ZERO
					events.append(["sun", i])
				else:
					m.pos = m.pos.normalized() * (SUN_RADIUS + MOON_RADIUS * 0.4)
					m.vel = Vector2.ZERO
		for i in moons.size():
			for j in range(i + 1, moons.size()):
				var hit := _collide(moons[i], moons[j], now)
				if hit > 0.0:
					events.append(["hit", i, j, hit])
	return events


static func _bounce_wall(m: Moon) -> void:
	var r := m.pos.length()
	var limit := ARENA_RADIUS - MOON_RADIUS
	if r <= limit:
		return
	var n := m.pos / r
	m.pos = n * limit
	var into := m.vel.dot(n)
	if into <= 0.0:
		return
	var before := m.vel.length()
	var tangent := m.vel - n * into
	var back := maxf(into * WALL_BOUNCE, WALL_KICK)
	m.vel = tangent - n * back
	var cap := maxf(before, MAX_SPEED)
	if m.vel.length() > cap:
		m.vel = m.vel.normalized() * cap


static func _bounce_planets(m: Moon, t: float) -> void:
	for k in PLANETS.size():
		var c := planet_pos(k, t)
		var limit: float = PLANETS[k]["radius"] + MOON_RADIUS
		var to := m.pos - c
		var d := to.length()
		if d >= limit or d < 0.0001:
			continue
		var n := to / d
		m.pos = c + n * limit
		# Planet ist unendlich schwer: Abprall im mitbewegten Bezugssystem
		var pv := planet_vel(k, t)
		var rel := m.vel - pv
		var into := rel.dot(n)
		if into < 0.0:
			m.vel = pv + rel - n * into * 2.0
			if m.vel.length() < STOP_SPEED * 2.0:
				m.vel += n * STOP_SPEED * 2.0 # nicht am Planeten kleben


## Stoß zweier Monde (gleiche Masse). Gibt die Wucht (Tempo entlang der Stoßlinie) zurück, sonst 0.
static func _collide(a: Moon, b: Moon, t: float) -> float:
	if a.state != State.FLY or b.state != State.FLY or a.vel == Vector2.ZERO and b.vel == Vector2.ZERO:
		return 0.0
	var d := b.pos - a.pos
	var dist := d.length()
	var limit := MOON_RADIUS * 2.0
	if dist >= limit:
		return 0.0
	var n := d / dist if dist > 0.0001 else Vector2.RIGHT
	var push := (limit - dist) * 0.5
	a.pos -= n * push
	b.pos += n * push
	if creeping(a) and creeping(b):
		return 0.0 # zwei driftende Monde schieben sich nur auseinander, kein Stoß, keine Schuld
	var rel := (a.vel - b.vel).dot(n)
	if rel <= 0.0:
		return 0.0
	var impulse := rel * (1.0 + MOON_BOUNCE) * 0.5
	# Wer den anderen angestoßen hat: wer schneller auf den anderen zufliegt. Der Angestoßene
	# bekommt den stärkeren Rückstoß.
	if a.vel.dot(n) >= -b.vel.dot(n):
		b.touched_by = a.index
		b.touched_at = t
		a.vel -= n * impulse
		b.vel = _kicked(b.vel, n * impulse)
	else:
		a.touched_by = b.index
		a.touched_at = t
		a.vel = _kicked(a.vel, -n * impulse)
		b.vel += n * impulse
	return rel


## Tempo des Angestoßenen: verstärkter Rückstoß, höchstens KICK_MAX_SPEED, aber nie langsamer als
## nach einem normalen Stoß.
static func _kicked(vel: Vector2, push: Vector2) -> Vector2:
	return (vel + push * HIT_KICK).limit_length(maxf(KICK_MAX_SPEED, (vel + push).length()))


## Weg, den ein Mond mit Tempo v ohne Schwerkraft rollt, bis er liegt.
static func roll_distance(v: float) -> float:
	return (v - DUST_DECEL / DUST_DRAG * log(1.0 + DUST_DRAG * v / DUST_DECEL)) / DUST_DRAG


## Vorschau einer Flugbahn (nur Schwerkraft, Staub, Bande, Planeten; ohne andere Monde).
static func preview(pos: Vector2, vel: Vector2, t: float, seconds: float, points: int) -> PackedVector2Array:
	var m := Moon.new()
	m.pos = pos
	m.vel = vel
	var out := PackedVector2Array([pos])
	var dt := seconds / points
	for k in points:
		step([m], t + dt * (k + 1), dt, true)
		out.append(m.pos)
		if m.state != State.FLY or m.resting():
			break
	return out


# --- Bot --------------------------------------------------------------------------------------

## Kopie der Monde für die Vorausrechnung.
static func copy_moons(moons: Array) -> Array:
	var out: Array = []
	for i in moons.size():
		var m: Moon = moons[i]
		var c := Moon.new()
		c.pos = m.pos
		c.vel = m.vel
		c.state = m.state
		c.index = i
		out.append(c)
	return out


## Bewertet einen Schuss von Mond me: rechnet alle Monde horizon Sekunden voraus. Gegner in der
## Sonne bringen viel, der eigene Mond in der Sonne kostet viel, Gegner näher an der Sonne etwas.
## friends: Indizes, die nicht getroffen werden sollen (Team).
static func score_shot(moons: Array, me: int, vel: Vector2, t: float, friends: Array = [], horizon := 2.5) -> float:
	var sim := copy_moons(moons)
	var mine: Moon = sim[me]
	mine.vel = vel
	var before := PackedFloat32Array()
	for m: Moon in sim:
		before.append(m.pos.length())
	var dt := 1.0 / 30.0
	var steps := int(horizon / dt)
	var touched := false
	var score := 0.0
	for k in steps:
		var events := step(sim, t + dt * (k + 1), dt, true, 1)
		for ev: Array in events:
			if ev[0] == "sun":
				var who: int = ev[1]
				if who == me:
					score -= 10.0
				elif friends.has(who):
					score -= 6.0
				else:
					score += 8.0
			elif ev[0] == "hit" and (ev[1] == me or ev[2] == me):
				touched = true
	# Gegner, die jetzt im Sog fliegen oder der Sonne näher sind
	for i in sim.size():
		var m: Moon = sim[i]
		if i == me or m.state != State.FLY or friends.has(i):
			continue
		var r := m.pos.length()
		if r < PULL_RADIUS and r < before[i]:
			score += 2.5 * (1.0 - r / PULL_RADIUS) + 0.5
		score += clampf((before[i] - r) * 0.08, -0.5, 0.8)
	if mine.state == State.FLY:
		var r := mine.pos.length()
		if r < PULL_RADIUS:
			score -= 3.0 * (1.0 - r / PULL_RADIUS) + 1.0
	if touched:
		score += 0.2
	return score


## Schüsse, die ein Bot für Mond me ausprobiert: Richtungen auf die drei Gegner, die der Sonne am
## nächsten sind (so, dass der Stoß sie zur Sonne treibt), und weg von der Sonne. Liste von [Winkel, Kraft].
static func bot_candidates(moons: Array, me: int, friends: Array = []) -> Array:
	var own: Moon = moons[me]
	var angles: Array[float] = []
	var targets: Array = []
	for i in moons.size():
		var m: Moon = moons[i]
		if i != me and m.state == State.FLY and not friends.has(i):
			targets.append([m.pos.length(), i])
	targets.sort()
	for k in mini(targets.size(), 3):
		var target: Moon = moons[targets[k][1]]
		# Geisterkugel: Treffpunkt auf der sonnenabgewandten Seite des Ziels
		var away := target.pos.normalized() if target.pos.length() > 0.01 else Vector2.RIGHT
		var ghost := target.pos + away * MOON_RADIUS * 2.0
		var base := (ghost - own.pos).angle()
		for off in [0.0, -0.12, 0.12]:
			angles.append(base + off)
	# Rettung und Ausweichen: weg von der Sonne und schräg dazu
	var out := own.pos.angle()
	for off in [0.0, PI / 3.0, -PI / 3.0]:
		angles.append(out + off)
	var list: Array = []
	for angle in angles:
		for power in [1.0, 0.65]:
			list.append([angle, power])
	return list


## Bester Schuss für Mond me (alle Kandidaten auf einmal). Gibt [Winkel, Kraft, Wertung] zurück.
static func bot_shot(moons: Array, me: int, t: float, friends: Array = [], rng: RandomNumberGenerator = null) -> Array:
	var best := [moons[me].pos.angle(), 0.5, -INF]
	for c: Array in bot_candidates(moons, me, friends):
		var s := score_shot(moons, me, shot_velocity(c[0], c[1]), t, friends)
		if rng:
			s += rng.randf_range(0.0, 0.3)
		if s > best[2]:
			best = [c[0], c[1], s]
	return best
