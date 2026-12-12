extends RefCounted
## Einfache Bot-Logik für Testläufe (--bot): geht auf den nächsten Gegner zu, wirkt Fähigkeiten,
## sobald sie bereit sind und ein Ziel in Reichweite ist, und zieht sich bei wenig Leben zur
## eigenen Basis zurück. Nutzt dieselben Befehle wie die Maus (local_move_to, local_cast …) und
## folgt der Champion-Beschreibung, funktioniert also für jeden neuen Champion.

const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")

const THINK_INTERVAL := 0.2
const RETREAT_BELOW := 0.3
const RECOVER_ABOVE := 0.7

var _arena: Node3D
var _id := 0
var _timer := 0.0
var _retreating := false


func _init(arena: Node3D, id: int) -> void:
	_arena = arena
	_id = id


func think(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = THINK_INTERVAL + randf() * 0.1
	var me = _arena.units.get(_id)
	var avatar: PlayerAvatar = _arena.avatars.local_avatar
	if me == null or me.def == null or not me.alive or avatar == null:
		return
	var here := avatar.global_position
	var enemy = _nearest_enemy(me, here)
	var health: float = me.hp / me.max_hp
	if health < RETREAT_BELOW:
		_retreating = true
	elif health > RECOVER_ABOVE:
		_retreating = false
	if _retreating and enemy:
		var home: Vector3 = _arena.spawns[me.team][0]
		_flee(me, here, home, enemy)
		return
	if enemy == null:
		_arena.local_move_to(Vector3.ZERO)
		return
	var enemy_pos: Vector3 = _arena.pos_of(enemy.id)
	var distance := Vector2(here.x - enemy_pos.x, here.z - enemy_pos.z).length()
	for slot in [3, 1, 0]:
		var ability: AbilityDef = me.def.abilities[slot]
		if me.cd_left[slot] <= 0.0 and distance <= ability.range * 0.9:
			_arena.local_cast(slot, enemy_pos)
	_arena.local_attack_unit(enemy.id)


func _flee(me, here: Vector3, home: Vector3, enemy) -> void:
	_arena.local_move_to(home)
	# Funkensprung (oder ähnlich) zur Basis, sobald bereit
	for slot in 4:
		var ability: AbilityDef = me.def.abilities[slot]
		if ability.targeting == AbilityDef.Targeting.BLINK and me.cd_left[slot] <= 0.0:
			_arena.local_cast(slot, here + (home - here).normalized() * ability.range)
			return
		if ability.targeting == AbilityDef.Targeting.GROUND and me.cd_left[slot] <= 0.0 \
				and Vector2(here.x - _arena.pos_of(enemy.id).x, here.z - _arena.pos_of(enemy.id).z).length() < ability.range * 0.8:
			_arena.local_cast(slot, _arena.pos_of(enemy.id))


func _nearest_enemy(me, here: Vector3):
	var best = null
	var best_distance := INF
	for unit in _arena.units.values():
		if unit.team == me.team or not unit.alive:
			continue
		var pos: Vector3 = _arena.pos_of(unit.id)
		var distance := Vector2(here.x - pos.x, here.z - pos.z).length()
		if distance < best_distance:
			best_distance = distance
			best = unit
	return best
