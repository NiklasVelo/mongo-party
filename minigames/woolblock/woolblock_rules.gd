extends RefCounted
## Regeln von Woolblock ohne Szene und ohne Autoloads (getestet in tools/woolblock_test.gd):
## Farben, Verteilung der Farbflächen, Countdown und Siegregel.
## Einbinden per: const Rules := preload("res://minigames/woolblock/woolblock_rules.gd")

## Name (in Großbuchstaben, so steht er im Spiel) und Farbe.
const COLORS: Array[Dictionary] = [
	{ "name": "ROT", "color": Color(0.92, 0.16, 0.16) }, # loc
	{ "name": "HELLBLAU", "color": Color(0.45, 0.8, 1.0) },
	{ "name": "GRÜN", "color": Color(0.2, 0.78, 0.28) },
	{ "name": "GELB", "color": Color(1.0, 0.9, 0.2) },
	{ "name": "ORANGE", "color": Color(1.0, 0.55, 0.1) },
	{ "name": "LILA", "color": Color(0.68, 0.32, 0.92) },
]

## Kantenlänge eines Blocks in Metern.
const CELL := 3.0
## Kleinste Arena (1–2 Spieler) und größte (ab 8 Spielern, reicht auch für 12).
const MIN_GRID := 12
const MAX_GRID := 18
## Jede Farbe kommt in mindestens so vielen getrennten Flächen vor ...
const MIN_PATCHES := 2
## ... und jede Fläche hat mindestens so viele Blöcke (2x2 = 6 x 6 m, Platz für mehrere Spieler).
const MIN_PATCH_CELLS := 4
## Kleinere Flächen werden beim Bauen mit dem Nachbarn verschmolzen.
const MERGE_BELOW := 6
## Jede Farbe liegt in mindestens so vielen der vier Arena-Viertel (über die Arena verteilt).
const MIN_QUADRANTS := 3

## Countdown der 1. Runde, Verkürzung je Runde und Untergrenze (Sekunden).
const COUNTDOWN_START := 8.0
const COUNTDOWN_STEP := 0.8
const COUNTDOWN_MIN := 2.5

## Endphase: Ab der ersten Runde, deren Countdown nicht mehr kürzer ist als der davor (mit den
## Werten oben Runde 9), bleiben von der angesagten Farbe je Runde nur noch so viele Blöcke stehen.
## Der letzte Eintrag muss 1 sein: Wer diese Runde übersteht, gewinnt gemeinsam mit den anderen.
## Mit 7,7 s je Runde (2,5 s Countdown, 3,2 s Fallen, 2 s Pause) endet das Spiel nach gut 2 Minuten.
const ENDGAME_TILES: Array[int] = [12, 8, 5, 3, 2, 1]
## Welche Blöcke stehen bleiben: die zur Mitte nächsten, mit so viel Zufall (in Blöcken) beim
## Abstand, dass es nicht immer dieselben sind. Zur Mitte, damit man sie von überall erreichen kann.
const ENDGAME_JITTER := 3.0

## Wertung für alle, die am Ende gewonnen haben (über jeder Rundenzahl).
const WIN_SCORE := 1000.0


# --- Countdown ----------------------------------------------------------------------

## Sekunden Countdown in Runde round_number (1, 2, 3 ...): anfangs lang, dann immer kürzer.
static func countdown_for(round_number: int) -> float:
	return maxf(COUNTDOWN_MIN, COUNTDOWN_START - COUNTDOWN_STEP * (round_number - 1))


## Erste Runde der Endphase: die erste, deren Countdown nicht mehr kürzer wird.
static func endgame_start_round() -> int:
	var r := 2
	while countdown_for(r) < countdown_for(r - 1):
		r += 1
	return r


## Wie viele Blöcke der angesagten Farbe in Runde round_number stehen bleiben (-1 = alle).
static func tiles_for(round_number: int) -> int:
	var step := round_number - endgame_start_round()
	if step < 0:
		return -1
	return ENDGAME_TILES[mini(step, ENDGAME_TILES.size() - 1)]


## Die letzte Runde: nur noch ein Block; wer sie übersteht, gewinnt.
static func is_final_round(round_number: int) -> bool:
	return tiles_for(round_number) == 1


# --- Arena ------------------------------------------------------------------------

## Kantenlänge der Arena in Blöcken: wächst mit der Spielerzahl, immer gerade.
static func grid_size_for(player_count: int) -> int:
	return clampi(10 + player_count, MIN_GRID, MAX_GRID) / 2 * 2


## Farbverteilung: je Block ein Farbindex (Zeile für Zeile, z * n + x). Dieselbe Saat gibt auf
## allen Rechnern dieselbe Verteilung und erfüllt immer problems() == [].
static func make_layout(n: int, seed_value: int) -> PackedInt32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for attempt in 300:
		var layout := _try_layout(n, rng)
		if problems(layout, n).is_empty():
			return layout
	return fallback_layout(n)


## Sichere Verteilung aus 2x2-Blöcken, wenn der Zufall nach vielen Versuchen nichts Brauchbares ergibt.
static func fallback_layout(n: int) -> PackedInt32Array:
	var layout := PackedInt32Array()
	layout.resize(n * n)
	for z in n:
		for x in n:
			layout[z * n + x] = ((x / 2) * 2 + (z / 2) * 3) % COLORS.size()
	return layout


## Was an einer Verteilung nicht stimmt (leer = in Ordnung): Farbe zu selten, Fläche zu klein
## (also einzelne Blöcke), Farbe nicht über die Arena verteilt.
static func problems(layout: PackedInt32Array, n: int) -> Array[String]: # noloc
	var result: Array[String] = []
	if layout.size() != n * n:
		result.append("falsche Größe")
		return result
	var patches := patches_by_color(layout, n)
	for c in COLORS.size():
		var list: Array = patches[c]
		if list.size() < MIN_PATCHES:
			result.append("%s hat nur %d Fläche(n)" % [COLORS[c]["name"], list.size()])
		var quadrants := {}
		for patch: Array in list:
			if patch.size() < MIN_PATCH_CELLS:
				result.append("%s hat eine Fläche mit nur %d Block/Blöcken" % [COLORS[c]["name"], patch.size()])
			for cell: int in patch:
				quadrants[int(cell % n >= n / 2) + 2 * int(cell / n >= n / 2)] = true
		if quadrants.size() < MIN_QUADRANTS:
			result.append("%s liegt nur in %d Arena-Vierteln" % [COLORS[c]["name"], quadrants.size()])
	return result


## Zusammenhängende Flächen je Farbe (über die vier Nachbarn): Array je Farbindex mit
## einer Liste von Flächen, jede Fläche eine Liste von Blockindizes.
static func patches_by_color(layout: PackedInt32Array, n: int) -> Array:
	var result: Array = []
	for c in COLORS.size():
		result.append([])
	var seen := PackedByteArray()
	seen.resize(n * n)
	for start in n * n:
		if seen[start] == 1:
			continue
		var color := layout[start]
		var patch: Array[int] = []
		var stack: Array[int] = [start]
		seen[start] = 1
		while not stack.is_empty():
			var cell: int = stack.pop_back()
			patch.append(cell)
			var x := cell % n
			var z := cell / n
			for neighbor in [cell - 1 if x > 0 else -1, cell + 1 if x < n - 1 else -1,
					cell - n if z > 0 else -1, cell + n if z < n - 1 else -1]:
				if neighbor >= 0 and seen[neighbor] == 0 and layout[neighbor] == color:
					seen[neighbor] = 1
					stack.append(neighbor)
		result[color].append(patch)
	return result


## Wie viele Blöcke hat jede Farbe? (Farbindex -> Anzahl)
static func cells_per_color(layout: PackedInt32Array) -> PackedInt32Array:
	var counts := PackedInt32Array()
	counts.resize(COLORS.size())
	for color in layout:
		counts[color] += 1
	return counts


## Eine Farbe für die nächste Runde: nie dieselbe wie zuvor (previous, -1 = keine) und mit
## genug Blöcken, dass alle noch lebenden Spieler Platz haben.
static func pick_color(layout: PackedInt32Array, previous: int, alive_count: int, rng: RandomNumberGenerator) -> int:
	var counts := cells_per_color(layout)
	var options: Array[int] = []
	for c in COLORS.size():
		if c != previous and counts[c] >= maxi(MIN_PATCH_CELLS * MIN_PATCHES, alive_count):
			options.append(c)
	if options.is_empty():
		var best := 0
		for c in COLORS.size():
			if counts[c] > counts[best]:
				best = c
		return best
	return options[rng.randi_range(0, options.size() - 1)]


## Endphase: Lässt von der Farbe color nur keep Blöcke stehen (die zur Mitte nächsten, mit etwas
## Zufall aus seed_value), alle anderen Blöcke dieser Farbe bekommen die Farbe eines andersfarbigen
## Nachbarn (sonst die nächste Farbe). keep < 0 oder keep >= vorhandene Blöcke: unverändert.
## Dieselben Eingaben ergeben auf allen Rechnern dasselbe.
static func thin_out(layout: PackedInt32Array, n: int, color: int, keep: int, seed_value: int) -> PackedInt32Array:
	var result := layout.duplicate()
	var cells: Array[int] = []
	for cell in layout.size():
		if layout[cell] == color:
			cells.append(cell)
	if keep < 0 or cells.size() <= keep:
		return result
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var half := (n - 1) / 2.0
	var cost := {}
	for cell in cells:
		cost[cell] = Vector2(cell % n - half, cell / n - half).length() + rng.randf_range(0.0, ENDGAME_JITTER)
	cells.sort_custom(func(a: int, b: int) -> bool: return cost[a] < cost[b] or (cost[a] == cost[b] and a < b))
	for i in range(maxi(keep, 0), cells.size()):
		var cell := cells[i]
		var x := cell % n
		var z := cell / n
		var other := (color + 1) % COLORS.size()
		for neighbor in [cell - 1 if x > 0 else -1, cell + 1 if x < n - 1 else -1,
				cell - n if z > 0 else -1, cell + n if z < n - 1 else -1]:
			if neighbor >= 0 and layout[neighbor] != color:
				other = layout[neighbor]
				break
		result[cell] = other
	return result


## Zufällige Verteilung: Startpunkte mit unterschiedlichem Gewicht, jeder Block gehört zum
## nächsten (gewichteten) Startpunkt. Ergibt zusammenhängende Flächen unterschiedlicher Größe.
## Die Farben werden so auf die Flächen verteilt, dass Nachbarn nie dieselbe Farbe haben und
## jede Farbe gleich oft vorkommt.
static func _try_layout(n: int, rng: RandomNumberGenerator) -> PackedInt32Array:
	var colors := COLORS.size()
	var patch_count := colors * 3 + rng.randi_range(0, colors)
	# Startpunkte: jeweils der Kandidat, der am weitesten von den bisherigen weg liegt
	var seeds: Array[Vector2] = []
	for i in patch_count:
		var best := Vector2.ZERO
		var best_distance := -1.0
		for k in 8:
			var candidate := Vector2(rng.randf_range(0.0, n), rng.randf_range(0.0, n))
			var nearest := INF
			for s in seeds:
				nearest = minf(nearest, s.distance_to(candidate))
			if seeds.is_empty() or nearest > best_distance:
				best = candidate
				best_distance = nearest
		seeds.append(best)
	var weights: Array[float] = []
	for i in patch_count:
		weights.append(rng.randf_range(0.0, 2.2))
	var region := PackedInt32Array()
	region.resize(n * n)
	for z in n:
		for x in n:
			var best_region := 0
			var best_value := INF
			for i in patch_count:
				var value := Vector2(x + 0.5, z + 0.5).distance_to(seeds[i]) - weights[i]
				if value < best_value:
					best_value = value
					best_region = i
			region[z * n + x] = best_region
	_merge_small_regions(region, n, patch_count)
	# Nachbarschaft der Flächen
	var neighbors: Array = []
	for i in patch_count:
		neighbors.append({})
	for z in n:
		for x in n:
			var a := region[z * n + x]
			if x < n - 1 and region[z * n + x + 1] != a:
				neighbors[a][region[z * n + x + 1]] = true
				neighbors[region[z * n + x + 1]][a] = true
			if z < n - 1 and region[(z + 1) * n + x] != a:
				neighbors[a][region[(z + 1) * n + x]] = true
				neighbors[region[(z + 1) * n + x]][a] = true
	# Farben vergeben: größte Flächen zuerst, jeweils die am seltensten benutzte erlaubte Farbe
	var sizes := PackedInt32Array()
	sizes.resize(patch_count)
	for r in region:
		sizes[r] += 1
	var order: Array[int] = []
	for i in patch_count:
		if sizes[i] > 0:
			order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return sizes[a] > sizes[b])
	var patch_color: Array[int] = []
	patch_color.resize(patch_count)
	patch_color.fill(-1)
	var used := PackedInt32Array()
	used.resize(colors)
	var covered: Array = [] # je Farbe: welche Viertel schon eine Fläche haben
	for c in colors:
		covered.append({})
	var quadrant_of := _region_quadrants(region, n, patch_count)
	for i in order:
		var allowed: Array[int] = []
		for c in colors:
			var blocked := false
			for other: int in neighbors[i]:
				if patch_color[other] == c:
					blocked = true
			if not blocked:
				allowed.append(c)
		if allowed.is_empty():
			return PackedInt32Array() # kein Ergebnis: neuer Versuch
		# Am seltensten benutzte Farben, davon bevorzugt eine, die im Viertel der Fläche noch fehlt
		var fewest := 1 << 30
		for c in allowed:
			fewest = mini(fewest, used[c])
		var tied: Array[int] = allowed.filter(func(c: int) -> bool: return used[c] <= fewest + 1)
		var fresh: Array[int] = tied.filter(func(c: int) -> bool: return not covered[c].has(quadrant_of[i]))
		if not fresh.is_empty():
			tied = fresh
		var chosen: int = tied[rng.randi_range(0, tied.size() - 1)]
		patch_color[i] = chosen
		used[chosen] += 1
		covered[chosen][quadrant_of[i]] = true
	var layout := PackedInt32Array()
	layout.resize(n * n)
	for cell in n * n:
		layout[cell] = patch_color[region[cell]]
	return layout


## Kleine Flächen (unter 6 Blöcken) gehen an den Nachbarn mit der längsten gemeinsamen Kante.
static func _merge_small_regions(region: PackedInt32Array, n: int, patch_count: int) -> void:
	while true:
		var sizes := PackedInt32Array()
		sizes.resize(patch_count)
		for r in region:
			sizes[r] += 1
		var smallest := -1
		for i in patch_count:
			if sizes[i] > 0 and sizes[i] < MERGE_BELOW and (smallest < 0 or sizes[i] < sizes[smallest]):
				smallest = i
		if smallest < 0:
			return
		var border := {}
		for z in n:
			for x in n:
				if region[z * n + x] != smallest:
					continue
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = x + d.x
					var nz: int = z + d.y
					if nx >= 0 and nz >= 0 and nx < n and nz < n and region[nz * n + nx] != smallest:
						border[region[nz * n + nx]] = border.get(region[nz * n + nx], 0) + 1
		if border.is_empty():
			return
		var target: int = border.keys()[0]
		for other: int in border:
			if border[other] > border[target]:
				target = other
		for cell in n * n:
			if region[cell] == smallest:
				region[cell] = target


## Arena-Viertel (0-3) des Schwerpunkts jeder Fläche.
static func _region_quadrants(region: PackedInt32Array, n: int, patch_count: int) -> Array[int]:
	var sum_x := PackedFloat32Array()
	var sum_z := PackedFloat32Array()
	var count := PackedInt32Array()
	sum_x.resize(patch_count)
	sum_z.resize(patch_count)
	count.resize(patch_count)
	for cell in n * n:
		sum_x[region[cell]] += cell % n
		sum_z[region[cell]] += cell / n
		count[region[cell]] += 1
	var result: Array[int] = []
	for i in patch_count:
		var cx := sum_x[i] / maxi(count[i], 1)
		var cz := sum_z[i] / maxi(count[i], 1)
		result.append(int(cx >= n / 2.0 - 0.5) + 2 * int(cz >= n / 2.0 - 0.5))
	return result


# --- Siegregel ----------------------------------------------------------------------

## Ergebnis einer Runde, nachdem die Blöcke verschwunden sind.
## alive_before: wer vor dieser Runde noch dabei war; survivors: wer auf der Farbe stand.
## Rückgabe: { "over": Spiel zu Ende?, "winners": Sieger (nur wenn over) }
##   - bleibt genau einer übrig, gewinnt er,
##   - fallen alle runter, gewinnen alle, die vor dieser Runde noch dabei waren,
##   - war es die letzte Runde (final, nur noch ein Block), gewinnen alle, die noch stehen,
##   - sonst geht es weiter.
static func resolve_round(alive_before: Array, survivors: Array, final := false) -> Dictionary:
	if survivors.is_empty():
		return { "over": true, "winners": alive_before.duplicate() }
	if final:
		return { "over": true, "winners": survivors.duplicate() }
	if survivors.size() == 1 and alive_before.size() > 1:
		return { "over": true, "winners": survivors.duplicate() }
	if alive_before.size() == 1 and survivors.size() == 1:
		return { "over": false, "winners": [] } # Alleinspieler: weiter, bis er fällt
	return { "over": false, "winners": [] }


## Punktzahlen für die Rangliste: Sieger oben, alle anderen nach der Runde, in der sie
## rausgeflogen sind (später = besser, gleiche Runde = gleicher Platz).
## out_round: Spieler-ID -> Runde des Ausscheidens; Spieler ohne Eintrag zählen als noch dabei.
static func scores(players: Array, out_round: Dictionary, winners: Array) -> Dictionary:
	var result := {}
	for id in players:
		if winners.has(id):
			result[id] = WIN_SCORE
		else:
			result[id] = float(out_round.get(id, 0))
	return result


# --- Team-Variante (nur im Team-Modus) ------------------------------------------------

## Wie resolve_round, nur zählen Teams: Weiter geht es, solange aus mindestens zwei Teams noch jemand steht.
## Gewinner sind immer Spieler (die noch stehen bzw. vor dieser Runde noch standen), es zählt ihr ganzes Team.
static func resolve_team_round(teams: Array, alive_before: Array, survivors: Array, final := false) -> Dictionary:
	if survivors.is_empty():
		return { "over": true, "winners": alive_before.duplicate() }
	if final or standing_teams(teams, survivors).size() <= 1:
		return { "over": true, "winners": survivors.duplicate() }
	return { "over": false, "winners": [] }


## Teams (Index), aus denen noch jemand dabei ist.
static func standing_teams(teams: Array, alive: Array) -> Array[int]:
	var result: Array[int] = []
	for i in teams.size():
		if teams[i].any(func(id: int) -> bool: return alive.has(id)):
			result.append(i)
	return result


## Wertung je Team: Gewinner oben, sonst zählt, in welcher Runde das letzte Mitglied rausgeflogen ist. Wie viele ein Team
## hatte und wer früher fiel, spielt keine Rolle.
static func team_scores(teams: Array, out_round: Dictionary, winners: Array) -> Array:
	return teams.map(func(team: Array) -> float:
		return scores(team, out_round, winners).values().max())
