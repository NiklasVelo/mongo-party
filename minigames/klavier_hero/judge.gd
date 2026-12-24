extends RefCounted
## Wertung eines Spielers in Klavier-Hero. Läuft beim Spieler selbst (sofortige Anzeige) und
## noch einmal auf dem Server (zählt). Beide bekommen dieselben Tastenanschläge mit denselben
## Zeiten in ganzen Millisekunden und kommen deshalb auf dieselben Punkte.
##
## Der Server glaubt dem Spieler nur die Zeit des Anschlags, nie eine Punktzahl: Welche Note
## getroffen ist, rechnet er selbst aus. Jede Note zählt so von allein höchstens einmal.

const LANES := 4
## Erlaubte Abweichung in ms je Güte (perfekt, gut) und die Punkte dafür.
const WINDOWS: Array[int] = [50, 110]
const POINTS: Array[int] = [100, 50]
const MAX_WINDOW := 110
## Ab so vielen Treffern in Folge gibt es doppelte, dreifache, vierfache Punkte.
const STREAKS: Array[int] = [10, 25, 50]

## Gehaltene Noten: Wer sie trifft und im Zeitfenster MAX_WINDOW um ihr Ende loslässt, bekommt
## die Punkte des Anschlags noch einmal. Zu früh oder spät losgelassen: nichts, die Serie bleibt.

## Prüfung der Meldungen auf dem Server (ms): so weit darf die Uhr des Spielers vor- bzw.
## nachgehen, und so viele Anschläge sind höchstens möglich.
const MAX_AHEAD := 1000
const MAX_BEHIND := 8000
const MAX_PRESSES := 64
const MAX_PRESSES_PER_SECOND := 60

var score := 0
var streak := 0
var best_streak := 0
var hits := 0
var missed := 0
var wrong := 0
## Güte (Index in POINTS) und Abweichung (ms, positiv = zu spät) des letzten Treffers.
var last_quality := -1
var last_delta := 0
## Zeit der letzten angenommenen Meldung.
var last_ms := -1000000

var _times: PackedInt32Array
var _ends: PackedInt32Array # Ende jeder Note (ms), ohne Halten = Anfang
var _held: PackedInt32Array = [] # je Taste: gerade gehaltene Note oder -1
var _held_points: PackedInt32Array = [] # je Taste: was ihr Anschlag eingebracht hat
var _queues: Array[PackedInt32Array] = [] # je Taste: Nummern ihrer Noten
var _next: PackedInt32Array = [] # je Taste: die erste noch offene Note


## times: ms, aufsteigend; lanes: Taste 0..3 je Note; lengths: wie lange sie zu halten ist (ms,
## 0 = nur anschlagen).
func _init(times: PackedInt32Array, lanes: PackedInt32Array, lengths := PackedInt32Array()) -> void:
	_times = times
	_ends = times.duplicate()
	for i in lengths.size():
		_ends[i] += lengths[i]
	for lane in LANES:
		_queues.append(PackedInt32Array())
	for i in times.size():
		_queues[lanes[i]].append(i)
	_next.resize(LANES)
	_held.resize(LANES)
	_held.fill(-1)
	_held_points.resize(LANES)


func multiplier() -> int:
	return multiplier_for(streak)


static func multiplier_for(hits_in_a_row: int) -> int:
	var factor := 1
	for limit in STREAKS:
		if hits_in_a_row >= limit:
			factor += 1
	return factor


## So viele Punkte bringt es, alles perfekt zu treffen. Mehr kann niemand haben.
func max_score() -> int:
	var total := 0
	for i in _times.size():
		total += POINTS[0] * multiplier_for(i + 1) * (2 if _ends[i] > _times[i] else 1)
	return total


## Noten, die bis jetzt nicht getroffen wurden, sind verpasst. Liefert ihre Nummern.
func advance(now: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for lane in LANES:
		while _next[lane] < _queues[lane].size() and _times[_queues[lane][_next[lane]]] + MAX_WINDOW < now:
			out.append(_queues[lane][_next[lane]])
			_next[lane] += 1
		if _held[lane] >= 0 and _ends[_held[lane]] + MAX_WINDOW < now:
			_held[lane] = -1 # zu lange gehalten
	if not out.is_empty():
		missed += out.size()
		streak = 0
	return out


## Anschlag. Vorher advance(now) aufrufen. Liefert die Nummer der getroffenen Note oder -1.
func press(now: int, lane: int) -> int:
	_held[lane] = -1
	if _next[lane] < _queues[lane].size():
		var note := _queues[lane][_next[lane]]
		var delta := now - _times[note]
		if absi(delta) <= MAX_WINDOW:
			_next[lane] += 1
			last_delta = delta
			last_quality = 0
			while absi(delta) > WINDOWS[last_quality]:
				last_quality += 1
			hits += 1
			streak += 1
			best_streak = maxi(best_streak, streak)
			var points := POINTS[last_quality] * multiplier()
			score += points
			if _ends[note] > _times[note]:
				_held[lane] = note
				_held_points[lane] = points
			return note
	wrong += 1
	streak = 0
	return -1


## Gerade gehaltene Note auf dieser Taste oder -1.
func held_note(lane: int) -> int:
	return _held[lane]


## Taste losgelassen. Vorher advance(now) aufrufen. Liefert die Nummer der gehaltenen Note, wenn
## es dafür noch einmal Punkte gab, sonst -1.
func release(now: int, lane: int) -> int:
	var note := _held[lane]
	_held[lane] = -1
	if note < 0 or absi(now - _ends[note]) > MAX_WINDOW:
		return -1
	score += _held_points[lane]
	return note


## Anschlag (code = Taste) oder Loslassen (code = Taste + LANES), wie in den Meldungen.
func handle(now: int, code: int) -> void:
	advance(now)
	if code < LANES:
		press(now, code)
	else:
		release(now, code - LANES)


## Nur Server: Meldung eines Spielers prüfen und werten.
## data = [jetzt, Zeit, Code, Zeit, Code, …], Codes siehe handle(). Liefert "" oder den Grund, warum sie
## unmöglich ist; dann wird die ganze Meldung verworfen.
func apply_report(data: PackedInt32Array, server_ms: int) -> String: # noloc
	if data.size() % 2 != 1 or data.size() > 1 + 2 * MAX_PRESSES:
		return "falscher Aufbau"
	var now := data[0]
	if now < last_ms:
		return "Zeit läuft rückwärts"
	if now > server_ms + MAX_AHEAD:
		return "Zeit liegt in der Zukunft"
	if now < server_ms - MAX_BEHIND:
		return "Meldung kommt viel zu spät"
	var seconds := minf(now - last_ms, MAX_BEHIND) / 1000.0
	if data.size() / 2 > 10 + seconds * MAX_PRESSES_PER_SECOND:
		return "zu viele Anschläge"
	var before := last_ms
	for i in range(1, data.size(), 2):
		if data[i] < before or data[i] > now:
			return "unmögliche Anschlagzeit"
		if data[i + 1] < 0 or data[i + 1] >= 2 * LANES:
			return "Taste gibt es nicht"
		before = data[i]
	for i in range(1, data.size(), 2):
		handle(data[i], data[i + 1])
	advance(now)
	last_ms = now
	return ""
