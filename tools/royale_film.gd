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
	if phase == _game.Phase.PLANE:
		goal = _game._route_yaw() + 0.6
		tilt = -0.3
	elif phase != _game.Phase.GROUND:
		tilt = -0.55
	elif body._foe != 0:
		var to: Vector3 = _game._avatars.position_of(body._foe) - body.avatar.global_position
		goal = atan2(-to.x, -to.z) + 0.12
		tilt = -0.12
	_yaw = lerp_angle(_yaw, goal, share)
	_pitch = lerpf(_pitch, tilt, share)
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
		"kampf":
			_partie.skip_until(func() -> bool: return game._clock > 45.0 and body._foe != 0 and _armed() and _near(18.0) >= 1 and _near(45.0) >= 2, 120.0)
		"zone":
			_partie.skip_until(func() -> bool: return game._zone.is_shrinking(game._clock) and _edge_gap(game) < 12.0, 150.0)
		"sieg":
			_partie.protected = [1]
			_partie.skip_until(func() -> bool: return game._alive_units().size() <= 2 and body._foe != 0, 250.0)


## Entfernung zur Kiste, auf die die eigene Figur gerade zuläuft.
func _chest_gap() -> float:
	var body := _partie.body_of(1)
	if body._loot.is_empty() or not body._loot["chest"]:
		return INF
	return body._loot_spot().distance_to(body.avatar.global_position)


func _armed() -> bool:
	return Rules.is_weapon(_game._combat.fighters[1].item())


func _near(reach: float) -> int:
	var me: Vector3 = _game._avatars.position_of(1)
	return _game.targets().filter(func(id: int) -> bool: return id != 1 and _game._avatars.position_of(id).distance_to(me) < reach).size()


func _edge_gap(game: Minigame) -> float:
	var circle: Array = game._zone.circle(game._clock)
	var me: Vector3 = game._avatars.position_of(1)
	return absf(float(circle[1]) - Vector2(me.x, me.z).distance_to(circle[0]))
