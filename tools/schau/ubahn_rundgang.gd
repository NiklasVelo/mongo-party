extends Node
## Rundgang durch die U-Bahn von Mongo Royale für Prüffilme: stellt die eigene Figur nacheinander an die Stellen in SHOTS.
## Aufruf: in der Liste von tools/lade_clips.sh die Zeile „battle_royale 3 4 --clip-rundgang“ statt der üblichen, dann aufnehmen.
## Mit „--clip-rundgang bahn“ bzw. „hand“ die Stellen aus SETS: Haltestellen, Zug und Tunnel bzw. die Ich-Sicht mit Waffen.

const Line := preload("res://minigames/battle_royale/br_metro_line.gd")
const Rules := preload("res://minigames/battle_royale/br_rules.gd")
## [Haltestelle (-1 im Zug, -2 im Tunnel), u, v, y (INF = Gelände), Blick nach u, v, Neigung, Zug, Schritt, Sekunden danach,
##  Gegenstand, Zustand („“, „laden“, „zielen“, „leer“)]
const SHOTS: Array = [
	[0, 8.6, -17.0, Line.PLATFORM, -4.0, 6.0, -0.08, 0, Line.Step.OPEN, 1.5],
	[4, -4.6, 12.0, Line.PLATFORM, -1.0, 30.0, -0.03, 0, Line.Step.BRAKE, -1.8],
	[0, 5.0, 24.0, INF, 0.0, 9.0, -0.12, 0, Line.Step.DRIVE, 2.0],
	[5, 9.0, 24.0, INF, 0.0, 6.0, -0.12, 0, Line.Step.DRIVE, 3.0],
	[3, 1.0, 9.0, Line.PLATFORM, 5.0, 24.0, -0.03, 0, Line.Step.BRAKE, -1.4],
	[-1, 0.0, -1.0, 0.0, 0.1, 5.0, -0.18, 0, Line.Step.DRIVE, 4.0],
]
const SETS := {
	"bahn": [
		[0, 8.6, -17.0, Line.PLATFORM, -4.0, 6.0, -0.08, 0, Line.Step.OPEN, 1.5, "rifle", ""], # Hauptstadt
		[0, 8.4, 3.0, Line.PLATFORM, 15.0, 17.0, -0.06, 0, Line.Step.DRIVE, 3.0, "smg", "laden"], # blinde Gleise
		[1, 7.9, -16.5, Line.PLATFORM, 0.0, 6.0, -0.04, 0, Line.Step.DRIVE, 4.0, "shotgun", ""], # Seitenbahnsteige, leer
		[1, -7.9, -15.5, Line.PLATFORM, -1.0, 4.0, -0.04, 0, Line.Step.OPEN, 2.0, "rifle", ""],
		[3, -2.0, -16.5, Line.PLATFORM, 0.6, 2.0, -0.02, 0, Line.Step.DRIVE, 4.0, "pistol", ""], # Mittelbahnsteig
		[3, 1.6, 9.0, Line.PLATFORM, 5.0, 24.0, -0.03, 0, Line.Step.BRAKE, -1.4, "rifle", ""],
		[3, -0.8, 9.5, Line.PLATFORM, 5.0, 2.0, -0.05, 0, Line.Step.OPEN, 2.0, "smg", ""], # Zug von der Seite
		[-1, 0.0, -3.6, 0.0, 0.1, 5.0, -0.12, 0, Line.Step.DRIVE, 4.0, "rifle", ""],
		[-2, 0.0, 0.0, Line.BED, 0.0, 1.0, 0.0, 0, Line.Step.DRIVE, 5.0, "smg", ""],
		[0, 5.0, 24.0, INF, 0.0, 9.0, -0.12, 0, Line.Step.DRIVE, 2.0, "rifle", ""],
		[5, 9.0, 24.0, INF, 0.0, 6.0, -0.12, 0, Line.Step.DRIVE, 3.0, "rifle", ""], # die letzte Stelle zeigt der Film nur kurz
	],
	"hand": [
		[3, -1.0, -15.0, Line.PLATFORM, 0.5, 6.0, -0.04, 0, Line.Step.DRIVE, 4.0, "rifle", ""],
		[3, -1.0, -15.0, Line.PLATFORM, 0.5, 6.0, -0.04, 0, Line.Step.DRIVE, 4.0, "rifle", "laden"],
		[3, -1.0, -15.0, Line.PLATFORM, 0.5, 6.0, -0.04, 0, Line.Step.DRIVE, 4.0, "rifle", "zielen"],
		[3, -1.0, -15.0, Line.PLATFORM, 0.5, 6.0, -0.04, 0, Line.Step.DRIVE, 4.0, "pistol", ""],
		[3, -1.0, -15.0, Line.PLATFORM, 0.5, 6.0, -0.04, 0, Line.Step.DRIVE, 4.0, "shotgun", ""],
		[3, -1.0, -15.0, Line.PLATFORM, 0.5, 6.0, -0.04, 0, Line.Step.DRIVE, 4.0, "sniper", ""],
		[3, -1.0, -15.0, Line.PLATFORM, 0.5, 6.0, -0.04, 0, Line.Step.DRIVE, 4.0, "rocket", ""],
		[3, -1.0, -15.0, Line.PLATFORM, 0.5, 6.0, -0.04, 0, Line.Step.DRIVE, 4.0, "grenade", ""],
		[3, -1.0, -15.0, Line.PLATFORM, 0.5, 6.0, -0.04, 0, Line.Step.DRIVE, 4.0, "medkit", ""],
		[3, -1.0, -15.0, Line.PLATFORM, 0.5, 6.0, -0.04, 0, Line.Step.DRIVE, 4.0, "knife", ""],
		[3, -1.0, -15.0, Line.PLATFORM, 0.5, 6.0, -0.04, 0, Line.Step.DRIVE, 4.0, "", "leer"],
	],
}

## Welche Stellen und wie lange jede
var shots: Array = SHOTS
var seconds := 1.35
## Mit SETS: je Stelle ein Standbild nach SETTLE gezeichneten Bildern, egal wie lange eines dauert (Software-Grafik auf einem vollen
## Rechner braucht Sekunden). tools/lade_clip.gd fragt still_ready() und ruft next_still().
var stills := false
const SETTLE := 3
var _drawn := 0
var _game: Minigame
var _index := -1
var _left := 0.0
var _figures: Array[Character] = []


func _init() -> void:
	process_priority = -100


## Andere Stellen (SETS) und so lange je Stelle, dass alle in die Aufnahme passen.
func choose(kind: String, duration: float) -> void:
	if SETS.has(kind):
		shots = SETS[kind]
		seconds = duration / shots.size()
		stills = true


func _process(delta: float) -> void:
	if GameManager.phase != GameManager.Phase.PLAYING or GameManager.minigame == null:
		return
	if _game == null:
		_game = GameManager.minigame
		_game._avatars.local_avatar.bot = false
		_game._guide = null
	if stills:
		if _game._avatars.avatars.size() == 1: # Die Mitspieler sind auf einem langsamen Rechner schon weg: allein endet die Runde sonst
			_game.players.assign(_game._avatars.avatars.keys())
			_game._end_left = -1.0
		_game._help.clear()
		for label: Control in [_game._feed, _game._center_label, _game._hint_label]:
			label.visible = false
	_left -= delta
	_drawn += 1
	if _left <= 0.0 and not (stills and _index >= 0):
		_left = seconds
		_index = (_index + 1) % shots.size()
		_show(shots[_index])
	_game._health[_game.local_id()] = 100.0
	if shots[_index].size() > 11:
		_hold(shots[_index][10], shots[_index][11])
	_look(shots[_index])


func still_ready() -> bool:
	return _index >= 0 and _drawn > SETTLE


## Nächste Stelle; false, wenn alle aufgenommen sind.
func next_still() -> bool:
	if _index + 1 >= shots.size():
		return false
	_index += 1
	_drawn = 0
	_show(shots[_index])
	return true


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
	if stop == -2:
		var ring: Array = metro.tunnels[2][8]
		own.teleport(Vector3(ring[1].x, Line.BED + 0.05, ring[1].y), 0.0)
	elif stop < 0:
		metro.ride = 1
		for frame in 3: # eine Kiste ins Bild
			_game._loot._on_ride_chest(600 + frame, _game._loot.RIDE_SPOT - Vector3(0, metro.FRAME * (frame + 1), 0))
		own.teleport(metro.frames[1] * Vector3(shot[1], 0.02, shot[2]), 0.0)
	else:
		var p := Line.place(stop, shot[1], shot[2])
		own.teleport(Vector3(p.x, (_game._map.ground_y(p.x, p.y) if shot[3] == INF else shot[3]) + 0.05, p.y), 0.0)
	own.character.rotation.x = 0.0
	_game._map_choice = 1 if _index == 3 and shots == SHOTS else 0
	if shot.size() > 11:
		var fighter = _game._combat.fighters[own.player_id]
		for slot in range(1, Rules.SLOTS):
			fighter.slots[slot] = {}
		if shot[10] not in ["", "knife"]:
			fighter.take_in(Rules.make_item(shot[10], 3 if Rules.WEAPONS.has(shot[10]) else -1))
		fighter.select(0 if shot[10] == "knife" else 1)
		fighter.dirty = true
	elif _game._combat.fighters[own.player_id].slots[1].is_empty():
		_game._combat.fighters[own.player_id].take_in(Rules.make_item("rifle", 3))
		_game._combat.fighters[own.player_id].select(1)
	for figure in _figures:
		figure.queue_free()
	_figures.clear()
	if (_index in [0, 5] and shots == SHOTS) or (shots != SHOTS and shot[0] in [-1, 0] and shot[3] != INF): # Mitspieler
		for i in mini(2, NetworkManager.players.size() - 1):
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
	if shot[0] == -2:
		var rings: Array = _game._metro.tunnels[2]
		to = rings[10][1] - rings[8][1]
	elif shot[0] < 0:
		var ahead: Vector3 = _game._metro.frames[1].basis * Vector3(shot[4], 0, shot[5])
		to = Vector2(ahead.x, ahead.z)
	else:
		to = Line.place(shot[0], shot[4], shot[5]) - Line.place(shot[0], shot[1], shot[2])
	_game._camera.yaw = atan2(-to.x, -to.y)
	_game._camera.pitch = shot[6]


## Hält den Zustand der Hand jedes Bild fest (der Spielstand käme sonst dazwischen).
func _hold(kind: String, state: String) -> void:
	var combat = _game._combat
	if state == "laden":
		combat._own_reload = float(Rules.WEAPONS[kind]["reload"]) * 0.5
	if state == "zielen":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		Input.action_press(&"aim")
	else:
		Input.action_release(&"aim")
