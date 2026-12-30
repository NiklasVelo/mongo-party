extends Node
## Test der Sprachen (docs/sprachen.md): Eine neue Sprache kommt allein durch Dateien dazu, Kaputtes bleibt
## deutsch, eigene Sprache und Serversprache lassen sich wählen, Sprachspiele ohne Inhalt kommen nicht dran:
##   godot --headless --path . res://tools/sprachen_test.tscn
## Die Test-Sprachen legt der Test selbst unter user:// an, sie werden nie ausgeliefert. Warnungen zu
## „sprachen_test“ im Log gehören dazu.
## Endet mit 0 (alles gut) oder 1.

const QuestionBank := preload("res://minigames/wissensabfrage/question_bank.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const SettingsPanel := preload("res://ui/settings_panel.gd")
const LobbyScene := preload("res://lobby/lobby_screen.tscn")
const ModeSettings := preload("res://core/mode_settings.gd")
const ModeMenu := preload("res://ui/mode_menu.gd")
const RankRow := preload("res://ui/rank_row.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const FOLDER := "user://sprachen_test"
const SHARED := ["dateinamen_raten", "fast_typers", "kritzel_raten", "pointen_battle", "spelling_bee"]

var _failed := 0
var _checks := 0


func _ready() -> void:
	PartyTheme.install()
	get_tree().node_added.connect(PartyTheme.on_node_added)
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.set("_joined", true)
	GameManager.set_process(false)
	for id in range(1, 5):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	GameManager.server_language = Languages.ORIGINAL
	_clean()
	_test_shipped()
	_test_choose_start()
	_write_languages()
	Languages.read_folders([Languages.FOLDER, FOLDER])
	_test_new_language()
	_test_broken_files()
	_test_helper()
	_test_untrusted_messages()
	_test_both_languages()
	_test_account_messages()
	await _test_labels()
	await _test_settings_panel()
	await _test_switching()
	await _test_window_sizes()
	_test_title_font()
	_test_content()
	_test_identifiers()
	_test_saving()
	await _test_server_language()
	_test_minigames()
	Languages.read_folders()
	Languages.apply(Languages.ORIGINAL)
	_clean()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _equal(value: Variant, wanted: Variant, what: String) -> void:
	_check(value == wanted, "%s: %s statt %s" % [what, value, wanted])


# --- Test-Sprachen nur als Dateien ------------------------------------------------

func _write_languages() -> void:
	# Fertig, mit Mehrzahl in drei Formen und eigenem Inhalt für ein Sprachspiel
	_write("pl/language.json", '{"id": "pl", "name": "Testowy", "finished": true, "plural_rules": "nplurals=3; plural=(n==1 ? 0 : n%10>=2 && n%10<=4 && (n%100<10 || n%100>=20) ? 1 : 2);"}')
	_write("pl/texte.json", JSON.stringify({
		"Einstellungen": "Ustawienia", "Grafik": "Obraz", "Mittel": "Średnio", "Fertig": "Gotowe",
		"Ohne Übersetzung": "",
		"%d Punkt": { "plural": "%d Punkte", "forms": ["%d punkt", "%d punkty", "%d punktów"] },
		"Bank": { "text": "bank", "contexts": { "Möbel": "ławka",
				"Zahl": { "plural": "Bänke", "forms": ["1 ławka", "2 ławki", "5 ławek"] } } },
		"%s ist raus, noch %d": "Odpada %s, zostało %d", "Weiter mit {name}": "Dalej: {name}",
	}))
	_write("pl/mehr.json", '{"Musik": "Muzyka"}')
	# Inhalte: ein Sprachspiel für alle, zwei zum Lesen, dazu eine leere Vorlage und eine kaputte Datei
	_write("pl/content/kritzel_raten.json", '{"words": ["dom", "żaba"], "letters": "ż"}')
	_write("pl/content/fast_typers.json", '{"texts": []}')
	_write("pl/content/spelling_bee.json", '{"words": ')
	_write("pl/content/mongo_date.json", JSON.stringify({ "texts": { "Hallo!": "Cześć!", "Noch %d Herzen": "Serca",
			"Na gut.": "", "Falsch": 5 } }))
	_write("pl/content/wissensabfrage.json", JSON.stringify({ "texts": { "Natur": "Przyroda" }, "entries": {
		"a": { "de": "Was ist rot?", "question": "Co jest czerwone?", "correct": "Mak", "wrong": ["Trawa", "Niebo", "Śnieg"] },
		"b": { "de": "Was ist blau?", "question": "Co jest niebieskie?", "correct": "", "wrong": ["Trawa", "Mak", "Śnieg"] },
		"c": { "question": "Co?", "correct": "Tak", "wrong": ["Nie"] }, "d": "kaputt" } }))
	_write("sk/language.json", '{"id": "sk", "name": "Tretí jazyk", "finished": true}')
	_write("sk/content/mongo_date.json", '{"texts": {"Hallo!": "Ahoj!", "Na gut.": "No dobre."}}')
	# Angefangen und voller Fehler
	_write("nl/language.json", '{"id": "nl", "name": "Testtaal", "finished": false}')
	_write("nl/a_kaputt.json", '{"Fertig": "Klaar", ')
	_write("nl/b_liste.json", '["Fertig"]')
	_write("nl/c_falsch.json", JSON.stringify({
		"Grafik": 5, "%d Runden": "%s rondes", "Noch %d": "Nog", "Weiter mit {name}": "Verder met {naam}",
		"%d Punkt": { "plural": "%d Punkte", "forms": ["%d punt"] }, "%d Bot": { "plural": "%d Bots", "forms": ["%d bot", "bots"] },
		"Tor": { "contexts": 7 }, "Musik": "Muziek",
	}))
	# Gar keine Sprachen
	_write("fr/language.json", '{"id": "fr", "name": ')
	_write("es/language.json", '{"id": "it", "name": "Falsche Kennung", "finished": true}')
	_write("cs/language.json", '{"id": "cs", "name": "Falsche Mehrzahl", "finished": true, "plural_rules": "viele"}')
	_write("sv/texte.json", '{"Fertig": "Klar"}')
	_write("Klingonisch/language.json", '{"id": "Klingonisch", "name": "Klingonisch", "finished": true}')


func _write(path: String, content: String) -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER.path_join(path).get_base_dir())
	FileAccess.open(FOLDER.path_join(path), FileAccess.WRITE).store_string(content)


func _clean() -> void:
	for id in DirAccess.get_directories_at(FOLDER) if DirAccess.dir_exists_absolute(FOLDER) else PackedStringArray():
		for folder: String in [FOLDER.path_join(id).path_join("content"), FOLDER.path_join(id)]:
			for file in DirAccess.get_files_at(folder) if DirAccess.dir_exists_absolute(folder) else PackedStringArray():
				DirAccess.remove_absolute(folder.path_join(file))
			DirAccess.remove_absolute(folder)
	LanguageContent.forget()
	DirAccess.remove_absolute(FOLDER)


# --- Prüfungen ----------------------------------------------------------------------

## Was wirklich ausgeliefert wird.
func _test_shipped() -> void:
	Languages.read_folders()
	_check(Languages.is_finished("de") and Languages.exists("en"), "Deutsch und Englisch fehlen")
	_equal(Languages.get_language_name("en"), "English", "Name")
	_equal(Languages.choices()[0], "de", "Deutsch zuerst")
	_equal(Languages.choices().has("en"), Languages.is_finished("en"), "Unfertiges steht nicht zur Auswahl")
	_check(Languages.choices(["en"]).has("en"), "die laufende Sprache steht immer zur Auswahl")
	_check(not Languages.exists("pl"), "die Test-Sprache wird mit ausgeliefert")
	_equal(Languages.choices(["gibtsnicht"]), Languages.choices(), "Unbekanntes in der Auswahl")
	Languages.apply("en")
	_equal(Loc.t("Einstellungen"), "Settings", "Englisch")
	_equal(Loc.t("Gibt es nicht"), "Gibt es nicht", "ohne Übersetzung bleibt es deutsch")
	_equal([Loc.decimal("%.1f" % 1.5), QuestionBank.format_number(1234567.0), QuestionBank.format_number(2.5)], ["1.5", "1,234,567", "2.5"], "Zahlen englisch")
	Languages.apply("de")
	_equal([Loc.decimal("%.1f" % 1.5), QuestionBank.format_number(1234567.0), QuestionBank.format_number(2.5)], ["1,5", "1.234.567", "2,5"], "Zahlen deutsch")
	Languages.apply("gibtsnicht")
	_equal([Languages.active(), Loc.t("Einstellungen")], ["de", "Einstellungen"], "unbekannte Sprache")


func _test_choose_start() -> void:
	var en := "en" if Languages.is_finished("en") else "de"
	_equal(Languages.choose_start("en", "", "de_DE"), "en", "--lang geht auch unfertig")
	_equal(Languages.choose_start("", "en", "de_DE"), en, "gespeichert")
	_equal(Languages.choose_start("", "", "en_US"), en, "Systemsprache")
	_equal(Languages.choose_start("", "", "ja_JP"), "de", "fremde Systemsprache")
	_equal(Languages.choose_start("xx", "", "ja"), "de", "--lang mit Unbekanntem")


## Der Beleg: nur Dateien dazu, schon ist die Sprache da.
func _test_new_language() -> void:
	_check(Languages.is_finished("pl") and Languages.choices().has("pl"), "neue Sprache nicht gefunden")
	_equal(Languages.choose_start("", "", "pl_PL"), "pl", "neue Sprache als Systemsprache")
	Languages.apply("pl")
	_equal([Loc.t("Einstellungen"), Loc.t("Musik")], ["Ustawienia", "Muzyka"], "Texte aus mehreren Dateien")
	_equal(tr("Einstellungen"), "Ustawienia", "tr()")
	_equal(Loc.t("Ohne Übersetzung"), "Ohne Übersetzung", "leer = noch nicht übersetzt")
	_equal([1, 3, 5, 22].map(func(n: int) -> String: return Loc.n("%d Punkt", "%d Punkte", n) % n),
			["1 punkt", "3 punkty", "5 punktów", "22 punkty"], "Mehrzahl")
	_equal([Loc.t("Bank"), Loc.t("Bank", "Möbel"), Loc.n("Bank", "Bänke", 5, "Zahl")], ["bank", "ławka", "5 ławek"], "Kontext")
	_equal([1, 2].map(func(n: int) -> String: return Loc.n("%d Stück", "%d Stücke", n) % n), ["1 Stück", "2 Stücke"],
			"Mehrzahl ohne Übersetzung")
	Languages.apply("de")
	_equal([1, 2].map(func(n: int) -> String: return Loc.n("%d Punkt", "%d Punkte", n) % n), ["1 Punkt", "2 Punkte"],
			"Mehrzahl deutsch")


func _test_broken_files() -> void:
	for id: String in ["fr", "es", "it", "cs", "sv", "Klingonisch"]:
		_check(not Languages.exists(id), "%s hat eine kaputte language.json und ist trotzdem da" % id)
	Languages.apply("nl")
	_equal(Loc.t("Musik"), "Muziek", "das Gute aus einer Sprache mit Fehlern")
	for text: String in ["Fertig", "Grafik", "%d Runden", "Noch %d", "Weiter mit {name}", "Tor", "Einstellungen"]:
		_equal(Loc.t(text), text, "falscher Eintrag bleibt deutsch")
	_equal(Loc.n("%d Punkt", "%d Punkte", 2), "%d Punkte", "falsche Mehrzahl bleibt deutsch")
	_equal(Loc.n("%d Bot", "%d Bots", 2), "%d Bots", "Platzhalter in der Mehrzahl")
	_equal(Languages.placeholders("%s: %5.1f %% {b} {a} 50 % da"), ["%s", "%5.1f", "%%", "{a}", "{b}"] as Array[String],
			"Platzhalter")


func _test_helper() -> void:
	Languages.apply("pl")
	var message := Loc.msg("%s ist raus, noch %d", ["Fertig", 3])
	_equal(Loc.render(message), "Odpada Fertig, zostało 3", "Nachricht: Spielernamen bleiben")
	_equal(bytes_to_var(var_to_bytes(message)), message, "Nachricht geht durchs Netz")
	_equal(Loc.render(Loc.msg("Weiter mit {name}", { "name": Loc.msg("Grafik") })), "Dalej: Obraz", "Nachricht in Nachricht")
	_equal(Loc.render(Loc.msg_n("%d Punkt", "%d Punkte", 5)), "5 punktów", "Nachricht mit Mehrzahl")
	_equal(Loc.render(Loc.msg("Bank", null, "Möbel")), "ławka", "Nachricht mit Kontext")
	_equal([Loc.render("Fertig"), Loc.render(7), Loc.render({})], ["Fertig", "7", ""], "alles andere bleibt, wie es ist")
	Languages.apply("de")
	_equal(Loc.render(message), "Fertig ist raus, noch 3", "dieselbe Nachricht deutsch")


## Was vom Netz kommt, darf weder abstürzen noch die Anzeige sprengen.
func _test_untrusted_messages() -> void:
	Languages.apply("de")
	for test: Array in [
			[Loc.msg("%s hat %d Punkte", ["Anna"]), "Anna hat ? Punkte"],
			[Loc.msg("%s hat %d Punkte", []), "? hat ? Punkte"],
			[Loc.msg("%s hat %d Punkte", ["Anna", 3, "zu viel"]), "Anna hat 3 Punkte"],
			[Loc.msg("%d Punkte", ["viele"]), "? Punkte"],
			[Loc.msg("%d Punkte", [NAN]), "? Punkte"],
			[Loc.msg("%d Punkte", [3.0]), "3 Punkte"],
			[Loc.msg("%.2f s, 100 %%", [1.234]), "1.23 s, 100 %"],
			[Loc.msg("%s!", [["Liste"]]), "!"],
			[Loc.msg("%s!", [null]), "!"],
			[Loc.msg("%s!", 5), "%s!"],
			[Loc.msg("Weiter mit {name}, {fehlt}", { "name": "{fehlt} %s" }), "Weiter mit {fehlt} %s, {fehlt}"],
			[Loc.msg("%s und %s", ["%s", "{name}%d"]), "%s und {name}%d"],
			[Loc.msg("Diesen Satz kennt keiner"), "Diesen Satz kennt keiner"],
			[Loc.msg("%999999999d", [1]), "%999999999d"],
			[Loc.msg("%s!", ["a\nb\tc"]), "a b c!"],
			[{ "k": 5 }, ""], [{ "k": "Mehr %d", "p": 7, "n": "x", "a": [1], "c": [] }, "Mehr 1"],
			[{ "k": "%d Punkt", "p": "%d Punkte", "n": INF, "a": [2] }, "2 Punkte"],
			[{ "l": "keine Liste" }, ""], [{ "l": [1, null, "b"], "s": 3 }, "133b"],
			[["Liste"], ""], [null, ""]]:
		_equal(Loc.render(test[0]), test[1], "Nachricht aus dem Netz")
	var deep: Variant = "tief"
	for i in 2000:
		deep = Loc.msg("%s", [deep])
	_equal(Loc.render(deep), "", "zu tief verschachtelt")
	var long := "x".repeat(100000)
	for message: Variant in [long, Loc.msg(long), Loc.msg("%s", [long]), Loc.list(range(5000).map(func(_i: int) -> String: return long)),
			Loc.msg("%s".repeat(5000), range(5000)), { "k": "a", "p": long, "n": 2 }]:
		_check(Loc.render(message).length() <= Loc.MAX_TEXT, "zu langer Text: %d Zeichen" % Loc.render(message).length())


## Dieselben Bytes vom Server, einmal deutsch und einmal englisch angezeigt. Das echte Netz: tools/sprachen_lauf.sh
func _test_both_languages() -> void:
	var team := NetworkManager.players.duplicate()
	var name_as_key := "Team Türkis" # so heißt hier ein Spieler, aber auch ein Team
	for test: Array in [
			[Minigame.winner_message(["Anna"]), "Anna gewinnt!", "Anna wins!"],
			[Minigame.winner_message(["Anna", "Ben"]), "Anna & Ben gewinnen!", "Anna & Ben win!"],
			[Minigame.winner_message([name_as_key]), "Team Türkis gewinnt!", "Team Türkis wins!"],
			[Minigame.winner_message([Loc.msg("Team Türkis")]), "Team Türkis gewinnt!", "Team Turquoise wins!"],
			[Loc.msg("%s ist weg.", ["Mittel"]), "Mittel ist weg.", "Mittel is gone."]]:
		var received: Variant = bytes_to_var(var_to_bytes(test[0]))
		Languages.apply("de")
		_equal(Loc.render(received), test[1], "deutscher Client")
		Languages.apply("en")
		_equal(Loc.render(received), test[2], "englischer Client")
		_equal(Loc.german(received), test[1], "Log und Schlüssel bleiben deutsch")
	Languages.apply("de")
	_check(NetworkManager.players == team, "Test verändert die Spielerliste")


func _test_account_messages() -> void:
	Languages.apply("en")
	var answer := { "error": "not_enough_coins", "message": "Dafür fehlen dir noch 200 Münzen.",
			"message_code": "not_enough_coins", "message_args": [200.0] } # JSON kennt nur Kommazahlen
	for test: Array in [
			[answer, "You're still 200 coins short."],
			[{ "error": "wrong_password", "message": "Das Passwort stimmt nicht." }, "Wrong password."], # älterer Dienst
			[{ "message": "Dafür fehlen dir noch 200 Münzen." }, "Dafür fehlen dir noch 200 Münzen."],
			[{ "message": "Ganz neue Meldung", "message_code": "neu" }, "Ganz neue Meldung"],
			[{ "message": "Rückfall", "message_code": "not_enough_coins", "message_args": ["viele"] }, "Rückfall"],
			[{ "message": "Rückfall", "message_code": "not_enough_coins" }, "Rückfall"],
			[{ "message": { "k": 1 }, "message_code": [], "message_args": 5 }, "Login service error (503)."]]:
		_equal(Loc.render(AccountMessages.read(test[0], 503)), test[1], "Meldung des Konto-Dienstes")
	_equal(Loc.render(Loc.msg("Anmeldung abgelehnt: %s", [AccountMessages.read({ "message_code": "already_playing", "message_args": [] }, 409)])),
			"Login rejected: This account is already playing.", "Meldung des Dienstes im Rauswurf")
	Languages.apply("de")
	_equal(Loc.render(AccountMessages.read(answer, 402)), answer["message"], "deutsch wie vom Dienst")


## Fester Text übersetzt sich selbst und wechselt sofort mit, Spielernamen nie.
func _test_labels() -> void:
	var label := Label.new()
	label.text = "Fertig"
	add_child(label)
	var row := RankRow.new()
	add_child(row)
	row.setup("Fertig", Color.RED, Vector2(600, 40), null)
	var figure := CharacterScene.instantiate()
	add_child(figure)
	figure.set_display_name("Fertig")
	await get_tree().process_frame
	var german := label.get_minimum_size().x
	Languages.apply("pl")
	await get_tree().process_frame
	_equal(label.atr(label.text), "Gotowe", "Label")
	_check(label.get_minimum_size().x != german, "Label zeichnet noch den alten Text")
	_equal(label.text, "Fertig", "im Code bleibt der deutsche Text")
	_equal(row.name_label.atr("Fertig"), "Fertig", "Name in der Rangliste")
	_equal(figure.get_node("Model/NameTag").atr("Fertig"), "Fertig", "Namensschild")
	Loc.raw(label)
	_equal(label.atr(label.text), "Fertig", "Loc.raw")
	Languages.apply("de")
	for node: Node in [label, row, figure]:
		node.queue_free()


func _test_settings_panel() -> void:
	var panel := SettingsPanel.new()
	add_child(panel)
	await get_tree().process_frame
	var option: OptionButton = panel._language_option
	var names := range(option.item_count).map(func(i: int) -> String: return option.get_item_text(i))
	_check(names.has("Deutsch") and names.has("Testowy") and not names.has("Testtaal"), "Auswahl: %s" % [names])
	_equal(option.get_item_text(option.selected), "Deutsch", "Auswahl zeigt die laufende Sprache")
	option.item_selected.emit(names.find("Testowy"))
	_equal([Languages.active(), Settings.language], ["pl", "pl"], "Auswahl wirkt sofort")
	_equal(option.atr("Fertig"), "Fertig", "Namen der Sprachen werden nicht übersetzt")
	panel.queue_free()
	# In jeder Sprache muss das Fenster ins Bild passen
	for id: String in Languages.choices(["en"]):
		Languages.apply(id)
		var again := SettingsPanel.new()
		add_child(again)
		await get_tree().process_frame
		await get_tree().process_frame
		var need := again.get_combined_minimum_size()
		_check(need.y <= 720.0 and need.x <= 1280.0, "Einstellungsfenster zu groß (%s): %s" % [id, need])
		_equal(again._language_option.get_item_text(again._language_option.selected), Languages.get_language_name(id), "Auswahl")
		again.queue_free()
	Languages.apply("de")


## Beim Umschalten wechseln auch zusammengesetzte Texte, Tasten und offene Seiten mit.
func _test_switching() -> void:
	Languages.apply("de")
	var lobby := LobbyScene.instantiate()
	add_child(lobby)
	await get_tree().process_frame
	lobby._bar.select("spind")
	await get_tree().process_frame
	var german := [lobby._info_label.text, lobby._modes_button.text, lobby._bar.page()._count_label.text]
	_check(german[0].begins_with("Du bist Host") and german[1].begins_with("Modi"), "deutsche Lobby: %s" % [german])
	Languages.apply("en")
	for i in 3:
		await get_tree().process_frame
	var english := [lobby._info_label.text, lobby._modes_button.text, lobby._bar.page()._count_label.text]
	_check(english[0].begins_with("You're hosting") and english[1].begins_with("Modes") and english[2].ends_with("unlocked"),
			"englische Lobby: %s" % [english])
	_equal(lobby._bar._tabs["spind"].atr("Spind"), "Locker", "Reiter")
	_equal(Keybinds.fill("{jump} · {primary}"), "Space · Left click", "Tastennamen")
	# „Flieger“ ist ein Minispiel und ein Fach im Spind
	_equal([tr("Flieger"), tr("Flieger", "Fach")], ["Dogfight", "Planes"], "gleiches Wort, andere Bedeutung")
	Languages.apply("de")
	for i in 3:
		await get_tree().process_frame
	_equal([lobby._info_label.text, lobby._modes_button.text, lobby._bar.page()._count_label.text], german, "zurück auf Deutsch")
	_equal(Keybinds.fill("{jump} · {primary}"), "Leertaste · Linksklick", "Tastennamen")
	lobby.queue_free()


## Kein Fenster darf in einer Sprache größer als das Bild (1280 × 720) werden.
func _test_window_sizes() -> void:
	for id: String in Languages.choices(["en"]):
		Languages.apply(id)
		for path: String in ["res://ui/keybind_panel.gd", "res://ui/mode_menu.gd", "res://ui/net_sync_panel.gd",
				"res://ui/credits_panel.gd"]:
			var panel: Control = load(path).new()
			add_child(panel)
			await get_tree().process_frame
			await get_tree().process_frame
			var need := panel.get_combined_minimum_size()
			_check(need.x <= 1280.0 and need.y <= 720.0, "%s zu groß (%s): %s" % [path.get_file(), id, need])
			panel.queue_free()
	Languages.apply("de")


## Was gespeichert oder verschickt wird, hängt nie an der eigenen Sprache: Rekorde, Abstimmung, Freischaltungen.
func _test_identifiers() -> void:
	const CosmeticStats := preload("res://core/cosmetics/cosmetic_stats.gd")
	var seen := {}
	for id: String in ["de", "en"]:
		Languages.apply(id)
		var rows: Array = []
		for info in MinigameRegistry.all_infos():
			var game := Minigame.new()
			game.info = info
			game.players = [1, 2, 3, 4]
			GameManager.minigame = game
			GameManager.minigame_id = info.id
			for mutation in info.mutations:
				GameManager.mutation_id = mutation.id
				rows.append([GameManager._record_key(), GameManager._record_variant(), var_to_bytes(GameManager._record_label())])
			GameManager.mutation_id = ""
			rows.append([GameManager._title_of(info.id), GameManager._record_key(), Minigame.winner_message(["Anna"])])
			GameManager.minigame = null
			game.free()
		rows.append(ModeMenu.ModeSettings.sanitize({ "off": ["flieger", "flieger/flak"], "chances": {} }))
		for item: String in ["partyhut", "flieger_dreidecker", "tanzen"]:
			rows.append(CosmeticStats.find_item(item).id)
		seen[id] = rows
	_check(tr("Flieger") == "Dogfight" and seen["de"] == seen["en"], "Kennungen hängen an der Sprache")
	Languages.apply("de")
	GameManager.minigame_id = ""


## Was der Titelschrift fehlt, kommt aus der Ersatzschrift.
func _test_title_font() -> void:
	for letter in "ẞȘșȚțÄßŁőğ":
		var fonts: Array = [PartyTheme.TitleFont] + PartyTheme.TitleFont.fallbacks
		_check(fonts.any(func(font: Font) -> bool: return font.has_char(letter.unicode_at(0))), "Titelschrift ohne „%s“" % letter)


## Inhalte der Sprachspiele (core/language_content.gd): eigene Sprache, sonst Serversprache, sonst Deutsch.
func _test_content() -> void:
	var red := { "id": "a", "question": "Was ist rot?", "correct": "Mohn", "wrong": ["Gras", "Himmel", "Schnee"], "difficulty": 1 }
	var fields := ["question", "correct", "wrong"]
	var read := func(german: String, server: String) -> String: return LanguageContent.text("mongo_date", german, server)
	# Deutsch bleibt Deutsch, egal, was der Server spielt
	Languages.apply("de")
	_equal(read.call("Hallo!", "pl"), "Hallo!", "eigene Sprache Deutsch")
	_equal(LanguageContent.entry("wissensabfrage", "a", red, fields, "pl"), red, "Frage auf Deutsch")
	Languages.apply("sk")
	_equal([read.call("Hallo!", "pl"), read.call("Hallo!", "de")], ["Ahoj!", "Ahoj!"], "eigene Sprache zuerst")
	_equal(LanguageContent.entry("wissensabfrage", "a", red, fields, "pl")["correct"], "Mak", "fehlt: Serversprache")
	_equal(LanguageContent.entry("wissensabfrage", "a", red, fields, "de"), red, "fehlt überall: Deutsch")
	Languages.apply("pl")
	_equal([read.call("Hallo!", "sk"), read.call("Na gut.", "sk"), read.call("Na gut.", "de")], ["Cześć!", "No dobre.", "Na gut."], "leer: Ersatzsprache")
	_equal([read.call("Noch %d Herzen", "de"), read.call("Falsch", "de"), read.call("Neu", "de")], ["Noch %d Herzen", "Falsch", "Neu"], "unbrauchbare Texte")
	var polish := LanguageContent.entry("wissensabfrage", "a", red, fields, "de")
	_equal([polish["question"], polish["wrong"][2], polish["difficulty"], red["question"]], ["Co jest czerwone?", "Śnieg", 1, "Was ist rot?"], "Frage übersetzt")
	for id: String in ["b", "c", "d", "gibtsnicht"]: # nie halb übersetzt
		_equal(LanguageContent.entry("wissensabfrage", id, red, fields, "de"), red, "unvollständige Frage %s" % id)
	_equal(LanguageContent.read("pl", "kritzel_raten")["words"], ["dom", "żaba"], "Wörter für alle")
	_equal([LanguageContent.read("de", "kritzel_raten"), LanguageContent.read("xx", "kritzel_raten"), LanguageContent.read("pl", "spelling_bee")], [{}, {}, {}], "keine Datei oder kaputt")
	_equal(LanguageContent.path("en", "spelling_bee.bin"), "res://locale/en/content/spelling_bee.bin", "Ort der Aufnahmen")
	Languages.apply("de")
	# Was tools/sprachen_inhalte.py durchlässt, muss jede der beiden Schriften zeigen können
	var source := FileAccess.get_file_as_string("res://tools/sprachen_inhalte.py")
	var signs := source.get_slice("+ \"¡", 1).get_slice("\"\n", 0) + "ȘșȚțẞ¡"
	var missing := ""
	for code: int in range(0x20, 0x7F) + range(0xC0, 0x180) + Array(signs.to_utf32_buffer().to_int32_array()):
		var fonts: Array = [PartyTheme.TitleFont] + PartyTheme.TitleFont.fallbacks
		if not ThemeDB.fallback_font.has_char(code) or not fonts.any(func(font: Font) -> bool: return font.has_char(code)):
			missing += char(code)
	_check(signs.length() > 20 and missing == "", "Zeichen fehlen in den Schriften: " + missing)


func _test_saving() -> void:
	var old := Settings.path
	Settings.path = "user://sprachen_test.cfg"
	for language: String in ["pl", ""]:
		DirAccess.remove_absolute(Settings.path)
		Settings.language = language
		Settings.save()
		Settings.language = "falsch"
		Settings._loaded = false
		Settings._ensure_loaded()
		_equal(Settings.language, language, "gespeicherte Sprache")
	DirAccess.remove_absolute(Settings.path)
	Settings.path = old


func _test_server_language() -> void:
	var lobby := LobbyScene.instantiate()
	add_child(lobby)
	await get_tree().process_frame
	_check(lobby._language_row.visible, "Serversprache fehlt in der Lobby")
	# Nur der Spielleiter, nur fertige Sprachen
	GameManager._server_set_server_language(2, "pl")
	_equal(GameManager.server_language, "de", "nicht der Spielleiter")
	_set_server_language("nl")
	_equal(GameManager.server_language, "de", "unfertige Serversprache")
	_set_server_language("pl")
	_equal(GameManager.server_language, "pl", "Serversprache gesetzt")
	_equal(Languages.active(), "de", "die eigene Sprache ändert sich dabei nicht")
	_equal(lobby._language_option.get_item_text(lobby._language_option.selected), "Testowy", "Auswahl in der Lobby")
	# Wer später kommt, bekommt sie mit dem Zustand
	var state: Dictionary = bytes_to_var(var_to_bytes(GameManager._get_state()))
	GameManager.server_language = "de"
	GameManager._rpc_sync_state(state)
	_equal(GameManager.server_language, "pl", "Zustand für später Beigetretene")
	# Nur zwischen den Partien
	GameManager.phase = GameManager.Phase.STANDINGS
	_set_server_language("de")
	_equal(GameManager.server_language, "pl", "Wechsel mitten in der Partie")
	GameManager.phase = GameManager.Phase.LOBBY
	# Allein mit Deutsch gibt es nichts zu wählen
	Languages.read_folders()
	_set_server_language("de")
	GameManager._broadcast_state()
	_equal(lobby._language_row.visible, Languages.choices().size() > 1, "Auswahl ohne zweite Sprache")
	Languages.read_folders([Languages.FOLDER, FOLDER])
	# Kein Modus übrig: klare Meldung, Start gesperrt, nichts hängt
	GameManager.server_language = "nl"
	GameManager.mode_settings["off"] = MinigameRegistry.all_infos().map(func(i: MinigameInfo) -> String: return i.id) \
			.filter(func(id: String) -> bool: return id not in SHARED)
	GameManager._broadcast_state()
	_check(GameManager.is_blocked_by_language() and lobby._start_button.disabled, "Start trotz fehlender Inhalte")
	_check(lobby._hint_label.text.contains("Testtaal"), "Hinweis: " + lobby._hint_label.text)
	GameManager.request_start_game()
	_equal(GameManager.phase, GameManager.Phase.LOBBY, "Partie gestartet, obwohl kein Modus geht")
	# Mitten in der Partie kann dasselbe passieren, wenn Spieler gehen: Dann endet sie
	GameManager.phase = GameManager.Phase.STANDINGS
	GameManager.round_index = 1
	GameManager._next_round()
	_check(GameManager.phase in [GameManager.Phase.AWARDS, GameManager.Phase.FINAL_RESULTS], "Partie hängt")
	GameManager._server_return_to_lobby()
	var menu := ModeMenu.new()
	add_child(menu)
	await get_tree().process_frame
	var texts: Array = menu._cards.filter(func(c: Dictionary) -> bool: return c["info"].id == "fast_typers") \
			.map(func(c: Dictionary) -> String: return c["players"].text)
	_check(texts[0].contains("nicht auf Testtaal"), "Karte im Menü: %s" % [texts])
	_check(not _swabian_note(menu)["note"].visible, "beim gesperrten Minispiel steht es zweimal")
	# Spielt es in der Sprache, aber ohne Schwäbisch, steht das bei der Mutation
	DirAccess.make_dir_recursive_absolute(FOLDER.path_join("nl/content"))
	_write("nl/content/fast_typers.json", '{"texts": ["Een tekst."]}')
	LanguageContent.forget()
	menu._refresh()
	var item := _swabian_note(menu)
	_check(item["note"].visible and item["note"].text.contains("Testtaal") and item["box"].modulate.a < 1.0, "Schwäbisch: " + item["note"].text)
	GameManager.server_language = "de"
	menu._refresh()
	_check(not _swabian_note(menu)["note"].visible and _swabian_note(menu)["box"].modulate.a == 1.0, "Schwäbisch auf Deutsch gesperrt")
	DirAccess.remove_absolute(FOLDER.path_join("nl/content/fast_typers.json"))
	LanguageContent.forget()
	menu.queue_free()
	lobby.queue_free()
	GameManager.mode_settings["off"] = []
	GameManager.server_language = "de"


func _swabian_note(menu: Control) -> Dictionary:
	var card: Dictionary = menu._cards.filter(func(c: Dictionary) -> bool: return c["info"].id == "fast_typers")[0]
	return card["mutations"][0]


func _set_server_language(id: String) -> void:
	NetworkManager._last_requests.clear() # ohne die Bremse gegen zu viele Anfragen
	GameManager.request_set_server_language(id)


func _test_minigames() -> void:
	_equal(MinigameRegistry.without_content("de"), [], "auf Deutsch geht alles")
	var locked := MinigameRegistry.without_content("nl")
	locked.sort()
	_equal(locked, SHARED, "gesperrt ohne Inhalte")
	_check(not MinigameRegistry.without_content("pl").has("kritzel_raten"), "Inhalt zählt nicht")
	_check(["fast_typers", "spelling_bee"].all(MinigameRegistry.without_content("pl").has), "leere Vorlage oder kaputte Datei zählt")
	# Schwäbisch nur auf Deutsch, die anderen Mutationen überall
	for id: String in ["fast_typers", "spelling_bee"]:
		var game := MinigameRegistry.get_info(id)
		var settings := { "off": game.mutations.filter(func(m: MutationInfo) -> bool: return m.id != "schwaebisch") \
				.map(func(m: MutationInfo) -> String: return ModeSettings.key(game, m)), "chances": { id + "/schwaebisch": 100 } }
		_check(ModeSettings.roll_mutation(settings, game, 4, 0.5, "de").id == "schwaebisch", id + ": Schwäbisch fehlt auf Deutsch")
		_check(ModeSettings.roll_mutation(settings, game, 4, 0.5, "pl") == null, id + ": Schwäbisch auf Polnisch")
	for info in MinigameRegistry.all_infos():
		for mutation in info.mutations:
			_check(mutation.fits_language("pl") == (mutation.id != "schwaebisch"), "Sperre bei %s/%s" % [info.id, mutation.id])
	GameManager.server_language = "pl"
	var off := GameManager.unavailable_modes()
	_check(off.has("fast_typers") and not off.has("wissensabfrage") and not off.has("mongo_date"), "Sperre: %s" % [off])
	var drawn := {}
	var played: Array[String] = []
	for i in 60: # öfter als es Minispiele gibt, also kommt jedes mögliche dran
		var info := MinigameRegistry.pick(4, played, false, off)
		played.append(info.id)
		drawn[info.id] = true
	_check(drawn.has("kritzel_raten") and not drawn.has("fast_typers") and not drawn.has("spelling_bee")
			and not drawn.has("pointen_battle"), "Auslosung")
	# Abstimmung: nur ein Sprachspiel an, dazu drei andere
	GameManager.mode_settings["off"] = MinigameRegistry.all_infos().map(func(i: MinigameInfo) -> String: return i.id) \
			.filter(func(id: String) -> bool: return id not in ["fast_typers", "malerei", "bodenlava", "flieger"])
	for i in 30:
		var options := MinigameRegistry.pick_several(3, 4, [] as Array[String], false, GameManager.unavailable_modes())
		_check(options.size() == 3 and not options.has("fast_typers"), "Abstimmung: %s" % [options])
	GameManager.mode_settings["off"] = []
	GameManager.server_language = "de"
