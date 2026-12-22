extends Node3D
## Prüfbild der Mongo-Mechs: fünf Mechs nebeneinander, so gewählt, dass jedes Teil einmal vorkommt, von vorn und von hinten.
##   DISPLAY=:99 godot --path . --fixed-fps 20 res://tools/mech_schau.tscn -- --bilder ORDNER [--kampf N]
## Mit --kampf N statt dessen eine Runde mit N Mechs: Bauauswahl, alle Module in Aktion, Arena von oben.

const CmdLine := preload("res://core/cmdline.gd")
const Parts := preload("res://minigames/mongo_mechs/mech_parts.gd")
const MechLook := preload("res://minigames/mongo_mechs/mech_look.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const PlayerColors := preload("res://core/player_colors.gd")


func _ready() -> void:
	get_tree().node_added.connect(VisualStyle.on_node_added)
	var dir := CmdLine.get_value("bilder", "user://schau")
	DirAccess.make_dir_recursive_absolute(dir)
	if CmdLine.has_flag("kampf"):
		await _fight(dir, CmdLine.get_value("kampf").to_int())
		return
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.56, 0.66)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.7)
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 2.6, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	ground.mesh = plane
	ground.material_override = SurfaceMaterial.make(Color(0.42, 0.42, 0.4), SurfaceMaterial.Kind.STONE)
	add_child(ground)
	var looks: Array = []
	for i in 5:
		var loadout := {}
		for slot in Parts.SLOTS:
			loadout[slot] = Parts.all_ids(slot)[i]
		var root := Node3D.new()
		root.position = Vector3((i - 2) * 5.0, 0, 0)
		add_child(root)
		var look := MechLook.new()
		look.scale = Vector3.ONE * Parts.SCALE
		root.add_child(look)
		look.build(loadout, PlayerColors.get_color(i))
		var pilot: Character = CharacterScene.instantiate()
		root.add_child(pilot)
		pilot.set_color(PlayerColors.get_color(i))
		pilot.set_display_name("")
		pilot.anim = "sit"
		pilot.position.y = float(Parts.stats(loadout)["seat"]) + 0.1
		looks.append(root)
		print(loadout, " Knoten: ", look.find_children("*", "MeshInstance3D", true, false).size())
	var camera := Camera3D.new()
	camera.fov = 40.0
	add_child(camera)
	camera.make_current()
	for shot: Array in [["vorn", Vector3(-5, 6, -21)], ["hinten", Vector3(5, 7, 21)], ["nah1", Vector3(-11, 4.6, -8)], ["nah2", Vector3(6, 4.4, -8.5)]]:
		var target := Vector3(0, 2.0, 0)
		if shot[0] == "nah1":
			target = Vector3(-7.5, 2.1, 0)
		elif shot[0] == "nah2":
			target = Vector3(5.0, 2.1, 0)
		camera.look_at_from_position(shot[1], target)
		for i in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, shot[0]])
	get_tree().quit()


func _fight(dir: String, count: int) -> void:
	PartyTheme.install()
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	for i in count:
		NetworkManager.players[i + 1] = { "name": "Mech %d" % (i + 1), "color": i, "ready": true, "order": i + 1, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	var game: Minigame = load("res://minigames/mongo_mechs/mongo_mechs.tscn").instantiate()
	for i in count:
		game.players.append(i + 1)
	game.info = load("res://minigames/mongo_mechs/info.tres")
	add_child(game)
	game.setup(game.players, [])
	game.start()
	await _shot(dir, "bauen_%d" % count, 1.0)
	for i in count:
		var loadout := {}
		for slot in Parts.SLOTS:
			loadout[slot] = Parts.all_ids(slot)[(i if slot != "weapon" else i + 1) % 5]
		game._on_loadout(i + 1, loadout)
	game._begin_fight()
	# Alle eng zusammen, dann benutzt jeder sein Modul
	for i in count:
		var a := TAU * i / count
		game._avatars.get_avatar(i + 1).global_position = Vector3(8 + cos(a) * 5.0, 0.1, 10 + sin(a) * 5.0)
	await _shot(dir, "", 0.3)
	for i in count:
		game._modules.server_use(i + 1)
	game._camera.distance = 13.0
	await _shot(dir, "module1_%d" % count, 0.2)
	await _shot(dir, "module2_%d" % count, 0.9)
	# Mine unter Mech 2: muss hochgehen und Schaden machen
	var before: float = game._hp[2]
	game._modules._mines[999] = { "owner": 1, "pos": game._avatars.get_raw_position(2), "armed": 0, "until": 1 << 60 }
	game._modules.server_tick()
	print("Mine: %.0f -> %.0f LP, noch da: %s" % [before, game._hp[2], game._modules._mines.has(999)])
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.fov = 50.0
	camera.make_current()
	camera.look_at_from_position(Vector3(0, 74, 34), Vector3.ZERO)
	await _shot(dir, "arena_%d" % count, 0.2)
	get_tree().quit()


func _shot(dir: String, what: String, wait: float) -> void:
	var time := 0.0
	while time < wait:
		await get_tree().process_frame
		time += get_process_delta_time()
	if what != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, what])
