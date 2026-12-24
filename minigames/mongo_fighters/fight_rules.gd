extends RefCounted
## Turnierregeln von Mongo Fighters, ohne Autoloads (der Test prüft sie direkt):
## Paarungen mit Freilos, Zeitlimit, Sieger nach Zeitablauf, Namen der Runden, Kombo-Grenze.

## Zeitlimit eines Kampfes (Sekunden): im Finale länger, bei vielen Spielern kürzer.
const FIGHT_TIME := 45.0
const FIGHT_TIME_CROWD := 40.0
const FIGHT_TIME_FINAL := 60.0
const CROWD := 9
## Gleich viel Leben, wenn die Anteile so nah beieinander liegen.
const HP_EPSILON := 0.005

## Kombo-Grenze (gilt für alle Helden): Ein Treffer zählt zur laufenden Kombo, wenn er den
## Getroffenen noch benommen erwischt oder höchstens COMBO_GAP Sekunden danach (so knapp kann
## über das Netz niemand reagieren). Der COMBO_MAX-te Treffer in Folge lässt ihn ausbrechen:
## kurze Benommenheit, kräftiger Rückstoß und BREAK_GUARD Sekunden unverwundbar.
## Kürzere Folgen (z. B. leicht, leicht, schwer) bleiben unverändert.
const COMBO_GAP := 0.15
const COMBO_MAX := 4
const BREAK_STUN := 0.15
const BREAK_GUARD := 0.8
const BREAK_PUSH := 6.0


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
		return [a["id"] if share_a > share_b else b["id"], Loc.msg("mehr Leben übrig")]
	if absf(float(a["dealt"]) - float(b["dealt"])) > 0.01:
		return [a["id"] if float(a["dealt"]) > float(b["dealt"]) else b["id"], Loc.msg("Gleichstand: mehr Schaden ausgeteilt")]
	if last_hitter == a["id"] or last_hitter == b["id"]:
		return [last_hitter, Loc.msg("Gleichstand: letzter Treffer")]
	return [a["id"] if coin else b["id"], Loc.msg("Gleichstand: Münzwurf")]


## Ein Treffer gegen einen Kämpfer mit dem Kombo-Zustand state ({} beim ersten Mal; wird
## fortgeschrieben). now: Serverzeit, stun: Benommenheit laut Angriff, blocked: geblockt?
## Ergebnis: { "stun": Benommenheit, "combo": Treffer in Folge, "break": ausgebrochen? }.
## Geblockte Treffer beenden eine Kombo.
static func combo_hit(state: Dictionary, now: float, stun: float, blocked: bool) -> Dictionary:
	var count := 0
	if not blocked:
		var chained := now <= float(state.get("stun_end", -INF)) + COMBO_GAP
		count = int(state.get("count", 0)) + 1 if chained else 1
	var broke := count >= COMBO_MAX
	if broke:
		stun = minf(stun, BREAK_STUN)
		state["guard_until"] = now + stun + BREAK_GUARD
		count = 0
	state["count"] = count
	state["stun_end"] = now + stun
	return { "stun": stun, "combo": COMBO_MAX if broke else count, "break": broke }


## Ist ein Kämpfer mit diesem Kombo-Zustand gerade unverwundbar (nach dem Ausbrechen)?
static func is_guarded(state: Dictionary, now: float) -> bool:
	return now < float(state.get("guard_until", -INF))


## Name einer Turnierrunde nach der Zahl der Kämpfer darin.
static func round_name(fighters: int, round_number: int) -> Dictionary:
	if fighters <= 2:
		return Loc.msg("Finale")
	if fighters <= 4:
		return Loc.msg("Halbfinale")
	if fighters <= 8:
		return Loc.msg("Viertelfinale")
	return Loc.msg("Runde %d", [round_number])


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
