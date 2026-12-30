extends RefCounted
## Duelle Team gegen Team (Showdown und Ritterturnier im Team-Modus): Aus jedem Team tritt immer einer an, jedes gewonnene Duell ist
## ein Punkt fürs Team. Jede Paarung von Teams kommt gleich oft dran, und innerhalb der Teams geht es reihum. Deshalb macht die
## Teamgröße nichts aus: Ein kleineres Team hat genauso viele Duelle, seine Leute sind nur öfter dran.
## Nur der Server rechnet damit. Einbinden per: const TeamDuels := preload("res://minigames/shared/team_duels.gd")
##
##   _duels = TeamDuels.new(teams)
##   var pair := _duels.next(_is_here)   # [Spieler links, Spieler rechts], leer = fertig
##   _duels.win(winner)

const BracketSheet := preload("res://minigames/shared/turnier_blatt.gd")
## Mehr Duelle gibt es nie (nur bei sehr ungleichen Teams kommt dann nicht jeder dran).
const MAX_DUELS := 12

## Gewonnene Duelle je Team (Index wie in teams).
var wins: Array[int] = []
## Nummer des laufenden Duells ab 1, und wie viele es werden.
var number := 0
var total := 0
## Läuft gerade das Stechen um den ersten Platz?
var decider := false

var _teams: Array = []
var _plan: Array = [] # [[Team, Team], …], was noch kommt
var _turn: Array[int] = [] # je Team: wer als Nächster dran ist
var _fought: Dictionary = {} # Spieler -> war schon dran
var _pair: Array = [] # Teams des laufenden Duells


func _init(teams: Array) -> void:
	for team: Array in teams:
		var order := team.duplicate()
		order.shuffle()
		_teams.append(order)
		wins.append(0)
		_turn.append(0)
	_plan = schedule(teams.map(func(team: Array) -> int: return team.size()))
	total = _plan.size()


## Welche Teams nacheinander gegeneinander antreten, für diese Teamgrößen. Bei zwei Teams eine ungerade Zahl, damit es einen Sieger gibt.
static func schedule(sizes: Array) -> Array:
	var pairs: Array = []
	for a in sizes.size():
		for b in range(a + 1, sizes.size()):
			pairs.append([a, b])
	if pairs.is_empty():
		return []
	var most: int = sizes.max()
	var times := ceili(float(most) / (sizes.size() - 1)) # so kommt jeder mindestens einmal dran
	if sizes.size() == 2:
		times = maxi(3, most + 1 - most % 2)
	elif sizes.size() == 3:
		times = maxi(2, times)
	times = clampi(times, 1, MAX_DUELS / pairs.size())
	if sizes.size() == 2 and times % 2 == 0:
		times -= 1
	# Vier Teams: so geordnet, dass niemand dreimal hintereinander dran ist
	if sizes.size() == 4:
		pairs = [[0, 1], [2, 3], [0, 2], [1, 3], [0, 3], [1, 2]]
	var plan: Array = []
	for k in times:
		for pair: Array in pairs:
			plan.append(pair if k % 2 == 0 else [pair[1], pair[0]]) # die Seite wechselt
	return plan


## Nächstes Duell: [Spieler links, Spieler rechts], leer = alles ist entschieden. is_here: func(id) -> bool. Hat ein Team niemanden
## mehr, bekommt das andere den Punkt kampflos.
func next(is_here: Callable) -> Array:
	while true:
		if _plan.is_empty():
			var top := _tied_top(is_here)
			if decider or top.size() != 2:
				return []
			decider = true
			total += 1
			_plan.append(top)
		if _is_decided(is_here):
			return []
		_pair = _plan.pop_front()
		number += 1
		var left := _pick(_pair[0], is_here)
		var right := _pick(_pair[1], is_here)
		if left >= 0 and right >= 0:
			return [left, right]
		if left >= 0 or right >= 0:
			wins[_pair[0 if left >= 0 else 1]] += 1
	return []


func win(id: int) -> void:
	for team: int in _pair:
		if _teams[team].has(id):
			wins[team] += 1


## Zwei Teams, und eines ist nicht mehr einzuholen: Schluss, sobald jeder einmal dran war.
func _is_decided(is_here: Callable) -> bool:
	if wins.size() != 2 or absi(wins[0] - wins[1]) <= _plan.size():
		return false
	return _teams.all(func(team: Array) -> bool:
		return team.all(func(id: int) -> bool: return _fought.has(id) or not is_here.call(id)))


## Der Nächste aus diesem Team, der noch da ist, sonst -1.
func _pick(team: int, is_here: Callable) -> int:
	var order: Array = _teams[team]
	for i in order.size():
		var id: int = order[(_turn[team] + i) % order.size()]
		if is_here.call(id):
			_turn[team] = (_turn[team] + i + 1) % order.size()
			_fought[id] = true
			return id
	return -1


## Teams mit den meisten Punkten, die noch jemanden haben.
func _tied_top(is_here: Callable) -> Array:
	var best: int = wins.max()
	return range(wins.size()).filter(func(team: int) -> bool:
		return wins[team] == best and _teams[team].any(func(id: int) -> bool: return is_here.call(id)))


# --- Texte (Servernachrichten) -----------------------------------------------------------------

func title() -> Dictionary:
	return Loc.msg("Stechen um den Sieg!") if decider else Loc.msg("Duell %d von %d", [number, total])


## Blatt für turnier_blatt.gd: Punkte der Teams, darunter das laufende Duell. labels: Name je Team, a und b: Namen der Duellanten.
func sheet(labels: Array, a: String, b: String) -> Dictionary:
	var lines: Array = [title()]
	for team in wins.size():
		lines.append(Loc.list([labels[team], str(wins[team])], ": "))
	lines.append(Loc.list([a, b], BracketSheet.VERSUS))
	return Loc.list(lines, "\n")


## „4 : 3 Duelle“ vom besten Team abwärts.
func result_text() -> Dictionary:
	var sorted := wins.duplicate()
	sorted.sort()
	sorted.reverse()
	return Loc.msg("%s Duelle", [" : ".join(sorted.map(str))])
