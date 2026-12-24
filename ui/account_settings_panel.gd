extends CenterContainer
## Einstellungen → Konto (docs/plan-konten.md, Etappe 3; docs/konzepte/login-benutzername-passwort.md):
## Benutzername (nur lesen), Wiederherstellungscode neu erzeugen (Passwort nötig; der Code selbst ist nicht
## mehr abrufbar), Anzeigenamen ändern (1× pro Woche), Passwort ändern, Abmelden, Konto löschen.
## Konten ohne Passwort (Account.has_password) sehen nur, was ohne eines geht.

const AccountPanel := preload("res://ui/account_panel.gd")
const MenuPad := preload("res://ui/menu_pad.gd")

signal closed

const ERROR_COLOR := Color(1.0, 0.5, 0.5)
const OK_COLOR := Color(0.55, 1.0, 0.7)

var _box: VBoxContainer
var _status: Label
var _busy := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	MenuPad.window(self)
	var dim := ColorRect.new()
	PartyTheme.make_glass(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(PartyTheme.behind(dim, self))
	var panel := PanelContainer.new()
	PartyTheme.window(panel)
	add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(margin)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	_box.custom_minimum_size = Vector2(520, 0)
	margin.add_child(_box)
	_build()


func _build() -> void:
	for child in _box.get_children():
		_box.remove_child(child) # sofort weg: neue Knoten behalten ihre Namen
		child.queue_free()
	var title := Label.new()
	title.text = "Konto"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PartyTheme.make_title(title, 32)
	_box.add_child(title)
	# Benutzername
	_box.add_child(_section("Benutzername"))
	var user := Label.new()
	user.name = "Username"
	user.text = Account.username if Account.username != "" else "(noch keiner)"
	if Account.username != "":
		Loc.raw(user)
	user.add_theme_font_size_override("font_size", 22)
	user.add_theme_color_override("font_color", OK_COLOR)
	_box.add_child(user)
	_box.add_child(_hint("Zum Anmelden. Sieht nur du; ändern kann ihn nur der Admin."))
	# Wiederherstellungscode (setzt ein Passwort neu, Konten ohne Passwort brauchen keinen)
	if Account.has_password:
		_box.add_child(_section("Wiederherstellungscode"))
		var code_box := VBoxContainer.new()
		code_box.name = "CodeBox"
		code_box.add_theme_constant_override("separation", 8)
		_box.add_child(code_box)
		_build_code_section(code_box)
	# Name
	_box.add_child(_section("Anzeigename (1× pro Woche änderbar)"))
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	_box.add_child(name_row)
	var name_edit := _edit("Name")
	name_edit.text = Account.display_name
	name_edit.max_length = 16
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(name_edit)
	var rename := Button.new()
	rename.text = "Ändern"
	rename.pressed.connect(func() -> void: _do_rename(name_edit.text))
	name_row.add_child(rename)
	if Account.has_password:
		_build_password_section()
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(_status)
	# Unten: Abmelden, Löschen, Fertig
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_box.add_child(row)
	var logout := Button.new()
	logout.text = "Abmelden"
	logout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	logout.pressed.connect(_do_logout)
	row.add_child(logout)
	var delete := Button.new()
	delete.text = "Konto löschen …"
	delete.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	delete.add_theme_color_override("font_color", ERROR_COLOR)
	delete.pressed.connect(_build_delete, CONNECT_DEFERRED) # nicht mitten im eigenen Signal abbauen
	row.add_child(delete)
	var close := Button.new()
	close.text = "Fertig"
	close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close.pressed.connect(_close)
	row.add_child(close)
	close.grab_focus.call_deferred()


func _build_password_section() -> void:
	_box.add_child(_section("Passwort ändern"))
	var old := _edit("Bisheriges Passwort", true)
	_box.add_child(old)
	var new_row := HBoxContainer.new()
	new_row.add_theme_constant_override("separation", 8)
	_box.add_child(new_row)
	var pw := _edit("Neues Passwort", true)
	pw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_row.add_child(pw)
	var pw2 := _edit("Wiederholen", true)
	pw2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_row.add_child(pw2)
	var change := Button.new()
	change.text = "Passwort ändern"
	change.pressed.connect(func() -> void: _do_password(old.text, pw.text, pw2.text))
	_box.add_child(change)


## Stand des Codes und „Neuen erzeugen“ (mit Passwort). Ein frisch erzeugter Code steht einmal hier.
func _build_code_section(code_box: VBoxContainer) -> void:
	for child in code_box.get_children():
		code_box.remove_child(child) # sofort weg: neue Knoten behalten ihre Namen
		child.queue_free()
	if Account.last_recovery_code != "":
		var code := Label.new()
		code.name = "CodeLabel"
		code.text = Account.last_recovery_code
		code.add_theme_font_size_override("font_size", 22)
		code.add_theme_color_override("font_color", OK_COLOR)
		code_box.add_child(code)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		code_box.add_child(row)
		var shown := Account.last_recovery_code
		var copy := Button.new()
		copy.text = "Kopieren"
		copy.pressed.connect(func() -> void:
			DisplayServer.clipboard_set(shown)
			_ok("Code kopiert."))
		row.add_child(copy)
		var save := Button.new()
		save.text = "Als Datei speichern"
		save.pressed.connect(func() -> void:
			AccountPanel.save_code_dialog(self, shown, func() -> void: _ok("Code gespeichert.")))
		row.add_child(save)
		code_box.add_child(_hint("Wird nur jetzt angezeigt. Der alte Code gilt nicht mehr."))
		Account.last_recovery_code = "" # einmal gezeigt
		return
	var since := tr("erzeugt am %s") % Time.get_date_string_from_unix_time(Account.recovery_set_at) \
			if Account.recovery_set_at > 0 else tr("vorhanden")
	if Account.needs_username and Account.account_number_display != "":
		since = tr("deine bisherige Kontonummer %s") % Account.account_number_display
	code_box.add_child(_hint(tr("Code: %s. Damit setzt du im Anmeldefenster („Passwort vergessen?“) ein neues "
		+ "Passwort. Anzeigen lässt er sich nicht mehr, nur neu erzeugen.") % since))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	code_box.add_child(row)
	var password := _edit("Passwort", true)
	password.name = "CodePassword"
	password.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(password)
	var renew := Button.new()
	renew.name = "NewCode"
	renew.text = "Neuen Code erzeugen"
	renew.pressed.connect(func() -> void: _do_new_code(password.text, code_box))
	row.add_child(renew)
	password.text_submitted.connect(func(_t: String) -> void: _do_new_code(password.text, code_box))


## Bestätigung fürs Löschen: Passwort noch einmal eingeben (Konten ohne Passwort: der Dienst verlangt eine
## frische Anmeldung).
func _build_delete() -> void:
	for child in _box.get_children():
		_box.remove_child(child) # sofort weg: neue Knoten behalten ihre Namen
		child.queue_free()
	var title := Label.new()
	title.text = "Konto endgültig löschen?"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PartyTheme.make_title(title, 30)
	title.add_theme_color_override("font_color", ERROR_COLOR)
	_box.add_child(title)
	var text := Label.new()
	text.text = tr("Dein Konto %s (%s) wird gelöscht, mit allem Fortschritt, allen Freischaltungen und Münzen. "
		+ "Das lässt sich nicht rückgängig machen. Dein Anzeigename wird sofort wieder frei, der Benutzername nach 30 Tagen.") % [Account.display_name,
		Account.username if Account.username != "" else Account.player_id]
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(text)
	var password := _edit("Passwort zur Bestätigung", true)
	password.name = "DeletePassword"
	password.visible = Account.has_password
	_box.add_child(password)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(_status)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_box.add_child(row)
	var back := Button.new()
	back.text = "Zurück"
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back.pressed.connect(_build, CONNECT_DEFERRED)
	row.add_child(back)
	var really := Button.new()
	really.text = "Endgültig löschen"
	really.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	really.add_theme_color_override("font_color", ERROR_COLOR)
	really.pressed.connect(func() -> void: _do_delete(password.text))
	row.add_child(really)
	if Account.has_password:
		password.grab_focus.call_deferred()
	else:
		back.grab_focus.call_deferred()


# --- Aktionen -----------------------------------------------------------------------------------

func _do_rename(new_name: String) -> void:
	if _busy or new_name.strip_edges() == Account.display_name:
		return
	_busy = true
	var r: Dictionary = await Account.rename(new_name)
	_busy = false
	if r.ok:
		_ok(tr("Name geändert: %s") % Account.display_name)
	else:
		_error(r.message)


func _do_new_code(password: String, code_box: VBoxContainer) -> void:
	if _busy:
		return
	_busy = true
	var r: Dictionary = await Account.new_recovery_code(password)
	_busy = false
	if r.ok:
		_build_code_section(code_box)
		_ok("Neuer Code erzeugt.")
	else:
		_error(r.message)


func _do_password(old: String, password: String, repeat: String) -> void:
	if _busy:
		return
	if password != repeat:
		_error("Die neuen Passwörter sind nicht gleich.")
		return
	_busy = true
	var r: Dictionary = await Account.change_password(old, password)
	_busy = false
	if r.ok:
		_ok("Passwort geändert. Andere Geräte sind jetzt abgemeldet.")
	else:
		_error(r.message)


func _do_logout() -> void:
	if _busy:
		return
	_busy = true
	await Account.logout()
	_close()


func _do_delete(password: String) -> void:
	if _busy:
		return
	_busy = true
	var r: Dictionary = await Account.delete_account(password)
	_busy = false
	if r.ok:
		_close()
	else:
		_error(r.message)


# --- Bausteine ----------------------------------------------------------------------------------

func _ok(text: String) -> void:
	_status.text = text
	_status.modulate = OK_COLOR


func _error(text: String) -> void:
	_status.text = text
	_status.modulate = ERROR_COLOR


func _hint(text: String) -> Label:
	var hint := Label.new()
	hint.text = text
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(520, 0)
	hint.modulate = Color(1, 1, 1, 0.55)
	hint.add_theme_font_size_override("font_size", 13)
	return hint


func _section(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 18)
	label.modulate = Color(0.8, 0.85, 1.0)
	return label


func _edit(placeholder: String, secret := false) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = placeholder
	edit.secret = secret
	edit.custom_minimum_size = Vector2(0, 36)
	return edit


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	closed.emit()
	queue_free()
