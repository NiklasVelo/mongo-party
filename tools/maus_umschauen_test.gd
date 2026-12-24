extends Node
## Test, dass die Bewegung der gefangenen Maus beim Minispiel ankommt, ohne Fenster:
##   godot --headless --path . res://tools/maus_umschauen_test.tscn        Einzelne Minispiele: … -- --nur lasertag,flieger
## 1. Der Wächter (core/mouse_guard.gd): Bewegt sich der Zeiger, ohne dass Ereignisse kommen (Windows verliert
##    „Raw Input“), dreht er den Blick weiter, auch über den Fensterrand hinaus. Kommen echte, greift er nie ein. Zeiger und
##    Mausfang sind nachgestellt, ohne Fenster gibt es beides nicht. Gegenprobe: --ohne-waechter muss rot sein.
## 2. In jedem Minispiel, das die Maus fängt, liegt in der Bildmitte nichts, was die Bewegung verschluckt (bei gefangener Maus
##    steht jedes Ereignis genau dort), in vier Bildschirmformaten, gleich nach dem Start mit der Karte „So geht's“.

const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ModeSettings := preload("res://core/mode_settings.gd")
const MouseGuard := preload("res://core/mouse_guard.gd")
const RoundOverlayScene := preload("res://ui/round_overlay.tscn")
const CANVASES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1280, 960), Vector2i(1280, 1024), Vector2i(2560, 720)]

var _failed := 0
var _checks := 0
var _looked := Vector2.ZERO # kam bis _unhandled_input durch
var _cursor := Vector2.ZERO
var _captured := false
var _recentered := 0
var _snaps_back := false # Fernzugriff: Zeiger springt nach dem Zurücksetzen an die alte Stelle


func _ready() -> void:
	get_window().size = CANVASES[0]
	await _test_guard()
	await _test_minigames()
	print("Umschauen mit der Maus: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed else 0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_looked += event.relative


# --- Wächter -------------------------------------------------------------------------------------------

func _test_guard() -> void:
	var guard := MouseGuard.new()
	guard.enabled = not CmdLine.has_flag("ohne-waechter")
	guard.read_cursor = func() -> Vector2: return _cursor
	guard.is_captured = func() -> bool: return _captured
	guard.recenter = func() -> void:
		_recentered += 1
		_cursor = _center()
	add_child(guard)
	# Maus frei: nie eingreifen
	await _wander(Vector2(5, 0), 40, false)
	_check(_looked == Vector2.ZERO and not guard.active, "Greift bei freier Maus ein")
	# Alles in Ordnung: Zu jeder Bewegung kommt ein Ereignis, auch wenn der Zeiger nie genau in der Mitte steht
	await _capture()
	await _wander(Vector2(5, 2), 60, true)
	_check(_looked == Vector2(300, 120) and not guard.active and _recentered == 0, "Greift ein, obwohl die Maus geht: %s" % _looked)
	# Niemand bewegt die Maus
	_looked = Vector2.ZERO
	await _frames(40)
	_check(not guard.active and _looked == Vector2.ZERO, "Greift ein, obwohl die Maus ruht")
	# Raw Input versiegt: Der Blick dreht nach kurzer Zeit weiter, viel weiter als bis zum Fensterrand
	await _capture()
	await _wander(Vector2(12, 0), 300, false)
	_check(guard.active, "Springt nicht ein")
	_check(_looked.x > 2800.0 and _looked.x < 3601.0 and is_zero_approx(_looked.y), "Blick dreht nicht richtig weiter: %s statt fast 3600" % _looked)
	_check(_recentered > 3, "Zeiger bleibt am Fensterrand hängen")
	# Neu gefangen und wieder stumm: sofort da
	await _capture()
	await _wander(Vector2(0, -4), 10, false)
	_check(_looked.y < -30.0, "Nach dem Pausenmenü geht es nicht gleich weiter")
	# Echte Bewegung ist zurück: aufhören, nichts doppelt
	await _wander(Vector2(3, 0), 5, true)
	_looked = Vector2.ZERO
	await _wander(Vector2(3, 0), 20, true)
	_check(not guard.active and _looked == Vector2(60, 0), "Macht neben der echten Maus weiter: %s" % _looked)
	# Fernzugriff: Zeiger springt nach dem Zurücksetzen zurück. Kein endloses Drehen
	await _capture()
	_snaps_back = true
	await _wander(Vector2(6, 0), 80, false)
	_check(guard.active and _looked.x > 200.0 and _looked.x < 700.0, "Fernzugriff: Blick springt oder steht: %s" % _looked)
	_check(_recentered <= 2, "Fernzugriff: Zeiger wird immer wieder versetzt (%d-mal)" % _recentered)
	_snaps_back = false
	_captured = false
	guard.queue_free()
	await _frames(2)


func _center() -> Vector2:
	return Vector2(get_window().size) * 0.5


func _capture() -> void:
	_captured = false
	await _frames(2)
	_cursor = _center()
	_captured = true
	await _frames(2)
	_looked = Vector2.ZERO
	_recentered = 0


## Hand bewegt die Maus: je Bild um step. heard: Es kommt auch ein Ereignis an, und Godot setzt den Zeiger in die Mitte.
func _wander(step: Vector2, count: int, heard: bool) -> void:
	var hand := _cursor
	for i in count:
		if heard:
			_cursor = _center() + Vector2(i % 3, 0) # im selben Bild schon wieder etwas weiter
			var event := InputEventMouseMotion.new()
			event.position = _center()
			event.relative = step
			Input.parse_input_event(event)
		else:
			hand = (hand + step) if _snaps_back else (_cursor + step)
			_cursor = hand.clamp(Vector2.ZERO, _center() * 2.0)
		await get_tree().create_timer(0.01).timeout
	await _frames(2)


# --- Minispiele ----------------------------------------------------------------------------------------

func _test_minigames() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	PartyTheme.install()
	get_tree().node_added.connect(PartyTheme.on_node_added)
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
	GameManager.set_process(false)
	ui.add_child(RoundOverlayScene.instantiate())
	var tested := 0
	for info in MinigameRegistry.all_infos():
		if CmdLine.has_flag("nur") and not CmdLine.get_value("nur").split(",").has(info.id):
			continue
		if _captures_mouse(info):
			tested += 1
			await _test_minigame(info)
	_check(tested >= 20 or CmdLine.has_flag("nur"), "Nur %d Minispiele mit gefangener Maus gefunden" % tested)
	print("%d Minispiele mit gefangener Maus" % tested)


func _captures_mouse(info: MinigameInfo) -> bool:
	var dir := info.scene_path.get_base_dir()
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd") and (FileAccess.get_file_as_string(dir.path_join(file)).contains("= Input.MOUSE_MODE_CAPTURED")
				or FileAccess.get_file_as_string(dir.path_join(file)).contains("ThirdPersonCamera.new()")):
			return true
	return false


func _test_minigame(info: MinigameInfo) -> void:
	var count := maxi(6, info.min_players)
	var ids: Array[int] = []
	NetworkManager.players.clear()
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "S%d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
		ids.append(id)
	GameManager.phase = GameManager.Phase.LOBBY
	GameManager.rounds_total = 5
	GameManager.round_index = 1
	var chances := {}
	for m in info.mutations:
		chances[ModeSettings.key(info, m)] = 0
	GameManager.mode_settings = { "off": [], "chances": chances }
	GameManager._start_round(info)
	while GameManager.phase != GameManager.Phase.PLAYING:
		GameManager._advance()
	if info.id == "mongo_mechs": # beim Bauen ist die Maus frei, gefangen wird sie im Kampf
		while GameManager.minigame._state != GameManager.minigame.State.FIGHT:
			GameManager.minigame._time_left = 0.0
			await _frames(1)
	for wait: float in [0.1, 2.0]:
		await get_tree().create_timer(wait).timeout
		for canvas in CANVASES:
			get_window().size = canvas
			await _frames(2)
			if GameManager.phase != GameManager.Phase.PLAYING:
				continue
			_looked = Vector2.ZERO
			var event := InputEventMouseMotion.new()
			event.position = Vector2(canvas) * 0.5
			event.global_position = event.position
			event.relative = Vector2(20, 0)
			Input.parse_input_event(event)
			await _frames(2)
			var over := get_viewport().gui_get_hovered_control()
			_check(_looked.x > 0.0, "%s, %s: Mausbewegung wird verschluckt von %s" % [info.id, canvas, over.get_path() if over else "?"])
	GameManager._server_return_to_lobby()
	await _frames(2)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
