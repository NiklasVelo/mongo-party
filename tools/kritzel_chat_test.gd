extends Node
## Test des Ratefelds im Kritzel-Raten ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/kritzel_chat_test.tscn
## Tippt mit echten Tastendrücken. Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/kritzel_raten/kritzel_raten.tscn")
const ME := 1 # eigene ID ohne Verbindung
const IDS: Array[int] = [1, 2, 3, 4]

var _game: Node3D # ohne Typ Minigame, der Test greift auf Inneres des Spiels zu
var _field: LineEdit
var _failed := 0
var _checks := 0


func _ready() -> void:
	# Host ohne Netzwerk: Eingaben landen direkt beim „Server“
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in IDS:
		NetworkManager.players[id] = { "name": "S%d" % id, "color": id, "ready": true, "order": id }
	_game = GameScene.instantiate()
	add_child(_game)
	_game.players.assign(IDS)
	_game.setup(_game.players, [])
	_field = _game.get("_input")
	await get_tree().process_frame

	_turn(2)
	_check(_field.is_editing(), "Feld ist am Anfang nicht bereit")
	for text in ["eins", "zwei", "drei"]:
		await _type(text)
		_check(_field.text == text, "„%s“ kam nicht im Feld an: „%s“" % [text, _field.text])
		await _press(KEY_ENTER)
		_check(_field.text == "", "Feld nach „%s“ nicht leer" % text)
		_check(_chat().contains(text), "„%s“ kam nicht im Chat an" % text)
		_check(_field.is_editing(), "nach „%s“ kann man nicht weitertippen" % text)
	await _press(KEY_ENTER) # leere Nachricht
	_check(_field.is_editing(), "nach leerer Nachricht kann man nicht weitertippen")

	# Tipp, der das Wort enthält: Nur der Rater erfährt es, im gemeinsamen Chat steht nichts
	await _type("hausboot")
	await _press(KEY_ENTER)
	_check(_game._phase == _game.Phase.DRAW and _chat().contains("Knapp, das Wort steckt darin!"), "keine Rückmeldung zu „hausboot“")
	_check(not _chat().contains("S1: hausboot"), "Tipp mit dem Wort steht für alle im Chat")
	_check(_game._scores.text.count("✎") == 1 and _game._scores.get_parsed_text().split("\n")[1].contains("✎"), "Stift nicht beim Zeichner: " + _game._scores.get_parsed_text())

	# Eine fremde Nachricht stört den angefangenen Text nicht
	await _type("hal")
	_game._on_chat(3, "fremd")
	await _type("lo")
	_check(_field.text == "hallo" and _field.is_editing(), "fremde Nachricht stört: „%s“" % _field.text)
	await _press(KEY_ENTER)

	# Zu schnell hintereinander: Der Tipp bleibt im Feld stehen und geht beim nächsten Enter raus
	await _type("flink")
	_field.text_submitted.emit(_field.text)
	_check(_field.text == "flink" and not _chat().contains("flink"), "zu schneller Tipp ging verloren")
	await _press(KEY_ENTER)
	_check(_field.text == "" and _chat().contains("flink"), "zurückgehaltener Tipp geht nicht raus")

	# Selbst richtig geraten: Durchgang vorbei, kein Fokus, kein Text
	await _type("haus")
	await _press(KEY_ENTER)
	_check(_game._phase == _game.Phase.REVEAL, "richtiges Wort nicht erkannt")
	_check_idle("nach richtigem Raten")
	await _type("x")
	_check(_field.text == "", "Tippen nach Ende des Durchgangs landet im Feld")

	# Nächster Durchgang: sofort wieder bereit, auch wenn jemand anders den letzten beendet hat
	_turn(3)
	await _type("a")
	_check(_field.text == "a", "Feld im nächsten Durchgang nicht bereit")
	_game._end_turn(4)
	_check_idle("nach fremdem Treffer")

	# Zeichner darf nicht schreiben
	_field.clear()
	_turn(ME)
	_check_idle("als Zeichner")
	await _type("x")
	_check(_field.text == "", "Zeichner kann schreiben")
	_game._end_turn(-1)

	_turn(2)
	_check(_field.is_editing(), "Feld nach dem eigenen Zeichnen nicht bereit")
	_game._on_done()
	_check_idle("am Ende der Runde")

	# Wer geht, zeichnet nicht mehr, und keiner der anderen wird übersprungen
	_game._phase = _game.Phase.REVEAL
	_game._drawers.assign([2, 3, 4])
	_game._turns_total = 3
	_game._turn = 0
	_game._next_turn()
	_game.on_player_left(2)
	_check(_game._phase == _game.Phase.REVEAL, "Durchgang läuft ohne Zeichner weiter")
	_game._next_turn()
	_check(_game._drawer == 3, "Zeichner 3 übersprungen")
	_game._end_turn(-1)
	_game.on_player_left(4)
	_game._next_turn()
	_check(_game._phase == _game.Phase.DONE and _game.is_ending(), "Spiel endet nicht, obwohl kein Zeichner mehr da ist")

	await _test_english()

	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


## Englische Serversprache: eigene Wörter, Vergleich ohne die deutschen Umlautregeln, Hinweis, Bots.
func _test_english() -> void:
	var german: Array = _game._words
	_check(german.size() >= 100 and german.has("Löffel") and _game._language == "de", "deutsche Wörter fehlen")
	for pair: Array in [["LOEFFEL", "Löffel"], ["fuss ball", "Fußball"], ["T-Shirt!", "tshirt"]]:
		_check(_game._normalize(pair[0]) == _game._normalize(pair[1]), "Deutsch: %s ist nicht %s" % pair)
	_check(_game._gives_away("Mein Haus", "Einhau", "de"), "Deutsch: Hinweis anders als bisher")
	_game.free()

	GameManager.server_language = "en"
	_game = GameScene.instantiate()
	add_child(_game)
	_game.players.assign(IDS)
	_game.setup(_game.players, [])
	_field = _game.get("_input")
	await get_tree().process_frame
	var words: Array = _game._words
	_check(words.size() >= 300 and _game._language == "en", "nur %d englische Wörter" % words.size())
	_check(words.has("jack-o'-lantern") and not words.has("Löffel"), "falsche Wörter: %s" % [words.slice(0, 5)])
	var seen := {}
	for word: String in words:
		var plain: String = _game._normalize(word, "en")
		_check(not seen.has(plain) and plain.length() >= 3, "doppelt oder zu kurz: " + word)
		seen[plain] = true

	for pair: Array in [["ICE cream", "ice cream"], ["icecream", "ice cream"], ["t shirt", "T-shirt"], ["TSHIRT!", "T-shirt"],
			["Jack-O’-Lantern", "jack-o'-lantern"], ["jack o lantern?", "jack-o'-lantern"], ["bullseye", "bull's-eye"]]:
		_check(_game._normalize(pair[0], "en") == _game._normalize(pair[1], "en"), "%s ist nicht %s" % pair)
	for pair: Array in [["shoe", "shö"], ["goess", "göß"], ["house", "horse"]]:
		_check(_game._normalize(pair[0], "en") != _game._normalize(pair[1], "en"), "%s zählt als %s" % pair)
	for case: Array in [["houses", "house", true], ["a house", "house", true], ["my ice creams", "ice cream", true], ["h.o.u.s.e", "house", true],
			["h o u s e x", "house", true], ["the art", "heart", false], ["hey everyone", "eyeball", false], ["horse", "house", false], ["!?", "house", false]]:
		_check(_game._gives_away(case[0], case[1], "en") == case[2], "Hinweis bei „%s“ zu „%s“ falsch" % [case[0], case[1]])

	# Maske: Leerzeichen, Bindestrich und Apostroph sind offen, aufgedeckt wird höchstens die Hälfte der Buchstaben
	_game._words.assign(["bull's-eye"])
	_game._drawers.assign([2, 3])
	_game._turns_total = 2
	_game._next_turn()
	_check(_game._mask == "____'_-___", "Maske: " + _game._mask)
	_game._words = ["bull's-eye", "volleyball", "ice cream"] as Array[String]
	for left: float in [40.0, 28.0, 20.0, 10.0]:
		_game._time_left = left
		_game._server_tick(0.0)
	_check(_game._mask.count("_") == 4 and _game._mask[4] == "'", "aufgedeckt: " + _game._mask)

	# Echte Tasten: Der Tipp mit dem Wort bleibt geheim, der richtige beendet den Durchgang
	await _type("bullseyes")
	await _press(KEY_ENTER)
	_check(_game._phase == _game.Phase.DRAW and _chat().contains("Knapp") and not _chat().contains("S1: bullseyes"), "Hinweis fehlt: " + _chat())
	await _type("BULLS EYE")
	await _press(KEY_ENTER)
	_check(_game._phase == _game.Phase.REVEAL and _game._guessed_by == ME, "englisches Wort nicht erkannt")

	# Bots raten aus denselben Wörtern
	_game._next_turn()
	_game._word = "ice cream"
	_game._on_mask("___ _r___")
	NetworkManager._last_requests.clear()
	_game._bot_timer = 0.0
	_game._bot_guess(0.1)
	_check(_game._phase == _game.Phase.REVEAL and _game._guessed_by == ME, "Bot rät kein englisches Wort")

	# Serversprache ohne Wörter: deutsch, mit deutschem Vergleich
	_game.free()
	GameManager.server_language = "xx"
	_game = GameScene.instantiate()
	add_child(_game)
	_game._load_words()
	_check(_game._words == german and _game._language == "de", "ohne Wörter nicht auf Deutsch")
	GameManager.server_language = "de"


func _turn(drawer: int) -> void:
	_game._word = "Haus"
	_game._on_turn(1, 3, drawer, "____")


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _check_idle(when: String) -> void:
	_check(get_viewport().gui_get_focus_owner() == null and not _field.is_editing(), "Fokus hängt " + when)


func _chat() -> String:
	return _game._chat.get_parsed_text()


func _type(text: String) -> void:
	for c in text:
		await _press(OS.find_keycode_from_string(c.to_upper()), c.unicode_at(0))


func _press(key: Key, unicode := 0) -> void:
	if key == KEY_ENTER:
		await get_tree().create_timer(0.7).timeout # der Server nimmt nur zwei Tipps pro Sekunde an
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.unicode = unicode if pressed else 0
		event.pressed = pressed
		Input.parse_input_event(event)
	await get_tree().process_frame
	await get_tree().process_frame
