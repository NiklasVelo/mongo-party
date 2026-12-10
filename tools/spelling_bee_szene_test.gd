extends Node
## Test von Spelling Bee in der echten Szene, ohne Fenster (als Szene, weil das Spiel die
## Autoloads braucht):
##   godot --headless --path . res://tools/spelling_bee_szene_test.tscn
## Tippt mit echten Tastendrücken und spielt eine Runde zu Ende. Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/spelling_bee/spelling_bee.tscn")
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
	await _until(func() -> bool: return _game._can_type())
	_check(not _shown().contains(word), "Wort beim Tippen noch zu sehen")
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
	# Richtig, klein geschrieben
	for c in word.to_lower():
		await _press(KEY_A, c)
	await _press(KEY_ENTER)
	_check(_game._rules.alive.has(ME) and _game._answers[ME]["ok"], "richtiges Wort nicht erkannt")
	_game._rpc_submit(_game._turn, "falsch")
	_check(_game._answers[ME]["ok"], "zweite Antwort überschreibt die erste")
	await _press(KEY_A, "a")
	_check(_text().to_lower() == word.to_lower(), "Tippen nach dem Abschicken")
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
	await _press(KEY_Q, "q")
	await _press(KEY_ENTER)
	_check(not _game._rules.alive.has(ME) and _game._out.has(ME), "falsches Wort wirft nicht raus")
	_check(_shown().contains("q") and _game._hint_label.text.contains(_game._word), "richtiges Wort fehlt nach dem Fehler")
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


# --- Hilfen -----------------------------------------------------------------------

func _start(ids: Array[int]) -> void:
	_ranking = null
	_game = GameScene.instantiate()
	add_child(_game)
	_game.players.assign(ids)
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


## Wartet auf den nächsten eigenen Zug; alle anderen antworten bis dahin richtig.
func _my_turn() -> void:
	var turn: int = _game._turn
	await _until(func() -> bool:
		if _game._server_state == _game.State.TYPE and not _game._active.has(ME) and not _game._active.is_empty():
			_answer(_game._active[0], _game._word)
		return _game._turn > turn and _game._active.has(ME) and _game._state in [_game.State.LEAD, _game.State.SHOW])


func _answer(id: int, text: String) -> void:
	_game._answers[id] = { "text": text, "ok": text == _game._word }
	_game._resolve_if_complete()


## Nichts ragt aus dem Bild, nichts liegt übereinander, das längste Wort passt auf die Tafel.
func _check_layout() -> void:
	var screen := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	_game._umlauts.visible = true
	_game._time_bar.visible = true
	var board: Control = _game._title_label.get_parent().get_parent()
	for part: Control in [board, _game._umlauts, _game._status_label, _game._alive_label]:
		_check(screen.encloses(part.get_global_rect()), "ragt aus dem Bild: %s %s" % [part, part.get_global_rect()])
	_check(not board.get_global_rect().intersects(_game._umlauts.get_global_rect()), "Umlaut-Knöpfe auf der Tafel")
	_check(not board.get_global_rect().intersects(_game._status_label.get_global_rect()), "Statuszeile auf der Tafel")
	var font: Font = _game._big_label.get_theme_font("normal_font")
	for i in 5:
		_check(font.has_char("äöüß_".unicode_at(i)), "Schrift kann „%s“ nicht" % "äöüß_"[i])
	for word: String in _game.WordList.words(6):
		var width := font.get_string_size(word + "_", HORIZONTAL_ALIGNMENT_LEFT, -1, 52).x
		_check(width < _game._big_label.size.x, "zu breit für die Tafel: " + word)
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
