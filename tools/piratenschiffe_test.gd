extends Node
## Test des Minispiels „Piratenschiffe“ ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/piratenschiffe_test.tscn
## Endet mit 0 (alles gut) oder 1. Der Weg über das echte Netz: tools/piratenschiffe_lauf.sh AUSGABEORDNER [PORT [BOTS]]
## Geprüft: Anmeldung und Netz-Sync, Mannschaften für 2 bis 12 Spieler, Seekarte (Inseln, Startplätze),
## Fahrphysik, Kollisionen und Rammen, Deck (Laufen, Grenzen, Mast) und Stationen (nur in Reichweite,
## nur einer je Station, loslassen), Steuer nur am Steuer, Flugbahn und Zielhilfe, Kanonen (nur an der
## Kanone, Nachladen, Schwenkbereich), Treffer, Sinken = raus, Ende bei einem Schiff, Wertung (Sinkreihenfolge,
## Restleben), Hinweise und Leuchten, Verlassen, Bots (Steuer, Kanone, Alleinsegler), zwölf Spieler,
## Entern (Haken und Fenster, Reichweite an der Reling, Haften am fremden Deck, fremde Stationen, Schubsen,
## Zurückspringen, Sinken mit Enterern).

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const RemoteMotion := preload("res://core/remote_motion.gd")
const GameScene := preload("res://minigames/piratenschiffe/piratenschiffe.tscn")
const Game := preload("res://minigames/piratenschiffe/piratenschiffe.gd")
const Rules := preload("res://minigames/piratenschiffe/schiff_rules.gd")
const PLAYERS := 12
const STEPS := 17

var _failed := 0
var _checks := 0
var _done: Array[String] = []
var _ranking: Array = []


func _ready() -> void:
	# Host ohne Netzwerk: Meldungen landen direkt beim „Server“. Spieler 1 ist man selbst.
	NetworkManager.mode = NetworkManager.Mode.HOST
	get_window().size = Vector2i(1280, 720)
	for id in range(1, PLAYERS + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 10000.0
	await _frames(2)
	_test_info()
	_test_crews()
	_test_map()
	_test_physics()
	_test_deck()
	_test_ballistics()
	await _test_start()
	await _test_stations()
	await _test_cannons()
	await _test_sinking()
	await _test_timeout()
	await _test_leaving()
	await _test_boarding()
	await _test_boarding_sinking()
	await _test_bots()
	await _test_bot_battle()
	await _test_twelve()
	# Ein Skriptfehler bricht nur die eine Funktion ab, das darf nicht als bestanden gelten
	_check(_done.size() == STEPS, "nicht bis zum Ende gekommen: %s" % [_done])
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## Neue Runde (Spieler 1 = lokal), gleich im Kampf.
func _start(count: int, p_teams: Array = []) -> Game:
	_ranking = []
	var game: Game = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	game.teams = p_teams
	game.info = MinigameRegistry.get_info("piratenschiffe")
	NetworkManager._last_requests.clear()
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void: _ranking = ranking)
	game.setup(game.players, p_teams)
	game.start()
	return game


## Schiff an eine Stelle legen, stillstehend.
func _put(game: Game, index: int, pos: Vector3, yaw: float) -> void:
	var ship: Dictionary = game._ships[index]
	ship["pos"] = pos
	ship["yaw"] = yaw
	ship["speed"] = 0.0
	ship["sail"] = 0.0
	ship["throttle"] = 0.0
	ship["rudder"] = 0.0


## Server einige Zeit rechnen lassen (Kugeln und Schiffe), ohne auf Bilder zu warten.
func _run(game: Game, seconds: float, step := 1.0 / 60.0) -> void:
	var t := 0.0
	while t < seconds:
		game._advance_balls(step)
		if game._state == Game.State.FIGHT:
			game._server_tick(step)
		t += step


## Spieler an eine Station stellen (auf dem Deck hingehen, dann nehmen).
func _man(game: Game, id: int, station: int) -> bool:
	if int(game._people[id]["station"]) >= 0:
		game._server_use(id, -1)
	game._people[id]["deck"] = Rules.station_spot(station)
	return game._server_use(id, station)


func _test_info() -> void:
	var info := MinigameRegistry.get_info("piratenschiffe")
	_check(info != null and info.supports_teams and not info.supports_solo, "info.tres fehlt oder Modus falsch")
	_check(info.min_players == 2 and info.max_players == 12 and info.max_teams == 4, "Spielerzahl falsch")
	_check(info.team_names.size() == 4 and info.team_colors.size() == 4, "Mannschaftsnamen fehlen")
	_check(info.uneven_teams, "ungleiche Teams nicht erlaubt")
	_check(info.description.length() < 200, "Beschreibung zu lang")
	_check(info.max_duration >= Game.ROUND_TIME + Game.END_TIME + 2.0, "Framework bricht vor Ende der 3 Minuten ab")
	_check(is_equal_approx(Game.ROUND_TIME, 180.0), "Zeitlimit nicht 3 Minuten")
	_check(RemoteMotion.GAMES.has("piratenschiffe") and RemoteMotion.GAMES.size() == RemoteMotion.GAME_NAMES.size(),
			"Netz-Sync: Schalter fehlt")
	_check(RemoteMotion.DEFAULT_MODES.get("piratenschiffe") == RemoteMotion.Mode.EXTRAPOLATION, "Netz-Sync: Standard nicht Extrapolation")
	_done.append("info")


func _test_crews() -> void:
	for count in range(2, PLAYERS + 1):
		var ids: Array = range(1, count + 1)
		var crews := Rules.make_crews(ids, [])
		var all: Array = []
		var sizes: Array = []
		for crew: Array in crews:
			all.append_array(crew)
			sizes.append(crew.size())
		all.sort()
		_check(all == ids, "%d Spieler: nicht jeder genau einmal an Bord" % count)
		_check(sizes.max() - sizes.min() <= 1, "%d Spieler: Mannschaften ungleich %s" % [count, sizes])
		_check(crews.size() <= 4, "%d Spieler: zu viele Schiffe" % count)
		_check(sizes.max() <= Rules.STATIONS.size(), "%d Spieler: mehr Mann als Stationen" % count)
		if count <= 4:
			_check(crews.size() == count, "%d Spieler: nicht jeder allein" % count)
	_check(Rules.make_crews([1, 2, 3, 4], [[4, 1], [2, 3]]) == [[4, 1], [2, 3]], "Teams nicht übernommen")
	_check(Rules.max_hp(2, 3) > Rules.max_hp(3, 3), "kleinere Mannschaft ohne Ausgleich")
	_check(Rules.max_hp(6, 6) > Rules.max_hp(1, 1), "große Schiffe nicht stärker als Einmannschiffe")
	_done.append("crews")


func _test_map() -> void:
	for ships in range(2, 5):
		var arena := Rules.arena_radius(ships)
		_check(arena >= 170.0, "%d Schiffe: Karte zu klein (%.0f m)" % [ships, arena])
		var islands := Rules.islands(ships)
		_check(islands.size() >= 5, "%d Schiffe: nur %d Inseln" % [ships, islands.size()])
		_check(islands == Rules.islands(ships), "Inseln nicht auf allen Rechnern gleich")
		for i in ships:
			var a: Vector3 = Rules.spawn(i, ships)[0]
			_check(Vector2(a.x, a.z).length() < arena - 25.0, "Startplatz am Rand")
			for island: Array in islands:
				_check(Vector2(a.x, a.z).distance_to(island[0]) > float(island[1]) + 25.0, "Startplatz an einer Insel")
			for j in i:
				_check(a.distance_to(Rules.spawn(j, ships)[0]) > 120.0, "Startplätze zu nah")
		for island: Array in islands:
			_check((island[0] as Vector2).length() + float(island[1]) < arena - 15.0, "Insel im Rand")
	_done.append("map")


func _test_physics() -> void:
	var ship := { "pos": Vector3(0, 0, 100), "yaw": 0.0, "speed": 0.0, "sail": 0.0, "rudder": 0.0 }
	for i in 600:
		Rules.step(ship, 1.0, 1.0 / 60.0)
	_check(float(ship["sail"]) > 0.99 and float(ship["speed"]) > 5.0, "Schiff nimmt keine Fahrt auf: %s" % ship["speed"])
	_check((ship["pos"] as Vector3).z < 80.0 and absf((ship["pos"] as Vector3).x) < 0.01, "Schiff fährt nicht nach vorn (-Z)")
	# Das Segel bleibt stehen, wenn niemand Gas gibt
	Rules.step(ship, 0.0, 1.0)
	_check(float(ship["sail"]) > 0.99, "Segel fällt von selbst")
	var yaw: float = ship["yaw"]
	ship["rudder"] = -1.0
	for i in 120:
		Rules.step(ship, 0.0, 1.0 / 60.0)
	_check(float(ship["yaw"]) > yaw + 0.3, "Ruder links dreht nicht nach links")
	# Inseln und Rand schieben hinaus
	var islands: Array = [[Vector2.ZERO, 20.0]]
	var a := { "pos": Vector3(0, 0, 5), "yaw": 0.0, "speed": 5.0, "sail": 1.0 }
	for i in 10:
		Rules.resolve([a], 180.0, islands)
	for c in Rules.circles(a["pos"], a["yaw"]):
		_check(Vector2(c.x, c.z).length() >= 20.0 + Rules.CIRCLE_RADIUS - 0.05, "Schiff steckt in der Insel")
	var b := { "pos": Vector3(190, 0, 0), "yaw": 0.0, "speed": 5.0, "sail": 1.0 }
	Rules.resolve([b], 180.0, [])
	_check((b["pos"] as Vector3).x < 180.0 - Rules.CIRCLE_RADIUS + 0.01, "Schiff fährt aus dem Seegebiet")
	# Rammen: zwei Schiffe frontal ineinander geben Schaden, nebeneinander schrammen nicht
	var c := { "pos": Vector3(60, 0, 0), "yaw": 0.0, "speed": 8.0, "sail": 1.0 }
	var d := { "pos": Vector3(60, 0, -20), "yaw": PI, "speed": 8.0, "sail": 1.0 }
	var bumps := Rules.resolve([c, d], 180.0, [])
	_check(bumps.size() == 1 and Rules.ram_damage(bumps[0][2]) > 10.0, "Frontalrammen ohne Schaden: %s" % [bumps])
	var e := { "pos": Vector3(80, 0, 0), "yaw": 0.0, "speed": 3.0, "sail": 1.0 }
	var f := { "pos": Vector3(86, 0, 0), "yaw": 0.0, "speed": 3.0, "sail": 1.0 }
	bumps = Rules.resolve([e, f], 180.0, [])
	_check(bumps.size() == 1 and Rules.ram_damage(bumps[0][2]) == 0.0, "Längsseits schrammen macht Schaden")
	# Rumpf
	_check(Rules.hits_hull(Vector3.ZERO, 0.0, Vector3(3.5, 1.5, 3.0)), "Bordwand nicht getroffen")
	_check(not Rules.hits_hull(Vector3.ZERO, 0.0, Vector3(5.0, 1.0, 0.0)), "Treffer neben dem Rumpf")
	_check(not Rules.hits_hull(Vector3.ZERO, 0.0, Vector3(0.0, 7.0, 0.0)), "Treffer über dem Rumpf")
	_check(Rules.hits_hull(Vector3.ZERO, PI / 2.0, Vector3(9.0, 1.0, 0.0)), "gedrehter Rumpf falsch")
	_check(Rules.hits_island(Vector3(0, 2.0, 0), islands) and not Rules.hits_island(Vector3(30, 1.0, 0), islands), "Inselprüfung falsch")
	_done.append("physics")


func _test_deck() -> void:
	# Deck: man bleibt innerhalb der Reling, vorne wird es schmal, der Mast ist im Weg
	_check(Rules.clamp_deck(Vector2(10.0, 0.0)).x <= Rules.HALF_WIDTH - Rules.DECK_EDGE + 0.001, "über die Reling gelaufen")
	_check(Rules.clamp_deck(Vector2(0.0, 30.0)).y <= Rules.DECK_BACK + 0.001, "hinten vom Schiff gelaufen")
	_check(absf(Rules.clamp_deck(Vector2(3.0, -9.5)).x) < 1.5, "am Bug zu breit")
	_check(Rules.clamp_deck(Vector2(0.0, Rules.MAST_Z)).distance_to(Vector2(0, Rules.MAST_Z)) >= Rules.MAST_RADIUS, "durch den Mast gelaufen")
	_check(Rules.clamp_deck(Vector2(NAN, 0.0)).is_finite(), "kaputte Deckposition angenommen")
	# Jede Station liegt auf dem Deck und ist von dort erreichbar
	var kinds := {}
	for i in Rules.STATIONS.size():
		var spot := Rules.station_spot(i)
		_check(Rules.clamp_deck(spot).distance_to(spot) < 0.5, "Station %d nicht auf dem Deck" % i)
		_check(Rules.station_near(spot) == i, "Station %d: daneben findet man eine andere" % i)
		kinds[Rules.station_kind(i)] = int(kinds.get(Rules.station_kind(i), 0)) + 1
		for j in i:
			_check(spot.distance_to(Rules.station_spot(j)) > 1.2, "Stationen %d und %d zu nah" % [j, i])
	_check(kinds.get(Rules.Kind.HELM) == 1 and kinds.get(Rules.Kind.MAST) == 1 and kinds.get(Rules.Kind.CANNON) == 6, "Stationen fehlen: %s" % kinds)
	_check(Rules.cannons_on(-1).size() == 3 and Rules.cannons_on(1).size() == 3, "nicht drei Kanonen je Seite")
	_check(Rules.station_near(Vector2(0, 2.5)) == -1, "Station aus der Ferne erreichbar")
	# Startplätze an Deck: verschieden und auf dem Deck
	for i in 6:
		var p := Rules.deck_start(i)
		_check(Rules.clamp_deck(p).distance_to(p) < 0.01, "Startplatz %d nicht auf dem Deck" % i)
		for j in i:
			_check(p.distance_to(Rules.deck_start(j)) > 0.9, "Startplätze an Deck zu nah")
	_done.append("deck")


func _test_ballistics() -> void:
	_check(Rules.max_range() > Rules.DECK_SIGHT, "Kanonen reichen nicht bis zur Sichtweite: %.1f" % Rules.max_range())
	for distance: float in [15.0, 40.0, 70.0, 100.0]:
		var pitch := Rules.pitch_for(distance)
		_check(not is_nan(pitch), "kein Winkel für %d m" % distance)
		if is_nan(pitch):
			continue
		var ball := { "pos": Vector3(0, Rules.MUZZLE_Y, 0), "vel": Rules.ball_velocity(0.0, 0.0, pitch) }
		while -(ball["pos"] as Vector3).z < distance and (ball["pos"] as Vector3).y > -1.0:
			Rules.ball_step(ball, 1.0 / 60.0)
		var y := (ball["pos"] as Vector3).y
		_check(y > 0.0 and y < Rules.HIT_HEIGHT, "Winkel für %d m kommt in %.1f m Höhe an" % [distance, y])
	_check(is_nan(Rules.pitch_for(300.0)), "300 m sollte zu weit sein")
	_check(is_equal_approx(Rules.clamp_aim(0.1, 1), PI / 2.0 - Rules.ARC), "Bug ist kein Ziel")
	_check(is_equal_approx(Rules.clamp_aim(PI / 2.0 - 0.1, -1), -PI / 2.0 + Rules.ARC), "Steuerbordkanone schießt nach Backbord")
	_check(Rules.aim_allowed(-PI / 2.0, 0.2, -1) and not Rules.aim_allowed(-PI / 2.0, 0.2, 1), "Schwenkbereich falsch")
	_check(not Rules.aim_allowed(PI / 2.0, 1.2, 1) and not Rules.aim_allowed(NAN, 0.2, 1), "unmögliches Ziel erlaubt")
	var right := Rules.muzzle(Vector3.ZERO, 0.0, Rules.cannons_on(-1)[0])
	_check(right.x > 3.0 and Rules.ball_velocity(0.0, -PI / 2.0, 0.1).x > 30.0, "Steuerbord ist nicht rechts")
	# Wertung: Schwimmende vor Versenkten, später gesunken vor früher gesunken, mehr Leben vor weniger
	_check(Rules.rank_value(1.0, 100.0, -1) > Rules.rank_value(100.0, 100.0, 3), "Versenkte vor Schwimmenden")
	_check(Rules.rank_value(0.0, 100.0, 1) > Rules.rank_value(0.0, 100.0, 0), "früher gesunken liegt vorn")
	_check(Rules.rank_value(80.0, 100.0, -1) > Rules.rank_value(40.0, 100.0, -1), "Restleben zählt nicht")
	_check(Rules.rank_value(50.0, 100.0, -1) == Rules.rank_value(100.0, 200.0, -1), "Restleben nicht anteilig")
	_done.append("ballistics")


func _test_start() -> void:
	var game := _start(4, [[2, 1], [3, 4]])
	await _frames(2)
	_check(game._ships.size() == 2, "2 Teams, aber %d Schiffe" % game._ships.size())
	_check(game._ships[0]["name"] == "Die Rotbärte", "Teamname fehlt: %s" % game._ships[0]["name"])
	var characters := game.find_children("*", "Character", true, false)
	_check(characters.size() == 4, "%d Figuren" % characters.size())
	_check(game._camera != null and game._camera.current, "keine Kamera")
	_check(game._state == Game.State.FIGHT, "Spiel läuft nicht")
	_check(game._people[1]["station"] == -1 and game._people[1]["alive"], "Start nicht frei an Deck")
	_check(game._hint_label.text.contains("laufen"), "Hinweiszeile erklärt das Laufen nicht: %s" % game._hint_label.text)
	_check(game._help != null and game._help.step_text().contains("Station"), "kein nächster Schritt: %s" % game._help.step_text())
	# Laufen: die eigene Figur bewegt sich auf dem Deck, nicht über die Reling
	var before: Vector2 = game._people[1]["deck"]
	for i in 60:
		game._walk(game._people[1], Vector2(1, 0), 1.0 / 30.0)
	var after: Vector2 = game._people[1]["deck"]
	_check(after.distance_to(before) > 1.0, "Figur läuft nicht")
	_check(absf(after.x) <= Rules.HALF_WIDTH - Rules.DECK_EDGE + 0.01, "Figur läuft über die Reling")
	# Fremde Meldungen: auf dem Deck gehalten, kaputte Werte ignoriert
	game._server_walk(3, 50.0, 0.0, 0.0)
	_check(absf((game._people[3]["deck"] as Vector2).x) < Rules.HALF_WIDTH, "Server lässt Figur vom Deck")
	game._server_walk(3, NAN, 0.0, 0.0)
	_check((game._people[3]["deck"] as Vector2).is_finite(), "Server nimmt kaputte Position an")
	game.free()
	_done.append("start")


func _test_stations() -> void:
	var game := _start(4, [[2, 1], [3, 4]])
	await _frames(1)
	# Zu weit weg: nichts
	game._people[1]["deck"] = Vector2(0, -8.0)
	_check(not game._server_use(1, Rules.HELM), "Steuer aus der Ferne übernommen")
	# Hingehen: die Station in Reichweite leuchtet und zeigt die Taste
	game._people[1]["deck"] = Rules.station_spot(Rules.HELM) + Vector2(0.6, 0)
	game._local_tick(0.016)
	game._update_visuals(0.016)
	_check(game._near_station == Rules.HELM, "Steuer in Reichweite nicht erkannt")
	var look: Dictionary = game._ships[0]["look"]
	var glow: StandardMaterial3D = look["glow"][Rules.HELM]
	_check(glow.albedo_color.a > 0.5, "Station in Reichweite leuchtet nicht")
	_check((look["prompt"] as Label3D).visible and (look["prompt"] as Label3D).text.contains("Steuer"), "kein Tasten-Schild an der Station")
	_check((game._ships[1]["look"]["glow"][Rules.HELM] as StandardMaterial3D).albedo_color.a < 0.05, "fremdes Schiff leuchtet")
	game._update_hud(0.016)
	_check(game._hint_label.text.contains("Steuer übernehmen"), "Hinweis nennt die Station nicht: %s" % game._hint_label.text)
	_check(game._try_interact(), "Taste übernimmt die Station nicht")
	_check(game._people[1]["station"] == Rules.HELM, "nicht am Steuer")
	_check(game.event_counts["station"] == 1, "Station nicht gezählt")
	# Ein zweiter darf nicht an dieselbe Station
	game._people[2]["deck"] = Rules.station_spot(Rules.HELM)
	_check(not game._server_use(2, Rules.HELM), "zwei am Steuer")
	# Nur am Steuer wird gesteuert; ohne Steuermann geht das Ruder in die Mitte, das Segel bleibt
	game._server_helm(2, 1.0, 1.0)
	_check(float(game._ships[0]["throttle"]) == 0.0, "Steuern ohne Steuer")
	game._server_helm(1, 1.0, 0.6)
	var start: Vector3 = game._ships[0]["pos"]
	_run(game, 3.0)
	_check((game._ships[0]["pos"] as Vector3).distance_to(start) > 3.0, "Schiff fährt nicht")
	var sail: float = game._ships[0]["sail"]
	game._use_cooldown = 0.0
	NetworkManager._last_requests.clear()
	_check(game._try_interact() and game._people[1]["station"] == -1, "Steuer loslassen geht nicht")
	_run(game, 2.0)
	_check(absf(float(game._ships[0]["rudder"])) < 0.01, "Ruder bleibt ohne Steuermann stehen")
	_check(is_equal_approx(float(game._ships[0]["sail"]), sail), "Segel ändert sich ohne Steuermann")
	game._server_helm(1, 1.0, 1.0)
	_check(is_equal_approx(float(game._ships[0]["rudder"]), 0.0), "Steuern nach dem Loslassen")
	# Mast: hochklettern, Sicht weiter, Gegner gesichtet für die ganze Mannschaft
	_put(game, 0, Vector3(0, 0, 100), 0.0)
	_put(game, 1, Vector3(0, 0, -100), 0.0)
	_check(not game._spotted(1), "Gegner in 200 m ohne Ausguck sichtbar")
	_check(_man(game, 2, Rules.MAST), "Mast nicht erreichbar")
	_check(game._spotted(1), "Ausguck markiert den Gegner nicht für die Mannschaft")
	game._people[1]["deck"] = Rules.station_spot(Rules.MAST)
	game._local_tick(0.016)
	_check(game._near_station != Rules.MAST, "besetzte Station wird angeboten")
	game._server_use(2, -1)
	_check(_man(game, 1, Rules.MAST), "Mast nach dem Herunterklettern nicht frei")
	for i in 80:
		game._place_character(1, 1.0 / 60.0)
	_check(float(game._people[1]["climb"]) >= 1.0, "nicht hochgeklettert")
	game._update_visuals(0.016)
	_check(game._env.fog_density < Game.FOG_DECK, "im Ausguck nicht weiter Sicht")
	var character: Character = game._people[1]["character"]
	_check(character.position.y > Rules.NEST_Y - 2.0, "Figur nicht oben im Ausguck")
	game._update_hud(0.016)
	_check(game._load_label.text.contains("Gesichtet: 1"), "Ausguck zählt Gegner nicht: %s" % game._load_label.text)
	game.free()
	_done.append("stations")


func _test_cannons() -> void:
	var game := _start(4, [[2, 1], [3, 4]])
	await _frames(1)
	_put(game, 0, Vector3(0, 0, 100), 0.0)
	_put(game, 1, Vector3(-40, 0, 100), 0.0) # Backbord (links)
	var port: int = Rules.cannons_on(1)[1]
	# Nur die große Insel in der Mitte (die kleinen liegen je nach Saat irgendwo)
	game._islands = [game._islands[0]]
	# Ohne Kanone kein Schuss
	_check(not game._server_fire(1, PI / 2.0, 0.05), "Schuss ohne Kanone")
	_check(_man(game, 1, port), "Kanone nicht erreichbar")
	_check(not game._server_fire(1, -PI / 2.0, 0.05), "Backbordkanone schießt nach Steuerbord")
	var muzzle := Rules.muzzle(game._ships[0]["pos"], 0.0, port)
	var pitch := Rules.pitch_for(Vector2(-40 - muzzle.x, 100 - muzzle.z).length())
	var aim := atan2(-(-40 - muzzle.x), -(100 - muzzle.z))
	_check(game._server_fire(1, aim, pitch), "Schuss geht nicht")
	_check(game.event_counts["schuss"] == 1, "Schuss nicht gezählt")
	_check(not game._server_fire(1, aim, pitch), "Kanone ohne Nachladen")
	_check(game._ships[0]["reload"].has(port), "Kanone lädt nicht nach")
	var hp: float = game._ships[1]["hp"]
	_run(game, 2.0)
	_check(game.event_counts["treffer"] == 1, "Kugel trifft nicht")
	_check(float(game._ships[1]["hp"]) < hp, "Treffer ohne Schaden")
	_check(int(game._hits.get(1, 0)) == 1, "Treffer nicht für den Rekord gezählt")
	_run(game, Rules.RELOAD_TIME)
	_check(game._server_fire(1, aim, pitch), "Kanone lädt nicht wieder")
	# Kugeln in die Insel: weg, kein Treffer
	_put(game, 0, Vector3(40, 0, 0), 0.0)
	_put(game, 1, Vector3(-40, 0, 0), 0.0)
	_run(game, Rules.RELOAD_TIME + 0.2)
	var hits: int = game.event_counts["treffer"]
	game._server_fire(1, PI / 2.0, Rules.pitch_for(78.0))
	_run(game, 3.0)
	_check(game.event_counts["treffer"] == hits and game._balls.is_empty(), "Kugel fliegt durch die Insel")
	# Zielanzeige und Ladeanzeige an der Kanone
	game._rel = PI / 2.0
	game._update_visuals(0.016)
	_check((game._marker["root"] as Node3D).visible, "keine Zielanzeige an der Kanone")
	game._update_hud(0.016)
	_check(game._load_label.text.begins_with("Kanone"), "keine Ladeanzeige: %s" % game._load_label.text)
	game.free()
	_done.append("cannons")


func _test_sinking() -> void:
	var game := _start(6, [[1, 2], [3, 4], [5, 6]])
	await _frames(1)
	_put(game, 0, Vector3(0, 0, 100), 0.0)
	_put(game, 1, Vector3(-40, 0, 100), 0.0)
	_put(game, 2, Vector3(100, 0, -100), 0.0)
	_check(_man(game, 3, Rules.HELM), "Steuer nicht erreichbar")
	game._ships[1]["hp"] = Rules.BALL_DAMAGE * 0.5
	game._server_damage(1, Rules.BALL_DAMAGE, 0, 1, Vector3(-40, 1, 100), 99)
	_check(int(game._ships[1]["sunk"]) == 0, "Schiff sinkt nicht")
	_check(not game._people[3]["alive"] and not game._people[4]["alive"], "Mannschaft nicht raus")
	_check(game._people[3]["station"] == -1, "Versenkter steht noch am Steuer")
	_check(game._state == Game.State.FIGHT, "Spiel endet, obwohl noch zwei Schiffe schwimmen")
	game._people[3]["deck"] = Rules.station_spot(Rules.HELM)
	_check(not game._server_use(3, Rules.HELM), "Versenkter übernimmt eine Station")
	# Treffer auf ein versenktes Schiff zählen nicht
	game._server_damage(1, Rules.BALL_DAMAGE, 0, 1, Vector3.ZERO, 98)
	_check(int(game._ships[1]["sunk"]) == 0 and game._sunk_count == 1, "Versenktes Schiff sinkt doppelt")
	game._ships[2]["hp"] = 1.0
	game._server_damage(2, Rules.BALL_DAMAGE, 0, 1, Vector3(100, 1, -100), 97)
	_check(game._state == Game.State.END, "Spiel endet nicht beim letzten Schiff")
	game._timer = 0.0
	game._finish_game()
	_check(_ranking.size() == 3 and _ranking[0] == [1, 2] and _ranking[1] == [5, 6] and _ranking[2] == [3, 4],
			"Rangliste nicht nach Sinkreihenfolge: %s" % [_ranking])
	_check(game._center_label.text.contains("letztes Schiff"), "Siegtext falsch: %s" % game._center_label.text)
	game.free()
	_done.append("sinking")


func _test_timeout() -> void:
	# Nach drei Minuten zählt das Restleben (anteilig)
	var game := _start(3)
	await _frames(1)
	_check(game._ships.size() == 3 and game._ships[0]["crew"] == [1], "3 Spieler segeln nicht allein")
	_check(game._ships[0]["name"] == "Spieler 1", "Einzelschiff trägt nicht den Spielernamen")
	game._ships[0]["hp"] = float(game._ships[0]["max_hp"]) * 0.3
	game._ships[1]["hp"] = float(game._ships[1]["max_hp"]) * 0.9
	game._ships[2]["hp"] = 1.0
	game._server_damage(2, Rules.BALL_DAMAGE, 0, 1, Vector3.ZERO, 5)
	game._timer = 0.01
	game._process(0.02)
	_check(game._state == Game.State.END, "Zeit läuft nicht ab")
	game._timer = 0.0
	game._process(0.02)
	_check(_ranking == [[2], [1], [3]], "Rangliste nach Zeit falsch: %s" % [_ranking])
	_check(game._center_label.text.begins_with("Zeit um"), "Siegtext nach Zeit falsch: %s" % game._center_label.text)
	game.free()
	_done.append("timeout")


func _test_leaving() -> void:
	var game := _start(4, [[2, 1], [3, 4]])
	await _frames(1)
	_check(_man(game, 2, Rules.HELM), "Steuer nicht erreichbar")
	game.on_player_left(2)
	await _frames(1)
	_check(game._ships[0]["crew"] == [1] and game.occupant(0, Rules.HELM) == -1, "Steuer bleibt besetzt")
	_check(game.find_children("*", "Character", true, false).size() == 3, "Figur bleibt")
	_check(_man(game, 1, Rules.HELM), "Steuer nach dem Verlassen nicht frei")
	game._ships[1]["hp"] = 10.0
	game.force_finish()
	_check(_ranking.size() == 2 and _ranking[0].has(1), "Ende nach dem Verlassen ohne Rangliste: %s" % [_ranking])
	game.free()
	_done.append("leaving")


## Entern: Haken beim Berühren, Fenster, Reichweite an der Reling, Haften am fremden Deck, fremde
## Stationen, Schubsen, Zurückspringen, Bots springen zurück.
func _test_boarding() -> void:
	var game := _start(4, [[1, 2], [3, 4]])
	await _frames(1)
	game._islands = [game._islands[0]]
	# Rechnung: Spalt zwischen den Rümpfen, Landepunkt nur aus der Nähe der Reling
	var gap: Array = Rules.hull_gap(Vector3.ZERO, 0.0, Vector3(10, 0, 0), 0.0)
	_check(is_equal_approx(float(gap[0]), 10.0 - Rules.CIRCLE_RADIUS * 2.0) and (gap[1] as Vector2).x < -0.9, "Rumpfspalt falsch: %s" % [gap])
	_check(not Rules.board_spot(Vector3.ZERO, 0.0, Vector2(-3.0, 0), Vector3(7, 0, 0), 0.0).is_finite(), "Sprung von der falschen Seite")
	var landing := Rules.board_spot(Vector3.ZERO, 0.0, Vector2(3.0, 0), Vector3(7, 0, 0), 0.0)
	_check(landing.is_finite() and landing.x < 0.0 and Rules.clamp_deck(landing) == landing, "Landepunkt nicht auf dem fremden Deck: %s" % landing)
	# Weit auseinander: kein Fenster
	_put(game, 0, Vector3(0, 0, 100), 0.0)
	_put(game, 1, Vector3(30, 0, 100), 0.0)
	game._people[1]["deck"] = Vector2(3.0, 0)
	_run(game, 0.1)
	_check(not game.can_board(0, 1) and not game._server_board(1, 1), "Entern über 30 m")
	game._local_tick(0.016)
	_check(game._board_target == -1, "Entern angeboten, obwohl die Schiffe weit weg sind")
	# Längsseits gehen: Rümpfe berühren sich, Haken greifen
	_put(game, 1, Vector3(6.4, 0, 100), 0.0)
	_run(game, 0.1)
	_check(game._hooks.size() == 1 and game.event_counts["haken"] == 1, "Schiffe verhaken sich nicht")
	_check(game.can_board(0, 1), "verhakt, aber kein Entern möglich")
	game._ships[0]["speed"] = 8.0
	game._ships[0]["sail"] = 1.0
	_run(game, 0.5)
	_check(absf(float(game._ships[0]["speed"])) <= Rules.HOOK_SPEED + 0.05, "verhaktes Schiff fährt davon: %.1f" % float(game._ships[0]["speed"]))
	game._ships[0]["sail"] = 0.0
	_put(game, 0, Vector3(0, 0, 100), 0.0)
	_put(game, 1, Vector3(9.0, 0, 100), 0.0)
	var before := float(Rules.hull_gap(game._ships[0]["pos"], 0.0, game._ships[1]["pos"], 0.0)[0])
	_run(game, 0.5)
	var after := float(Rules.hull_gap(game._ships[0]["pos"], 0.0, game._ships[1]["pos"], 0.0)[0])
	_check(after < before - 0.3, "Haken ziehen die Schiffe nicht zusammen (%.2f -> %.2f)" % [before, after])
	_put(game, 0, Vector3(0, 0, 100), 0.0)
	_put(game, 1, Vector3(7.0, 0, 100), 0.0)
	# Anzeige: Leinen, Schild und Hinweis an der Reling; mitten an Deck nur der Hinweis auf die Haken
	game._people[1]["deck"] = Vector2(0, 3.0)
	game._local_tick(0.016)
	game._update_hud(0.016)
	_check(game._board_target == -1, "Entern mitten vom Deck aus")
	_check(game._hint_label.text.contains("Enterhaken"), "kein Hinweis auf die Haken: %s" % game._hint_label.text)
	game._people[1]["deck"] = Vector2(3.0, 0)
	game._local_tick(0.016)
	game._update_visuals(0.016)
	game._update_hud(0.016)
	_check(game._board_target == 1, "Entern an der Reling nicht angeboten")
	_check(game._hint_label.text.contains("Entern"), "Hinweis nennt das Entern nicht: %s" % game._hint_label.text)
	var prompt: Label3D = game._ships[0]["look"]["prompt"]
	_check(prompt.visible and prompt.text.contains("Entern"), "kein Schild „Entern“: %s" % prompt.text)
	_check(game._ropes.size() == 1 and (game._ropes.values()[0] as Array).size() == 2, "keine Enterleinen zu sehen")
	# Hinüberspringen (über die Taste): Figur hängt jetzt am fremden Schiff
	NetworkManager._last_requests.clear()
	game._use_cooldown = 0.0
	_check(game._try_board(), "Taste springt nicht")
	var me: Dictionary = game._people[1]
	_check(int(me["ship"]) == 1 and int(me["home"]) == 0, "nicht auf dem fremden Schiff")
	_check(game.event_counts["entern"] == 1, "Entern nicht gezählt")
	var character: Character = me["character"]
	_check(character.get_parent() == game._ships[1]["look"]["body"], "Figur hängt nicht am fremden Schiff")
	_check(Rules.clamp_deck(me["deck"]) == me["deck"], "Landepunkt nicht auf dem Deck")
	for i in 40:
		game._place_character(1, 1.0 / 60.0)
	_put(game, 1, Vector3(40, 0, 60), 1.0)
	game._update_visuals(0.016)
	var deck: Vector2 = me["deck"]
	var expected := Rules.to_world(Vector3(40, 0, 60), 1.0, Vector3(deck.x, Rules.DECK_Y, deck.y))
	_check(character.global_position.distance_to(expected) < 0.8, "Figur fährt nicht mit dem fremden Schiff mit")
	game._update_hud(0.016)
	_check(game._role_label.text.contains("geentert") and game._role_label.text.begins_with("Die Rotbärte"),
			"Anzeige zeigt das Entern nicht: %s" % game._role_label.text)
	# Drüben laufen: auf dem fremden Deck gehalten
	for i in 60:
		game._walk(me, Vector2(1, 0), 1.0 / 30.0)
	_check(Rules.clamp_deck(me["deck"]) == me["deck"], "Figur verlässt das fremde Deck")
	# Fremdes Steuer: der Steuermann wird weggeschubst und kann kurz nicht zurück, dann steuert der Enterer
	_put(game, 0, Vector3(0, 0, 100), 0.0)
	_put(game, 1, Vector3(7.0, 0, 100), 0.0)
	_check(_man(game, 3, Rules.HELM), "Steuer nicht erreichbar")
	me["deck"] = Rules.station_spot(Rules.HELM) + Vector2(1.0, 0)
	_check(game.shove_target(1) == 3, "Steuermann nicht in Schubsweite")
	_check(game._server_shove(1), "Schubsen geht nicht")
	_check(int(game._people[3]["station"]) == -1 and int(game._people[3]["ship"]) == 1, "Steuermann bleibt am Steuer")
	_check(game.event_counts["schubser"] == 1, "Schubser nicht gezählt")
	_check(not game._server_shove(1), "Schubsen ohne Abklingzeit")
	game._people[3]["deck"] = Rules.station_spot(Rules.HELM)
	_check(not game._server_use(3, Rules.HELM), "Geschubster nimmt sofort wieder das Steuer")
	_check(_man(game, 1, Rules.HELM), "Enterer kann das fremde Steuer nicht übernehmen")
	game._server_helm(1, 1.0, -1.0)
	_check(float(game._ships[1]["throttle"]) == 1.0 and float(game._ships[0]["throttle"]) == 0.0, "Enterer steuert das falsche Schiff")
	# Mannschaftskameraden schubst man nicht
	game._people[4]["deck"] = Rules.station_spot(Rules.HELM) + Vector2(-1.0, 0)
	game._people[3]["deck"] = Rules.station_spot(Rules.HELM) + Vector2(-1.5, 0)
	_check(game.shove_target(4) == 1, "Verteidiger findet den Enterer nicht")
	# Verteidiger schubst den Enterer: solange die Schiffe nah sind, fliegt er zurück aufs eigene Schiff
	_check(game._server_shove(4), "Verteidiger kann nicht schubsen")
	_check(int(me["ship"]) == 0 and int(me["station"]) == -1, "Enterer fliegt nicht zurück")
	_check(character.get_parent() == game._ships[0]["look"]["body"], "Figur hängt nach dem Zurückfliegen nicht am eigenen Schiff")
	_check(float(game._ships[1]["throttle"]) == 1.0, "Segel des Enterers nicht übernommen")
	# Noch einmal rüber, dann reißen die Leinen: drüben festsitzen, bis die Schiffe wieder nah sind
	game._stun.clear()
	me["deck"] = Vector2(3.0, 0)
	_check(game._server_board(1, 1), "zweites Entern geht nicht")
	_put(game, 1, Vector3(30, 0, 100), 0.0)
	_run(game, 0.1)
	_check(game._hooks.is_empty() and not game.can_board(1, 0), "Leinen reißen nicht")
	me["deck"] = Vector2(-3.0, 0)
	_check(not game._server_board(1, 0), "Zurückspringen über 20 m")
	_put(game, 1, Vector3(7.5, 0, 100), 0.0)
	_check(game._hooks.is_empty() and game.can_board(1, 0), "ganz nah ohne Haken kein Zurück")
	_check(game._server_board(1, 0) and int(me["ship"]) == 0, "Zurückspringen geht nicht")
	# Ohne neue Berührung lösen sich die Haken nach HOOK_TIME
	_put(game, 1, Vector3(6.4, 0, 100), 0.0)
	_run(game, 0.05)
	_put(game, 1, Vector3(7.2, 0, 100), 0.0)
	_check(game._hooks.size() == 1, "kein neuer Haken")
	_run(game, 1.5)
	var alongside := float(Rules.hull_gap(game._ships[0]["pos"], game._ships[0]["yaw"], game._ships[1]["pos"], game._ships[1]["yaw"])[0])
	_check(absf(alongside - Rules.HOOK_GAP) < 0.15, "verhakte Schiffe liegen nicht längsseits (Spalt %.2f)" % alongside)
	_run(game, Rules.HOOK_TIME)
	_check(game._hooks.is_empty(), "Haken lösen sich nicht")
	# Bots entern nicht selbst, springen aber zurück, wenn sie drüben stehen
	game._bot = true
	game._people[1]["deck"] = Vector2(3.0, 0)
	game._on_board(1, 1, -2.4, 0.0)
	NetworkManager._last_requests.clear()
	game._use_cooldown = 0.0
	game._bot_think = 0.0
	game._local_tick(0.016)
	_check(int(me["ship"]) == 0, "Bot springt nicht zurück")
	game.free()
	_done.append("entern")


## Sinken mit Enterern: Wer auf einem sinkenden Schiff steht, sinkt mit; wessen Schiff sinkt, ist raus,
## auch wenn er gerade drüben ist (und springt über Bord).
func _test_boarding_sinking() -> void:
	var game := _start(6, [[1, 2], [3, 4], [5, 6]])
	await _frames(1)
	game._islands = [game._islands[0]]
	_put(game, 0, Vector3(0, 0, 100), 0.0)
	_put(game, 1, Vector3(7.0, 0, 100), 0.0) # Steuerbord
	_put(game, 2, Vector3(-7.0, 0, 100), 0.0) # Backbord
	game._people[1]["deck"] = Vector2(3.0, 0)
	_check(game._server_board(1, 1), "Spieler 1 entert nicht")
	game._people[5]["deck"] = Vector2(3.0, 0)
	_check(game._server_board(5, 0), "Spieler 5 entert nicht")
	_check(_man(game, 5, Rules.cannons_on(-1)[0]), "Enterer nimmt keine fremde Kanone")
	game._ships[1]["hp"] = 1.0
	game._server_damage(1, Rules.BALL_DAMAGE, 0, 2, Vector3(7, 1, 100), 90)
	_check(not game._people[1]["alive"], "Enterer sinkt nicht mit dem fremden Schiff")
	_check(not game._people[3]["alive"] and not game._people[4]["alive"], "Mannschaft des versenkten Schiffs nicht raus")
	_check(game._people[2]["alive"] and game._people[5]["alive"], "Unbeteiligte raus")
	_check(game._state == Game.State.FIGHT, "Spiel endet, obwohl noch zwei Schiffe schwimmen")
	for i in 30:
		game._place_character(1, 1.0 / 60.0)
	_check((game._people[1]["character"] as Character).visible, "mitgesunkene Figur sofort weg")
	_check(game._spectate == 0, "nach dem Mitsinken nicht beim eigenen Schiff zugeschaut")
	# Das eigene Schiff von Spieler 5 sinkt, während er drüben an der Kanone steht: raus, springt über Bord
	game._ships[2]["hp"] = 1.0
	game._server_damage(2, Rules.BALL_DAMAGE, 0, 2, Vector3(-7, 1, 100), 91)
	var five: Dictionary = game._people[5]
	_check(not five["alive"] and int(five["station"]) == -1, "Enterer bleibt drin, obwohl sein Schiff gesunken ist")
	_check(game.occupant(0, Rules.cannons_on(-1)[0]) == -1, "fremde Kanone bleibt besetzt")
	game._place_character(5, 1.0 / 60.0)
	_check(not (five["character"] as Character).visible, "Schiffbrüchiger steht weiter auf dem fremden Deck")
	_check(game._people[2]["alive"], "Mannschaft des letzten Schiffs raus")
	_check(game._hooks.is_empty(), "Haken an versenkten Schiffen bleiben")
	_check(game._state == Game.State.END, "Spiel endet nicht beim letzten Schiff")
	game._timer = 0.0
	game._finish_game()
	_check(_ranking.size() == 3 and _ranking[0] == [1, 2], "Wertung nicht je Schiff: %s" % [_ranking])
	game.free()
	_done.append("entern_sinken")


func _test_bots() -> void:
	var game := _start(4, [[1, 2], [3, 4]])
	await _frames(1)
	game._bot = true
	# Steuermann: fährt auf den Gegner zu, dreht nah die Breitseite hin, meidet Inseln und Rand
	_put(game, 0, Vector3(0, 0, 100), 0.0)
	_put(game, 1, Vector3(100, 0, 100), 0.0)
	var steer: Vector2 = game._bot_helm()
	_check(steer.y > 0.5 and steer.x > 0.0, "Steuermann-Bot fährt nicht zum Gegner (rechts): %s" % steer)
	_put(game, 1, Vector3(0, 0, 60), 0.0)
	steer = game._bot_helm()
	_check(absf(steer.y) > 0.5, "Steuermann-Bot dreht nicht die Breitseite zum Gegner")
	_put(game, 0, Vector3(game._arena - 20.0, 0, 0), -PI / 2.0)
	_put(game, 1, Vector3(0, 0, 150), 0.0)
	steer = game._bot_helm()
	_check(absf(steer.y) > 0.5, "Steuermann-Bot fährt in die Felsen")
	var desired: float = game._bot_avoid(Vector2(0, 45), 0.0)
	_check(absf(desired) > 0.3, "Steuermann-Bot fährt in die Insel")
	# Stationen: der Erste steuert, der Zweite nimmt eine Kanone auf der Seite des Gegners
	_put(game, 0, Vector3(0, 0, 150), 0.0)
	_put(game, 1, Vector3(-60, 0, 150), 0.0)
	_check(game._bot_station(game._people[1]) == Rules.HELM, "erster Bot nicht am Steuer")
	game._ships[0]["crew"] = [2, 1]
	var want: int = game._bot_station(game._people[1])
	_check(Rules.station_kind(want) == Rules.Kind.CANNON and Rules.station_side(want) == 1, "Kanonier-Bot nicht an der Seite des Gegners: %d" % want)
	game._ships[0]["crew"] = [1, 2]
	# Kanonen-Lösung: Gegner vorn = kein Schuss, an der Seite = Lösung mit Vorhalt
	var port: int = Rules.cannons_on(1)[1]
	_put(game, 1, Vector3(0, 0, 80), 0.0)
	_check(game._bot_solution(port).is_empty(), "Bot schießt nach vorn")
	_put(game, 1, Vector3(-60, 0, 150), 0.0)
	var shot: Array = game._bot_solution(port)
	_check(not shot.is_empty() and Rules.side_of(shot[0]) == 1, "Bot findet keinen Schuss nach Backbord")
	game._ships[1]["speed"] = 8.0
	var lead: Array = game._bot_solution(port)
	_check(not lead.is_empty() and absf(wrapf(lead[0] - shot[0], -PI, PI)) > 0.05, "Bot hält nicht vor")
	game.free()
	_done.append("bots")


## Ein Bot allein an Bord spielt selbst: läuft zwischen Steuer und Kanone, schießt und trifft.
func _test_bot_battle() -> void:
	seed(2258)
	var game := _start(2)
	await _frames(1)
	game._bot = true
	game._ships[1]["max_hp"] = 1000.0
	game._ships[1]["hp"] = 1000.0
	var stations := {}
	for i in 1500:
		_put(game, 0, Vector3(0, 0, 150), 0.0)
		_put(game, 1, Vector3(-55, 0, 150), 0.0)
		await get_tree().physics_frame
		stations[int(game._people[1]["station"])] = true
		if game.event_counts["treffer"] >= 2 and stations.has(Rules.HELM):
			break
	_check(stations.has(Rules.HELM), "Allein-Bot geht nicht ans Steuer")
	_check(stations.keys().any(func(s: int) -> bool: return Rules.station_kind(s) == Rules.Kind.CANNON), "Allein-Bot geht nicht an eine Kanone")
	_check(game.event_counts["schuss"] >= 1, "Allein-Bot schießt nicht (%d)" % game.event_counts["schuss"])
	_check(game.event_counts["treffer"] >= 1, "Allein-Bot trifft nicht (%d Schüsse)" % game.event_counts["schuss"])
	game.free()
	_done.append("bot_battle")


func _test_twelve() -> void:
	for p_teams: Array in [[[1, 2, 3, 4, 5, 6], [7, 8, 9, 10, 11, 12]], [[1, 2, 3, 4], [5, 6, 7, 8], [9, 10, 11, 12]],
			[[1, 2, 3], [4, 5, 6], [7, 8, 9], [10, 11, 12]]]:
		var game := _start(PLAYERS, p_teams)
		await _frames(1)
		_check(game._ships.size() == p_teams.size(), "12 Spieler: Schiffe fehlen")
		var characters := game.find_children("*", "Character", true, false)
		_check(characters.size() == PLAYERS, "12 Spieler: %d Figuren" % characters.size())
		for i in characters.size():
			for j in i:
				var gap := (characters[i] as Node3D).global_position.distance_to((characters[j] as Node3D).global_position)
				_check(gap > 0.75, "12 Spieler: Figuren %d und %d stehen aufeinander" % [i, j])
		# Jeder findet eine eigene Station
		for id in range(1, PLAYERS + 1):
			var person: Dictionary = game._people[id]
			var free := -1
			for s in Rules.STATIONS.size():
				if game.occupant(person["ship"], s) < 0:
					free = s
					break
			_check(free >= 0 and _man(game, id, free), "12 Spieler: Spieler %d findet keine Station" % id)
		for i in game._ships.size():
			game._ships[i]["hp"] = float(game._ships[i]["max_hp"]) * (0.2 + 0.2 * i)
		game.force_finish()
		var all: Array = []
		for place: Array in _ranking:
			all.append_array(place)
		_check(all.size() == PLAYERS, "12 Spieler: nicht alle in der Rangliste")
		_check(_ranking[0] == p_teams[-1], "12 Spieler: heilstes Schiff nicht vorn")
		game.free()
	_done.append("zwoelf")
