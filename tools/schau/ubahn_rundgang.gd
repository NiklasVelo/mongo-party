extends Node
## Rundgang durch die U-Bahn von Mongo Royale für Prüffilme: stellt die eigene Figur nacheinander an die Stellen in SHOTS.
## Aufruf: in der Liste von tools/lade_clips.sh die Zeile „battle_royale 3 4 --clip-rundgang“ statt der üblichen, dann aufnehmen.

const Line := preload("res://minigames/battle_royale/br_metro_line.gd")
const Rules := preload("res://minigames/battle_royale/br_rules.gd")
## [Haltestelle, u, v, y (INF = Gelände), Blick nach u, v, Neigung, Zug, Schritt, Sekunden danach]
const SHOTS: Array = [
	[0, 8.6, -17.0, Line.PLATFORM, -4.0, 6.0, -0.08, 0, Line.Step.OPEN, 1.5],
	[4, -4.6, 12.0, Line.PLATFORM, -1.0, 30.0, -0.03, 0, Line.Step.BRAKE, -1.8],
	[0, 5.0, 24.0, INF, 0.0, 9.0, -0.12, 0, Line.Step.DRIVE, 2.0],
	[5, 9.0, 24.0, INF, 0.0, 6.0, -0.12, 0, Line.Step.DRIVE, 3.0],
	[3, 1.0, 9.0, Line.PLATFORM, 5.0, 24.0, -0.03, 0, Line.Step.BRAKE, -1.4],
	[-1, 0.0, -1.0, 0.0, 0.1, 5.0, -0.18, 0, Line.Step.DRIVE, 4.0],
]

var seconds := 1.35
var _game: Minigame
var _index := -1
var _left := 0.0
var _figures: Array[Character] = []


func _init() -> void:
	process_priority = -100


func _process(delta: float) -> void:
	if GameManager.phase != GameManager.Phase.PLAYING or GameManager.minigame == null:
		return
	if _game == null:
		_game = GameManager.minigame
		_game._avatars.local_avatar.bot = false
		_game._guide = null
	_left -= delta
	if _left <= 0.0:
		_left = seconds
		_index = (_index + 1) % SHOTS.size()
		_show(SHOTS[_index])
	_game._health[_game.local_id()] = 100.0
	_look(SHOTS[_index])


func _show(shot: Array) -> void:
	var metro = _game._metro
	var stop: int = shot[0]
	var t := 40.0
	while t < 400.0:
		var state: Dictionary = metro.line.train_at(shot[7], t)
		if state["step"] == shot[8] and (state["stop"] == stop or stop < 0 or shot[8] == Line.Step.DRIVE):
			break
		t += 0.05
	t += shot[9]
	_game._clock = t
	metro.time = t
	metro._place(t)
	var own: PlayerAvatar = _game._avatars.local_avatar
	_game._phase[own.player_id] = _game.Phase.GROUND
	_game._own_air = false
	own.set_physics_process(true)
	own.controls_enabled = true
	metro.ride = -1
	if stop < 0:
		metro.ride = 1
		for frame in 3: # eine Kiste ins Bild
			_game._loot._on_ride_chest(600 + frame, _game._loot.RIDE_SPOT - Vector3(0, metro.FRAME * (frame + 1), 0))
		own.teleport(metro.frames[1] * Vector3(shot[1], 0.02, shot[2]), 0.0)
	else:
		var p := Line.place(stop, shot[1], shot[2])
		own.teleport(Vector3(p.x, (_game._map.ground_y(p.x, p.y) if shot[3] == INF else shot[3]) + 0.05, p.y), 0.0)
	own.character.rotation.x = 0.0
	_game._map_choice = 1 if _index == 3 else 0
	if _game._combat.fighters[own.player_id].slots[1].is_empty():
		_game._combat.fighters[own.player_id].take_in(Rules.make_item("rifle", 3))
		_game._combat.fighters[own.player_id].select(1)
	for figure in _figures:
		figure.queue_free()
	_figures.clear()
	if _index in [0, 5]: # Mitspieler
		for i in 2:
			var figure: Character = preload("res://core/character/character.tscn").instantiate()
			(metro.wagon_node(1) if stop < 0 else _game).add_child(figure)
			figure.setup_for_player(NetworkManager.players.keys()[i + 1])
			var spot := Vector3(0.5 - i, 0, 1.6 + i * 1.3)
			if stop >= 0:
				var way := (Line.place(stop, shot[4], shot[5]) - Line.place(stop, shot[1], shot[2])).normalized()
				spot = own.global_position + Vector3(way.x, 0, way.y) * (4.0 + i * 2.0) + Vector3(-way.y, 0, way.x) * (i * 1.6 - 1.2)
				spot.y = Line.PLATFORM
			figure.position = spot
			_figures.append(figure)
	_look(shot)
	_game._camera.snap_to_target()


func _look(shot: Array) -> void:
	var to: Vector2
	if shot[0] < 0:
		var ahead: Vector3 = _game._metro.frames[1].basis * Vector3(shot[4], 0, shot[5])
		to = Vector2(ahead.x, ahead.z)
	else:
		to = Line.place(shot[0], shot[4], shot[5]) - Line.place(shot[0], shot[1], shot[2])
	_game._camera.yaw = atan2(-to.x, -to.y)
	_game._camera.pitch = shot[6]
