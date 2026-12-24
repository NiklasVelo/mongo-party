extends RefCounted
## Lädt die Fragen aus assets/fragen/wissensabfrage.json, prüft sie und stellt
## eine Fragenliste für eine Runde zusammen. Format: siehe assets/fragen/README.md
##
## Der Server schickt nur Kennung und Reihenfolge der Antworten, jeder Client setzt den Text in seiner
## Sprache ein (localized). Andere Sprachen: locale/<Kennung>/content/wissensabfrage.json, docs/sprachen.md

const PATH := "res://assets/fragen/wissensabfrage.json"
## Jede wievielte Frage eine Schätzfrage ist.
const ESTIMATE_EVERY := 3
const MINIGAME := "wissensabfrage"

## Schon gestellte Fragen (über Runden hinweg), damit sich nichts wiederholt,
## bevor alle einmal dran waren.
static var _used: Dictionary = {}
static var _all: Array = []


## Liefert count Fragen: grob nach Schwierigkeit sortiert (leicht zuerst),
## jede ESTIMATE_EVERY-te ist eine Schätzfrage.
static func pick(count: int) -> Array:
	_load()
	var choice := _fresh_pool("choice")
	var estimate := _fresh_pool("estimate")
	var result: Array = []
	for i in count:
		var want_estimate := i % ESTIMATE_EVERY == ESTIMATE_EVERY - 1
		var pool := estimate if (want_estimate and not estimate.is_empty()) or choice.is_empty() else choice
		if pool.is_empty():
			break
		var q: Dictionary = pool.pop_front()
		_used[q["id"]] = true
		result.append(q)
	return result


## Ungestellte Fragen eines Typs, zufällig gemischt, dann nach Schwierigkeit sortiert.
## Sind alle schon gestellt worden, fängt der Typ von vorn an.
static func _fresh_pool(type: String) -> Array:
	var pool: Array = _all.filter(func(q: Dictionary) -> bool: return q["type"] == type and not _used.has(q["id"]))
	if pool.size() < 4:
		for q: Dictionary in _all:
			if q["type"] == type:
				_used.erase(q["id"])
		pool = _all.filter(func(q: Dictionary) -> bool: return q["type"] == type)
	var keyed: Array = pool.map(func(q: Dictionary) -> Array: return [int(q["difficulty"]) + randf() * 1.5, q])
	keyed.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return keyed.map(func(entry: Array) -> Dictionary: return entry[1])


static func _load() -> void:
	if not _all.is_empty():
		return
	var text := FileAccess.get_file_as_string(PATH)
	var data = JSON.parse_string(text)
	if not data is Dictionary or not data.get("questions") is Array:
		push_error("Fragen-Datei fehlt oder ist kaputt: " + PATH)
		return
	for q in data["questions"]:
		var problem := _validate(q)
		if problem == "":
			_all.append(q)
		else:
			push_warning("Frage übersprungen (%s): %s" % [q.get("id", "?") if q is Dictionary else "?", problem])


static func _validate(q) -> String: # noloc
	if not q is Dictionary:
		return "kein Objekt"
	for key in ["id", "type", "category", "difficulty", "question"]:
		if not q.has(key):
			return "Feld '%s' fehlt" % key
	match q["type"]:
		"choice":
			if not q.get("correct") is String or not q.get("wrong") is Array or q["wrong"].size() != 3:
				return "braucht 'correct' und genau 3 'wrong'"
		"estimate":
			for key in ["answer", "min", "max"]:
				if not (q.get(key) is float or q.get(key) is int):
					return "'%s' muss eine Zahl sein" % key
			if not (q["min"] < q["max"] and q["min"] <= q["answer"] and q["answer"] <= q["max"]):
				return "es muss min < max und min <= answer <= max gelten"
			if q.get("scale", "linear") == "log" and q["min"] <= 0:
				return "bei 'log' muss min > 0 sein"
		_:
			return "unbekannter type"
	return ""


# --- Kennung statt Text im Netz ---------------------------------------------------

## Deutsche Frage zur Kennung (leeres Dictionary, wenn unbekannt).
static func find(id: String) -> Dictionary:
	_load()
	for q: Dictionary in _all:
		if q["id"] == id:
			return q
	return {}


## Die deutschen Antworten alphabetisch. Auf ihre Plätze bezieht sich die Reihenfolge, die der Server
## schickt: So verrät die Nachricht selbst nicht, welche richtig ist.
static func sorted_answers(q: Dictionary) -> Array:
	var result: Array = [q["correct"]] + q["wrong"]
	result.sort()
	return result


## Wo steht die richtige Antwort, wenn die Plätze aus sorted_answers in dieser Reihenfolge erscheinen?
static func correct_index(q: Dictionary, order: Array) -> int:
	return order.find(sorted_answers(q).find(q["correct"]))


## Nachricht des Servers mit den Texten für diesen Rechner: eigene Sprache, sonst Serversprache, sonst Deutsch.
static func localized(data: Dictionary, server_language: String) -> Dictionary:
	var german := find(data["id"])
	var is_choice: bool = data["type"] == "choice"
	var fields: Array = ["question", "correct", "wrong"] if is_choice else ["question"]
	var q := LanguageContent.entry(MINIGAME, data["id"], german, fields, server_language)
	var result := data.duplicate()
	result["question"] = q["question"]
	result["category"] = LanguageContent.text(MINIGAME, german["category"], server_language)
	if is_choice:
		var from: Array = [german["correct"]] + german["wrong"]
		var to: Array = [q["correct"]] + q["wrong"]
		var places := sorted_answers(german)
		result["answers"] = data["order"].map(func(place: int) -> String: return to[from.find(places[place])])
	else:
		var unit: String = german.get("unit", "")
		result["unit"] = LanguageContent.text(MINIGAME, unit, server_language) if unit != "" else ""
		result["is_year"] = german["question"].begins_with("In welchem Jahr") # noloc
	return result


# --- Schieberegler-Mathematik (Server und Clients) --------------------------------

## Wert -> Reglerposition 0..1
static func to_slider(q: Dictionary, value: float) -> float:
	var lo: float = q["min"]
	var hi: float = q["max"]
	if q.get("scale", "linear") == "log":
		return clampf(log(maxf(value, lo) / lo) / log(hi / lo), 0.0, 1.0)
	return clampf((value - lo) / (hi - lo), 0.0, 1.0)


## Reglerposition 0..1 -> gerundeter Wert
static func from_slider(q: Dictionary, t: float) -> float:
	var lo: float = q["min"]
	var hi: float = q["max"]
	var value: float
	if q.get("scale", "linear") == "log":
		value = lo * pow(hi / lo, t)
		# auf 3 gültige Stellen runden
		var step := pow(10.0, floorf(log(value) / log(10.0)) - 2.0)
		value = snappedf(value, step)
	else:
		value = lerpf(lo, hi, t)
		value = snappedf(value, 1.0 if hi - lo >= 50.0 else 0.1)
	return value


## Abstand einer Schätzung zur Lösung, gemessen auf dem Regler (0 = exakt, 1 = ganze Breite).
static func distance(q: Dictionary, guess: float, answer: float) -> float:
	return absf(to_slider(q, guess) - to_slider(q, answer))


## Schätzung zur Frage q (aus localized) als Zahl. Englisch steht eine Jahreszahl ohne Trennzeichen da.
static func format_guess(q: Dictionary, value: float) -> String:
	if q.get("is_year", false) and Languages.active() != Languages.ORIGINAL:
		return str(roundi(value))
	return format_number(value)


## Wie format_guess, mit Einheit.
static func format_answer(q: Dictionary, value: float) -> String:
	var unit: String = q.get("unit", "")
	var gap := "" if unit == "" or (unit == "%" and Languages.decimal_sign() == ".") else " "
	return format_guess(q, value) + gap + unit


## Zahl mit Tausenderpunkt und Komma, wie es die eigene Sprache schreibt (1.234,5 oder 1,234.5).
static func format_number(value: float) -> String:
	var negative := value < 0.0
	value = absf(value)
	if value < 100.0:
		value = snappedf(value, 0.1)
	else:
		value = roundf(value)
	var whole := int(floorf(value + 0.0001))
	var tenth := roundi((value - whole) * 10.0)
	var digits := str(whole)
	var grouped := ""
	for i in digits.length():
		if i > 0 and (digits.length() - i) % 3 == 0:
			grouped += "," if Languages.decimal_sign() == "." else "."
		grouped += digits[i]
	if tenth > 0:
		grouped += Languages.decimal_sign() + str(tenth)
	return ("-" if negative else "") + grouped
