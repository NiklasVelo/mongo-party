extends CenterContainer
## Anmeldefenster (docs/plan-konten.md, Etappe 3; Benutzername-Login nach
## docs/konzepte/login-benutzername-passwort.md). Liegt über dem Hauptmenü, solange niemand
## angemeldet ist; lässt sich nicht wegklicken (ohne Konto kein Spiel), nur „Beenden“.
## Seiten: Anmelden, Neues Konto, danach einmal der Wiederherstellungscode (Speichern freiwillig),
## „Passwort vergessen“ (Benutzername + Code), und die Pflichtfenster „Neues Passwort“ (nach einem
## Admin-Reset) und „Benutzername wählen“ (Altkonten aus 3.0, angemeldet per Sitzung oder alter Nummer).
## Passwortmanager: Auto-Type (KeePassXC u. a.) tippt `{USERNAME}{TAB}{PASSWORD}{ENTER}`; dafür steht
## der Fokus immer zuerst im Benutzernamen (vorausgefüllt und markiert, wird also überschrieben) und das
## Fenster heißt beim Anmelden WINDOW_TITLE, damit sich ein Eintrag dem Fenster zuordnen lässt.
## Einfügen (Strg+V) geht überall.

signal finished

enum Page { LOGIN, REGISTER, RECOVERY_CODE, NEW_PASSWORD, RECOVER, CHOOSE_USERNAME }

const MenuPad := preload("res://ui/menu_pad.gd")
const TitleFont := preload("res://assets/fonts/title_font.tres")
const ERROR_COLOR := Color(1.0, 0.5, 0.5)
const WINDOW_TITLE := "Mongo Party – Anmelden" # noloc: danach suchen Passwortmanager, in jeder Sprache gleich
const CODE_COLOR := Color(0.55, 1.0, 0.7)
const HINT_ALPHA := 0.55
const CODE_FILE := "mongo-party-wiederherstellungscode.txt"

var _box: VBoxContainer
var _status: Label
var _page := Page.LOGIN
var _busy := false
## Passwort aus dem Login, als „altes“ Passwort für den Pflichtwechsel nach einem Admin-Reset.
var _login_password := ""
var _old_title := ""
## Wohin „Weiter“ auf der Code-Seite führt (nach dem Registrieren: fertig; nach „Passwort vergessen“:
## ggf. noch Benutzername wählen).
var _after_code := Callable()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_old_title = get_window().title
	get_window().title = WINDOW_TITLE
	mouse_filter = Control.MOUSE_FILTER_STOP
	MenuPad.window(self, _go_back)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.08, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PartyTheme.make_glass(dim)
	add_child(PartyTheme.behind(dim, self))
	var panel := PanelContainer.new()
	PartyTheme.window(panel)
	panel.custom_minimum_size = Vector2(460, 0)
	add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	panel.add_child(margin)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	margin.add_child(_box)
	if Account.is_logged_in() and Account.must_change_pw:
		_show(Page.NEW_PASSWORD)
	elif Account.is_logged_in() and Account.needs_username:
		_show(Page.CHOOSE_USERNAME)
	else:
		_show(Page.LOGIN)


func _exit_tree() -> void:
	get_window().title = _old_title


func _show(page: Page) -> void:
	_page = page
	for child in _box.get_children():
		_box.remove_child(child) # sofort weg: neue Knoten behalten ihre Namen
		child.queue_free()
	var title := Label.new()
	title.text = "Mongo Party"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", TitleFont)
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color(1.0, 0.82, 0.2))
	title.add_theme_color_override("font_outline_color", Color(0.16, 0.05, 0.3))
	title.add_theme_constant_override("outline_size", 10)
	_box.add_child(title)
	if page == Page.LOGIN or page == Page.REGISTER:
		_add_tabs(page)
	match page:
		Page.LOGIN: _build_login()
		Page.REGISTER: _build_register()
		Page.RECOVERY_CODE: _build_recovery_code()
		Page.NEW_PASSWORD: _build_new_password()
		Page.RECOVER: _build_recover()
		Page.CHOOSE_USERNAME: _build_choose_username()
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.custom_minimum_size = Vector2(400, 0)
	_box.add_child(_status)
	if page != Page.RECOVERY_CODE:
		var quit := Button.new()
		quit.text = "Beenden"
		quit.flat = true
		quit.name = "Quit"
		quit.pressed.connect(func() -> void: get_tree().quit())
		_box.add_child(quit)


## B am Controller: zurück zum Anmelden, dort auf „Beenden“ (wegklicken lässt sich das Fenster nicht).
func _go_back() -> void:
	if _page in [Page.REGISTER, Page.RECOVER]:
		_show(Page.LOGIN)
	elif _box.has_node("Quit"):
		_box.get_node("Quit").grab_focus()


func _add_tabs(active: Page) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_box.add_child(row)
	for entry: Array in [[Page.LOGIN, "Anmelden"], [Page.REGISTER, "Neues Konto"]]: # loc
		var tab := Button.new()
		tab.text = entry[1]
		tab.toggle_mode = true
		tab.button_pressed = entry[0] == active
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(_show.bind(entry[0]), CONNECT_DEFERRED) # nicht mitten im eigenen Signal abbauen
		row.add_child(tab)


func _build_login() -> void:
	_box.add_child(_label("Benutzername"))
	var user := _edit("Benutzername (oder alte Kontonummer)")
	user.name = "Username"
	user.max_length = 40
	user.select_all_on_focus = true # Auto-Type überschreibt den vorausgefüllten Namen
	if Account.username != "":
		user.text = Account.username # zuletzt benutzt
	elif Account.account_number_display != "":
		user.text = Account.account_number_display # Altkonto, noch ohne Benutzernamen
	_box.add_child(user)
	_box.add_child(_label("Passwort"))
	var password := _edit("Passwort", true)
	password.name = "Password"
	_box.add_child(password)
	var go := _primary("Anmelden")
	_box.add_child(go)
	_chain_focus([user, password, go])
	var submit := func() -> void: _do_login(user.text, password.text)
	go.pressed.connect(submit)
	password.text_submitted.connect(func(_t: String) -> void: submit.call())
	user.text_submitted.connect(func(_t: String) -> void: password.grab_focus())
	var forgot := Button.new()
	forgot.name = "Forgot"
	forgot.text = "Passwort vergessen?"
	forgot.flat = true
	MenuPad.reach(forgot) # nicht in der Tab-Kette (Auto-Type)
	forgot.pressed.connect(_show.bind(Page.RECOVER), CONNECT_DEFERRED)
	_box.add_child(forgot)
	_box.add_child(_hint("Noch mit Kontonummer unterwegs? Gib sie statt des Benutzernamens ein, "
		+ "danach wählst du einmal einen Benutzernamen."))
	_box.add_child(_hint(tr("Passwortmanager: Benutzername und Passwort speichern. "
		+ "Auto-Type und Einfügen (Strg+V) funktionieren, Fenstertitel „%s“.") % WINDOW_TITLE))
	user.grab_focus.call_deferred()


func _build_register() -> void:
	_box.add_child(_label("Benutzername (zum Anmelden, sieht nur du)"))
	var user := _edit("3 bis 20 Zeichen: a–z, 0–9, _ . -")
	user.name = "Username"
	user.max_length = 20
	_box.add_child(user)
	_box.add_child(_label("Anzeigename (3 bis 16 Zeichen, sehen alle)"))
	var player_name := _edit("Name")
	player_name.name = "DisplayName"
	player_name.max_length = 16
	_box.add_child(player_name)
	# Anzeigename folgt dem Benutzernamen, bis man ihn selbst ändert.
	var touched := [false]
	player_name.text_changed.connect(func(_t: String) -> void: touched[0] = true)
	user.text_changed.connect(func(t: String) -> void:
		if not touched[0]:
			player_name.text = t.left(16))
	_box.add_child(_label("Passwort (mindestens 8 Zeichen)"))
	var password := _edit("Passwort", true)
	_box.add_child(password)
	var repeat := _edit("Passwort wiederholen", true)
	_box.add_child(repeat)
	var go := _primary("Konto anlegen")
	_box.add_child(go)
	_chain_focus([user, player_name, password, repeat, go])
	var submit := func() -> void: _do_register(user.text, player_name.text, password.text, repeat.text)
	go.pressed.connect(submit)
	repeat.text_submitted.connect(func(_t: String) -> void: submit.call())
	user.grab_focus.call_deferred()


## Einmal nach dem Registrieren bzw. Wiederherstellen: der Code. Speichern ist freiwillig.
func _build_recovery_code() -> void:
	var done := _label(tr("Dein Konto ist fertig, %s!") % Account.display_name if _after_code.is_null()
		else "Neues Passwort gespeichert. Du bist angemeldet.")
	done.add_theme_font_size_override("font_size", 20)
	_box.add_child(done)
	if Account.username != "":
		_box.add_child(_label(tr("Benutzername: %s") % Account.username))
	_box.add_child(_label("Dein Wiederherstellungscode:"))
	_add_code_box(Account.last_recovery_code)
	var warn := _label("Mit Benutzername und diesem Code setzt du ein neues Passwort, falls du es vergisst "
		+ "(„Passwort vergessen?“ im Anmeldefenster). Speichern ist freiwillig, aber ohne Code und "
		+ "Passwort kommst du nicht mehr in dein Konto. Der Code wird nur jetzt angezeigt; "
		+ "unter Einstellungen → Konto kannst du jederzeit einen neuen erzeugen.")
	warn.add_theme_color_override("font_color", Color(1.0, 0.8, 0.35))
	_box.add_child(warn)
	var go := _primary("Weiter")
	go.name = "Continue"
	go.pressed.connect(func() -> void:
		Account.last_recovery_code = "" # einmal gezeigt
		if _after_code.is_null():
			_finish()
		else:
			_after_code.call())
	_box.add_child(go)
	go.grab_focus.call_deferred()


func _build_recover() -> void:
	_box.add_child(_label("Passwort vergessen"))
	_box.add_child(_hint("Mit deinem Wiederherstellungscode setzt du ein neues Passwort. Alle anderen "
		+ "Geräte werden abgemeldet, und du bekommst einen neuen Code."))
	_box.add_child(_label("Benutzername"))
	var user := _edit("Leer lassen, wenn du noch keinen hast")
	user.name = "Username"
	user.max_length = 40
	user.text = Account.username
	_box.add_child(user)
	_box.add_child(_label("Wiederherstellungscode (oder alte Kontonummer)"))
	var code := _edit("XXXX-XXXX-XXXX-XXXX")
	code.name = "Code"
	code.max_length = 40
	_box.add_child(code)
	_box.add_child(_label("Neues Passwort (mindestens 8 Zeichen)"))
	var password := _edit("Neues Passwort", true)
	_box.add_child(password)
	var repeat := _edit("Neues Passwort wiederholen", true)
	_box.add_child(repeat)
	var go := _primary("Passwort neu setzen")
	_box.add_child(go)
	var back := Button.new()
	back.text = "Zurück zum Anmelden"
	back.flat = true
	back.pressed.connect(_show.bind(Page.LOGIN), CONNECT_DEFERRED)
	_box.add_child(back)
	_chain_focus([user, code, password, repeat, go])
	var submit := func() -> void: _do_recover(user.text, code.text, password.text, repeat.text)
	go.pressed.connect(submit)
	repeat.text_submitted.connect(func(_t: String) -> void: submit.call())
	(code if user.text != "" else user).grab_focus.call_deferred()


## Pflichtfenster für Altkonten: Benutzernamen wählen. Zeigt dazu den Code (alte Nummer oder frisch erzeugt).
func _build_choose_username() -> void:
	var info := _label("Ab jetzt meldest du dich mit Benutzername und Passwort an. "
		+ "Wähle deinen Benutzernamen (sieht nur du, ändern kann ihn danach nur der Admin).")
	_box.add_child(info)
	var user := _edit("3 bis 20 Zeichen: a–z, 0–9, _ . -")
	user.name = "Username"
	user.max_length = 20
	_box.add_child(user)
	var go := _primary("Benutzername speichern")
	go.name = "SaveUsername"
	_box.add_child(go)
	_chain_focus([user, go])
	var submit := func() -> void: _do_choose_username(user.text)
	go.pressed.connect(submit)
	user.text_submitted.connect(func(_t: String) -> void: submit.call())
	user.grab_focus.call_deferred()
	_fill_suggestion(user)
	# Code: frisch erzeugt (nach „Passwort vergessen“) oder die bisherige Kontonummer
	var code_box := VBoxContainer.new()
	code_box.name = "CodeBox"
	code_box.add_theme_constant_override("separation", 8)
	_box.add_child(code_box)
	_fill_code_box(code_box)


func _fill_code_box(code_box: VBoxContainer) -> void:
	for child in code_box.get_children():
		code_box.remove_child(child) # sofort weg: neue Knoten behalten ihre Namen
		child.queue_free()
	if Account.last_recovery_code != "":
		code_box.add_child(_label("Dein Wiederherstellungscode:"))
		_add_code_box(Account.last_recovery_code, code_box)
		code_box.add_child(_hint("Speichern ist freiwillig. Der Code wird nur jetzt angezeigt."))
		return
	if Account.account_number_display != "":
		code_box.add_child(_label("Dein Wiederherstellungscode ist deine bisherige Kontonummer:"))
		_add_code_box(Account.account_number_display, code_box)
		code_box.add_child(_hint("Damit setzt du ein neues Passwort, falls du es vergisst. Die Nummer "
			+ "haben bisher auch Server gesehen: Wer sichergehen will, erzeugt lieber einen neuen Code."))
	else:
		code_box.add_child(_hint("Deinen Wiederherstellungscode (deine bisherige Kontonummer) kennt dieses "
			+ "Spiel nicht mehr. Erzeuge dir am besten einen neuen."))
	var renew := Button.new()
	renew.name = "NewCode"
	renew.text = "Lieber einen neuen Code erzeugen …"
	renew.flat = true
	code_box.add_child(renew)
	var password := _edit("Dein Passwort", true)
	password.name = "CodePassword"
	password.visible = false
	code_box.add_child(password)
	renew.pressed.connect(func() -> void:
		if not password.visible:
			password.visible = true
			renew.text = "Neuen Code erzeugen"
			password.grab_focus()
		else:
			_do_new_code(password.text, code_box))
	password.text_submitted.connect(func(_t: String) -> void: _do_new_code(password.text, code_box))


func _fill_suggestion(user: LineEdit) -> void:
	var r: Dictionary = await Account.username_suggestion()
	if r.ok and is_instance_valid(user) and user.text == "":
		user.text = String(r.data.get("username", ""))
		user.select_all()


func _build_new_password() -> void:
	var info := _label("Dein Passwort wurde vom Admin zurückgesetzt. Bitte wähle jetzt ein eigenes.")
	_box.add_child(info)
	var password := _edit("Neues Passwort (mindestens 8 Zeichen)", true)
	_box.add_child(password)
	var repeat := _edit("Neues Passwort wiederholen", true)
	_box.add_child(repeat)
	var old := _edit("Einmal-Passwort vom Admin", true)
	old.text = _login_password
	old.visible = _login_password == "" # nach Neustart des Spiels kennen wir es nicht mehr
	_box.add_child(old)
	var go := _primary("Passwort speichern")
	_box.add_child(go)
	_chain_focus([password, repeat, old, go] if old.visible else [password, repeat, go])
	repeat.text_submitted.connect(func(_t: String) -> void:
		(old if old.visible else go).grab_focus())
	old.text_submitted.connect(func(_t: String) -> void: go.pressed.emit())
	go.pressed.connect(func() -> void: _do_new_password(old.text, password.text, repeat.text))
	password.grab_focus.call_deferred()


# --- Aktionen -----------------------------------------------------------------------------------

func _do_login(user: String, password: String) -> void:
	if _busy:
		return
	if user.strip_edges() == "" or password == "":
		_error("Bitte Benutzername und Passwort eingeben.")
		return
	_set_busy(true, "Melde an …")
	var r: Dictionary = await Account.login(user, password)
	_set_busy(false)
	if not r.ok:
		_error(r.message)
		return
	_login_password = password
	_after_login()


## Nach dem Anmelden: erst die Pflichtfenster, dann fertig.
func _after_login() -> void:
	if Account.must_change_pw:
		_show(Page.NEW_PASSWORD)
	elif Account.needs_username:
		_show(Page.CHOOSE_USERNAME)
	else:
		_finish()


func _do_register(user: String, player_name: String, password: String, repeat: String) -> void:
	if _busy:
		return
	if user.strip_edges() == "":
		_error("Bitte einen Benutzernamen wählen.")
		return
	if password != repeat:
		_error("Die Passwörter sind nicht gleich.")
		return
	_set_busy(true, "Lege Konto an …")
	var r: Dictionary = await Account.register(user, player_name, password)
	_set_busy(false)
	if not r.ok:
		_error(r.message)
		return
	_after_code = Callable()
	_show(Page.RECOVERY_CODE)


func _do_recover(user: String, code: String, password: String, repeat: String) -> void:
	if _busy:
		return
	if code.strip_edges() == "":
		_error("Bitte den Wiederherstellungscode eingeben.")
		return
	if password != repeat:
		_error("Die Passwörter sind nicht gleich.")
		return
	_set_busy(true, "Prüfe den Code …")
	var r: Dictionary = await Account.recover(user, code, password)
	_set_busy(false)
	if not r.ok:
		_error(r.message)
		return
	_login_password = password
	_after_code = _after_login
	_show(Page.RECOVERY_CODE)


func _do_choose_username(user: String) -> void:
	if _busy:
		return
	if user.strip_edges() == "":
		_error("Bitte einen Benutzernamen wählen.")
		return
	_set_busy(true, "Speichere …")
	var r: Dictionary = await Account.set_username(user)
	_set_busy(false)
	if not r.ok:
		_error(r.message)
		if not Account.is_logged_in():
			_show(Page.LOGIN)
		return
	Account.last_recovery_code = ""
	_finish()


func _do_new_code(password: String, code_box: VBoxContainer) -> void:
	if _busy:
		return
	_set_busy(true, "Erzeuge Code …")
	var r: Dictionary = await Account.new_recovery_code(password)
	_set_busy(false)
	if not r.ok:
		_error(r.message)
		return
	_fill_code_box(code_box)


func _do_new_password(old: String, password: String, repeat: String) -> void:
	if _busy:
		return
	if password != repeat:
		_error("Die Passwörter sind nicht gleich.")
		return
	_set_busy(true, "Speichere …")
	var r: Dictionary = await Account.change_password(old, password)
	_set_busy(false)
	if not r.ok:
		_error(r.message)
		if not Account.is_logged_in():
			_show(Page.LOGIN)
		return
	if Account.needs_username:
		_show(Page.CHOOSE_USERNAME)
	else:
		_finish()


func _finish() -> void:
	finished.emit()
	queue_free()


# --- Code anzeigen, kopieren, speichern --------------------------------------------------------

## Code groß, darunter „Kopieren“ und „Als Datei speichern“.
func _add_code_box(code: String, parent: Control = null) -> void:
	var target: Control = parent if parent != null else _box
	var shown := Label.new()
	shown.name = "CodeLabel"
	shown.text = code
	Loc.raw(shown)
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shown.add_theme_font_override("font", TitleFont)
	shown.add_theme_font_size_override("font_size", 30)
	shown.add_theme_color_override("font_color", CODE_COLOR)
	target.add_child(shown)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	target.add_child(row)
	var copy := Button.new()
	copy.text = "Kopieren"
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(code)
		copy.text = "Kopiert ✓")
	row.add_child(copy)
	var save := Button.new()
	save.text = "Als Datei speichern"
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.pressed.connect(func() -> void: save_code_dialog(self, code, func() -> void: save.text = "Gespeichert ✓"))
	row.add_child(save)


## Speichern-Dialog für den Code (auch von den Einstellungen benutzt). done wird nach dem Schreiben gerufen.
static func save_code_dialog(owner: Node, code: String, done := Callable()) -> void:
	var dialog := FileDialog.new()
	dialog.title = Loc.t("Wiederherstellungscode speichern")
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.use_native_dialog = true
	dialog.filters = PackedStringArray(["*.txt ; " + Loc.t("Textdatei")])
	dialog.current_file = CODE_FILE
	dialog.file_selected.connect(func(path: String) -> void:
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file:
			file.store_string(code_file_text(code))
			file.close()
			if done.is_valid():
				done.call()
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	owner.add_child(dialog)
	dialog.popup_centered_ratio(0.6)


static func code_file_text(code: String) -> String:
	var lines := PackedStringArray([Loc.t("Mongo Party – Wiederherstellungscode"), ""])
	if Account.username != "":
		lines.append(Loc.t("Benutzername: %s") % Account.username)
	lines.append(Loc.t("Code: %s") % code)
	lines.append("")
	lines.append(Loc.t("Passwort vergessen? Im Anmeldefenster auf „Passwort vergessen?“ klicken und\n"
			+ "Benutzername + Code eingeben. Den Code niemandem geben."))
	return "\n".join(lines) + "\n"


# --- Bausteine ----------------------------------------------------------------------------------

func _set_busy(busy: bool, text := "") -> void:
	_busy = busy
	if _status:
		_status.text = text
		_status.modulate = Color.WHITE


func _error(text: String) -> void:
	_status.text = text
	_status.modulate = ERROR_COLOR


func _hint(text: String) -> Label:
	var hint := _label(text)
	hint.modulate = Color(1, 1, 1, HINT_ALPHA)
	hint.add_theme_font_size_override("font_size", 13)
	return hint


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(400, 0)
	return label


func _edit(placeholder: String, secret := false) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = placeholder
	edit.secret = secret
	edit.custom_minimum_size = Vector2(400, 38)
	return edit


## Feste Tab-Reihenfolge (Tab vor, Umschalt+Tab zurück), unabhängig vom Aufbau des Fensters.
func _chain_focus(controls: Array) -> void:
	for i in controls.size():
		var control: Control = controls[i]
		var next: Control = controls[(i + 1) % controls.size()]
		var prev: Control = controls[i - 1]
		control.focus_next = control.get_path_to(next)
		control.focus_previous = control.get_path_to(prev)


func _primary(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 42)
	button.add_theme_font_size_override("font_size", 18)
	return button
