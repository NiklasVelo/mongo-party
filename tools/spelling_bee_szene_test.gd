extends Node
## Test von Spelling Bee in der echten Szene, ohne Fenster (als Szene, weil das Spiel die
## Autoloads braucht):
##   godot --headless --path . res://tools/spelling_bee_szene_test.tscn
## Tippt mit echten Tastendrücken und spielt eine Runde zu Ende. Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/spelling_bee/spelling_bee.tscn")
const CmdLine := preload("res://core/cmdline.gd")
const ME := 1 # eigene ID ohne Verbindung
const IDS: Array[int] = [1, 2, 3]
const SPEED := 5.0

var _game: Node3D # ohne Typ Minigame, der Test greift auf Inneres des Spiels zu
var _failed := 0
var _checks := 0
var _ranking = null


func _ready() -> void:
	# Host ohne Netzwerk: Eingaben landen direkt beim „Server“
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.set_process(false)
	for id in IDS:
		NetworkManager.players[id] = { "name": "S%d" % id, "color": id, "ready": true, "order": id }
	await _test_typing()
	await _test_too_slow()
	await _test_leaving()
	await _test_survivors()
	await _test_together()
	await _test_together_no_enter()
	await _test_together_watching()
	await _test_together_leaving()
	await _test_together_alone()
	await _test_swabian()
	await _test_symbols()
	await _test_early_answers()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


# --- Tests ------------------------------------------------------------------------

func _test_typing() -> void:
	await _start(IDS)
	_check_layout()
	await _my_turn()
	var word: String = _game._word
	# Solange das Wort zu sehen ist, geht nichts
	await _press(KEY_A, "a")
	_check(_text() == "", "Tippen geht, solange das Wort noch zu sehen ist")
	_game._rpc_submit(_game._turn, word)
	_check(_game._answers.is_empty(), "Server nimmt die Antwort zu früh an")
	# Das Wort wird vorgelesen, nicht angezeigt
	await _until(func() -> bool: return _game._state == _game.State.SHOW)
	_check(not _shown().contains(word), "Wort wird angezeigt statt vorgelesen")
	_check(_game._voice.playing and _game._voice.stream != null, "Wort wird nicht vorgelesen")
	await _until(func() -> bool: return _game._can_type())
	_check(not _shown().contains(word), "Wort beim Tippen noch zu sehen")
	_check(_game._replay.visible, "Knopf zum nochmal Hören fehlt")
	_check(_letter_buttons() == "äöüßÄÖÜ", "Umlautknöpfe: „%s“" % _letter_buttons())
	_check(_game._hint_label.text == "Tipp das Wort, dann Enter", "Hinweis beim Tippen: " + _game._hint_label.text)
	_game._voice.stop()
	await _press(KEY_SPACE, " ")
	_check(_game._voice.playing, "Leertaste liest das Wort nicht noch einmal vor")
	_game._voice.stop()
	_game._replay.pressed.emit()
	_check(_game._voice.playing, "Knopf liest das Wort nicht noch einmal vor")
	# Tippen und löschen
	for c: String in ["q", "Ä", "ß"]:
		await _press(KEY_Q, c)
	_check(_text() == "qÄß" and _shown().contains("qÄß"), "getippt: „%s“" % _text())
	await _press(KEY_SPACE, " ")
	await _press(KEY_1, "1")
	_check(_text() == "qÄß", "Leerzeichen oder Ziffer angenommen")
	for i in 5:
		await _press(KEY_BACKSPACE)
	_check(_text() == "", "Löschen geht nicht")
	await _press(KEY_ENTER)
	_check(_game._answers.is_empty() and _game._can_type(), "leere Eingabe abgeschickt")
	# Einfügen geht nicht
	DisplayServer.clipboard_set(word)
	await _press(KEY_V, "v", true)
	await _press(KEY_INSERT, "", false, true)
	_check(_text() == "", "Einfügen geht: „%s“" % _text())
	_check(get_viewport().gui_get_focus_owner() == null, "ein Feld hat den Fokus")
	# AltGr (Strg+Alt) für Umlaute auf fremden Tastaturen; Pausenmenü sperrt das Tippen
	await _press(KEY_Q, "ä", true, false, true)
	_check(_text() == "ä", "AltGr-Umlaut geht nicht")
	await _press(KEY_BACKSPACE)
	GameManager.local_menu_open = true
	await _press(KEY_A, "a")
	GameManager.local_menu_open = false
	_check(_text() == "", "Tippen trotz Pausenmenü")
	# Richtig, in der Schreibung des Worts (Groß/klein zählt)
	for c in word:
		await _press(KEY_A, c)
	await _press(KEY_ENTER)
	_check(_game._rules.alive.has(ME) and _game._answers[ME]["ok"], "richtiges Wort nicht erkannt")
	_game._rpc_submit(_game._turn, "falsch")
	_check(_game._answers[ME]["ok"], "zweite Antwort überschreibt die erste")
	await _press(KEY_A, "a")
	_check(_text() == word, "Tippen nach dem Abschicken")
	# Wenn andere dran sind, kann man weder tippen noch antworten
	await _until(func() -> bool: return _game._state == _game.State.TYPE and not _game._active.has(ME))
	await _press(KEY_A, "a")
	_game._rpc_submit(_game._turn, _game._word)
	_check(_text() == "" and _game._answers.is_empty(), "fremder Zug nimmt meine Antwort an")
	# Zuschauer sehen, was der Spieler tippt
	var other: int = _game._active[0]
	_game._on_typed(other, "Abc")
	_check(_shown().contains("Abc"), "Zuschauer sehen nichts")
	_answer(other, _game._word)
	# Falsch getippt: raus
	await _my_turn()
	await _until(func() -> bool: return _game._can_type())
	# Nur die Groß-/Kleinschreibung falsch: auch raus, mit Hinweis
	var wrong: String = _game._word.to_upper() if _game._word != _game._word.to_upper() else _game._word.to_lower()
	for c in wrong:
		await _press(KEY_A, c)
	await _press(KEY_ENTER)
	_check(not _game._rules.alive.has(ME) and _game._out.has(ME), "falsche Groß-/Kleinschreibung wirft nicht raus")
	_check(_game._hint_label.text.contains(_game._word) and _game._hint_label.text.contains("Groß"), "Hinweis auf Groß/klein fehlt: " + _game._hint_label.text)
	await _stop()


func _test_too_slow() -> void:
	# Wer fertig getippt, aber Enter vergessen hat, kommt durch; wer nichts tippt, fliegt raus
	await _start([ME, 2] as Array[int])
	await _my_turn()
	await _until(func() -> bool: return _game._can_type())
	for c: String in _game._word:
		await _press(KEY_A, c)
	await _until(func() -> bool: return _game._state == _game.State.RESULT)
	_check(_game._rules.alive.has(ME), "ohne Enter fertig getippt: trotzdem raus")
	await _my_turn()
	await _until(func() -> bool: return _game._state == _game.State.RESULT)
	_check(not _game._rules.alive.has(ME) and _shown().contains("langsam"), "zu langsam, aber noch dabei")
	await _stop()


func _test_leaving() -> void:
	await _start(IDS)
	await _until(func() -> bool: return _game._state == _game.State.TYPE)
	_game.on_player_left(_game._active[0])
	var turn: int = _game._turn
	await _until(func() -> bool: return _game._turn > turn)
	_check(_game._rules.alive.size() == 2, "wer geht, muss raus sein")
	_game.on_player_left(_game._active[0])
	await _until(func() -> bool: return _ranking != null)
	_check(_ranking[0].size() == 1, "der Letzte gewinnt: %s" % [_ranking])
	await _stop()


## Drei Spieler, alle machen alles richtig: nach der schwierigsten Stufe gewinnen alle.
func _test_survivors() -> void:
	await _start([2, 3] as Array[int]) # ME schaut nur zu
	var levels := []
	while _ranking == null:
		await get_tree().process_frame
		if _game._server_state == _game.State.TYPE:
			levels.append(_game._rules.level())
			_answer(_game._active[0], _game._word)
	_check(levels == [1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 6, 6, 6, 6], "Ablauf der Stufen: %s" % [levels])
	_check(_ranking.size() == 1 and _ranking[0].size() == 2, "beide gewinnen: %s" % [_ranking])
	await _stop()


# --- Mutation „Schwäbisch“ ----------------------------------------------------------

func _test_swabian() -> void:
	var mutation: MutationInfo = load("res://minigames/spelling_bee/info.tres").get_mutation("schwaebisch")
	_check(mutation != null, "Mutation Schwäbisch nicht angemeldet")
	var WordList := preload("res://minigames/spelling_bee/word_list.gd")
	var total := 0
	for level in range(1, 7):
		var words: Array[String] = WordList.swabian_words(level)
		total += words.size()
		for w in words:
			_check(WordList.meaning(w) != "", "keine Bedeutung: " + w)
	_check(total >= 150, "nur %d schwäbische Wörter" % total)
	await _start(IDS, "schwaebisch")
	await _my_turn()
	var word: String = _game._word
	_check(WordList.meaning(word) != "", "kein schwäbisches Wort: " + word)
	await _until(func() -> bool: return _game._state == _game.State.SHOW)
	_check(_shown().contains(word) and _shown().contains(WordList.meaning(word)), "Wort/Bedeutung nicht zu sehen: " + _shown())
	_check(not _game._voice.playing, "schwäbisches Wort wird vorgelesen")
	await _until(func() -> bool: return _game._can_type())
	_check(not _game._replay.visible, "Knopf zum Hören bei Schwäbisch")
	_check(_letter_buttons() == "äöüßÄÖÜ", "Umlautknöpfe bei Schwäbisch: „%s“" % _letter_buttons())
	_check(_game._hint_label.text == "Tipp das Wort, dann Enter", "Hinweis bei Schwäbisch: " + _game._hint_label.text)
	await _type_word()
	await _press(KEY_ENTER)
	await get_tree().create_timer(0.3).timeout
	_check(_game._rules.alive.has(ME), "richtig abgetipptes schwäbisches Wort zählt nicht")
	await _stop()


# --- Mutation „Zeichensalat“ -------------------------------------------------------------

func _test_symbols() -> void:
	var Rules := preload("res://minigames/spelling_bee/rules.gd")
	_check(load("res://minigames/spelling_bee/info.tres").get_mutation("zeichensalat") != null, "Zeichensalat nicht angemeldet")
	var rng := RandomNumberGenerator.new()
	for level in range(1, 7):
		var salad := Rules.symbol_salad(level, rng)
		_check(salad.length() == Rules.SYMBOL_LENGTHS[level], "Länge Stufe %d: %s" % [level, salad])
		_check(Rules.clean(salad) == salad, "Server würde Zeichen streichen: " + salad)
		for c in salad:
			_check(Rules.SYMBOLS.contains(c), "kein Sonderzeichen: " + c)
	await _start(IDS, "zeichensalat")
	await _my_turn()
	var word: String = _game._word
	await _until(func() -> bool: return _game._state == _game.State.SHOW)
	_check(_shown().contains(word), "Zeichensalat nicht zu sehen: %s / %s" % [word, _shown()])
	_check(not _game._voice.playing, "Zeichensalat wird vorgelesen")
	_check(word.length() == 2, "erste Folge: " + word)
	await _until(func() -> bool: return _game._can_type())
	_check(_letter_buttons() == "", "Umlautknöpfe beim Zeichensalat: " + _letter_buttons())
	_check(_game._hint_label.text == "Tipp die Zeichen, dann Enter", "Hinweis beim Zeichensalat: " + _game._hint_label.text)
	# Jedes Zeichen lässt sich tippen, steht genau so da und zählt: beim Tippen, im Ergebnis und in der Tafel für Zuschauer
	_game._left = 1000.0
	_game._timer = 1000.0
	var font: Font = _game._big_label.get_theme_font("normal_font")
	for c in Rules.SYMBOLS:
		await _press(KEY_7, c, c in "{[]}@\\|", false, c in "{[]}@\\|") # AltGr kommt unter Windows als Strg+Alt
		_check(_text() == c and _shown() == c + "_", "Zeichen %s: getippt „%s“, zu sehen „%s“" % [c, _text(), _shown()])
		_check(font.has_char(c.unicode_at(0)), "Schrift kann „%s“ nicht" % c)
		await _press(KEY_BACKSPACE)
	for text: String in [Rules.SYMBOLS, "[b]x[/b]", "[lb][", "]][["]:
		_game._set_big(_game._marked(text, text))
		_check(_shown() == text, "Ergebnis zeigt „%s“ statt „%s“" % [_shown(), text])
		_game._typed[ME] = text
		for marked: bool in [true, false]:
			_game._set_big(_game._typing_table(marked))
			_check(_shown().contains(":  " + text), "Zuschauer sehen „%s“ statt „%s“" % [_shown(), text])
		_game._show_typed()
		_check(_shown() == text + "_", "Tafel zeigt „%s“ statt „%s“" % [_shown(), text])
		_game._word = text
		_check(_game._correction("") == "Richtig wäre:  " + text, "Hinweis: " + _game._correction(""))
	_game._word = word
	_game._typed.erase(ME)
	# Ein Fehler des Bots ist auch hier immer einer (Groß/klein gibt es bei Zeichen nicht)
	CmdLine.get_args()["bot-fehler"] = "100"
	for i in 200:
		_game._plan_bot()
		_check(_game._bot_plan != word, "Bot-Fehler, der keiner ist: " + word)
	CmdLine.get_args().erase("bot-fehler")
	await _type_word()
	_check(_text() == word, "getippt: %s statt %s" % [_text(), word])
	await _press(KEY_ENTER)
	await get_tree().create_timer(0.3).timeout
	_check(_game._rules.alive.has(ME), "richtig getippter Zeichensalat zählt nicht")
	await _stop()


# --- Mutation „Alle gleichzeitig“ ----------------------------------------------------

func _test_together() -> void:
	var mutation: MutationInfo = load("res://minigames/spelling_bee/info.tres").get_mutation("gleichzeitig")
	_check(mutation != null and mutation.chance == 20 and mutation.min_players == 2, "Mutation falsch angemeldet")
	await _start(IDS, "gleichzeitig")
	_check_layout()
	await _until(func() -> bool: return _game._can_type())
	_check(_game._active.size() == 3, "nicht alle tippen zusammen")
	# Was andere tippen, sieht man nicht, und der Server schickt es auch nicht herum
	_game._on_typed(2, "Geheim")
	_check(not _shown().contains("Geheim"), "fremdes Tippen ist zu sehen")
	_game._rules.alive.erase(3) # nur kurz, für die Empfänger-Liste
	GameManager._viewers.assign([2, 3])
	_check(_game._typing_readers() == [3], "Tippen geht an: %s" % [_game._typing_readers()])
	_game._rules.alive.append(3)
	_check(_game._typing_readers().is_empty(), "Mitspieler bekommen fremdes Tippen")
	GameManager._viewers.clear()
	# Fertig sein ist zu sehen, ob es richtig war nicht
	_game._on_done(2)
	_check(_tag(2).contains("fertig") and not _tag(3).contains("fertig"), "„fertig“ fehlt")
	# Ich bin Letzter, alle richtig: ich fliege
	_answer(2, _game._word)
	_answer(3, _game._word)
	await get_tree().create_timer(0.5).timeout
	await _type_word()
	await _press(KEY_ENTER)
	_check(_game._rules.alive.size() == 2 and not _game._rules.alive.has(ME), "der Letzte fliegt nicht")
	_check(_game._title_label.text == "Du bist raus!" and _game._hint_label.text.contains("langsam"), "Ergebnis unklar")
	_check(not _tag(2).contains("fertig"), "„fertig“ bleibt stehen")
	# Die beiden anderen: einer falsch, der andere gewinnt, obwohl er Letzter ist
	await _until(func() -> bool: return _game._turn == 2 and _game._server_state == _game.State.TYPE)
	_answer(2, "falsch")
	_answer(3, _game._word)
	await _until(func() -> bool: return _ranking != null)
	_check(_ranking == [[3], [2], [ME]], "Rangliste: %s" % [_ranking])
	await _stop()


## Bei Zeitablauf richtig ohne Enter: zählt als richtig, aber nach allen mit Enter.
func _test_together_no_enter() -> void:
	await _start([ME, 2] as Array[int], "gleichzeitig")
	await _until(func() -> bool: return _game._can_type())
	await _type_word()
	await get_tree().create_timer(1.0).timeout
	_answer(2, _game._word) # später fertig, aber mit Enter
	await _until(func() -> bool: return _game._state == _game.State.RESULT)
	_check(_game._answers[ME]["ok"] and not _game._answers[ME]["entered"], "ohne Enter nicht als richtig gezählt")
	_check(_game._answers[ME]["ms"] < _game._answers[2]["ms"], "Zeitpunkt des fertigen Worts fehlt")
	_check(_game._rules.alive == [2], "ohne Enter fliegt nicht")
	await _stop()


## Wer raus ist (hier: Zuschauer), liest bei allen mit; acht Zeilen passen auf die Tafel.
func _test_together_watching() -> void:
	for id in range(4, 9):
		NetworkManager.players[id] = { "name": "Wwwwwwwwwwwwwww%d" % id, "color": id % 8, "ready": true, "order": id }
	await _start([2, 3, 4, 5, 6, 7, 8] as Array[int], "gleichzeitig")
	await _until(func() -> bool: return _game._state == _game.State.TYPE)
	for id in range(2, 9):
		_game._on_typed(id, "Geschwindigkeitsabcde")
	_game._on_typed(8, "Letzter")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(_shown().contains("Geschwindigkeitsabcde") and _shown().contains("Letzter"), "Zuschauer lesen nicht mit")
	_check(_game._big_label.get_content_height() <= _game._big_label.size.y, "Mitlesen zu hoch: %d > %d" % [
			_game._big_label.get_content_height(), _game._big_label.size.y])
	_check_layout()
	# Alle falsch oder zu langsam: alle raus, geteilter Sieg
	_answer(2, "falsch")
	await _until(func() -> bool: return _ranking != null)
	_check(_ranking.size() == 1 and _ranking[0].size() == 7, "Sieg nicht geteilt: %s" % [_ranking])
	await _stop()
	for id in range(4, 9):
		NetworkManager.players.erase(id)


func _test_together_leaving() -> void:
	await _start(IDS, "gleichzeitig")
	await _until(func() -> bool: return _game._can_type())
	# Wer schon fertig war und geht, zählt nicht mehr; der Zug endet, sobald alle anderen fertig sind
	_answer(2, _game._word)
	await get_tree().create_timer(0.5).timeout
	_answer(ME, _game._word)
	_game.on_player_left(3)
	_check(_game._state == _game.State.RESULT and _game._rules.alive == [2], "Zug hängt nach dem Abbruch")
	await _until(func() -> bool: return _ranking != null)
	_check(_ranking[0] == [2], "Sieger nach Abbruch: %s" % [_ranking])
	await _stop()
	# Alle Gegner gehen mitten im Zug: sofort gewonnen
	await _start([ME, 2] as Array[int], "gleichzeitig")
	await _until(func() -> bool: return _game._can_type())
	_game.on_player_left(2)
	await _until(func() -> bool: return _ranking != null)
	_check(_game._turn == 1 and _ranking[0] == [ME], "Übriggebliebener gewinnt nicht sofort")
	await _stop()
	# Der Letzte geht auch noch
	await _start([2, 3] as Array[int], "gleichzeitig")
	await _until(func() -> bool: return _game._state == _game.State.TYPE)
	_game.on_player_left(2)
	_game.on_player_left(3)
	await _until(func() -> bool: return _ranking != null)
	await _stop()


func _test_together_alone() -> void:
	await _start([ME] as Array[int], "gleichzeitig")
	for i in 2:
		await _until(func() -> bool: return _game._can_type())
		await _type_word()
		await _press(KEY_ENTER)
		_check(_game._rules.alive == [ME], "allein rausgeflogen, obwohl richtig")
	await _until(func() -> bool: return _game._can_type())
	await _press(KEY_Q, "q")
	await _press(KEY_ENTER)
	await _until(func() -> bool: return _ranking != null)
	_check(_ranking == [[ME]] and _game._turn == 3, "allein falsch: %s" % [_ranking])
	await _stop()


func _type_word() -> void:
	for c: String in _game._word:
		await _press(KEY_A, c)


func _tag(id: int) -> String:
	return _game._characters[id].get_node("Model/NameTag").text


## Wann nimmt der Server eine Antwort an, wenn er selbst beim Vorlesen hängt? Der Rechner des Spielers läuft weiter, für ihn
## zählt also die Wanduhr: Ab dem Ende des Vorlesens muss jede Antwort gelten, mehr als EARLY davor keine.
func _test_early_answers() -> void:
	await _start([ME] as Array[int])
	Engine.time_scale = 1.0
	for hang: int in [0, 300, 500, 1000, -1]: # ms; -1: bis nach dem Ende des Vorlesens
		await _early_answer(hang)
	await _stop()


func _early_answer(hang: int) -> void:
	var turn: int = _game._turn
	var before := Time.get_ticks_msec() # der Zug begann nach before und spätestens bei begun
	while _game._turn == turn or _game._server_state != _game.State.SHOW:
		before = Time.get_ticks_msec()
		await get_tree().process_frame
	var begun := Time.get_ticks_msec()
	var listen := int((_game.Rules.LEAD + _game._speak_time(_game._word)) * 1000.0)
	await get_tree().create_timer(0.1).timeout
	OS.delay_msec(hang if hang >= 0 else listen + 200)
	var refused := 0 # so lange nach dem Ende des Vorlesens noch abgewiesen (ms)
	while true:
		var now := Time.get_ticks_msec()
		_game._rpc_submit(_game._turn, _game._word)
		if not _game._answers.is_empty():
			print("Hänger %5d ms, Vorlesen %d ms: angenommen ab %+d ms" % [hang, listen, now - begun - listen])
			_check(now - before - listen >= -320, "Hänger %d ms: Antwort %d ms zu früh angenommen" % [hang, begun + listen - now])
			break
		refused = maxi(refused, now - begun - listen)
		if refused > 5000:
			break
		await get_tree().process_frame
	_check(refused == 0, "Hänger %d ms: Antworten bis %d ms nach dem Vorlesen abgewiesen" % [hang, refused])


# --- Hilfen -----------------------------------------------------------------------

func _start(ids: Array[int], mutation := "") -> void:
	_ranking = null
	_game = GameScene.instantiate()
	add_child(_game)
	_game.players.assign(ids)
	_game.mutation = mutation
	_game.finished.connect(func(ranking: Array) -> void: _ranking = ranking)
	_game.setup(_game.players, [])
	await get_tree().process_frame
	await get_tree().process_frame
	GameManager.phase = GameManager.Phase.PLAYING
	Engine.time_scale = SPEED
	_game.start()


func _stop() -> void:
	Engine.time_scale = 1.0
	GameManager.phase = GameManager.Phase.LOBBY
	_game.queue_free()
	await get_tree().process_frame


func _until(condition: Callable) -> void:
	var deadline := Time.get_ticks_msec() + 20000
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			_check(false, "Zeit abgelaufen beim Warten")
			return
		await get_tree().process_frame


## Die Buchstaben, für die gerade ein Knopf zu sehen ist.
func _letter_buttons() -> String:
	var letters := ""
	for button: Button in _game._umlauts.get_children():
		if button.is_visible_in_tree():
			letters += button.text
	return letters


## Wartet auf den nächsten eigenen Zug; alle anderen antworten bis dahin richtig.
func _my_turn() -> void:
	var turn: int = _game._turn
	await _until(func() -> bool:
		if _game._server_state == _game.State.TYPE and not _game._active.has(ME) and not _game._active.is_empty():
			_answer(_game._active[0], _game._word)
		return _game._turn > turn and _game._active.has(ME) and _game._state in [_game.State.LEAD, _game.State.SHOW])


func _answer(id: int, text: String) -> void:
	_game._answers[id] = { "text": text, "ok": text == _game._word, "entered": true, "ms": Time.get_ticks_msec() }
	_game._resolve_if_complete()


## Nichts ragt aus dem Bild, nichts liegt übereinander, das längste Wort passt auf die Tafel.
func _check_layout() -> void:
	var screen := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	_game._umlauts.visible = true
	_game._time_bar.visible = true
	var board: Control = _game._title_label.get_parent().get_parent()
	for part: Control in [board, _game._umlauts, _game._replay, _game._status_label, _game._alive_label]:
		_check(screen.encloses(part.get_global_rect()), "ragt aus dem Bild: %s %s" % [part, part.get_global_rect()])
	_game._replay.visible = true
	_check(not board.get_global_rect().intersects(_game._umlauts.get_global_rect()), "Umlaut-Knöpfe auf der Tafel")
	_check(not _game._replay.get_global_rect().intersects(_game._umlauts.get_global_rect()), "Knöpfe liegen übereinander")
	_check(not board.get_global_rect().intersects(_game._replay.get_global_rect()), "Hörknopf auf der Tafel")
	_check(not board.get_global_rect().intersects(_game._status_label.get_global_rect()), "Statuszeile auf der Tafel")
	var font: Font = _game._big_label.get_theme_font("normal_font")
	var real_word: String = _game._word
	for c in "äöüßÄÖÜ_":
		_check(font.has_char(c.unicode_at(0)), "Schrift kann „%s“ nicht" % c)
	for word: String in _game.WordList.words(6):
		var width := font.get_string_size(word + "_", HORIZONTAL_ALIGNMENT_LEFT, -1, 52).x
		_check(width < _game._big_label.size.x, "zu breit für die Tafel: " + word)
		# Hinweis nach einem Fehler nur in der Groß-/Kleinschreibung
		var hint_font: Font = _game._hint_label.get_theme_font("font")
		_game._word = word
		var hint: String = _game._correction(word.to_lower())
		var hint_width := hint_font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		_check(hint_width < _game._big_label.size.x, "Hinweis zu breit für die Tafel: " + hint)
	_game._word = real_word
	_game._umlauts.visible = false
	_game._time_bar.visible = false


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _text() -> String:
	return _game._my_text()


func _shown() -> String:
	return _game._big_label.get_parsed_text()


func _press(key: Key, letter := "", ctrl := false, shift := false, alt := false) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.unicode = letter.unicode_at(0) if pressed and letter != "" else 0
		event.ctrl_pressed = ctrl
		event.shift_pressed = shift
		event.alt_pressed = alt
		event.pressed = pressed
		Input.parse_input_event(event)
	await get_tree().process_frame
	await get_tree().process_frame
