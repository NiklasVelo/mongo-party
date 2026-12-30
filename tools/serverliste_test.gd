extends Node
## Serverliste und eigene Server im Spiel (docs/serverliste.md), ohne Fenster und ohne echten Dienst:
##   godot --headless --path . res://tools/serverliste_test.tscn -- --accounts-url http://127.0.0.1:1
## Knopf nur, wenn der Dienst die Liste eingeschaltet hat; Liste mit fremden, auch bösartigen Einträgen; Suche; Beitreten mit
## Passwort und Einladungscode; eigenen Server anlegen, ändern, starten; was der Server ohne Bestätigung des Dienstes
## durchlässt (nichts), Gäste mit Gegenprobe; wer rauswerfen darf; alles passt ins Bild (Deutsch, Englisch, Controller).
## Was der Dienst entscheidet, prüft account_service/tests/test_hosting.py, das echte Netz tools/serverliste_lauf.sh.
## Testlauf-Argumente: --accounts-url http://127.0.0.1:1

const MainMenu := preload("res://ui/main_menu.tscn")
const Lobby := preload("res://lobby/lobby_screen.tscn")
const ListPanel := preload("res://ui/server_list_panel.gd")
const TextPrompt := preload("res://ui/text_prompt.gd")
const ModerationPanel := preload("res://ui/moderation_panel.gd")
const ReportPanel := preload("res://ui/server_report_panel.gd")
const OwnWindows := preload("res://ui/server_own_windows.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const FakeService := preload("res://tools/private_runde_test.gd").FakeService
const LIST := "GET /v1/servers"
const MINE := "GET /v1/servers/mine"
const JOIN := "POST /v1/join-ticket"
const ANNOUNCE := "POST /v1/server/announce"
const ID := "00112233aabbccdd"
const KEY := "mongo-server-nur-zum-testen-0123456789"

var _failed := 0
var _checks := 0
var _ui: CanvasLayer
var _service := FakeService.new()


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	PartyTheme.install()
	get_tree().node_added.connect(PartyTheme.on_node_added)
	GameManager.set_process(false)
	add_child(_service)
	Account.base_url = _service.start()
	Account._persist = false
	_ui = CanvasLayer.new()
	add_child(_ui)
	await _test_menu_button()
	await _test_list()
	await _test_join()
	await _test_code()
	await _test_menu_door()
	await _test_own_server()
	await _test_announce()
	await _test_guests()
	await _test_who_may_moderate()
	await _test_lobby()
	await _test_layout()
	print("Serverliste: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed else 0)


static func entry(id: String, title: String, more := {}) -> Dictionary:
	return { "server_id": id, "title": title, "access": "public", "version": GameVersion.current(), "language": "de", "players": 3,
			"max_players": 12, "reachable": true, "mine": false }.merged(more, true)


static func listing(servers: Array, available := true) -> Array:
	return [200, { "available": available, "servers": servers, "more": false }]


static func own(more := {}) -> Dictionary:
	return entry(ID, "Annas Keller", { "guests": false, "online": false, "hidden": false, "has_key": true, "mine": true }.merged(more, true))


func _test_menu_button() -> void:
	for case: Array in [[[404, {}], false, "alter Dienst"], [listing([], false), false, "ausgeschaltet"], [listing([]), true, "eingeschaltet"]]:
		_service.answers[LIST] = case[0]
		_service.asked.clear()
		var menu := await _menu()
		await _until(func() -> bool: return _service.asked.has(LIST))
		await _wait(0.2)
		_check(menu._servers_button.visible == case[1], "Knopf „Serverliste“ (%s)" % case[2])
		_check(menu._join_button.visible and not menu._join_button.disabled and menu._host_button.visible, "Rest wie bisher (%s)" % case[2])
		menu.queue_free()


func _test_list() -> void:
	_service.answers[LIST] = listing([entry("a", "[b]Fett[/b] [img]x[/img]"), entry("b", "Fertig", { "access": "password", "players": 12 }),
			entry("c", "Alt", { "version": "1.0.0" }), entry("d", "W".repeat(500) + "\nZeile", { "players": -5, "max_players": 1e30, "language": "../x" }),
			entry("e", "Zu", { "reachable": false }), entry("f", "Meiner", { "mine": true }), "Unsinn"])
	var panel := await _panel()
	_check(panel.list.get_child_count() == 6, "sechs Einträge: %d" % panel.list.get_child_count())
	_check(panel.find_children("*", "RichTextLabel", true, false).is_empty(), "keine Formatierung in fremden Texten")
	var titles: Array = panel.list.get_children().map(func(card: Node) -> Label: return card.find_children("*", "Label", true, false)[0])
	_check(titles[0].text == "[b]Fett[/b] [img]x[/img]", "Name steht da, wie er ist")
	Languages.apply("en")
	_check(titles[1].atr(titles[1].text) == "Fertig" or titles[1].auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED, "Name wird nicht übersetzt")
	Languages.apply("de")
	_check(titles[3].text.length() <= 64 and not titles[3].text.contains("\n"), "zu langer Name wird gekürzt")
	for case: Array in [[0, false, false], [2, true, false], [5, false, true]]: # Eintrag, Beitreten aus, Melden aus
		var buttons: Array = panel.list.get_child(case[0]).find_children("*", "Button", true, false)
		_check(buttons[0].disabled == case[1] and buttons[1].disabled == case[2], "Knöpfe von Eintrag %d" % case[0])
	panel.search.text = "fEtT"
	panel._show_servers()
	_check(panel.list.get_child_count() == 1, "Suche findet unabhängig von Groß und klein")
	panel.search.text = "gibt es nicht"
	panel._show_servers()
	_check(panel.list.get_child(0) is Label, "Suche ohne Treffer sagt es")
	# Melden
	_service.answers["POST /v1/servers/a/report"] = [200, { "ok": true }]
	panel._report(entry("a", "Böse"))
	await _wait(0.1)
	var report := _find(ReportPanel)
	await report._send("name")
	_check(_service.bodies[-1] == { "reason": "name" } and panel.visible and panel._status.text.begins_with("Danke"), "Melden")
	await _close(panel)


func _test_join() -> void:
	_service.answers[LIST] = listing([entry("p", "Mit Passwort", { "access": "password" })])
	_service.answers[JOIN] = [_error(403, "server_password_needed"), _error(403, "server_password_wrong"), _ticket("t1")]
	var panel := await _panel()
	panel.join_server("p")
	await _until(func() -> bool: return _find(TextPrompt) != null)
	_check(_service.bodies[-1].get("server_id") == "p" and not _service.bodies[-1].has("password"), "fragt erst ohne Passwort")
	var prompt := _find(TextPrompt)
	_check(prompt.edit.secret and not panel.visible, "Passwortfeld ist verdeckt")
	prompt.edit.text = "kuchen"
	prompt._submit()
	await _until(func() -> bool: return _find(TextPrompt) != null)
	_check(_service.bodies[-1].get("password") == "kuchen", "schickt das Passwort dem Dienst")
	prompt = _find(TextPrompt)
	_check(_shows(prompt, AccountMessages.TEXTS["server_password_wrong"]), "falsch: fragt noch einmal")
	prompt.edit.text = "kekse"
	prompt._submit()
	await _until(func() -> bool: return NetworkManager.mode == NetworkManager.Mode.CLIENT)
	_check(NetworkManager._account_ticket == "t1" and NetworkManager.server_port == 9, "verbindet mit dem Ticket")
	_check(not str([NetworkManager._account_ticket, NetworkManager._local_name, NetworkManager.server_address]).contains("kekse"),
			"das Passwort geht nicht an den Spielserver")
	panel.on_back() # bricht erst ab …
	_check(NetworkManager.mode == NetworkManager.Mode.OFFLINE and not panel._busy, "Abbrechen trennt")
	_service.answers[JOIN] = _error(403, "server_banned")
	await panel.join_server("p")
	await _wait(0.2)
	_check(panel._status.text == AccountMessages.TEXTS["server_banned"] and _find(TextPrompt) == null, "gesperrt: Meldung, keine Eingabe")
	await _close(panel)


func _test_code() -> void:
	for case: Array in [["k7mq4xptbc", "K7MQ4-XPTBC"], [" k7mq4 - xptbc 99", "K7MQ4-XPTBC"], ["k7mq4", "K7MQ4"], ["k7mq4x", "K7MQ4-X"], ["äß!", ""]]:
		_check(TextPrompt.format_code(case[0]) == case[1], "„%s“ wird „%s“" % [case[0], TextPrompt.format_code(case[0])])
	_service.answers[LIST] = listing([])
	_service.answers[JOIN] = _ticket("t2")
	var panel := await _panel()
	panel.ask_code()
	await _wait(0.1)
	var prompt := _find(TextPrompt)
	prompt.edit.text = "K7MQ"
	prompt._submit()
	_check(is_instance_valid(prompt) and prompt._status.text.contains("10 Zeichen"), "zu kurzer Code")
	prompt.edit.text = "K7MQ4-XPTBC"
	prompt._submit()
	await _until(func() -> bool: return NetworkManager.mode == NetworkManager.Mode.CLIENT)
	_check(_service.bodies[-1].get("invite") == "K7MQ4-XPTBC" and not _service.bodies[-1].has("server_id"), "Code allein genügt")
	NetworkManager.leave()
	await _close(panel)
	# Bildschirmtastatur
	var got := []
	var typing := TextPrompt.make("x", "", 4, func(text: String) -> void: got.append(text))
	_ui.add_child(typing)
	var board: Node = typing.find_children("*", "VBoxContainer", true, false).filter(func(n: Node) -> bool: return n.has_method("_type"))[0]
	board._type("a")
	board._toggle_case()
	board._type(board._keys[10].text)
	board._erase()
	board._toggle_signs()
	board._type(board._keys[10].text)
	for i in 5:
		board._type("z")
	typing._submit()
	_check(got == ["a!zz"], "Bildschirmtastatur tippt: %s" % [got])
	await get_tree().process_frame


## Beitreten über die Adresse im Hauptmenü: fragt bei Bedarf auch nach dem Passwort.
func _test_menu_door() -> void:
	_service.answers[LIST] = listing([], false)
	_service.answers[JOIN] = [_error(403, "invite_required"), _ticket("t3")]
	var menu := await _menu()
	menu._ip_edit.text = "127.0.0.1"
	menu._on_join_pressed()
	await _until(func() -> bool: return _find(TextPrompt) != null)
	_find(TextPrompt).edit.text = "K7MQ4-XPTBC"
	_find(TextPrompt)._submit()
	await _until(func() -> bool: return NetworkManager.mode == NetworkManager.Mode.CLIENT)
	_check(_service.bodies[-1].get("invite") == "K7MQ4-XPTBC" and str(_service.bodies[-1].get("server")).begins_with("127.0.0.1:"), "über die Adresse mit Code")
	NetworkManager.leave()
	menu.queue_free()


func _test_own_server() -> void:
	_service.answers[LIST] = listing([])
	_service.answers[MINE] = [200, { "available": true, "servers": [], "max": 3 }]
	var panel := await _panel()
	panel._show_page(1)
	await _until(func() -> bool: return panel.own_page.save_button != null)
	var page: Node = panel.own_page
	_check(not page.guests_switch.button_pressed, "Gäste sind ab Werk nicht erlaubt")
	page.name_edit.text = "Annas Keller"
	page.access_option.select(1)
	page._show_access()
	_check(page._password_row.visible and not page._guests_row.visible, "mit Passwort: Passwortfeld statt Gästen")
	page.password_edit.text = "kekse"
	_service.answers["POST /v1/servers"] = [200, { "server": own({ "access": "password" }), "key": KEY }]
	_service.answers[MINE] = [200, { "available": true, "servers": [own({ "access": "password" })], "max": 3 }]
	await page.save()
	await _until(func() -> bool: return page.servers.size() == 1)
	var sent: Dictionary = _service.bodies[_service.asked.rfind("POST /v1/servers")]
	_check(sent == { "title": "Annas Keller", "access": "password", "guests": false, "password": "kekse" }, "legt an: %s" % sent)
	_check(Account.hosted_key(ID) == KEY, "Schlüssel liegt auf diesem Rechner")
	# Ändern ohne neues Passwort lässt das alte
	_service.answers["PUT /v1/servers/" + ID] = [200, {}]
	page.name_edit.text = "Neuer Name"
	await page.save()
	sent = _service.bodies[_service.asked.rfind("PUT /v1/servers/" + ID)]
	_check(sent.get("title") == "Neuer Name" and not sent.has("password"), "ändert nur, was sich ändert")
	# Starten
	var started := []
	panel.host_requested.connect(func(key: String) -> void: started.append(key))
	page.start_here()
	_check(started == [KEY], "startet mit dem Schlüssel")
	_service.answers["DELETE /v1/servers/%s/key" % ID] = [200, {}]
	await Account.revoke_server_key(ID)
	page.start_here()
	_check(started.size() == 1 and panel._status.text.contains("Schlüssel"), "ohne Schlüssel startet nichts")
	await _close(panel)
	# Das Menü hostet damit und vergisst ihn danach
	_service.answers[ANNOUNCE] = [200, { "server_id": ID, "hosted": true, "guests": false, "reachable": null }]
	var menu := await _menu()
	menu._port_spin.value = 17000 + randi() % 2000
	var from_menu: Node = menu.open_server_list()
	from_menu.host_requested.emit(KEY)
	_check(NetworkManager.mode == NetworkManager.Mode.HOST and Account.is_hosted_server() and NetworkManager.can_moderate, "hostet den eigenen Server")
	await _until(func() -> bool: return not Account.hosted.is_empty())
	_service.asked.clear()
	_service.bodies.clear()
	NetworkManager.leave()
	_check(not Account.is_hosted_server() and not NetworkManager.can_moderate, "danach ist alles wie vorher")
	await _until(func() -> bool: return _service.asked.has(ANNOUNCE))
	_check(_service.bodies[_service.asked.find(ANNOUNCE)].get("open") == false, "meldet sich ab")
	menu._on_host_pressed()
	_check(NetworkManager.mode == NetworkManager.Mode.HOST and not NetworkManager.can_moderate, "gewöhnliches Hosten bleibt namenlos")
	NetworkManager.leave()
	menu.queue_free()
	await _wait(0.2)


func _test_announce() -> void:
	_service.asked.clear()
	_service.requests.clear()
	_service.bodies.clear()
	Account.use_hosted_key(KEY)
	Account.set_serving(7801)
	await _until(func() -> bool: return not Account.hosted.is_empty())
	_check(_service.requests[0].contains(KEY) and _service.bodies[0].get("version") == GameVersion.current()
			and _service.bodies[0].get("language") == GameManager.server_language and _service.bodies[0].has("players"), "meldet Version, Sprache, Spielerzahl")
	_check(not _service.requests[0].contains("Authorization"), "ohne die Sitzung des Spielers")
	_service.answers["POST /v1/tickets/redeem"] = [200, {}]
	_check((await Account.redeem_ticket("t")).ok and _service.requests[-1].contains(KEY), "löst mit seinem Schlüssel ein")
	_service.answers[ANNOUNCE] = [503, {}]
	await Account._announce()
	_check((await Account.redeem_ticket("t")).ok, "Dienst kurz weg: es gilt die letzte Antwort")
	# Widerrufen, oder ein älterer Dienst, der weder Passwort noch Sperren prüft: Dann kommt niemand herein
	for answer: Array in [_error(403, "bad_server_key"), [200, { "server_id": ID, "official": false }], [404, {}]]:
		_service.answers[ANNOUNCE] = [200, { "server_id": ID, "hosted": true, "guests": true }]
		await Account._announce()
		_check((await Account.redeem_ticket("t")).ok and Account.guests_allowed(), "Gegenprobe: vorher geht es")
		_service.answers[ANNOUNCE] = answer
		await Account._announce()
		_check(not (await Account.redeem_ticket("t")).ok and not Account.guests_allowed(), "nimmt niemanden auf: %s" % [answer])
	Account.set_serving(0)
	Account.use_hosted_key("irgendwas")
	_check(not Account.is_hosted_server(), "nur ein richtiger Schlüssel zählt")


func _test_guests() -> void:
	_check(Account.guests_allowed(), "namenloser Server nimmt Gäste wie immer")
	Account.use_hosted_key(KEY)
	_check(not Account.guests_allowed(), "ohne Antwort des Dienstes keine Gäste")
	for case: Array in [[{ "hosted": true }, false], [{ "hosted": true, "guests": false }, false], [{ "hosted": true, "guests": "ja" }, false],
			[{ "hosted": true, "guests": true }, true]]:
		Account.hosted = case[0]
		_check(Account.guests_allowed() == case[1], "Gäste bei %s" % case[0])
	Account.hosted = {}
	Account.use_hosted_key("")


func _test_who_may_moderate() -> void:
	NetworkManager.mode = NetworkManager.Mode.SERVER
	for id: int in [5, 6]:
		NetworkManager.players[id] = { "name": "S%d" % id, "color": id, "ready": false, "order": id, "cosmetics": {} }
	NetworkManager._owners[5] = true
	_check(not NetworkManager._server_may_moderate(5), "namenloser Server: niemand")
	Account.use_hosted_key(KEY)
	_check(NetworkManager._server_may_moderate(5) and not NetworkManager._server_may_moderate(6), "nur der Besitzer")
	_check(not NetworkManager._server_may_moderate(1) and not NetworkManager._server_may_moderate(99), "sonst keiner")
	_service.asked.clear()
	for case: Array in [[6, 5], [6, 6], [5, 5], [99, 6], [5, 99]]: # wer, wen
		await NetworkManager._server_remove_player(case[0], case[1], true)
	_check(NetworkManager._kicked.is_empty() and _service.asked.is_empty(), "nichts davon wirft jemanden raus")
	NetworkManager.players.clear()
	NetworkManager._owners.clear()
	NetworkManager.mode = NetworkManager.Mode.OFFLINE
	Account.use_hosted_key("")


func _test_lobby() -> void:
	_fake_host()
	var lobby: Control = Lobby.instantiate()
	_ui.add_child(lobby)
	await get_tree().process_frame
	_check(not lobby._moderate_button.visible and not lobby._reach_label.visible, "Lobby ohne eigenen Server wie bisher")
	Account.use_hosted_key(KEY)
	NetworkManager._set_moderate(true)
	for case: Array in [[{}, "meldet sich"], [{ "hosted": true, "reachable": false }, "nicht erreichbar"], [{ "hosted": true, "reachable": true }, ""]]:
		Account.hosted = case[0]
		Account.hosted_changed.emit()
		_check(lobby._moderate_button.visible and lobby._reach_label.visible == (case[1] != "") and (case[1] == "" or lobby._reach_label.text.contains(case[1])),
				"Lobby sagt, ob der Server erreichbar ist: %s" % case[0])
	Account.hosted = { "reachable": false }
	Account.hosted_changed.emit()
	await _check_inside(lobby, "Lobby")
	lobby.queue_free()
	var panel := ModerationPanel.new()
	_ui.add_child(panel)
	await get_tree().process_frame
	_check(panel.list.get_child_count() == 11, "alle außer mir stehen da")
	var ban: Button = panel.list.get_child(0).find_children("*", "Button", true, false)[1]
	ban.pressed.emit()
	NetworkManager.players_changed.emit()
	await get_tree().process_frame
	_check(is_instance_valid(ban) and ban.text == "Wirklich sperren?", "Sperren fragt nach, auch wenn sich jemand bereit meldet")
	NetworkManager._set_moderate(false)
	await get_tree().process_frame
	_check(not is_instance_valid(panel), "ohne Recht schließt das Fenster")
	Account.hosted = {}
	Account.use_hosted_key("")
	NetworkManager.players.clear()
	NetworkManager.set("_joined", false)
	NetworkManager.mode = NetworkManager.Mode.OFFLINE


func _test_layout() -> void:
	var servers := []
	for i in 9:
		servers.append(entry(str(i), "Ein ziemlich langer Servername %d" % i, { "access": "password" if i % 2 else "public",
				"reachable": [true, false, null][i % 3], "version": "10.20.30-experimentell" if i == 1 else GameVersion.current() }))
	_service.answers[LIST] = listing(servers)
	_service.answers[MINE] = [200, { "available": true, "max": 3, "servers": [own({ "title": "Ein ziemlich langer Servername 32", "hidden": true,
			"online": true, "reachable": false }), own({ "access": "password" }), own({ "access": "invite" })] }]
	_service.answers["GET /v1/servers/%s/invites" % ID] = [200, { "invites": range(20).map(func(i: int) -> Dictionary:
			return { "id": i, "code": "K7MQ4-XPTBC", "expires_at": Time.get_unix_time_from_system() + 40000 * (i + 1) }) }]
	_service.answers["GET /v1/servers/%s/bans" % ID] = [200, { "bans": range(20).map(func(i: int) -> Dictionary:
			return { "player_id": str(i), "name": "WWWWWWWWWWWWWWWW", "at": 0 }) }]
	for lang: String in ["de", "en"]:
		Languages.apply(lang)
		var menu := await _menu()
		menu._private_button.visible = true
		menu.show_message(AccountMessages.TEXTS["already_playing_until"] % 9)
		await _wait(0.3)
		_check(menu._servers_button.visible, "Knopf ist da")
		await _check_inside(menu, "Hauptmenü mit beiden Knöpfen (%s)" % lang)
		menu.queue_free()
		for pad: bool in [false, true]:
			MenuPad.using = pad
			var what := "%s%s" % [lang, ", Controller" if pad else ""]
			var panel := await _panel()
			await _check_inside(panel, "Liste (%s)" % what)
			panel._show_page(1)
			await _until(func() -> bool: return panel.own_page.servers.size() == 3)
			for i in 3:
				panel.own_page._pick(i)
				await _check_inside(panel, "Mein Server %d (%s)" % [i, what])
			await _close(panel)
			for window: Control in [TextPrompt.code("Auf diesen Server kommst du nur mit einem Einladungscode.", func(_t: String) -> void: pass),
					OwnWindows.Invites.new(), OwnWindows.Bans.new(), OwnWindows.Key.new(), ReportPanel.new()]:
				if "server_id" in window:
					window.server_id = ID
				_ui.add_child(window)
				await _wait(0.2)
				await _check_inside(window, "%s (%s)" % [window.box.get_child(0).text, what])
				window.queue_free()
	MenuPad.using = false
	Languages.apply("de")


# --- Hilfen -------------------------------------------------------------------------------------------

func _fake_host() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.set("_joined", true)
	for id in range(1, 13):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": false, "order": id, "cosmetics": {} }


func _menu() -> Control:
	Account.token = "test"
	Account.display_name = "S1"
	Account.has_password = true
	var menu: Control = MainMenu.instantiate()
	_ui.add_child(menu)
	await get_tree().process_frame
	return menu


func _panel() -> ListPanel:
	Account.token = "test"
	Account.display_name = "S1"
	_service.asked.clear()
	_service.bodies.clear()
	var panel := ListPanel.new()
	_ui.add_child(panel)
	await _until(func() -> bool: return _service.asked.has(LIST))
	await _wait(0.2)
	return panel


func _close(panel: ListPanel) -> void:
	panel.on_back()
	await get_tree().process_frame
	_check(not is_instance_valid(panel), "Fenster schließt")


func _find(script: Script) -> Control:
	for node in _ui.find_children("*", "Control", true, false):
		if node.get_script() == script and not node.is_queued_for_deletion():
			return node
	return null


func _shows(root: Node, text: String) -> bool:
	return root.find_children("*", "Label", true, false).any(func(label: Label) -> bool: return label.text == text)


func _ticket(ticket: String) -> Array:
	return [200, { "ticket": ticket, "official": false, "server_id": ID, "address": "127.0.0.1", "port": 9 }]


func _error(status: int, code: String) -> Array:
	return [status, { "error": code, "message": "x", "message_code": code, "message_args": [] }]


## Alles Sichtbare liegt im Bild (Listen rollen), und kein Knopf ist schmaler als sein Text.
func _check_inside(root: Control, what: String) -> void:
	await _wait(0.45) # Fenster blenden ein
	var screen := Rect2(Vector2.ZERO, root.get_viewport_rect().size).grow(1.0)
	for control: Control in root.find_children("*", "Control", true, false):
		if not control.is_visible_in_tree() or control is ColorRect or _scrolls(control, root): # ColorRect: Leuchten um Knöpfe
			continue
		_check(screen.encloses(control.get_global_rect()), "%s: %s „%s“ ragt aus dem Bild: %s" % [what, control.get_class(),
				control.get(&"text") if control.get(&"text") != null else "", control.get_global_rect()])
	for button: Button in root.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and not button.clip_text:
			_check(button.size.x + 0.5 >= button.get_combined_minimum_size().x, "%s: „%s“ ist abgeschnitten" % [what, button.text])


func _scrolls(control: Control, root: Control) -> bool:
	var node := control.get_parent()
	while node and node != root:
		if node is ScrollContainer or node is PartyBackground:
			return true
		node = node.get_parent()
	return control is PartyBackground


func _until(condition: Callable) -> void:
	var end := Time.get_ticks_msec() + 15000
	while not condition.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	_check(condition.call(), "15 s vergeblich gewartet: %s" % [get_stack().slice(1, 3) if OS.is_debug_build() else ""])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		print("FEHLER  ", what)
