extends Node
## Nimmt die Rohbilder für einen Lade-Clip auf (Clip im Ladescreen, docs/framework.md, „Lade-Clips“):
## startet das normale Spiel als Host mit Bot und speichert, sobald die Runde eine Weile läuft, jedes
## gezeichnete Bild samt Zeitpunkt. Daraus macht tools/lade_clip_film.tscn den Film. Aufruf über
## tools/lade_clips.sh (dort steht, wie). Mitspieler-Bots starten dieselbe Szene ohne --clip.
##
##   --clip ORDNER       wohin (bild_0000.png …, zeiten.txt mit Millisekunden je Bild)
##   --clip-start S      so viele Sekunden nach „Los!“ beginnen (Standard 4)
##   --clip-dauer S      so lange aufnehmen (Standard 5)
##   --clip-leicht       ohne SSAO zeichnen (schneller)
##   --clip-rundgang     Mongo Royale: durch die U-Bahn oder mit „orte_gross“, „orte_klein“ zu den Orten statt der Bot-Runde
##                       (tools/schau/ubahn_rundgang.gd, royale_orte_rundgang.gd)
##   --ohne-text         ohne Anzeigen und Schilder (tools/ohne_text.gd)

const CmdLine := preload("res://core/cmdline.gd")
const MainScene := preload("res://core/main.tscn")

var _dir := ""
## Rohbilder werden sofort in Hintergrund-Threads gespeichert (720p mit 60 Bildern/s wären im Speicher
## über 1 GB); hier stehen die offenen Aufgaben.
var _tasks: Array[int] = []
var _times: PackedInt64Array = []
var _playing_since := -1

## So viele Sekunden vor der Aufnahme wird schon gezeichnet (Shader kompilieren).
const WARMUP := 2.5


func _ready() -> void:
	# So heißt die Hauptszene im echten Spiel; der GameManager sucht sie unter /root/Main
	get_tree().root.add_child.call_deferred(MainScene.instantiate())
	# Mit Software-Grafik kann ein Bild lange dauern: niemand soll die Verbindung verlieren
	var timer := Timer.new()
	timer.autostart = true
	timer.timeout.connect(_keep_connections)
	add_child(timer)
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not CmdLine.has_flag("clip"):
		return # Mitspieler-Bot
	if CmdLine.has_flag("ohne-text"):
		add_child(preload("res://tools/ohne_text.gd").new())
	var tour: Node
	if CmdLine.has_flag("clip-rundgang"):
		var kind := CmdLine.get_value("clip-rundgang", "")
		tour = load("res://tools/schau/%s_rundgang.gd" % ("royale_orte" if kind.begins_with("orte_") else "ubahn")).new()
		tour.choose(kind, CmdLine.get_value("clip-dauer", "5").to_float())
		add_child(tour)
	_dir = CmdLine.get_value("clip", "user://clip")
	DirAccess.make_dir_recursive_absolute(_dir)
	var start := CmdLine.get_value("clip-start", "4").to_float()
	var duration := CmdLine.get_value("clip-dauer", "5").to_float()
	# Mit Software-Grafik dauert ein Bild lange. Bis kurz vor der Aufnahme gar nicht zeichnen, dann
	# läuft das Spiel in Echtzeit, und die Bots kommen rechtzeitig herein.
	Engine.max_fps = 60
	RenderingServer.render_loop_enabled = false
	while true:
		await get_tree().process_frame
		if RenderingServer.render_loop_enabled:
			await RenderingServer.frame_post_draw
		if GameManager.phase != GameManager.Phase.PLAYING or GameManager.minigame == null:
			if _playing_since >= 0 and not _times.is_empty():
				break # Runde vorbei: was da ist, reicht
			continue
		var now := Time.get_ticks_msec()
		if _playing_since < 0:
			_playing_since = now
		# Die ersten Bilder kompilieren Shader und dauern ewig: vorher anfangen zu zeichnen
		RenderingServer.render_loop_enabled = now - _playing_since >= (start - WARMUP) * 1000.0
		if now - _playing_since < start * 1000.0:
			continue
		if _times.is_empty():
			_hide_overlay()
			if CmdLine.has_flag("clip-leicht"):
				_lighten()
		if tour and tour.stills: # Standbilder, gleichmäßig über die Dauer verteilt
			if not tour.still_ready():
				continue
			_tasks.append(WorkerThreadPool.add_task(_save_frame.bind(get_viewport().get_texture().get_image(), _times.size())))
			_times.append(int(tour.seconds * 1000.0) * _times.size())
			if not tour.next_still():
				break
			continue
		var image := get_viewport().get_texture().get_image()
		_tasks.append(WorkerThreadPool.add_task(_save_frame.bind(image, _times.size())))
		_times.append(now)
		if now - _times[0] >= duration * 1000.0:
			break
	_save()
	get_tree().quit()


## Rundenanzeige und Ladescreen gehören nicht in den Clip (das HUD des Minispiels schon).
func _hide_overlay() -> void:
	for node in get_tree().root.find_children("*", "Control", true, false):
		var script: Script = node.get_script()
		if script and script.resource_path == "res://ui/round_overlay.gd":
			node.visible = false


## Mit --clip-leicht ohne Umgebungsverdeckung (SSAO): in Software-Grafik teuer, im kleinen Clip
## kaum zu sehen. Mehr Bilder pro Sekunde.
func _lighten() -> void:
	for node: WorldEnvironment in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		if node.environment:
			node.environment.ssao_enabled = false


func _save_frame(image: Image, index: int) -> void:
	image.save_png("%s/bild_%04d.png" % [_dir, index])


func _save() -> void:
	for task in _tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	var lines: PackedStringArray = []
	for i in _times.size():
		lines.append(str(_times[i] - _times[0]))
	var file := FileAccess.open(_dir + "/zeiten.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines) + "\n")
	print("Clip: %d Bilder in %.1f s" % [_times.size(), (_times[-1] - _times[0]) / 1000.0 if _times.size() > 1 else 0.0])


func _keep_connections() -> void:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		for id in multiplayer.get_peers():
			peer.get_peer(id).set_timeout(0, 120000, 120000)
