extends RefCounted
## Führung für Neulinge in Mongo Royale: Wer einen Schritt auf diesem Rechner noch nie getan hat, sieht genau den nächsten, in dem
## Moment, in dem er dran ist, und danach nie wieder. Kein Regeltext, die Runde läuft normal weiter.
##   1. abspringen   im Flugzeug: Pfeil auf die eigene Figur mit der Taste
##   2. landen       in der Luft: „HAUS“ über dem nächsten Haus mit Kiste, dazu lenken
##   3. Waffe        „KISTE“ bzw. „WAFFE“ über der nächsten, auch durch Wände; kurz davor die Taste
##   4. schießen     sobald man bewaffnet ist und ein Gegner zu sehen ist
##   5. Zone         wenn es ernst wird: „HIERHIN“ im weißen Kreis; geht allem anderen vor
##   6. heilen       verletzt, etwas zum Heilen dabei und gerade Ruhe
## Dazu je einmal eine Erklärung, wenn etwas zum ersten Mal vorkommt (Farben der Waffen, Lootdrop). Nur Anzeige.

const GameHelp := preload("res://minigames/shared/game_help.gd")
const Rules := preload("res://minigames/battle_royale/br_rules.gd")

const JUMP := "royale_absprung"
const LAND := "royale_landen"
const WEAPON := "royale_waffe"
const SHOOT := "royale_schiessen"
const ZONE := "royale_zone"
const HEAL := "royale_heilen"
const COLORS := "royale_farben"
const DROP := "royale_lootdrop"
const STEPS: Array[String] = [JUMP, LAND, WEAPON, SHOOT, ZONE, HEAL]
## So lange vor dem Schrumpfen (s) wird der Weg in den nächsten Kreis gezeigt.
const ZONE_EARLY := 25.0
const ENEMY_NEAR := 45.0
const SHOTS_DONE := 3
const HURT := 60.0

var _game: Variant # battle_royale.gd (ohne Typ, sonst lüden sich die Skripte gegenseitig)
var _help: GameHelp
var _anchor := Node3D.new() # hier steht der Wegweiser
var _sign := ""
var _house := Vector3.INF
var _looked := 0.0 # bis zum nächsten Blick auf Gegner und Beute
var _goal := {}
var _enemy := false
var _was_outside := false


func _init(game: Node, help: GameHelp) -> void:
	_game = game
	_help = help
	game.add_child(_anchor)


## Welcher Schritt gerade gezeigt wird ("" = keiner).
var current := ""


## Jedes Bild, solange die eigene Figur lebt und das Spiel läuft.
func update(delta: float) -> void:
	_looked -= delta
	var own: PlayerAvatar = _game._avatars.local_avatar
	if own == null:
		return
	_explain()
	var next := _next_step(own)
	if next != current:
		clear()
		current = next
	match current:
		JUMP:
			_point(own.global_position + Vector3.UP * 2.3, "{jump}: abspringen!")
			_help.step("Such dir auf der Karte rechts einen Ort aus und spring darüber ab.") # loc
		LAND:
			if not _house.is_finite():
				_house = _nearest_house(own.global_position)
			_mark(_house + Vector3.UP * 4.5, "HAUS")
			_help.step("{move}: zu einem Haus lenken. Drinnen steht eine Kiste mit einer Waffe.") # loc
		WEAPON:
			_show_weapon(own)
		SHOOT:
			_help.step("{aim} halten: zielen · {primary}: schießen") # loc
		ZONE:
			_show_zone(own)
		HEAL:
			_show_heal()


func clear() -> void:
	current = ""
	_help.point_off()
	_help.step("")
	_unmark()


func _next_step(own: PlayerAvatar) -> String:
	var id := own.player_id
	var phase: int = _game._phase.get(id, _game.Phase.GROUND)
	if phase == _game.Phase.PLANE:
		return JUMP if GameHelp.is_new(JUMP) and _game.clock() >= _game.JUMP_FROM else ""
	GameHelp.mark_seen(JUMP)
	if not _game.on_ground(id):
		return LAND if GameHelp.is_new(LAND) else ""
	GameHelp.mark_seen(LAND)
	if _game.is_down(id):
		return ""
	if _zone_calls(own):
		return ZONE
	var armed: bool = _game._combat.own_slots.any(func(item: Dictionary) -> bool: return Rules.is_weapon(item))
	if armed:
		GameHelp.mark_seen(WEAPON)
	elif GameHelp.is_new(WEAPON):
		return WEAPON
	if _game._combat.own_shots >= SHOTS_DONE:
		GameHelp.mark_seen(SHOOT)
	if _looked <= 0.0:
		_looked = 0.4
		_enemy = _sees_enemy(own)
	if armed and _enemy and GameHelp.is_new(SHOOT):
		return SHOOT
	if GameHelp.is_new(HEAL) and not _enemy:
		if _game._combat.is_using_now():
			GameHelp.mark_seen(HEAL)
		elif _heal_slot() >= 0:
			return HEAL
	return ""


# --- Schritte ------------------------------------------------------------------------------------------

func _nearest_house(at: Vector3) -> Vector3:
	var best := Vector3.INF
	for house: Array in _game._map.house_spots:
		var spot: Vector3 = house[0]
		if not best.is_finite() or Vector2(spot.x - at.x, spot.z - at.z).length() < Vector2(best.x - at.x, best.z - at.z).length():
			best = spot
	return best


func _show_weapon(own: PlayerAvatar) -> void:
	if _looked <= 0.0:
		_looked = 0.4
		_goal = _nearest_weapon(own.global_position)
	if _goal.is_empty():
		clear()
		return
	_mark(_goal["pos"] + Vector3.UP * 1.5, "KISTE" if _goal["chest"] else "WAFFE")
	var close: bool = not _game._combat._target.is_empty()
	if close:
		_help.step("{interact}: Kiste öffnen" if _game._combat._target["chest"] else "{interact}: aufheben") # loc
	else:
		_help.step("Ohne Waffe hast du nur ein Messer. Lauf zur Kiste!" if _goal["chest"] else "Ohne Waffe hast du nur ein Messer. Hol dir die Waffe!") # loc


## Nächste geschlossene Kiste oder herumliegende Waffe; andere Stockwerke zählen als weiter weg.
func _nearest_weapon(at: Vector3) -> Dictionary:
	var best := {}
	var gap := INF
	var loot: Node3D = _game._loot
	for index: int in loot.chests:
		if loot.is_ready(index):
			var pos: Vector3 = loot.chests[index]["pos"]
			if pos.y < -3.0: # in der U-Bahn
				continue
			var far := at.distance_to(pos) + absf(at.y - pos.y) * 3.0
			if far < gap:
				gap = far
				best = { "pos": pos, "chest": true }
	for id: int in loot.items:
		if Rules.is_weapon(loot.items[id]["item"]):
			var pos: Vector3 = loot.items[id]["pos"]
			if pos.y < -3.0: # in der U-Bahn
				continue
			var far := at.distance_to(pos) + absf(at.y - pos.y) * 3.0
			if far < gap:
				gap = far
				best = { "pos": pos, "chest": false }
	return best


func _sees_enemy(own: PlayerAvatar) -> bool:
	var space := own.get_world_3d().direct_space_state
	for id: int in _game.targets():
		var other: PlayerAvatar = _game._avatars.get_avatar(id)
		if other == null or id == own.player_id or _game.same_unit(id, own.player_id) or other.global_position.distance_to(own.global_position) > ENEMY_NEAR:
			continue
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(own.global_position + Vector3.UP * 1.5, other.global_position + Vector3.UP * 1.3, 1)).is_empty():
			return true
	return false


## Ist es Zeit zu gehen? Gezeigt wird es, bis man einmal rechtzeitig (oder gerade noch) im Kreis war.
func _zone_calls(own: PlayerAvatar) -> bool:
	if not GameHelp.is_new(ZONE):
		return false
	var time: float = _game.clock()
	var goal: Array = _game._zone.next_circle(time)
	if goal.is_empty():
		return false
	var serious: bool = _game._zone.is_shrinking(time) or _game._zone.time_to_change(time) < ZONE_EARLY
	var here := Vector2(own.global_position.x, own.global_position.z)
	if here.distance_to(goal[0]) > float(goal[1]) - 1.0:
		_was_outside = _was_outside or serious
		return serious
	if _was_outside:
		GameHelp.mark_seen(ZONE)
	return false


func _show_zone(own: PlayerAvatar) -> void:
	var goal: Array = _game._zone.next_circle(_game.clock())
	var here := Vector2(own.global_position.x, own.global_position.z)
	var spot: Vector2 = goal[0] + (here - goal[0]).normalized() * maxf(0.0, float(goal[1]) - 5.0)
	_mark(Vector3(spot.x, _game._map.ground_y(spot.x, spot.y) + 3.0, spot.y), "HIERHIN")
	_help.step("Die Zone schrumpft, draußen verlierst du Leben. Lauf in den weißen Kreis!") # loc


func _heal_slot() -> int:
	var id: int = _game.local_id()
	var slots: Array = _game._combat.own_slots
	for i in slots.size():
		var kind: String = slots[i].get("kind", "")
		if kind in ["bandage", "medkit"] and _game.health_of(id) < HURT or kind == "shield" and _game.shield_of(id) < 1.0:
			return i
	return -1


func _show_heal() -> void:
	var slot := _heal_slot()
	if _game._combat.own_selected == slot:
		_help.step("{primary}: benutzen, dabei stehen bleiben") # loc
	else:
		var kind: String = _game._combat.own_slots[slot]["kind"]
		_help.step(Loc.t("Taste %d: %s in die Hand nehmen") % [slot, Rules.title(kind)])


## Einmal je Rechner: was die Farben bedeuten, was die Rauchsäule ist.
func _explain() -> void:
	var item: Dictionary = _game._combat._own_item()
	if Rules.is_weapon(item) and GameHelp.is_new(COLORS):
		_help.explain_once(COLORS, "Je seltener, desto stärker: grau, grün, blau, lila, gold.", 5.0) # loc
		GameHelp.mark_seen(COLORS)
	if GameHelp.is_new(DROP) and not _game._loot.open_drops().is_empty():
		_help.explain_once(DROP, "Unter der Rauchsäule liegt eine Kiste mit einer lila oder goldenen Waffe.", 5.0) # loc
		GameHelp.mark_seen(DROP)


# --- Hilfen -----------------------------------------------------------------------------------------------

## Wegweiser an diese Stelle, durch Wände sichtbar; außer Sicht wird daraus ein Pfeil am Bildrand.
func _mark(at: Vector3, text: String) -> void:
	_anchor.global_position = at
	if text != _sign:
		_unmark()
		_sign = text
		_help.add_marker(_anchor, text, GameHelp.GOLD, 0.0, true, 0.62)


func _unmark() -> void:
	if _sign != "":
		_help.remove_marker(_anchor)
	_sign = ""


func _point(at: Vector3, text: String) -> void:
	var camera: Camera3D = _game._camera.camera
	if camera.is_position_behind(at):
		_help.point_off()
		return
	var screen := camera.get_viewport().get_visible_rect().size
	_help.point(camera.unproject_position(at).clamp(Vector2(80, 160), screen - Vector2(80, 120)), text)
