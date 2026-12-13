extends Node
## Test des Minispiels „Kaiju-Alarm“ ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/kaiju_alarm_test.tscn
## Endet mit 0 (alles gut) oder 1. Der Weg über das echte Netz: tools/kaiju_alarm_lauf.sh AUSGABEORDNER [PORT [BOTS [STÄRKE]]]
## Geprüft: Anmeldung, Stadt (Saat, Straßen frei, Startplätze), Trefferzylinder, Schüsse (Treffer,
## Abklingzeit, Häuser im Weg), Prankenhieb, Atomstrahl, Stampfen, Zertrampeln, Rückkehr, Panzer,
## Jet (Treibstoff, Zielhilfe), Mecha (zu dritt, mit weniger Soldaten weniger), Sieg und Niederlage,
## Zeitablauf, Verlassen, Bots (Soldat schießt, Monster reißt Häuser ein), 12 Spieler.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/kaiju_alarm/kaiju_alarm.tscn")
const Kaiju := preload("res://minigames/kaiju_alarm/kaiju_alarm.gd")
const Rules := preload("res://minigames/kaiju_alarm/kaiju_rules.gd")
const PLAYERS := 12
const SEED := 12345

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
	_test_city()
	_test_ray()
	await _test_setup()
	await _test_fire()
	await _test_swipe()
	await _test_beam()
	await _test_stomp_trample()
	await _test_respawn()
	await _test_tank()
	await _test_jet()
	await _test_mecha()
	await _test_end()
	await _test_leaving()
	await _test_bot_soldier()
	await _test_bot_monster()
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


## Neue Runde mit count Spielern (Spieler 1 = lokal), monster ist das Monster; gleich im Spiel.
func _start(count: int, monster: int) -> Kaiju:
	_ranking = []
	var game: Kaiju = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	game.info = MinigameRegistry.get_info("kaiju_alarm")
	game.forced_monster = monster
	game.forced_seed = SEED
	NetworkManager._last_requests.clear()
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void: _ranking = ranking)
	game.setup(game.players, [])
	game.start()
	return game


func _stop(game: Kaiju) -> void:
	game.queue_free()
	await _frames(2)


## Figur an eine Stelle stellen (der Server rechnet mit der zuletzt gemeldeten Position).
func _put(game: Kaiju, id: int, pos: Vector3) -> void:
	var avatar := game._avatars.get_avatar(id)
	if avatar.is_local:
		avatar.global_position = pos
		avatar.velocity = Vector3.ZERO
	else:
		avatar.apply_remote(pos, 0.0, "idle")
		game._avatars._latest[id] = [pos, 0.0, "idle", 0.0]


## Alle außer den genannten weit weg in die Basis stellen.
func _park(game: Kaiju, except: Array) -> void:
	var i := 0
	for id in game.players:
		if not except.has(id):
			_put(game, id, Vector3(-60.0 + i * 2.0, 0, 88.0))
			i += 1


## Index eines heilen Hauses, möglichst am Rand (Block-Zeile bz).
func _house(game: Kaiju, near: Vector3) -> int:
	var best := -1
	for i in game._city.size():
		if game._srv_hp[i] > 0.0 and (best < 0 or (game._city[i]["pos"] as Vector3).distance_to(near) < (game._city[best]["pos"] as Vector3).distance_to(near)):
			best = i
	return best


# --- Regeln ---------------------------------------------------------------------------------

func _test_info() -> void:
	var info := MinigameRegistry.get_info("kaiju_alarm")
	_check(info != null, "nicht angemeldet")
	if info:
		_check(info.supports_solo and not info.supports_teams, "nur solo")
		_check(info.min_players == 2 and info.max_players == 12, "2 bis 12 Spieler")
		_check(info.description.count(".") + info.description.count("?") + info.description.count("!") <= 2, "Beschreibung zu lang")
		_check(info.record == MinigameInfo.Record.HIGHEST, "Rekord fehlt")
	_done.append("info")


func _test_city() -> void:
	var city := Rules.build_city(SEED)
	_check(city.size() >= 50 and city.size() <= 96, "Stadt: %d Häuser" % city.size())
	_check(str(Rules.build_city(SEED)) == str(city), "Stadt hängt nicht nur von der Saat ab")
	_check(str(Rules.build_city(SEED + 1)) != str(city), "andere Saat, gleiche Stadt")
	var alive: Array[float] = []
	for b in city:
		alive.append(float(b["hp"]))
		var box := Rules.building_box(b)
		var block := Rules.block_center(b["block"])
		_check(absf(box.get_center().x - block.x) + box.size.x / 2.0 <= Rules.BLOCK_SIZE / 2.0 + 0.01
				and absf(box.get_center().z - block.z) + box.size.z / 2.0 <= Rules.BLOCK_SIZE / 2.0 + 0.01, "Haus ragt auf die Straße")
		_check(b["hp"] > 0.0 and box.size.y >= 6.0, "Haus ohne Höhe oder Lebenspunkte")
	# Straßen sind frei: jede Kreuzung sieht ihre Nachbarn
	for x in Rules.STREETS:
		for z in Rules.STREETS:
			_check(not Rules.inside_building(city, alive, Vector3(x, 0, z), 2.0), "Kreuzung %s zugebaut" % Vector2(x, z))
	_check(not Rules.blocked(city, alive, Vector3(-60, 1, -60), Vector3(60, 1, -60)), "Straße am Rand zugebaut")
	_check(not Rules.blocked(city, alive, Vector3(-12, 1, -60), Vector3(-12, 1, 60)), "Straße in der Stadt zugebaut")
	for count in range(2, PLAYERS + 1):
		var spots := Rules.spawn_points(count, count - 1)
		var seen := {}
		for p in spots:
			seen[p] = true
			_check(not Rules.inside_building(city, alive, p, 1.0), "Startplatz im Haus")
		_check(seen.size() == count, "%d Spieler: Startplätze doppelt" % count)
		_check(spots[count - 1] == Rules.MONSTER_SPAWN, "Monster nicht am Monsterplatz")
	_check(Rules.monster_hp(11) > Rules.monster_hp(1) * 4.0, "Lebenspunkte wachsen nicht mit der Armee")
	_check(Rules.mecha_crew(1) == 1 and Rules.mecha_crew(2) == 2 and Rules.mecha_crew(11) == 3, "Mecha-Mannschaft")
	_check(Rules.destruction(city, alive) == 0.0, "heile Stadt nicht bei 0 %")
	# Bot-Wegpunkt: um ein Haus herum über eine Kreuzung
	var house := Rules.building_box(city[0])
	var a := Vector3(house.get_center().x, 0, house.position.z - 3.0)
	var b2 := Vector3(house.get_center().x, 0, house.end.z + 3.0)
	if not Rules.inside_building(city, alive, a, 0.5) and not Rules.inside_building(city, alive, b2, 0.5):
		var wp := Rules.waypoint(city, alive, a, b2)
		_check(wp != b2, "Wegpunkt führt durchs Haus")
	_done.append("stadt")


func _test_ray() -> void:
	var base := Vector3(10, 0, 0)
	_check(Rules.ray_monster(Vector3(10, 5, 40), Vector3(0, 0, -1), 100.0, base) > 30.0, "gerader Schuss trifft nicht")
	_check(Rules.ray_monster(Vector3(10, 5, 40), Vector3(0, 0, -1), 20.0, base) < 0.0, "zu weit trifft")
	_check(Rules.ray_monster(Vector3(20, 5, 40), Vector3(0, 0, -1), 100.0, base) < 0.0, "daneben trifft")
	_check(Rules.ray_monster(Vector3(10, Rules.MONSTER_HEIGHT + 3.0, 40), Vector3(0, 0, -1), 100.0, base) < 0.0, "drüber trifft")
	_check(Rules.ray_monster(Vector3(10, 40, 40), Vector3(0, -0.7, -1).normalized(), 100.0, base) > 0.0, "schräg von oben trifft nicht")
	_check(Rules.ray_monster(Vector3(10, 5, -40), Vector3(0, 0, -1), 100.0, base) < 0.0, "nach hinten trifft")
	var angles := Rules.aim_angles(Vector3.ZERO, Vector3(3, 4, -5))
	_check(Rules.aim_dir(angles.x, angles.y).is_equal_approx(Vector3(3, 4, -5).normalized()), "Zielwinkel umkehrbar")
	_done.append("strahl")


# --- Im Spiel -----------------------------------------------------------------------------

func _test_setup() -> void:
	var game := _start(6, 3)
	await _physics(2)
	_check(game._monster == 3 and game._army.size() == 5 and not game._army.has(3), "Rollen")
	_check(game._monster_hp == Rules.monster_hp(5), "Lebenspunkte des Monsters")
	var monster := game._avatars.get_avatar(3)
	_check(monster.character.scale.x == Rules.MONSTER_SCALE, "Monster nicht riesig")
	_check(game._unit[1] == Rules.Unit.FOOT and game._unit[6] == Rules.Unit.FOOT, "Armee nicht zu Fuß")
	_check(game._tanks.size() == 2 and game._jets.size() == 2, "Fahrzeuge")
	_check(game._avatars.local_avatar.collision_mask & 4 != 0, "Soldat läuft durch Häuser")
	await _stop(game)
	game = _start(6, 1)
	await _physics(2)
	_check(game._avatars.local_avatar.collision_mask & 4 == 0, "Monster stößt an Häuser")
	await _stop(game)
	_done.append("aufbau")


func _test_fire() -> void:
	var game := _start(4, 2)
	_park(game, [1, 2])
	_put(game, 2, Vector3(0, 0, -76))
	_put(game, 1, Vector3(0, 0, -40)) # freie Sicht auf der Wiese
	var hp := game._monster_hp
	var from := Vector3(0, Rules.EYE_Y, -40)
	var aim := Rules.aim_angles(from, Vector3(0, 8, -76))
	game._server_fire(1, aim.x, aim.y)
	_check(is_equal_approx(game._monster_hp, hp - Rules.UNIT_DAMAGE[Rules.Unit.FOOT]), "Schuss trifft nicht")
	_check(is_equal_approx(game._damage[1], Rules.UNIT_DAMAGE[Rules.Unit.FOOT]), "Schaden nicht gezählt")
	game._server_fire(1, aim.x, aim.y)
	_check(is_equal_approx(game._monster_hp, hp - Rules.UNIT_DAMAGE[Rules.Unit.FOOT]), "Abklingzeit wirkt nicht")
	game._elapsed += 1.0
	game._server_fire(1, aim.x + 0.5, aim.y)
	_check(is_equal_approx(game._monster_hp, hp - Rules.UNIT_DAMAGE[Rules.Unit.FOOT]), "daneben trifft")
	game._elapsed += 1.0
	game._server_fire(2, aim.x, aim.y)
	_check(game.event_counts["schuss"] == 2, "Monster darf schießen")
	# Haus dazwischen: Schuss bleibt hängen
	var i := _house(game, Vector3(0, 0, 0))
	var box := Rules.building_box(game._city[i])
	var c := box.get_center()
	_put(game, 2, Vector3(c.x, 0, box.position.z - 6.0))
	_put(game, 1, Vector3(c.x, 0, box.end.z + 2.0))
	hp = game._monster_hp
	game._elapsed += 1.0
	aim = Rules.aim_angles(Vector3(c.x, Rules.EYE_Y, box.end.z + 2.0), Vector3(c.x, 3.0, box.position.z - 6.0))
	game._server_fire(1, aim.x, aim.y)
	_check(game._monster_hp == hp, "Schuss geht durchs Haus")
	await _stop(game)
	_done.append("schuss")


func _test_swipe() -> void:
	var game := _start(4, 1)
	_park(game, [1, 2])
	var i := _house(game, Vector3(0, 0, -60))
	var house: Vector3 = game._city[i]["pos"]
	var stand := house + Vector3(0, 0, -10)
	stand.y = 0.0
	_put(game, 1, stand)
	_put(game, 2, stand + Vector3(0, 0, 6)) # vor dem Monster
	var before := game._srv_hp[i]
	game._server_attack(1, Rules.Attack.SWIPE, PI, 0.0) # Blick nach +Z
	_check(game._srv_hp[i] == maxf(0.0, before - Rules.SWIPE_BUILDING), "Hieb trifft das Haus nicht")
	_check(game._unit[2] == Rules.Unit.DOWN, "Hieb trifft den Soldaten nicht")
	_put(game, 3, stand + Vector3(0, 0, -8)) # hinter dem Monster
	game._elapsed += 1.0
	game._server_attack(1, Rules.Attack.SWIPE, PI, 0.0)
	_check(game._unit[3] == Rules.Unit.FOOT, "Hieb trifft nach hinten")
	var hp := game._srv_hp[i]
	game._server_attack(1, Rules.Attack.SWIPE, PI, 0.0)
	_check(game._srv_hp[i] == hp, "Hieb ohne Abklingzeit")
	game._server_attack(2, Rules.Attack.SWIPE, PI, 0.0)
	_check(game._srv_hp[i] == hp, "Soldat darf hauen")
	# Haus fällt: beim Abgleich stürzt es ein, Kollision weg
	game._srv_hp[i] = 1.0
	game._elapsed += 1.0
	game._server_attack(1, Rules.Attack.SWIPE, PI, 0.0)
	game._flush_buildings()
	_check(game._hp[i] == 0.0 and game.event_counts["haus"] >= 1, "Haus stürzt nicht ein")
	var body := game._building_nodes[i].get_node("Body") as StaticBody3D
	_check(body.collision_layer == 0, "Trümmer halten noch auf")
	await _stop(game)
	_done.append("hieb")


func _test_beam() -> void:
	var game := _start(5, 1)
	_park(game, [1, 2, 3])
	_put(game, 1, Vector3(-12, 0, -70))
	# Strahl die Straße x = -12 entlang nach Süden, schräg nach unten: Häuser daneben bleiben heil
	var ends := game._beam_ends(Vector3(-12, 0, -70), PI, -0.1)
	_check(ends[1].z > -70.0 + 60.0 and ends[1].y >= -0.01, "Strahl zu kurz oder unter dem Boden")
	_put(game, 2, Vector3(-12, 0, -30)) # auf der Straße, im Strahl
	_put(game, 3, Vector3(-30, 0, -30)) # daneben
	game._set_unit_all(3, Rules.Unit.TANK, Rules.UNIT_HP[Rules.Unit.TANK], false, Vector3.ZERO)
	game._elapsed = 10.0
	var down := Rules.aim_angles(Vector3(-12, Rules.MONSTER_HEAD, -70), Vector3(-12, 1, -30))
	game._server_attack(1, Rules.Attack.BEAM, down.x, down.y)
	_check(game._unit[2] == Rules.Unit.DOWN, "Strahl trifft den Soldaten nicht")
	_check(game._unit_hp[3] == Rules.UNIT_HP[Rules.Unit.TANK], "Strahl trifft daneben")
	# Quer über die Stadt: mehrere Häuser
	_put(game, 1, Vector3(-70, 0, -48))
	var before := game._srv_hp.duplicate()
	game._elapsed = 30.0
	game._server_attack(1, Rules.Attack.BEAM, -PI / 2.0, -0.2)
	var hit := 0
	for k in before.size():
		if game._srv_hp[k] < before[k]:
			hit += 1
	_check(hit >= 2, "Strahl trifft nur %d Häuser" % hit)
	game._server_attack(1, Rules.Attack.BEAM, -PI / 2.0, -0.2)
	_check(game.event_counts["angriff"] == 2, "Strahl ohne Abklingzeit")
	# Jet in der Luft
	game._set_unit_all(3, Rules.Unit.JET, 1.0, false, Vector3.ZERO)
	_put(game, 3, Vector3(-70, Rules.JET_Y, -10))
	_put(game, 1, Vector3(-70, 0, -48))
	game._elapsed = 60.0
	var head := Vector3(-70, Rules.MONSTER_HEAD, -48)
	var aim := Rules.aim_angles(head, Vector3(-70, Rules.JET_Y + 1.0, -10))
	game._server_attack(1, Rules.Attack.BEAM, aim.x, aim.y)
	_check(game._unit[3] == Rules.Unit.DOWN, "Strahl holt den Jet nicht herunter")
	await _stop(game)
	_done.append("strahl_spiel")


func _test_stomp_trample() -> void:
	var game := _start(5, 1)
	_park(game, [1, 2, 3, 4])
	_put(game, 1, Vector3(0, 0, -76))
	_put(game, 2, Vector3(6, 0, -76))
	_put(game, 3, Vector3(13, 0, -76))
	_put(game, 4, Vector3(-13, 0, -76))
	game._set_unit_all(4, Rules.Unit.TANK, Rules.UNIT_HP[Rules.Unit.TANK], false, Vector3.ZERO)
	game._server_attack(1, Rules.Attack.STOMP, 0.0, 0.0)
	_check(game._unit[2] == Rules.Unit.DOWN, "Stampfen wirft den nahen Soldaten nicht um")
	_check(game._unit[3] == Rules.Unit.FOOT, "Stampfen reicht für Fußsoldaten zu weit")
	_check(game._unit_hp[4] == Rules.UNIT_HP[Rules.Unit.TANK] - Rules.STOMP_UNIT, "Stampfen trifft den Panzer nicht")
	# Durchs Haus laufen
	var i := _house(game, Vector3(0, 0, -50))
	_put(game, 1, game._city[i]["pos"])
	var hp := game._srv_hp[i]
	for k in 10:
		game._tick_trample(0.1)
	_check(is_equal_approx(game._srv_hp[i], hp - Rules.TRAMPLE_DPS), "Zertrampeln: %.1f statt %.1f" % [game._srv_hp[i], hp - Rules.TRAMPLE_DPS])
	await _stop(game)
	_done.append("stampfen")


func _test_respawn() -> void:
	var game := _start(3, 2)
	_park(game, [1, 2])
	_put(game, 2, Vector3(0, 0, -76))
	_put(game, 1, Vector3(5, 0, -76))
	game._server_attack(2, Rules.Attack.STOMP, 0.0, 0.0)
	_check(game._unit[1] == Rules.Unit.DOWN, "nicht erwischt")
	var own := game._avatars.local_avatar
	_check(own.hide_model and not own.controls_enabled, "Erwischter läuft weiter")
	game._elapsed += Rules.RESPAWN_TIME + 0.1
	game._tick_units(0.1)
	_check(game._unit[1] == Rules.Unit.FOOT and not own.hide_model and own.controls_enabled, "keine Rückkehr")
	_check(own.global_position.distance_to(Rules.army_spot(game._army.find(1))) < 0.5, "Rückkehr nicht in die Basis")
	# Schutz nach der Rückkehr
	_put(game, 1, Vector3(5, 0, -76))
	game._next_attack = [0.0, 0.0, 0.0]
	game._server_attack(2, Rules.Attack.STOMP, 0.0, 0.0)
	_check(game._unit[1] == Rules.Unit.FOOT, "kein Schutz direkt nach der Rückkehr")
	await _stop(game)
	_done.append("rueckkehr")


func _test_tank() -> void:
	var game := _start(4, 2)
	_park(game, [1, 2, 3])
	_put(game, 2, Vector3(0, 0, -76))
	_put(game, 1, Rules.TANK_SPOTS[0] + Vector3(2, 0, 0))
	game._server_interact(1)
	_check(game._unit[1] == Rules.Unit.TANK and game._tanks[0]["driver"] == 1, "kein Einsteigen")
	_check(game._vehicle_nodes.has(1) and not game._tank_nodes[0].visible, "Panzer nicht an der Figur")
	_check(game._avatars.local_avatar.speed_factor == Rules.UNIT_SPEED[Rules.Unit.TANK], "Panzertempo")
	_put(game, 3, Rules.TANK_SPOTS[0])
	game._server_interact(3)
	_check(game._unit[3] == Rules.Unit.FOOT, "zwei in einem Panzer")
	# Panzer trifft stärker
	_put(game, 1, Vector3(0, 0, -30))
	var hp := game._monster_hp
	var aim := Rules.aim_angles(Vector3(0, 2.0, -30), Vector3(0, 8, -76))
	game._server_fire(1, aim.x, aim.y)
	_check(is_equal_approx(game._monster_hp, hp - Rules.UNIT_DAMAGE[Rules.Unit.TANK]), "Kanone trifft nicht")
	# Aussteigen: Panzer bleibt stehen
	game._server_interact(1)
	_check(game._unit[1] == Rules.Unit.FOOT and game._tanks[0]["driver"] < 0, "kein Aussteigen")
	_check(game._tanks[0]["pos"].distance_to(Vector3(0, 0, -30)) < 0.5 and game._tank_nodes[0].visible, "Panzer nicht abgestellt")
	# Zerstört: kommt später in der Basis wieder
	game._server_interact(1)
	game._protect_until.clear()
	_put(game, 2, Vector3(0, 0, -36))
	for k in 4:
		game._next_attack = [0.0, 0.0, 0.0]
		game._server_attack(2, Rules.Attack.SWIPE, PI, 0.0)
	_check(game._unit[1] == Rules.Unit.DOWN and not game._tanks[0]["ready"], "Panzer hält zu viel aus")
	game._elapsed += Rules.TANK_RESPAWN + 1.0
	game._tick_units(0.1)
	_check(game._tanks[0]["ready"] and game._tanks[0]["pos"] == Rules.TANK_SPOTS[0], "Panzer kommt nicht wieder")
	await _stop(game)
	_done.append("panzer")


func _test_jet() -> void:
	var game := _start(3, 2)
	_park(game, [1, 2])
	_put(game, 2, Vector3(-40, 0, 0))
	_put(game, 1, Rules.JET_SPOTS[0] + Vector3(2, 0, 0))
	game._server_interact(1)
	_check(game._unit[1] == Rules.Unit.JET and game._jets[0]["driver"] == 1, "kein Jet")
	var own := game._avatars.local_avatar
	_check(not own.is_physics_processing(), "Jet fällt herunter")
	own.global_position = Vector3(-75, Rules.JET_Y, 0)
	game._jet_heading = -PI / 2.0
	await _physics(10)
	_check(own.global_position.x > -75.0 and own.global_position.y > 20.0, "Jet fliegt nicht")
	# Raketen suchen das Monster, wenn es vorn ist, sonst nicht
	_put(game, 1, Vector3(-75, Rules.JET_Y, 0))
	var hp := game._monster_hp
	game._server_fire(1, -PI / 2.0, 0.0)
	_check(game._monster_hp < hp, "Jet-Rakete trifft nicht")
	game._elapsed += 1.0
	hp = game._monster_hp
	game._server_fire(1, PI / 2.0, 0.0)
	_check(game._monster_hp == hp, "Jet trifft nach hinten")
	# Treibstoff alle: landen, aussteigen
	game._fuel[1] = 0.05
	game._tick_units(0.1)
	_check(game._unit[1] == Rules.Unit.FOOT and own.is_physics_processing(), "Jet landet nicht")
	_check(not game._jets[0]["ready"], "Jet sofort wieder bereit")
	game._elapsed += 4.0
	game._tick_units(0.1)
	_check(game._jets[0]["ready"], "Jet kommt nicht wieder")
	await _stop(game)
	_done.append("jet")


func _test_mecha() -> void:
	var game := _start(6, 2)
	_park(game, [1, 2, 3, 4])
	_put(game, 2, Vector3(0, 0, -76))
	_put(game, 1, Rules.MECHA_PAD + Vector3(1, 0, 0))
	_put(game, 3, Rules.MECHA_PAD + Vector3(-1, 0, 0))
	for k in 40:
		game._tick_mecha_pad(0.1)
	_check(game._mecha["driver"] < 0, "Mecha startet mit zwei von drei")
	game._elapsed += 1.0
	_put(game, 4, Rules.MECHA_PAD + Vector3(0, 0, 1))
	for k in 30:
		game._elapsed += 0.1
		game._tick_mecha_pad(0.1)
	_check(game._mecha["driver"] == 1 and game._unit[1] == Rules.Unit.MECHA, "Mecha startet nicht (Pilot %d)" % game._mecha["driver"])
	_check(game._avatars.local_avatar.collision_mask & 4 == 0, "Mecha bleibt an Häusern hängen")
	# Faustschlag nur aus der Nähe
	_put(game, 1, Vector3(0, 0, -50))
	var hp := game._monster_hp
	game._server_fire(1, PI, 0.0)
	_check(game._monster_hp == hp, "Faust reicht zu weit")
	_put(game, 1, Vector3(0, 0, -64))
	game._elapsed += 2.0
	game._server_fire(1, PI, 0.0)
	_check(is_equal_approx(game._monster_hp, hp - Rules.UNIT_DAMAGE[Rules.Unit.MECHA]), "Faust trifft nicht")
	# Kaputt: Pilot raus, Mecha kommt später wieder
	game._hurt_unit(1, 10000.0)
	_check(game._unit[1] == Rules.Unit.DOWN and not game._mecha["ready"], "Mecha nicht kaputt")
	await _stop(game)
	# Mit nur zwei Soldaten reichen zwei
	game = _start(3, 2)
	_put(game, 2, Vector3(0, 0, -76))
	_put(game, 1, Rules.MECHA_PAD + Vector3(1, 0, 0))
	_put(game, 3, Rules.MECHA_PAD + Vector3(-1, 0, 0))
	for k in 30:
		game._elapsed += 0.1
		game._tick_mecha_pad(0.1)
	_check(game._mecha["driver"] > 0, "zwei Soldaten starten den Mecha nicht")
	await _stop(game)
	_done.append("mecha")


func _test_end() -> void:
	# Stadt kaputt: Monster gewinnt allein, die Armee nach Schaden
	var game := _start(4, 2)
	game._damage[1] = 50.0
	game._damage[3] = 10.0
	for i in game._srv_hp.size():
		game._srv_hp[i] = 0.0 if i % 4 != 0 else game._srv_hp[i]
	await _physics(2)
	_check(game._game_over and game._monster_won, "Monster gewinnt nicht")
	_check(_ranking.size() == 4 and _ranking[0] == [2] and _ranking[1] == [1], "Rangliste bei Monster-Sieg: %s" % [_ranking])
	await _stop(game)
	# Monster fällt: die ganze Armee gewinnt gemeinsam
	game = _start(4, 2)
	game._monster_hp = 1.0
	_park(game, [1, 2])
	_put(game, 2, Vector3(0, 0, -76))
	_put(game, 1, Vector3(0, 0, -40))
	var aim := Rules.aim_angles(Vector3(0, Rules.EYE_Y, -40), Vector3(0, 8, -76))
	game._server_fire(1, aim.x, aim.y)
	_check(game._game_over and not game._monster_won, "Armee gewinnt nicht")
	_check(_ranking.size() == 2 and _ranking[0].size() == 3 and _ranking[1] == [2], "Rangliste bei Armee-Sieg: %s" % [_ranking])
	await _stop(game)
	# Zeit um: wer näher am Ziel ist
	game = _start(4, 2)
	game._monster_hp = game._monster_max * 0.2
	game._time_left = 0.0
	await _physics(2)
	_check(game._game_over and not game._monster_won, "Zeit um: Armee war näher dran")
	await _stop(game)
	game = _start(4, 2)
	for i in game._srv_hp.size():
		if i % 3 == 0:
			game._srv_hp[i] = 0.0
	game._time_left = 0.0
	await _physics(2)
	_check(game._game_over and game._monster_won, "Zeit um: Monster war näher dran")
	await _stop(game)
	_done.append("ende")


func _test_leaving() -> void:
	var game := _start(4, 2)
	_put(game, 3, Rules.TANK_SPOTS[0])
	game._server_interact(3)
	game.on_player_left(3)
	_check(not game._army.has(3) and game._tanks[0]["driver"] < 0 and not game._game_over, "Verlassen im Panzer")
	game.on_player_left(4)
	game.on_player_left(1)
	_check(game._game_over and game._monster_won, "ohne Armee gewinnt das Monster nicht")
	await _stop(game)
	game = _start(4, 2)
	game.on_player_left(2)
	_check(game._game_over and not game._monster_won, "ohne Monster gewinnt die Armee nicht")
	await _stop(game)
	_done.append("verlassen")


## Bot als Soldat: kommt aus der Basis an das Monster heran und trifft.
func _test_bot_soldier() -> void:
	var game := _start(3, 2)
	var own := game._avatars.local_avatar
	own.bot = true
	own.bot_brain = game._bot_brain
	own.face_camera = false
	game._mecha["ready"] = false # nicht auf den Mecha warten
	for tank: Dictionary in game._tanks:
		tank["ready"] = false
	for jet: Dictionary in game._jets:
		jet["ready"] = false
	game._show_vehicles()
	_put(game, 3, Vector3(60, 0, 88))
	_put(game, 2, Vector3(5, 0, -20)) # mitten in der Stadt
	var start := own.global_position
	Engine.time_scale = 4.0
	Engine.physics_ticks_per_second = 60
	for k in 60:
		await get_tree().create_timer(0.25, true, false, false).timeout
		if game._damage[1] > 0.0:
			break
	Engine.time_scale = 1.0
	print("Soldaten-Bot: von %s nach %s, Schaden %.0f" % [start.snappedf(0.1), own.global_position.snappedf(0.1), game._damage[1]])
	_check(game._damage[1] > 0.0, "Soldaten-Bot trifft nicht (steht bei %s)" % own.global_position.snappedf(0.1))
	await _stop(game)
	_done.append("bot_soldat")


## Bot als Monster: reißt Häuser ein.
func _test_bot_monster() -> void:
	var game := _start(3, 1)
	var own := game._avatars.local_avatar
	own.bot = true
	own.bot_brain = game._bot_brain
	_park(game, [1])
	Engine.time_scale = 4.0
	for k in 80:
		await get_tree().create_timer(0.25, true, false, false).timeout
		if game.event_counts["haus"] >= 2:
			break
	Engine.time_scale = 1.0
	print("Monster-Bot: %d Häuser eingestürzt, %d Angriffe" % [game.event_counts["haus"], game.event_counts["angriff"]])
	_check(game.event_counts["haus"] >= 2, "Monster-Bot reißt keine Häuser ein")
	await _stop(game)
	_done.append("bot_monster")


func _test_twelve() -> void:
	var game := _start(PLAYERS, 7)
	await _physics(3)
	_check(game._army.size() == 11 and game._tanks.size() == 3, "12 Spieler: Armee oder Panzer")
	var spots := {}
	for id in game.players:
		spots[game._avatars.get_avatar(id).global_position.snappedf(0.1)] = true
	_check(spots.size() == PLAYERS, "12 Spieler: Startplätze doppelt")
	await _stop(game)
	_done.append("zwoelf")
