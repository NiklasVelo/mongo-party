extends RefCounted
## Team-Variante von Mongo Fighters: Staffelkampf. Von jedem Team steht einer in der Arena, die anderen lösen ihn reihum ab, nach
## einem K.o. oder wenn seine Zeit um ist. Gewertet wird, wie viel Leben ein Team den Gegnern abnimmt (100 Punkte = ein ganzer
## Kämpfer, gerechnet am Höchstwert des Getroffenen). Wie viele sich ablösen, ist dafür egal: Es kämpft immer einer gegen einen, und
## jeder kommt mit vollem Leben. Drei und vier Teams spielen jeder gegen jeden.
## Reine Rechnung ohne Autoloads; die Reihenfolge führt nur der Server.

## So lange liegt ein K.o. gegangener Kämpfer, dann kommt der nächste.
const DOWN_TIME := 1.3
## So lange ist ein neuer Kämpfer unverwundbar (nie in den Gegner hinein auf die Welt kommen).
const GUARD_TIME := 1.0
## Steht der Gegner so nah (m) am eigenen Rand, kommt der Neue am anderen herein.
const ENTRY_GAP := 4.0
## Kurz vor Schluss löst die Uhr niemanden mehr ab.
const LAST_CALL := 4.0
## Höchste und kürzeste Zeit eines Einsatzes. Kürzer wird er nur, wenn sonst nicht jeder drankäme.
const SHIFT_MAX := 15
const SHIFT_MIN := 6
## Zeitlimit eines Staffelkampfs: zwei Teams spielen einen langen, drei und vier je drei kurze Durchgänge.
const TIME_MIN := 75.0
const TIME_MAX := 120.0
const TIME_MANY := 48.0

## Je Team: wer als Nächstes dran ist, vorn der Nächste. Wer antritt, rückt ans Ende.
var queues: Array = []
## Je Team: gewonnene Kämpfe (unentschieden zählt halb) und Punkte minus Gegenpunkte.
var wins: Array = []
var margins: Array = []


func _init(teams: Array, rng: RandomNumberGenerator) -> void:
	for team: Array in teams:
		var order: Array = team.duplicate()
		for i in range(order.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp: Variant = order[i]
			order[i] = order[j]
			order[j] = tmp
		queues.append(order)
		wins.append(0.0)
		margins.append(0.0)


## Durchgänge: je Durchgang die Kämpfe [Team, Team], die gleichzeitig laufen. Jeder gegen jeden.
static func rounds(team_count: int) -> Array:
	match team_count:
		2:
			return [[[0, 1]]]
		3:
			return [[[0, 1]], [[2, 0]], [[1, 2]]]
		4:
			return [[[0, 1], [2, 3]], [[0, 2], [1, 3]], [[0, 3], [1, 2]]]
	return []


static func fight_time(sizes: Array) -> float:
	return clampf(sizes.max() * SHIFT_MAX, TIME_MIN, TIME_MAX) if sizes.size() == 2 else TIME_MANY


## So lange kämpft einer höchstens am Stück: so bemessen, dass auch ohne ein einziges K.o. jeder drankommt.
static func shift_time(sizes: Array) -> float:
	var fights := sizes.size() - 1
	for seconds in range(SHIFT_MAX, SHIFT_MIN, -1):
		if fights * (floori((fight_time(sizes) - LAST_CALL * 2.0) / seconds) + 1) >= sizes.max():
			return seconds
	return SHIFT_MIN


## Wer nach current aus diesem Team kommt, der Reihe nach. is_here: func(id) -> bool.
func upcoming(team: int, current: int, is_here: Callable) -> Array:
	return queues[team].filter(func(id: int) -> bool: return id != current and is_here.call(id))


## Nächster Kämpfer; ist sonst niemand da, macht current weiter. -1 = das Team ist leer.
func enter(team: int, current: int, is_here: Callable) -> int:
	var waiting := upcoming(team, current, is_here)
	var id: int = waiting[0] if not waiting.is_empty() else (current if current >= 0 and is_here.call(current) else -1)
	if id >= 0:
		queues[team].erase(id)
		queues[team].append(id)
	return id


## Kampf gewertet. side: 0 oder 1 hat gewonnen, -1 = unentschieden.
func settle(pair: Array, points: Array, side: int) -> void:
	for i in 2:
		wins[pair[i]] += 0.5 if side < 0 else (1.0 if side == i else 0.0)
		margins[pair[i]] += float(points[i]) - float(points[1 - i])


## Wertungszahl je Team: erst Siege, dann der Punkteabstand. Wer niemanden mehr hat, kommt hinter alle.
func ratings(is_here: Callable) -> Array:
	return range(queues.size()).map(func(team: int) -> float:
		if not queues[team].any(func(id: int) -> bool: return is_here.call(id)):
			return -1000000.0
		return wins[team] * 1000.0 + snappedf(margins[team], 0.01))


## Anzeige: 100 Punkte sind ein ganzes Leben.
static func shown(points: float) -> int:
	return roundi(points * 100.0)
