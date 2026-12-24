extends Node
## Übersichtsbilder der gemeinsamen Bausteine (minigames/shared/, docs/framework.md „Gemeinsame Bausteine“):
##   godot --path . --fixed-fps 30 res://tools/bausteine_schau.tscn -- --bilder ORDNER [--groesse 1920x1080] [--nur hud,finale]
## Bilder: hud_4, hud_12, hud_teams, treffer, effekte, landschaft, buehne, finale_1 bis _3 und bogen.png.

const CmdLine := preload("res://core/cmdline.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const HitMarker := preload("res://minigames/shared/hit_marker.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Crowd := preload("res://minigames/shared/crowd.gd")
const ShowStage := preload("res://minigames/shared/show_stage.gd")
const Finale := preload("res://minigames/shared/finale.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const Teams := preload("res://core/teams.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const NAMES := ["Josh", "Niklas", "Mika", "Alexandra-Marie W", "Tim", "Nora", "Finn", "Paula", "Olli", "Emma", "Ben", "Ida", "Max"]

var _dir := ""
var _images: Array[Image] = []
var _only := PackedStringArray()
var _game: Minigame


func _ready() -> void:
	get_tree().node_added.connect(VisualStyle.on_node_added)
	PartyTheme.install()
	get_tree().node_added.connect(PartyTheme.on_node_added)
	_dir = CmdLine.get_value("bilder", "user://schau")
	_only = CmdLine.get_value("nur").split(",", false)
	DirAccess.make_dir_recursive_absolute(_dir)
	var size := CmdLine.get_value("groesse", "1280x720").split("x")
	get_window().size = Vector2i(size[0].to_int(), size[1].to_int())
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	GameManager.phase = GameManager.Phase.PLAYING
	RenderingServer.render_loop_enabled = false
	if _wanted("hud"):
		await _hud("hud_4", 4, 0)
		await _hud("hud_12", 12, 0)
		await _hud("hud_teams", 12, 3)
	if _wanted("treffer"):
		await _hits()
	if _wanted("effekte"):
		await _effects()
	if _wanted("landschaft"):
		await _landscape()
	if _wanted("buehne"):
		await _stage()
	if _wanted("finale"):
		await _show_finale()
	_save_sheet()
	RenderingServer.render_loop_enabled = true
	get_tree().quit()


func _wanted(what: String) -> bool:
	return _only.is_empty() or _only.has(what)


## Leeres Minispiel mit so vielen Spielern, Boden, Licht und Kamera.
func _new_game(count: int, teams := 0, from := Vector3(0, 3.0, 8.0), to := Vector3(0, 1.0, 0), night := false) -> void:
	if _game:
		_game.queue_free()
		await get_tree().process_frame
	NetworkManager.players.clear()
	_game = Minigame.new()
	for i in count:
		NetworkManager.players[i + 1] = { "name": NAMES[i], "color": i, "ready": true, "order": i + 1,
				"cosmetics": { "hair": "zylinder" } if i % 4 == 0 else {} }
		_game.players.append(i + 1)
	for i in teams:
		_game.teams.append([])
	for i in count if teams > 0 else 0:
		_game.teams[i % teams].append(i + 1)
	GameManager.participants = _game.players
	GameManager.teams = _game.teams
	GameManager._phase_end_msec = Time.get_ticks_msec() + 3600000
	add_child(_game)
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.05, 0.05, 0.16) if night else Color(0.3, 0.52, 0.85)
	sky.sky_horizon_color = Color(0.16, 0.12, 0.28) if night else Color(0.75, 0.85, 0.95)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.48, 0.6) if night else Color(0.75, 0.78, 0.9)
	env.ambient_light_energy = 0.5
	var world := WorldEnvironment.new()
	world.environment = env
	_game.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.6, 0)
	sun.light_energy = 0.25 if night else 1.2
	sun.shadow_enabled = true
	_game.add_child(sun)
	var ground := LowPoly.new()
	ground.block(Vector3(90, 1, 90), Vector3(0, -0.5 - (1.5 if night else 0.0), 0), Color(0.36, 0.33, 0.42) if night else Color(0.42, 0.62, 0.34))
	ground.commit(_game, false)
	var camera := Camera3D.new()
	_game.add_child(camera)
	camera.look_at_from_position(from, to)
	camera.make_current()


func _figure(id: int, at: Vector3, turn := PI) -> Character:
	var figure: Character = CharacterScene.instantiate()
	_game.add_child(figure)
	figure.setup_for_player(id)
	figure.position = at
	figure.rotation.y = turn
	return figure


func _hud(what: String, count: int, teams: int) -> void:
	await _new_game(count, teams)
	for i in mini(count, 5):
		_figure(i + 1, Vector3(-3 + i * 1.5, 0, 0))
	var hud := HudKit.make(_game)
	var board: HudKit.Board = hud.add(HudKit.Board.new(), HudKit.TOP_RIGHT)
	board.title = "Trophäen"
	var clock: HudKit.Clock = hud.add(HudKit.Clock.new("Runde 2 von 3"), HudKit.TOP_LEFT)
	var heads: HudKit.Heads = hud.add(HudKit.Heads.new(), HudKit.TOP, Vector2(-70, 0))
	var life: HudKit.Bar = hud.add(HudKit.Bar.new("Leben", HudKit.GREEN, &"heart"), HudKit.BOTTOM_LEFT)
	var fuel: HudKit.Bar = hud.add(HudKit.Bar.new("Sprit", Color(0.4, 0.75, 1.0), &"drop"), HudKit.BOTTOM_LEFT, Vector2(0, -62))
	fuel.segments = 5
	var rings: Array[HudKit.Ring] = []
	for part: Array in [[&"bolt", &"primary", PartyTheme.GOLD], [&"shield", &"interact", Color(0.45, 0.8, 1.0)],
			[&"bomb", &"jump", Color(1.0, 0.55, 0.35)], [&"arrow", &"reload", HudKit.GREEN]]:
		var ring := HudKit.Ring.new(part[0], part[1], part[2])
		hud.add(ring, HudKit.BOTTOM_RIGHT, Vector2(-90 * (3 - rings.size()), 0))
		rings.append(ring)
	hud.add(Symbols.new(), HudKit.BOTTOM, Vector2(-110, 0))
	var scores := {}
	var extra := {}
	for id in _game.players:
		scores[id] = (id * 7) % 23 + 2
		extra[id] = { "marks": [[&"heart", HudKit.RED], [&"heart", HudKit.RED], Color(1, 1, 1, 0.2)] if id % 2 == 0 else [[&"star", PartyTheme.GOLD]] }
	if count > 4:
		extra[3]["out"] = true
		NetworkManager.players.erase(5) # Verbindung weg
		_game.player_names[5] = NAMES[4]
	board.show_scores(_game, scores, true, extra)
	heads.show_players(_game, [2])
	clock.set_time(67.0)
	life.set_value(100, 100)
	fuel.set_value(5, 5)
	await _faces(count)
	await _wait(0.4)
	life.set_value(20 if count > 4 else 62, 100)
	fuel.set_value(3, 5)
	rings[0].set_charges(3)
	rings[1].set_cooldown(4.6, 6.0)
	rings[2].set_cooldown(0.9, 5.0)
	rings[3].set_enabled(false)
	scores[1] += 14
	board.show_scores(_game, scores, true, extra)
	heads.show_players(_game, [2, 3] if count > 4 else [2])
	if count > 4:
		clock.set_time(6.3)
	await _wait(0.22) # mitten im Überholen
	await _save(what)


func _hits() -> void:
	await _new_game(3)
	_figure(2, Vector3(0, 0, -2))
	var marks := HitMarker.make(_game)
	marks.hurt(Vector3(20, 0, 8))
	marks.hurt(Vector3(-14, 0, -6), 2.0)
	marks.hurt(Vector3(0, 0, 40), 0.5)
	await _wait(0.1)
	marks.hit(true)
	await _wait(0.08)
	await _save("treffer")


func _effects() -> void:
	await _new_game(5, 0, Vector3(0, 3.4, 8.5), Vector3(0, 1.0, 0))
	var fx := Fx.of(_game)
	for i in 5:
		_figure(i + 1, Vector3(-5.0 + i * 2.5, 0, -1.2))
	fx.confetti(Vector3(-5, 0.2, 0))
	await _wait(0.45)
	fx.splinters(Vector3(-2.5, 0.5, 0), Color(0.6, 0.38, 0.2))
	fx.dust(Vector3(0, 0.1, 0), 1.2)
	fx.ring(Vector3(5, 0, -1.2), PartyTheme.GOLD, 2.4)
	fx.ring(Vector3(2.5, 1.2, -0.6), Color(0.4, 0.8, 1.0), 1.4, Vector3.BACK)
	await _wait(0.2)
	await _save("effekte")


func _landscape() -> void:
	await _new_game(2, 0, Vector3(0, 6.5, 17), Vector3(0, 1.4, 0))
	var poly := LowPoly.new(12)
	poly.house(Vector3(-5.5, 0, -2), Vector3(4, 2.4, 5), Color(0.92, 0.86, 0.74), Color(0.75, 0.28, 0.22), 0.45)
	poly.house(Vector3(4.5, 0, -4), Vector3(5, 3, 4.5), Color(0.62, 0.76, 0.85), Color(0.35, 0.36, 0.48), -0.3, false)
	for i in 16:
		var at := Vector3(-18 + i * 2.4, 0, -10 - poly.rng.randf_range(0, 5))
		if i % 2 == 0:
			poly.pine(at, poly.rng.randf_range(4, 7))
		else:
			poly.tree(at, poly.rng.randf_range(4, 6))
	poly.tree(Vector3(0, 0, 1.5), 4.0)
	poly.tree(Vector3(9.5, 0, 2.0), 3.6, Color(0.93, 0.62, 0.7))
	poly.pine(Vector3(-10.5, 0, 1.5), 4.5)
	for i in 6:
		poly.bush(Vector3(-9 + i * 3.4, 0, 3.6), 0.55)
	poly.rock(Vector3(0.9, 0.6, 0.7), Vector3(2.6, 0.2, 4.2))
	poly.fence(Vector3(-10, 0, 5.4), Vector3(-1.5, 0, 5.4))
	poly.fence(Vector3(1.5, 0, 5.4), Vector3(10, 0, 5.4))
	poly.lamp(Vector3(-1.9, 0, 4.6))
	poly.lamp(Vector3(1.9, 0, 4.6))
	poly.commit(_game)
	_figure(1, Vector3(0, 0, 5.0))
	await _wait(0.1)
	await _save("landschaft")


func _stage() -> void:
	await _new_game(4, 0, Vector3(0, 3.6, 15.5), Vector3(0, 3.0, 0), true)
	var stage := ShowStage.new()
	_game.add_child(stage)
	stage.build(Vector3(20, 9, 8), Color(0.42, 0.05, 0.4))
	for i in 4:
		_figure(i + 1, Vector3(-4.5 + i * 3.0, 0, 0))
	var crowd := Crowd.new()
	_game.add_child(crowd)
	crowd.add_rows(Vector3(-9, -1.5, 8.2), Vector3(-0.7, -1.5, 8.2), 3, Vector3(0, 0, 1.1), Teams.COLORS[0])
	crowd.add_rows(Vector3(0.7, -1.5, 8.2), Vector3(9, -1.5, 8.2), 3, Vector3(0, 0, 1.1))
	stage.set_mood(Color(0.45, 0.65, 1.0))
	stage.spot(Vector3(1.5, 0, 0))
	crowd.set_mood(0.1)
	crowd.cheer(3.0, 0)
	await _wait(1.2)
	await _save("buehne")


func _show_finale() -> void:
	await _new_game(4, 0, Vector3(0, 7.0, 13), Vector3(0, 0, 0))
	for i in 4:
		_figure(i + 1, Vector3(-3 + i * 2.0, 0, -1), 0.4 * i)
	var crowd := Crowd.new()
	_game.add_child(crowd)
	crowd.add_rows(Vector3(-12, 0, -8), Vector3(12, 0, -8), 5, Vector3(0, 0.55, -1.0), Color.TRANSPARENT, 0.9, Color(0.6, 0.58, 0.64))
	crowd.cheer(8.0)
	var hud := HudKit.make(_game)
	hud.add(HudKit.Board.new(), HudKit.TOP_RIGHT).show_scores(_game, { 1: 4, 2: 9, 3: 14, 4: 2 })
	var finale := Finale.make(_game)
	await _faces(0)
	finale.play([[3], [2], [1], [4]], Loc.msg_n("mit %d Punkt", "mit %d Punkten", 14), 4.0)
	for i in 3:
		await _wait([0.35, 0.65, 1.3][i])
		await _save("finale_%d" % (i + 1))


## Gesichter entstehen beim Zeichnen, eins je Bild.
func _faces(count: int) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 2 + count:
		await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false


func _wait(seconds: float) -> void:
	var time := 0.0
	while time < seconds:
		await get_tree().process_frame
		time += get_process_delta_time()


func _save(what: String) -> void:
	get_tree().paused = true
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	RenderingServer.render_loop_enabled = false
	get_tree().paused = false
	image.save_png("%s/%s.png" % [_dir, what])
	image.convert(Image.FORMAT_RGB8)
	_images.append(image)


func _save_sheet() -> void:
	const WIDTH := 640
	var height := WIDTH * _images[0].get_height() / _images[0].get_width()
	var sheet := Image.create(3 * WIDTH, ceili(_images.size() / 3.0) * height, false, Image.FORMAT_RGB8)
	for i in _images.size():
		var small: Image = _images[i].duplicate()
		small.resize(WIDTH, height, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(small, Rect2i(0, 0, WIDTH, height), Vector2i(i % 3 * WIDTH, i / 3 * height))
	sheet.save_png("%s/bogen.png" % _dir)


## Alle eingebauten Symbole nebeneinander, zugleich Beispiel für eine eigene Anzeige.
class Symbols extends HudKit.Widget:
	func _init() -> void:
		super()
		size = Vector2(HudKit.SYMBOLS.size() * 30 + 12, 40)

	func _draw() -> void:
		draw_style_box(HudKit.Draw.panel(), Rect2(Vector2.ZERO, size))
		for i in HudKit.SYMBOLS.size():
			HudKit.Draw.symbol(self, HudKit.SYMBOLS[i], Vector2(21 + i * 30, 20), 11.0, Color.from_hsv(i / 11.0, 0.45, 1.0))
