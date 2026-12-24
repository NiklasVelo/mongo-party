class_name Languages
extends RefCounted
## Sprachen des Spiels. Jeder Ordner locale/<Kennung>/ mit einer language.json ist eine Sprache und wird
## beim Start von selbst gefunden, auch im exportierten Spiel (include_filter in export_presets.cfg). Die
## Texte stehen in den übrigen JSON-Dateien des Ordners. Aufbau und Anleitung: docs/sprachen.md
##
## Der deutsche Text im Code ist der Schlüssel. Was fehlt oder kaputt ist, bleibt deutsch und steht als
## Warnung im Log. Im TranslationServer liegt immer nur die gewählte Sprache, sonst nähme Godot für
## fehlende Texte die nächstbeste andere.
##
## Zwei Einstellungen, die nichts miteinander zu tun haben:
##   eigene Sprache  Anzeige auf diesem Rechner (Settings.language, --lang)
##   Serversprache   was alle gemeinsam tippen, hören und raten (GameManager.server_language, --server-lang)

## Sprache der Texte im Code; braucht keine Übersetzung und ist immer da.
const ORIGINAL := "de"
const FOLDER := "res://locale"
const HEAD_FILE := "language.json"
const DEFAULT_PLURAL_RULES := "nplurals=2; plural=(n != 1);"

## Kennung -> { "id", "name", "finished", "content": [Minispiele], "plural_rules", "decimal", "folder" }
static var _languages: Dictionary = {}
static var _loaded := false
static var _active := ORIGINAL
static var _translation: Translation = null


# --- Abfragen -----------------------------------------------------------------

static func exists(id: String) -> bool:
	_ensure_loaded()
	return _languages.has(id)


## Fertig übersetzt? Nur solche Sprachen stehen zur Auswahl.
static func is_finished(id: String) -> bool:
	return exists(id) and _languages[id]["finished"]


## Name der Sprache in der Sprache selbst, z. B. „English“.
static func get_language_name(id: String) -> String:
	return _languages[id]["name"] if exists(id) else id


## Kennungen für ein Auswahlfeld: alle fertigen, Deutsch zuerst, dann nach Namen. extra: außerdem diese,
## auch unfertig (die gerade eingestellte, z. B. über --lang).
static func choices(extra: Array = []) -> Array[String]:
	_ensure_loaded()
	var result: Array[String] = []
	for id: String in _languages:
		if is_finished(id) or extra.has(id):
			result.append(id)
	result.sort_custom(func(a: String, b: String) -> bool:
		if (a == ORIGINAL) != (b == ORIGINAL):
			return a == ORIGINAL
		return get_language_name(a).naturalnocasecmp_to(get_language_name(b)) < 0)
	return result


## Bringt diese Sprache eigene Inhalte (Wörter, Stimmen …) für das Minispiel mit? Laut ihrer language.json;
## was mit dem Spiel selbst kommt, steht in MinigameInfo.content_languages.
static func has_content(id: String, minigame_id: String) -> bool:
	return exists(id) and _languages[id]["content"].has(minigame_id)


## Eigene Sprache, die gerade angezeigt wird.
static func active() -> String:
	return _active


## Dezimalzeichen der eigenen Sprache („decimal“ in language.json, sonst Punkt).
static func decimal_sign() -> String:
	return _languages[_active]["decimal"] if _languages.has(_active) else ","


# --- Auswählen ----------------------------------------------------------------

## Zeigt ab jetzt alles in dieser Sprache (Unbekanntes: Deutsch). Wirkt sofort, siehe docs/sprachen.md.
static func apply(id: String) -> void:
	_active = id if exists(id) else ORIGINAL
	if _translation:
		TranslationServer.remove_translation(_translation)
		_translation = null
	if _active != ORIGINAL:
		_translation = _read_texts(_languages[_active])
		TranslationServer.add_translation(_translation)
	if TranslationServer.get_locale() != _active:
		TranslationServer.set_locale(_active) # sagt allen Knoten Bescheid
	elif Engine.get_main_loop():
		Engine.get_main_loop().notification(MainLoop.NOTIFICATION_TRANSLATION_CHANGED)


## Sprache beim Start: Kommandozeile (auch unfertige), dann die gespeicherte, dann die des Systems.
## Die letzten beiden nur, wenn sie fertig sind.
static func choose_start(wish: String, saved: String, system: String) -> String:
	if exists(wish):
		return wish
	if wish != "":
		push_warning("--lang: Sprache „%s“ gibt es nicht (vorhanden: %s)" % [wish, ", ".join(_languages.keys())])
	for id: String in [saved, system, system.get_slice("_", 0)]:
		if is_finished(id):
			return id
	return ORIGINAL


# --- Dateien lesen ------------------------------------------------------------

## Sucht die Sprachen neu. folders: Ordner, in denen Sprachordner liegen (Tests nehmen weitere dazu).
static func read_folders(folders: Array = [FOLDER]) -> void:
	_loaded = true
	_languages = {}
	for folder: String in folders:
		for id in DirAccess.get_directories_at(folder):
			var head := _read_head(folder.path_join(id), id)
			if not head.is_empty():
				_languages[id] = head
	if not _languages.has(ORIGINAL): # Deutsch steckt im Code und geht immer
		_languages[ORIGINAL] = { "id": ORIGINAL, "name": "Deutsch", "finished": true, "content": [],
				"plural_rules": DEFAULT_PLURAL_RULES, "decimal": ",", "folder": "" }


static func _ensure_loaded() -> void:
	if not _loaded:
		read_folders()


static func _read_head(folder: String, id: String) -> Dictionary:
	var path := folder.path_join(HEAD_FILE)
	var raw := _read_json(path)
	if raw.is_empty():
		return {}
	var error := ""
	if RegEx.create_from_string("^[a-z]{2,3}(_[A-Z]{2})?$").search(id) == null:
		error = "der Ordner muss wie eine Sprachkennung heißen, z. B. „en“ oder „pt_BR“"
	elif not raw.get("id") is String or raw["id"] != id:
		error = "„id“ muss wie der Ordner heißen (%s)" % id
	elif not raw.get("name") is String or raw["name"].strip_edges() == "":
		error = "„name“ fehlt"
	elif not raw.get("finished", false) is bool:
		error = "„finished“ muss true oder false sein"
	elif not raw.get("content", []) is Array:
		error = "„content“ muss eine Liste sein"
	elif plural_forms(raw.get("plural_rules", DEFAULT_PLURAL_RULES)) == 0:
		error = "„plural_rules“ ist keine Mehrzahlregel"
	elif not raw.get("decimal", ".") in [".", ","]:
		error = "„decimal“ muss „.“ oder „,“ sein"
	if error != "":
		push_warning("Sprache %s wird übergangen: %s" % [path, error])
		return {}
	return { "id": id, "name": raw["name"], "finished": raw.get("finished", false), "content": raw.get("content", []),
			"plural_rules": raw.get("plural_rules", DEFAULT_PLURAL_RULES), "decimal": raw.get("decimal", "," if id == ORIGINAL else "."), "folder": folder }


## Alle Texte einer Sprache. Dateien, die sich nicht lesen lassen, und falsche Einträge fallen weg.
static func _read_texts(head: Dictionary) -> Translation:
	var result := Translation.new()
	result.locale = head["id"]
	result.plural_rules_override = head["plural_rules"]
	var forms := plural_forms(head["plural_rules"])
	for file in _json_files(head["folder"]):
		var path: String = head["folder"].path_join(file)
		var texts := _read_json(path)
		var problems: Array[String] = []
		for key: String in texts:
			_add_entry(result, key, &"", texts[key], forms, problems)
		if not problems.is_empty():
			push_warning("%s: %d Einträge bleiben deutsch: %s" % [path, problems.size(), "; ".join(problems.slice(0, 5))])
	return result


static func _json_files(folder: String) -> Array[String]:
	var result: Array[String] = []
	for file in DirAccess.get_files_at(folder):
		var json_name := file.trim_suffix(".remap") # so können Dateien im exportierten Spiel heißen
		if json_name.get_extension() == "json" and json_name != HEAD_FILE:
			result.append(json_name)
	result.sort()
	return result


## Ein Eintrag: Text, oder ein Objekt mit "plural" + "forms" (Mehrzahl) bzw. "text" und "contexts"
## { Kontext: Eintrag }. Mehrzahl und "text" zugleich geht nicht, Godot führt beides unter demselben Schlüssel.
static func _add_entry(to: Translation, key: String, context: StringName, value: Variant, forms: int,
		problems: Array[String]) -> void:
	if value is String:
		if value == "": # noch nicht übersetzt
			return
		if placeholders(value) != placeholders(key):
			problems.append("„%s“ (Platzhalter passen nicht)" % key.left(40))
		else:
			to.add_message(key, value, context)
		return
	if not value is Dictionary:
		problems.append("„%s“ (weder Text noch Objekt)" % key.left(40))
		return
	if value.has("text") and not value.has("forms"):
		_add_entry(to, key, context, str(value["text"]), forms, problems)
	if value.has("forms"):
		var list: Variant = value["forms"]
		if not list is Array or list.size() != forms or not list.all(func(f: Variant) -> bool: return f is String):
			problems.append("„%s“ (braucht %d Mehrzahlformen)" % [key.left(40), forms])
		elif list.all(func(f: String) -> bool: return placeholders(f) == placeholders(key) and f != ""):
			to.add_plural_message(key, PackedStringArray(list), context)
		elif list.any(func(f: String) -> bool: return f != ""):
			problems.append("„%s“ (Mehrzahlform fehlt oder Platzhalter passen nicht)" % key.left(40))
	var contexts: Variant = value.get("contexts", {})
	if not contexts is Dictionary or context != &"":
		if value.has("contexts"):
			problems.append("„%s“ („contexts“ falsch)" % key.left(40))
		return
	for name: String in contexts:
		_add_entry(to, key, StringName(name), contexts[name], forms, problems)


## Platzhalter eines Textes: erst %d, %s … in ihrer Reihenfolge, dann {name} sortiert. Eine Übersetzung muss
## dieselben haben. Genauso rechnet tools/sprachen_lib.py.
static func placeholders(text: String) -> Array[String]:
	var result: Array[String] = []
	for found in RegEx.create_from_string("%[-+0-9.*]*[scdoxXfv%]").search_all(text):
		result.append(found.get_string())
	var names: Array[String] = []
	for found in RegEx.create_from_string("\\{[A-Za-z0-9_.]+\\}").search_all(text):
		names.append(found.get_string())
	names.sort()
	return result + names


## Anzahl der Formen einer Mehrzahlregel, 0 = keine gültige Regel.
static func plural_forms(rules: Variant) -> int:
	if not rules is String:
		return 0
	var found := RegEx.create_from_string("^\\s*nplurals\\s*=\\s*([1-6])\\s*;\\s*plural\\s*=[n0-9\\s()%!=<>&|?:]+;?\\s*$").search(rules)
	return found.get_string(1).to_int() if found else 0


static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("Sprachdatei %s fehlt" % path)
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		push_warning("Sprachdatei %s wird übergangen: kein gültiges JSON (Zeile %d: %s)" % [path,
				json.get_error_line() + 1, json.get_error_message()])
		return {}
	if not json.data is Dictionary:
		push_warning("Sprachdatei %s wird übergangen: muss mit { beginnen" % path)
		return {}
	return json.data
