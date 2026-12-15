extends RefCounted
## Regeln von „Brückenbauer“ ohne Szene: Raster, Kosten, Statik, Fahrt des Lasters, Sabotage.
##
## Jede Brücke ist ein Raster über der Schlucht: COLS Felder breit, ROWS Reihen hoch. Reihe 0 ist
## die Fahrbahn (Brett oder Balken), darunter (Reihen 1 bis ROWS-1) gehen nur Balken.
##   - Pfeiler: eine Spalte, in der alle Reihen unter der Fahrbahn einen heilen Balken haben. Er
##     steht auf dem Grund und trägt die Fahrbahn darüber ganz.
##   - Strebe: ein heiler Balken direkt unter der Fahrbahn (Reihe 1), der kein Pfeiler ist. Er
##     versteift das Feld zwischen zwei Stützen.
##   - Feld: die Fahrbahn zwischen zwei Stützen (Felskante oder Pfeiler). Seine Belastung ist
##     LAST * Länge / (schwächstes Fahrbahnteil * DECK_FACTOR + Streben * BRACE_FACTOR).
##     Über 1 bricht es, sobald der Laster drauffährt.
## Angesägte Teile (Sabotage, Termiten) tragen nur noch SAWN_FACTOR; angesägte Balken unten zählen
## gar nicht mehr als Pfeiler oder Strebe. Reparieren kostet REPAIR_COST.

enum Part { EMPTY, PLANK, BEAM }

const COLS := 8
const ROWS := 3
## Ein Feld ist so breit (x) und so hoch (y), die Fahrbahn so breit (z).
const CELL := 1.5
const CELL_H := 1.4
const ROAD_WIDTH := 2.6
## Abstand der Brücken nebeneinander.
const LANE_GAP := 4.2

const WOOD := 20
const SAWS := 3
const REPAIR_COST := 1
const BUILD_TIME := 60.0
## So lange vor Schluss ist Sägen verboten (man soll noch reparieren können).
const SAW_LOCK := 8.0
## Termiten (Mutation): so oft nagen sie an jeder Brücke.
const TERMITE_INTERVAL := 15.0
## Termiten: dafür gibt es so viel mehr Holz.
const TERMITE_WOOD := 6

const LOAD := 1.0
const DECK_FACTOR := 2.0
const BRACE_FACTOR := 1.5
const SAWN_FACTOR := 0.4
## Ab dieser Belastung wird ein Teil gelb angezeigt (darüber hinaus 1.0: rot, bricht).
const WARN := 0.75

const PART_NAMES := { Part.PLANK: "Brett", Part.BEAM: "Balken" }

## Bauteile zum Auswählen (Mausrad): Jedes setzt sich in seine Reihe(n) der Spalte unter der Maus.
##   Brett: leichte Fahrbahn. Balken: starke Fahrbahn (zählt doppelt). Strebe: Balken direkt unter
##   der Fahrbahn, versteift das Feld. Pfeiler: Balken bis zum Grund, trägt die Fahrbahn darüber ganz.
enum Tool { PLANK, DECK_BEAM, BRACE, PILLAR }
const TOOLS := [Tool.PLANK, Tool.DECK_BEAM, Tool.BRACE, Tool.PILLAR]
const TOOL_NAMES := { Tool.PLANK: "Brett", Tool.DECK_BEAM: "Balken", Tool.BRACE: "Strebe", Tool.PILLAR: "Pfeiler" }
const TOOL_INFO := {
	Tool.PLANK: "leichte Fahrbahn",
	Tool.DECK_BEAM: "starke Fahrbahn",
	Tool.BRACE: "versteift von unten",
	Tool.PILLAR: "trägt bis zum Grund",
}


static func cost(part: int) -> int:
	return 2 if part == Part.BEAM else (1 if part == Part.PLANK else 0)


static func empty_grid() -> PackedInt32Array:
	var grid := PackedInt32Array()
	grid.resize(ROWS * COLS)
	grid.fill(0)
	return grid


static func valid_cell(row: int, col: int) -> bool:
	return row >= 0 and row < ROWS and col >= 0 and col < COLS


static func index(row: int, col: int) -> int:
	return row * COLS + col


static func part_at(grid: PackedInt32Array, row: int, col: int) -> int:
	return grid[index(row, col)] & 3


static func is_sawn(grid: PackedInt32Array, row: int, col: int) -> bool:
	return (grid[index(row, col)] & 4) != 0


static func set_cell(grid: PackedInt32Array, row: int, col: int, part: int, sawn: bool) -> void:
	grid[index(row, col)] = part | (4 if sawn and part != Part.EMPTY else 0)


## Was ein Klick (Bauen) auf dieses Feld macht: [neues Teil, Kosten] oder [] (geht nicht).
## Leer -> Brett (Fahrbahn) bzw. Balken (darunter); Brett -> Balken; angesägt -> reparieren.
static func build_step(grid: PackedInt32Array, row: int, col: int) -> Array:
	if not valid_cell(row, col):
		return []
	var part := part_at(grid, row, col)
	if part != Part.EMPTY and is_sawn(grid, row, col):
		return [part, REPAIR_COST]
	if part == Part.EMPTY:
		return [Part.PLANK, cost(Part.PLANK)] if row == 0 else [Part.BEAM, cost(Part.BEAM)]
	if part == Part.PLANK:
		return [Part.BEAM, cost(Part.BEAM) - cost(Part.PLANK)]
	return []


## Felder, die ein Bauteil in einer Spalte belegt: [[Reihe, Teil], ...].
static func tool_cells(tool: int, col: int) -> Array:
	match tool:
		Tool.PLANK:
			return [[0, Part.PLANK]]
		Tool.DECK_BEAM:
			return [[0, Part.BEAM]]
		Tool.BRACE:
			return [[1, Part.BEAM]]
		Tool.PILLAR:
			var cells: Array = []
			for row in range(1, ROWS):
				cells.append([row, Part.BEAM])
			return cells
	return []


## Voller Preis eines Bauteils (auf leerem Feld).
static func tool_cost(tool: int) -> int:
	var total := 0
	for cell: Array in tool_cells(tool, 0):
		total += cost(cell[1])
	return total


static func valid_tool(tool: int) -> bool:
	return tool in TOOLS


## Was ein Klick mit diesem Bauteil auf Feld (row, col) macht: [[Reihe, Spalte, Teil, Kosten], ...]
## ([] = nichts zu tun). Zeigt die Maus auf ein angesägtes Teil, wird genau das repariert
## (gleiches Teil, REPAIR_COST). Sonst setzt das Bauteil seine Felder der Spalte; schon gleiche
## bleiben, andere werden getauscht (Kosten = Preis neu - Preis alt, Balken -> Brett gibt 1 zurück).
static func place_steps(grid: PackedInt32Array, tool: int, row: int, col: int) -> Array:
	if not valid_cell(row, col) or not valid_tool(tool):
		return []
	if part_at(grid, row, col) != Part.EMPTY and is_sawn(grid, row, col):
		return [[row, col, part_at(grid, row, col), REPAIR_COST]]
	var steps: Array = []
	for cell: Array in tool_cells(tool, col):
		var old := part_at(grid, cell[0], col)
		if old != Part.EMPTY and is_sawn(grid, cell[0], col): # angesägtes Teil darunter: reparieren
			steps.append([cell[0], col, old, REPAIR_COST])
			continue
		if old == cell[1]:
			continue
		steps.append([cell[0], col, cell[1], cost(cell[1]) - cost(old)])
	return steps


static func steps_cost(steps: Array) -> int:
	var total := 0
	for step: Array in steps:
		total += step[3]
	return total


## Raster nach den Schritten (für die Vorschau).
static func apply_steps(grid: PackedInt32Array, steps: Array) -> PackedInt32Array:
	var result := grid.duplicate()
	for step: Array in steps:
		set_cell(result, step[0], step[1], step[2], false)
	return result


## Was Abreißen mit diesem Bauteil in der Spalte trifft: [[Reihe, Spalte], ...] (nur belegte Felder).
static func take_cells(grid: PackedInt32Array, tool: int, col: int) -> Array:
	var cells: Array = []
	if col < 0 or col >= COLS or not valid_tool(tool):
		return cells
	for cell: Array in tool_cells(tool, col):
		if part_at(grid, cell[0], col) != Part.EMPTY:
			cells.append([cell[0], col])
	return cells


## Belastung, mit der ein Teil gefärbt wird: Pfeiler 0, Fahrbahn und Streben nach ihrem Feld,
## -1 für Teile, die nichts tragen (angesägter Pfeilerrest, Balken unten ohne Strebe darüber).
static func piece_stress(grid: PackedInt32Array, row: int, col: int) -> float:
	if row == 0:
		return stress_at(grid, col)
	if is_pillar(grid, col):
		return 0.0
	if row == 1 and is_brace(grid, col):
		return stress_at(grid, col)
	return -1.0


## Kurze Vorhersage für die Anzeige: [Text, Ampel 0 grün / 1 gelb / 2 rot].
static func forecast(grid: PackedInt32Array, load := LOAD) -> Array:
	var result := drive(grid, load)
	if arrived(result):
		var worst := 0.0
		for col in COLS:
			worst = maxf(worst, stress_at(grid, col, load))
		return ["Laster kommt drüber" + (", aber knapp!" if worst > WARN else "!"), 1 if worst > WARN else 0]
	if result["hole"]:
		if pieces(grid).is_empty():
			return ["Noch keine Fahrbahn", 2]
		return ["Loch bei Feld %d" % (result["reached"] + 1), 2]
	return ["Bricht ein bei Feld %d" % (result["reached"] + 1), 2]


## Abreißen gibt das Holz zurück, außer bei angesägten Teilen.
static func refund(grid: PackedInt32Array, row: int, col: int) -> int:
	if not valid_cell(row, col) or is_sawn(grid, row, col):
		return 0
	return cost(part_at(grid, row, col))


static func is_pillar(grid: PackedInt32Array, col: int) -> bool:
	for row in range(1, ROWS):
		if part_at(grid, row, col) != Part.BEAM or is_sawn(grid, row, col):
			return false
	return true


static func is_brace(grid: PackedInt32Array, col: int) -> bool:
	return part_at(grid, 1, col) == Part.BEAM and not is_sawn(grid, 1, col) and not is_pillar(grid, col)


static func deck_strength(grid: PackedInt32Array, col: int) -> float:
	var part := part_at(grid, 0, col)
	if part == Part.EMPTY:
		return 0.0
	var strength := 2.0 if part == Part.BEAM else 1.0
	return strength * (SAWN_FACTOR if is_sawn(grid, 0, col) else 1.0)


## Feld, in dem die Spalte liegt: [erste Spalte, letzte Spalte]. Ein Pfeiler ist sein eigenes
## Feld (Länge 0, trägt immer).
static func span_of(grid: PackedInt32Array, col: int) -> Vector2i:
	if is_pillar(grid, col):
		return Vector2i(col, col - 1)
	var first := col
	while first > 0 and not is_pillar(grid, first - 1):
		first -= 1
	var last := col
	while last < COLS - 1 and not is_pillar(grid, last + 1):
		last += 1
	return Vector2i(first, last)


## Belastung des Feldes (0 = Pfeiler, über 1 bricht). Fehlende Bretter zählen nicht mit,
## an ihnen fällt der Laster ohnehin hinunter.
static func stress_at(grid: PackedInt32Array, col: int, load := LOAD) -> float:
	var span := span_of(grid, col)
	var length := span.y - span.x + 1
	if length <= 0:
		return 0.0
	var weakest := INF
	var braces := 0
	for c in range(span.x, span.y + 1):
		if part_at(grid, 0, c) != Part.EMPTY:
			weakest = minf(weakest, deck_strength(grid, c))
		if is_brace(grid, c):
			braces += 1
	if weakest == INF:
		weakest = 0.0
	var capacity := weakest * DECK_FACTOR + braces * BRACE_FACTOR
	return INF if capacity <= 0.0 else load * length / capacity


static func holds(stress: float) -> bool:
	return stress <= 1.0 + 0.0001


## Fahrt des Lasters von links nach rechts: { "reached": überquerte Felder (COLS = drüben),
## "hole": fiel er durch ein Loch, "collapse": Spalten des eingestürzten Feldes }.
static func drive(grid: PackedInt32Array, load := LOAD) -> Dictionary:
	var checked := {}
	for col in COLS:
		if part_at(grid, 0, col) == Part.EMPTY:
			return { "reached": col, "hole": true, "collapse": [] }
		var span := span_of(grid, col)
		if checked.has(span):
			continue
		checked[span] = true
		if not holds(stress_at(grid, col, load)):
			var cols: Array[int] = []
			for c in range(span.x, span.y + 1):
				cols.append(c)
			return { "reached": col, "hole": false, "collapse": cols }
	return { "reached": COLS, "hole": false, "collapse": [] }


static func arrived(result: Dictionary) -> bool:
	return result["reached"] >= COLS


## Wertung: erst wie weit der Laster kam, dann übriges Holz (sparsam gewinnt).
static func score(reached: int, wood_left: int) -> int:
	return reached * 100 + wood_left


## Holz zu Beginn (mit Termiten mehr).
static func start_wood(termites: bool) -> int:
	return WOOD + (TERMITE_WOOD if termites else 0)


## Teile einer Brücke als [Reihe, Spalte] (optional nur heile).
static func pieces(grid: PackedInt32Array, only_whole := false) -> Array:
	var result: Array = []
	for row in ROWS:
		for col in COLS:
			if part_at(grid, row, col) != Part.EMPTY and not (only_whole and is_sawn(grid, row, col)):
				result.append([row, col])
	return result


## Termiten oder ein Bot suchen sich ein heiles Teil aus ([Reihe, Spalte] oder []).
static func pick_piece(grid: PackedInt32Array, rng: RandomNumberGenerator) -> Array:
	var whole := pieces(grid, true)
	if whole.is_empty():
		return []
	return whole[rng.randi_range(0, whole.size() - 1)]


static func lane_z(lane: int, count: int) -> float:
	return (lane - (count - 1) / 2.0) * LANE_GAP


## Mitte eines Feldes in Brückenkoordinaten (x längs, y hoch; z kommt von der Brücke).
static func cell_center(row: int, col: int) -> Vector2:
	return Vector2((col + 0.5) * CELL, -(row + 0.5) * CELL_H)


## Feld unter einem Punkt der Brückenebene, Vector2i(Spalte, Reihe) oder (-1, -1).
static func cell_at(x: float, y: float) -> Vector2i:
	var col := floori(x / CELL)
	var row := floori(-y / CELL_H)
	return Vector2i(col, row) if valid_cell(row, col) else Vector2i(-1, -1)


## Bauweisen für Bots, jede hält mit vollem Laster und kostet höchstens WOOD:
## [Reihe, Spalte, Teil] in Bau-Reihenfolge.
static func bot_plans() -> Array:
	var plans: Array = []
	# Zwei Pfeiler und Bretter (16 Holz)
	var two_pillars: Array = []
	for col in COLS:
		two_pillars.append([0, col, Part.PLANK])
		if col == 2 or col == 5:
			for row in range(1, ROWS):
				two_pillars.append([row, col, Part.BEAM])
	plans.append(two_pillars)
	# Bretter mit vier Streben (16 Holz)
	var braces: Array = []
	for col in COLS:
		braces.append([0, col, Part.PLANK])
		if col in [1, 3, 4, 6]:
			braces.append([1, col, Part.BEAM])
	plans.append(braces)
	# Ein Pfeiler, Balken als Fahrbahn (20 Holz)
	var one_pillar: Array = []
	for col in COLS:
		one_pillar.append([0, col, Part.BEAM])
		if col == 3:
			for row in range(1, ROWS):
				one_pillar.append([row, col, Part.BEAM])
	plans.append(one_pillar)
	return plans


static func plan_cost(plan: Array) -> int:
	var total := 0
	for step: Array in plan:
		total += cost(step[2])
	return total


static func plan_grid(plan: Array) -> PackedInt32Array:
	var grid := empty_grid()
	for step: Array in plan:
		set_cell(grid, step[0], step[1], step[2], false)
	return grid
