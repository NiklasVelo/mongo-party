## Freilos im K.-o.-Turnier (Showdown, Ritterturnier): Bei ungerader Zahl rückt der Letzte der
## Runde kampflos vor. Wer in diesem Minispiel schon ein Freilos hatte, bekommt keins mehr, solange
## noch jemand ohne (oder mit weniger) Freilosen dabei ist.


## Stellt vor einer Runde jemanden mit den wenigsten Freilosen bisher ans Ende (bei Gleichstand den
## Hintersten, sonst bleibt die Reihenfolge). bracket: Teilnehmer der Runde, byes: Peer-ID -> Anzahl.
static func arrange(bracket: Array[int], byes: Dictionary) -> void:
	if bracket.size() % 2 == 0:
		return
	var best := bracket.size() - 1
	for i in range(bracket.size() - 2, -1, -1):
		if int(byes.get(bracket[i], 0)) < int(byes.get(bracket[best], 0)):
			best = i
	bracket.append(bracket.pop_at(best))
