extends Node
## Nimmt Bilder für das Menü „Modi & Mutationen“ auf: startet das normale Spiel als Client und
## speichert, sobald eine Runde läuft, Bilder mit und ohne Anzeigen (HUD). Aufruf über
## tools/modus_bild.sh (dort steht, wie).
##
##   --bilder ORDNER       wohin (hud_000.png, frei_000.png …)
##   --bild-abstand S      alle S Sekunden ein Bild (Standard 2)
##   --anzahl N            nach N Aufnahmen aufhören (Standard 12)
##   --kamera x,y,z,zx,zy,zz[,fov]   zusätzlich ein Bild von dort aus mit Blick auf z
##                         (kamera_000.png); mehrere mit „/“ getrennt
##   --folge N             die Kamera-Angaben gelten ab der N-ten Figur
##   --folge               … ab der Mitte zwischen den zwei nächsten Figuren
##   --folge _potato       … ab diesem Knoten (Variable im Skript des Minispiels)
##   --mitdrehen           mit --folge N: Die Kamera dreht sich mit der Figur
##   --immer               durchgehend Bilder rechnen, nicht nur zum Speichern (Kritzel-Raten)

const CmdLine := preload("res://core/cmdline.gd")
const MainScene := preload("res://core/main.tscn")

var _dir := ""
var _count := 0
var _camera: Camera3D


func _ready() -> void:
	# So heißt die Hauptszene im echten Spiel; der GameManager sucht sie unter /root/Main
	get_tree().root.add_child.call_deferred(MainScene.instantiate())
	# Beim Laden kann das Bild lange stehen: Deshalb darf niemand die Verbindung verlieren
	var timer := Timer.new()
	timer.autostart = true
	timer.timeout.connect(_keep_connections)
	add_child(timer)
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not CmdLine.has_flag("bilder"):
		return # Mitspieler-Bot
	_dir = CmdLine.get_value("bilder", "user://bilder")
	DirAccess.make_dir_recursive_absolute(_dir)
	_camera = Camera3D.new()
	add_child(_camera)
	# Mit Software-Grafik dauert ein Bild 0,3 s. Nur für die Aufnahmen zeichnen, dann läuft das
	# Spiel dazwischen in Echtzeit, und die Bots kommen rechtzeitig herein.
	Engine.max_fps = 60
	RenderingServer.render_loop_enabled = CmdLine.has_flag("immer")
	while true:
		await get_tree().create_timer(CmdLine.get_value("bild-abstand", "2").to_float()).timeout
		if GameManager.phase == GameManager.Phase.PLAYING and GameManager.minigame:
			RenderingServer.render_loop_enabled = true
			get_tree().paused = true # alle Bilder einer Aufnahme zeigen denselben Moment
			await _shoot()
			get_tree().paused = false
			RenderingServer.render_loop_enabled = CmdLine.has_flag("immer")


func _keep_connections() -> void:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		for id in multiplayer.get_peers():
			peer.get_peer(id).set_timeout(0, 120000, 120000)


func _shoot() -> void:
	await _save("hud")
	var hidden: Array[CanvasLayer] = []
	for layer: CanvasLayer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if layer.visible:
			layer.hide()
			hidden.append(layer)
	await _save("frei")
	var old := get_viewport().get_camera_3d()
	var figures := GameManager.minigame.find_children("*", "Character", true, false).filter(
			func(c: Node) -> bool: return c.is_visible_in_tree())
	# Wo am meisten los ist: zwischen den beiden Figuren, die sich am nächsten sind
	var center: Vector3 = figures[0].global_position if not figures.is_empty() else Vector3.ZERO
	var nearest := INF
	for i in figures.size():
		for j in i:
			var gap: float = figures[i].global_position.distance_to(figures[j].global_position)
			if gap < nearest:
				nearest = gap
				center = (figures[i].global_position + figures[j].global_position) / 2.0
	print("%03d Kamera %s Mitte %s Figuren %s" % [_count, old.global_position if old else null, center,
			figures.map(func(c: Node3D) -> Vector3: return c.global_position.snappedf(0.1))])
	var views := CmdLine.get_value("kamera").split("/", false)
	for i in views.size():
		var v := views[i].split_floats(",")
		var base := Vector3.ZERO
		var turn := Basis.IDENTITY
		if CmdLine.has_flag("folge") and not figures.is_empty():
			var which := CmdLine.get_value("folge")
			var figure: Node3D = figures[which.to_int() % figures.size()]
			if which.begins_with("_"):
				figure = GameManager.minigame.get(which)
			base = center if which == "" else figure.global_position
			if CmdLine.has_flag("mitdrehen"):
				turn = Basis(Vector3.UP, figure.global_rotation.y)
		_camera.fov = v[6] if v.size() > 6 else 60.0
		_camera.look_at_from_position(base + turn * Vector3(v[0], v[1], v[2]), base + turn * Vector3(v[3], v[4], v[5]))
		_camera.make_current()
		await _save("kamera%d" % i)
	if is_instance_valid(old):
		old.make_current()
	for layer in hidden:
		if is_instance_valid(layer):
			layer.show()
	_count += 1
	if _count >= CmdLine.get_value("anzahl", "12").to_int():
		get_tree().quit()


func _save(kind: String) -> void:
	for i in 2:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%03d.png" % [_dir, kind, _count])
