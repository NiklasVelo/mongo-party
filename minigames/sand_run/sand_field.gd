extends RefCounted
## Spielfeld von Sand Run, reine Rechnung ohne Knoten: drei runde Ebenen aus kleinen Sandfeldern übereinander, jede etwas
## größer als die darüber: Wer oben über den Rand läuft, landet auf der nächsten und ist nicht gleich raus.
## Ein betretenes Feld sackt ab und bricht nach SINK_TIME weg. Der Server führt das Feld (tread, advance) und
## schickt nur Feldnummern; die Clients übernehmen sie mit press() und drop(). Bots und Tests rechnen hiermit.

const LAYERS := 3
const LAYER_SPACING := 7.0
const TILE := 1.2
## So viele Felder ragt eine Ebene ringsum über die darüber hinaus.
const LEDGE := 2.5
## Vom Betreten bis zum Wegbrechen. Ein Feld genau über die Ecken kostet rennend 0,26 s (6,5 m/s), die Kante trägt noch
## ein Stück: Durchrennen reicht immer. Auf einem Feld ausbremsen und wieder anlaufen reicht nicht.
const SINK_TIME := 0.25
## Figur (Halbmesser 0,35 m) steht noch auf der Kante, obwohl ihre Mitte schon über dem Loch ist.
const EDGE := 0.36
## Abstand der Messpunkte auf dem Weg zwischen zwei gemeldeten Positionen.
const STEP := 0.3

enum State { SAND, SINKING, GONE, OUTSIDE }

var width := 0 # Durchmesser der obersten Ebene in Feldern
var size := 0 # Kantenlänge des Rasters, in dem jede Ebene liegt (Platz für die unterste)
var per_layer := 0
var states := PackedByteArray()
var _due: Array = [] # [Zeitpunkt, Feld], älteste zuerst
var _now := 0.0


func _init(player_count: int) -> void:
	width = width_for(player_count)
	size = width + ceili(LEDGE * (LAYERS - 1)) * 2
	per_layer = size * size
	states.resize(per_layer * LAYERS)
	for i in states.size():
		states[i] = State.SAND if _inside(i) else State.OUTSIDE


## Durchmesser der obersten Ebene in Feldern. Wächst so, dass eine Runde bei jeder Spielerzahl etwa gleich lang dauert.
static func width_for(player_count: int) -> int:
	return clampi(roundi(sqrt(78.0 * player_count + 130.0)), 14, 34)


## Halbmesser einer Ebene in Metern.
func radius(layer: int) -> float:
	return (width / 2.0 + LEDGE * layer) * TILE


func _inside(index: int) -> bool:
	var at := center(index)
	return Vector2(at.x, at.z).length() <= radius(index / per_layer)


## Zahl der Felder einer Ebene, die noch stehen (auch die gerade absackenden).
func standing(layer: int) -> int:
	var count := 0
	for i in range(layer * per_layer, (layer + 1) * per_layer):
		count += int(states[i] <= State.SINKING)
	return count


# --- Lage ------------------------------------------------------------------------------------

static func layer_y(layer: int) -> float:
	return -LAYER_SPACING * layer


## Ebene, auf der eine Figur in dieser Höhe steht, sonst -1.
static func layer_at(y: float) -> int:
	for layer in LAYERS:
		if absf(y - layer_y(layer)) < 0.5:
			return layer
	return -1


## Nächste Ebene unter einer Figur (LAYERS, wenn keine mehr kommt).
static func layer_below(y: float) -> int:
	for layer in LAYERS:
		if y > layer_y(layer) - 0.5:
			return layer
	return LAYERS


## Mitte der Oberseite eines Felds.
func center(index: int) -> Vector3:
	var half := (size - 1) / 2.0
	var local := index % per_layer
	return Vector3((local % size - half) * TILE, layer_y(index / per_layer), (local / size - half) * TILE)


## Feld unter x/z auf einer Ebene, -1 außerhalb des Rasters.
func index_at(x: float, z: float, layer: int) -> int:
	var column := floori(x / TILE + size / 2.0)
	var row := floori(z / TILE + size / 2.0)
	if layer < 0 or layer >= LAYERS or column < 0 or row < 0 or column >= size or row >= size:
		return -1
	return layer * per_layer + row * size + column


func state(index: int) -> int:
	return states[index] if index >= 0 else State.OUTSIDE


## Nachbarfeld, -1 außerhalb des Rasters.
func neighbor(index: int, dx: int, dz: int) -> int:
	var local := index % per_layer
	var column := local % size + dx
	var row := local / size + dz
	if column < 0 or row < 0 or column >= size or row >= size:
		return -1
	return index + dz * size + dx


## Startplätze: gleichmäßig auf einem Kreis, alle gleich weit von Mitte und Rand. Allein in der Mitte.
func start_positions(count: int) -> Array[Vector3]:
	var positions: Array[Vector3] = []
	for i in count:
		var angle := TAU * (i + 0.5) / count
		var spot := Vector3(cos(angle), 0, sin(angle)) * (radius(0) * 0.62 if count > 1 else 0.0)
		positions.append(spot + Vector3.UP * 0.05)
	return positions


# --- Regeln (nur Server) -----------------------------------------------------------------------

## Eine Figur ist am Boden von from nach to gelaufen: betritt alle Felder dazwischen. Liefert die neu ausgelösten.
func tread(from: Vector3, to: Vector3) -> PackedInt32Array:
	var hit := PackedInt32Array()
	var layer := layer_at(to.y)
	if layer < 0:
		return hit
	var steps := maxi(1, ceili(Vector2(to.x - from.x, to.z - from.z).length() / STEP))
	for i in range(1, steps + 1):
		var p := from.lerp(to, float(i) / steps)
		var index := index_at(p.x, p.z, layer)
		if state(index) <= State.SINKING:
			_step_on(index, hit)
		elif i == steps: # steht nur noch auf Kanten: Die halten auch nicht
			for k in 8:
				var way := Vector2.from_angle(TAU * k / 8.0) * EDGE
				_step_on(index_at(p.x + way.x, p.z + way.y, layer), hit)
	return hit


func _step_on(index: int, hit: PackedInt32Array) -> void:
	if state(index) == State.SAND:
		press(index)
		_due.append([_now + SINK_TIME, index])
		hit.append(index)


## Zeit weiterstellen; liefert die Felder, die jetzt wegbrechen.
func advance(delta: float) -> PackedInt32Array:
	_now += delta
	var fallen := PackedInt32Array()
	while not _due.is_empty() and _due[0][0] <= _now:
		var index: int = _due.pop_front()[1]
		if states[index] == State.SINKING:
			drop(index)
			fallen.append(index)
	return fallen


## Felder, auf denen ein Sieger am Ende sicher steht: 5 × 5 um ihn auf der Ebene unter seinen Füßen (sonst der untersten).
func rescue(pos: Vector3) -> PackedInt32Array:
	var layer := mini(layer_below(pos.y), LAYERS - 1)
	var reach := radius(layer) - TILE
	var flat := Vector2(pos.x, pos.z).limit_length(reach)
	var middle := index_at(flat.x, flat.y, layer)
	var result := PackedInt32Array()
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			var index := neighbor(middle, dx, dz)
			if index >= 0 and states[index] != State.OUTSIDE:
				result.append(index)
	return result


# --- Zustand (Server und Clients) ----------------------------------------------------------------

func press(index: int) -> void:
	if state(index) == State.SAND:
		states[index] = State.SINKING


func drop(index: int) -> void:
	if state(index) <= State.SINKING:
		states[index] = State.GONE


func restore(index: int) -> void:
	if state(index) != State.OUTSIDE:
		states[index] = State.SAND
