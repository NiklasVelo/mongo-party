extends RefCounted
## Tipps der Zuschauerbank von Mongo Fighters (nur der Server zählt): Wer ausgeschieden ist, tippt je Kampf der
## nächsten Runde auf einen Sieger. Reine Ehre, keine Punkte. Ohne Autoloads, damit der Test es direkt prüfen kann.

## Tippen geht während der Ansage und noch so lange nach „Los!“ (Sekunden).
const OPEN_EXTRA := 4.0
## So viel später nimmt der Server einen Tipp noch an (Paketlaufzeit).
const TOLERANCE := 0.3

var _open: Dictionary = {} # Spieler-ID -> { Kampf: getippter Sieger } der laufenden Runde
var _score: Dictionary = {} # Spieler-ID -> [richtig, entschieden]


func new_round() -> void:
	_open.clear()


## Tipp eintragen oder ändern.
func place(id: int, fight: int, winner: int) -> void:
	_open.get_or_add(id, {})[fight] = winner


## Kampf entschieden: Alle Tipps darauf zählen.
func settle(fight: int, winner: int) -> void:
	for id: int in _open:
		var mine: Dictionary = _open[id]
		if mine.has(fight):
			var score: Array = _score.get_or_add(id, [0, 0])
			score[0] += 1 if mine[fight] == winner else 0
			score[1] += 1
			mine.erase(fight)


## Kampf ohne Wertung (jemand ist gegangen): Die Tipps darauf verfallen.
func drop(fight: int) -> void:
	for id: int in _open:
		_open[id].erase(fight)


func score_of(id: int) -> Array:
	return _score.get(id, [0, 0])


## Wer am häufigsten richtig lag; bei gleich vielen, wer weniger Tipps dafür brauchte. Leer, wenn keiner traf.
func best(ids: Array) -> Array:
	var result: Array = []
	var top := [1, 999]
	for id: int in ids:
		var score := score_of(id)
		if score[0] < top[0] or (score[0] == top[0] and score[1] > top[1]):
			continue
		if score[0] != top[0] or score[1] != top[1]:
			result.clear()
			top = [score[0], score[1]]
		result.append(id)
	return result


## Zeile fürs Schlussbild, z. B. „Bester Riecher: Lena, 5 von 7“. Leer ohne richtigen Tipp. Als Servernachricht.
func best_line(ids: Array, name_of: Callable) -> Dictionary:
	var winners := best(ids)
	if winners.is_empty():
		return {}
	var who: Variant = name_of.call(winners[0])
	if winners.size() == 2:
		who = Loc.msg("%s und %s", [who, name_of.call(winners[1])])
	elif winners.size() > 2:
		who = Loc.msg_n("%s und %d weitere", "%s und %d weitere", winners.size() - 1, [who, winners.size() - 1])
	var score := score_of(winners[0])
	return Loc.msg("Bester Riecher: %s, %d von %d", [who, score[0], score[1]])
