extends RefCounted
## Aufstellung fürs Schlussbild der beiden Rennen (Seifenkistenrennen, Kartrennen): vorn die Sieger, dahinter alle anderen in der
## Reihenfolge des Zieleinlaufs. Das Schlussbild (shared/finale.gd) schaut von vorn auf die erste Reihe.


## Plätze (quer, nach hinten) in Metern für count Fahrzeuge, die ersten front davon sind Sieger. Ein Sieger allein steht in der
## Mitte, Platz 2 und 3 schräg hinter ihm; ein Siegerteam steht in Reihen zu höchstens dreien, auf Lücke.
static func spots(count: int, front: int) -> Array[Vector2]:
	var result: Array[Vector2] = []
	_rows(result, mini(front, count), 3, 0.0)
	var back := 3.4 * ceilf(front / 3.0)
	if front == 1:
		for side: float in [-1.0, 1.0]:
			if result.size() < count:
				result.append(Vector2(side * 2.7, 2.6))
		back = 6.4
	_rows(result, count - result.size(), 4, back + 0.6)
	return result


static func _rows(result: Array[Vector2], count: int, wide: int, back: float) -> void:
	for i in count:
		var row := i / wide
		var in_row := mini(wide, count - row * wide)
		result.append(Vector2((i % wide - (in_row - 1) / 2.0) * 2.7 + (1.35 if row % 2 == 1 and in_row == wide else 0.0), back + row * 3.4))
