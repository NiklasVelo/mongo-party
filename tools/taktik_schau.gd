extends Node
## Prüfbilder von Mongo-Taktik ohne Server (auch mit Software-Grafik, siehe tools/software_grafik.sh):
##   godot --path . --fixed-fps 20 res://tools/taktik_schau.tscn -- --bilder ORDNER [--groessen 1280x720,1024x768]
##       [--film] statt der Bilder die Einzelbilder für den Lade-Clip: bild_0000.png … und zeiten.txt, dann mit
##       tools/lade_clip_film.gd zum Film (so wie in tools/lade_clips.sh). Dazu --fixed-fps 12 --resolution 960x540
##       [--plaetze] nur die Plätze auf dem Brett und „Bereit“: plaetze_frei, plaetze_voll (Meldung), plaetze_bereit,
##       plaetze_mehr („+1 Platz“ in Runde 2) und plaetze_schritte (Führung für Neulinge)
##       [--lang en] Anzeigen in dieser Sprache (docs/sprachen.md)
## Speichert einkauf_BxH.png (Runde 1), fundstueck_BxH.png (Runde 2), kampf_SEKUNDEN.png, huhn.png, ergebnis.png
## und symbole.png (alle Symbole).

const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/mongo_taktik/mongo_taktik.tscn")
const RoundOverlayScene := preload("res://ui/round_overlay.tscn")
const Rules := preload("res://minigames/mongo_taktik/taktik_rules.gd")
const Battle := preload("res://minigames/mongo_taktik/taktik_battle.gd")
const Icons := preload("res://minigames/mongo_taktik/taktik_icons.gd")
const NAMES := ["Lena", "Niklas", "Mika", "Tim", "Nora", "Finn"]
const ME := 1

var _dir := ""
var _game: Node3D


func _ready() -> void:
	Languages.apply(CmdLine.get_value("lang", Languages.ORIGINAL))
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
	if CmdLine.has_flag("plaetze"):
		await _show_places(sizes)
		return
	rules.boost_slot = Rules.board_slot(2, 1)
	_give(ME, ["volta", "volta", "frosti", "knallkopf", "angler", "gaukler", "trommler"])
	rules.players[ME].shop.assign(["volta", "tueftler", "zunder", "frosti", "saebel"])
	rules.players[ME].gold = 7
	_game._send_own(ME)
	await _wait(3.0) # Meldung ist weg
	if CmdLine.has_flag("film"):
		await _film()
		return
	await _save_sizes("einkauf", sizes)
	# Runde 2: Fundstücke
	rules.start_round(1)
	rules.boost_slot = Rules.board_slot(4, 2)
	rules.auto_fill(ME)
	rules.players[ME].perks.assign(["keks"])
	rules.players[ME].offer.assign(["kopierer", "stehauf", "stuhl"])
	_game._broadcast(&"_rpc_stage", _game.Stage.RESULT, 0, 1.0)
	_game._broadcast(&"_rpc_stage", _game.Stage.SHOP, 1, _game.SHOP_TIME[1])
	_game._send_own(ME)
	await _wait(3.0)
	await _save_sizes("fundstueck", sizes)
	_start_battle()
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


## Freie Plätze, volles Brett mit Meldung, „Bereit“, ein Platz mehr in Runde 2.
func _show_places(sizes: Array) -> void:
	var rules: Rules = _game._rules
	rules.boost_slot = Rules.board_slot(2, 1)
	rules.players[ME].gold = 100
	for type: String in ["volta", "frosti", "knallkopf", "angler", "trommler", "saebel"]:
		rules.players[ME].shop[0] = type
		rules.buy(ME, 0)
	rules.players[ME].shop.assign(["volta", "tueftler", "zunder", "frosti", "saebel"])
	rules.players[ME].gold = 3
	_place(0, Rules.board_slot(2, 1))
	_place(1, Rules.board_slot(4, 0))
	await _wait(3.0)
	await _save_sizes("plaetze_frei", sizes)
	_game._guiding = true
	await _wait(0.4)
	await _save_sizes("plaetze_schritte", sizes)
	_game._guiding = false
	_game._hud.steps.visible = false
	_game._help.point_off()
	_place(2, Rules.board_slot(3, 0))
	_place(3, Rules.board_slot(1, 2))
	await _wait(1.5)
	for size: String in sizes: # die Meldung bleibt nicht lange
		_game._pick_slot(4)
		_game._pick_slot(Rules.board_slot(5, 1))
		await _save_sizes("plaetze_voll", [size])
	_game._hud.ready_pressed.emit()
	await _wait(3.0)
	await _save_sizes("plaetze_bereit", sizes)
	_game._server_begin_battle()
	_game._server_begin_shop(1)
	_game._move_camera(10.0)
	await _wait(0.9)
	await _save_sizes("plaetze_mehr", sizes)


func _place(bench: int, slot: int) -> void:
	_game._rules.move(ME, _game._rules.unit_at(ME, bench), slot)
	_game._send_own(ME)


## Runde 3, abends am Burgtor: starke Mannschaften auf allen Brettern.
func _start_battle() -> void:
	var rules: Rules = _game._rules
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
	_game._broadcast(&"_rpc_stage", _game.Stage.SHOP, 2, _game.SHOP_TIME[2])
	_game._server_begin_battle()


## Lade-Clip: Karten decken sich auf, ein Kauf macht drei gleiche voll, dann der Anfang eines Kampfs.
func _film() -> void:
	_game._hud._shop_types = []
	_game._send_own(ME)
	await _record(1.0)
	_game._rpc_buy(0)
	await _record(0.9)
	_start_battle()
	_game._hud._versus._time = 9.0 # im kurzen Clip gleich der Kampf
	_game._move_camera(10.0)
	_game._scenery._mood = _game._scenery.MOODS[2].duplicate()
	await _wait(1.6)
	await _record(3.1)


var _frames := 0
var _times := PackedStringArray()


func _record(seconds: float) -> void:
	RenderingServer.render_loop_enabled = true
	var time := 0.0
	while time < seconds:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/bild_%04d.png" % [_dir, _frames])
		_times.append(str(roundi(_frames * get_process_delta_time() * 1000.0)))
		_frames += 1
		await get_tree().process_frame
		time += get_process_delta_time()
	RenderingServer.render_loop_enabled = false
	var file := FileAccess.open(_dir + "/zeiten.txt", FileAccess.WRITE)
	file.store_string("\n".join(_times) + "\n")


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
