extends RefCounted
## MOBA-Steuerung am Controller (pad_play.gd macht aus den Knöpfen die Aktionen aus moba_actions.gd):
##   linker Stick   laufen; löst Befehle mit der Maus ab (kein Weg, kein Ziel mehr)
##   A              angreifen: nimmt den Gegner in Richtung des rechten Sticks (sonst des Laufens) und läuft hin wie nach einem
##                  Rechtsklick. Gehalten geht es nach dem Besiegten mit dem nächsten weiter, und der linke Stick ruht so lange
##   LT LB RB RT    die vier Fähigkeiten: halten zeigt das Ziel, loslassen wirkt
##   rechter Stick  zielt dabei, ganz ausgelenkt so weit wie die Reichweite. Ohne ihn zielt die Fähigkeit auf den nächsten passenden
##                  Gegner oder Verbündeten, ein Sprung geht in Laufrichtung
## Regeln und Reichweiten sind dieselben wie mit der Maus: Hier entsteht nur der Punkt, auf den sie sonst zeigt.

const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const MobaActions := preload("res://minigames/liga_der_mongos/moba/moba_actions.gd")
const MobaUnit := preload("res://minigames/liga_der_mongos/moba/moba_unit.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")

## So weit (m) sucht A einen Gegner, etwa bis zum Bildrand.
const REACH := 12.0

var _arena: Node3D
var _look := Vector2.ZERO
var _slot := -1
var _aim := Vector2.ZERO # zuletzt gezielte Richtung dieser Fähigkeit: Wer den Daumen kurz vorher löst, zielt weiter dorthin


func _init(arena: Node3D) -> void:
	_arena = arena


## Gilt gerade der Controller?
static func active() -> bool:
	return MenuPad.pad() >= 0


## Jedes Bild, solange der eigene Champion handeln darf.
func read() -> void:
	var pad := MenuPad.pad()
	_look = PadPlay.stick_of(pad, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	var move := PadPlay.stick_of(pad, JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y) if not MenuPad.stick_spent() else Vector2.ZERO
	var held: int = _arena.held_slot()
	if held >= 0:
		if held != _slot:
			_aim = Vector2.ZERO
		if _look.length() > 0.1:
			_aim = _look
		_slot = held
	elif not Input.is_action_just_released(MobaActions.ABILITIES[maxi(_slot, 0)]):
		_slot = -1
	if Input.is_action_pressed(MobaActions.ATTACK):
		if Input.is_action_just_pressed(MobaActions.ATTACK) or _look != Vector2.ZERO or _arena.attack_target() == _arena.NO_TARGET:
			var foe := enemy()
			if foe and foe.id != _arena.attack_target():
				_arena.local_attack_unit(foe.id)
				if _arena.fx:
					_arena.fx.click(_arena._visual_pos(foe.id), true)
		if _arena.attack_target() != _arena.NO_TARGET:
			move = Vector2.ZERO
	if move != Vector2.ZERO:
		_arena.local_stop()
	_arena.mover.stick = move


## Der Gegner, den A jetzt angreifen würde, sonst null. Champions gehen knapp vor Vasallen.
func enemy() -> MobaUnit:
	return _nearest(REACH, _direction(_look), 3.0 if _look != Vector2.ZERO else 0.5, false)


## Der Punkt, auf den Fähigkeit slot zielt.
func ground(slot: int) -> Vector3:
	var me: MobaUnit = _arena.local_unit()
	var from: Vector3 = _arena.avatars.local_avatar.global_position
	if me == null or me.def == null or slot < 0:
		return from
	var ability: AbilityDef = me.def.abilities[slot]
	if _aim != Vector2.ZERO and slot == _slot:
		var whole := ability.targeting in [AbilityDef.Targeting.DIRECTION, AbilityDef.Targeting.UNIT]
		return from + _flat(_aim.normalized()) * ability.range * (1.0 if whole else _aim.length())
	if ability.is_jump():
		return from + _flat(_direction(Vector2.ZERO)) * ability.range
	if ability.target_allies:
		var friend := _weakest_friend(ability.range)
		return _arena._visual_pos(friend.id) if friend else from
	if ability.helps_allies() and not ability.hits_enemies():
		return from
	var foe := _nearest(ability.range + ability.radius, _direction(Vector2.ZERO), 0.5, true)
	return _arena._visual_pos(foe.id) if foe else from + _flat(_direction(Vector2.ZERO)) * ability.range * 0.6


## Gezeigte Richtung, sonst wohin man läuft oder schaut.
func _direction(stick: Vector2) -> Vector2:
	if stick != Vector2.ZERO:
		return stick.normalized()
	if _arena.mover.stick != Vector2.ZERO:
		return _arena.mover.stick.normalized()
	var facing: float = _arena.avatars.local_avatar.facing
	return Vector2(-sin(facing), -cos(facing))


func _flat(way: Vector2) -> Vector3:
	return Vector3(way.x, 0.0, way.y)


## Nächster Gegner; wer abseits der Richtung steht, zählt als weiter weg (strict: wie sehr). champions: diese immer zuerst.
func _nearest(reach: float, way: Vector2, strict: float, champions: bool) -> MobaUnit:
	var me: MobaUnit = _arena.local_unit()
	var from: Vector3 = _arena.avatars.local_avatar.global_position
	var best: MobaUnit = null
	var best_score := INF
	for unit: MobaUnit in _arena.units.values():
		if unit.team == me.team or not _arena.is_targetable(unit):
			continue
		if unit.is_champion() and _arena.avatars.get_avatar(unit.id) == null:
			continue
		var to: Vector3 = _arena._visual_pos(unit.id) - from
		var flat := Vector2(to.x, to.z)
		var distance := maxf(0.0, flat.length() - unit.radius)
		if distance > reach:
			continue
		var score := (distance + 1.0) * (1.0 + strict * (1.0 - flat.normalized().dot(way)))
		if not unit.is_champion():
			score += 100.0 if champions else 1.0
		if score < best_score:
			best_score = score
			best = unit
	return best


## Der Verbündete in Reichweite mit dem kleinsten Anteil Leben, auch man selbst.
func _weakest_friend(reach: float) -> MobaUnit:
	var me: MobaUnit = _arena.local_unit()
	var from: Vector3 = _arena.avatars.local_avatar.global_position
	var best: MobaUnit = null
	for unit: MobaUnit in _arena.champions():
		if unit.team == me.team and unit.alive and not unit.left and from.distance_to(_arena._visual_pos(unit.id)) <= reach \
				and (best == null or unit.hp / unit.max_hp < best.hp / best.max_hp):
			best = unit
	return best
