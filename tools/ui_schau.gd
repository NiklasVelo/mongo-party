extends Node
## Prüfbilder der Bildschirme zwischen den Spielen, ohne Server und ohne ganze Partie:
##   DISPLAY=:99 godot --path . res://tools/ui_schau.tscn -- --bilder ORDNER [--spieler N] [--nur warten,ergebnis,…]
## Namen: warten, ergebnis, zwischenstand, laden, auslosung, mutation, countdown, sieger, pause, menue, lobby,
## einstellungen. Je Bildschirm mehrere Bilder über die Zeit (NAME_0.png …).

const CmdLine := preload("res://core/cmdline.gd")
const Teams := preload("res://core/teams.gd")
const OverlayScene := preload("res://ui/round_overlay.tscn")
const NAMES := ["Josh", "Mika", "Lena", "Tim", "Nora", "Finn", "Paula", "Olli", "Emma", "Ben", "Ida", "Max"]
const HATS := ["hut_zylinder", "hut_partyhut", "hut_krone", "bart_vollbart"]

var _dir := ""
var _ids: Array[int] = []
var _only := PackedStringArray()


func _ready() -> void:
	get_tree().node_added.connect(VisualStyle.on_node_added)
	PartyTheme.install()
	get_tree().node_added.connect(PartyTheme.on_node_added)
	_dir = CmdLine.get_value("bilder", "user://schau")
	DirAccess.make_dir_recursive_absolute(_dir)
	if CmdLine.has_flag("nur"):
		_only = CmdLine.get_value("nur").split(",")
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	for i in CmdLine.get_value("spieler", "6").to_int():
		var id := i + 1
		_ids.append(id)
		NetworkManager.players[id] = { "name": NAMES[i], "color": i, "ready": i % 3 != 1, "order": id, "cosmetics": {} }
	_state()
	await _run("warten", GameManager.Phase.PLAYING, [0.4, 1.5, 3.0])
	await _run("ergebnis", GameManager.Phase.ROUND_RESULTS, [0.5, 0.9, 1.4, 2.6])
	await _run("zwischenstand", GameManager.Phase.STANDINGS, [0.6, 1.3, 1.95, 3.0])
	await _run("laden", GameManager.Phase.INTRO, [1.0])
	GameManager.team_drawn = true
	if _ids.size() % 2 == 0:
		GameManager.teams = Teams.make_teams(_ids, 2)
	await _run("auslosung", GameManager.Phase.TEAM_DRAW, [0.6, 1.4, 2.7, 5.0])
	GameManager.teams = []
	GameManager.minigame_id = "malerei"
	GameManager.mutation_id = "regen"
	await _run("mutation", GameManager.Phase.MUTATION, [0.6, 1.15, 2.5])
	GameManager.mutation_id = ""
	GameManager.minigame = Minigame.new()
	await _run("countdown", GameManager.Phase.COUNTDOWN, [0.12, 0.3, 1.1])
	GameManager.minigame.free()
	await _run("sieger", GameManager.Phase.FINAL_RESULTS, [0.4, 2.0])
	await _run("pause", GameManager.Phase.ROUND_RESULTS, [1.5])
	for scene: Array in [["menue", "res://ui/main_menu.tscn"], ["lobby", "res://lobby/lobby_screen.tscn"]]:
		if _wanted(scene[0]):
			GameManager.phase = GameManager.Phase.LOBBY
			var node: Node = load(scene[1]).instantiate()
			add_child(node)
			await _shoot(scene[0], [1.5])
			if scene[0] == "lobby":
				for tab: String in ["spind", "shop", "pass"]:
					node._bar.select(tab)
					await _shoot("reiter_" + tab, [2.5])
			node.queue_free()
	if _wanted("einstellungen"):
		var panel: Node = load("res://ui/settings_panel.gd").new()
		add_child(panel)
		await _shoot("einstellungen", [0.8])
	get_tree().quit()


func _wanted(what: String) -> bool:
	return _only.is_empty() or _only.has(what)


func _state() -> void:
	GameManager.minigame_id = "tasten_duell"
	GameManager.round_index = 2
	GameManager.rounds_total = 5
	GameManager.participants.assign(_ids)
	GameManager.round_results = []
	var totals := {}
	for i in _ids.size():
		var points := GameManager.points_for_place(i + 1, _ids.size())
		GameManager.round_results.append({ "id": _ids[i], "name": NAMES[i], "color": i, "place": i + 1, "points": points })
		totals[i] = points + (i * 5) % 14 + 2
	var order: Array = totals.keys()
	order.sort_custom(func(a: int, b: int) -> bool: return totals[a] > totals[b])
	GameManager.standings = order.map(func(i: int) -> Dictionary:
		return { "name": NAMES[i], "color": i, "total": totals[i], "connected": true, "cosmetics": {} })
	GameManager.record = { "variant": "", "value": 120.0, "name": "Josh", "date": "2026-12-11", "broken": true,
			"old": { "value": 110.0, "name": "Mika", "date": "2026-12-10" } }
	GameManager.board = { "title": "Schnellste Runde", "entries": [] }
	for i in 3:
		GameManager.board["entries"].append({ "value": 20.0 + i, "name": NAMES[i], "date": "2026-12-11" })


func _run(what: String, phase: int, times: Array) -> void:
	if not _wanted(what):
		return
	GameManager.phase = phase as GameManager.Phase
	var length: float = { GameManager.Phase.PLAYING: 83.0, GameManager.Phase.COUNTDOWN: 3.0 }.get(phase, 5.0)
	GameManager._phase_end_msec = Time.get_ticks_msec() + int(length * 1000.0)
	var overlay := OverlayScene.instantiate()
	add_child(overlay)
	if what == "pause":
		overlay._set_menu_open(true)
	await _shoot(what, times)
	overlay.queue_free()
	await get_tree().process_frame


## Bilder zu Spielzeitpunkten: Software-Grafik ist langsam, deshalb läuft die Zeit in festen Schritten.
func _shoot(what: String, times: Array) -> void:
	var time := 0.0
	for i in times.size():
		while time < times[i]:
			await get_tree().process_frame
			time += get_process_delta_time()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%d.png" % [_dir, what, i])
