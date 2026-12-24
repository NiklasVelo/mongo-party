class_name LanguageContent
extends RefCounted
## Inhalte der Sprachspiele je Sprache: Fragen, Wörter, Date-Texte, Aufnahmen. Sie liegen neben den Texten
## der Oberfläche in locale/<Kennung>/content/, eine Datei je Minispiel (<id>.json), und werden dort von
## selbst gefunden. Aufbau und Anleitung: docs/sprachen.md, „Inhalte für eine neue Sprache ergänzen“
##
## Deutsch steht weiter beim Minispiel selbst und ist der Ersatz für alles, was fehlt.
##
## Jeder liest für sich (Wissensabfrage, Mongo Date): eigene Sprache, sonst Serversprache, sonst Deutsch
##   LanguageContent.text("mongo_date", deutsch, GameManager.server_language)
##   LanguageContent.entry("wissensabfrage", frage["id"], frage, ["question", "correct", "wrong"], GameManager.server_language)
##
## Alle benutzen dasselbe (Kritzel-Raten, Fast Typers, Spelling Bee, Pointen-Battle): Serversprache
##   LanguageContent.read(GameManager.server_language, "kritzel_raten").get("words", [])     leer = Deutsch
## Ohne solche Datei kommt das Minispiel in dieser Serversprache nicht dran (MinigameInfo.has_content_in).

const FOLDER := "content"

static var _cache: Dictionary = {} # Pfad -> Inhalt


## Datei einer Sprache, z. B. für Aufnahmen: path("en", "spelling_bee.bin"). Ob es sie gibt, prüft der Aufrufer.
static func path(language: String, file: String) -> String:
	return Languages.get_folder(language).path_join(FOLDER).path_join(file)


## Inhalt eines Minispiels in dieser Sprache. Fehlt die Datei oder ist sie kaputt: leer. Nicht verändern (Cache).
static func read(language: String, minigame_id: String) -> Dictionary:
	var file := path(language, minigame_id + ".json")
	if not _cache.has(file):
		_cache[file] = Languages.read_json(file) if Languages.exists(language) and FileAccess.file_exists(file) else {}
	return _cache[file]


## Gibt es überhaupt etwas zu spielen? Eine leere Vorlage zählt nicht.
static func available(language: String, minigame_id: String) -> bool:
	return read(language, minigame_id).values().any(func(value: Variant) -> bool:
		return (value is Array or value is Dictionary) and not value.is_empty())


## Übersetzung eines deutschen Textes ("texts" in der Datei) für diesen Rechner.
static func text(minigame_id: String, german: String, server_language: String) -> String:
	for language in _order(server_language):
		var found: Variant = _part(language, minigame_id, "texts").get(german)
		if _fits(found, german):
			return found
	return german


## Übersetzung eines Eintrags mit Kennung ("entries" in der Datei): original, in dem die Felder fields ersetzt sind.
## Ein Eintrag kommt immer ganz aus einer Sprache; fehlt darin ein Feld, gilt die nächste.
static func entry(minigame_id: String, id: String, original: Dictionary, fields: Array, server_language: String) -> Dictionary:
	for language in _order(server_language):
		var found: Variant = _part(language, minigame_id, "entries").get(id)
		if found is Dictionary and fields.all(func(field: String) -> bool: return _fits(found.get(field), original.get(field))):
			var result := original.duplicate(true)
			for field: String in fields:
				result[field] = found[field]
			return result
	return original


## Gelesenes vergessen (Tests, die Dateien ändern).
static func forget() -> void:
	_cache.clear()


## Sprachen, in denen gesucht wird, bevor Deutsch dran ist.
static func _order(server_language: String) -> Array[String]:
	var result: Array[String] = []
	for language: String in [Languages.active(), server_language]:
		if language == Languages.ORIGINAL:
			break
		if not result.has(language):
			result.append(language)
	return result


static func _part(language: String, minigame_id: String, name: String) -> Dictionary:
	var part: Variant = read(language, minigame_id).get(name)
	return part if part is Dictionary else {}


## Passt value an die Stelle des deutschen Textes (oder der Liste von Texten)? "" heißt „noch nicht übersetzt“.
static func _fits(value: Variant, german: Variant) -> bool:
	if value is String and german is String:
		return value.strip_edges() != "" and Languages.placeholders(value) == Languages.placeholders(german)
	return value is Array and german is Array and value.size() == german.size() \
			and range(value.size()).all(func(i: int) -> bool: return _fits(value[i], german[i]))
