extends Node
## Zentrale Netzwerkverwaltung (Autoload "NetworkManager").
##
## Startet dedizierten Server, Host (Server + Spieler) oder Client und führt
## die Spielerliste. Nur der Server verändert die Liste; Clients bekommen sie
## per RPC gespiegelt. Clients schicken Wünsche (Bereit, Farbe, ...) als
## Anfrage an den Server, der sie prüft und den neuen Stand an alle verteilt.

const PlayerColors := preload("res://core/player_colors.gd")
const CmdLine := preload("res://core/cmdline.gd")
const ConnectionWatch := preload("res://core/connection_watch.gd")
const PortForward := preload("res://core/port_forward.gd")

## Spielerliste hat sich geändert (auf allen Instanzen).
signal players_changed
## Client/Host: wir wurden vom Server aufgenommen.
signal joined
## Verbindung beendet. reason ist leer, wenn man selbst verlassen hat.
signal disconnected(reason: String)
## Nur auf dem Server: Spieler wurde aufgenommen bzw. hat das Spiel verlassen.
signal player_registered(id: int)
signal player_left(id: int, info: Dictionary)
## Ein Spieler macht ein Emote (auf allen Instanzen mit Bild).
signal emote_played(id: int, emote_id: String)
## Nur Server: Jemand hat ein Emote gemacht (auch auf dem dedizierten Server, zählt für die Spezialpreise).
signal server_emote_played(id: int)
## Dürfen wir hier Spieler rauswerfen? (can_moderate hat sich geändert)
signal moderation_changed
## Antwort des Servers aufs Rauswerfen oder Sperren, fertig übersetzt
signal moderation_note(text: String, is_error: bool)

const DEFAULT_PORT := 7777
## Nicht größer als die Farbpalette (PlayerColors), sonst gibt es Farben doppelt.
const MAX_PLAYERS := 12
const MAX_NAME_LENGTH := 16
const JOIN_TIMEOUT_SEC := 10.0
## So lange darf eine Verbindung ohne Anmeldung einen Platz belegen.
const REGISTER_TIMEOUT_SEC := 10.0
## So lange darf ein Rechner beim Laden eines Minispiels schweigen (set_patient).
const LOAD_TIMEOUT_MSEC := 60000
## Sonst; 0 = Standard von ENet, je nach gemessener Laufzeit 5 bis 30 s. Nur Tests setzen etwas anderes.
var usual_timeout_msec := 0

## Wer rausgeworfen wurde, kommt so lange nicht wieder herein (nur in dieser Sitzung des Servers).
const KICK_MINUTES := 5

enum Mode { OFFLINE, SERVER, HOST, CLIENT }

var mode: Mode = Mode.OFFLINE
## peer_id -> { "name": String, "color": int, "ready": bool, "order": int, "cosmetics": Dictionary }
## "order" ist die Beitrittsreihenfolge (kleinste = Spielleiter), "cosmetics" { Platz: Kennung }.
var players: Dictionary = {}
var server_address := ""
var server_port := DEFAULT_PORT
## Nur Client: Einladungscode der privaten Runde, in der wir sind ("" = gewöhnlicher Server)
var round_code := ""

var _local_name := ""
var _joined := false
var _kick_reason: Variant = "" # Servernachricht
var _next_order := 0
var _join_attempt := 0
## Nur Server: abgewiesene Peers, die gleich getrennt werden (id -> true).
var _kicked: Dictionary = {}
## Nur Server: letzte Anfragen je Peer (id -> { Art: Zeitpunkt in ms }), siehe allow_request().
var _last_requests: Dictionary = {}
## Nur Server: Verbindungen, die zur Anmeldung aufgefordert wurden und sich noch nicht gemeldet
## haben (id -> true). Jede darf sich genau einmal anmelden.
var _pending_logins: Dictionary = {}
## Nur Server: Konto-Kennung (Spieler-ID) je Spieler (id -> Kennung, "" = Gast). Steht nicht in players, weil die
## Mitspieler sie nicht bekommen.
var _accounts: Dictionary = {}
## Nur Client mit Konto: Einmal-Ticket für den nächsten Beitritt (docs/plan-konten.md, Etappe 4).
var _account_ticket := ""
## Nur Client: ohne Konto beigetreten.
var joined_as_guest := false
## Wessen Verbindung ist gerade schlecht? (auf allen Instanzen)
var connection_watch: ConnectionWatch
## Wir betreiben diesen Server (docs/serverliste.md) und dürfen Spieler rauswerfen und sperren.
var can_moderate := false
## Nur Server: Spieler, die laut Konto-Dienst der Besitzer sind (id -> true).
var _owners: Dictionary = {}
## Nur Server: rausgeworfene Konten (Spieler-ID -> bis wann, ms).
var _kicked_until: Dictionary = {}
## Nur Server: so viele Spieler dürfen herein (Einstellungsdatei des Serverpakets, sonst MAX_PLAYERS)
var player_limit := MAX_PLAYERS
## Nur Server: automatische Portfreigabe im Router, ab Werk aus
var port_forward: PortForward


func _ready() -> void:
	# Versionsprüfung vor jedem RPC (siehe "Versionsprüfung" unten)
	var scene_multiplayer := multiplayer as SceneMultiplayer
	scene_multiplayer.auth_callback = _on_auth_received
	scene_multiplayer.peer_authenticating.connect(_on_peer_authenticating)
	scene_multiplayer.peer_authentication_failed.connect(_on_peer_authentication_failed)
	set_process(false) # nur solange jemand ein Endlos-Emote macht
	connection_watch = ConnectionWatch.new()
	connection_watch.name = "ConnectionWatch" # gleicher Pfad auf allen Rechnern (RPC)
	add_child(connection_watch)
	port_forward = PortForward.new()
	port_forward.name = "PortForward"
	add_child(port_forward)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


# --- Verbindung aufbauen / beenden -------------------------------------------

## Dedizierter Server ohne eigenen Spieler.
func start_dedicated_server(port: int, limit := MAX_PLAYERS, forward := false) -> Error:
	var err := _create_server(port)
	if err != OK:
		return err
	mode = Mode.SERVER
	server_port = port
	player_limit = clampi(limit, 1, MAX_PLAYERS)
	if forward:
		port_forward.start(port)
	Account.set_serving(port)
	log_info("Dedizierter Server läuft auf Port %d (max. %d Spieler, Version %s)" % [port, player_limit, GameVersion.current()])
	return OK


## Host: Server und gleichzeitig Spieler (zum lokalen Testen).
func host_game(player_name: String, port: int) -> Error:
	var err := _create_server(port)
	if err != OK:
		return err
	mode = Mode.HOST
	server_address = "127.0.0.1"
	server_port = port
	_local_name = player_name
	joined_as_guest = false
	_set_moderate(Account.is_hosted_server())
	player_limit = MAX_PLAYERS
	log_info("Host läuft auf Port %d" % port)
	if Settings.upnp_wanted():
		port_forward.start(port)
	Account.set_serving(port)
	if Account.is_logged_in():
		# Der Host ist selbst Server: Konto direkt übernehmen (inoffiziell, zählt also nichts).
		PlayerProfiles.set_account_info(1, {"unlocked": Account.progress.get("unlocked", []),
				"equipped": CosmeticProgress.get_equipped()})
		_server_register(1, Account.display_name, Account.account_key())
		Account.set_presence("host:%d" % port)
	else:
		_server_register(1, player_name, "") # Testbot als Host (Gast)
	return OK


## ticket: Einmal-Ticket vom Konto-Dienst (Account.join_ticket), "" = Gast (Testbots und Server, die der Dienst nicht kennt).
## code: Einladungscode, wenn es in eine private Runde geht (Account.join_round).
## ip: genau die Adresse, für die das Ticket gilt. Ein Name könnte beim zweiten Auflösen woandershin zeigen.
func join_game(player_name: String, address: String, port: int, ticket := "", code := "", ip := "") -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip if ip != "" else address, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	mode = Mode.CLIENT
	server_address = address
	server_port = port
	_local_name = player_name
	_account_ticket = ticket
	joined_as_guest = ticket == ""
	round_code = code
	_kick_reason = ""
	# Eigene Zeitüberschreitung, damit man nicht ewig auf "Verbinde..." hängt.
	_join_attempt += 1
	var attempt := _join_attempt
	get_tree().create_timer(JOIN_TIMEOUT_SEC).timeout.connect(func() -> void:
		if attempt == _join_attempt and mode == Mode.CLIENT and not _joined:
			_end(Loc.msg("Zeitüberschreitung: Der Server antwortet nicht."))
	)
	return OK


## Verbindung selbst beenden (Button "Verlassen").
func leave() -> void:
	_end("")


func _create_server(port: int) -> Error:
	var peer := ENetMultiplayerPeer.new()
	# Zwei Plätze mehr als Spieler, damit wir "Server voll" noch mitteilen können.
	var err := peer.create_server(port, MAX_PLAYERS + 2)
	if err != OK:
		return err
	# Clients reden nur mit dem Server, nichts an andere Clients weiterleiten.
	(multiplayer as SceneMultiplayer).server_relay = false
	multiplayer.multiplayer_peer = peer
	players.clear()
	_kicked.clear()
	_last_requests.clear()
	_pending_logins.clear()
	_accounts.clear()
	_owners.clear()
	_kicked_until.clear()
	_next_order = 0
	return OK


## reason: Servernachricht (Loc.msg) oder "" = selbst verlassen
func _end(reason: Variant) -> void:
	if mode == Mode.OFFLINE:
		return
	var shown := Loc.render(reason)
	if shown != "":
		log_info("Verbindung beendet: " + Loc.german(reason))
	mode = Mode.OFFLINE
	_join_attempt += 1
	Account.set_serving(0)
	port_forward.stop()
	var peer := multiplayer.multiplayer_peer
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if peer:
		peer.close()
	players.clear()
	_pending_logins.clear()
	_accounts.clear()
	_owners.clear()
	_set_moderate(false)
	_endless_emotes.clear()
	_account_ticket = ""
	round_code = ""
	Account.set_presence("")
	_joined = false
	_kick_reason = ""
	players_changed.emit()
	disconnected.emit(shown)


# --- Abfragen -----------------------------------------------------------------

func is_server() -> bool:
	return mode == Mode.SERVER or mode == Mode.HOST


func is_dedicated_server() -> bool:
	return mode == Mode.SERVER


func local_id() -> int:
	return multiplayer.get_unique_id()


func has_joined() -> bool:
	return _joined


func get_player(id: int) -> Dictionary:
	return players.get(id, {})


func get_player_name(id: int) -> String:
	return players[id]["name"] if players.has(id) else "?"


func get_player_color(id: int) -> Color:
	return PlayerColors.get_color(players[id]["color"]) if players.has(id) else Color.GRAY


## Spieler-IDs sortiert nach Beitrittsreihenfolge.
func get_sorted_ids() -> Array[int]:
	var ids: Array[int] = []
	for id: int in players:
		ids.append(id)
	ids.sort_custom(func(a: int, b: int) -> bool:
		return players[a]["order"] < players[b]["order"])
	return ids


## Der am längsten verbundene Spieler ist Spielleiter. -1 = niemand.
func get_leader_id() -> int:
	var ids := get_sorted_ids()
	return ids[0] if not ids.is_empty() else -1


func is_local_leader() -> bool:
	return _joined and get_leader_id() == local_id()


func all_ready() -> bool:
	if players.is_empty():
		return false
	for id: int in players:
		if not players[id]["ready"]:
			return false
	return true


func is_color_taken(color: int, except_id: int = 0) -> bool:
	for id: int in players:
		if id != except_id and players[id]["color"] == color:
			return true
	return false


# --- Anfragen von Spielern (Client -> Server) --------------------------------

func request_set_ready(value: bool) -> void:
	if is_server():
		_server_set_ready(local_id(), value)
	else:
		_rpc_set_ready.rpc_id(1, value)


func request_set_color(color: int) -> void:
	if is_server():
		_server_set_color(local_id(), color)
	else:
		_rpc_set_color.rpc_id(1, color)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_set_ready(value: bool) -> void:
	if is_server():
		_server_set_ready(multiplayer.get_remote_sender_id(), value)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_set_color(color: int) -> void:
	if is_server():
		_server_set_color(multiplayer.get_remote_sender_id(), color)


# --- Server-Logik --------------------------------------------------------------

## account: Spieler-ID des Kontos, "" = Gast.
func _server_register(id: int, player_name: String, account: String) -> void:
	if players.has(id) or _kicked.has(id):
		return
	if players.size() >= player_limit:
		_kick(id, Loc.msg_n("Der Server ist voll (max. %d Spieler).", "Der Server ist voll (max. %d Spieler).", player_limit))
		return
	var own_name := _sanitize_name(player_name)
	var final_name := _make_unique_name(own_name)
	players[id] = {
		"name": final_name,
		"color": _random_free_color(),
		"ready": false,
		"order": _next_order,
		"cosmetics": {},
	}
	_next_order += 1
	_accounts[id] = account
	players[id]["cosmetics"] = PlayerProfiles.server_join(id, own_name)
	log_info("Spieler beigetreten: %s (ID %d)" % [final_name, id])
	_broadcast_players()
	for other: int in _endless_emotes: # wer später kommt, sieht laufende Endlos-Emotes auch
		if id != local_id():
			_rpc_play_emote.rpc_id(id, other, _endless_emotes[other])
	player_registered.emit(id)


func _server_set_ready(id: int, value: bool) -> void:
	if not players.has(id) or not GameManager.is_in_lobby() or not allow_request(id, "ready", 50):
		return
	players[id]["ready"] = value
	_broadcast_players()


func _server_set_color(id: int, color: int) -> void:
	if GameManager.is_in_lobby() and allow_request(id, "color", 50):
		server_set_color(id, color)


## Setzt die Farbe, falls sie frei ist. Gibt zurück, ob es geklappt hat.
func server_set_color(id: int, color: int) -> bool:
	if not players.has(id) or color < 0 or color >= PlayerColors.COLORS.size():
		return false
	if is_color_taken(color, id):
		return false
	players[id]["color"] = color
	_broadcast_players()
	return true


## Setzt bei allen Spielern "Bereit" zurück (z. B. nach Spielende).
func server_reset_ready() -> void:
	for id: int in players:
		players[id]["ready"] = false
	_broadcast_players()


func _kick(id: int, reason: Dictionary) -> void:
	_kicked[id] = true
	log_info("Spieler %d abgewiesen: %s" % [id, Loc.german(reason)])
	_rpc_kicked.rpc_id(id, reason)
	# Kurz warten, damit die Nachricht vor dem Trennen ankommt.
	get_tree().create_timer(0.5).timeout.connect(func() -> void:
		if is_server() and multiplayer.multiplayer_peer is ENetMultiplayerPeer:
			multiplayer.multiplayer_peer.disconnect_peer(id)
	)


func _sanitize_name(player_name: String) -> String:
	# Keine Steuer- und unsichtbaren Zeichen; runde statt eckiger Klammern, damit niemand
	# BBCode einschleusen kann.
	var clean := RegEx.create_from_string("[\\p{Cc}\\p{Cf}\\p{Zl}\\p{Zp}]").sub(player_name.left(64), " ", true)
	clean = clean.replace("[", "(").replace("]", ")").strip_edges()
	if clean.is_empty():
		clean = "Spieler"
	return clean.left(MAX_NAME_LENGTH)


## Hängt eine Zahl an, falls der Name schon vergeben ist.
func _make_unique_name(base: String) -> String:
	var candidate := base
	var n := 2
	while _is_name_taken(candidate):
		candidate = "%s %d" % [base, n]
		n += 1
	return candidate


func _is_name_taken(player_name: String) -> bool:
	for id: int in players:
		if String(players[id]["name"]).to_lower() == player_name.to_lower():
			return true
	return false


func _random_free_color() -> int:
	var free: Array[int] = []
	for i in PlayerColors.COLORS.size():
		if not is_color_taken(i):
			free.append(i)
	return free.pick_random() if not free.is_empty() else randi() % PlayerColors.COLORS.size()


func _broadcast_players() -> void:
	rpc_all(self, &"_rpc_sync_players", players)
	_on_players_updated()


# --- Kosmetik --------------------------------------------------------------------
# Übertragen werden nur Kennungen ({ Platz: Kennung }). Der Server lässt nur bekannte am
# richtigen Platz durch, die der Spieler freigeschaltet hat (PlayerProfiles); die Figur jedes Clients prüft sie noch einmal (Character.set_cosmetics).

const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
## Nur Server: Zeitpunkt der letzten Kosmetik-Anfrage je Spieler (ms).
var _cosmetic_times: Dictionary = {}
## Nur Server: zu früh gekommene Anfrage je Spieler, wird nach der Pause nachgeholt (_late_cosmetics).
var _cosmetic_pending: Dictionary = {}
## Mindestabstand zweier Kosmetik-Anfragen eines Spielers beim Server (ms)
const COSMETIC_PAUSE := 100


## Was ein Spieler trägt: { Platz: Kennung }
func get_player_cosmetics(id: int) -> Dictionary:
	var ids: Variant = get_player(id).get("cosmetics")
	return ids if ids is Dictionary else {}


func request_set_cosmetics(ids: Dictionary) -> void:
	if is_server():
		_server_set_cosmetics(local_id(), ids)
	else:
		_rpc_set_cosmetics.rpc_id(1, ids)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_set_cosmetics(ids: Dictionary) -> void:
	if is_server():
		_server_set_cosmetics(multiplayer.get_remote_sender_id(), ids)


func _server_set_cosmetics(id: int, ids: Dictionary) -> void:
	if not players.has(id):
		return
	# Umziehen nur in der Lobby; wer mitten in der Partie dazukommt, darf sich einmal anziehen.
	if not GameManager.is_in_lobby() and not get_player_cosmetics(id).is_empty():
		return
	# Bremse, weil jede Änderung an alle geht (der Client selbst wartet 300 ms). Zu Frühes nicht
	# verwerfen, sondern nach der Pause nachholen: Sonst blieb die Figur in der Lobby beim vorletzten
	# Stück stehen, wenn zwei Anfragen kurz hintereinander kamen.
	var now := Time.get_ticks_msec()
	var wait := COSMETIC_PAUSE - (now - int(_cosmetic_times.get(id, -1000)))
	if wait > 0:
		if not _cosmetic_pending.has(id):
			get_tree().create_timer(wait / 1000.0).timeout.connect(_late_cosmetics.bind(id))
		_cosmetic_pending[id] = ids # nur die neueste zählt
		return
	for old: int in _cosmetic_times.keys():
		if not players.has(old):
			_cosmetic_times.erase(old)
	_cosmetic_times[id] = now
	_cosmetic_pending.erase(id) # ein älterer, noch wartender Wunsch darf diesen nicht wieder ersetzen
	_dress(id, PlayerProfiles.server_wear(id, CosmeticRegistry.sanitize(ids)))


func _late_cosmetics(id: int) -> void:
	if _cosmetic_pending.has(id):
		var ids: Dictionary = _cosmetic_pending[id]
		_cosmetic_pending.erase(id)
		_server_set_cosmetics(id, ids)


## Zieht einen Spieler an, sofern gerade Umziehen erlaubt ist (siehe oben).
func server_dress(id: int, ids: Dictionary) -> void:
	if players.has(id) and (GameManager.is_in_lobby() or get_player_cosmetics(id).is_empty()):
		_dress(id, ids)


func _dress(id: int, ids: Dictionary) -> void:
	if ids != get_player_cosmetics(id):
		players[id]["cosmetics"] = ids
		_broadcast_players()


# --- Emotes ----------------------------------------------------------------------
# Der Client schickt nur die Kennung. Der Server prüft Absender, Kennung, Spielphase und
# Abklingzeit und verteilt sie; jede Figur des Spielers spielt sie ab (Character).

const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const Emote := preload("res://core/emotes/emote.gd")
## Abstand zwischen zwei Emotes eines Spielers (ms)
const EMOTE_COOLDOWN := 1500
## So viel früher nimmt der Server sie an, weil Pakete nicht gleichmäßig ankommen (ms).
const EMOTE_TOLERANCE := 200
## Nur Server: Zeitpunkt des letzten Emotes je Spieler (ms).
var _emote_times: Dictionary = {}
var _own_emote_time := -EMOTE_COOLDOWN
## Laufende Endlos-Emotes { Spieler: Kennung }, auf jedem Rechner. Der Server beendet sie mit der Kennung "".
var _endless_emotes: Dictionary = {}


## Läuft das Emote schon endlos, hört dieselbe Auswahl damit auf (ohne Abklingzeit).
func request_emote(emote_id: String) -> void:
	if emote_id != "" and get_endless_emote(local_id()) == emote_id:
		if is_server():
			_server_play_emote(local_id(), "")
		else:
			_rpc_request_emote.rpc_id(1, "")
		return
	var now := Time.get_ticks_msec()
	if now - _own_emote_time < EMOTE_COOLDOWN:
		return
	_own_emote_time = now
	if is_server():
		_server_play_emote(local_id(), emote_id)
	else:
		_rpc_request_emote.rpc_id(1, emote_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_emote(emote_id: String) -> void:
	if is_server():
		_server_play_emote(multiplayer.get_remote_sender_id(), emote_id)


## Endlos-Emote, das der Spieler gerade macht ("" = keines).
func get_endless_emote(id: int) -> String:
	return _endless_emotes.get(id, "")


func _server_play_emote(id: int, emote_id: String) -> void:
	if emote_id == "": # aufhören darf man immer, aber nur mit etwas, das läuft
		if _endless_emotes.has(id):
			_server_send_emote(id, "")
		return
	if not players.has(id) or not GameManager.emotes_allowed(id):
		return
	# Nur Freigeschaltetes (PlayerProfiles kennt den Stand vom Konto-Dienst)
	if emote_id.length() > Emote.MAX_ID_LENGTH or not PlayerProfiles.server_may_emote(id, emote_id):
		return
	var now := Time.get_ticks_msec()
	if now - int(_emote_times.get(id, -EMOTE_COOLDOWN)) < EMOTE_COOLDOWN - EMOTE_TOLERANCE:
		return
	_emote_times[id] = now
	server_emote_played.emit(id)
	_server_send_emote(id, emote_id)


func _server_send_emote(id: int, emote_id: String) -> void:
	rpc_all(self, &"_rpc_play_emote", id, emote_id)
	_note_endless(id, emote_id)
	if not is_dedicated_server():
		emote_played.emit(id, emote_id)


func _note_endless(id: int, emote_id: String) -> void:
	var emote := EmoteRegistry.get_emote(emote_id)
	if emote and emote.is_endless():
		_endless_emotes[id] = emote_id
	else:
		_endless_emotes.erase(id)
	set_process(not _endless_emotes.is_empty())


## Läuft nur, solange jemand ein Endlos-Emote macht: Wer geht, ist raus, und wo Emotes nicht mehr erlaubt
## sind (Runde beginnt, Absprung aus dem Flugzeug), beendet der Server es für alle.
func _process(_delta: float) -> void:
	for id: int in _endless_emotes.keys():
		if not players.has(id):
			_note_endless(id, "")
		elif is_server() and not GameManager.emotes_allowed(id):
			_server_send_emote(id, "")


## Etwas Neues freigeschaltet (Kauf im Shop) oder das Emote-Rad geändert: Der Server fragt beim Konto-Dienst
## nach, was der Spieler jetzt hat (PlayerProfiles.server_refresh, gebremst).
func request_unlock_refresh() -> void:
	if not has_joined():
		return
	if is_server():
		PlayerProfiles.server_refresh(local_id())
	else:
		_rpc_request_unlock_refresh.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_unlock_refresh() -> void:
	if is_server() and players.has(multiplayer.get_remote_sender_id()):
		PlayerProfiles.server_refresh(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func _rpc_play_emote(id: int, emote_id: String) -> void:
	if players.has(id) and (emote_id == "" or EmoteRegistry.get_emote(emote_id) != null):
		_note_endless(id, emote_id)
		emote_played.emit(id, emote_id)


# --- Server -> Clients ---------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_sync_players(new_players: Dictionary) -> void:
	players = new_players
	_on_players_updated()


@rpc("authority", "call_remote", "reliable")
func _rpc_kicked(reason: Variant) -> void:
	_kick_reason = reason


func _on_players_updated() -> void:
	if not _joined and mode != Mode.OFFLINE and players.has(local_id()):
		_joined = true
		log_info("Beigetreten als '%s'" % players[local_id()]["name"])
		if mode == Mode.CLIENT and Account.is_logged_in():
			Account.set_presence("%s:%d" % [server_address, server_port])
		joined.emit()
	players_changed.emit()


# --- Versionsprüfung ------------------------------------------------------------
# Läuft in der Anmeldephase von SceneMultiplayer, also bevor der erste RPC möglich ist:
# Verschiedene Versionen können verschiedene RPCs haben, ein RPC wäre dafür unzuverlässig.
# Beide Seiten schicken ihre Version als Text und lassen die Verbindung nur bei Gleichheit
# zu. Dieses Format nie ändern, sonst klappt die Meldung zwischen alt und neu nicht mehr.

func _on_peer_authenticating(id: int) -> void:
	(multiplayer as SceneMultiplayer).send_auth(id, GameVersion.current().to_utf8_buffer())


func _on_auth_received(id: int, data: PackedByteArray) -> void:
	# Nur die erste Nachricht zählt, sonst ließe sich das Server-Log vollschreiben.
	if is_server() and not allow_request(id, "auth", 60000):
		return
	var other := data.slice(0, 32).get_string_from_utf8()
	if other == GameVersion.current():
		(multiplayer as SceneMultiplayer).complete_auth(id)
	elif is_server():
		# Der Client trennt sich selbst, sobald er unsere Version kennt; sonst
		# trennt ihn die Zeitüberschreitung der Anmeldung (auth_timeout).
		log_info("Spieler %d abgewiesen: Version %s statt %s" % [id, other.c_escape(), GameVersion.current()])
	else:
		_end_attempt.call_deferred(Loc.msg("Andere Spielversion: Server %s, du %s. Beide brauchen dieselbe Version.",
				[other, GameVersion.current()]), _join_attempt)


func _on_peer_authentication_failed(id: int) -> void:
	_last_requests.erase(id)
	if mode == Mode.CLIENT:
		_end_attempt.call_deferred(Loc.msg("Anmeldung fehlgeschlagen. Haben du und der Server dieselbe Spielversion?"),
				_join_attempt)


## Beendet nur diesen Verbindungsversuch (nicht einen inzwischen neu gestarteten).
func _end_attempt(reason: Variant, attempt: int) -> void:
	if attempt == _join_attempt:
		_end(reason)


# --- Anmeldung mit Konto (docs/plan-konten.md) -------------------------------------------------
# Nach der Versionsprüfung fordert der Server jede Verbindung genau einmal zur Anmeldung auf. Der
# Client schickt ein Einmal-Ticket vom Konto-Dienst; der Server löst es dort ein und bekommt
# Spieler-ID und Anzeigenamen (der Name kommt also nie vom Client).
# Das Ticket gilt nur für den Server, für den der Dienst es ausgestellt hat (Server-ID, docs/plan-konten.md).
# Gäste ohne Konto melden sich mit Namen an: Testbots (--bot) und Spieler auf Servern, die der Dienst nicht kennt.
# Ein offizieller Server nimmt sie nur mit --allow-bots auf; inoffizielle Server (Host-Modus, eigene Server) zählen
# ohnehin nichts.

@rpc("authority", "call_remote", "reliable")
func _rpc_login_request() -> void:
	if mode != Mode.CLIENT or _joined:
		return
	if _account_ticket != "":
		_rpc_register_account.rpc_id(1, _account_ticket)
		_account_ticket = ""
	else:
		_rpc_register_guest.rpc_id(1, _local_name)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_register_guest(player_name: String) -> void:
	if is_server():
		_server_guest_login(multiplayer.get_remote_sender_id(), player_name)


func _server_guest_login(id: int, player_name: String) -> void:
	if not _pending_logins.has(id):
		return # schon angemeldet (oder nie aufgefordert)
	_pending_logins.erase(id)
	if Account.is_official_server() and not CmdLine.has_flag("allow-bots"):
		_kick(id, Loc.msg("Dieser Server verlangt ein Konto. Bitte melde dich im Hauptmenü an (aktuelle Spielversion nötig)."))
		return
	if not Account.guests_allowed() and not CmdLine.has_flag("allow-bots"):
		_kick(id, Loc.msg("Auf diesen Server kommst du nur mit Konto. Such ihn in der Serverliste oder lass dich einladen."))
		return
	_server_register(id, player_name, "")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_register_account(ticket: String) -> void:
	if is_server():
		_server_account_login(multiplayer.get_remote_sender_id(), ticket.left(100))


func _server_account_login(id: int, ticket: String) -> void:
	if not _pending_logins.has(id):
		return # schon angemeldet oder nie aufgefordert
	_pending_logins.erase(id)
	var r: Dictionary = await Account.redeem_ticket(ticket)
	if not multiplayer.get_peers().has(id) or players.has(id):
		return # inzwischen getrennt
	if not r.ok:
		_kick(id, Loc.msg("Anmeldung abgelehnt: %s", [r.reason]))
		return
	# Spieler-ID (neuer Dienst); ältere Dienste liefern nur account_number (dort die Kontonummer).
	var number := String(r.data.get("player_id", r.data.get("account_number", "")))
	var old: Variant = _accounts.find_key(number)
	if number == "" or old == 1: # 1 = der Host selbst
		_kick(id, Loc.msg("Dieses Konto spielt schon auf diesem Server."))
		return
	var wait := int(_kicked_until.get(number, 0)) - Time.get_ticks_msec()
	if wait > 0:
		_kick(id, Loc.msg("Du wurdest gerade rausgeworfen. Versuch es in %d min noch einmal.", [ceili(wait / 60000.0)]))
		return
	if old != null:
		_replace_connection(old)
	PlayerProfiles.set_account_info(id, r.data) # Getragenes und Freigeschaltetes vom Dienst
	_server_register(id, String(r.data.get("display_name", "")), number)
	if r.data.get("owner") == true and Account.is_hosted_server() and players.has(id):
		_owners[id] = true
		_rpc_may_moderate.rpc_id(id)


## Nur Server: Dasselbe Konto kommt mit einem gültigen Ticket noch einmal. Der Konto-Dienst gibt es nur heraus,
## wenn das alte Fenster sich nicht mehr meldet (Absturz) oder dasselbe Fenster neu verbindet. Die alte
## Verbindung ist also tot; ENet würde das erst nach bis zu 30 s merken.
func _replace_connection(old: int) -> void:
	log_info("Spieler %d ersetzt: Konto hat sich neu verbunden" % old)
	if is_peer_connected(old):
		_rpc_kicked.rpc_id(old, Loc.msg("Dein Konto hat sich in einem anderen Fenster angemeldet."))
	(multiplayer as SceneMultiplayer).disconnect_peer(old)
	_on_peer_disconnected(old) # disconnect_peer löst das Signal nicht aus


# --- Rauswerfen und Sperren (docs/serverliste.md) ---------------------------------------------------
# Nur auf Servern der Serverliste und nur für ihren Besitzer. Wer das ist, sagt der Konto-Dienst beim Einlösen des Tickets.
# Sperren merkt sich der Dienst: Er gibt dem Gesperrten für diesen Server kein Ticket mehr.

func _set_moderate(on: bool) -> void:
	if can_moderate != on:
		can_moderate = on
		moderation_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _rpc_may_moderate() -> void:
	_set_moderate(true)


## Spieler rauswerfen, mit ban auch dauerhaft sperren. Die Antwort kommt über moderation_note.
func request_remove_player(id: int, ban: bool) -> void:
	if is_server():
		_server_remove_player(local_id(), id, ban)
	else:
		_rpc_remove_player.rpc_id(1, id, ban)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_remove_player(id: int, ban: bool) -> void:
	if is_server():
		_server_remove_player(multiplayer.get_remote_sender_id(), id, ban)


## Nur Server: Darf dieser Spieler hier Spieler rauswerfen und Rekorde löschen?
func server_may_moderate(id: int) -> bool:
	return Account.is_hosted_server() and players.has(id) and (_owners.has(id) or (mode == Mode.HOST and id == 1))


func _server_remove_player(sender: int, id: int, ban: bool) -> void:
	if not server_may_moderate(sender) or not players.has(id) or server_may_moderate(id) or _kicked.has(id):
		return
	var account := get_account(id)
	var player_name := get_player_name(id)
	var note := Loc.msg("%s ist rausgeworfen.", [player_name])
	var failed := false
	if ban and account == "":
		note = Loc.msg("%s ist rausgeworfen. Gäste ohne Konto lassen sich nicht sperren.", [player_name])
		failed = true
	elif ban:
		var r: Dictionary = await Account.ban_on_server(account)
		note = Loc.msg("%s ist gesperrt.", [player_name]) if r.ok \
				else Loc.msg("%s ist rausgeworfen, aber nicht gesperrt: %s", [player_name, r.reason])
		failed = not r.ok
		if not is_server():
			return
	if account != "":
		_kicked_until[account] = Time.get_ticks_msec() + KICK_MINUTES * 60000
	if players.has(id) and get_account(id) == account and not _kicked.has(id):
		_kick(id, Loc.msg("Du bist auf diesem Server gesperrt.") if ban and not failed else Loc.msg("Du wurdest vom Server geworfen."))
	if sender == local_id():
		_show_moderation_note(note, failed)
	elif is_peer_connected(sender):
		_rpc_moderation_note.rpc_id(sender, note, failed)


@rpc("authority", "call_remote", "reliable")
func _rpc_moderation_note(note: Variant, failed: bool) -> void:
	_show_moderation_note(note, failed)


func _show_moderation_note(note: Variant, failed: bool) -> void:
	moderation_note.emit(Loc.render(note), failed)


## Nur Server: Kennung des Kontos ("" = Gast/Testbot). Seit dem Benutzernamen-Login die Spieler-ID,
## die der Dienst beim Einlösen des Tickets liefert (Feld account_number, aus Verträglichkeit so genannt).
func get_account(id: int) -> String:
	return _accounts.get(id, "")


# --- Signale der Multiplayer-API ---------------------------------------------

func _on_connected_to_server() -> void:
	# Verbindung steht -> der Server fordert gleich zur Anmeldung auf (_rpc_login_request).
	log_info("Verbunden, melde mich an")


func _on_connection_failed() -> void:
	_end(Loc.msg("Verbindung fehlgeschlagen. Läuft der Server? IP und Port prüfen."))


func _on_server_disconnected() -> void:
	_end(_kick_reason if Loc.render(_kick_reason) != "" else Loc.msg("Die Verbindung zum Server wurde getrennt."))


func _on_peer_connected(id: int) -> void:
	# Spieler zählen erst nach der Anmeldung (_rpc_register_account). Wer sich nicht anmeldet,
	# wird getrennt und gibt den Platz wieder frei.
	if is_server():
		_pending_logins[id] = true
		_rpc_login_request.rpc_id(id)
	get_tree().create_timer(REGISTER_TIMEOUT_SEC).timeout.connect(func() -> void:
		if is_server() and not players.has(id) and multiplayer.get_peers().has(id):
			multiplayer.multiplayer_peer.disconnect_peer(id)
	)


func _on_peer_disconnected(id: int) -> void:
	_kicked.erase(id)
	_last_requests.erase(id)
	_pending_logins.erase(id)
	if not is_server() or not players.has(id):
		return
	var info: Dictionary = players[id]
	players.erase(id)
	_accounts.erase(id)
	_owners.erase(id)
	_emote_times.erase(id)
	log_info("Spieler hat das Spiel verlassen: %s (ID %d)" % [info["name"], id])
	_broadcast_players()
	player_left.emit(id, info)


# --- Hilfen -------------------------------------------------------------------

## Nur Server: bremst Anfragen, die eine Nachricht an alle auslösen. true, wenn die letzte
## erlaubte Anfrage dieser Art von diesem Spieler mindestens interval_msec her ist.
func allow_request(id: int, kind: String, interval_msec: int) -> bool:
	var times: Dictionary = _last_requests.get_or_add(id, {})
	var now := Time.get_ticks_msec()
	if now - int(times.get(kind, -interval_msec)) < interval_msec:
		return false
	times[kind] = now
	return true


## Ruft node.method per RPC bei allen verbundenen Peers auf. Anders als rpc()
## werden Peers übersprungen, die gerade die Verbindung trennen (vermeidet ENet-Fehler).
func rpc_all(node: Node, method: StringName, ...args: Array) -> void:
	for id in multiplayer.get_peers():
		if is_peer_connected(id):
			node.callv("rpc_id", [id, method] + args)


## Nur Server: gemessene Laufzeit hin und zurück in Sekunden (ENet, geglättet). 0 = eigener Spieler oder nicht verbunden.
func get_ping(id: int) -> float:
	if not is_peer_connected(id):
		return 0.0
	return (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(id).get_statistic(
			ENetPacketPeer.PEER_ROUND_TRIP_TIME) / 1000.0


## Während eines Ladens steht ein Rechner still und antwortet nicht. ENet trennt ihn sonst je nach Laufzeit schon nach 5 s (spätestens
## nach 30 s), und so lange lädt eine große Karte auf einem langsamen Rechner. patient: bis LOAD_TIMEOUT_MSEC warten, sonst wieder der Standard von ENet.
func set_patient(id: int, patient: bool) -> void:
	if is_peer_connected(id):
		var time := LOAD_TIMEOUT_MSEC if patient else usual_timeout_msec
		(multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(id).set_timeout(0, time, time)


## Alles Wartende sofort losschicken statt erst im nächsten Bild: vor etwas, das den Server lange anhält.
func flush() -> void:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet and enet.host:
		enet.host.flush()


## Ist die Verbindung zu diesem Peer (noch) vollständig aufgebaut?
func is_peer_connected(id: int) -> bool:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet == null:
		return false
	var packet_peer := enet.get_peer(id)
	return packet_peer != null and packet_peer.get_state() == ENetPacketPeer.STATE_CONNECTED


func _exit_tree() -> void:
	# Beim Beenden sauber trennen, damit der Server es sofort merkt.
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()


func log_info(message: String) -> void:
	var prefix := "Offline" # noloc: nur im Log
	match mode:
		Mode.SERVER: prefix = "Server" # noloc
		Mode.HOST: prefix = "Host " + _local_name # noloc
		Mode.CLIENT: prefix = "Client " + _local_name # noloc
	print("[%s] %s" % [prefix, message])
