extends Node
## Eine ganze Partie Mongo Royale mit lauter Bots in einem einzigen Prozess, ohne Netz: Alle springen ab, landen, plündern Häuser,
## kämpfen, helfen Mitspielern auf und fliehen vor der Zone. Die Figuren laufen gegen die echte Kollision, geschossen wird mit
## den Funktionen des Servers. Für Filme (tools/royale_film.gd) und ganze Runden im Schnelldurchlauf (tools/royale_messreihe.gd).
##
##   var partie := Partie.new(); game.add_child(partie); partie.setup(game, 7)
##   partie.skip(40.0)     # 40 Sekunden vorspulen
##   # danach läuft sie im Takt der Physik weiter

const Rules := preload("res://minigames/battle_royale/br_rules.gd")
const BrMap := preload("res://minigames/battle_royale/br_map.gd")
const STEP := 1.0 / 30.0

var game: Minigame
## So treffsicher sind sie: Fehler in Metern je Meter Entfernung.
var miss := 0.045
## Tests und Filme: läuft gerade von selbst weiter?
var running := true
## Für Filme: Diese Spieler fallen nicht um.
var protected: Array = []
## So lange zielen sie auf einen neuen Gegner, bevor sie schießen (s).
var reaction := 0.55
var _bodies: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func setup(p_game: Minigame, saat: int) -> void:
	game = p_game
	_rng.seed = saat
	process_priority = 200
	for id: int in game.players:
		var body := Body.new()
		body.partie = self
		body.game = game
		body.id = id
		body.avatar = game._avatars.get_avatar(id)
		body.avatar.set_physics_process(false)
		body.avatar.remote_motion = null
		# Mitspieler springen zusammen ab, sonst jeder für sich
		var unit: int = game._unit_of(id)
		body.jump_at = 2.0 + float((unit * 7 + saat * 3) % 16) + _rng.randf() * 0.4
		_bodies[id] = body


func body_of(id: int) -> Body:
	return _bodies.get(id)


## Spult seconds Sekunden vor, ohne zu zeichnen. Hört auf, wenn die Runde vorher entschieden ist.
func skip(seconds: float) -> void:
	for i in roundi(seconds / STEP):
		if game._state != game.State.RUNNING:
			return
		game._clock += STEP
		game._place_passengers()
		_step(STEP)
		game._server_tick(STEP)
		game._combat._physics_process(0.0)


## Spult vor, bis done() wahr ist, höchstens limit Sekunden. Gibt zurück, ob es so weit kam.
func skip_until(done: Callable, limit := 340.0) -> bool:
	for i in roundi(limit / 0.25):
		if done.call():
			return true
		skip(0.25)
	return false


func _physics_process(delta: float) -> void:
	if running and game and game._state == game.State.RUNNING:
		_step(delta)


func _step(delta: float) -> void:
	game._own_air = false # auch die eigene Figur fliegt hier wie die anderen
	for id: int in protected:
		if game._alive.has(id):
			game._health[id] = maxf(game._health[id], 45.0)
			game._shield[id] = maxf(game._shield[id], 90.0)
	for body: Body in _bodies.values():
		if game._alive.has(body.id) and is_instance_valid(body.avatar):
			body.step(delta)


class Body:
	var partie: Node
	var game: Minigame
	var id := 0
	var avatar: PlayerAvatar
	var jump_at := 5.0
	var facing := 0.0
	var _speed := Vector3.ZERO
	var _goal := Vector3.INF
	var _way: Array[Vector3] = []
	var _loot := {} # { "chest": bool, "id" }
	var _avoid := {}
	var _think := 0.0
	var _stuck := 0.0
	var _last := Vector3.ZERO
	var _side_time := 0.0
	var _side := Vector2.ZERO
	var _foe := 0
	var _strafe := 1.0
	var _aim_time := 0.0

	func armed() -> bool:
		return game._combat.fighters[id].slots.any(func(item: Dictionary) -> bool: return Rules.is_weapon(item))

	func _pos() -> Vector3:
		return avatar.global_position

	func _report(anim: String) -> void:
		avatar.facing = facing
		avatar.character.rotation.y = lerp_angle(avatar.character.rotation.y, facing, 0.35)
		if avatar.forced_anim == "":
			avatar.character.anim = anim
			avatar.anim = anim
		else:
			avatar.character.anim = avatar.forced_anim
		game._avatars._latest[id] = [_pos(), facing, anim, 0.0]

	func step(delta: float) -> void:
		match game._phase.get(id):
			game.Phase.PLANE:
				if game.clock() >= jump_at:
					game._server_jump(id)
					avatar.set_physics_process(false)
					facing = game._route_yaw()
					_speed = (game._route_to - game._route_from) / game._flight_time
					_goal = _pick_house()
			game.Phase.FALL, game.Phase.CHUTE:
				_fly(delta, game._phase[id] == game.Phase.CHUTE)
			game.Phase.GROUND:
				avatar.character.rotation.x = 0.0
				_ground(delta)

	func _pick_house() -> Vector3:
		var best := Vector3.INF
		var gap := INF
		for house: Array in game._map.house_spots:
			var spot: Vector3 = house[0]
			var far: float = Vector2(spot.x - _pos().x, spot.z - _pos().z).length() + partie._rng.randf() * 45.0
			if far < gap:
				gap = far
				best = spot + _door_way(spot) * 5.5
		return best

	## Richtung vom Haus zur Tür
	func _door_way(spot: Vector3) -> Vector3:
		for house: Array in game._map.houses:
			if Vector2(spot.x, spot.z).distance_to(house[0]) < 1.0:
				return { "n": Vector3.FORWARD, "s": Vector3.BACK, "w": Vector3.LEFT, "o": Vector3.RIGHT }[house[3]]
		return Vector3.BACK

	func _fly(delta: float, chute: bool) -> void:
		var to := Vector2(_goal.x - _pos().x, _goal.z - _pos().z)
		var want := to.limit_length(1.0) * (8.0 if chute else 12.0)
		_speed.x = move_toward(_speed.x, want.x, 18.0 * delta)
		_speed.z = move_toward(_speed.z, want.y, 18.0 * delta)
		_speed.y = move_toward(_speed.y, -game.CHUTE_SPEED if chute else -game.FALL_SPEED, (60.0 if chute else 20.0) * delta)
		if to.length() > 0.5:
			facing = lerp_angle(facing, atan2(-to.x, -to.y), 1.0 - exp(-4.0 * delta))
		_slide(_speed * delta)
		_report("jump" if chute else "fall")

	func _slide(motion: Vector3) -> void:
		for i in 4:
			var hit := avatar.move_and_collide(motion)
			if hit == null:
				return
			motion = hit.get_remainder().slide(hit.get_normal())

	func _walk(way: Vector2, pace: float, delta: float) -> void:
		way = game.metro().bot_avoid(_pos(), way) # um die Eingänge der U-Bahn herum
		var flat := way.limit_length(1.0) * 6.0 * pace
		# Waagerecht gegen Wände, etwas angehoben über Schwellen und Stufen; die Höhe gibt der Boden darunter vor
		avatar.global_position.y += 0.35
		_slide(Vector3(flat.x, 0, flat.y) * delta)
		avatar.global_position.y -= 0.35
		_speed.y = maxf(_speed.y - 22.0 * delta, -20.0)
		var spot := _pos()
		var ground: float = game._map.ground_y(spot.x, spot.z)
		var ray := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 1.0, spot + Vector3.DOWN * 30.0, 1)
		var hit := avatar.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			ground = maxf(ground, hit["position"].y)
		var y := maxf(ground, spot.y + _speed.y * delta)
		if y <= ground + 0.01:
			_speed.y = 0.0
		avatar.global_position.y = y

	func _ground(delta: float) -> void:
		var fighter: RefCounted = game._combat.fighters.get(id)
		if fighter == null:
			return
		_think -= delta
		_aim_time -= delta
		_side_time -= delta
		if game.is_down(id):
			_walk(Vector2.ZERO, 0.0, delta)
			_report("crawl")
			return
		var mate := _fallen_mate()
		if mate != 0:
			_help(mate, delta)
			return
		if fighter.is_using():
			_walk(Vector2.ZERO, 0.0, delta)
			_report("crouch")
			return
		if _think <= 0.0:
			_think = 0.25 + partie._rng.randf() * 0.1
			_foe = _find_foe()
			_choose(fighter)
		var circle: Array = game._zone.next_circle(game.clock())
		if circle.is_empty():
			circle = game._zone.circle(game.clock())
		var here := Vector2(_pos().x, _pos().z)
		var hurry: bool = here.distance_to(circle[0]) > float(circle[1]) * 0.85 and (game._zone.is_shrinking(game.clock()) or game._zone.time_to_change(game.clock()) < 22.0)
		var armed := Rules.is_weapon(fighter.item())
		if _foe != 0 and armed:
			_fight(fighter, delta, hurry, circle)
			return
		if hurry:
			_loot = {}
			_set_goal(Vector3(circle[0].x, 0, circle[0].y))
		elif _loot.is_empty() and _way.size() <= 1 and (not _goal.is_finite() or here.distance_to(Vector2(_goal.x, _goal.z)) < 3.0):
			_pick_loot(circle)
		_go(delta)
		if not _loot.is_empty():
			var spot := _loot_spot()
			if not spot.is_finite():
				_loot = {}
				_goal = Vector3.INF
			elif Vector2(spot.x - _pos().x, spot.z - _pos().z).length() < 1.9 and absf(spot.y - _pos().y) < 2.0:
				game._combat._last_request.erase(id)
				if game._combat.server_interact(id, _loot["chest"], _loot["id"]) and _loot["chest"]:
					pass
				_avoid[_key()] = true
				_loot = {}
				_way.clear()
				_goal = Vector3.INF

	func _key() -> Array:
		return [_loot["chest"], _loot["id"]]

	func _loot_spot() -> Vector3:
		if _loot["chest"]:
			return game._loot.chests[_loot["id"]]["pos"] if game._loot.is_ready(_loot["id"]) else Vector3.INF
		return game._loot.items[_loot["id"]]["pos"] if game._loot.items.has(_loot["id"]) else Vector3.INF

	func _pick_loot(circle: Array) -> void:
		var fighter: RefCounted = game._combat.fighters[id]
		var gap := 70.0
		for is_chest: bool in [true, false]:
			var list: Dictionary = game._loot.chests if is_chest else game._loot.items
			for number: int in list:
				var spot: Vector3 = list[number]["pos"]
				if _avoid.has([is_chest, number]) or (is_chest and not game._loot.is_ready(number)) or absf(spot.y - _pos().y) > 2.5 \
						or (not is_chest and not fighter.has_room_for(list[number]["item"])) or Vector2(spot.x, spot.z).distance_to(circle[0]) > float(circle[1]):
					continue
				var far := _pos().distance_to(spot)
				if far < gap:
					gap = far
					_loot = { "chest": is_chest, "id": number }
		if _loot.is_empty():
			_set_goal(Vector3(circle[0].x, 0, circle[0].y) + Vector3.RIGHT.rotated(Vector3.UP, partie._rng.randf() * TAU) * partie._rng.randf() * float(circle[1]) * 0.7)
		else:
			_set_goal(_loot_spot())


	func _set_goal(spot: Vector3) -> void:
		if not _goal.is_finite() or _goal.distance_to(spot) > 3.0:
			_goal = spot
			_way = _route(_pos(), _goal)

	## Aus dem Haus heraus und ins andere hinein immer durch die Tür.
	func _route(from: Vector3, to: Vector3) -> Array[Vector3]:
		var route: Array[Vector3] = []
		var start := _house_at(from)
		var end := _house_at(to)
		if not start.is_empty() and start != end:
			route.append(_door(start, -1.2))
			route.append(_door(start, 2.2))
		if not end.is_empty() and start != end:
			route.append(_door(end, 3.0))
			route.append(_door(end, 0.4))
			route.append(_door(end, -1.4))
		route.append(to)
		return route

	func _house_at(spot: Vector3) -> Array:
		for house: Array in game._map.house_spots:
			if absf(spot.x - house[0].x) < house[1] / 2.0 and absf(spot.z - house[0].z) < house[2] / 2.0:
				return house
		return []

	func _door(house: Array, out: float) -> Vector3:
		var way := _door_way(house[0])
		return house[0] + way * ((house[1] if absf(way.x) > 0.5 else house[2]) / 2.0 + out)

	func _go(delta: float) -> void:
		var target := _goal
		while _way.size() > 1 and Vector2(_way[0].x - _pos().x, _way[0].z - _pos().z).length() < 0.7:
			_way.pop_front()
		if not _way.is_empty():
			target = _way[0]
		if not target.is_finite():
			_walk(Vector2.ZERO, 0.0, delta)
			_report("idle")
			return
		var way := Vector2(target.x - _pos().x, target.z - _pos().z).normalized()
		_stuck += delta
		if _stuck > 0.7:
			if _pos().distance_to(_last) < 1.2 and _side_time <= 0.0:
				_side_time = 0.9
				_side = way.rotated((1.3 + partie._rng.randf() * 0.7) * (1.0 if partie._rng.randf() < 0.5 else -1.0))
				if not _loot.is_empty() and partie._rng.randf() < 0.18:
					_avoid[_key()] = true
					_loot = {}
					_way.clear()
					_goal = Vector3.INF
			_stuck = 0.0
			_last = _pos()
		if _side_time > 0.0:
			way = _side
		facing = lerp_angle(facing, atan2(-way.x, -way.y), 1.0 - exp(-10.0 * delta))
		_walk(way, 1.0, delta)
		_report("run")

	func _find_foe() -> int:
		var best := 0
		var gap := 48.0
		var space := avatar.get_world_3d().direct_space_state
		for other: int in game.targets():
			if other == id or game.same_unit(other, id):
				continue
			var spot: Vector3 = game._avatars.position_of(other)
			var far := _pos().distance_to(spot) + (30.0 if game.is_down(other) else 0.0)
			if far < gap and space.intersect_ray(PhysicsRayQueryParameters3D.create(_pos() + Vector3.UP * 1.4, spot + Vector3.UP * 1.1, 1)).is_empty():
				best = other
				gap = far
		if best != _foe:
			_aim_time = partie.reaction
		return best

	## Beste Waffe in die Hand, in Ruhe heilen und trinken.
	func _choose(fighter: RefCounted) -> void:
		var best := 0
		var worth := 0.0
		for i in fighter.slots.size():
			var item: Dictionary = fighter.slots[i]
			if Rules.is_weapon(item):
				var value: float = { "pistol": 1.0, "smg": 2.0, "shotgun": 2.1, "rifle": 3.0, "sniper": 2.6, "rocket": 2.4 }[item["kind"]] + item["rarity"] * 0.3
				if value > worth and (item["ammo"] > 0 or item["reserve"] != 0):
					worth = value
					best = i
			elif _foe == 0 and item.get("kind") in ["bandage", "medkit", "shield"]:
				var hurt: bool = game.shield_of(id) <= 50.0 if item["kind"] == "shield" else game.health_of(id) < 70.0
				if hurt:
					fighter.select(i)
					game._combat.server_primary(id, _pos() + Vector3.FORWARD, false)
					return
		if fighter.selected != best:
			fighter.select(best)
			fighter.dirty = true

	func _fight(fighter: RefCounted, delta: float, hurry: bool, circle: Array) -> void:
		var spot: Vector3 = game._avatars.position_of(_foe)
		var to := Vector2(spot.x - _pos().x, spot.z - _pos().z)
		facing = lerp_angle(facing, atan2(-to.x, -to.y), 1.0 - exp(-14.0 * delta))
		if partie._rng.randf() < delta * 0.7:
			_strafe = -_strafe
		var ahead := to.normalized()
		var way := ahead.orthogonal() * _strafe * 0.8
		var near := 7.0 if fighter.item()["kind"] == "shotgun" else 16.0
		if to.length() > near:
			way = (ahead + way * 0.6).normalized()
		if hurry:
			way = (circle[0] - Vector2(_pos().x, _pos().z)).normalized()
		_walk(way, 0.7, delta)
		_report("aim" if way.length() < 0.1 else "run")
		if _aim_time <= 0.0:
			var off: float = to.length() * partie.miss * 0.5 + 0.12
			var rng: RandomNumberGenerator = partie._rng
			var auto: bool = Rules.WEAPONS[fighter.item()["kind"]]["auto"]
			if not auto or fmod(game.clock() + id * 0.37, 1.5) < 0.8: # kurze Feuerstöße
				game._combat.server_primary(id, spot + Vector3(rng.randf_range(-off, off), 1.1 + rng.randf_range(-off, off) * 0.6, rng.randf_range(-off, off)), true)

	func _fallen_mate() -> int:
		for other: int in game._revive.downed:
			if other != id and game.same_unit(other, id) and game._revive.downed[other]["helper"] in [0, id] and _pos().distance_to(game._avatars.position_of(other)) < 35.0:
				return other
		return 0

	func _help(mate: int, delta: float) -> void:
		var spot: Vector3 = game._avatars.position_of(mate)
		if _pos().distance_to(spot) < 1.7:
			facing = atan2(_pos().x - spot.x, _pos().z - spot.z)
			if game._revive.downed[mate]["helper"] != id:
				game._revive.server_help(id, mate)
			_walk(Vector2.ZERO, 0.0, delta)
			_report("crouch")
			return
		_loot = {}
		if _way.is_empty() or _way[-1].distance_to(spot) > 1.5:
			_way = _route(_pos(), spot)
		_goal = spot
		_go(delta)
