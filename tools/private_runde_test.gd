extends Node
## Private Runden im Spiel (docs/private-runden.md), ohne Fenster und ohne echten Dienst:
##   godot --headless --path . res://tools/private_runde_test.tscn
## Knopf im Hauptmenü nur, wenn es welche gibt; Fenster: Code eingeben, erstellen, warten, verbinden, abbrechen, jede
## Meldung des Dienstes; Code in der Lobby; wann ein leerer Serverprozess endet; alles passt ins Bild (Deutsch, Englisch).
## Den Weg über das echte Netz prüft tools/private_runde_lauf.sh. Endet mit 0 (alles gut) oder 1.

const MainMenu := preload("res://ui/main_menu.tscn")
const Lobby := preload("res://lobby/lobby_screen.tscn")
const Panel_ := preload("res://ui/private_round_panel.gd")
const RoundServer := preload("res://core/round_server.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const CODE := "K7MQ-4XPT"

var _failed := 0
var _checks := 0
var _ui: CanvasLayer
var _service := FakeService.new()


## Konto-Dienst aus der Dose: beantwortet jede Anfrage mit dem, was in answers unter „METHODE Pfad“ steht. Liegt dort
## eine Liste, gilt jede Antwort einmal, die letzte bleibt.
class FakeService:
	extends Node
	var answers := {}
	var asked: Array[String] = []
	var bodies: Array[Dictionary] = []
	var requests: Array[String] = [] # ganz, mit Kopfzeilen
	var _server := TCPServer.new()
	var _open: Array[StreamPeerTCP] = []

	func start() -> String:
		_server.listen(0, "127.0.0.1")
		return "http://127.0.0.1:%d" % _server.get_local_port()

	func _process(_delta: float) -> void:
		while _server.is_connection_available():
			_open.append(_server.take_connection())
		for peer: StreamPeerTCP in _open.duplicate():
			peer.poll()
			if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
				_open.erase(peer) # Client hat aufgegeben; sonst käme ab jetzt je Bild eine Fehlermeldung
			elif peer.get_available_bytes() > 0:
				_answer(peer, peer.get_utf8_string(peer.get_available_bytes()))
				_open.erase(peer)

	func _answer(peer: StreamPeerTCP, request: String) -> void:
		var what := request.get_slice("\r\n", 0).get_slice(" HTTP", 0)
		asked.append(what)
		requests.append(request)
		var body: Variant = JSON.parse_string(request.get_slice("\r\n\r\n", 1)) if request.get_slice("\r\n\r\n", 1) != "" else null
		bodies.append(body if body is Dictionary else {})
		var answer: Variant = answers.get(what, [404, {"detail": "Not Found"}])
		if answer is Array and answer[0] is Array:
			answer = answer.pop_front() if answer.size() > 1 else answer[0]
		var text := JSON.stringify(answer[1])
		peer.put_data(("HTTP/1.1 %d X\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s"
				% [answer[0], text.to_utf8_buffer().size(), text]).to_utf8_buffer())


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	PartyTheme.install()
	get_tree().node_added.connect(PartyTheme.on_node_added)
	GameManager.set_process(false)
	add_child(_service)
	Account.base_url = _service.start()
	Account._persist = false
	_log_in()
	Account.display_name = "S1"
	_ui = CanvasLayer.new()
	add_child(_ui)
	_test_code()
	_test_round_end()
	await _test_menu_button()
	await _test_join()
	await _test_create()
	await _test_messages()
	await _test_layout()
	await _test_lobby()
	print("Private Runden: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed else 0)


func _test_code() -> void:
	for entry: Array in [["k7mq4xpt", CODE], [" k7mq 4xpt ", CODE], ["K7MQ-4XPT-99", CODE], ["k7mq", "K7MQ"], ["k7mq4", "K7MQ-4"], ["", ""], ["äß!", ""]]:
		_check(Panel_.format_code(entry[0]) == entry[1], "„%s“ wird „%s“" % [entry[0], Panel_.format_code(entry[0])])


func _test_round_end() -> void:
	var server := RoundServer.new()
	server.wait_seconds = 100.0
	server.empty_seconds = 20.0
	_check(server.check(0, 99.0) == "", "wartet auf den ersten Spieler")
	_check(server.check(1, 500.0) == "" and server.check(0, 19.0) == "", "bleibt kurz offen, wenn der letzte geht")
	_check(server.check(1, 1.0) == "" and server.check(0, 19.0) == "", "wer zurückkommt, setzt die Zeit zurück")
	_check(server.check(0, 1.5) == "empty", "endet, wenn niemand zurückkommt")
	server.free()
	server = RoundServer.new()
	server.wait_seconds = 100.0
	_check(server.check(0, 101.0) == "empty", "endet, wenn nie jemand kommt")
	server.free()


func _test_menu_button() -> void:
	for entry: Array in [[[404, {}], false, "alter Dienst"], [[200, {"available": false, "free": 0, "code": ""}], false, "kein Verwalter"],
			[[200, {"available": true, "free": 3, "code": CODE}], true, "Verwalter da"]]:
		_service.answers["GET /v1/rounds"] = entry[0]
		_service.asked.clear()
		var menu := await _menu()
		await _until(func() -> bool: return _service.asked.has("GET /v1/rounds"))
		await _wait(0.2)
		_check(menu._private_button.visible == entry[1], "Knopf „Private Runde“ (%s)" % entry[2])
		_check(menu._join_button.visible and not menu._join_button.disabled, "„Beitreten“ bleibt wie bisher (%s)" % entry[2])
		if entry[1]:
			var panel := menu.open_private_round() as Panel_
			_check(panel._code_edit.text == CODE, "eigene laufende Runde steht schon im Feld")
			await get_tree().process_frame
		menu.queue_free()
		await get_tree().process_frame
	Panel_.last_code = ""


func _test_join() -> void:
	var menu := await _menu()
	var panel := menu.open_private_round() as Panel_
	# Tippen: Bindestrich kommt von selbst, die Schreibmarke bleibt, wo man ist
	panel._code_edit.text = "k7mq4"
	panel._code_edit.caret_column = 5
	panel._on_code_typed("k7mq4")
	_check(panel._code_edit.text == "K7MQ-4" and panel._code_edit.caret_column == 6, "Tippen setzt den Bindestrich")
	panel._erase()
	panel._erase()
	_check(panel._code_edit.text == "K7M", "Löschtaste: %s" % panel._code_edit.text)
	_service.asked.clear()
	panel.join(panel._code_edit.text)
	await _wait(0.2)
	_check(not _service.asked.has("POST /v1/rounds/join") and panel._status.text != "" and not panel._busy, "zu kurzer Code: Hinweis statt Anfrage")
	# Startet noch, dann offen: verbindet mit Adresse, Port und Ticket (dort lauscht niemand)
	_service.answers["POST /v1/rounds/join"] = [[200, {"state": "starting", "code": CODE}],
			[200, {"state": "open", "code": CODE, "address": "127.0.0.1", "port": 9, "ticket": "t"}]]
	_service.bodies.clear()
	panel.join("k7mq 4xpt")
	await _until(func() -> bool: return NetworkManager.mode == NetworkManager.Mode.CLIENT)
	_check(_service.bodies.size() == 2 and _service.bodies[0].get("code") == "k7mq 4xpt", "fragt nach, bis die Runde läuft")
	_check(NetworkManager.server_port == 9 and NetworkManager._account_ticket == "t" and NetworkManager.round_code == CODE,
			"verbindet mit der Runde")
	_check(panel._busy and panel._join_button.disabled, "während des Verbindens gesperrt")
	NetworkManager._end(Loc.msg("Die Verbindung zum Server wurde getrennt."))
	_check(not panel._busy and panel._status.text == tr("Die Verbindung zum Server wurde getrennt."), "Grund steht im Fenster")
	_check(NetworkManager.round_code == "" and Panel_.last_code == CODE, "Code bleibt für den nächsten Versuch")
	# Abbrechen, solange sie startet: Die späte Antwort verbindet nicht mehr
	_service.answers["POST /v1/rounds/join"] = [200, {"state": "open", "code": CODE, "address": "127.0.0.1", "port": 9, "ticket": "t"}]
	panel.join(CODE)
	panel._on_back()
	await _wait(0.4)
	_check(is_instance_valid(panel) and NetworkManager.mode == NetworkManager.Mode.OFFLINE, "Abbrechen verbindet nicht mehr")
	panel._on_back()
	await get_tree().process_frame
	_check(not is_instance_valid(panel), "„Zurück“ schließt das Fenster")
	menu.queue_free()


func _test_create() -> void:
	var menu := await _menu()
	var panel := menu.open_private_round() as Panel_
	_service.answers["POST /v1/rounds"] = [200, {"code": CODE, "state": "starting"}]
	_service.answers["POST /v1/rounds/join"] = [200, {"state": "starting", "code": CODE}]
	panel.create()
	await _until(func() -> bool: return panel._own_code.text != "")
	_check(panel._own_code.text == CODE and panel._copy_button.is_visible_in_tree(), "Code ist schon beim Warten zu sehen")
	_service.answers["POST /v1/rounds/join"] = _error(410, "round_failed", "Die Runde konnte nicht gestartet werden. Bitte erstelle eine neue.")
	await _until(func() -> bool: return not panel._busy)
	_check(panel._own_code.text == "" and panel._status.text.begins_with("Die Runde konnte nicht"), "gescheiterter Start wird gemeldet")
	menu.queue_free()


## Jede Meldung kommt über ihren Code in der eigenen Sprache an.
func _test_messages() -> void:
	var menu := await _menu()
	var panel := menu.open_private_round() as Panel_
	var seen := {}
	for lang: String in ["de", "en"]:
		Languages.apply(lang)
		for entry: Array in [["rounds_offline", 503, []], ["rounds_full", 409, []], ["too_many_rounds", 409, [2]], ["rounds_slow_down", 429, []],
				["round_unknown", 404, []], ["round_ended", 410, []], ["round_failed", 410, []], ["round_full", 409, [12]], ["slow_down", 429, [30]]]:
			var text: String = AccountMessages.TEXTS[entry[0]]
			_service.answers["POST /v1/rounds/join"] = _error(entry[1], entry[0], text, entry[2])
			panel.join(CODE)
			await _until(func() -> bool: return not panel._busy)
			var shown := panel._status.text
			_check(shown != "" and not shown.contains("%"), "%s (%s): „%s“" % [entry[0], lang, shown])
			_check(not seen.has(shown), "%s (%s) hat keinen eigenen Text" % [entry[0], lang])
			seen[shown] = true
			await get_tree().process_frame
			_check_inside(panel, "%s (%s)" % [entry[0], lang])
	Languages.apply("de")
	menu.queue_free()


func _test_layout() -> void:
	for lang: String in ["de", "en"]:
		Languages.apply(lang)
		var menu := await _menu()
		menu._private_button.visible = true
		var panel := menu.open_private_round() as Panel_
		MenuPad.using = true # mit Tastatur für den Controller ist es am höchsten
		panel._show_own_code(CODE)
		await _wait(0.4)
		_check(panel._keys.visible and panel._keys.get_child_count() == 25, "Controller-Tastatur ist da")
		_check_inside(panel, "Fenster (%s)" % lang)
		MenuPad.using = false
		menu.queue_free()
		await get_tree().process_frame
	Languages.apply("de")


func _test_lobby() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.set("_joined", true)
	NetworkManager.players[1] = { "name": "S1", "color": 0, "ready": false, "order": 0, "cosmetics": {} }
	for code: String in ["", CODE]:
		NetworkManager.round_code = code
		var lobby: Control = Lobby.instantiate()
		_ui.add_child(lobby)
		await _wait(0.2)
		var label := lobby.find_child("RoundCode", true, false) as Label
		_check((label != null) == (code != "") and (label == null or label.text == CODE), "Lobby zeigt den Code nur in privaten Runden")
		_check(lobby._info_label.text.contains("Private") == (code != ""), "Lobby: „%s“" % lobby._info_label.text)
		lobby.queue_free()
		await get_tree().process_frame
	NetworkManager.round_code = ""
	NetworkManager.players.clear()
	NetworkManager.mode = NetworkManager.Mode.OFFLINE


# --- Hilfen -------------------------------------------------------------------------------------------

func _log_in() -> void:
	Account.token = "test"
	Account.has_password = true


func _menu() -> Control:
	_log_in() # /v1/me antwortet hier nicht, die Sitzung soll trotzdem bleiben
	var menu: Control = MainMenu.instantiate()
	_ui.add_child(menu)
	await get_tree().process_frame
	return menu


func _error(status: int, code: String, text: String, args := []) -> Array:
	return [status, {"error": code, "message": text, "message_code": code, "message_args": args}]


func _check_inside(panel: Control, what: String) -> void:
	var screen := Rect2(Vector2.ZERO, panel.get_viewport_rect().size)
	for control: Control in panel.find_children("*", "Control", true, false):
		if control.is_visible_in_tree() and (control is Button or control is Label or control is LineEdit):
			_check(screen.encloses(control.get_global_rect()), "%s: „%s“ ragt aus dem Bild: %s" % [what, control.get("text"), control.get_global_rect()])


func _until(condition: Callable) -> void:
	var end := Time.get_ticks_msec() + 15000
	while not condition.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	_check(condition.call(), "15 s vergeblich gewartet")


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		print("FEHLER  ", what)
