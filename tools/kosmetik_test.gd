extends SceneTree
## Tests der Kosmetik ohne Fenster und ohne Autoloads:
##   godot --headless --path . --script tools/kosmetik_test.gd
## Endet mit 0 (alles gut) oder 1. Vorher einmal importieren (godot --headless --import).

const Registry := preload("res://core/cosmetics/cosmetic_registry.gd")
const Stats := preload("res://core/cosmetics/cosmetic_stats.gd")
const CosmeticMesh := preload("res://core/cosmetics/cosmetic_mesh.gd")
const BattlePass := preload("res://core/battle_pass/battle_pass.gd")

var _failed := 0
var _checks := 0


func _initialize() -> void:
	_test_files()
	_test_network_values()
	_test_broken_saves()
	_test_old_save()
	_test_counting()
	_test_unlocks()
	_test_tung_hits()
	_test_wool_hats()
	_test_fruit_hats()
	_test_tops()
	_test_coil()
	_test_comb()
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
	# Kleidung am Rumpf trägt man zusätzlich zu den Kopfsachen
	var dressed := { "hair": "gig_cap", "body": "gig_schuerze" }
	_check(Registry.sanitize(dressed) == dressed, "Schürze und Cap zusammen abgelehnt")
	_check(Registry.sanitize({ "hair": "gig_schuerze", "body": "gig_cap" }).is_empty(), "Schürze auf dem Kopf oder Cap am Rumpf angenommen")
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
	_check(fresh.has("cowboyhut") and fresh.has("ziegenbart"), "frühere Erfolge zählen nicht für neue Stücke")
	_check(not data["equipped"].has("kart"), "alter Spielstand fährt nicht das Standard-Kart")
	_check(fresh.has("auto_badewanne"), "Start-Auto fehlt im alten Spielstand")
	_check(not fresh.has("auto_traktor") and not fresh.has("afro"), "Shop-Stück durch alte Erfolge frei")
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
			"pass":
				data["pass"]["tier"] = cosmetic.unlock_count
			"shop":
				_check_shop_only(cosmetic)
				continue
			_:
				data["counts"][cosmetic.unlock_type] = cosmetic.unlock_count
		_check(not Stats.is_unlocked(cosmetic, Stats.normalize(null)), cosmetic.id + " ist ohne Erfolg frei")
		_check(Stats.is_unlocked(cosmetic, data), cosmetic.id + " lässt sich nicht freischalten")
		_check(Stats.collect_unlocks(data).has(cosmetic), cosmetic.id + " wird nicht gemeldet")
		data["counts"] = Stats.normalize(null)["counts"]
		data["pass"] = Stats.normalize(null)["pass"]
		_check(Stats.is_unlocked(cosmetic, data), cosmetic.id + " ging wieder verloren")


## Shop-Stücke gibt es nur durch Kauf (dann in „unlocked“), nie durch Zähler, Siege oder den Battle Pass.
func _check_shop_only(cosmetic: RefCounted) -> void:
	_check(cosmetic.source == "shop" and cosmetic.price > 0, cosmetic.id + " im Shop ohne Quelle shop oder Preis")
	var data := Stats.normalize(null)
	for key: String in data["counts"]:
		data["counts"][key] = Stats.MAX_COUNT
	for other in Registry.all():
		if other.unlock_minigame != "":
			data["minigame_wins"][other.unlock_minigame] = 1000
	data["pass"]["tier"] = 1000
	_check(not Stats.is_unlocked(cosmetic, data), cosmetic.id + " (Shop) ohne Kauf frei")
	_check(not Stats.collect_unlocks(data).has(cosmetic), cosmetic.id + " (Shop) ohne Kauf gemeldet")
	data["unlocked"].append(cosmetic.id)
	_check(Stats.is_unlocked(cosmetic, data), cosmetic.id + " (Shop) nach dem Kauf nicht frei")


## Zähler „Treffer als Tung Tung Tung Sahur“ und das Gesicht „Triple-T“ (25 Treffer insgesamt).
func _test_tung_hits() -> void:
	var triple := Registry.get_cosmetic("triple_t")
	_check(triple != null and triple.slot == "face" and triple.full_head, "triple_t fehlt oder ist kein Gesicht")
	if triple == null:
		return
	_check(triple.unlock_type == "tung_hits" and triple.unlock_count == 25, "triple_t braucht nicht 25 Treffer")
	_check(triple.unlock_text().contains("25"), "Text der Bedingung ohne Zahl: " + triple.unlock_text())
	var data := Stats.normalize(null)
	_check(data["counts"]["tung_hits"] == 0, "Zähler startet nicht bei 0")
	_check(not Stats.add_count(data, "rounds") and not Stats.add_count(data, "gibt_es_nicht"), "fremder Zähler zählt")
	_check(not Stats.add_count(data, "tung_hits", 0) and not Stats.add_count(data, "tung_hits", -3), "0 oder negativ zählt")
	for i in 24:
		_check(Stats.add_count(data, "tung_hits"), "Treffer zählt nicht")
	var state := Stats.progress(triple, data)
	_check(state[0] == 24 and state[1] == 25, "Fortschritt nach 24: %s" % [state])
	_check(not Stats.is_unlocked(triple, data) and not Stats.collect_unlocks(data).has(triple), "bei 24 schon frei")
	Stats.add_count(data, "tung_hits")
	_check(Stats.collect_unlocks(data).has(triple) and data["unlocked"].has("triple_t"), "bei 25 nicht frei")
	_check(Stats.collect_unlocks(data).is_empty(), "Freischaltung doppelt gemeldet")
	# Der Zähler übersteht Speichern und Laden, Rundenwertung ändert ihn nicht
	var loaded := Stats.normalize(JSON.parse_string(JSON.stringify(data)))
	_check(loaded["counts"]["tung_hits"] == 25, "Zähler geht beim Speichern verloren")
	Stats.add_round(loaded, [_result(1, 1), _result(2, 2)], 1, "tung_sahur", false, "x")
	_check(loaded["counts"]["tung_hits"] == 25, "Runde verändert den Zähler")
	# Alte Stände ohne den Zähler
	_check(Stats.normalize({ "counts": { "rounds": 3 } })["counts"]["tung_hits"] == 0, "alter Stand ohne Zähler")
	var cap := Stats.normalize(null)
	cap["counts"]["tung_hits"] = Stats.MAX_COUNT
	_check(Stats.add_count(cap, "tung_hits", 5) and cap["counts"]["tung_hits"] == Stats.MAX_COUNT, "Zähler läuft über")


## Wollmützen (Wunsch aus dem Discord): vier Farben, nur im Battle Pass, in steigender Stufe.
## Ausführlich prüft den Pass tools/battle_pass_test.gd.
func _test_wool_hats() -> void:
	var ids := ["wollmuetze_rot", "wollmuetze_blau", "wollmuetze_gruen", "wollmuetze_gelb"]
	var last_count := 0
	var dome_colors := {}
	for id: String in ids:
		var hat := Registry.get_cosmetic(id)
		_check(hat != null, id + " fehlt")
		if hat == null:
			continue
		_check(hat.slot == "hair", id + " ist keine Kopfbedeckung")
		_check(hat.unlock_type == "pass", id + " gibt es nicht im Battle Pass")
		_check(hat.unlock_count > last_count, id + " kommt nicht nach der vorigen Mütze")
		last_count = hat.unlock_count
		var data := Stats.normalize(null)
		data["counts"]["rounds"] = 1000
		data["pass"]["tier"] = hat.unlock_count - 1
		_check(not Stats.is_unlocked(hat, data), id + " ist eine Stufe zu früh frei")
		data["pass"]["tier"] = hat.unlock_count
		_check(Stats.collect_unlocks(data).has(hat), id + " wird auf seiner Stufe nicht frei")
		for part: Dictionary in hat.parts:
			if part["shape"] == "ball":
				dome_colors[part["color"]] = true
	_check(dome_colors.size() == ids.size(), "Wollmützen haben nicht lauter verschiedene Farben")


## Hüte aus Obst und Gemüse: alle im Shop, je exotischer desto seltener, aber nie legendär.
## Heimisch gewöhnlich, aus dem Süden selten, aus den Tropen episch.
func _test_fruit_hats() -> void:
	var rarity_of := {
		"karotte": "common", "tomate": "common", "erdbeere": "common", "brokkoli": "common", "kuerbiskopf": "common",
		"aubergine": "rare", "melonenhelm": "rare", "bananenkopf": "rare",
		"drachenfrucht": "epic", "ananas": "epic",
	}
	var price_of := { "common": 150, "rare": 300, "epic": 600 }
	for id: String in rarity_of:
		var hat := Registry.get_cosmetic(id)
		_check(hat != null, id + " fehlt")
		if hat == null:
			continue
		_check(hat.slot == "hair", id + " ist keine Kopfbedeckung")
		_check(hat.rarity == rarity_of[id], id + " hat die falsche Seltenheit")
		_check(hat.rarity != "legendary", id + " ist legendär")
		_check(hat.source == "shop" and hat.price == price_of[hat.rarity], id + " steht nicht zum passenden Preis im Shop")
		_check(not Stats.is_unlocked(hat, Stats.normalize(null)), id + " ist ohne Kauf frei")


## Oberteile (T-Shirts, Muskelshirts, Pullover): je Art einfache Farben über Erfolge (gewöhnlich, keine
## Minispiel-Siege), mittlere im Battle Pass, seltene nur im Shop. T-Shirts und Pullover haben Ärmel.
func _test_tops() -> void:
	for kind: String in ["tshirt_", "muskelshirt_", "pullover_"]:
		var by_source := { "earned": 0, "pass": 0, "shop": 0 }
		var colors := {}
		for cosmetic in Registry.all():
			if not cosmetic.id.begins_with(kind):
				continue
			var id := cosmetic.id
			_check(cosmetic.slot == "body", id + " ist keine Kleidung")
			_check(by_source.has(cosmetic.source), id + ": Quelle " + cosmetic.source)
			by_source[cosmetic.source] = int(by_source.get(cosmetic.source, 0)) + 1
			colors[cosmetic.parts[0]["color"]] = true
			_check(cosmetic.rarity != "legendary", id + " ist legendär")
			match cosmetic.source:
				"earned":
					_check(cosmetic.rarity == "common", id + ": einfache Farbe nicht gewöhnlich")
					_check(cosmetic.unlock_type != "win_minigame", id + " hängt an einem Minispiel")
				"pass":
					_check(BattlePass.tier_of(id) == cosmetic.unlock_count, id + " steht nicht auf seiner Pass-Stufe")
					var data := Stats.normalize(null)
					data["pass"]["tier"] = cosmetic.unlock_count
					_check(Stats.is_unlocked(cosmetic, data), id + " wird auf seiner Stufe nicht frei")
				"shop":
					_check(cosmetic.rarity in ["rare", "epic"] and cosmetic.price >= 300, id + ": seltene Farbe zu billig")
					_check(not Stats.is_unlocked(cosmetic, Stats.normalize(null)), id + " ist ohne Kauf frei")
			var sleeve := CosmeticMesh.make_sleeve(id, true)
			if kind == "muskelshirt_":
				_check(sleeve == null, id + " hat Ärmel")
			else:
				_check(sleeve != null and sleeve.get_child_count() > 0, id + " hat keine Ärmel")
			if sleeve:
				sleeve.free()
		_check(by_source["earned"] >= 2 and by_source["pass"] >= 1 and by_source["shop"] >= 1,
				kind + ": nicht alle drei Bezugsquellen")
		_check(colors.size() == by_source.values().reduce(func(a: int, b: int) -> int: return a + b, 0),
				kind + ": Farben doppelt")
	_check(CosmeticMesh.make_sleeve("gig_schuerze") == null, "Schürze hat Ärmel")


## Offene Locke ("coil"): dünnes, geschlossenes Band um eine leere Mitte, innen und außen sichtbar,
## mit Lücken zwischen den Windungen.
func _test_coil() -> void:
	var part := { "shape": "coil", "radius": 0.19, "tip_radius": 0.03, "length": 0.5, "turns": 4.0, "band": 0.65,
			"thickness": 0.018, "sides": 16.0 }
	var edges := {}
	var outward := 0
	var inward := 0
	var heights: Array[Vector2] = [] # Höhen (unten, oben) des Bandes auf einem senkrechten Schnitt
	for patch: CosmeticMesh.Patch in CosmeticMesh._make_patches(part):
		_check(patch.weights.size() == patch.points.size(), "coil: Farbanteile passen nicht zu den Punkten")
		for tri in patch.tris:
			var a := patch.points[tri.x]
			var b := patch.points[tri.y]
			var c := patch.points[tri.z]
			for edge: Array in [[a, b], [b, c], [c, a]]:
				var from: Vector3 = CosmeticMesh._key(edge[0])
				var to: Vector3 = CosmeticMesh._key(edge[1])
				if from != to:
					edges[[from, to]] = edges.get([from, to], 0) + 1
			var center := (a + b + c) / 3.0
			var out := Vector3(center.x, 0.0, center.z).normalized()
			var facing := (b - a).cross(c - a).normalized().dot(out)
			outward += int(facing > 0.7)
			inward += int(facing < -0.7)
			# Obere Hälfte der Locke: rund um die Achse ist nichts
			if center.y > -0.25:
				_check(Vector2(center.x, center.z).length() > 0.08, "coil: Mitte ist nicht leer")
			if absf(atan2(center.z, center.x) - 1.5) < 0.25:
				heights.append(Vector2(minf(a.y, minf(b.y, c.y)), maxf(a.y, maxf(b.y, c.y))))
	_check(edges.keys().all(func(e: Array) -> bool: return edges.get([e[1], e[0]], 0) == edges[e]),
			"coil: Band hat Löcher oder verdrehte Flächen")
	_check(outward > 100 and inward > 100, "coil: Außen- oder Innenseite fehlt")
	heights.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y > b.y)
	var gaps := 0
	var bottom := heights[0].x
	for h in heights:
		gaps += int(h.y < bottom - 0.02)
		bottom = minf(bottom, h.x)
	_check(gaps >= 2, "coil: keine Lücken zwischen den Windungen")
	var curls := Registry.get_cosmetic("teto_bohrer")
	_check(curls != null and curls.groups[0]["parts"][0]["shape"] == "coil", "teto_bohrer hat keine offenen Locken")


## Der gekämmte Hinterkopf ist eine Fläche, die überall vom Kopf weg zeigt (sonst sähe man durch sie hindurch).
func _test_comb() -> void:
	var twintails := Registry.get_cosmetic("miku_twintails")
	var combs := twintails.parts.filter(func(p: Dictionary) -> bool: return p["shape"] == "comb")
	_check(combs.size() == 1, "miku_twintails hat keinen gekämmten Hinterkopf")
	for part: Dictionary in combs:
		var patches := CosmeticMesh._make_patches(part)
		_check(patches.size() == 1 and patches[0].weights.size() == patches[0].points.size(), "comb: Fläche fehlt")
		var wide: int = (part["lines"][0].size() - 1) * 3 + 3 # Punkte je Reihe samt Rand
		var high: int = patches[0].points.size() / wide
		var wrong := 0
		for tri: Vector3i in patches[0].tris:
			var p: Array = [tri.x, tri.y, tri.z]
			if p.any(func(i: int) -> bool: return i % wide in [0, wide - 1] or i / wide in [0, high - 1]):
				continue # der Rand biegt nach innen
			var a: Vector3 = patches[0].points[p[0]]
			var b: Vector3 = patches[0].points[p[1]]
			var c: Vector3 = patches[0].points[p[2]]
			wrong += int((b - a).cross(c - a).dot(a + b + c) <= 0.0)
		_check(wrong == 0, "comb: %d Dreiecke zeigen nach innen" % wrong)
