extends Node
## Beitritt über die Server-ID im Spiel (docs/plan-konten.md, „Server-ID“), ohne Fenster und ohne echten Dienst:
##   godot --headless --path . res://tools/server_id_test.tscn -- --accounts-url http://127.0.0.1:1
## Fremder Server meldet sich und löst mit seinem Schlüssel ein; ältere Dienste ohne Server-ID; der Client bekommt Tickets
## nur für den Server, zu dem er verbindet; ob ein Server offiziell ist, sagt der Dienst; über die Spielverbindung geht nur das
## Ticket. Was der Dienst entscheidet, prüft account_service/tests/test_server_id.py, das echte Netz tools/server_id_lauf.sh.
## Testlauf-Argumente: --accounts-url http://127.0.0.1:1

const MainMenu := preload("res://ui/main_menu.tscn")
const Lobby := preload("res://lobby/lobby_screen.tscn")
const FakeService := preload("res://tools/private_runde_test.gd").FakeService
const SESSION := "sitzung-geheim"
const HOST_ID := "00112233aabbccdd"

var _failed := 0
var _checks := 0
var _service := FakeService.new()


func _ready() -> void:
	GameManager.set_process(false)
	add_child(_service)
	Account.base_url = _service.start()
	Account._persist = false
	_log_in()
	await _test_announce()
	await _test_official_server_stays_quiet()
	await _test_join()
	await _test_join_by_id()
	await _test_unknown_server()
	await _test_fake_official()
	print("Server-ID: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed else 0)


func _test_announce() -> void:
	const PATH := "POST /v1/server/announce"
	_service.answers[PATH] = [200, {"server_id": HOST_ID, "official": false, "interval": 30}]
	_service.answers["POST /v1/tickets/redeem"] = [200, {}]
	Account.set_serving(7801)
	await _until(func() -> bool: return Account.server_id == HOST_ID)
	var key := _header(_service.requests[0], "X-Server-Key")
	_check(key.length() == 64 and _service.bodies[0].get("port") == 7801.0, "meldet Schlüssel und Port")
	_check(_service.bodies[0].get("local") is Array and not _service.requests[0].contains(SESSION), "meldet Adressen im Heimnetz, keine Sitzung")
	_check(not Account.is_official_server(), "wird dadurch nicht offiziell")
	await Account.redeem_ticket("t")
	_check(_header(_service.requests[-1], "X-Server-Key") == key, "löst mit demselben Schlüssel ein")
	# Dienst kurz weg: Kennung bleibt. Älterer Dienst: einlösen wie früher ohne Schlüssel
	_service.answers[PATH] = [503, {}]
	await Account._announce()
	_check(Account.server_id == HOST_ID, "Kennung bleibt, wenn der Dienst kurz nicht antwortet")
	_service.answers[PATH] = [404, {"detail": "Not Found"}]
	await Account._announce()
	await Account.redeem_ticket("t")
	_check(Account.server_id == "" and _header(_service.requests[-1], "X-Server-Key") == "", "älterer Dienst: ohne Schlüssel")
	# Beendet, während die Antwort noch unterwegs ist
	_service.answers[PATH] = [200, {"server_id": HOST_ID}]
	Account.set_serving(7801)
	Account.set_serving(0)
	await get_tree().create_timer(0.3).timeout
	_check(Account.server_id == "" and Account._announce_timer.is_stopped(), "beendeter Server meldet sich nicht mehr")


func _test_official_server_stays_quiet() -> void:
	_service.asked.clear()
	Account._server_key = "schluessel"
	Account.set_serving(7777)
	await Account.redeem_ticket("t")
	_check(_service.asked.size() == 1 and _service.asked[0] == "POST /v1/tickets/redeem", "eigener Server meldet sich nicht an")
	_check(_header(_service.requests[-1], "X-Server-Key") == "schluessel", "und löst mit seinem Schlüssel ein")
	Account._server_key = ""


func _test_join() -> void:
	_service.answers["POST /v1/join-ticket"] = [200, {"ticket": "t1", "official": false, "server_id": HOST_ID, "address": "127.0.0.1", "port": 9}]
	var menu := await _join("localhost", 9)
	_check(_service.bodies[-1].get("server") == "localhost:9" and _service.bodies[-1].get("ip") in ["127.0.0.1", "0:0:0:0:0:0:0:1", "::1"],
			"nennt dem Dienst die Adresse, zu der es wirklich geht: %s" % _service.bodies[-1])
	_check(NetworkManager._account_ticket == "t1" and not NetworkManager.joined_as_guest and not Account.joined_official, "tritt mit Ticket bei")
	# Was über die unverschlüsselte Spielverbindung geht: genau ein Ticket
	var sent := NetworkManager.get_method_list().filter(func(m: Dictionary) -> bool: return m["name"] == "_rpc_register_account")
	_check(sent.size() == 1 and sent[0]["args"].size() == 1 and NetworkManager._account_ticket != SESSION, "schickt dem Server nur das Ticket")
	await _leave(menu)


func _test_join_by_id() -> void:
	_service.answers["POST /v1/join-ticket"] = [200, {"ticket": "t2", "official": true, "server_id": HOST_ID, "address": "127.0.0.1", "port": 9}]
	var menu := await _menu()
	menu._join_server(HOST_ID)
	await _until(func() -> bool: return NetworkManager.mode == NetworkManager.Mode.CLIENT)
	_check(_service.bodies[-1].get("server_id") == HOST_ID and not _service.bodies[-1].has("server"), "fragt nach der Kennung")
	_check(NetworkManager.server_port == 9 and NetworkManager._account_ticket == "t2" and Account.joined_official, "Adresse kommt vom Dienst")
	await _leave(menu)
	_service.answers["POST /v1/join-ticket"] = _unknown()
	menu = await _menu()
	await menu._join_server(HOST_ID)
	_check(NetworkManager.mode == NetworkManager.Mode.OFFLINE and menu._status_label.text == AccountMessages.TEXTS["unknown_server"],
			"Server nicht mehr da: Meldung statt Beitritt")
	menu.queue_free()


func _test_unknown_server() -> void:
	_service.answers["POST /v1/join-ticket"] = _unknown()
	var menu := await _join("127.0.0.1", 9)
	_check(NetworkManager._account_ticket == "" and NetworkManager.joined_as_guest and not Account.joined_official, "unbekannter Server: ohne Konto")
	PlayerProfiles._rpc_server_info(true)
	var lobby: Control = Lobby.instantiate()
	add_child(lobby)
	await get_tree().process_frame
	_check(lobby._unofficial_label.visible and lobby._unofficial_label.text.contains("ohne Konto"), "Lobby sagt es")
	lobby.queue_free()
	await _leave(menu)
	# Andere Fehler bleiben Fehler, sonst käme man bei jeder Störung ohne Konto hinein
	_service.answers["POST /v1/join-ticket"] = [409, {"error": "already_playing", "message": "x", "message_code": "already_playing", "message_args": []}]
	menu = await _menu()
	menu._ip_edit.text = "127.0.0.1"
	await menu._on_join_pressed()
	_check(NetworkManager.mode == NetworkManager.Mode.OFFLINE, "andere Ablehnung: kein Beitritt")
	menu.queue_free()


## Ein fremder Server behauptet, offiziell zu sein, und schickt erfundenen Fortschritt.
func _test_fake_official() -> void:
	var before: int = CosmeticProgress._data["pass"]["coins"]
	for ours: bool in [false, true]:
		Account.joined_official = ours
		PlayerProfiles._rpc_server_info(true)
		_check(PlayerProfiles.server_official == ours, "offiziell laut Server, laut Dienst: %s" % ours)
		PlayerProfiles._rpc_state({"pass": {"coins": before + 777}}, [], false)
		_check((CosmeticProgress._data["pass"]["coins"] == before + 777) == ours, "Stand vom Server zählt nur bei unserem (%s)" % ours)
	Account.joined_official = true


# --- Hilfen -------------------------------------------------------------------------------------------

func _log_in() -> void:
	Account.token = SESSION
	Account.display_name = "S1"
	Account.has_password = true


func _menu() -> Control:
	_log_in()
	var menu: Control = MainMenu.instantiate()
	add_child(menu)
	await get_tree().process_frame
	return menu


func _join(address: String, port: int) -> Control:
	var menu := await _menu()
	menu._ip_edit.text = address
	menu._port_spin.min_value = 0
	menu._port_spin.value = port
	menu._on_join_pressed()
	await _until(func() -> bool: return NetworkManager.mode == NetworkManager.Mode.CLIENT)
	return menu


func _leave(menu: Control) -> void:
	NetworkManager.leave()
	menu.queue_free()
	await get_tree().process_frame


func _unknown() -> Array:
	return [404, {"error": "unknown_server", "message": "x", "message_code": "unknown_server", "message_args": []}]


func _header(request: String, header: String) -> String:
	for line in request.get_slice("\r\n\r\n", 0).split("\r\n"):
		if line.to_lower().begins_with(header.to_lower() + ":"):
			return line.get_slice(":", 1).strip_edges()
	return ""


func _until(condition: Callable) -> void:
	var end := Time.get_ticks_msec() + 15000
	while not condition.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	_check(condition.call(), "15 s vergeblich gewartet")


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		print("FEHLER  ", what)
