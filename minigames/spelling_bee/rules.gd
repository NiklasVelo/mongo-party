extends RefCounted
## Regeln von „Spelling Bee“: Ablauf, Zeiten, Vergleich der Eingabe, wer ausscheidet und wer
## gewinnt. Ohne Autoloads und ohne Anzeige, damit tools/spelling_bee_test.gd alles prüfen kann.
## Zeiten in Sekunden.

# --- Ablauf ---
const LEVELS := 6
## So oft läuft die schwierigste Stufe.
const FINAL_ROUNDS := 3
## Stufen vor der schwierigsten. Je mehr Spieler, desto weniger Runden (sonst wird es zäh).
const WARMUP_FEW: Array[int] = [1, 2, 3, 4, 5]
const WARMUP_SOME: Array[int] = [1, 3, 4, 5]
const WARMUP_MANY: Array[int] = [2, 4]
const FEW_PLAYERS := 4
const SOME_PLAYERS := 6
## Solange mehr als so viele dabei sind, tippen immer zwei zusammen dasselbe Wort (jeder für
## sich), sonst wartet man zu lange auf seinen nächsten Zug.
const CROWD := 8

# --- Zeiten ---
const START_DELAY := 0.8
## „Anna ist dran“, bevor das Wort erscheint.
const LEAD := 0.7
const SHOW_BASE := 0.9
const SHOW_PER_LETTER := 0.08
const TYPE_BASE := 3.0
const TYPE_PER_LETTER := 0.4
## So viel länger nimmt der Server eine Antwort an (Übertragungszeit).
const GRACE := 0.6
const RESULT_OK := 1.0
const RESULT_OUT := 2.2
const END_TIME := 2.5

# --- Eingabe ---
const LETTERS := "abcdefghijklmnopqrstuvwxyzäöüß" # noloc
const MAX_LETTERS := 30
## Mutation „Zeichensalat“: Statt Wörtern sinnlose Folgen aus Sonderzeichen. Genau diese Zeichen hat
## Josh vorgegeben; sie gelten in jeder Serversprache. Die Leertaste bleibt „nochmal hören“.
const SYMBOLS_MODE := "zeichensalat"
const SYMBOLS := "!@#$%&*()+[]{}|\\_-=<>,.?/"
## So lang ist die erste Folge, egal mit welcher Stufe die Runde anfängt (bei vielen Spielern mit Stufe 2).
const SYMBOLS_START := 2
## Länge je Stufe (Index = Stufe), wenn es mit Stufe 1 losgeht
const SYMBOL_LENGTHS: Array[int] = [0, SYMBOLS_START, 3, 5, 7, 9, 11]
## Länger zeigen und mehr Zeit zum Tippen als bei Wörtern
const SYMBOLS_EXTRA_SHOW := 2.0
const SYMBOLS_TYPE_FACTOR := 1.6

# --- Mutation „Alle gleichzeitig“ ---
const TOGETHER := "gleichzeitig"
## Mutation „Schwäbisch“: schwäbische Wörter, gezeigt statt vorgelesen (word_list.gd).
const SWABIAN := "schwaebisch"
## So viel länger stehen sie da als ein normales Wort ohne Sprachausgabe (Sekunden).
const SWABIAN_EXTRA_SHOW := 1.0
## Werden die beiden Langsamsten mit höchstens so viel Abstand fertig (ms), gilt das als
## gleichzeitig (etwa ein Server-Takt) und niemand fliegt raus.
const TIE_MS := 20
## Dasselbe für alle, die Enter vergessen haben: Ihr Stand kommt nur alle 0,1 s beim Server an.
const TIE_TYPED_MS := 120

## Wer noch dabei ist, in der Reihenfolge, in der getippt wird.
var alive: Array[int] = []
## id -> Runde, in der der Spieler ausgeschieden ist.
var out_round: Dictionary = {}
## Laufende Runde, ab 1 (0 = noch nicht angefangen).
var round_no := 0
## Stufe jeder Runde.
var schedule: Array[int] = []
## Mutation „Alle gleichzeitig“: alle tippen zusammen dasselbe Wort.
var together := false

var _started_with := 0


func _init(order: Array[int], p_together := false) -> void:
	alive = order.duplicate()
	together = p_together
	_started_with = order.size()
	# Tippen alle zusammen, dauert eine Runde immer gleich lang: alle Stufen, egal wie viele da sind
	schedule = make_schedule(1 if together else order.size())


static func make_schedule(player_count: int) -> Array[int]:
	var levels: Array[int] = []
	if player_count <= FEW_PLAYERS:
		levels.assign(WARMUP_FEW)
	elif player_count <= SOME_PLAYERS:
		levels.assign(WARMUP_SOME)
	else:
		levels.assign(WARMUP_MANY)
	for i in FINAL_ROUNDS:
		levels.append(LEVELS)
	return levels


static func show_time(word: String) -> float:
	return SHOW_BASE + SHOW_PER_LETTER * word.length()


static func type_time(word: String) -> float:
	return TYPE_BASE + TYPE_PER_LETTER * word.length()


# --- Eingabe prüfen ---------------------------------------------------------------

## extra: Buchstaben, die es in der Serversprache zusätzlich gibt („éè“).
static func is_letter(c: String, extra := "") -> bool:
	return c.length() == 1 and ((LETTERS + extra).contains(fold(c)) or SYMBOLS.contains(c))


## So viele Zeichen hat der Zeichensalat der Stufe. first_level: Stufe der ersten Runde, dort sind es SYMBOLS_START.
static func symbol_length(level: int, first_level := 1) -> int:
	var skipped := SYMBOL_LENGTHS[first_level] - SYMBOLS_START
	return maxi(SYMBOLS_START, SYMBOL_LENGTHS[clampi(level, 1, SYMBOL_LENGTHS.size() - 1)] - skipped)


## Zeichensalat der Stufe: zufällige Sonderzeichen, nie zweimal dasselbe hintereinander.
static func symbol_salad(level: int, rng: RandomNumberGenerator, first_level := 1) -> String:
	var length := symbol_length(level, first_level)
	var result := ""
	while result.length() < length:
		var c := SYMBOLS[rng.randi_range(0, SYMBOLS.length() - 1)]
		if not result.ends_with(c):
			result += c
	return result


## Nur Buchstaben, höchstens MAX_LETTERS. Für alles, was von einem Client kommt.
static func clean(text: String, extra := "") -> String:
	var result := ""
	for c in text.left(MAX_LETTERS * 2):
		if is_letter(c, extra) and result.length() < MAX_LETTERS:
			result += c
	return result


## Klein geschrieben. Umlaute und ß bleiben, was sie sind. Nur für Vergleiche, bei denen die
## Schreibung egal ist (Doppelte in der Wortliste, Tippfehler der Bots), nicht für die Antwort.
static func fold(text: String) -> String:
	return text.replace("ẞ", "ß").to_lower()


## Groß- und Kleinschreibung zählt: „Hund“ ist richtig, „hund“ und „HUND“ nicht. Nur das große ẞ
## gilt als ß, weil kein Wort damit anfängt und es manche Tastaturen statt ß liefern.
## Mit case_matters = false (alle Serversprachen außer Deutsch) ist die Schreibung egal.
static func is_correct(typed: String, word: String, case_matters := true) -> bool:
	if not case_matters:
		return fold(typed) == fold(word)
	return typed.replace("ẞ", "ß") == word.replace("ẞ", "ß")


## Richtig bis auf Groß- und Kleinschreibung? Für den Hinweis nach dem Rauswurf.
static func is_case_error(typed: String, word: String) -> bool:
	return not is_correct(typed, word) and fold(typed) == fold(word)


# --- Runden -----------------------------------------------------------------------

func next_round() -> void:
	round_no += 1


func level() -> int:
	return schedule[clampi(round_no - 1, 0, schedule.size() - 1)]


## Zum wievielten Mal läuft gerade die schwierigste Stufe? (0 = noch leichter)
func final_round() -> int:
	return maxi(0, round_no - (schedule.size() - FINAL_ROUNDS))


## Wer tippt in dieser Runde zusammen? Jede Gruppe ist ein Zug.
func turn_groups() -> Array:
	if together:
		return [alive.duplicate()]
	if alive.size() > CROWD:
		var pairs: Array = []
		for i in range(0, alive.size(), 2):
			pairs.append(alive.slice(i, i + 2))
		return pairs
	return alive.map(func(id: int) -> Array: return [id])


## Wer fliegt nach diesem Zug raus? answers: id -> { "ok": richtig?, "entered": mit Enter
## abgeschickt?, "ms": wann fertig }; wer nicht rechtzeitig war, fehlt.
func losers(active: Array[int], answers: Dictionary) -> Array[int]:
	var out: Array[int] = active.filter(func(id: int) -> bool:
		return not answers.has(id) or not answers[id]["ok"])
	if together and out.is_empty():
		return _slowest(active, answers)
	return out


## Alle haben es richtig: Wer war zuletzt fertig? Leer, wenn man allein ist oder die Letzten
## gleichzeitig fertig waren. Wer Enter vergessen hat, kommt nach allen mit Enter.
func _slowest(active: Array[int], answers: Dictionary) -> Array[int]:
	var nobody: Array[int] = []
	if active.size() < 2:
		return nobody
	var last: Array[int] = active.filter(func(id: int) -> bool: return not answers[id]["entered"])
	var tie := TIE_TYPED_MS
	if last.is_empty():
		last = active.duplicate()
		tie = TIE_MS
	last.sort_custom(func(a: int, b: int) -> bool: return answers[a]["ms"] > answers[b]["ms"])
	if last.size() > 1 and answers[last[0]]["ms"] - answers[last[1]]["ms"] <= tie:
		return nobody
	return last.slice(0, 1)


func eliminate(id: int) -> void:
	if alive.has(id):
		alive.erase(id)
		out_round[id] = round_no


## Verbindung verloren: zählt nirgends mehr mit.
func remove(id: int) -> void:
	alive.erase(id)
	out_round.erase(id)


# --- Ende -------------------------------------------------------------------------

## Nach einer ganzen Runde: ist das Spiel vorbei? Erst dann, damit alle gleich oft dran waren.
func is_over() -> bool:
	return alive.is_empty() or round_no >= schedule.size() or (_started_with > 1 and alive.size() <= 1)


## Mitten in der Runde: niemand mehr da, oder alle Gegner haben das Spiel verlassen.
func is_decided_early() -> bool:
	return alive.is_empty() or (_started_with > 1 and alive.size() == 1 and _out_in(round_no).is_empty())


## Wer noch lebt. Sind in der letzten Runde alle Verbliebenen rausgeflogen, teilen die sich den Sieg.
func winners() -> Array[int]:
	return alive.duplicate() if not alive.is_empty() else _out_in(round_no)


## Für Minigame.make_ranking: Wer später rausfliegt, ist besser.
func scores() -> Dictionary:
	var result := out_round.duplicate()
	for id in winners():
		result[id] = 1000
	return result


func _out_in(number: int) -> Array[int]:
	var ids: Array[int] = []
	for id: int in out_round:
		if out_round[id] == number:
			ids.append(id)
	return ids
