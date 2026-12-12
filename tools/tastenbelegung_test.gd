extends Node
## Test der Tastenbelegung (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/tastenbelegung_test.tscn
## Prüft Standardbelegung, Tausch bei Doppelbelegung, gesperrte Tasten, Speichern/Laden,
## die Platzhalter in allen Steuerungstexten und das Fenster mit echten Tastendrücken.
## Die echte Belegung des Spielers bleibt unberührt (eigene Testdatei). Endet mit 0 oder 1.

const KeybindPanel := preload("res://ui/keybind_panel.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const TEST_PATH := "user://tastenbelegung_test.cfg"

var _failed := 0
var _checks := 0


func _ready() -> void:
	Keybinds.path = TEST_PATH
	_remove_test_file()
	get_window().size = Vector2i(1280, 720)
	Keybinds.reset_all()
	_test_defaults()
	_test_texts()
	_test_assign()
	_test_refusal()
	_test_save_load()
	_test_input()
	await _test_panel()
	Keybinds.reset_all()
	_remove_test_file()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _key(physical: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = physical
	return event


func _mouse(button: MouseButton) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	return event


func _remove_test_file() -> void:
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))


# --- Standard und Texte --------------------------------------------------------------------------

func _test_defaults() -> void:
	_check(Keybinds.is_default(), "nicht auf Standard")
	for entry: Dictionary in Keybinds.ACTIONS:
		_check(InputMap.has_action(entry["id"]), "Aktion fehlt: " + entry["id"])
		_check(Keybinds.get_events(entry["id"]).any(func(e: InputEvent) -> bool: return e != null),
				"ohne Standardtaste: " + entry["id"])
		_check(Keybinds.clashes(entry["id"]).is_empty(), "Standard mit Doppelbelegung: %s %s" % [entry["id"], Keybinds.clashes(entry["id"])])
	# Jede eigene Aktion aus project.godot steht im Fenster
	for property in ProjectSettings.get_property_list():
		var name: String = property["name"]
		if name.begins_with("input/") and not name.begins_with("input/ui_"):
			var id := name.trim_prefix("input/")
			_check(Keybinds.ACTIONS.any(func(e: Dictionary) -> bool: return e["id"] == StringName(id)), "nicht im Fenster: " + id)
	_check(Keybinds.label(&"jump") == "Leertaste", "Springen: " + Keybinds.label(&"jump"))
	_check(Keybinds.label(&"crouch") == "Strg/C", "Ducken: " + Keybinds.label(&"crouch"))
	_check(Keybinds.move_label() == "WASD", "Laufen: " + Keybinds.move_label())
	_check(Keybinds.label(&"primary") == "Linksklick" and Keybinds.label(&"aim") == "Rechtsklick", "Maustasten")
	_check(Keybinds.label(&"dash") == "Shift" and Keybinds.label(&"interact") == "E", "Shift/E")


func _test_texts() -> void:
	_check(Keybinds.fill("{move} laufen · {jump} springen · {crouch} ducken") == "WASD laufen · Leertaste springen · Strg/C ducken",
			Keybinds.fill("{move} laufen · {jump} springen · {crouch} ducken"))
	_check(Keybinds.fill("{move_forward.1}/{move_back.1} Gas · {look_back} gedrückt") == "W/S Gas · Mausrad gedrückt",
			Keybinds.fill("{move_forward.1}/{move_back.1} Gas · {look_back} gedrückt"))
	_check(Keybinds.fill("ohne Platzhalter") == "ohne Platzhalter", "Text ohne Platzhalter verändert")
	# Kein Steuerungstext darf einen unbekannten Platzhalter enthalten
	for info in MinigameRegistry.all_infos():
		var texts: Array[String] = [info.controls]
		for mutation in info.mutations:
			texts.append(mutation.controls)
		for text in texts:
			_check(not Keybinds.fill(text).contains("{"), "%s: Platzhalter bleibt stehen: %s" % [info.id, Keybinds.fill(text)])
	# Hinweise folgen der Belegung
	Keybinds.assign(&"reload", 0, _key(KEY_V))
	_check(Keybinds.fill("{reload} nachladen") == "V nachladen", Keybinds.fill("{reload} nachladen"))
	Keybinds.assign(&"move_forward", 0, _key(KEY_UP))
	_check(Keybinds.move_label() == "Pfeil hoch/A/S/D", "Laufen mit Pfeiltaste: " + Keybinds.move_label())
	Keybinds.reset_all()


# --- Neu belegen -----------------------------------------------------------------------------------

func _test_assign() -> void:
	# Springen auf E: Benutzen hatte E und bekommt die Leertaste (Tausch)
	var changed := Keybinds.assign(&"jump", 0, _key(KEY_E))
	_check(changed == ["Benutzen"], "Tausch gemeldet: %s" % [changed])
	_check(Keybinds.label(&"jump") == "E" and Keybinds.label(&"interact") == "Leertaste", "kein Tausch: %s / %s" % [
			Keybinds.label(&"jump"), Keybinds.label(&"interact")])
	_check(Keybinds.label(&"spectate_next") == "E", "Zuschauen verliert E (darf sich die Taste teilen)")
	_check(Keybinds.clashes(&"jump").is_empty(), "nach Tausch noch doppelt")
	_check(not Keybinds.is_default(), "Änderung nicht erkannt")
	# Gleiche Taste auf dem zweiten Platz derselben Aktion: Plätze tauschen
	Keybinds.reset_all()
	Keybinds.assign(&"crouch", 0, _key(KEY_C))
	_check(Keybinds.label(&"crouch") == "C/Strg", "Ducken getauscht: " + Keybinds.label(&"crouch"))
	# Freier Platz bekommt eine Taste, die vorher woanders lag: dort wird es frei
	Keybinds.reset_all()
	Keybinds.assign(&"jump", 1, _key(KEY_W))
	_check(Keybinds.label(&"jump") == "Leertaste/W", "zweite Taste: " + Keybinds.label(&"jump"))
	_check(Keybinds.label(&"move_forward") == "(nicht belegt)", "Vorwärts behält W: " + Keybinds.label(&"move_forward"))
	# Maustaste auf eine Taste-Aktion, Linksklick wandert zu Schießen-Ersatz
	Keybinds.reset_all()
	Keybinds.assign(&"jump", 0, _mouse(MOUSE_BUTTON_LEFT))
	_check(Keybinds.label(&"jump") == "Linksklick" and Keybinds.label(&"primary") == "Leertaste", "Maus-Tausch")
	# Zusatztasten werden nicht mitgespeichert
	Keybinds.reset_all()
	var shifted := _key(KEY_K)
	shifted.shift_pressed = true
	shifted.pressed = true
	Keybinds.assign(&"reload", 0, shifted)
	var stored: InputEventKey = Keybinds.get_events(&"reload")[0]
	_check(stored.physical_keycode == KEY_K and not stored.shift_pressed and not stored.pressed, "Zusatztaste gespeichert")
	# Zuschauen untereinander tauscht, mit dem Spiel nicht
	Keybinds.reset_all()
	Keybinds.assign(&"spectate_prev", 0, _key(KEY_E))
	_check(Keybinds.label(&"spectate_prev") == "E" and Keybinds.label(&"spectate_next") == "Q" and Keybinds.label(&"interact") == "E",
			"Zuschauen: %s/%s" % [Keybinds.label(&"spectate_prev"), Keybinds.label(&"spectate_next")])
	# Löschen
	Keybinds.assign(&"drop", 0, null)
	_check(Keybinds.label(&"drop") == "(nicht belegt)", "Löschen")
	Keybinds.reset_all()
	_check(Keybinds.is_default(), "Zurücksetzen")


func _test_refusal() -> void:
	for key: Key in [KEY_ESCAPE, KEY_F11, KEY_TAB, KEY_1, KEY_8]:
		_check(Keybinds.refusal(_key(key)) != "", "fest vergebene Taste belegbar: %d" % key)
	_check(Keybinds.refusal(_key(KEY_9)) == "", "9 nicht belegbar")
	_check(Keybinds.refusal(_mouse(MOUSE_BUTTON_WHEEL_UP)) != "", "Mausrad drehen belegbar")
	_check(Keybinds.refusal(_mouse(MOUSE_BUTTON_MIDDLE)) == "", "Mausrad drücken nicht belegbar")
	_check(Keybinds.refusal(InputEventJoypadButton.new()) != "", "Gamepad belegbar")


# --- Speichern und Laden ---------------------------------------------------------------------------

func _test_save_load() -> void:
	Keybinds.save()
	_check(not FileAccess.file_exists(TEST_PATH), "Standard legt eine Datei an")
	Keybinds.assign(&"jump", 0, _key(KEY_K))
	Keybinds.assign(&"aim", 1, _key(KEY_Z))
	Keybinds.save()
	_check(FileAccess.file_exists(TEST_PATH), "nicht gespeichert")
	Keybinds.reset_all()
	Keybinds.load_saved()
	_check(Keybinds.label(&"jump") == "K" and Keybinds.label(&"aim") == "Rechtsklick/Z", "geladen: %s, %s" % [
			Keybinds.label(&"jump"), Keybinds.label(&"aim")])
	_check(Keybinds.label(&"move_forward") == "W", "Unverändertes beim Laden verändert")
	# Kaputte Werte werden ignoriert, statt das Spiel zu stören
	var cfg := ConfigFile.new()
	cfg.set_value("keys", "jump", ["key:abc", "mouse:4"])
	cfg.set_value("keys", "reload", "kein Array")
	cfg.set_value("keys", "crouch", ["key:%d" % KEY_ESCAPE, "key:%d" % KEY_X])
	cfg.set_value("keys", "gibtsnicht", ["key:65"])
	cfg.save(TEST_PATH)
	Keybinds.reset_all()
	Keybinds.load_saved()
	_check(Keybinds.label(&"jump") == "(nicht belegt)", "kaputte Belegung: " + Keybinds.label(&"jump"))
	_check(Keybinds.label(&"reload") == "R", "kein Array: " + Keybinds.label(&"reload"))
	_check(Keybinds.label(&"crouch") == "X", "Esc geladen: " + Keybinds.label(&"crouch"))
	_check(not InputMap.has_action(&"gibtsnicht"), "unbekannte Aktion angelegt")
	Keybinds.reset_all()
	Keybinds.save()
	_check(not FileAccess.file_exists(TEST_PATH), "Zurücksetzen löscht die Datei nicht")


## Die InputMap selbst: Eine neu belegte Taste löst die Aktion aus, die alte nicht mehr.
func _test_input() -> void:
	Keybinds.assign(&"jump", 0, _key(KEY_K))
	var press := _key(KEY_K)
	press.pressed = true
	_check(press.is_action_pressed("jump"), "neue Taste springt nicht")
	var space := _key(KEY_SPACE)
	space.pressed = true
	_check(not space.is_action_pressed("jump"), "alte Taste springt noch")
	Keybinds.reset_all()
	_check(space.is_action_pressed("jump") and not press.is_action_pressed("jump"), "Zurücksetzen wirkt nicht")


# --- Fenster ---------------------------------------------------------------------------------------

func _test_panel() -> void:
	var panel := KeybindPanel.new()
	add_child(panel)
	await _frames(3)
	var window: Control = panel.find_child("*PanelContainer*", false, false)
	_check(Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).encloses(window.get_global_rect()),
			"Fenster passt nicht in 1280x720: %s" % window.get_global_rect())
	_check(panel._reset.disabled, "Zurücksetzen ohne Änderung aktiv")
	var button: Button = panel._rows[&"jump"]["buttons"][0]
	_check(button.text == "Leertaste", "Beschriftung: " + button.text)
	# Klick, dann Taste
	button.pressed.emit()
	await _frames(1)
	_check(button.text == KeybindPanel.WAIT_TEXT, "wartet nicht: " + button.text)
	await _press(KEY_J)
	_check(Keybinds.label(&"jump") == "J" and button.text == "J", "J nicht übernommen: " + button.text)
	_check(not panel._reset.disabled, "Zurücksetzen nach Änderung gesperrt")
	# Gesperrte Taste: Hinweis, wartet weiter; Esc bricht ab
	button.pressed.emit()
	await _press(KEY_TAB)
	_check(panel._status.text.contains("fest vergeben") and button.text == KeybindPanel.WAIT_TEXT, "Tab: " + panel._status.text)
	await _press(KEY_ESCAPE)
	_check(button.text == "J" and is_instance_valid(panel) and panel.is_inside_tree(), "Esc beim Warten")
	# Doppelbelegung: Tausch mit Hinweis
	button.pressed.emit()
	await _press(KEY_R)
	_check(Keybinds.label(&"jump") == "R" and Keybinds.label(&"reload") == "J", "Tausch im Fenster")
	_check(panel._status.text.contains("Nachladen"), "Tausch ohne Hinweis: " + panel._status.text)
	# Maustaste
	var second: Button = panel._rows[&"dash"]["buttons"][1]
	second.pressed.emit()
	await _click(MOUSE_BUTTON_XBUTTON1)
	_check(Keybinds.label(&"dash") == "Shift/Maustaste 4", "Maustaste: " + Keybinds.label(&"dash"))
	# Entf löscht
	second.pressed.emit()
	await _press(KEY_DELETE)
	_check(Keybinds.label(&"dash") == "Shift" and second.text == "–", "Entf: " + second.text)
	# Zurücksetzen und Speichern beim Schließen
	panel._reset.pressed.emit()
	_check(Keybinds.is_default() and button.text == "Leertaste", "Zurücksetzen im Fenster")
	button.pressed.emit()
	await _press(KEY_L)
	var closed := [false]
	panel.closed.connect(func() -> void: closed[0] = true)
	await _press(KEY_ESCAPE)
	_check(closed[0], "Esc schließt nicht")
	_check(FileAccess.file_exists(TEST_PATH), "beim Schließen nicht gespeichert")
	await _frames(2)
	# Aus dem Einstellungsfenster erreichbar
	var settings: Control = preload("res://ui/settings_panel.gd").new()
	add_child(settings)
	await _frames(2)
	settings._keys_button.pressed.emit()
	await _frames(2)
	var opened := get_children().filter(func(n: Node) -> bool: return n.get_script() == KeybindPanel)
	_check(opened.size() == 1 and not settings.visible, "Einstellungen öffnen die Tastenbelegung nicht")
	await _press(KEY_ESCAPE)
	await _frames(2)
	_check(settings.visible and is_instance_valid(settings) and settings.is_inside_tree(), "Esc schließt mehr als die Tastenbelegung")
	settings.queue_free()


func _press(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event := _key(key)
		event.keycode = key
		event.pressed = pressed
		get_viewport().push_input(event)
	await _frames(1)


func _click(button: MouseButton) -> void:
	for pressed: bool in [true, false]:
		var event := _mouse(button)
		event.pressed = pressed
		get_viewport().push_input(event)
	await _frames(1)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
