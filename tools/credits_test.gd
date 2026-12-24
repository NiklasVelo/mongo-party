extends Node
## Test von „Credits und Lizenzen“ (als Szene, weil das Fenster die Autoloads braucht):
##   godot --headless --path . res://tools/credits_test.tscn
## - Inhalt: Jede Quelle mit Namensnennung (CC BY, MIT) aus den Quellenlisten ist genannt, Josh als Komponist, und
##   zu jeder Lizenz der Bibliotheken in Godot liegt der volle Text bei.
## - Datei neben dem Spiel: enthält alles, was das Fenster zeigt; tools/release.sh packt sie ein.
## - Fenster: passt in jedes Seitenverhältnis, lässt sich mit Tasten und Controller bis zum Ende blättern und bedienen.
## Endet mit 0 (alles gut) oder 1.

const Credits := preload("res://core/credits.gd")
const CreditsPanel := preload("res://ui/credits_panel.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const WINDOWS: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1280, 800), Vector2i(1024, 768),
		Vector2i(800, 600), Vector2i(3440, 1440), Vector2i(3840, 1080)]
## Sprache -> [Überschrift, Text] des allgemeinen KI-Hinweises, wie er zu lesen ist
const AI_NOTE := { "de": ["Einsatz von KI", "Einige Elemente im Spiel können mit KI erzeugt sein."],
		"en": ["Use of AI", "Some elements in the game may have been created with AI."] }

var _failed := 0
var _checks := 0


func _ready() -> void:
	PartyTheme.install()
	get_tree().node_added.connect(PartyTheme.on_node_added)
	_test_sources()
	_test_licenses()
	_test_file()
	await _test_ai_note()
	for window in WINDOWS:
		await _test_layout(window)
	await _test_controls()
	print("Credits: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed else 0)


func _names() -> String:
	return "\n".join(Credits.ENTRIES.map(func(e: Array) -> String: return "\n".join(PackedStringArray(e))))


## Was in den Quellenlisten eine Nennung verlangt, muss mit seiner Adresse in den Credits stehen.
func _test_sources() -> void:
	var names := _names()
	var link := RegEx.create_from_string("https?://([^\\s)|,]+)|(github\\.com/[^\\s)|,]+)")
	var found := 0
	var blocks: Array[String] = []
	for line in FileAccess.get_file_as_string("res://assets/sounds/QUELLEN.md").split("\n"):
		if line.begins_with("|"):
			blocks.append(line)
	blocks.append_array(Array(FileAccess.get_file_as_string("res://assets/musik/QUELLE.txt").split("\n\n")))
	for id in DirAccess.get_directories_at("res://assets/klavier"):
		var track: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/klavier/%s/noten.json" % id))
		blocks.append("%s %s" % [track["lizenz"], str(track["quelle"]).replace("(iis-mctl/", "(github.com/iis-mctl/")])
	for block in blocks:
		if not ("CC BY" in block or "MIT)" in block):
			continue
		found += 1
		var links := link.search_all(block)
		_check(not links.is_empty(), "Quelle ohne Adresse: %s" % block.left(80))
		for hit in links:
			var address := (hit.get_string(1) + hit.get_string(2)).trim_suffix("/")
			_check(address in names, "In den Credits fehlt %s" % address)
	_check(found == 6, "%d Quellen mit Namensnennung gefunden statt 6 (jubel, reifen, intro, 2 Bagatellen, 9. Sinfonie)" % found)
	for name: String in ["Josh (devjosh8)", "Alexander Holm", "Gregor Quendel", "Tom Haigh", "qubodup", "Werner Goebl",
			"Copyright (c) 2024 Chia", "Bonislawsky", "Supertone", "Godot Engine contributors"]:
		_check(name in names, "In den Credits fehlt „%s“" % name)


func _test_licenses() -> void:
	var texts := {}
	for entry: Array in Credits.license_texts():
		_check(not str(entry[1]).is_empty(), "Lizenztext „%s“ ist leer" % entry[0])
		texts[entry[0]] = entry[1]
	_check("Copyright (c) 2024 Chia" in texts["S3: A symbolic music dataset"]
			and "THE SOFTWARE IS PROVIDED" in texts["S3: A symbolic music dataset"], "MIT-Vermerk des S3-Datensatzes unvollständig")
	_check(str(texts["Apache-2.0"]).length() > 10000, "Apache-Lizenz nicht im vollen Wortlaut")
	for component: Dictionary in Engine.get_copyright_info():
		_check(component["name"] in texts[Credits.LIBRARIES], "Bibliothek fehlt: %s" % component["name"])
		for part: Dictionary in component["parts"]:
			for id in str(part["license"]).replace(" or ", " and ").split(" and "):
				_check(texts.has(id), "%s: Der Text zur Lizenz „%s“ fehlt" % [component["name"], id])


func _test_file() -> void:
	var text := Credits.file_text()
	for entry: Array in Credits.ENTRIES + Credits.license_texts():
		_check(entry[0] in text and entry[1] in text, "In der Datei fehlt „%s“" % entry[0])
	for script: String in ["release.sh", "experimental_build.sh"]:
		_check(Credits.FILE_NAME in FileAccess.get_file_as_string("res://tools/" + script), "tools/%s packt die Datei nicht ein" % script)


## Die Datei neben dem Spiel ist immer deutsch, das Fenster folgt der eigenen Sprache.
func _test_ai_note() -> void:
	_check("\n%s\n%s\n" % AI_NOTE["de"] in Credits.file_text(), "In der Datei fehlt der KI-Hinweis")
	for language: String in AI_NOTE:
		Languages.apply(language)
		var opened := await _open(Vector2i(1280, 720))
		var list: Rect2 = opened[1]._scroll.get_global_rect()
		var shown: Array = opened[1]._names.get_children().filter(func(label: Label) -> bool:
			return list.encloses(label.get_global_rect())).map(func(label: Label) -> String: return label.atr(label.text))
		for line: String in AI_NOTE[language]:
			_check(line in shown, "Im Fenster (%s) ist „%s“ nicht zu lesen" % [language, line])
		opened[0].queue_free()
		await _frames(1)
	Languages.apply(Languages.ORIGINAL)


## Größe der Oberfläche in einem Fenster (project.godot: canvas_items, 1280×720, „expand“).
func _open(window: Vector2i) -> Array:
	var root := SubViewport.new()
	root.size = Vector2i(Vector2(window) / minf(window.x / 1280.0, window.y / 720.0))
	add_child(root)
	var panel := CreditsPanel.new()
	root.add_child(panel)
	await _frames(4)
	return [root, panel]


func _test_layout(window: Vector2i) -> void:
	var opened := await _open(window)
	var panel: Control = opened[1]
	var screen := Rect2(Vector2.ZERO, opened[0].size)
	for page in 2:
		var where := "%d×%d, Seite %d" % [window.x, window.y, page + 1]
		var frame: Rect2 = panel.find_child("*PanelContainer*", false, false).get_global_rect()
		var list: Rect2 = panel._scroll.get_global_rect()
		_check(screen.encloses(frame), "Fenster ragt aus dem Bild (%s): %s in %s" % [where, frame, screen])
		_check(frame.encloses(list) and list.size.y > 350.0, "Liste passt nicht ins Fenster (%s): %s" % [where, list])
		for button: Button in panel.find_children("*", "Button", true, false):
			var rect := button.get_global_rect()
			_check(frame.encloses(rect) and not list.intersects(rect), "„%s“ liegt falsch (%s): %s" % [button.text, where, rect])
		var right: float = panel._scroll.get_v_scroll_bar().get_global_rect().position.x
		for label: Label in panel._scroll.find_children("*", "Label", true, false):
			if label.is_visible_in_tree():
				var rect := label.get_global_rect()
				_check(rect.position.x >= list.position.x and rect.end.x <= right, "Text seitlich abgeschnitten (%s): „%s“" % [where, label.text.left(30)])
		panel._switch.pressed.emit()
		await _frames(4)
	opened[0].queue_free()
	await _frames(1)


## Ein Knopf dahinter darf den Fokus nie bekommen; geblättert wird bis zur letzten Zeile.
func _test_controls() -> void:
	get_window().size = Vector2i(1280, 720) # ohne Fenster sonst 64×64
	var pad := MenuPad.new() # wie im Spiel (main.gd): A und B, nichts hinter dem Fenster
	add_child(pad)
	move_child(pad, 0)
	var behind := Button.new()
	behind.text = "dahinter"
	add_child(behind)
	var panel := CreditsPanel.new()
	add_child(panel)
	await _frames(4)
	var close: Button = panel.find_children("*", "Button", true, false).back()
	_check(close.has_focus(), "„Fertig“ hat beim Öffnen nicht den Fokus")
	var scroll: ScrollContainer = panel._scroll
	for down: InputEvent in [_key(KEY_DOWN), _pad(JOY_BUTTON_DPAD_DOWN), _stick()]:
		scroll.scroll_vertical = 0
		await _hold(down, 6)
		_check(scroll.scroll_vertical > 0, "%s blättert nicht" % down.as_text())
		_check(close.has_focus(), "%s nimmt „Fertig“ den Fokus" % down.as_text())
	await _hold(_key(KEY_UP), 3)
	_check(close.has_focus(), "Pfeil hoch nimmt „Fertig“ den Fokus")
	await _hold(_key(KEY_LEFT), 1)
	_check(panel._switch.has_focus(), "Pfeil links erreicht „Lizenztexte“ nicht")
	await _hold(_key(KEY_LEFT), 1)
	_check(panel._switch.has_focus(), "Zweiter Pfeil links verlässt das Fenster")
	await _hold(_pad(JOY_BUTTON_A), 1)
	_check(panel._texts != null and panel._texts.is_visible_in_tree(), "Der Knopf A schlägt die Lizenztexte nicht auf")
	await _frames(4)
	_check(scroll.scroll_vertical == 0, "Die Lizenztexte beginnen nicht oben")
	await _hold(_key(KEY_PAGEDOWN), 1)
	_check(scroll.scroll_vertical > 200, "Bild ab blättert nicht")
	await _hold(_key(KEY_END), 1)
	await _frames(2)
	var last: Label = panel._texts.get_child(-1)
	_check(last.get_global_rect().end.y <= scroll.get_global_rect().end.y + 1.0, "Die letzte Zeile ist nicht zu erreichen")
	await _hold(_key(KEY_HOME), 1)
	_check(scroll.scroll_vertical == 0, "Pos1 geht nicht an den Anfang")
	var closed := [false]
	panel.closed.connect(func() -> void: closed[0] = true)
	await _hold(_pad(JOY_BUTTON_B), 1)
	_check(closed[0], "Der Knopf B schließt nicht")
	behind.queue_free()
	pad.queue_free()


func _key(code: Key) -> InputEvent:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	return event


func _pad(button: JoyButton) -> InputEvent:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	return event


func _stick() -> InputEvent:
	var event := InputEventJoypadMotion.new()
	event.axis = JOY_AXIS_LEFT_Y
	event.axis_value = 1.0
	return event


## Taste drücken, so viele Bilder halten, loslassen.
func _hold(event: InputEvent, frames: int) -> void:
	for down: bool in [true, false]:
		var copy := event.duplicate()
		if copy is InputEventJoypadMotion:
			copy.axis_value = 1.0 if down else 0.0
		else:
			copy.pressed = down
		Input.parse_input_event(copy)
		await _frames(frames if down else 2)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _check(ok: bool, text: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: " + text)
