extends VBoxContainer
## Reiter „Mein Server“ der Serverliste: eigene Server anlegen, einstellen, hier starten; Einladungen, Gesperrte und
## Schlüssel haben eigene kleine Fenster (server_own_windows.gd). Alles davon stellt der Konto-Dienst ein, nicht der Server.

signal host_requested(key: String)

const Window_ := preload("res://ui/server_window.gd")
const TextPrompt := preload("res://ui/text_prompt.gd")
const Windows := preload("res://ui/server_own_windows.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const UpnpSwitch := preload("res://ui/upnp_switch.gd")
const ServerRecords := preload("res://core/server_records.gd")
const ACCESS := ["public", "password", "invite"]
const ACCESS_NAMES := ["Öffentlich", "Mit Passwort", "Nur mit Einladung"] # loc

var window: Window_
var servers: Array = []
var selected := 0 # servers.size() = neuer Server
var name_edit: LineEdit
var access_option: OptionButton
var password_edit: LineEdit
var guests_switch: CheckButton
var save_button: Button
var _max := 3
var _password_row: Control
var _guests_row: Control
var _access_hint: Label
var _type_buttons: Array[Button] = []


func _init() -> void:
	add_theme_constant_override("separation", 9)


func _process(_delta: float) -> void:
	for button in _type_buttons:
		button.visible = MenuPad.using


func refresh(select := -1) -> void:
	var r: Dictionary = await Account.my_servers()
	if not is_inside_tree():
		return
	if not r.ok:
		window.say(r.message, true)
		return
	servers = r.data["servers"] if r.data.get("servers") is Array else []
	_max = int(r.data.get("max", 3))
	selected = clampi(select if select >= 0 else selected, 0, servers.size())
	_build()


func _current() -> Dictionary:
	return servers[selected] if selected < servers.size() else {}


func _id() -> String:
	return str(_current().get("server_id", ""))


# --- Aufbau -------------------------------------------------------------------------------------------

func _build() -> void:
	var had_focus := get_viewport().gui_get_focus_owner() != null and is_ancestor_of(get_viewport().gui_get_focus_owner())
	_type_buttons.clear()
	Window_.clear(self)
	var server := _current()
	if not servers.is_empty():
		add_child(_build_picker())
	if server.is_empty():
		add_child(Window_.hint("Lege einen Server an und lass deine Freunde oder alle mitspielen. Er läuft auf diesem PC, solange dein Spiel "
				+ "offen ist, oder dauerhaft auf einem anderen Rechner."))
	else:
		add_child(_state_label(server))
	add_child(_build_form(server))
	if not server.is_empty():
		add_child(_build_actions(server))
	add_child(UpnpSwitch.new())
	add_child(Window_.hint(tr("Im Router muss Port %d (UDP) freigegeben sein. Wer beitritt, erfährt die Internet-Adresse des Servers, "
			+ "bei einem Server zu Hause also deine.") % _port()))
	if had_focus:
		save_button.grab_focus()


## Port aus dem Hauptmenü: dort steht, womit „Hosten“ startet.
func _port() -> int:
	var menu := window.get_parent()
	return menu.host_port() if menu and menu.has_method("host_port") else NetworkManager.DEFAULT_PORT


func _build_picker() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	for i in servers.size() + 1:
		if i == servers.size() and i >= _max:
			break
		var button := Window_.make_button("+ Neuer Server" if i == servers.size() else str(servers[i].get("title", "")), _pick.bind(i))
		if i < servers.size():
			Loc.raw(button)
			button.clip_text = true
			button.custom_minimum_size.x = 220
		button.toggle_mode = true
		button.set_pressed_no_signal(i == selected)
		row.add_child(button)
	return row


func _pick(index: int) -> void:
	selected = index
	window.say("")
	_build.call_deferred() # nicht mitten im eigenen Signal abbauen


func _state_label(server: Dictionary) -> Label:
	var parts: Array[String] = []
	var good := false
	if server.get("hidden") == true:
		parts.append(tr("Von uns ausgeblendet: steht nicht in der Liste"))
	if server.get("online") != true:
		parts.append(tr("läuft gerade nicht"))
	else:
		parts.append(tr("läuft, %d Spieler") % int(server.get("players", 0)))
		match server.get("reachable"):
			true:
				parts.append(tr("von außen erreichbar"))
				good = server.get("hidden") != true
			false: parts.append(tr("von außen nicht erreichbar"))
			_: parts.append(tr("Erreichbarkeit noch nicht geprüft"))
	var label := PartyTheme.text(" · ".join(parts), 16, Window_.GOOD_COLOR if good else PartyTheme.SOFT)
	Loc.raw(label)
	return label


func _build_form(server: Dictionary) -> Control:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 8)
	grid.add_child(_label("Name"))
	name_edit = _field(grid, "Name des Servers", 32, false)
	name_edit.text = str(server.get("title", ""))
	name_edit.placeholder_text = "z. B. Annas Keller"
	grid.add_child(_label("Zugang"))
	var access_row := HBoxContainer.new()
	access_row.add_theme_constant_override("separation", 12)
	grid.add_child(access_row)
	access_option = OptionButton.new()
	for text: String in ACCESS_NAMES:
		access_option.add_item(text)
	access_option.select(maxi(ACCESS.find(server.get("access", "public")), 0))
	access_option.item_selected.connect(func(_i: int) -> void: _show_access())
	access_row.add_child(access_option)
	_access_hint = Window_.hint("")
	_access_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_access_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	access_row.add_child(_access_hint)
	var password_label := _label("Passwort")
	grid.add_child(password_label)
	password_edit = _field(grid, "Server-Passwort", 64, true)
	if server.get("access") == "password":
		password_edit.placeholder_text = "unverändert"
	_password_row = password_edit.get_parent()
	var guests_label := _label("Gäste")
	grid.add_child(guests_label)
	guests_switch = CheckButton.new()
	guests_switch.text = "ohne Konto erlauben (lassen sich nicht sperren)"
	guests_switch.button_pressed = server.get("guests") == true
	grid.add_child(guests_switch)
	_guests_row = guests_switch
	_password_row.visibility_changed.connect(func() -> void: password_label.visible = _password_row.visible)
	_guests_row.visibility_changed.connect(func() -> void: guests_label.visible = _guests_row.visible)
	grid.add_child(Control.new())
	save_button = Window_.make_button("Server anlegen" if server.is_empty() else "Speichern", save, server.is_empty())
	save_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	save_button.custom_minimum_size.x = 220
	grid.add_child(save_button)
	_show_access()
	return grid


func _show_access() -> void:
	var access: String = ACCESS[access_option.selected]
	_password_row.visible = access == "password"
	_guests_row.visible = access == "public"
	_access_hint.text = { "public": "Jeder mit Konto kann beitreten.", "password": "Steht in der Liste, hinein geht es mit Passwort oder Einladung.",
			"invite": "Steht nicht in der Liste." }[access] # loc


func _label(text: String) -> Label:
	var label := PartyTheme.text(text, 17, Color.WHITE)
	label.custom_minimum_size.x = 90
	return label


## Textfeld; mit dem Controller daneben ein Knopf, der die Bildschirmtastatur öffnet.
func _field(grid: Control, title: String, limit: int, secret: bool) -> LineEdit:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	grid.add_child(row)
	var edit := LineEdit.new()
	edit.max_length = limit
	edit.secret = secret
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(edit)
	var type := Window_.make_button("Tippen …", func() -> void:
		window.open_over(TextPrompt.make(title, "", limit, func(text: String) -> void: edit.text = text, edit.text, secret)))
	type.visible = MenuPad.using
	row.add_child(type)
	_type_buttons.append(type)
	return edit


func _build_actions(server: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var start := Window_.make_button("Hier starten", start_here, true)
	start.disabled = server.get("online") == true
	row.add_child(start)
	for entry: Array in [["Einladungen …", Windows.Invites], ["Gesperrte …", Windows.Bans], ["Schlüssel …", Windows.Key]]: # loc
		row.add_child(Window_.make_button(entry[0], func() -> void:
			var sub: Control = entry[1].new()
			sub.server_id = _id()
			sub.closed.connect(func() -> void: refresh())
			window.open_over(sub)))
	row.add_child(Window_.make_sure_button("Löschen", "Wirklich löschen?", _delete))
	for button: Button in row.get_children():
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return row


# --- Ablauf -------------------------------------------------------------------------------------------

func save() -> void:
	var settings := { "title": name_edit.text, "access": ACCESS[access_option.selected], "guests": guests_switch.button_pressed }
	if password_edit.text != "" and settings["access"] == "password":
		settings["password"] = password_edit.text
	save_button.disabled = true
	var is_new := _current().is_empty()
	var index := selected
	var r: Dictionary = await Account.create_server(settings) if is_new else await Account.update_server(_id(), settings)
	if not is_inside_tree():
		return
	save_button.disabled = false
	if window.check(r, "Server angelegt. Mit „Hier starten“ geht es los." if is_new else "Gespeichert."):
		refresh(index)


func _delete() -> void:
	var id := _id()
	if window.check(await Account.delete_server(id), "Server gelöscht."):
		ServerRecords.forget(id)
		refresh(0)


func start_here() -> void:
	var key := Account.hosted_key(_id())
	if key == "":
		window.say("Der Schlüssel dieses Servers liegt nicht auf diesem PC. Unter „Schlüssel …“ kannst du ihn erneuern.", true)
		return
	host_requested.emit(key)
