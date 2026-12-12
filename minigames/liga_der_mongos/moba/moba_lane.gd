extends RefCounted
## Server-Logik der Bahn (nur der Server ruft tick() auf): Vasallenwellen und ihre Wegfindung,
## Turmschüsse, Heilung in der Basis und Heilpakete. Schaden läuft immer über
## MobaArena.server_damage; die Clients bekommen Ereignisse und glätten die Vasallen selbst
## (StateBuffer, siehe moba_lane_view.gd).

const MobaUnit := preload("res://minigames/liga_der_mongos/moba/moba_unit.gd")

const FIRST_WAVE := 4.0
const WAVE_INTERVAL := 14.0
const WAVE_SIZE := 3
## Jede Welle ist so viel stärker (Leben und Schaden), bis MAX_SCALE.
const SCALE_PER_WAVE := 0.05
const MAX_SCALE := 1.8
## Ein Vasall greift Gegner in dieser Entfernung (Rand zu Rand) an.
const AGGRO := 5.0
const MINION_SPACING := 0.75
const STATE_INTERVAL := 0.1
## Wer einen Champion angreift, ist für den Turm so lange ein Ziel.
const TOWER_AGGRO_TIME := 3.0
## Heilung in der eigenen Basis (Anteil der Lebenspunkte je Sekunde) und ihr Radius um den Kern.
const BASE_HEAL_RADIUS := 6.5
const BASE_HEAL_RATE := 0.12
const PACK_HEAL := 0.35
const PACK_RADIUS := 1.4
const PACK_RESPAWN := 25.0
const FIRST_MINION_ID := -100

var arena: Node3D
var lane: Array[Vector3] = []
## Heilpakete: [{pos, active, back_at}]
var packs: Array = []
var _next_wave := FIRST_WAVE
var _waves := 0
var _next_minion_id := FIRST_MINION_ID
var _state_timer := 0.0
## Champion-ID -> Zeit (Arena), bis zu der er für den Turm ein Ziel ist.
var _aggro_until: Dictionary = {}


func setup(p_arena: Node3D, p_lane: Array[Vector3], pack_points: Array[Vector3]) -> void:
	arena = p_arena
	lane = p_lane
	for point in pack_points:
		packs.append({ "pos": point, "active": true, "back_at": 0.0 })


func pack_points() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for pack in packs:
		result.append(pack["pos"])
	return result


## Ein Champion hat einen Champion getroffen: sein Turm-Ziel-Status.
func note_champion_attack(attacker_id: int, time: float) -> void:
	_aggro_until[attacker_id] = time + TOWER_AGGRO_TIME


func tick(delta: float, time: float) -> void:
	if time >= _next_wave:
		_next_wave += WAVE_INTERVAL
		_spawn_wave()
	for unit: MobaUnit in arena.units.values():
		if not unit.alive:
			continue
		match unit.kind:
			MobaUnit.Kind.MINION:
				_tick_minion(unit, delta, time)
			MobaUnit.Kind.TOWER:
				_tick_tower(unit, time)
	_tick_base_heal(delta)
	_tick_packs(time)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_state_timer = STATE_INTERVAL
		_send_states()


# --- Vasallen ------------------------------------------------------------------------------

func _spawn_wave() -> void:
	var scale := minf(MAX_SCALE, 1.0 + SCALE_PER_WAVE * _waves)
	_waves += 1
	var entries: Array = []
	for team in 2:
		for i in WAVE_SIZE:
			var base: Vector3 = lane[0] if team == 0 else lane[-1]
			var away := -1.0 if team == 0 else 1.0
			var at := Vector3(base.x + away * i * 0.9, 0.0, base.z + (i - (WAVE_SIZE - 1) * 0.5) * 1.1)
			var unit: MobaUnit = MobaUnit.make_minion(_next_minion_id, team, at, scale)
			_next_minion_id -= 1
			unit.lane_index = 1 # nächster Wegpunkt (die Bahn der Mannschaft, siehe _lane_point)
			arena.units[unit.id] = unit
			entries.append([unit.id, team, at.x, at.z, scale])
	arena.server_minions_spawned(entries)


## Wegpunkt i der Bahn aus Sicht eines Teams (Team 1 läuft rückwärts).
func _lane_point(team: int, index: int) -> Vector3:
	var i := clampi(index, 0, lane.size() - 1)
	return lane[i] if team == 0 else lane[lane.size() - 1 - i]


func _tick_minion(m: MobaUnit, delta: float, time: float) -> void:
	var target: MobaUnit = _pick_target(m, AGGRO)
	if target:
		var target_pos: Vector3 = arena.pos_of(target.id)
		var gap := _flat(m.pos, target_pos) - target.radius - m.radius
		m.yaw = atan2(target_pos.x - m.pos.x, target_pos.z - m.pos.z)
		if gap <= m.attack_range:
			if m.attack_ready <= time:
				m.attack_ready = time + m.attack_interval
				arena.server_unit_attack(m, target)
			return
		_step(m, target_pos, delta, true)
		return
	var goal := _lane_point(m.team, m.lane_index)
	if _flat(m.pos, goal) < 0.8 and m.lane_index < lane.size() - 1:
		m.lane_index += 1
		goal = _lane_point(m.team, m.lane_index)
	_step(m, goal, delta, false)


func _step(m: MobaUnit, to: Vector3, delta: float, avoid_walls: bool) -> void:
	var dir := Vector3(to.x - m.pos.x, 0.0, to.z - m.pos.z)
	if dir.length() > 0.05:
		dir = dir.normalized()
		m.yaw = atan2(dir.x, dir.z)
		var next: Vector3 = m.pos + dir * m.move_speed * delta
		if avoid_walls and arena.pathing.is_solid_at(next) and not arena.pathing.is_solid_at(m.pos):
			var along_x := Vector3(next.x, 0.0, m.pos.z)
			var along_z := Vector3(m.pos.x, 0.0, next.z)
			if not arena.pathing.is_solid_at(along_x):
				next = along_x
			elif not arena.pathing.is_solid_at(along_z):
				next = along_z
			else:
				next = m.pos
		m.pos = next
	# Abstand zu Mitstreitern halten, damit sie sich nicht stapeln
	for other: MobaUnit in arena.units.values():
		if other == m or other.kind != MobaUnit.Kind.MINION or not other.alive:
			continue
		var offset := Vector3(m.pos.x - other.pos.x, 0.0, m.pos.z - other.pos.z)
		var distance := offset.length()
		if distance < MINION_SPACING:
			if distance < 0.01:
				offset = Vector3(1.0 if m.id % 2 == 0 else -1.0, 0.0, 0.3)
				distance = 1.0
			m.pos += offset / distance * (MINION_SPACING - distance) * 0.5


## Nächster Gegner in Reichweite (Rand zu Rand): Vasallen vor Champions vor Bauwerken.
func _pick_target(m: MobaUnit, reach: float) -> MobaUnit:
	var best: MobaUnit = null
	var best_score := INF
	for other: MobaUnit in arena.units.values():
		if other.team == m.team or not arena.is_targetable(other):
			continue
		var gap := _flat(m.pos, arena.pos_of(other.id)) - other.radius
		if gap > reach:
			continue
		var priority := 0.0 if other.kind == MobaUnit.Kind.MINION else (4.0 if other.kind == MobaUnit.Kind.CHAMPION else 8.0)
		if gap + priority < best_score:
			best_score = gap + priority
			best = other
	return best


# --- Türme ----------------------------------------------------------------------------------

## Der Turm schießt auf Vasallen; auf einen Champion nur, wenn kein Vasall in Reichweite ist
## oder dieser Champion gerade einen Champion angegriffen hat.
func _tick_tower(tower: MobaUnit, time: float) -> void:
	if tower.attack_ready > time:
		return
	var minion: MobaUnit = null
	var minion_gap := INF
	var champion: MobaUnit = null
	var champion_gap := INF
	var provoker: MobaUnit = null
	for other: MobaUnit in arena.units.values():
		if other.team == tower.team or not other.alive or other.left:
			continue
		var gap := _flat(tower.pos, arena.pos_of(other.id)) - other.radius
		if gap > tower.attack_range:
			continue
		if other.kind == MobaUnit.Kind.MINION and gap < minion_gap:
			minion = other
			minion_gap = gap
		elif other.kind == MobaUnit.Kind.CHAMPION:
			if gap < champion_gap:
				champion = other
				champion_gap = gap
			if _aggro_until.get(other.id, 0.0) > time:
				provoker = other
	var target: MobaUnit = provoker if provoker else (minion if minion else champion)
	if target == null:
		return
	tower.attack_ready = time + tower.attack_interval
	arena.server_unit_attack(tower, target)


# --- Heilung --------------------------------------------------------------------------------

func _tick_base_heal(delta: float) -> void:
	var cores: Array = arena.units.values().filter(func(u: MobaUnit) -> bool: return u.kind == MobaUnit.Kind.CORE)
	for unit: MobaUnit in arena.units.values():
		if unit.kind != MobaUnit.Kind.CHAMPION or not unit.alive or unit.hp >= unit.max_hp:
			continue
		for core: MobaUnit in cores:
			if core.team == unit.team and _flat(arena.pos_of(unit.id), core.pos) <= BASE_HEAL_RADIUS:
				unit.hp = minf(unit.max_hp, unit.hp + unit.max_hp * BASE_HEAL_RATE * delta)


func _tick_packs(time: float) -> void:
	for i in packs.size():
		var pack: Dictionary = packs[i]
		if not pack["active"]:
			if time >= pack["back_at"]:
				pack["active"] = true
				arena.server_pack_changed(i, true, 0)
			continue
		for unit: MobaUnit in arena.units.values():
			if unit.kind != MobaUnit.Kind.CHAMPION or not unit.alive or unit.hp >= unit.max_hp:
				continue
			if _flat(arena.pos_of(unit.id), pack["pos"]) <= PACK_RADIUS:
				unit.hp = minf(unit.max_hp, unit.hp + unit.max_hp * PACK_HEAL)
				pack["active"] = false
				pack["back_at"] = time + PACK_RESPAWN
				arena.server_pack_changed(i, false, unit.id)
				break


# --- Abgleich -------------------------------------------------------------------------------

func _send_states() -> void:
	var states := {}
	for unit: MobaUnit in arena.units.values():
		if unit.kind == MobaUnit.Kind.MINION and unit.alive:
			states[unit.id] = [unit.pos.x, unit.pos.z, unit.yaw]
	if not states.is_empty():
		arena.server_send_minion_states(states)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
