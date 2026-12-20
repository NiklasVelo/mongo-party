extends RefCounted
## Werkzeug für den Server-Betreiber: Spieler ansehen, Stücke freischalten, eine neue UID auf
## eine alte umstellen. Aufruf über tools/server_spieler.sh oder direkt:
##   MongoParty.x86_64 --headless -- --admin liste
## Darf laufen, während der Server läuft (gleicher Benutzer, gleiches HOME wie der Server).

const PlayerStore := preload("res://core/player_store.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")

const HELP := """Befehle:
  liste                         alle Spieler, zuletzt gesehene zuerst
  zeige SPIELER                 Zähler und Freischaltungen eines Spielers
  stuecke                       alle Kennungen der Kosmetik-Stücke
  freischalten SPIELER STÜCK…   Stücke freischalten (mehrere möglich)
  umstellen NEU ALT             neuer Rechner: NEU spielt mit dem Stand von ALT weiter
  loesen NEU                    „umstellen“ wieder aufheben
  uebernahme TAGE               alten lokalen Fortschritt noch so lange annehmen, 0 = nicht mehr
SPIELER, NEU und ALT: die UID, ihr Anfang (ab 4 Zeichen) oder der Name, wenn er eindeutig ist."""

var _store: PlayerStore


func _init(store: PlayerStore) -> void:
	_store = store


## Führt den Befehl aus. Liefert { "ok": bool, "text": String }.
func run(args: PackedStringArray) -> Dictionary:
	var command := args[0] if not args.is_empty() else "hilfe"
	var rest := args.slice(1)
	match command:
		"liste":
			return _done(_list())
		"stuecke":
			return _done("\n".join(CosmeticRegistry.all().map(
					func(c: RefCounted) -> String: return "%-24s %s" % [c.id, c.title])))
		"zeige" when rest.size() == 1:
			return _with_player(rest[0], func(uid: String) -> Dictionary: return _done(_show(uid)))
		"freischalten" when rest.size() >= 2:
			return _with_player(rest[0], func(uid: String) -> Dictionary:
				for id in rest.slice(1):
					var error := _store.unlock(uid, id)
					if error != "":
						return _fail(error)
				return _done("Freigeschaltet für %s: %s. Wirkt, sobald der Spieler neu verbindet."
						% [_label(uid), ", ".join(rest.slice(1))]))
		"umstellen" when rest.size() == 2:
			return _with_player(rest[0], func(new_uid: String) -> Dictionary:
				return _with_player(rest[1], func(old_uid: String) -> Dictionary:
					return _result(_store.link(new_uid, old_uid),
							"%s spielt jetzt mit dem Stand von %s. Wirkt, sobald der Spieler neu verbindet."
							% [_label(new_uid), _label(old_uid)])))
		"loesen" when rest.size() == 1:
			return _with_player(rest[0], func(uid: String) -> Dictionary:
				return _result(_store.unlink(uid), "%s hat wieder den eigenen Stand." % _label(uid)))
		"uebernahme" when rest.size() == 1 and rest[0].is_valid_int() and rest[0].to_int() >= 0:
			return _result(_store.set_import_days(rest[0].to_int()), "Übernahme " + _import_text())
	return { "ok": command == "hilfe", "text": HELP }


func _done(text: String) -> Dictionary:
	return { "ok": true, "text": text }


func _fail(text: String) -> Dictionary:
	return { "ok": false, "text": "FEHLER: " + text }


func _result(error: String, text: String) -> Dictionary:
	return _done(text) if error == "" else _fail(error)


func _with_player(text: String, action: Callable) -> Dictionary:
	var found := _store.find(text)
	if found.is_empty():
		return _fail("Kein Spieler passt zu „%s“ (siehe „liste“)." % text)
	if found.size() > 1:
		return _fail("Mehrere Spieler passen zu „%s“, bitte die UID nehmen:\n%s" % [text, "\n".join(found.map(_label))])
	return action.call(found[0])


func _label(uid: String) -> String:
	return "%s (%s)" % [_store.get_entry(uid)["name"], uid]


func _import_text() -> String:
	var until := _store.get_import_until()
	return "alten Fortschritts: offen bis einschließlich " + until if _store.import_open() \
			else "alten Fortschritts: geschlossen"


func _list() -> String:
	var lines: PackedStringArray = ["Datei: " + ProjectSettings.globalize_path(_store.path), "Übernahme " + _import_text()]
	for uid in _store.get_uids():
		var entry := _store.get_entry(uid)
		var line := "%s  %-18s zuletzt %s  %d Stücke, %d Runden" % [uid, entry["name"], entry["last_seen"],
				entry["cosmetics"]["unlocked"].size(), entry["cosmetics"]["counts"]["rounds"]]
		if _store.get_alias(uid) != "":
			line += "  -> umgestellt auf " + _store.get_alias(uid)
		elif entry["imported"] != "":
			line += "  (Fortschritt übernommen " + entry["imported"] + ")"
		lines.append(line)
	if lines.size() == 2:
		lines.append("Noch kein Spieler.")
	return "\n".join(lines)


func _show(uid: String) -> String:
	var lines: PackedStringArray = [_label(uid)]
	if _store.get_alias(uid) != "":
		lines.append("umgestellt auf %s, dessen Stand:" % _label(_store.resolve(uid)))
	var data := _store.get_progress(uid)
	for key: String in data["counts"]:
		lines.append("  %-12s %d" % [key, data["counts"][key]])
	lines.append("  Battle Pass  Stufe %d, %d EP, %d Mongo-Münzen" % [data["pass"]["tier"], data["pass"]["xp"], data["pass"]["coins"]])
	lines.append("  Freigeschaltet: " + ", ".join(data["unlocked"]))
	return "\n".join(lines)
