extends RefCounted
## Regeln von „Kaiju-Alarm“ ohne Szene: Stadtplan aus der Saat, Startplätze, Werte der Einheiten,
## Trefferprüfung (Strahl gegen Monster, Strahl gegen Häuser) und Wegpunkte der Bots.
## Alles hier ist rein rechnerisch und auf jedem Rechner gleich (feste Saat, keine Physik), damit
## Server, Clients und der Test dieselben Häuser und Treffer sehen.

## Einheiten der Armee. DOWN = gerade erwischt, wartet auf die Rückkehr in der Basis.
enum Unit { FOOT, TANK, JET, MECHA, DOWN }
## Angriffe des Monsters
enum Attack { SWIPE, BEAM, STOMP }

# --- Stadt -----------------------------------------------------------------------------
## 5×5 Häuserblöcke, je 16 m breit, dazwischen 8 m Straße. Jeder Block hat 2×2 Grundstücke.
const BLOCKS := 5
const BLOCK_PITCH := 24.0
const BLOCK_SIZE := 16.0
const LOT := 8.0
const BUILDING_FOOT := 6.4
## Straßenkreuzungen (x und z): Wegpunkte der Bots
const STREETS: Array[float] = [-60.0, -36.0, -12.0, 12.0, 36.0, 60.0]
## Rand der Karte (unsichtbare Wand), Reisehöhe der Flugzeuge (Bots), Decke für Flugzeuge
const WORLD_HALF := 92.0
const JET_Y := 34.0
const PLANE_CEILING := 75.0
## Wo was steht
const MONSTER_SPAWN := Vector3(0, 0, -76)
const BASE_Z := 78.0
const TANK_SPOTS: Array[Vector3] = [Vector3(-34, 0, 76), Vector3(-26, 0, 76), Vector3(-42, 0, 76)]
const JET_SPOTS: Array[Vector3] = [Vector3(-78, 0, 66), Vector3(-78, 0, 50)]
const MECHA_PAD := Vector3(34, 0, 78)
const MECHA_PAD_RADIUS := 5.0

# --- Monster ---------------------------------------------------------------------------
## Die Figur des Monsters ist so viel größer (rund 28 m hoch)
const MONSTER_SCALE := 14.0
const MONSTER_SPEED := 1.35
## Trefferzylinder um die Füße des Monsters
const MONSTER_RADIUS := 5.5
const MONSTER_HEIGHT := 28.0
const MONSTER_HEAD := 24.0
## Lebenspunkte in drei Stufen nach Größe der Armee, je [ab so vielen Soldaten, Grundwert, dazu je Soldat]. Gegen
## große Armeen braucht das Monster mehr: So gewinnt es dort gegen Bots etwa jede dritte Partie (docs/minigames.md).
const MONSTER_HP_STAGES: Array[Array] = [
	[7, 100.0, 600.0],
	[5, 1400.0, 300.0],
	[1, 400.0, 300.0],
]
## Prankenhieb: Reichweite (ab der Mitte), halber Öffnungswinkel als Kosinus (60°), Abklingzeit
const SWIPE_RANGE := 15.0
const SWIPE_COS := 0.5
const SWIPE_COOLDOWN := 1.0
const SWIPE_BUILDING := 28.0
const SWIPE_UNIT := 35.0
## Laternenstrahl: Ladezeit vor dem Schuss (Richtung und Stelle stehen dann fest), Länge, halbe Breite (für Leute
## zu Fuß schmaler, so breit wie der sichtbare Strahl, damit man in der Ladezeit herauslaufen kann), Schaden.
## Die Abklingzeit steht in beam_cooldown().
const BEAM_CHARGE := 0.7
const BEAM_RANGE := 80.0
const BEAM_RADIUS := 3.5
const BEAM_FOOT_RADIUS := 2.5
const BEAM_BUILDING := 45.0
const BEAM_UNIT := 55.0
## Stampfen: Umkreis, in dem Fußsoldaten umfallen, und weiter Umkreis für Fahrzeuge und Häuser
const STOMP_INNER := 10.0
const STOMP_OUTER := 16.0
const STOMP_COOLDOWN := 6.0
const STOMP_BUILDING := 15.0
const STOMP_UNIT := 25.0
## Durch Häuser laufen zerstört sie langsam (je Sekunde)
const TRAMPLE_DPS := 12.0
const TRAMPLE_REACH := 3.0

# --- Armee -----------------------------------------------------------------------------
## Je Einheit: Lebenspunkte, Tempo, Schaden je Schuss, Abklingzeit, Reichweite
const UNIT_HP := { Unit.FOOT: 1.0, Unit.TANK: 80.0, Unit.JET: 1.0, Unit.MECHA: 220.0 }
## Tempo als Faktor der Laufgeschwindigkeit (Panzer und Flugzeuge haben eigene Fahrwerte, s. u.)
const UNIT_SPEED := { Unit.FOOT: 1.0, Unit.TANK: 1.0, Unit.JET: 1.0, Unit.MECHA: 1.1 }
const UNIT_DAMAGE := { Unit.FOOT: 4.0, Unit.TANK: 20.0, Unit.JET: 12.0, Unit.MECHA: 35.0 }
const UNIT_COOLDOWN := { Unit.FOOT: 0.4, Unit.TANK: 1.6, Unit.JET: 0.6, Unit.MECHA: 0.9 }
const UNIT_RANGE := { Unit.FOOT: 70.0, Unit.TANK: 90.0, Unit.JET: 80.0, Unit.MECHA: 15.0 }
const UNIT_NAMES := { Unit.FOOT: "Soldat", Unit.TANK: "Panzer", Unit.JET: "Flugzeug", Unit.MECHA: "Mecha", # loc
		Unit.DOWN: "erwischt" }
## So lange wartet ein Erwischter auf die Rückkehr in der Basis
const RESPAWN_TIME := 5.0
## Panzer (Vorlage minigames/shared/tank/): Höchsttempo vor und zurück (m/s)
const TANK_MAX_SPEED := 12.0
const TANK_REVERSE_SPEED := 6.0
## Flugzeuge (Flugmodell aus „Flieger“, minigames/shared/plane_flight.gd): Tempo (m/s), Treibstoff (s),
## Zielkegel der Raketen (Kosinus von 30°), nach dem Start so lange kein Absturz am Boden (s)
const PLANE_MIN_SPEED := 15.0
const PLANE_MAX_SPEED := 32.0
const JET_FUEL := 30.0
const JET_LOCK_COS := 0.866
const TAKEOFF_GRACE := 1.5
## Einsteigen: so nah muss man am Fahrzeug stehen (Flugzeuge und Mecha sind größer)
const BOARD_RANGE := 4.5
const JET_BOARD_RANGE := 6.0
const MECHA_BOARD_RANGE := 7.0
## Fahrzeuge kommen so lange nach dem Verlust wieder
const TANK_RESPAWN := 20.0
const JET_RESPAWN := 15.0
const MECHA_RESPAWN := 35.0
## Mecha: nach dem Aussteigen so lange, bis er wieder auf der Plattform bereitsteht (s)
const MECHA_RETURN := 5.0
## Schusshöhe eines Soldaten (Augen) und eines Panzers (Rohr)
const EYE_Y := 1.5

# --- Partie ----------------------------------------------------------------------------
## So viel der Stadt (nach Lebenspunkten der Häuser) muss kaputt sein, damit das Monster gewinnt
const DESTROY_GOAL := 0.5
const TIME_BASE := 150.0
const TIME_PER_EXTRA := 5.0


## Zeitlimit für so viele Spieler.
static func time_limit(count: int) -> float:
	return TIME_BASE + TIME_PER_EXTRA * maxf(0.0, count - 2.0)


## Lebenspunkte des Monsters gegen so viele Soldaten.
static func monster_hp(soldiers: int) -> float:
	soldiers = maxi(1, soldiers)
	for stage in MONSTER_HP_STAGES:
		if soldiers >= stage[0]:
			return stage[1] + stage[2] * soldiers
	return 0.0 # kommt nicht vor: Die letzte Stufe gilt ab einem Soldaten


## Abklingzeit des Strahls ab dem Beginn der Ladung (s). Gegen mehr Soldaten ist er öfter bereit: Dort kostet das
## Laden das Monster mehr, allein gegen einen wäre er sonst zu stark (mit Bots gemessen, docs/minigames.md).
static func beam_cooldown(soldiers: int) -> float:
	if soldiers >= 6:
		return 9.0
	return 10.0 if soldiers >= 3 else 11.0


## Wie viele Panzer bereitstehen.
static func tank_count(soldiers: int) -> int:
	return 3 if soldiers >= 6 else 2


## Häuser der Stadt aus der Saat: [{ "pos": Mitte am Boden, "size": Vector3, "hp": float,
## "color": int (Farbnummer), "block": Vector2i }]. Ein Block in der Mitte bleibt Platz.
static func build_city(seed_value: int) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var result: Array[Dictionary] = []
	for bx in BLOCKS:
		for bz in BLOCKS:
			var center := block_center(Vector2i(bx, bz))
			var middle := maxi(absi(bx - 2), absi(bz - 2)) # 0 = Mitte, 2 = Rand
			if middle == 0:
				continue # Platz in der Mitte (Brunnen)
			for lx in 2:
				for lz in 2:
					if rng.randf() < 0.15:
						continue # Grünfläche
					var pos := center + Vector3((lx - 0.5) * LOT, 0, (lz - 0.5) * LOT)
					var tall := 26.0 if middle == 1 else 16.0
					var height := snappedf(rng.randf_range(6.0, tall), 0.5)
					var wide := BUILDING_FOOT if rng.randf() < 0.7 else BUILDING_FOOT - 1.2
					result.append({ "pos": pos, "size": Vector3(wide, height, wide), "hp": building_hp(height),
							"color": rng.randi_range(0, 5), "block": Vector2i(bx, bz) })
	return result


static func building_hp(height: float) -> float:
	return roundf(40.0 + height * 5.0)


static func block_center(block: Vector2i) -> Vector3:
	return Vector3((block.x - 2) * BLOCK_PITCH, 0, (block.y - 2) * BLOCK_PITCH)


## Kasten eines Hauses (für Strahlen und Bots); grow vergrößert ihn ringsum.
static func building_box(building: Dictionary, grow := 0.0) -> AABB:
	var size: Vector3 = building["size"]
	var pos: Vector3 = building["pos"]
	return AABB(pos - Vector3(size.x / 2.0, 0, size.z / 2.0), size).grow(grow)


## Startplätze: das Monster im Norden vor der Stadt, die Armee in einer Reihe in der Basis im Süden.
## monster_index: Platz des Monsters in der Spielerliste.
static func spawn_points(count: int, monster_index: int) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var slot := 0
	for i in count:
		if i == monster_index:
			result.append(MONSTER_SPAWN)
		else:
			result.append(army_spot(slot))
			slot += 1
	return result


## Platz Nummer slot in der Basis (Start und Rückkehr nach dem Erwischtwerden).
static func army_spot(slot: int) -> Vector3:
	var row := slot / 6
	var col := slot % 6
	return Vector3(-7.5 + col * 3.0, 0, BASE_Z + row * 3.0)


## Abstand entlang des Strahls (origin + dir * t), an dem er den Trefferzylinder des Monsters
## (Füße bei base) trifft; -1, wenn er ihn innerhalb von max_dist verfehlt.
static func ray_monster(origin: Vector3, dir: Vector3, max_dist: float, base: Vector3) -> float:
	dir = dir.normalized()
	# Waagerecht: Strahl gegen Kreis, dann Höhe am Eintrittspunkt prüfen (grob, aber großzügig)
	var o := Vector2(origin.x - base.x, origin.z - base.z)
	var d := Vector2(dir.x, dir.z)
	var a := d.length_squared()
	var t := 0.0
	if a < 0.0001:
		if o.length() > MONSTER_RADIUS:
			return -1.0
	else:
		var b := 2.0 * o.dot(d)
		var c := o.length_squared() - MONSTER_RADIUS * MONSTER_RADIUS
		var disc := b * b - 4.0 * a * c
		if disc < 0.0:
			return -1.0
		var root := sqrt(disc)
		var t0 := (-b - root) / (2.0 * a)
		var t1 := (-b + root) / (2.0 * a)
		if t1 < 0.0:
			return -1.0
		t = maxf(t0, 0.0)
		# Der Strahl kann oben oder unten am Zylinder vorbeigehen: in [t, t1] die Höhe suchen
		var y0 := origin.y + dir.y * t - base.y
		var y1 := origin.y + dir.y * t1 - base.y
		if (y0 < 0.0 and y1 < 0.0) or (y0 > MONSTER_HEIGHT and y1 > MONSTER_HEIGHT):
			return -1.0
		if y0 < 0.0 or y0 > MONSTER_HEIGHT:
			var edge := 0.0 if y0 < 0.0 else MONSTER_HEIGHT
			t = t + (edge - y0) / (y1 - y0) * (t1 - t)
	return t if t <= max_dist else -1.0


## Steht ein heiles Haus zwischen from und to? alive: Lebenspunkte je Haus (Index wie city).
static func blocked(city: Array[Dictionary], alive: Array[float], from: Vector3, to: Vector3) -> bool:
	return first_block(city, alive, from, to) >= 0


## Index des ersten heilen Hauses auf der Strecke (-1 = frei).
static func first_block(city: Array[Dictionary], alive: Array[float], from: Vector3, to: Vector3) -> int:
	var best := -1
	var best_d := INF
	for i in city.size():
		if alive[i] <= 0.0:
			continue
		var hit: Variant = building_box(city[i]).intersects_segment(from, to)
		if hit != null:
			var d := from.distance_to(hit)
			if d < best_d:
				best_d = d
				best = i
	return best


## Kürzester Abstand eines Punktes zu einer Strecke.
static func point_segment_distance(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var len2 := ab.length_squared()
	if len2 < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Trifft der Strahl von from nach to eine Einheit, die bei pos steht (oder fliegt)? margin: zusätzlicher Rand.
static func beam_hits(unit: int, pos: Vector3, from: Vector3, to: Vector3, margin := 0.0) -> bool:
	if unit == Unit.DOWN:
		return false
	var reach := BEAM_FOOT_RADIUS if unit == Unit.FOOT else BEAM_RADIUS
	if unit == Unit.MECHA:
		reach += 3.0
	var center := pos + Vector3(0, 6.0 if unit == Unit.MECHA else 1.0, 0)
	return point_segment_distance(center, from, to) <= reach + margin


## Wo am Boden der Strahl Panzer (und Leute zu Fuß) trifft: Anfang und Ende in Metern vom Monster (Füße bei base)
## aus. Vector2.ZERO, wenn er überall zu hoch ist.
static func beam_ground_zone(base: Vector3, from: Vector3, to: Vector3) -> Vector2:
	var flat := Vector3(to.x - from.x, 0, to.z - from.z).normalized()
	var zone := Vector2.ZERO
	var step := 0.5
	for i in ceili((BEAM_RANGE + BEAM_RADIUS) / step) + 1:
		var s := i * step
		if beam_hits(Unit.TANK, Vector3(base.x, 0, base.z) + flat * s, from, to):
			if zone == Vector2.ZERO:
				zone.x = s
			zone.y = s
	return zone


## Richtung aus Blickwinkeln (Yaw um Y, Pitch nach oben positiv), wie die Kamera.
static func aim_dir(yaw: float, pitch: float) -> Vector3:
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


## Yaw und Pitch von from nach to (Umkehrung von aim_dir).
static func aim_angles(from: Vector3, to: Vector3) -> Vector2:
	var d := to - from
	return Vector2(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))


## Liegt der Punkt im Kegel des Prankenhiebs (Reichweite und Winkel um yaw, waagerecht)?
static func in_swipe(monster: Vector3, yaw: float, point: Vector3, reach := SWIPE_RANGE) -> bool:
	var flat := Vector2(point.x - monster.x, point.z - monster.z)
	if flat.length() > reach:
		return false
	if flat.length() < 3.0:
		return true
	var forward := Vector2(-sin(yaw), -cos(yaw))
	return flat.normalized().dot(forward) >= SWIPE_COS


## Nächster Punkt eines Hauses zu p (waagerecht), für Hieb und Stampfen.
static func building_near_point(building: Dictionary, p: Vector3) -> Vector3:
	var box := building_box(building)
	return Vector3(clampf(p.x, box.position.x, box.end.x), 0.0, clampf(p.z, box.position.z, box.end.z))


## Anteil der zerstörten Stadt (nach Lebenspunkten): 0 = heil, 1 = alles platt.
static func destruction(city: Array[Dictionary], alive: Array[float]) -> float:
	var total := 0.0
	var lost := 0.0
	for i in city.size():
		var hp: float = city[i]["hp"]
		total += hp
		lost += hp - maxf(alive[i], 0.0)
	return lost / total if total > 0.0 else 0.0


## Steht man auf einem Haus (eines mit Lebenspunkten)? Für Bots, Startplätze und Rückkehr.
static func inside_building(city: Array[Dictionary], alive: Array[float], p: Vector3, grow := 0.5) -> bool:
	for i in city.size():
		if alive[i] > 0.0 and building_box(city[i], grow).has_point(Vector3(p.x, 1.0, p.z)):
			return true
	return false


## Nächster Wegpunkt für einen Bot zu Fuß von p nach goal: geradeaus, wenn kein Haus im Weg ist,
## sonst über die Straßenkreuzung, die den Weg am meisten verkürzt.
static func waypoint(city: Array[Dictionary], alive: Array[float], p: Vector3, goal: Vector3) -> Vector3:
	var lift := Vector3(0, 1.0, 0)
	if _path_free(city, alive, p + lift, goal + lift):
		return goal
	var best := goal
	var best_cost := INF
	for x in STREETS:
		for z in STREETS:
			var node := Vector3(x, 0, z)
			var to_node := Vector2(node.x - p.x, node.z - p.z).length()
			if to_node < 1.5 or not _path_free(city, alive, p + lift, node + lift):
				continue
			var cost := to_node + Vector2(goal.x - node.x, goal.z - node.z).length()
			if cost < best_cost:
				best_cost = cost
				best = node
	return best


static func _path_free(city: Array[Dictionary], alive: Array[float], from: Vector3, to: Vector3) -> bool:
	for i in city.size():
		if alive[i] > 0.0 and building_box(city[i], 0.9).intersects_segment(from, to) != null:
			return false
	return true


## Stürzt ein Flugzeug an dieser Stelle ab? (Boden, ein stehendes Haus oder das Monster)
static func plane_crashes(city: Array[Dictionary], alive: Array[float], p: Vector3, monster: Vector3) -> bool:
	if p.y < 0.8:
		return true
	if Vector2(p.x - monster.x, p.z - monster.z).length() < MONSTER_RADIUS and p.y < MONSTER_HEIGHT:
		return true
	for i in city.size():
		if alive[i] > 0.0 and building_box(city[i], 0.6).has_point(p):
			return true
	return false
