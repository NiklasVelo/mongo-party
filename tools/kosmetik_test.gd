extends SceneTree
## Tests der Kosmetik ohne Fenster und ohne Autoloads:
##   godot --headless --path . --script tools/kosmetik_test.gd
## Endet mit 0 (alles gut) oder 1. Vorher einmal importieren (godot --headless --import).

const Registry := preload("res://core/cosmetics/cosmetic_registry.gd")
const Stats := preload("res://core/cosmetics/cosmetic_stats.gd")
const CosmeticMesh := preload("res://core/cosmetics/cosmetic_mesh.gd")

var _failed := 0
var _checks := 0


func _initialize() -> void:
	_test_files()
	_test_network_values()
	_test_broken_saves()
	_test_old_save()
	_test_counting()
	_test_unlocks()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


## Jede Datei wird gefunden und ergibt ein sichtbares Modell.
func _test_files() -> void:
	var files := Array(DirAccess.get_files_at(Registry.FOLDER)).filter(
			func(f: String) -> bool: return f.ends_with(".json"))
	_check(not files.is_empty(), "keine Kosmetik-Dateien gefunden")
	_check(Registry.all().size() == files.size(), "nicht alle Kosmetik-Dateien sind gültig")
	for cosmetic in Registry.all():
		var node := CosmeticMesh.make_node({ cosmetic.slot: cosmetic.id })
		_check(node.get_child_count() > 0, cosmetic.id + " hat kein Modell")
		for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			_check(mesh.mesh.get_surface_count() == 1, cosmetic.id + " hat ein leeres Mesh")
		_check(node.find_children("*", "CollisionObject3D", true, false).is_empty(), cosmetic.id + " kollidiert")
		_check(cosmetic.unlock_text() != "", cosmetic.id + " hat keinen Bedingungstext")
		node.free()
	_check(Registry.all().any(func(c: RefCounted) -> bool: return c.unlock_type == "start"),
			"nichts ist von Anfang an frei")


## Falsches aus dem Netzwerk fällt weg.
func _test_network_values() -> void:
	_check(Registry.sanitize({ "hair": "partyhut" }) == { "hair": "partyhut" }, "gültige Kennung abgelehnt")
	_check(Registry.sanitize({ "beard": "partyhut" }).is_empty(), "falscher Platz angenommen")
	_check(Registry.sanitize({ "hair": "gibtsnicht" }).is_empty(), "unbekannte Kennung angenommen")
	_check(Registry.sanitize({ "hair": "../../core/main" }).is_empty(), "Pfad angenommen")
	_check(Registry.sanitize({ "hair": "x".repeat(100000) }).is_empty(), "überlange Kennung angenommen")
	_check(Registry.sanitize({ "hair": 5, "face": null, "beard": ["schnurrbart"] }).is_empty(), "falscher Typ angenommen")
	# Ein Auto trägt man zusätzlich zu den Kopfsachen
	var both := { "hair": "partyhut", "kart": "auto_badewanne" }
	_check(Registry.sanitize(both) == both, "Auto und Hut zusammen abgelehnt")
	_check(Registry.sanitize({ "hair": "partyhut", "kart": "auto_gibtsnicht" }) == { "hair": "partyhut" }, "unbekanntes Auto angenommen")
	_check(Registry.sanitize({ "kart": "partyhut", "hair": "auto_badewanne" }).is_empty(), "Auto auf dem Kopf oder Hut als Auto angenommen")
	_check(Registry.sanitize("partyhut").is_empty() and Registry.sanitize(null).is_empty(), "kein Dictionary angenommen")
	_check(Registry.sanitize({ "hair": "partyhut", "rucksack": "x" }) == { "hair": "partyhut" }, "fremder Platz angenommen")
	var many := {}
	for i in 1000:
		many[str(i)] = "x"
	_check(Registry.sanitize(many).is_empty(), "riesiges Dictionary angenommen")


## Alte, kaputte und fremde Speicherstände.
func _test_broken_saves() -> void:
	var empty := Stats.normalize(null)
	for raw: Variant in [5, "x", [], {}, { "counts": 3, "unlocked": "x", "equipped": [], "minigame_wins": null },
			{ "counts": { "wins": "viele", "rounds": -5, "points": NAN } }]:
		_check(Stats.normalize(raw) == empty, "kaputte Daten nicht abgefangen: %s" % [raw])
	_check(Stats.normalize({ "counts": { "wins": 1e300 } })["counts"]["wins"] == Stats.MAX_COUNT, "Riesenzahl")
	var data := Stats.normalize({ "counts": { "wins": 3 }, "unlocked": ["zylinder", "alt"], "equipped": { "hair": "zylinder" } })
	var json := JSON.new()
	_check(json.parse(JSON.stringify(data)) == OK and Stats.normalize(json.data) == data, "Speichern und Laden verändert Daten")
	_check(data["unlocked"].has("alt"), "unbekannte Kennung ging verloren")


## Ein Spielstand aus der ersten Kosmetik-Version behält alles, und die alten Kennungen gibt es noch.
func _test_old_save() -> void:
	var first := { "hair": ["gummiente", "hasenohren", "irokese", "koenigskrone", "miku_twintails", "partyhut",
			"poempel", "propellermuetze", "spiegelei", "teto_bohrer", "verkehrshuetchen", "zahnrad", "zylinder"],
		"face": ["clownsnase", "grinsemaske", "gurkenmaske", "nerdbrille", "sonnenbrille"],
		"beard": ["bananenbart", "rauschebart", "schnurrbart", "zweifingerbart"] }
	var ids: Array = []
	for slot: String in first:
		ids.append_array(first[slot])
		for id: String in first[slot]:
			_check(Registry.sanitize({ slot: id }) == { slot: id }, "alte Kosmetik fehlt: " + id)
	var worn := { "hair": "zylinder", "face": "grinsemaske", "beard": "rauschebart" }
	var data := Stats.normalize({ "version": 1, "counts": { "rounds": 25, "wins": 4, "points": 160 },
			"minigame_wins": { "showdown": 1 }, "unlocked": ids, "equipped": worn })
	var fresh := Stats.collect_unlocks(data).map(func(c: RefCounted) -> String: return c.id)
	for id: String in ids:
		_check(data["unlocked"].has(id) and Stats.is_unlocked(Registry.get_cosmetic(id), data), id + " ging verloren")
	_check(data["equipped"] == worn, "Angezogenes ging verloren")
	_check(fresh.has("cowboyhut") and fresh.has("afro"), "frühere Erfolge zählen nicht für neue Stücke")
	_check(not data["equipped"].has("kart"), "alter Spielstand fährt nicht das Standard-Kart")
	_check(fresh.has("auto_badewanne") and fresh.has("auto_traktor"), "Autos für frühere Erfolge fehlen")
	_check(not fresh.has("wikingerbart"), "Stück ohne Erfolg freigeschaltet")


func _result(id: int, place: int) -> Dictionary:
	return { "id": id, "name": "S%d" % id, "color": 0, "place": place, "points": 10 if place == 1 else 1 }


func _test_counting() -> void:
	var data := Stats.normalize(null)
	var won := [_result(1, 1), _result(2, 2), _result(3, 3)]
	_check(Stats.add_round(data, won, 1, "flieger", false, "a"), "Sieg zählt nicht")
	_check(not Stats.add_round(data, won, 1, "flieger", false, "a"), "Runde doppelt gezählt")
	_check(data["counts"]["wins"] == 1 and data["minigame_wins"]["flieger"] == 1, "Sieg falsch gezählt")
	Stats.add_round(data, won, 1, "flieger", true, "b")
	_check(data["counts"]["best_streak"] == 2 and data["counts"]["team_wins"] == 1, "Serie oder Teamsieg falsch")
	Stats.add_round(data, won, 3, "flieger", false, "c")
	_check(data["streak"] == 0 and data["counts"]["best_streak"] == 2, "Serie reißt nicht")
	_check(data["counts"]["last_places"] == 1 and data["counts"]["rounds"] == 3, "letzter Platz falsch")
	_check(not Stats.add_round(data, won, 9, "flieger", false, "d"), "Zuschauer zählt mit")
	_check(not Stats.add_round(data, [_result(1, 1)], 1, "flieger", false, "e"), "allein gespielte Runde zählt")
	Stats.add_round(data, [_result(1, 1), _result(2, 1)], 1, "flieger", false, "f")
	_check(data["counts"]["wins"] == 2 and data["counts"]["last_places"] == 1, "alle Erster darf kein Sieg sein")
	var standings := [{ "name": "Eva", "total": 20 }, { "name": "Max", "total": 5 }]
	_check(Stats.add_match(data, standings, "eva", "m"), "Partie zählt nicht")
	_check(not Stats.add_match(data, standings, "eva", "m"), "Partie doppelt gezählt")
	_check(data["counts"]["match_wins"] == 1 and data["counts"]["matches"] == 1, "Partie falsch gezählt")
	Stats.add_match(data, standings, "Max", "n")
	_check(data["counts"]["match_wins"] == 1 and data["counts"]["matches"] == 2, "Verlierer gewinnt Partie")


## Jede Kosmetik ist erreichbar und wird genau einmal gemeldet.
func _test_unlocks() -> void:
	var fresh := Stats.normalize(null)
	for cosmetic in Stats.collect_unlocks(fresh):
		_check(cosmetic.unlock_type == "start", cosmetic.id + " ist sofort frei")
	_check(Stats.collect_unlocks(fresh).is_empty(), "Freischaltung doppelt gemeldet")
	for cosmetic in Registry.all():
		var data := Stats.normalize(null)
		match cosmetic.unlock_type:
			"start":
				continue
			"win_minigame":
				data["minigame_wins"][cosmetic.unlock_minigame] = cosmetic.unlock_count
			"different_wins":
				for i in cosmetic.unlock_count:
					data["minigame_wins"]["m%d" % i] = 1
			"win_streak":
				data["counts"]["best_streak"] = cosmetic.unlock_count
			_:
				data["counts"][cosmetic.unlock_type] = cosmetic.unlock_count
		_check(not Stats.is_unlocked(cosmetic, Stats.normalize(null)), cosmetic.id + " ist ohne Erfolg frei")
		_check(Stats.is_unlocked(cosmetic, data), cosmetic.id + " lässt sich nicht freischalten")
		_check(Stats.collect_unlocks(data).has(cosmetic), cosmetic.id + " wird nicht gemeldet")
		data["counts"] = Stats.normalize(null)["counts"]
		_check(Stats.is_unlocked(cosmetic, data), cosmetic.id + " ging wieder verloren")
