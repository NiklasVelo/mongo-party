extends Node
## Konto beim zentralen Konto-Dienst (Autoload „Account“, docs/plan-konten.md).
## Hält Sitzungs-Token, Benutzername, Spieler-ID und Anzeigenamen; spricht den Dienst per HTTPS an.
## Anmelden mit Benutzername + Passwort, „Passwort vergessen“ mit dem Wiederherstellungscode
## (docs/konzepte/login-benutzername-passwort.md). Altkonten aus 3.0 haben noch keinen Benutzernamen
## (needs_username): ihre alte Kontonummer ist ihr Wiederherstellungscode, sie steht nur bis zur Wahl des
## Benutzernamens in user://konto.json.
##
## Standard ist der echte Dienst (DEFAULT_URL); --accounts-url URL nimmt einen anderen (Testdienst
## tools/konten_dev.sh). Nur Testbots ohne Konto (--bot ohne --test-account) spielen als Gäste,
## für sie ist enabled() false (Namensfeld, kein Dienst).
##
## Alle Aufrufe sind asynchron und liefern ein Ergebnis-Dictionary:
##   { ok: bool, status: int, data: Dictionary, error: String, message: String (deutsch) }
##   var r := await Account.login(benutzername, passwort)

const CmdLine := preload("res://core/cmdline.gd")

signal logged_in
signal logged_out
## Name, Benutzername, must_change_pw oder needs_username haben sich geändert.
signal account_changed
## Neuer Fortschritt vom Dienst (/v1/me), Aufbau wie CosmeticStats.normalize.
signal progress_changed(data: Dictionary)
## Nur eigener Server der Serverliste: Der Dienst hat auf unsere Meldung geantwortet (hosted).
signal hosted_changed
## Nur Server mit Einstellungsdatei: Der Konto-Dienst nimmt sie nicht an (Servernachricht)
signal settings_refused(reason: Dictionary)

const PATH := "user://konto.json"
## Der echte Konto-Dienst (docs/plan-konten.md, „Ort und Betrieb“).
const DEFAULT_URL := "https://konten.halluzinator.de"
## So oft meldet das Spiel dem Dienst, dass es noch auf einem Server ist. Nach drei ausgefallenen Meldungen
## (9 s) gilt das Konto als weg, z. B. nach einem Absturz (joining.py, MISSED_BEATS).
const PRESENCE_INTERVAL := 3
## Beim Schließen des Spiels: so lange (ms) darf das Abmelden höchstens dauern.
const GOODBYE_MS := 1500
const TIMEOUT := 12.0
## So oft meldet sich ein fremder Server beim Dienst (servers.py, ANNOUNCE_SECONDS). Danach gilt er als weg.
const ANNOUNCE_INTERVAL := 30.0
const MAX_BODY := 256 * 1024
## Kosmetik-Cache je Konto (CosmeticProgress), Schlüssel: account_key()
const COSMETIC_CACHE := "user://kosmetik_konto_%s.json"
## Schlüssel der eigenen Server auf diesem Rechner: { Dienst-Adresse: { Server-ID: Schlüssel } } (docs/serverliste.md)
const HOSTED_KEYS := "user://server_schluessel.json"
## So beginnt ein dauerhafter Schlüssel (hosting.py, KEY_PREFIX)
const HOSTED_PREFIX := "mongo-server-"

var base_url := ""
var token := ""
## Benutzername zum Anmelden ("" = Altkonto, das noch keinen gewählt hat). Sieht nur der Spieler selbst.
var username := ""
## Öffentliche Spieler-ID (Kennung bei Servern, Ergebnissen, Rekorden). Kein Geheimnis.
var player_id := ""
## Altkonto ohne Benutzernamen: Pflichtfenster „Benutzername wählen“ (wie must_change_pw).
var needs_username := false
## Alte Kontonummer: nur solange needs_username (sie ist dann der Wiederherstellungscode). Danach leer.
var account_number := ""
var account_number_display := ""
var display_name := ""
var must_change_pw := false
## false = Konto ohne Passwort (meldet sich über eine Plattform an): kein Pflichtfenster, kein Passwort-Feld.
var has_password := true
## Unix-Zeit, zu der der Wiederherstellungscode erzeugt wurde (0 = unbekannt).
var recovery_set_at := 0
## Eben erzeugter Wiederherstellungscode (Registrieren, Wiederherstellen, neu erzeugt). Nur im Speicher,
## wird einmal angezeigt; der Dienst kennt nur den Hash.
var last_recovery_code := ""
var expires_at := 0
## Zuletzt vom Dienst geladener Fortschritt ({} = noch keiner)
var progress: Dictionary = {}
## Dieses Spielfenster (für „eine Verbindung je Konto“). Neu bei jedem Start.
var instance := ""
## Testläufe (--test-account NAME): Konto nur im Speicher, nicht in user://konto.json.
var _persist := true
## Nur Server: Schlüssel eines offiziellen Servers (--server-key-file).
var _server_key := ""
## Nur fremder Server (Host-Modus, selbst betrieben): Kennung vom Dienst ("" = keine) und der selbst gewürfelte Schlüssel
## dazu. Beide gelten nur bis zum Beenden.
var server_id := ""
var _foreign_key := ""
## Nur Server mit dauerhaftem Schlüssel (--server-key-file oder aus der Serverliste gestartet, docs/serverliste.md)
var _hosted_key := ""
var _hosted_from_file := false
## Nur Server mit Einstellungsdatei (ServerConfig): Hat der Dienst Name, Zugang usw. daraus schon übernommen?
var _settings_sent := false
var _test_keys := {} # statt HOSTED_KEYS, wenn nichts gespeichert wird (_persist)
## Was der Dienst über diesen Server sagt: title, access, guests, reachable. Leer = er kennt den Schlüssel nicht oder prüft
## (älterer Dienst) weder Passwort noch Sperren: Dann kommt niemand herein.
var hosted := {}
var _foreign_port := 0
var _announce_timer: Timer
## Nur Client: Ist der Server, für den das letzte Ticket gilt, laut Dienst einer von unseren? Der Dienst sagt es, nicht der
## Server. Ältere Dienste sagen nichts, dann gilt wie früher die Angabe des Servers.
var joined_official := true
## Nur Client: Name dieses Servers laut Dienst, wenn es einer aus der Serverliste ist ("" = keiner oder älterer Dienst).
var joined_title := ""
var _presence_server := ""
var _presence_timer: Timer


func _ready() -> void:
	var bytes := Crypto.new().generate_random_bytes(12)
	instance = bytes.hex_encode()
	_persist = not CmdLine.has_flag("test-account")
	base_url = CmdLine.get_value("accounts-url", DEFAULT_URL).strip_edges().trim_suffix("/")
	# Testbots spielen ohne Konto (Gäste), außer sie bekommen eines (--test-account).
	if CmdLine.has_flag("bot") and not CmdLine.has_flag("test-account"):
		base_url = ""
	if base_url != "" and not _allowed_url(base_url):
		push_warning("Konto-Dienst: nur https:// (oder http://127.0.0.1 zum Testen) erlaubt: " + base_url)
		base_url = ""
	if enabled():
		if _persist:
			_load()
		_read_server_key()
		_presence_timer = Timer.new()
		_presence_timer.wait_time = PRESENCE_INTERVAL
		_presence_timer.timeout.connect(_send_presence)
		add_child(_presence_timer)
		_announce_timer = Timer.new()
		_announce_timer.wait_time = ANNOUNCE_INTERVAL
		_announce_timer.timeout.connect(_announce)
		add_child(_announce_timer)


## Läuft das Spiel mit Konten? false nur für Testbots ohne Konto (Gäste).
func enabled() -> bool:
	return base_url != ""


func is_logged_in() -> bool:
	return token != "" and (expires_at == 0 or expires_at > int(Time.get_unix_time_from_system()))


# --- Aufrufe ------------------------------------------------------------------------------------

## Kennung fürs Lokale (Kosmetik-Cache, Host-Modus): Spieler-ID, solange unbekannt die alte Nummer.
func account_key() -> String:
	return player_id if player_id != "" else account_number


func register(user: String, player_name: String, password: String) -> Dictionary:
	var r := await _request(HTTPClient.METHOD_POST, "/v1/register",
		{"username": user.strip_edges(), "display_name": player_name, "password": password,
		"device": Platform.device_name()}, false)
	if r.ok:
		last_recovery_code = String(r.data.get("recovery_code", ""))
		_take_session(r.data)
	return r


## Eingabe nur aus Ziffern (mit Leerzeichen/Bindestrichen) = alte Kontonummer (Übergangsfrist).
## Benutzernamen dürfen nicht nur aus Ziffern bestehen, das ist also eindeutig.
static func looks_like_number(text: String) -> bool:
	var digits := text.replace(" ", "").replace("-", "").strip_edges()
	if digits == "":
		return false
	for ch in digits:
		if ch < "0" or ch > "9":
			return false
	return true


func login(user_or_number: String, password: String) -> Dictionary:
	var body := {"password": password, "device": Platform.device_name()}
	if looks_like_number(user_or_number):
		body["account_number"] = user_or_number.strip_edges()
	else:
		body["username"] = user_or_number.strip_edges()
	var r := await _request(HTTPClient.METHOD_POST, "/v1/login", body, false)
	if r.ok:
		_take_session(r.data)
	return r


## Passwort vergessen: Benutzername (leer = Altkonto ohne Benutzernamen) + Code + neues Passwort.
## Danach angemeldet, alle anderen Geräte abgemeldet, neuer Code in last_recovery_code.
func recover(user: String, code: String, new_password: String) -> Dictionary:
	var r := await _request(HTTPClient.METHOD_POST, "/v1/recover",
		{"username": user.strip_edges(), "code": code.strip_edges(), "new_password": new_password,
		"device": Platform.device_name()}, false)
	if r.ok:
		last_recovery_code = String(r.data.get("recovery_code", ""))
		_take_session(r.data)
	return r


## Altkonten: Vorschlag für den Benutzernamen (aus dem Anzeigenamen, frei). r.data.username
func username_suggestion() -> Dictionary:
	return await _request(HTTPClient.METHOD_GET, "/v1/me/username-suggestion")


## Altkonten: Benutzernamen einmalig festlegen. Danach verschwindet die alte Nummer aus konto.json.
func set_username(user: String) -> Dictionary:
	var r := await _request(HTTPClient.METHOD_POST, "/v1/me/username", {"username": user.strip_edges()})
	if r.ok:
		_take_account(r.data)
		_save()
	return r


## Neuen Wiederherstellungscode erzeugen (Passwort nötig); der alte gilt sofort nicht mehr.
func new_recovery_code(password: String) -> Dictionary:
	var r := await _request(HTTPClient.METHOD_POST, "/v1/me/recovery-code", {"password": password})
	if r.ok:
		last_recovery_code = String(r.data.get("recovery_code", ""))
		recovery_set_at = int(r.data.get("recovery_set_at", recovery_set_at))
		_save()
		account_changed.emit()
	return r


## Stand vom Dienst holen (beim Start im Hintergrund). Abgelaufene Sitzung -> abgemeldet.
## Bringt auch den Fortschritt mit (Kosmetik, Zähler, Battle Pass): progress_changed.
func refresh() -> Dictionary:
	var r := await _request(HTTPClient.METHOD_GET, "/v1/me")
	if r.ok:
		_take_account(r.data)
		expires_at = int(r.data.get("session_expires_at", expires_at))
		_save()
		if r.data.get("progress") is Dictionary:
			progress = r.data["progress"]
			progress_changed.emit(progress)
	return r


## Getragenes beim Dienst ändern (geht auch ohne Server). r.data.equipped: was der Dienst angenommen hat.
func set_equipped(ids: Dictionary) -> Dictionary:
	var r := await _request(HTTPClient.METHOD_PUT, "/v1/me/equipped", {"equipped": ids})
	if r.ok and r.data.get("equipped") is Dictionary:
		progress["equipped"] = r.data["equipped"]
	return r


## Belegung des Emote-Rads speichern (Kennung oder "" je Platz, [] = von selbst). Der Dienst nimmt nur
## freigeschaltete Emotes und antwortet mit der gültigen Belegung.
func set_emote_wheel(wheel: Array) -> Dictionary:
	var r := await _request(HTTPClient.METHOD_PUT, "/v1/me/emotes", {"wheel": wheel})
	if r.ok and r.data.get("emote_wheel") is Array:
		progress["emote_wheel"] = r.data["emote_wheel"]
	return r


## Shop (Etappe 7): Angebot { coins, items: [{id, name, slot, rarity, price, owned}] }.
func shop() -> Dictionary:
	return await _request(HTTPClient.METHOD_GET, "/v1/shop")


## Kaufen; price = angezeigter Preis. Danach Stand neu holen (Münzen, Freischaltungen).
func buy(item: String, price: int) -> Dictionary:
	var r := await _request(HTTPClient.METHOD_POST, "/v1/shop/buy", {"item": item, "price": price})
	if r.ok:
		refresh()
	return r


func logout() -> Dictionary:
	var r := await _request(HTTPClient.METHOD_POST, "/v1/logout")
	_forget() # auch wenn der Dienst nicht erreichbar ist: lokal abmelden
	return r


func change_password(old_password: String, new_password: String) -> Dictionary:
	var r := await _request(HTTPClient.METHOD_POST, "/v1/password", {"old": old_password, "new": new_password})
	if r.ok:
		must_change_pw = false
		_save()
		account_changed.emit()
	return r


func rename(new_name: String) -> Dictionary:
	var r := await _request(HTTPClient.METHOD_PUT, "/v1/me/name", {"display_name": new_name})
	if r.ok:
		display_name = String(r.data.get("display_name", new_name))
		_save()
		account_changed.emit()
	return r


## Konten ohne Passwort: password "", dafür verlangt der Dienst eine frische Anmeldung (reauth_required).
func delete_account(password: String) -> Dictionary:
	var r := await _request(HTTPClient.METHOD_DELETE, "/v1/me", {"password": password})
	if r.ok:
		username = "" # nicht mehr im Anmeldefenster vorschlagen
		player_id = ""
		account_number = ""
		account_number_display = ""
		display_name = ""
		_forget()
	return r


# --- Beitreten (Etappe 4) -----------------------------------------------------------------------

## Einmal-Ticket für den Server unter addr ("host:port"). ip: wohin das Spiel wirklich verbindet, daran erkennt der Dienst
## den Server. Das Ticket gilt nur für diesen einen. r.data: ticket, server_id, official, address, port.
## r.error "unknown_server": Der Dienst kennt dort keinen. Dann gibt es kein Ticket (beitreten geht nur ohne Konto).
## door: { password } oder { invite }, wenn ein selbst betriebener Server das verlangt (r.error in DOOR_ERRORS).
func join_ticket(addr: String, ip: String, door := {}) -> Dictionary:
	return _note_official(await _request(HTTPClient.METHOD_POST, "/v1/join-ticket",
			{"server": addr, "ip": ip, "instance": instance}.merged(door)))


## Wie join_ticket, aber über die Kennung des Servers: Die Adresse kommt vom Dienst.
func join_ticket_by_id(id: String, door := {}) -> Dictionary:
	return _note_official(await _request(HTTPClient.METHOD_POST, "/v1/join-ticket",
			{"server_id": id, "instance": instance}.merged(door)))


## Mit dem Einladungscode eines selbst betriebenen Servers (Serverliste).
func join_ticket_by_invite(code: String) -> Dictionary:
	return _note_official(await _request(HTTPClient.METHOD_POST, "/v1/join-ticket", {"invite": code.left(40), "instance": instance}))


func _note_official(r: Dictionary) -> Dictionary:
	joined_official = bool(r.data.get("official", true)) if r.ok else r.error != "unknown_server"
	joined_title = str(r.data.get("title", "")) if r.ok and not joined_official else ""
	return r


## Gibt es gerade private Runden (docs/private-runden.md)? r.data: available, free, code (eigene laufende Runde).
## Ältere Dienste kennen das nicht: r.ok ist dann false.
func rounds_status() -> Dictionary:
	return await _request(HTTPClient.METHOD_GET, "/v1/rounds")


## Private Runde bestellen. r.data.code: Einladungscode, gilt sofort.
func create_round() -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, "/v1/rounds", {})


## Mit Einladungscode beitreten. r.data.state: "starting" (gleich noch einmal fragen) oder "open" mit address, port, ticket.
func join_round(code: String) -> Dictionary:
	return _note_official(await _request(HTTPClient.METHOD_POST, "/v1/rounds/join", {"code": code.left(40), "instance": instance}))


## Ab jetzt alle PRESENCE_INTERVAL Sekunden melden, dass dieses Fenster auf addr spielt ("" = nicht mehr).
func set_presence(addr: String) -> void:
	if not enabled() or not is_logged_in():
		return
	_presence_server = addr
	if addr == "":
		_presence_timer.stop()
		_request(HTTPClient.METHOD_POST, "/v1/presence", {"server": null, "instance": instance})
	else:
		_presence_timer.start()
		_send_presence()


func _send_presence() -> void:
	if _presence_server != "" and is_logged_in():
		_request(HTTPClient.METHOD_POST, "/v1/presence",
				{"server": _presence_server, "instance": instance, "interval": PRESENCE_INTERVAL},
				true, PackedStringArray(), true)


## Spiel wird geschlossen: sofort abmelden, damit das Konto gleich wieder frei ist. HTTPRequest braucht dafür
## weitere Bilder, die es nicht mehr gibt; deshalb hier von Hand und kurz blockierend. Klappt es nicht, läuft
## die Frist des Dienstes ab.
func _exit_tree() -> void:
	if _presence_server == "" or not is_logged_in():
		return
	_presence_server = ""
	var secure := base_url.begins_with("https://")
	var host := base_url.get_slice("://", 1).get_slice("/", 0)
	var port := -1
	if host.contains(":"):
		port = host.get_slice(":", 1).to_int()
		host = host.get_slice(":", 0)
	var http := HTTPClient.new()
	if http.connect_to_host(host, port, TLSOptions.client() if secure else null) != OK:
		return
	var until := Time.get_ticks_msec() + GOODBYE_MS
	var sent := false
	while Time.get_ticks_msec() < until:
		http.poll()
		var status := http.get_status()
		if status == HTTPClient.STATUS_CONNECTED and not sent:
			sent = true
			http.request(HTTPClient.METHOD_POST, "/v1/presence",
					["Content-Type: application/json", "Authorization: Bearer " + token],
					JSON.stringify({"server": null, "instance": instance}))
		elif http.has_response() or not status in [HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING,
				HTTPClient.STATUS_CONNECTED, HTTPClient.STATUS_REQUESTING]:
			break # angekommen oder gescheitert
		OS.delay_msec(5)
	http.close()


## Nur Server: Er läuft jetzt auf port (0 = nicht mehr). Fremde Server melden sich beim Dienst, damit er Tickets für sie
## ausstellen kann. Unsere eigenen (--server-key-file) hat der Admin eingetragen, sie melden nichts.
## Aus dem Editor nur mit --accounts-url: Testläufe sollen sich nicht beim echten Dienst melden.
func set_serving(port: int) -> void:
	if _announce_timer == null or _server_key != "" or not (_hosted_key != "" or OS.has_feature("template") or CmdLine.has_flag("accounts-url")):
		return
	if port == 0 and _hosted_key != "":
		_say_closed()
	_foreign_port = port
	_settings_sent = false
	server_id = ""
	hosted = {}
	if port > 0:
		_foreign_key = _hosted_key if _hosted_key != "" else Crypto.new().generate_random_bytes(32).hex_encode()
	else:
		_foreign_key = ""
		if not _hosted_from_file:
			_hosted_key = ""
	if port > 0:
		_announce_timer.start()
		_announce()
	else:
		_announce_timer.stop()


func _announce() -> void:
	var key := _foreign_key
	if _hosted_from_file and not _settings_sent and not await _send_settings():
		return # noch nicht gemeldet, also kommt auch niemand herein; der nächste Versuch folgt mit dem Timer
	if key != _foreign_key or key == "":
		return
	var body := {"port": _foreign_port, "local": Array(IP.get_local_addresses()).slice(0, 64)}
	if _hosted_key != "":
		body.merge({"version": GameVersion.current(), "language": GameManager.server_language, "players": NetworkManager.players.size(),
				"max_players": NetworkManager.player_limit})
	var r: Dictionary = await _request(HTTPClient.METHOD_POST, "/v1/server/announce", body, false,
			PackedStringArray(["X-Server-Key: " + key]), true)
	if key != _foreign_key or key == "":
		return # inzwischen beendet oder neu gestartet
	if r.ok and server_id == "":
		NetworkManager.log_info("Beim Konto-Dienst angemeldet, Server-ID %s" % r.data.get("server_id", ""))
	if r.ok:
		server_id = String(r.data.get("server_id", ""))
	elif r.status == 404:
		server_id = "" # älterer Dienst ohne Server-IDs: einlösen wie früher ohne Schlüssel
	if _hosted_key != "" and (r.ok or r.status in [403, 404]): # sonst nur kurz nicht erreichbar: Es gilt die letzte Antwort
		var answer: Dictionary = r.data if r.ok and r.data.get("hosted") == true else {}
		if answer.is_empty():
			NetworkManager.log_info("Der Konto-Dienst nimmt den Server-Schlüssel nicht an, niemand kommt herein: %s" % r.message)
		elif answer.get("reachable") == false and hosted.get("reachable") != false:
			NetworkManager.log_info("Von außen nicht erreichbar: Port %d (UDP) im Router freigeben" % _foreign_port)
		hosted = answer
		hosted_changed.emit()
	elif _hosted_key != "" and hosted.is_empty():
		_log_service_away(r)


## Name, Zugang, Passwort und Gäste aus der Einstellungsdatei an den Dienst, einmal je Start und vor der ersten Meldung: Sonst
## wäre der Server kurz mit dem alten, vielleicht offenen Zugang erreichbar. Sagt der Dienst nein, startet der Server nicht.
func _send_settings() -> bool:
	var settings := ServerConfig.current().service_settings()
	if settings.is_empty():
		_settings_sent = true
		return true
	var r := await _request(HTTPClient.METHOD_PUT, "/v1/server/settings", settings, false,
			PackedStringArray(["X-Server-Key: " + _hosted_key]), true)
	_settings_sent = r.ok
	if r.ok:
		NetworkManager.log_info("Name und Zugang aus der Einstellungsdatei übernommen")
	elif r.status in [404, 405]:
		settings_refused.emit(Loc.msg("Der Konto-Dienst nimmt Einstellungen aus der Datei noch nicht an. Lass name, access, password und guests leer und stell sie im Spiel unter „Mein Server“ ein."))
	elif r.error == "bad_server_key":
		settings_refused.emit(Loc.msg("Der Konto-Dienst nimmt den Schlüssel nicht an. Wurde er im Spiel erneuert oder widerrufen? Dann trag den neuen ein."))
	elif r.status in [400, 403, 409, 422]:
		settings_refused.emit(Loc.msg("Der Konto-Dienst lehnt die Einstellungen ab: %s", [r.reason]))
	else:
		_log_service_away(r)
	return r.ok


func _log_service_away(r: Dictionary) -> void:
	NetworkManager.log_info("Konto-Dienst nicht erreichbar, bis dahin kommt niemand herein: %s" % Loc.german(r.reason))


## Eigener Server aus der Serverliste hört auf: sofort aus der Liste, nicht erst nach 100 s.
func _say_closed() -> void:
	_request(HTTPClient.METHOD_POST, "/v1/server/announce", {"port": maxi(_foreign_port, 1), "open": false}, false,
			PackedStringArray(["X-Server-Key: " + _hosted_key]))


## Nur Server: Ticket eines Spielers einlösen. Der Schlüssel sagt dem Dienst, welcher Server das ist.
## r.data: player_id (auch im Feld account_number, für 3.0-Dienste), display_name, official_server
func redeem_ticket(ticket: String) -> Dictionary:
	var extra := PackedStringArray()
	if _server_key != "":
		extra.append("X-Server-Key: " + _server_key)
	elif _hosted_key != "":
		if hosted.is_empty():
			return _fail(0, "server_not_ready", Loc.msg("Dieser Server ist beim Konto-Dienst nicht angemeldet."))
		extra.append("X-Server-Key: " + _hosted_key)
	elif server_id != "":
		extra.append("X-Server-Key: " + _foreign_key)
	var body := {"ticket": ticket}
	if CmdLine.has_flag("round"): # private Runde: nimmt nur Tickets, die für genau sie gelten
		body["round"] = CmdLine.get_value("round")
	return await _request(HTTPClient.METHOD_POST, "/v1/tickets/redeem", body, false, extra)


func is_official_server() -> bool:
	return _server_key != ""


# --- Serverliste und eigene Server (docs/serverliste.md) ----------------------------------------------
# Ältere Dienste kennen das nicht: r.ok ist dann false. data.available false = ausgeschaltet, dann zeigt das Menü nichts davon.

## Diese Ablehnungen beim Beitreten lassen sich mit Passwort oder Einladungscode beheben.
const DOOR_ERRORS: Array[String] = ["server_password_needed", "server_password_wrong", "invite_required"]


## r.data.servers: [{ server_id, title, access, version, language, players, max_players, reachable, mine }]
func fetch_servers() -> Dictionary:
	return await _request(HTTPClient.METHOD_GET, "/v1/servers")


## Eigene Server, dazu guests, online, hidden, has_key. r.data.max: so viele sind erlaubt.
func my_servers() -> Dictionary:
	return await _request(HTTPClient.METHOD_GET, "/v1/servers/mine")


## settings: { title, access, password, guests }. Der Schlüssel aus der Antwort liegt danach auf diesem Rechner.
func create_server(settings: Dictionary) -> Dictionary:
	var r := await _request(HTTPClient.METHOD_POST, "/v1/servers", settings)
	if r.ok and r.data.get("server") is Dictionary:
		_store_hosted_key(str(r.data["server"].get("server_id", "")), str(r.data.get("key", "")))
	return r


## Nur, was sich ändert.
func update_server(id: String, settings: Dictionary) -> Dictionary:
	return await _request(HTTPClient.METHOD_PUT, _server_path(id), settings)


func delete_server(id: String) -> Dictionary:
	var r := await _request(HTTPClient.METHOD_DELETE, _server_path(id))
	if r.ok:
		_store_hosted_key(id, "")
	return r


## Neuer Schlüssel, der alte gilt sofort nicht mehr.
func renew_server_key(id: String) -> Dictionary:
	var r := await _request(HTTPClient.METHOD_POST, _server_path(id, "/key"), {})
	if r.ok:
		_store_hosted_key(id, str(r.data.get("key", "")))
	return r


func revoke_server_key(id: String) -> Dictionary:
	var r := await _request(HTTPClient.METHOD_DELETE, _server_path(id, "/key"))
	if r.ok:
		_store_hosted_key(id, "")
	return r


## r.data.invites: [{ id, code, expires_at }]
func server_invites(id: String) -> Dictionary:
	return await _request(HTTPClient.METHOD_GET, _server_path(id, "/invites"))


func create_invite(id: String, hours: int) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, _server_path(id, "/invites"), {"hours": hours})


func revoke_invite(id: String, invite: int) -> Dictionary:
	return await _request(HTTPClient.METHOD_DELETE, _server_path(id, "/invites/%d" % invite))


## r.data.bans: [{ player_id, name, at }]
func server_bans(id: String) -> Dictionary:
	return await _request(HTTPClient.METHOD_GET, _server_path(id, "/bans"))


func unban(id: String, player: String) -> Dictionary:
	return await _request(HTTPClient.METHOD_DELETE, _server_path(id, "/bans/" + player.uri_encode()))


## reason: name, behaviour, cheating, other
func report_server(id: String, reason: String) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, _server_path(id, "/report"), {"reason": reason})


func _server_path(id: String, rest := "") -> String:
	return "/v1/servers/" + id.uri_encode() + rest


## Schlüssel eines eigenen Servers auf diesem Rechner, "" = liegt woanders.
func hosted_key(id: String) -> String:
	var keys: Variant = _read_hosted_keys().get(base_url)
	return str(keys.get(id, "")) if keys is Dictionary else ""


func _store_hosted_key(id: String, key: String) -> void:
	if id == "":
		return
	var all := _read_hosted_keys()
	var keys: Dictionary = all.get(base_url) if all.get(base_url) is Dictionary else {}
	if key != "":
		keys[id] = key
	else:
		keys.erase(id)
	all[base_url] = keys
	if not _persist:
		_test_keys = all
		return
	var file := FileAccess.open(HOSTED_KEYS, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(all, "\t"))


func _read_hosted_keys() -> Dictionary:
	if not _persist:
		return _test_keys
	if not FileAccess.file_exists(HOSTED_KEYS):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(HOSTED_KEYS))
	return parsed if parsed is Dictionary else {}


## Vor NetworkManager.host_game: mit diesem Schlüssel hosten, "" = wie bisher namenlos. Gilt bis zum Beenden des Servers.
func use_hosted_key(key: String) -> void:
	if not _hosted_from_file:
		_hosted_key = key if key.begins_with(HOSTED_PREFIX) else ""


## Nur Server: Läuft er mit einem dauerhaften Schlüssel der Serverliste?
func is_hosted_server() -> bool:
	return _hosted_key != ""


## Nur Server: Darf hier jemand ohne Konto mitspielen? Namenlose Server wie immer ja, die der Serverliste nur, wenn ihr
## Besitzer es erlaubt hat (und der Dienst das bestätigt).
func guests_allowed() -> bool:
	return _hosted_key == "" or (hosted.get("guests") is bool and hosted["guests"])


## Nur eigener Server der Serverliste: Spieler bei uns sperren.
func ban_on_server(player: String) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, "/v1/server/ban", {"player_id": player}, false,
			PackedStringArray(["X-Server-Key: " + _hosted_key]))


## Nur offizieller Server: Rundenergebnis, Partie-Ende (path "/v1/server/results") oder Ereignis
## ("/v1/server/events") melden. r.data.players: { Spieler-ID: { fresh, progress } }
func report(path: String, body: Dictionary) -> Dictionary:
	if _server_key == "":
		return _fail(0, "not_official", Loc.msg("Kein offizieller Server."))
	return await _request(HTTPClient.METHOD_POST, path, body, false, PackedStringArray(["X-Server-Key: " + _server_key]))


## Alle Rekorde und Bestenlisten (öffentlich, jeder Server). r.data: { records: {…}, boards: {…} }
func fetch_records() -> Dictionary:
	return await _request(HTTPClient.METHOD_GET, "/v1/records", null, false)


## Zentrale Gesamtrangliste, period: week, month, all. Angemeldet steht unter me der eigene Stand.
## r.data: { entries: [{ place, name, points, wins, rounds, me }], me: { place, points, wins, rounds }, total, ends_at, rules }
func fetch_overall(period: String) -> Dictionary:
	return await _request(HTTPClient.METHOD_GET, "/v1/overall?period=" + period.uri_encode())


## Nur Server: was das Konto gerade trägt (nachdem es im Menü umgezogen ist). r.data.equipped, r.data.unlocked
func fetch_worn(player: String) -> Dictionary:
	return await _request(HTTPClient.METHOD_GET, "/v1/server/worn/" + player.uri_encode(), null, false)


func _read_server_key() -> void:
	var path := CmdLine.get_value("server-key-file", ServerConfig.current().key_file)
	if path == "":
		return
	if not FileAccess.file_exists(path):
		push_warning("Konto-Dienst: Server-Schlüssel nicht gefunden: " + path)
		return
	_server_key = FileAccess.get_file_as_string(path).strip_edges()
	if _server_key.begins_with(HOSTED_PREFIX): # keiner von unseren, sondern einer aus der Serverliste
		_hosted_key = _server_key
		_hosted_from_file = true
		_server_key = ""


# --- Intern -------------------------------------------------------------------------------------

func _allowed_url(url: String) -> bool:
	return url.begins_with("https://") or url.begins_with("http://127.0.0.1") or url.begins_with("http://localhost")


func _request(method: int, path: String, body: Variant = null, with_auth := true,
		extra_headers := PackedStringArray(), in_thread := false) -> Dictionary:
	if not enabled():
		return _fail(0, "disabled", Loc.msg("Konten sind nicht eingeschaltet."))
	var http := HTTPRequest.new()
	http.timeout = TIMEOUT
	http.use_threads = in_thread # Herzschlag läuft mitten im Spiel: Verbindungsaufbau nicht im Hauptthread
	http.body_size_limit = MAX_BODY
	add_child(http)
	var headers := PackedStringArray(["Accept: application/json"])
	var payload := ""
	if body != null:
		headers.append("Content-Type: application/json")
		payload = JSON.stringify(body)
	if with_auth and token != "":
		headers.append("Authorization: Bearer " + token)
	headers.append_array(extra_headers)
	var err := http.request(base_url + path, headers, method, payload)
	if err != OK:
		http.queue_free()
		return _fail(0, "offline", Loc.msg("Anmeldedienst nicht erreichbar."))
	var res: Array = await http.request_completed
	http.queue_free()
	var result: int = res[0]
	var status: int = res[1]
	if result != HTTPRequest.RESULT_SUCCESS:
		return _fail(0, "offline", Loc.msg("Anmeldedienst nicht erreichbar. Internet da?"))
	var parsed: Variant = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	var data: Dictionary = parsed if parsed is Dictionary else {}
	if status >= 200 and status < 300:
		return {"ok": true, "status": status, "data": data, "error": "", "message": ""}
	if status == 401 and with_auth and token != "":
		_forget() # Sitzung abgelaufen oder beendet (z. B. Passwort woanders geändert)
	var code := String(data.get("error", "http_%d" % status))
	return _fail(status, code, AccountMessages.read(data, status))


## message: fertiger Satz in der eigenen Sprache, reason: derselbe als Servernachricht zum Weiterschicken
func _fail(status: int, code: String, reason: Dictionary) -> Dictionary:
	return {"ok": false, "status": status, "data": {}, "error": code, "message": Loc.render(reason), "reason": reason}


func _take_session(data: Dictionary) -> void:
	token = String(data.get("session_token", ""))
	expires_at = int(data.get("expires_at", 0))
	_take_account(data)
	_save()
	logged_in.emit()
	refresh() # Fortschritt im Hintergrund nachladen (progress_changed)


func _take_account(data: Dictionary) -> void:
	var old_key := account_key()
	if data.has("username"):
		username = String(data["username"]) if data["username"] != null else ""
	if data.get("player_id") != null:
		player_id = String(data["player_id"])
	if data.has("needs_username"):
		needs_username = bool(data["needs_username"])
	if data.get("recovery_set_at") != null:
		recovery_set_at = int(data["recovery_set_at"])
	if username != "":
		# Mit Benutzername braucht es die alte Nummer nicht mehr (sie ist nur noch Code, kein Login).
		account_number = ""
		account_number_display = ""
	else:
		account_number = String(data.get("account_number", account_number))
		account_number_display = String(data.get("account_number_display", account_number_display))
	display_name = String(data.get("display_name", display_name))
	must_change_pw = bool(data.get("must_change_pw", must_change_pw))
	has_password = bool(data.get("has_password", true)) # fehlt bei älteren Diensten
	_move_cosmetic_cache(old_key, account_key())
	account_changed.emit()


## Kosmetik-Cache vom Dateinamen mit der alten Nummer auf die Spieler-ID umziehen: die Nummer ist jetzt
## Wiederherstellungscode und soll nicht im Dateinamen stehen.
func _move_cosmetic_cache(old_key: String, new_key: String) -> void:
	if not _persist or old_key == new_key or old_key == "" or new_key == "":
		return
	var old_path := COSMETIC_CACHE % old_key.validate_filename()
	if not FileAccess.file_exists(old_path):
		return
	var new_path := COSMETIC_CACHE % new_key.validate_filename()
	if FileAccess.file_exists(new_path):
		DirAccess.remove_absolute(old_path)
	else:
		DirAccess.rename_absolute(old_path, new_path)


func _forget() -> void:
	var was_logged_in := token != ""
	token = ""
	expires_at = 0
	must_change_pw = false
	needs_username = false
	has_password = true
	last_recovery_code = ""
	progress = {}
	if not _persist:
		if was_logged_in:
			logged_out.emit()
		return
	var all := _read_file()
	all.erase(base_url)
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(all, "	"))
	if was_logged_in:
		logged_out.emit()


## Gespeichert wird pro Dienst-Adresse, damit Test- und echter Dienst sich nicht vermischen.
func _save() -> void:
	if not _persist:
		return
	var all := _read_file()
	var entry := {
		"token": token, "expires_at": expires_at, "username": username, "player_id": player_id,
		"display_name": display_name, "must_change_pw": must_change_pw, "needs_username": needs_username,
		"recovery_set_at": recovery_set_at, "has_password": has_password,
	}
	if username == "" and account_number != "": # Altkonto bis zur Wahl des Benutzernamens
		entry["account_number"] = account_number
		entry["account_number_display"] = account_number_display
	all[base_url] = entry
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(all, "\t"))


func _load() -> void:
	var entry: Variant = _read_file().get(base_url)
	if not entry is Dictionary:
		return
	token = String(entry.get("token", ""))
	expires_at = int(entry.get("expires_at", 0))
	username = String(entry.get("username", ""))
	player_id = String(entry.get("player_id", ""))
	account_number = String(entry.get("account_number", ""))
	account_number_display = String(entry.get("account_number_display", ""))
	display_name = String(entry.get("display_name", ""))
	must_change_pw = bool(entry.get("must_change_pw", false))
	recovery_set_at = int(entry.get("recovery_set_at", 0))
	has_password = bool(entry.get("has_password", true))
	# Altstand (3.0) hat das Feld nicht: ohne Benutzernamen gilt er als nötig.
	needs_username = bool(entry.get("needs_username", username == ""))
	if not is_logged_in():
		token = ""


func _read_file() -> Dictionary:
	if not FileAccess.file_exists(PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return parsed if parsed is Dictionary else {}
