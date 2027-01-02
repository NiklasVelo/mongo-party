extends RefCounted
## Orte der Insel mit ihren Spottnamen und die Rechnung, wo ihr Schild auf der großen Karte steht.
## Reine Anzeige: Der Kartenaufbau (br_map.gd) weiß davon nichts, die Kennungen sieht kein Spieler.

const BrMap := preload("res://minigames/battle_royale/br_map.gd")
## Ausschnitt der kleinen Insel (x/z in Metern)
const AREA := Rect2(-BrMap.HALF, -BrMap.HALF, BrMap.HALF * 2.0, BrMap.HALF * 2.0)

## "at": Mitte des Ortes (x/z in Metern), Berg und See ein Stück auseinandergerückt, damit beide Schilder Platz haben.
## Namen mit Stabreim; im Englischen eigene, keine Übersetzung. Jeder nennt etwas, das man dort sieht.
const PLACES: Array[Dictionary] = [ # loc
	{ "id": "town", "at": Vector2(0, 0), "name": "Moneten-Markt" },
	{ "id": "forest", "at": Vector2(-72, -62), "name": "Holzkopf-Hütten" },
	{ "id": "mountain", "at": Vector2(80, -62), "name": "Goldklo-Gipfel" },
	{ "id": "lake", "at": Vector2(26, -110), "name": "Bibber-Badeparadies" },
	{ "id": "western", "at": Vector2(-76, 75), "name": "Pleite-Prärie" },
	{ "id": "harbor", "at": Vector2(80, 76), "name": "Kran-Kai" },
]

## Was die große Insel (br_map_big.gd) dazubekommt.
const MORE_PLACES: Array[Dictionary] = [ # loc
	{ "id": "power", "at": Vector2(84, -206), "name": "Kurzschluss-Kraftwerk" },
	{ "id": "temple", "at": Vector2(20, -304), "name": "Tempel-Trümmer" },
	{ "id": "airfield", "at": Vector2(-140, -318), "name": "Pannen-Piste" },
	{ "id": "volcano", "at": Vector2(-304, -300), "name": "Krawall-Krater" },
	{ "id": "blocks", "at": Vector2(-320, -130), "name": "Platten-Palast" },
	{ "id": "castle", "at": Vector2(-306, 50), "name": "Grusel-Gemäuer" },
	{ "id": "camp", "at": Vector2(-206, 90), "name": "Camping-Chaos" },
	{ "id": "farm", "at": Vector2(-200, -24), "name": "Kuhfladen-Koppel" },
	{ "id": "swamp", "at": Vector2(-206, -192), "name": "Matsch-Moor" },
	{ "id": "fair", "at": Vector2(-62, -204), "name": "Rummel-Ruine" },
]

## Schriftgröße: Auf dem Bildschirm sollen es auch im kleinen Fenster MIN_PIXELS sein.
const FONT_SIZE := 17
const FONT_MAX := 24
const MIN_PIXELS := 12.0
## Auf der großen Insel stehen 16 Schilder statt sechs: Größer passte die Schrift nicht.
const FONT_MAX_BIG := 20
const PAD := Vector2(5, 3)
## Zeilenabstand als Vielfaches der Schriftgröße (enger als sonst, damit die Schilder klein bleiben)
const LINE := 1.05
## So weit (in Metern) darf ein Schild von der Ortsmitte wegrücken, um Platz zu machen.
const SHIFTS_X: Array[float] = [0.0, -12.0, 12.0, -24.0, 24.0, -36.0, 36.0, -54.0, 54.0]
const SHIFTS_Y: Array[float] = [0.0, -9.0, 9.0, -18.0, 18.0, -27.0, 27.0]
## Was ein Schild verdeckt, kostet: der eigene Pfeil am meisten, Linien am wenigsten.
const COST_OWN := 400.0
const COST_MARK := 100.0
const COST_LINE := 8.0
## Weiter als NEAR Meter weg steht ein Name auf der großen Insel leicht bei einem anderen Ort: Dann lieber etwas verdecken.
const NEAR := 64.0
const COST_FAR := 3.0
## So viel besser muss ein neuer Platz sein, sonst bleibt das Schild stehen (kein Zappeln).
const STAY := 3.0


## Alle Orte dieser Insel.
static func all(big: bool) -> Array[Dictionary]:
	return PLACES + MORE_PLACES if big else PLACES


## Name eines Ortes (deutsch).
static func name_of(id: String) -> String:
	for place in all(true):
		if place["id"] == id:
			return place["name"]
	return ""


## Schriftgröße bei diesem Maßstab des Fensters (1 = 1280 x 720).
static func font_size(window_scale: float, big := false) -> int:
	return clampi(ceili(MIN_PIXELS / maxf(window_scale, 0.1)), FONT_SIZE, FONT_MAX_BIG if big else FONT_MAX)


## Name in zwei möglichst gleich breiten Zeilen, getrennt am Leerzeichen, sonst nach einem Bindestrich.
static func lines(text: String) -> PackedStringArray:
	var sign := " " if text.contains(" ") else "-"
	var best := PackedStringArray([text])
	for i in range(1, text.length() - 1):
		if text[i] != sign:
			continue
		var parts := PackedStringArray([text.substr(0, i + 1).strip_edges(), text.substr(i + 1)])
		if maxi(parts[0].length(), parts[1].length()) < Array(best).map(func(s: String) -> int: return s.length()).max():
			best = parts
	return best


## Größe des Schilds samt Rand.
static func plate_size(font: Font, text: String, size: int) -> Vector2:
	var wide := 0.0
	var parts := lines(text)
	for line in parts:
		wide = maxf(wide, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	return (Vector2(wide, LINE * size * parts.size()) + PAD * 2.0).ceil()


## Schilder platzieren. sizes: Größe je Ort; edge: Kantenlänge der Karte; own: Rechteck des eigenen Pfeils (ohne
## Größe = keiner); marks: Rechtecke von Mitspielern und Kisten; circles: [[Mitte, Radius], ...] und
## line: [von, nach] oder leer, alles in Kartenpixeln;
## old: Verschiebungen vom letzten Mal. Liefert je Ort die Verschiebung in Metern.
## Überlappen können sich Schilder nie: Es beginnt mit einer Lage ohne Überlappung (die letzte oder alle am Ort
## selbst), und jedes rückt nur dorthin, wo gerade kein anderes steht. places und area: Orte und Ausschnitt dieser Insel.
static func arrange(sizes: Array[Vector2], edge: float, own: Rect2, marks: Array[Rect2], circles: Array, line: Array,
		old: Array[Vector2] = [], places: Array[Dictionary] = PLACES, area := AREA) -> Array[Vector2]:
	var result: Array[Vector2] = old.duplicate()
	var wide := area.size.x / AREA.size.x # gleich viele Kartenpixel auf beiden Inseln
	var plates := _plates(result, sizes, edge, places, area)
	if plates.is_empty() or _overlapping(plates):
		result.resize(places.size())
		result.fill(Vector2.ZERO)
		plates = _plates(result, sizes, edge, places, area)
		_spread(result, plates, sizes, edge, places, area)
	for step in places.size() * 2: # zweimal: Beim zweiten Mal haben die anderen schon Platz gemacht
		var i := step % places.size()
		var best: Vector2 = result[i]
		var best_cost := _cost(plates[i], best, own, marks, circles, line) - STAY
		if best_cost <= 0.0:
			continue # besser geht es nicht
		for dy in SHIFTS_Y:
			for dx in SHIFTS_X:
				var shift := Vector2(dx, dy) * wide
				var plate := plate_rect(places[i], shift, sizes[i], edge, area)
				var cost := _cost(plate, shift, own, marks, circles, line)
				if cost < best_cost and not _hits_other(plate, i, plates):
					best_cost = cost
					best = shift
		result[i] = best
		plates[i] = plate_rect(places[i], best, sizes[i], edge, area)
	# Festgefahren (die Nachbarn lassen keinen Platz): noch einmal, alle vom Ort selbst aus
	if own.has_area() and not old.is_empty() and plates.any(func(plate: Rect2) -> bool: return plate.intersects(own)):
		return arrange(sizes, edge, own, marks, circles, line, [], places, area)
	if own.has_area():
		for i in plates.size():
			if plates[i].intersects(own):
				for space: float in [0.0, -7.0]: # notfalls reicht es, wenn die Mitte des Pfeils frei bleibt
					if plates[i].intersects(own.grow(space)):
						_dodge(i, result, plates, sizes, edge, own.grow(space), places, area)
	return result


## Letzter Ausweg, wenn es eng ist: ein Schild, das den eigenen Pfeil verdeckt, auf den nächsten freien Fleck in feineren Schritten setzen.
static func _dodge(index: int, shifts: Array[Vector2], plates: Array[Rect2], sizes: Array[Vector2], edge: float, own: Rect2, places: Array[Dictionary], area: Rect2) -> void:
	var best := INF
	for iz in range(-20, 21):
		for ix in range(-20, 21):
			var shift := Vector2(ix, iz) * 3.0 * area.size.x / AREA.size.x
			var plate := plate_rect(places[index], shift, sizes[index], edge, area)
			if shift.length() < best and not plate.intersects(own) and not _hits_other(plate, index, plates):
				best = shift.length()
				shifts[index] = shift
				plates[index] = plate


## Stünden zwei Schilder schon am Ort selbst übereinander (nur auf der großen Insel), weicht das hintere auf den nächsten freien Platz aus.
static func _spread(shifts: Array[Vector2], plates: Array[Rect2], sizes: Array[Vector2], edge: float, places: Array[Dictionary], area: Rect2) -> void:
	var wide := area.size.x / AREA.size.x
	for i in plates.size():
		var before := plates.slice(0, i)
		if not before.any(func(other: Rect2) -> bool: return plates[i].grow(2.0).intersects(other)):
			continue
		var best := INF
		for dy in SHIFTS_Y:
			for dx in SHIFTS_X:
				var shift := Vector2(dx, dy) * wide
				var plate := plate_rect(places[i], shift, sizes[i], edge, area)
				if shift.length() < best and not before.any(func(other: Rect2) -> bool: return plate.grow(2.0).intersects(other)):
					best = shift.length()
					shifts[i] = shift
					plates[i] = plate


static func _plates(shifts: Array[Vector2], sizes: Array[Vector2], edge: float, places: Array[Dictionary], area: Rect2) -> Array[Rect2]:
	var plates: Array[Rect2] = []
	for i in shifts.size():
		plates.append(plate_rect(places[i], shifts[i], sizes[i], edge, area))
	return plates


static func _hits_other(plate: Rect2, index: int, plates: Array[Rect2]) -> bool:
	for i in plates.size():
		if i != index and plate.grow(2.0).intersects(plates[i]):
			return true
	return false


static func _overlapping(plates: Array[Rect2]) -> bool:
	for i in plates.size():
		if _hits_other(plates[i], i, plates):
			return true
	return false


static func _cost(plate: Rect2, shift: Vector2, own: Rect2, marks: Array[Rect2], circles: Array, line: Array) -> float:
	var cost := shift.length() * 0.1 + maxf(0.0, shift.length() - NEAR) * COST_FAR
	if own.has_area() and plate.intersects(own):
		cost += COST_OWN
	for mark in marks:
		if plate.intersects(mark):
			cost += COST_MARK
	for circle: Array in circles:
		if _touches_circle(plate, circle[0], circle[1]):
			cost += COST_LINE
	if line.size() == 2 and _touches_line(plate, line[0], line[1]):
		cost += COST_LINE
	return cost


## Schild des Ortes auf einer Karte dieser Kantenlänge, immer ganz auf der Karte.
static func plate_rect(place: Dictionary, shift: Vector2, size: Vector2, edge: float, area := AREA) -> Rect2:
	var center: Vector2 = ((place["at"] as Vector2) + shift - area.position) / area.size * edge
	return Rect2((center - size / 2.0).clamp(Vector2(4, 4), Vector2(edge - 4.0, edge - 4.0) - size).round(), size)


## Läuft die Kreislinie durch das Schild?
static func _touches_circle(plate: Rect2, center: Vector2, radius: float) -> bool:
	var near := center.clamp(plate.position, plate.end)
	var far := 0.0
	for corner: Vector2 in [plate.position, plate.end, Vector2(plate.position.x, plate.end.y), Vector2(plate.end.x, plate.position.y)]:
		far = maxf(far, center.distance_to(corner))
	return center.distance_to(near) <= radius + 2.0 and far >= radius - 2.0


static func _touches_line(plate: Rect2, from: Vector2, to: Vector2) -> bool:
	if plate.has_point(from) or plate.has_point(to):
		return true
	var corners: Array[Vector2] = [plate.position, Vector2(plate.end.x, plate.position.y), plate.end, Vector2(plate.position.x, plate.end.y)]
	for i in 4:
		if Geometry2D.segment_intersects_segment(from, to, corners[i], corners[(i + 1) % 4]) != null:
			return true
	return false
