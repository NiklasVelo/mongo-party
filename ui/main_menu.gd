extends Control
## Hauptmenü: Name, IP und Port eingeben, dann beitreten oder hosten.
## Etappe 7b (docs/plan-konten.md): gleicher Aufbau wie die Lobby. Oben die Reiterleiste
## (Spielen · Spind · Shop · Battle Pass), links das Menüfeld, rechts die eigene Figur groß.

const CmdLine := preload("res://core/cmdline.gd")
const SETTINGS_PATH := "user://settings.cfg"
const SettingsPanel := preload("res://ui/settings_panel.gd")
const Wardrobe := preload("res://ui/wardrobe.gd")
const BattlePassButton := preload("res://ui/battle_pass_button.gd")
const CoinDisplay := preload("res://ui/coin_display.gd")
const BattlePassPanel := preload("res://ui/battle_pass_panel.gd")
const AccountPanel := preload("res://ui/account_panel.gd")
const ShopPanel := preload("res://ui/shop_panel.gd")
const HubBar := preload("res://ui/hub_bar.gd")
const PrivateRoundPanel := preload("res://ui/private_round_panel.gd")
const ServerListPanel := preload("res://ui/server_list_panel.gd")
const TextPrompt := preload("res://ui/text_prompt.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const UpnpSwitch := preload("res://ui/upnp_switch.gd")
const OverallPanel := preload("res://ui/overall_panel.gd")
const PlayerColors := preload("res://core/player_colors.gd")

@onready var _name_edit: LineEdit = %NameEdit
@onready var _ip_edit: LineEdit = %IpEdit
@onready var _port_spin: SpinBox = %PortSpin
@onready var _join_button: Button = %JoinButton
@onready var _host_button: Button = %HostButton
@onready var _cancel_button: Button = %CancelButton
@onready var _quit_button: Button = %QuitButton
@onready var _status_label: Label = %StatusLabel
var _version_label: Label
var _coin_display: Control
var _bar: HubBar
var _background: PartyBackground
## Mit Konto: Anzeigename statt Namensfeld (das Namensfeld haben nur Testbots ohne Konto).
var _account_label: Label
var _account_panel: Control
## „Private Runde …“, nur zu sehen, wenn unser Server gerade welche anbietet
var _private_button: Button
## „Serverliste …“, nur zu sehen, wenn der Dienst sie eingeschaltet hat (docs/serverliste.md)
var _servers_button: Button
var _overall_button: Button


func _ready() -> void:
	# Lebendige Partybühne als Hintergrund (wie Lobby und Ladescreen)
	var background := PartyBackground.new()
	_background = background
	background.lineup_offset = Vector3(2.4, 0, 0) # Figur rechts, Menüfeld links
	add_child(background)
	move_child(background, 0)
	_join_button.pressed.connect(_on_join_pressed)
	_host_button.pressed.connect(_on_host_pressed)
	_cancel_button.pressed.connect(_on_cancel_pressed)
	_quit_button.pressed.connect(func() -> void: get_tree().quit())
	# Reiterleiste statt Knöpfen (Einstellungen und Beenden sitzen rechts in der Leiste)
	_quit_button.visible = false
	var center: Control = $Center
	center.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	center.offset_left = 40
	center.offset_right = 40 + 470
	center.offset_top = HubBar.HEIGHT
	_bar = HubBar.new("Spielen", "Beenden") # loc
	_bar.home_nodes = [center]
	_bar.settings_pressed.connect(func() -> void: add_child(SettingsPanel.new()))
	_bar.exit_pressed.connect(func() -> void: get_tree().quit())
	_bar.tab_changed.connect(_on_tab_changed)
	add_child(_bar)
	MenuPad.page(self, func() -> void:
		if _cancel_button.visible:
			_on_cancel_pressed()
		else:
			_bar.go_back())
	MenuPad.first(_join_button)
	_coin_display = _bar
	CosmeticProgress.changed.connect(_show_self)
	Account.account_changed.connect(_show_self)
	_show_self()
	if CmdLine.has_flag("open-battle-pass"): # nur zum Testen
		_bar.select.call_deferred("pass")
	if CmdLine.has_flag("open-wardrobe"): # nur zum Testen
		_bar.select.call_deferred("spind")
	if CmdLine.has_flag("open-shop") and Account.enabled(): # nur zum Testen
		_open_shop.call_deferred()
	if CmdLine.has_flag("open-settings"): # nur zum Testen
		add_child(SettingsPanel.new())
	_name_edit.text_submitted.connect(func(_t: String) -> void: _on_join_pressed())
	_name_edit.text_changed.connect(func(_t: String) -> void: _show_self())
	_add_private_button()
	_add_servers_button()
	_add_overall_button()
	$Center/Panel/Margin/VBox/ButtonRow.add_sibling(UpnpSwitch.new())
	_load_settings()
	if Account.enabled():
		_setup_account()
	else:
		_name_edit.grab_focus()
	get_window().title = "Mongo Party (Experimental)" if GameVersion.is_experimental() else "Mongo Party" # noloc
	_add_version_label()
	var title: Label = $Center/Panel/Margin/VBox/Title
	title.add_theme_font_override("font", preload("res://assets/fonts/title_font.tres"))
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", Color(1.0, 0.82, 0.2))
	title.add_theme_color_override("font_outline_color", Color(0.16, 0.05, 0.3))
	title.add_theme_constant_override("outline_size", 14)
	PartyTheme.glow($Center/Panel, PartyTheme.VIOLET, 0.55)
	# Beitreten ist der wichtigste Knopf
	for state: String in ["normal", "hover"]:
		var gold := PartyTheme.box(Color(0.62, 0.4, 0.08) if state == "normal" else Color(0.78, 0.52, 0.12), PartyTheme.GOLD, 2, 10, 12, 8)
		_join_button.add_theme_stylebox_override(state, gold)


## Konten: Namensfeld durch den Anzeigenamen ersetzen; ohne Anmeldung das Anmeldefenster zeigen.
func _setup_account() -> void:
	var name_label: Label = $Center/Panel/Margin/VBox/NameLabel
	name_label.text = "Angemeldet als"
	_name_edit.visible = false
	_account_label = Label.new()
	Loc.raw(_account_label)
	_account_label.add_theme_font_size_override("font_size", 22)
	_account_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.7))
	_name_edit.add_sibling(_account_label)
	Account.account_changed.connect(_update_account_label)
	Account.logged_in.connect(_update_account_label)
	Account.logged_out.connect(_show_account_panel)
	_update_account_label()
	if CmdLine.has_flag("test-account"):
		return # apply_cmdline legt das Testkonto an
	if Account.is_logged_in():
		_refresh_account()
	else:
		_show_account_panel()


func _add_private_button() -> void:
	_private_button = Button.new()
	_private_button.text = "Private Runde …"
	_private_button.visible = false
	_private_button.pressed.connect(func() -> void: open_private_round())
	$Center/Panel/Margin/VBox/ButtonRow.add_sibling(_private_button)
	Account.logged_in.connect(_check_private_rounds)
	_check_private_rounds()


func _check_private_rounds() -> void:
	if not Account.enabled() or not Account.is_logged_in():
		return
	var r: Dictionary = await Account.rounds_status()
	_private_button.visible = r.ok and r.data.get("available") == true
	if r.ok and String(r.data.get("code", "")) != "":
		PrivateRoundPanel.last_code = PrivateRoundPanel.format_code(String(r.data["code"]))


func _add_servers_button() -> void:
	_servers_button = Button.new()
	_servers_button.text = "Serverliste …"
	_servers_button.visible = false
	_servers_button.pressed.connect(func() -> void: open_server_list())
	_private_button.add_sibling(_servers_button)
	Account.logged_in.connect(_check_server_list)
	_check_server_list()


## Die Gesamtrangliste lässt sich auch ohne Anmeldung ansehen.
func _add_overall_button() -> void:
	_overall_button = Button.new()
	_overall_button.text = "Gesamtrangliste …"
	_overall_button.visible = Account.enabled()
	_overall_button.pressed.connect(func() -> void: add_child(OverallPanel.new()))
	_servers_button.add_sibling(_overall_button)


func _check_server_list() -> void:
	if not Account.enabled() or not Account.is_logged_in():
		return
	var r: Dictionary = await Account.fetch_servers()
	_servers_button.visible = r.ok and r.data.get("available") == true


func open_server_list() -> ServerListPanel:
	if not _check_name():
		return null
	var panel := ServerListPanel.new()
	panel.host_requested.connect(func(key: String) -> void:
		Account.use_hosted_key(key)
		_on_host_pressed()
		if NetworkManager.mode != NetworkManager.Mode.HOST:
			Account.use_hosted_key("")
			panel.say(_status_label.text, true))
	add_child(panel)
	return panel


## Mit diesem Port hostet das Menü.
func host_port() -> int:
	return int(_port_spin.value)


func open_private_round() -> PrivateRoundPanel:
	if not _check_name():
		return null
	var panel := PrivateRoundPanel.new()
	add_child(panel)
	return panel


func _refresh_account() -> void:
	var r: Dictionary = await Account.refresh()
	if not r.ok and r.error == "offline":
		show_message(r.message, true)
	elif Account.is_logged_in() and (Account.must_change_pw or Account.needs_username):
		_show_account_panel() # Pflichtfenster: eigenes Passwort bzw. Benutzername wählen


func _update_account_label() -> void:
	if _account_label:
		_account_label.text = Account.display_name


func _show_account_panel() -> void:
	if is_instance_valid(_account_panel):
		return
	_account_panel = AccountPanel.new()
	_account_panel.finished.connect(func() -> void:
		_update_account_label()
		show_message(tr("Willkommen, %s!") % Account.display_name))
	add_child(_account_panel)


func _open_shop() -> void:
	if not Account.is_logged_in():
		_show_account_panel()
		return
	_bar.select("shop")


## Shop nur angemeldet; zurück auf „Spielen“ zeigt die eigene Figur neu (Spind kann sie geändert haben).
func _on_tab_changed(id: String) -> void:
	_background.set_lineup_visible(id == "home")
	if id == "shop" and Account.enabled() and not Account.is_logged_in():
		_bar.select("home")
		_show_account_panel()
	elif id == "home":
		_show_self()


## Eigene Figur auf der Bühne: Wunschfarbe aus dem Spind, Getragenes, Name.
func _show_self() -> void:
	var shown_name := Account.display_name if Account.enabled() and Account.is_logged_in() else _name_edit.text.strip_edges()
	_background.show_self(shown_name, PlayerColors.get_color(PreferredColor.current()), CosmeticProgress.get_equipped())


## Nur den Hintergrund zeigen (Übergang aus der Einleitung), bis reveal() kommt.
func conceal() -> void:
	$Center.modulate.a = 0.0
	_version_label.modulate.a = 0.0
	_coin_display.modulate.a = 0.0


## Menüfeld federnd einblenden.
func reveal() -> void:
	var center: Control = $Center
	center.pivot_offset = center.size / 2.0
	center.scale = Vector2.ONE * 0.85
	var tween := create_tween().set_parallel()
	tween.tween_property(center, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(center, "modulate:a", 1.0, 0.2)
	tween.tween_property(_version_label, "modulate:a", 0.7, 0.4)
	tween.tween_property(_coin_display, "modulate:a", 1.0, 0.4)
	if not Account.enabled():
		_name_edit.grab_focus()


## Spielversion unten rechts
func _add_version_label() -> void:
	var label := Label.new()
	_version_label = label
	label.modulate = Color(1, 1, 1, 0.7)
	_update_version()
	if GameVersion.is_experimental():
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.add_theme_color_override("font_color", Color(1.0, 0.6, 0.2))
	add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)


func _update_version() -> void:
	_version_label.text = tr("Version %s") % GameVersion.current()
	if GameVersion.is_experimental():
		_version_label.text = tr("Experimenteller Build (Entwicklerwerkzeuge an)") + "\n" + _version_label.text


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _version_label:
		_update_version()


func show_message(text: String, is_error: bool = false) -> void:
	_status_label.text = text
	_status_label.modulate = Color(1, 0.5, 0.5) if is_error else Color.WHITE
	_set_busy(false)


## Vom Launcher: --address HOST --port N (nur eintragen, nicht beitreten).
## Entwickler-Abkürzungen: --name X, --join [IP], --join-server ID, --host, --create-round, --join-round CODE
func apply_cmdline() -> void:
	if Account.enabled() and CmdLine.has_flag("test-account") and not Account.is_logged_in():
		# Nur Testläufe: Konto im Testdienst anlegen (Name + Zufallszahl, zufälliges Passwort)
		var test_name := "%s %d" % [CmdLine.get_value("test-account", "Test"), randi() % 1000]
		var crypto := Crypto.new()
		var test_user := "t" + crypto.generate_random_bytes(6).hex_encode()
		var r: Dictionary = await Account.register(test_user, test_name, crypto.generate_random_bytes(12).hex_encode())
		if not r.ok:
			show_message("Testkonto: " + String(r.message), true) # noloc
			return
	if CmdLine.has_flag("name"):
		_name_edit.text = CmdLine.get_value("name")
	if CmdLine.has_flag("address"):
		_ip_edit.text = CmdLine.get_value("address", _ip_edit.text)
	if CmdLine.has_flag("port"):
		_port_spin.value = CmdLine.get_value("port").to_int()
	if CmdLine.has_flag("host"):
		_on_host_pressed()
	elif CmdLine.has_flag("create-round") or CmdLine.has_flag("join-round"):
		var panel := open_private_round()
		if panel and CmdLine.has_flag("join-round"):
			panel.join(CmdLine.get_value("join-round"))
		elif panel:
			panel.create()
	elif CmdLine.has_flag("join-server"):
		_join_server(CmdLine.get_value("join-server"))
	elif CmdLine.has_flag("join"):
		_ip_edit.text = CmdLine.get_value("join", "127.0.0.1")
		_on_join_pressed()


## door: Passwort oder Einladungscode, wenn der Server das verlangt (Account.DOOR_ERRORS)
func _on_join_pressed(door := {}) -> void:
	if not _check_name():
		return
	var ip := _ip_edit.text.strip_edges()
	if ip.is_empty():
		show_message("Bitte eine Server-IP eingeben.", true)
		return
	var port := int(_port_spin.value)
	_save_settings()
	var ticket := ""
	var target := "" # Adresse, für die das Ticket gilt
	if Account.enabled():
		show_message("Melde beim Konto-Dienst an …")
		_set_busy(true)
		target = IP.resolve_hostname(ip)
		var r: Dictionary = await Account.join_ticket("%s:%d" % [ip, port], target, door)
		if r.error == "unknown_server":
			NetworkManager.log_info("Der Konto-Dienst kennt den Server %s:%d nicht: beitreten ohne Konto" % [ip, port])
		elif not r.ok:
			_join_refused(r, _on_join_pressed)
			return
		ticket = String(r.data.get("ticket", ""))
	_connect_to(ip, port, ticket, target)


## Über die Server-ID beitreten (--join-server): Adresse und Ticket kommen vom Dienst.
func _join_server(id: String, door := {}) -> void:
	if not _check_name():
		return
	show_message("Melde beim Konto-Dienst an …")
	_set_busy(true)
	var r: Dictionary = await Account.join_ticket_by_id(id, door)
	if not r.ok:
		_join_refused(r, func(answer: Dictionary) -> void: _join_server(id, answer))
		return
	_connect_to(String(r.data.get("address", "")), int(r.data.get("port", 0)), String(r.data.get("ticket", "")))


## again(door): noch einmal, mit Passwort oder Einladungscode
func _join_refused(r: Dictionary, again: Callable) -> void:
	show_message(r.message, true)
	if r.error in Account.DOOR_ERRORS:
		add_child(TextPrompt.door(r.error, again))
	if not Account.is_logged_in():
		_show_account_panel()


func _connect_to(ip: String, port: int, ticket: String, target := "") -> void:
	var err := NetworkManager.join_game(_player_name(), ip, port, ticket, "", target)
	if err != OK:
		show_message(tr("Verbindung konnte nicht aufgebaut werden: %s") % error_string(err), true)
		return
	show_message(tr("Verbinde mit %s:%d ...") % [ip, port])
	_set_busy(true)


func _on_host_pressed() -> void:
	if not _check_name():
		return
	var port := int(_port_spin.value)
	_save_settings()
	var err := NetworkManager.host_game(_player_name(), port)
	if err != OK:
		show_message(tr("Hosten fehlgeschlagen. Ist Port %d schon belegt? (%s)") % [port, error_string(err)], true)


func _on_cancel_pressed() -> void:
	NetworkManager.leave()
	show_message("Abgebrochen.")


func _check_name() -> bool:
	if Account.enabled() and Account.is_logged_in() and (Account.must_change_pw or Account.needs_username):
		_show_account_panel()
		return false
	if Account.enabled() and not Account.is_logged_in():
		_show_account_panel()
		return false
	if _player_name().is_empty():
		show_message("Bitte gib einen Namen ein.", true)
		_name_edit.grab_focus()
		return false
	return true


func _player_name() -> String:
	if Account.enabled():
		return Account.display_name if Account.is_logged_in() else ""
	return _name_edit.text.strip_edges()


func _set_busy(busy: bool) -> void:
	_join_button.disabled = busy
	_host_button.disabled = busy
	_private_button.disabled = busy
	_servers_button.disabled = busy
	_cancel_button.visible = busy


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		_name_edit.text = cfg.get_value("player", "name", "")
		_ip_edit.text = cfg.get_value("network", "ip", "127.0.0.1")
		_port_spin.value = cfg.get_value("network", "port", NetworkManager.DEFAULT_PORT)


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH) # andere Abschnitte (z. B. Maus) behalten
	if not Account.enabled():
		cfg.set_value("player", "name", _player_name())
	cfg.set_value("network", "ip", _ip_edit.text.strip_edges())
	cfg.set_value("network", "port", int(_port_spin.value))
	cfg.save(SETTINGS_PATH)
