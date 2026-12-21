extends Node
## Zentrale Netzwerkverwaltung (Autoload "NetworkManager").
##
## Startet dedizierten Server, Host (Server + Spieler) oder Client und führt
## die Spielerliste. Nur der Server verändert die Liste; Clients bekommen sie
## per RPC gespiegelt. Clients schicken Wünsche (Bereit, Farbe, ...) als
## Anfrage an den Server, der sie prüft und den neuen Stand an alle verteilt.

const PlayerColors := preload("res://core/player_colors.gd")
const CmdLine := preload("res://core/cmdline.gd")
const PlayerIdentity := preload("res://core/player_identity.gd")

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

const DEFAULT_PORT := 7777
## Nicht größer als die Farbpalette (PlayerColors), sonst gibt es Farben doppelt.
const MAX_PLAYERS := 12
const MAX_NAME_LENGTH := 16
const JOIN_TIMEOUT_SEC := 10.0
## So lange darf eine Verbindung ohne Anmeldung einen Platz belegen.
const REGISTER_TIMEOUT_SEC := 10.0

enum Mode { OFFLINE, SERVER, HOST, CLIENT }

var mode: Mode = Mode.OFFLINE
## peer_id -> { "name": String, "color": int, "ready": bool, "order": int, "cosmetics": Dictionary }
## "order" ist die Beitrittsreihenfolge (kleinste = Spielleiter), "cosmetics" { Platz: Kennung }.
var players: Dictionary = {}
var server_address := ""
var server_port := DEFAULT_PORT

var _local_name := ""
var _joined := false
var _kick_reason := ""
var _next_order := 0
var _join_attempt := 0
## Nur Server: abgewiesene Peers, die gleich getrennt werden (id -> true).
var _kicked: Dictionary = {}
## Nur Server: letzte Anfragen je Peer (id -> { Art: Zeitpunkt in ms }), siehe allow_request().
var _last_requests: Dictionary = {}
## Nur Server: offene Zufallszahlen der Anmeldung (id -> PackedByteArray), je Verbindung eine.
var _challenges: Dictionary = {}
## Nur Server: feste Spieler-IDs (id -> UID, "" = Gast). Steht nicht in players, weil die
## Mitspieler sie nicht bekommen.
var _uids: Dictionary = {}
var _identity: PlayerIdentity = null
## Nur Client mit Konto: Einmal-Ticket für den nächsten Beitritt (docs/plan-konten.md, Etappe 4).
var _account_ticket := ""


func _ready() -> void:
	# Versionsprüfung vor jedem RPC (siehe "Versionsprüfung" unten)
	var scene_multiplayer := multiplayer as SceneMultiplayer
	scene_multiplayer.auth_callback = _on_auth_received
	scene_multiplayer.peer_authenticating.connect(_on_peer_authenticating)
	scene_multiplayer.peer_authentication_failed.connect(_on_peer_authentication_failed)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


# --- Verbindung aufbauen / beenden -------------------------------------------

## Dedizierter Server ohne eigenen Spieler.
func start_dedicated_server(port: int) -> Error:
	var err := _create_server(port)
	if err != OK:
		return err
	mode = Mode.SERVER
	server_port = port
	log_info("Dedizierter Server läuft auf Port %d (max. %d Spieler, Version %s)" % [port, MAX_PLAYERS, GameVersion.current()])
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
	log_info("Host läuft auf Port %d" % port)
	if Account.enabled() and Account.is_logged_in():
		# Der Host ist selbst Server: Konto direkt übernehmen (inoffiziell, zählt also nichts).
		PlayerProfiles.set_account_info(1, {"unlocked": Account.progress.get("unlocked", []),
				"equipped": CosmeticProgress.get_equipped()})
		_server_register(1, Account.display_name, "konto:" + Account.account_number)
		Account.set_presence("host:%d" % port)
	else:
		_server_register(1, player_name, get_identity().uid)
	return OK


## ticket: Einmal-Ticket vom Konto-Dienst (Account.join_ticket), "" = ohne Konto (Bots, alte Anmeldung).
func join_game(player_name: String, address: String, port: int, ticket := "") -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	mode = Mode.CLIENT
	server_address = address
	server_port = port
	_local_name = player_name
	_account_ticket = ticket
	_kick_reason = ""
	# Eigene Zeitüberschreitung, damit man nicht ewig auf "Verbinde..." hängt.
	_join_attempt += 1
	var attempt := _join_attempt
	get_tree().create_timer(JOIN_TIMEOUT_SEC).timeout.connect(func() -> void:
		if attempt == _join_attempt and mode == Mode.CLIENT and not _joined:
			_end("Zeitüberschreitung: Der Server antwortet nicht.")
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
	_challenges.clear()
	_uids.clear()
	_next_order = 0
	return OK


func _end(reason: String) -> void:
	if mode == Mode.OFFLINE:
		return
	if reason != "":
		log_info("Verbindung beendet: " + reason)
	mode = Mode.OFFLINE
	_join_attempt += 1
	var peer := multiplayer.multiplayer_peer
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if peer:
		peer.close()
	players.clear()
	_challenges.clear()
	_uids.clear()
	_account_ticket = ""
	if Account.enabled():
		Account.set_presence("")
	_joined = false
	_kick_reason = ""
	players_changed.emit()
	disconnected.emit(reason)


# --- Abfragen -----------------------------------------------------------------

func is_server() -> bool:
	return mode == Mode.SERVER or mode == Mode.HOST


func is_dedicated_server() -> bool:
	return mode == Mode.SERVER


func local_id() -> int:
	return multiplayer.get_unique_id()


func has_joined() -> bool:
	return _joined


## Nur Server: feste ID des Spielers ("" = Gast). In allem anderen gilt die Peer-ID.
func get_uid(id: int) -> String:
	return _uids.get(id, "")


## Schlüssel und UID dieses Rechners (beim ersten Mal angelegt). Testbots sind Gäste, damit sie
## keinen Fortschritt sammeln; mit --with-uid bekommen auch sie eine.
func get_identity() -> PlayerIdentity:
	if _identity == null:
		var guest := CmdLine.has_flag("bot") and not CmdLine.has_flag("with-uid")
		_identity = PlayerIdentity.new("" if guest else PlayerIdentity.PATH)
	return _identity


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

func _server_register(id: int, player_name: String, uid: String) -> void:
	if players.has(id) or _kicked.has(id):
		return
	if players.size() >= MAX_PLAYERS:
		_kick(id, "Der Server ist voll (max. %d Spieler)." % MAX_PLAYERS)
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
	_uids[id] = uid
	players[id]["cosmetics"] = PlayerProfiles.server_join(id, own_name)
	log_info("Spieler beigetreten: %s (ID %d)" % [final_name, id])
	_broadcast_players()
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


func _kick(id: int, reason: String) -> void:
	_kicked[id] = true
	log_info("Spieler %d abgewiesen: %s" % [id, reason])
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
	# Bremse, weil jede Änderung an alle geht (der Client selbst wartet 300 ms)
	var now := Time.get_ticks_msec()
	if now - int(_cosmetic_times.get(id, -1000)) < 100:
		return
	for old: int in _cosmetic_times.keys():
		if not players.has(old):
			_cosmetic_times.erase(old)
	_cosmetic_times[id] = now
	_dress(id, PlayerProfiles.server_wear(id, CosmeticRegistry.sanitize(ids)))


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
## Abstand zwischen zwei Emotes eines Spielers (ms)
const EMOTE_COOLDOWN := 1500
## So viel früher nimmt der Server sie an, weil Pakete nicht gleichmäßig ankommen (ms).
const EMOTE_TOLERANCE := 200
## Nur Server: Zeitpunkt des letzten Emotes je Spieler (ms).
var _emote_times: Dictionary = {}
var _own_emote_time := -EMOTE_COOLDOWN


func request_emote(emote_id: String) -> void:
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


func _server_play_emote(id: int, emote_id: String) -> void:
	if not players.has(id) or not GameManager.emotes_allowed(id):
		return
	if EmoteRegistry.get_emote(emote_id) == null:
		return
	var now := Time.get_ticks_msec()
	if now - int(_emote_times.get(id, -EMOTE_COOLDOWN)) < EMOTE_COOLDOWN - EMOTE_TOLERANCE:
		return
	_emote_times[id] = now
	rpc_all(self, &"_rpc_play_emote", id, emote_id)
	if not is_dedicated_server():
		emote_played.emit(id, emote_id)


@rpc("authority", "call_remote", "reliable")
func _rpc_play_emote(id: int, emote_id: String) -> void:
	if players.has(id) and EmoteRegistry.get_emote(emote_id) != null:
		emote_played.emit(id, emote_id)


# --- Server -> Clients ---------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_sync_players(new_players: Dictionary) -> void:
	players = new_players
	_on_players_updated()


@rpc("authority", "call_remote", "reliable")
func _rpc_kicked(reason: String) -> void:
	_kick_reason = reason


func _on_players_updated() -> void:
	if not _joined and mode != Mode.OFFLINE and players.has(local_id()):
		_joined = true
		log_info("Beigetreten als '%s'" % players[local_id()]["name"])
		if mode == Mode.CLIENT and Account.enabled() and Account.is_logged_in():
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
		_end_attempt.call_deferred("Andere Spielversion: Server %s, du %s. Beide brauchen dieselbe Version."
				% [other, GameVersion.current()], _join_attempt)


func _on_peer_authentication_failed(id: int) -> void:
	_last_requests.erase(id)
	if mode == Mode.CLIENT:
		_end_attempt.call_deferred("Anmeldung fehlgeschlagen. Haben du und der Server dieselbe Spielversion?",
				_join_attempt)


## Beendet nur diesen Verbindungsversuch (nicht einen inzwischen neu gestarteten).
func _end_attempt(reason: String, attempt: int) -> void:
	if attempt == _join_attempt:
		_end(reason)


# --- Anmeldung mit fester Spieler-ID ----------------------------------------------
# Nach der Versionsprüfung schickt der Server jeder Verbindung eine eigene Zufallszahl. Der
# Client unterschreibt sie mit seinem Schlüssel (core/player_identity.gd) und meldet sich damit
# an. Die Zufallszahl gilt genau einmal, eine mitgeschnittene Anmeldung ist also wertlos.

@rpc("authority", "call_remote", "reliable")
func _rpc_challenge(nonce: PackedByteArray) -> void:
	if mode != Mode.CLIENT or _joined:
		return
	if _account_ticket != "":
		_rpc_register_account.rpc_id(1, _account_ticket)
		_account_ticket = ""
		return
	var identity := get_identity()
	if identity.is_guest():
		_rpc_register.rpc_id(1, _local_name, "", PackedByteArray())
	else:
		_rpc_register.rpc_id(1, _local_name, identity.public_key, identity.sign_challenge(nonce))


@rpc("any_peer", "call_remote", "reliable")
func _rpc_register(player_name: String, public_key: String, signature: PackedByteArray) -> void:
	if is_server():
		_server_login(multiplayer.get_remote_sender_id(), player_name, public_key, signature)


func _server_login(id: int, player_name: String, public_key: String, signature: PackedByteArray) -> void:
	if not _challenges.has(id):
		return # schon benutzt (oder nie verschickt)
	var nonce: PackedByteArray = _challenges[id]
	_challenges.erase(id)
	# Gäste ohne Konto: nur mit --allow-bots oder als Host in Entwicklerbuilds (Knopf „+ Bot“ der Lobby)
	var guests_ok := CmdLine.has_flag("allow-bots") or (mode == Mode.HOST and DevBots.available())
	if Account.enabled() and not guests_ok:
		_kick(id, "Dieser Server verlangt ein Konto. Bitte melde dich im Hauptmenü an (aktuelle Spielversion nötig).")
		return
	var uid := ""
	if public_key != "":
		uid = PlayerIdentity.verify(public_key, nonce, signature)
		if uid == "":
			_kick(id, "Anmeldung fehlgeschlagen: Deine Spieler-ID ließ sich nicht prüfen.")
			return
	_server_register(id, player_name, uid)


# --- Anmeldung mit Konto (docs/plan-konten.md, Etappe 4) ----------------------------------------
# Statt der Unterschrift schickt der Client ein Einmal-Ticket vom Konto-Dienst. Der Server löst es
# dort ein und bekommt Kontonummer und Anzeigenamen; der Name kommt also nie vom Client.

@rpc("any_peer", "call_remote", "reliable")
func _rpc_register_account(ticket: String) -> void:
	if is_server():
		_server_account_login(multiplayer.get_remote_sender_id(), ticket.left(100))


func _server_account_login(id: int, ticket: String) -> void:
	if not _challenges.has(id):
		return # schon angemeldet oder nie aufgefordert
	_challenges.erase(id)
	if not Account.enabled():
		_kick(id, "Dieser Server ist ohne Konten gestartet (--accounts-url fehlt).")
		return
	var r: Dictionary = await Account.redeem_ticket(ticket)
	if not multiplayer.get_peers().has(id) or players.has(id):
		return # inzwischen getrennt
	if not r.ok:
		_kick(id, "Anmeldung abgelehnt: " + String(r.message))
		return
	var number := String(r.data.get("account_number", ""))
	for other: int in _uids:
		if _uids[other] == "konto:" + number:
			_kick(id, "Dieses Konto spielt schon auf diesem Server.")
			return
	PlayerProfiles.set_account_info(id, r.data) # Getragenes und Freigeschaltetes vom Dienst
	_server_register(id, String(r.data.get("display_name", "")), "konto:" + number)


## Nur Server: Kontonummer des Spielers ("" = Gast/Bot oder ohne Konten).
func get_account(id: int) -> String:
	var uid: String = _uids.get(id, "")
	return uid.trim_prefix("konto:") if uid.begins_with("konto:") else ""


# --- Signale der Multiplayer-API ---------------------------------------------

func _on_connected_to_server() -> void:
	# Verbindung steht -> der Server schickt gleich die Zufallszahl zur Anmeldung (_rpc_challenge).
	log_info("Verbunden, melde mich an")


func _on_connection_failed() -> void:
	_end("Verbindung fehlgeschlagen. Läuft der Server? IP und Port prüfen.")


func _on_server_disconnected() -> void:
	_end(_kick_reason if _kick_reason != "" else "Die Verbindung zum Server wurde getrennt.")


func _on_peer_connected(id: int) -> void:
	# Spieler zählen erst nach der Anmeldung (_rpc_register). Wer sich nicht anmeldet,
	# wird getrennt und gibt den Platz wieder frei.
	if is_server():
		_challenges[id] = PlayerIdentity.make_challenge()
		_rpc_challenge.rpc_id(id, _challenges[id])
	get_tree().create_timer(REGISTER_TIMEOUT_SEC).timeout.connect(func() -> void:
		if is_server() and not players.has(id) and multiplayer.get_peers().has(id):
			multiplayer.multiplayer_peer.disconnect_peer(id)
	)


func _on_peer_disconnected(id: int) -> void:
	_kicked.erase(id)
	_last_requests.erase(id)
	_challenges.erase(id)
	if not is_server() or not players.has(id):
		return
	var info: Dictionary = players[id]
	players.erase(id)
	_uids.erase(id)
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
	var prefix := "Offline"
	match mode:
		Mode.SERVER: prefix = "Server"
		Mode.HOST: prefix = "Host " + _local_name
		Mode.CLIENT: prefix = "Client " + _local_name
	print("[%s] %s" % [prefix, message])
