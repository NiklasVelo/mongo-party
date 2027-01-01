extends RefCounted
## Führung für Neulinge in der Liga der Mongos: Wer einen Schritt auf diesem Rechner noch nie getan hat, sieht genau den
## nächsten, an der Stelle, um die es geht. Danach kommt er nie wieder. Kein Regeltext, die Runde läuft normal weiter.
##   1. laufen       Pfeil und Kreis auf der Bahn: „Rechtsklick: hierhin laufen“
##   2. angreifen    Pfeil auf den nächsten Gegner: „Rechtsklick: angreifen“
##   3. Fähigkeit    Pfeil auf die Taste Q: halten zielt, loslassen wirkt
##   4. Turm         Wegweiser auf dem gegnerischen Turm, danach auf dem Kern
## Dazu Erklärungen, sobald eine Regel zum ersten Mal zuschlägt (Turm schießt, wenig Leben, WASD gedrückt).
## Nur Anzeige: was als getan gilt, melden die Signale der MobaArena.

const GameHelp := preload("res://minigames/shared/game_help.gd")
const MobaActions := preload("res://minigames/liga_der_mongos/moba/moba_actions.gd")
const MobaArena := preload("res://minigames/liga_der_mongos/moba/moba_arena.gd")
const MobaFx := preload("res://minigames/liga_der_mongos/moba/moba_fx.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const MobaUnit := preload("res://minigames/liga_der_mongos/moba/moba_unit.gd")

const WALK := "liga_laufen"
const FIGHT := "liga_angreifen"
const CAST := "liga_faehigkeit"
const TOWER := "liga_turm"
const STEPS: Array[String] = [WALK, FIGHT, CAST, TOWER]
const WALK_DONE := 4.0 # so weit (m) muss man selbst gelaufen sein
const ATTACKS_DONE := 2
const CASTS_DONE := 2
## Gegner weiter weg zeigt der Pfeil nicht an, dann geht es erst einmal die Bahn entlang.
const ENEMY_NEAR := 11.0
## So weit über den Karten endet die Erklärung einer gehaltenen Fähigkeit (moba_panels.gd, _explain).
const EXPLAINED := 74.0

var _help: GameHelp
var _arena: MobaArena
var _start := Vector3.INF
var _spot := Vector3.ZERO
var _ring: MeshInstance3D
var _attacks := 0
var _casts := 0
var _step := ""
var _marked: Node3D


func _init(help: GameHelp, arena: MobaArena) -> void:
	_help = help
	_arena = arena
	arena.own_cast.connect(_on_cast)
	arena.own_attack.connect(_on_attack)


## Der Schritt, der gerade dran ist ("" = alles bekannt).
func current() -> String:
	for key in STEPS:
		if GameHelp.is_new(key):
			return key
	return ""


## Jedes Bild, solange gespielt wird.
func update() -> void:
	var me := _arena.local_unit()
	var avatar := _arena.avatars.local_avatar
	if me == null or avatar == null or me.def == null or not _arena.running or not me.alive:
		_clear()
		return
	_explain(me)
	var now := current()
	if now != _step:
		_clear()
		_step = now
	match now:
		WALK:
			_walk(me, avatar)
		FIGHT:
			_fight(me, avatar)
		CAST:
			_cast(me)
		TOWER:
			_tower(me)


func clear() -> void:
	_clear()


func _clear() -> void:
	_help.point_off()
	_help.step("")
	_step = ""
	if _ring:
		_ring.queue_free()
		_ring = null
	if _marked:
		_help.remove_marker(_marked)
		_marked = null


# --- Schritte ------------------------------------------------------------------------------------------------

func _walk(me: MobaUnit, avatar: PlayerAvatar) -> void:
	var at := avatar.global_position
	if not _start.is_finite():
		_start = at
		# Ein Stück Richtung Mitte, neben dem eigenen Turm vorbei
		_spot = _arena.pathing.nearest_free(at + Vector3(8.5 if me.team == 0 else -8.5, 0.0, 2.6 - at.z * 0.5))
	if _ring == null and _arena.fx:
		_ring = _arena.fx.ground_quad(MobaFx.Ground.CHEVRONS, GameHelp.GOLD, 1.1, Color.WHITE, 0.12)
		_ring.position += Vector3(_spot.x, 0.0, _spot.z)
		_arena.add_child(_ring)
	_point(_spot, "Rechtsklick: hierhin laufen", at)
	if Vector2(at.x - _start.x, at.z - _start.z).length() > WALK_DONE:
		GameHelp.mark_seen(WALK)


func _fight(me: MobaUnit, avatar: PlayerAvatar) -> void:
	var at := avatar.global_position
	var best: MobaUnit = null
	var gap := ENEMY_NEAR
	for unit: MobaUnit in _arena.units.values():
		if unit.team == me.team or unit.kind == MobaUnit.Kind.TOWER or not _arena.is_targetable(unit):
			continue
		var distance := at.distance_to(_arena._visual_pos(unit.id))
		if distance < gap:
			gap = distance
			best = unit
	if best:
		_help.step("")
		_point(_arena._visual_pos(best.id) + Vector3.UP * (2.9 if best.is_champion() else 1.9), "Rechtsklick auf den Gegner: angreifen")
	else:
		_help.point_off()
		_help.step("Lauf mit deinen Vasallen die Bahn entlang zum Gegner.")


func _cast(me: MobaUnit) -> void:
	var held: int = _arena.held_slot()
	if held >= 0: # über der Zeile, die jetzt diese Fähigkeit erklärt
		_point_ability(held, EXPLAINED)
		return
	for slot in 4:
		if me.cd_left[slot] <= 0.0:
			_point_ability(slot, 0.0)
			return
	_help.point_off()


func _point_ability(slot: int, above: float) -> void:
	_help.point(_arena.hud.bar.card_top(slot) - Vector2(0.0, above), Loc.t(PadPlay.text("%s halten: zielen · loslassen: wirken")) % MobaActions.ability_label(slot)) # loc


func _tower(me: MobaUnit) -> void:
	var foe := 1 - me.team
	var tower: MobaUnit = _arena.towers.get(foe)
	var goal: MobaUnit = tower if tower and tower.alive else _arena.cores.get(foe)
	var node: Node3D = _arena.structure_nodes.get(goal.id) if goal else null
	if node == _marked:
		return
	if _marked:
		_help.remove_marker(_marked)
	_marked = node
	if node:
		_help.add_marker(node, "ERST DER TURM" if goal == tower else "JETZT DER KERN", GameHelp.GOLD, 7.2 if goal == tower else 6.2, true, 0.55)


func _on_cast(_slot: int) -> void:
	_casts += 1
	if _casts >= CASTS_DONE:
		GameHelp.mark_seen(CAST)


func _on_attack(target: MobaUnit) -> void:
	_attacks += 1
	if _attacks >= ATTACKS_DONE:
		GameHelp.mark_seen(FIGHT)
	if target.is_structure():
		GameHelp.mark_seen(TOWER)


# --- Erklären, wenn es zuschlägt ----------------------------------------------------------------------------------

func _explain(me: MobaUnit) -> void:
	var tower: MobaUnit = _arena.towers.get(1 - me.team)
	if tower and tower.alive and _arena._tower_target.get(tower.id, 0) == me.id:
		_help.explain_once("turm", "Der Turm schießt auf dich! Geh zurück und lass deine Vasallen vor.")
	if me.hp < me.max_hp * 0.3 and GameHelp.is_new("liga_heilen"):
		if _help.explain_once("heilen", "Wenig Leben: Hol dir ein grünes Kreuz oder geh zu deinem Kern, dort heilst du."):
			GameHelp.mark_seen("liga_heilen")
	if current() == WALK and (Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_D)):
		_help.explain_once("wasd", "Hier läufst du mit der Maus: Rechtsklick auf den Boden.")


# --- Hilfen ---------------------------------------------------------------------------------------------------------


## Pfeil auf eine Stelle in der Welt, wenn sie im Bild ist, sonst an den Bildrand in ihrer Richtung.
func _point(at: Vector3, text: String, from := Vector3.INF) -> void:
	var camera := _arena.camera
	if camera == null or camera.is_position_behind(at):
		_help.point_off()
		return
	var screen := camera.get_viewport().get_visible_rect()
	var spot := camera.unproject_position(at).clamp(Vector2(60, 130), screen.size - Vector2(60, 190))
	_help.point(spot, text, camera.unproject_position(from + Vector3.UP * 0.8) if from.is_finite() else Vector2.INF)
