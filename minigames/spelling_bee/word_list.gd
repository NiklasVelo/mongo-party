extends RefCounted
## Wörter von „Spelling Bee“ aus assets/woerter/spelling_bee.txt (Aufbau: siehe Kopf der Datei).

const Rules := preload("res://minigames/spelling_bee/rules.gd")
const PATH := "res://assets/woerter/spelling_bee.txt"

## Stufe -> Wörter
static var _words: Dictionary = {}
## Schon dran gewesen, seit der Server läuft: klein geschriebenes Wort -> true
static var _used: Dictionary = {}


static func words(level: int) -> Array[String]:
	if _words.is_empty():
		var file := FileAccess.open(PATH, FileAccess.READ)
		if file == null:
			push_error("Wörter fehlen: " + PATH)
		_words = parse(file.get_as_text() if file else "")
	var result: Array[String] = []
	result.assign(_words.get(level, []))
	return result


## Zufälliges Wort der Stufe. Wiederholt sich erst, wenn alle der Stufe dran waren.
static func pick(level: int) -> String:
	var all := words(level)
	if all.is_empty():
		return "Ersatzwort"
	var fresh := all.filter(func(w: String) -> bool: return not _used.has(Rules.fold(w)))
	if fresh.is_empty():
		for w in all:
			_used.erase(Rules.fold(w))
		fresh = all
	var word: String = fresh.pick_random()
	_used[Rules.fold(word)] = true
	return word


## Zeilen: „[Stufe]“, ein Wort, leer oder „# Kommentar“. Zeilen, die niemand tippen könnte,
## werden übergangen (tools/spelling_bee_pruefen.py meldet sie).
static func parse(text: String) -> Dictionary:
	var result := {}
	var level := 0
	for line in text.split("\n"):
		line = line.strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		if line.begins_with("["):
			level = line.trim_prefix("[").trim_suffix("]").to_int()
		elif Rules.clean(line) == line:
			(result.get_or_add(level, []) as Array).append(line)
	return result
