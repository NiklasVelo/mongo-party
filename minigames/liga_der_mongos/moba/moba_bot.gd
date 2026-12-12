extends RefCounted
## Bot-Logik für Testläufe (--bot). Spielt grob wie ein Mensch: bleibt hinter den eigenen Vasallen,
## kämpft gegen Champions und Vasallen in der Nähe, greift den Turm nur an, wenn eigene Vasallen
## ihn ablenken (Turm nicht blind tanken), geht danach auf den Kern, holt Heilpakete und zieht
## sich bei wenig Leben in die Basis zurück (dort heilt es). Nutzt dieselben Befehle wie die
## Maus (local_move_to, local_cast, local_attack_unit) und folgt der Champion-Beschreibung:
## Jede Fähigkeit wird nach ihrer Zielart und Wirkung eingesetzt (siehe _try_ability), neue
## Champions brauchen also keine eigene Bot-Logik. Große Fähigkeiten (Abklingzeit ab 30 s) nur gegen Champions.

const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")
const MobaUnit := preload("res://minigames/liga_der_mongos/moba/moba_unit.gd")

const THINK_INTERVAL := 0.2
const RETREAT_BELOW := 0.35
const RECOVER_ABOVE := 0.85
const FIGHT_RANGE := 9.0
## So viele eigene Vasallen müssen am gegnerischen Turm sein, damit der Bot hineingeht.
const COVER_MINIONS := 1
const COVER_RADIUS := 7.0
const TOWER_MARGIN := 1.2
## Fähigkeiten mit mindestens dieser Abklingzeit sind „groß“: nicht an Vasallen verschwenden.
const BIG_COOLDOWN := 30.0
## Unter diesem Lebensanteil gilt ein Verbündeter als heilbedürftig.
const HURT_BELOW := 0.6
## Kommt ein Gegner-Champion so lange nicht voran (z. B. weil sein Team ihn heilt und schützt),
## lässt der Bot ihn eine Weile in Ruhe und greift Vasallen und Bauwerke an.
const STALL_TIME := 6.0
const STALL_PROGRESS := 0.12
const STALL_PAUSE := 10.0

var _arena: Node3D
var _id := 0
var _timer := 0.0
var _retreating := false
var _goal := Vector3(INF, 0.0, INF)
var _focus_id := 0
var _focus_since := 0.0
var _focus_hp := 0.0
var _ignore_champions_until := 0.0


func _init(arena: Node3D, id: int) -> void:
	_arena = arena
	_id = id


func think(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = THINK_INTERVAL + randf() * 0.1
	var me: MobaUnit = _arena.units.get(_id)
	var avatar: PlayerAvatar = _arena.avatars.local_avatar
	if me == null or me.def == null or not me.alive or avatar == null:
		return
	var here := avatar.global_position
	var health: float = me.hp / me.max_hp
	if health < RETREAT_BELOW:
		_retreating = true
	elif health > RECOVER_ABOVE:
		_retreating = false
	var enemy_tower: MobaUnit = _arena.towers.get(1 - me.team)
	var cover := _has_cover(me, enemy_tower) and health > 0.5
	if _try_support(me, here):
		return
	if _retreating:
		_retreat(me, here)
		return
	# unter dem gegnerischen Turm ohne Deckung: sofort raus
	if enemy_tower and enemy_tower.alive and _in_tower_range(here, enemy_tower, 0.0) and not cover:
		_go(_safe_point(me, enemy_tower))
		return
	# Heilpaket, wenn angeschlagen
	if health < 0.65:
		var pack := _nearest_pack(here, enemy_tower)
		if pack != Vector3.INF:
			_go(pack)
			return
	var target := _pick_target(me, here, enemy_tower, cover)
	target = _check_stall(target, me, here, enemy_tower, cover)
	if target == null:
		_advance(me, here, enemy_tower, cover)
		return
	var target_pos: Vector3 = _arena.pos_of(target.id)
	var gap := Vector2(here.x - target_pos.x, here.z - target_pos.z).length() - target.radius
	for slot in [3, 1, 0, 2]:
		if _try_ability(slot, me, here, target, target_pos, gap):
			break
	_arena.local_attack_unit(target.id)


## Setzt Fähigkeit slot ein, wenn sie bereit ist und zur Lage passt. True, wenn gewirkt wurde.
func _try_ability(slot: int, me: MobaUnit, here: Vector3, target: MobaUnit, target_pos: Vector3, gap: float) -> bool:
	var ability: AbilityDef = me.def.abilities[slot]
	if me.cd_left[slot] > 0.0 or not me.alive:
		return false
	var big: bool = ability.cooldown >= BIG_COOLDOWN
	var champion_target: bool = target.kind == MobaUnit.Kind.CHAMPION
	if big and not champion_target:
		return false
	var cast_at := target_pos
	match ability.targeting:
		AbilityDef.Targeting.DIRECTION:
			if gap > ability.range * 0.9:
				return false
		AbilityDef.Targeting.GROUND:
			if ability.helps_allies() and not ability.hits_enemies():
				return false # Hilfszauber: siehe _try_support
			if gap > ability.range * 0.9:
				return false
			if not champion_target and _count_enemy_minions_near(me, target_pos) < 2:
				return false
		AbilityDef.Targeting.SELF:
			if ability.hits_enemies():
				var near := _count_enemies_within(me, here, ability.radius * 0.9)
				if near[0] == 0 and (big or near[1] < 2):
					return false
				cast_at = here
			elif ability.has_self_buff() and not ability.helps_allies():
				# Schilde und Schub nur im Kampf gegen einen Champion in der Nähe
				if not champion_target or gap > me.def.attack_range + 3.0:
					return false
				if ability.self_lifesteal > 0.0 or ability.self_shield > 0.0:
					if me.hp / me.max_hp > 0.85 and champion_target and target.hp / target.max_hp > 0.5:
						return false
				cast_at = here
			else:
				return false
		AbilityDef.Targeting.UNIT:
			if ability.target_allies:
				return false # siehe _try_support
			if gap > ability.range:
				return false
			if ability.execute_below > 0.0 and target.hp / target.max_hp > ability.execute_below + 0.1:
				return false # den Richtspruch erst, wenn das Ziel angeschlagen ist
		AbilityDef.Targeting.BLINK, AbilityDef.Targeting.DASH:
			# nur Sprünge mit Wirkung zum Angriff; reine Fluchtsprünge siehe _retreat
			if not ability.hits_enemies() or not champion_target or gap < 3.0 or gap > ability.range * 0.9:
				return false
	_arena.local_cast(slot, cast_at)
	return true


## Zauber für das Team (Heilung, Schild, Schub): unabhängig davon, wen der Bot angreift.
func _try_support(me: MobaUnit, here: Vector3) -> bool:
	for slot in 4:
		var ability: AbilityDef = me.def.abilities[slot]
		if me.cd_left[slot] > 0.0 or not ability.helps_allies():
			continue
		var hurt: MobaUnit = null
		var hurt_fraction := INF
		var allies := 0
		for unit: MobaUnit in _arena.champions():
			if unit.team != me.team or not unit.alive or unit.left:
				continue
			var gap: float = Vector2(here.x - _arena.pos_of(unit.id).x, here.z - _arena.pos_of(unit.id).z).length()
			if gap > ability.range:
				continue
			if gap <= maxf(ability.radius, 1.0):
				allies += 1
			var fraction: float = unit.hp / unit.max_hp
			if fraction < HURT_BELOW and fraction < hurt_fraction:
				hurt = unit
				hurt_fraction = fraction
		var enemy_near := _count_enemy_champions_within(me, here, 14.0) > 0
		if ability.targeting == AbilityDef.Targeting.UNIT:
			if hurt:
				_arena.local_cast(slot, _arena.pos_of(hurt.id))
				return true
		elif enemy_near and (hurt != null or allies >= 2):
			_arena.local_cast(slot, here)
			return true
	return false


## [Champions, Vasallen] der Gegner im Umkreis radius um pos.
func _count_enemies_within(me: MobaUnit, pos: Vector3, radius: float) -> Array[int]:
	var result: Array[int] = [0, 0]
	for unit: MobaUnit in _arena.units.values():
		if unit.team == me.team or not _arena.is_targetable(unit) or unit.is_structure():
			continue
		var at: Vector3 = _arena.pos_of(unit.id)
		if Vector2(pos.x - at.x, pos.z - at.z).length() - unit.radius <= radius:
			result[0 if unit.kind == MobaUnit.Kind.CHAMPION else 1] += 1
	return result


func _count_enemy_champions_within(me: MobaUnit, pos: Vector3, radius: float) -> int:
	return _count_enemies_within(me, pos, radius)[0]


## Merkt sich, wie weit der Bot gegen denselben Champion kommt; ohne Fortschritt wird er ignoriert.
func _check_stall(target: MobaUnit, me: MobaUnit, here: Vector3, enemy_tower: MobaUnit, cover: bool) -> MobaUnit:
	var now := Time.get_ticks_msec() / 1000.0
	if target == null or target.kind != MobaUnit.Kind.CHAMPION:
		_focus_id = 0
		return target
	if target.id != _focus_id:
		_focus_id = target.id
		_focus_since = now
		_focus_hp = target.hp
		return target
	if target.hp < _focus_hp - target.max_hp * STALL_PROGRESS:
		_focus_since = now # kommt voran
		_focus_hp = target.hp
	elif now - _focus_since > STALL_TIME:
		_ignore_champions_until = now + STALL_PAUSE
		_focus_id = 0
		return _pick_target(me, here, enemy_tower, cover)
	return target


func _pick_target(me: MobaUnit, here: Vector3, enemy_tower: MobaUnit, cover: bool) -> MobaUnit:
	var best_champion: MobaUnit = null
	var best_minion: MobaUnit = null
	var champion_gap := INF
	var minion_gap := INF
	for unit: MobaUnit in _arena.units.values():
		if unit.team == me.team or not _arena.is_targetable(unit) or unit.kind == MobaUnit.Kind.TOWER or unit.kind == MobaUnit.Kind.CORE:
			continue
		var pos: Vector3 = _arena.pos_of(unit.id)
		var gap := Vector2(here.x - pos.x, here.z - pos.z).length() - unit.radius
		if gap > FIGHT_RANGE:
			continue
		if enemy_tower and enemy_tower.alive and not cover and _in_tower_range(pos, enemy_tower, 0.0):
			continue # nicht in den Turm hineinjagen
		if unit.kind == MobaUnit.Kind.CHAMPION and Time.get_ticks_msec() / 1000.0 < _ignore_champions_until:
			continue
		if unit.kind == MobaUnit.Kind.CHAMPION and gap < champion_gap:
			best_champion = unit
			champion_gap = gap
		elif unit.kind == MobaUnit.Kind.MINION and gap < minion_gap:
			best_minion = unit
			minion_gap = gap
	if best_champion:
		return best_champion
	# Ist der Weg frei (Deckung oder schwacher Turm), geht es auf das Bauwerk; nur Vasallen, die
	# schon dicht dran sind, werden vorher erledigt.
	if cover and best_minion and minion_gap > 3.0:
		var next_building := _next_building(me)
		if next_building:
			return next_building
	if best_minion:
		return best_minion
	var building := _next_building(me)
	return building if cover or building == null or building.kind == MobaUnit.Kind.CORE else null


## Das nächste gegnerische Bauwerk, das man angreifen kann: erst der Turm, dann der Kern.
func _next_building(me: MobaUnit) -> MobaUnit:
	var tower: MobaUnit = _arena.towers.get(1 - me.team)
	if tower and tower.alive:
		return tower
	var core: MobaUnit = _arena.cores.get(1 - me.team)
	if core and _arena.is_targetable(core):
		return core
	return null


## Darf der Bot in die Reichweite des gegnerischen Turms? Ja, wenn eigene Vasallen ihn ablenken
## oder wenn das Team den Turm schneller zerstört, als er den Bot besiegt (angeschlagener Turm).
func _has_cover(me: MobaUnit, enemy_tower: MobaUnit) -> bool:
	if enemy_tower == null or not enemy_tower.alive:
		return true
	var count := 0
	for unit: MobaUnit in _arena.units.values():
		if unit.kind == MobaUnit.Kind.MINION and unit.team == me.team and unit.alive \
				and Vector2(unit.pos.x - enemy_tower.pos.x, unit.pos.z - enemy_tower.pos.z).length() < COVER_RADIUS:
			count += 1
	if count >= COVER_MINIONS:
		return true
	var team_dps := 0.0
	for unit: MobaUnit in _arena.champions():
		if unit.team == me.team and unit.alive and unit.def:
			team_dps += unit.def.attack_damage * unit.damage_scale / unit.def.attack_interval
	team_dps *= 100.0 / (100.0 + enemy_tower.armor)
	var tower_dps: float = enemy_tower.attack_damage / enemy_tower.attack_interval * 100.0 / (100.0 + me.armor)
	return team_dps > 0.0 and enemy_tower.hp / team_dps < 0.6 * me.hp / tower_dps


func _in_tower_range(pos: Vector3, tower: MobaUnit, extra: float) -> bool:
	return Vector2(pos.x - tower.pos.x, pos.z - tower.pos.z).length() - 0.6 < tower.attack_range + TOWER_MARGIN + extra


## Wo der Bot außerhalb der Reichweite des Turms wartet (auf der eigenen Seite).
func _safe_point(me: MobaUnit, tower: MobaUnit) -> Vector3:
	var back := -1.0 if tower.pos.x > 0.0 else 1.0
	return Vector3(tower.pos.x + back * (tower.attack_range + TOWER_MARGIN + 1.5), 0.0, 0.0)


func _advance(me: MobaUnit, here: Vector3, enemy_tower: MobaUnit, cover: bool) -> void:
	var forward := 1.0 if me.team == 0 else -1.0
	# hinter dem vordersten eigenen Vasallen bleiben
	var goal_x := 0.0
	var best := -INF
	for unit: MobaUnit in _arena.units.values():
		if unit.kind == MobaUnit.Kind.MINION and unit.team == me.team and unit.alive:
			best = maxf(best, unit.pos.x * forward)
	if best == -INF:
		var own_tower: MobaUnit = _arena.towers.get(me.team)
		goal_x = (own_tower.pos.x if own_tower else _arena.spawns[me.team][0].x) * 1.0
	else:
		goal_x = (best - 1.5) * forward
	var goal := Vector3(goal_x, 0.0, 0.0)
	if enemy_tower and enemy_tower.alive and not cover and _in_tower_range(goal, enemy_tower, 0.0):
		goal = _safe_point(me, enemy_tower)
	_go(goal)


func _retreat(me: MobaUnit, here: Vector3) -> void:
	var home: Vector3 = _arena.spawns[me.team][0]
	_go(home)
	var enemy: MobaUnit = null
	var best := INF
	for unit: MobaUnit in _arena.units.values():
		if unit.team != me.team and unit.kind == MobaUnit.Kind.CHAMPION and unit.alive:
			var d: float = Vector2(here.x - _arena.pos_of(unit.id).x, here.z - _arena.pos_of(unit.id).z).length()
			if d < best:
				best = d
				enemy = unit
	for slot in 4:
		var ability: AbilityDef = me.def.abilities[slot]
		if me.cd_left[slot] > 0.0:
			continue
		if ability.is_jump() and not ability.hits_enemies():
			_arena.local_cast(slot, here + (home - here).normalized() * ability.range)
			return
		if enemy and ability.targeting == AbilityDef.Targeting.GROUND and ability.hits_enemies() and best < ability.range * 0.8:
			_arena.local_cast(slot, _arena.pos_of(enemy.id))
			return
		# Schutz und Betäubung auf der Flucht
		if ability.targeting == AbilityDef.Targeting.SELF and (ability.self_shield > 0.0
				or (ability.stun_time > 0.0 and enemy != null and best < ability.radius)):
			_arena.local_cast(slot, here)
			return


func _nearest_pack(here: Vector3, enemy_tower: MobaUnit) -> Vector3:
	var best := Vector3.INF
	var best_distance := 16.0
	if _arena.lane == null:
		return best
	for pack: Dictionary in _arena.lane.packs:
		if not pack["active"]:
			continue
		var d := Vector2(here.x - pack["pos"].x, here.z - pack["pos"].z).length()
		if d < best_distance and not (enemy_tower and enemy_tower.alive and _in_tower_range(pack["pos"], enemy_tower, 0.0)):
			best_distance = d
			best = pack["pos"]
	return best


func _count_enemy_minions_near(me: MobaUnit, pos: Vector3) -> int:
	var count := 0
	for unit: MobaUnit in _arena.units.values():
		if unit.kind == MobaUnit.Kind.MINION and unit.team != me.team and unit.alive \
				and Vector2(unit.pos.x - pos.x, unit.pos.z - pos.z).length() < 3.0:
			count += 1
	return count


func _go(goal: Vector3) -> void:
	if Vector2(goal.x - _goal.x, goal.z - _goal.z).length() < 1.5 and _arena.mover.is_moving():
		return
	_goal = goal
	_arena.local_move_to(goal)
