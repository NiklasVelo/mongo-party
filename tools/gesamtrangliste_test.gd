extends Node
## Fenster „Gesamtrangliste“ (ui/overall_panel.gd, docs/gesamtrangliste.md), ohne Fenster und ohne echten Dienst:
##   godot --headless --path . res://tools/gesamtrangliste_test.tscn -- --accounts-url http://127.0.0.1:9
## Liste, leere Liste, Dienst weg, älterer Dienst, unsinnige Antwort; eigener Platz immer zu sehen; Woche, Monat und gesamt mit
## Maus, Tastatur und Controller; Deutsch und Englisch; Knöpfe in Hauptmenü und Lobby. Mit „-- --bilder ORDNER“ (braucht ein
## Fenster) speichert es Bilder. Die Punkte rechnet der Dienst: account_service/tests/test_overall.py
## Testlauf-Argumente: --accounts-url http://127.0.0.1:9

const CmdLine := preload("res://core/cmdline.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const OverallPanel := preload("res://ui/overall_panel.gd")
const MainMenu := preload("res://ui/main_menu.tscn")
const Lobby := preload("res://lobby/lobby_screen.tscn")
const NAMES := ["Mika", "[b]Lena[/b]", "Ein ganz langer Name", "Nora", "Finn", "Ben", "Fertig", "Tim"]

var _failed := 0
var _checks := 0
var _ui: CanvasLayer


class FakePanel extends OverallPanel:
	var answers := {} # Zeitraum -> Antwort
	var asked: Array = []
	var late := {}
	signal release

	func _fetch(period: String) -> Dictionary:
		asked.append(period)
		var r: Variant = answers.get(period)
		if r == null: # hängt, bis der Test loslässt
			await release
			return late
		return r


static func ok_answer(count: int, own_place: int, total := 0) -> Dictionary:
	var entries: Array = []
	for i in count:
		entries.append({ "place": i + 1, "name": NAMES[i % NAMES.size()], "points": 200 - i, "wins": 40 - i % 40, "rounds": 120 + i, "me": i + 1 == own_place })
	return { "ok": true, "status": 200, "data": { "entries": entries, "total": maxi(total, count), "rules": { "places": 10, "wins": 5 },
			"ends_at": Time.get_unix_time_from_system() + 2.5 * 86400,
			"me": { "place": own_place if own_place > 0 else null, "points": 7, "wins": 3, "rounds": 9 } } }


static func failed(status: int) -> Dictionary:
	return { "ok": false, "status": status, "data": {}, "error": "x", "message": "Anmeldedienst nicht erreichbar." }


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	PartyTheme.install()
	get_tree().node_added.connect(PartyTheme.on_node_added)
	GameManager.set_process(false)
	Account._persist = false
	Account.base_url = "http://127.0.0.1:9" # auch beim Aufruf ohne --accounts-url nie der echte Dienst
	Account.token = "test"
	Account.display_name = "Tester"
	add_child(MenuPad.new())
	_ui = CanvasLayer.new()
	add_child(_ui)
	if CmdLine.get_value("bilder") != "":
		await _pictures(CmdLine.get_value("bilder"))
		get_tree().quit()
		return
	for lang: String in ["de", "en"]:
		Languages.apply(lang)
		await _test_states(lang)
		await _test_buttons(lang)
	Languages.apply("de")
	await _test_nonsense()
	await _test_switching()
	await _test_late_answer()
	print("Gesamtrangliste: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed else 0)


func _open(week: Variant, month: Variant = null, all: Variant = null) -> FakePanel:
	var panel := FakePanel.new()
	panel.late = ok_answer(3, 1)
	panel.answers = { "week": week, "month": month, "all": all }
	_ui.add_child(panel)
	await _wait(0.45) # Fenster blenden ein
	return panel


# --- Was zu sehen ist ---------------------------------------------------------------------------------

func _test_states(lang: String) -> void:
	var german := lang == "de"
	# Volle Liste, selbst weit hinten
	var panel := await _open(ok_answer(100, 0, 250))
	panel.show_answer(ok_answer(100, 180, 250))
	await _frames(3)
	_check(panel.list.get_child_count() == 101 and _has(panel.list, "100 von 250" if german else "top 100 of 250"), "%s: 100 Zeilen und der Hinweis auf mehr" % lang)
	_check(_has(panel.own, "180.") and _has(panel.own, "Tester") and _has(panel.own, "7"), "%s: eigener Platz unter der Liste: %s" % [lang, _texts(panel.own)])
	_check(_texts(panel.list).slice(0, 5) == ["1.", "Mika", "40", "120", "200"], "%s: erste Zeile %s" % [lang, _texts(panel.list).slice(0, 5)])
	_check(_texts(panel.list).has("[b]Lena[/b]") and _texts(panel.list).has("Fertig"), "%s: Namen bleiben, wie sie sind" % lang)
	_check(_has(panel, "10 Punkte" if german else "10 points") and _has(panel, "Noch 3 Tage." if german else "3 days left."), "%s: Erklärung und Restzeit" % lang)
	_check(not panel.retry.visible, "%s: nichts zu wiederholen" % lang)
	_check_inside(panel, "%s, volle Liste" % lang)
	_check_language(panel, lang)
	await _check_columns(panel, true, "%s, volle Liste" % lang)
	# Gegen das Rollen: Der eigene Platz bleibt stehen
	(panel.list.get_parent() as ScrollContainer).scroll_vertical = 2000
	await _frames(2)
	_check(panel.get_global_rect().encloses(panel.own.get_global_rect()) and panel.own.is_visible_in_tree(), "%s: eigener Platz nach dem Rollen" % lang)
	# Kurze Liste ohne Rollbalken, danach wieder mit
	for count: int in [3, 40, 3]:
		panel.show_answer(ok_answer(count, 2))
		await _check_columns(panel, count > 3, "%s, %d Zeilen" % [lang, count])
	# Noch niemand, selbst noch nicht, nicht angemeldet
	panel.show_answer(ok_answer(0, 0))
	_check(_has(panel.list, "niemand Punkte" if german else "Nobody has any points") and not panel._head.visible, "%s: leere Liste: %s" % [lang, _texts(panel.list)])
	_check(_has(panel.own, "noch keine Punkte" if german else "don't have any points"), "%s: selbst ohne Punkte" % lang)
	await _frames(2)
	_check_inside(panel, "%s, leer" % lang)
	_check_language(panel, lang)
	var guest := ok_answer(3, 0)
	guest["data"]["me"] = null
	panel.show_answer(guest)
	_check(_has(panel.own, "Melde dich an" if german else "Log in"), "%s: ohne Anmeldung" % lang)
	# Dienst weg, kaputt, von vor der Rangliste
	for status: int in [0, 503, 404]:
		panel.show_answer(failed(status))
		await _frames(2)
		var wanted := ("gibt es noch nicht" if german else "isn't available yet") if status == 404 else ("nicht erreichbar" if german else "can't be reached")
		_check(_has(panel.list, wanted) and panel.retry.visible == (status != 404) and panel.own.get_child_count() == 0, "%s: Status %d: %s" % [lang, status, _texts(panel.list)])
		_check_inside(panel, "%s, Status %d" % [lang, status])
		_check_language(panel, lang)
	panel.answers["week"] = ok_answer(3, 2)
	panel.show_answer(failed(0))
	panel.retry.pressed.emit()
	await _frames(2)
	_check(panel.list.get_child_count() == 3 and panel.asked == ["week", "week"], "%s: noch einmal laden" % lang)
	panel.free()


## Antworten, die kein Dienst schicken sollte: kein Skriptfehler, kein leeres Fenster.
func _test_nonsense() -> void:
	var panel := await _open(ok_answer(3, 1))
	for data: Dictionary in [{}, { "entries": "x", "me": [], "rules": 5, "total": "viele" }, { "entries": [5, null, {}, { "place": "x", "name": null }], "me": {}, "ends_at": null }]:
		panel.show_answer({ "ok": true, "status": 200, "data": data })
		await _frames(1)
		_check(panel.list.get_child_count() > 0 and panel.own.get_child_count() == 1, "unsinnige Antwort %s" % data)
	panel.free()


func _test_buttons(lang: String) -> void:
	NetworkManager.mode = NetworkManager.Mode.CLIENT
	NetworkManager.set("_joined", true)
	for id in range(1, 13):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": false, "order": id, "cosmetics": {} }
	for scene: PackedScene in [Lobby, MainMenu]:
		var what := "%s, %s" % [lang, scene.resource_path.get_file()]
		var screen: Control = scene.instantiate()
		_ui.add_child(screen)
		if scene == MainMenu: # so voll, wie es werden kann
			screen._private_button.visible = true
			screen._servers_button.visible = true
		await _wait(0.45)
		var button: Button = screen._overall_button
		_check(button.is_visible_in_tree(), "%s: Knopf ist da" % what)
		_check(get_viewport().get_visible_rect().encloses(button.get_global_rect()), "%s: Knopf ragt aus dem Bild: %s" % [what, button.get_global_rect()])
		if scene == MainMenu:
			_check(get_viewport().get_visible_rect().encloses((screen.get_node("Center/Panel") as Control).get_global_rect()),
					"%s: Menüfeld ragt aus dem Bild: %s" % [what, (screen.get_node("Center/Panel") as Control).get_global_rect()])
		button.pressed.emit()
		var panel := screen.get_child(-1) as OverallPanel
		_check(panel != null, "%s: Knopf öffnet die Rangliste" % what)
		for i in 100: # Port 9 antwortet nicht: echter Weg über Account.fetch_overall
			if panel.retry.visible:
				break
			await _wait(0.05)
		_check(panel.retry.visible and _has(panel.list, "can't be reached" if lang == "en" else "nicht erreichbar"), "%s: Dienst nicht da: %s" % [what, _texts(panel.list)])
		screen.free()
	Account.base_url = ""
	var guest: Control = MainMenu.instantiate()
	_ui.add_child(guest)
	_check(not guest._overall_button.visible, "ohne Konten kein Knopf")
	guest.free()
	Account.base_url = "http://127.0.0.1:9"
	NetworkManager.players.clear()
	NetworkManager.set("_joined", false)
	NetworkManager.mode = NetworkManager.Mode.OFFLINE


# --- Bedienen -----------------------------------------------------------------------------------------

func _test_switching() -> void:
	var panel := await _open(ok_answer(30, 1), ok_answer(2, 1), ok_answer(5, 1))
	_check(_focus() == panel.tabs[0] and _pressed(panel) == [true, false, false], "am Anfang die Woche, Fokus auf ihrem Knopf")
	# Maus
	_click(panel.tabs[2])
	await _frames(3)
	_check(panel.shown == 2 and panel.list.get_child_count() == 5 and _pressed(panel) == [false, false, true], "Maus: gesamt")
	_check(not _has(panel, "Noch 3 Tage."), "gesamt hat kein Ende")
	# Tastatur
	panel.tabs[2].grab_focus()
	await _key(KEY_LEFT)
	_check(_focus() == panel.tabs[1], "Tastatur: nach links")
	await _key(KEY_ENTER)
	_check(panel.shown == 1 and panel.list.get_child_count() == 2, "Tastatur: Monat")
	await _key(KEY_LEFT)
	await _key(KEY_ENTER)
	for i in 25:
		await _key(KEY_DOWN)
	var scroll: ScrollContainer = panel.list.get_parent()
	_check(panel.list.is_ancestor_of(_focus()) and scroll.scroll_vertical > 200, "Tastatur: durch die Liste rollen (%d)" % scroll.scroll_vertical)
	# Controller: RB blättert, das Steuerkreuz rollt, B schließt
	await _button(JOY_BUTTON_RIGHT_SHOULDER)
	await _button(JOY_BUTTON_RIGHT_SHOULDER)
	_check(panel.shown == 2, "Controller: RB blättert weiter (%d)" % panel.shown)
	await _button(JOY_BUTTON_RIGHT_SHOULDER)
	_check(panel.shown == 0 and panel.list.get_child_count() == 30, "Controller: nach gesamt kommt die Woche")
	_check(_focus() != null and panel.is_ancestor_of(_focus()), "Controller: Der Fokus geht beim Blättern nicht verloren")
	panel.tabs[0].grab_focus()
	for i in 25:
		await _button(JOY_BUTTON_DPAD_DOWN)
	_check(panel.list.is_ancestor_of(_focus()) and scroll.scroll_vertical > 200, "Controller: durch die Liste rollen (%d)" % scroll.scroll_vertical)
	await _button(JOY_BUTTON_B)
	_check(not is_instance_valid(panel), "Controller: B schließt")
	MenuPad.using = false


## Wer schnell umschaltet, sieht nie die Antwort auf den vorigen Knopf.
func _test_late_answer() -> void:
	var panel := await _open(null, ok_answer(2, 1))
	_check(panel.list.get_child_count() == 0 and panel._status.text != "", "lädt noch")
	panel.show_period(1)
	panel.release.emit()
	await _frames(2)
	_check(panel.list.get_child_count() == 2, "späte Antwort der Woche überschreibt den Monat nicht")
	panel.show_period(0)
	panel.on_back()
	panel.release.emit() # Fenster ist schon zu
	await _frames(2)


# --- Bilder -------------------------------------------------------------------------------------------

func _pictures(folder: String) -> void:
	for lang: String in ["de", "en"]:
		Languages.apply(lang)
		var list_ := ok_answer(40, 17, 40)
		var people := ["Mika", "Lena", "Nora", "Finn", "Ben", "Tim", "Jule", "Oskar", "Pia", "Emil"]
		for i in 40:
			list_["data"]["entries"][i].merge({ "name": "%s%s" % [people[i % 10], "" if i < 10 else str(i)], "points": 96 - i * 2, "wins": 38 - i % 9 * 3, "rounds": 140 - i * 2 }, true)
		list_["data"]["me"] = { "place": 17, "points": 64, "wins": 14, "rounds": 108 }
		var panel := await _open(list_)
		await _wait(0.6)
		await _save(folder, "gesamtrangliste_" + lang)
		panel.show_answer(ok_answer(4, 2))
		await _wait(0.3)
		await _save(folder, "gesamtrangliste_kurz_" + lang)
		if lang == "de":
			panel.show_answer(failed(0))
			await _wait(0.3)
			await _save(folder, "gesamtrangliste_offline")
		panel.free()
	Languages.apply("de")
	var menu: Control = MainMenu.instantiate()
	_ui.add_child(menu)
	menu._private_button.visible = true
	menu._servers_button.visible = true
	await _wait(1.0)
	await _save(folder, "gesamtrangliste_menue")
	menu.free()


func _save(folder: String, file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder.path_join(file + ".png"))


# --- Hilfen -------------------------------------------------------------------------------------------

func _focus() -> Control:
	return get_viewport().gui_get_focus_owner()


func _pressed(panel: OverallPanel) -> Array:
	return panel.tabs.map(func(tab: Button) -> bool: return tab.button_pressed)


func _texts(root: Node) -> Array:
	return root.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.atr(label.text) if label.can_auto_translate() else label.text)


func _has(root: Node, part: String) -> bool:
	return _texts(root).any(func(text: String) -> bool: return text.contains(part))


func _check_language(root: Node, lang: String) -> void:
	if lang != "en":
		return
	for node: Control in root.find_children("*", "Control", true, false):
		if not (node is Label or node is Button) or not node.can_auto_translate():
			continue
		var text := node.atr(str(node.get(&"text")))
		for part: String in ["ä", "ö", "ü", "ß", "„", "Punkt", "Platz", "Spieler", "Runden", "Siege", "Woche", "Monat", "Gesamt"]:
			_check(not text.contains(part), "deutscher Rest: „%s“" % text)


## Siege, Runden und Punkte stehen im Kopf, in der Liste und in der eigenen Zeile genau untereinander.
func _check_columns(panel: OverallPanel, bar: bool, what: String) -> void:
	await _frames(4)
	_check((panel.list.get_parent() as ScrollContainer).get_v_scroll_bar().visible == bar, "%s: Rollbalken %s" % [what, "fehlt" if bar else "ist da"])
	var ends := func(root: Node) -> Array:
		return root.find_children("*", "Label", true, false).slice(-3).map(func(label: Label) -> float: return label.get_global_rect().end.x)
	var wanted: Array = ends.call(panel.list.get_child(0))
	_check(ends.call(panel.own) == wanted, "%s: eigene Zeile endet bei %s, die Liste bei %s" % [what, ends.call(panel.own), wanted])
	_check(ends.call(panel._head) == wanted, "%s: Spaltenkopf endet bei %s, die Liste bei %s" % [what, ends.call(panel._head), wanted])


func _check_inside(root: Control, what: String) -> void:
	var screen := root.get_viewport_rect().grow(1.0)
	for control: Control in root.find_children("*", "Control", true, false):
		if control.is_visible_in_tree() and not control is ColorRect and not root.list.is_ancestor_of(control) and control != root.list:
			_check(screen.encloses(control.get_global_rect()), "%s: %s ragt aus dem Bild: %s" % [what, control.get_class(), control.get_global_rect()])


func _click(control: Control) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = control.get_global_rect().get_center()
		get_viewport().push_input(event, true)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await _frames(2)


func _button(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		await _frames(2)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		print("FEHLER  ", what)
