extends Node
## Prüfbilder von Mongo-Taktik ohne Server (auch mit Software-Grafik, siehe tools/software_grafik.sh):
##   godot --path . --fixed-fps 20 res://tools/taktik_schau.tscn -- --bilder ORDNER [--groessen 1280x720,1024x768]
## Speichert einkauf_BxH.png (Runde 1), fundstueck_BxH.png (Runde 2), kampf_SEKUNDEN.png, huhn.png, ergebnis.png
## und symbole.png (alle Symbole).

const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/mongo_taktik/mongo_taktik.tscn")
const RoundOverlayScene := preload("res://ui/round_overlay.tscn")
const Rules := preload("res://minigames/mongo_taktik/taktik_rules.gd")
const Battle := preload("res://minigames/mongo_taktik/taktik_battle.gd")
const Icons := preload("res://minigames/mongo_taktik/taktik_icons.gd")
const NAMES := ["Lena", "Mika", "Tim", "Nora", "Finn", "Ida"]
const ME := 1

var _dir := ""
var _game: Node3D


func _ready() -> void:
	get_tree().node_added.connect(VisualStyle.on_node_added)
	PartyTheme.install()
	get_tree().node_added.connect(PartyTheme.on_node_added)
	_dir = CmdLine.get_value("bilder", "user://schau")
	DirAccess.make_dir_recursive_absolute(_dir)
	RenderingServer.render_loop_enabled = false # nur die Aufnahmen zeichnen
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.set_process(false)
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager.round_index = 2
	GameManager.rounds_total = 8
	GameManager.minigame_id = "mongo_taktik"
	GameManager.round_seed = 77
	var ids: Array[int] = []
	for i in NAMES.size():
		ids.append(i + 1)
		NetworkManager.players[i + 1] = { "name": NAMES[i], "color": i, "ready": true, "order": i }
	_game = GameScene.instantiate()
	_game.players = ids
	_game.info = MinigameRegistry.get_info("mongo_taktik")
	GameManager.minigame = _game
	add_child(_game)
	_game.setup(ids, [])
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	layer.add_child(RoundOverlayScene.instantiate())
	_game.start()
	await _show()
	get_tree().quit()


func _show() -> void:
	_save_icons()
	var rules: Rules = _game._rules
	var sizes: Array = Array(CmdLine.get_value("groessen", "1280x720").split(","))
	rules.boost_slot = Rules.board_slot(2, 1)
	_give(ME, ["volta", "volta", "frosti", "knallkopf", "angler", "gaukler", "trommler"])
	rules.players[ME].shop.assign(["volta", "tueftler", "zunder", "frosti", "saebel"])
	rules.players[ME].gold = 7
	_game._send_own(ME)
	await _wait(3.0) # Meldung ist weg
	await _save_sizes("einkauf", sizes)
	# Runde 2: Fundstücke
	rules.start_round(1)
	rules.boost_slot = Rules.board_slot(4, 2)
	rules.auto_fill(ME)
	rules.players[ME].perks.assign(["keks"])
	rules.players[ME].offer.assign(["kopierer", "stehauf", "stuhl"])
	_game._broadcast(&"_rpc_stage", _game.Stage.RESULT, 0, 1.0)
	_game._broadcast(&"_rpc_stage", _game.Stage.SHOP, 1, 25.0)
	_game._send_own(ME)
	await _wait(3.0)
	await _save_sizes("fundstueck", sizes)
	# Runde 3: Kampf
	rules.start_round(2)
	rules.boost_slot = Rules.board_slot(4, 2)
	for id: int in rules.players:
		if id != ME:
			rules.players[id].units.clear()
			_give(id, ["tueftler", "brocken", "schleuder", "pflaster", "saebel", "gaukler", "volta"])
			rules.players[id].perks.assign(["zaehne", "kaktus"])
		rules.players[id].offer.clear()
	rules.players[ME].perks.assign(["konfetti", "kuchen"])
	_give(ME, ["zunder", "tueftler", "zunder", "zunder"])
	_game._broadcast(&"_rpc_stage", _game.Stage.SHOP, 2, 25.0)
	_game._server_begin_battle()
	var next := 0.8
	var hen := false
	while _game._stage == _game.Stage.BATTLE:
		await get_tree().process_frame
		var at: float = Battle.TIME_LIMIT - _game._time_left
		if at >= next:
			await _save("kampf_%04.1f" % at)
			next += 1.5
		elif not hen and _game._battle_figures.values().any(func(f: Dictionary) -> bool: return f["state"] == Battle.State.HEN and f["hen"].visible):
			hen = true
			await _wait(0.2)
			await _save("huhn")
	await _wait(0.6)
	await _save("ergebnis")


func _give(id: int, types: Array) -> void:
	var rules: Rules = _game._rules
	for type: String in types:
		rules.players[id].gold += Rules.COSTS[type]
		rules.players[id].shop[4] = type
		rules.buy(id, 4)
	rules.auto_fill(id)


func _save_icons() -> void:
	var sheet := Image.create_empty(10 * Icons.SIZE, 3 * Icons.SIZE, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.3, 0.35, 0.3))
	var i := 0
	for id: String in _game._icons:
		var image: Image = _game._icons[id].get_image()
		image.clear_mipmaps()
		sheet.blend_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i(i % 10, i / 10) * Icons.SIZE)
		i += 1
	sheet.save_png(_dir + "/symbole.png")


func _wait(seconds: float) -> void:
	var time := 0.0
	while time < seconds:
		await get_tree().process_frame
		time += get_process_delta_time()


func _save_sizes(title: String, sizes: Array) -> void:
	for text: String in sizes:
		var parts := text.split("x")
		get_window().size = Vector2i(parts[0].to_int(), parts[1].to_int())
		await _wait(0.2)
		await _save("%s_%s" % [title, text])
	get_window().size = Vector2i(1280, 720)


func _save(title: String) -> void:
	RenderingServer.render_loop_enabled = true
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_dir, title])
	RenderingServer.render_loop_enabled = false
	print("Bild ", title)
