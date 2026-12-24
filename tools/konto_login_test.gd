extends Node
## Test des Logins mit Benutzername + Passwort im Spiel (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/konto_login_test.tscn
## Offline: Account-Autoload (Altkonto → Benutzername, konto.json ohne alte Nummer, Kosmetik-Cache zieht
## auf die Spieler-ID um, Nummer-Erkennung beim Login) und das Anmeldefenster (Seiten, Fokus für Auto-Type,
## Code-Seite, Pflichtfenster „Benutzername wählen“, Einstellungen → Konto).
## Mit einem laufenden Testdienst zusätzlich der ganze Ablauf über HTTP:
##   MONGO_KONTEN_URL=http://127.0.0.1:8790 godot --headless --path . res://tools/konto_login_test.tscn
## Gleiche Fälle für den Dienst: account_service/tests/test_username.py. Endet mit 0 (alles gut) oder 1.

const AccountClient := preload("res://core/account/account_client.gd")
const AccountPanel := preload("res://ui/account_panel.gd")
const AccountSettings := preload("res://ui/account_settings_panel.gd")

var _failed := 0
var _checks := 0
var _saved_file := {}


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	_saved_file = Account._read_file()
	var online := OS.get_environment("MONGO_KONTEN_URL")
	# Offline: Anfragen sollen sofort scheitern statt ins Netz zu gehen
	Account.base_url = "http://127.0.0.1:9"
	_test_number_detection()
	_test_legacy_account()
	await _test_panel_pages()
	await _test_settings()
	await _test_without_password()
	if online != "":
		Account.base_url = online.trim_suffix("/")
		await _test_online()
	_restore()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _restore() -> void:
	var file := FileAccess.open(Account.PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(_saved_file, "\t"))
	_reset_account()


func _reset_account() -> void:
	Account.token = ""
	Account.expires_at = 0
	Account.username = ""
	Account.player_id = ""
	Account.needs_username = false
	Account.account_number = ""
	Account.account_number_display = ""
	Account.display_name = ""
	Account.must_change_pw = false
	Account.has_password = true
	Account.recovery_set_at = 0
	Account.last_recovery_code = ""


func _test_number_detection() -> void:
	for text: String in ["1234 5678 9012 3456", "1234-5678-9012-3456", " 1234567890123456 "]:
		_check(AccountClient.looks_like_number(text), "keine Nummer erkannt: " + text)
	for text: String in ["max", "max_99", "9lives", "", "  ", "1234 abcd"]:
		_check(not AccountClient.looks_like_number(text), "für Nummer gehalten: " + text)


## Altkonto aus 3.0: konto.json mit Nummer, ohne Benutzername. Nach der Wahl verschwindet die Nummer
## aus Speicher und Datei; der Kosmetik-Cache zieht von der Nummer auf die Spieler-ID um.
func _test_legacy_account() -> void:
	_reset_account()
	var persist_before: bool = Account._persist
	Account._persist = true
	var number := "1000000000009934"
	var pid := "00000000000099ab"
	var old_cache := Account.COSMETIC_CACHE % number
	var new_cache := Account.COSMETIC_CACHE % pid
	DirAccess.remove_absolute(new_cache)
	var file := FileAccess.open(old_cache, FileAccess.WRITE)
	file.store_string("{}")
	file.close()
	# 3.0-Stand von konto.json
	var all := Account._read_file()
	all[Account.base_url] = {"token": "t", "expires_at": 0, "account_number": number,
		"account_number_display": "1000 0000 0000 9934", "display_name": "Alt", "must_change_pw": false}
	file = FileAccess.open(Account.PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(all))
	file.close()
	Account._load()
	_check(Account.needs_username and Account.account_number == number, "Altstand nicht als Altkonto geladen")
	_check(Account.account_key() == number, "Kennung ohne Spieler-ID nicht die Nummer")
	# /v1/me eines Altkontos (Dienst nach dem Update)
	Account._take_account({"username": null, "player_id": pid, "needs_username": true, "display_name": "Alt",
		"account_number": number, "account_number_display": "1000 0000 0000 9934", "recovery_set_at": 5})
	_check(Account.account_key() == pid, "Kennung nicht die Spieler-ID")
	_check(FileAccess.file_exists(new_cache) and not FileAccess.file_exists(old_cache),
		"Kosmetik-Cache nicht auf die Spieler-ID umgezogen")
	Account._save()
	var saved: Dictionary = Account._read_file()[Account.base_url]
	_check(saved.get("account_number", "") == number, "Nummer vor der Benutzernamen-Wahl nicht gespeichert")
	# Benutzername gewählt
	Account._take_account({"username": "Alt_1", "player_id": pid, "needs_username": false, "display_name": "Alt"})
	Account._save()
	saved = Account._read_file()[Account.base_url]
	_check(Account.username == "Alt_1" and not Account.needs_username, "Benutzername nicht übernommen")
	_check(Account.account_number == "" and not saved.has("account_number")
		and not JSON.stringify(saved).contains(number), "alte Nummer bleibt in konto.json")
	Account._load()
	_check(Account.username == "Alt_1" and Account.player_id == pid and not Account.needs_username,
		"konto.json mit Benutzername nicht richtig geladen")
	DirAccess.remove_absolute(new_cache)
	Account._persist = persist_before
	_reset_account()


func _panel() -> AccountPanel:
	var panel := AccountPanel.new()
	add_child(panel)
	await _frames(2)
	return panel


func _find(root: Node, node_name: String) -> Node:
	return root.find_child(node_name, true, false)


func _texts(root: Node) -> String:
	var out := ""
	for node in root.find_children("*", "Label", true, false):
		out += (node as Label).text + "\n"
	for node in root.find_children("*", "Button", true, false):
		out += (node as Button).text + "\n"
	return out


func _test_panel_pages() -> void:
	_reset_account()
	Account.username = "Max_99"
	var panel := await _panel()
	var user: LineEdit = _find(panel, "Username")
	_check(user != null and user.text == "Max_99", "Login: Benutzername nicht vorausgefüllt")
	_check(user != null and user.has_focus(), "Login: Fokus nicht im Benutzernamen (Auto-Type)")
	_check(user != null and user.focus_next == user.get_path_to(_find(panel, "Password")),
		"Login: Tab führt nicht zum Passwort")
	_check(_find(panel, "Forgot") != null, "Login: kein „Passwort vergessen?“")
	_check(not _texts(panel).contains("Kontonummer\n"), "Login: Feld heißt noch Kontonummer")
	# Neues Konto: Anzeigename folgt dem Benutzernamen, bis man ihn selbst ändert
	panel._show(AccountPanel.Page.REGISTER)
	await _frames(2)
	user = _find(panel, "Username")
	var shown: LineEdit = _find(panel, "DisplayName")
	user.text_changed.emit("Neuling")
	_check(shown.text == "Neuling", "Registrieren: Anzeigename nicht vorbelegt")
	shown.text_changed.emit("Mein Name")
	shown.text = "Mein Name"
	user.text_changed.emit("Neuling2")
	_check(shown.text == "Mein Name", "Registrieren: eigener Anzeigename überschrieben")
	# Code-Seite: „Weiter“ sofort aktiv, kein Pflicht-Häkchen
	Account.last_recovery_code = "K7QX-9M2D-HT4R-0BWE"
	panel._show(AccountPanel.Page.RECOVERY_CODE)
	await _frames(2)
	var code: Label = _find(panel, "CodeLabel")
	_check(code != null and code.text == "K7QX-9M2D-HT4R-0BWE", "Code-Seite zeigt den Code nicht")
	var go: Button = _find(panel, "Continue")
	_check(go != null and not go.disabled, "Code-Seite: Weiter nicht sofort aktiv")
	_check(panel.find_children("*", "CheckBox", true, false).is_empty(), "Code-Seite: noch ein Pflicht-Häkchen")
	_check(_texts(panel).contains("Als Datei speichern"), "Code-Seite: kein Speichern als Datei")
	var finished := [false]
	panel.finished.connect(func() -> void: finished[0] = true)
	go.pressed.emit()
	_check(finished[0] and Account.last_recovery_code == "", "Weiter beendet die Code-Seite nicht")
	await _frames(1)
	# Pflichtfenster für Altkonten: Benutzername wählen, alte Nummer als Code
	_reset_account()
	Account.token = "x"
	Account.needs_username = true
	Account.account_number = "1000000000009934"
	Account.account_number_display = "1000 0000 0000 9934"
	panel = await _panel()
	_check(_find(panel, "SaveUsername") != null, "Altkonto: kein Pflichtfenster Benutzername")
	var box: Node = _find(panel, "CodeBox")
	code = _find(box, "CodeLabel")
	_check(code != null and code.text == "1000 0000 0000 9934", "Altkonto: alte Nummer nicht als Code gezeigt")
	_check(_find(box, "NewCode") != null, "Altkonto: kein „neuen Code erzeugen“")
	var text := AccountPanel.code_file_text("1000 0000 0000 9934")
	_check(text.contains("Code: 1000 0000 0000 9934") and text.contains("Passwort vergessen"), "Code-Datei unvollständig")
	panel.queue_free()
	# Passwort vergessen
	_reset_account()
	panel = await _panel()
	panel._show(AccountPanel.Page.RECOVER)
	await _frames(2)
	_check(_find(panel, "Code") != null and _find(panel, "Username") != null, "Passwort vergessen: Felder fehlen")
	panel.queue_free()
	await _frames(1)


func _test_settings() -> void:
	_reset_account()
	Account.token = "x"
	Account.username = "Max_99"
	Account.display_name = "Max"
	Account.recovery_set_at = 1_800_000_000
	var settings := AccountSettings.new()
	add_child(settings)
	await _frames(2)
	var user: Label = _find(settings, "Username")
	_check(user != null and user.text == "Max_99", "Einstellungen: Benutzername fehlt")
	_check(_find(settings, "NewCode") != null and _find(settings, "CodeLabel") == null,
		"Einstellungen: Code sichtbar oder kein „Neuen Code erzeugen“")
	_check(_texts(settings).contains("erzeugt am 2027-01-15"), "Einstellungen: Datum des Codes fehlt")
	_check(not _texts(settings).contains("Kontonummer"), "Einstellungen: zeigt noch die Kontonummer")
	# Frisch erzeugter Code steht einmal da
	Account.last_recovery_code = "K7QX-9M2D-HT4R-0BWE"
	settings._build_code_section(_find(settings, "CodeBox"))
	await _frames(1)
	var code: Label = _find(settings, "CodeLabel")
	_check(code != null and code.text == "K7QX-9M2D-HT4R-0BWE" and Account.last_recovery_code == "",
		"Einstellungen: neuer Code nicht einmal gezeigt")
	settings.queue_free()
	await _frames(1)
	_reset_account()


## Konto ohne Passwort (/v1/me liefert has_password false): kein Pflichtfenster, kein Passwort-Feld in den
## Einstellungen. Fehlt das Feld (älterer Dienst, alte konto.json), gilt das Konto als eines mit Passwort.
func _test_without_password() -> void:
	_reset_account()
	Account.token = "x"
	Account._take_account({"username": null, "player_id": "00000000000099cd", "needs_username": false,
		"has_password": false, "display_name": "Linus", "must_change_pw": false, "recovery_set_at": null})
	_check(not Account.needs_username and not Account.must_change_pw and not Account.has_password,
		"ohne Passwort: Pflichtfenster ginge auf")
	var persist_before: bool = Account._persist
	Account._persist = true
	Account._save()
	Account.has_password = true
	Account._load()
	_check(not Account.has_password and not Account.needs_username, "ohne Passwort: nach dem Neustart vergessen")
	var all := Account._read_file()
	all[Account.base_url].erase("has_password")
	var file := FileAccess.open(Account.PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(all))
	file.close()
	Account._load()
	_check(Account.has_password, "alte konto.json: gilt nicht als Konto mit Passwort")
	Account._persist = persist_before
	Account.has_password = false
	var settings := AccountSettings.new()
	add_child(settings)
	await _frames(2)
	_check(_find(settings, "NewCode") == null and not _texts(settings).contains("Passwort"),
		"ohne Passwort: Einstellungen verlangen eines")
	settings._build_delete()
	await _frames(2)
	var field: LineEdit = _find(settings, "DeletePassword")
	_check(field != null and not field.visible and _texts(settings).contains("00000000000099cd"),
		"ohne Passwort: Löschen verlangt eines")
	Account._take_account({"username": "Max_99", "display_name": "Max"}) # älterer Dienst
	_check(Account.has_password, "älterer Dienst: gilt nicht als Konto mit Passwort")
	settings._build_delete()
	await _frames(2)
	field = _find(settings, "DeletePassword")
	_check(field != null and field.visible, "mit Passwort: Löschen fragt nicht danach")
	settings.queue_free()
	await _frames(1)
	_reset_account()


# --- Gegen einen echten Testdienst ---------------------------------------------------------------

func _test_online() -> void:
	_reset_account()
	var suffix := Crypto.new().generate_random_bytes(4).hex_encode()
	var user := "k" + suffix
	var r: Dictionary = await Account.register(user, "Konto " + suffix.left(4), "geheim123")
	_check(r.ok, "Registrieren: " + String(r.message))
	var code := Account.last_recovery_code
	_check(code.length() == 19 and Account.username == user and Account.player_id.length() == 16
		and not Account.needs_username and Account.account_number == "", "Registrieren: Stand falsch")
	await Account.logout()
	r = await Account.login(user.to_upper(), "geheim123")
	_check(r.ok and Account.username == user, "Anmelden mit anderer Schreibweise: " + String(r.message))
	await Account.logout()
	r = await Account.login(user, "falsch123")
	_check(not r.ok and r.message.contains("Benutzername"), "falsches Passwort: " + String(r.message))
	r = await Account.recover(user, code, "neuesPasswort")
	_check(r.ok and Account.last_recovery_code != "" and Account.last_recovery_code != code,
		"Wiederherstellen: " + String(r.message))
	r = await Account.new_recovery_code("neuesPasswort")
	_check(r.ok and Account.recovery_set_at > 0, "neuer Code: " + String(r.message))
	await Account.logout()
	# Altkonto wie aus 3.0 (Registrieren ohne Benutzernamen), dann über das Fenster anmelden
	r = await Account._request(HTTPClient.METHOD_POST, "/v1/register",
		{"display_name": "Alt " + suffix.left(4), "password": "geheim123"}, false)
	_check(r.ok and String(r.data.get("account_number", "")).length() == 16, "3.0-Registrieren: " + String(r.message))
	var number := String(r.data.get("account_number_display", ""))
	_reset_account()
	var panel := await _panel()
	(_find(panel, "Username") as LineEdit).text = number
	(_find(panel, "Password") as LineEdit).text = "geheim123"
	await panel._do_login(number, "geheim123")
	await _frames(2)
	_check(Account.needs_username and _find(panel, "SaveUsername") != null, "Altkonto: Pflichtfenster fehlt")
	await _frames(30) # Vorschlag kommt vom Dienst
	for i in 100:
		var field: LineEdit = _find(panel, "Username")
		if field.text != "":
			break
		await get_tree().create_timer(0.05).timeout
	var field: LineEdit = _find(panel, "Username")
	_check(field.text.begins_with("Alt_"), "Vorschlag fehlt: " + field.text)
	var finished := [false]
	panel.finished.connect(func() -> void: finished[0] = true)
	await panel._do_choose_username("a" + suffix)
	_check(finished[0] and Account.username == "a" + suffix and not Account.needs_username
		and Account.account_number == "", "Benutzername wählen fehlgeschlagen")
	await Account.logout()
	# Die alte Nummer ist der Wiederherstellungscode
	r = await Account.recover("a" + suffix, number, "drittesPasswort")
	_check(r.ok, "alte Nummer als Code: " + String(r.message))
	await Account.logout()
