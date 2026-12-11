extends Container
## Raster aus Karten in gleich breiten Spalten. Eine normale Karte belegt ein Feld, eine
## doppelte genau zwei Felder untereinander samt dem Abstand dazwischen, also so viel wie zwei
## normale Karten. Gestreckt wird keine einzelne Karte: Reicht die Höhe irgendwo nicht, werden
## alle Felder höher.
## Einbinden per: const CardGrid := preload("res://ui/card_grid.gd")

var columns := 3
var column_width := 368.0
var gap := 10.0

var _doubles: Array[Control] = []


## Karten in der gewünschten Reihenfolge hinzufügen (siehe arrange).
func add_card(card: Control, double: bool) -> void:
	if double:
		_doubles.append(card)
	add_child(card)


## Höhe einer normalen Karte.
func cell_height() -> float:
	var height := 0.0
	for card in _visible_cards():
		var needed := card.get_combined_minimum_size().y
		height = maxf(height, (needed - gap) / 2.0 if _doubles.has(card) else needed)
	return ceilf(height)


func _visible_cards() -> Array[Control]:
	var cards: Array[Control] = []
	for child in get_children():
		if child is Control and child.visible and not child.top_level:
			cards.append(child)
	return cards


func _spans() -> Array[int]:
	var spans: Array[int] = []
	for card in _visible_cards():
		spans.append(2 if _doubles.has(card) else 1)
	return spans


func _cell_width() -> float:
	var width := column_width
	for card in _visible_cards():
		width = maxf(width, card.get_combined_minimum_size().x)
	return width


func _get_minimum_size() -> Vector2:
	var rows := row_count(_spans(), columns)
	if rows == 0:
		return Vector2.ZERO
	return Vector2(columns * (_cell_width() + gap) - gap, rows * (cell_height() + gap) - gap)


func _notification(what: int) -> void:
	if what != NOTIFICATION_SORT_CHILDREN:
		return
	var cards := _visible_cards()
	var spans := _spans()
	var cells := place(spans, columns)
	var width := _cell_width()
	var height := cell_height()
	for i in cards.size():
		var where := Vector2(cells[i]) * Vector2(width + gap, height + gap)
		fit_child_in_rect(cards[i], Rect2(where, Vector2(width, spans[i] * (height + gap) - gap)))


# --- Anordnung (nur Rechnen) ---------------------------------------------------------

## Feld (Spalte, Zeile) jeder Karte. spans: 1 = normal, 2 = doppelt. Jede Karte kommt der Reihe
## nach auf das erste freie Feld, zeilenweise von links. Das Feld unter dem ersten freien ist
## immer auch frei; Lücken gibt es deshalb höchstens ganz am Ende.
static func place(spans: Array[int], column_count: int) -> Array[Vector2i]:
	var taken := {}
	var result: Array[Vector2i] = []
	var index := 0
	for span in spans:
		while taken.has(index):
			index += 1
		for row in span:
			taken[index + row * column_count] = true
		result.append(Vector2i(index % column_count, index / column_count))
	return result


static func row_count(spans: Array[int], column_count: int) -> int:
	var rows := 0
	var cells := place(spans, column_count)
	for i in cells.size():
		rows = maxi(rows, cells[i].y + spans[i])
	return rows


## Reihenfolge der Karten (Liste ihrer Nummern). Meistens bleibt sie, wie sie ist; nur wenn
## eine doppelte Karte am Ende eine Zeile überhängen ließe, rückt die letzte normale Karte
## davor hinter die doppelten.
static func arrange(spans: Array[int], column_count: int) -> Array[int]:
	var original: Array[int] = []
	original.assign(range(spans.size()))
	var fields := 0
	for span in spans:
		fields += span
	var best := ceili(float(fields) / column_count)
	var order := original.duplicate()
	var sorted := spans.duplicate()
	var rows := row_count(spans, column_count)
	while row_count(sorted, column_count) > best:
		var last_double := sorted.rfind(2)
		var normal := sorted.rfind(1, last_double) if last_double > 0 else -1
		if normal < 0:
			break
		# Beide Listen gleich umstellen: die normale Karte direkt hinter die letzte doppelte
		order.insert(last_double, order.pop_at(normal))
		sorted.insert(last_double, sorted.pop_at(normal))
	return order if row_count(sorted, column_count) < rows else original
