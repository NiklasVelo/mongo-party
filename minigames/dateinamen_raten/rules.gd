extends RefCounted
## Regeln von Dateinamen-Raten, ohne Szene (tools/dateinamen_raten_test.tscn). Die Dateien stehen auf Deutsch in files.gd,
## in anderen Sprachen in locale/<Kennung>/content/dateinamen_raten.json, beides gelesen über files().
##
## Jede Runde eine Datei. Jeder tippt eine erfundene Erklärung, build_options() mischt die Wahrheit darunter, und jeder
## stimmt ab. Punkte: die Wahrheit gefunden (TRUTH_POINTS) und je Spieler, der auf den eigenen Bluff hereinfällt (BLUFF_POINTS).

const Files := preload("res://minigames/dateinamen_raten/files.gd")
const CONTENT := "dateinamen_raten"

const ROUNDS := 3
const NAME_MAX := 40
## So lang darf eine Erklärung sein (Zeichen), getippt wie vorbereitet.
const TEXT_MAX := 60
const TRUTH_POINTS := 200
const BLUFF_POINTS := 100
## Weniger Karten gibt es nie: Zu zweit und zu dritt legt das Spiel eigene Bluffs dazu, sonst wäre es ein Münzwurf.
const MIN_OPTIONS := 5
## Ab so viel Ähnlichkeit (0 bis 1) gelten zwei Erklärungen als dieselbe.
const SAME := 0.85

## Falls die Bluffs einer Datei nicht reichen (viele schreiben nichts): passt zu jeder Datei.
const SPARES: Array[String] = [ # noloc
	"Nichts, und das schon seit Jahren", "Etwas mit Glitzer", "Das weiß nicht einmal der Rechner", "Ein sehr langes Seufzen",
	"Etwas, das nach Suppe klingt", "Ein Versehen", "Eine Frage ohne Antwort", "Ein Loch mit Rand", "Eine Überraschung, aber eine kleine",
	"Der Rest von etwas Größerem", "Eine Notiz über eine andere Notiz", "Ein Montag in Dateiform",
]


## Dateien dieser Serversprache: [{ "name", "truth", "art", "bluffs" }].
static func files(language: String) -> Array:
	return _list(language, "files", Files.FILES)


static func spares(language: String) -> Array:
	return _list(language, "spares", SPARES)


static func _list(language: String, field: String, german: Array) -> Array:
	var found: Variant = LanguageContent.read(language, CONTENT).get(field)
	return found if found is Array and not found.is_empty() else german


## In der letzten Runde zählt alles doppelt.
static func round_factor(round_index: int) -> int:
	return 2 if round_index == ROUNDS - 1 else 1


## Säubert Getipptes: eine Zeile, keine doppelten Leerzeichen, keine unsichtbaren und richtungswechselnden Zeichen, nicht zu
## lang. Dazu die Form der vorbereiteten Texte (großer Anfang, kein Punkt am Ende), sonst verrät sich ein Bluff daran.
static func clean(text: String) -> String:
	var out := ""
	for c in text.left(TEXT_MAX * 4):
		var code := c.unicode_at(0)
		if code == 0xAD or code >= 0x200B and code <= 0x200F or code >= 0x202A and code <= 0x202E \
				or code >= 0x2060 and code <= 0x206F or code == 0xFEFF:
			continue
		out += " " if code < 32 or code >= 127 and code < 160 or code == 0x2028 or code == 0x2029 else c
	out = " ".join(out.split(" ", false)).left(TEXT_MAX).strip_edges()
	if out.ends_with(".") and not out.ends_with(".."):
		out = out.trim_suffix(".").strip_edges()
	return out.left(1).to_upper() + out.substr(1)


## Sagen beide Erklärungen dasselbe? Groß und klein, Satzzeichen, Umlaute, Artikel und kleine Tippfehler zählen nicht.
static func same(a: String, b: String) -> bool:
	var x := _plain(a)
	var y := _plain(b)
	return x == y or x.similarity(y) >= SAME


static func _plain(text: String) -> String:
	const FILLERS := ["der", "die", "das", "ein", "eine", "einen", "einem", "einer", "the", "a", "an"]
	var lower := text.to_lower().replace("ä", "ae").replace("ö", "oe").replace("ü", "ue").replace("ß", "ss")
	var words := ""
	for c in lower:
		words += c if c.to_upper() != c or c.is_valid_int() else ("" if c in "'’" else " ")
	var kept: Array = []
	for word in words.split(" ", false):
		if not FILLERS.has(word):
			kept.append(word)
	return " ".join(kept) if not kept.is_empty() else lower.strip_edges()


## Die Karten der Abstimmung, gemischt: [{ "text", "truth": bool, "authors": [IDs], "auto": bool }].
## typed: { ID: Getipptes, "" = nichts }, ids in fester Reihenfolge. auto: Bluff aus dem Vorrat, bringt nie Punkte.
##  - Nichts getippt: ein vorbereiteter Bluff.
##  - Die Wahrheit getroffen: ebenso, sonst stünde sie zweimal da. Wer das war, steht danach in found.
##  - Zwei tippen dasselbe: eine Karte mit beiden als Autoren.
static func build_options(file: Dictionary, typed: Dictionary, ids: Array, spare_texts: Array, rng: RandomNumberGenerator,
		found: Array) -> Array:
	var options: Array = [{ "text": file["truth"], "truth": true, "authors": [], "auto": false }]
	var without: Array = []
	for id: int in ids:
		var text: String = typed.get(id, "")
		if text == "":
			without.append(id)
			continue
		if same(text, file["truth"]):
			found.append(id)
			without.append(id)
			continue
		var twin := options.filter(func(option: Dictionary) -> bool: return not option["truth"] and same(option["text"], text))
		if twin.is_empty():
			options.append({ "text": text, "truth": false, "authors": [id], "auto": false })
		else:
			twin[0]["authors"].append(id)
	var stock := shuffled(file["bluffs"], rng) + shuffled(spare_texts, rng)
	for text: String in stock:
		if without.is_empty() and options.size() >= MIN_OPTIONS:
			break
		if options.any(func(option: Dictionary) -> bool: return same(option["text"], text)):
			continue
		options.append({ "text": text, "truth": false, "authors": [] if without.is_empty() else [without.pop_front()], "auto": true })
	return shuffled(options, rng)


static func shuffled(list: Array, rng: RandomNumberGenerator) -> Array:
	var result := list.duplicate()
	for i in range(result.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var other: Variant = result[i]
		result[i] = result[j]
		result[j] = other
	return result


## Karte dieses Spielers, für die er nicht stimmen darf, -1 = keine.
static func own_option(options: Array, id: int) -> int:
	for i in options.size():
		if options[i]["authors"].has(id):
			return i
	return -1


## Punkte einer Runde: { ID: Punkte }, nur wer etwas bekommt. votes: { ID: Karte }.
static func score(options: Array, votes: Dictionary, round_index: int) -> Dictionary:
	var gains := {}
	var factor := round_factor(round_index)
	for voter: int in votes:
		var option: Dictionary = options[votes[voter]]
		if option["truth"]:
			gains[voter] = gains.get(voter, 0) + TRUTH_POINTS * factor
		elif not option["auto"]:
			for author: int in option["authors"]:
				gains[author] = gains.get(author, 0) + BLUFF_POINTS * factor
	return gains
