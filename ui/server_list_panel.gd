extends "res://ui/server_window.gd"
## Fenster „Serverliste“ aus dem Hauptmenü (docs/serverliste.md): Server anderer Spieler finden, beitreten, melden; zweiter
## Reiter: eigene Server (server_own_page.gd). Den Knopf dazu gibt es nur, wenn der Dienst die Liste eingeschaltet hat.
## Was hier steht, haben Fremde geschrieben: nur einfache Labels, nichts wird als Formatierung gelesen.

const TextPrompt := preload("res://ui/text_prompt.gd")
const OwnPage := preload("res://ui/server_own_page.gd")
const ReportPanel := preload("res://ui/server_report_panel.gd")
const TAB_NAMES := ["Server finden", "Mein Server"] # loc
const WIDTH := 960.0
const PAGE_HEIGHT := 470.0
const WARN_COLOR := Color(1.0, 0.75, 0.35)

## Eigenen Server auf diesem Rechner starten; das Hauptmenü hostet.
signal host_requested(key: String)

var search: LineEdit
var list: VBoxContainer
var own_page: OwnPage
var tabs: Array[Button] = []
var _find_page: VBoxContainer
var _refresh_button: Button
var _type_button: Button
var _servers: Array = []
var _more := false
var _busy := false
## Steigt mit jedem Versuch und beim Abbrechen: Antworten älterer Versuche zählen nicht mehr
var _attempt := 0


func _ready() -> void:
	build("Serverliste", WIDTH)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	for text: String in TAB_NAMES:
		var tab := make_button(text, _show_page.bind(tabs.size()))
		tab.toggle_mode = true
		tab.custom_minimum_size.x = 220
		row.add_child(tab)
		tabs.append(tab)
	MenuPad.switcher(row, func(step: int) -> void: _show_page(posmod(_page() + step, tabs.size())))
	_find_page = _build_find()
	box.add_child(_find_page)
	own_page = OwnPage.new()
	own_page.window = self
	own_page.custom_minimum_size.y = PAGE_HEIGHT
	own_page.host_requested.connect(func(key: String) -> void: host_requested.emit(key))
	box.add_child(own_page)
	add_footer()
	NetworkManager.disconnected.connect(_on_disconnected)
	_show_page(0)
	refresh()


func _process(_delta: float) -> void:
	_type_button.visible = MenuPad.using


func _build_find() -> VBoxContainer:
	var page := VBoxContainer.new()
	page.custom_minimum_size.y = PAGE_HEIGHT
	page.add_theme_constant_override("separation", 8)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	page.add_child(row)
	search = LineEdit.new()
	search.placeholder_text = "Server suchen …"
	search.max_length = 32
	search.clear_button_enabled = true
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.text_changed.connect(func(_t: String) -> void: _show_servers())
	row.add_child(search)
	_type_button = make_button("Tippen …", func() -> void:
		open_over(TextPrompt.make("Server suchen", "Teil des Servernamens", 32, func(text: String) -> void:
			search.text = text
			_show_servers(), search.text)))
	_type_button.visible = MenuPad.using
	row.add_child(_type_button)
	row.add_child(make_button("Einladungscode …", ask_code))
	_refresh_button = make_button("Aktualisieren", refresh)
	row.add_child(_refresh_button)
	MenuPad.first(_refresh_button)
	page.add_child(hint("Diese Server betreiben Spieler, nicht wir. Münzen, Fortschritt und zentrale Rekorde zählen dort nicht, jeder Server führt seine eigenen. Wer einen Server betreibt, sieht die Internet-Adressen seiner Spieler."))
	list = make_list(0)
	list.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(list.get_parent())
	return page


func _page() -> int:
	return 1 if own_page.visible else 0


func _show_page(index: int) -> void:
	if _busy:
		index = 0
	_find_page.visible = index == 0
	own_page.visible = index == 1
	for i in tabs.size():
		tabs[i].set_pressed_no_signal(i == index)
	say("")
	if index == 1:
		own_page.refresh()


# --- Liste --------------------------------------------------------------------------------------------

func refresh() -> void:
	_refresh_button.disabled = true
	var r: Dictionary = await Account.fetch_servers()
	if not is_inside_tree():
		return
	_refresh_button.disabled = _busy
	if not r.ok:
		say(r.message, true)
		return
	if r.data.get("available") != true:
		say("Die Serverliste ist gerade ausgeschaltet.", true)
	_servers = (r.data["servers"] as Array).filter(func(s: Variant) -> bool: return s is Dictionary) if r.data.get("servers") is Array else []
	_more = r.data.get("more") == true
	_show_servers()


func _show_servers() -> void:
	clear(list)
	var wanted := search.text.strip_edges().to_lower()
	for server: Dictionary in _servers:
		if wanted == "" or str(server.get("title", "")).to_lower().contains(wanted):
			_add_server(server)
	if list.get_child_count() == 0:
		var empty := hint("Gerade läuft kein Server." if wanted == "" else "Kein Server passt zu deiner Suche.")
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		list.add_child(empty)
	elif _more:
		list.add_child(hint("Es laufen noch mehr Server, als hier stehen."))
	_set_busy(_busy)


func _add_server(server: Dictionary) -> void:
	var row := add_row(list)
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", 0)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(texts)
	texts.add_child(named(str(server.get("title", "")), 19))
	var version := str(server.get("version", "")).left(24)
	var fits := version == GameVersion.current()
	var details: Array[String] = []
	var language := str(server.get("language", ""))
	if Languages.exists(language):
		details.append(Languages.get_language_name(language))
	details.append(tr("Version %s") % version if fits else tr("andere Version: %s, du hast %s") % [version if version != "" else "?", GameVersion.current()])
	if server.get("reachable") == false:
		details.append(tr("von außen nicht erreichbar"))
	elif server.get("reachable") == null:
		details.append(tr("Erreichbarkeit noch nicht geprüft"))
	if server.get("mine") == true:
		details.append(tr("dein Server"))
	texts.add_child(named(" · ".join(details), 14, PartyTheme.SOFT if fits and server.get("reachable") != false else WARN_COLOR))
	var locked: bool = str(server.get("access", "")) == "password"
	var access := PartyTheme.text("Passwort" if locked else "öffentlich", 15, PartyTheme.GOLD if locked else GOOD_COLOR)
	row.add_child(access)
	var players := PartyTheme.text("%d/%d" % [_number(server.get("players")), _number(server.get("max_players"))], 18, Color.WHITE)
	Loc.raw(players)
	players.custom_minimum_size.x = 56
	players.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(players)
	var join := make_button("Beitreten", join_server.bind(str(server.get("server_id", ""))), true)
	join.set_meta(&"off", not fits)
	row.add_child(join)
	var report := make_button("Melden …", func() -> void: _report(server))
	report.set_meta(&"off", server.get("mine") == true)
	row.add_child(report)
	for label: Label in [access, players]:
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.size_flags_vertical = Control.SIZE_FILL
	for button: Button in [join, report]:
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER


## Zahl aus der Antwort des Dienstes, Unsinn wird 0
static func _number(value: Variant) -> int:
	return clampi(int(value), 0, 99) if value is int or value is float else 0


func _report(server: Dictionary) -> void:
	var panel := ReportPanel.new()
	panel.server_id = str(server.get("server_id", ""))
	panel.server_title = str(server.get("title", ""))
	panel.reported.connect(func(text: String, is_error: bool) -> void: say(text, is_error))
	open_over(panel)


# --- Beitreten ----------------------------------------------------------------------------------------

func ask_code() -> void:
	open_over(TextPrompt.code("Den Code bekommst du von dem, der den Server betreibt.",
			func(code: String) -> void: _join(func() -> Dictionary: return await Account.join_ticket_by_invite(code), Callable())))


func join_server(id: String, door := {}) -> void:
	_join(func() -> Dictionary: return await Account.join_ticket_by_id(id, door), func(answer: Dictionary) -> void: join_server(id, answer))


## ask holt das Ticket. again(door) versucht es nach der Eingabe von Passwort oder Code noch einmal.
func _join(ask: Callable, again: Callable) -> void:
	if _busy:
		return
	_attempt += 1
	var attempt := _attempt
	_set_busy(true)
	say("Melde beim Konto-Dienst an …")
	var r: Dictionary = await ask.call()
	if attempt != _attempt or not is_inside_tree():
		return
	if not r.ok:
		_set_busy(false)
		if r.error in Account.DOOR_ERRORS and again.is_valid():
			say("")
			open_over(TextPrompt.door(r.error, again))
		else:
			say(r.message, true)
		return
	say("Verbinde …")
	var err := NetworkManager.join_game(Account.display_name, String(r.data.get("address", "")), int(r.data.get("port", 0)),
			String(r.data.get("ticket", "")))
	if err != OK:
		_set_busy(false)
		say(tr("Verbindung konnte nicht aufgebaut werden: %s") % error_string(err), true)
	# sonst weiter mit NetworkManager.joined (main.gd) oder disconnected


func _set_busy(busy: bool) -> void:
	_busy = busy
	back.text = "Abbrechen" if busy else "Zurück"
	_refresh_button.disabled = busy
	for button: Button in list.find_children("*", "Button", true, false):
		button.disabled = busy or button.get_meta(&"off", false)


func _on_disconnected(reason: String) -> void:
	if _busy:
		_attempt += 1
		_set_busy(false)
		say(reason if reason != "" else tr("Abgebrochen."), reason != "")


func on_back() -> void:
	if not _busy:
		super()
		return
	_attempt += 1
	if NetworkManager.mode != NetworkManager.Mode.OFFLINE:
		NetworkManager.leave()
	_set_busy(false)
	say("Abgebrochen.")
