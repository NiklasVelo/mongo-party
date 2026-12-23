extends RefCounted
## Gewichtete Auslosung der Minispiel-Abstimmung (GameManager, Phase VOTE): Jede Stimme ist ein Los. Zwei
## Stimmen gegen eine heißt also 2/3 zu 1/3. Nur der Server lost (pick, first_lit); die Anzeige rechnet mit
## denselben Funktionen aus dem Zustand aus, was auf allen Rechnern gleich aussehen muss.

## So oft springt das Licht bei der Auslosung mindestens weiter (ui/vote_screen.gd)
const MIN_HOPS := 13
## Je größer, desto stärker bremst das Licht am Ende
const SLOWDOWN := 1.8


## Stimmen je Karte. vote: GameManager.vote
static func counts(vote: Dictionary) -> Array[int]:
	var result: Array[int] = []
	for i: int in vote["options"].size():
		result.append(vote["votes"].values().count(i))
	return result


## Karten, die gewinnen können: alle mit Stimmen, ganz ohne Stimmen alle.
static func candidates(votes: Array[int]) -> Array[int]:
	var result: Array[int] = []
	var nobody := _sum(votes) == 0
	for i in votes.size():
		if nobody or votes[i] > 0:
			result.append(i)
	return result


## Gewinnchance je Karte (0 bis 1).
static func chances(votes: Array[int]) -> Array[float]:
	var total := _sum(votes)
	var result: Array[float] = []
	for count in votes:
		result.append(float(count) / total if total > 0 else 1.0 / votes.size())
	return result


## Nur Server: zieht ein Los und liefert den Index der Karte.
static func pick(votes: Array[int], rng: RandomNumberGenerator) -> int:
	var total := _sum(votes)
	if total == 0:
		return rng.randi_range(0, votes.size() - 1)
	var ticket := rng.randi_range(0, total - 1)
	for i in votes.size():
		ticket -= votes[i]
		if ticket < 0:
			return i
	return -1


## Weg des Lichts: Karte je Sprung, die letzte ist der Gewinner. first (vom Server gewürfelt, unabhängig vom
## Gewinner) ist der Platz der ersten Karte unter den Kandidaten, damit der Anfang nichts verrät.
static func path(votes: Array[int], winner: int, first: int) -> Array[int]:
	var cards := candidates(votes)
	var hops := MIN_HOPS + posmod(cards.find(winner) - first - MIN_HOPS, cards.size())
	var result: Array[int] = []
	for i in hops + 1:
		result.append(cards[(first + i) % cards.size()])
	return result


## Der wievielte Sprung ist dran? t: Anteil der Laufzeit (0 bis 1); erst schnell, dann immer langsamer.
static func hop_at(t: float, hops: int) -> int:
	return mini(int(hops * (1.0 - pow(1.0 - clampf(t, 0.0, 1.0), SLOWDOWN))), hops - 1)


static func _sum(votes: Array[int]) -> int:
	var total := 0
	for count in votes:
		total += count
	return total
