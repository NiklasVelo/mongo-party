extends RefCounted
## Testbot der Scharfschützen: läuft auf Wegen von Deckung zu Deckung, nutzt die erhöhten Stellungen, hält an, sobald
## er jemanden sieht, zielt, schießt und duckt sich danach 1 bis 2 s weg. Vor und in der Zone zieht er nach innen.
## Reaktion und Zielfehler hängen von --bot-staerke ab. Er sieht nicht durch Wände und nicht durch den Mais.

const BotLevel := preload("res://core/bot_level.gd")
const Bau := preload("res://minigames/scharfschuetzen/sniper_bau.gd")
const LOOK_EVERY := 0.2
const CLIMB_CHANCE := 0.22

var _game # scharfschuetzen.gd
var _map # sniper_map.gd
var _route: Array[Vector3] = []
## Aufstieg, auf dem er gerade oben steht (-1 = am Boden).
var _up := -1
var _stay := 0.0
var _look := 0.0
var _aim := -1.0
var _duck := 0.0
var _target := -1
var _stuck := 0.0
var _stuck_at := Vector3.ZERO
var _way := Vector2.ZERO
var _turn := 0.0
## Zum Prüfen: erreichte Deckungen, Aufstiege und Schüsse.
var stats := { "covers": 0, "climbs": 0, "shots": 0, "stuck": 0 }


func _init(game, map) -> void:
	_game = game
	_map = map


## Neuer Durchgang.
func reset() -> void:
	_route.clear()
	_up = -1
	_stay = BotLevel.reaction(randf_range(0.2, 1.5))
	_aim = -1.0
	_duck = 0.0
	_target = -1
	_way = Vector2.ZERO


## Laufrichtung in der Welt für PlayerAvatar.bot_brain.
func direction(_pos: Vector3) -> Vector2:
	return _way


func tick(own: PlayerAvatar, delta: float) -> void:
	_way = Vector2.ZERO
	if _duck > 0.0:
		_duck -= delta
		own.forced_anim = "crouch" if _duck > 0.0 else ""
		if _duck <= 0.0:
			_stay = 0.0 # nach dem Schuss die Stellung wechseln
		return
	_look -= delta
	if _look <= 0.0:
		_look = LOOK_EVERY
		_search(own)
	if _target >= 0:
		_take_aim(own, delta)
		return
	if _route.is_empty():
		_stay -= delta
		_game._yaw += sin(Time.get_ticks_msec() / 900.0 + _turn) * delta * 0.9
		_game._pitch = move_toward(_game._pitch, 0.0, delta)
		if _stay <= 0.0:
			_choose_goal(own.global_position)
		return
	_walk(own, delta)


func _search(own: PlayerAvatar) -> void:
	var eye: Vector3 = own.global_position + Vector3.UP * _game.EYE_HEIGHT
	var ahead := Vector2(-sin(_game._yaw), -cos(_game._yaw))
	var best := -1
	var best_distance := INF
	for id: int in _game._alive:
		if id == own.player_id or _game.is_team_mode() and _game.get_team_of(id) == _game.get_team_of(own.player_id):
			continue
		var other: PlayerAvatar = _game._avatars.get_avatar(id)
		if other == null:
			continue
		var to := other.global_position - own.global_position
		var distance := to.length()
		# Er schaut nach vorn, nahe Schritte hört er auch von hinten
		if distance > best_distance or distance > 9.0 and absf(ahead.angle_to(Vector2(to.x, to.z))) > 1.1:
			continue
		if can_see(eye, other.global_position + Vector3.UP * 1.1):
			best = id
			best_distance = distance
	if best != _target:
		_target = best
		_aim = BotLevel.reaction(randf_range(1.0, 2.2))


func can_see(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, Bau.LEVEL | Bau.VEIL)
	query.hit_from_inside = false
	return _game.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _take_aim(own: PlayerAvatar, delta: float) -> void:
	var other: PlayerAvatar = _game._avatars.get_avatar(_target)
	if other == null or not _game._alive.has(_target):
		_target = -1
		return
	var eye: Vector3 = own.global_position + Vector3.UP * _game.EYE_HEIGHT
	var to := other.global_position + Vector3.UP * 1.1 - eye
	var k := 1.0 - exp(-9.0 * delta)
	_game._yaw = lerp_angle(_game._yaw, atan2(-to.x, -to.z), k)
	_game._pitch = lerpf(_game._pitch, atan2(to.y, Vector2(to.x, to.z).length()), k)
	_aim -= delta
	_game._scoped = _aim < 0.5
	if _aim > 0.0 or not _game._bolt.can_fire():
		return
	_game._yaw = atan2(-to.x, -to.z) + randf_range(-1.0, 1.0) * BotLevel.aim_error(0.015)
	_game._pitch = atan2(to.y, Vector2(to.x, to.z).length()) + randf_range(-1.0, 1.0) * BotLevel.aim_error(0.004)
	_game._scoped = true
	_game._update_camera(0.0)
	_game._try_shoot()
	_game._scoped = false
	stats["shots"] += 1
	_target = -1
	_duck = randf_range(1.0, 2.0)
	_route.clear()


func _choose_goal(pos: Vector3) -> void:
	_route.clear()
	_stay = randf_range(2.0, 5.0)
	_turn = randf() * TAU
	var from := pos
	if _up >= 0: # erst wieder hinunter
		var down: PackedVector3Array = _map.climbs[_up]
		for i in range(down.size() - 2, -1, -1):
			_route.append(down[i])
		from = down[0]
	var zone_soon: bool = _game._fight_time() > _game.ZONE_START - 10.0
	if not zone_soon and _up < 0 and randf() < CLIMB_CHANCE and not _map.climbs.is_empty():
		var pick: int = randi() % _map.climbs.size()
		var climb: PackedVector3Array = _map.climbs[pick]
		_route.append_array(Array(_map.path(from, climb[0])))
		_route.append_array(Array(climb))
		_up = pick
		_stay = randf_range(6.0, 11.0)
		stats["climbs"] += 1
		return
	_up = -1
	var covers: PackedVector3Array = _map.covers()
	var best := Vector3.ZERO
	var best_score := INF
	var middle: Vector3 = _game._zone_center
	for i in 12:
		var spot := covers[randi() % covers.size()]
		var score := absf(from.distance_to(spot) - 14.0) + randf() * 8.0
		if zone_soon:
			score = maxf(0.0, spot.distance_to(middle) - _game.ZONE_MIN_RADIUS * 0.7) * 3.0
		if score < best_score:
			best_score = score
			best = spot
	if zone_soon and best_score > 0.0:
		best = middle
	_route.append_array(Array(_map.path(from, best)))
	stats["covers"] += 1


func _walk(own: PlayerAvatar, delta: float) -> void:
	var pos := own.global_position
	while not _route.is_empty() and Vector2(_route[0].x - pos.x, _route[0].z - pos.z).length() < 0.4:
		_route.pop_front()
	if _route.is_empty():
		return
	var to := Vector2(_route[0].x - pos.x, _route[0].z - pos.z)
	_way = to.normalized()
	# Blick ein paar Meter voraus, das wirkt ruhiger als von Zelle zu Zelle
	var far := _route[mini(5, _route.size() - 1)]
	_game._yaw = lerp_angle(_game._yaw, atan2(-(far.x - pos.x), -(far.z - pos.z)), 1.0 - exp(-6.0 * delta))
	_game._pitch = move_toward(_game._pitch, 0.0, delta)
	_stuck += delta
	if _stuck > 1.2:
		if pos.distance_to(_stuck_at) < 0.5: # hängt fest: hüpfen und einen neuen Weg suchen
			own.bot_wants_jump = true
			stats["stuck"] += 1
			_route.clear()
			_stay = 0.0
			if pos.y < 1.0:
				_up = -1
		_stuck = 0.0
		_stuck_at = pos
