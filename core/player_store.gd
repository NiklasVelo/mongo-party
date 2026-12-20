extends RefCounted
## Spieler-Speicher des Servers: je UID letzter Name, Kosmetik-Fortschritt und Getragenes.
## Ohne Autoloads. Benutzt vom Autoload PlayerProfiles (nur auf dem Server) und vom Werkzeug
## core/player_admin.gd.
##
## Datei (JSON): { "version": 1, "import_until": Tag, "players": { UID: { "name", "first_seen",
## "last_seen", "imported", "cosmetics" (Aufbau: CosmeticStats, darin "pass": Battle Pass und
## Mongo-Münzen) } }, "aliases": { UID: alte UID } }
##
## Vor jedem Zugriff wird die Datei neu gelesen, nach jeder Änderung gleich geschrieben. So darf
## das Werkzeug sie auch ändern, während der Server läuft. Fehlt sie, ist sie kaputt oder nicht
## schreibbar, geht das Spiel trotzdem weiter (wie bei core/highscores.gd).

const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const CosmeticStats := preload("res://core/cosmetics/cosmetic_stats.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const PlayerIdentity := preload("res://core/player_identity.gd")
const BattlePass := preload("res://core/battle_pass/battle_pass.gd")

const PATH := "user://spieler.json"
## So lange nach dem Anlegen der Datei übernimmt der Server alten lokalen Fortschritt. Danach
## nicht mehr: Sonst könnte man sich jederzeit mit neuer UID und bearbeiteter Datei alles geben.
const IMPORT_DAYS := 30
## Schutz vor einer vollgeschriebenen Datei; wer danach neu kommt, spielt als Gast.
const MAX_PLAYERS := 1000
const MAX_NAME_LENGTH := 32
const MAX_ALIAS_HOPS := 20

var path := PATH
var _players: Dictionary = {}
var _aliases: Dictionary = {}
var _import_until := ""
## false: Die vorhandene Datei ist nicht lesbar, dann auch nicht überschreiben.
var _can_save := true
## Im Speicher steht etwas, das noch nicht in der Datei ist.
var _unsaved := false


func _init(file_path: String = PATH) -> void:
	path = file_path
	_import_until = day(IMPORT_DAYS)
	_load()


## Heute plus so viele Tage, „2026-12-31“.
static func day(offset: int = 0) -> String:
	return Time.get_date_string_from_unix_time(
			Time.get_unix_time_from_datetime_string(Time.get_date_string_from_system()) + offset * 86400)


# --- Spiel ---------------------------------------------------------------------------------

## Die UID, unter der dieser Spieler geführt wird (nach einer Umstellung die alte).
func resolve(uid: String) -> String:
	_load()
	return _resolve(uid)


## Spieler hat sich angemeldet. false: Die Datei ist voll, er spielt als Gast.
func join(uid: String, player_name: String) -> bool:
	_load()
	var entry := _entry(uid)
	if entry.is_empty():
		return false
	entry["name"] = player_name.left(MAX_NAME_LENGTH)
	entry["last_seen"] = day()
	# Was seit dem letzten Mal dazugekommen ist (neue Stücke im Spiel), ohne Meldung
	CosmeticStats.collect_unlocks(entry["cosmetics"])
	_save()
	return true


## Kosmetik-Fortschritt (Aufbau: CosmeticStats); unbekannte UID = ganz am Anfang.
func get_progress(uid: String) -> Dictionary:
	_load()
	var entry: Dictionary = _players.get(_resolve(uid), {})
	return entry["cosmetics"].duplicate(true) if not entry.is_empty() else start_progress()


static func start_progress() -> Dictionary:
	var data := CosmeticStats.normalize(null)
	CosmeticStats.collect_unlocks(data)
	return data


func set_equipped(uid: String, ids: Dictionary) -> void:
	_load()
	var entry: Dictionary = _players.get(_resolve(uid), {})
	if not entry.is_empty() and entry["cosmetics"]["equipped"] != ids:
		entry["cosmetics"]["equipped"] = ids.duplicate()
		_save()


## Zählt eine Runde (siehe CosmeticStats.add_round) und gibt Battle-Pass-EP dafür. seconds:
## Spielzeit der Runde, vom Server gemessen. Liefert {} (zählt nicht) oder
## { "fresh": [neu freigeschaltete Kosmetiks], "tiers": [neu erreichte Pass-Stufen] }.
func add_round(uid: String, results: Array, id: int, minigame_id: String, team_mode: bool, key: String,
		seconds := 0.0) -> Dictionary:
	_load()
	var entry := _entry(uid)
	if entry.is_empty():
		return {}
	var data: Dictionary = entry["cosmetics"]
	var before: Dictionary = data["counts"].duplicate()
	if not CosmeticStats.add_round(data, results, id, minigame_id, team_mode, key):
		return {}
	BattlePass.add_xp(data, BattlePass.round_xp(data["counts"]["points"] - before["points"],
			data["counts"]["wins"] > before["wins"], seconds))
	return _counted(entry)


## Zählt ein Ereignis (siehe CosmeticStats.add_count), Ergebnis wie add_round.
func add_count(uid: String, key: String, amount := 1) -> Dictionary:
	_load()
	var entry := _entry(uid)
	if entry.is_empty() or not CosmeticStats.add_count(entry["cosmetics"], key, amount):
		return {}
	return _counted(entry)


## Zählt eine Partie (siehe CosmeticStats.add_match), Ergebnis wie add_round.
func add_match(uid: String, standings: Array, player_name: String, key: String) -> Dictionary:
	_load()
	var entry := _entry(uid)
	if entry.is_empty():
		return {}
	var data: Dictionary = entry["cosmetics"]
	var match_wins: int = data["counts"]["match_wins"]
	if not CosmeticStats.add_match(data, standings, player_name, key):
		return {}
	BattlePass.add_xp(data, BattlePass.match_xp(data["counts"]["match_wins"] > match_wins))
	return _counted(entry)


func _counted(entry: Dictionary) -> Dictionary:
	var tiers := BattlePass.advance(entry["cosmetics"])
	var fresh := CosmeticStats.collect_unlocks(entry["cosmetics"])
	_save()
	return { "fresh": fresh, "tiers": tiers }


# --- Einmalige Übernahme des alten lokalen Fortschritts ---------------------------------------

func import_open() -> bool:
	return day() <= _import_until


func wants_import(uid: String) -> bool:
	if uid.begins_with("konto:"): # Konten fangen neu an (docs/plan-konten.md), keine Übernahme
		return false
	_load()
	var entry: Dictionary = _players.get(_resolve(uid), {})
	return import_open() and not entry.is_empty() and entry["imported"] == ""


## Übernimmt den Fortschritt, den der Client mitbringt, je UID nur einmal. true = übernommen.
func import_progress(uid: String, raw: Dictionary) -> bool:
	if not wants_import(uid):
		return false
	var entry := _entry(uid)
	entry["imported"] = day()
	CosmeticStats.merge(entry["cosmetics"], CosmeticStats.plausible(raw))
	CosmeticStats.collect_unlocks(entry["cosmetics"])
	_save()
	return true


# --- Werkzeug (core/player_admin.gd) -------------------------------------------------------

func get_uids() -> Array[String]:
	_load()
	var uids: Array[String] = []
	uids.assign(_players.keys())
	uids.sort_custom(func(a: String, b: String) -> bool:
		return _players[a]["last_seen"] > _players[b]["last_seen"])
	return uids


func get_entry(uid: String) -> Dictionary:
	return _players.get(uid, {}).duplicate(true)


func get_import_until() -> String:
	return _import_until


## Sucht nach UID, Anfang der UID (ab 4 Zeichen) oder genauem Namen.
func find(text: String) -> Array[String]:
	var wanted := text.strip_edges().to_lower()
	var all := get_uids()
	if all.has(wanted):
		return [wanted]
	var by_uid := all.filter(func(uid: String) -> bool: return wanted.length() >= 4 and uid.begins_with(wanted))
	if not by_uid.is_empty():
		return by_uid
	return all.filter(func(uid: String) -> bool: return str(_players[uid]["name"]).to_lower() == wanted)


## Schaltet ein Stück von Hand frei. Liefert "" oder den Grund, warum nicht.
func unlock(uid: String, cosmetic_id: String) -> String:
	_load()
	var entry: Dictionary = _players.get(_resolve(uid), {})
	if entry.is_empty():
		return "Den Spieler gibt es nicht."
	if CosmeticRegistry.get_cosmetic(cosmetic_id) == null:
		return "Das Stück „%s“ gibt es nicht." % cosmetic_id
	if not entry["cosmetics"]["unlocked"].has(cosmetic_id):
		entry["cosmetics"]["unlocked"].append(cosmetic_id)
		_save()
	return _save_error()


## Neuer Rechner: new_uid spielt ab jetzt mit dem Stand von old_uid. Was die neue inzwischen
## freigeschaltet hat, kommt dazu; ihre Zähler bleiben liegen (für unlink).
func link(new_uid: String, old_uid: String) -> String:
	_load()
	var target := _resolve(old_uid)
	if not _players.has(new_uid) or not _players.has(target):
		return "Den Spieler gibt es nicht."
	if target == new_uid:
		return "Das ist derselbe Spieler." if new_uid == old_uid else \
				"Die alte UID ist schon auf die neue umgestellt, erst mit „loesen“ aufheben."
	_aliases[new_uid] = target
	var unlocked: Array = _players[target]["cosmetics"]["unlocked"]
	for id: String in _players[new_uid]["cosmetics"]["unlocked"]:
		if not unlocked.has(id):
			unlocked.append(id)
	_save()
	return _save_error()


## Hebt link() wieder auf: Die UID hat dann wieder ihren eigenen Stand.
func unlink(new_uid: String) -> String:
	_load()
	if not _aliases.erase(new_uid):
		return "Diese UID ist nicht umgestellt."
	_save()
	return _save_error()


## Übernahme alten Fortschritts noch so viele Tage zulassen (0 = ab sofort nicht mehr).
func set_import_days(days: int) -> String:
	_load()
	_import_until = day(days) if days > 0 else ""
	_save()
	return _save_error()


func get_alias(uid: String) -> String:
	return _aliases.get(uid, "")


func _save_error() -> String:
	return "Die Datei konnte nicht gespeichert werden: " + path if _unsaved else ""


# --- Datei -------------------------------------------------------------------------------

func _resolve(uid: String) -> String:
	for i in MAX_ALIAS_HOPS:
		if not _aliases.has(uid):
			break
		uid = _aliases[uid]
	return uid


## Eintrag des Spielers (zum Ändern), bei Bedarf neu; {} = kein Platz oder keine UID.
func _entry(uid: String) -> Dictionary:
	uid = _resolve(uid)
	if not _players.has(uid):
		if not PlayerIdentity.is_uid(uid) or _players.size() >= MAX_PLAYERS:
			return {}
		_players[uid] = _normalize_entry({ "first_seen": day() })
	return _players[uid]


static func _normalize_entry(raw: Dictionary) -> Dictionary:
	var entry := {}
	for key: String in ["name", "first_seen", "last_seen", "imported"]:
		entry[key] = (raw[key] as String).left(MAX_NAME_LENGTH) if raw.get(key) is String else ""
	entry["cosmetics"] = CosmeticStats.normalize(raw.get("cosmetics"))
	return entry


## Nur brauchbare Einträge übernehmen.
func _read(data: Dictionary) -> void:
	_players = {}
	for uid: Variant in data["players"]:
		if PlayerIdentity.is_uid(uid) and data["players"][uid] is Dictionary:
			_players[uid] = _normalize_entry(data["players"][uid])
	_aliases = {}
	if data.get("aliases") is Dictionary:
		for uid: Variant in data["aliases"]:
			var target: Variant = data["aliases"][uid]
			if PlayerIdentity.is_uid(uid) and target is String and _players.has(target) and uid != target:
				_aliases[uid] = target
	_import_until = data["import_until"] if data.get("import_until") is String else ""


func _load() -> void:
	if _unsaved or not _can_save or not FileAccess.file_exists(path):
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_can_save = false
		push_warning("Spieler-Speicher nicht lesbar, Neues gilt nur bis zum Ende des Servers: " + path)
		return
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	var parsed: Variant = null
	if json.parse(text) == OK:
		parsed = json.data
	if parsed is Dictionary and parsed.get("players") is Dictionary:
		_read(parsed)
		return
	# Kaputte Datei zur Seite legen. Was im Speicher steht, wird mit der nächsten Änderung
	# neu geschrieben; direkt nach dem Start ist das nichts.
	push_warning("Spieler-Speicher ist beschädigt und wird neu angelegt: " + path)
	if DirAccess.rename_absolute(path, path + ".kaputt") != OK:
		_can_save = false


## Erst daneben schreiben, dann umbenennen: ein Absturz kann die Datei so nicht zerstören.
func _save() -> void:
	_unsaved = true
	if not _can_save:
		return
	var temp := path + ".neu"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_warning("Spieler-Speicher kann nicht gespeichert werden: " + path)
		return
	var ok := file.store_string(JSON.stringify({ "version": 1, "import_until": _import_until,
			"players": _players, "aliases": _aliases }, "\t"))
	file.flush()
	ok = ok and file.get_error() == OK
	file.close()
	if not ok or DirAccess.rename_absolute(temp, path) != OK:
		push_warning("Spieler-Speicher kann nicht gespeichert werden: " + path)
		return
	_unsaved = false
