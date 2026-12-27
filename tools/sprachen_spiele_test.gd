extends "res://tools/rundenanzeige_test.gd"
## Passen die Anzeigen IN den Minispielen in jeder übersetzten Sprache an ihren Platz? Spielt jedes Minispiel mit
## 12 Spielern und langen Namen durch den Rundenablauf (solo oder im Team, einmal je Mutation) und schaut laufend nach:
## abgeschnittener Text, Text außerhalb des Bildschirms, gekürzter Text („…“) im HudKit und Texte, die übereinander
## liegen. Deutsch läuft als Vergleich mit: Was dort genauso ist, zählt nicht.
##   godot --headless --path . res://tools/sprachen_spiele_test.tscn -- --nur kartrennen,seifenkiste
##   --zeiten 0.2,30,90   Sekunden nach dem Start, zu denen angehalten und genau geschaut wird; davor läuft das
##                        Spiel vierfach, die letzte Zeit ist also auch, wie lange gespielt wird (Standard 0.2,3,20)
##   --bot                die eigene Figur spielt mit: So kommen mehr Texte vor
##   --ungesehen          nennt die Texte des Minispiels, die in diesem Lauf nie zu sehen waren (die von Hand ansehen),
##                        und wie viel breiter als im Deutschen sie sind
##   --zu-lang "TEXT"     Gegenprobe: macht die Übersetzung dieses deutschen Texts viermal so lang, muss rot werden
## Ohne --nur laufen alle Minispiele, für die es in der Sprache schon eine Datei minispiel_<id>.json gibt.
## Nicht geprüft: Schilder in der Spielwelt (Label3D) und selbst gezeichneter Text ohne HudKit.Draw.
## Testlauf-Teile: 4
## Testlauf-Zeit: 600

const HudKit := preload("res://minigames/shared/hud_kit.gd")
## So viele Bilder hintereinander muss ein Fehler zu sehen sein: Was gerade hereinfliegt, zählt nicht.
const STEADY := 4

var _language := ""
var _found := {} # Sprache -> { Kennung des Funds: Beschreibung }
var _pending := {} # Kennung -> [letzter Blick, wie oft hintereinander]
var _glance := 0
var _shown := {} # alle Texte, die zu sehen waren


func _ready() -> void:
	await _start()
	await _test_finder()
	var split := CmdLine.get_value("teil", "1/1").split("/")
	var part := 0
	for info in MinigameRegistry.all_infos():
		if CmdLine.has_flag("nur"):
			if not CmdLine.get_value("nur").split(",").has(info.id):
				continue
		elif not _languages(info.id).any(func(id: String) -> bool: return FileAccess.file_exists(_texts_of(id, info.id))):
			continue
		part += 1
		if part % maxi(1, int(split[1])) == int(split[0]) % maxi(1, int(split[1])):
			await _test_texts(info)
	_check(part > 0, "kein Minispiel gefunden")
	Languages.apply(Languages.ORIGINAL)
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


static func _languages(_minigame: String) -> Array:
	return Languages.choices(["en"]).filter(func(id: String) -> bool: return id != Languages.ORIGINAL)


static func _texts_of(language: String, minigame: String) -> String:
	return "%s/%s/minispiel_%s.json" % [Languages.FOLDER, language, minigame]


func _test_texts(info: MinigameInfo) -> void:
	var begin := Time.get_ticks_msec()
	_found = {}
	for id: String in [Languages.ORIGINAL] + _languages(info.id):
		_language = id
		_found[id] = {}
		_shown = {}
		Languages.apply(id)
		if id != Languages.ORIGINAL and CmdLine.has_flag("zu-lang"):
			_make_too_long(CmdLine.get_value("zu-lang"))
		seed(1) # beide Sprachen sollen möglichst dasselbe Spiel sehen
		var teams := info.shown_team_counts(MAX)
		if info.supports_solo:
			await _play(info, MAX, 0, "", true)
		if not teams.is_empty():
			await _play(info, MAX, teams[-1], "", not info.supports_solo)
		for mutation in info.mutations:
			await _play(info, MAX, 0 if info.supports_solo or teams.is_empty() else teams[-1], mutation.id)
		if id == Languages.ORIGINAL:
			continue
		var fresh: Array = _found[id].keys().filter(func(key: String) -> bool: return not _found[Languages.ORIGINAL].has(key))
		_check(fresh.is_empty(), "%s (%s):\n  %s" % [info.id, id, "\n  ".join(fresh.map(func(key: String) -> String: return _found[id][key]))])
		_report_unseen(info, id)
	print("%-20s %.1f s, im Deutschen: %s" % [info.id, (Time.get_ticks_msec() - begin) / 1000.0,
			"nichts" if _found[Languages.ORIGINAL].is_empty() else "\n    " + "\n    ".join(_found[Languages.ORIGINAL].values())])


func _make_too_long(key: String) -> void:
	var object := TranslationServer.get_translation_object(_language)
	var text := String(object.get_message(key))
	_check(text != "", "--zu-lang: „%s“ ist nicht übersetzt" % key)
	object.add_message(key, " ".join([text, text, text, text]))


# --- Hinsehen ----------------------------------------------------------------------------

## Statt der Rundenanzeige: genau hinsehen, auch beim Zuschauen und auf den Tafeln danach.
func _look(what: String, game: Minigame, spectating := false, _board: Control = null) -> void:
	if game == null: # Zwischenstand: die Tafeln prüft sprachen_layout_test
		return
	if spectating and not (game.get_script() as Script).source_code.contains("show_spectating("):
		return # dieses Minispiel zeigt „Du schaust zu“ nie so
	for i in STEADY + 1:
		if spectating:
			game.show_spectating(_ids[-1])
		await get_tree().process_frame
		if not is_instance_valid(game) or GameManager.minigame != game:
			return
		_glance_at(what, _controls(game))


func _watch(what: String, game: Minigame) -> void:
	if is_instance_valid(game) and GameManager.minigame == game:
		_glance_at(what, _controls(game))


func _glance_at(what: String, controls: Array) -> void:
	_glance += 1
	var screen := get_viewport().get_visible_rect().grow(1.0)
	var texts: Array = [] # [Knoten, Rechteck] für Überlappungen
	for node: Control in controls:
		var text: String = str(node.get("text")) if node is Label or node is Button or node is RichTextLabel else ""
		if text.strip_edges() == "" or not node.is_visible_in_tree() or _alpha(node) < 0.3:
			continue
		_checks += 1
		_shown[node.atr(text)] = true
		var where := str(node.get_path()).get_slice("/World/", 1)
		var shown := node.atr(text).left(90).replace("\n", " / ")
		if _is_cut(node) and text.count("Alexandra Mey") < 3: # lange Siegerlisten passen auch deutsch nicht
			_note("abgeschnitten", _place(node), "%s: „%s“ (%s)" % [what, shown, where])
		var rect := _shown_rect(node)
		if rect.has_area() and not screen.encloses(rect) and screen.intersects(rect):
			_note("ragt aus dem Bild", _place(node), "%s: „%s“ %s (%s)" % [what, shown, rect, where])
		if rect.has_area():
			texts.append([node, rect, shown])
	for i in texts.size():
		for k in range(i + 1, texts.size()):
			var both: Rect2 = texts[i][1].intersection(texts[k][1])
			if minf(both.size.x, both.size.y) > 4.0 and not texts[i][0].is_ancestor_of(texts[k][0]) and not texts[k][0].is_ancestor_of(texts[i][0]):
				_note("liegt übereinander", _place(texts[i][0]) + " " + _place(texts[k][0]), "%s: „%s“ und „%s“" % [what, texts[i][2], texts[k][2]])
	# HudKit.Draw kürzt selbst und merkt sich, was
	for key: Array in HudKit.Draw._fitted:
		_shown[key[0]] = true
		if HudKit.Draw._fitted[key] != key[0] and not _has_name(key[0]):
			_found[_language]["gekürzt %s %d" % [_key_of(key[0]), key[3]]] = "gekürzt: %s: „%s“ → „%s“" % [what, key[0], HudKit.Draw._fitted[key]]
	HudKit.Draw._fitted.clear()


## Merkt sich einen Fund, sobald er STEADY Blicke lang bestand. place muss in beiden Sprachen gleich sein.
func _note(kind: String, place: String, text: String) -> void:
	var key := kind + " " + place
	var before: Array = _pending.get(key, [-1, 0])
	_pending[key] = [_glance, before[1] + 1 if before[0] == _glance - 1 else 1]
	if _pending[key][1] >= STEADY and not _found[_language].has(key):
		_found[_language][key] = "%s: %s" % [kind, text]


## Ort einer Anzeige ohne die laufenden Nummern, die Godot namenlosen Knoten gibt.
static func _place(node: Control) -> String:
	var names: Array[String] = []
	var at: Node = node
	while at != null and not at is Minigame and names.size() < 12:
		names.push_front("%s:%d" % [at.get_class(), at.get_index()] if String(at.name).begins_with("@") else String(at.name))
		at = at.get_parent()
	return "/".join(names)


## Deutscher Text zu einem gezeichneten, damit ein im Deutschen genauso gekürzter nicht zählt.
static func _key_of(text: String) -> String:
	var object := TranslationServer.get_translation_object(Languages.active()) if Languages.active() != Languages.ORIGINAL else null
	if object:
		for key in object.get_message_list():
			if String(object.get_message(key)) == text:
				return key
	return text


func _has_name(text: String) -> bool:
	return text.contains("Alexandra Mey")


func _is_cut(node: Control) -> bool:
	if node is Label:
		if node.autowrap_mode != TextServer.AUTOWRAP_OFF:
			return node.get_line_count() > node.get_visible_line_count()
		if node.clip_text or node.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING:
			return not _has_name(node.text) and _width(node) > node.size.x + 1.0
	elif node is Button and node.clip_text and node.autowrap_mode == TextServer.AUTOWRAP_OFF:
		return _width(node) > node.size.x + 1.0
	elif node is RichTextLabel and not node.scroll_active and not node.fit_content:
		return node.get_content_height() > node.size.y + 2.0
	return false


func _width(node: Control) -> float:
	return node.get_theme_font("font").get_multiline_string_size(node.atr(node.text), HORIZONTAL_ALIGNMENT_LEFT, -1, node.get_theme_font_size("font_size")).x


## Wo der Text wirklich steht. _text_rect der Rundenanzeige misst node.text; hier zählt der übersetzte.
func _shown_rect(node: Control) -> Rect2:
	if node is Button or node is RichTextLabel:
		return node.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, node.size)
	return node.get_global_transform_with_canvas() * _text_rect(node)


func _text_rect(label: Label) -> Rect2:
	var original := label.text
	var font := label.get_theme_font("font")
	var wrap := label.size.x if label.autowrap_mode != TextServer.AUTOWRAP_OFF else -1.0
	var text := font.get_multiline_string_size(label.atr(original), label.horizontal_alignment, wrap, label.get_theme_font_size("font_size"))
	if label.max_lines_visible < 0 and wrap < 0.0:
		text.y = minf(text.y, label.size.y)
	if label.clip_text or label.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING:
		text = text.min(label.size) # weiter reicht er nicht
	var free := label.size - text
	var at := Vector2.ZERO
	match label.horizontal_alignment:
		HORIZONTAL_ALIGNMENT_CENTER: at.x = free.x * 0.5
		HORIZONTAL_ALIGNMENT_RIGHT: at.x = free.x
	match label.vertical_alignment:
		VERTICAL_ALIGNMENT_CENTER: at.y = free.y * 0.5
		VERTICAL_ALIGNMENT_BOTTOM: at.y = free.y
	return Rect2(at, text)


# --- Welche Texte kamen nie vor? -----------------------------------------------------------

func _report_unseen(info: MinigameInfo, id: String) -> void:
	if not FileAccess.file_exists(_texts_of(id, info.id)):
		print("  %s: noch keine Datei %s" % [info.id, _texts_of(id, info.id)])
		return
	var texts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_texts_of(id, info.id)))
	var all := "\n\n".join(_shown.keys())
	var unseen: Array[String] = []
	for key: String in texts:
		if not _forms(texts[key]).any(func(form: String) -> bool: return _pattern(form).search(all) != null):
			unseen.append(key)
	print("  %s (%s): %d von %d Texten waren zu sehen" % [info.id, id, texts.size() - unseen.size(), texts.size()])
	if CmdLine.has_flag("ungesehen"):
		for key in unseen:
			var wider := 100.0 * _longest(_forms(texts[key])) / maxf(1.0, _longest([key])) - 100.0
			print("    nie zu sehen: ", key.replace("\n", "\\n"), "  (%d %% breiter)" % roundi(wider) if wider > 10.0 else "")


static func _longest(texts: Array) -> float:
	return texts.map(func(text: String) -> float: return ThemeDB.fallback_font.get_multiline_string_size(text).x).max()


static func _forms(entry: Variant) -> Array:
	if entry is String:
		return [entry]
	return entry.get("forms", []) + ([entry["text"]] if entry.has("text") else []) + entry.get("contexts", {}).values().filter(func(v: Variant) -> bool: return v is String)


## Suchmuster für einen Text mit Platzhaltern.
static func _pattern(text: String) -> RegEx:
	var result := ""
	var at := 0
	for found in RegEx.create_from_string("%[-+0-9.]*[sdf%]|\\{[a-z0-9_.]+\\}").search_all(text):
		result += _escape(text.substr(at, found.get_start() - at)) + "(?s:.{0,200}?)"
		at = found.get_end()
	return RegEx.create_from_string(result + _escape(text.substr(at)))


static func _escape(text: String) -> String:
	return RegEx.create_from_string("[\\\\^$.|?*+()\\[\\]{}]").sub(text, "\\$0", true)


# --- Findet der Test überhaupt etwas? ---------------------------------------------------------

## Vier absichtlich zu lange Texte: Jeder muss gemeldet werden, der passende nicht.
func _test_finder() -> void:
	_language = "probe"
	_found["probe"] = {}
	var layer := HudKit.Layer.new()
	add_child(layer)
	var long := "Dieser Text ist mit Absicht viel zu lang für seinen Platz"
	var fits := _probe(layer, "Passt", Vector2(100, 100), Vector2(300, 30))
	var clipped := _probe(layer, long, Vector2(100, 200), Vector2(120, 30))
	clipped.clip_text = true
	clipped.size = Vector2(120, 30)
	var _outside := _probe(layer, long, Vector2(1000, 300), Vector2(120, 30))
	var _left := _probe(layer, long, Vector2(100, 400), Vector2(120, 30))
	var _right := _probe(layer, "Nachbar", Vector2(260, 400), Vector2(120, 30))
	HudKit.Draw.fit(long, ThemeDB.fallback_font, 16, 100.0)
	for i in STEADY:
		await get_tree().process_frame
		_glance_at("Probe", layer.get_children())
	var kinds: Array = _found["probe"].values().map(func(text: String) -> String: return text.get_slice(":", 0))
	kinds.sort()
	_check(kinds == ["abgeschnitten", "gekürzt", "liegt übereinander", "ragt aus dem Bild"], "Gegenprobe: gefunden wurde nur %s" % [_found["probe"].values()])
	_check(not _found["probe"].values().any(func(text: String) -> bool: return text.contains(fits.text)), "Gegenprobe: passender Text gemeldet")
	layer.free()


func _probe(layer: Node, text: String, at: Vector2, size: Vector2) -> Label:
	var label := Label.new()
	label.text = text
	layer.add_child(label)
	label.position = at
	label.size = size
	return label
