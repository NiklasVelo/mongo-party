extends RefCounted
## Ein automatischer Kampf zweier Mannschaften (nur Server). Läuft in festen Schritten (TICK),
## ohne Zufall: Jede Einheit geht auf den nächsten Gegner zu, greift an, sobald er in Reichweite
## ist, und wirkt mit voller Mana ihre stärkste Fähigkeit (_cast aus den Werten der Fähigkeit,
## _cast_special für das, was nur Mongo-Taktik kennt). Dazu kommen Banden, Fundstücke und Kraftfeld.
## Ab RAGE_FROM Sekunden tut alles immer mehr weh, damit niemand lange auf einen Kampf wartet.
##
## Koordinaten (x, z) in Metern auf dem Brett: Seite 0 steht bei z > 0, Seite 1 gespiegelt bei z < 0.
## Die Clients bekommen pro Schritt pack() und zeigen das an.

const Rules := preload("res://minigames/mongo_taktik/taktik_rules.gd")
const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")

const TICK := 0.1
## Länger dauert kein Kampf; danach gewinnt, wer anteilig mehr Leben übrig hat.
const TIME_LIMIT := 20.0
## „Endspurt“: ab hier wächst der Schaden jede Sekunde um RAGE_GROWTH.
const RAGE_FROM := 11.0
const RAGE_GROWTH := 0.25
const CELL := 1.6
## Umrechnung der Liga-Werte auf das kleine Brett.
const HP_SCALE := 0.6
const ABILITY_SCALE := 0.6
const RANGE_BASE := 0.6
const RANGE_SCALE := 0.45
const RADIUS_SCALE := 0.6
const SPEED := 2.2
const UNIT_RADIUS := 0.45
const MANA_MAX := 100.0
const MANA_PER_ATTACK := 10.0
const MANA_PER_HIT := 5.0
## Werte pro Einheit in pack(): x, z, Leben (Anteil), Schild (Anteil), Mana (Anteil), Zustand, Angriffe,
## Ziel (Stelle in units, -1 = keins), bisher ausgeteilter Schaden
const PACK := 9
## HEN: vom Gaukler verwandelt, WAITING: Roboter, der noch nicht gebaut ist
enum State { ALIVE, DEAD, STUNNED, HEN, WAITING }
const CHAIN_JUMPS := 3
const CHAIN_RANGE := 4.5
const CHAIN_FADE := 0.8
const DRUM_SPEED := 1.6
## Heilung ist gegenüber dem Schaden etwas stärker als in der Liga (dort heilt sie ein ganzes Team).
const HEAL_SCALE := 1.8
## Der Roboter wird beim nächsten Mal so viel stärker.
const ROBOT_UPGRADE := 1.25


class Unit:
	var uid := 0
	var index := 0
	var side := 0
	var type := ""
	var star := 1
	var pos := Vector2.ZERO
	var max_hp := 1.0
	var hp := 1.0
	var shield := 0.0
	var armor := 0.0
	var damage := 0.0
	var range := 1.0
	var interval := 1.0
	var speed := 1.0
	var mana := 0.0
	var attack_timer := 0.0
	var stun := 0.0
	var root := 0.0
	var slow := 0.0
	var slow_factor := 1.0
	var haste := 0.0
	var haste_factor := 1.0
	var buff := 0.0
	var buff_attack_speed := 1.0
	var buff_lifesteal := 0.0
	var attacks := 0
	var hen := 0.0
	var lifesteal := 0.0
	## Faktor auf Fähigkeiten (Kraftfeld)
	var power := 1.0
	var giant := false
	## Roboter: uid des Tüftlers (0 = kein Roboter), schon einmal gebaut?
	var builder := 0
	var built := true
	## Ausgeteilter Schaden (Held des Kampfes)
	var done := 0.0

	func alive() -> bool:
		return hp > 0.0


var units: Array[Unit] = []
## Aktuelles Ziel je Einheit (uid -> Unit); nicht in Unit selbst, sonst halten sich zwei
## Einheiten gegenseitig fest und werden nie freigegeben.
var _targets: Dictionary = {}
var time := 0.0
## Ausgeteilter Schaden je Seite (für die Wertung bei Gleichstand).
var dealt: Array[float] = [0.0, 0.0]
## Ereignisse seit dem letzten take_events() (für Effekte): [Art, uid, x, z, Radius, Farbe]
var _events: Array = []


## Fundstücke und Bandenbonus je Seite
var _perks: Array = [[], []]
var _regen: Array[float] = [0.0, 0.0]
var _revived: Array[bool] = [false, false]


## Zwei Listen [[uid, Typ, Stern, Spalte, Reihe], …] aus Rules.board_units(), Fundstücke beider Seiten
## und der Platz des Kraftfelds (gilt für beide, gespiegelt).
func _init(side_a: Array, side_b: Array, perks_a: Array = [], perks_b: Array = [], boost_slot := -1) -> void:
	_perks = [perks_a, perks_b]
	for side in 2:
		var own: Array[Unit] = []
		for entry: Array in [side_a, side_b][side]:
			var u := _make_unit(entry, side)
			if boost_slot >= 0 and Rules.board_slot(entry[3], entry[4]) == boost_slot:
				u.power = Rules.BOOST
				u.damage *= Rules.BOOST
				u.max_hp *= Rules.BOOST
			own.append(u)
		_apply_bonuses(side, own)
		for u in own.duplicate():
			if u.type == "tueftler":
				var robot := _make_unit([1_000_000 * (side + 1) + absi(u.uid), Rules.Units.ROBOT, u.star, 0, 0], side)
				robot.builder = u.uid
				robot.built = false
				robot.hp = 0.0
				robot.lifesteal = u.lifesteal
				own.append(robot)
		units.append_array(own)
	for i in units.size():
		units[i].index = i
	for side in 2:
		if _perks[side].has("banane"):
			for u in units:
				if u.side != side:
					u.stun = Rules.Perks.SLIP_TIME
			var middle := cell_position(3, 1, 1 - side)
			_events.append(["slip", 0, middle.x, middle.y, 3.5, Rules.Perks.color("banane")])


## Banden (für alle Helden der Seite) und Fundstücke, die schon vor dem Kampf wirken.
func _apply_bonuses(side: int, own: Array[Unit]) -> void:
	var counts := Rules.Units.band_counts(own.map(func(u: Unit) -> String: return u.type))
	var bonus := {}
	for band in Rules.Units.BANDS:
		bonus[band] = Rules.Units.band_value(band, counts[band])
	_regen[side] = bonus["helfer"]
	var perks: Array = _perks[side]
	if perks.has("kuchen") and not own.is_empty():
		var strongest := own[0]
		for u in own:
			if _worth(u) > _worth(strongest):
				strongest = u
		strongest.max_hp *= Rules.Perks.GIANT
		strongest.giant = true
	for u in own:
		if perks.has("stuhl"):
			u.max_hp *= Rules.Perks.CHAIR_HEALTH
		u.hp = u.max_hp
		u.damage *= 1.0 + bonus["raufbolde"]
		u.shield = u.max_hp * bonus["dickschaedel"]
		u.mana = bonus["elemente"]
		if perks.has("keks"):
			u.interval /= Rules.Perks.HASTE
		if perks.has("zaehne"):
			u.lifesteal = Rules.Perks.LIFESTEAL


## Wie wertvoll eine Einheit ist (für Riesenkuchen und Hokuspokus).
static func _worth(u: Unit) -> float:
	return Rules.COSTS.get(u.type, 0) * Rules.STAR_FACTOR[u.star - 1] * u.power


static func cell_position(col: int, row: int, side: int) -> Vector2:
	var pos := Vector2((col - (Rules.COLS - 1) * 0.5) * CELL, (row + 0.5) * CELL)
	return pos if side == 0 else -pos


func _make_unit(entry: Array, side: int) -> Unit:
	var def := Rules.def_of(entry[1])
	var factor: float = Rules.STAR_FACTOR[clampi(entry[2], 1, Rules.MAX_STAR) - 1]
	var u := Unit.new()
	u.uid = entry[0]
	u.side = side
	u.type = entry[1]
	u.star = entry[2]
	u.pos = cell_position(entry[3], entry[4], side)
	u.max_hp = def.max_health * HP_SCALE * factor
	u.hp = u.max_hp
	u.armor = def.armor
	u.damage = def.attack_damage * factor
	u.range = RANGE_BASE + def.attack_range * RANGE_SCALE
	u.interval = def.attack_interval
	u.speed = SPEED * def.move_speed
	u.attack_timer = def.attack_interval * 0.5
	return u


func alive_count(side: int) -> int:
	return units.filter(func(u: Unit) -> bool: return u.side == side and u.alive()).size()


## Hatte die Seite überhaupt Einheiten auf dem Brett?
func has_units(side: int) -> bool:
	return units.any(func(u: Unit) -> bool: return u.side == side)


func is_done() -> bool:
	return time >= TIME_LIMIT or alive_count(0) == 0 or alive_count(1) == 0


## 0 oder 1 = diese Seite gewinnt, 2 = unentschieden.
func winner() -> int:
	var a := alive_count(0)
	var b := alive_count(1)
	if a == 0 and b == 0:
		return 2
	if b == 0:
		return 0
	if a == 0:
		return 1
	var share := [0.0, 0.0]
	for side in 2:
		var total := 0.0
		var left := 0.0
		for u in units:
			if u.side == side and u.built:
				total += u.max_hp
				left += maxf(u.hp, 0.0)
		share[side] = left / maxf(total, 1.0)
	if absf(share[0] - share[1]) < 0.001:
		return 2
	return 0 if share[0] > share[1] else 1


func step() -> void:
	if is_done():
		return
	var beat := int(time / Rules.Perks.CANNON_EVERY)
	time += TICK
	if int(time / Rules.Perks.CANNON_EVERY) > beat:
		_fire_cannons()
	for u in units:
		if not u.alive():
			continue
		_tick_timers(u)
		if _regen[u.side] > 0.0:
			_heal(u, u.max_hp * _regen[u.side] * TICK)
		if u.stun > 0.0:
			continue
		var target := _nearest_enemy(u)
		_targets[u.uid] = target
		if target == null:
			continue
		var gap := u.pos.distance_to(target.pos)
		if gap <= u.range:
			u.attack_timer -= TICK * u.buff_attack_speed
			if u.attack_timer <= 0.0:
				u.attack_timer += u.interval
				if u.mana >= MANA_MAX:
					_cast(u)
				else:
					_attack(u, target)
		elif u.root <= 0.0:
			var speed := u.speed * (u.slow_factor if u.slow > 0.0 else 1.0) * (u.haste_factor if u.haste > 0.0 else 1.0)
			var dir := (target.pos - u.pos) / gap
			u.pos += dir * minf(speed * TICK, gap - u.range * 0.9)
	_separate()


func _tick_timers(u: Unit) -> void:
	for key in ["stun", "root", "slow", "haste", "buff", "hen"]:
		u.set(key, maxf(0.0, u.get(key) - TICK))
	if u.buff <= 0.0:
		u.buff_attack_speed = 1.0
		u.buff_lifesteal = 0.0


func _nearest_enemy(u: Unit) -> Unit:
	var best: Unit = null
	var best_gap := INF
	for other in units:
		if other.side != u.side and other.alive():
			var gap := u.pos.distance_squared_to(other.pos)
			# Gleich weit: das bisherige Ziel behalten (kein Hin und Her)
			if gap < best_gap - 0.01 or (absf(gap - best_gap) <= 0.01 and other == _targets.get(u.uid)):
				best = other
				best_gap = gap
	return best


## Einheiten schieben sich auseinander, damit keine zwei auf einem Fleck stehen.
func _separate() -> void:
	for i in units.size():
		var a := units[i]
		if not a.alive():
			continue
		for j in range(i + 1, units.size()):
			var b := units[j]
			if not b.alive():
				continue
			var d := b.pos - a.pos
			var gap := d.length()
			var want := UNIT_RADIUS * 2.0
			if gap >= want:
				continue
			var push := (d / gap if gap > 0.001 else Vector2(1.0 if (i + j) % 2 == 0 else -1.0, 0.0)) * (want - gap) * 0.5
			a.pos -= push
			b.pos += push


func _attack(u: Unit, target: Unit) -> void:
	u.attacks += 1
	u.mana = minf(MANA_MAX, u.mana + MANA_PER_ATTACK)
	var done := _hurt(u.side, target, u.damage, u)
	if u.buff_lifesteal + u.lifesteal > 0.0:
		_heal(u, done * (u.buff_lifesteal + u.lifesteal))
	if _perks[target.side].has("kaktus"):
		_hurt(target.side, u, done * Rules.Perks.THORNS, target)


func _heal(u: Unit, amount: float) -> void:
	if u.alive():
		u.hp = minf(u.max_hp, u.hp + amount)


## Konfettikanone: Schaden an allen Gegnern, gemessen an deren Leben.
func _fire_cannons() -> void:
	for side in 2:
		if not _perks[side].has("konfetti"):
			continue
		var middle := cell_position(3, 1, 1 - side)
		_events.append(["cannon", 0, middle.x, middle.y, 4.0, Rules.Perks.color("konfetti")])
		for u in units:
			if u.side != side:
				_hurt(side, u, u.max_hp * Rules.Perks.CANNON_DAMAGE)


## Schaden mit Rüstung, Schild und Endspurt. Ergebnis: tatsächlich abgezogenes Leben samt Schild.
func _hurt(side: int, target: Unit, amount: float, from: Unit = null) -> float:
	if not target.alive():
		return 0.0
	amount *= 100.0 / (100.0 + target.armor) * (1.0 + maxf(0.0, time - RAGE_FROM) * RAGE_GROWTH)
	var absorbed := minf(target.shield, amount)
	target.shield -= absorbed
	var taken := minf(target.hp, amount - absorbed)
	target.hp -= taken
	target.mana = minf(MANA_MAX, target.mana + MANA_PER_HIT)
	dealt[side] += absorbed + taken
	if from:
		from.done += absorbed + taken
	if not target.alive():
		_fall(target)
	return absorbed + taken


func _fall(u: Unit) -> void:
	u.hp = 0.0
	if _perks[u.side].has("stehauf") and not _revived[u.side] and u.builder == 0:
		_revived[u.side] = true
		u.hp = u.max_hp * Rules.Perks.REVIVE
		_events.append(["revive", u.uid, u.pos.x, u.pos.y, 1.2, Rules.Perks.color("stehauf")])
		return
	_events.append(["fall", u.uid, u.pos.x, u.pos.y, 0.0, Color.WHITE])
	if u.type == "knallkopf":
		_explode(u)


## Knallkopf: Schaden an allen Gegnern ringsum, mit voller Mana und noch einmal beim Umfallen.
func _explode(u: Unit) -> void:
	var ab := Rules.signature(u.type)
	var radius := ab.radius * RADIUS_SCALE
	_events.append(["boom", u.uid, u.pos.x, u.pos.y, radius, ab.color])
	for other in units:
		if other.side != u.side and other.alive() and other.pos.distance_to(u.pos) <= radius + UNIT_RADIUS:
			_hurt(u.side, other, ab.damage * _power(u), u)


func _power(u: Unit) -> float:
	return ABILITY_SCALE * Rules.STAR_FACTOR[u.star - 1] * u.power


## Fähigkeiten, die nur Mongo-Taktik kennt. false = normal aus den Werten wirken (_cast).
func _cast_special(u: Unit) -> bool:
	var ab := Rules.signature(u.type)
	match u.type:
		"knallkopf":
			_explode(u)
		"volta":
			var victim: Unit = _targets.get(u.uid)
			var hit: Array[Unit] = []
			var points := PackedVector2Array([u.pos])
			var amount := ab.damage * _power(u)
			while victim and hit.size() <= CHAIN_JUMPS:
				hit.append(victim)
				points.append(victim.pos)
				_hurt(u.side, victim, amount, u)
				amount *= CHAIN_FADE
				var next: Unit = null
				for other in units:
					if other.side != u.side and other.alive() and not hit.has(other) and other.pos.distance_to(victim.pos) <= CHAIN_RANGE \
							and (next == null or other.pos.distance_to(victim.pos) < next.pos.distance_to(victim.pos)):
						next = other
				victim = next
			_events.append(["chain", u.uid, u.pos.x, u.pos.y, 0.6, ab.color, points])
		"angler":
			var far: Unit = null
			for other in units:
				if other.side != u.side and other.alive() \
						and (far == null or other.pos.distance_squared_to(u.pos) > far.pos.distance_squared_to(u.pos)):
					far = other
			if far == null:
				return true
			var from := far.pos
			var away := far.pos - u.pos
			far.pos = u.pos + (away.normalized() if away.length() > 0.01 else Vector2(0, 1)) * (UNIT_RADIUS * 2.0 + 0.2)
			far.stun = maxf(far.stun, ab.stun_time)
			_events.append(["hook", u.uid, far.pos.x, far.pos.y, 0.7, ab.color, PackedVector2Array([u.pos, from])])
			_hurt(u.side, far, ab.damage * _power(u), u)
		"tueftler":
			for robot in units:
				if robot.builder != u.uid or robot.side != u.side:
					continue
				if robot.alive():
					robot.damage *= ROBOT_UPGRADE
				else:
					robot.built = true
					robot.stun = 0.0
					robot.hen = 0.0
					robot.mana = 0.0
					robot.pos = u.pos + Vector2(0.0, -1.0 if u.side == 0 else 1.0)
				robot.hp = robot.max_hp
				_events.append(["build", u.uid, robot.pos.x, robot.pos.y, 0.9, ab.color])
		"gaukler":
			var best: Unit = null
			for other in units:
				if other.side != u.side and other.alive() and (best == null or _worth(other) - other.hen * 100.0 > _worth(best) - best.hen * 100.0):
					best = other
			if best == null:
				return true
			best.hen = ab.stun_time
			best.stun = maxf(best.stun, ab.stun_time)
			_events.append(["hen", u.uid, best.pos.x, best.pos.y, 0.9, ab.color])
			_hurt(u.side, best, ab.damage * _power(u), u)
		_:
			return false
	return true


## Die Fähigkeit (R) des Champions, auf das Brett übertragen.
func _cast(u: Unit) -> void:
	var ab := Rules.signature(u.type)
	var power := _power(u)
	u.mana = 0.0
	u.attacks += 1
	if _cast_special(u):
		return
	var center := u.pos
	var target: Unit = _targets.get(u.uid)
	var single: Unit = target
	if ab.targeting == AbilityDef.Targeting.UNIT and ab.target_allies:
		single = _weakest_ally(u)
		center = single.pos
	elif ab.targeting != AbilityDef.Targeting.SELF and target != null:
		center = target.pos
	if ab.is_jump() and target != null:
		var away := u.pos - target.pos
		u.pos = target.pos + (away.normalized() if away.length() > 0.01 else Vector2(0, 1)) * (UNIT_RADIUS * 2.0 + 0.1)
		center = u.pos
	var area := ab.targeting in [AbilityDef.Targeting.GROUND, AbilityDef.Targeting.SELF,
			AbilityDef.Targeting.BLINK, AbilityDef.Targeting.DASH] and ab.radius > 0.0
	var radius := ab.radius * RADIUS_SCALE
	_events.append(["cast", u.uid, center.x, center.y, radius if area else 0.6, ab.color])
	if ab.hits_enemies():
		var hit: Array[Unit] = []
		if area:
			for other in units:
				if other.side != u.side and other.alive() and other.pos.distance_to(center) <= radius + UNIT_RADIUS:
					hit.append(other)
		elif single != null and single.side != u.side and single.alive():
			hit.append(single)
			if ab.pierce: # durchschlägt: auch wer direkt dahinter steht
				for other in units:
					if other != single and other.side != u.side and other.alive() and other.pos.distance_to(single.pos) <= CELL:
						hit.append(other)
		for victim in hit:
			var amount := ab.damage * power
			if ab.execute_below > 0.0 and victim.hp / victim.max_hp < ab.execute_below:
				amount *= 1.0 + ab.execute_bonus
			_hurt(u.side, victim, amount, u)
			victim.stun = maxf(victim.stun, ab.stun_time)
			victim.root = maxf(victim.root, ab.root_time)
			if ab.slow_time > 0.0:
				victim.slow = maxf(victim.slow, ab.slow_time)
				victim.slow_factor = ab.slow_factor
			if ab.knockback > 0.0:
				var away := victim.pos - center
				if away.length() > 0.01:
					victim.pos += away.normalized() * ab.knockback * 0.4
	if ab.helps_allies():
		var friends: Array[Unit] = []
		if area:
			for other in units:
				if other.side == u.side and other.alive() and other.pos.distance_to(center) <= radius + UNIT_RADIUS:
					friends.append(other)
		else:
			friends.append(single if single != null and single.side == u.side else u)
		for friend in friends:
			friend.hp = minf(friend.max_hp, friend.hp + (ab.heal + ab.hot_per_second * ab.hot_time) * power * HEAL_SCALE)
			friend.shield += ab.ally_shield * power
			if ab.haste_time > 0.0:
				friend.haste = maxf(friend.haste, ab.haste_time)
				friend.haste_factor = ab.haste_factor
			if u.type == "trommler":
				friend.buff = maxf(friend.buff, ab.haste_time)
				friend.buff_attack_speed = maxf(friend.buff_attack_speed, DRUM_SPEED)
	if ab.has_self_buff():
		u.shield += ab.self_shield * u.max_hp
		u.buff = maxf(u.buff, ab.buff_time)
		u.buff_attack_speed = maxf(u.buff_attack_speed, ab.self_attack_speed)
		u.buff_lifesteal = maxf(u.buff_lifesteal, ab.self_lifesteal)


func _weakest_ally(u: Unit) -> Unit:
	var best := u
	for other in units:
		if other.side == u.side and other.alive() and other.hp / other.max_hp < best.hp / best.max_hp:
			best = other
	return best


## Zustand aller Einheiten (Reihenfolge wie units) für die Clients.
func pack() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for u in units:
		var target: Unit = _targets.get(u.uid)
		out.append_array([u.pos.x, u.pos.y, u.hp / u.max_hp, minf(1.0, u.shield / u.max_hp), u.mana / MANA_MAX,
				float(_state_of(u)), float(u.attacks), float(target.index if target and target.alive() else -1), u.done])
	return out


func _state_of(u: Unit) -> State:
	if not u.alive():
		return State.DEAD if u.built else State.WAITING
	if u.hen > 0.0:
		return State.HEN
	return State.STUNNED if u.stun > 0.0 else State.ALIVE


## Aufstellung für die Clients: [[uid, Seite, Typ, Stern, riesig, volles Leben], …] (Reihenfolge wie pack()).
func roster() -> Array:
	return units.map(func(u: Unit) -> Array: return [u.uid, u.side, u.type, u.star, u.giant, roundi(u.max_hp)])


## Wer auf einer Seite am meisten Schaden gemacht hat: [Typ, Stern, Schaden] oder leer.
func best_unit(side: int) -> Array:
	var best: Unit = null
	for u in units:
		if u.side == side and u.done > 0.0 and (best == null or u.done > best.done):
			best = u
	return [best.type, best.star, roundi(best.done)] if best else []


func take_events() -> Array:
	var result := _events
	_events = []
	return result
