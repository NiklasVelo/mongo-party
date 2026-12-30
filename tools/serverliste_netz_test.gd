extends Node
## Ein Rechner im Netztest der Serverliste (tools/serverliste_lauf.sh), nur mit echtem Konto-Dienst und echtem Server:
##   godot --headless --path . res://tools/serverliste_netz_test.tscn -- --rolle ROLLE --ordner ORDNER --accounts-url URL --test-account NAME
## Rollen: anlegen (Besitzer legt den Server an und schreibt Schlüssel und Einladung in ORDNER), besitzer, bert (Passwort, wird
## rausgeworfen), carl (Einladung, wird gesperrt), gast, rekorde (legt einen offenen Server an). Sie warten über kleine Dateien in ORDNER aufeinander.

const CmdLine := preload("res://core/cmdline.gd")
const PASSWORD := "kekse"
const LIMIT_MS := 45000

var _folder := ""
var _failed := 0
var _notes: Array[String] = []


func _ready() -> void:
	_folder = CmdLine.get_value("ordner")
	var role := CmdLine.get_value("rolle")
	NetworkManager.moderation_note.connect(func(text: String, _is_error: bool) -> void: _notes.append(text))
	if role != "gast":
		await _account(role)
	await call("_" + role)
	print("%s fertig, %d Fehler" % [role, _failed])
	_write(role + "_fertig")
	NetworkManager.leave()
	await _pause(0.3)
	get_tree().quit(1 if _failed else 0)


## Dasselbe Konto für „anlegen“ und „besitzer“
func _account(role: String) -> void:
	var user := "besitzer" if role in ["anlegen", "besitzer"] else role
	var r: Dictionary = await Account.login(user, "geheim-" + user) if role == "besitzer" \
			else await Account.register(user, user.capitalize(), "geheim-" + user)
	_check(r.ok, "%s ist angemeldet: %s" % [user, r.message])


func _anlegen() -> void:
	var r: Dictionary = await Account.create_server({ "title": "Annas Keller", "access": "password", "password": PASSWORD })
	_check(r.ok, "Server angelegt: %s" % r.message)
	var id := str(r.data["server"]["server_id"])
	var invite: Dictionary = await Account.create_invite(id, 1)
	_check(invite.ok, "Einladung erstellt")
	_write("schluessel", Account.hosted_key(id))
	_write("id", id)
	_write("einladung", str(invite.data.get("code", "")))


## Für tools/server_rekorde_lauf.sh: offener Server, sonst nichts
func _rekorde() -> void:
	var r: Dictionary = await Account.create_server({ "title": "Annas Keller", "access": "public" })
	_check(r.ok, "Server angelegt: %s" % r.message)
	_write("id", str(r.data["server"]["server_id"]))
	_write("schluessel", Account.hosted_key(_read("id")))


func _besitzer() -> void:
	var id := _read("id")
	await _until(func() -> bool:
		var r: Dictionary = await Account.fetch_servers()
		return r.ok and r.data["servers"].size() == 1 and r.data["servers"][0].get("reachable") == true, "steht als erreichbar in der Liste")
	_check(await _join(await Account.join_ticket_by_id(id)) == "", "der Besitzer kommt ohne Passwort hinein")
	await _until(func() -> bool: return NetworkManager.can_moderate, "darf Spieler rauswerfen")
	_write("besitzer_da")
	await _until(func() -> bool: return _peer("Bert") != 0, "Bert ist da")
	await _until(func() -> bool: return _exists("bert_versucht"), "Bert hat es selbst versucht")
	_check(NetworkManager.has_joined(), "Bert kann den Besitzer nicht rauswerfen")
	NetworkManager.request_remove_player(_peer("Bert"), false)
	await _until(func() -> bool: return _peer("Bert") == 0 and _notes.size() == 1, "Bert ist weg")
	await _until(func() -> bool: return _peer("Carl") != 0, "Carl ist da")
	NetworkManager.request_remove_player(_peer("Carl"), true)
	await _until(func() -> bool: return _peer("Carl") == 0 and _notes.size() == 2, "Carl ist weg")
	_check(" ".join(_notes) == "Bert ist rausgeworfen. Carl ist gesperrt.", "Rückmeldungen: %s" % [_notes])
	await _until(func() -> bool: return _exists("bert_fertig") and _exists("carl_fertig") and _exists("gast_fertig"), "alle sind fertig")
	var r: Dictionary = await Account.server_bans(id)
	_check(r.data["bans"].size() == 1 and r.data["bans"][0]["name"] == "Carl", "Carl steht in der Sperrliste")


func _bert() -> void:
	await _until(func() -> bool: return _exists("besitzer_da"), "der Besitzer ist da")
	var id := _read("id")
	_check((await Account.join_ticket_by_id(id)).error == "server_password_needed", "ohne Passwort kein Ticket")
	var addr := "127.0.0.1:" + CmdLine.get_value("port")
	_check((await Account.join_ticket(addr, "127.0.0.1")).error == "server_password_needed", "auch über die Adresse nicht")
	_check((await Account.join_ticket_by_id(id, { "password": "kuchen" })).error == "server_password_wrong", "falsches Passwort")
	_check(await _join(await Account.join_ticket_by_id(id, { "password": PASSWORD })) == "", "mit dem Passwort hinein")
	_check(not NetworkManager.can_moderate, "darf niemanden rauswerfen")
	NetworkManager.request_remove_player(_peer("Besitzer"), true)
	await _pause(1.0)
	_write("bert_versucht")
	_check((await _wait_for_end()).contains("vom Server geworfen"), "wurde rausgeworfen")
	var reason := await _join(await Account.join_ticket_by_id(id, { "password": PASSWORD }))
	_check(reason.contains("gerade rausgeworfen"), "darf nicht gleich wieder herein: „%s“" % reason)


func _carl() -> void:
	await _until(func() -> bool: return _exists("bert_fertig"), "Bert ist fertig")
	_check(await _join(await Account.join_ticket_by_invite(_read("einladung"))) == "", "mit Einladung hinein")
	_check((await _wait_for_end()).contains("gesperrt"), "wurde gesperrt")
	for r: Dictionary in [await Account.join_ticket_by_invite(_read("einladung")), await Account.join_ticket_by_id(_read("id"), { "password": PASSWORD })]:
		_check(r.error == "server_banned", "bekommt kein Ticket mehr: %s" % r.error)


## Verbindet einfach mit der Adresse, ohne Ticket
func _gast() -> void:
	await _until(func() -> bool: return _exists("besitzer_da"), "der Besitzer ist da")
	var reason := await _join({ "ok": true, "data": { "address": "127.0.0.1", "port": CmdLine.get_value("port").to_int(), "ticket": "" } })
	_check(reason.contains("nur mit Konto"), "Gast kommt nicht herein: „%s“" % reason)


# --- Hilfen -------------------------------------------------------------------------------------------

## "" = drin, sonst der Grund der Ablehnung
func _join(r: Dictionary) -> String:
	if not r.ok:
		return r.message
	var result := []
	var in_ := func() -> void: result.append("")
	var out := func(reason: String) -> void: result.append(reason)
	NetworkManager.joined.connect(in_)
	NetworkManager.disconnected.connect(out)
	NetworkManager.join_game(Account.display_name if Account.display_name != "" else "Gast", String(r.data["address"]), int(r.data["port"]), String(r.data["ticket"]))
	await _until(func() -> bool: return not result.is_empty(), "Antwort des Servers")
	NetworkManager.joined.disconnect(in_)
	NetworkManager.disconnected.disconnect(out)
	return result[0] if not result.is_empty() else "keine Antwort"


func _wait_for_end() -> String:
	var result := []
	NetworkManager.disconnected.connect(func(reason: String) -> void: result.append(reason), CONNECT_ONE_SHOT)
	await _until(func() -> bool: return not result.is_empty(), "Verbindung endet")
	return result[0] if not result.is_empty() else ""


func _peer(player_name: String) -> int:
	for id: int in NetworkManager.players:
		if NetworkManager.players[id]["name"] == player_name:
			return id
	return 0


func _write(file_name: String, text := "") -> void:
	FileAccess.open(_folder.path_join(file_name), FileAccess.WRITE).store_string(text)


func _read(file_name: String) -> String:
	return FileAccess.get_file_as_string(_folder.path_join(file_name))


func _exists(file_name: String) -> bool:
	return FileAccess.file_exists(_folder.path_join(file_name))


func _until(condition: Callable, what: String) -> void:
	var end := Time.get_ticks_msec() + LIMIT_MS
	while Time.get_ticks_msec() < end:
		if await condition.call():
			_check(true, what)
			return
		await _pause(0.25)
	_check(false, what)


func _pause(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _check(ok: bool, what: String) -> void:
	print("ok      " if ok else "FEHLER  ", what)
	if not ok:
		_failed += 1
