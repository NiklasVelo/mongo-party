extends Node
## Hauptszene: entscheidet anhand der Kommandozeile, ob ein dedizierter Server
## oder ein Client mit UI startet, und wechselt zwischen den UI-Screens.
##
## Struktur:
##   Main
##   ├─ World (Node3D)   -> hier werden später die Minispiele geladen
##   └─ UI (CanvasLayer) -> aktueller Screen (Hauptmenü, Lobby, ...)

const CmdLine := preload("res://core/cmdline.gd")
const MainMenuScene := preload("res://ui/main_menu.tscn")
const LobbyScene := preload("res://lobby/lobby_screen.tscn")

enum Screen { NONE, MAIN_MENU, LOBBY, IN_GAME }

@onready var _ui: CanvasLayer = $UI

var _screen: Screen = Screen.NONE
var _screen_node: Node


func _ready() -> void:
	# Nur zum automatisierten Testen: Instanz nach X Sekunden beenden.
	if CmdLine.has_flag("autoquit"):
		get_tree().create_timer(CmdLine.get_value("autoquit", "10").to_float()).timeout.connect(
			func() -> void: get_tree().quit())

	if CmdLine.has_flag("server"):
		_start_dedicated_server()
		return

	NetworkManager.joined.connect(_update_screen)
	NetworkManager.disconnected.connect(_on_disconnected)
	GameManager.state_changed.connect(_update_screen)
	_update_screen()
	# Entwickler-Abkürzungen (--host / --join), siehe README.
	if _screen_node.has_method("apply_cmdline"):
		_screen_node.apply_cmdline()


func _start_dedicated_server() -> void:
	# Ohne Bildschirm würde die Hauptschleife sonst mit 100 % CPU laufen.
	Engine.max_fps = 60
	var port := CmdLine.get_value("port", str(NetworkManager.DEFAULT_PORT)).to_int()
	var err := NetworkManager.start_dedicated_server(port)
	if err != OK:
		printerr("Server konnte nicht gestartet werden (Port %d belegt?): %s" % [port, error_string(err)])
		get_tree().quit(1)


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
			_screen_node = _make_placeholder_screen()
	_ui.add_child(_screen_node)


func _on_disconnected(reason: String) -> void:
	_update_screen()
	if reason != "" and _screen_node.has_method("show_message"):
		_screen_node.show_message(reason, true)


## Schritt 1: Platzhalter, bis das Runden-Framework existiert.
func _make_placeholder_screen() -> Control:
	var label := Label.new()
	label.text = "Spiel gestartet!\n(Das Runden-Framework kommt in Schritt 2 –\nin 3 Sekunden geht es zurück in die Lobby.)"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.add_theme_font_size_override("font_size", 28)
	return label
