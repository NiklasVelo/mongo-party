extends Node
## Prüfbilder eines beliebigen Minispiels, ohne Server und ohne Netz. Baut die Runde wie der GameManager auf
## (setup, start), lässt sie in festen Zeitschritten laufen und speichert zu festen Zeiten Bilder:
##   godot --path . --fixed-fps 30 res://tools/modus_schau.tscn -- --modus sumo_ring --spieler 4 --zeiten 2,10,30 --bilder ORDNER
## Ohne Grafikkarte vorher tools/software_grafik.sh (docs/framework.md, „Gemeinsame Bausteine“).
##
##   --modus ID        Minispiel (Ordnername)
##   --spieler N       1 bis 12, Standard 4; der erste ist man selbst
##   --karte K         wie --map K; ist K eine Zahl, wird sie auch die Saat der Runde (Karten aus round_seed)
##   --saat N          Saat der Runde, Standard 1
##   --zeiten 2,10,30  Sekunden nach dem Start, Standard 2,10. 0 = noch im Aufbau, vor start()
##   --bilder ORDNER   Standard user://schau
##   --groesse BxH     Standard 1280x720; mit Software-Grafik geht auch 1920x1080 ohne größeren Bildschirm
##   --teams N         in N Teams statt solo
##   --mutation ID     mit dieser Mutation
##   --zuschauen       man selbst spielt nicht mit
##   --letzte          letzte Runde der Partie (Finale) statt der ersten
##   --ohne-bot        die eigene Figur steht still (sonst spielt sie der Bot des Minispiels)
##   --ohne-anzeigen   ohne HUD
##   --probe           als wäre man neu: mit Probephase davor (minigames/shared/practice.gd) bzw. mit der Führung in der Runde
##                     (Wegweiser, Zeiger; minigames/shared/game_help.gd), sonst nie; dazu --ohne-bot
##   --lang en         Anzeigen in dieser Sprache (docs/sprachen.md)
##   --lagen a,b       statt nur zuzusehen, je Lage ein Durchlauf: vorher ruft das Werkzeug
##                     res://tools/schau/<ID>.gd auf, siehe unten
##
## Bilder: ID[_KARTE]_Ns[_LAGE]_tSS.png, dazu ID…_ende.png, falls die Runde vorher endet, und bei mehreren
## Bildern ein Bogen ID…_bogen.png. Die Mitspieler sind stumme Figuren: Ihre Eingaben kämen übers Netz.
##
## Besondere Lagen (Finale, voller Endstand …): tools/schau/<ID>.gd mit
##   static func lage(game: Minigame, name: String) -> void     # nach start(); darf await benutzen
## Endet mit 1, wenn es das Minispiel nicht gibt oder kein Bild entstand.

const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const Teams := preload("res://core/teams.gd")
const Practice := preload("res://minigames/shared/practice.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const NAMES := ["Josh", "Niklas", "Mika", "Alexandra-Marie W", "Tim", "Nora", "Finn", "Paula", "Olli", "Emma", "Ben", "Ida", "Max"]
const HATS := ["zylinder", "", "partyhut", "", "", "koenigskrone"]

var _dir := ""
var _info: MinigameInfo
var _world: Node3D
var _images: Array[Image] = []
var _finished := false


func _ready() -> void:
	Languages.apply(CmdLine.get_value("lang", Languages.ORIGINAL))
	get_tree().node_added.connect(VisualStyle.on_node_added)
	PartyTheme.install()
	Practice.test_mode = 1 if CmdLine.has_flag("probe") else 0
	get_tree().node_added.connect(PartyTheme.on_node_added)
	_info = MinigameRegistry.get_info(CmdLine.get_value("modus"))
	if _info == null:
		printerr("Kein Minispiel „%s“ (--modus)." % CmdLine.get_value("modus"))
		get_tree().quit(1)
		return
	_dir = CmdLine.get_value("bilder", "user://schau")
	DirAccess.make_dir_recursive_absolute(_dir)
	var size := CmdLine.get_value("groesse", "1280x720").split("x")
	get_window().size = Vector2i(size[0].to_int(), size[1].to_int())
	if not CmdLine.has_flag("ohne-bot"):
		CmdLine.get_args()["bot"] = ""
	if CmdLine.has_flag("karte"):
		CmdLine.get_args()["map"] = CmdLine.get_value("karte")
	seed(1)
	# Dieselben Knoten wie im Spiel: Minispiele hängen unter Main/World
	var main := Node.new()
	main.name = "Main"
	_world = Node3D.new()
	_world.name = "World"
	main.add_child(_world)
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	RenderingServer.render_loop_enabled = false # nur die Aufnahmen zeichnen, sonst dauert es ewig
	_setup_round()
	var stages := CmdLine.get_value("lagen").split(",", false)
	if stages.is_empty():
		await _run("")
	for stage in stages:
		await _run(stage)
	if _images.size() > 1:
		_save_sheet()
	print("%d Bilder in %s" % [_images.size(), _dir])
	RenderingServer.render_loop_enabled = true
	get_tree().quit(0 if not _images.is_empty() else 1)


## Zustand von NetworkManager und GameManager wie in einer laufenden Runde auf dem Rechner des Gastgebers.
func _setup_round() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	var ids: Array[int] = []
	var first := 2 if CmdLine.has_flag("zuschauen") else 1
	for i in clampi(CmdLine.get_value("spieler", "4").to_int(), 1, NetworkManager.MAX_PLAYERS):
		var hat: String = HATS[i % HATS.size()]
		NetworkManager.players[first + i] = { "name": NAMES[i], "color": i, "ready": true, "order": i + 1,
				"cosmetics": {} if hat == "" else { "hair": hat } }
		ids.append(first + i)
	GameManager.participants = ids
	GameManager.minigame_id = _info.id
	GameManager.rounds_total = 3
	GameManager.round_index = 3 if CmdLine.has_flag("letzte") else 1
	GameManager.mutation_id = CmdLine.get_value("mutation", "")
	var map := CmdLine.get_value("karte")
	GameManager.round_seed = CmdLine.get_value("saat", map if map.is_valid_int() else "1").to_int()
	Teams.set_override(_info.team_names, _info.team_colors)
	var count := CmdLine.get_value("teams", "0").to_int()
	if count == 0 and not _info.supports_solo:
		var possible := _info.team_counts_for(ids.size())
		count = 2 if possible.is_empty() else possible[0]
	GameManager.teams = []
	if count > 0:
		for i in count:
			GameManager.teams.append([])
		for i in ids.size():
			GameManager.teams[i % count].append(ids[i])


func _run(stage: String) -> void:
	_finished = false
	GameManager.phase = GameManager.Phase.INTRO
	if CmdLine.has_flag("probe"): # jeder Durchlauf wie beim ersten Mal, ohne das Gemerkte des Spielers anzufassen
		GameHelp.store_path = "user://hilfen_schau.cfg"
		GameHelp.forget_all()
	var game: Minigame = load(_info.scene_path).instantiate()
	game.name = "Minigame"
	game.info = _info
	game.mutation = GameManager.mutation_id
	game.players = GameManager.participants.duplicate()
	game.teams = GameManager.teams.duplicate(true)
	for id in game.players:
		game.player_names[id] = NetworkManager.get_player_name(id)
	game.finished.connect(func(ranking: Array) -> void:
		print("Runde zu Ende, Rangliste: ", ranking)
		_finished = true)
	GameManager.minigame = game
	_world.add_child(game)
	game.setup(game.players, game.teams)
	# Erste Bilder zeichnen: Shader und Gesichter (eins je Bild) entstehen dabei
	RenderingServer.render_loop_enabled = true
	for i in 4 + game.players.size():
		await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false
	var base := _info.id
	if CmdLine.has_flag("karte"):
		base += "_" + CmdLine.get_value("karte")
	if game.mutation != "":
		base += "_" + game.mutation
	base += "_%ds" % game.players.size()
	if game.is_team_mode():
		base += "_%dteams" % game.teams.size()
	if stage != "":
		base += "_" + stage
	var times := CmdLine.get_value("zeiten", "2,10").split_floats(",")
	times.sort()
	if times.has(0.0):
		await _save(base + "_aufbau")
	GameManager.phase = GameManager.Phase.PLAYING
	# Restzeit läuft in echter Zeit, hier aber zählen Zeitschritte: weit weg setzen
	GameManager._phase_end_msec = Time.get_ticks_msec() + 3600000
	game.start()
	if stage != "":
		var script: Script = load("res://tools/schau/%s.gd" % _info.id)
		await script.lage(game, stage)
	var time := 0.0
	for goal in times:
		if goal <= 0.0:
			continue
		while time < goal and not _finished:
			await get_tree().process_frame
			time += get_process_delta_time()
		if _finished:
			await _save(base + "_ende")
			break
		await _save("%s_t%s" % [base, ("%05.1f" % goal).trim_suffix(".0").replace(".", "_")])
	GameManager.phase = GameManager.Phase.LOBBY
	GameManager.minigame = null
	game.queue_free()
	await get_tree().process_frame


## Hält das Spiel an, zeichnet und speichert.
func _save(what: String) -> void:
	var hidden: Array[CanvasLayer] = []
	if CmdLine.has_flag("ohne-anzeigen"):
		for layer: CanvasLayer in _world.find_children("*", "CanvasLayer", true, false):
			if layer.visible:
				layer.hide()
				hidden.append(layer)
	get_tree().paused = true
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	RenderingServer.render_loop_enabled = false
	get_tree().paused = false
	for layer in hidden:
		if is_instance_valid(layer):
			layer.show()
	image.save_png("%s/%s.png" % [_dir, what])
	image.convert(Image.FORMAT_RGB8)
	_images.append(image)
	print("Bild %s.png" % what)


## Alle Bilder verkleinert auf einem Bogen, zum schnellen Ansehen.
func _save_sheet() -> void:
	const WIDTH := 800
	var height := WIDTH * _images[0].get_height() / _images[0].get_width()
	var columns := 2 if _images.size() <= 6 else 3
	var sheet := Image.create(columns * WIDTH, ceili(_images.size() / float(columns)) * height, false, Image.FORMAT_RGB8)
	for i in _images.size():
		var small: Image = _images[i].duplicate()
		small.resize(WIDTH, height, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(small, Rect2i(0, 0, WIDTH, height), Vector2i(i % columns * WIDTH, i / columns * height))
	sheet.save_png("%s/%s_%ds_bogen.png" % [_dir, _info.id, GameManager.participants.size()])
