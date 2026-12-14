extends RefCounted
## Turnierregeln von Mongo Fighters, ohne Autoloads (der Test prüft sie direkt):
## Paarungen mit Freilos, Zeitlimit, Sieger nach Zeitablauf, Namen der Runden.

## Zeitlimit eines Kampfes (Sekunden): im Finale länger, bei vielen Spielern kürzer.
const FIGHT_TIME := 45.0
const FIGHT_TIME_CROWD := 40.0
const FIGHT_TIME_FINAL := 60.0
const CROWD := 9
## Gleich viel Leben, wenn die Anteile so nah beieinander liegen.
const HP_EPSILON := 0.005


## Zeitlimit für eine Turnierrunde mit `fighters` Spielern im Turnier (ab 9 kürzer).
static func fight_time(fighters: int, total_players: int) -> float:
	if fighters <= 2:
		return FIGHT_TIME_FINAL
	return FIGHT_TIME_CROWD if total_players >= CROWD else FIGHT_TIME


## Paarungen einer Runde. ids: wer noch dabei ist (Reihenfolge egal). byes: id -> wie oft schon
## Freilos. Das Freilos bekommt bei ungerader Zahl jemand mit den wenigsten Freilosen bisher
## (zufällig unter diesen). Ergebnis: { "pairs": [[a, b], …], "bye": id oder -1 }.
static func pair_up(ids: Array, byes: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var order: Array = ids.duplicate()
	_shuffle(order, rng)
	var bye := -1
	if order.size() % 2 == 1:
		var fewest := INF
		for id: int in order:
			fewest = minf(fewest, int(byes.get(id, 0)))
		var candidates := order.filter(func(id: int) -> bool: return int(byes.get(id, 0)) == fewest)
		bye = candidates[rng.randi_range(0, candidates.size() - 1)]
		order.erase(bye)
	var pairs: Array = []
	for i in range(0, order.size() - 1, 2):
		pairs.append([order[i], order[i + 1]])
	return { "pairs": pairs, "bye": bye }


## Wer gewinnt, wenn die Zeit abläuft? Reihenfolge der Entscheidung:
##   1. mehr Leben übrig (als Anteil am Höchstwert, Helden haben verschieden viel)
##   2. mehr Schaden ausgeteilt
##   3. wer den letzten Treffer gelandet hat
##   4. Münzwurf (coin: true = a)
## a/b: { "id", "hp", "max_hp", "dealt" }; last_hitter: id oder -1.
static func timeout_winner(a: Dictionary, b: Dictionary, last_hitter: int, coin: bool) -> Array:
	var share_a := float(a["hp"]) / maxf(1.0, float(a["max_hp"]))
	var share_b := float(b["hp"]) / maxf(1.0, float(b["max_hp"]))
	if absf(share_a - share_b) > HP_EPSILON:
		return [a["id"] if share_a > share_b else b["id"], "mehr Leben übrig"]
	if absf(float(a["dealt"]) - float(b["dealt"])) > 0.01:
		return [a["id"] if float(a["dealt"]) > float(b["dealt"]) else b["id"], "Gleichstand: mehr Schaden ausgeteilt"]
	if last_hitter == a["id"] or last_hitter == b["id"]:
		return [last_hitter, "Gleichstand: letzter Treffer"]
	return [a["id"] if coin else b["id"], "Gleichstand: Münzwurf"]


## Name einer Turnierrunde nach der Zahl der Kämpfer darin.
static func round_name(fighters: int, round_number: int) -> String:
	if fighters <= 2:
		return "Finale"
	if fighters <= 4:
		return "Halbfinale"
	if fighters <= 8:
		return "Viertelfinale"
	return "Runde %d" % round_number


## Wie viele Turnierrunden braucht es für so viele Spieler?
static func rounds_needed(count: int) -> int:
	var rounds := 0
	while count > 1:
		count = (count + 1) / 2
		rounds += 1
	return rounds


static func _shuffle(list: Array, rng: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = list[i]
		list[i] = list[j]
		list[j] = tmp
