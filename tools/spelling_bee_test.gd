extends SceneTree
## Tests der Regeln und Wörter von Spelling Bee ohne Fenster und ohne Autoloads:
##   godot --headless --path . --script tools/spelling_bee_test.gd
## Endet mit 0 (alles gut) oder 1.

const Rules := preload("res://minigames/spelling_bee/rules.gd")
const WordList := preload("res://minigames/spelling_bee/word_list.gd")
const WordAudio := preload("res://minigames/spelling_bee/word_audio.gd")

var _failed := 0
var _checks := 0


func _initialize() -> void:
	_test_words()
	_test_audio()
	_test_input()
	_test_symbols()
	_test_schedule()
	_test_rounds()
	_test_all_out()
	_test_leaving()
	_test_alone()
	_test_together()
	_test_together_game()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _test_words() -> void:
	var total := 0
	var seen := {}
	for level in range(1, Rules.LEVELS + 1):
		var words := WordList.words(level)
		total += words.size()
		_check(words.size() >= 200, "Stufe %d hat nur %d Wörter" % [level, words.size()])
		for word in words:
			_check(Rules.clean(word) == word and word.length() >= 3, "nicht tippbar: " + word)
			_check(not seen.has(Rules.fold(word)), "doppelt: " + word)
			seen[Rules.fold(word)] = true
		# Erst alle Wörter einmal, dann wieder von vorn
		var picked := {}
		for i in words.size():
			picked[WordList.pick(level)] = true
		_check(picked.size() == words.size(), "Stufe %d wiederholt sich zu früh" % level)
		_check(words.has(WordList.pick(level)), "Stufe %d: nach dem letzten Wort geht es nicht weiter" % level)
	_check(total >= 2000, "nur %d Wörter" % total)
	var parsed := WordList.parse("# x\n[2]\nHaus\r\n\nzwei Wörter\nBaum1\n[3]\nMaß\n")
	_check(parsed == { 2: ["Haus"], 3: ["Maß"] }, "falsch gelesen: %s" % parsed)
	_check(WordList.pick(99) != "", "unbekannte Stufe")
	# Ohne kurze Wörter: jede Stufe behält genug Wörter, und es kommt nie ein kurzes dran
	for level in range(1, Rules.LEVELS + 1):
		var long_words := WordList.words(level).filter(func(w: String) -> bool: return w.length() >= WordList.MIN_SPOKEN_LENGTH)
		_check(long_words.size() >= 200, "Stufe %d hat ohne kurze Wörter nur %d" % [level, long_words.size()])
		for i in long_words.size() + 5:
			var word := WordList.pick(level, WordList.MIN_SPOKEN_LENGTH)
			_check(word.length() >= WordList.MIN_SPOKEN_LENGTH, "kurzes Wort gezogen: " + word)
	# Wäre eine Stufe sonst leer, zählen wieder alle Wörter
	_check(WordList.pick(1, 999) != "", "leere Stufe ohne Rückfall")
	_check(WordList.pick(1, 0) != "", "ohne Grenze geht nichts")
	_check(WordAudio.available(), "Sprachausgabe nicht verfügbar")


func _test_audio() -> void:
	# Jedes Wort der Liste muss einen Clip haben (sonst würde es doch angezeigt)
	var missing := 0
	var longest := 0.0
	for level in range(1, Rules.LEVELS + 1):
		for word in WordList.words(level):
			if not WordAudio.has(word):
				missing += 1
				if missing <= 5:
					printerr("keine Sprachausgabe: ", word)
	_check(missing == 0, "%d Wörter ohne Sprachausgabe" % missing)
	for word in ["Aal", "Schmetterling", "Straße", "Ärmel"]:
		var stream := WordAudio.stream_for(word)
		_check(stream != null, "kein Clip für " + word)
		if stream != null:
			longest = maxf(longest, stream.get_length())
			_check(stream.get_length() > 0.2 and stream.get_length() < 4.0, "Länge von %s: %f" % [word, stream.get_length()])
	_check(is_equal_approx(WordAudio.speak_time("Aal"), WordAudio.length("Aal") + WordAudio.PAUSE), "Sprechzeit")
	_check(not WordAudio.has("Gibtsnicht") and WordAudio.stream_for("Gibtsnicht") == null, "Clip für unbekanntes Wort")
	_check(WordAudio.length("Gibtsnicht") == WordAudio.FALLBACK_LENGTH, "Ersatzlänge")
	_check(WordAudio.parse(PackedByteArray()).is_empty() and WordAudio.parse("SBW1xxxx".to_utf8_buffer()).is_empty(), "kaputte Datei")


func _test_input() -> void:
	# Groß- und Kleinschreibung zählt
	for pair: Array in [["Hund", "Hund"], ["Ärger", "Ärger"], ["Öl", "Öl"], ["Übung", "Übung"], ["Straße", "Straße"],
			["Straẞe", "Straße"], ["süß", "süß"], ["ängstlich", "ängstlich"]]:
		_check(Rules.is_correct(pair[0], pair[1]), "%s gilt nicht als %s" % pair)
	for pair: Array in [["hund", "Hund"], ["HUND", "Hund"], ["hUND", "Hund"], ["HunD", "Hund"], ["ärger", "Ärger"],
			["ÄRGER", "Ärger"], ["STRAẞE", "Straße"], ["Süß", "süß"], ["Ängstlich", "ängstlich"],
			["Aerger", "Ärger"], ["Arger", "Ärger"], ["Strasse", "Straße"], ["", "Haus"], ["Hau", "Haus"], ["Hauss", "Haus"]]:
		_check(not Rules.is_correct(pair[0], pair[1]), "%s gilt als %s" % pair)
	_check(Rules.is_case_error("hund", "Hund") and Rules.is_case_error("ärger", "Ärger"), "Schreibfehler nicht erkannt")
	_check(not Rules.is_case_error("Hund", "Hund") and not Rules.is_case_error("hunt", "Hund"), "Schreibfehler, wo keiner ist")
	_check(Rules.is_letter("Ä") and Rules.is_letter("Ö") and Rules.is_letter("Ü") and Rules.is_letter("ẞ"), "große Umlaute")
	_check(Rules.clean("Ärger") == "Ärger", "Großbuchstaben gehen beim Säubern verloren")
	_check(Rules.clean("Ha us§b€1\nß") == "Hausbß", "nicht gesäubert: " + Rules.clean("Ha us§b€1\nß"))
	_check(Rules.clean("x".repeat(5000)).length() == Rules.MAX_LETTERS, "zu lang")
	_check(not Rules.is_letter("") and not Rules.is_letter("ab") and not Rules.is_letter("é"), "kein Buchstabe")


## Mutation „Zeichensalat“: genau die vorgegebenen Zeichen, die erste Folge hat zwei, danach wächst sie wie eh und je.
func _test_symbols() -> void:
	var wanted := "! @ # $ % & * ( ) + [ ] { } | \\ _ - = < > , . ? /".split(" ")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3757
	var seen := {}
	for i in 500:
		for c in Rules.symbol_salad(6, rng):
			seen[c] = true
	_check(seen.size() == wanted.size() and seen.has_all(wanted), "Zeichenvorrat: %s" % "".join(seen.keys()))
	_check(Rules.SYMBOLS.length() == wanted.size(), "Zeichen doppelt: " + Rules.SYMBOLS)
	for c in wanted:
		_check(Rules.is_letter(c) and Rules.clean(c) == c and Rules.is_correct(c, c), "nicht eingebbar: " + c)
		_check(wanted.count(c) == 1 and Array(wanted).all(func(other: String) -> bool: return other == c or not Rules.is_correct(other, c)), "gilt als anderes Zeichen: " + c)
	for c in "§€\"':;~^`´° 1":
		_check(not Rules.is_letter(c), "nicht erlaubt: " + c)
	# Spielerzahl -> Längen der Runden. Der Abstand von Stufe zu Stufe ist 1, 2, 2, 2, 2
	for row: Array in [[1, [2, 3, 5, 7, 9, 11, 11, 11]], [4, [2, 3, 5, 7, 9, 11, 11, 11]], [5, [2, 5, 7, 9, 11, 11, 11]],
			[6, [2, 5, 7, 9, 11, 11, 11]], [7, [2, 6, 10, 10, 10]], [12, [2, 6, 10, 10, 10]]]:
		var levels := Rules.make_schedule(row[0])
		var lengths := levels.map(func(level: int) -> int: return Rules.symbol_salad(level, rng, levels[0]).length())
		_check(lengths == row[1], "%d Spieler: Längen %s" % [row[0], lengths])
		_check(Rules.symbol_length(1, levels[0]) == 2, "%d Spieler: Probewort" % row[0])


func _test_schedule() -> void:
	for count in range(1, 9):
		var levels := Rules.make_schedule(count)
		_check(levels.count(Rules.LEVELS) == Rules.FINAL_ROUNDS, "%d Spieler: schwierigste Stufe nicht 3-mal" % count)
		var warmup := levels.slice(0, -Rules.FINAL_ROUNDS)
		for i in warmup.size():
			_check(warmup[i] < levels[i + 1], "%d Spieler: wird nicht schwieriger" % count)


## Spielt eine Runde: Wer in wrong steht, liegt falsch; wer in late steht, antwortet gar nicht.
func _round(rules: Rules, wrong: Array, late: Array = []) -> void:
	rules.next_round()
	for group: Array in rules.turn_groups():
		var active: Array[int] = []
		active.assign(group)
		var answers := {}
		for id in active:
			if not late.has(id):
				answers[id] = { "ok": not wrong.has(id), "entered": true, "ms": 1000 * (1 + active.find(id)) }
		for id in rules.losers(active, answers):
			rules.eliminate(id)


func _test_rounds() -> void:
	# Alle überleben alles: alle gewinnen
	var order: Array[int] = [5, 3, 9]
	var rules := Rules.new(order)
	var rounds := 0
	while not rules.is_over():
		_round(rules, [])
		rounds += 1
	_check(rounds == rules.schedule.size() and rules.final_round() == 3, "Ende nach der dritten schwierigsten Runde")
	_check(rules.winners() == order, "alle Überlebenden gewinnen")
	# Einer fällt falsch, einer zu langsam aus
	rules = Rules.new(order)
	_round(rules, [3])
	_check(rules.alive == [5, 9] and not rules.is_over(), "3 ist raus")
	_round(rules, [], [5])
	_check(rules.is_over() and rules.winners() == [9], "9 gewinnt")
	var scores := rules.scores()
	_check(scores[9] > scores[5] and scores[5] > scores[3], "Rangfolge")


func _test_all_out() -> void:
	# In derselben Runde fliegen alle Verbliebenen raus: die teilen sich den Sieg
	var rules := Rules.new([1, 2, 3] as Array[int])
	_round(rules, [2])
	_round(rules, [1, 3])
	_check(rules.is_over() and rules.alive.is_empty(), "alle raus")
	_check(rules.winners() == [1, 3] and rules.scores()[1] == rules.scores()[3], "Sieg geteilt")
	_check(rules.scores()[2] < rules.scores()[1], "2 war früher raus")


func _test_leaving() -> void:
	var rules := Rules.new([1, 2, 3] as Array[int])
	rules.next_round()
	rules.remove(1)
	_check(not rules.is_decided_early(), "zwei übrig")
	rules.remove(2)
	_check(rules.is_decided_early() and rules.winners() == [3], "Gegner weg")
	# 1 fliegt raus, 2 geht, 3 war noch nicht dran: 3 muss noch tippen
	rules = Rules.new([1, 2, 3] as Array[int])
	rules.next_round()
	rules.eliminate(1)
	rules.remove(2)
	_check(not rules.is_decided_early(), "3 muss noch")
	rules.eliminate(3)
	_check(rules.is_over() and rules.winners() == [1, 3], "1 und 3 gleichauf")
	rules.eliminate(3)
	rules.remove(3)
	rules.remove(1)
	_check(rules.winners().is_empty() and rules.is_decided_early(), "niemand mehr da")


func _test_alone() -> void:
	var rules := Rules.new([7] as Array[int])
	_round(rules, [])
	_check(not rules.is_over() and not rules.is_decided_early(), "allein geht es weiter")
	_round(rules, [7])
	_check(rules.is_over() and rules.winners() == [7], "allein vorbei")


# --- Mutation „Alle gleichzeitig“ ----------------------------------------------------

## Wer fliegt raus? answers: id -> [richtig, mit Enter, Zeit in ms]
func _losers(ids: Array[int], answers: Dictionary) -> Array[int]:
	var full := {}
	for id: int in answers:
		full[id] = { "ok": answers[id][0], "entered": answers[id][1], "ms": answers[id][2] }
	return Rules.new(ids, true).losers(ids, full)


func _test_together() -> void:
	var ids: Array[int] = [1, 2, 3]
	_check(_losers(ids, { 1: [true, true, 500], 2: [true, true, 900], 3: [true, true, 700] }) == [2], "der Letzte fliegt")
	_check(_losers(ids, { 2: [true, true, 900], 1: [false, true, 100], 3: [true, true, 700] }) == [1],
			"nur der Falsche fliegt, nicht auch der Letzte")
	_check(_losers(ids, { 1: [true, true, 500], 2: [true, true, 900] }) == [3], "ohne Antwort raus, der Letzte bleibt")
	_check(_losers(ids, { 1: [false, true, 1], 2: [false, true, 2] }) == [1, 2, 3], "alle falsch: alle raus")
	# Gleichstand
	_check(_losers(ids, { 1: [true, true, 100], 2: [true, true, 900], 3: [true, true, 900] }).is_empty(), "Gleichstand: niemand")
	_check(_losers(ids, { 1: [true, true, 100], 2: [true, true, 900], 3: [true, true, 900 + Rules.TIE_MS] }).is_empty(),
			"fast gleichzeitig: niemand")
	_check(_losers(ids, { 1: [true, true, 100], 2: [true, true, 900], 3: [true, true, 901 + Rules.TIE_MS] }) == [3],
			"knapp Letzter fliegt")
	_check(_losers(ids, { 1: [true, true, 900], 2: [true, true, 900], 3: [true, true, 2000] }) == [3],
			"Gleichstand weiter vorn ist egal")
	# Enter vergessen: nach allen mit Enter, auch wenn das Wort früher dastand
	_check(_losers(ids, { 1: [true, true, 5000], 2: [true, false, 100], 3: [true, true, 700] }) == [2], "ohne Enter ist Letzter")
	_check(_losers(ids, { 1: [true, true, 100], 2: [true, false, 800], 3: [true, false, 3000] }) == [3],
			"mehrere ohne Enter: wer das Wort zuletzt fertig hatte")
	_check(_losers(ids, { 1: [true, true, 100], 2: [true, false, 3000], 3: [true, false, 3000 + Rules.TIE_TYPED_MS] }).is_empty(),
			"mehrere ohne Enter gleichzeitig: niemand")
	# Allein fliegt man nicht, nur weil man Letzter ist
	_check(_losers([1] as Array[int], { 1: [true, true, 900] }).is_empty(), "allein Letzter")
	_check(_losers([1] as Array[int], { 1: [false, true, 900] }) == [1], "allein falsch")
	# Wer mitten im Zug geht, steht nicht mehr in active, auch wenn seine Antwort noch da ist
	_check(_losers([1, 2] as Array[int], { 3: [true, true, 9000], 1: [true, true, 100], 2: [true, true, 500] }) == [2],
			"Gegangener zählt noch als Letzter")
	# Ohne Mutation fliegt niemand, weil er Letzter ist
	var full := { 1: { "ok": true, "entered": true, "ms": 1 }, 2: { "ok": true, "entered": false, "ms": 9 } }
	_check(Rules.new([1, 2] as Array[int]).losers([1, 2] as Array[int], full).is_empty(), "Grundmodus kennt keinen Letzten")


func _test_together_game() -> void:
	for count in range(1, 9):
		var order: Array[int] = []
		for id in range(1, count + 1):
			order.append(id)
		var rules := Rules.new(order, true)
		_check(rules.schedule == [1, 2, 3, 4, 5, 6, 6, 6], "%d Spieler: nicht alle Stufen" % count)
		_check(rules.turn_groups() == [order], "nicht alle zusammen")
		# Alle immer richtig: jede Runde fliegt genau einer
		while not rules.is_over():
			_round(rules, [])
			_check(count == 1 or rules.alive.size() == count - rules.round_no, "%d Spieler: nicht genau einer raus" % count)
		_check(rules.winners() == [1], "%d Spieler: Sieger %s" % [count, rules.winners()])
		_check(rules.round_no == (8 if count == 1 else count - 1), "%d Spieler: %d Runden" % [count, rules.round_no])
	# Immer Gleichstand: nach der dritten schwierigsten Runde gewinnen alle
	var ids: Array[int] = [1, 2]
	var tied := Rules.new(ids, true)
	while not tied.is_over():
		tied.next_round()
		_check(tied.losers(ids, { 1: { "ok": true, "entered": true, "ms": 5 }, 2: { "ok": true, "entered": true, "ms": 5 } }).is_empty(),
				"Gleichstand")
	_check(tied.final_round() == 3 and tied.winners() == ids, "alle Überlebenden gewinnen")
	# Alle zugleich falsch: geteilter Sieg
	var all_out := Rules.new([1, 2, 3] as Array[int], true)
	_round(all_out, [])
	_round(all_out, [1, 2])
	_check(all_out.is_over() and all_out.winners() == [1, 2] and all_out.scores()[3] < all_out.scores()[1], "alle raus: Sieg geteilt")
