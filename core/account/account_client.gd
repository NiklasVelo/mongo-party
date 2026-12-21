extends Node
## Konto beim zentralen Konto-Dienst (Autoload „Account“, docs/plan-konten.md).
## Hält Sitzungs-Token, Kontonummer und Anzeigenamen; spricht den Dienst per HTTPS an.
##
## Standard ist der echte Dienst (DEFAULT_URL); --accounts-url URL nimmt einen anderen (Testdienst
## tools/konten_dev.sh). Nur Testbots ohne Konto (--bot ohne --test-account) spielen als Gäste,
## für sie ist enabled() false (Namensfeld, kein Dienst).
##
## Alle Aufrufe sind asynchron und liefern ein Ergebnis-Dictionary:
##   { ok: bool, status: int, data: Dictionary, error: String, message: String (deutsch) }
##   var r := await Account.login(nummer, passwort)

const CmdLine := preload("res://core/cmdline.gd")

signal logged_in
signal logged_out
## Name, Kontonummer oder must_change_pw haben sich geändert.
signal account_changed
## Neuer Fortschritt vom Dienst (/v1/me), Aufbau wie CosmeticStats.normalize.
signal progress_changed(data: Dictionary)

const PATH := "user://konto.json"
## Der echte Konto-Dienst (docs/plan-konten.md, „Ort und Betrieb“).
const DEFAULT_URL := "https://konten.halluzinator.de"
const PRESENCE_INTERVAL := 30.0
const TIMEOUT := 12.0
const MAX_BODY := 256 * 1024

var base_url := ""
var token := ""
var account_number := ""
var account_number_display := ""
var display_name := ""
var must_change_pw := false
var expires_at := 0
## Zuletzt vom Dienst geladener Fortschritt ({} = noch keiner)
var progress: Dictionary = {}
## Dieses Spielfenster (für „eine Verbindung je Konto“). Neu bei jedem Start.
var instance := ""
## Testläufe (--test-account NAME): Konto nur im Speicher, nicht in user://konto.json.
var _persist := true
## Nur Server: Schlüssel eines offiziellen Servers (--server-key-file).
var _server_key := ""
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


## Läuft das Spiel mit Konten? false nur für Testbots ohne Konto (Gäste).
func enabled() -> bool:
	return base_url != ""


func is_logged_in() -> bool:
	return token != "" and (expires_at == 0 or expires_at > int(Time.get_unix_time_from_system()))


# --- Aufrufe ------------------------------------------------------------------------------------

func register(player_name: String, password: String) -> Dictionary:
	var r := await _request(HTTPClient.METHOD_POST, "/v1/register",
		{"display_name": player_name, "password": password, "device": OS.get_name()}, false)
	if r.ok:
		_take_session(r.data)
	return r


func login(number: String, password: String) -> Dictionary:
	var r := await _request(HTTPClient.METHOD_POST, "/v1/login",
		{"account_number": number, "password": password, "device": OS.get_name()}, false)
	if r.ok:
		_take_session(r.data)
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


func delete_account(password: String) -> Dictionary:
	var r := await _request(HTTPClient.METHOD_DELETE, "/v1/me", {"password": password})
	if r.ok:
		account_number = "" # nicht mehr im Anmeldefenster vorschlagen
		account_number_display = ""
		display_name = ""
		_forget()
	return r


# --- Beitreten (Etappe 4) -----------------------------------------------------------------------

## Einmal-Ticket für den Server unter addr ("host:port"). r.data.ticket
func join_ticket(addr: String) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, "/v1/join-ticket", {"server": addr, "instance": instance})


## Ab jetzt alle 30 s melden, dass dieses Fenster auf addr spielt ("" = nicht mehr).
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
		_request(HTTPClient.METHOD_POST, "/v1/presence", {"server": _presence_server, "instance": instance})


## Nur Server: Ticket eines Spielers einlösen. Offizielle Server schicken ihren Schlüssel mit.
## r.data: account_number, display_name, official_server
func redeem_ticket(ticket: String) -> Dictionary:
	var extra := PackedStringArray()
	if _server_key != "":
		extra.append("X-Server-Key: " + _server_key)
	return await _request(HTTPClient.METHOD_POST, "/v1/tickets/redeem", {"ticket": ticket}, false, extra)


func is_official_server() -> bool:
	return _server_key != ""


## Nur offizieller Server: Rundenergebnis, Partie-Ende (path "/v1/server/results") oder Ereignis
## ("/v1/server/events") melden. r.data.players: { Kontonummer: { fresh, progress } }
func report(path: String, body: Dictionary) -> Dictionary:
	if _server_key == "":
		return _fail(0, "not_official", "Kein offizieller Server.")
	return await _request(HTTPClient.METHOD_POST, path, body, false, PackedStringArray(["X-Server-Key: " + _server_key]))


## Alle Rekorde und Bestenlisten (öffentlich, jeder Server). r.data: { records: {…}, boards: {…} }
func fetch_records() -> Dictionary:
	return await _request(HTTPClient.METHOD_GET, "/v1/records", null, false)


## Nur Server: was das Konto gerade trägt (nachdem es im Menü umgezogen ist). r.data.equipped, r.data.unlocked
func fetch_worn(number: String) -> Dictionary:
	return await _request(HTTPClient.METHOD_GET, "/v1/server/worn/" + number.uri_encode(), null, false)


func _read_server_key() -> void:
	var path := CmdLine.get_value("server-key-file")
	if path == "":
		return
	if not FileAccess.file_exists(path):
		push_warning("Konto-Dienst: Server-Schlüssel nicht gefunden: " + path)
		return
	_server_key = FileAccess.get_file_as_string(path).strip_edges()


# --- Intern -------------------------------------------------------------------------------------

func _allowed_url(url: String) -> bool:
	return url.begins_with("https://") or url.begins_with("http://127.0.0.1") or url.begins_with("http://localhost")


func _request(method: int, path: String, body: Variant = null, with_auth := true,
		extra_headers := PackedStringArray()) -> Dictionary:
	if not enabled():
		return _fail(0, "disabled", "Konten sind nicht eingeschaltet.")
	var http := HTTPRequest.new()
	http.timeout = TIMEOUT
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
		return _fail(0, "offline", "Anmeldedienst nicht erreichbar.")
	var res: Array = await http.request_completed
	http.queue_free()
	var result: int = res[0]
	var status: int = res[1]
	if result != HTTPRequest.RESULT_SUCCESS:
		return _fail(0, "offline", "Anmeldedienst nicht erreichbar. Internet da?")
	var parsed: Variant = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	var data: Dictionary = parsed if parsed is Dictionary else {}
	if status >= 200 and status < 300:
		return {"ok": true, "status": status, "data": data, "error": "", "message": ""}
	if status == 401 and with_auth and token != "":
		_forget() # Sitzung abgelaufen oder beendet (z. B. Passwort woanders geändert)
	var code := String(data.get("error", "http_%d" % status))
	var message := String(data.get("message", "Fehler beim Anmeldedienst (%d)." % status))
	return _fail(status, code, message)


func _fail(status: int, code: String, message: String) -> Dictionary:
	return {"ok": false, "status": status, "data": {}, "error": code, "message": message}


func _take_session(data: Dictionary) -> void:
	token = String(data.get("session_token", ""))
	expires_at = int(data.get("expires_at", 0))
	_take_account(data)
	_save()
	logged_in.emit()
	refresh() # Fortschritt im Hintergrund nachladen (progress_changed)


func _take_account(data: Dictionary) -> void:
	account_number = String(data.get("account_number", account_number))
	account_number_display = String(data.get("account_number_display", account_number_display))
	display_name = String(data.get("display_name", display_name))
	must_change_pw = bool(data.get("must_change_pw", must_change_pw))
	account_changed.emit()


func _forget() -> void:
	var was_logged_in := token != ""
	token = ""
	expires_at = 0
	must_change_pw = false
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
	all[base_url] = {
		"token": token, "expires_at": expires_at, "account_number": account_number,
		"account_number_display": account_number_display, "display_name": display_name,
		"must_change_pw": must_change_pw,
	}
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(all, "\t"))


func _load() -> void:
	var entry: Variant = _read_file().get(base_url)
	if not entry is Dictionary:
		return
	token = String(entry.get("token", ""))
	expires_at = int(entry.get("expires_at", 0))
	account_number = String(entry.get("account_number", ""))
	account_number_display = String(entry.get("account_number_display", ""))
	display_name = String(entry.get("display_name", ""))
	must_change_pw = bool(entry.get("must_change_pw", false))
	if not is_logged_in():
		token = ""


func _read_file() -> Dictionary:
	if not FileAccess.file_exists(PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return parsed if parsed is Dictionary else {}
