extends Node
## Test des Minispiels „Mongo-Küche“ ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/mongo_kueche_test.tscn
## Endet mit 0 (alles gut) oder 1. Der Weg über das echte Netz: tools/mongo_kueche_lauf.sh AUSGABEORDNER [PORT [BOTS]]
## Geprüft: Anmeldung, Zutaten und Teller, Stationen, Rezepte, Garen und Anbrennen, Bestellplan,
## Bewegung der Küche (Schollen, Laster, Sahur), ein ganzes Gericht über den Server (Kiste, Brett,
## Herd, Teller, Ausgabe), Reichweite, verfallene Bestellungen, Bestellungen gehen nie aus, Sahurs
## Treffer, Wasser, Punkteausgleich bei ungleichen Teams, Rangliste solo und im Team, Verlassen,
## Zeitablauf, die Entscheidungen des Bots, ein Bot kocht wirklich, 12 Spieler und die Hinweise (Tasten-Hinweis an
## der Station, passende Stationen, Schild über der Figur, Pfanne in Ampelfarbe, Bestell-Ampel). Stellt der Server
## die Uhr eines Clients, fahren dessen Schollen ohne Sprung weiter und schleudern niemanden weg.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/mongo_kueche/mongo_kueche.tscn")
const Game := preload("res://minigames/mongo_kueche/mongo_kueche.gd")
const R := preload("res://minigames/mongo_kueche/kueche_rules.gd")
const KuecheLook := preload("res://minigames/mongo_kueche/kueche_look.gd")
const Teams := preload("res://core/teams.gd")

var _failed := 0
var _checks := 0
var _done: Array[String] = []
var _ranking: Array = []
var _finished_count := 0
## Saat der Runde je Küchenart
var _seeds := {}


func _ready() -> void:
	# Host ohne Netzwerk: Spieler 1 ist man selbst.
	NetworkManager.mode = NetworkManager.Mode.HOST
	get_window().size = Vector2i(1280, 720)
	for id in range(1, 13):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 10000.0
	for s in range(1, 200):
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var v := rng.randi_range(0, 2)
		if not _seeds.has(v):
			_seeds[v] = s
	await _frames(2)
	_test_info()
	_test_items()
	_test_use()
	_test_motion()
	_test_plan()
	_test_hints()
	await _test_dish()
	await _test_guidance()
	await _test_reach_and_expiry()
	await _test_endless_orders()
	await _test_floes()
	await _test_floe_clock()
	await _test_truck()
	await _test_sahur()
	await _test_uneven()
	await _test_solo()
	await _test_leaving()
	await _test_bot_decisions()
	await _test_bot_cooks()
	await _test_twelve()
	_check(_done.size() == 20, "nicht bis zum Ende gekommen: %s" % [_done])
	print("mongo_kueche_test: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _start(count: int, team_count: int, variant: int) -> Game:
	_ranking = []
	_finished_count = 0
	GameManager.round_seed = _seeds[variant]
	var game: Game = GameScene.instantiate()
	var ids: Array[int] = []
	for id in range(1, count + 1):
		ids.append(id)
	game.players = ids
	var teams: Array = []
	if team_count > 0:
		for t in team_count:
			teams.append([])
		for i in count:
			teams[i % team_count].append(i + 1)
	game.teams = teams
	game.info = MinigameRegistry.get_info("mongo_kueche")
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void:
		_ranking = ranking
		_finished_count += 1)
	game.setup(ids, teams)
	game.start()
	return game


func _stop(game: Game) -> void:
	game.queue_free()
	await _frames(2)


## Server-Zeit vorspulen (ohne echte Wartezeit).
func _advance(game: Game, seconds: float, step := 0.1) -> void:
	var t := 0.0
	while t < seconds and not game._game_over:
		game.clock += step
		game._server_tick(step)
		t += step


## Spieler id vor Station s seiner Küche stellen (auch für den Server).
func _stand_at(game: Game, id: int, s: int) -> void:
	var k: int = game.kitchen_of[id]
	var pos := game.station_world(k, s)
	var z: float = game.stations[s]["pos"].z
	pos.z += -1.0 if z > 3.0 else (1.0 if z < -3.0 else 1.0)
	pos.y = 0.05
	var avatar := game._avatars.get_avatar(id)
	avatar.global_position = pos
	avatar.velocity = Vector3.ZERO
	game._avatars._latest[id] = [pos, 0.0, "idle", 0.0]


func _station(game: Game, type: int, extra := "", side := 0) -> int:
	for s in game.stations.size():
		var st: Dictionary = game.stations[s]
		if st["type"] == type and (extra == "" or st["extra"] == extra) and (side == 0 or st["side"] == side):
			return s
	return -1


## Spieler 1 benutzt Station s (er steht davor).
func _use(game: Game, s: int) -> void:
	_stand_at(game, 1, s)
	game._rpc_use(s)


# --- Regeln ----------------------------------------------------------------------------------

func _test_info() -> void:
	var info := MinigameRegistry.get_info("mongo_kueche")
	_check(info != null, "nicht angemeldet")
	if info:
		_check(info.supports_teams and not info.supports_solo and info.max_teams == 2 and info.uneven_teams,
				"zwei Küchen als Teams, ungleiche Teams erlaubt")
		_check(info.min_players == 2 and info.max_players == 12, "2 bis 12 Spieler")
		_check(info.get_preview() != null, "Menübild fehlt (assets/modi/mongo_kueche.webp)")
		_check(info.description.length() < 200, "Beschreibung zu lang")
		_check(info.max_duration > R.ROUND_TIME + 10.0, "Zeitlimit zu knapp")
		_check(info.record == MinigameInfo.Record.HIGHEST, "Rekord: Gerichte")
		for count in range(2, 13):
			_check(not MinigameRegistry._fitting(count, false, []).filter(func(i: MinigameInfo) -> bool:
				return i.id == "mongo_kueche").is_empty(), "kommt mit %d Spielern nicht dran" % count)
		# 4 bis 12: immer zwei Küchen; 2 und 3: jeder eine eigene
		for count in range(2, 13):
			var team_count := GameManager._choose_team_count(info, count)
			_check(team_count == (2 if count >= 4 else 0), "%d Spieler: %d Teams" % [count, team_count])
	_check(_seeds.size() == 3, "Saaten für alle drei Küchen")
	_done.append("info")


func _test_items() -> void:
	_check(R.make_plate(["kaese:g", "brot:r"]) == "teller:brot:r+kaese:g", "Teller sortiert")
	_check(R.plate_parts("teller:") == [], "leerer Teller")
	_check(R.recipe_of("teller:brot:r+kaese:g") == 1, "Käsebrötchen erkannt")
	_check(R.recipe_of("teller:brot:r+fleisch:b+salat:g+tomate:g") == 4, "Mongo-Burger erkannt")
	_check(R.recipe_of("teller:brot:r") == -1, "halbes Gericht ist keins")
	_check(R.can_add("teller:", "salat:g"), "Salat auf den Teller")
	_check(not R.can_add("teller:", "salat:r"), "roher Salat nicht")
	_check(not R.can_add("teller:", "fleisch:r") and not R.can_add("teller:", "fleisch:v"), "rohes/verbranntes Fleisch nicht")
	_check(not R.can_add("teller:salat:g", "salat:g"), "nichts doppelt")
	_check(not R.can_add("teller:kaese:g", "tomate:g"), "Käse und Tomate ergeben kein Rezept")
	_check(R.chopped("tomate:r") == "tomate:g" and R.chopped("brot:r") == "" and R.chopped("tomate:g") == "", "Schneiden")
	_check(R.cooked("fleisch:r", R.COOK_TIME - 0.1) == "fleisch:r", "noch roh")
	_check(R.cooked("fleisch:r", R.COOK_TIME + 0.1) == "fleisch:b", "gar")
	_check(R.cooked("fleisch:b", R.COOK_TIME + R.BURN_TIME + 0.1) == "fleisch:v", "verbrannt")
	_check(R.describe("teller:brot:r+kaese:g") == "Käsebrötchen" and R.describe("tomate:r") == "Tomate (roh)",
			"Beschreibung")
	for recipe in R.RECIPES.size():
		var parts: Array = R.RECIPES[recipe]["parts"]
		var plate := "teller:"
		for p: String in parts:
			_check(R.can_add(plate, p), "%s: %s passt" % [R.RECIPES[recipe]["name"], p])
			plate = R.add_to_plate(plate, p)
		_check(R.recipe_of(plate) == recipe, "%s lässt sich bauen" % R.RECIPES[recipe]["name"])
	_check(R.dish_points(2, 1.0) == 40 and R.dish_points(2, 0.0) == 30, "Trinkgeld")
	_check(R.fair_score(100, 2, 3) == 122 and R.fair_score(100, 3, 3) == 100 and R.fair_score(100, 5, 6) == 110,
			"Ausgleich ungleicher Küchen")
	_done.append("items")


func _test_use() -> void:
	var S := R.Station
	_check(R.use(S.CRATE, "", "", "tomate") == ["", "tomate:r"], "Kiste gibt rohe Zutat")
	_check(R.use(S.CRATE, "", "salat:r", "tomate") == ["", "salat:r"], "Kiste mit voller Hand")
	_check(R.use(S.CRATE, "", "teller:", "brot") == ["", "teller:brot:r"], "Brötchen direkt auf den Teller")
	_check(R.use(S.PLATES, "", "", "") == ["", "teller:"], "Teller nehmen")
	_check(R.use(S.PLATES, "", "kaese:g", "") == ["", "teller:kaese:g"], "fertige Zutat auf einen neuen Teller")
	_check(R.use(S.TRASH, "", "fleisch:v", "") == ["", ""], "Müll")
	_check(R.use(S.TRASH, "", "teller:salat:g", "") == ["", "teller:"], "Teller leeren")
	_check(R.use(S.COUNTER, "", "tomate:r", "") == ["tomate:r", ""], "ablegen")
	_check(R.use(S.COUNTER, "tomate:r", "", "") == ["", "tomate:r"], "aufnehmen")
	_check(R.use(S.COUNTER, "teller:", "salat:g", "") == ["teller:salat:g", ""], "auf Teller auf der Ablage")
	_check(R.use(S.COUNTER, "salat:g", "teller:", "") == ["", "teller:salat:g"], "mit Teller aufnehmen")
	_check(R.use(S.COUNTER, "salat:r", "tomate:r", "") == ["salat:r", "tomate:r"], "volle Ablage")
	_check(R.use(S.STOVE, "", "tomate:r", "") == ["", "tomate:r"], "nur Fleisch auf den Herd")
	_check(R.use(S.STOVE, "", "teller:", "") == ["", "teller:"], "kein Teller auf den Herd")
	_check(R.use(S.STOVE, "fleisch:b", "teller:brot:r", "") == ["", "teller:brot:r+fleisch:b"], "Fleisch vom Herd auf den Teller")
	_check(R.use(S.STOVE, "fleisch:r", "teller:", "") == ["fleisch:r", "teller:"], "rohes Fleisch bleibt auf dem Herd")
	# Aufbau
	var layout := R.layout()
	for type in [S.CRATE, S.BOARD, S.STOVE, S.PLATES, S.SERVE, S.TRASH, S.COUNTER]:
		_check(layout.any(func(st: Dictionary) -> bool: return st["type"] == type), "Station %d fehlt" % type)
	for ing in R.INGREDIENTS:
		_check(layout.any(func(st: Dictionary) -> bool: return st["extra"] == ing), "Kiste %s fehlt" % ing)
	# Schollen: jede Seite kann schneiden, Teller holen und wegwerfen
	for side in [-1, 1]:
		for type in [S.BOARD, S.PLATES, S.TRASH]:
			_check(layout.any(func(st: Dictionary) -> bool: return st["type"] == type and st["side"] == side),
					"Scholle %d ohne Station %d" % [side, type])
	var spots := R.spawn_spots()
	for i in spots.size():
		_check(absf(spots[i].x) > 1.0, "Startplatz %d auf dem Spalt" % i)
		for st: Dictionary in layout:
			var p: Vector3 = st["pos"]
			_check(Vector2(spots[i].x - p.x, spots[i].z - p.z).length() > 0.9, "Startplatz %d in einer Station" % i)
		for j in i:
			_check(spots[i].distance_to(spots[j]) > 1.0, "Startplätze %d und %d zu nah" % [j, i])
	_done.append("use")


## Hinweise aus den Regeln: was E an einer Station tut, warum nichts geht, wohin mit der Hand.
func _test_hints() -> void:
	var S := R.Station
	_check(R.action_text(S.CRATE, "", "", "tomate") == "Tomate nehmen", "Kiste: nehmen")
	_check(R.action_text(S.CRATE, "", "teller:", "brot") == "Brötchen auf den Teller", "Kiste: Brötchen auf den Teller")
	_check(R.action_text(S.CRATE, "", "salat:r", "tomate") == "", "Kiste mit voller Hand: nichts")
	_check(R.blocked_text(S.CRATE, "", "salat:r") != "", "Kiste mit voller Hand: Grund")
	_check(R.action_text(S.BOARD, "", "tomate:r") == "aufs Brett legen", "Brett: ablegen")
	_check(R.work_text(S.BOARD, "tomate:r") != "" and R.work_text(S.BOARD, "tomate:g") == "", "Brett: schneiden nur roh")
	_check(R.action_text(S.STOVE, "", "fleisch:r") == "auf den Herd legen", "Herd: Fleisch drauf")
	_check(R.action_text(S.STOVE, "", "tomate:r") == "" and R.blocked_text(S.STOVE, "", "tomate:r").contains("Fleisch"),
			"Herd: nur Fleisch")
	_check(R.action_text(S.STOVE, "fleisch:b", "teller:brot:r") == "Fleisch auf den Teller", "Herd: Fleisch auf den Teller")
	_check(R.action_text(S.PLATES, "", "") == "Teller nehmen", "Teller nehmen")
	_check(R.action_text(S.PLATES, "", "kaese:g") == "auf einen Teller legen", "Zutat auf neuen Teller")
	_check(R.action_text(S.COUNTER, "teller:", "salat:g") == "auf den Teller legen", "auf Teller auf der Ablage")
	_check(R.action_text(S.COUNTER, "", "salat:g") == "ablegen", "Ablage: ablegen")
	_check(R.action_text(S.COUNTER, "salat:g", "") == "Salat nehmen", "Ablage: nehmen")
	_check(R.action_text(S.TRASH, "", "fleisch:v") == "Fleisch wegwerfen", "Müll")
	_check(R.action_text(S.TRASH, "", "teller:salat:g") == "Teller leeren", "Müll: Teller leeren")
	_check(R.action_text(S.TRASH, "", "") == "", "Müll mit leeren Händen: nichts")
	_check(R.action_text(S.SERVE, "", "teller:salat:g+tomate:g") == "servieren", "Ausgabe: servieren")
	_check(R.action_text(S.SERVE, "", "teller:salat:g") == "" and R.blocked_text(S.SERVE, "", "teller:salat:g") == "noch nicht fertig",
			"Ausgabe: halbes Gericht")
	# Jede Aktion im Hinweis ändert wirklich etwas (und umgekehrt)
	var hands := ["", "tomate:r", "tomate:g", "fleisch:r", "fleisch:b", "fleisch:v", "brot:r", "teller:", "teller:brot:r",
			"teller:salat:g+tomate:g"]
	for type in [S.COUNTER, S.CRATE, S.BOARD, S.STOVE, S.PLATES]:
		for on in ["", "salat:r", "kaese:g", "fleisch:b", "teller:", "teller:brot:r"]:
			if type == S.CRATE or type == S.PLATES:
				if on != "":
					continue
			for hand: String in hands:
				var result := R.use(type, on, hand, "brot")
				var changes: bool = result[0] != on or result[1] != hand
				_check((R.action_text(type, on, hand, "brot") != "") == changes,
						"Hinweis passt nicht zur Regel: Station %d, „%s“, Hand „%s“" % [type, on, hand])
	# Passende Stationen
	_check(R.suggested(S.BOARD, "", "tomate:r") and not R.suggested(S.BOARD, "salat:r", "tomate:r"), "rohe Tomate: freies Brett")
	_check(R.suggested(S.STOVE, "", "fleisch:r") and not R.suggested(S.BOARD, "", "fleisch:r"), "rohes Fleisch: Herd")
	_check(R.suggested(S.PLATES, "", "salat:g") and R.suggested(S.COUNTER, "teller:tomate:g", "salat:g"), "fertige Zutat: Teller")
	_check(not R.suggested(S.COUNTER, "teller:salat:g", "kaese:g"), "Käse passt nicht zum Salat")
	_check(R.suggested(S.SERVE, "", "teller:salat:g+tomate:g") and not R.suggested(S.TRASH, "", "teller:salat:g+tomate:g"),
			"fertiges Gericht: Ausgabe")
	_check(R.suggested(S.TRASH, "", "fleisch:v") and not R.suggested(S.SERVE, "", "fleisch:v"), "Verbranntes: Müll")
	_check(R.suggested(S.CRATE, "", "teller:", "brot") and not R.suggested(S.CRATE, "", "teller:", "tomate"), "leerer Teller: Brötchen-Kiste")
	_check(R.suggested(S.STOVE, "fleisch:b", "teller:brot:r"), "Teller mit Brötchen: Fleisch vom Herd")
	_check(R.suggested(S.STOVE, "fleisch:b", "") and R.suggested(S.BOARD, "kaese:r", "") and not R.suggested(S.COUNTER, "", ""),
			"leere Hände: was gerade zu tun ist")
	_check(R.hand_text("teller:brot:r+fleisch:b") == "Burger fertig!" and R.hand_text("tomate:r") == "Tomate (roh)", "Schild-Text")
	# Bestell-Ampel
	_check(Game.order_color(0.9) != Game.order_color(0.4) and Game.order_color(0.4) != Game.order_color(0.1), "drei Ampelfarben")
	_check(Game.order_color(0.9).g > Game.order_color(0.9).r and Game.order_color(0.1).r > Game.order_color(0.1).g, "grün frisch, rot alt")
	_done.append("hints")


## Darstellung der Hinweise im laufenden Spiel (Host, Spieler 1 ist man selbst).
func _test_guidance() -> void:
	var game := _start(4, 2, R.Kitchen.SAHUR)
	await _frames(2)
	var k: int = game.kitchen_of[1]
	var board := _station(game, R.Station.BOARD)
	var stove := _station(game, R.Station.STOVE)
	_stand_at(game, 1, board)
	game.held[1] = "tomate:r"
	await _frames(2)
	var tag: Label3D = game._held_tags[1]
	_check(tag.visible and tag.text == "Tomate (roh)", "Schild über der Figur zeigt die Hand („%s“)" % tag.text)
	_check(game._held_tags[2].visible == false, "leere Hände: kein Schild")
	var frames: Array = game._kitchens[k]["frames"]
	var lit: Array[int] = []
	for s in frames.size():
		if frames[s].visible:
			lit.append(s)
	_check(not lit.is_empty() and lit.all(func(s: int) -> bool: return game.stations[s]["type"] == R.Station.BOARD),
			"rohe Tomate: nur Bretter leuchten (%s)" % [lit])
	var lines: Array = game._prompt_lines(board, "tomate:r")
	_check(lines[1] and str(lines[0]).contains("aufs Brett legen") and str(lines[0]).contains(Keybinds.label(&"interact")),
			"Tasten-Hinweis am Brett („%s“)" % lines[0])
	lines = game._prompt_lines(stove, "tomate:r")
	_check(not lines[1] and str(lines[0]).contains("nur Fleisch"), "Herd erklärt, warum nichts geht („%s“)" % lines[0])
	_check(game._hand_label.text.contains("Tomate (roh)"), "HUD nennt die Hand („%s“)" % game._hand_label.text)
	# Fertiges Gericht: nur die Ausgabe leuchtet
	game.held[1] = "teller:salat:g+tomate:g"
	await _frames(2)
	lit.clear()
	for s in frames.size():
		if frames[s].visible:
			lit.append(s)
	_check(not lit.is_empty() and lit.all(func(s: int) -> bool: return game.stations[s]["type"] == R.Station.SERVE),
			"fertiges Gericht: Ausgabe leuchtet (%s)" % [lit])
	_check(tag.text == "Salat fertig!", "Schild: Gericht fertig („%s“)" % tag.text)
	# Pfanne: gar = grün, kurz vor dem Anbrennen rot
	var hob: MeshInstance3D = game._kitchens[k]["hobs"][stove]
	var m := hob.material_override as StandardMaterial3D
	game.items[k][stove] = "fleisch:r"
	game.progress[k][stove] = 1.0
	await _frames(1)
	_check(m.albedo_color == KuecheLook.HOB_COOKING and m.emission_energy_multiplier > 0.0, "Pfanne brät (orange)")
	game.items[k][stove] = "fleisch:b"
	game.progress[k][stove] = R.COOK_TIME + 1.0
	await _frames(1)
	_check(m.albedo_color == KuecheLook.HOB_DONE, "Pfanne gar (grün)")
	game.progress[k][stove] = R.COOK_TIME + R.BURN_TIME * 0.8
	await _frames(1)
	_check(m.albedo_color == KuecheLook.HOB_BURNING, "Pfanne brennt gleich an (rot)")
	# Bestellkarten mit Rand in Ampelfarbe
	var card: Control = game._orders_box.get_child(0)
	var style: StyleBoxFlat = card.get_meta("style")
	_check(style.border_width_left >= 2 and style.border_color == Game.order_color(1.0), "Bestellung frisch: grüner Rand")
	game.orders[k][0][1] = game.clock + float(game.orders[k][0][2]) * 0.35
	await _frames(1)
	style = (game._orders_box.get_child(0) as Control).get_meta("style") # Karte neu gebaut (andere Ablaufzeit)
	_check(style.border_color == Game.order_color(0.35), "Bestellung eilt: gelber Rand")
	# Am Ende ist alles weg
	_advance(game, R.ROUND_TIME)
	await _frames(1)
	_check(not tag.visible and not game._prompt.visible and frames.all(func(f: Node3D) -> bool: return not f.visible),
			"nach dem Ende keine Hinweise mehr")
	await _stop(game)
	_done.append("guidance")


func _test_motion() -> void:
	_check(R.floe_gap(0.0) == 0.0 and R.floe_gap(R.FLOE_START - 0.1) == 0.0, "Schollen am Anfang zu")
	_check(is_equal_approx(R.floe_gap(R.FLOE_START + 6.0), R.FLOE_GAP), "Spalt offen")
	_check(R.floe_gap(R.FLOE_START + 18.0) == 0.0, "Spalt wieder zu")
	_check(R.floe_offset(-1, R.FLOE_START + 6.0) < 0.0 and R.floe_offset(1, R.FLOE_START + 6.0) > 0.0, "Schollen treiben auseinander")
	var events := R.truck_events(5)
	_check(events.size() >= 10 and events == R.truck_events(5), "Laster: Ereignisse aus der Saat")
	_check(float(events[0][0]) == R.TRUCK_FIRST, "Laster: erstes Ereignis")
	var away := R.sahur_state(1.0)
	_check(not away[1] and away[0] == R.SAHUR_WAIT, "Sahur wartet am Anfang")
	var running := R.sahur_state(R.SAHUR_FIRST + 2.0)
	_check(running[1] and absf(running[0].x) <= R.HALF_W and absf(running[0].z) <= R.HALF_D, "Sahur rennt durch die Küche")
	_check(not R.sahur_state(R.SAHUR_FIRST + R.SAHUR_ACTIVE + 1.0)[1], "Sahur macht Pause")
	_done.append("motion")


func _test_plan() -> void:
	for cooks in [1, 3, 6]:
		var plan := R.order_plan(42, cooks)
		_check(plan == R.order_plan(42, cooks), "Bestellplan aus der Saat")
		_check(plan.size() >= 6, "genug Bestellungen (%d Köche)" % cooks)
		_check(int(plan[0][1]) <= 1, "erste Bestellung leicht")
		_check(plan.all(func(o: Array) -> bool: return o[1] >= 0 and o[1] < R.RECIPES.size()), "nur bekannte Rezepte")
	_check(R.order_interval(6) < R.order_interval(2), "mehr Köche, mehr Bestellungen")
	_done.append("plan")


# --- Partie ----------------------------------------------------------------------------------

## Ein Burger und ein Salat über den Server: Kiste, Brett, Herd, Teller, Ausgabe.
func _test_dish() -> void:
	var game := _start(4, 2, R.Kitchen.SAHUR)
	await _frames(2)
	var k: int = game.kitchen_of[1]
	_check(game.members.size() == 2 and game.members[k].has(1), "zwei Küchen")
	_check(game.orders[k].size() == 2, "zwei Bestellungen zum Start (%d)" % game.orders[k].size())
	_check(game.orders[0] == game.orders[1], "beide Küchen haben dieselben Bestellungen")
	# Salat schneiden
	var board := _station(game, R.Station.BOARD)
	_use(game, _station(game, R.Station.CRATE, "salat"))
	_check(game.held[1] == "salat:r", "Salat genommen")
	_use(game, board)
	_check(game.items[k][board] == "salat:r" and game.held[1] == "", "Salat aufs Brett")
	for i in 30:
		game._rpc_work(board)
		_advance(game, 0.1)
	_check(game.items[k][board] == "salat:g", "Salat geschnitten (%s)" % game.items[k][board])
	# Schneiden geht nur in Reichweite
	_use(game, _station(game, R.Station.CRATE, "tomate"))
	var board2 := _station(game, R.Station.BOARD, "", 1)
	_use(game, board2)
	_stand_at(game, 1, _station(game, R.Station.SERVE))
	for i in 30:
		game._rpc_work(board2)
		_advance(game, 0.1)
	_check(game.items[k][board2] == "tomate:r", "Schneiden aus der Ferne geht nicht")
	_use(game, board2)
	for i in 30:
		game._rpc_work(board2)
		_advance(game, 0.1)
	_check(game.items[k][board2] == "tomate:r" or game.held[1] == "tomate:r", "Tomate wieder in der Hand")
	# Fleisch braten
	if game.held[1] != "":
		_use(game, _station(game, R.Station.TRASH))
	var stove := _station(game, R.Station.STOVE)
	_use(game, _station(game, R.Station.CRATE, "fleisch"))
	_use(game, stove)
	_check(game.items[k][stove] == "fleisch:r", "Fleisch auf dem Herd")
	_advance(game, R.COOK_TIME + 0.3)
	_check(game.items[k][stove] == "fleisch:b", "Fleisch gar")
	# Teller, Brötchen, Fleisch
	_use(game, _station(game, R.Station.PLATES))
	_use(game, _station(game, R.Station.CRATE, "brot"))
	_check(game.held[1] == "teller:brot:r", "Brötchen auf dem Teller")
	_use(game, stove)
	_check(game.held[1] == "teller:brot:r+fleisch:b", "Burger fertig (%s)" % game.held[1])
	# Den Burger bestellt vielleicht niemand: dann bleibt er in der Hand
	var wanted: Array = game.orders[k].map(func(o: Array) -> int: return o[0])
	var serve := _station(game, R.Station.SERVE)
	var before: int = game.raw_scores[k]
	_use(game, serve)
	if wanted.has(2):
		_check(game.held[1] == "" and game.raw_scores[k] > before and game.served[k] == 1, "Burger serviert")
	else:
		_check(game.held[1] == "teller:brot:r+fleisch:b" and game.raw_scores[k] == before, "Burger nicht bestellt")
		game.orders[k].append([2, game.clock + 60.0, 60.0])
		_use(game, serve)
		_check(game.held[1] == "" and game.raw_scores[k] > before and game.served[k] == 1, "Burger serviert")
	_check(game.raw_scores[1 - k] == 0, "andere Küche bekommt nichts")
	# Anbrennen
	_use(game, _station(game, R.Station.CRATE, "fleisch"))
	_use(game, stove)
	_advance(game, R.COOK_TIME + R.BURN_TIME + 0.5)
	_check(game.items[k][stove] == "fleisch:v", "Fleisch verbrannt")
	# Bis zum Schluss: Rangliste, die Küche mit Punkten vorn
	_advance(game, R.ROUND_TIME)
	_check(_finished_count == 1, "Runde endet nach der Zeit")
	if _ranking.size() == 2:
		var first: Array = _ranking[0]
		_check(first.has(1) == (game.fair_scores()[k] > game.fair_scores()[1 - k]), "bessere Küche vorn %s" % [_ranking])
		_check(first.size() == 2 and _ranking[1].size() == 2, "ganze Teams platziert")
	else:
		_check(false, "zwei Plätze erwartet: %s" % [_ranking])
	await _stop(game)
	_done.append("dish")


func _test_reach_and_expiry() -> void:
	var game := _start(4, 2, R.Kitchen.TRUCK)
	await _frames(2)
	var k: int = game.kitchen_of[1]
	# Zu weit weg: nichts passiert
	var crate := _station(game, R.Station.CRATE, "tomate")
	_stand_at(game, 1, _station(game, R.Station.SERVE))
	game._rpc_use(crate)
	_check(game.held[1] == "", "Kiste aus der Ferne")
	# Ungültige Station
	game._rpc_use(-1)
	game._rpc_use(999)
	_check(game.held[1] == "", "ungültige Station")
	# Falsches Gericht an der Ausgabe: bleibt in der Hand
	_use(game, _station(game, R.Station.PLATES))
	_use(game, _station(game, R.Station.SERVE))
	_check(game.held[1] == "teller:", "leerer Teller wird nicht angenommen")
	# Verfallen kostet Punkte
	var count: int = game.orders[k].size()
	_advance(game, R.patience(4) + 1.0)
	_check(game.raw_scores[k] < 0, "verfallene Bestellungen kosten Punkte (%d)" % game.raw_scores[k])
	_check(game.orders[k].size() <= R.max_open(game.biggest), "höchstens %d offen" % R.max_open(game.biggest))
	_check(count > 0, "es gab Bestellungen")
	# Ins Wasser bzw. vom Laster gefallen: Hand leer
	_use(game, _station(game, R.Station.CRATE, "brot"))
	var avatar := game._avatars.get_avatar(1)
	avatar.global_position.y = -5.0
	_advance(game, 0.1)
	_check(game.held[1] == "", "beim Fallen ist alles weg")
	game.force_finish()
	_check(_finished_count == 1, "Zeitlimit beendet")
	await _stop(game)
	_done.append("reach")


## Bestellungen gehen nie aus: Nach dem letzten Servieren oder Verfallen kommt sofort eine neue,
## auch nach dem Ende des Bestellplans, für jede Küche dieselbe Folge.
func _test_endless_orders() -> void:
	_check(R.refill_recipe(5, 3) == R.refill_recipe(5, 3), "Nachschub aus der Saat")
	var kinds := {}
	for n in 60:
		var recipe := R.refill_recipe(5, n)
		_check(recipe >= 0 and recipe < R.RECIPES.size(), "Nachschub: bekanntes Rezept (%d)" % recipe)
		kinds[recipe] = true
	_check(kinds.size() >= 3, "Nachschub ist abwechslungsreich (%d Rezepte)" % kinds.size())
	var game := _start(4, 2, R.Kitchen.TRUCK)
	await _frames(2)
	var k: int = game.kitchen_of[1]
	# Letzte Bestellung serviert: sofort (ohne Tick) die nächste
	game.orders[k] = [[1, game.clock + 60.0, 60.0]]
	game.held[1] = "teller:brot:r+kaese:g"
	_check(R.recipe_of(game.held[1]) == 1, "Käsebrötchen auf dem Teller")
	_use(game, _station(game, R.Station.SERVE))
	_check(game.served[k] == 1 and game.held[1] == "", "letzte Bestellung serviert")
	_check(game.orders[k].size() == 1, "nach dem Servieren sofort eine neue Bestellung (%d)" % game.orders[k].size())
	# Letzte Bestellung verfallen: im selben Tick eine neue
	game.orders[k] = [[0, game.clock + 0.05, 60.0]]
	_advance(game, 0.1)
	_check(game.orders[k].size() == 1 and float(game.orders[k][0][1]) > game.clock, "nach dem Verfallen sofort eine neue")
	# Auch nach dem Ende des Bestellplans (letzte 20 s) bleibt keine Küche leer, beide gleich
	_advance(game, R.ROUND_TIME - 15.0 - game.clock)
	_check(game._plan_index == game._plan.size(), "Bestellplan ist durch")
	_check(not game._game_over, "Runde läuft noch")
	var empty_ticks := 0
	while not game._game_over:
		game.orders[0] = []
		game.orders[1] = []
		game._refills[1] = game._refills[0]
		_advance(game, 0.5)
		if game._game_over:
			break
		if game.orders[0].is_empty() or game.orders[1].is_empty():
			empty_ticks += 1
		_check(game.orders[0].map(func(o: Array) -> int: return o[0]) == game.orders[1].map(func(o: Array) -> int: return o[0]), "beide Küchen bekommen denselben Nachschub")
	_check(empty_ticks == 0, "keine Küche ohne Bestellung (%d)" % empty_ticks)
	_check(_finished_count == 1, "Runde endet trotzdem nach der Zeit")
	await _stop(game)
	_done.append("endless")


func _test_floes() -> void:
	var game := _start(4, 2, R.Kitchen.FLOES)
	await _frames(2)
	_check(game.variant == R.Kitchen.FLOES, "Eisschollen")
	var k: int = game.kitchen_of[1]
	var left := _station(game, R.Station.COUNTER, "", -1)
	var right := _station(game, R.Station.COUNTER, "", 1)
	var before_l := game.station_world(k, left)
	var before_r := game.station_world(k, right)
	game.clock = R.FLOE_START + 6.0
	game._move_kitchens()
	var after_l := game.station_world(k, left)
	var after_r := game.station_world(k, right)
	_check(is_equal_approx(before_l.x - after_l.x, R.FLOE_GAP / 2.0) and is_equal_approx(after_r.x - before_r.x, R.FLOE_GAP / 2.0),
			"Stationen treiben mit den Schollen")
	var body: Node3D = game._kitchens[k]["bodies"][1]
	for i in 3:
		await get_tree().physics_frame
	_check(absf(body.position.x - R.FLOE_GAP / 2.0) < 0.05, "Scholle bewegt sich (%.2f)" % body.position.x)
	# Der Bot wartet am offenen Spalt
	game._bot_goal = _station(game, R.Station.SERVE)
	var avatar := game._avatars.get_avatar(1)
	var origin := R.kitchen_origin(k, game.members.size())
	avatar.global_position = origin + Vector3(-R.FLOE_GAP / 2.0 - 0.7, 0.05, 3.3)
	game._bot_goal = _station(game, R.Station.SERVE)
	_check(game._bot_brain(avatar.global_position) == Vector2.ZERO, "Bot wartet am offenen Spalt")
	game.clock = R.FLOE_START + R.FLOE_PERIOD - 1.0
	_check(game._bot_brain(avatar.global_position).x > 0.0, "Bot geht bei geschlossenem Spalt hinüber")
	game.force_finish()
	await _stop(game)
	_done.append("floes")


## Client, dessen Uhr vom Server gestellt wird, während die Scholle am schnellsten fährt: Sie darf nicht springen,
## und wer genau dann abspringt, landet neben seiner Absprungstelle (vorher mit 22 m/s quer durch die Küche).
func _test_floe_clock() -> void:
	NetworkManager.mode = NetworkManager.Mode.CLIENT
	GameManager.phase = GameManager.Phase.LOBBY # keine Positionen ans Netz melden, es gibt keins
	var top_speed := 1.5 * R.FLOE_GAP / 2.0 / 4.0 # aus R.floe_gap
	for shift: float in [1.0, -1.0, 0.3, -0.3]: # so weit geht der Client nach (+) oder vor (-)
		var what := "Uhr um %+.1f s gestellt: " % shift
		var game := _start(4, 2, R.Kitchen.FLOES)
		game.set_process(false)
		var server := R.FLOE_START + 1.5
		game.clock = server - shift
		game._floe_clock = game.clock
		game._move_kitchens()
		for i in 2:
			await get_tree().physics_frame
		var body: Node3D = game._kitchens[0]["bodies"][1]
		var own: PlayerAvatar = game._avatars.local_avatar
		own.bot = true
		own.bot_brain = func(_pos: Vector3) -> Vector2: return Vector2.ZERO
		own.teleport(R.kitchen_origin(0, 2) + body.position + Vector3(2.0, 0.02, -2.2), 0.0)
		for i in 10:
			await get_tree().physics_frame
			server += 1.0 / 60.0
		var start := own.position.x - body.position.x
		var last := body.position.x
		var fastest := 0.0
		var pushed := 0.0
		var jumped := false
		for step in 150:
			if step % 30 == 0:
				var state := game._state()
				state[0] = server
				game._rpc_state.callv(state)
			if step == 1:
				own.bot_wants_jump = true
			await get_tree().physics_frame
			server += 1.0 / 60.0
			jumped = jumped or own.position.y > 0.5
			fastest = maxf(fastest, absf(body.position.x - last) * 60.0)
			pushed = maxf(pushed, Vector2(own.velocity.x, own.velocity.z).length())
			last = body.position.x
		var off := absf(own.position.x - body.position.x - start)
		_check(jumped, what + "Figur springt ab")
		_check(fastest > top_speed * 0.8 and fastest < top_speed * Game.FLOE_CATCH_UP * 1.05, what + "Scholle fährt %.2f m/s" % fastest)
		_check(pushed < top_speed * Game.FLOE_CATCH_UP * 1.05, what + "Abspringender bekommt %.2f m/s mit" % pushed)
		_check(off < 0.7, what + "Figur landet %.2f m daneben" % off)
		_check(absf(game._floe_clock - game.clock) < 0.05, what + "Schollen hinken %.2f s hinterher" % (game.clock - game._floe_clock))
		await _stop(game)
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.phase = GameManager.Phase.PLAYING
	_done.append("floe_clock")


func _test_truck() -> void:
	var game := _start(2, 0, R.Kitchen.TRUCK)
	await _frames(2)
	_check(game.variant == R.Kitchen.TRUCK, "Laster")
	var avatar := game._avatars.get_avatar(1)
	avatar.velocity = Vector3.ZERO
	game.clock = float(game._truck_events[0][0]) + 0.05
	game._apply_truck_events()
	_check(avatar.velocity.length() > 3.0, "Kurve/Bremsung schubst die eigene Figur")
	_check(game._truck_index == 1, "Ereignis nur einmal")
	game.force_finish()
	await _stop(game)
	_done.append("truck")


func _test_sahur() -> void:
	var game := _start(4, 2, R.Kitchen.SAHUR)
	await _frames(2)
	_check(game._sahurs.size() == 2, "ein Sahur je Küche")
	var k: int = game.kitchen_of[1]
	_use(game, _station(game, R.Station.CRATE, "kaese"))
	_check(game.held[1] == "kaese:r", "Käse in der Hand")
	game.clock = R.SAHUR_FIRST + 1.0
	var spot: Vector3 = R.kitchen_origin(k, 2) + R.sahur_state(game.clock)[0]
	var avatar := game._avatars.get_avatar(1)
	avatar.global_position = spot + Vector3(0.3, 0.05, 0)
	game._sahur_hits()
	_check(game.held[1] == "", "Sahur haut einem alles aus der Hand")
	_check(avatar.velocity.length() > 3.0, "Sahur schubst")
	game.held[1] = "brot:r"
	game._sahur_hits()
	_check(game.held[1] == "brot:r", "kurz danach nicht gleich wieder")
	game.clock = 1.0
	game._bonked_at.clear()
	avatar.global_position = R.kitchen_origin(k, 2) + R.SAHUR_WAIT + Vector3(0.3, 0.05, 0)
	game._sahur_hits()
	_check(game.held[1] == "brot:r", "wartender Sahur tut nichts")
	game.force_finish()
	await _stop(game)
	_done.append("sahur")


## 5 Spieler: 3 gegen 2, die kleinere Küche bekommt den Ausgleich.
func _test_uneven() -> void:
	var game := _start(5, 2, R.Kitchen.SAHUR)
	await _frames(2)
	_check(game.sizes == [3, 2] and game.biggest == 3, "3 gegen 2")
	game.raw_scores[0] = 122
	game.raw_scores[1] = 100
	_check(game.fair_scores() == [122, 122], "Ausgleich: 100 × √1,5 = 122")
	game.force_finish()
	_check(_ranking.size() == 1 and _ranking[0].size() == 5, "Gleichstand nach Ausgleich: alle vorn")
	await _stop(game)
	_done.append("uneven")


## 3 Spieler: jeder eine eigene Küche.
func _test_solo() -> void:
	var game := _start(3, 0, R.Kitchen.FLOES)
	await _frames(2)
	_check(game.members.size() == 3, "drei Küchen")
	var places: Array[Vector3] = []
	for k in 3:
		places.append(R.kitchen_origin(k, 3))
	_check(places[0].distance_to(places[1]) >= R.KITCHEN_SPACING - 0.1, "Küchen weit genug auseinander")
	game.raw_scores[0] = 10
	game.raw_scores[1] = 50
	game.raw_scores[2] = 30
	game.force_finish()
	_check(_ranking == [[2], [3], [1]], "Rangliste solo %s" % [_ranking])
	await _stop(game)
	_done.append("solo")


func _test_leaving() -> void:
	var game := _start(4, 2, R.Kitchen.TRUCK)
	await _frames(2)
	game.held[2] = "brot:r"
	game.on_player_left(2)
	_check(not game.kitchen_of.has(2) and not game.held.has(2), "Spieler 2 ist weg")
	_check(game._avatars.get_avatar(2) == null, "Figur entfernt")
	_advance(game, 1.0)
	game.force_finish()
	_check(_finished_count == 1, "Runde endet trotzdem")
	await _stop(game)
	_done.append("leaving")


# --- Bot -------------------------------------------------------------------------------------

func _test_bot_decisions() -> void:
	var game := _start(2, 0, R.Kitchen.SAHUR)
	await _frames(2)
	var k: int = game.kitchen_of[1]
	game._bot_asm = game._pick_assembly(1)
	var asm := game._bot_asm
	_check(game.stations[asm]["type"] == R.Station.COUNTER, "Bot baut auf einer Ablage")
	game.orders[k] = [[0, 100.0, 100.0]] # Salat
	var plan := game._bot_decide(1)
	_check(game.stations[plan[0]]["type"] == R.Station.PLATES, "erst ein Teller (%s)" % [plan])
	game.items[k][asm] = "teller:"
	plan = game._bot_decide(1)
	_check(game.stations[plan[0]]["type"] == R.Station.CRATE and game.stations[plan[0]]["extra"] == "salat", "dann Salat holen")
	game.held[1] = "salat:r"
	plan = game._bot_decide(1)
	_check(game.stations[plan[0]]["type"] == R.Station.BOARD and plan[1] == "use", "Salat aufs Brett")
	game.held[1] = ""
	game.items[k][plan[0]] = "salat:r"
	var board: int = plan[0]
	plan = game._bot_decide(1)
	_check(plan[0] == board and plan[1] == "work", "Salat schneiden")
	game.items[k][board] = "salat:g"
	plan = game._bot_decide(1)
	_check(plan[0] == board and plan[1] == "use", "geschnittenen Salat holen")
	game.held[1] = "salat:g"
	game.items[k][board] = ""
	plan = game._bot_decide(1)
	_check(plan[0] == asm, "Salat auf den eigenen Teller")
	game.held[1] = ""
	game.items[k][asm] = "teller:salat:g+tomate:g"
	plan = game._bot_decide(1)
	_check(plan[0] == asm, "fertigen Teller aufnehmen")
	game.held[1] = "teller:salat:g+tomate:g"
	plan = game._bot_decide(1)
	_check(game.stations[plan[0]]["type"] == R.Station.SERVE, "zur Ausgabe")
	game.held[1] = "fleisch:v"
	plan = game._bot_decide(1)
	_check(game.stations[plan[0]]["type"] == R.Station.TRASH, "Verbranntes in den Müll")
	game.force_finish()
	await _stop(game)
	_done.append("bot_decisions")


## Ein echter Bot läuft (Zeit 4× schneller) und serviert mindestens ein Gericht.
func _test_bot_cooks() -> void:
	var game := _start(2, 0, R.Kitchen.SAHUR)
	await _frames(2)
	var own := game._avatars.local_avatar
	own.bot = true
	own.bot_brain = game._bot_brain
	game._bot_asm = game._pick_assembly(1)
	var k: int = game.kitchen_of[1]
	Engine.time_scale = 4.0
	var begin := Time.get_ticks_msec()
	while game.served[k] == 0 and Time.get_ticks_msec() - begin < 25000 and not game._game_over:
		await get_tree().physics_frame
	Engine.time_scale = 1.0
	_check(game.served[k] >= 1, "Bot serviert ein Gericht (Uhr %.0f s, Hand „%s“, Ablage „%s“)" % [
			game.clock, game.held.get(1, ""), game.items[k][game._bot_asm]])
	game.force_finish()
	await _stop(game)
	_done.append("bot_cooks")


func _test_twelve() -> void:
	var game := _start(12, 2, R.Kitchen.FLOES)
	for i in 4:
		await get_tree().physics_frame
	_check(game._avatars.avatars.size() == 12, "12 Figuren")
	_check(game.sizes == [6, 6], "6 gegen 6")
	var positions: Array = game._avatars.avatars.values().map(func(a: PlayerAvatar) -> Vector3: return a.global_position)
	for i in positions.size():
		for j in i:
			_check(positions[i].distance_to(positions[j]) > 0.75, "Figuren %d und %d stehen aufeinander" % [j, i])
	_check(game.orders[0].size() == 2, "Bestellungen da")
	_check(R.max_open(6) == 5, "5 Bestellungen offen bei 6 Köchen")
	# HUD auf dem Bild
	game.orders[0] = []
	for i in R.max_open(6):
		game.orders[0].append([4, 100.0, 100.0])
	await _frames(3)
	var screen := Rect2(Vector2.ZERO, Vector2(1280, 720)).grow(6.0)
	for node: Control in game.find_children("*", "Control", true, false):
		if node.is_visible_in_tree() and (node is Label or node is PanelContainer):
			_check(screen.encloses(node.get_global_rect()), "Anzeige ragt hinaus: %s %s" % [node.name, node.get_global_rect()])
	game.raw_scores[1] = 30
	game.force_finish()
	_check(_ranking.size() == 2 and _ranking[0].size() == 6 and _ranking[0].has(2), "Team 2 gewinnt mit 6 Spielern")
	await _stop(game)
	_done.append("twelve")
