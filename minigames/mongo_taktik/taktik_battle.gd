extends RefCounted
## Ein automatischer Kampf zweier Mannschaften (nur Server). Läuft in festen Schritten (TICK),
## ohne Zufall: Jede Einheit geht auf den nächsten Gegner zu, greift an, sobald er in Reichweite
## ist, und wirkt mit voller Mana ihre stärkste Fähigkeit aus der Liga der Mongos.
##
## Koordinaten (x, z) in Metern auf dem Brett: Seite 0 steht bei z > 0, Seite 1 gespiegelt bei z < 0.
## Die Clients bekommen pro Schritt pack() und zeigen das an.

const Rules := preload("res://minigames/mongo_taktik/taktik_rules.gd")
const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")

const TICK := 0.1
## Länger dauert kein Kampf; danach gewinnt, wer anteilig mehr Leben übrig hat.
const TIME_LIMIT := 25.0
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
## Werte pro Einheit in pack(): x, z, Leben (Anteil), Schild (Anteil), Mana (Anteil), Zustand, Angriffe
const PACK := 7
enum State { ALIVE, DEAD, STUNNED }


class Unit:
	var uid := 0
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


## sides: zwei Listen [[uid, Typ, Stern, Spalte, Reihe], …] aus Rules.board_units().
func _init(side_a: Array, side_b: Array) -> void:
	for side in 2:
		for entry: Array in [side_a, side_b][side]:
			units.append(_make_unit(entry, side))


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
			if u.side == side:
				total += u.max_hp
				left += maxf(u.hp, 0.0)
		share[side] = left / maxf(total, 1.0)
	if absf(share[0] - share[1]) < 0.001:
		return 2
	return 0 if share[0] > share[1] else 1


func step() -> void:
	if is_done():
		return
	time += TICK
	for u in units:
		if not u.alive():
			continue
		_tick_timers(u)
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
	for key in ["stun", "root", "slow", "haste", "buff"]:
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
	var done := _hurt(u, target, u.damage)
	if u.buff_lifesteal > 0.0:
		u.hp = minf(u.max_hp, u.hp + done * u.buff_lifesteal)


## Schaden mit Rüstung und Schild. Ergebnis: tatsächlich abgezogenes Leben samt Schild.
func _hurt(from: Unit, target: Unit, amount: float) -> float:
	if not target.alive():
		return 0.0
	amount *= 100.0 / (100.0 + target.armor)
	var absorbed := minf(target.shield, amount)
	target.shield -= absorbed
	var taken := minf(target.hp, amount - absorbed)
	target.hp -= taken
	target.mana = minf(MANA_MAX, target.mana + MANA_PER_HIT)
	dealt[from.side] += absorbed + taken
	if not target.alive():
		target.hp = 0.0
		_events.append(["fall", target.uid, target.pos.x, target.pos.y, 0.0, Color.WHITE])
	return absorbed + taken


## Die Fähigkeit (R) des Champions, auf das Brett übertragen.
func _cast(u: Unit) -> void:
	var ab := Rules.signature(u.type)
	var power: float = ABILITY_SCALE * Rules.STAR_FACTOR[u.star - 1]
	u.mana = 0.0
	u.attacks += 1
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
			_hurt(u, victim, amount)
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
			friend.hp = minf(friend.max_hp, friend.hp + (ab.heal + ab.hot_per_second * ab.hot_time) * power)
			friend.shield += ab.ally_shield * power
			if ab.haste_time > 0.0:
				friend.haste = maxf(friend.haste, ab.haste_time)
				friend.haste_factor = ab.haste_factor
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
		var state := State.DEAD if not u.alive() else (State.STUNNED if u.stun > 0.0 else State.ALIVE)
		out.append_array([u.pos.x, u.pos.y, u.hp / u.max_hp, minf(1.0, u.shield / u.max_hp), u.mana / MANA_MAX,
				float(state), float(u.attacks)])
	return out


## Aufstellung für die Clients: [[uid, Seite, Typ, Stern], …] (Reihenfolge wie pack()).
func roster() -> Array:
	return units.map(func(u: Unit) -> Array: return [u.uid, u.side, u.type, u.star])


func take_events() -> Array:
	var result := _events
	_events = []
	return result
