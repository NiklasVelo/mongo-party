extends Node
## Hauptszene: entscheidet anhand der Kommandozeile, ob ein dedizierter Server
## oder ein Client mit UI startet, und wechselt zwischen den UI-Screens.
##
## Struktur:
##   Main
##   ├─ World (Node3D)   -> hier lädt der GameManager das aktuelle Minispiel
##   └─ UI (CanvasLayer) -> aktueller Screen (Hauptmenü, Lobby, ...)

const CmdLine := preload("res://core/cmdline.gd")
const MainMenuScene := preload("res://ui/main_menu.tscn")
const LobbyScene := preload("res://lobby/lobby_screen.tscn")
const RoundOverlayScene := preload("res://ui/round_overlay.tscn")
const EmoteWheel := preload("res://ui/emote_wheel.gd")
## Wird hier nicht benutzt, nur beim Start geladen und behalten: Sonst laden Minispiel und
## avatar_sync.gd sie gleichzeitig im Hintergrund, und unter Last bleibt der Client dabei
## manchmal im Ladescreen hängen.
const PlayerAvatarScene := preload("res://core/character/player_avatar.tscn")
const ConnectionHint := preload("res://ui/connection_hint.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const MouseGuard := preload("res://core/mouse_guard.gd")
const SplashScreen := preload("res://ui/splash_screen.gd")

enum Screen { NONE, MAIN_MENU, LOBBY, IN_GAME }

@onready var _ui: CanvasLayer = $UI

var _screen: Screen = Screen.NONE
var _screen_node: Node


## F11: Vollbild an/aus
func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		Settings.fullscreen = not Settings.fullscreen
		Settings.apply_all(get_tree())
		Settings.save()


func _ready() -> void:
	get_tree().node_added.connect(VisualStyle.on_node_added)
	# Eigene Sprache. Der dedizierte Server zeigt nichts an und schreibt sein Log deutsch.
	if not CmdLine.has_flag("server"):
		Languages.apply(Settings.start_language())
		NetworkManager.log_info("Eigene Sprache: " + Languages.active())
	# Aussehen aller Fenster und Knöpfe (ui/party_theme.gd)
	if DisplayServer.get_name() != "headless":
		PartyTheme.install()
		get_tree().node_added.connect(PartyTheme.on_node_added)
	Settings.apply_all(get_tree())
	Keybinds.load_saved() # eigene Tastenbelegung über die Standardbelegung legen
	# Shader-Varianten der Effekte schon beim Start kompilieren (siehe shader_warmup.gd)
	add_child(preload("res://core/shader_warmup.gd").new())
	# Nur zum automatisierten Testen: Instanz nach X Sekunden beenden.
	if CmdLine.has_flag("autoquit"):
		get_tree().create_timer(CmdLine.get_value("autoquit", "10").to_float()).timeout.connect(
			func() -> void: get_tree().quit())

	# Nur zum Testen: jede Sekunde einen Screenshot in den angegebenen Ordner speichern.
	if CmdLine.has_flag("screenshots"):
		_start_screenshots(CmdLine.get_value("screenshots", "user://screenshots"))

	if CmdLine.has_flag("server"):
		_start_dedicated_server()
		return
	add_child(MenuPad.new())
	move_child(get_child(-1), 0) # erster Knoten: sieht Eingaben nach allen anderen
	add_child(EmoteWheel.new())
	add_child(ConnectionHint.new())
	add_child(MouseGuard.new())

	# Einleitung mit Musik (Logo, Kamerafahrt, Titel). Zum Testen überspringen: --no-intro
	var splash: SplashScreen = null
	if not CmdLine.has_flag("no-intro"):
		splash = SplashScreen.new()
		_ui.add_child(splash)
		await splash.prepare_menu

	NetworkManager.joined.connect(_update_screen)
	NetworkManager.disconnected.connect(_on_disconnected)
	GameManager.state_changed.connect(_update_screen)
	_update_screen()
	if splash:
		_ui.move_child(splash, -1)
		await _blend_into_menu(splash)
	# Entwickler-Abkürzungen (--host / --join), siehe docs/entwicklung.md.
	if _screen_node.has_method("apply_cmdline"):
		_screen_node.apply_cmdline()


## Flüssiger Übergang von der Einleitung ins Hauptmenü, das verdeckt schon aufgebaut ist.
func _blend_into_menu(splash: SplashScreen) -> void:
	var menu := _screen_node
	menu.conceal()
	# Ein paar Bilder verdeckt rendern (kompiliert die Shader), dann bis zur Überblendung aus.
	for i in 4:
		await get_tree().process_frame
	menu.visible = false
	await splash.crossfade_started
	menu.visible = true
	await splash.finished
	menu.reveal()


func _start_dedicated_server() -> void:
	# Ohne Bildschirm würde die Hauptschleife sonst mit 100 % CPU laufen.
	Engine.max_fps = 60
	var config := ServerConfig.current()
	if CmdLine.has_flag("server-config") and not _check_config(config):
		get_tree().quit(1)
		return
	var port := CmdLine.get_value("port", str(config.port)).to_int()
	var err := NetworkManager.start_dedicated_server(port, config.max_players, config.upnp)
	if err == OK and CmdLine.has_flag("stop-file"):
		_watch_stop_file(CmdLine.get_value("stop-file"))
	if err == OK and CmdLine.has_flag("round"): # Serverprozess einer privaten Runde (docs/private-runden.md)
		if not Account.is_official_server(): # ohne Schlüssel käme jeder als Gast hinein, auch ohne Code
			printerr("Private Runde ohne gültigen --server-key-file, Abbruch")
			get_tree().quit(1)
			return
		add_child(preload("res://core/round_server.gd").new())
	if err != OK:
		printerr(Loc.t("Server konnte nicht gestartet werden (Port %d belegt?): %s") % [port, error_string(err)])
		get_tree().quit(1)


## Server mit Einstellungsdatei (docs/server-hosten.md). Den betreibt jemand, der nicht zu uns gehört: Was er wissen muss, steht
## in seiner Sprache da, das übrige Log bleibt deutsch.
func _check_config(config: ServerConfig) -> bool:
	Languages.apply(Settings.start_language())
	for error in config.errors:
		printerr(Loc.t("FEHLER: ") + Loc.render(error))
	if not config.errors.is_empty():
		printerr(Loc.t("Der Server startet nicht. Bitte die Einstellungsdatei berichtigen und noch einmal starten."))
		return false
	for line in config.summary():
		print(Loc.render(line))
	var forward := NetworkManager.port_forward
	forward.changed.connect(func() -> void:
		if forward.state == forward.State.OFF:
			return
		print("UPnP: " + Loc.render(forward.message()))
		if forward.state == forward.State.OPEN and forward.address != "":
			print("UPnP: " + Loc.t("Internet-Adresse laut Router: %s") % forward.address))
	Account.settings_refused.connect(func(reason: Dictionary) -> void:
		printerr(Loc.t("FEHLER: ") + Loc.render(reason))
		_stop_server(1))
	return true


## Sauber beenden, ohne dass jemand am Rechner etwas drücken muss: Godot kennt kein Signal dafür (Strg+C und systemd beenden es
## sofort). Das Startskript legt stattdessen diese Datei an.
func _watch_stop_file(path: String) -> void:
	# Eine vom letzten Mal zählt nicht, eine während des Starts angelegte schon.
	var started := int(Time.get_unix_time_from_system() - Time.get_ticks_msec() / 1000.0)
	if FileAccess.file_exists(path) and FileAccess.get_modified_time(path) < started:
		DirAccess.remove_absolute(path)
	var timer := Timer.new()
	timer.wait_time = 0.5
	timer.autostart = true
	timer.timeout.connect(func() -> void:
		if FileAccess.file_exists(path):
			timer.stop()
			DirAccess.remove_absolute(path)
			_stop_server(0))
	add_child(timer)


## Spieler verabschieden, aus der Serverliste nehmen, Portfreigabe zurückgeben, dann erst weg.
func _stop_server(code: int) -> void:
	print(Loc.t("Der Server wird beendet …"))
	NetworkManager.leave()
	await get_tree().create_timer(1.0).timeout # so lange braucht die Abmeldung beim Konto-Dienst
	var until := Time.get_ticks_msec() + 8000
	while NetworkManager.port_forward.busy() and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	get_tree().quit(code)


func _update_screen() -> void:
	var wanted := Screen.MAIN_MENU
	if NetworkManager.has_joined():
		wanted = Screen.LOBBY if GameManager.is_in_lobby() else Screen.IN_GAME
	if wanted == _screen:
		return
	_screen = wanted
	if _screen_node:
		_screen_node.queue_free()
	match wanted:
		Screen.MAIN_MENU:
			_screen_node = MainMenuScene.instantiate()
		Screen.LOBBY:
			_screen_node = LobbyScene.instantiate()
		Screen.IN_GAME:
			_screen_node = RoundOverlayScene.instantiate()
	_ui.add_child(_screen_node)


func _on_disconnected(reason: String) -> void:
	_update_screen()
	if reason != "" and _screen_node.has_method("show_message"):
		_screen_node.show_message(reason, true)



func _start_screenshots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var timer := Timer.new()
	timer.wait_time = 1.0
	timer.autostart = true
	var counter := [0]
	timer.timeout.connect(func() -> void:
		var image := get_viewport().get_texture().get_image()
		image.save_png("%s/shot_%03d.png" % [dir, counter[0]])
		counter[0] += 1)
	add_child(timer)
