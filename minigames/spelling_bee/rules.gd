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
const LETTERS := "abcdefghijklmnopqrstuvwxyzäöüß"
const MAX_LETTERS := 30

## Wer noch dabei ist, in der Reihenfolge, in der getippt wird.
var alive: Array[int] = []
## id -> Runde, in der der Spieler ausgeschieden ist.
var out_round: Dictionary = {}
## Laufende Runde, ab 1 (0 = noch nicht angefangen).
var round_no := 0
## Stufe jeder Runde.
var schedule: Array[int] = []

var _started_with := 0


func _init(order: Array[int]) -> void:
	alive = order.duplicate()
	_started_with = order.size()
	schedule = make_schedule(order.size())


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

static func is_letter(c: String) -> bool:
	return c.length() == 1 and LETTERS.contains(fold(c))


## Nur Buchstaben, höchstens MAX_LETTERS. Für alles, was von einem Client kommt.
static func clean(text: String) -> String:
	var result := ""
	for c in text.left(MAX_LETTERS * 2):
		if is_letter(c) and result.length() < MAX_LETTERS:
			result += c
	return result


## Klein geschrieben. Umlaute und ß bleiben, was sie sind.
static func fold(text: String) -> String:
	return text.replace("ẞ", "ß").to_lower()


static func is_correct(typed: String, word: String) -> bool:
	return fold(typed) == fold(word)


# --- Runden -----------------------------------------------------------------------

func next_round() -> void:
	round_no += 1


func level() -> int:
	return schedule[clampi(round_no - 1, 0, schedule.size() - 1)]


## Zum wievielten Mal läuft gerade die schwierigste Stufe? (0 = noch leichter)
func final_round() -> int:
	return maxi(0, round_no - (schedule.size() - FINAL_ROUNDS))


## Wer tippt in dieser Runde zusammen? Jede Gruppe ist ein Zug.
## Anschluss für die Mutation „alle gleichzeitig dasselbe Wort“: dort [alive.duplicate()].
func turn_groups() -> Array:
	return alive.map(func(id: int) -> Array: return [id])


## Wer fliegt nach diesem Zug raus? answers: id -> { "ok": bool, ... }, in der Reihenfolge, in
## der die Antworten ankamen; wer nicht rechtzeitig war, fehlt.
## Anschluss für die Mutation: liegen alle richtig, fliegt der Letzte (answers.keys().back()).
func losers(active: Array[int], answers: Dictionary) -> Array[int]:
	return active.filter(func(id: int) -> bool:
		return not answers.has(id) or not answers[id]["ok"])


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
