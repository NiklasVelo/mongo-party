extends Node
## Test von Fast Typers ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/fast_typers_test.tscn
## Prüft die Texte, das Tippen mit echten Tastendrücken, die Kontrolle des Servers, die Wertung
## und ob alles ins Bild passt. Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/fast_typers/fast_typers.tscn")
const Texts := preload("res://minigames/fast_typers/texts.gd")
const Typist := preload("res://minigames/fast_typers/typist.gd")
const Referee := preload("res://minigames/fast_typers/referee.gd")
const Info: MinigameInfo = preload("res://minigames/fast_typers/info.tres")
const ME := 1 # eigene ID ohne Verbindung
const MIN_TEXTS := 60

var _game: Node3D # ohne Typ Minigame, der Test greift auf Inneres des Spiels zu
var _ranking: Array = []
var _failed := 0
var _checks := 0


func _ready() -> void:
	_test_texts()
	_test_typist()
	_test_referee()
	# Host ohne Netzwerk: Eingaben landen direkt beim „Server“
	NetworkManager.mode = NetworkManager.Mode.HOST
	await _test_typing()
	await _test_rejection()
	await _test_ranking()
	await _test_time_limit()
	await _test_keyboard()
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1280, 960), Vector2i(1720, 720)]:
		await _test_layout(window)
	await _test_english()
	await _test_records()
	_game.free()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


# --- Ohne Szene ---------------------------------------------------------------------

func _test_texts() -> void:
	var lines := Texts.read_lines()
	_check(lines.size() >= MIN_TEXTS, "nur %d Texte statt mindestens %d" % [lines.size(), MIN_TEXTS])
	var seen := {}
	for line in lines:
		var error := Texts.get_error(line)
		_check(error == "", "%s: %s" % [error, line])
		var key := line.to_lower()
		_check(not seen.has(key), "doppelt: %s" % line)
		seen[key] = true
		_check(line.right(1) in [".", "!", "?"], "kein Satzzeichen am Ende: %s" % line)
	_check(Texts.load_all().size() == lines.size(), "nicht alle Texte geladen")
	# Mutation „Schwäbisch“: eigene Datei, gleiche Regeln
	var swabian := Texts.read_lines(Texts.SWABIAN_PATH)
	_check(swabian.size() >= 15, "nur %d schwäbische Texte" % swabian.size())
	for line in swabian:
		_check(Texts.get_error(line) == "", "%s: %s" % [Texts.get_error(line), line])
		_check(not seen.has(line.to_lower()), "doppelt: %s" % line)
		seen[line.to_lower()] = true
	_check(Texts.load_all(Texts.SWABIAN_PATH).size() == swabian.size(), "nicht alle schwäbischen Texte geladen")
	var mutation: MutationInfo = load("res://minigames/fast_typers/info.tres").get_mutation("schwaebisch")
	_check(mutation != null, "Mutation Schwäbisch nicht angemeldet")
	_check(Texts.get_error(Texts.FALLBACK) == "", "Ersatztext ungültig: " + Texts.get_error(Texts.FALLBACK))
	# Die Prüfung selbst
	var good := "a".repeat(Texts.MIN_LENGTH)
	_check(Texts.get_error(good) == "", "gültiger Text abgelehnt")
	for bad: String in ["", good.left(-1), "a".repeat(Texts.MAX_LENGTH + 1), good + "–", good + "„", good + "…",
			good + "\t", good + "[", good + "7", good + " ", good + "  a"]:
		_check(Texts.get_error(bad) != "", "ungültiger Text angenommen: …%s" % bad.right(5))


func _test_typist() -> void:
	var typist := Typist.new("Öl, ß!")
	for c in "Öl":
		typist.press(c)
	_check(typist.correct == 2 and typist.wrong == "", "richtige Zeichen nicht gezählt")
	typist.press("x")
	typist.press(",") # wäre ohne den Fehler davor richtig
	_check(typist.correct == 2 and typist.wrong == "x,", "Fehler wird übergangen")
	for i in 50:
		typist.press("y")
	_check(typist.wrong.length() == Typist.MAX_WRONG, "Fehler wachsen unbegrenzt")
	for i in 50:
		typist.press(Typist.BACKSPACE)
	_check(typist.correct == 2 and typist.wrong == "", "Rücktaste löscht falsch")
	for c in ", ß!":
		typist.press(c)
	_check(typist.is_done(), "Text nicht fertig")
	_check(not typist.press("a") and typist.wrong == "", "nach dem Ende geht noch etwas")


func _test_referee() -> void:
	var text: String = Texts.load_all()[0]
	# Sehr schneller Mensch, eine Taste nach der anderen
	var fast := Referee.new(text)
	var ok := true
	for i in text.length():
		ok = ok and fast.apply(text[i], 0, 0.5 + i / 14.0) == Referee.Result.OK
	_check(ok and fast.typist.is_done(), "schneller Mensch abgelehnt")
	_check(is_equal_approx(fast.finish_time, 0.5 + (text.length() - 1) / 14.0), "Zeit falsch: %f" % fast.finish_time)
	# Fünf Sekunden Netzwerk-Hänger, danach kommt alles auf einmal
	var lag := Referee.new(text)
	lag.apply(text.left(5), 0, 1.0)
	_check(lag.apply(text.substr(5, 40), 0, 6.0) == Referee.Result.OK, "Netzwerk-Hänger abgelehnt")
	# Alles auf einmal eingefügt
	for time: float in [0.1, 5.0, 100.0]:
		var paste := Referee.new(text)
		_check(paste.apply(text, 0, time) == Referee.Result.REJECTED and paste.typist.correct == 0,
				"Einfügen nach %.1f s angenommen" % time)
		_check(paste.apply("D", 0, time + 1.0) == Referee.Result.IGNORED, "alte Meldung nach Ablehnung angenommen")
		_check(paste.apply(text[0], 1, time + 1.0) == Referee.Result.REJECTED, "keine Zwangspause nach der Ablehnung")
		_check(paste.apply(text[0], 2, time + 1.0 + Referee.LOCK_TIME) == Referee.Result.OK, "nach der Zwangspause geht nichts mehr")
	# Beharrlicher Schummler: versucht in jedem Bild, so viel wie möglich unterzubringen
	for size: int in [1, 7, 30]:
		var bot := Referee.new(text)
		var time := 0.0
		while not bot.typist.is_done() and time < 60.0:
			bot.apply(text.substr(bot.typist.correct, size), bot.epoch, time)
			time += 1.0 / 60.0
		_check(not bot.typist.is_done(), "Schummler (je %d Zeichen) in %.1f s fertig" % [size, bot.finish_time])
	# Einer, der knapp unter der Grenze bleibt, kommt nicht schneller durch als erlaubt
	var sly := Referee.new(text)
	var now := 0.0
	while not sly.typist.is_done():
		sly.apply(text[sly.typist.correct], sly.epoch, now)
		now += 1.0 / Referee.MAX_RATE + 0.001
	_check(sly.finish_time >= (text.length() - 1) / Referee.MAX_RATE, "Grenze umgangen: %.1f s" % sly.finish_time)
	# Riesige Meldungen, auch aus lauter Rücktasten
	var flood := Referee.new(text)
	_check(flood.apply(Typist.BACKSPACE.repeat(100000), 0, 50.0) == Referee.Result.REJECTED, "Riesenmeldung angenommen")


# --- Mit Szene -------------------------------------------------------------------------

func _start_game(count: int) -> void:
	if _game:
		_game.free()
	NetworkManager.players.clear()
	var ids: Array[int] = []
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Spieler mit Name%d" % id, "color": id - 1, "ready": true, "order": id }
		ids.append(id)
	_ranking = []
	_game = GameScene.instantiate()
	_game.players = ids
	_game.info = Info
	add_child(_game)
	_game.finished.connect(func(ranking: Array) -> void: _ranking = ranking)
	_game.setup(ids, [])
	_game.start()
	await get_tree().process_frame


func _test_typing() -> void:
	await _start_game(3)
	var text: String = _game._text
	var mine: Typist = _game._typist
	var server: Typist = _game._referees[ME].typist
	_check(Texts.load_all().has(text), "Text stammt nicht aus der Datei")

	# Umlaute, ß, Großbuchstaben, Satzzeichen: ein eigener Text mit allem
	text = "Äöü ß ÖÜä! Ja, so: x; y-z? Ende."
	_game._text = text
	mine.text = text
	server.text = text
	await _type("Äöü")
	_check(mine.correct == 3 and server.correct == 3, "Umlaute kommen nicht an")
	await _type("?x")
	_check(mine.wrong == "?x" and server.wrong == "?x", "Tippfehler nicht erkannt")
	_check(_game._text_label.text.contains("[bgcolor=#%s]" % _game.COLOR_WRONG), "Tippfehler nicht rot")
	_check(_game._note_label.text.begins_with("Vertippt"), "kein Hinweis auf den Tippfehler")
	await _press(KEY_BACKSPACE)
	_check(mine.wrong == "?" and server.wrong == "?", "Rücktaste löscht nicht")
	await _type("abc")
	await _press(KEY_BACKSPACE, 0, true)
	_check(mine.wrong == "" and server.wrong == "" and mine.correct == 3, "Strg+Rücktaste löscht nicht alles Falsche")
	_check(not _game._text_label.text.contains(_game.COLOR_WRONG), "Korrigiertes noch rot")
	await _press(KEY_BACKSPACE)
	_check(mine.correct == 3 and server.correct == 3, "Rücktaste löscht Richtiges")

	# Einfügen und andere Tastenkürzel bewirken nichts
	DisplayServer.clipboard_set(text)
	await _press(KEY_V, 0, true)
	await _press(KEY_V, 22, true)
	await _press(KEY_V, "v".unicode_at(0), true)
	await _press(KEY_INSERT)
	await _press(KEY_TAB, 9)
	await _press(KEY_ENTER, 13)
	_check(mine.correct == 3 and mine.wrong == "", "Strg+V oder Ähnliches tippt etwas")

	# Festhalten und Pausenmenü
	await _press(KEY_X, "x".unicode_at(0), false, true)
	_check(mine.wrong == "", "festgehaltene Taste tippt weiter")
	GameManager.local_menu_open = true
	await _type("x")
	_check(mine.wrong == "", "Tippen im Pausenmenü")
	GameManager.local_menu_open = false

	await _type(text.substr(3))
	_check(mine.is_done() and server.is_done(), "Text mit Tasten nicht fertig getippt: %d, %d von %d" % [
			mine.correct, server.correct, text.length()])
	await get_tree().process_frame
	_check(_game._finished_at.has(ME), "Zieleinlauf nicht gemeldet")
	_check(_game._ending and _game._time_left > 29.0 and _game._time_left <= 30.0, "30-Sekunden-Countdown läuft nicht")
	await get_tree().process_frame
	_check(_game._status_label.text.contains("Noch 30 Sekunden"), "Countdown nicht sichtbar: " + _game._status_label.text)
	_check(_game._state == _game.State.RUNNING, "Spiel endet sofort statt nach 30 Sekunden")
	_game._time_left = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	_check(_game._state == _game.State.OUTRO, "Spiel endet nach dem Countdown nicht")
	_game._outro_left = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not _ranking.is_empty() and _ranking[0] == [ME], "Sieger falsch: %s" % [_ranking])


## Unmöglich schnell: Der Server lehnt ab, der Spieler steht wieder auf dem Stand des Servers.
func _test_rejection() -> void:
	await _start_game(2)
	await get_tree().process_frame
	for c: String in _game._text:
		_game._press(c)
	await get_tree().process_frame
	await get_tree().process_frame
	var server: Typist = _game._referees[ME].typist
	_check(not server.is_done() and not _game._typist.is_done(), "eingefügter Text angenommen")
	_check(_game._typist.correct == server.correct and _game._epoch == _game._referees[ME].epoch, "Spieler nicht zurückgesetzt")
	_check(_game._note_label.text.begins_with("So schnell"), "keine Meldung zur Ablehnung")
	await _type(_game._text.substr(server.correct, 1))
	_check(_game._typist.correct == server.correct and _game._epoch == 1, "Tippen in der Zwangspause")
	_game._start_msec -= 3000
	_game._lock_left = 0.001
	await get_tree().process_frame
	await get_tree().process_frame
	_check(_game._note_label.text == "", "Meldung bleibt nach der Zwangspause stehen")
	await _type(_game._text.substr(server.correct, 5))
	_check(server.correct == _game._typist.correct and server.correct >= 5, "nach der Ablehnung geht nichts mehr")
	# Fremde und Zuschauer tippen nicht mit
	_game._referees.erase(ME)
	_game._rpc_keys("D", 0)
	_check(_game._referees.size() == 1, "Zuschauer tippt mit")


func _test_ranking() -> void:
	await _start_game(5)
	var text: String = _game._text
	_finish(4, 20.0)
	_finish(2, 20.04)
	var record: Array = _game._record_entries
	_check(record.size() == 2 and record[0]["ids"] == [4] and is_equal_approx(record[0]["value"], text.length() * 3.0),
			"Rekord falsch gemeldet: %s" % [record])
	_game._referees[5].apply(text.left(30), 0, 25.0)
	_game._referees[3].apply(text.left(20), 0, 25.0)
	_check(_game._record_entries.size() == 2, "Rekord ohne fertigen Text")
	_check(_game._server_ranking() == [[4], [2], [5], [3], [1]], "Rangliste falsch: %s" % [_game._server_ranking()])
	# Wer geht, hält die anderen nicht auf
	_game.on_player_left(1)
	_finish(5, 30.0)
	_finish(3, 31.0)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(_game._state == _game.State.OUTRO, "alle fertig, aber das Spiel läuft weiter")
	_check(_game._status_label.text.contains("Name4 gewinnt"), "Sieger nicht angezeigt: " + _game._status_label.text)
	_game.force_finish()
	_check(_ranking == [[4], [2], [5], [3], [1]], "Endstand falsch: %s" % [_ranking])


func _test_time_limit() -> void:
	await _start_game(2)
	_check(_game._time_left <= _game.MAX_TIME, "keine Höchstzeit")
	_check(_game.MAX_TIME + _game.END_TIME + _game.OUTRO_TIME < Info.max_duration,
			"das Framework bricht vor dem Ende ab")
	_game._time_left = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	_check(_game._state == _game.State.OUTRO, "Höchstzeit ohne Folgen")
	_game._outro_left = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	_check(_ranking == [[1, 2]], "ohne Tippen kein Gleichstand: %s" % [_ranking])


## Die Riesentastatur liegt auf dem Rasen auf: nichts steckt im Boden, auch keine gedrückte Taste.
func _test_keyboard() -> void:
	await _start_game(2)
	_game.set_process(false) # sonst federn die Tasten zurück
	for key: String in _game._keycaps:
		_game._push_keycap(key)
	var board: Node3D = _game._keycaps["A"].get_parent()
	var lowest := INF
	for part: MeshInstance3D in board.find_children("*", "MeshInstance3D", true, false):
		var bottom := (part.global_transform * part.get_aabb()).position.y
		lowest = minf(lowest, bottom)
		_check(bottom > _game.GRASS_Y - 0.001, "Tastatur steckt %.2f m im Boden" % (_game.GRASS_Y - bottom))
	_check(absf(lowest - _game.GRASS_Y) < 0.01, "Tastatur schwebt %.2f m über dem Boden" % (lowest - _game.GRASS_Y))
	# Gedrückt ragt jede Taste noch aus dem Gehäuse (sonst flackern ihre Oberseiten)
	for cap: MeshInstance3D in _game._keycaps.values():
		_check(cap.position.y + cap.get_aabb().end.y > 0.1, "gedrückte Taste verschwindet im Gehäuse")
	# Alle Reihen sind im Bild
	var camera: Camera3D = _game.get_node("Camera")
	var screen := get_viewport().get_visible_rect()
	for cap: MeshInstance3D in _game._keycaps.values():
		_check(screen.has_point(camera.unproject_position(cap.global_position)), "Taste außerhalb des Bildes")


## Passt alles ins Bild? Figuren und Text dürfen sich nicht verdecken.
func _test_layout(window: Vector2i) -> void:
	get_window().size = window
	await get_tree().process_frame
	await _start_game(8)
	var screen := get_viewport().get_visible_rect().size
	var label: RichTextLabel = _game._text_label
	var panel := (label.get_parent().get_parent() as Control).get_global_rect()
	_check(Rect2(Vector2.ZERO, screen).encloses(panel), "Textfeld ragt aus dem Bild: %s in %s" % [panel, screen])
	_check(panel.position.y > screen.y * 0.6, "Textfeld zu hoch: %s" % panel)
	for line in Texts.load_all() if GameManager.server_language == "de" else Texts.load_language(GameManager.server_language):
		for at: int in [0, line.length() / 3, line.length() / 2, line.length()]:
			label.text = _game.format_text(line, at, 4, true)
			_check(label.get_content_height() <= label.size.y + 0.5, "Text zu hoch (%d px): %s" % [label.get_content_height(), line])
	var time := (_game._status_label.get_parent() as Control).get_global_rect()
	_check(time.position.x > 0.0 and absf(time.get_center().x - screen.x / 2.0) < 2.0 and time.end.y <= 96.0,
			"Zeitanzeige nicht mittig oben: %s" % time)
	var side: Rect2 = (_game._list.get_parent() as Control).get_global_rect()
	_check(side.end.y < panel.position.y, "Liste verdeckt den Text: bis %d, Textfeld ab %d" % [side.end.y, panel.position.y])
	var camera: Camera3D = _game.get_node("Camera")
	for character: Character in _game._characters.values():
		for x: float in [_game.START_X, _game.FINISH_X]:
			var feet := camera.unproject_position(Vector3(x, 0, character.position.z))
			var head := camera.unproject_position(Vector3(x, 2.4, character.position.z))
			_check(feet.y < panel.position.y and head.y > 88.0 and feet.x > 60.0 and feet.x < side.position.x - 20.0,
					"Figur nicht ganz im Bild: Füße %s, Kopf %s (Textfeld ab %d, Liste ab %d)" % [
					feet, head, panel.position.y, side.position.x])


## Englische Serversprache: eigene Texte mit Apostroph, QWERTY, Bots; deutsch bleibt alles beim Alten.
func _test_english() -> void:
	_check("".join(_game._keycaps.keys()) == "QWERTZUIOPÜASDFGHJKLÖÄYXCVBNM,.-ß", "deutsche Tastatur: " + "".join(_game._keycaps.keys()))
	_check(Texts.get_error("a".repeat(150) + "'") != "", "Apostroph in deutschen Texten erlaubt")
	var german := Typist.new("ab")
	german.press("’")
	_check(german.wrong == "’", "Apostroph zählt, wo keiner steht")

	var listed: Array = LanguageContent.read("en", "fast_typers")["texts"]
	var texts := Texts.load_language("en")
	_check(texts.size() == listed.size() and texts.size() >= 30, "nur %d von %d englischen Texten geladen" % [texts.size(), listed.size()])
	var seen := {}
	var apostrophes := 0
	for line in texts:
		_check(not seen.has(line.to_lower()), "doppelt: " + line)
		seen[line.to_lower()] = true
		apostrophes += line.count("'")
		_check(line.right(1) in [".", "!", "?"], "kein Satzzeichen am Ende: " + line)
	_check(apostrophes >= 10, "kaum Apostrophe")
	var allowed := Texts.allowed_in("en")
	_check(Texts.get_error("a".repeat(150) + "'", allowed) == "", "Apostroph nicht erlaubt")
	for bad: String in ["ä", "ß", "’", "7", "[", "\""]:
		_check(Texts.get_error("a".repeat(150) + bad, allowed) != "", "%s im Englischen erlaubt" % bad)
	for sign in Typist.APOSTROPHES:
		var typist := Typist.new("I'm")
		for c: String in ["I", sign, "m"]:
			typist.press(c)
		_check(typist.is_done(), "Apostroph %s nicht angenommen" % sign)
	for other: String in ["\"", ",", "", "x"]:
		var typist := Typist.new("'")
		typist.press(other)
		_check(not typist.is_done(), "„%s“ zählt als Apostroph" % other)

	GameManager.server_language = "en"
	await _start_game(2)
	_check(texts.has(_game._text), "Text nicht englisch: " + _game._text)
	_check("".join(_game._keycaps.keys()) == "QWERTYUIOP-ASDFGHJKL;'ZXCVBNM,.?!", "keine QWERTY-Tastatur: " + "".join(_game._keycaps.keys()))
	var positions := {}
	for key: String in _game._keycaps:
		positions[_game._keycaps[key].position] = key
	_check(positions.size() == 33, "Tasten liegen übereinander")

	# Echte Tasten mit typografischem Apostroph: Spieler und Server sind sich einig, die Taste „'“ leuchtet
	var text := "It's Bob's, don't!"
	_game._text = text
	_game._typist.text = text
	_game._referees[ME].typist.text = text
	await _type("It’")
	_check(_game._typist.correct == 3 and _game._referees[ME].typist.correct == 3, "typografischer Apostroph kommt nicht an")
	_check(_game._key_glow.position.x == _game._keycaps["'"].position.x and _game._key_light > 0.0, "Taste ' leuchtet nicht")
	await _type("s Bob´s, don't!")
	_check(_game._typist.is_done() and _game._referees[ME].typist.is_done(), "englischer Text nicht fertig getippt")

	# Bot tippt den ganzen Text samt Apostrophen
	await _start_game(2)
	_game._bot_speed = 6.0
	for i in 2000:
		_game._start_msec -= 200
		_game._bot_timer = 0.0
		_game._play_bot(0.01)
		_game._send_keys()
		if _game._typist.is_done():
			break
	_check(_game._typist.is_done() and _game._referees[ME].typist.is_done(), "Bot wird nicht fertig")

	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1280, 960)]:
		await _test_layout(window)
	await _test_keyboard()

	# Serversprache ohne Texte und die Mutation „Schwäbisch“: deutsch
	GameManager.server_language = "xx"
	await _start_game(1)
	_check(Texts.load_all().has(_game._text) and _game._keycaps.has("Ü"), "ohne Texte nicht auf Deutsch")
	GameManager.server_language = "de"


## Der Rekord zählt je Serversprache; der bisherige bleibt der deutsche.
func _test_records() -> void:
	const Highscores := preload("res://core/highscores.gd")
	var before: Array = [GameManager._highscores, GameManager._remote_records_loaded, GameManager.test_records_local]
	var scores := Highscores.new()
	scores.load_data({ "records": { "fast_typers": { "value": 500.0, "name": "Anna", "date": "2026-12-01" } } })
	GameManager._highscores = scores
	GameManager._remote_records_loaded = true
	GameManager.test_records_local = true
	GameManager.minigame_id = "fast_typers"
	# Serversprache -> Schlüssel in der Datenbank, Anzeige, bisheriger Rekord. „xx“ hat keine Texte, spielt also deutsch
	for row: Array in [["de", "fast_typers", "", 500.0], ["en", "fast_typers/en", "English", null], ["xx", "fast_typers", "", 500.0]]:
		GameManager.server_language = row[0]
		await _start_game(1)
		GameManager.minigame = _game
		for own: String in ["de", "en"]: # die eigene Sprache ändert daran nichts
			Languages.apply(own)
			_check(GameManager._record_key() == row[1], "Rekordschlüssel (%s, %s): %s" % [row[0], own, GameManager._record_key()])
			_check(Loc.render(GameManager._record_label()) == row[2], "Rekordname (%s): %s" % [row[0], Loc.render(GameManager._record_label())])
		Languages.apply("de")
		_check(scores.get_record(GameManager._record_key()).get("value") == row[3], "bisheriger Rekord (%s)" % row[0])
	# Ein langsamerer englischer Text ist der erste englische Rekord und lässt den deutschen stehen
	GameManager.server_language = "en"
	await _start_game(1)
	GameManager.minigame = _game
	_game.report_record([ME], 300.0)
	GameManager._update_record()
	_check(scores.get_record("fast_typers/en").get("value") == 300.0, "englischer Rekord fehlt")
	_check(scores.get_record("fast_typers").get("value") == 500.0 and scores.get_record("fast_typers")["name"] == "Anna", "deutscher Rekord verändert")
	# Mutation: wie bisher ein eigener, deutscher Schlüssel
	GameManager.server_language = "de"
	GameManager.mutation_id = "schwaebisch"
	await _start_game(1)
	GameManager.minigame = _game
	_check(GameManager._record_key() == "fast_typers/Mutation Schwäbisch", "Rekord der Mutation: " + GameManager._record_key())
	GameManager.mutation_id = ""
	GameManager.minigame_id = ""
	GameManager.minigame = null
	GameManager.record = {}
	GameManager._highscores = before[0]
	GameManager._remote_records_loaded = before[1]
	GameManager.test_records_local = before[2]


func _finish(id: int, time: float) -> void:
	var referee: Referee = _game._referees[id]
	referee.typist.correct = referee.typist.text.length()
	referee.finish_time = time
	_game._server_player_done(id, referee)


func _type(text: String) -> void:
	for c in text:
		await _press(KEY_UNKNOWN, c.unicode_at(0))


func _press(key: Key, unicode := 0, ctrl := false, echo := false) -> void:
	_game._start_msec -= 150 # so viel Zeit liegt zwischen zwei Tasten
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.unicode = unicode if pressed else 0
		event.pressed = pressed
		event.ctrl_pressed = ctrl
		event.echo = echo and pressed
		Input.parse_input_event(event)
	await get_tree().process_frame
	await get_tree().process_frame
