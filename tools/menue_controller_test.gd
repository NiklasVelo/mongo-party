extends Node
## Test aller Menüs allein mit dem Controller (ui/menu_pad.gd), ohne Fenster:
##   godot --headless --path . res://tools/menue_controller_test.tscn
## Schickt nachgestellte Controller-Eingaben. In jedem Menü: Beim Öffnen liegt der Fokus auf etwas Sinnvollem,
## jeder Knopf, Regler und jedes Feld ist mit dem Steuerkreuz zu erreichen und von dort auch wieder der Anfang
## (keine Sackgasse), was den Fokus hat, ist zu sehen (Listen rollen mit, der Leuchtrahmen liegt darum), nichts
## hinter einem Fenster bekommt ihn, A drückt, B geht zurück, und danach liegt er wieder, wo er war.
## Dazu: Stick, gehaltene Richtung, Zahlenfeld, Auswahlfeld, Emote-Rad, Start, Umschalten auf Maus und Tastatur.
## Endet mit 0 (alles gut) oder 1.

const PAD := "res://ui/menu_pad.gd"
const MainMenu := preload("res://ui/main_menu.tscn")
const Lobby := preload("res://lobby/lobby_screen.tscn")
const Overlay := preload("res://ui/round_overlay.tscn")
const EmoteWheel := preload("res://ui/emote_wheel.gd")
const AccountPanel := preload("res://ui/account_panel.gd")
const AccountSettingsPanel := preload("res://ui/account_settings_panel.gd")
const CosmeticStats := preload("res://core/cosmetics/cosmetic_stats.gd")
const BattlePass := preload("res://core/battle_pass/battle_pass.gd")
const CreditsPanel := preload("res://ui/credits_panel.gd")
const SettingsPanel := preload("res://ui/settings_panel.gd")
const ME := 1
const DPAD := { SIDE_LEFT: JOY_BUTTON_DPAD_LEFT, SIDE_TOP: JOY_BUTTON_DPAD_UP, SIDE_RIGHT: JOY_BUTTON_DPAD_RIGHT,
		SIDE_BOTTOM: JOY_BUTTON_DPAD_DOWN }

var _failed := 0
var _checks := 0
var _ui: CanvasLayer
var _pad: Node


func _ready() -> void:
	get_window().size = Vector2i(1280, 720) # ohne Fenster sonst 64×64
	PartyTheme.install()
	get_tree().node_added.connect(PartyTheme.on_node_added)
	GameManager.set_process(false)
	CosmeticProgress._persistent = false
	CosmeticProgress._data = CosmeticStats.normalize(null)
	CosmeticProgress._pass_claimed = 0
	Settings.path = "user://menue_controller_test.cfg" # die echten Einstellungen nicht anfassen
	# Angemeldet, der Dienst antwortet nicht (Port 9 nimmt nichts an)
	Account.base_url = "http://127.0.0.1:9"
	Account.token = "test"
	Account.display_name = "S1"
	Account.has_password = true
	if ResourceLoader.exists(PAD): # ohne den Knoten soll der Test rot sein, nicht abbrechen
		_pad = load(PAD).new()
		add_child(_pad)
	_ui = CanvasLayer.new()
	add_child(_ui)
	add_child(EmoteWheel.new())
	await _test_main_menu()
	await _test_account()
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.set("_joined", true)
	NetworkManager.players[ME] = { "name": "S1", "color": 0, "ready": false, "order": 0, "cosmetics": {} }
	NetworkManager.players[2] = { "name": "S2", "color": 1, "ready": false, "order": 1, "cosmetics": {} }
	await _test_lobby()
	await _test_battle_pass()
	await _test_overlay()
	print("Menüs mit dem Controller: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed else 0)


# --- Hauptmenü, Einstellungen, Spind, Shop ------------------------------------------------------------

func _test_main_menu() -> void:
	var menu: Control = MainMenu.instantiate()
	_ui.add_child(menu)
	await _frames(4)
	await _press(JOY_BUTTON_DPAD_DOWN) # aufwecken
	_check(_focus() != null, "Hauptmenü: kein Fokus")
	await _survey("Hauptmenü", menu)
	# Stick und Zahlenfeld
	menu._join_button.grab_focus()
	await _frames(2)
	await _stick(Vector2(1, 0))
	_check(menu._host_button.has_focus(), "Stick nach rechts erreicht „Hosten“ nicht: %s" % _name(_focus()))
	menu._port_spin.get_line_edit().grab_focus()
	await _frames(2)
	var port: float = menu._port_spin.value
	await _press(JOY_BUTTON_DPAD_LEFT)
	_check(menu._port_spin.value == port - 1, "Port lässt sich nicht verstellen")
	await _press(JOY_BUTTON_DPAD_RIGHT)
	# Textfeld: A beginnt zu tippen, B hört auf, danach geht es weiter
	menu._ip_edit.grab_focus()
	await _frames(2)
	await _press(JOY_BUTTON_A)
	await _press(JOY_BUTTON_B)
	_check(menu._ip_edit.has_focus() and not menu._ip_edit.is_editing(), "B beendet das Tippen nicht")
	await _press(JOY_BUTTON_A)
	await _press(JOY_BUTTON_DPAD_DOWN)
	_check(_focus() != menu._ip_edit, "Aus dem Textfeld führt nichts heraus")
	# Einstellungen: jedes Unterfenster öffnen und mit B zurück
	var settings_button := _button(menu._bar, "Einstellungen")
	await _to(settings_button)
	await _press(JOY_BUTTON_A)
	var settings := _panel(menu, SettingsPanel)
	_check(settings != null, "A öffnet die Einstellungen nicht")
	if settings:
		await _frames(3)
		await _survey("Einstellungen", settings)
		var slider: HSlider = settings.find_children("*", "HSlider", true, false)[0]
		slider.value = 0.5
		slider.grab_focus()
		await _frames(2)
		await _press(JOY_BUTTON_DPAD_RIGHT)
		_check(is_equal_approx(slider.value, 0.55), "Regler: ein Druck stellt auf %.2f statt 0,55" % slider.value)
		await _hold(JOY_BUTTON_DPAD_RIGHT, 0.75)
		_check(slider.value > 0.62, "Regler: Halten wiederholt nicht (%.2f)" % slider.value)
		await _test_option(settings)
		await _test_input_choice(settings)
		for text: String in ["Tastenbelegung …", "Credits …"]:
			var button := _button(settings, text)
			await _to(button)
			await _press(JOY_BUTTON_A)
			await _frames(3)
			var sub := menu.get_child(-1) as Control
			_check(sub != settings and not settings.visible, "A öffnet „%s“ nicht" % text)
			if sub == settings:
				continue
			await _survey(text, sub)
			if text.begins_with("Tasten"):
				await _test_keybinds(sub)
			await _press(JOY_BUTTON_B)
			await _frames(2)
			_check(settings.visible and button.has_focus(), "„%s“: B führt nicht zurück auf den Knopf, sondern %s" % [text, _name(_focus())])
		await _press(JOY_BUTTON_B)
		await _frames(2)
		_check(not is_instance_valid(settings) and settings_button.has_focus(), "Einstellungen: B führt nicht zurück auf den Knopf")
	await _test_pages(menu, "Hauptmenü")
	await _test_private_round(menu)
	menu.queue_free()
	await _frames(2)


## „Steuerung“: Auswahl wirkt sofort, wird gespeichert, und mit der Maus kommt man immer wieder zurück.
func _test_input_choice(settings: Control) -> void:
	var option: OptionButton = null
	for found: OptionButton in settings.find_children("*", "OptionButton", true, false):
		if found.item_count == 3 and found.get_item_text(0) == "Automatisch":
			option = found
	_check(option != null and option.selected == 0, "Auswahl „Steuerung“ fehlt oder steht nicht auf „Automatisch“")
	if option == null:
		return
	var before := _focus()
	option.item_selected.emit(1)
	_check(Settings.input_device == Settings.INPUT_KEYBOARD, "„Maus und Tastatur“ kommt nicht an")
	await _press(JOY_BUTTON_DPAD_DOWN)
	await _stick(Vector2(0, 1))
	await _press(JOY_BUTTON_B)
	_check(_focus() == before and is_instance_valid(settings) and settings.visible and not _ring_visible(),
			"„Maus und Tastatur“: Controller bedient das Menü noch (Fokus %s statt %s, Rahmen %s)" % [_name(_focus()), _name(before), _ring_visible()])
	Settings.save()
	Settings.input_device = Settings.INPUT_AUTO
	Settings._loaded = false
	Settings._ensure_loaded()
	_check(Settings.input_device == Settings.INPUT_KEYBOARD, "„Steuerung“ wird nicht gespeichert")
	# Mit der Maus zurück, in jeder Stellung
	for index: int in [2, 0]:
		option.select((index + 1) % 3)
		await _click(option)
		_check(option.get_popup().visible, "Auswahl „Steuerung“ geht mit der Maus nicht auf (%s)" % Settings.input_device)
		option.get_popup().hide()
		option.select(index)
		option.item_selected.emit(index)
		await _frames(2)
	_check(Settings.input_device == Settings.INPUT_AUTO, "Zurück auf „Automatisch“ geht nicht")
	# Kaputte Datei: Standard statt stehendem Blick
	var file := ConfigFile.new()
	file.set_value("input", "device", "joystick")
	file.set_value("mouse", "first_person", NAN)
	file.set_value("mouse", "third_person", "schnell")
	file.set_value("mouse", "flight", 0.0)
	file.save(Settings.path)
	Settings._loaded = false
	Settings._ensure_loaded()
	_check(Settings.input_device == Settings.INPUT_AUTO, "Unbekanntes Gerät gilt nicht als „Automatisch“")
	_check(Settings.mouse("first_person") == 1.0 and Settings.mouse("third_person") == 1.0 and Settings.mouse("flight") == Settings.MIN_FACTOR,
			"Kaputte Empfindlichkeit kommt durch")
	before.grab_focus()
	await _press(JOY_BUTTON_DPAD_DOWN)
	await _press(JOY_BUTTON_DPAD_UP)


func _click(control: Control) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		event.position = control.get_global_rect().get_center()
		event.global_position = event.position
		Input.parse_input_event(event)
		await _frames(2)


## Private Runde: Der Code lässt sich ohne Tastatur eingeben, B bricht erst ab und schließt dann.
func _test_private_round(menu: Control) -> void:
	menu._private_button.visible = true
	await _frames(2)
	await _to(menu._private_button)
	await _press(JOY_BUTTON_A)
	await _frames(3)
	var panel := _panel(menu, load("res://ui/private_round_panel.gd"))
	_check(panel != null, "A öffnet „Private Runde“ nicht")
	if panel == null:
		return
	_check(panel._create_button.has_focus(), "Private Runde: Fokus nicht auf „Runde erstellen“")
	await _survey("Private Runde", panel)
	panel._code_edit.text = ""
	for key: String in "K7MQ4":
		for button: Button in panel._keys.get_children():
			if button.text == key:
				await _to(button)
				await _press(JOY_BUTTON_A)
	_check(panel._code_edit.text == "K7MQ-4", "Code mit dem Controller eingeben: %s" % panel._code_edit.text)
	panel._begin("…")
	await _press(JOY_BUTTON_B)
	await _frames(2)
	_check(is_instance_valid(panel) and not panel._busy, "Private Runde: B bricht nicht erst ab")
	await _press(JOY_BUTTON_B)
	await _frames(2)
	_check(not is_instance_valid(panel) and menu._private_button.has_focus(), "Private Runde: B führt nicht zurück auf den Knopf")


## Auswahlfeld (eigenes kleines Fenster): A klappt auf, Steuerkreuz und A wählen, B klappt nur das Feld zu.
func _test_option(settings: Control) -> void:
	var before := Settings.quality
	var option: OptionButton = settings.find_children("*", "OptionButton", true, false)[-1]
	option.select(0)
	await _to(option)
	await _press(JOY_BUTTON_A)
	_check(option.get_popup().visible, "A klappt das Auswahlfeld nicht auf")
	await _press(JOY_BUTTON_DPAD_DOWN)
	await _press(JOY_BUTTON_A)
	_check(not option.get_popup().visible and option.selected == 1, "Auswahlfeld: Wahl kommt nicht an (%d)" % option.selected)
	await _press(JOY_BUTTON_A)
	await _press(JOY_BUTTON_B)
	_check(not option.get_popup().visible and option.selected == 1, "Auswahlfeld: B klappt nicht zu")
	_check(is_instance_valid(settings) and not settings.is_queued_for_deletion() and settings.visible and option.has_focus(),
			"B im Auswahlfeld schließt mehr als das Feld")
	Settings.quality = before
	Settings.apply_all(get_tree())


func _test_keybinds(panel: Control) -> void:
	var button: Button = panel._rows[&"jump"]["buttons"][0]
	button.grab_focus()
	await _frames(2)
	await _press(JOY_BUTTON_A)
	_check(not panel._waiting.is_empty(), "Tastenbelegung: A beginnt nicht")
	await _press(JOY_BUTTON_DPAD_DOWN)
	await _press(JOY_BUTTON_B)
	_check(panel._waiting.is_empty() and button.has_focus() and not panel.is_queued_for_deletion(),
			"Tastenbelegung: B bricht das Warten auf eine Taste nicht ab")
	_check(Keybinds.is_default(), "Tastenbelegung verändert")


## Seiten der Reiterleiste: A öffnet, alles erreichbar, B führt auf den ersten Reiter zurück.
func _test_pages(screen: Control, where: String) -> void:
	for id: String in ["spind", "shop", "pass"]:
		if not screen._bar._tabs.has(id):
			continue
		await _to(screen._bar._tabs[id])
		await _press(JOY_BUTTON_A)
		await _frames(6)
		_check(screen._bar.current == id, "%s: A öffnet „%s“ nicht" % [where, id])
		if screen._bar.current != id:
			continue
		var page: Control = screen._bar.page()
		if id == "shop":
			page._show_offer(_offer())
			await _frames(4)
		if id == "pass":
			await _until(func() -> bool: return not page._playing)
		await _survey("%s, %s" % [where, id], screen)
		if id == "spind":
			await _test_wardrobe(screen, page)
		if id == "shop":
			await _test_shop(page)
		await _press(JOY_BUTTON_B)
		await _frames(3)
		_check(screen._bar.current == "home" and _focus() == screen._bar._tabs["home"], "%s: B verlässt „%s“ nicht" % [where, id])


func _test_wardrobe(screen: Control, page: Control) -> void:
	await _to(page._tabs["emote"])
	await _press(JOY_BUTTON_A)
	await _frames(4)
	_check(page._slot == "emote" and page._tabs["emote"].has_focus(), "Spind: Emote-Reiter öffnet nicht")
	await _survey("Spind, Emotes", screen)
	page._wheel_buttons[3].grab_focus()
	await _frames(2)
	await _press(JOY_BUTTON_A)
	_check(page._wheel_slot == 3 and page._wheel_buttons[3].has_focus(), "Spind: Platz im Rad nicht wählbar")
	var card: Button = page._cards[1]
	await _to(card)
	await _press(JOY_BUTTON_A)
	await _frames(3)
	_check(page._shown_emote != null and page._shown_emote.id == card.get_meta(&"cosmetic_id"), "Spind: Emote-Karte reagiert nicht auf A")
	_check(_focus() == card, "Spind: Fokus springt nach dem Vorführen")


func _test_shop(page: Control) -> void:
	var card: Button = page._grid.get_child(1)
	var at := card.get_global_rect().get_center()
	await _to(card)
	await _press(JOY_BUTTON_A)
	_check(page._try_on != null and page._try_on.id == card.get_meta(&"cosmetic_id"), "Shop: A probiert nicht an")
	page._show_offer(_offer()) # wie nach einem Kauf: alle Karten neu
	await _frames(4)
	_check(_focus() != null and _focus().get_global_rect().get_center().distance_to(at) < 150.0,
			"Shop: Fokus nach dem Neuaufbau nicht an derselben Stelle: %s" % _name(_focus()))


func _offer() -> Dictionary:
	var items: Array = []
	for item in CosmeticStats.all_items().filter(func(c: Variant) -> bool: return not CosmeticProgress.is_unlocked(c)).slice(0, 5):
		items.append({ "id": item.id, "price": 100, "featured": items.size() < 2, "owned": false })
	return { "coins": 500, "items": items }


# --- Konto --------------------------------------------------------------------------------------------

func _test_account() -> void:
	var screen := Control.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(screen)
	var behind := Button.new()
	behind.text = "dahinter"
	screen.add_child(behind)
	var panel := AccountPanel.new()
	screen.add_child(panel)
	await _frames(4)
	for page: int in [AccountPanel.Page.LOGIN, AccountPanel.Page.REGISTER, AccountPanel.Page.RECOVER,
			AccountPanel.Page.NEW_PASSWORD, AccountPanel.Page.CHOOSE_USERNAME, AccountPanel.Page.RECOVERY_CODE]:
		Account.last_recovery_code = "ABCD-EFGH" if page == AccountPanel.Page.RECOVERY_CODE else ""
		panel._show(page)
		await _frames(4)
		await _survey("Konto, Seite %d" % page, panel)
		await _press(JOY_BUTTON_B)
		await _frames(4)
		if page in [AccountPanel.Page.REGISTER, AccountPanel.Page.RECOVER]:
			_check(panel._page == AccountPanel.Page.LOGIN, "Konto: B führt nicht zum Anmelden zurück")
		_check(is_instance_valid(panel) and panel.is_ancestor_of(_focus()), "Konto: Pflichtfenster verliert den Fokus")
	Account.last_recovery_code = ""
	panel.queue_free()
	await _frames(2)
	var settings := AccountSettingsPanel.new()
	screen.add_child(settings)
	await _frames(4)
	await _survey("Konto-Einstellungen", settings)
	await _to(_button(settings, "Konto löschen …"))
	await _press(JOY_BUTTON_A)
	await _frames(4)
	await _survey("Konto löschen", settings)
	await _press(JOY_BUTTON_B)
	await _frames(2)
	_check(not is_instance_valid(settings), "Konto-Einstellungen: B schließt nicht")
	screen.queue_free()
	await _frames(2)


# --- Lobby --------------------------------------------------------------------------------------------

func _test_lobby() -> void:
	var lobby: Control = Lobby.instantiate()
	_ui.add_child(lobby)
	await _frames(4)
	_check(lobby._ready_button.has_focus(), "Lobby: Fokus nicht auf „Bereit“, sondern %s" % _name(_focus()))
	await _survey("Lobby", lobby)
	await _press(JOY_BUTTON_B)
	_check(_panel(lobby, SettingsPanel) == null and _focus() == lobby._bar._exit, "Lobby: B soll nur auf „Verlassen“ gehen")
	lobby._ready_button.grab_focus()
	await _frames(2)
	await _press(JOY_BUTTON_A)
	_check(NetworkManager.players[ME]["ready"], "Lobby: A meldet nicht bereit")
	var spin: LineEdit = lobby._rounds_spin.get_line_edit()
	await _to(spin)
	var rounds := GameManager.rounds_total
	await _press(JOY_BUTTON_DPAD_RIGHT)
	_check(GameManager.rounds_total == rounds + 1, "Lobby: Runden lassen sich nicht verstellen")
	# Start wirkt wie Esc
	await _press(JOY_BUTTON_START)
	await _frames(3)
	var settings := _panel(lobby, SettingsPanel)
	_check(settings != null, "Lobby: Start öffnet die Einstellungen nicht")
	await _press(JOY_BUTTON_START)
	await _frames(3)
	_check(_panel(lobby, SettingsPanel) == null and _focus() == spin, "Lobby: Fokus nach den Einstellungen auf %s" % _name(_focus()))
	# Modi & Mutationen: lange Liste
	await _to(lobby._modes_button)
	await _press(JOY_BUTTON_A)
	await _frames(4)
	var modes := lobby.get_child(-1) as Control
	_check(modes.get(&"_cards") != null, "Lobby: A öffnet die Modi nicht")
	if modes.get(&"_cards") != null:
		await _survey("Modi", modes)
		var toggle: CheckButton = modes._cards[0]["on"]
		toggle.grab_focus()
		await _frames(2)
		var on := toggle.button_pressed
		await _press(JOY_BUTTON_A)
		_check(toggle.button_pressed != on and toggle.has_focus(), "Modi: A schaltet nicht um")
		await _press(JOY_BUTTON_A)
		await _press(JOY_BUTTON_B)
		await _frames(3)
		_check(not is_instance_valid(modes) and lobby._modes_button.has_focus(), "Modi: B führt nicht zurück auf den Knopf")
	await _test_team_match(lobby)
	await _test_wheel(lobby)
	await _test_other_devices(lobby)
	await _test_pages(lobby, "Lobby")
	lobby.queue_free()
	await _frames(2)


## Team-Modus in der Lobby: einschalten, Zahl der Teams, beitreten, jemanden verschieben, mischen und wieder ausschalten.
func _test_team_match(lobby: Control) -> void:
	await _to(lobby._team_switch)
	await _press(JOY_BUTTON_A)
	await _frames(3)
	_check(GameManager.team_match and lobby._team_switch.has_focus(), "Team-Modus: A schaltet nicht ein")
	await _survey("Lobby im Team-Modus, noch ohne Teams", lobby)
	var spin: LineEdit = lobby._team_count_spin.get_line_edit()
	await _to(spin)
	await _press(JOY_BUTTON_DPAD_RIGHT)
	await _press(JOY_BUTTON_DPAD_RIGHT)
	_check(GameManager.team_count == 4 and spin.has_focus(), "Team-Modus: Zahl der Teams %d statt 4" % GameManager.team_count)
	for team: int in [0, 3]: # auch das unterste
		await _to(lobby._team_panel._heads[team])
		await _press(JOY_BUTTON_A)
		await _frames(3)
		_check(GameManager.get_fixed_team(ME) == team, "Team-Modus: A tritt Team %d nicht bei" % team)
		_check(_focus() == lobby._team_panel._heads[team], "Team-Modus: Fokus nach dem Beitritt auf %s" % _name(_focus()))
	# Mitspieler über seinen Namen verschieben
	await _to(_button(lobby._team_panel, "  S2"))
	await _press(JOY_BUTTON_A)
	await _press(JOY_BUTTON_DPAD_DOWN)
	await _press(JOY_BUTTON_A)
	await _frames(4)
	_check(GameManager.team_picks.has(2), "Team-Modus: S2 lässt sich nicht in ein Team setzen")
	_check(_focus() != null and lobby.is_ancestor_of(_focus()), "Team-Modus: Fokus nach dem Verschieben weg")
	await _survey("Lobby im Team-Modus", lobby)
	GameManager.team_picks.clear()
	await _to(lobby._shuffle_button)
	await _press(JOY_BUTTON_A)
	await _frames(3)
	_check(GameManager.team_picks.size() == 2 and _focus() == lobby._shuffle_button, "Team-Modus: A verteilt nicht")
	await _to(lobby._team_switch)
	await _press(JOY_BUTTON_A)
	await _frames(3)
	_check(not GameManager.team_match and lobby._team_switch.has_focus(), "Team-Modus: A schaltet nicht aus")


func _test_wheel(lobby: Control) -> void:
	var wheel: CanvasLayer = get_tree().get_first_node_in_group(EmoteWheel.GROUP)
	var button := _button(lobby, "Emotes (T)")
	await _to(button)
	await _press(JOY_BUTTON_A)
	_check(wheel.is_open(), "A öffnet das Emote-Rad nicht")
	await _press(JOY_BUTTON_B)
	_check(not wheel.is_open() and button.has_focus(), "B schließt das Emote-Rad nicht")
	var played: Array[String] = []
	var listen := func(_id: int, emote: String) -> void: played.append(emote)
	NetworkManager.emote_played.connect(listen)
	await _press(JOY_BUTTON_A)
	await _press(JOY_BUTTON_DPAD_RIGHT)
	var wanted: String = CosmeticProgress.get_active_wheel()[2]
	_check(wheel._hovered == 2, "Emote-Rad: Steuerkreuz rechts zeigt auf %d" % wheel._hovered)
	await _press(JOY_BUTTON_A)
	_check(not wheel.is_open() or wanted == "", "Emote-Rad: A wählt nicht")
	_check(played == ([wanted] if wanted != "" else []), "Emote-Rad: gespielt %s statt %s" % [played, wanted])
	wheel.close()
	NetworkManager.emote_played.disconnect(listen)


## Maus und Tastatur sehen vom Controller nichts: kein Rahmen, die Reiter nehmen keinen Fokus an.
func _test_other_devices(lobby: Control) -> void:
	var tab: Button = lobby._bar._tabs["spind"]
	await _press(JOY_BUTTON_DPAD_DOWN)
	_check(tab.focus_mode == Control.FOCUS_ALL and _ring_visible(), "Controller schaltet die Bedienung nicht um")
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(5, 5)
	motion.relative = Vector2(20, 0)
	Input.parse_input_event(motion)
	await _frames(2)
	_check(tab.focus_mode == Control.FOCUS_NONE and not _ring_visible(), "Nach der Maus bleibt die Controller-Bedienung an")
	for action: StringName in [&"ui_accept", &"ui_cancel"]:
		_check(not InputMap.action_get_events(action).any(func(e: InputEvent) -> bool: return e is InputEventJoypadButton),
				"%s behält Controller-Knöpfe" % action)
	lobby._ready_button.grab_focus(true) # Fokus ohne Rahmen wie nach einem Klick
	await _frames(2)
	var ready: bool = NetworkManager.players[ME]["ready"]
	await _press(JOY_BUTTON_A) # weckt nur
	_check(NetworkManager.players[ME]["ready"] == ready, "Der erste Druck löst schon etwas aus")
	await _press(JOY_BUTTON_A)
	_check(NetworkManager.players[ME]["ready"] != ready, "Der zweite Druck löst nichts aus")
	await get_tree().create_timer(0.1).timeout # der Server nimmt „bereit“ höchstens alle 50 ms an
	await _key(KEY_ENTER)
	_check(NetworkManager.players[ME]["ready"] == ready, "Enter drückt den Knopf nicht mehr")
	await _key(KEY_ESCAPE)
	await _frames(2)
	var settings := _panel(lobby, SettingsPanel)
	_check(settings != null, "Esc öffnet die Einstellungen nicht mehr")
	await _key(KEY_ESCAPE)
	await _frames(2)
	_check(_panel(lobby, SettingsPanel) == null, "Esc schließt die Einstellungen nicht mehr")
	await _press(JOY_BUTTON_DPAD_DOWN)


## Belohnung schwebt: A holt ab, B geht heraus, der Rest wartet weiter.
func _test_battle_pass() -> void:
	var lobby: Control = Lobby.instantiate()
	_ui.add_child(lobby)
	await _frames(4)
	var state := CosmeticStats.start_progress()
	BattlePass.add_xp(state, BattlePass.xp_for_tier(3))
	BattlePass.advance(state)
	CosmeticProgress._pass_claimed = 0
	CosmeticProgress.apply_server_state(state, [], false)
	CosmeticProgress._pass_claimed = 0
	Engine.time_scale = 6.0
	await _to(lobby._bar._tabs["pass"])
	await _press(JOY_BUTTON_A)
	await _frames(2)
	var page: Control = lobby._bar.page()
	_check(page != null, "Battle Pass öffnet nicht")
	if page:
		await _until(func() -> bool: return page._reveal.showing and not page._reveal._click.disabled)
		await _frames(2)
		var waiting := CosmeticProgress.unclaimed_tiers().size()
		_check(page._reveal._click.has_focus() and _ring_visible(), "Belohnung ohne sichtbaren Fokus: %s" % _name(_focus()))
		await _press(JOY_BUTTON_A)
		await _until(func() -> bool: return CosmeticProgress.unclaimed_tiers().size() == waiting - 1)
		await _until(func() -> bool: return page._reveal.showing and not page._reveal._click.disabled)
		await _frames(2)
		await _survey("Belohnung", page._reveal._stage)
		await _press(JOY_BUTTON_B)
		await _frames(3)
		_check(lobby._bar.current == "home" and CosmeticProgress.unclaimed_tiers().size() == waiting - 1, "B verlässt die Belohnung nicht")
	Engine.time_scale = 1.0
	CosmeticProgress._pass_claimed = 40
	lobby.queue_free()
	await _frames(2)


# --- Während einer Partie -------------------------------------------------------------------------------

func _test_overlay() -> void:
	var ids: Array = GameManager.MinigameRegistry.all_infos().slice(0, 3).map(func(i: MinigameInfo) -> String: return i.id)
	GameManager.round_index = 1
	GameManager.vote = { "options": ids, "votes": {}, "winner": -1, "first": 0 }
	GameManager.participants.assign([ME, 2])
	GameManager.phase = GameManager.Phase.VOTE
	GameManager._phase_end_msec = Time.get_ticks_msec() + 600000
	var overlay: Control = Overlay.instantiate()
	_ui.add_child(overlay)
	await _frames(40) # Karten fallen herein
	var cards: Array = overlay._show._cards
	_check(cards[1].has_focus(), "Abstimmung: Fokus nicht auf der mittleren Karte")
	await _survey("Abstimmung", overlay)
	cards[1].grab_focus()
	await _frames(2)
	await _press(JOY_BUTTON_DPAD_RIGHT)
	await _press(JOY_BUTTON_A)
	_check(GameManager.vote["votes"].get(ME, -1) == 2, "Abstimmung: Stimme kommt nicht an")
	await _press(JOY_BUTTON_B)
	_check(not overlay._pause_menu.visible, "Abstimmung: B öffnet das Pausenmenü")
	# Pausenmenü
	await _press(JOY_BUTTON_START)
	await _frames(2)
	_check(overlay._pause_menu.visible and overlay.get_node("%ResumeButton").has_focus(), "Start öffnet das Pausenmenü nicht")
	if overlay._pause_menu.visible:
		await _survey("Pausenmenü", overlay._pause_menu)
		for text: String in ["Einstellungen", "Netz-Sync"]:
			var button := _button(overlay._pause_menu, text)
			await _to(button)
			await _press(JOY_BUTTON_A)
			await _frames(4)
			_check(not overlay._pause_menu.visible, "Pausenmenü: „%s“ öffnet nicht" % text)
			if overlay._pause_menu.visible:
				continue
			await _survey("Pause, " + text, overlay.get_child(-1))
			await _press(JOY_BUTTON_B)
			await _frames(3)
			_check(overlay._pause_menu.visible and button.has_focus(), "Pausenmenü: nach „%s“ Fokus auf %s" % [text, _name(_focus())])
		await _press(JOY_BUTTON_B)
		await _frames(2)
		_check(not overlay._pause_menu.visible and _focus() == cards[2], "Pausenmenü: B schließt nicht oder Fokus auf %s" % _name(_focus()))
	# Bewertung: erst hinsteuern, A allein bewertet nicht
	GameManager.minigame_id = ids[0]
	GameManager.phase = GameManager.Phase.ROUND_RESULTS
	GameManager.state_changed.emit()
	await _frames(3)
	await _press(JOY_BUTTON_A)
	_check(GameManager.local_rating == 0, "A bewertet, ohne dass man hingesteuert hat")
	await _press(JOY_BUTTON_DPAD_RIGHT)
	await _press(JOY_BUTTON_A)
	_check(GameManager.local_rating == 1, "Bewertung geht nicht: %s" % _name(_focus()))
	await _survey("Bewertung", overlay)
	GameManager.local_rating = 0
	# Endstand
	GameManager.standings.clear()
	GameManager.phase = GameManager.Phase.FINAL_RESULTS
	GameManager.state_changed.emit()
	await _frames(4)
	await _press(JOY_BUTTON_DPAD_DOWN)
	_check(_focus() != null, "Endstand: kein Fokus")
	await _survey("Endstand", overlay)
	overlay.queue_free()
	GameManager.phase = GameManager.Phase.LOBBY
	await _frames(2)


# --- Prüfen --------------------------------------------------------------------------------------------

## Ein Menü durchgehen: vom Fokus aus mit dem Steuerkreuz alles erreichen und von überall zurückkommen.
func _survey(where: String, scope: Control) -> void:
	var start := _focus()
	if start == null or not scope.is_ancestor_of(start):
		_check(false, "%s: Fokus beim Öffnen nicht im Menü (%s)" % [where, _name(start)])
		return
	var wanted: Array[Control] = []
	for type: String in ["BaseButton", "Slider", "LineEdit"]:
		for control: Control in scope.find_children("*", type, true, false):
			if control.is_visible_in_tree() and not control.is_queued_for_deletion() and not (control is LineEdit and control.get_parent() is SpinBox):
				wanted.append(control)
	for spin: SpinBox in scope.find_children("*", "SpinBox", true, false):
		if spin.is_visible_in_tree():
			wanted.append(spin.get_line_edit())
	var back: Dictionary = {} # Element -> von wo aus man hinkommt
	var seen: Array[Control] = [start]
	var at := 0
	while at < seen.size():
		var control := seen[at]
		at += 1
		# Wirklich dort sein: In einer Liste zählen nur Nachbarn, die in der Nähe des sichtbaren Teils liegen
		control.grab_focus()
		await _frames(3)
		_check(control.has_focus() and _seen_whole(control), "%s: %s hat den Fokus, ist aber nicht ganz zu sehen" % [where, _name(control)])
		_check(_ring_visible(), "%s: kein Rahmen um %s" % [where, _name(control)])
		for side: int in DPAD:
			if (control is Slider or control.get_parent() is SpinBox) and side in [SIDE_LEFT, SIDE_RIGHT]:
				continue # verstellt den Wert
			var next := control.find_valid_focus_neighbor(side)
			if next == null:
				continue
			_check(scope.is_ancestor_of(next), "%s: von %s aus dem Menü heraus auf %s" % [where, _name(control), _name(next)])
			back.get_or_add(next, []).append(control)
			if not seen.has(next):
				seen.append(next)
	for control in wanted:
		_check(seen.has(control), "%s: %s nicht erreichbar" % [where, _name(control)])
	var home: Array[Control] = [start]
	at = 0
	while at < home.size():
		for from: Control in back.get(home[at], []):
			if not home.has(from):
				home.append(from)
		at += 1
	for control in seen:
		_check(home.has(control), "%s: von %s kein Weg zurück" % [where, _name(control)])
	start.grab_focus()
	await _frames(4)
	print("%s: %d Elemente" % [where, seen.size()])


func _seen_whole(control: Control) -> bool:
	var rect := control.get_global_rect()
	var parent := control.get_parent()
	while parent:
		if parent is ScrollContainer and not parent.get_global_rect().grow(1.0).encloses(rect):
			return false
		parent = parent.get_parent()
	return get_viewport().get_visible_rect().grow(1.0).encloses(rect)


func _ring_visible() -> bool:
	return _pad != null and _pad._ring.visible and _pad._ring._target == _focus()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _focus() -> Control:
	return get_viewport().gui_get_focus_owner()


func _name(control: Control) -> String:
	if control == null:
		return "nichts"
	return "%s „%s“" % [control.get_class(), control.get(&"text") if control.get(&"text") else control.name]


func _button(under: Node, text: String) -> Button:
	for button: Button in under.find_children("*", "Button", true, false):
		if button.text == text:
			return button
	_check(false, "Knopf „%s“ fehlt" % text)
	return null


func _panel(under: Node, script: GDScript) -> Control:
	for child in under.get_children():
		if child.get_script() == script and not child.is_queued_for_deletion():
			return child
	return null


# --- Eingaben ------------------------------------------------------------------------------------------

## Mit dem Steuerkreuz auf ein Element steuern: erst den Weg suchen (Listen rollen dabei mit), dann zurück an den
## Anfang und jeden Schritt als echte Eingabe.
func _to(goal: Control) -> void:
	for attempt in 5: # Knöpfe federn beim Markieren, knappe Nachbarn wechseln dabei: dann von hier aus neu suchen
		if goal == null or _focus() == null or _focus() == goal:
			break
		var start := _focus()
		for side: int in await _way(start, goal):
			await _press(DPAD[side])
			if _focus() == goal:
				break
	_check(goal != null and _focus() == goal, "%s nicht angesteuert, Fokus auf %s" % [_name(goal), _name(_focus())])


func _way(start: Control, goal: Control) -> Array:
	var way: Dictionary = { start: [] }
	var queue: Array[Control] = [start]
	while not queue.is_empty() and not way.has(goal):
		var control: Control = queue.pop_front()
		control.grab_focus()
		await _frames(3)
		for side: int in DPAD:
			if (control is Slider or control.get_parent() is SpinBox) and side in [SIDE_LEFT, SIDE_RIGHT]:
				continue
			var next := control.find_valid_focus_neighbor(side)
			if next and not way.has(next):
				way[next] = way[control] + [side]
				queue.append(next)
	start.grab_focus()
	await _frames(4)
	return way.get(goal, [])


func _press(button: JoyButton) -> void:
	await _hold(button, 0.0)


func _hold(button: JoyButton, seconds: float) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		await _frames(2)
		if down and seconds > 0.0:
			await get_tree().create_timer(seconds).timeout


func _stick(to: Vector2) -> void:
	for value: Vector2 in [to, Vector2.ZERO]:
		for axis: JoyAxis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
			var event := InputEventJoypadMotion.new()
			event.axis = axis
			event.axis_value = value.x if axis == JOY_AXIS_LEFT_X else value.y
			Input.parse_input_event(event)
		await _frames(2)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await _frames(2)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _until(done: Callable) -> void:
	var end := Time.get_ticks_msec() + 20000
	while not done.call():
		if Time.get_ticks_msec() > end:
			_check(false, "Zeit abgelaufen")
			return
		await get_tree().process_frame
