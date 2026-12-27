extends Node
## Test: Die Rundenanzeige oben links („Runde 3 / 8 – Titel: Mutation“, ui/round_overlay.gd) steht in keinem
## Minispiel auf einer anderen Anzeige. Alle Minispiele laufen wie im Spiel durch den Rundenablauf: solo mit
## vielen und wenigen Spielern, in jeder Team-Aufteilung, mit jeder Mutation, mit langen Namen und mit
## „Du schaust zu“. Zu mehreren Zeiten und in sechs Bildschirmformaten werden die Rechtecke verglichen.
##   godot --headless --path . res://tools/rundenanzeige_test.tscn
## Einzelne Minispiele: … -- --nur schleuder_mongos,sumo_ring
## Zum Suchen: --zeiten 0.2,5,15 (Sekunden nach dem Start), --verdeckt nennt auch Anzeigen, die gerade
## ausgeblendet sind, aber dort lägen (kein Fehler), --bilder ORDNER speichert den oberen Rand (--hoehe 220)
## in 1280 × 720 (braucht Grafik), --eine spielt je Minispiel nur eine volle Runde (wie bei --bilder).
## Testlauf-Teile: 4
## Testlauf-Zeit: 900
##
## Was zählt: Beschriftungen (nur so breit wie ihr Text), Knöpfe, Kästen, Balken, Bilder und alles, was selbst
## zeichnet. Was den ganzen Bildschirm füllt (Tönung, Rahmen), zählt nicht; zeichnet so eine Fläche einzelne
## Anzeigen, nennt sie sie mit hud_rects() -> Array[Rect2].

const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ModeSettings := preload("res://core/mode_settings.gd")
const RoundOverlayScene := preload("res://ui/round_overlay.tscn")
const Teams := preload("res://core/teams.gd")
const TeamStart := preload("res://tools/team_start.gd")

const MAX := 12
## Fenster, wie sie vorkommen, als logische Fläche (canvas_items/expand: nie kleiner als 1280 × 720):
## 16:9, 16:10, 4:3, 5:4, 21:9, 32:9.
const CANVASES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1280, 960), Vector2i(1280, 1024),
		Vector2i(1720, 720), Vector2i(2560, 720)]
## So viel Luft bleibt mindestens (Pixel).
const GAP := 2.0
const TIMES := "0.2,3"
## Dazu in der ersten Aufstellung jedes Minispiels: Manche Anzeige kommt erst nach einer Auswahl.
const LATE := 20.0

var _failed := 0
var _checks := 0
var _ids: Array[int] = []
var _overlay: Control
var _boards := 0 # so viele Minispiele liefen bis zu den Tafeln danach
var _seen := {} # gemeldete Funde, damit jeder nur einmal je Aufstellung dasteht


func _ready() -> void:
	await _start()
	for canvas in CANVASES:
		await _resize(canvas)
		_check(_overlay.size == Vector2(canvas), "Bildschirm %s kommt nicht an: %s" % [canvas, _overlay.size])
	var split := CmdLine.get_value("teil", "1/1").split("/")
	var infos := MinigameRegistry.all_infos()
	for i in infos.size():
		if CmdLine.has_flag("nur") and not CmdLine.get_value("nur").split(",").has(infos[i].id):
			continue
		if i % maxi(1, int(split[1])) == int(split[0]) - 1:
			await _test_minigame(infos[i])
	_check(_boards > 0 or CmdLine.has_flag("bilder"), "Rundenergebnis und Zwischenstand kamen nie")
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


## Baut die Bühne auf wie die Hauptszene des Spiels.
func _start() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	# Aussehen wie im Spiel, sonst sind Ränder und Schrift schmaler
	PartyTheme.install()
	get_tree().node_added.connect(PartyTheme.on_node_added)
	if CmdLine.has_flag("bilder"):
		get_tree().node_added.connect(VisualStyle.on_node_added)
		RenderingServer.render_loop_enabled = false
	var main := Node.new()
	main.name = "Main"
	var world := Node3D.new()
	world.name = "World"
	main.add_child(world)
	var ui := CanvasLayer.new()
	ui.layer = 10
	main.add_child(ui)
	get_tree().root.add_child.call_deferred(main)
	await _frames(2)
	GameManager.set_process(false) # die Phasen schaltet der Test weiter
	_overlay = RoundOverlayScene.instantiate()
	ui.add_child(_overlay)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _resize(canvas: Vector2i) -> void:
	get_window().size = canvas
	await _frames(2)


# --- Rundenablauf ------------------------------------------------------------------

func _test_minigame(info: MinigameInfo) -> void:
	var begin := Time.get_ticks_msec()
	var _scene := load(info.scene_path) # bleibt so im Cache
	var played := {}
	var fewest := maxi(2, info.min_players)
	if CmdLine.has_flag("bilder") or CmdLine.has_flag("eine"): # zum Nachsehen reicht die volle Runde, wenn möglich mit einer Mutation (langer Titel)
		var counts := info.shown_team_counts(MAX)
		var solo := info.supports_solo or not info.mutations.is_empty()
		await _play(info, MAX, 0 if solo or counts.is_empty() else counts[0], info.mutations[0].id if info.mutations else "")
		return
	for count in range(MAX, fewest - 1, -1):
		if info.supports_solo and (count == fewest or not played.has("solo")):
			played["solo"] = true
			await _play(info, count, 0, "", played.size() == 1)
		for mutation in info.mutations:
			if count >= mutation.min_players and not played.has(mutation.id):
				played[mutation.id] = true
				await _play(info, count, 0, mutation.id, played.size() == 1)
		for team_count: int in info.shown_team_counts(count):
			if not played.has(team_count):
				played[team_count] = true
				await _play(info, count, team_count, "", played.size() == 1)
	_check(not played.is_empty(), "%s: keine Aufstellung gefunden" % info.id)
	print("%-20s %d Aufstellungen, %.1f s" % [info.id, played.size(), (Time.get_ticks_msec() - begin) / 1000.0])


## first: die erste Aufstellung dieses Minispiels, dann auch spät in der Runde und auf den Tafeln danach.
func _play(info: MinigameInfo, count: int, team_count: int, mutation: String, first := false) -> void:
	var what := "%s, %d Spieler%s%s" % [info.id, count, ", %d Teams" % team_count if team_count > 0 else "",
			", " + mutation if mutation != "" else ""]
	NetworkManager.players.clear()
	_ids.clear()
	for id in range(1, count + 1):
		# 16 Zeichen: länger darf ein Name nicht sein
		NetworkManager.players[id] = { "name": "Alexandra Mey %02d" % id, "color": id - 1, "ready": true,
				"order": id, "cosmetics": {} }
		_ids.append(id)
	GameManager._scores.clear()
	GameManager.phase = GameManager.Phase.LOBBY
	GameManager.rounds_total = GameManager.MAX_ROUNDS
	GameManager.round_index = GameManager.MAX_ROUNDS - 2 # die nächste Runde: der längste Text
	var chances := {}
	for m in info.mutations:
		chances[ModeSettings.key(info, m)] = 100 if m.id == mutation else 0
	GameManager.mode_settings = { "off": [], "chances": chances }
	TeamStart.start_round(info, _ids, team_count)
	if not info.team_match_variant:
		GameManager.teams = Teams.make_teams(_ids, team_count) if team_count > 0 else []
	while GameManager.phase != GameManager.Phase.INTRO:
		GameManager._advance()
	var game: Minigame = GameManager.minigame
	if game == null or game.info != info or game.teams.size() != team_count or game.mutation != mutation:
		_check(false, what + ": lädt nicht")
		GameManager._server_return_to_lobby()
		return
	await get_tree().physics_frame
	GameManager._advance() # Countdown
	if not CmdLine.has_flag("bilder"):
		await _look(what + ", Countdown", game)
	GameManager._advance() # los
	var time := 0.0
	var goals := CmdLine.get_value("zeiten", TIMES).split_floats(",")
	if first and not CmdLine.has_flag("zeiten"):
		goals.append(LATE)
	for goal in goals:
		# Schneller als in echt: Für die Anzeigen zählt nur, dass etwas passiert
		Engine.time_scale = 4.0
		while time < goal and GameManager.phase == GameManager.Phase.PLAYING:
			await get_tree().process_frame
			time += get_process_delta_time()
			_watch(what, game)
		Engine.time_scale = 1.0
		if GameManager.phase == GameManager.Phase.PLAYING:
			await _look("%s, %.1f s" % [what, goal], game)
	if GameManager.phase == GameManager.Phase.PLAYING:
		await _look(what + ", beim Zuschauen", game, true)
	if first and GameManager.phase == GameManager.Phase.PLAYING and not CmdLine.has_flag("bilder"):
		game.force_finish()
	if first and GameManager.phase == GameManager.Phase.ROUND_RESULTS:
		await _look(what + ", Rundenergebnis", game, false, _overlay._board)
		GameManager._advance()
		await _frames(1) # erst dann ist das Minispiel ganz weg
		if GameManager.phase == GameManager.Phase.STANDINGS:
			await _look(what + ", Zwischenstand", null, false, _overlay._board)
		_boards += 1
	_seen.clear()
	GameManager._server_return_to_lobby()
	await _frames(2)


## Jedes Bild während des Spiels (tools/sprachen_spiele_test.gd schaut hier nach Texten).
func _watch(_what: String, _game: Minigame) -> void:
	pass


# --- Rechtecke ---------------------------------------------------------------------

## Vergleicht in jedem Bildschirmformat die Rundenanzeige mit allen Anzeigen des Spiels, oder mit denen auf board.
func _look(what: String, game: Minigame, spectating := false, board: Control = null) -> void:
	for canvas: Vector2i in CANVASES.slice(0, 1) if CmdLine.has_flag("bilder") else CANVASES:
		if spectating:
			game.show_spectating(_ids[-1])
		await _resize(canvas)
		if board == null and (not is_instance_valid(game) or GameManager.minigame != game):
			return
		var label: Label = _overlay.get_node("%RoundLabel")
		var taken := label.get_global_rect()
		_check(label.is_visible_in_tree() and label.text.contains(GameManager.get_current_info().title) and taken.size.x > 100.0 and taken.size.y > 20.0,
				"%s: Rundenanzeige fehlt" % what)
		for part: Array in _parts(_controls(game) if board == null else board.find_children("*", "Control", true, false), taken.grow(GAP)):
			var key := "%s|%s" % [canvas, part[1]]
			if not _seen.has(key):
				_seen[key] = true
				if part[2]:
					_check(false, "%s, %dx%d: Rundenanzeige %s liegt auf %s" % [what, canvas.x, canvas.y, taken, part[1]])
				else:
					print("verdeckt: %s, %dx%d: %s" % [what, canvas.x, canvas.y, part[1]])
		_checks += 1
		if CmdLine.has_flag("bilder"):
			await _shoot(what)


func _controls(game: Minigame) -> Array:
	var found: Array = []
	for layer: CanvasLayer in game.find_children("*", "CanvasLayer", true, false):
		found.append_array(layer.find_children("*", "Control", true, false))
	return found


## Alle dieser Anzeigen, die area berühren: [Rechteck, Beschreibung, sichtbar].
func _parts(controls: Array, area: Rect2) -> Array:
	var found: Array = []
	for node: Control in controls:
		var shown := node.is_visible_in_tree() and _alpha(node) > 0.05
		if not shown and not CmdLine.has_flag("verdeckt"):
			continue
		for rect in _rects(node):
			if area.intersects(rect):
				found.append([rect, "%s %s „%s“" % [str(node.get_path()).trim_prefix("/root/Main/"), rect,
						str(node.get("text")).left(40).replace("\n", " / ") if "text" in node else ""], shown])
	return found


func _alpha(node: CanvasItem) -> float:
	var alpha := node.self_modulate.a
	var at: Node = node
	while at is CanvasItem:
		alpha *= (at as CanvasItem).modulate.a
		at = at.get_parent()
	return alpha


## Was von einer Anzeige zu sehen ist, auf dem Bildschirm (leer = nichts).
func _rects(node: Control) -> Array[Rect2]:
	var place := node.get_global_transform_with_canvas()
	if node.get_parent().name == &"Glow": # weicher Schein um einen Kasten (PartyTheme.glow), verdeckt nichts
		return []
	if node.has_method(&"hud_rects"):
		var own: Array[Rect2] = []
		for rect: Rect2 in node.call(&"hud_rects"):
			own.append(place * rect)
		return own
	var local := Rect2(Vector2.ZERO, node.size)
	if node is Label:
		local = _text_rect(node)
	elif not (node is Button or node is PanelContainer or node is Panel or node is Range or node is LineEdit
			or node is RichTextLabel and node.text != "" or node is TextureRect and node.texture != null
			or node is ColorRect or _draws(node)):
		return []
	var rect := place * local
	var screen := get_viewport().get_visible_rect().size
	if rect.size.x < 3.0 or rect.size.y < 3.0:
		return []
	if rect.size.x > screen.x * 0.9 and rect.size.y > screen.y * 0.9:
		if _draws(node) and CmdLine.has_flag("verdeckt"):
			print("Vollbild mit _draw ohne hud_rects(): %s %s, zeichnet in %s" % [node.get_path(), (node.get_script() as Script).resource_path if node.get_script() else "",
					RenderingServer.debug_canvas_item_get_rect(node.get_canvas_item())])
		return []
	return [rect]


func _draws(node: Control) -> bool:
	if not node.draw.get_connections().is_empty():
		return true
	var script: Script = node.get_script()
	return script != null and script.get_script_method_list().any(func(m: Dictionary) -> bool: return m["name"] == "_draw")


func _text_rect(label: Label) -> Rect2:
	if label.text.strip_edges() == "":
		return Rect2()
	var box := label.get_theme_stylebox("normal")
	if not box is StyleBoxEmpty:
		return Rect2(Vector2.ZERO, label.size)
	var font := label.get_theme_font("font")
	var wrap := label.size.x if label.autowrap_mode != TextServer.AUTOWRAP_OFF else -1.0
	var text := font.get_multiline_string_size(label.text, label.horizontal_alignment, wrap, label.get_theme_font_size("font_size"))
	text.y = minf(text.y, label.size.y)
	var free := label.size - text
	var at := Vector2.ZERO
	match label.horizontal_alignment:
		HORIZONTAL_ALIGNMENT_CENTER: at.x = free.x * 0.5
		HORIZONTAL_ALIGNMENT_RIGHT: at.x = free.x
	match label.vertical_alignment:
		VERTICAL_ALIGNMENT_CENTER: at.y = free.y * 0.5
		VERTICAL_ALIGNMENT_BOTTOM: at.y = free.y
	return Rect2(at, text)


## Oberer Rand des Bildes, zum Nachsehen.
func _shoot(what: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false # nur die Aufnahmen zeichnen, sonst dauert es ewig
	var image := get_viewport().get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	var dir := CmdLine.get_value("bilder")
	DirAccess.make_dir_recursive_absolute(dir)
	image.get_region(Rect2i(0, 0, image.get_width(), mini(CmdLine.get_value("hoehe", "220").to_int(), image.get_height()))).save_png("%s/%s.png" % [dir,
			what.replace(", ", "_").replace(" ", "-")])
