extends Node
## Test von Spelling Bee auf einem Server mit englischer Serversprache, ohne Fenster:
##   godot --headless --path . res://tools/spelling_bee_englisch_test.tscn
## Wörter und Aufnahmen passen zusammen, Vergleich, Anzeigen und Bots; danach ist Deutsch wieder wie vorher.
## Über das echte Netz: tools/spelling_bee_lauf.sh. Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/spelling_bee/spelling_bee.tscn")
const Info := preload("res://minigames/spelling_bee/info.tres")
const CmdLine := preload("res://core/cmdline.gd")
const Rules := preload("res://minigames/spelling_bee/rules.gd")
const WordList := preload("res://minigames/spelling_bee/word_list.gd")
const WordAudio := preload("res://minigames/spelling_bee/word_audio.gd")
const ME := 1 # eigene ID ohne Verbindung
const IDS: Array[int] = [1, 2]
const MIN_PER_LEVEL := 100
const SPEED := 5.0

var _game: Node3D # ohne Typ Minigame, der Test greift auf Inneres des Spiels zu
var _failed := 0
var _checks := 0


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST # Host ohne Netzwerk
	GameManager.set_process(false)
	for id in IDS:
		NetworkManager.players[id] = { "name": "S%d" % id, "color": id, "ready": true, "order": id }
	PartyTheme.install()
	_test_content()
	_test_comparison()
	_test_letters()
	_test_rules_text()
	for language: String in ["de", "en"]:
		Languages.apply(language)
		await _test_round(language)
	Languages.apply("de")
	await _test_bots()
	await _test_symbols()
	await _test_symbol_texts()
	await _test_german()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


# --- Wörter und Aufnahmen ----------------------------------------------------------

func _test_content() -> void:
	_check(Info.has_content_in("en"), "auf Englisch gesperrt")
	var levels: Dictionary = LanguageContent.read("en", "spelling_bee")["words"]
	WordList.use(levels)
	WordAudio.use(LanguageContent.path("en", "spelling_bee.bin"))
	_check(WordAudio.available(), "keine englischen Aufnahmen")
	var all: Array[String] = []
	for level in range(1, Rules.LEVELS + 1):
		var words := WordList.words(level)
		_check(words.size() == levels[str(level)].size(), "Stufe %d: übergangene Wörter" % level)
		_check(words.size() >= MIN_PER_LEVEL, "Stufe %d hat nur %d Wörter" % [level, words.size()])
		all.append_array(words)
		for i in words.size() + 3:
			_check(words.has(WordList.pick(level, WordList.MIN_SPOKEN_LENGTH)), "Stufe %d: fremdes Wort gezogen" % level)
	var plain := RegEx.create_from_string("^[a-z]{%d,}$" % WordList.MIN_SPOKEN_LENGTH)
	for word in all:
		_check(plain.search(word) != null, "nur Kleinbuchstaben a bis z, mindestens vier: " + word)
		var length := WordAudio.length(word)
		_check(length > 0.2 and length < 4.0, "Länge von %s: %f" % [word, length])
	_check(_mismatch(all, WordAudio._index).is_empty(), "Wörter und Aufnahmen: %s" % [_mismatch(all, WordAudio._index)])
	# Gegenprobe: fehlende, überzählige und doppelte fallen auf
	var index := WordAudio._index.duplicate()
	index.erase(all[7])
	index["nosuchword"] = [0, 0]
	_check(_mismatch(all + ([all[3]] as Array[String]), index) == [all[3], all[7], "nosuchword"],
			"Gegenprobe: %s" % [_mismatch(all + ([all[3]] as Array[String]), index)])


## Was nicht genau einmal in der Liste und einmal bei den Aufnahmen steht.
func _mismatch(words: Array[String], index: Dictionary) -> Array:
	var wrong := {}
	for word in words:
		if words.count(word) != 1 or not index.has(word):
			wrong[word] = true
	for word: String in index:
		if not words.has(word):
			wrong[word] = true
	return wrong.keys()


# --- Vergleich --------------------------------------------------------------------

func _test_comparison() -> void:
	for typed: String in ["rhythm", "Rhythm", "RHYTHM", "rHYTHm"]:
		_check(Rules.is_correct(typed, "rhythm", false), typed + " gilt auf Englisch nicht")
	for typed: String in ["", "rhytm", "rhythms", "rhythm-", "rythm", "rhythn"]:
		_check(not Rules.is_correct(typed, "rhythm", false), "„%s“ gilt auf Englisch" % typed)
	_check(not Rules.is_correct("hund", "Hund") and Rules.is_correct("Hund", "Hund"), "auf Deutsch zählt Groß/klein nicht mehr")


## Groß/klein zählt nur mit deutschen Wörtern (_test_comparison): Regeln und Ladetipp sagen das dazu.
func _test_rules_text() -> void:
	const LoadingClip := preload("res://ui/loading_clip.gd")
	for row: Array in [["de", "groß", "auf deutschen servern"], ["en", "capitals", "on a german server"]]:
		Languages.apply(row[0])
		for german: String in [Info.description, Info.get_mutation("gleichzeitig").description, LoadingClip.load_tips()["modi"]["spelling_bee"]]:
			var text := Loc.t(german).to_lower()
			_check(row[0] == "de" or text != german.to_lower(), "nicht übersetzt: " + german)
			var at := text.find(row[1])
			var limit := text.find(row[2])
			_check(limit >= 0 and at > limit and not "." in text.substr(limit, at - limit), "%s, ohne Einschränkung: %s" % [row[0], text])
			_check(not "lower case" in text and not "kleinschreibung" in text, "alte Regel: " + text)
	Languages.apply("de")


## Sprachen mit eigenen Buchstaben („letters“ in der Datei).
func _test_letters() -> void:
	WordList.use({ "1": ["été", "rue"] })
	_check(WordList.words(1) == ["rue"], "ohne letters: %s" % [WordList.words(1)])
	WordList.use({ "1": ["été", "rue"] }, "é")
	_check(WordList.words(1) == ["été", "rue"] and Rules.clean("Été!1", "é") == "Été!", "mit letters: %s" % [WordList.words(1)])


# --- Ganze Runde --------------------------------------------------------------------

func _test_round(language: String) -> void:
	await _start("en")
	_check(_game._umlauts.get_child_count() == 0, "Umlautknöpfe auf Englisch")
	_check_widths()
	await _my_turn()
	var word: String = _game._word
	_check(WordAudio.has(word) and word == word.to_lower(), "kein englisches Wort: " + word)
	var hint := _shown(_game._hint_label)
	_check(hint == ("Hör gut zu – Groß und klein ist egal!" if language == "de" else "Listen carefully – capitals don't matter!"), "Hinweis: " + hint)
	await _until(func() -> bool: return _game._can_type())
	_check(_game._replay.visible and not _game._big_label.get_parsed_text().contains(word), "Wort wird gezeigt statt vorgelesen")
	# Groß geschrieben zählt und ist auf der Tafel grün
	for c in word.to_upper():
		await _press(KEY_A, c)
	await _press(KEY_ENTER)
	_check(_game._rules.alive.has(ME) and _game._answers[ME]["ok"], "%s zählt nicht für %s" % [word.to_upper(), word])
	_check(not _game._big_label.text.contains(_game.COLOR_BAD.to_html(false)), "richtige Buchstaben rot")
	# Ein Buchstabe zu viel: raus, der Hinweis redet nicht von Groß/klein
	await _my_turn()
	await _until(func() -> bool: return _game._can_type())
	word = _game._word
	for c in word + "s":
		await _press(KEY_A, c)
	await _press(KEY_ENTER)
	_check(not _game._rules.alive.has(ME), "falsches Wort zählt")
	hint = _shown(_game._hint_label)
	_check(hint == ("Richtig wäre:  " if language == "de" else "Correct spelling:  ") + word, "Lösung: " + hint)
	await _stop()


## Jedes Wort und jede Lösung passt auf die Tafel, auch in der eigenen Sprache des Spielers.
func _check_widths() -> void:
	var font: Font = _game._big_label.get_theme_font("normal_font")
	var hint_font: Font = _game._hint_label.get_theme_font("font")
	var room: float = _game._big_label.size.x
	_check(room > 500.0, "Tafel hat keine Breite")
	for level in range(1, Rules.LEVELS + 1):
		for word in WordList.words(level):
			_check(font.get_string_size(word.to_upper() + "_", HORIZONTAL_ALIGNMENT_LEFT, -1, 52).x < room, "zu breit: " + word)
			_check(hint_font.get_string_size(tr("Richtig wäre:  %s") % word, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x < room, "Lösung zu breit: " + word)


func _test_bots() -> void:
	await _start("en")
	CmdLine.get_args()["bot"] = ""
	CmdLine.get_args()["bot-fehler"] = "0"
	await _my_turn()
	await _until(func() -> bool: return _game._state == _game.State.RESULT)
	_check(_game._rules.alive.has(ME) and _game._answers[ME]["text"] == _game._word, "Bot tippt das englische Wort nicht")
	# Macht ein Bot einen Fehler, ist es auch auf Englisch einer (nicht nur Groß/klein)
	CmdLine.get_args()["bot-fehler"] = "100"
	for i in 200:
		_game._plan_bot()
		_check(not Rules.is_correct(_game._bot_plan, _game._word, false), "Fehler, der keiner ist: %s für %s" % [_game._bot_plan, _game._word])
	await _my_turn()
	await _until(func() -> bool: return _game._state == _game.State.RESULT)
	_check(not _game._rules.alive.has(ME), "Bot mit Fehler bleibt dabei")
	for flag: String in ["bot", "bot-fehler"]:
		CmdLine.get_args().erase(flag)
	await _stop()


## Zeichensalat: dieselben Zeichen wie auf Deutsch. Den Hinweis liest jeder in seiner Sprache.
func _test_symbols() -> void:
	const HINT := "Tipp die Zeichen, dann Enter"
	await _start("en", "zeichensalat")
	await _my_turn()
	_check(_shown(_game._hint_label) == "Merk dir die Zeichen – jedes einzelne!" and not _game._spoken(_game._word), "Zeichensalat auf Englisch")
	await _until(func() -> bool: return _game._can_type())
	_check(_shown(_game._hint_label) == HINT, "Hinweis beim Tippen: " + _shown(_game._hint_label))
	for code: String in Languages.choices():
		Languages.apply(code)
		_check(code == Languages.ORIGINAL or Loc.t(HINT) != HINT, code + ": Hinweis nicht übersetzt")
	Languages.apply("de")
	await _stop()


## Kein Text im Zeichensalat spricht von einem Wort, mit echten Wörtern bleibt alles beim Alten: Kopfzeile und Auflösung der
## Probe, Auflösung für Zuschauer, Hinweis nach einem Fehler, Steuerung im Ladescreen.
func _test_symbol_texts() -> void:
	const TEXTS := {
		"zeichensalat": {
			"de": ["Probezeichen", "Die Zeichen waren:  ", "Richtig wäre:  ", "Tastatur: Zeichen tippen\nEnter: abschicken"],
			"en": ["Practice symbols", "The symbols were:  ", "Correct symbols:  ", "Keyboard: type the symbols\nEnter: submit"],
		},
		"": {
			"de": ["Probewort", "Das Wort war:  ", "Richtig wäre:  ", "Tastatur: Wort tippen\nEnter: abschicken"],
			"en": ["Practice word", "The word was:  ", "Correct spelling:  ", "Keyboard: type the word\nEnter: submit"],
		},
	}
	var info: MinigameInfo = load("res://minigames/spelling_bee/info.tres")
	for mode: String in TEXTS:
		for code: String in TEXTS[mode]:
			var want: Array = TEXTS[mode][code]
			Languages.apply(code)
			await _start("en", mode)
			var word: String = _game._pick_word(1)
			var ids: Array = _game.players.duplicate()
			_game._on_turn({ "turn": 90, "active": ids, "word": word, "practice": true, "round": 0, "rounds": 6, "level": 1, "final": 0 })
			_check(_shown(_game._status_label) == want[0], "%s/%s Kopfzeile: %s" % [mode, code, _shown(_game._status_label)])
			_game._show_practice_result({})
			_check(_shown(_game._hint_label) == want[1] + word, "%s/%s nach der Probe: %s" % [mode, code, _shown(_game._hint_label)])
			_game._active.assign(ids.filter(func(id: int) -> bool: return id != ME)) # man selbst schaut zu
			_game._hint_label.text = ""
			_game._together = true
			_game._show_together_result({}, [])
			_check(_game._watching_all() and _shown(_game._hint_label) == want[1] + word, "%s/%s Zuschauer: %s" % [mode, code, _shown(_game._hint_label)])
			_game._show_result({}, [_game._shown_player()])
			_check(_shown(_game._hint_label) == want[2] + word, "%s/%s nach einem Fehler: %s" % [mode, code, _shown(_game._hint_label)])
			var mutation := info.get_mutation(mode)
			var controls := Loc.t(mutation.controls if mutation and mutation.controls != "" else info.controls)
			_check(controls == want[3], "%s/%s Steuerung: %s" % [mode, code, controls])
			await _stop()
	Languages.apply("de")


## Nach einer englischen Runde ist Deutsch wieder wie immer. Eine Sprache ohne Inhalt spielt deutsch.
func _test_german() -> void:
	for language: String in ["de", "nl"]:
		await _start("en")
		await _stop()
		await _start(language)
		_check(WordList.words(1).has("Aal") and WordAudio.has("Schmetterling") and not WordAudio.has("butterfly"), language + ": Wörter nicht deutsch")
		_check(_game._umlauts.get_child_count() == 7, language + ": Umlautknöpfe fehlen")
		await _my_turn()
		_check(WordAudio.has(_game._word), language + ": ohne Aufnahme: " + _game._word)
		_check(_shown(_game._hint_label) == "Hör gut zu – Nomen schreibt man groß!", language + ": Hinweis")
		await _until(func() -> bool: return _game._can_type())
		var word: String = _game._word
		for c in (word.to_upper() if word != word.to_upper() else word.to_lower()):
			await _press(KEY_A, c)
		await _press(KEY_ENTER)
		_check(not _game._rules.alive.has(ME) and _game._hint_label.text.contains("Groß/klein zählt"), language + ": Groß/klein zählt nicht")
		await _stop()


# --- Hilfen -----------------------------------------------------------------------

func _start(language: String, mutation := "") -> void:
	GameManager.server_language = language
	_game = GameScene.instantiate()
	add_child(_game)
	_game.info = Info
	_game.players.assign(IDS)
	_game.mutation = mutation
	_game.setup(_game.players, [])
	await get_tree().process_frame
	await get_tree().process_frame
	GameManager.phase = GameManager.Phase.PLAYING
	Engine.time_scale = SPEED
	# Höchstens 1/12 s Spielzeit je Bild statt 2/3 s: Im Bild, in dem ein Zug beginnt, zählt die Anzeige dessen Dauer schon mit, der
	# Server noch nicht. War das Bild lang, tippte der Test früher, als der Server Antworten annimmt (0,3 s Spielraum), und sie zählten nicht.
	Engine.max_physics_steps_per_frame = 1
	_game.start()


func _stop() -> void:
	Engine.time_scale = 1.0
	Engine.max_physics_steps_per_frame = 8
	GameManager.phase = GameManager.Phase.LOBBY
	GameManager.server_language = "de"
	_game.queue_free()
	await get_tree().process_frame


## Höchstens 100 s Spielzeit (20 s bei vollem Tempo), nicht nach der Uhr: Auf vollem Rechner läuft das Spiel langsamer.
func _until(condition: Callable) -> void:
	var left := 20.0 * SPEED
	while not condition.call():
		if left <= 0.0:
			_check(false, "Zeit abgelaufen beim Warten")
			return
		await get_tree().process_frame
		left -= get_process_delta_time()


## Wartet auf den nächsten eigenen Zug; der andere antwortet bis dahin richtig.
func _my_turn() -> void:
	var turn: int = _game._turn
	await _until(func() -> bool:
		if _game._server_state == _game.State.TYPE and _game._active == ([2] as Array[int]) and not _game._answers.has(2):
			_game._answers[2] = { "text": _game._word, "ok": true, "entered": true, "ms": 0 }
			_game._resolve_if_complete()
		return _game._turn > turn and _game._active.has(ME) and _game._state in [_game.State.LEAD, _game.State.SHOW])


## Was wirklich im Bild steht: Feste Texte übersetzt Godot erst beim Zeichnen.
func _shown(label: Label) -> String:
	return label.tr(label.text)


func _press(key: Key, letter := "") -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.unicode = letter.unicode_at(0) if pressed and letter != "" else 0
		event.pressed = pressed
		Input.parse_input_event(event)
	await get_tree().process_frame


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)
