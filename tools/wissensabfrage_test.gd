extends Node
## Wissensabfrage in mehreren Sprachen: gleiche Frage, gleiche richtige Antwort, je eigener Text; Ersatz für Fehlendes;
## Bots finden die Lösung über die Kennung; alle Fragen passen in die Anzeige.
##   godot --headless --path . res://tools/wissensabfrage_test.tscn
## Über das echte Netz: tools/wissensabfrage_lauf.sh. Endet mit 0 (alles gut) oder 1.

const QuestionBank := preload("res://minigames/wissensabfrage/question_bank.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const FOLDER := "user://wissensabfrage_test"
const LANGUAGES := ["de", "en"]
const BOT_ROUNDS := 700

var _failed := 0
var _checks := 0
var _done := 0
var _game: Minigame


func _ready() -> void:
	PartyTheme.install()
	get_tree().node_added.connect(PartyTheme.on_node_added)
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	GameManager.server_language = Languages.ORIGINAL
	GameManager.phase = GameManager.Phase.PLAYING
	Engine.max_fps = 0
	seed(1)
	await _start_game()
	_test_languages()
	_test_message()
	_test_fallback()
	_test_numbers()
	_test_bots()
	await _test_fits()
	Languages.apply(Languages.ORIGINAL)
	_check(_done == 6, "nur %d Prüfungen bis zum Ende gekommen" % _done)
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _equal(value: Variant, wanted: Variant, what: String) -> void:
	_check(value == wanted, "%s: %s statt %s" % [what, value, wanted])


func _start_game() -> void:
	var info := MinigameRegistry.get_info("wissensabfrage")
	_game = (load(info.scene_path) as PackedScene).instantiate()
	_game.info = info
	for id in range(1, 5):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
		_game.players.append(id)
	add_child(_game)
	_game.set_process(false)
	_game.setup(_game.players, [])
	_game.start()
	await get_tree().process_frame


func _all() -> Array:
	QuestionBank._load()
	return QuestionBank._all


## Nachricht des Servers zu dieser Frage, danach steht die Lösung in _game._correct_index.
func _message(q: Dictionary) -> Dictionary:
	_game._questions = [q]
	_game._number = 1
	return _game._question_data(q)


## Jede Frage der Datei: Beide Sprachen bekommen dieselbe Nachricht, der Platz der Lösung ist derselbe.
func _test_languages() -> void:
	_check(_all().size() > 400, "Fragen geladen")
	var entries: Dictionary = LanguageContent.read("en", "wissensabfrage")["entries"]
	for q: Dictionary in _all():
		var message := _message(q)
		Languages.apply("de")
		var german := QuestionBank.localized(message, "de")
		Languages.apply("en")
		var english := QuestionBank.localized(message, "de")
		var wanted: Dictionary = entries[q["id"]]
		_equal([german["question"], german["category"]], [q["question"], q["category"]], "deutsche Frage")
		_equal(english["question"], wanted["question"], "englische Frage")
		if q["type"] == "choice":
			var right: int = _game._correct_index
			_equal([german["answers"][right], english["answers"][right]], [q["correct"], wanted["correct"]], "Lösung von " + q["id"])
			for i in 4: # auch jede falsche steht am selben Platz
				if i != right:
					_equal(english["answers"][i], wanted["wrong"][q["wrong"].find(german["answers"][i])], "falsche Antwort von " + q["id"])
		else:
			_equal(german["unit"], q.get("unit", ""), "Einheit")
			_check(english["unit"] != "" or german["unit"] == "", "englische Einheit von " + q["id"])
			_equal([english["min"], english["max"], english["scale"]], [float(q["min"]), float(q["max"]), q.get("scale", "linear")], "Regler")
	_done += 1


## Über das Netz geht kein Text und nichts, was die Lösung verrät.
func _test_message() -> void:
	var places := {}
	var indices := {}
	for q: Dictionary in _all():
		var message := _message(q)
		var keys: Array = ["number", "total", "type", "id", "difficulty", "double", "time"] \
				+ (["order"] if q["type"] == "choice" else ["min", "max", "scale"])
		_check(message.has_all(keys) and message.size() == keys.size(), "Nachricht: %s" % [message.keys()])
		if q["type"] == "choice":
			var place: int = message["order"][_game._correct_index]
			places[place] = places.get(place, 0) + 1
			indices[_game._correct_index] = indices.get(_game._correct_index, 0) + 1
	for i in 4:
		_check(places.get(i, 0) > 40, "Lösung liegt nicht gemischt auf den Plätzen: %s" % [places])
		_check(indices.get(i, 0) > 40, "Antworten nicht gemischt: %s" % [indices])
	_done += 1


## Fehlt die Frage in der eigenen Sprache, kommt sie ganz in der Serversprache, sonst deutsch.
func _test_fallback() -> void:
	_write("pl/language.json", { "id": "pl", "name": "Test 1", "finished": true })
	_write("pl/content/wissensabfrage.json", { "texts": { "Geografie": "Geografia" }, "entries": {
		"geo-001": { "de": "", "question": "Stolica Australii?", "correct": "Canberra", "wrong": ["Sydney", "", "Perth"] } } })
	_write("sk/language.json", { "id": "sk", "name": "Test 2", "finished": true })
	Languages.read_folders([Languages.FOLDER, FOLDER])
	var q := QuestionBank.find("geo-002")
	var message := _message(q)
	var right: int = _game._correct_index
	Languages.apply("pl")
	var shown := QuestionBank.localized(message, "en")
	_equal([shown["question"], shown["category"], shown["answers"][right]], ["Which ocean is the largest?", "Geografia", "Pacific Ocean"], "Serversprache")
	shown = QuestionBank.localized(_message(QuestionBank.find("geo-001")), "de") # nur halb übersetzt
	_equal([shown["question"], shown["answers"][_game._correct_index]], ["Wie heißt die Hauptstadt von Australien?", "Canberra"], "halb übersetzt")
	for server: String in ["de", "sk"]: # Serversprache Deutsch oder ohne Fragen
		shown = QuestionBank.localized(message, server)
		_equal([shown["question"], shown["answers"][right]], [q["question"], q["correct"]], "Deutsch bei Serversprache " + server)
	Languages.apply("de")
	_equal(QuestionBank.localized(message, "en")["question"], q["question"], "Deutsch bleibt Deutsch")
	for file: String in ["pl/content/wissensabfrage.json", "pl/content", "pl/language.json", "pl", "sk/language.json", "sk", ""]:
		DirAccess.remove_absolute(FOLDER.path_join(file))
	Languages.read_folders([Languages.FOLDER])
	_done += 1


func _write(file: String, data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER.path_join(file).get_base_dir())
	FileAccess.open(FOLDER.path_join(file), FileAccess.WRITE).store_string(JSON.stringify(data))


func _test_numbers() -> void:
	for row: Array in [["sch-002", 1912.0, "1912", "1912"], ["neu-346", 800.0, "800", "800"],
			["neu-078", 1306.0, "1.306", "1,306"], ["neu-088", 1538.0, "1.538 °C", "1,538 °C"], ["sch-005", 384400.0, "384.400 km", "384,400 km"],
			["neu-371", 96.0, "96 %", "96%"], ["sch-006", 83.5, "83,5 Mio.", "83.5 million"], ["neu-364", 7.3, "7,3 m", "7.3 m"]]:
		var message := _message(QuestionBank.find(row[0]))
		for i in 2:
			Languages.apply(LANGUAGES[i])
			_equal(QuestionBank.format_answer(QuestionBank.localized(message, "de"), row[1]), row[2 + i], "Zahl in " + LANGUAGES[i])
	_test_years()
	_done += 1


## Jede Frage nach einem Jahr zeigt alle Zahlen ohne Tausenderpunkt: Regler, Enden, Schätzung an der Figur.
func _test_years() -> void:
	var asks_year := RegEx.create_from_string("(?i)welche[ms] jahr|^wann ")
	var hud: QuizHud = _game._hud
	var years := 0
	for q: Dictionary in _all():
		if q["type"] != "estimate" or asks_year.search(q["question"]) == null:
			continue
		years += 1
		for language: String in LANGUAGES:
			Languages.apply(language)
			var data := QuestionBank.localized(_message(q), "de")
			hud.show_question(data, true, "")
			_equal([hud._min_label.text, hud._max_label.text], [str(int(q["min"])), str(int(q["max"]))], "Regler-Enden von " + q["id"])
			_check(hud._value_label.text.is_valid_int(), "Regler von %s: %s" % [q["id"], hud._value_label.text])
			_equal(QuestionBank.format_guess(data, q["answer"]), str(int(q["answer"])), "Jahreszahl von " + q["id"])
	_check(years >= 12, "nur %d Fragen nach einem Jahr" % years)


## Stärke mittel: 55 % wissen es, der Rest rät (Auswahlfrage also 55 % + 45 % / 4), in jeder Sprache.
func _test_bots() -> void:
	var choice: Array = _all().filter(func(q: Dictionary) -> bool: return q["type"] == "choice")
	var estimate: Array = _all().filter(func(q: Dictionary) -> bool: return q["type"] == "estimate")
	for language: String in LANGUAGES:
		Languages.apply(language)
		var right := 0
		var near := 0
		for i in BOT_ROUNDS:
			right += int(_bot_answer(choice[i % choice.size()]) == _game._correct_index)
			var q: Dictionary = estimate[i % estimate.size()]
			near += int(QuestionBank.distance(q, _bot_answer(q), q["answer"]) < 0.1)
		print("Bots (%s): %.1f %% richtig, %.1f %% nah dran" % [language, 100.0 * right / BOT_ROUNDS, 100.0 * near / BOT_ROUNDS])
		_check(absf(float(right) / BOT_ROUNDS - 0.6625) < 0.05, "Trefferquote bei Auswahlfragen (%s): %d" % [language, right])
		_check(float(near) / BOT_ROUNDS > 0.55 and float(near) / BOT_ROUNDS < 0.72, "Trefferquote bei Schätzfragen (%s): %d" % [language, near])
	_done += 1


func _bot_answer(q: Dictionary) -> float:
	_game._questions = [q]
	_game._number = 0
	_game._ask_next()
	_game._bot_timer = 0.0
	_game._bot_tick(0.1)
	return _game._answers[_game.local_id()]


## Keine englische Frage oder Antwort braucht mehr Platz als die längste deutsche.
func _test_fits() -> void:
	var hud: QuizHud = _game._hud
	var most := {} # Sprache -> [Höhe der Frage, Höhe eines Knopfs, Breite der Schätzung]
	for language: String in LANGUAGES:
		Languages.apply(language)
		most[language] = [0.0, 0.0, 0.0]
		for q: Dictionary in _all():
			var data := QuestionBank.localized(_message(q), "de")
			hud.show_question(data, true, "")
			hud.show_reveal(data, { "correct": _game._correct_index if q["type"] == "choice" else q["answer"] },
					[{ "name": "Alexandra-Marie W", "value": 0.0 if q["type"] == "choice" else q["answer"], "color": Color.WHITE }], "")
			for i in 2: # umbrochene Knöpfe finden ihre Höhe erst im zweiten Bild
				await get_tree().process_frame
			var sizes := [hud._question_panel.size.y, hud._choice_buttons.map(func(b: Button) -> float: return b.size.y).max(),
					maxf(hud._min_label.size.x, hud._max_label.size.x) if q["type"] == "estimate" else 0.0]
			for i in 3:
				if language != "de" and sizes[i] > most["de"][i]:
					_check(false, "%s braucht zu viel Platz (%s statt höchstens %s): %s" % [q["id"], sizes, most["de"], data["question"]])
				most[language][i] = maxf(most[language][i], sizes[i])
	print("Größter Platzbedarf: %s" % most)
	_check(most["de"].min() > 0.0 and most["en"].min() > 0.0, "nichts gemessen")
	_done += 1
