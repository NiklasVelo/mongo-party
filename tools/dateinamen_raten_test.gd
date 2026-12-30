extends Node
## Test von Dateinamen-Raten ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/dateinamen_raten_test.tscn
## Prüft die Dateien beider Sprachen, die Regeln (Säubern, gleiche Texte, Karten, Punkte), eine ganze Partie im Host-Modus mit ungültigen
## Eingaben, dass vor der Auflösung nichts Verräterisches an die Spieler geht, Ersatz-Bluffs, doppelte und wahre Bluffs, Entwürfe, zu zweit,
## Abgänge, Zuschauer, den Testbot, den Controller und mit 12 Spielern und langen Texten, ob alles passt und sich nichts überlappt.
## Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/dateinamen_raten/dateinamen_raten.tscn")
const Rules := preload("res://minigames/dateinamen_raten/rules.gd")
const Art := preload("res://minigames/dateinamen_raten/desktop_art.gd")
const Desk := preload("res://minigames/dateinamen_raten/desk.gd")
const Info: MinigameInfo = preload("res://minigames/dateinamen_raten/info.tres")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const CmdLine := preload("res://core/cmdline.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const ME := 1
const LANGUAGES := ["de", "en"]
## Kommt in keinem Text vor: echte Pfade, Marken, Adressen und Themen, die hier nichts zu suchen haben.
const BANNED := ["lucky", " hund ", " hunde ", " dog ", " dogs ", "panier", "breaded", "niklas", "c:\\", "/home", "/users", "http", "www.", "windows", "@"]

var _game: Node3D
var _ranking: Array = []
var _finishes := 0
var _failed := 0
var _checks := 0


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	PartyTheme.install() # Schrift und Zeilenhöhe wie im Spiel
	Languages.apply("de")
	GameManager.server_language = "de"
	_test_files()
	_test_source()
	_test_rules()
	_test_options()
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.set_process(false)
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_end_msec = Time.get_ticks_msec() + 100000000
	await _test_full_game()
	await _test_secret()
	await _test_special_bluffs()
	await _test_draft()
	await _test_two_players()
	await _test_leave()
	await _test_spectator()
	await _test_language()
	await _test_bot_game()
	await _test_controller()
	for language: String in LANGUAGES:
		await _test_layout(language)
	await _test_screen_shapes()
	_game.free()
	GameManager.server_language = "de"
	Languages.apply("de")
	GameManager.phase = GameManager.Phase.LOBBY
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


# --- Texte und Regeln --------------------------------------------------------------------------

func _test_files() -> void:
	_check(MinigameRegistry.get_info("dateinamen_raten") == Info, "Registry findet das Minispiel nicht")
	_check(Info.min_players == 2 and Info.max_players == 12 and Info.supports_solo and not Info.supports_teams, "Spielerzahl oder Teams falsch")
	_check(Info.description.length() < 160, "Beschreibung zu lang")
	_check(Info.has_content_in("en"), "auf Englisch gesperrt")
	_check(Info.get_preview() != null, "kein Menübild assets/modi/dateinamen_raten.webp")
	_check(Rules.files("xx") == Rules.files("de"), "Sprache ohne Inhalt nimmt nicht die deutschen Dateien")
	var german := Rules.files("de").map(func(file: Dictionary) -> String: return file["truth"])
	for file: Dictionary in Rules.files("en"):
		_check(not german.has(file["truth"]), "deutscher Text in der englischen Liste: " + file["truth"])
	for language: String in LANGUAGES:
		_check(Rules.spares(language).size() >= 12, language + ": zu wenig Ersatz für zwölf Spieler")
		var names := {}
		var truths := {}
		var length := [0.0, 0.0] # Wahrheit, Bluffs
		_check(Rules.files(language).size() >= 40, "%s: nur %d Dateien" % [language, Rules.files(language).size()])
		for file: Dictionary in Rules.files(language):
			var file_name: String = file["name"]
			_check(file_name.length() <= Rules.NAME_MAX and not file_name.contains(" ") and file_name.get_extension() != "", "Dateiname: " + file_name)
			_check(not names.has(file_name) and not truths.has(file["truth"]), "doppelt: " + file_name)
			names[file_name] = true
			truths[file["truth"]] = true
			_check(Art.MOTIFS.has(file["art"]), "%s: Motiv „%s“ gibt es nicht" % [file_name, file["art"]])
			_check(file["bluffs"].size() >= 5, file_name + ": zu wenig Bluffs")
			var texts: Array = [file["truth"]] + file["bluffs"]
			for i in texts.size():
				_check(Rules.clean(texts[i]) == texts[i], "%s: Form oder Länge (%d): %s" % [file_name, texts[i].length(), texts[i]])
				for word: String in BANNED:
					_check(not (" %s %s " % [texts[i], file_name.replace("_", " ")]).to_lower().contains(word), "%s: „%s“ in %s" % [file_name, word, texts[i]])
				for k in i:
					_check(not Rules.same(texts[i], texts[k]), "%s: zu ähnlich: %s / %s" % [file_name, texts[i], texts[k]])
			length[0] += float(texts[0].length()) / Rules.files(language).size()
			length[1] += float("".join(file["bluffs"]).length()) / file["bluffs"].size() / Rules.files(language).size()
		_check(absf(length[0] - length[1]) < 8.0, "%s: Die Wahrheit verrät sich an der Länge: %.1f zu %.1f Zeichen" % [language, length[0], length[1]])


## Das Spiel darf nie echte Dateien, Ordner oder Rechnernamen ansehen.
func _test_source() -> void:
	const FOLDER := "res://minigames/dateinamen_raten/"
	for file in DirAccess.get_files_at(FOLDER):
		if file.ends_with(".gd"):
			var code := FileAccess.get_file_as_string(FOLDER + file)
			for word: String in ["DirAccess", "FileAccess", "OS.", "FileDialog", "user://", "HTTP", "globalize_path"]:
				_check(not code.contains(word), "%s benutzt %s" % [file, word])


func _test_rules() -> void:
	_check(Rules.clean("  ein\nnasser \t Socken.  ") == "Ein nasser Socken", "Säubern: " + Rules.clean("  ein\nnasser \t Socken.  "))
	_check(Rules.clean("x".repeat(500)).length() == Rules.TEXT_MAX, "zu lang bleibt zu lang")
	_check(Rules.clean(" \n \u200b\u202e") == "", "Unsichtbares gilt als Text")
	_check(Rules.clean("a\u202eb\ufeffc") == "Abc", "unsichtbare Zeichen bleiben stehen")
	_check(Rules.clean("Moment …") == "Moment …" and Rules.clean("Hm..") == "Hm..", "Auslassung verloren")
	_check(Rules.same("Der eigene Daumen!", "eigener daumen") and Rules.same("Ein Löffel mit Rückspiegel", "loeffel mit rueckspiegel"), "Gleiches nicht erkannt")
	_check(Rules.same("Ein Löffel mit Rückspiegl", "Ein Löffel mit Rückspiegel"), "Tippfehler gilt als etwas anderes")
	_check(not Rules.same("Ein Löffel", "Eine Gabel") and not Rules.same("!!!", "???") and Rules.same("???", "???"), "Verschiedenes gilt als gleich")
	_check(Rules.round_factor(0) == 1 and Rules.round_factor(Rules.ROUNDS - 1) == 2, "letzte Runde zählt nicht doppelt")
	var options := [
		{ "text": "W", "truth": true, "authors": [], "auto": false }, { "text": "A", "truth": false, "authors": [1, 2], "auto": false },
		{ "text": "B", "truth": false, "authors": [3], "auto": true }]
	_check(Rules.score(options, { 1: 0, 3: 1, 4: 1, 5: 2 }, 0) == { 1: 400, 2: 200 }, "Punkte: %s" % [Rules.score(options, { 1: 0, 3: 1, 4: 1, 5: 2 }, 0)])
	_check(Rules.score(options, { 4: 0 }, Rules.ROUNDS - 1) == { 4: 400 }, "Punkte der letzten Runde")
	_check(Rules.own_option(options, 2) == 1 and Rules.own_option(options, 9) == -1, "eigene Karte")
	for kind in ["bild.PNG", "ton.mp3", "tabelle.csv", "ohne_endung"]:
		_check(Art.COLORS.has(Art.kind_of(kind)), "keine Farbe für " + kind)


func _truths(options: Array) -> int:
	return options.filter(func(option: Dictionary) -> bool: return option["truth"]).size()


func _test_options() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for language: String in LANGUAGES:
		for file: Dictionary in Rules.files(language):
			for count in [2, 5, 12]:
				var ids := range(1, count + 1)
				var found: Array = []
				var options := Rules.build_options(file, {}, ids, Rules.spares(language), rng, found)
				_check(options.size() == maxi(count + 1, Rules.MIN_OPTIONS) and _truths(options) == 1 and found.is_empty(),
						"%s, %d ohne Text: %d Karten" % [file["name"], count, options.size()])
				for id: int in ids:
					var own := Rules.own_option(options, id)
					_check(own >= 0 and options[own]["auto"] and not options[own]["truth"], "%s: %d ohne Ersatz" % [file["name"], id])
				for i in options.size():
					for k in i:
						_check(not Rules.same(options[i]["text"], options[k]["text"]), "%s: doppelte Karte %s" % [file["name"], options[i]["text"]])
	# Die Wahrheit liegt nicht immer am selben Platz
	var places := {}
	for i in 200:
		var options := Rules.build_options(Rules.files("de")[0], {}, [1, 2], Rules.spares("de"), rng, [])
		for k in options.size():
			if options[k]["truth"]:
				places[k] = places.get(k, 0) + 1
	_check(places.size() == Rules.MIN_OPTIONS and places.values().min() > 15, "Wahrheit schlecht gemischt: %s" % [places])


# --- Spiel im Host-Modus --------------------------------------------------------------------------

func _start_game(count: int, spectating := false) -> void:
	if _game:
		_game.free()
	NetworkManager.players.clear()
	var ids: Array[int] = []
	for i in count + int(spectating):
		var id := i + 1
		NetworkManager.players[id] = { "name": "Spielername Nr %02d" % id, "color": i % 12, "ready": true, "order": id }
		if not (spectating and id == ME):
			ids.append(id)
	_ranking = []
	_finishes = 0
	GameManager.round_seed = 4711 + count
	_game = GameScene.instantiate()
	_game.players = ids
	_game.info = Info
	add_child(_game)
	_game.set_process(false) # die Zeit schaltet der Test weiter
	_game.finished.connect(func(ranking: Array) -> void:
		_ranking = ranking
		_finishes += 1)
	_game.setup(ids, [])
	_game.start()
	await get_tree().process_frame


func _others() -> Array:
	return _game.players.filter(func(id: int) -> bool: return id != ME)


func _others_type() -> void:
	for id: int in _others():
		if _game._active.has(id):
			_game._server_answer(id, _game._round, "Bluff von Nummer %d mit %s" % [id, "abcdefghijkl"[id - 1].repeat(9)])


func _truth() -> int:
	for i in _game._options.size():
		if _game._options[i]["truth"]:
			return i
	return -1


func _finish_finale() -> void:
	_check(_game._finale.is_running() and _finishes == 0, "Schlussbild fehlt, die Tafel käme sofort")
	_game._finale.finish_now()
	_check(_finishes == 1, "Spiel endet nicht genau einmal")


func _test_full_game() -> void:
	await _start_game(4)
	var hud: Control = _game._hud
	var expected := { 1: 0, 2: 0, 3: 0, 4: 0 }
	var names := {}
	for round_index in Rules.ROUNDS:
		_check(_game._stage == _game.Stage.WRITE and _game._round == round_index, "Runde %d beginnt nicht" % round_index)
		_check(hud._field.is_visible_in_tree() and hud._field.editable and hud._file_name.text == _game._file()["name"], "Eingabe oder Dateiname fehlt")
		names[_game._file_name] = true
		# Ungültiges: leer, falsche Runde, kein Teilnehmer, doppelt
		_game._server_answer(2, round_index, "  \u200b ")
		_game._server_answer(2, round_index + 1, "Falsche Runde")
		_game._server_answer(99, round_index, "Fremder")
		_check(_game._typed.is_empty(), "Ungültiges angenommen: %s" % [_game._typed])
		hud._field.text = "  mein  erster\nBluff. "
		hud._field.text_submitted.emit(hud._field.text)
		_check(_game._typed == { ME: "Mein erster Bluff" }, "eigener Bluff kommt nicht an: %s" % [_game._typed])
		_check(not hud._field.visible and hud._own_text.text.contains("Mein erster Bluff"), "eigener Bluff wird nicht gezeigt")
		_game._server_answer(ME, round_index, "Noch einer")
		_check(_game._typed[ME] == "Mein erster Bluff", "zweiter Bluff überschreibt den ersten")
		_check(_game._timer > _game.HURRY_TIME and hud._status.text.contains("1 von 4"), "Fortschritt: " + hud._status.text)
		_others_type()
		_check(_game._timer <= _game.HURRY_TIME, "alle fertig, aber kein Tempo")
		_game._server_next()
		_check(_game._stage == _game.Stage.VOTE and hud._cards.size() == 5 and _truths(_game._options) == 1, "Abstimmung: %d Karten" % hud._cards.size())
		var own := Rules.own_option(_game._options, ME)
		_check(hud._cards[own].disabled and (hud._cards[own].get_node("Note") as Label).text == "Dein Bluff", "eigene Karte nicht gesperrt")
		for i in 5:
			_check((hud._cards[i].get_node("Text") as Label).text == _game._options[i]["text"], "Karte %d zeigt etwas anderes" % i)
			_check(i == own or not hud._cards[i].disabled, "Karte %d gesperrt" % i)
		# Ungültige Stimmen
		_game._server_vote(ME, round_index, own)
		_game._server_vote(2, round_index, 17)
		_game._server_vote(2, round_index, -1)
		_game._server_vote(2, round_index + 1, 0)
		_game._server_vote(99, round_index, 0)
		_check(_game._votes.is_empty(), "ungültige Stimme angenommen: %s" % [_game._votes])
		# ME und 2 wissen es, 3 und 4 fallen auf den Bluff von ME herein
		var truth := _truth()
		hud._cards[truth].pressed.emit()
		_check(_game._votes == { ME: truth }, "Klick kommt nicht an")
		hud._cards[(truth + 1) % 5].pressed.emit()
		_game._server_vote(2, round_index, truth)
		_game._server_vote(2, round_index, own)
		_game._server_vote(3, round_index, own)
		_check(_game._timer > _game.HURRY_TIME, "Tempo, obwohl noch jemand fehlt")
		_game._server_vote(4, round_index, own)
		_check(_game._votes == { 1: truth, 2: truth, 3: own, 4: own } and _game._timer <= _game.HURRY_TIME, "Stimmen: %s" % [_game._votes])
		_game._server_next()
		var factor := Rules.round_factor(round_index)
		expected[1] += (Rules.TRUTH_POINTS + 2 * Rules.BLUFF_POINTS) * factor
		expected[2] += Rules.TRUTH_POINTS * factor
		_check(_game._stage == _game.Stage.REVEAL and _game._reveal["points"] == expected, "Punkte: %s statt %s" % [_game._reveal["points"], expected])
		_check(not hud.is_file_open(), "Datei öffnet sich zu früh")
		_game._reveal_tick(_game._truth_at(4) + 0.01)
		_check((hud._cards[own].get_node("Note") as Label).text == _game.get_player_name(ME), "Bluff ohne Namen des Autors")
		_check(hud._status.text.contains("+%d" % ((Rules.TRUTH_POINTS + 2 * Rules.BLUFF_POINTS) * factor)), "Ergebnis: " + hud._status.text)
		_check(_game._characters[2].anim == "cheer" and _game._characters[3].anim == "crouch", "Figuren reagieren nicht")
		_game._reveal_tick(_game.OPEN_AFTER)
		_check(hud.is_file_open() and hud._truth.text == _game._options[truth]["text"], "Datei öffnet sich nicht")
		_check(_game._timer > _game._open_at(4) + 2.0, "zu wenig Zeit für die offene Datei")
		_game._server_next()
	_check(names.size() == Rules.ROUNDS, "Datei wiederholt sich: %s" % [names.keys()])
	_check(_game._stage == _game.Stage.DONE and _game._points == expected, "Endstand: %s" % [_game._points])
	_finish_finale()
	_check(_ranking == [[1], [2], [3, 4]], "Rangliste: %s" % [_ranking])
	# Zeitlimit mitten im Spiel liefert sofort und nur einmal
	await _start_game(3)
	_game.force_finish()
	_game.force_finish()
	_check(_finishes == 1 and _ranking == [[1, 2, 3]], "Zeitlimit: %d Mal, %s" % [_finishes, _ranking])
	var longest: float = (_game.WRITE_TIME + _game.DRAFT_GRACE + _game.VOTE_TIME + 13 * _game.VOTE_TIME_PER_OPTION + _game._open_at(12)
			+ _game.OPEN_TIME) * Rules.ROUNDS + _game.FINALE_TIME + 1.0
	_check(longest <= Info.max_duration, "längste Partie %.0f s passt nicht in max_duration" % longest)


## Was vor der Auflösung an die Spieler geht, verrät nichts: nur der Name, dann Texte, eigene Karte, Zahlen.
func _test_secret() -> void:
	var code := FileAccess.get_file_as_string("res://minigames/dateinamen_raten/dateinamen_raten.gd")
	_check(not code.contains("seed = GameManager"), "Auslosung hängt an round_seed, den alle kennen")
	await _start_game(4)
	_check(_shown_texts().all(func(text: String) -> bool: return not Rules.same(text, _game._file()["truth"])), "Wahrheit steht schon beim Tippen da")
	_others_type()
	_game._server_answer(ME, 0, "Mein Bluff")
	_game._server_next()
	# Genau das, was ein Client bekommt
	var own := Rules.own_option(_game._options, 3)
	_check(_game._options[own]["authors"] == [3], "eigene Karte von 3 falsch")
	for i in _game._hud._cards.size():
		var card: Button = _game._hud._cards[i]
		var note: String = (card.get_node("Note") as Label).text
		_check(note == ("Dein Bluff" if i == Rules.own_option(_game._options, ME) else ""), "Karte %d verrät etwas: %s" % [i, note])
	for method: Dictionary in _game.get_method_list():
		if method["name"] == "_rpc_options":
			_check(method["args"].map(func(a: Dictionary) -> String: return a["name"]) == ["round_index", "texts", "own", "own_auto", "can_vote", "time"],
					"_rpc_options schickt mehr als gedacht")
		if method["name"] == "_rpc_file":
			_check(method["args"].map(func(a: Dictionary) -> String: return a["name"]) == ["round_index", "file_name", "time"], "_rpc_file schickt mehr als gedacht")
	_check(_game._texts.all(func(text: Variant) -> bool: return text is String), "Karten enthalten mehr als Text")
	_check(_game._reveal.is_empty(), "Auflösung schon vor der Auflösung da")
	# Gleiche Runde noch einmal gestartet: andere Reihenfolge oder Datei, obwohl round_seed gleich ist
	var seen := {}
	for i in 6:
		await _start_game(4)
		seen[_game._file_name] = true
	_check(seen.size() > 1, "mit gleicher round_seed kommt immer dieselbe Datei")


func _shown_texts() -> Array:
	return _game._hud.find_children("*", "Label", true, false).filter(func(label: Label) -> bool: return label.is_visible_in_tree()) \
			.map(func(label: Label) -> String: return label.text)


## Nichts getippt, die Wahrheit getippt, zweimal dasselbe.
func _test_special_bluffs() -> void:
	await _start_game(6)
	var truth_text: String = _game._file()["truth"]
	_game._server_answer(ME, 0, truth_text.to_upper() + "!")
	_check(_shown_texts().any(func(text: String) -> bool: return text.contains("fertig")), "Wahrheit getippt: keine normale Rückmeldung")
	_game._server_answer(2, 0, "Ein singender Kühlschrank")
	_game._server_answer(3, 0, "singender kuehlschrank!!")
	_game._server_answer(4, 0, "Etwas ganz anderes")
	_game._server_next() # 5 und 6 schreiben nichts
	var options: Array = _game._options
	_check(options.size() == 6 and _truths(options) == 1 and _game._found == [ME], "Karten: %s" % [options])
	var own := Rules.own_option(options, ME)
	_check(options[own]["auto"] and not options[own]["truth"], "Wahrheit getippt: kein Ersatz-Bluff")
	_check((_game._hud._cards[own].get_node("Note") as Label).text == "Dein Ersatz-Bluff", "Ersatz nicht gekennzeichnet")
	var twin := Rules.own_option(options, 2)
	_check(twin == Rules.own_option(options, 3) and options[twin]["authors"] == [2, 3], "gleiche Bluffs nicht zusammengelegt")
	_check(options[Rules.own_option(options, 5)]["auto"] and options[Rules.own_option(options, 6)]["auto"], "ohne Text kein Ersatz")
	_check(Rules.own_option(options, 5) != Rules.own_option(options, 6), "zwei teilen sich einen Ersatz")
	_game._server_vote(3, 0, twin)
	_check(not _game._votes.has(3), "Stimme für die gemeinsame eigene Karte")
	_game._server_vote(ME, 0, _truth())
	_game._server_vote(4, 0, twin)
	_game._server_vote(5, 0, Rules.own_option(options, 6))
	_game._server_next()
	_check(_game._points == { 1: 200, 2: 100, 3: 100, 4: 0, 5: 0, 6: 0 }, "Punkte: %s" % [_game._points])
	_game._reveal_tick(_game._truth_at(3) + 0.01)
	_check(_game._hud._status.text.contains("selbst getippt"), "Volltreffer nicht erwähnt: " + _game._hud._status.text)
	_check((_game._hud._cards[twin].get_node("Note") as Label).text.contains(" & "), "gemeinsamer Bluff nennt nicht beide")
	_check((_game._hud._cards[own].get_node("Note") as Label).text.begins_with("Ersatz-Bluff"), "Ersatz in der Auflösung nicht gekennzeichnet")
	# Niemand tut etwas: Die Partie läuft trotzdem durch, zwölf Ersatz-Bluffs reichen
	await _start_game(12)
	for i in 3 * Rules.ROUNDS:
		_check(_game._stage != _game.Stage.DONE, "Partie ohne Eingaben endet zu früh")
		if _game._stage == _game.Stage.VOTE:
			_check(_game._options.size() == 13 and range(1, 13).all(func(id: int) -> bool: return Rules.own_option(_game._options, id) >= 0), "Ersatz fehlt")
		_game._server_next()
	_check(_game._stage == _game.Stage.DONE, "Partie ohne Eingaben endet nicht")
	_finish_finale()
	_check(_ranking.size() == 1 and _ranking[0].size() == 12, "ohne Punkte kein Gleichstand: %s" % [_ranking])


## Kurz vor Zeitablauf getippt, aber kein Enter: zählt.
func _test_draft() -> void:
	await _start_game(3)
	var hud: Control = _game._hud
	hud._field.text = "Noch nicht"
	_game._process(1.0)
	_check(_game._drafts.is_empty(), "Entwurf geht schon am Anfang raus")
	_game._time_left = 2.0
	_game._process(0.1)
	_check(_game._drafts.get(ME) == "Noch nicht" and _game._typed.is_empty(), "Entwurf kommt nicht an oder gilt schon")
	hud._field.text = "doch   fertig "
	_game._process(5.0) # Zeit um: letzter Stand geht sofort raus
	_check(_game._drafts[ME] == "Doch fertig", "letzter Stand fehlt: %s" % [_game._drafts])
	_game._server_draft(99, 0, "Fremder")
	_game._server_answer(2, 0, "Richtig abgeschickt")
	_game._server_draft(2, 0, "Alter Entwurf")
	_game._server_next()
	var texts: Array = _game._texts
	_check(texts.has("Doch fertig") and texts.has("Richtig abgeschickt") and not texts.has("Alter Entwurf") and not texts.has("Fremder"), "Karten: %s" % [texts])


func _test_two_players() -> void:
	await _start_game(2)
	for round_index in Rules.ROUNDS:
		_game._hud._field.text_submitted.emit("Mein Bluff %d" % round_index)
		_others_type()
		_game._server_next()
		_check(_game._options.size() == Rules.MIN_OPTIONS and _game._hud._cards.size() == Rules.MIN_OPTIONS, "zu zweit %d Karten" % _game._options.size())
		_game._server_vote(ME, round_index, Rules.own_option(_game._options, 2))
		_game._server_vote(2, round_index, _truth())
		_check(_game._timer <= _game.HURRY_TIME, "zu zweit kein Tempo")
		_game._server_next()
		_game._server_next()
	_finish_finale()
	_check(_ranking == [[2], [1]] and _game._points[2] == 4 * (Rules.TRUTH_POINTS + Rules.BLUFF_POINTS), "zu zweit: %s, %s" % [_ranking, _game._points])


func _leave(id: int) -> void:
	NetworkManager.players.erase(id)
	_game.on_player_left(id)


func _test_leave() -> void:
	await _start_game(5)
	_game._server_answer(5, 0, "Bluff von einem, der geht")
	_leave(5)
	_game._server_answer(ME, 0, "Mein Bluff")
	_game._server_answer(2, 0, "Noch ein Bluff")
	_game._server_answer(3, 0, "Dritter im Bunde")
	_check(_game._timer > _game.HURRY_TIME, "Tempo, obwohl 4 noch schreibt")
	_leave(4)
	_check(_game._timer <= _game.HURRY_TIME, "nach dem Abgang wird weiter gewartet")
	_game._server_next()
	_check(_game._options.size() == 5 and _game._texts.has("Bluff von einem, der geht"), "Bluff des Gegangenen fehlt: %s" % [_game._texts])
	_check(Rules.own_option(_game._options, 4) < 0, "Gegangener bekommt einen Ersatz-Bluff")
	_game._server_vote(4, 0, _truth())
	_check(_game._votes.is_empty(), "Stimme nach Abgang angenommen")
	_game._server_vote(ME, 0, Rules.own_option(_game._options, 5))
	_game._server_vote(2, 0, _truth())
	_check(_game._timer > _game.HURRY_TIME, "Tempo zu früh")
	_leave(3)
	_check(_game._timer <= _game.HURRY_TIME, "Abstimmung wartet auf den Gegangenen")
	_game._server_next()
	_check(not _game._points.has(5) and _game._points[2] == Rules.TRUTH_POINTS, "Punkte nach Abgang: %s" % [_game._points])
	_game._reveal_tick(_game._truth_at(2) + 0.01) # Autor ist weg, sein Name bleibt lesbar
	_check(not _game._characters.has(5) and _finishes == 0, "Figur des Gegangenen bleibt")
	_leave(2) # nur noch einer da: Schluss, statt allein weiterzuspielen
	_check(_game._stage == _game.Stage.DONE, "allein geht es weiter")
	_finish_finale()
	_check(_ranking[0] == [ME] and _ranking.back().size() == 4, "Gegangene nicht hinten: %s" % [_ranking])


## Wer zuschaut, sieht alles, darf aber nichts.
func _test_spectator() -> void:
	await _start_game(3, true)
	var hud: Control = _game._hud
	_check(not _game.is_participant() and not hud._editor.is_visible_in_tree() and hud._file_name.is_visible_in_tree(), "Zuschauer darf tippen")
	_game._server_answer(ME, 0, "Zwischenruf")
	_check(_game._typed.is_empty(), "Zuschauer mischt mit")
	_others_type()
	_game._server_next()
	_check(hud._cards.all(func(card: Button) -> bool: return card.disabled), "Zuschauer darf abstimmen")
	_game._server_vote(ME, 0, 0)
	_check(_game._votes.is_empty(), "Stimme des Zuschauers zählt")
	_game._server_next()
	_game._reveal_tick(_game._truth_at(0) + 0.01)
	_check(hud._status.text.contains("0 von 0"), "Zuschauer: " + hud._status.text)


## Alle lesen in der Serversprache, die Meldungen folgen der eigenen.
func _test_language() -> void:
	for menu: String in LANGUAGES:
		Languages.apply(menu)
		GameManager.server_language = "en"
		await _start_game(4)
		var names := Rules.files("en").map(func(file: Dictionary) -> String: return file["name"])
		_check(names.has(_game._hud._file_name.text), "Menü %s: Datei nicht englisch: %s" % [menu, _game._hud._file_name.text])
		GameManager.server_language = "de" # ein Wechsel ändert an der laufenden Partie nichts
		_game._server_next()
		var known: Array = [_game._file()["truth"]] + _game._file()["bluffs"] + Rules.spares("en")
		_check(_game._texts.all(known.has), "Menü %s: Karten nicht englisch: %s" % [menu, _game._texts])
		_check(_game._hud._status.text == ("Welche Erklärung stimmt? Klick sie an!" if menu == "de" else tr("Welche Erklärung stimmt? Klick sie an!")), "Meldung")
	_check(tr("Welche Erklärung stimmt? Klick sie an!") != "Welche Erklärung stimmt? Klick sie an!", "Meldung nicht übersetzt")
	Languages.apply("de")


## Eine Partie bis zum Ende, ME spielt der Testbot, die Zeit läuft in Schritten.
func _test_bot_game() -> void:
	var had_bot := CmdLine.has_flag("bot")
	CmdLine.get_args()["bot"] = ""
	await _start_game(4)
	var typed := 0
	var voted := 0
	var step := 0
	var stage := -1
	while _game._stage != _game.Stage.DONE and step < 3000:
		if _game._stage != stage:
			stage = _game._stage
			if stage == _game.Stage.WRITE:
				_others_type()
			elif stage == _game.Stage.VOTE:
				typed += int(_game._file()["bluffs"].has(_game._typed.get(ME, "")))
				for id: int in _others():
					_game._server_vote(id, _game._round, _truth())
			else:
				voted += int(_game._votes.has(ME))
		_game._process(0.25)
		step += 1
	if not had_bot:
		CmdLine.get_args().erase("bot")
	_check(_game._stage == _game.Stage.DONE and typed == Rules.ROUNDS and voted == Rules.ROUNDS, "Bot: %d Bluffs, %d Stimmen" % [typed, voted])
	_check(step * 0.25 < 120.0, "Partie dauert mit flotten Spielern %.0f s" % (step * 0.25))
	_finish_finale()


func _press(button: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		for i in 3:
			await get_tree().process_frame


## Abstimmen mit Steuerkreuz und A: Jede erlaubte Karte ist erreichbar, die eigene nie wählbar.
func _test_controller() -> void:
	var pad := MenuPad.new()
	add_child(pad)
	for count: int in [2, 6, 12]:
		await _start_game(count)
		_game._hud._field.text_submitted.emit("Mein Bluff")
		_others_type()
		_game._server_next()
		await _press(JOY_BUTTON_DPAD_DOWN)
		_check(MenuPad.using, "Controller gilt nicht")
		var cards: Array = _game._hud._cards
		var own := Rules.own_option(_game._options, ME)
		var seen := {}
		var waiting: Array = [get_viewport().gui_get_focus_owner()]
		while not waiting.is_empty() and seen.size() < 20: # alle Wege von Karte zu Karte ablaufen
			var card: Control = waiting.pop_back()
			if not cards.has(card) or seen.has(card):
				continue
			seen[card] = true
			for button: JoyButton in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
				card.grab_focus()
				await _press(button)
				waiting.append(get_viewport().gui_get_focus_owner())
		_check(seen.size() == cards.size() - 1 and not seen.has(cards[own]), "%d Spieler: %d von %d Karten erreichbar" % [count, seen.size(), cards.size() - 1])
		cards[_truth()].grab_focus()
		await _press(JOY_BUTTON_A)
		_check(_game._votes.get(ME, -1) == _truth(), "%d Spieler: A stimmt nicht ab: %s" % [count, _game._votes])
		_check(not cards.has(get_viewport().gui_get_focus_owner()), "Fokus bleibt nach der Stimme auf den Karten")
	pad.free()


# --- Passt alles ins Bild? --------------------------------------------------------------------------

func _test_layout(language: String) -> void:
	Languages.apply(language)
	GameManager.server_language = language
	for count: int in [2, 5, 7, 12]:
		await _start_game(count)
		var hud: Control = _game._hud
		_game._on_file(0, "W".repeat(Rules.NAME_MAX - 4) + ".png", 45.0)
		await _check_screen("%s, %d, Tippen" % [language, count])
		for file: Dictionary in Rules.files(language):
			_game._on_file(0, file["name"], 45.0)
			_check(hud._file_name.get_theme_font_size("font_size") >= 20, "Dateiname winzig: " + file["name"])
		hud._field.text_submitted.emit("W".repeat(Rules.TEXT_MAX))
		await _check_screen("%s, %d, abgeschickt" % [language, count])
		var texts: Array = []
		for i in maxi(Rules.MIN_OPTIONS, count + 1):
			texts.append(["W".repeat(Rules.TEXT_MAX), "Möglichst außergewöhnlich umständliche Wortwahl, garantiert ok", "Kurz"][i % 3])
		_game._on_options(0, texts, 0, true, true, 30.0)
		await _check_screen("%s, %d, Karten" % [language, count])
		var votes := {}
		for id: int in _game.players:
			votes[id] = 1 # alle auf derselben Karte: die breiteste Reihe von Punkten
		var authors: Array = texts.map(func(_t: String) -> Array: return [])
		for i in mini(count, texts.size()):
			authors[i] = [i + 1]
		_game._on_reveal(0, { "truth": texts.size() - 1, "votes": votes, "gains": { 2: 1100 }, "found": [], "art": "ghost", "authors": authors,
				"auto": texts.map(func(_t: String) -> bool: return false) }, _game._points)
		_game._reveal_tick(_game._truth_at(count) + 0.01)
		await _check_screen("%s, %d, Auflösung" % [language, count])
		for file: Dictionary in Rules.files(language):
			hud.open_file(file["name"], file["art"], file["truth"])
			_check(hud._truth.get_theme_font_size("font_size") >= 24, "Auflösung winzig: " + file["truth"])
		hud.open_file("x.png", "ghost", "W".repeat(Rules.TEXT_MAX))
		await _check_screen("%s, %d, offen" % [language, count])
		_check_figures(count)
	# Alle eigenen Texte der Taskleiste und Fenster in beiden Sprachen
	for text: String in ["Letzte Datei: Alles zählt doppelt!", "Die Spieler denken sich ihre Bluffs aus …", "Welche Erklärung stimmt? Klick sie an!",
			"Reingefallen, der Bluff war vom Spiel!", "Du hattest die Wahrheit sogar selbst getippt! +%d"]:
		_game._hud.set_status(tr(text))
		await _check_screen(language + ", Meldung")
	_game._hud.set_status(tr("%s Dein Bluff bringt dir +%d") % [tr("Reingefallen auf %s!") % "Wwwwwwwwwwwwwwww & Wwwwwwwwwwwwwwww", 2200])
	await _check_screen(language + ", längste Meldung")
	Languages.apply("de")


## Jeder sichtbare Text passt in sein Feld, keine zwei liegen aufeinander, und alles bleibt auf dem Bildschirm des Monitors.
func _check_screen(what: String) -> void:
	for node: Control in _game._hud.find_children("*", "Control", true, false):
		node.scale = Vector2.ONE # Auftritt überspringen
	await get_tree().process_frame
	await get_tree().process_frame
	for node: Control in _game._hud.find_children("*", "Control", true, false):
		if node.scale != Vector2.ONE:
			node.scale = Vector2.ONE
	var screen: Rect2 = _game._hud._screen.get_global_rect().grow(1.0)
	var labels: Array = []
	for label: Label in _game._hud.find_children("*", "Label", true, false):
		if not label.is_visible_in_tree() or label.text == "":
			continue
		if _game._hud.is_file_open() and _game._hud._vote_page.is_ancestor_of(label):
			continue # liegt hinter dem geöffneten Fenster
		_check(screen.encloses(label.get_global_rect()), "%s: ragt hinaus: %s" % [what, label.text])
		var font := label.get_theme_font("font")
		var font_size := label.get_theme_font_size("font_size")
		var need := font.get_multiline_string_size(label.atr(label.text), HORIZONTAL_ALIGNMENT_LEFT, label.size.x if label.autowrap_mode else -1.0, font_size, -1,
				_game._hud.BREAKS)
		var room := label.custom_minimum_size
		_check(need.y <= room.y + 1.0 and need.x <= room.x + 1.0, "%s: abgeschnitten (%s in %s): %s" % [what, need, room, label.text])
		# Nur die Fläche des Textes selbst, nicht das ganze Feld
		var rect := label.get_global_rect()
		var free := rect.size - need.min(rect.size)
		var left := {HORIZONTAL_ALIGNMENT_LEFT: 0.0, HORIZONTAL_ALIGNMENT_CENTER: free.x / 2.0, HORIZONTAL_ALIGNMENT_RIGHT: free.x}
		labels.append([Rect2(rect.position + Vector2(left[label.horizontal_alignment], free.y / 2.0), need.min(rect.size)).grow(-1.0), label.text])
	for i in labels.size():
		for k in i:
			_check(not labels[i][0].intersects(labels[k][0]), "%s: „%s“ liegt auf „%s“" % [what, labels[i][1], labels[k][1]])
	# Die Stimmenpunkte beginnen erst hinter dem Namen des Autors
	for card: Button in _game._hud._cards:
		if card.is_visible_in_tree() and card.get_node("Dots").painter.is_valid():
			var note: Label = card.get_node("Note")
			var width := minf(note.size.x, note.get_theme_font("font").get_string_size(note.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x)
			var dots: int = card.get_node("Dots").painter.get_bound_arguments()[0].size()
			_check(width + dots * 13.5 + 2.0 <= card.get_node("Dots").size.x, "%s: Punkte liegen auf „%s“" % [what, note.text])
	_check(_game._hud._board.position.x >= 12.0 + 898.0 and screen.encloses(_game._hud._board.get_global_rect()), what + ": Rangliste ragt hinaus")


## Die Figuren stehen unter dem Bildschirm, ganz im Bild und schauen zur Kamera.
func _check_figures(count: int) -> void:
	var camera: Camera3D = _game._camera
	var size := get_viewport().get_visible_rect().size
	for id: int in _game._characters:
		var figure: Node3D = _game._characters[id]
		var head := camera.unproject_position(figure.global_position + Vector3.UP * 1.9)
		var feet := camera.unproject_position(figure.global_position)
		_check(head.y > _game._hud._screen.get_global_rect().end.y and feet.y < size.y - 8.0 and feet.x > 30.0 and feet.x < size.x - 30.0,
				"%d Spieler: Figur %d nicht ganz zu sehen: %s bis %s" % [count, id, head, feet])
		_check((-figure.global_basis.z).z > 0.9, "Figur %d schaut weg" % id)


## Anzeige und Bildschirm in der Welt liegen in jedem Format übereinander.
func _test_screen_shapes() -> void:
	for shape: Vector2i in [Vector2i(1280, 720), Vector2i(1280, 960), Vector2i(1280, 800), Vector2i(1680, 720), Vector2i(1920, 1080)]:
		get_window().size = shape
		await get_tree().process_frame
		await _start_game(3)
		await get_tree().process_frame
		var camera: Camera3D = _game._camera
		var hud: Rect2 = _game._hud._screen.get_global_rect()
		for corner: Array in [[Desk.SCREEN.position, hud.position], [Desk.SCREEN.end, hud.end]]:
			var there := camera.unproject_position(_game._desk._on_screen(corner[0]))
			_check(there.distance_to(corner[1]) < 2.5, "%s: Rahmen bei %s, Anzeige bei %s" % [shape, there, corner[1]])
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame
