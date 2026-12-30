extends Node
## Prüfbilder von „Brückenbauer“ ohne Server (feste Zeitschritte, auch mit Software-Grafik flüssig):
##   DISPLAY=:99 godot --path . --fixed-fps 20 res://tools/bruecken_schau.tscn -- --bilder ORDNER
##       [--film 12,16] nur die Fahrt von Sekunde 12 bis 16 als Einzelbilder (bild_0000.png, mit --fixed-fps 12 für den Lade-Clip)
##       [--karten wald,eis] [--spieler N] [--zeiten 1,8,14] [--ansicht -1] [--mutation termiten]
## Tragfähige Brücken statt der Bots zeigt PLAENE=tools/bruecken_plaene davor (für die Karten ab der siebten).
## Eine bestimmte eigene Brücke: --plan DATEI, z. B. die Sprungbrücke tools/bruecken_plaene/sprung_wald.txt mit --karten wald.
## Misslungener Sprung ohne Landebahn: --plan tools/bruecken_plaene/fehlsprung_wald.txt --karten wald --zeiten 1.6,2,2.5
## Je Karte: KARTE_bau.png (beim Ziehen), KARTE_farben.png (fertig, nach Belastung gefärbt) und KARTE_tZEIT.png in der Fahrt (z. B. wald_t02.png, wald_t1.75.png).

const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/brueckenbauer/brueckenbauer.tscn")
const Rules := preload("res://minigames/brueckenbauer/bruecken_rules.gd")
const NAMES := ["Josh", "Niklas", "Mika", "Lena", "Tim", "Nora", "Finn", "Paula", "Olli", "Emma", "Ben", "Ida", "Max"]

var _dir := ""


func _ready() -> void:
	get_tree().node_added.connect(VisualStyle.on_node_added)
	PartyTheme.install()
	get_tree().node_added.connect(PartyTheme.on_node_added)
	_dir = CmdLine.get_value("bilder", "user://schau")
	RenderingServer.render_loop_enabled = false # nur die Aufnahmen zeichnen, sonst dauert es ewig
	DirAccess.make_dir_recursive_absolute(_dir)
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	var count := CmdLine.get_value("spieler", "4").to_int()
	for i in count:
		NetworkManager.players[i + 1] = { "name": NAMES[i], "color": i, "ready": true, "order": i + 1, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	var wanted := CmdLine.get_value("karten", "").split(",", false)
	for i in Rules.MAPS.size():
		if wanted.is_empty() or wanted.has(Rules.MAPS[i]["id"]):
			GameManager.round_seed = i
			await _show(i, count)
	get_tree().quit()


func _show(index: int, count: int) -> void:
	var map: Dictionary = Rules.MAPS[index]
	var game: Minigame = GameScene.instantiate()
	for i in count:
		game.players.append(i + 1)
	game.info = MinigameRegistry.get_info("brueckenbauer")
	game.mutation = CmdLine.get_value("mutation", "")
	add_child(game)
	game.setup(game.players, [])
	game.help.mark_seen("brueckenbauer")
	game.start()
	game.help.clear()
	await _wait(0.6)
	# Eigene Brücke halb fertig, gerade wird ein Teil gezogen
	var plan := _plan(map, 2)
	game._bau.use_plan(plan.slice(0, plan.size() / 10 * 5))
	await _wait(1.0)
	await _save("%s_bau" % map["id"])
	game._bau.use_plan(plan)
	await _wait(1.2)
	await _save("%s_farben" % map["id"])
	for i in range(1, count):
		game.server_plan(i + 1, _plan(map, i % 3))
	game.server_plan(1, plan)
	game.time_left = 0.05
	await _wait(0.8)
	game._view_chosen = true
	game._view = CmdLine.get_value("ansicht", "0").to_int()
	if CmdLine.has_flag("film"):
		var span := CmdLine.get_value("film").split_floats(",")
		while game._drive_time < span[0]:
			await get_tree().process_frame
		RenderingServer.render_loop_enabled = true
		var number := 0
		while game._drive_time < span[1]:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/bild_%04d.png" % [_dir, number])
			number += 1
			await get_tree().process_frame
	for text: String in CmdLine.get_value("zeiten", "2,14,21").split(","):
		while game._drive_time < text.to_float():
			await get_tree().process_frame
		await _save("%s_t%s" % [map["id"], text if "." in text else "%02d" % text.to_int()])
	game.queue_free()
	await _wait(0.2)


## Bauplan aus einer Datei (PLAENE=Ordner mit plan_KARTE.txt), sonst der eines Bots.
func _plan(map: Dictionary, level: int) -> PackedInt32Array:
	var path := CmdLine.get_value("plan", "%s/plan_%s.txt" % [OS.get_environment("PLAENE"), map["id"]])
	if level == 2 and FileAccess.file_exists(path):
		return PackedInt32Array(JSON.parse_string(FileAccess.get_file_as_string(path)))
	return Rules.bot_plan(map, level)


func _wait(seconds: float) -> void:
	var time := 0.0
	while time < seconds:
		await get_tree().process_frame
		time += get_process_delta_time()


func _save(what: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_dir, what])
	RenderingServer.render_loop_enabled = false
