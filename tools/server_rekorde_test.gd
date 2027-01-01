extends Node
## Eigene Rekordliste eines selbst betriebenen Servers (docs/serverliste.md), ohne Fenster und ohne echten Dienst:
##   godot --headless --path . res://tools/server_rekorde_test.tscn -- --accounts-url http://127.0.0.1:1
## Runde auf dem eigenen Server: Rekord in seiner Datei, nichts an den Konto-Dienst (Gegenprobe: dieselbe Runde offiziell);
## Neustart; wer löschen darf; was ein böser Server schickt; Anzeige mit Servername; Fenster (Deutsch, Englisch, Controller).
## Das echte Netz mit echtem Dienst: tools/server_rekorde_lauf.sh
## Testlauf-Argumente: --accounts-url http://127.0.0.1:1

const CmdLine := preload("res://core/cmdline.gd")
const Highscores := preload("res://core/highscores.gd")
const ServerRecords := preload("res://core/server_records.gd")
const AccountReporter := preload("res://core/account/account_reporter.gd")
const Panel_ := preload("res://ui/server_records_panel.gd")
const OwnWindows := preload("res://ui/server_own_windows.gd")
const Lobby := preload("res://lobby/lobby_screen.tscn")
const OverlayScene := preload("res://ui/round_overlay.tscn")
const CoinDisplay := preload("res://ui/coin_display.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const ID := "7e577e577e577e57"
const OTHER_ID := "7e577e577e577e58"
const KEY := "mongo-server-nur-zum-testen-0123456789"
const TITLE := "Annas Keller"
const DAY := "2026-12-31"

var _failed := 0
var _checks := 0
var _ui: CanvasLayer
var _reporter := FakeReporter.new()


class FakeReporter extends AccountReporter:
	var sent: Array = []
	var bodies := {} # Pfad -> letzte Meldung
	var round_body := {}

	func send(path: String, body: Dictionary) -> void:
		sent.append(path)
		bodies[path] = body
		if body.get("kind") == "round":
			round_body = body


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	PartyTheme.install()
	get_tree().node_added.connect(PartyTheme.on_node_added)
	Account._persist = false
	_clean()
	_ui = CanvasLayer.new()
	add_child(_ui)
	_test_store()
	_test_text()
	_test_hostile()
	await _test_rounds()
	_test_delete()
	_test_limits()
	await _test_client()
	await _test_panel()
	await _test_coins()
	_clean()
	_reporter.free()
	print("Rekorde je Server: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed else 0)


func _clean() -> void:
	for id: String in [ID, OTHER_ID]:
		for ending: String in ["", ".neu", ".kaputt"]:
			DirAccess.remove_absolute(ServerRecords.file_of(id) + ending)


# --- Speicher -----------------------------------------------------------------------------------------

func _test_store() -> void:
	var store := Highscores.new(ServerRecords.file_of(ID))
	store.set_label("lasertag/4 Spieler", Loc.msg_n("%d Spieler", "%d Spieler", 4))
	store.submit("lasertag/4 Spieler", 7.0, "Anna", false, DAY)
	store.submit_board("kartrennen", [{ "value": 30.0, "name": "Ben" }, { "value": 28.5, "name": "Anna" }], true, DAY)
	var again := Highscores.new(ServerRecords.file_of(ID))
	var all := again.all_entries()
	_check(all.map(func(e: Dictionary) -> Array: return [e["key"], e["board"], e["place"], e["name"]])
			== [["kartrennen", true, 1, "Anna"], ["kartrennen", true, 2, "Ben"], ["lasertag/4 Spieler", false, 1, "Anna"]], "alle Einträge: %s" % [all])
	_check(Loc.german(all[2]["label"]) == "4 Spieler", "Variante nach dem Neustart: %s" % [all[2]["label"]])
	again.remove("kartrennen", "Anna")
	_check(Highscores.new(again.path).get_board("kartrennen").map(func(e: Dictionary) -> String: return e["name"]) == ["Ben"], "ein Platz gelöscht")
	_check(not Highscores.new(again.path).get_record("lasertag/4 Spieler").is_empty(), "der Rest bleibt")
	again.remove("lasertag/4 Spieler")
	_check(Highscores.new(again.path).get_record("lasertag/4 Spieler").is_empty(), "Rekord gelöscht")
	again.clear()
	_check(Highscores.new(again.path).all_entries().is_empty(), "alles gelöscht")
	_clean()


# --- Was ein böser Server schickt ---------------------------------------------------------------------

func _test_text() -> void:
	for case: Array in [["Anna", "Anna"], ["[b]Fett[/b]", "(b)Fett(/b)"], ["a\nb\tc", "a b c"], [char(0x202E) + "böse" + char(0x200B), "böse"], ["  viel   Platz ", "viel Platz"],
			["e" + char(0x301).repeat(30), "e" + char(0x301).repeat(2)], ["日本 🎉", "日本 🎉"], [42, ""], [null, ""], [["x"], ""]]:
		_check(ServerRecords.clean_text(case[0], 40) == case[1], "Text %s wird „%s“" % [var_to_str(case[0]), ServerRecords.clean_text(case[0], 40)])
	_check(ServerRecords.clean_text("W".repeat(100000), 40).length() == 40, "zu langer Text wird gekürzt")
	for case: Array in [[DAY, DAY], ["2026-1-1", ""], ["99999-12-3", ""], ["abcd-ef-gh", ""], ["-1-1-1-1-1", ""], [5, ""]]:
		_check(ServerRecords._clean_date(case[0]) == case[1], "Datum %s" % [case[0]])


func _test_hostile() -> void:
	var good := { "value": 12.5, "name": "Anna", "date": DAY }
	for value: Variant in [NAN, INF, -1.0, 0, 1e300, "12", null, [1], {}]:
		_check(ServerRecords.clean_entry(good.merged({ "value": value }, true)).is_empty(), "Wert %s wird angenommen" % [value])
	for raw: Variant in [null, 5, "x", [], {}, { "name": "x" }]:
		_check(ServerRecords.clean_entry(raw).is_empty() and ServerRecords.clean_row(raw).is_empty(), "Eintrag %s" % [raw])
		ServerRecords.clean_record(raw)
		ServerRecords.clean_board(raw)
	_check(ServerRecords.clean_board({ "entries": "x" }).is_empty(), "Bestenliste ohne Liste")
	var record := ServerRecords.clean_record(good.merged({ "broken": "ja", "old": 5, "variant": ["x"], "extra": "y" }))
	_check(record == good.merged({ "variant": {} }), "Rekord: %s" % record)
	record = ServerRecords.clean_record(good.merged({ "broken": true, "old": { "value": 1, "name": "[url]x[/url]", "date": 3 }, "variant": Loc.msg("[b]%s[/b]", ["x"]) }))
	_check(record["old"] == { "value": 1.0, "name": "(url)x(/url)", "date": "" } and record["variant"] == "(b)x(/b)", "alter Rekord: %s" % record)
	var board := ServerRecords.clean_board({ "title": Loc.msg("Schnellste Runde"), "entries": range(500).map(func(i: int) -> Variant:
			return "Unsinn" if i == 0 else good.merged({ "new": 1 if i == 1 else true })) })
	_check(board["entries"].size() == 9 and not board["entries"][0].has("new") and board["entries"][1]["new"] == true
			and board["title"] == Loc.msg("Schnellste Runde"), "Bestenliste: %s" % board)
	# Zeilen der ganzen Liste
	var row := good.merged({ "key": "kartrennen", "ref": "r".repeat(99), "place": 7e9, "board": "ja" })
	var clean := ServerRecords.clean_row(row)
	_check(clean["ref"].length() == 16 and clean["place"] == 1 and clean["board"] == false, "Zeile: %s" % clean)
	_check(ServerRecords.clean_row(row.merged({ "key": "gibt_es_nicht" }, true)).is_empty(), "unbekanntes Minispiel")
	_check(ServerRecords.clean_row(row.merged({ "key": "kartrennen/[b]x" }, true))["variant"] == "(b)x", "Variante aus dem Schlüssel")
	# Ungefragt oder zu viel
	var records := GameManager.server_records
	var got := []
	var take := func(rows: Array, more: bool) -> void: got.append([rows.size(), more])
	records.list_received.connect(take)
	records._rpc_list([row], false)
	_check(got.is_empty(), "ungefragt nimmt niemand eine Liste an")
	records._asked = true
	var many := []
	many.resize(5000)
	many.fill(row)
	records._rpc_list(many, false)
	_check(got == [[ServerRecords.MAX_ROWS, true]], "zu viele Zeilen: %s" % [got])
	records.list_received.disconnect(take)
	records.reset()


# --- Runden -------------------------------------------------------------------------------------------

func _test_rounds() -> void:
	var main := Node.new()
	main.name = "Main"
	var world := Node3D.new()
	world.name = "World"
	main.add_child(world)
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	GameManager.set_process(false) # die Phasen schaltet der Test
	CmdLine.get_args()["minigame"] = "tasten_duell"
	CmdLine.get_args()["mutation"] = "aus"
	PlayerProfiles._reporter = _reporter
	NetworkManager.mode = NetworkManager.Mode.SERVER
	for id: int in [2, 3]:
		NetworkManager.players[id] = { "name": "S%d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
		NetworkManager._accounts[id] = "konto%d" % id
	var central := Highscores.new()
	central.submit("tasten_duell", 60.0, "Zentral", false, DAY)
	GameManager._highscores = central
	GameManager._remote_records_loaded = true
	var before := var_to_str(CosmeticProgress.get_claimed_coins())

	# Ohne Antwort des Dienstes: weder eigene noch zentrale Rekorde
	Account.use_hosted_key(KEY)
	await _round({ 2: 50, 3: 20 })
	_check(GameManager.record.is_empty(), "ohne Server-ID: %s" % GameManager.record)

	# Eigener Server
	Account.server_id = ID
	Account.hosted = { "hosted": true, "title": TITLE }
	await _start()
	_check(GameManager.record == { "variant": {} }, "zeigt nicht den zentralen Rekord: %s" % GameManager.record)
	_check(GameManager._get_state()["own_records"] == true, "sagt den Spielern, wessen Rekorde das sind")
	_finish({ 2: 50, 3: 20 })
	PlayerProfiles.server_count(2, "tung_hits")
	_check(GameManager.record.get("broken") == true and GameManager.record.get("name") == "S2", "Rekord auf dem eigenen Server: %s" % GameManager.record)
	_check(Highscores.new(ServerRecords.file_of(ID)).get_record("tasten_duell").get("value") == 50.0, "steht in seiner Datei")
	GameManager._set_phase(GameManager.Phase.FINAL_RESULTS)
	_check(_reporter.sent.is_empty(), "nichts geht an den Konto-Dienst: %s" % [_reporter.sent])
	_check(central.get_record("tasten_duell")["name"] == "Zentral" and central.all_entries().size() == 1, "der zentrale Stand bleibt")
	_check(var_to_str(CosmeticProgress.get_claimed_coins()) == before, "Münzen bleiben")

	# Neustart: neues Objekt, dieselbe Datei
	GameManager.server_records._store = null
	await _start()
	_check(GameManager.record.get("name") == "S2" and GameManager.record.get("value") == 50.0, "nach dem Neustart: %s" % GameManager.record)
	_finish({ 2: 10, 3: 40 })
	_check(not GameManager.record.has("broken"), "weniger ist kein Rekord")
	# Ein anderer Server auf demselben Rechner hat seine eigene Liste
	Account.server_id = OTHER_ID
	await _start()
	_check(GameManager.record == { "variant": {} }, "anderer Server, andere Liste")

	# Gegenprobe: dieselbe Runde offiziell wird gemeldet und lässt die Datei in Ruhe; namenlos zählt nirgends
	var file := FileAccess.get_file_as_string(ServerRecords.file_of(ID))
	Account.hosted = {}
	Account.server_id = ""
	Account.use_hosted_key("")
	await _round({ 2: 90, 3: 20 })
	_check(_reporter.sent.is_empty() and not GameManager.record.has("broken") and GameManager.record.get("name") == "Zentral", "namenlos wie bisher: %s" % GameManager.record)
	_check(GameManager.server_records.headline() == "" and GameManager._get_state()["own_records"] == false, "ohne eigene Liste keine Überschrift")
	Account._server_key = "test"
	await _round({ 2: 90, 3: 20 })
	PlayerProfiles.server_count(2, "tung_hits")
	GameManager._set_phase(GameManager.Phase.FINAL_RESULTS)
	for path: String in ["/v1/server/records", "/v1/server/results", "/v1/server/events"]:
		_check(_reporter.sent.has(path), "Gegenprobe: offiziell meldet %s: %s" % [path, _reporter.sent])
	for body: Dictionary in [_reporter.bodies["/v1/server/records"], _reporter.round_body]: # für die Gesamtrangliste (overall.py)
		_check(body.get("game_version") == GameVersion.current() and absf(body.get("finished_at", 0) - Time.get_unix_time_from_system()) < 60.0,
				"Meldung nennt Version und Zeit: %s" % body)
	_check(central.get_record("tasten_duell")["name"] == "S2", "Gegenprobe: offiziell zählt zentral")
	_check(FileAccess.get_file_as_string(ServerRecords.file_of(ID)) == file, "offiziell ändert keine eigene Liste")
	Account._server_key = ""


func _round(counts: Dictionary) -> void:
	await _start()
	_finish(counts)


func _start() -> void:
	GameManager._set_phase(GameManager.Phase.STANDINGS)
	GameManager._start_round()
	await get_tree().process_frame


func _finish(counts: Dictionary) -> void:
	var game := GameManager.minigame
	GameManager._set_phase(GameManager.Phase.PLAYING)
	game.set("_counts", counts)
	game.set("_time_left", 0.0)
	game.call("_process", 0.01)
	game.finish_now()
	_check(GameManager.phase == GameManager.Phase.ROUND_RESULTS, "Runde endet nicht")


# --- Löschen ------------------------------------------------------------------------------------------

func _test_delete() -> void:
	Account.use_hosted_key(KEY)
	Account.server_id = ID
	Account.hosted = { "hosted": true, "title": TITLE }
	var records := GameManager.server_records
	_fill(records.store())
	NetworkManager._owners[2] = true
	var row: Dictionary = records._all_rows().filter(func(r: Dictionary) -> bool: return r["key"] == "kartrennen" and r["place"] == 1)[0]
	var count := records._all_rows().size()
	for id: int in [3, 99, 1]: # kein Besitzer, nicht da, kein Host
		records._server_delete(id, row["ref"])
		records._server_clear(id)
	_check(records._all_rows().size() == count, "wer nicht der Besitzer ist, löscht nichts")
	records._server_delete(2, "gibtsnicht")
	_check(records._all_rows().size() == count, "unbekannte Zeile löscht nichts")
	records._server_delete(2, row["ref"])
	_check(records._all_rows().size() == count - 1 and records.store().get_board("kartrennen")[0]["name"] == "Ben", "der Besitzer löscht genau eine Zeile")
	records._server_delete(2, row["ref"])
	_check(records._all_rows().size() == count - 1, "zweimal dieselbe löscht nicht die nächste")
	Account.use_hosted_key("") # namenlos oder offiziell: nie
	records._server_clear(2)
	_check(Highscores.new(ServerRecords.file_of(ID)).all_entries().size() == count - 1, "ohne eigenen Server löscht niemand")
	Account.use_hosted_key(KEY)
	records._server_clear(2)
	_check(records._all_rows().is_empty() and Highscores.new(ServerRecords.file_of(ID)).all_entries().is_empty(), "der Besitzer löscht alles, auch in der Datei")
	NetworkManager._owners.clear()
	_fill(records.store())
	ServerRecords.forget("../rekorde")
	ServerRecords.forget(ID)
	_check(not FileAccess.file_exists(ServerRecords.file_of(ID)), "gelöschter Server nimmt seine Liste mit")
	records._store = null


func _fill(store: Highscores) -> void:
	store.submit_board("kartrennen", [{ "value": 28.5, "name": "Anna" }, { "value": 30.0, "name": "Ben" }], true, DAY)
	store.set_label("lasertag/4 Spieler", Loc.msg_n("%d Spieler", "%d Spieler", 4))
	store.submit("lasertag/4 Spieler", 7.0, "[b]Carl[/b]", false, DAY)
	store.submit("tasten_duell", 70.0, "Wirklich langer Name & Noch einer & Und noch einer & Und der Vierte", false, DAY)


func _test_limits() -> void:
	var records := GameManager.server_records
	for i in 400:
		records.store()._records["lasertag/%d" % i] = { "value": 5.0, "name": "S", "date": DAY }
	var got := []
	var take := func(rows: Array, more: bool) -> void: got.append([rows.size(), more])
	records.list_received.connect(take)
	NetworkManager.mode = NetworkManager.Mode.HOST # Host fragt sich selbst
	records.request_list()
	NetworkManager.mode = NetworkManager.Mode.SERVER
	_check(got == [[ServerRecords.MAX_ROWS, true]], "der Server schickt höchstens %d Zeilen: %s" % [ServerRecords.MAX_ROWS, got])
	records.list_received.disconnect(take)
	records._store = null


# --- Anzeige beim Spieler -----------------------------------------------------------------------------

func _test_client() -> void:
	await _start()
	_finish({ 2: 80, 3: 20 })
	var state: Dictionary = bytes_to_var(var_to_bytes(GameManager._get_state()))
	Account.hosted = {}
	Account.server_id = ""
	Account.use_hosted_key("")
	NetworkManager.mode = NetworkManager.Mode.CLIENT
	NetworkManager.joined_as_guest = false
	var evil := "[b]" + "W".repeat(400) + "\nx"
	# offiziell?, Name vom Dienst, Überschrift, wird gesäubert
	for case: Array in [[false, TITLE, "Rekorde auf „Annas Keller“", true], [false, "", "Rekorde dieses Servers", true], [false, "[b]x", "Rekorde auf „(b)x“", true],
			[true, "", "", false]]:
		Account.joined_official = case[0]
		Account.joined_title = case[1]
		state["own_records"] = not case[0]
		state["record"]["name"] = evil
		GameManager._rpc_sync_state(state.duplicate(true))
		_check(GameManager.server_records.headline() == case[2], "Überschrift: „%s“" % GameManager.server_records.headline())
		_check((GameManager.record["name"] != evil) == case[3], "gesäubert nur bei fremden Servern: %s" % [case])
		var overlay := OverlayScene.instantiate()
		_ui.add_child(overlay)
		_check((case[2] != "") == _texts(overlay).any(func(t: String) -> bool: return t.begins_with("Rekorde ")) and _texts(overlay).has("NEUER REKORD!"), "Ergebnis nennt den Server: %s" % [case])
		_check(overlay.find_children("*", "RichTextLabel", true, false).all(func(l: RichTextLabel) -> bool: return not l.text.contains("WWWW")), "keine Formatierung")
		overlay.free()
	Account.joined_official = false
	Account.joined_title = TITLE
	state["phase"] = GameManager.Phase.COUNTDOWN
	state["record"] = "Unsinn"
	state["board"] = { "title": Loc.msg("Schnellste Runde"), "entries": [{ "value": 28.5, "name": "Anna", "date": DAY }] }
	GameManager._rpc_sync_state(state)
	_check(GameManager.record.is_empty() and GameManager.board["entries"].size() == 1, "Unsinn statt Rekord")
	GameManager._on_disconnected("")
	_check(not GameManager.server_records.shown(), "nach dem Trennen ist alles wie vorher")
	# Ladescreen
	NetworkManager.mode = NetworkManager.Mode.SERVER
	Account.use_hosted_key(KEY)
	Account.server_id = ID
	Account.hosted = { "hosted": true, "title": TITLE }
	await _start()
	var intro := OverlayScene.instantiate()
	_ui.add_child(intro)
	await get_tree().process_frame
	_check(_texts(intro).has("Rekorde auf „Annas Keller“") and _texts(intro).any(func(t: String) -> bool: return t.begins_with("Rekord: 80")), "Ladescreen: %s" % [_texts(intro)])
	intro.free()
	GameManager._set_phase(GameManager.Phase.STANDINGS)
	GameManager._server_return_to_lobby()
	# Der Name kommt vom Dienst, mit dem Ticket
	Account._note_official({ "ok": true, "error": "", "data": { "official": false, "title": TITLE } })
	_check(Account.joined_title == TITLE, "Name aus der Antwort des Dienstes")
	for data: Dictionary in [{ "official": true, "title": TITLE }, { "official": false }]:
		Account._note_official({ "ok": true, "error": "", "data": data })
		_check(Account.joined_title == "", "kein Name bei %s" % data)
	Account.joined_official = true


# --- Fenster ------------------------------------------------------------------------------------------

func _test_panel() -> void:
	var records := GameManager.server_records
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.set("_joined", true)
	for id in range(1, 13):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": false, "order": id, "cosmetics": {} }
	Account.hosted = { "hosted": true, "title": "Ein ziemlich langer Servername 32", "reachable": false }
	for lang: String in ["de", "en"]:
		Languages.apply(lang)
		for pad: bool in [false, true]:
			MenuPad.using = pad
			for owner_: bool in [false, true]:
				var what := "%s%s%s" % [lang, ", Controller" if pad else "", ", Besitzer" if owner_ else ""]
				records.store().clear()
				_fill(records.store())
				NetworkManager._set_moderate(owner_)
				var lobby: Control = Lobby.instantiate()
				_ui.add_child(lobby)
				await get_tree().process_frame
				_check(lobby._records_button.visible, "Knopf in der Lobby (%s)" % what)
				await _check_inside(lobby, "Lobby (%s)" % what)
				lobby._records_button.pressed.emit()
				await _wait(0.1)
				var panel: Panel_ = lobby.get_child(-1)
				_check(panel._rows.size() == 4 and panel.list.get_child_count() == 4, "vier Zeilen (%s): %d" % [what, panel._rows.size()])
				_check(panel.clear_button.visible == owner_ and panel.list.find_children("*", "Button", true, false).size() == (4 if owner_ else 0),
						"löschen nur für den Besitzer (%s)" % what)
				_check(_texts(panel).any(func(t: String) -> bool: return t.contains("[b]Carl")) == false, "Namen gesäubert")
				_check(_texts(panel).any(func(t: String) -> bool: return t.contains("4 players" if lang == "en" else "4 Spieler")), "Variante in der eigenen Sprache (%s)" % what)
				_check_language(panel, lang, what)
				await _check_inside(panel, "Fenster (%s)" % what)
				if owner_:
					await _delete_in(panel)
				panel.on_back()
				lobby.queue_free()
				await get_tree().process_frame
		var key_window := OwnWindows.Key.new()
		_ui.add_child(key_window)
		await _wait(0.1)
		_check(_texts(key_window).any(func(t: String) -> bool: return t.ends_with(" FILE" if lang == "en" else " DATEI")), "Schlüssel-Fenster (%s)" % lang)
		_check_language(key_window, lang, "Schlüssel-Fenster")
		key_window.free()
	MenuPad.using = false
	Languages.apply("de")
	# Ohne eigenen Server ist der Knopf nicht da
	Account.use_hosted_key("")
	var plain: Control = Lobby.instantiate()
	_ui.add_child(plain)
	await get_tree().process_frame
	_check(not plain._records_button.visible, "Lobby ohne eigenen Server wie bisher")
	plain.free()
	NetworkManager.players.clear()
	NetworkManager.set("_joined", false)
	NetworkManager.mode = NetworkManager.Mode.OFFLINE


func _delete_in(panel: Panel_) -> void:
	var delete: Button = panel.list.find_children("*", "Button", true, false)[1]
	delete.grab_focus()
	delete.pressed.emit()
	await get_tree().process_frame
	_check(panel._rows.size() == 4, "der erste Druck fragt nur nach")
	delete.pressed.emit()
	await get_tree().process_frame
	_check(panel._rows.size() == 3 and panel._status.text != "", "der zweite löscht")
	var focus := get_viewport().gui_get_focus_owner()
	_check(focus != null and panel.list.is_ancestor_of(focus), "der Fokus bleibt in der Liste")
	panel.filter.select(1)
	panel.filter.item_selected.emit(1)
	_check(panel.list.get_child_count() == 1, "Auswahl nach Minispiel")
	panel.clear_button.pressed.emit()
	await get_tree().process_frame
	_check(panel._rows.size() == 3, "auch „Alle löschen“ fragt erst nach")
	panel.clear_button.pressed.emit()
	await get_tree().process_frame
	_check(panel._rows.is_empty() and panel.clear_button.disabled and panel.list.get_child_count() == 1, "alles gelöscht")


## Die Münzanzeige des Menüs liegt nie über einem Fenster der Serverliste.
func _test_coins() -> void:
	var coins := CoinDisplay.new()
	_ui.add_child(coins)
	var window := OwnWindows.Bans.new()
	_ui.add_child(window)
	await get_tree().process_frame
	_check(window.z_index >= coins.z_index and window.get_index() > coins.get_index(), "das Fenster liegt über der Münzanzeige")
	coins.free()
	window.free()


# --- Hilfen -------------------------------------------------------------------------------------------

func _texts(root: Node) -> Array:
	return root.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)


## Englisch: Kein fester Text darf deutsch stehen bleiben.
func _check_language(root: Node, lang: String, what: String) -> void:
	if lang != "en":
		return
	for node: Control in root.find_children("*", "Control", true, false):
		var text := str(node.get(&"text")) if node is Label or node is Button else ""
		if node.auto_translate_mode != Node.AUTO_TRANSLATE_MODE_DISABLED:
			text = node.atr(text)
		for part: String in ["ä", "ö", "ü", "ß", "„", "Rekord", "Löschen", "Platz", "Spieler", "DATEI"]:
			_check(not text.contains(part), "deutscher Rest (%s): „%s“" % [what, text])


func _check_inside(root: Control, what: String) -> void:
	await _wait(0.45) # Fenster blenden ein
	var screen := Rect2(Vector2.ZERO, root.get_viewport_rect().size).grow(1.0)
	for control: Control in root.find_children("*", "Control", true, false):
		if not control.is_visible_in_tree() or control is ColorRect or _scrolls(control, root):
			continue
		_check(screen.encloses(control.get_global_rect()), "%s: %s „%s“ ragt aus dem Bild: %s" % [what, control.get_class(),
				control.get(&"text") if control.get(&"text") != null else "", control.get_global_rect()])
	for button: Button in root.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and not button.clip_text:
			_check(button.size.x + 0.5 >= button.get_combined_minimum_size().x, "%s: „%s“ ist abgeschnitten" % [what, button.text])


func _scrolls(control: Control, root: Control) -> bool:
	var node := control.get_parent()
	while node and node != root:
		if node is ScrollContainer or node is PartyBackground:
			return true
		node = node.get_parent()
	return control is PartyBackground


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		print("FEHLER  ", what)
