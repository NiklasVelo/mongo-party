extends Node
## Test der festen Spieler-IDs und des Spieler-Speichers ohne Fenster (als Szene, weil das Spiel
## die Autoloads braucht):  godot --headless --path . res://tools/spieler_test.tscn
## Endet mit 0 (alles gut) oder 1. Der Weg über das echte Netz: tools/spieler_lauf.sh
## Warnungen über beschädigte oder nicht speicherbare Dateien gehören zum Test.

const PlayerIdentity := preload("res://core/player_identity.gd")
const PlayerStore := preload("res://core/player_store.gd")
const PlayerAdmin := preload("res://core/player_admin.gd")
const Stats := preload("res://core/cosmetics/cosmetic_stats.gd")
const KEY := "user://spieler_test.pem"
const KEY2 := "user://spieler_test2.pem"
const FILE := "user://spieler_test.json"
const A := "aaaa0000000000000000000000000000"
const B := "bbbb0000000000000000000000000000"
const C := "cccc0000000000000000000000000000"

var _failed := 0
var _checks := 0


func _ready() -> void:
	_clean()
	_test_identity()
	_test_plausible()
	_test_import()
	_test_files()
	_test_admin()
	_test_server()
	_test_tung_hits()
	_clean()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _clean() -> void:
	for path: String in [KEY, KEY2, FILE]:
		for ending: String in ["", ".neu", ".kaputt"]:
			if FileAccess.file_exists(path + ending):
				DirAccess.remove_absolute(path + ending)


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _fresh_store() -> PlayerStore:
	_clean()
	return PlayerStore.new(FILE)


# --- Schlüssel und Unterschrift ------------------------------------------------------------

func _test_identity() -> void:
	var me := PlayerIdentity.new(KEY)
	_check(PlayerIdentity.is_uid(me.uid) and not me.is_guest(), "keine UID: " + me.uid)
	_check(PlayerIdentity.new(KEY).uid == me.uid, "UID nach Neustart anders")
	if OS.get_name() != "Windows":
		_check(FileAccess.get_unix_permissions(KEY) == 0x180, "andere Benutzer können den Schlüssel lesen")
	var other := PlayerIdentity.new(KEY2)
	_check(other.uid != me.uid, "zwei Rechner mit derselben UID")
	var nonce := PlayerIdentity.make_challenge()
	var signature := me.sign_challenge(nonce)
	_check(PlayerIdentity.verify(me.public_key, nonce, signature) == me.uid, "richtige Unterschrift abgelehnt")
	_check(PlayerIdentity.verify(me.public_key, PlayerIdentity.make_challenge(), signature) == "", "alte Unterschrift gilt für neue Zahl")
	_check(PlayerIdentity.verify(me.public_key, nonce, other.sign_challenge(nonce)) == "", "fremde Unterschrift gilt")
	_check(PlayerIdentity.verify(other.public_key, nonce, signature) == "", "Unterschrift gilt für fremden Schlüssel")
	signature[10] ^= 1
	_check(PlayerIdentity.verify(me.public_key, nonce, signature) == "", "verfälschte Unterschrift gilt")
	_check(PlayerIdentity.verify(me.public_key, nonce, PackedByteArray()) == "", "leere Unterschrift gilt")
	for pem: String in ["", "quark", PlayerIdentity.PEM_HEADER + "x".repeat(5000)]:
		_check(PlayerIdentity.verify(pem, nonce, me.sign_challenge(nonce)) == "", "kaputter Schlüssel gilt")
	var small := Crypto.new().generate_rsa(1024)
	_check(PlayerIdentity.uid_of(small.save_to_string(true)) == "", "kurzer Schlüssel gilt")
	_check(me.sign_challenge("irgendein Text".to_utf8_buffer()).is_empty(), "Client unterschreibt beliebige Texte")
	_check(not "PRIVATE" in me.public_key, "privater Schlüssel im öffentlichen")
	# Ohne Schlüssel: Gast
	_check(PlayerIdentity.new("").is_guest() and PlayerIdentity.new("user://gibt/es/nicht.pem").is_guest(), "kein Gast")
	# Kaputte Schlüsseldatei
	_write(KEY, "quark")
	var again := PlayerIdentity.new(KEY)
	_check(not again.is_guest() and again.uid != me.uid, "nach kaputtem Schlüssel keine neue UID")
	_check(FileAccess.file_exists(KEY + ".kaputt"), "kaputter Schlüssel nicht aufgehoben")


# --- Übernahme --------------------------------------------------------------------------------

func _old_save() -> Dictionary:
	return { "version": 1, "counts": { "rounds": 25.0, "wins": 4.0, "points": 160.0, "last_places": 2.0 },
		"minigame_wins": { "showdown": 1.0 }, "unlocked": ["zylinder", "partyhut"], "equipped": { "hair": "zylinder" } }


func _test_plausible() -> void:
	var data := Stats.plausible(_old_save())
	_check(data["counts"]["rounds"] == 25 and data["counts"]["points"] == 160 and data["minigame_wins"] == { "showdown": 1 }, "echter Stand verändert")
	_check(data["unlocked"].has("zylinder") and data["equipped"] == { "hair": "zylinder" }, "Stücke verloren")
	data = Stats.plausible({ "counts": { "rounds": 1e12, "wins": 1e12, "points": 1e12, "matches": 1e12, "best_streak": NAN },
		"minigame_wins": { "showdown": 1e12, "flieger": 5, "gibtsnicht": 3 }, "unlocked": ["gibtsnicht", "../x", 5, null, "zylinder"],
		"equipped": { "hair": "gibtsnicht", "face": "grinsemaske" } })
	var counts: Dictionary = data["counts"]
	_check(counts["rounds"] == Stats.MAX_IMPORT_ROUNDS and counts["wins"] == counts["rounds"], "Riesenzahl übernommen")
	_check(counts["points"] == counts["rounds"] * 10 and counts["last_places"] == 0 and counts["best_streak"] == 0, "Zähler passen nicht zusammen")
	var wins := 0
	for n: int in data["minigame_wins"].values():
		wins += n
	_check(wins <= counts["wins"] and not data["minigame_wins"].has("gibtsnicht"), "mehr Minispielsiege als Siege")
	_check(data["unlocked"] == ["zylinder"] and data["equipped"].is_empty(), "Unbekanntes übernommen")
	var many := []
	many.resize(Stats.MAX_IMPORT_UNLOCKED + 1)
	many.fill("zylinder")
	_check(Stats.plausible({ "unlocked": many })["unlocked"].is_empty(), "riesige Liste angenommen")
	for raw: Dictionary in [{}, { "counts": 5, "minigame_wins": [], "unlocked": "x", "equipped": 3, "streak": "x" }]:
		_check(Stats.plausible(raw) == Stats.normalize(null), "Unsinn übernommen: %s" % raw)


func _test_import() -> void:
	var store := _fresh_store()
	_check(not store.wants_import(A) and not store.import_progress(A, _old_save()), "Übernahme ohne Anmeldung")
	store.join(A, "Anna")
	_check(store.wants_import(A), "neuer Spieler wird nicht gefragt")
	_check(store.import_progress(A, _old_save()), "Übernahme abgelehnt")
	var data := store.get_progress(A)
	_check(data["counts"]["rounds"] == 25 and data["unlocked"].has("zylinder") and data["unlocked"].has("cowboyhut") \
			and not data["unlocked"].has("afro"), "Fortschritt fehlt (oder Shop-Stück durch alte Siege frei)")
	# Nur einmal, auch nach Neustart und auch mit mehr
	var more := _old_save()
	more["unlocked"].append("koenigskrone")
	for s: PlayerStore in [store, PlayerStore.new(FILE)]:
		s.join(A, "Anna")
		_check(not s.wants_import(A) and not s.import_progress(A, more), "zweite Übernahme")
		_check(not s.get_progress(A)["unlocked"].has("koenigskrone"), "zweite Übernahme wirkt")
	# Ohne alte Datei ist die Übernahme auch verbraucht
	store.join(B, "Ben")
	_check(store.import_progress(B, {}) and not store.import_progress(B, _old_save()), "Übernahme nach leerer Übernahme")
	# Schon Gezähltes bleibt, nichts zählt doppelt
	store.join(C, "Cem")
	var results := [{ "id": 1, "place": 1, "points": 10 }, { "id": 2, "place": 2, "points": 7 }]
	_check(not store.add_round(C, results, 1, "flieger", false, "r1").is_empty(), "Runde zählt nicht")
	store.import_progress(C, _old_save())
	data = store.get_progress(C)
	_check(data["counts"]["rounds"] == 25 and data["minigame_wins"] == { "flieger": 1, "showdown": 1 }, "Zusammenführen falsch")
	# Frist vorbei
	store = _fresh_store()
	store.join(A, "Anna")
	_check(store.set_import_days(0) == "" and not store.wants_import(A) and not store.import_progress(A, _old_save()), "Übernahme nach der Frist")
	_check(not PlayerStore.new(FILE).import_open(), "Frist nach Neustart wieder offen")
	store.set_import_days(5)
	_check(store.wants_import(A), "Frist lässt sich nicht verlängern")


# --- Dateien ----------------------------------------------------------------------------------

func _test_files() -> void:
	var store := _fresh_store()
	store.join(A, "Anna")
	store.import_progress(A, _old_save())
	store.set_equipped(A, { "hair": "partyhut" })
	var again := PlayerStore.new(FILE)
	_check(again.get_progress(A) == store.get_progress(A) and again.get_progress(A)["equipped"] == { "hair": "partyhut" }, "Neustart verändert den Stand")
	_check(again.get_entry(A)["name"] == "Anna", "Name fehlt nach Neustart")
	_check(not FileAccess.file_exists(FILE + ".neu"), "Zwischendatei liegt noch da")
	# Datei geht während des Spiels kaputt: zur Seite, der Stand im Speicher bleibt
	_write(FILE, "{ kaputt")
	store.join(B, "Ben")
	_check(FileAccess.file_exists(FILE + ".kaputt"), "kaputte Datei nicht aufgehoben")
	_check(PlayerStore.new(FILE).get_uids().size() == 2, "Stand im Speicher ging verloren")
	# Kaputt beim Start
	for text: String in ["", "[]", "{\"players\": 5}", "\u0001\u0002"]:
		_clean()
		_write(FILE, text)
		var broken := PlayerStore.new(FILE)
		_check(broken.get_uids().is_empty() and FileAccess.file_exists(FILE + ".kaputt"), "kaputte Datei: " + text.c_escape())
		_check(broken.join(A, "Anna") and PlayerStore.new(FILE).get_uids() == [A], "nach kaputter Datei wird nicht gespeichert")
	# Einzelne kaputte Einträge
	_write(FILE, JSON.stringify({ "import_until": 7, "players": { A: { "name": 5, "cosmetics": "x" }, "kurz": {}, B: [] },
			"aliases": { B: C, C: A, A: A, "x": A } }))
	store = PlayerStore.new(FILE)
	_check(store.get_uids() == [A] and store.get_progress(A)["counts"]["rounds"] == 0, "kaputte Einträge übernommen")
	_check(store.resolve(C) == A and store.resolve(B) == B and store.resolve(A) == A, "kaputte Verweise übernommen")
	# Nicht schreibbar: geht trotzdem weiter
	store = PlayerStore.new("user://gibt/es/nicht.json")
	store.join(A, "Anna")
	store.import_progress(A, _old_save())
	_check(store.get_progress(A)["counts"]["rounds"] == 25, "ohne Datei vergisst der Server alles")
	_check(store.unlock(A, "koenigskrone") != "", "Werkzeug meldet Speicherfehler nicht")


# --- Werkzeug ---------------------------------------------------------------------------------

func _run(store: PlayerStore, line: String) -> Dictionary:
	return PlayerAdmin.new(store).run(line.split(" ", false))


func _test_admin() -> void:
	var server := _fresh_store()
	server.join(A, "Anna")
	server.import_progress(A, _old_save())
	server.join(B, "Anna 2")
	server.join(C, "Anna 2")
	var tool := PlayerStore.new(FILE) # eigener Prozess, während der Server läuft
	_check(A in _run(tool, "liste")["text"] and _run(tool, "liste")["ok"], "liste")
	_check("zylinder" in _run(tool, "stuecke")["text"], "stuecke")
	_check("zylinder" in _run(tool, "zeige anna")["text"], "zeige (Name)")
	_check(not _run(tool, "zeige aa")["ok"] and not _run(tool, "zeige gibtsnicht")["ok"], "unbekannter Spieler")
	_check(not _run(tool, "quark")["ok"] and not _run(tool, "")["text"].is_empty(), "unbekannter Befehl")
	# Freischalten
	_check(_run(tool, "freischalten bbbb koenigskrone poempel")["ok"], "freischalten")
	_check(server.get_progress(B)["unlocked"].has("poempel"), "Server merkt nichts vom Freischalten")
	server.join(A, "Anna")
	_check(PlayerStore.new(FILE).get_progress(B)["unlocked"].has("koenigskrone"), "Server überschreibt das Werkzeug")
	_check(not _run(tool, "freischalten bbbb gibtsnicht")["ok"], "unbekanntes Stück freigeschaltet")
	_check(not _run(tool, "freischalten gibtsnicht zylinder")["ok"], "unbekannter Spieler bekommt etwas")
	# Umstellen
	var several := _run(tool, "umstellen Anna~2 aaaa".replace("~", " "))
	_check(not several["ok"], "falsche Argumente angenommen")
	var ambiguous: Dictionary = PlayerAdmin.new(tool).run(["umstellen", "Anna 2", "aaaa"])
	_check(not ambiguous["ok"] and B in ambiguous["text"] and C in ambiguous["text"], "mehrdeutiger Name angenommen")
	_check(_run(tool, "umstellen bbbb aaaa")["ok"], "umstellen")
	_check(server.resolve(B) == A and server.get_progress(B) == server.get_progress(A), "Umstellung wirkt nicht")
	_check(server.get_progress(A)["unlocked"].has("poempel") and server.get_progress(A)["counts"]["rounds"] == 25, "Umstellung verliert etwas")
	_check(not server.wants_import(B) and not server.import_progress(B, _old_save()), "umgestellte UID darf noch einmal übernehmen")
	server.join(B, "Anna neu")
	_check(server.get_entry(A)["name"] == "Anna neu" and PlayerStore.new(FILE).resolve(B) == A, "Umstellung übersteht Neustart nicht")
	_check(not _run(tool, "umstellen aaaa bbbb")["ok"] and not _run(tool, "umstellen aaaa aaaa")["ok"], "Kreis angelegt")
	_check(_run(tool, "umstellen cccc bbbb")["ok"] and server.resolve(C) == A, "Kette")
	_check(_run(tool, "loesen bbbb")["ok"] and server.resolve(B) == B and server.resolve(C) == A, "loesen")
	_check(not _run(tool, "loesen bbbb")["ok"], "loesen ohne Umstellung")
	_check(_run(tool, "uebernahme 0")["ok"] and not server.wants_import(C), "uebernahme")
	_check(not _run(tool, "uebernahme x")["ok"], "uebernahme mit Unsinn")


# --- Anmeldung, Anziehen und Zählen auf dem Server -----------------------------------------------

func _login(id: int, identity: PlayerIdentity) -> void:
	var nonce := PlayerIdentity.make_challenge()
	NetworkManager._challenges[id] = nonce
	NetworkManager._server_login(id, "Spieler %d" % id, identity.public_key, identity.sign_challenge(nonce))


func _wear(id: int, ids: Dictionary) -> Dictionary:
	NetworkManager._cosmetic_times.clear()
	NetworkManager._server_set_cosmetics(id, ids)
	return NetworkManager.get_player_cosmetics(id)


func _test_server() -> void:
	var store := _fresh_store()
	PlayerProfiles._store = store
	NetworkManager.mode = NetworkManager.Mode.SERVER
	var me := PlayerIdentity.new(KEY)
	var other := PlayerIdentity.new(KEY2)
	# Anmelden, Zufallszahl gilt nur einmal
	var nonce := PlayerIdentity.make_challenge()
	var signature := me.sign_challenge(nonce)
	NetworkManager._challenges[2] = nonce
	NetworkManager._server_login(2, "Anna", me.public_key, signature)
	_check(NetworkManager.get_uid(2) == me.uid and NetworkManager.players.has(2), "Anmeldung klappt nicht")
	_check(not me.uid in str(NetworkManager.players), "UID steht in der Spielerliste für alle")
	NetworkManager._on_peer_disconnected(2)
	_check(NetworkManager.get_uid(2) == "" and not NetworkManager.players.has(2), "UID bleibt nach dem Trennen")
	NetworkManager._server_login(2, "Anna", me.public_key, signature)
	_check(not NetworkManager.players.has(2), "Zufallszahl gilt zweimal")
	# Gast
	NetworkManager._challenges[3] = PlayerIdentity.make_challenge()
	NetworkManager._server_login(3, "Gast", "", PackedByteArray())
	_check(NetworkManager.players.has(3) and NetworkManager.get_uid(3) == "", "Gast kommt nicht rein")
	_check(store.get_uids() == [me.uid], "Gast wird gespeichert")
	# Tragen: nur Freigeschaltetes, der Rest bleibt
	_login(2, me)
	_check(_wear(2, { "hair": "zylinder", "face": "grinsemaske" }).is_empty(), "Gesperrtes angezogen")
	_check(store.get_progress(me.uid)["equipped"].is_empty(), "Gesperrtes gespeichert")
	var start: Array = PlayerStore.start_progress()["unlocked"]
	var free: RefCounted = PlayerStore.CosmeticRegistry.get_cosmetic(start[0])
	var wanted := { free.slot: free.id }
	var locked_slot := "face" if free.slot != "face" else "hair"
	_check(_wear(2, { free.slot: free.id, locked_slot: "grinsemaske" if locked_slot == "face" else "zylinder" }) == wanted, "Freies abgelehnt")
	_check(_wear(3, wanted) == wanted and _wear(3, { "hair": "zylinder" }).is_empty(), "Gast trägt das Falsche")
	# Autos fürs Kartrennen: derselbe Weg, eigener Platz
	_check(_wear(3, { "kart": "auto_rakete" }).is_empty(), "Gesperrtes Auto angezogen")
	_check(_wear(3, { "kart": "auto_badewanne" }) == { "kart": "auto_badewanne" }, "Freies Auto abgelehnt")
	# Flugzeuge für Flieger: ebenso
	_check(_wear(3, { "plane": "flieger_dreidecker" }).is_empty(), "Gesperrtes Flugzeug angezogen")
	_check(_wear(3, { "plane": "flieger_rennflieger", "kart": "auto_badewanne" }) == { "plane": "flieger_rennflieger", "kart": "auto_badewanne" },
			"Freies Flugzeug abgelehnt")
	store.unlock(me.uid, "zylinder")
	_check(_wear(2, { "hair": "zylinder" }) == { "hair": "zylinder" }, "Freigeschaltetes abgelehnt")
	# Wieder da: gleich angezogen, auch nach Neustart des Servers
	NetworkManager._on_peer_disconnected(2)
	PlayerProfiles._store = PlayerStore.new(FILE)
	_login(2, me)
	_check(NetworkManager.get_player_cosmetics(2) == { "hair": "zylinder" }, "nach Neustart nicht angezogen")
	# Übernahme über den Server
	PlayerProfiles._server_import(2, _old_save())
	_check(store.get_progress(me.uid)["counts"]["rounds"] == 25, "Übernahme kommt nicht an")
	PlayerProfiles._server_import(3, _old_save())
	_check(_wear(3, { "hair": "zylinder" }).is_empty(), "Gast übernimmt Fortschritt")
	# Zählen: Runde und Partie, Gast als Gegner zählt, dieselbe UID nicht
	_login(4, me)
	_round(1, [2, 3, 4])
	_check(store.get_progress(me.uid)["counts"]["rounds"] == 26, "Runde zählt falsch (%d)" % store.get_progress(me.uid)["counts"]["rounds"])
	NetworkManager._on_peer_disconnected(3)
	_round(2, [2, 4])
	_check(store.get_progress(me.uid)["counts"]["rounds"] == 26, "gegen sich selbst gespielt zählt")
	_login(5, other)
	_round(3, [5, 2, 4])
	_check(store.get_progress(me.uid)["counts"]["rounds"] == 27 and store.get_progress(other.uid)["counts"]["wins"] == 1, "Runde mit zwei Spielern")
	GameManager.standings = [{ "name": "Spieler 5", "total": 20 }, { "name": "Spieler 2", "total": 5 }, { "name": "Spieler 4", "total": 0 }]
	GameManager.phase = GameManager.Phase.FINAL_RESULTS
	GameManager.state_changed.emit()
	_check(store.get_progress(other.uid)["counts"]["match_wins"] == 1 and store.get_progress(me.uid)["counts"]["matches"] == 1, "Partie zählt falsch")


## Runde mit dieser Reihenfolge der Plätze.
func _round(number: int, order: Array) -> void:
	GameManager.phase = GameManager.Phase.STANDINGS
	GameManager.state_changed.emit()
	GameManager.round_index = number
	GameManager.minigame_id = "flieger"
	GameManager.round_results = order.map(func(id: int) -> Dictionary:
		return { "id": id, "name": "Spieler %d" % id, "place": order.find(id) + 1, "points": 1 })
	GameManager.phase = GameManager.Phase.ROUND_RESULTS
	GameManager.state_changed.emit()


## „Triple-T“ über den Server: Treffer als Jäger zählen je UID, Gäste und das eigene zweite Fenster nicht,
## bei 25 kommt das Gesicht, und alles bleibt nach einem Neustart.
func _test_tung_hits() -> void:
	var store := _fresh_store()
	PlayerProfiles._store = store
	NetworkManager.mode = NetworkManager.Mode.SERVER
	var me := PlayerIdentity.new(KEY)
	var other := PlayerIdentity.new(KEY2)
	_login(32, me)
	_login(33, other)
	_login(34, me) # zweites Fenster derselben UID
	NetworkManager._challenges[35] = PlayerIdentity.make_challenge()
	NetworkManager._server_login(35, "Gast", "", PackedByteArray())
	var hits := func() -> int: return store.get_progress(me.uid)["counts"]["tung_hits"]
	PlayerProfiles.server_count(32, "tung_hits", 33)
	_check(hits.call() == 1, "Treffer zählt nicht")
	PlayerProfiles.server_count(32, "tung_hits", 34)
	_check(hits.call() == 1, "Treffer gegen das eigene zweite Fenster zählt")
	PlayerProfiles.server_count(35, "tung_hits", 33)
	_check(store.get_uids().size() == 2, "Gast wird gespeichert")
	PlayerProfiles.server_count(32, "rounds", 33)
	_check(store.get_progress(me.uid)["counts"]["rounds"] == 0, "fremder Zähler zählt")
	for i in 23:
		PlayerProfiles.server_count(32, "tung_hits", 33)
	_check(hits.call() == 24 and not store.get_progress(me.uid)["unlocked"].has("triple_t"), "bei 24 schon frei")
	PlayerProfiles.server_count(32, "tung_hits", 33)
	_check(hits.call() == 25 and store.get_progress(me.uid)["unlocked"].has("triple_t"), "bei 25 nicht frei")
	_check(store.get_progress(other.uid)["counts"]["tung_hits"] == 0, "Opfer bekommt den Zähler")
	# Tragen darf man es jetzt, vorher nicht
	_check(_wear(32, { "face": "triple_t" }) == { "face": "triple_t" }, "Triple-T lässt sich nicht tragen")
	_check(_wear(33, { "face": "triple_t" }).is_empty(), "Triple-T ohne Treffer getragen")
	# Neustart des Servers: Zähler und Freischaltung bleiben
	PlayerProfiles._store = PlayerStore.new(FILE)
	_check(PlayerProfiles._store.get_progress(me.uid)["counts"]["tung_hits"] == 25, "Zähler nach Neustart weg")
	_check(PlayerProfiles._store.get_progress(me.uid)["unlocked"].has("triple_t"), "Triple-T nach Neustart weg")
	for id in [32, 33, 34, 35]:
		NetworkManager._on_peer_disconnected(id)
