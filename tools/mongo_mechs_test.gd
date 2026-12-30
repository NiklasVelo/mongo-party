extends Node
## Test von Mongo-Mechs ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/mongo_mechs_test.tscn
## Endet mit 0 (alles gut) oder 1. Der Weg über das echte Netz: tools/mongo_mechs_lauf.sh

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const RemoteMotion := preload("res://core/remote_motion.gd")
const GameScene := preload("res://minigames/mongo_mechs/mongo_mechs.tscn")
const Game := preload("res://minigames/mongo_mechs/mongo_mechs.gd")
const Parts := preload("res://minigames/mongo_mechs/mech_parts.gd")
const MechLook := preload("res://minigames/mongo_mechs/mech_look.gd")
const BotLevel := preload("res://core/bot_level.gd")
const PLAYERS := 12
## Mauern und Deckungen je Spielerzahl, Prüfsumme aus der Zeit vor der neuen Kulisse: Sie darf nur einkleiden, nie verschieben.
const OBSTACLES := { 2: "7a55fe86", 3: "74a80791", 4: "1b152a09", 5: "7b86d525", 6: "9ac02d50", 7: "00b88aab", 8: "f7506b02",
		9: "db1435e6", 10: "a02d43fa", 11: "89264aeb", 12: "83c21c2d" }

var _failed := 0
var _checks := 0
var _done: Array[String] = []


func _ready() -> void:
	# Host ohne Netzwerk: Meldungen landen direkt beim „Server“, die eigene Figur ist Spieler 1
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in range(1, PLAYERS + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 10000.0
	await _frames(2)
	_test_info()
	_test_parts()
	_test_geometry()
	await _test_looks()
	await _test_build()
	await _test_shots()
	await _test_walls_and_teams()
	await _test_splash_and_melee()
	await _test_regen_and_out()
	await _test_bots()
	await _test_round()
	await _test_twelve()
	await _test_arena()
	await _test_display()
	await _test_bot_levels()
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


## Partie aufbauen und die Bauphase starten (die Uhr läuft nicht von selbst ab).
func _start(count := 4, team_list: Array = []) -> Game:
	NetworkManager._last_requests.clear() # Abklingzeiten der vorigen Prüfung
	var game: Game = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	game.teams = team_list
	game.info = MinigameRegistry.get_info("mongo_mechs")
	add_child(game)
	game.setup(game.players, team_list)
	game.start()
	game._timer = 10000.0
	return game


## Gleich in den Kampf, alle mit derselben Ausstattung (sofern angegeben).
func _fight(count := 4, loadout: Dictionary = {}, team_list: Array = []) -> Game:
	var game := _start(count, team_list)
	if not loadout.is_empty():
		for id in game.players:
			game._options = { "legs": Parts.LEGS.keys(), "arm": Parts.ARMS.keys(), "weapon": Parts.WEAPONS.keys(), "module": Parts.MODULES.keys() }
			game._on_loadout(id, loadout)
	game._begin_fight()
	game._timer = 10000.0
	return game


## Mech an eine Stelle setzen (eigener: Physik anhalten, fremder: so kennt ihn der Server).
func _put(game: Game, id: int, pos: Vector3, facing := 0.0) -> PlayerAvatar:
	var avatar := game._avatars.get_avatar(id)
	if avatar.is_local:
		avatar.teleport(pos, facing)
		avatar.controls_enabled = false
	else:
		avatar.global_position = pos
		avatar.apply_remote(pos, facing, "idle")
		game._avatars._latest[id] = [pos, facing, "idle", 0.0] # neueste Meldung beim Server
	return avatar


## Schuss des Servers von id aus seiner Mündung in Richtung yaw.
func _shoot(game: Game, id: int, yaw: float, seq := 1) -> void:
	var stats := Parts.stats(game._loadouts[id])
	game._server_fire(id, seq, Game.muzzle(game._avatars.get_raw_position(id), yaw, stats), yaw)


func _yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(-(to.x - from.x), -(to.z - from.z))


## Schuss von id genau auf die Mitte von target.
func _shoot_at(game: Game, id: int, target: Vector3, seq := 1) -> void:
	var stats := Parts.stats(game._loadouts[id])
	_shoot(game, id, Game.aim_yaw(game._avatars.get_raw_position(id), target, stats), seq)


func _test_info() -> void:
	var info := MinigameRegistry.get_info("mongo_mechs")
	_check(info != null and info.min_players == 2 and info.max_players == 12, "nicht für 2 bis 12 angemeldet")
	_check(info != null and info.supports_solo and info.supports_teams, "nicht solo und im Team")
	_check(info != null and info.max_duration >= Game.BUILD_TIME + Game.FIGHT_TIME + Game.END_TIME + 10.0, "Zeitlimit zu knapp")
	_check(info != null and info.description.length() < 160, "Beschreibung zu lang")
	_check(RemoteMotion.default_mode_name("mongo_mechs") == "Hybrid", "Netz-Sync nicht Hybrid")
	_check(Game.FIGHT_TIME == 90.0, "Arena dauert nicht 90 s")
	_check(Game.BUILD_TIME >= 20.0 and Game.BUILD_TIME <= 30.0, "Bauphase nicht 20 bis 30 s")
	_done.append("info")


## Teile: je Platz drei verschiedene, jede Partie andere, klar unterschiedliche Werte.
func _test_parts() -> void:
	var combos := {}
	for seed_value in 40:
		var options := Parts.pick_options(seed_value)
		_check(options == Parts.pick_options(seed_value), "Auswahl hängt nicht nur von der Saat ab")
		for slot in Parts.SLOTS:
			var ids: Array = options[slot]
			_check(ids.size() == Parts.OPTIONS, "%s: %d Teile" % [slot, ids.size()])
			var unique := {}
			for id: String in ids:
				unique[id] = true
				_check(not Parts.part(slot, id).is_empty(), "%s: unbekanntes Teil %s" % [slot, id])
			_check(unique.size() == ids.size(), "%s: Teil doppelt" % slot)
		_check((options["weapon"] as Array).any(func(w: String) -> bool: return not Parts.WEAPONS[w]["melee"]), "keine Fernwaffe")
		combos[str(options)] = true
	_check(combos.size() >= 20, "zu selten andere Teile (%d von 40)" % combos.size())
	# Werte: Ketten springen nicht, Räder schnell und dünn, Stampfer langsam und dick
	var ketten := Parts.stats({ "legs": "ketten", "arm": "faust", "weapon": "mg" })
	var raeder := Parts.stats({ "legs": "raeder", "arm": "faust", "weapon": "mg" })
	var stampfer := Parts.stats({ "legs": "stampfer", "arm": "faust", "weapon": "mg" })
	_check(ketten["jump"] == 0.0, "Ketten springen")
	_check(raeder["speed"] > ketten["speed"] + 0.4 and raeder["speed"] > stampfer["speed"] + 0.5, "Räder nicht schnell")
	_check(stampfer["hp"] > raeder["hp"] + 60.0, "Stampfer nicht dick")
	_check(Parts.stats({ "arm": "schild" })["armor"] > 0.2 and Parts.absorb(100.0, 0.3) == 70.0, "Schild fängt nichts ab")
	_check(Parts.stats({ "arm": "lader", "weapon": "plasma" })["cooldown"] < Parts.stats({ "arm": "faust", "weapon": "plasma" })["cooldown"],
			"Ladearm feuert nicht schneller")
	_check(Parts.stats({ "arm": "reparatur" })["regen"] > 0.0, "Reparaturarm heilt nicht")
	# Waffen: jede hat ihre Stärke
	var w := Parts.WEAPONS
	_check(w["rakete"]["reach"] > w["mg"]["reach"] and w["mg"]["reach"] > w["schrot"]["reach"], "Reichweiten nicht gestaffelt")
	_check(w["rakete"]["splash"] > 0.0 and w["hammer"]["melee"] and w["schrot"]["pellets"] > 3, "Waffen ohne Eigenheit")
	var dps := {}
	for id: String in w:
		dps[id] = Parts.dps({ "weapon": id, "arm": "faust" })
		_check(dps[id] > 15.0 and dps[id] < 60.0, "%s: %.0f Schaden/s" % [id, dps[id]])
	print("  Schaden/s: %s" % str(dps))
	# Fächer: Schrot breit und gleich auf allen Rechnern, MG streut je Schuss anders
	var fan := Parts.pellet_yaws("schrot", 1.0, 7)
	_check(fan.size() == w["schrot"]["pellets"] and is_equal_approx(fan[-1] - fan[0], w["schrot"]["spread"]), "Schrotfächer")
	_check(Parts.pellet_yaws("mg", 1.0, 3) == Parts.pellet_yaws("mg", 1.0, 3)
			and Parts.pellet_yaws("mg", 1.0, 3) != Parts.pellet_yaws("mg", 1.0, 4), "MG-Streuung")
	for slot in Parts.SLOTS:
		for id: String in Parts.all_ids(slot):
			_check(Parts.card_text(slot, id) != "" and Parts.part(slot, id)["name"] != "", "%s/%s ohne Text" % [slot, id])
	_done.append("Teile")


func _test_geometry() -> void:
	var wall := AABB(Vector3(-5, 0, -11), Vector3(10, 4, 1))
	var t := Parts.flight_time(Vector3(0, 2, 0), Vector3(0, 0, -20), 30.0, [wall])
	_check(is_equal_approx(t, 0.5), "Wand nicht getroffen (%.3f)" % t)
	_check(is_equal_approx(Parts.flight_time(Vector3(0, 2, 0), Vector3(0, 0, 20), 30.0, [wall]), 1.5), "Reichweite falsch")
	_check(Parts.flight_time(Vector3(0, 5, 0), Vector3(0, 0, -20), 30.0, [wall]) == 1.5, "fliegt nicht über die Wand")
	# Mech in 10 m vor der Mündung
	_check(Parts.hits_mech(Vector3(0, 2, 0), Vector3(0, 2, -12), Vector3(0, 0, -10), 4.0) > 0.7, "Mech nicht getroffen")
	_check(Parts.hits_mech(Vector3(0, 2, 0), Vector3(0, 2, -12), Vector3(1.5, 0, -10), 4.0) < 0.0, "trifft daneben")
	_check(Parts.hits_mech(Vector3(0, 6, 0), Vector3(0, 6, -12), Vector3(0, 0, -10), 4.0) < 0.0, "trifft über den Kopf")
	var targets := Parts.melee_targets(Vector3.ZERO, 0.0, 4.0, { 2: Vector3(0, 0, -3), 3: Vector3(0, 0, 3), 4: Vector3(0, 0, -9) })
	_check(targets == [2], "Nahkampf trifft %s" % [targets])
	_check(Parts.knock_impulse(Vector3.ZERO, Vector3(0, 0, -3), 10.0).z < -9.0, "Stoß in die falsche Richtung")
	_done.append("Geometrie")


## Jede Kombination lässt sich bauen und bewegen, und die Teile sehen verschieden aus.
func _test_looks() -> void:
	var holder := Node3D.new()
	add_child(holder)
	var sizes := {}
	for legs: String in Parts.LEGS:
		for arm: String in Parts.ARMS:
			for weapon: String in Parts.WEAPONS:
				var look := MechLook.new()
				holder.add_child(look)
				look.build({ "legs": legs, "arm": arm, "weapon": weapon }, Color(0.8, 0.3, 0.2))
				look.animate(0.1, 1.0)
				look.recoil()
				look.swing()
				look.punch()
				look.thrust()
				look.animate(0.2, 0.5)
				var meshes := look.find_children("*", "MeshInstance3D", true, false).size()
				_check(meshes >= 8, "%s/%s/%s: nur %d Teile" % [legs, arm, weapon, meshes])
				sizes["%s|%s" % [legs, meshes]] = true
				look.free()
	# Die Beine unterscheiden sich schon an der Zahl der Teile
	var by_legs := {}
	for key: String in sizes:
		by_legs[key.split("|")[1] + "/" + key.split("|")[0]] = true
	_check(by_legs.size() >= Parts.LEGS.size(), "Beine sehen gleich aus")
	var wreck := MechLook.new()
	holder.add_child(wreck)
	wreck.build({ "legs": "spinne", "arm": "duese", "weapon": "rakete" }, Color.RED)
	wreck.set_wrecked(true)
	wreck.animate(0.1, 1.0)
	_check(wreck.find_children("*", "MeshInstance3D", true, false).size() > 10, "Wrack verschwunden")
	holder.free()
	await _frames(1)
	_done.append("Aussehen")


## Bauphase: Auswahl, gültige Teile, „Fertig“, dann geht es los.
func _test_build() -> void:
	var game := _start(4)
	_check(game._state == Game.State.BUILD, "keine Bauphase")
	for slot in Parts.SLOTS:
		_check((game._options[slot] as Array).size() == 3, "%s: keine drei Teile zur Wahl" % slot)
	for id in game.players:
		var loadout: Dictionary = game._loadouts.get(id, {})
		_check(Parts.SLOTS.all(func(s: String) -> bool: return Parts.is_valid_choice(game._options, s, loadout.get(s, ""))),
				"Spieler %d ohne Mech" % id)
		_check(game._looks.has(id) and (game._looks[id] as Node3D).find_children("*", "MeshInstance3D", true, false).size() > 10,
				"Mech %d nicht zu sehen" % id)
	_check(game._build_panel.visible and game._option_buttons.size() == Parts.SLOTS.size() * 3, "Auswahl nicht zu sehen")
	# Gültige Wahl wird übernommen, ungültige nicht
	var legs: String = game._options["legs"][1]
	game._choose("legs", legs)
	_check(game._loadouts[1]["legs"] == legs, "eigene Wahl nicht übernommen")
	_check((game._option_buttons["legs:" + legs] as Button).button_pressed, "Karte nicht markiert")
	var outside := Parts.all_ids("weapon").filter(func(w: String) -> bool: return not game._options["weapon"].has(w))
	var before: String = game._loadouts[2]["weapon"]
	game._server_choose(2, "weapon", outside[0])
	_check(game._loadouts[2]["weapon"] == before, "Teil außerhalb der Auswahl angenommen")
	game._server_choose(2, "arm", game._options["arm"][2])
	_check(game._loadouts[2]["arm"] == game._options["arm"][2], "Wahl von Spieler 2 nicht übernommen")
	# Die Lebenspunkte folgen den Teilen
	_check(is_equal_approx(game._max_hp[2], Parts.stats(game._loadouts[2])["hp"]), "Lebenspunkte passen nicht zu den Teilen")
	# Fertig: Wer fertig ist, kann nichts mehr ändern; sind alle fertig, geht es bald los
	game._press_ready()
	game._choose("legs", game._options["legs"][0])
	_check(game._loadouts[1]["legs"] == legs, "nach „Fertig“ noch geändert")
	for id in [2, 3]:
		game._server_ready(id)
	_check(game._timer > Game.READY_WAIT, "startet, obwohl einer noch baut")
	game._server_ready(4)
	_check(game._timer <= Game.READY_WAIT, "startet nicht, obwohl alle fertig sind")
	game._timer = 0.01
	await _frames(3)
	_check(game._state == Game.State.FIGHT, "Kampf beginnt nicht")
	var own := game._avatars.local_avatar
	var stats := Parts.stats(game._loadouts[1])
	_check(own.controls_enabled and is_equal_approx(own.speed_factor, stats["speed"]) and is_equal_approx(own.jump_factor, stats["jump"]),
			"eigener Mech läuft nicht mit den Werten seiner Beine")
	_check(not game._build_panel.visible, "Auswahl bleibt im Kampf")
	game.free()
	_done.append("Bauen")


## Schüsse: Treffer kostet Lebenspunkte, Abklingzeit und Abschussort werden geprüft.
func _test_shots() -> void:
	var game := _fight(2, { "legs": "laeufer", "arm": "faust", "weapon": "plasma" })
	_put(game, 1, Vector3(12, 0.05, 8))
	_put(game, 2, Vector3(12, 0.05, -8), PI)
	await _physics(2)
	var hp: float = game._hp[1]
	_shoot_at(game, 2, Vector3(12, 0.05, 8))
	_check(game._server_shots.size() == 1 and game._shots.size() == 1, "Schuss nicht angelegt")
	_shoot(game, 2, 0.0, 2)
	_check(game._server_shots.size() == 1, "Abklingzeit nicht geprüft")
	await _physics(60)
	_check(is_equal_approx(game._hp[1], hp - Parts.WEAPONS["plasma"]["damage"]), "Treffer kostet %.1f statt %.1f" % [
			hp - game._hp[1], Parts.WEAPONS["plasma"]["damage"]])
	_check(game._server_shots.is_empty() and game._shots.is_empty(), "Geschoss fliegt nach dem Treffer weiter")
	_check(is_equal_approx(game._score[2], Parts.WEAPONS["plasma"]["damage"]), "Schaden nicht als Punkte gezählt")
	# Abschussort weit weg von der gemeldeten Position: abgelehnt
	NetworkManager._last_requests.clear()
	game._server_fire(2, 3, Vector3(0, 2, 5), 0.0)
	_check(game._server_shots.is_empty(), "Schuss von fremdem Ort angenommen")
	# Eigener Schuss mit Schrot: alle Kugeln fliegen, im Host-Modus gleich unter der Kennung des Servers
	game._on_loadout(1, { "legs": "laeufer", "arm": "faust", "weapon": "schrot" })
	game._fire_cooldown = 0.0
	game._try_fire(0.0)
	_check(game._server_shots.size() == Parts.WEAPONS["schrot"]["pellets"], "Schrot: %d Kugeln" % game._server_shots.size())
	_check(game._shots.keys().all(func(k: int) -> bool: return k > 0), "Host zeigt vorläufige Kennungen")
	game.free()
	_done.append("Schüsse")


func _test_walls_and_teams() -> void:
	# Hinter dem Block in der Mitte ist man sicher
	var game := _fight(2, { "legs": "laeufer", "arm": "faust", "weapon": "plasma" })
	_put(game, 1, Vector3(0, 0.05, 5))
	_put(game, 2, Vector3(0, 0.05, -5), PI)
	await _physics(2)
	var hp: float = game._hp[1]
	_shoot(game, 2, PI) # Richtung +z, mitten durch den Block
	await _physics(60)
	_check(game._hp[1] == hp, "Schuss geht durch die Deckung")
	_check(game._server_shots.is_empty(), "Geschoss bleibt in der Wand stecken")
	game.free()
	# Team: Kameraden treffen sich nicht, auch nicht mit Explosionen
	game = _fight(4, { "legs": "laeufer", "arm": "faust", "weapon": "rakete" }, [[1, 2], [3, 4]])
	_put(game, 1, Vector3(13, 0.05, 6))
	_put(game, 2, Vector3(13, 0.05, -6))
	_put(game, 3, Vector3(-13, 0.05, 6))
	_put(game, 4, Vector3(16, 0.05, -6))
	await _physics(2)
	hp = game._hp[1]
	_shoot_at(game, 2, Vector3(13, 0.05, 6))
	await _physics(70)
	_check(game._hp[1] == hp, "Teamkamerad getroffen")
	_shoot_at(game, 4, Vector3(13, 0.05, 6))
	await _physics(120)
	_check(game._hp[1] < hp, "Gegner im Team-Modus nicht getroffen")
	game.free()
	_done.append("Deckung und Teams")


func _test_splash_and_melee() -> void:
	# Rakete: Wer daneben steht, bekommt Flächenschaden
	var game := _fight(3, { "legs": "laeufer", "arm": "faust", "weapon": "rakete" })
	_put(game, 1, Vector3(12, 0.05, 8))
	_put(game, 2, Vector3(14.8, 0.05, 8))
	_put(game, 3, Vector3(12, 0.05, -8))
	await _physics(2)
	var hp1: float = game._hp[1]
	var hp2: float = game._hp[2]
	_shoot_at(game, 3, Vector3(12, 0.05, 8))
	await _physics(80)
	var rocket: float = Parts.WEAPONS["rakete"]["damage"]
	_check(is_equal_approx(hp1 - game._hp[1], rocket), "Rakete: direkter Treffer %.1f" % (hp1 - game._hp[1]))
	_check(hp2 - game._hp[2] > 0.3 * rocket and hp2 - game._hp[2] < rocket, "Rakete: Fläche %.1f" % (hp2 - game._hp[2]))
	game.free()
	# Hammer: großer Schaden und Stoß weg vom Angreifer
	game = _fight(2, { "legs": "laeufer", "arm": "faust", "weapon": "hammer" })
	var own := _put(game, 1, Vector3(0, 0.05, 8))
	_put(game, 2, Vector3(0, 0.05, 5.0))
	await _physics(2)
	var hp: float = game._hp[1]
	game._server_melee(2, 0, PI) # schaut nach +z
	_check(is_equal_approx(hp - game._hp[1], Parts.WEAPONS["hammer"]["damage"]), "Hammer trifft nicht")
	_check(own.velocity.z > 5.0, "Hammer stößt nicht weg (%s)" % own.velocity)
	game._server_melee(2, 0, PI)
	_check(is_equal_approx(hp - game._hp[1], Parts.WEAPONS["hammer"]["damage"]), "Hammer ohne Abklingzeit")
	# Kein Schuss mit dem Hammer, kein Schlag mit dem Boxarm ohne Boxarm
	_shoot(game, 2, PI)
	_check(game._server_shots.is_empty(), "Hammer schießt")
	game.free()
	game = _fight(2, { "legs": "laeufer", "arm": "faust", "weapon": "mg" })
	_put(game, 1, Vector3(0, 0.05, 8))
	_put(game, 2, Vector3(0, 0.05, 5.5))
	await _physics(2)
	hp = game._hp[1]
	game._server_melee(2, 1, PI)
	_check(is_equal_approx(hp - game._hp[1], Parts.PUNCH_DAMAGE), "Boxarm trifft nicht")
	game._on_loadout(2, { "legs": "laeufer", "arm": "schild", "weapon": "mg" })
	NetworkManager._last_requests.clear()
	hp = game._hp[1]
	game._server_melee(2, 1, PI)
	_check(game._hp[1] == hp, "Schlag ohne Boxarm")
	# Schild fängt ab
	game._on_loadout(1, { "legs": "laeufer", "arm": "schild", "weapon": "mg" })
	game._on_loadout(2, { "legs": "laeufer", "arm": "faust", "weapon": "mg" })
	NetworkManager._last_requests.clear()
	hp = game._hp[1]
	game._server_melee(2, 1, PI)
	_check(is_equal_approx(hp - game._hp[1], Parts.absorb(Parts.PUNCH_DAMAGE, 0.3)), "Schild fängt nichts ab")
	# Düsenarm: Sprint
	game._on_loadout(1, { "legs": "laeufer", "arm": "duese", "weapon": "mg" })
	game._arm_cooldown = 0.0
	own = game._avatars.local_avatar
	own.velocity = Vector3.ZERO
	game._try_arm_action(0.0)
	_check(own.velocity.z < -Parts.DASH_SPEED * 0.9, "Düse schiebt nicht (%s)" % own.velocity)
	game.free()
	_done.append("Fläche und Nahkampf")


func _test_regen_and_out() -> void:
	var game := _fight(3, { "legs": "laeufer", "arm": "reparatur", "weapon": "mg" })
	game._hp[1] = 50.0
	game._last_hit_at[1] = 0.0
	game._fight_time = 1.0
	game._server_fight_tick(0.5)
	_check(game._hp[1] == 50.0, "Reparatur sofort nach dem Treffer")
	game._fight_time = Parts.REGEN_DELAY + 1.0
	game._server_fight_tick(1.0)
	_check(game._hp[1] > 50.0 and game._hp[1] <= game._max_hp[1], "Reparatur wirkt nicht")
	# Abschuss: raus, Punkte für den Schützen, Wrack bleibt stehen
	game._fight_time = 30.0
	game._damage(2, 1, 1000.0, Vector3.ZERO)
	_check(not game._alive.has(2), "nicht raus bei 0 Lebenspunkten")
	_check(game._kills[1] == 1 and game._score[1] >= Game.KILL_BONUS, "Abschuss nicht gezählt")
	_check(game._score[2] == 30.0, "Überlebenszeit nicht gezählt (%s)" % game._score[2])
	_check((game._looks[2] as MechLook)._wrecked, "kein Wrack")
	var hp: float = game._hp[2]
	game._damage(2, 1, 10.0, Vector3.ZERO)
	_check(game._hp[2] == hp and game._kills[1] == 1, "Wrack nimmt Schaden")
	_check(not game._is_decided(), "schon entschieden")
	game._damage(3, 1, 1000.0, Vector3.ZERO)
	_check(game._is_decided(), "nicht entschieden")
	game._server_fight_tick(0.1)
	_check(game._timer <= Game.DECIDED_WAIT, "Kampf endet nicht bald")
	game.free()
	_done.append("Reparatur und Abschuss")


func _test_bots() -> void:
	var game := _fight(2, { "legs": "laeufer", "arm": "faust", "weapon": "plasma" })
	_put(game, 2, Vector3(-14, 0.05, 0))
	var to_enemy: Vector2 = game._bot_brain(Vector3(8, 0.05, 8))
	_check(to_enemy.x < -0.3, "Bot läuft nicht zum Gegner (%s)" % to_enemy)
	var near_wall: Vector2 = game._bot_brain(Vector3(game._half - 0.5, 0.05, 10))
	_check(near_wall.x < 0.0, "Bot läuft nicht von der Mauer weg (%s)" % near_wall)
	# Ein Bot schießt, wenn er freie Sicht hat, und nicht durch den Block in der Mitte
	_put(game, 1, Vector3(12, 0.05, 8))
	_put(game, 2, Vector3(12, 0.05, -4))
	await _physics(2)
	game._fire_cooldown = 0.0
	# Erst dreht er sich weich zum Ziel, dann schießt er und hält die Blickrichtung still
	var own: PlayerAvatar = game._avatars.local_avatar
	var aim: float = game.aim_yaw(own.global_position, game._avatars.get_avatar(2).global_position, game.Parts.stats(game._loadouts[1]))
	own.camera_yaw = aim + 2.0
	game._bot_tick(1.0 / 60.0)
	_check(game._server_shots.is_empty(), "Bot schießt, bevor er zum Ziel schaut")
	var turned := own.camera_yaw
	_check(absf(angle_difference(turned, aim + 2.0)) < 0.5, "Bot springt zum Ziel, statt sich zu drehen")
	for i in 60:
		game._bot_tick(1.0 / 60.0)
	_check(game._server_shots.size() == 1, "Bot schießt nicht")
	var shake := 0.0
	for i in 30:
		var before := own.camera_yaw
		game._bot_tick(1.0 / 60.0)
		shake = maxf(shake, absf(angle_difference(before, own.camera_yaw)))
	_check(shake < 0.002, "Bot zittert beim Zielen (%.4f rad je Bild)" % shake)
	game._server_shots.clear()
	_put(game, 1, Vector3(0, 0.05, 6))
	_put(game, 2, Vector3(0, 0.05, -6))
	await _physics(2)
	NetworkManager._last_requests.clear()
	game._fire_cooldown = 0.0
	for i in 60:
		game._bot_tick(1.0 / 60.0)
	_check(game._server_shots.is_empty(), "Bot schießt in die Deckung")
	# Bauen: Bot wählt und meldet sich fertig
	game.free()
	game = _start(2)
	game._avatars.local_avatar.bot = true
	game._bot_build_wait = 0.0
	game._local_tick(0.01)
	await get_tree().create_timer(0.7).timeout
	_check(game._ready_ids.has(1), "Bot wird beim Bauen nicht fertig")
	game.free()
	_done.append("Bots")


## Punkte: Schaden + Abschüsse + Überlebenszeit; wer bis zum Schluss steht, bekommt die volle Zeit.
func _test_round() -> void:
	var game := _fight(4, { "legs": "laeufer", "arm": "faust", "weapon": "mg" })
	game._fight_time = 20.0
	game._damage(3, 1, 1000.0, Vector3.ZERO) # 3 raus nach 20 s
	game._fight_time = 50.0
	game._damage(4, 2, 1000.0, Vector3.ZERO) # 4 raus nach 50 s
	game._damage(2, 1, 40.0, Vector3.ZERO)
	game._end_fight()
	_check(game._state == Game.State.END, "kein Ende")
	var score: Dictionary = game._score
	var hp: float = Parts.stats(game._loadouts[3])["hp"]
	_check(is_equal_approx(score[1], hp + Game.KILL_BONUS + 40.0 + Game.FIGHT_TIME), "Punkte von 1: %s" % score[1])
	_check(is_equal_approx(score[3], 20.0) and is_equal_approx(score[4], 50.0), "Überlebenszeit: %s, %s" % [score[3], score[4]])
	game._finish_game()
	_check(game.is_ending() and not game.is_finished(), "Ergebnistafel verdeckt das Schlussbild")
	_check(game._state == Game.State.DONE and game._closing != null, "kein Schlussbild")
	game.finish_now()
	_check(game.is_finished(), "Spiel endet nicht")
	_check(game._shots.is_empty() and game._server_shots.is_empty(), "Geschosse bleiben")
	game.free()
	# Abbruch mitten im Bauen geht auch
	game = _start(3)
	game.force_finish()
	_check(game.is_finished(), "Abbruch beim Bauen")
	game.free()
	# Ein Spieler geht: raus, aber kein Fehler
	game = _fight(3)
	game.on_player_left(3)
	_check(not game._alive.has(3) and game._avatars.get_avatar(3) == null, "Spieler bleibt nach dem Gehen")
	game.free()
	_done.append("Wertung")


## Zwölf Spieler: Startplätze weit genug auseinander, nicht in Deckungen, alle Anzeigen auf dem Bildschirm.
func _test_twelve() -> void:
	for team_list: Array in [[], [[1, 2, 3, 4], [5, 6, 7, 8], [9, 10, 11, 12]]]:
		var game := _start(PLAYERS, team_list)
		var points: Array = game._spawns.values().map(func(s: Array) -> Vector3: return s[0])
		_check(points.size() == PLAYERS, "nur %d Startplätze" % points.size())
		for i in points.size():
			for j in i:
				_check(points[i].distance_to(points[j]) > Parts.RADIUS * 2.0 + 1.0, "Startplätze zu nah")
			for box: AABB in game._obstacles:
				_check(not box.grow(Parts.RADIUS + 0.4).has_point(points[i] + Vector3(0, 0.5, 0)), "Startplatz in Deckung")
		await _frames(2)
		_check(Rect2(Vector2.ZERO, Vector2(1280, 720)).encloses(game._build_panel.get_global_rect()), "Auswahl ragt hinaus: %s" %
				game._build_panel.get_global_rect())
		game._timer = 0.0
		await _frames(3)
		var board: Rect2 = game._display.board.get_global_rect()
		_check(game._display.board.line_count() == PLAYERS + team_list.size() and board.end.y < 560.0 and board.end.x <= 1280.0, "Punkteliste passt nicht: %s" % board)
		game.free()
	_done.append("zwölf")


## Die Deckungen stehen, wo sie immer standen, die Kulisse hat keine Kollision und verdeckt drinnen nichts.
func _test_arena() -> void:
	for count: int in OBSTACLES:
		var game := _start(count)
		_check(_fingerprint(game) == OBSTACLES[count], "%d Spieler: Deckungen verändert (%s)" % [count, _fingerprint(game)])
		_check(game._scenery.find_children("*", "CollisionObject3D", true, false).is_empty(), "Kulisse mit Kollision")
		if count in [2, 12]:
			_check_free_sight(game)
		game.free()
	var game := _fight(4)
	_check(game._scenery.find_children("*", "MeshInstance3D", true, false).size() < 60, "Kulisse aus zu vielen Knoten")
	game._damage(2, 1, 1000.0, Vector3.ZERO)
	await _frames(2)
	_check(game._scenery._heat > 0.5, "Kulisse bleibt beim Abschuss still")
	# Kamera über der Mauer: diese Seite (und nur sie) macht den Blick frei
	_put(game, 1, Vector3(game._half - 1.5, 0.05, 0), PI / 2.0)
	game._camera.yaw = PI / 2.0
	game._camera.snap_to_target()
	await _physics(4)
	await _frames(3)
	var seen: Array = game._scenery._sides.map(func(side: Node3D) -> bool: return side.visible)
	_check(seen == [true, false, true, true], "Blick über die Mauer verstellt: %s bei %s" % [seen, game._camera.camera.global_position])
	game.free()
	# Auf dem dedizierten Server entsteht nichts
	NetworkManager.mode = NetworkManager.Mode.SERVER
	var bare: Node3D = Game.MechArena.new()
	add_child(bare)
	bare.build(21.0)
	bare.dress([[&"tires", Vector3.ZERO, Vector3.ONE, 0]])
	bare.hit()
	bare.cheer(Vector3.ZERO)
	bare.set_tension(0.5)
	bare.finish(Vector3.ZERO)
	await _frames(2)
	_check(bare.get_child_count() == 0, "Kulisse auf dem dedizierten Server")
	bare.free()
	NetworkManager.mode = NetworkManager.Mode.HOST
	_done.append("Arena")


static func _fingerprint(game: Game) -> String:
	var lines := PackedStringArray()
	for box: AABB in game._obstacles:
		lines.append(_rounded(box.position) + _rounded(box.size))
	for col: CollisionShape3D in game._arena.find_children("*", "CollisionShape3D", true, false):
		var body: StaticBody3D = col.get_parent()
		lines.append(_rounded(col.global_position) + _rounded((col.shape as BoxShape3D).size) + " %d %d" % [body.collision_layer, body.collision_mask])
	return "|".join(lines).md5_text().left(8)


static func _rounded(v: Vector3) -> String:
	return " %d %d %d" % [roundi(v.x * 100.0), roundi(v.y * 100.0), roundi(v.z * 100.0)]


## Kein Bildteil ragt weiter als 0,6 m aus Mauern und Deckungen ins Spielfeld, sonst schießt man durch Sichtbares.
func _check_free_sight(game: Game) -> void:
	var worst := ""
	for node: MeshInstance3D in game._scenery.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null or node.material_override != null: # Boden und Lichtkegel
			continue
		var points := node.mesh.get_faces()
		var at := node.global_transform
		for i in range(0, points.size(), 3):
			var p := at * ((points[i] + points[i + 1] + points[i + 2]) / 3.0)
			if p.y < 0.1 or p.y > 3.8 or maxf(absf(p.x), absf(p.z)) > game._half - 0.6:
				continue
			if not game._obstacles.any(func(box: AABB) -> bool: return box.grow(0.6).has_point(p)):
				worst = "%s bei %s" % [node.get_path(), p]
	_check(worst == "", "Kulisse ragt ins Spielfeld: " + worst)


## Anzeigen: eigene Teile, Trefferkreuz, Schadensrichtung, Abschüsse; oben links bleibt frei.
func _test_display() -> void:
	var game := _fight(3, { "legs": "laeufer", "arm": "faust", "weapon": "plasma", "module": "minen" })
	await _frames(2)
	var display: Game.MechHud = game._display
	_check(display.hull.visible and is_equal_approx(display.hull.share(), 1.0), "Lebenspunkte nicht zu sehen")
	_check(display._rings["arm"].action == &"aim" and display._rings["weapon"].visible, "Ringe passen nicht zu den Teilen")
	_check(display._feed.position.y >= 52.0, "Abschüsse unter der Rundenanzeige")
	game._damage(2, 1, 10.0, Vector3.ZERO)
	_check(display.marks.is_hit_visible(), "kein Trefferkreuz")
	game._damage(1, 2, 20.0, Vector3.ZERO)
	_check(display.marks.arc_count() == 1, "keine Schadensrichtung")
	await _frames(2)
	_check(display.hull.share() < 1.0, "Lebenspunkte folgen dem Treffer nicht")
	game._arm_cooldown = 1.0
	await _frames(1)
	_check(not display._rings["arm"].is_ready(), "Abklingzeit nicht zu sehen")
	game._damage(3, 1, 1000.0, Vector3.ZERO)
	_check(display._feed._rows.size() == 1, "Abschuss fehlt in der Liste")
	game._damage(1, 2, 1000.0, Vector3.ZERO)
	await _frames(2)
	_check(not display.hull.visible and not display.reticle.visible, "Anzeigen des eigenen Mechs bleiben nach dem Ausscheiden")
	game.free()
	# Arme ohne Taste zeigen keine
	game = _fight(2, { "legs": "raeder", "arm": "schild", "weapon": "hammer", "module": "turbo" })
	await _frames(2)
	_check(game._display._rings["arm"].action == &"" and not game._display.reticle.visible, "Schildarm mit Taste oder Hammer mit Fadenkreuz")
	game.free()
	_done.append("Anzeigen")


## Stärke der Bots: mittel wie immer, leicht feuert langsamer, schwer hält vor.
func _test_bot_levels() -> void:
	var waits: Array[float] = []
	var leads: Array[float] = []
	for level: int in BotLevel.Level.values():
		BotLevel._level = level
		var game := _fight(2, { "legs": "laeufer", "arm": "faust", "weapon": "plasma" })
		game._fire_cooldown = 0.0
		game._bot_fire(0.0)
		waits.append(game._fire_cooldown)
		var enemy := game._avatars.get_avatar(2)
		for i in 60:
			enemy.global_position = Vector3(i * 0.1, 0.05, -10)
			game._bot_lead(enemy, 16.0, Parts.WEAPONS["plasma"], 1.0 / 60.0)
		leads.append(game._bot_lead(enemy, 16.0, Parts.WEAPONS["plasma"], 1.0 / 60.0).x - enemy.global_position.x)
		game.free()
	BotLevel._level = -1
	var normal: float = Parts.stats({ "arm": "faust", "weapon": "plasma" })["cooldown"]
	_check(is_equal_approx(waits[1], normal) and is_equal_approx(waits[2], normal) and waits[0] > normal * 1.3, "Feuertakt der Stufen: %s" % [waits])
	_check(absf(leads[0]) < 0.01 and absf(leads[1]) < 0.01 and leads[2] > 0.5, "Vorhalt der Stufen: %s" % [leads])
	await _frames(1)
	_done.append("Stärke")
