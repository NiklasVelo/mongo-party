extends Node
## Serverpaket zum Selbst-Hosten (docs/server-hosten.md), ohne echtes Netz:
##   godot --headless --path . res://tools/server_paket_test.tscn -- --accounts-url http://127.0.0.1:1
## Einstellungsdatei (gute, falsche, Windows-Zeilenenden, nichts Geheimes in Meldungen), Vorlage im Paket, Weitergabe an einen
## nachgestellten Konto-Dienst, Platzgrenze; Portfreigabe mit nachgestellten Routern: nur der eigene Port, eigener Thread,
## Rückgabe, Erneuern, Neustart, alle Fehlschläge; Anzeige für den Host.
## Das fertige Paket prüft tools/server_paket_lauf.sh.
## Testlauf-Argumente: --accounts-url http://127.0.0.1:1

const PortForward := preload("res://core/port_forward.gd")
const Lobby := preload("res://lobby/lobby_screen.tscn")
const UpnpSwitch := preload("res://ui/upnp_switch.gd")
const FakeService := preload("res://tools/private_runde_test.gd").FakeService
const KEY := "mongo-server-nur-zum-testen-0123456789"
const SETTINGS := "PUT /v1/server/settings"
const ANNOUNCE := "POST /v1/server/announce"

var _failed := 0
var _checks := 0
var _dir := ""
var _service := FakeService.new()


## Nachgestellter Router. code: Antwort auf eine Freigabe mit Frist, permanent_code: auf eine ohne.
class FakeRouter extends RefCounted:
	var found := true
	var code := 0
	var permanent_code := 0
	var outside := "93.184.216.34"
	var valid := true
	var igd_status := 0
	var igd_control_url := "http://192.168.178.1:49000/ctl"
	var slow_msec := 0
	var open := {} # Port -> Frist
	var log: Array[String] = []
	var threads := {}

	func discover(_timeout: int, _ttl: int, _filter: String) -> int:
		threads[OS.get_thread_caller_id()] = true
		OS.delay_msec(slow_msec)
		return UPNP.UPNP_RESULT_SUCCESS if found else UPNP.UPNP_RESULT_NO_DEVICES

	func get_gateway() -> Object:
		return self if found and valid else null

	func get_device_count() -> int:
		return 1 if found else 0

	func get_device(_index: int) -> Object:
		return self

	func is_valid_gateway() -> bool:
		return valid

	func add_port_mapping(port: int, inside: int, _name: String, protocol: String, duration: int) -> int:
		log.append("auf %d %d %s %d" % [port, inside, protocol, duration])
		var answer := code if duration > 0 else permanent_code
		if answer == 0:
			open[port] = duration
		return answer

	func delete_port_mapping(port: int, protocol: String) -> int:
		log.append("zu %d %s" % [port, protocol])
		open.erase(port)
		return 0

	func query_external_address() -> String:
		return outside


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	GameManager.set_process(false)
	Languages.apply("de")
	_dir = OS.get_user_data_dir().path_join("server_paket_test")
	DirAccess.make_dir_recursive_absolute(_dir)
	Settings.path = _dir.path_join("settings.cfg")
	add_child(_service)
	Account.base_url = _service.start()
	Account._persist = false
	_test_good_files()
	_test_bad_files()
	_test_template()
	await _test_service()
	await _test_limit()
	_test_same_calls()
	await _test_forward()
	await _test_forward_problems()
	await _test_host()
	for file in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(file))
	print("Serverpaket: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed else 0)


# --- Einstellungsdatei -------------------------------------------------------------------------------

func _write(file: String, bytes: PackedByteArray) -> String:
	var f := FileAccess.open(_dir.path_join(file), FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	return _dir.path_join(file)


func _config(text: String) -> ServerConfig:
	var config := ServerConfig.new()
	config.read(_write("einstellungen.cfg", text.to_utf8_buffer()))
	return config


func _errors(config: ServerConfig) -> String:
	return "\n".join(config.errors.map(Loc.german))


func _test_good_files() -> void:
	_write("schluessel.txt", (KEY + "\r\n").to_utf8_buffer())
	var config := _config("")
	_check(config.errors.is_empty() and config.port == 7777 and config.max_players == 12 and not config.upnp and config.key == "",
			"leere Datei: Standardwerte, Portfreigabe aus")
	config = _config("# Kommentar\r\nName = Annas Keller\r\naccess = password\r\npassword = \"ke=kse #1 \"\r\n\r\nport=9000\r\nmax_players = 6\r\n"
			+ "key_file = schluessel.txt\r\nupnp = an\r\nlanguage = EN\r\n")
	_check(config.errors.is_empty(), "gute Datei mit Windows-Zeilenenden: " + _errors(config))
	_check(config.service_settings() == { "title": "Annas Keller", "access": "password", "password": "ke=kse #1 " }, "Name, Zugang, Passwort")
	_check(config.port == 9000 and config.max_players == 6 and config.upnp and config.language == "en" and config.key == KEY, "die übrigen Werte")
	var shown := "\n".join(config.summary().map(Loc.german))
	_check(shown.contains("9000") and not shown.contains("ke=kse") and not shown.contains(KEY), "Zusammenfassung ohne Geheimnisse")
	config = ServerConfig.new()
	config.read(_write("bom.cfg", PackedByteArray([0xEF, 0xBB, 0xBF]) + "port = 8000".to_utf8_buffer()))
	_check(config.errors.is_empty() and config.port == 8000, "Datei aus dem Windows-Editor (BOM)")
	config = _config("key_file = schluessel.txt")
	_check(config.errors.is_empty() and config.service_settings().is_empty(), "nur Schlüssel: alles bleibt, wie im Spiel eingestellt")


func _test_bad_files() -> void:
	var key := "key_file = schluessel.txt\n"
	for case: Array in [["port 9000", "Zeile 1"], ["\nport = abc", "Zeile 2: port"], ["port = 80", "1024"], ["port = 70000", "65535"],
			["port = 7777.5", "port"], ["max_players = 1", "2 bis 12"], ["max_players = 13", "2 bis 12"], ["max_players = 99999999999999999999", "2 bis 12"],
			["ports = 1", "Möglich sind"], ["port = 8000\nport = 9000", "Zeile 2: port steht schon"], ["upnp = vielleicht", "upnp"],
			["language = xx", "Sprache"], ["name = Anna", "Schlüssel"], ["access = invite", "Schlüssel"], ["guests = off", "Schlüssel"],
			["key_file = gibtsnicht.txt", "gibtsnicht.txt"], ["key_file = einstellungen.cfg", "mongo-server-"], [key + "name = ab", "3 bis 32"],
			[key + "access = freunde", "public"], [key + "access = password\npassword = abc", "4 bis 64"], [key + "password = geheim99", "access = password"],
			[key + "access = password\nguests = on", "guests"]]:
		var config := _config(case[0])
		_check(config.errors.size() >= 1 and _errors(config).contains(case[1]), "„%s“: %s" % [case[0].c_escape(), _errors(config)])
	# Nirgends steht, was in der Zeile stand: Es könnte das Passwort sein.
	var config := _config("geheim99\ngeheim99 = 1\npassword = geheim99\nport = geheim99\naccess = geheim99\nguests = geheim99\nlanguage = geheim99\nkey_file = schluessel.txt")
	_check(config.errors.size() == 7 and not _errors(config).contains("geheim99"), "Meldungen verraten nichts: " + _errors(config))
	_write("falsch.txt", "geheim99".to_utf8_buffer())
	_check(not _errors(_config("key_file = falsch.txt")).contains("geheim99"), "auch nicht aus der Schlüsseldatei")
	config = _config("key_file = " + KEY)
	_check(config.errors.size() == 1 and not _errors(config).contains("nur-zum-testen") and config.key_file == "", "Schlüssel statt Datei eingetragen: " + _errors(config))
	config = _config("#" + "x".repeat(70000) + "\nkey_file = schluessel.txt\naccess = password\npassword = geheim99")
	_check(_errors(config).contains("zu groß"), "zu große Datei wird nicht still abgeschnitten: " + _errors(config))
	config = ServerConfig.new()
	config.read(_write("ansi.cfg", "port = 8000\nname = K".to_utf8_buffer() + PackedByteArray([0xE4]) + "the".to_utf8_buffer()))
	_check(_errors(config).contains("UTF-8"), "ANSI-Datei mit Umlaut: " + _errors(config))
	config = ServerConfig.new()
	config.read(_dir.path_join("fehlt.cfg"))
	_check(_errors(config).contains("fehlt.cfg"), "Datei fehlt")
	config = ServerConfig.new()
	config.read(_write("utf16.cfg", PackedByteArray([0xFF, 0xFE]) + "port = 8000".to_utf16_buffer()))
	_check(_errors(config).contains("UTF-8"), "UTF-16 aus dem Windows-Editor")


## Die Vorlage im Paket muss so, wie sie ist, laufen und jede Einstellung nennen.
func _test_template() -> void:
	var text := FileAccess.get_file_as_string("res://server_paket/server-settings.template.cfg")
	var config := _config(text)
	_check(text != "" and config.errors.is_empty() and config.port == 7777 and not config.upnp and config.key == "", "Vorlage: " + _errors(config))
	for setting in ServerConfig.KEYS:
		_check(text.contains("\n" + setting + " ="), "Vorlage nennt " + setting)


# --- Konto-Dienst ------------------------------------------------------------------------------------

func _test_service() -> void:
	var refused: Array[String] = []
	Account.settings_refused.connect(func(reason: Dictionary) -> void: refused.append(Loc.german(reason)))
	ServerConfig._current = _config("name = Annas Keller\naccess = password\npassword = kekse99\nmax_players = 6\nkey_file = schluessel.txt")
	Account._hosted_key = KEY
	Account._hosted_from_file = true
	NetworkManager.player_limit = 6
	var hosted := [200, { "server_id": "00112233aabbccdd", "hosted": true }]
	_service.answers = { SETTINGS: [200, { "ok": true }], ANNOUNCE: hosted }
	Account.set_serving(7801)
	await _until(func() -> bool: return not Account.hosted.is_empty())
	_check(_service.asked == [SETTINGS, ANNOUNCE], "erst die Einstellungen, dann die Meldung: %s" % [_service.asked])
	_check(_service.bodies[0] == { "title": "Annas Keller", "access": "password", "password": "kekse99" } and _service.requests[0].contains(KEY), "mit Passwort an den Dienst")
	_check(int(_service.bodies[1].get("max_players", 0)) == 6 and not str(_service.bodies[1]).contains("kekse99"), "Meldung mit Plätzen, ohne Passwort")
	await Account._announce()
	_check(_service.asked.count(SETTINGS) == 1, "Einstellungen nur einmal je Start")
	Account.set_serving(0)
	# Ohne Bestätigung läuft nichts unter altem, vielleicht offenem Zugang
	for case: Array in [[[404, {}], "noch nicht"], [[403, { "error": "bad_server_key" }], "Schlüssel nicht an"], [[422, { "error": "bad_title" }], "lehnt"], [[503, {}], ""]]:
		refused.clear()
		_service.answers[SETTINGS] = case[0]
		await _wait(0.2) # die Abmeldung vom letzten Mal kommt noch an
		_service.asked.clear()
		_service.bodies.clear()
		Account.set_serving(7801)
		await _until(func() -> bool: return _service.asked.has(SETTINGS))
		await _wait(0.3)
		_check(Account.hosted.is_empty() and not _service.asked.has(ANNOUNCE) and not Account.guests_allowed(), "Dienst sagt %d: niemand kommt herein" % case[0][0])
		_check(refused.is_empty() if case[1] == "" else refused.size() == 1 and refused[0].contains(case[1]), "Meldung dazu: %s" % [refused])
		_check(not str(refused).contains("kekse99") and not str(refused).contains(KEY), "ohne Geheimnisse")
		if case[1] == "":
			_service.answers[SETTINGS] = [200, { "ok": true }]
			await Account._announce()
			_check(not Account.hosted.is_empty(), "nach dem Ausfall klappt der nächste Versuch")
		Account.set_serving(0)
	ServerConfig._current = ServerConfig.new()
	Account._hosted_key = ""
	Account._hosted_from_file = false


func _test_limit() -> void:
	var port := _free_port()
	_check(NetworkManager.start_dedicated_server(port, 2) == OK, "Server mit zwei Plätzen startet")
	for id in [10, 11, 12]:
		NetworkManager._server_register(id, "S%d" % id, "")
	_check(NetworkManager.players.keys() == [10, 11] and NetworkManager._kicked.has(12), "der Dritte wird abgewiesen: %s" % [NetworkManager.players.keys()])
	_check(NetworkManager.port_forward.state == PortForward.State.OFF, "ohne Einstellung keine Portfreigabe")
	NetworkManager.leave()
	NetworkManager.host_game("Host", port)
	_check(NetworkManager.player_limit == NetworkManager.MAX_PLAYERS, "Hosten im Spiel: wieder zwölf")
	NetworkManager.leave()


# --- Portfreigabe ------------------------------------------------------------------------------------

## Der nachgestellte Router hat dieselben Aufrufe wie der echte (gefragt wird das Netz hier nie).
func _test_same_calls() -> void:
	var real := {}
	for method in ClassDB.class_get_method_list("UPNP"):
		real[method["name"]] = (method["args"] as Array).size()
	for method in FakeRouter.new().get_script().get_script_method_list():
		if method["name"] != "is_valid_gateway":
			_check(real.get(method["name"], -1) == (method["args"] as Array).size(), "UPNP.%s" % method["name"])
	_check(ClassDB.class_has_method("UPNPDevice", "is_valid_gateway"), "UPNPDevice.is_valid_gateway")


func _forward(router: FakeRouter) -> PortForward:
	var forward := PortForward.new()
	forward.make_router = func() -> Object: return router
	add_child(forward)
	return forward


func _test_forward() -> void:
	var router := FakeRouter.new()
	router.slow_msec = 400
	var forward := _forward(router)
	forward.renew_msec = 300
	var begin := Time.get_ticks_msec()
	forward.start(7777)
	_check(Time.get_ticks_msec() - begin < 200 and forward.state == PortForward.State.WORKING, "Start wartet nicht auf den Router")
	await _until(func() -> bool: return forward.state == PortForward.State.OPEN)
	_check(router.open == { 7777: PortForward.LEASE } and router.log[0] == "auf 7777 7777 UDP 3600", "nur dieser Port, UDP, mit Frist")
	_check(not router.threads.has(OS.get_main_thread_id()), "spricht in einem eigenen Thread")
	_check(not Loc.german(forward.message()).contains(router.outside) and forward.address == router.outside, "Anzeige ohne Internet-Adresse")
	await _until(func() -> bool: return router.log.size() >= 3)
	_check(router.log.slice(0, 3).all(func(line: String) -> bool: return line.begins_with("auf 7777")), "wird vor Ablauf erneuert")
	router.code = UPNP.UPNP_RESULT_ACTION_FAILED
	await _until(func() -> bool: return forward.state == PortForward.State.FAILED)
	_check(forward.problem == PortForward.Problem.REFUSED, "Erneuern klappt nicht mehr: sagt es")
	router.code = 0
	await _until(func() -> bool: return forward.state == PortForward.State.OPEN)
	_check(forward.state == PortForward.State.OPEN, "und erholt sich")
	# Die Frist ist abgelaufen, und ein anderes Gerät hat den Port bekommen: Dessen Freigabe bleibt stehen.
	router.log.clear()
	router.code = UPNP.UPNP_RESULT_CONFLICT_WITH_OTHER_MAPPING
	await _until(func() -> bool: return forward.state == PortForward.State.FAILED)
	_check(forward.problem == PortForward.Problem.TAKEN, "Erneuern: Port gehört jetzt einem anderen Gerät")
	forward.stop()
	await _until(func() -> bool: return not forward.busy())
	_check(not router.log.has("zu 7777 UDP"), "die fremde Freigabe wird nicht gelöscht")
	router.code = 0
	forward.lease_msec = 400
	forward.start(7777)
	await _until(func() -> bool: return forward.state == PortForward.State.OPEN)
	router.code = UPNP.UPNP_RESULT_ACTION_FAILED
	await _until(func() -> bool: return forward.state == PortForward.State.FAILED)
	await _wait(0.5)
	forward.stop()
	await _until(func() -> bool: return not forward.busy())
	_check(not router.log.has("zu 7777 UDP"), "länger als die Frist nicht erneuert: auch nichts mehr löschen")
	router.code = 0
	forward.lease_msec = PortForward.LEASE * 1000
	forward.start(7777)
	await _until(func() -> bool: return forward.state == PortForward.State.OPEN)
	# Neustart auf anderem Port, während die alte Freigabe noch läuft
	forward.start(7778)
	await _until(func() -> bool: return forward.state == PortForward.State.OPEN)
	_check(router.open.keys() == [7778] and router.log.has("zu 7777 UDP"), "neuer Port, der alte ist zu")
	forward.stop()
	_check(forward.state == PortForward.State.OFF and forward.message().is_empty(), "aus: keine Anzeige")
	await _until(func() -> bool: return not forward.busy())
	_check(router.open.is_empty(), "Beenden gibt die Freigabe zurück")
	# Beenden, während der Router noch gesucht wird: gibt nichts frei
	router.log.clear()
	forward.start(7779)
	forward.stop()
	await _until(func() -> bool: return not forward.busy())
	_check(router.log.is_empty(), "sofort beendet: Router bleibt unberührt")
	# Spiel geht zu, ohne vorher aufzuhören
	forward.start(7780)
	await _until(func() -> bool: return forward.state == PortForward.State.OPEN)
	forward.free()
	_check(router.open.is_empty(), "Spiel geschlossen: Freigabe ist zurück")
	# Ein Gerät im Heimnetz antwortet endlos nicht: Das Schließen hängt nicht mit
	router = FakeRouter.new()
	router.slow_msec = 3000
	forward = _forward(router)
	forward.exit_msec = 200
	var gave_up := []
	forward.give_up = func() -> void: gave_up.append(true)
	forward.start(7781)
	var job := forward._job
	begin = Time.get_ticks_msec()
	forward.free()
	_check(gave_up.size() == 1 and Time.get_ticks_msec() - begin < 2000, "Router hängt: Schließen wartet nur kurz")
	job.thread.wait_to_finish()
	_check(router.log.is_empty(), "und danach wird nichts mehr freigegeben")


func _test_forward_problems() -> void:
	var state := PortForward.State
	var problem := PortForward.Problem
	for case: Array in [
			[{ "found": false }, state.FAILED, problem.NO_ROUTER, "von Hand", 0],
			[{ "code": UPNP.UPNP_RESULT_NOT_AUTHORIZED }, state.FAILED, problem.REFUSED, "von Hand", 1],
			[{ "code": UPNP.UPNP_RESULT_CONFLICT_WITH_OTHER_MAPPING }, state.FAILED, problem.TAKEN, "anderes Gerät", 1],
			[{ "outside": "100.72.1.9" }, state.FAILED, problem.NO_PUBLIC_ADDRESS, "IPv4", 1],
			[{ "valid": false, "igd_status": UPNPDevice.IGD_STATUS_DISCONNECTED }, state.FAILED, problem.NO_PUBLIC_ADDRESS, "IPv4", 0],
			[{ "valid": false, "igd_status": UPNPDevice.IGD_STATUS_UNKNOWN_ERROR }, state.FAILED, problem.NO_ROUTER, "von Hand", 0],
			[{ "igd_control_url": "http://93.184.216.34:80/ctl" }, state.FAILED, problem.NO_ROUTER, "von Hand", 0],
			[{ "igd_control_url": "http://192.168.1.1@93.184.216.34/ctl" }, state.FAILED, problem.NO_ROUTER, "von Hand", 0],
			[{ "outside": "" }, state.OPEN, problem.NONE, "freigegeben", 1],
			[{ "outside": "1.2.3.4\nFEHLER: [b]x" }, state.OPEN, problem.NONE, "freigegeben", 1],
			[{ "code": UPNP.UPNP_RESULT_ONLY_PERMANENT_LEASE_SUPPORTED }, state.OPEN, problem.NONE, "keine Frist", 2]]:
		var router := FakeRouter.new()
		for field: String in case[0]:
			router.set(field, case[0][field])
		var forward := _forward(router)
		forward.start(7777)
		await _until(func() -> bool: return forward.state != state.WORKING)
		_check(forward.state == case[1] and forward.problem == case[2] and Loc.german(forward.message()).contains(case[3]),
				"%s: %s" % [case[0], Loc.german(forward.message())])
		_check(router.log.size() == case[4], "Anfragen: %s" % [router.log])
		_check(forward.address == "" or forward.address.is_valid_ip_address(), "Adresse vom Router geprüft: " + forward.address)
		var was_open := not router.open.is_empty()
		forward.stop()
		await _until(func() -> bool: return not forward.busy())
		_check(router.log.has("zu 7777 UDP") == was_open and router.open.is_empty(), "löscht nur die eigene Freigabe")
		forward.free()
	for case: Array in [["8.8.8.8", true], ["100.63.0.1", true], ["100.64.0.1", false], ["100.127.255.1", false], ["10.1.1.1", false], ["172.15.0.1", true],
			["172.16.0.1", false], ["192.168.178.1", false], ["192.0.0.4", false], ["192.0.2.1", true], ["0.0.0.0", false], ["Unsinn", false]]:
		_check(PortForward.is_public(case[0]) == case[1], "öffentlich? " + case[0])


# --- Hosten im Spiel ---------------------------------------------------------------------------------

func _test_host() -> void:
	var router := FakeRouter.new()
	NetworkManager.port_forward.make_router = func() -> Object: return router
	var port := _free_port()
	_check(not Settings.upnp_wanted(), "ab Werk aus")
	NetworkManager.host_game("Host", port)
	await _wait(0.2)
	_check(router.log.is_empty(), "ausgeschaltet: spricht nicht mit dem Router")
	NetworkManager.leave()
	var a := UpnpSwitch.new()
	var b := UpnpSwitch.new()
	add_child(a)
	add_child(b)
	_check(a.focus_mode == Control.FOCUS_ALL, "mit dem Controller erreichbar")
	a.button_pressed = true
	_check(b.button_pressed and Settings.upnp_wanted(), "beide Schalter zeigen dasselbe")
	Settings._loaded = false
	Settings.upnp = false
	_check(Settings.upnp_wanted(), "bleibt gespeichert")
	NetworkManager.host_game("Host", port)
	var lobby := Lobby.instantiate()
	add_child(lobby)
	await _until(func() -> bool: return NetworkManager.port_forward.state == PortForward.State.OPEN)
	_check(lobby._forward_label.visible and lobby._forward_label.text.contains(str(port)), "Lobby sagt, ob es geklappt hat: " + lobby._forward_label.text)
	# Auf dem eigenen Server der Serverliste kommt der Hinweis zur Erreichbarkeit dazu, aber nie doppelt
	Account._hosted_key = KEY
	Account.hosted = { "hosted": true, "reachable": false }
	lobby._update_own_server()
	_check(lobby._reach_label.visible and lobby._reach_label.text.contains("obwohl"), "Port frei, Dienst kommt noch nicht durch")
	NetworkManager.port_forward._set_state(PortForward.State.FAILED, PortForward.Problem.NO_ROUTER)
	_check(not lobby._reach_label.visible and lobby._forward_label.text.contains("von Hand"), "Freigabe klappt nicht: nur ein Hinweis")
	Account._hosted_key = ""
	Account.hosted = {}
	NetworkManager.leave()
	await _until(func() -> bool: return not NetworkManager.port_forward.busy())
	_check(router.open.is_empty() and not lobby._forward_label.visible, "Verlassen gibt den Port zurück")
	lobby.queue_free()
	a.button_pressed = false


# --- Hilfen ------------------------------------------------------------------------------------------

func _free_port() -> int:
	var peer := PacketPeerUDP.new()
	peer.bind(0, "127.0.0.1")
	var port := peer.get_local_port()
	peer.close()
	return port


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(done: Callable) -> void:
	var limit := Time.get_ticks_msec() + 15000
	while not done.call() and Time.get_ticks_msec() < limit:
		await get_tree().process_frame


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		print("FEHLER: " + what)
