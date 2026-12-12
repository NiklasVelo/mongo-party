extends SceneTree
## Tests der Regeln von Woolblock ohne Fenster und ohne Autoloads:
##   godot --headless --path . --script tools/woolblock_test.gd
## Endet mit 0 (alles gut) oder 1.

const Rules := preload("res://minigames/woolblock/woolblock_rules.gd")

var _failed := 0
var _checks := 0


func _initialize() -> void:
	_test_layout_rules()
	_test_layout_many_seeds()
	_test_layout_is_deterministic()
	_test_layout_has_varied_sizes()
	_test_fallback()
	_test_problems_detects_bad_layouts()
	_test_countdown()
	_test_grid_size()
	_test_pick_color()
	_test_win_rule()
	_test_scores()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _test_layout_rules() -> void:
	for n in range(Rules.MIN_GRID, Rules.MAX_GRID + 1, 2):
		var layout := Rules.make_layout(n, 12345 + n)
		_check(layout.size() == n * n, "Größe bei n=%d" % n)
		var patches := Rules.patches_by_color(layout, n)
		for c in Rules.COLORS.size():
			_check(patches[c].size() >= Rules.MIN_PATCHES,
					"n=%d: %s kommt nur in %d Fläche(n) vor" % [n, Rules.COLORS[c]["name"], patches[c].size()])
			for patch: Array in patches[c]:
				_check(patch.size() >= Rules.MIN_PATCH_CELLS,
						"n=%d: %s hat einen Einzelblock/zu kleine Fläche (%d)" % [n, Rules.COLORS[c]["name"], patch.size()])
		_check(Rules.problems(layout, n).is_empty(), "n=%d: %s" % [n, Rules.problems(layout, n)])


## Viele Saaten: jede Farbe mehrfach, keine Einzelblöcke, über die Arena verteilt.
## Der Zufall soll es selbst schaffen, ohne auf die Notlösung zurückzufallen.
func _test_layout_many_seeds() -> void:
	var fallbacks := 0
	for n in range(Rules.MIN_GRID, Rules.MAX_GRID + 1, 2):
		var fallback := Rules.fallback_layout(n)
		for seed_value in 200:
			var layout := Rules.make_layout(n, seed_value)
			var errors := Rules.problems(layout, n)
			_check(errors.is_empty(), "n=%d Saat %d: %s" % [n, seed_value, errors])
			if layout == fallback:
				fallbacks += 1
			for c in Rules.COLORS.size():
				_check(Rules.cells_per_color(layout)[c] > 0, "Farbe %d fehlt (n=%d, Saat %d)" % [c, n, seed_value])
	_check(fallbacks <= 4, "Die Notlösung kam %d mal von 1400 Verteilungen vor" % fallbacks)


func _test_layout_is_deterministic() -> void:
	_check(Rules.make_layout(14, 99) == Rules.make_layout(14, 99), "gleiche Saat, gleiche Verteilung")
	_check(Rules.make_layout(14, 99) != Rules.make_layout(14, 100), "andere Saat, andere Verteilung")


func _test_layout_has_varied_sizes() -> void:
	var sizes := {}
	for seed_value in 20:
		for list: Array in Rules.patches_by_color(Rules.make_layout(16, seed_value), 16):
			for patch: Array in list:
				sizes[patch.size()] = true
	_check(sizes.size() >= 8, "Flächen sollen unterschiedlich groß sein, nur %d Größen" % sizes.size())


func _test_fallback() -> void:
	for n in range(Rules.MIN_GRID, Rules.MAX_GRID + 1, 2):
		_check(Rules.problems(Rules.fallback_layout(n), n).is_empty(),
				"Notlösung n=%d: %s" % [n, Rules.problems(Rules.fallback_layout(n), n)])


func _test_problems_detects_bad_layouts() -> void:
	var n := 10
	# Eine einzige Farbe überall: die anderen fehlen
	var one := PackedInt32Array()
	one.resize(n * n)
	_check(not Rules.problems(one, n).is_empty(), "eine Farbe überall muss auffallen")
	# Gute Verteilung, aber ein Block als Einzelblock mitten in einer anderen Farbe
	var layout := Rules.fallback_layout(n)
	layout[0] = (layout[0] + 1) % Rules.COLORS.size()
	_check(not Rules.problems(layout, n).is_empty(), "ein Einzelblock muss auffallen")
	# Eine Farbe nur in einem einzigen Bereich
	var halves := PackedInt32Array()
	halves.resize(n * n)
	for cell in n * n:
		halves[cell] = (cell % n) * Rules.COLORS.size() / n
	_check(not Rules.problems(halves, n).is_empty(), "Streifen (jede Farbe nur einmal) müssen auffallen")
	_check(not Rules.problems(PackedInt32Array([0, 1]), n).is_empty(), "falsche Größe muss auffallen")


func _test_countdown() -> void:
	_check(Rules.countdown_for(1) == Rules.COUNTDOWN_START, "Runde 1 hat den längsten Countdown")
	var last := Rules.countdown_for(1)
	for r in range(2, 40):
		var now := Rules.countdown_for(r)
		_check(now <= last, "Countdown wird nicht länger (Runde %d)" % r)
		_check(now >= Rules.COUNTDOWN_MIN, "Untergrenze (Runde %d)" % r)
		last = now
	_check(Rules.countdown_for(2) < Rules.countdown_for(1), "Runde 2 ist kürzer als Runde 1")
	_check(Rules.countdown_for(100) == Rules.COUNTDOWN_MIN, "am Ende gilt die Untergrenze")


func _test_grid_size() -> void:
	for count in range(1, 13):
		var n := Rules.grid_size_for(count)
		_check(n >= Rules.MIN_GRID and n <= Rules.MAX_GRID and n % 2 == 0, "Arena für %d Spieler: %d" % [count, n])
		# Platz für alle: mindestens ein Block (9 m²) je Spieler auf der kleinsten Farbe
		_check(n * n / Rules.COLORS.size() / 2 >= count, "Arena für %d Spieler zu klein" % count)
	_check(Rules.grid_size_for(12) >= Rules.grid_size_for(2), "mehr Spieler, nicht kleinere Arena")


func _test_pick_color() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var layout := Rules.make_layout(14, 3)
	var previous := -1
	var seen := {}
	for i in 200:
		var c := Rules.pick_color(layout, previous, 12, rng)
		_check(c != previous, "nie dieselbe Farbe zweimal hintereinander")
		_check(Rules.cells_per_color(layout)[c] >= 12, "genug Platz für alle")
		seen[c] = true
		previous = c
	_check(seen.size() == Rules.COLORS.size(), "alle Farben kommen dran")


func _test_win_rule() -> void:
	# Mehrere stehen auf der Farbe: weiter
	var r := Rules.resolve_round([1, 2, 3, 4], [1, 2])
	_check(not r["over"], "zwei übrig: weiter")
	# Genau einer bleibt: er gewinnt
	r = Rules.resolve_round([1, 2, 3, 4], [3])
	_check(r["over"] and r["winners"] == [3], "der Letzte gewinnt")
	r = Rules.resolve_round([1, 2], [2])
	_check(r["over"] and r["winners"] == [2], "der Letzte von zwei gewinnt")
	# Alle fallen: alle gewinnen, die vor dieser Runde noch dabei waren
	r = Rules.resolve_round([1, 2, 3], [])
	_check(r["over"] and r["winners"] == [1, 2, 3], "alle gefallen: alle aus der letzten Runde gewinnen")
	r = Rules.resolve_round([4, 7], [])
	_check(r["over"] and r["winners"] == [4, 7], "beide gefallen: beide gewinnen")
	# Wer vorher schon raus war, gewinnt nicht (er steht gar nicht in alive_before)
	_check(not r["winners"].has(1), "früher Ausgeschiedene gewinnen nicht")
	# Alleinspieler: weiter, solange er steht; fällt er, ist er der Sieger seiner Runde
	r = Rules.resolve_round([9], [9])
	_check(not r["over"], "Alleinspieler steht noch: weiter")
	r = Rules.resolve_round([9], [])
	_check(r["over"] and r["winners"] == [9], "Alleinspieler gefallen: Ende")
	# Die Eingabe bleibt unverändert
	var before := [1, 2, 3]
	Rules.resolve_round(before, [])
	_check(before == [1, 2, 3], "alive_before wird nicht verändert")


func _test_scores() -> void:
	# Ablauf: 1 und 2 fliegen in Runde 2 raus, 3 und 4 in Runde 3 zusammen, 5 steht (gewinnt)
	var out := { 1: 2, 2: 2, 3: 3, 4: 3 }
	var s := Rules.scores([1, 2, 3, 4, 5], out, [5])
	_check(s[5] > s[3] and s[3] == s[4] and s[3] > s[1] and s[1] == s[2], "Rangfolge nach Ausscheiden")
	# Alle in Runde 4 gefallen: alle, die vorher noch dabei waren, gewinnen gemeinsam
	out = { 1: 1, 2: 4, 3: 4 }
	s = Rules.scores([1, 2, 3], out, [2, 3])
	_check(s[2] == s[3] and s[2] > s[1], "Gleichstand der Sieger, frühere dahinter")
