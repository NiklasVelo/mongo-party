class_name DevBots
extends Node
## Entwicklerwerkzeug (nur Editor, Debug- und experimenteller Build): der Host startet Bots als
## eigene Prozesse (`--headless … --join 127.0.0.1 --port P --name BotN --auto-ready --bot`) und
## beendet sie wieder, sobald man einen entfernt, die Lobby verlässt oder das Spiel schließt.
## Im normalen Release ist `available()` false und es startet nie ein Prozess.

## PID -> Botname, in Startreihenfolge.
var _bots: Dictionary = {}

static var _instance: DevBots


static func available() -> bool:
	return GameVersion.is_experimental() or OS.has_feature("editor") or OS.is_debug_build()


## Gemeinsame Instanz, hängt am Wurzelknoten und überlebt Bildschirmwechsel (Lobby -> Spiel).
static func get_instance(tree: SceneTree) -> DevBots:
	if _instance == null or not is_instance_valid(_instance):
		_instance = DevBots.new()
		_instance.name = "DevBots"
		tree.root.add_child.call_deferred(_instance)
	return _instance


func _ready() -> void:
	NetworkManager.disconnected.connect(func(_reason: String) -> void: remove_all())


func _exit_tree() -> void:
	remove_all()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		remove_all()


## Läuft noch, startet nur der Host in der Lobby.
func bot_count() -> int:
	_reap()
	return _bots.size()


func can_add() -> bool:
	_reap()
	return available() and NetworkManager.mode == NetworkManager.Mode.HOST \
			and _taken_slots() < NetworkManager.MAX_PLAYERS


## Kleinste freie Nummer: nicht an einen laufenden Bot und nicht an einen Spieler vergeben.
func next_name() -> String:
	var n := 1
	while true:
		var candidate := "Bot%d" % n
		if not _bots.values().has(candidate) and not _name_in_lobby(candidate):
			return candidate
		n += 1
	return ""


## Startet einen Bot. Gibt dessen Namen zurück, bei Fehler "".
func add_bot() -> String:
	if not can_add():
		return ""
	var bot_name := next_name()
	var pid := OS.create_process(OS.get_executable_path(), _bot_args(bot_name, NetworkManager.server_port))
	if pid <= 0:
		push_warning("Bot konnte nicht gestartet werden.")
		return ""
	_bots[pid] = bot_name
	return bot_name


## Beendet den zuletzt gestarteten Bot. Gibt dessen Namen zurück, ohne Bot "".
func remove_bot() -> String:
	_reap()
	if _bots.is_empty():
		return ""
	var pid: int = _bots.keys()[_bots.size() - 1]
	var bot_name: String = _bots[pid]
	_bots.erase(pid)
	OS.kill(pid)
	return bot_name


func remove_all() -> void:
	for pid: int in _bots:
		OS.kill(pid)
	_bots.clear()


## Argumente für den Bot-Prozess. Im Editor-Lauf braucht Godot zusätzlich --path.
static func _bot_args(bot_name: String, port: int) -> PackedStringArray:
	var args := PackedStringArray(["--headless"])
	if OS.has_feature("editor"):
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	args.append_array(["--", "--join", "127.0.0.1", "--port", str(port), "--name", bot_name,
			"--auto-ready", "--bot", "--no-intro"])
	return args


func _reap() -> void:
	for pid: int in _bots.keys():
		if not OS.is_process_running(pid):
			_bots.erase(pid)


## Spieler in der Lobby plus gestartete Bots, die sich noch nicht angemeldet haben.
func _taken_slots() -> int:
	var pending := 0
	for bot_name: String in _bots.values():
		if not _name_in_lobby(bot_name):
			pending += 1
	return NetworkManager.players.size() + pending


func _name_in_lobby(player_name: String) -> bool:
	for info: Dictionary in NetworkManager.players.values():
		if info.get("name", "") == player_name:
			return true
	return false
