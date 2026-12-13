extends Node
## Test des Minispiels „Piratenschiffe“ ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/piratenschiffe_test.tscn
## Endet mit 0 (alles gut) oder 1. Der Weg über das echte Netz: tools/piratenschiffe_lauf.sh AUSGABEORDNER [PORT [BOTS]]
## Geprüft: Anmeldung und Netz-Sync, Mannschaften für 2 bis 12 Spieler (auch selbst eingeteilt),
## Fahrphysik und Kollisionen, Flugbahn und Zielhilfe, Laden und Feuern (nur Kanoniere, nur geladen),
## Treffer, Versenken mit Beute und Neustart, Schatzbucht (allein, umkämpft, Goldrausch), Entern
## (Reichweite, Plündern, Abwehren, über Bord, zurück), treibende Truhen, Verlassen, Bots, Endstand.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const RemoteMotion := preload("res://core/remote_motion.gd")
const GameScene := preload("res://minigames/piratenschiffe/piratenschiffe.tscn")
const Game := preload("res://minigames/piratenschiffe/piratenschiffe.gd")
const Rules := preload("res://minigames/piratenschiffe/schiff_rules.gd")
const PLAYERS := 12

var _failed := 0
var _checks := 0
var _done: Array[String] = []
var _ranking: Array = []


func _ready() -> void:
	# Host ohne Netzwerk: Meldungen landen direkt beim „Server“. Spieler 1 ist man selbst.
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in range(1, PLAYERS + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 10000.0
	await _frames(2)
	_test_info()
	_test_crews()
	_test_physics()
	_test_ballistics()
	await _test_start()
	await _test_loading()
	await _test_hit_and_sink()
	await _test_zone()
	await _test_boarding()
	await _test_chests()
	await _test_leaving()
	await _test_small()
	await _test_bots()
	await _test_bot_battle()
	await _test_twelve()
	# Ein Skriptfehler bricht nur die eine Funktion ab, das darf nicht als bestanden gelten
	_check(_done.size() == 15, "nicht bis zum Ende gekommen: %s" % [_done])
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


func _physics(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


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
	ship["shield"] = 0.0


## Server einige Zeit rechnen lassen (Kugeln und Schiffe), ohne auf Bilder zu warten.
func _run(game: Game, seconds: float, step := 1.0 / 60.0) -> void:
	var t := 0.0
	while t < seconds:
		game._advance_balls(step)
		game._server_tick(step)
		t += step


func _load_full(game: Game, id: int) -> void:
	for i in Game.LOAD_STEPS:
		game._last_load.erase(id)
		game._last_fire.erase(id)
		game._server_load(id)


func _test_info() -> void:
	var info := MinigameRegistry.get_info("piratenschiffe")
	_check(info != null and info.supports_teams and not info.supports_solo, "info.tres fehlt oder Modus falsch")
	_check(info.min_players == 2 and info.max_players == 12 and info.max_teams == 4, "Spielerzahl falsch")
	_check(info.team_names.size() == 4 and info.team_colors.size() == 4, "Mannschaftsnamen fehlen")
	_check(info.uneven_teams, "ungleiche Teams nicht erlaubt (das Spiel gleicht selbst aus)")
	_check(info.description.length() < 200, "Beschreibung zu lang")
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
		if count <= 3:
			_check(crews.size() == count, "%d Spieler: nicht jeder allein" % count)
		else:
			_check(sizes.min() >= 2, "%d Spieler: Mannschaft zu klein %s" % [count, sizes])
	_check(Rules.make_crews([1, 2, 3, 4], [[4, 1], [2, 3]]) == [[4, 1], [2, 3]], "Teams nicht übernommen")
	_check(Rules.max_hp(2, 3) > Rules.max_hp(3, 3), "kleinere Mannschaft ohne Ausgleich")
	# Startplätze: im Wasser, weit auseinander, außerhalb der Bucht
	for ships in range(2, 5):
		for i in ships:
			var a: Vector3 = Rules.spawn(i, ships)[0]
			_check(Vector2(a.x, a.z).length() > Rules.ZONE_RADIUS + 5.0, "Startplatz in der Bucht")
			_check(Vector2(a.x, a.z).length() < Rules.arena_radius(ships) - 6.0, "Startplatz am Rand")
			for j in i:
				_check(a.distance_to(Rules.spawn(j, ships)[0]) > 30.0, "Startplätze zu nah")
	_done.append("crews")


func _test_physics() -> void:
	var ship := { "pos": Vector3.ZERO + Vector3(0, 0, 40), "yaw": 0.0, "speed": 0.0, "sail": 0.0 }
	for i in 300:
		Rules.step(ship, 1.0, 0.0, 1.0 / 60.0)
	_check(float(ship["sail"]) > 0.99 and float(ship["speed"]) > 4.0, "Schiff nimmt keine Fahrt auf: %s" % ship["speed"])
	_check((ship["pos"] as Vector3).z < 30.0 and absf((ship["pos"] as Vector3).x) < 0.01, "Schiff fährt nicht nach vorn (-Z)")
	var yaw: float = ship["yaw"]
	for i in 60:
		Rules.step(ship, 0.0, -1.0, 1.0 / 60.0)
	_check(float(ship["yaw"]) > yaw + 0.3, "Ruder links dreht nicht nach links")
	# Insel und Rand schieben hinaus
	var a := { "pos": Vector3(0, 0, 3), "yaw": 0.0, "speed": 5.0, "sail": 1.0 }
	Rules.resolve([a], 70.0)
	for c in Rules.circles(a["pos"], a["yaw"]):
		_check(Vector2(c.x, c.z).length() >= Rules.ISLAND_RADIUS + Rules.CIRCLE_RADIUS - 0.01, "Schiff steckt in der Insel")
	var b := { "pos": Vector3(80, 0, 0), "yaw": 0.0, "speed": 5.0, "sail": 1.0 }
	Rules.resolve([b], 70.0)
	_check((b["pos"] as Vector3).x < 70.0 - Rules.CIRCLE_RADIUS + 0.01, "Schiff fährt aus dem Seegebiet")
	# Zwei Schiffe übereinander werden getrennt
	var c := { "pos": Vector3(30, 0, 0), "yaw": 0.0, "speed": 3.0, "sail": 1.0 }
	var d := { "pos": Vector3(31, 0, 0), "yaw": 0.0, "speed": 3.0, "sail": 1.0 }
	for i in 20:
		Rules.resolve([c, d], 70.0)
	_check(Rules.ship_gap(c["pos"], c["yaw"], d["pos"], d["yaw"]) > -0.05, "Schiffe stecken ineinander")
	_check(Rules.ship_gap(c["pos"], c["yaw"], d["pos"], d["yaw"]) < 1.0, "Schiffe zu weit weggeschoben")
	# Rumpf
	_check(Rules.hits_hull(Vector3.ZERO, 0.0, Vector3(1.5, 1.0, 2.0)), "Bordwand nicht getroffen")
	_check(not Rules.hits_hull(Vector3.ZERO, 0.0, Vector3(3.0, 1.0, 0.0)), "Treffer neben dem Rumpf")
	_check(not Rules.hits_hull(Vector3.ZERO, 0.0, Vector3(0.0, 5.0, 0.0)), "Treffer über dem Rumpf")
	_check(Rules.hits_hull(Vector3.ZERO, PI / 2.0, Vector3(4.0, 1.0, 0.0)), "gedrehter Rumpf falsch")
	_done.append("physics")


func _test_ballistics() -> void:
	_check(Rules.max_range() > 60.0, "Kanonen reichen nicht weit genug: %.1f" % Rules.max_range())
	for distance: float in [12.0, 25.0, 45.0, 60.0]:
		var pitch := Rules.pitch_for(distance)
		_check(not is_nan(pitch), "kein Winkel für %d m" % distance)
		if is_nan(pitch):
			continue
		var start := Vector3(0, Rules.MUZZLE_Y, 0)
		var vel := Rules.ball_velocity(0.0, 0.0, pitch)
		# So fliegt sie wirklich (Schritte wie im Spiel)
		var ball := { "pos": start, "vel": vel }
		while (ball["pos"] as Vector3).y > 1.0 or (ball["vel"] as Vector3).y > 0.0:
			Rules.ball_step(ball, 1.0 / 60.0)
		_check(absf(-(ball["pos"] as Vector3).z - distance) < 1.5, "Winkel für %d m landet bei %.1f m" % [distance, -(ball["pos"] as Vector3).z])
	_check(is_nan(Rules.pitch_for(200.0)), "200 m sollte zu weit sein")
	_check(is_equal_approx(Rules.clamp_aim(0.1), PI / 2.0 - Rules.ARC), "Bug ist kein Ziel")
	_check(is_equal_approx(Rules.clamp_aim(-PI / 2.0), -PI / 2.0), "Breitseite verschoben")
	_check(Rules.aim_allowed(-PI / 2.0, 0.2) and not Rules.aim_allowed(0.0, 0.2), "Schwenkbereich falsch")
	_check(not Rules.aim_allowed(PI / 2.0, 1.2) and not Rules.aim_allowed(NAN, 0.2), "unmögliches Ziel erlaubt")
	var right := Rules.muzzle(Vector3.ZERO, 0.0, -PI / 2.0, 0.0)
	_check(right.x > 1.5 and Rules.ball_velocity(0.0, -PI / 2.0, 0.1).x > 20.0, "Steuerbord ist nicht rechts")
	_done.append("ballistics")


func _test_start() -> void:
	var game := _start(4, [[2, 1], [3, 4]])
	await _frames(2)
	_check(game._ships.size() == 2, "2 Teams, aber %d Schiffe" % game._ships.size())
	_check(game._people[2]["role"] == "helm" and game._people[1]["role"] == "gunner", "Rollen falsch")
	_check(game._ships[0]["name"] == "Die Rotbärte", "Teamname fehlt: %s" % game._ships[0]["name"])
	var characters := game.find_children("*", "Character", true, false)
	_check(characters.size() == 4, "%d Figuren" % characters.size())
	_check(game._camera != null and game._camera.current, "keine Kamera")
	_check(game._state == Game.State.FIGHT, "Spiel läuft nicht")
	# Steuern: der Steuermann setzt Segel, der Kanonier nicht
	game._server_helm(1, 1.0, 0.0)
	_check(float(game._ships[0]["throttle"]) == 0.0, "Kanonier steuert")
	game._server_helm(2, 1.0, 0.5)
	var start: Vector3 = game._ships[0]["pos"]
	_run(game, 3.0)
	_check((game._ships[0]["pos"] as Vector3).distance_to(start) > 4.0, "Schiff fährt nicht")
	game.free()
	_done.append("start")


func _test_loading() -> void:
	var game := _start(4, [[2, 1], [3, 4]])
	_put(game, 0, Vector3(0, 0, 40), PI / 2.0)
	_put(game, 1, Vector3(0, 0, -40), 0.0)
	# Ungeladen geht kein Schuss
	game._server_fire(1, -PI / 2.0, 0.2)
	_check(game.event_counts["schuss"] == 0, "Schuss ohne Laden")
	# Steuermann kann nicht laden
	_load_full(game, 2)
	_check(int(game._people[2]["load"]) == 0, "Steuermann lädt")
	# Zu schnell laden zählt nicht
	game._server_load(1)
	game._server_load(1)
	_check(int(game._people[1]["load"]) == 1, "Laden ohne Pause: %d" % game._people[1]["load"])
	_load_full(game, 1)
	_check(int(game._people[1]["load"]) == Game.LOAD_STEPS, "nicht geladen")
	game._server_fire(1, 0.0, 0.2)
	_check(game.event_counts["schuss"] == 0, "Schuss nach vorn erlaubt")
	game._server_fire(1, -PI / 2.0, 0.2)
	_check(game.event_counts["schuss"] == 1 and int(game._people[1]["load"]) == 0, "Schuss nicht abgegeben")
	# Lokal über die Eingabe: dreimal laden, dann feuern
	for i in Game.LOAD_STEPS:
		game._load_cooldown = 0.0
		game._fire_cooldown = 0.0
		game._last_load.erase(1)
		game._last_fire.erase(1)
		_check(game._try_primary(), "Ladeschritt %d geht nicht" % (i + 1))
	game._load_cooldown = 0.0
	game._rel = -PI / 2.0
	_check(game._try_primary() and game.event_counts["schuss"] == 2, "Feuern über die Eingabe geht nicht")
	await _physics(3)
	_check(game._marker["root"].visible, "Zielanzeige fehlt")
	game.free()
	_done.append("loading")


func _test_hit_and_sink() -> void:
	var game := _start(4, [[2, 1], [3, 4]])
	# Schiff 0 liegt quer, Schiff 1 steuerbord in 25 m Entfernung
	_put(game, 0, Vector3(0, 0, 40), 0.0)
	_put(game, 1, Vector3(25, 0, 40), 0.0)
	var person: Dictionary = game._people[1]
	var shot: Array = game._bot_solution(person)
	_check(not shot.is_empty(), "keine Schusslösung auf ein Schiff an der Breitseite")
	if shot.is_empty():
		game.free()
		_done.append("hit")
		return
	_load_full(game, 1)
	game._server_fire(1, shot[0], shot[1])
	_run(game, 2.5)
	_check(game.event_counts["treffer"] == 1, "kein Treffer (%d)" % game.event_counts["treffer"])
	_check(is_equal_approx(float(game._ships[1]["hp"]), float(game._ships[1]["max_hp"]) - Rules.BALL_DAMAGE), "Schaden falsch")
	_check(int(game._ships[0]["gold"]) == int(Game.HIT_GOLD), "Treffer bringt kein Gold")
	_check(game._balls.is_empty(), "Kugel fliegt nach dem Treffer weiter")
	# Versenken: Beute und Bonus
	game._ships[1]["hp"] = Rules.BALL_DAMAGE
	game._ships[1]["gold"] = 20.0
	var before := float(game._ships[0]["gold"])
	_load_full(game, 1)
	game._server_fire(1, shot[0], shot[1])
	_run(game, 2.5)
	_check(game.event_counts["versenkt"] == 1 and float(game._ships[1]["sinking"]) >= 0.0, "Schiff sinkt nicht")
	_check(is_equal_approx(float(game._ships[1]["gold"]), 15.0), "Beute nicht abgezogen: %s" % game._ships[1]["gold"])
	_check(is_equal_approx(float(game._ships[0]["gold"]) - before, Game.HIT_GOLD + 5.0 + Game.SINK_GOLD), "Beute nicht gutgeschrieben")
	# Ein sinkendes Schiff schießt nicht und wird nicht getroffen
	_load_full(game, 4)
	_check(int(game._people[4]["load"]) == 0, "Mannschaft eines sinkenden Schiffs lädt")
	_run(game, Game.SINK_TIME + 0.2)
	_check(float(game._ships[1]["sinking"]) < 0.0 and is_equal_approx(float(game._ships[1]["hp"]), float(game._ships[1]["max_hp"])),
			"Schiff kommt nicht wieder")
	_check((game._ships[1]["pos"] as Vector3).distance_to(game._ships[1]["spawn"][0]) < 1.0, "Neustart nicht am Startplatz")
	# Schutz nach dem Neustart
	_put(game, 1, Vector3(25, 0, 40), 0.0)
	game._ships[1]["shield"] = 2.0
	var hp := float(game._ships[1]["hp"])
	_load_full(game, 1)
	game._server_fire(1, shot[0], shot[1])
	_run(game, 2.5)
	_check(is_equal_approx(float(game._ships[1]["hp"]), hp), "Treffer trotz Schutz")
	# Kanonier trifft nie das eigene Schiff
	_put(game, 1, Vector3(-60, 0, -10), 0.0)
	_load_full(game, 4)
	game._server_fire(4, -PI / 2.0, Rules.MIN_PITCH)
	_run(game, 2.0)
	_check(is_equal_approx(float(game._ships[1]["hp"]), float(game._ships[1]["max_hp"])), "eigenes Schiff getroffen")
	game.free()
	_done.append("hit")


func _test_zone() -> void:
	var game := _start(4, [[2, 1], [3, 4]])
	_put(game, 0, Vector3(0, 0, 15), PI / 2.0)
	_put(game, 1, Vector3(0, 0, -50), 0.0)
	_run(game, 2.0)
	_check(game._zone_owner == 0 and absf(float(game._ships[0]["gold"]) - 2.0 * Game.ZONE_GOLD) < 0.1,
			"Bucht bringt kein Gold: %s" % game._ships[0]["gold"])
	_put(game, 1, Vector3(0, 0, -15), PI / 2.0)
	var gold := float(game._ships[0]["gold"])
	_run(game, 2.0)
	_check(game._zone_owner == -2 and is_equal_approx(float(game._ships[0]["gold"]), gold), "umkämpfte Bucht bringt Gold")
	_put(game, 1, Vector3(0, 0, -50), 0.0)
	game._timer = Game.RUSH_TIME - 1.0
	await _frames(2)
	_check(game._rush, "kein Goldrausch")
	gold = float(game._ships[0]["gold"])
	_run(game, 1.0)
	_check(absf(float(game._ships[0]["gold"]) - gold - 2.0 * Game.ZONE_GOLD) < 0.1, "Goldrausch zählt nicht doppelt")
	game.free()
	_done.append("zone")


func _test_boarding() -> void:
	var game := _start(6, [[2, 1, 5], [3, 4, 6]])
	_put(game, 0, Vector3(0, 0, 40), 0.0)
	_put(game, 1, Vector3(30, 0, 40), 0.0)
	game._server_board(1)
	_check(game._people[1]["mode"] == Game.Mode.DECK, "Entern über 30 m")
	_put(game, 1, Vector3(4.4, 0, 40), 0.0)
	_check(game._board_target(0) == 1, "Gegner längsseits nicht in Reichweite")
	game._server_board(2)
	_check(game._people[2]["mode"] == Game.Mode.DECK, "Steuermann entert")
	_check(game._try_interact(), "Entern über die Eingabe geht nicht")
	_check(game._people[1]["mode"] == Game.Mode.SWING, "schwingt nicht hinüber")
	_run(game, Game.SWING_TIME + 0.1)
	_check(game._people[1]["mode"] == Game.Mode.ABOARD and game._people[1]["target"] == 1, "nicht an Bord")
	_check(game.event_counts["entern"] == 1, "Entern nicht gezählt")
	await _frames(2)
	var character: Character = game._people[1]["character"]
	_check(character.get_parent() == game._ships[1]["look"]["body"], "Figur steht nicht auf dem Gegner")
	# Plündern
	game._ships[1]["gold"] = 5.0
	game._server_strike(1)
	_check(is_equal_approx(float(game._ships[1]["gold"]), 4.0) and is_equal_approx(float(game._ships[0]["gold"]), 1.0), "Plündern geht nicht")
	game._server_strike(1)
	_check(is_equal_approx(float(game._ships[1]["gold"]), 4.0), "Plündern ohne Pause")
	# Abwehren: drei Hiebe, dann über Bord
	for i in Game.BOARDER_HP:
		game._last_strike.clear()
		game._server_strike(3 + (i % 2))
	_check(game._people[1]["mode"] == Game.Mode.SWIM, "Enterer bleibt nach %d Hieben an Bord" % Game.BOARDER_HP)
	game._last_strike.clear()
	game._server_strike(3)
	_run(game, Game.SWIM_TIME + 0.1)
	_check(game._people[1]["mode"] == Game.Mode.DECK, "schwimmt nicht zurück aufs Schiff")
	# Zurückschwingen und Zeitlimit
	game._server_board(5)
	_run(game, Game.SWING_TIME + 0.1)
	game._server_board(5)
	_run(game, Game.SWING_TIME + 0.1)
	_check(game._people[5]["mode"] == Game.Mode.DECK, "Rückweg aufs eigene Schiff geht nicht")
	game._server_board(5)
	_run(game, Game.SWING_TIME + Game.ABOARD_MAX + 0.2)
	_check(game._people[5]["mode"] == Game.Mode.SWIM, "Enterer bleibt ewig an Bord")
	# Sinkt das geenterte Schiff, müssen die Enterer schwimmen
	_run(game, Game.SWIM_TIME + 0.2)
	game._server_board(5)
	_run(game, Game.SWING_TIME + 0.1)
	game._ships[1]["hp"] = 1.0
	game._ships[1]["shield"] = 0.0
	var ball_id: int = game._next_id
	game._next_id += 1
	game._balls[ball_id] = { "owner": 1, "ship": 0, "pos": Vector3.ZERO, "last": Vector3.ZERO, "vel": Vector3.ZERO, "age": 0.0, "node": null }
	game._server_hit(ball_id, 1, Vector3(4.4, 1, 40))
	_check(game._people[5]["mode"] == Game.Mode.SWIM, "Enterer bleibt auf dem sinkenden Schiff")
	game.free()
	_done.append("boarding")


func _test_chests() -> void:
	var game := _start(4, [[2, 1], [3, 4]])
	_put(game, 0, Vector3(0, 0, 40), 0.0)
	_put(game, 1, Vector3(0, 0, -50), 0.0)
	game._on_chest(900, Vector3(0, 0, 37))
	game._on_chest(901, Vector3(40, 0, 0))
	_run(game, 0.1)
	_check(game.event_counts["kiste"] == 1 and is_equal_approx(float(game._ships[0]["gold"]), Game.CHEST_GOLD), "Truhe nicht aufgefischt")
	_check(game._chests.has(901) and not game._chests.has(900), "falsche Truhe weg")
	# Der Server lässt von selbst welche treiben, höchstens zwei
	game._chest_timer = 0.0
	_run(game, Game.CHEST_INTERVAL * 3.0, 0.25)
	_check(game._chests.size() == Game.MAX_CHESTS, "%d Truhen treiben" % game._chests.size())
	for chest: Dictionary in game._chests.values():
		var r := Vector2((chest["pos"] as Vector3).x, (chest["pos"] as Vector3).z).length()
		_check(r > Rules.ZONE_RADIUS and r < game._arena - 5.0, "Truhe außerhalb des Meeres: %.1f" % r)
	game.free()
	_done.append("chests")


func _test_leaving() -> void:
	var game := _start(4, [[2, 1], [3, 4]])
	game.on_player_left(2)
	await _frames(1)
	_check(game._people[1]["role"] == "solo" and game._ships[0]["crew"] == [1], "Kanonier übernimmt das Ruder nicht")
	_check(game.find_children("*", "Character", true, false).size() == 3, "Figur bleibt")
	game._server_helm(1, 1.0, 0.0)
	_check(float(game._ships[0]["throttle"]) == 1.0, "Alleinsegler kann nicht steuern")
	game.on_player_left(1)
	_run(game, 1.0)
	game.force_finish()
	var all: Array = []
	for place: Array in _ranking:
		all.append_array(place)
	_check(all.size() == 4, "Rangliste unvollständig")
	game.free()
	_done.append("leaving")


## 2, 3, 5, 7 und 11 Spieler: Das Spiel teilt selbst ein, kleine Runden segeln allein.
func _test_small() -> void:
	for count: int in [2, 3, 5, 7, 11]:
		var game := _start(count)
		await _frames(1)
		var crews: Array = game._ships.map(func(s: Dictionary) -> int: return (s["crew"] as Array).size())
		_check(game.find_children("*", "Character", true, false).size() == count, "%d Spieler: Figuren fehlen" % count)
		if count <= 3:
			_check(game._people[1]["role"] == "solo", "%d Spieler: nicht allein an Bord" % count)
			_check(game._ships[0]["name"] == "Spieler 1", "%d Spieler: Schiff heißt nicht nach dem Spieler" % count)
			# Allein: steuern und schießen
			game._server_helm(1, 1.0, 0.0)
			_load_full(game, 1)
			game._server_fire(1, -PI / 2.0, 0.2)
			_check(float(game._ships[0]["throttle"]) == 1.0 and game.event_counts["schuss"] == 1, "%d Spieler: Alleinsegler kann nicht alles" % count)
		else:
			_check(crews.max() - crews.min() == 1, "%d Spieler: Mannschaften %s" % [count, crews])
			_check(game._ships[0]["name"] == Game.SHIP_NAMES[0], "Schiffsname fehlt")
			var small := crews.find(crews.min())
			_check(float(game._ships[small]["max_hp"]) > Rules.MAX_HP, "kleine Mannschaft ohne Ausgleich")
		game._ships[0]["gold"] = 30.0
		game.force_finish()
		await _frames(1)
		_check(not _ranking.is_empty() and (_ranking[0] as Array).has(1), "%d Spieler: Sieger falsch %s" % [count, _ranking])
		_check((_ranking[0] as Array).size() == crews[0], "%d Spieler: Mannschaft nicht gemeinsam vorn" % count)
		game.free()
	# Ungleiche Teams vom Framework (5 Spieler: 3 gegen 2): die kleinere Mannschaft hält mehr aus
	var uneven := _start(5, [[1, 3, 5], [2, 4]])
	_check(uneven._ships.size() == 2 and float(uneven._ships[1]["max_hp"]) > float(uneven._ships[0]["max_hp"]),
			"ungleiche Teams ohne Ausgleich")
	uneven._ships[1]["gold"] = 5.0
	uneven.force_finish()
	_check(not _ranking.is_empty() and _ranking[0] == [2, 4], "ungleiche Teams: Rangliste falsch %s" % [_ranking])
	uneven.free()
	_done.append("small")


func _test_bots() -> void:
	var game := _start(4, [[2, 1], [3, 4]])
	# Steuermann-Bot: fährt in Richtung Bucht
	_put(game, 0, Vector3(0, 0, 50), PI) # Heck zur Insel
	game._people.erase(2) # Spieler 1 übernimmt das Ruder für den Test
	game._ships[0]["crew"] = [1]
	game._assign_roles(0)
	var steer: Vector2 = game._bot_helm()
	_check(absf(steer.y) > 0.5, "Steuermann-Bot dreht nicht zur Insel um")
	_put(game, 0, Vector3(0, 0, 50), 0.0) # Bug zur Insel
	_put(game, 1, Vector3(0, 0, -60), 0.0)
	steer = game._bot_helm()
	_check(absf(steer.y) < 0.8 and steer.x > 0.0, "Steuermann-Bot fährt nicht los: %s" % steer)
	# Gegner nah: Breitseite zeigen
	_put(game, 1, Vector3(0, 0, 25), 0.0)
	steer = game._bot_helm()
	_check(absf(steer.y) > 0.5, "Steuermann-Bot dreht nicht die Breitseite zum Gegner")
	# Am Rand: zurück
	_put(game, 0, Vector3(game._arena - 8.0, 0, 0), -PI / 2.0)
	_put(game, 1, Vector3(0, 0, -60), 0.0)
	steer = game._bot_helm()
	_check(absf(steer.y) > 0.5, "Steuermann-Bot fährt in die Felsen")
	# Kanonier-Bot: Gegner vorn = kein Schuss, an der Seite = Lösung
	_put(game, 0, Vector3(0, 0, 40), 0.0)
	_put(game, 1, Vector3(0, 0, 10), 0.0)
	_check(game._bot_solution(game._people[1]).is_empty(), "Bot schießt nach vorn")
	_put(game, 1, Vector3(-40, 0, 40), 0.0)
	var shot: Array = game._bot_solution(game._people[1])
	_check(not shot.is_empty() and Rules.side_of(shot[0]) == 1, "Bot findet keinen Schuss nach Backbord")
	# Ziel fährt: Vorhalt
	_put(game, 1, Vector3(-40, 0, 40), 0.0)
	game._ships[1]["speed"] = 6.0
	var lead: Array = game._bot_solution(game._people[1])
	_check(not lead.is_empty() and absf(wrapf(lead[0] - shot[0], -PI, PI)) > 0.05, "Bot hält nicht vor")
	game.free()
	_done.append("bots")


## Ein Bot-Kanonier gegen ein stillstehendes Schiff: lädt, zielt und trifft von selbst.
func _test_bot_battle() -> void:
	seed(2124)
	var game := _start(4, [[2, 1], [3, 4]])
	game._bot = true
	_put(game, 0, Vector3(0, 0, 45), 0.0)
	_put(game, 1, Vector3(-30, 0, 45), 0.0)
	game._ships[1]["max_hp"] = 1000.0
	game._ships[1]["hp"] = 1000.0
	for i in 600:
		_put(game, 0, Vector3(0, 0, 45), 0.0)
		_put(game, 1, Vector3(-30, 0, 45), 0.0)
		await get_tree().physics_frame
		if game.event_counts["treffer"] >= 2:
			break
	_check(game.event_counts["schuss"] >= 2, "Bot schießt nicht (%d)" % game.event_counts["schuss"])
	_check(game.event_counts["treffer"] >= 1, "Bot trifft nicht (%d Schüsse)" % game.event_counts["schuss"])
	# Liegt der Gegner längsseits, entert der Bot irgendwann
	_put(game, 1, Vector3(-4.4, 0, 45), 0.0)
	for i in 900:
		_put(game, 0, Vector3(0, 0, 45), 0.0)
		_put(game, 1, Vector3(-4.4, 0, 45), 0.0)
		await get_tree().physics_frame
		if game._people[1]["mode"] != Game.Mode.DECK:
			break
	_check(game._people[1]["mode"] != Game.Mode.DECK, "Bot entert nicht")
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
		for i in game._ships.size():
			game._ships[i]["gold"] = float(10 * i)
		game.force_finish()
		var all: Array = []
		for place: Array in _ranking:
			all.append_array(place)
		_check(all.size() == PLAYERS, "12 Spieler: nicht alle in der Rangliste")
		_check(_ranking[0] == p_teams[-1], "12 Spieler: reichstes Team nicht vorn")
		game.free()
	_done.append("zwoelf")
