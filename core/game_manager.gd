extends Node
## Zentraler Spielzustand (Autoload "GameManager").
##
## Schritt 1: Lobby-Einstellungen (Rundenzahl) und Spielstart.
## Der Rundenablauf kommt in Schritt 2 dazu.
## Wie beim NetworkManager gilt: nur der Server ändert den Zustand.

## Phase oder Einstellungen haben sich geändert (auf allen Instanzen).
signal state_changed

enum Phase { LOBBY, IN_GAME }

const DEFAULT_ROUNDS := 10
const MIN_ROUNDS := 1
const MAX_ROUNDS := 50

var phase: Phase = Phase.LOBBY
var rounds_total := DEFAULT_ROUNDS


func _ready() -> void:
	NetworkManager.player_registered.connect(_on_player_registered)
	NetworkManager.disconnected.connect(_on_disconnected)


func is_in_lobby() -> bool:
	return phase == Phase.LOBBY


# --- Anfragen (nur der Spielleiter darf) ----------------------------------------

func request_set_rounds(count: int) -> void:
	if NetworkManager.is_server():
		_server_set_rounds(NetworkManager.local_id(), count)
	else:
		_rpc_set_rounds.rpc_id(1, count)


func request_start_game() -> void:
	if NetworkManager.is_server():
		_server_start_game(NetworkManager.local_id())
	else:
		_rpc_start_game.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_set_rounds(count: int) -> void:
	if NetworkManager.is_server():
		_server_set_rounds(multiplayer.get_remote_sender_id(), count)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_start_game() -> void:
	if NetworkManager.is_server():
		_server_start_game(multiplayer.get_remote_sender_id())


# --- Server-Logik --------------------------------------------------------------

func _server_set_rounds(sender: int, count: int) -> void:
	if sender != NetworkManager.get_leader_id() or not is_in_lobby():
		return
	rounds_total = clampi(count, MIN_ROUNDS, MAX_ROUNDS)
	_broadcast_state()


func _server_start_game(sender: int) -> void:
	if sender != NetworkManager.get_leader_id() or not is_in_lobby():
		return
	if not NetworkManager.all_ready():
		return
	NetworkManager.log_info("Spiel gestartet mit %d Runden" % rounds_total)
	phase = Phase.IN_GAME
	_broadcast_state()
	# Schritt 1: Platzhalter. Nach 3 Sekunden geht es zurück in die Lobby.
	await get_tree().create_timer(3.0).timeout
	_server_return_to_lobby()


func _server_return_to_lobby() -> void:
	if not NetworkManager.is_server():
		return
	NetworkManager.log_info("Zurück in die Lobby")
	phase = Phase.LOBBY
	_broadcast_state()
	NetworkManager.server_reset_ready()


func _broadcast_state() -> void:
	_rpc_sync_state.rpc(_get_state())
	state_changed.emit()


func _get_state() -> Dictionary:
	return { "phase": phase, "rounds_total": rounds_total }


func _on_player_registered(id: int) -> void:
	# Neuer Spieler bekommt den aktuellen Zustand.
	if id != NetworkManager.local_id():
		_rpc_sync_state.rpc_id(id, _get_state())


# --- Server -> Clients ---------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_sync_state(state: Dictionary) -> void:
	var old_phase := phase
	phase = state["phase"]
	rounds_total = state["rounds_total"]
	if phase != old_phase:
		NetworkManager.log_info("Phase: " + Phase.keys()[phase])
	state_changed.emit()


func _on_disconnected(_reason: String) -> void:
	# Lokalen Zustand zurücksetzen.
	phase = Phase.LOBBY
	rounds_total = DEFAULT_ROUNDS
	state_changed.emit()
