extends "res://tools/modus_schau.gd"
## Film von Mongo Royale für Lade-Clip, Vorschauvideo und Menübild: eine Partie mit zwölf Bots in einem Prozess
## (tools/schau/royale_partie.gd), Bild für Bild aufgenommen, mit Schnitten zu den Stellen, die etwas zeigen.
##   godot --path . --fixed-fps 30 --write-movie ORDNER/bild.png --quit-after BILDER res://tools/royale_film.tscn
## still: ohne Anzeigen und Schrift, eine Fassung für alle Sprachen. cuts: [Stelle, Sekunden im Film]; Stellen siehe _goto.

const Partie := preload("res://tools/schau/royale_partie.gd")
const Rules := preload("res://minigames/battle_royale/br_rules.gd")

@export var still := false
@export var cuts: Array = [["absprung", 3.5], ["schirm", 3.5], ["kiste", 4.5], ["kampf", 9.0], ["zone", 5.0], ["sieg", 10.0]]
@export var partie_seed := 5
@export var turbo := false

var _partie: Partie
var _game: Minigame
var _yaw := 0.0
var _view: Camera3D
var _back := false # Kamera vor der Figur, Blick zurück
var _pitch := -0.2


func _init() -> void:
	var args := CmdLine.get_args()
	args["modus"] = "battle_royale"
	args["spieler"] = "12"
	args["ohne-bot"] = ""
	args["bilder"] = "user://film"


func _ready() -> void:
	CmdLine.get_args()["saat"] = str(partie_seed)
	if still:
		CmdLine.get_args()["ohne-text"] = ""
	if turbo:
		CmdLine.get_args()["mutation"] = "turbo"
	super()


func _run(_stage: String) -> void:
	seed(partie_seed)
	GameManager.phase = GameManager.Phase.INTRO
	var game: Minigame = load(_info.scene_path).instantiate()
	_game = game
	game.name = "Minigame"
	game.info = _info
	game.mutation = GameManager.mutation_id
	game.players = GameManager.participants.duplicate()
	game.teams = GameManager.teams.duplicate(true)
	for id in game.players:
		game.player_names[id] = NetworkManager.get_player_name(id)
	GameManager.minigame = game
	_world.add_child(game)
	game.setup(game.players, game.teams)
	game._guide = null
	RenderingServer.render_loop_enabled = true
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_end_msec = Time.get_ticks_msec() + 3600000
	game.start()
	game._help.clear()
	game._loot._rng.seed = partie_seed
	game._combat._rng.seed = partie_seed
	seed(partie_seed)
	_partie = Partie.new()
	game.add_child(_partie)
	_partie.setup(game, partie_seed)
	_partie.protected = game.players.duplicate() # sonst ist die Runde vorbei, bevor die Zone kommt
	_partie.body_of(1).jump_at = 7.0
	_yaw = game._route_yaw() + 0.6
	for cut: Array in cuts:
		_goto(game, cut[0])
		_look(1.0)
		game._camera.snap_to_target()
		game._camera._arm.spring_length = 5.0 if game.on_ground(1) else 9.0
		print("SCHNITT %s bei %.1f s" % [cut[0], game._clock])
		var left: float = cut[1]
		while left > 0.0:
			await get_tree().process_frame
			left -= get_process_delta_time()
	while true: # --quit-after beendet den Film
		await get_tree().process_frame


func _process(delta: float) -> void:
	if _game == null or _partie == null:
		return
	_look(1.0 - exp(-3.2 * delta))


## Ruhige Kamera hinter der eigenen Figur; im Kampf schaut sie zum Gegner.
func _look(share: float) -> void:
	var body := _partie.body_of(1)
	var phase: int = _game._phase.get(1)
	var goal: float = body.facing
	var tilt := -0.2
	if _back:
		goal += PI
	if phase == _game.Phase.PLANE:
		goal = _game._route_yaw() + 0.6
		tilt = -0.3
	elif phase != _game.Phase.GROUND:
		tilt = -0.55
	elif body._foe != 0 and not _back:
		var to: Vector3 = _game._avatars.position_of(body._foe) - body.avatar.global_position
		goal = atan2(-to.x, -to.z) + 0.12
		tilt = -0.12
	_yaw = lerp_angle(_yaw, goal, share)
	_pitch = lerpf(_pitch, tilt, share)
	if _view: # fährt langsam heran
		_view.position.z -= get_process_delta_time() * 0.7
	_game._camera.yaw = _yaw
	_game._camera.pitch = _pitch


func _goto(game: Minigame, where: String) -> void:
	var body := _partie.body_of(1)
	if where == "zone": # ab hier fallen die ersten
		_partie.protected = [1, 2, 3, 4, 5]
	match where:
		"absprung":
			_partie.skip(5.6)
		"schirm":
			_partie.skip_until(func() -> bool: return game._phase[1] == game.Phase.CHUTE)
			_partie.skip(1.0)
		"kiste": # kurz bevor die eigene Figur eine Kiste öffnet
			_partie.skip_until(func() -> bool: return _chest_gap() < 6.5, 60.0)
		"kampf": # alle treffen sich auf dem Marktplatz
			_partie.skip_until(func() -> bool: return game._clock > 48.0, 60.0)
			_gather([Vector2(-1.5, 10.6), Vector2(-3.6, -5.6), Vector2(4.6, -6.4), Vector2(9.0, 2.2), Vector2(-9.2, 2.6), Vector2(1.6, -10.5), Vector2(6.2, 9.6), Vector2(-6.4, 12.4), Vector2(12, -8)])
			_partie.reaction = 0.15
			_partie.skip(0.6)
			if still: # ohne Anzeigen lieber der ganze Platz als der eigene Rücken
				_view = Camera3D.new()
				game.add_child(_view)
				_view.fov = 56.0
				var y: float = game._map.ground_y(0, 0)
				_view.look_at_from_position(Vector3(0.8, y + 2.3, 17.0), Vector3(0.6, y + 2.0, 0.0))
				_view.make_current()
		"zone": # auf der Flucht, die Kamera schaut zurück auf den Rand
			_partie.skip_until(func() -> bool: return game._zone.is_shrinking(game._clock) and game._zone.time_to_change(game._clock) < 26.0, 200.0)
			var circle: Array = game._zone.circle(game._clock)
			var way := Vector2(-1.0, 0.04)
			_gather([circle[0] + way * (float(circle[1]) - 3.0), circle[0] + way * (float(circle[1]) - 6.5) + Vector2(0, 3.0), circle[0] + way * (float(circle[1]) - 0.5) + Vector2(0, -3.4)])
			_back = true
		"sieg":
			_partie.protected = [1]
			_back = false
			for id: int in game._alive.duplicate():
				if id > 3:
					game._died[id] = [game.Cause.PLAYER, 1 + id % 3]
			_gather([Vector2(-1.5, 10.6), Vector2(-3.0, -4.0), Vector2(5.5, -1.0)])
			_partie.skip(0.4)


## Entfernung zur Kiste, auf die die eigene Figur gerade zuläuft.
func _chest_gap() -> float:
	var body := _partie.body_of(1)
	if body._loot.is_empty() or not body._loot["chest"]:
		return INF
	return body._loot_spot().distance_to(body.avatar.global_position)


## Die Ersten der Reihe nach an diese Stellen, jeder mit einer Waffe; alle anderen bleiben, wo sie sind.
func _gather(spots: Array) -> void:
	const KINDS := ["rifle", "smg", "shotgun", "rifle", "pistol", "rifle", "smg", "sniper", "rifle"]
	const RARITIES := [4, 3, 2, 1, 2, 3, 4, 3, 0]
	for i in spots.size():
		var body := _partie.body_of(i + 1)
		if not _game._alive.has(i + 1) or body == null:
			continue
		_game._phase[i + 1] = _game.Phase.GROUND
		body.avatar.global_position = Vector3(spots[i].x, _game._map.ground_y(spots[i].x, spots[i].y) + 0.05, spots[i].y)
		body.avatar.character.rotation.x = 0.0
		body._way.clear()
		body._loot = {}
		body._goal = Vector3.INF
		body._foe = 0
		if not body.armed():
			_game._combat.fighters[i + 1].take_in(Rules.make_item(KINDS[i], RARITIES[i]))
