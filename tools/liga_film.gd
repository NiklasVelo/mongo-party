extends "res://tools/modus_schau.gd"
## Film der Liga der Mongos für Lade-Clip, Vorschauvideo und Menübild: eine Partie mit zwölf Bots in einem Prozess
## (tools/schau/liga_partie.gd), Bild für Bild aufgenommen, mit Schnitten zu den Stellen, die etwas zeigen.
##   godot --path . --fixed-fps 30 --write-movie ORDNER/bild.png --quit-after BILDER res://tools/liga_film.tscn
## still: ohne Anzeigen und Schrift, eine Fassung für alle Sprachen. cuts: [Stelle, Sekunden im Film]; Stellen siehe _goto.

const Partie := preload("res://tools/schau/liga_partie.gd")
const Stage := preload("res://tools/schau/liga_der_mongos.gd")

@export var still := false
@export var cuts: Array = [["start", 3.5], ["kampf", 12.0], ["turm", 6.0], ["kern", 11.0]]
## Saat der Partie: andere Zahl, anderer Verlauf.
@export var partie_seed := 7
@export var zoom := 1.0

var _partie: Partie


func _init() -> void:
	var args := CmdLine.get_args()
	args["modus"] = "liga_der_mongos"
	args["spieler"] = "12"
	args["ohne-bot"] = ""
	args["moba-struct"] = "0.5"
	args["bilder"] = "user://film"


func _ready() -> void:
	if still:
		CmdLine.get_args()["ohne-text"] = ""
	super()


func _run(_stage: String) -> void:
	seed(partie_seed)
	GameManager.phase = GameManager.Phase.INTRO
	var game: Minigame = load(_info.scene_path).instantiate()
	game.name = "Minigame"
	game.info = _info
	game.players = GameManager.participants.duplicate()
	game.teams = GameManager.teams.duplicate(true)
	for id in game.players:
		game.player_names[id] = NetworkManager.get_player_name(id)
	GameManager.minigame = game
	_world.add_child(game)
	game.setup(game.players, game.teams)
	RenderingServer.render_loop_enabled = true
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_end_msec = Time.get_ticks_msec() + 3600000
	game.start()
	if game._guide:
		game._guide.clear()
		game._guide = null
	for unit in game._arena.champions(): # damit der Film mit einem Sieg des eigenen Teams endet
		unit.hp_scale = 1.2 if unit.team == 0 else 1.0
	Stage.deal(game)
	seed(partie_seed)
	_partie = Partie.new()
	game.add_child(_partie)
	_partie.setup(game)
	game._arena.camera.zoom = zoom
	for cut: Array in cuts:
		_goto(game, cut[0])
		game._arena.camera.snap()
		var left: float = cut[1]
		while left > 0.0:
			await get_tree().process_frame
			left -= get_process_delta_time()
	while true: # --quit-after beendet den Film
		await get_tree().process_frame


func _goto(game: Minigame, where: String) -> void:
	var arena = game._arena
	match where:
		"start":
			_partie.skip(1.0)
		"kampf": # die beiden Teams treffen aufeinander, man selbst ist mittendrin
			_partie.skip(9.0)
			_partie.skip_until(func() -> bool: return _near(arena) >= 7)
		"turm": # kurz bevor der gegnerische Turm fällt
			Stage.quiet(game)
			_partie.skip_until(func() -> bool: return arena.towers[1].hp < arena.towers[1].max_hp * 0.2 or arena.towers[0].hp < arena.towers[0].max_hp * 0.2, 120.0)
			_lead(arena)
		"kern":
			_partie.skip_until(func() -> bool: return arena.cores.values().any(func(u) -> bool: return u.hp < u.max_hp * 0.25), 140.0)
			_lead(arena)


func _near(arena) -> int:
	var me: Vector3 = arena._visual_pos(1)
	return arena.champions().filter(func(u) -> bool: return u.alive and arena._visual_pos(u.id).distance_to(me) < 9.0).size()


## Die Kamera folgt dem Champion, der dem Geschehen am nächsten ist.
func _lead(arena) -> void:
	var team := 0 if arena.towers[1].hp < arena.towers[0].hp or not arena.towers[1].alive else 1
	var goal: Vector3 = arena.towers[1 - team].pos if arena.towers[1 - team].alive else arena.cores[1 - team].pos
	var best = null
	for unit in arena.champions():
		if unit.team == team and unit.alive and (best == null or arena._visual_pos(unit.id).distance_to(goal) < arena._visual_pos(best.id).distance_to(goal)):
			best = unit
	if best:
		arena.avatars.local_avatar = arena.avatars.get_avatar(best.id)
