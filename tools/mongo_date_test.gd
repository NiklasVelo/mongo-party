extends Node
## Smoketest von Mongo Date ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/mongo_date_test.tscn
## Prüft die Texte und Figuren, den Plan einer Runde, einen ganzen Ablauf mit Wertung durch den
## Server, Abgänge, Zuschauer, ob alles ins Bild passt und ob jeder die Dates in seiner Sprache liest
## (locale/en/content/mongo_date.json). Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/mongo_date/mongo_date.tscn")
const DateBook := preload("res://minigames/mongo_date/dates.gd")
const Info: MinigameInfo = preload("res://minigames/mongo_date/info.tres")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ME := 1 # eigene ID ohne Verbindung
## Diese Wörter haben in einem jugendfreien Partyspiel nichts zu suchen (klein geschrieben).
const BANNED: Array[String] = ["sex", "nackt", "geil", "goon", "lucky", "panier", "busen", "erotik", "fummel", "bett"]
## Dasselbe für die englischen Texte, hier ganze Wörter.
const BANNED_ENGLISH: Array[String] = ["sex", "sexy", "naked", "nude", "horny", "boob", "boobs", "breast", "breasts", "erotic", "goon",
		"lucky", "ass", "shit", "fuck", "damn", "bitch", "prick", "dick", "squirt"]
## Test-Sprache ohne Oberfläche, mit nur einem Date-Text; liegt nur während des Tests unter user://
const TEST_LANGUAGES := "user://mongo_date_test"

var _game: Node3D # ohne Typ Minigame, der Test greift auf Inneres des Spiels zu
var _ranking: Array = []
var _failed := 0
var _checks := 0


func _ready() -> void:
	PartyTheme.install() # sonst misst der Test eine andere Schrift als die im Spiel
	get_tree().node_added.connect(PartyTheme.on_node_added)
	Languages.apply(Languages.ORIGINAL)
	GameManager.server_language = Languages.ORIGINAL
	_test_data()
	_test_english_data()
	_test_plan()
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 1.0e9 # das Zeitlimit des Frameworks greift hier nicht
	await _test_round()
	await _test_timers()
	await _test_leaving()
	await _test_spectator()
	await _test_languages()
	await _test_fallback()
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1280, 960), Vector2i(1720, 720)]:
		for language: String in ["de", "en"]:
			Languages.apply(language)
			await _test_layout(window)
	Languages.apply(Languages.ORIGINAL)
	_game.free()
	GameManager.phase = GameManager.Phase.LOBBY
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


# --- Ohne Szene ---------------------------------------------------------------------

func _test_data() -> void:
	for error in DateBook.validate():
		_check(false, error)
	# Es gibt mindestens so viele Figuren wie Spieler (12), damit keine doppelt vorkommt.
	_check(DateBook.playable().size() >= 12, "nur %d Figuren" % DateBook.playable().size())
	_check(Info.min_players == 1 and Info.max_players == 12 and Info.supports_solo, "Spielerzahl nicht 1 bis 12")
	_check(Info.resource_path in MinigameRegistry.MINIGAMES, "Minispiel nicht angemeldet")
	_check(MinigameRegistry.get_info("mongo_date") == Info, "Registry findet das Minispiel nicht")
	var names := {}
	for date: Dictionary in DateBook.DATES:
		_check(not names.has(date["name"]), "Name doppelt: " + date["name"])
		names[date["name"]] = true
		for text: String in DateBook.all_texts(date):
			var lower := text.to_lower()
			for word in BANNED:
				_check(not lower.contains(word), "%s: verbotenes Wort „%s“ in: %s" % [date["id"], word, text])
	# Die Prüfung selbst erkennt Fehler
	var broken: Dictionary = DateBook.DATES[0].duplicate(true)
	broken["questions"][0]["a"][0][1] = 2
	var errors := DateBook.validate(DateBook.DATES + [broken])
	_check(errors.any(func(e: String) -> bool: return e.contains("Herzen")), "falsche Herzen nicht erkannt")
	_check(errors.any(func(e: String) -> bool: return e.contains("doppelt")), "doppelte Kennung nicht erkannt")


## Jeder deutsche Text hat einen englischen, der ins Feld passt; die Antworten bleiben unterscheidbar.
func _test_english_data() -> void:
	var texts: Dictionary = LanguageContent.read("en", "mongo_date").get("texts", {})
	var limits := {}
	var allow := func(german: String, longest: int) -> void: limits[german] = mini(longest, limits.get(german, longest))
	var words := RegEx.create_from_string("[a-z]+")
	for date: Dictionary in DateBook.DATES:
		for line: String in [date["greeting"]] + date["farewell"]:
			allow.call(line, DateBook.MAX_LINE)
		for q: Dictionary in date["questions"] + [date["last"]]:
			allow.call(q["q"], DateBook.MAX_QUESTION)
			var answers := {}
			var reactions := {}
			for a: Array in q["a"]:
				allow.call(a[0], DateBook.MAX_ANSWER)
				allow.call(a[2], DateBook.MAX_REACTION)
				answers[texts.get(a[0], "")] = true
				reactions[texts.get(a[2], "")] = true
			_check(answers.size() == 4 and reactions.size() == 4, "%s: englische Antworten doppelt: %s" % [date["id"], q["q"]])
		for german in DateBook.all_texts(date):
			var english: String = texts.get(german, "")
			_check(english != "", "%s: ohne Englisch: %s" % [date["id"], german])
			_check(english.length() <= limits.get(german, 60), "%s: Englisch zu lang: %s" % [date["id"], english])
			for found in words.search_all(english.to_lower()):
				_check(not BANNED_ENGLISH.has(found.get_string()), "%s: verbotenes Wort „%s“ in: %s" % [date["id"], found.get_string(), english])


func _test_plan() -> void:
	for count in range(1, 13):
		var ids: Array = range(10, 10 + count)
		ids.reverse() # Reihenfolge der Spieler darf keine Rolle spielen
		var plan := DateBook.make_plan(ids, 4711 + count)
		ids.sort()
		_check(plan == DateBook.make_plan(ids, 4711 + count), "Plan hängt von der Reihenfolge ab (%d Spieler)" % count)
		var dates := {}
		for id: int in ids:
			var entry: Dictionary = plan[id]
			dates[entry["date"]] = true
			var date := DateBook.get_date(entry["date"])
			var questions: Array = entry["questions"]
			_check(questions.size() == DateBook.QUESTIONS_PER_DATE, "falsche Zahl an Fragen")
			_check(questions.back() == date["last"], "Abschiedsfrage nicht am Schluss")
			var texts := {}
			for n in questions.size():
				texts[questions[n]["q"]] = true
				var order: Array = entry["orders"][n].duplicate()
				order.sort()
				_check(order == [0, 1, 2, 3], "Reihenfolge der Antworten kaputt: %s" % [entry["orders"][n]])
				var points: Array = []
				for k in 4:
					points.append(DateBook.points_for(entry, n, k))
					_check(DateBook.shown_answer(entry, n, k)[1] == points[k], "Herzen und Antwort passen nicht")
				points.sort()
				_check(points == [0, 1, 2, 3], "Herzen einer Frage: %s" % [points])
			_check(texts.size() == questions.size(), "Frage doppelt in einem Date")
			_check(DateBook.points_for(entry, 0, 4) == 0 and DateBook.points_for(entry, 0, -1) == 0
					and DateBook.points_for(entry, 99, 0) == 0, "ungültige Wahl bringt Herzen")
		_check(dates.size() == mini(count, DateBook.playable().size()), "%d Spieler, aber nur %d verschiedene Dates" % [count, dates.size()])
	# Eine abgeschaltete Figur kommt nie vor, die anderen weiterhin; die Schalterliste nennt nur Figuren, die es gibt
	var known: Array = DateBook.DATES.map(func(date: Dictionary) -> String: return date["id"])
	for id in DateBook.SWITCHED_OFF:
		_check(known.has(id), "abgeschaltet, aber unbekannt: " + id)
	var off: Array[String] = ["bibi"]
	var seen := {}
	var seen_off := {}
	for round_seed in 60:
		for entry: Dictionary in DateBook.make_plan(range(1, 13), round_seed, []).values():
			seen[DateBook.get_date(entry["date"])["id"]] = true
		for entry: Dictionary in DateBook.make_plan(range(1, 13), round_seed, off).values():
			seen_off[DateBook.get_date(entry["date"])["id"]] = true
	_check(seen.size() == DateBook.count(), "nur %d von %d Figuren kommen vor" % [seen.size(), DateBook.count()])
	_check(not seen_off.has("bibi") and seen_off.size() == DateBook.count() - 1, "abgeschaltete Figur kommt vor")
	# Verschiedene Runden mischen verschieden
	var a := DateBook.make_plan([1, 2, 3], 1)
	var b := DateBook.make_plan([1, 2, 3], 2)
	_check(a != b, "Saat ohne Wirkung")
	_check(DateBook.farewell(DateBook.DATES[0], 0) == DateBook.DATES[0]["farewell"][0]
			and DateBook.farewell(DateBook.DATES[0], 18) == DateBook.DATES[0]["farewell"][2], "Schlusssatz falsch")


# --- Mit Szene -------------------------------------------------------------------------

func _start_game(ids: Array[int], viewers := 0) -> void:
	if _game:
		_game.free()
	NetworkManager.players.clear()
	for id in ids + range(100, 100 + viewers):
		NetworkManager.players[id] = { "name": "Spieler mit Name%d" % id, "color": (id - 1) % 12, "ready": true, "order": id }
	if not NetworkManager.players.has(ME):
		NetworkManager.players[ME] = { "name": "Ich", "color": 0, "ready": true, "order": 0 }
	_ranking = []
	GameManager.round_seed = 1234 + ids.size()
	_game = GameScene.instantiate()
	_game.players = ids
	_game.info = Info
	add_child(_game)
	_game.finished.connect(func(ranking: Array) -> void: _ranking = ranking)
	_game.setup(ids, [])
	_game.start()
	await get_tree().process_frame


func _step() -> void:
	_game._server_next_step()
	await get_tree().process_frame


func _test_round() -> void:
	var ids: Array[int] = [1, 2, 3]
	await _start_game(ids)
	var hud: Control = _game._hud
	_check(hud.visible, "Oberfläche nach dem Start unsichtbar")
	var own_date := DateBook.get_date(_game._plan[ME]["date"])
	_check(hud.dialog_text() == own_date["greeting"], "keine Begrüßung: " + hud.dialog_text())
	var expected := { 1: 0, 2: 0, 3: 0 }
	for n in DateBook.QUESTIONS_PER_DATE:
		await _step()
		_check(_game._state == _game.State.QUESTION and _game._number == n, "Frage %d kommt nicht" % (n + 1))
		var entry: Dictionary = _game._plan[ME]
		_check(hud.dialog_text() == entry["questions"][n]["q"], "falsche Frage im Textfeld")
		_check(hud.button(2).text == DateBook.shown_answer(entry, n, 2)[0] and not hud.button(2).disabled,
				"Antwort 3 falsch oder gesperrt")
		# Eigene Wahl per Klick: jede Runde eine andere
		var mine := n % 4
		hud.button(mine).pressed.emit()
		_check(_game._choices.get(ME) == mine, "Klick kommt nicht beim Server an")
		hud.button((mine + 1) % 4).pressed.emit()
		_check(_game._choices.get(ME) == mine, "zweiter Klick ändert die Wahl")
		expected[1] += DateBook.points_for(entry, n, mine)
		# Spieler 2 antwortet, Spieler 3 nicht. Falsche Meldungen werden verworfen.
		_game._server_choose(2, n + 1, 0)
		_game._server_choose(2, n, 7)
		_game._server_choose(99, n, 0)
		_check(not _game._choices.has(2) and not _game._choices.has(99), "ungültige Wahl angenommen")
		_game._server_choose(2, n, 3)
		expected[2] += DateBook.points_for(_game._plan[2], n, 3)
		_check(_game._timer > _game.HURRY_TIME, "wartet nicht auf Spieler 3")
		await _step()
		_check(_game._state == _game.State.REACTION, "keine Reaktion")
		_check(hud.dialog_text() == DateBook.shown_answer(entry, n, mine)[2], "falsche Reaktion: " + hud.dialog_text())
		_check(hud.feedback_text().contains("+%d" % DateBook.points_for(entry, n, mine)), "Herzen nicht angezeigt: " + hud.feedback_text())
		_check(_game._hearts == expected, "Herzen falsch: %s statt %s" % [_game._hearts, expected])
	await _step()
	_check(_game._state == _game.State.FAREWELL, "kein Abschied")
	_check(hud.dialog_text() == DateBook.farewell(own_date, expected[1]), "falscher Schlusssatz")
	_check(_ranking.is_empty(), "Runde endet vor dem Abschied")
	await _step()
	var want: Array = _game.make_ranking(expected)
	_check(_ranking == want and not _ranking.is_empty(), "Rangliste falsch: %s statt %s" % [_ranking, want])
	_check(_ranking.back().has(3) or expected[3] > 0, "wer nie antwortet, ist nicht Letzter")


## Läuft die Runde von selbst durch, und passt sie ins Zeitlimit des Frameworks?
func _test_timers() -> void:
	var longest: float = _game.GREETING_TIME + DateBook.QUESTIONS_PER_DATE * (_game.ANSWER_TIME + _game.REACTION_TIME) \
			+ _game.FAREWELL_TIME
	_check(longest > 90.0 and longest < 180.0, "Runde dauert %d s" % longest)
	_check(longest + 10.0 < Info.max_duration, "das Framework bricht vor dem Ende ab")
	var ids: Array[int] = [1, 2]
	await _start_game(ids)
	for i in 2000:
		if not _ranking.is_empty():
			break
		_game._timer = 0.0 # Zeit vorspulen
		if _game._state == _game.State.QUESTION:
			_game._choose(i % 4)
		await get_tree().process_frame
	_check(not _ranking.is_empty(), "Runde endet nicht von selbst")
	_check(_game._hearts[2] == 0 and _game._hearts[1] > 0, "Herzen ohne Antwort: %s" % [_game._hearts])
	# Abbruch durch das Framework geht jederzeit
	await _start_game(ids)
	await _step()
	_game._choose(0)
	_game.force_finish()
	_check(_ranking.size() >= 1, "force_finish ohne Rangliste")


func _test_leaving() -> void:
	var ids: Array[int] = [1, 2, 3, 4]
	await _start_game(ids)
	await _step()
	_game._choose(1)
	_game._server_choose(2, 0, 1)
	_game._server_choose(3, 0, 2)
	_game.on_player_left(4)
	_check(_game._timer <= _game.HURRY_TIME, "wartet nach dem Abgang weiter")
	await _step()
	_check(not _game._last_points.has(4), "Gegangener wird noch gewertet")
	_check(_game._hud._board._rows.any(func(row: Dictionary) -> bool: return row["gone"]), "Abgang nicht in der Liste")
	_game.force_finish()
	_check(_ranking.any(func(place: Array) -> bool: return place.has(4)), "Gegangener fehlt in der Rangliste")


## Wer nicht mitspielt, sieht das Date des Führenden und kann nichts anklicken.
func _test_spectator() -> void:
	var ids: Array[int] = [5, 6, 7]
	await _start_game(ids)
	await _step()
	_check(_game._view_id in ids, "Zuschauer sieht kein Date")
	_check(_game._hud.button(0).disabled, "Zuschauer kann antworten")
	_game._choose(0)
	_check(_game._choices.is_empty(), "Zuschauer-Antwort angenommen")
	_game._server_choose(6, 0, _best_shown(6, 0))
	await _step()
	_check(_game._view_id == 6, "Zuschauer folgt nicht dem Führenden")
	var camera: Camera3D = _game.get_node("Camera")
	_check(camera.position.distance_to(_game._booths[6]["root"].position + _game.CAMERA_POS) < 0.01, "Kamera nicht beim Führenden")
	_game._farewell()
	for id: int in ids:
		_check(_game._booths[id]["name_tag"].visible == (id != 6) and _game._booths[id]["status"].visible == (id != 6),
				"Schilder über Date %d liegen hinter der Siegerzeile" % id)


## Eine Runde, zwei Bildschirme: Derselbe Stand erst deutsch, dann englisch angezeigt. Fragen, Reihenfolge der Antworten und
## Herzen sind gleich, nur die Texte nicht; umgeschaltet wird mitten in der Runde.
func _test_languages() -> void:
	var english: Dictionary = LanguageContent.read("en", "mongo_date")["texts"]
	var ids: Array[int] = [1, 2]
	await _start_game(ids)
	var plan: Dictionary = _game._plan.duplicate(true)
	var entry: Dictionary = plan[ME]
	var date := DateBook.get_date(entry["date"])
	await _expect_both([date["name"], date["title"], date["greeting"]], english, "Begrüßung")
	for n in DateBook.QUESTIONS_PER_DATE:
		await _step()
		var wanted: Array = [date["name"], date["title"], entry["questions"][n]["q"]]
		for k in 4:
			wanted.append(DateBook.shown_answer(entry, n, k)[0])
		await _expect_both(wanted, english, "Frage %d" % (n + 1))
		# Spieler 1 antwortet auf Englisch, Spieler 2 dieselbe Nummer auf Deutsch: Gewertet wird die Nummer
		var before: Dictionary = _game._hearts.duplicate()
		Languages.apply("en")
		_game._hud.button(n % 4).pressed.emit()
		Languages.apply("de")
		_game._server_choose(2, n, n % 4)
		await _step()
		for id in ids:
			_check(_game._hearts[id] - before[id] == DateBook.points_for(plan[id], n, n % 4), "Sprache ändert die Herzen von Spieler %d" % id)
		await _expect_both([date["name"], date["title"], DateBook.shown_answer(entry, n, n % 4)[2]], english, "Reaktion %d" % (n + 1))
	await _step()
	await _expect_both([date["name"], date["title"], DateBook.farewell(date, _game._hearts[ME])], english, "Abschied")
	_check(_game._plan == plan, "Anzeigen verändert den Plan")


## german: Name, Untertitel, Satz und, wenn gefragt wird, die vier Antworten.
func _expect_both(german: Array, english: Dictionary, what: String) -> void:
	for language: String in ["en", "de"]:
		Languages.apply(language)
		await get_tree().process_frame
		var wanted: Array = german.map(func(text: String) -> String: return english[text] if language == "en" else text)
		_check(_shown().slice(0, german.size()) == wanted, "%s (%s): %s statt %s" % [what, language, _shown(), wanted])
		_check(_game._booths[ME]["name_tag"].text == wanted[0], "%s (%s): Namensschild über dem Date" % [what, language])


## Was gerade wirklich im Bild steht, also auch nach Godots eigener Übersetzung.
func _shown() -> Array:
	var hud: Control = _game._hud
	var labels: Array = [hud._name, hud._title, hud._text, hud.button(0), hud.button(1), hud.button(2), hud.button(3)]
	return labels.map(func(node: Control) -> String: return node.atr(node.text) if node.can_auto_translate() else node.text)


## Fehlt ein Text in der eigenen Sprache, kommt er in der Serversprache, sonst deutsch.
func _test_fallback() -> void:
	var ids: Array[int] = [1, 2]
	await _start_game(ids)
	var date := DateBook.get_date(_game._plan[ME]["date"])
	var english: Dictionary = LanguageContent.read("en", "mongo_date")["texts"]
	DirAccess.make_dir_recursive_absolute(TEST_LANGUAGES.path_join("sk/content"))
	_write("sk/language.json", { "id": "sk", "name": "Testsprache", "finished": true })
	_write("sk/content/mongo_date.json", { "texts": { date["title"]: "Titulok", date["greeting"]: "" } })
	Languages.read_folders([Languages.FOLDER, TEST_LANGUAGES])
	Languages.apply("sk")
	for server: String in ["en", "de"]:
		GameManager.server_language = server
		_game._show_view()
		var wanted: Array = [date["name"], "Titulok", date["greeting"]]
		if server == "en":
			wanted = [english[date["name"]], "Titulok", english[date["greeting"]]]
		_check(_shown().slice(0, 3) == wanted, "Ersatz bei Serversprache %s: %s statt %s" % [server, _shown(), wanted])
	# Deutsch bleibt deutsch, auch auf einem englischen Server
	GameManager.server_language = "en"
	Languages.apply("de")
	_check(_shown().slice(0, 3) == [date["name"], date["title"], date["greeting"]], "deutsche Anzeige auf englischem Server: %s" % [_shown()])
	GameManager.server_language = Languages.ORIGINAL
	Languages.read_folders()
	LanguageContent.forget()
	for path: String in ["sk/content/mongo_date.json", "sk/content", "sk/language.json", "sk", ""]:
		DirAccess.remove_absolute(TEST_LANGUAGES.path_join(path).trim_suffix("/"))


func _write(path: String, data: Dictionary) -> void:
	FileAccess.open(TEST_LANGUAGES.path_join(path), FileAccess.WRITE).store_string(JSON.stringify(data))


## Passt alles ins Bild? Das Date muss über dem Textfeld zu sehen sein, die Texte in ihre Felder.
func _test_layout(window: Vector2i) -> void:
	get_window().size = window
	await get_tree().process_frame
	var ids: Array[int] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]
	await _start_game(ids)
	await _step()
	await get_tree().process_frame
	var screen := get_viewport().get_visible_rect().size
	var hud: Control = _game._hud
	var dialog: Rect2 = hud.dialog_rect()
	_check(Rect2(Vector2.ZERO, screen).encloses(dialog), "Textfeld ragt aus dem Bild: %s in %s" % [dialog, screen])
	_check(dialog.position.y > screen.y * 0.45, "Textfeld zu hoch: %s" % dialog)
	# Siegerzeile, auch bei Gleichstand aller: neben den Herzen, über dem Textfeld
	for count: int in [1, 2, 4, 12]:
		for language: String in ["de", "en"]:
			Languages.apply(language)
			var names: Array = range(count).map(func(i: int) -> String: return "Alexandra Mey %02d" % (i + 1))
			hud.show_big(Loc.render(Loc.msg("%s hat das beste Date!", names) if count == 1 \
					else Loc.msg("%s hatten die besten Dates!", [Loc.list(names, " & ")])))
			await get_tree().process_frame
			await get_tree().process_frame
			var line: Rect2 = hud._big.get_global_rect()
			var hearts: Rect2 = hud._board.get_global_rect()
			_check(line.position.x >= 0.0 and line.end.x <= hearts.position.x and line.end.y <= dialog.position.y,
					"Siegerzeile (%d, %s) liegt auf Herzen oder Textfeld: %s, Herzen %s, Textfeld %s" % [count, language, line, hearts, dialog])
	hud.show_big("")
	Languages.apply("de")
	# Alle Fragen und Antworten aller Figuren: Das Feld darf nicht über die Bildmitte wachsen
	var highest := dialog.position.y
	var widest := dialog.size.x
	var here := func(german: String) -> String: return LanguageContent.text("mongo_date", german, "de")
	for date: Dictionary in DateBook.DATES:
		hud.set_speaker(here.call(date["name"]), here.call(date["title"]), Color.WHITE)
		for q: Dictionary in date["questions"] + [date["last"]]:
			var answers: Array = q["a"].map(func(a: Array) -> String: return here.call(a[0]))
			hud.show_question(here.call(q["q"]), answers, true, "Klick die Antwort an, die ihr am besten gefällt.")
			await get_tree().process_frame
			highest = minf(highest, hud.dialog_rect().position.y)
			for a: Array in q["a"]:
				hud.show_reaction(here.call(a[2]), a[1], 0)
				await get_tree().process_frame
				highest = minf(highest, hud.dialog_rect().position.y)
		for line: String in date["farewell"] + [date["greeting"]]:
			hud.show_line(here.call(line), "18 Herzen – bestes Date!")
			await get_tree().process_frame
			highest = minf(highest, hud.dialog_rect().position.y)
		widest = maxf(widest, hud.dialog_rect().size.x)
	_check(widest <= dialog.size.x + 0.5, "Name und Untertitel machen das Textfeld breiter: %s statt %s" % [widest, dialog.size.x])
	_check(highest > screen.y * 0.4, "Textfeld wächst zu weit nach oben: ab %d von %d" % [highest, screen.y])
	# Gesicht jeder Figur über dem Textfeld, im Bild und nicht vom eigenen Kopf verdeckt
	var camera: Camera3D = _game.get_node("Camera")
	for id: int in ids:
		_game._view_id = id
		_game._place_camera()
		var entry: Dictionary = _game._plan[id]
		var date := DateBook.get_date(entry["date"])
		var origin: Vector3 = _game._booths[id]["root"].position
		var face := camera.unproject_position(origin + _game.DATE_POS + Vector3(0, date["figure"]["eyes"][0], date["figure"]["eyes"][1]))
		_check(face.y > 70.0 and face.y < highest - 40.0 and face.x > screen.x * 0.25 and face.x < screen.x * 0.75,
				"%s: Gesicht nicht gut im Bild: %s (Textfeld ab %d)" % [date["id"], face, highest])
		var head := camera.unproject_position(origin + _game.CHAIR_POS + Vector3(0, 1.45, 0))
		_check(head.distance_to(face) > 120.0 and head.x > 0.0, "%s: eigener Kopf verdeckt das Date (%s, %s)" % [date["id"], head, face])
		var top: float = _game._booths[id]["figure"].top_height(date["figure"])
		var tag := camera.unproject_position(origin + _game.DATE_POS + Vector3(0, top + 0.55, 0))
		_check(tag.y > 0.0, "%s: Namensschild oben aus dem Bild (%s)" % [date["id"], tag])


func _best_shown(id: int, number: int) -> int:
	for k in 4:
		if DateBook.points_for(_game._plan[id], number, k) == 3:
			return k
	return 0
