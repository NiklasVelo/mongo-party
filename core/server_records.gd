extends Node
## Eigene Rekordliste eines selbst betriebenen Servers der Serverliste (Knoten GameManager/ServerRecords, docs/serverliste.md).
##
## Sie liegt beim Betreiber in user://rekorde_server_<Server-ID>.json und geht nie an den Konto-Dienst. Gerechnet und gespeichert
## wird mit core/highscores.gd wie bei den zentralen Rekorden; angezeigt mit dem Namen des Servers (headline()). Löschen darf nur
## der Besitzer, das prüft der Server bei jeder Anfrage.
##
## Was ein fremder Server schickt, gilt beim Spieler als nicht vertrauenswürdig: Nur die clean_…-Funktionen lassen es durch.

const Highscores := preload("res://core/highscores.gd")
const Registry := preload("res://core/minigame_registry.gd")
const FILE := "user://rekorde_server_%s.json"
## So viele Einträge zeigt die Liste höchstens; mehr schickt der Server nicht und nimmt der Spieler nicht an.
const MAX_ROWS := 300
const MAX_VALUE := 1.0e9
const MAX_NAME := 40 # ein Spieler; Rekorde im Team teilen sich mehrere (Highscores.MAX_NAME_LENGTH)
const MAX_LABEL := 80

## Antwort auf request_list (und nach jedem Löschen): rows wie clean_row, more = es gibt noch mehr
signal list_received(rows: Array, more: bool)
signal note(text: String, is_error: bool)

## Nur Client: Der Server sagt, dass er seine eigenen Rekorde zeigt. Der Name dazu kommt vom Konto-Dienst (Account.joined_title).
var announced := false
var _store: Highscores = null
var _store_id := ""
var _asked := false


# --- Server: die Liste ------------------------------------------------------------------------------

## Nur Server: Führt er seine eigene Liste? Erst wenn der Dienst seine Server-ID genannt hat; vorher kommt auch niemand herein.
func active() -> bool:
	return NetworkManager.is_server() and Account.is_hosted_server() and _valid_id(Account.server_id)


func store() -> Highscores:
	if _store == null or _store_id != Account.server_id:
		_store_id = Account.server_id
		_store = Highscores.new(file_of(_store_id))
		NetworkManager.log_info("Eigene Rekordliste dieses Servers: " + ProjectSettings.globalize_path(_store.path))
	return _store


static func file_of(id: String) -> String:
	return FILE % id


## Der Server ist gelöscht: seine Liste auf diesem PC auch.
static func forget(id: String) -> void:
	if _valid_id(id) and FileAccess.file_exists(file_of(id)):
		DirAccess.remove_absolute(file_of(id))


static func _valid_id(id: String) -> bool:
	return id.length() in range(8, 65) and id.is_valid_hex_number()


# --- Anzeige ----------------------------------------------------------------------------------------

## Sind die gezeigten Rekorde die dieses Servers (und nicht die zentralen)?
func shown() -> bool:
	return active() if NetworkManager.is_server() else announced or Account.joined_title != ""


## „Rekorde auf „Annas Keller““ über allem, was aus der eigenen Liste kommt. "" = zentrale Rekorde.
func headline() -> String:
	if not shown():
		return ""
	var title := clean_text(Account.hosted.get("title") if NetworkManager.is_server() else Account.joined_title, MAX_NAME)
	return Loc.t("Rekorde auf „%s“") % title if title != "" else Loc.t("Rekorde dieses Servers")


# --- Ansehen und löschen ----------------------------------------------------------------------------

func request_list() -> void:
	_asked = true
	if NetworkManager.is_server():
		_send_list(NetworkManager.local_id())
	else:
		_rpc_request_list.rpc_id(1)


## ref: Kennung der Zeile (clean_row)
func request_delete(ref: String) -> void:
	if NetworkManager.is_server():
		_server_delete(NetworkManager.local_id(), ref)
	else:
		_rpc_request_delete.rpc_id(1, ref)


func request_clear() -> void:
	if NetworkManager.is_server():
		_server_clear(NetworkManager.local_id())
	else:
		_rpc_request_clear.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_list() -> void:
	var id := multiplayer.get_remote_sender_id()
	if active() and NetworkManager.players.has(id) and NetworkManager.allow_request(id, "records", 300):
		_send_list(id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_delete(ref: String) -> void:
	_server_delete(multiplayer.get_remote_sender_id(), ref)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_clear() -> void:
	_server_clear(multiplayer.get_remote_sender_id())


func _server_delete(sender: int, ref: String) -> void:
	if not active() or not NetworkManager.server_may_moderate(sender):
		return
	for row: Dictionary in _all_rows():
		if row["ref"] == ref:
			store().remove(row["key"], row["name"] if row["board"] else "")
			NetworkManager.log_info("Rekord gelöscht: %s, %s" % [row["key"], row["name"]])
			_answer(sender, Loc.msg("Eintrag gelöscht."), false)
			return
	_answer(sender, Loc.msg("Diesen Eintrag gibt es nicht mehr."), true)


func _server_clear(sender: int) -> void:
	if not active() or not NetworkManager.server_may_moderate(sender):
		return
	store().clear()
	NetworkManager.log_info("Alle Rekorde dieses Servers gelöscht")
	_answer(sender, Loc.msg("Alle Rekorde dieses Servers sind gelöscht."), false)


func _answer(id: int, message: Dictionary, failed: bool) -> void:
	_send_list(id)
	if id == NetworkManager.local_id():
		note.emit(Loc.render(message), failed)
	elif NetworkManager.is_peer_connected(id):
		_rpc_note.rpc_id(id, message, failed)


func _send_list(id: int) -> void:
	var rows := _all_rows() if active() else []
	var more := rows.size() > MAX_ROWS
	rows = rows.slice(0, MAX_ROWS)
	if id == NetworkManager.local_id():
		_take_list(rows, more)
	elif NetworkManager.is_peer_connected(id):
		_rpc_list.rpc_id(id, rows, more)


## Rekorde und Plätze der Bestenlisten, nach Minispiel: { ref, board, key, label, place, value, name, date }
func _all_rows() -> Array:
	var rows := []
	for entry: Dictionary in store().all_entries():
		entry["ref"] = str([entry["board"], entry["key"], entry["name"], entry["value"], entry["date"]]).sha256_text().left(16)
		rows.append(entry)
	return rows


@rpc("authority", "call_remote", "reliable")
func _rpc_list(rows: Array, more: bool) -> void:
	if _asked: # ungefragt nimmt niemand etwas an
		_take_list(rows, more)


@rpc("authority", "call_remote", "reliable")
func _rpc_note(message: Variant, failed: bool) -> void:
	if _asked:
		note.emit(clean_text(Loc.render(message), 200), failed)


func _take_list(raw: Array, more: bool) -> void:
	var rows := []
	for item: Variant in raw.slice(0, MAX_ROWS):
		var row := clean_row(item)
		if not row.is_empty():
			rows.append(row)
	list_received.emit(rows, more or raw.size() > MAX_ROWS)


## Verbindung beendet: Der Name gilt nicht für den nächsten Server.
func reset() -> void:
	announced = false
	Account.joined_title = ""
	_asked = false


# --- Säubern ----------------------------------------------------------------------------------------

## Nur sichtbare Zeichen in einer Zeile, keine eckigen Klammern (BBCode), keine Türme aus Akzenten. Wie hosting.py (_clean).
static func clean_text(raw: Variant, limit: int) -> String:
	if not (raw is String or raw is StringName):
		return ""
	var out := ""
	var marks := 0
	for ch in String(raw).left(limit * 4):
		var code := ch.unicode_at(0)
		if code <= 32 or code in range(0x7F, 0xA1) or code in [0x2028, 0x2029]:
			ch = " "
		elif _invisible(code):
			continue
		marks = marks + 1 if _is_mark(code) else 0
		if marks <= 2:
			out += ch
	return " ".join(out.replace("[", "(").replace("]", ")").split(" ", false)).left(limit).strip_edges()


static func _invisible(code: int) -> bool:
	return code in [0xAD, 0x61C, 0x180E, 0xFEFF] or _between(code, 0x200B, 0x200F) or _between(code, 0x202A, 0x202E) \
			or _between(code, 0x2060, 0x206F) or _between(code, 0xD800, 0xF8FF) or _between(code, 0xFFF0, 0xFFFB) or code >= 0xE0000


static func _is_mark(code: int) -> bool:
	return _between(code, 0x300, 0x36F) or _between(code, 0x483, 0x489) or _between(code, 0x1AB0, 0x1AFF) \
			or _between(code, 0x1DC0, 0x1DFF) or _between(code, 0x20D0, 0x20FF) or _between(code, 0xFE20, 0xFE2F)


static func _between(code: int, first: int, last: int) -> bool:
	return code >= first and code <= last


## { value, name, date } oder {}
static func clean_entry(raw: Variant, name_limit := MAX_NAME) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var value: Variant = raw.get("value")
	if not (value is float or value is int) or not Highscores.is_valid(float(value)) or float(value) > MAX_VALUE:
		return {}
	var player := clean_text(raw.get("name"), name_limit)
	return { "value": float(value), "name": player if player != "" else "?", "date": _clean_date(raw.get("date")) }


static func _clean_date(raw: Variant) -> String:
	if not raw is String or raw.length() != 10:
		return ""
	var parts: PackedStringArray = raw.split("-")
	for i in parts.size():
		if parts[i].length() != (4 if i == 0 else 2) or not Array(parts[i].split("")).all(func(c: String) -> bool: return c in "0123456789"):
			return ""
	return raw if parts.size() == 3 else ""


## Rekord im Rundenzustand (GameManager.record)
static func clean_record(raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.is_empty():
		return {}
	var result := clean_entry(raw, Highscores.MAX_NAME_LENGTH)
	if not result.is_empty() and raw.get("broken") is bool and raw["broken"]:
		result["broken"] = true
		result["old"] = clean_entry(raw.get("old"), Highscores.MAX_NAME_LENGTH)
	result["variant"] = clean_label(raw.get("variant"))
	return result


## Bestenliste im Rundenzustand (GameManager.board)
static func clean_board(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not raw.get("entries") is Array:
		return {}
	var entries := []
	for item: Variant in raw["entries"].slice(0, Highscores.BOARD_SIZE):
		var entry := clean_entry(item)
		if entry.is_empty():
			continue
		if item.get("new") is bool and item["new"]:
			entry["new"] = true
		entries.append(entry)
	return { "title": clean_label(raw.get("title")), "entries": entries }


## Servernachricht (Loc.msg): bleibt eine, solange sie harmlos ist (dann folgt sie der eigenen Sprache), sonst gesäuberter Text.
static func clean_label(raw: Variant) -> Variant:
	if not raw is Dictionary or raw.is_empty():
		return clean_text(raw, MAX_LABEL) if raw is String else {}
	var text := Loc.render(raw)
	var clean := clean_text(text, MAX_LABEL)
	return raw if clean == text else clean


## Zeile der ganzen Liste, wie der Server sie schickt, oder {}: { ref, board, info, variant, place, value, name, date }
static func clean_row(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not raw.get("key") is String or not raw.get("ref") is String:
		return {}
	var info := Registry.get_info(raw["key"].left(200).get_slice("/", 0))
	var row := clean_entry(raw, Highscores.MAX_NAME_LENGTH)
	if info == null or row.is_empty():
		return {}
	var label: Variant = clean_label(raw.get("label"))
	row["variant"] = label if not label.is_empty() else clean_text(raw["key"].substr(raw["key"].find("/") + 1) if raw["key"].contains("/") else "", MAX_LABEL)
	row["info"] = info
	row["board"] = raw.get("board") is bool and raw["board"]
	row["place"] = clampi(raw["place"], 1, Highscores.BOARD_SIZE) if raw.get("place") is int else 1
	row["ref"] = raw["ref"].left(16)
	return row
