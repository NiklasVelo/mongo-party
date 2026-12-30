extends Node3D
## Schlussbild der Mongo-Mechs: Die Kamera fährt tief vor den Mech des Siegers, dahinter ragt der Titan auf und hebt den Daumen.
## Name, Konfetti, Zeit und finish() macht minigames/shared/finale.gd. Nur Bild, auf jedem Rechner für sich.

const Fx := preload("res://minigames/shared/fx.gd")
const TRAVEL := 1.2
const DISTANCE := 9.5

var _game # mongo_mechs.gd
var _winner := -1
var _focus := Vector3.ZERO
var _facing := PI
var _camera: Camera3D
var _from := Transform3D.IDENTITY
var _to := Transform3D.IDENTITY
var _from_fov := 70.0
var _time := 0.0
var _show_off := 1.0
var _bursts := 0


## null, wenn kein Sieger mehr auf dem Platz ist.
static func play(game: Node, winners: Array) -> Node3D:
	var shown: Array = winners.filter(func(id: int) -> bool: return game._avatars.get_avatar(id) != null and game._looks.has(id))
	if shown.is_empty():
		return null
	var standing: Array = shown.filter(func(id: int) -> bool: return game._alive.has(id))
	var scene: Node3D = new()
	scene.name = "Schluss"
	scene._game = game
	scene._winner = standing[0] if not standing.is_empty() else shown[0]
	game.add_child(scene)
	scene._begin(shown)
	return scene


## So herum steht der Mech im Schlussbild: der Sieger zur Kamera, alle anderen wie zuletzt.
func facing_of(id: int, now: float) -> float:
	return lerp_angle(now, _facing, smoothstep(0.0, 0.8, _time)) if id == _winner else now


func _begin(shown: Array) -> void:
	for id: int in shown: # wer nach Punkten gewinnt, obwohl er Schrott war, steht für das Bild wieder auf
		if game_look(id)._wrecked:
			game_look(id).set_wrecked(false)
			game_look(id).build(_game._loadouts.get(id, {}), NetworkManager.get_player_color(id))
	var avatar: PlayerAvatar = _game._avatars.get_avatar(_winner)
	_focus = avatar.global_position
	_game._scenery.finish(_focus)
	var old := get_viewport().get_camera_3d()
	if old == null:
		return
	# Blick am Sieger vorbei auf den Titanen, solange dort frei ist; sonst von woanders
	var titan: Vector3 = _game._scenery.titan_spot()
	var behind := atan2(_focus.x - titan.x, _focus.z - titan.z)
	var space := get_world_3d().direct_space_state
	var head := _focus + Vector3.UP * 2.6
	var best := -1.0
	for step: float in [0.3, -0.3, 0.42, -0.42, 0.15, -0.15, 0.7, -0.7, 1.1, -1.1, 1.6, -1.6, 2.3, -2.3, PI]:
		var turn := behind + step
		var way := Vector3(sin(turn), 0, cos(turn)) * DISTANCE + Vector3.DOWN * 0.7
		var free := 1.0
		for side: float in [0.0, -2.2, 2.2]: # auch links und rechts neben der Kamera darf nichts stehen
			var end := head + way * 1.12 + Vector3(cos(turn), 0, -sin(turn)) * side
			var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(head, end, 1))
			if not wall.is_empty():
				free = minf(free, head.distance_to(wall["position"]) / head.distance_to(end) - 0.1)
		for other: PlayerAvatar in _game._avatars.avatars.values(): # Wracks nicht vor der Linse
			var offset := other.global_position - _focus
			if other != avatar and offset.dot(way.normalized()) > 0.5 and Geometry3D.get_closest_point_to_segment(other.global_position, _focus, _focus + way * free) \
					.distance_to(other.global_position) < 2.4:
				free -= 0.35
		if free > best + 0.05:
			best = free
			_facing = turn + PI
			_to = Transform3D(Basis.IDENTITY, head + way * clampf(free, 0.45, 1.0)).looking_at(_focus + Vector3.UP * 2.7 + Vector3(cos(turn), 0, -sin(turn)) * (1.9 * signf(step) if absf(step) < 0.6 else 0.0))
		if best >= 1.0:
			break
	_camera = Camera3D.new()
	_camera.near = old.near
	_camera.far = old.far
	_camera.environment = old.environment
	_camera.attributes = old.attributes
	add_child(_camera)
	_from = old.global_transform.orthonormalized()
	_from_fov = old.fov
	_camera.global_transform = _from
	_camera.fov = _from_fov
	_camera.make_current()


func game_look(id: int) -> Node3D:
	return _game._looks[id]


func _process(delta: float) -> void:
	_time += delta
	_show_off -= delta
	if _show_off <= 0.0 and _game._looks.has(_winner): # der Mech reckt abwechselnd Arm und Waffe
		_show_off = 0.9
		game_look(_winner).punch()
		game_look(_winner).recoil()
	var avatar: PlayerAvatar = _game._avatars.get_avatar(_winner)
	if avatar:
		avatar.character.rotation.y = facing_of(_winner, avatar.facing)
	if _camera == null:
		return
	var t := smoothstep(0.0, 1.0, minf(_time / TRAVEL, 1.0))
	var drift := Transform3D(Basis(Vector3.UP, sin(_time * 0.4) * 0.09), Vector3.ZERO)
	var orbit := Transform3D(Basis.IDENTITY, _focus) * drift * Transform3D(Basis.IDENTITY, -_focus) * _to
	_camera.global_transform = _from.interpolate_with(orbit, t)
	_camera.fov = lerpf(_from_fov, 56.0, t)
	if _bursts < 4 and _time > [0.8, 1.0, 2.1, 2.4][_bursts]:
		var side := _to.basis.x * (3.2 if _bursts % 2 == 0 else -3.2)
		Fx.of(_game).confetti(_focus + side + Vector3.UP * 0.4, [NetworkManager.get_player_color(_winner), PartyTheme.GOLD, Color.WHITE], 40, 1.3)
		_bursts += 1
