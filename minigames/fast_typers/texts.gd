extends RefCounted
## Die Texte von Fast Typers: deutsch in assets/woerter/fast_typers.txt, andere Serversprachen in
## locale/<Kennung>/content/fast_typers.json. Ungültige Zeilen werden beim Laden übersprungen, damit ein
## Tippfehler in der Datei nie eine Runde unspielbar macht; tools/fast_typers_test.tscn meldet sie.

const PATH := "res://assets/woerter/fast_typers.txt"
## Mutation „Schwäbisch“: gleiche Regeln, eigene Datei.
const SWABIAN_PATH := "res://assets/woerter/fast_typers_schwaebisch.txt"
## Alle Texte sind ähnlich lang, damit jede Runde etwa gleich lange dauert.
const MIN_LENGTH := 140
const MAX_LENGTH := 170
## Auf jeder deutschen Tastatur ohne Umwege tippbar.
const ALLOWED := "abcdefghijklmnopqrstuvwxyzäöüßABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÜ .,!?:;-"
## Andere Sprachen: mit Apostroph, ohne Umlaute; weitere Buchstaben stehen als "letters" in ihrer Datei.
const ALLOWED_ELSEWHERE := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ .,!?:;-'"
const FALLBACK := "Der Zettel mit den lustigen Texten ist leider verschwunden. Vermutlich hat ihn der Hund " \
		+ "gefressen, denn er grinst seit heute Morgen und rülpst ganze Sätze."


## Alle Zeilen der Datei, auch ungültige.
static func read_lines(path := PATH) -> PackedStringArray:
	var lines := PackedStringArray()
	for line in FileAccess.get_file_as_string(path).split("\n"):
		line = line.trim_suffix("\r")
		if line != "" and not line.begins_with("#"):
			lines.append(line)
	return lines


static func load_all(path := PATH) -> PackedStringArray:
	var texts := _valid(read_lines(path), ALLOWED)
	if texts.is_empty():
		texts.append(FALLBACK)
	return texts


## Texte einer anderen Serversprache, leer = es gibt keine (dann gelten die deutschen).
static func load_language(language: String) -> PackedStringArray:
	var content := LanguageContent.read(language, "fast_typers")
	var found: Variant = content.get("texts")
	if not found is Array:
		return PackedStringArray()
	return _valid(PackedStringArray(found.filter(func(text: Variant) -> bool: return text is String)), allowed_in(language))


## Tippbare Zeichen der Texte in dieser Sprache.
static func allowed_in(language: String) -> String:
	if language == Languages.ORIGINAL:
		return ALLOWED
	var letters := str(LanguageContent.read(language, "fast_typers").get("letters", ""))
	return ALLOWED_ELSEWHERE + letters.to_lower() + letters.to_upper()


static func _valid(lines: PackedStringArray, allowed: String) -> PackedStringArray:
	var texts := PackedStringArray()
	for line in lines:
		var error := get_error(line, allowed)
		if error == "":
			texts.append(line)
		else:
			push_warning("Fast Typers: Text übersprungen (%s): %s" % [error, line])
	return texts


## Was an einem Text nicht stimmt ("" = alles gut).
static func get_error(text: String, allowed := ALLOWED) -> String:
	if text.length() < MIN_LENGTH or text.length() > MAX_LENGTH:
		return "%d Zeichen statt %d bis %d" % [text.length(), MIN_LENGTH, MAX_LENGTH]
	for c in text:
		if not allowed.contains(c):
			return "Zeichen „%s“ ist nicht erlaubt" % c
	if text != text.strip_edges() or text.contains("  "):
		return "überflüssiges Leerzeichen"
	return ""
