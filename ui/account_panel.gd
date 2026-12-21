extends CenterContainer
## Anmeldefenster (docs/plan-konten.md, Etappe 3). Liegt über dem Hauptmenü, solange niemand
## angemeldet ist; lässt sich nicht wegklicken (ohne Konto kein Spiel), nur „Beenden“.
## Seiten: Anmelden, Neues Konto, danach die Kontonummer zum Notieren, und nach einem
## Admin-Reset das Pflichtfenster „Neues Passwort“.
## Passwortmanager: Kontonummer gilt als Benutzername. Auto-Type (KeePassXC u. a.) tippt
## `{USERNAME}{TAB}{PASSWORD}{ENTER}`; dafür steht der Fokus immer zuerst in der Kontonummer
## (vorausgefüllt und markiert, wird also überschrieben) und das Fenster heißt beim Anmelden
## WINDOW_TITLE, damit sich ein Eintrag dem Fenster zuordnen lässt. Einfügen (Strg+V) geht überall.

signal finished

enum Page { LOGIN, REGISTER, NUMBER, NEW_PASSWORD }

const TitleFont := preload("res://assets/fonts/LuckiestGuy-Regular.ttf")
const ERROR_COLOR := Color(1.0, 0.5, 0.5)
const WINDOW_TITLE := "Mongo Party – Anmelden"

var _box: VBoxContainer
var _status: Label
var _page := Page.LOGIN
var _busy := false
## Passwort aus dem Login, als „altes“ Passwort für den Pflichtwechsel nach einem Admin-Reset.
var _login_password := ""
var _old_title := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_old_title = get_window().title
	get_window().title = WINDOW_TITLE
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.08, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.13, 0.17, 1.0)
	style.set_corner_radius_all(12)
	style.border_color = Color(1, 1, 1, 0.12)
	style.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", style)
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
	else:
		_show(Page.LOGIN)


func _exit_tree() -> void:
	get_window().title = _old_title


func _show(page: Page) -> void:
	_page = page
	for child in _box.get_children():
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
		Page.NUMBER: _build_number()
		Page.NEW_PASSWORD: _build_new_password()
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.custom_minimum_size = Vector2(400, 0)
	_box.add_child(_status)
	if page != Page.NUMBER:
		var quit := Button.new()
		quit.text = "Beenden"
		quit.flat = true
		quit.pressed.connect(func() -> void: get_tree().quit())
		_box.add_child(quit)


func _add_tabs(active: Page) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_box.add_child(row)
	for entry: Array in [[Page.LOGIN, "Anmelden"], [Page.REGISTER, "Neues Konto"]]:
		var tab := Button.new()
		tab.text = entry[1]
		tab.toggle_mode = true
		tab.button_pressed = entry[0] == active
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(_show.bind(entry[0]))
		row.add_child(tab)


func _build_login() -> void:
	_box.add_child(_label("Kontonummer"))
	var number := _edit("1234 5678 9012 3456")
	number.name = "Number"
	number.max_length = 40
	number.select_all_on_focus = true # Auto-Type überschreibt die vorausgefüllte Nummer
	if Account.account_number_display != "":
		number.text = Account.account_number_display # zuletzt benutzt
	_box.add_child(number)
	_box.add_child(_label("Passwort"))
	var password := _edit("Passwort", true)
	password.name = "Password"
	_box.add_child(password)
	var go := _primary("Anmelden")
	_box.add_child(go)
	_chain_focus([number, password, go])
	var submit := func() -> void: _do_login(number.text, password.text)
	go.pressed.connect(submit)
	password.text_submitted.connect(func(_t: String) -> void: submit.call())
	number.text_submitted.connect(func(_t: String) -> void: password.grab_focus())
	var hint := _label("Passwort vergessen? Melde dich beim Admin, er setzt es zurück.")
	hint.modulate = Color(1, 1, 1, 0.55)
	hint.add_theme_font_size_override("font_size", 13)
	_box.add_child(hint)
	var manager := _label("Passwortmanager: Kontonummer als Benutzername speichern. "
		+ "Auto-Type und Einfügen (Strg+V) funktionieren, Fenstertitel „%s“." % WINDOW_TITLE)
	manager.modulate = Color(1, 1, 1, 0.55)
	manager.add_theme_font_size_override("font_size", 13)
	_box.add_child(manager)
	number.grab_focus.call_deferred()


func _build_register() -> void:
	_box.add_child(_label("Anzeigename (3 bis 16 Zeichen, sehen alle)"))
	var player_name := _edit("Name")
	player_name.max_length = 16
	_box.add_child(player_name)
	_box.add_child(_label("Passwort (mindestens 8 Zeichen)"))
	var password := _edit("Passwort", true)
	_box.add_child(password)
	var repeat := _edit("Passwort wiederholen", true)
	_box.add_child(repeat)
	var go := _primary("Konto anlegen")
	_box.add_child(go)
	_chain_focus([player_name, password, repeat, go])
	var submit := func() -> void: _do_register(player_name.text, password.text, repeat.text)
	go.pressed.connect(submit)
	repeat.text_submitted.connect(func(_t: String) -> void: submit.call())
	player_name.grab_focus.call_deferred()


func _build_number() -> void:
	var done := _label("Dein Konto ist fertig, %s!" % Account.display_name)
	done.add_theme_font_size_override("font_size", 20)
	_box.add_child(done)
	_box.add_child(_label("Deine Kontonummer:"))
	var number := Label.new()
	number.text = Account.account_number_display
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.add_theme_font_override("font", TitleFont)
	number.add_theme_font_size_override("font_size", 34)
	number.add_theme_color_override("font_color", Color(0.55, 1.0, 0.7))
	_box.add_child(number)
	var copy := Button.new()
	copy.text = "Kopieren"
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(Account.account_number)
		copy.text = "Kopiert ✓")
	_box.add_child(copy)
	var warn := _label("Notiere dir die Nummer! Ohne sie kommst du nicht mehr in dein Konto. "
		+ "Im Passwortmanager gehört sie ins Feld Benutzername. "
		+ "Du findest sie später auch unter Einstellungen → Konto.")
	warn.add_theme_color_override("font_color", Color(1.0, 0.8, 0.35))
	_box.add_child(warn)
	var noted := CheckBox.new()
	noted.text = "Ich habe die Nummer notiert"
	_box.add_child(noted)
	var go := _primary("Weiter")
	go.disabled = true
	noted.toggled.connect(func(on: bool) -> void: go.disabled = not on)
	go.pressed.connect(_finish)
	_box.add_child(go)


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

func _do_login(number: String, password: String) -> void:
	if _busy:
		return
	if number.strip_edges() == "" or password == "":
		_error("Bitte Kontonummer und Passwort eingeben.")
		return
	_set_busy(true, "Melde an …")
	var r: Dictionary = await Account.login(number, password)
	_set_busy(false)
	if not r.ok:
		_error(r.message)
		return
	_login_password = password
	if Account.must_change_pw:
		_show(Page.NEW_PASSWORD)
	else:
		_finish()


func _do_register(player_name: String, password: String, repeat: String) -> void:
	if _busy:
		return
	if password != repeat:
		_error("Die Passwörter sind nicht gleich.")
		return
	_set_busy(true, "Lege Konto an …")
	var r: Dictionary = await Account.register(player_name, password)
	_set_busy(false)
	if not r.ok:
		_error(r.message)
		return
	_show(Page.NUMBER)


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
	_finish()


func _finish() -> void:
	finished.emit()
	queue_free()


# --- Bausteine ----------------------------------------------------------------------------------

func _set_busy(busy: bool, text := "") -> void:
	_busy = busy
	if _status:
		_status.text = text
		_status.modulate = Color.WHITE


func _error(text: String) -> void:
	_status.text = text
	_status.modulate = ERROR_COLOR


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
