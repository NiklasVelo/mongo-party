extends Node
## Standbilder der Insel von Mongo Royale für Prüffilme: von oben, die Karte, jeder Ort aus Spielersicht, eine Haltestelle. Unten links
## stehen Zeichenaufrufe und Dreiecke des Bildes. Aufruf wie tools/schau/ubahn_rundgang.gd, in der Liste von tools/lade_clips.sh:
##   battle_royale 4 4 --clip-rundgang orte_gross     (Gastgeber und vier Bots = fünf Spieler: große Insel)
##   battle_royale 3 4 --clip-rundgang orte_klein
## Mindestens zehn Stellen, sonst hält das Skript die Aufnahme für misslungen.

const Line := preload("res://minigames/battle_royale/br_metro_line.gd")
const SETTLE := 3
## [Art, …]: „oben“ (Breite des Ausschnitts in m), „karte“ (x, z), „frei“ (Kamera x, Höhe, z, Ziel x, Höhe, z; Höhen über dem Boden),
## „spieler“ (Figur x, z, Blick nach x, z, Neigung), „bahn“ (Haltestelle, u, v, Blick nach u, v)
const SETS := {
	"orte_gross": [
		["oben", 512.0], ["karte", -128.0, -128.0], ["frei", -128.0, 120.0, 128.0, -140.0, 0.0, -130.0],
		["spieler", -262.0, -262.0, -304.0, -300.0, 0.12], ["spieler", -116.0, -306.0, -150.0, -330.0, 0.05], ["spieler", 15.0, -272.0, 20.0, -310.0, 0.1],
		["spieler", 76.0, -198.0, 74.0, -230.0, 0.12], ["spieler", -38.0, -205.0, -60.0, -216.0, 0.1], ["spieler", -214.0, -188.0, -224.0, -212.0, -0.03],
		["spieler", -317.0, -158.0, -318.0, -120.0, 0.06], ["spieler", -203.0, 2.0, -194.0, -34.0, 0.0], ["spieler", -299.0, 14.0, -306.0, 40.0, 0.06],
		["spieler", -192.0, 90.0, -214.0, 100.0, -0.03], ["bahn", 15, -2.0, -15.0, 0.6, 4.0], ["bahn", 8, 7.6, -15.5, 0.0, 6.0],
		["frei", -304.0, 9.0, -284.0, -304.0, 0.0, -302.0], ["frei", -318.0, 7.0, 60.0, -298.0, 1.0, 40.0], ["spieler", -144.0, -124.0, -152.0, -136.0, 0.0],
	],
	"orte_klein": [
		["oben", 256.0], ["karte", 0.0, 0.0], ["spieler", -3.0, 16.0, 3.0, -4.0, 0.05], ["spieler", -48.0, -44.0, -72.0, -62.0, 0.05],
		["spieler", 50.0, -44.0, 78.0, -72.0, 0.1], ["spieler", 6.0, -90.0, 30.0, -108.0, -0.05], ["spieler", -62.0, 73.0, -82.0, 74.0, 0.02],
		["spieler", 48.0, 70.0, 84.0, 100.0, 0.05], ["bahn", 0, 8.6, -17.0, -4.0, 6.0], ["bahn", 1, 7.6, -15.5, 0.0, 6.0],
	],
}

var shots: Array = []
var seconds := 1.0
var stills := true
var _drawn := 0
var _index := -1
var _game: Minigame
var _view := Camera3D.new()
var _numbers := Label.new()
var _fog := 0.0


func _init() -> void:
	process_priority = -100


func choose(kind: String, duration: float) -> void:
	shots = SETS[kind]
	seconds = duration / shots.size()


func _process(_delta: float) -> void:
	if GameManager.phase != GameManager.Phase.PLAYING or GameManager.minigame == null:
		return
	if _game == null:
		_game = GameManager.minigame
		_game._avatars.local_avatar.bot = false
		_game._guide = null
		_game.add_child(_view)
		_view.far = 1500.0
		_fog = _env().fog_density
		var layer := CanvasLayer.new()
		layer.layer = 90
		_numbers.position = Vector2(12, 690)
		_numbers.add_theme_font_size_override("font_size", 15)
		layer.add_child(_numbers)
		add_child(layer)
	if _game._avatars.avatars.size() == 1: # Die Mitspieler sind auf einem langsamen Rechner schon weg: allein endet die Runde sonst
		_game.players.assign(_game._avatars.avatars.keys())
		_game._end_left = -1.0
	_game._help.clear()
	for label: Control in [_game._feed, _game._center_label, _game._hint_label]:
		label.visible = false
	_drawn += 1
	if _index < 0:
		_index = 0
		_show(shots[0])
	_game._health[_game.local_id()] = 100.0
	_look(shots[_index])
	var port := get_viewport().get_viewport_rid()
	var count := func(kind: int, what: int) -> int: return RenderingServer.viewport_get_render_info(port, kind, what)
	_numbers.text = "Aufrufe %d + %d Schatten, Dreiecke %d + %d Schatten" % [count.call(0, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			count.call(1, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), count.call(0, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
			count.call(1, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)]


func still_ready() -> bool:
	return _index >= 0 and _drawn > SETTLE


func next_still() -> bool:
	if _index + 1 >= shots.size():
		return false
	_index += 1
	_drawn = 0
	_show(shots[_index])
	return true


func _env() -> Environment:
	return (_game.get_node("WorldEnvironment") as WorldEnvironment).environment


func _above(x: float, z: float, up: float) -> Vector3:
	return Vector3(x, _game._map.ground_y(x, z) + up, z)


func _show(shot: Array) -> void:
	var own: PlayerAvatar = _game._avatars.local_avatar
	_game._clock = 60.0
	_game._phase[own.player_id] = _game.Phase.GROUND
	_game._own_air = false
	_game._metro.ride = -1
	_game._map_choice = 1 if shot[0] == "karte" else 0
	_game._hud.visible = shot[0] in ["karte", "spieler", "bahn"]
	_env().fog_density = 0.0 if shot[0] == "oben" else _fog
	own.set_physics_process(true)
	own.character.rotation.x = 0.0
	match shot[0]:
		"oben":
			_view.projection = Camera3D.PROJECTION_ORTHOGONAL
			_view.size = shot[1]
			_view.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(_game._map.center.x, 220, _game._map.center.y))
			_view.make_current()
		"frei":
			_view.projection = Camera3D.PROJECTION_PERSPECTIVE
			_view.fov = 65.0
			_view.look_at_from_position(_above(shot[1], shot[3], shot[2]), _above(shot[4], shot[6], shot[5]))
			_view.make_current()
		"karte", "spieler":
			own.teleport(_above(shot[1], shot[2], 0.05), 0.0)
			_game._camera.camera.make_current()
		"bahn":
			var t := 30.0
			while _game._metro.line.wait_way(1, shot[1], t) > 9.0 or _game._metro.line.wait_way(1, shot[1], t) < 5.0:
				t += 0.5
			_game._clock = t
			_game._metro.time = t
			_game._metro._place(t)
			var p := Line.place(shot[1], shot[2], shot[3])
			own.teleport(Vector3(p.x, Line.PLATFORM + 0.05, p.y), 0.0)
			_game._camera.camera.make_current()
	_look(shot)
	_game._camera.snap_to_target()


func _look(shot: Array) -> void:
	var to := Vector2(0, -1)
	if shot[0] == "spieler":
		to = Vector2(shot[3] - shot[1], shot[4] - shot[2])
	elif shot[0] == "bahn":
		to = Line.place(shot[1], shot[4], shot[5]) - Line.place(shot[1], shot[2], shot[3])
	_game._camera.yaw = atan2(-to.x, -to.y)
	_game._camera.pitch = shot[5] if shot[0] == "spieler" else -0.04
	_game._avatars.local_avatar.facing = _game._camera.yaw
