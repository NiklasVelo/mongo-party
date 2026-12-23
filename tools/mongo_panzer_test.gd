extends Node
## Test des Minispiels „Mongo-Panzer“ ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/mongo_panzer_test.tscn
## Endet mit 0 (alles gut) oder 1. Der Weg über das echte Netz: tools/mongo_panzer_lauf.sh AUSGABEORDNER [PORT [BOTS [solo|team]]]
## Geprüft: Anmeldung, Karte (Größe, Startplätze, Wege, Symmetrie), Abprallen (genau zweimal, Ecken),
## Treffer = raus (auch der eigene Schuss, nie Teamkameraden), Minen (scharf, Auslösen, Kisten,
## Kettenreaktion, Selbstzündung, Höchstzahl), Schussgrenzen, Punkte, Verlassen, Bots, 12 Spieler.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ModeSettings := preload("res://core/mode_settings.gd")
const RemoteMotion := preload("res://core/remote_motion.gd")
const GameScene := preload("res://minigames/mongo_panzer/mongo_panzer.tscn")
const Panzer := preload("res://minigames/mongo_panzer/mongo_panzer.gd")
const Rules := preload("res://minigames/mongo_panzer/panzer_rules.gd")
const Look := preload("res://minigames/mongo_panzer/panzer_look.gd")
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
	_test_map()
	_test_trace()
	await _test_start()
	await _test_bounce_in_game()
	await _test_hit()
	await _test_own_shot()
	await _test_teams()
	await _test_clash()
	await _test_fire_limits()
	await _test_mines()
	await _test_mine_by_shot()
	await _test_rounds()
	await _test_leaving()
	await _test_bots()
	await _test_twelve()
	# Ein Skriptfehler bricht nur die eine Funktion ab, das darf nicht als bestanden gelten
	_check(_done.size() == 17, "nicht bis zum Ende gekommen: %s" % [_done])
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


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Neue Runde mit count Spielern (Spieler 1 = lokal), gleich im Kampf.
func _start(count: int, p_teams: Array = []) -> Panzer:
	_ranking = []
	var game: Panzer = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	game.teams = p_teams
	game.info = MinigameRegistry.get_info("mongo_panzer")
	NetworkManager._last_requests.clear() # Sperrzeiten gegen schnelle Wiederholung
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void: _ranking = ranking)
	game.setup(game.players, p_teams)
	game.start()
	game._begin_fight()
	return game


## Leere Arena 17×11 (nur Rand); crates: Zellen mit Kisten.
func _empty_map(game: Panzer, crates: Array = []) -> void:
	var rules := Rules.new()
	rules.width = 17
	rules.height = 11
	rules._fill_border()
	rules._place_spawns(4, 0.0)
	for c: Vector2i in crates:
		rules.cells[rules.index_of(c)] = Rules.Cell.CRATE
	for child in game._arena_root.get_children():
		child.free()
	game._rules = rules
	game._crates = Look.build_arena(game._arena_root, rules)


## Panzer an eine Stelle stellen (Server rechnet mit der zuletzt gemeldeten Position).
func _put(game: Panzer, id: int, pos: Vector3) -> void:
	pos.y = 0.05
	var avatar := game._avatars.get_avatar(id)
	avatar.global_position = pos
	avatar.velocity = Vector3.ZERO
	if not avatar.is_local:
		avatar.apply_remote(pos, 0.0, "sit")
		game._avatars._latest[id] = [pos, 0.0, "sit", 0.0]


## Alle weit weg in eine Ecke, nur die Genannten nicht.
func _park(game: Panzer, except: Array) -> void:
	var i := 0
	for id in game.players:
		if not except.has(id):
			_put(game, id, Vector3(-12.0 + (i % 4) * 1.3, 0, -6.4 + (i / 4) * 1.3))
			i += 1


## Zelle (x, z) der 17×11-Arena -> Mitte
func _at(game: Panzer, x: int, z: int) -> Vector3:
	return game._rules.cell_center(Vector2i(x, z))


func _bullet(game: Panzer, owner: int, pos: Vector3, dir: Vector3) -> int:
	var id: int = game._next_id
	game._next_id += 1
	pos.y = Rules.BULLET_Y
	game._on_shot(id, owner, 0, pos, dir)
	return id


func _test_info() -> void:
	var info := MinigameRegistry.get_info("mongo_panzer")
	_check(info != null and info.title == "Mongo-Panzer", "nicht angemeldet")
	_check(info.supports_solo and info.supports_teams, "solo und Team")
	_check(info.min_players == 2 and info.max_players == PLAYERS, "Spielerzahl")
	_check(not info.off_by_default and not (ModeSettings.defaults()["off"] as Array).has("mongo_panzer"),
			"Host-Schalter: soll anfangs an sein")
	_check(info.description.length() < 200, "Beschreibung zu lang")
	_check(MinigameRegistry.all_infos().any(func(i: MinigameInfo) -> bool: return i.id == "mongo_panzer"), "nicht in der Liste")
	_check(info.get_preview() != null, "kein Bild fürs Menü (assets/modi/mongo_panzer.webp)")
	_check(info.max_duration > Panzer.DURCHGAENGE * (Panzer.PREP_TIME + Panzer.ROUND_TIME + Panzer.END_TIME),
			"max_duration reicht nicht für alle Durchgänge")
	_check(RemoteMotion.DEFAULT_MODES.get("mongo_panzer") == RemoteMotion.Mode.EXTRAPOLATION
			and RemoteMotion.GAMES.has("mongo_panzer"), "Netz-Sync: Standard nicht Extrapolation")
	_check(Keybinds.fill(info.controls).find("{") < 0, "Platzhalter in der Steuerung unbekannt")
	var others: Array = []
	for i in MinigameRegistry.all_infos():
		if i.id != "mongo_panzer":
			others.append(i.id)
	_check(MinigameRegistry.any_playable(2, false, others) and not MinigameRegistry.any_playable(1, false, others),
			"ab zwei Spielern spielbar, allein nicht")
	_done.append("info")


func _test_map() -> void:
	var bad := 0
	for count in range(2, PLAYERS + 1):
		for seed_value in [1, 77, 4242, 99991]:
			var rules := Rules.generate(count, seed_value)
			var size := Rules.size_for(count)
			_check(rules.width == size.x and rules.height == size.y, "Kartengröße")
			_check(rules.spawns.size() == count, "%d Startplätze bei %d Spielern" % [rules.spawns.size(), count])
			var seen := {}
			for s in rules.spawns:
				if seen.has(s) or rules.is_solid(s):
					bad += 1
				seen[s] = true
				# 3×3 um den Startplatz frei
				for dz in range(-1, 2):
					for dx in range(-1, 2):
						if rules.is_solid(s + Vector2i(dx, dz)):
							bad += 1
				if rules.find_path(rules.spawns[0], s).is_empty() and s != rules.spawns[0]:
					bad += 1
			for a in rules.spawns.size():
				for b in range(a + 1, rules.spawns.size()):
					if rules.cell_center(rules.spawns[a]).distance_to(rules.cell_center(rules.spawns[b])) < 2.5 * Rules.CELL:
						bad += 1
			# Rand dicht, Mauern und Kisten gespiegelt, gleiche Saat = gleiche Karte
			var asym := 0
			var obstacles := 0
			for z in rules.height:
				for x in rules.width:
					var c := Vector2i(x, z)
					if (x == 0 or z == 0 or x == rules.width - 1 or z == rules.height - 1) and rules.get_cell(c) != Rules.Cell.WALL:
						bad += 1
					if rules.get_cell(c) != rules.get_cell(rules.mirror(c)):
						asym += 1
					if rules.get_cell(c) != Rules.Cell.FLOOR and x > 0 and z > 0 and x < rules.width - 1 and z < rules.height - 1:
						obstacles += 1
			if asym > 4:
				bad += 1
			_check(obstacles >= 6, "kaum Hindernisse (%d Spieler, Saat %d)" % [count, seed_value])
			_check(Rules.generate(count, seed_value).cells == rules.cells, "Karte nicht gleich bei gleicher Saat")
	_check(bad == 0, "%d Fehler in den Karten (Startplätze, Wege, Rand, Symmetrie)" % bad)
	_check(Rules.generate(4, 1).cells != Rules.generate(4, 2).cells, "andere Saat, gleiche Karte")
	_done.append("karte")


## Abprallen in der Regel-Rechnung: genau zwei Abpraller, der dritte Wandkontakt beendet.
func _test_trace() -> void:
	var rules := Rules.new()
	rules.width = 17
	rules.height = 11
	rules._fill_border()
	# Innen frei: Wände bei x = ±12,0 und z = ±7,2
	var start := Vector3(0, Rules.BULLET_Y, 0)
	var res := rules.trace(start, Vector3(1, 0, 0), 100.0, Rules.MAX_BOUNCES)
	var points: Array = res["points"]
	_check(res["dead"] and res["bounces"] == 2, "nicht genau zweimal abgeprallt: %s" % [res])
	_check(points.size() == 4, "Abprallpunkte: %s" % [points])
	if points.size() == 4:
		_check(is_equal_approx(points[1].x, 12.0) and is_equal_approx(points[2].x, -12.0)
				and is_equal_approx(points[3].x, 12.0), "Abprallstellen falsch: %s" % [points])
	# Kurze Strecke: kein Abprall, Richtung bleibt
	var short := rules.trace(start, Vector3(1, 0, 0), 5.0, 2)
	_check(not short["dead"] and short["bounces"] == 0 and (short["pos"] as Vector3).is_equal_approx(Vector3(5, Rules.BULLET_Y, 0)),
			"gerader Flug falsch")
	# Einfallswinkel = Ausfallswinkel: schräg an die Wand, z-Anteil bleibt
	var slant := rules.trace(Vector3(10, Rules.BULLET_Y, 0), Vector3(1, 0, -1), 4.0, 2)
	_check(slant["bounces"] == 1 and (slant["dir"] as Vector3).is_equal_approx(Vector3(-1, 0, -1).normalized()),
			"Spiegelung falsch: %s" % [slant["dir"]])
	# Genau in die Ecke: beide Richtungen kehren um, zählt als ein Abprall
	var corner_start := Vector3(12.0 - 3.0, Rules.BULLET_Y, 7.2 - 3.0)
	var corner := rules.trace(corner_start, Vector3(1, 0, 1), 3.0 * sqrt(2.0) + 1.0, 2)
	_check(corner["bounces"] == 1 and (corner["dir"] as Vector3).is_equal_approx(Vector3(-1, 0, -1).normalized()),
			"Ecke: %s" % [corner])
	# Mit 0 Abprallern endet es an der ersten Wand; Sichtlinie
	var none := rules.trace(start, Vector3(0, 0, 1), 100.0, 0)
	_check(none["dead"] and is_equal_approx((none["pos"] as Vector3).z, 7.2), "ohne Abprall nicht an der Wand zu Ende")
	_check(rules.line_of_sight(Vector3(-5, 0, 0), Vector3(5, 0, 0)), "freie Sicht verdeckt")
	rules.cells[rules.index_of(Vector2i(8, 5))] = Rules.Cell.CRATE
	_check(not rules.line_of_sight(Vector3(-5, 0, 0), Vector3(5, 0, 0)), "Sicht durch die Kiste")
	_check(rules.destroy_crate(Vector2i(8, 5)) and not rules.destroy_crate(Vector2i(8, 5))
			and not rules.destroy_crate(Vector2i(0, 0)), "Kiste sprengen")
	_done.append("abprall-regel")
	_test_preview(rules)


## Flugbahn-Vorschau: gleiche Bahn wie trace(), Abpraller, rot (hits_self) bei Eigentreffer
func _test_preview(rules: Rules) -> void:
	var y := Rules.BULLET_Y
	var start := Vector3(1.0, y, 0)
	var far := Vector3(0, 0, 5)
	var pre := rules.preview(start, Vector3(1, 0, 0), 100.0, far, 0.62, 2.0)
	var real := rules.trace(start, Vector3(1, 0, 0), 100.0, Rules.MAX_BOUNCES)
	_check(pre["points"] == real["points"], "Vorschau weicht vom echten Geschoss ab")
	_check((pre["points"] as Array).size() == 4, "Vorschau ohne beide Abpraller: %s" % [pre["points"]])
	_check(not pre["hits_self"], "Vorschau rot, obwohl der Schuss daneben geht")
	# Panzer auf der Bahn nach dem ersten Abprall (x = -6): trifft sich selbst
	var onpath := rules.preview(start, Vector3(1, 0, 0), 100.0, Vector3(-6, 0, 0), 0.62, 2.0)
	_check(onpath["hits_self"], "Eigentreffer nach Abprall nicht erkannt")
	# Aus dem Rohr heraus (Anfangsstrecke) zählt nicht; ohne diese Schonstrecke wäre es rot
	var slant := Vector3(1, 0, 0.3)
	var at_muzzle := Vector3(0.5, 0, 0)
	_check(rules.preview(start, slant, 100.0, at_muzzle, 0.62, 0.0)["hits_self"], "Eigentreffer am Rohr ohne Schonstrecke")
	_check(not rules.preview(start, slant, 100.0, at_muzzle, 0.62, 2.0)["hits_self"],
			"eigener Panzer am Rohr zählt fälschlich als Treffer")
	# Gerade Bahn ohne Abprall in die Wand: kein Eigentreffer
	var wall := rules.preview(start, Vector3(0, 0, 1), 100.0, Vector3(0, 0, 0), 0.62, 2.0)
	_check(not wall["hits_self"], "Vorschau rot ohne Treffer")
	_done.append("flugbahn-vorschau")


func _test_start() -> void:
	var game := _start(4)
	_check(game._avatars.avatars.size() == 4 and game._tanks.size() == 4, "nicht alle Panzer")
	_check(game._state == Panzer.State.FIGHT and game._alive.size() == 4, "Kampf läuft nicht")
	_check(game._rules.width == 17, "Karte für 4 Spieler")
	var spots := {}
	var spawn := game._choose_spawns(game.players)
	for id in game.players:
		var avatar := game._avatars.get_avatar(id)
		_check(avatar.forced_anim == "sit" and is_equal_approx(avatar.speed_factor, Panzer.TANK_SPEED), "Figur sitzt nicht im Panzer")
		_check((game._tanks[id]["root"] as Node3D).get_parent() == avatar, "Panzer hängt nicht an der Figur")
		spots[game._rules.cell_of(spawn[id][0])] = true
	_check(spots.size() == 4, "Startplätze doppelt")
	_check(game._avatars.local_avatar.controls_enabled, "eigener Panzer fährt nicht")
	game.free()
	_done.append("start")


## Im Spiel: Geschoss zwischen zwei Kisten prallt zweimal ab und ist dann weg.
func _test_bounce_in_game() -> void:
	var game := _start(4)
	_empty_map(game, [Vector2i(6, 5), Vector2i(10, 5)]) # Wände bei x = ±2,4
	_park(game, [])
	var id := _bullet(game, 2, _at(game, 8, 5), Vector3(1, 0, 0))
	var bounces := []
	var t := 0.0
	while game._bullets.has(id) and t < 3.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if game._bullets.has(id) and (bounces.is_empty() or bounces.back() != game._bullets[id]["bounces"]):
			bounces.append(game._bullets[id]["bounces"])
	_check(not game._bullets.has(id), "Geschoss fliegt ewig")
	_check(bounces == [0, 1, 2], "Abpraller im Spiel: %s" % [bounces])
	_check(t > 12.0 / Panzer.BULLET_SPEED - 0.1 and t < 12.0 / Panzer.BULLET_SPEED + 0.2, "nach %.2f s weg (soll 12 m)" % t)
	_check(game._alive.size() == 4, "jemand getroffen")
	game.free()
	_done.append("abprall-spiel")


func _test_hit() -> void:
	var game := _start(4)
	_empty_map(game)
	_park(game, [2, 3])
	_put(game, 3, _at(game, 4, 5))
	_put(game, 2, _at(game, 12, 5))
	_bullet(game, 3, _at(game, 5, 5), Vector3(1, 0, 0))
	await _wait(1.5)
	_check(not game._alive.has(2), "Treffer: Getroffener nicht raus")
	_check(game._alive.has(3), "Schütze raus")
	_check(game._bullets.is_empty(), "Geschoss fliegt nach dem Treffer weiter")
	_check(game._kills[3] == 1 and game._round_kills.get(3, 0) == 1, "Abschuss nicht gezählt")
	_check(game._avatars.get_avatar(2).hide_model and not game._avatars.get_avatar(2).controls_enabled, "Wrack noch steuerbar")
	# Ein Treffer reicht, ein zweites Geschoss durch das Wrack trifft niemanden mehr
	_bullet(game, 3, _at(game, 5, 5), Vector3(1, 0, 0))
	await _wait(1.5)
	_check(game._kills[3] == 1 and game._alive.size() == 3, "Wrack noch einmal getroffen")
	game.free()
	_done.append("treffer")


## Der eigene Schuss trifft nach dem Abprall auch den Schützen (ohne Abschuss-Punkt), aber nicht
## gleich beim Verlassen des Rohrs.
func _test_own_shot() -> void:
	var game := _start(4)
	_empty_map(game, [Vector2i(10, 5)])
	_park(game, [1])
	_put(game, 1, _at(game, 8, 5))
	await _physics(2)
	game._aim = -PI / 2.0 # nach +X
	_check(game._try_fire(), "Schuss geht nicht")
	_check(game._bullets.size() == 1, "kein Geschoss")
	await _physics(5)
	_check(game._alive.has(1), "trifft sich beim Abfeuern")
	await _wait(1.0)
	_check(not game._alive.has(1), "eigener Abpraller trifft nicht")
	_check(game._kills[1] == 0, "Selbsttreffer als Abschuss gezählt")
	game.free()
	_done.append("eigener-schuss")


func _test_teams() -> void:
	var game := _start(4, [[1, 2], [3, 4]])
	_empty_map(game)
	_park(game, [1, 2, 3])
	_put(game, 1, _at(game, 3, 5))
	_put(game, 2, _at(game, 7, 5))
	_put(game, 3, _at(game, 7, 2))
	_bullet(game, 1, _at(game, 4, 5), Vector3(1, 0, 0))
	await _wait(0.7)
	_check(game._alive.has(2), "Teamkamerad getroffen")
	_bullet(game, 3, _at(game, 7, 3), Vector3(0, 0, 1))
	await _wait(0.6)
	_check(not game._alive.has(2), "Gegner trifft nicht")
	_check(game._round_kills.get(1, 0) == 1, "Abschuss zählt nicht fürs Team")
	game.free()
	_done.append("teams")


func _test_clash() -> void:
	var game := _start(4)
	_empty_map(game)
	_park(game, [])
	_bullet(game, 2, _at(game, 4, 5), Vector3(1, 0, 0))
	_bullet(game, 3, _at(game, 12, 5), Vector3(-1, 0, 0))
	await _wait(1.0)
	_check(game._bullets.is_empty(), "Geschosse fliegen durcheinander durch")
	game.free()
	_done.append("zusammenstoss")


func _test_fire_limits() -> void:
	var game := _start(4)
	_empty_map(game)
	_park(game, [1])
	_put(game, 1, _at(game, 8, 5))
	await _physics(2)
	# Schräg nach vorn, damit kein Abpraller zum Schützen zurückkommt
	var pos: Vector3 = game._muzzle(0.3)
	game._rpc_fire(pos, 0.3, 1)
	game._rpc_fire(pos, 0.3, 2)
	_check(game._own_bullets(1) == 1, "Abklingzeit des Schusses fehlt")
	game._rpc_fire(Vector3(9, 0.7, 5), 0.0, 3)
	game._rpc_fire(Vector3(NAN, 0.7, 5), 0.0, 4)
	for i in 8:
		await _wait(Panzer.FIRE_COOLDOWN)
		game._rpc_fire(game._muzzle(0.35 + 0.05 * i), 0.35 + 0.05 * i, 10 + i)
	_check(game._own_bullets(1) == Panzer.MAX_BULLETS, "Höchstzahl Geschosse: %d" % game._own_bullets(1))
	# Rohr in der Mauer: kein Schuss
	game._clear_projectiles()
	_put(game, 1, _at(game, 1, 5))
	await _wait(Panzer.FIRE_COOLDOWN)
	game._rpc_fire(game._muzzle(PI / 2.0), PI / 2.0, 30) # nach -X in die Randmauer
	_check(game._own_bullets(1) == 0, "Schuss aus der Mauer heraus")
	game.free()
	_done.append("schussgrenzen")


func _test_mines() -> void:
	var game := _start(4)
	var crate := Vector2i(12, 5)
	_empty_map(game, [crate, Vector2i(14, 5)])
	_park(game, [1, 2])
	_put(game, 1, _at(game, 11, 5))
	await _physics(2)
	game._rpc_lay_mine(game._tank_pos(1))
	_check(game._mines.size() == 1, "keine Mine")
	var mine_pos: Vector3 = game._mines.values()[0]["pos"]
	# Eigene Mine löst der Leger nicht aus, ein Gegner erst, wenn sie scharf ist
	_put(game, 2, mine_pos + Vector3(0, 0, 0.8))
	await _wait(0.5)
	_check(game._mines.size() == 1 and game._alive.has(2), "Mine geht vor dem Scharfwerden hoch")
	_put(game, 2, _at(game, 8, 8))
	_put(game, 1, _at(game, 4, 2))
	await _wait(Panzer.MINE_ARM)
	_check(game._mines.size() == 1, "eigene/keine Nähe löst aus")
	_put(game, 2, mine_pos + Vector3(0, 0, 0.8))
	await _physics(3)
	_check(float(game._mines.values()[0]["trigger"]) >= 0.0, "Gegner löst nicht aus")
	await _wait(Panzer.MINE_DELAY + 0.2)
	_check(game._mines.is_empty(), "Mine geht nicht hoch")
	_check(not game._alive.has(2) and game._alive.has(1), "Explosion: falsche Opfer")
	_check(game._kills[1] == 1, "Minen-Abschuss nicht gezählt")
	_check(game._rules.get_cell(crate) == Rules.Cell.FLOOR and not game._crates.has(crate), "Kiste nicht gesprengt")
	_check(game._rules.get_cell(Vector2i(14, 5)) == Rules.Cell.CRATE, "Kiste zu weit weg gesprengt")
	# Höchstens zwei Minen; die dritte nicht
	NetworkManager._last_requests.clear()
	game._rpc_lay_mine(game._tank_pos(1))
	_put(game, 1, _at(game, 4, 3))
	NetworkManager._last_requests.clear()
	game._rpc_lay_mine(game._tank_pos(1))
	_put(game, 1, _at(game, 4, 4))
	NetworkManager._last_requests.clear()
	game._rpc_lay_mine(game._tank_pos(1))
	_check(game._mines.size() == Panzer.MAX_MINES, "Höchstzahl Minen: %d" % game._mines.size())
	# Selbstzündung nach MINE_FUSE, Kettenreaktion zur zweiten Mine, und der Leger steht daneben
	var first: Dictionary = game._mines.values()[0]
	first["age"] = Panzer.MINE_FUSE
	await _wait(Panzer.MINE_DELAY + Panzer.MINE_CHAIN_DELAY + 0.3)
	_check(game._mines.is_empty(), "Selbstzündung oder Kettenreaktion fehlt")
	_check(not game._alive.has(1) and game._kills[1] == 1, "eigene Mine verschont den Leger / zählt als Abschuss")
	game.free()
	_done.append("minen")


func _test_mine_by_shot() -> void:
	var game := _start(4)
	_empty_map(game)
	_park(game, [1, 3])
	_put(game, 1, _at(game, 12, 5))
	await _physics(2)
	game._rpc_lay_mine(game._tank_pos(1))
	_put(game, 1, _at(game, 12, 9))
	_put(game, 3, _at(game, 3, 5))
	_bullet(game, 3, _at(game, 4, 5), Vector3(1, 0, 0))
	await _wait(1.8)
	_check(game._mines.is_empty(), "Schuss zündet die Mine nicht")
	_check(game._bullets.is_empty(), "Geschoss fliegt durch die Mine")
	_check(game._alive.has(1) and game._alive.has(3), "Mine trifft zu weit")
	game.free()
	_done.append("mine-schuss")


func _test_rounds() -> void:
	var game := _start(4)
	_check(game._round == 1, "Durchgang")
	game._eliminate(2, 1, "")
	game._eliminate(3, 1, "")
	game._eliminate(4, 4, "")
	_check(game._out_order == [[2], [3], [4]], "Reihenfolge: %s" % [game._out_order])
	await _wait(0.1)
	_check(game._timer <= 1.5, "Durchgang endet nicht mit einem Überlebenden")
	game._end_round()
	# Platz: 1 -> 4, 4 -> 3, 3 -> 2, 2 -> 1; dazu 2 Abschüsse für Spieler 1
	_check(game._points == { 1: 6, 2: 1, 3: 2, 4: 3 }, "Punkte: %s" % [game._points])
	_check(game._state == Panzer.State.END, "kein Ergebnis des Durchgangs")
	game._start_round()
	_check(game._round == 2 and game._alive.size() == 4 and game._bullets.is_empty(), "nächster Durchgang")
	_check(game._rules.seed_value != game._start_seed(game.players), "neue Karte im zweiten Durchgang")
	game._finish_game()
	game.finish_now()
	_check(_ranking.size() >= 1 and _ranking[0] == [1], "Rangliste: %s" % [_ranking])
	var all := []
	for place: Array in _ranking:
		all.append_array(place)
	all.sort()
	_check(all == [1, 2, 3, 4], "nicht alle in der Rangliste")
	_check(game._record_entries.size() == 1 and game._record_entries[0]["value"] == 2.0, "Rekord fehlt: %s" % [game._record_entries])
	game.free()
	# Zeit um: alle Überlebenden teilen sich Platz 1
	game = _start(4)
	game._eliminate(4, 1, "")
	game._end_round()
	_check(game._points == { 1: 5, 2: 4, 3: 4, 4: 3 }, "Gleichstand: %s" % [game._points])
	game.free()
	_done.append("punkte")


func _test_leaving() -> void:
	var game := _start(4)
	game.on_player_left(3)
	_check(not game._alive.has(3) and not game._tanks.has(3) and game._avatars.get_avatar(3) == null, "Verlassen")
	game.on_player_left(2)
	await _wait(0.1)
	_check(game._timer > 5.0, "endet, obwohl noch zwei spielen")
	game.on_player_left(4)
	await _wait(0.1)
	_check(game._timer <= 1.5, "endet nicht, wenn nur noch einer übrig ist")
	game.free()
	_done.append("verlassen")


## Bot-Hirn: direkt, wenn frei; sonst über die Bande; nie auf sich selbst.
func _test_bots() -> void:
	var game := _start(2)
	_empty_map(game)
	_put(game, 1, _at(game, 4, 5))
	_put(game, 2, _at(game, 12, 5))
	await _physics(2)
	var yaw := game._bot_find_shot()
	_check(is_equal_approx(yaw, -PI / 2.0), "direkter Schuss falsch: %s" % yaw)
	_check(game._bot_path_hits(yaw) > 7.0, "direkter Schuss trifft nicht")
	_check(game._bot_path_hits(PI / 2.0) == 0.0, "Schuss nach hinten trifft angeblich")
	# Mauer dazwischen: Bandenschuss
	_empty_map(game, [Vector2i(8, 3), Vector2i(8, 4), Vector2i(8, 5), Vector2i(8, 6), Vector2i(8, 7)])
	yaw = game._bot_find_shot()
	_check(not is_nan(yaw) and game._bot_path_hits(yaw) > 0.0, "kein Bandenschuss gefunden")
	# Weg über das Raster und Ausweichen
	var dir: Vector2 = game._bot_brain(game._tank_pos(1))
	_check(dir.length() > 0.5, "Bot fährt nicht los")
	game._bullets.clear()
	_bullet(game, 2, _at(game, 4, 1), Vector3(0, 0, 1))
	dir = game._bot_brain(game._tank_pos(1))
	_check(absf(dir.x) > 0.7, "Bot weicht dem Geschoss nicht seitlich aus: %s" % dir)
	game.free()
	_done.append("bots")


func _test_twelve() -> void:
	for p_teams: Array in [[], [[1, 2, 3, 4, 5, 6], [7, 8, 9, 10, 11, 12]], [[1, 2, 3], [4, 5, 6], [7, 8, 9], [10, 11, 12]]]:
		var game := _start(PLAYERS, p_teams)
		_check(game._rules.width == 25 and game._tanks.size() == PLAYERS, "12 Spieler: Karte oder Panzer")
		var cells := {}
		var spawn := game._choose_spawns(game.players)
		for id in game.players:
			var pos: Vector3 = spawn[id][0]
			cells[game._rules.cell_of(pos)] = true
			_check(not game._rules.is_solid(game._rules.cell_of(pos)), "Start in der Mauer")
		_check(cells.size() == PLAYERS, "12 Spieler: Startplätze doppelt")
		if not p_teams.is_empty():
			# Teams stehen beieinander: unter den zwei nächsten Nachbarn ist immer ein Teamkamerad
			var same := 0
			for id in game.players:
				var others: Array = game.players.filter(func(o: int) -> bool: return o != id)
				others.sort_custom(func(a: int, b: int) -> bool:
					return (spawn[id][0] as Vector3).distance_to(spawn[a][0]) < (spawn[id][0] as Vector3).distance_to(spawn[b][0]))
				if game.get_team_of(others[0]) == game.get_team_of(id) or game.get_team_of(others[1]) == game.get_team_of(id):
					same += 1
			_check(same == PLAYERS, "Teams stehen verstreut (%d)" % same)
		game._eliminate(5, 1, "")
		game.force_finish()
		var all := []
		for place: Array in _ranking:
			all.append_array(place)
		_check(all.size() == PLAYERS, "12 Spieler: nicht alle in der Rangliste")
		game.free()
	_done.append("zwoelf")
