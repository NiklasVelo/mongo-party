extends RefCounted
## Wörter von „Spelling Bee“ aus assets/woerter/spelling_bee.txt (Aufbau: siehe Kopf der Datei).
## Andere Serversprachen: locale/<Kennung>/content/spelling_bee.json, übergeben mit use().

const Rules := preload("res://minigames/spelling_bee/rules.gd")
const PATH := "res://assets/woerter/spelling_bee.txt"
## Kürzere Wörter (3 Buchstaben und weniger) werden nicht vorgelesen, sondern übersprungen.
const MIN_SPOKEN_LENGTH := 4
## Mutation „Schwäbisch“: Zeilen „Wort = Bedeutung“, sonst gleicher Aufbau.
const SWABIAN_PATH := "res://assets/woerter/schwaebisch.txt"

## Stufe -> Wörter
static var _words: Dictionary = {}
## Stufe -> Wörter einer anderen Serversprache, leer = Deutsch
static var _foreign: Dictionary = {}
## Schon dran gewesen, seit der Server läuft: klein geschriebenes Wort -> true
static var _used: Dictionary = {}
## Schwäbisch: Stufe -> Wörter, Wort -> Bedeutung
static var _swabian: Dictionary = {}
static var _meanings: Dictionary = {}


## Ab jetzt die Wörter einer anderen Serversprache: Stufe als Text („1“) -> Liste, wie in der JSON-Datei.
## letters: Buchstaben, die es dort zusätzlich gibt. Leer = Deutsch.
static func use(levels: Dictionary, letters := "") -> void:
	_foreign = {}
	for level: String in levels:
		_foreign[level.to_int()] = (levels[level] as Array).filter(func(w: Variant) -> bool:
			return w is String and w != "" and Rules.clean(w, letters) == w)


static func words(level: int) -> Array[String]:
	if not _foreign.is_empty():
		var found: Array[String] = []
		found.assign(_foreign.get(level, []))
		return found
	if _words.is_empty():
		var file := FileAccess.open(PATH, FileAccess.READ)
		if file == null:
			push_error("Wörter fehlen: " + PATH)
		_words = parse(file.get_as_text() if file else "")
	var result: Array[String] = []
	result.assign(_words.get(level, []))
	return result


## Zufälliges Wort der Stufe. Wiederholt sich erst, wenn alle der Stufe dran waren.
## min_length: kürzere Wörter überspringen (die Stimme spricht sehr kurze Wörter schlecht aus).
## Bliebe die Stufe dadurch leer, zählen wieder alle Wörter der Stufe.
static func pick(level: int, min_length := 0) -> String:
	var all := words(level)
	if all.is_empty():
		return "Ersatzwort" # noloc
	var eligible := all.filter(func(w: String) -> bool: return w.length() >= min_length)
	if not eligible.is_empty():
		all.assign(eligible)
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


# --- Mutation „Schwäbisch“ ----------------------------------------------------------------

static func swabian_words(level: int) -> Array[String]:
	if _swabian.is_empty():
		var file := FileAccess.open(SWABIAN_PATH, FileAccess.READ)
		if file == null:
			push_error("Wörter fehlen: " + SWABIAN_PATH)
		var parsed := parse_swabian(file.get_as_text() if file else "")
		_swabian = parsed[0]
		_meanings = parsed[1]
	var result: Array[String] = []
	result.assign(_swabian.get(level, []))
	return result


## Schwäbisches Wort der Stufe (gibt es keins, aus der nächstleichteren). Ohne Wiederholung wie pick().
static func pick_swabian(level: int) -> String:
	var all := swabian_words(level)
	for lower in range(level - 1, 0, -1):
		if not all.is_empty():
			break
		all = swabian_words(lower)
	if all.is_empty():
		return "Grombiera" # noloc
	var fresh := all.filter(func(w: String) -> bool: return not _used.has(Rules.fold(w)))
	if fresh.is_empty():
		for w in all:
			_used.erase(Rules.fold(w))
		fresh = all
	var word: String = fresh.pick_random()
	_used[Rules.fold(word)] = true
	return word


## Hochdeutsche Bedeutung eines schwäbischen Worts ("" = unbekannt).
static func meaning(word: String) -> String:
	swabian_words(1)
	return _meanings.get(word, "")


## [Stufe -> Wörter, Wort -> Bedeutung]. Untippbare Wörter werden übergangen.
static func parse_swabian(text: String) -> Array:
	var words := {}
	var meanings := {}
	var level := 0
	for line in text.split("\n"):
		line = line.strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		if line.begins_with("["):
			level = line.trim_prefix("[").trim_suffix("]").to_int()
			continue
		var parts := line.split("=", true, 1)
		var word := parts[0].strip_edges()
		if word == "" or Rules.clean(word) != word:
			continue
		(words.get_or_add(level, []) as Array).append(word)
		meanings[word] = parts[1].strip_edges() if parts.size() > 1 else ""
	return [words, meanings]
