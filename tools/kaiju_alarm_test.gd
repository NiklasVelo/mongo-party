extends Node
## Test des Minispiels „Kaiju-Alarm“ ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/kaiju_alarm_test.tscn
## Endet mit 0 (alles gut) oder 1. Der Weg über das echte Netz: tools/kaiju_alarm_lauf.sh AUSGABEORDNER [PORT [BOTS [STÄRKE]]]
## Geprüft: Anmeldung, Stadt (Saat, Straßen frei, Startplätze), Trefferzylinder, Schüsse (Treffer,
## Abklingzeit, auch wenn der Server hängt, Häuser im Weg), Sperre beim Ein- und Aussteigen (auch wenn der Server hängt), Prankenhieb, Laternenstrahl (Ankündigung, Treffer erst nach
## der Ladezeit), Stampfen, Zertrampeln, Rückkehr, Panzer
## (Leuchten und Hinweis, Einsteigen, Fahren mit der Panzer-Vorlage, Lackierung, Aussteigen in der
## alten Richtung, Lebensbalken blitzt), Flugzeug (Skin des Spielers, Abheben, Zielhilfe, Treibstoff,
## Absturz), Mecha (allein entern, aussteigen), Sieg und Niederlage, Zeitablauf, Verlassen, Bots
## (Soldat schießt, Panzer- und Flugzeug-Bot treffen, Monster reißt Häuser ein, Armee weicht dem Strahl aus, Monster hält vor), 12 Spieler.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/kaiju_alarm/kaiju_alarm.tscn")
const Kaiju := preload("res://minigames/kaiju_alarm/kaiju_alarm.gd")
const Rules := preload("res://minigames/kaiju_alarm/kaiju_rules.gd")
const PLAYERS := 12
const SEED := 12345
const TankVehicle := preload("res://minigames/shared/tank/tank_vehicle.gd")
## Ein Flugzeug aus der Kosmetik (assets/kosmetik/), das Spieler 1 im Test trägt
const PLANE_SKIN := "flieger_dreidecker"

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
	await _test_server_hang()
	await _test_switch_lock()
	await _test_swipe()
	await _test_beam()
	await _test_beam_charge()
	await _test_stomp_trample()
	await _test_respawn()
	await _test_tank()
	await _test_jet()
	await _test_mecha()
	await _test_end()
	await _test_leaving()
	await _test_bot_soldier()
	await _test_bot_monster()
	await _test_bot_vehicles()
	await _test_bot_dodge()
	await _test_twelve()
	# Ein Skriptfehler bricht nur die eine Funktion ab, das darf nicht als bestanden gelten
	_check(_done.size() == 22, "nicht bis zum Ende gekommen: %s" % [_done])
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
	# Lebenspunkte je Zahl der Soldaten (Spieler minus Monster): bis 4 Soldaten 400 + 300 je Soldat, darüber mehr
	var want_hp: Array[float] = [700, 1000, 1300, 1600, 2900, 3200, 4300, 4900, 5500, 6100, 6700]
	for soldiers in range(1, PLAYERS):
		_check(Rules.monster_hp(soldiers) == want_hp[soldiers - 1],
				"%d Soldaten: %d Lebenspunkte statt %d" % [soldiers, Rules.monster_hp(soldiers), want_hp[soldiers - 1]])
	_check(Rules.monster_hp(0) == Rules.monster_hp(1), "Lebenspunkte ohne Armee")
	_check(Rules.beam_cooldown(1) < 12.0 and Rules.beam_cooldown(11) <= Rules.beam_cooldown(3)
			and Rules.beam_cooldown(3) <= Rules.beam_cooldown(1) and Rules.beam_cooldown(11) > 8.0, "Abklingzeit des Strahls")
	_check(Rules.MECHA_BOARD_RANGE > Rules.MECHA_PAD_RADIUS and Rules.JET_BOARD_RANGE >= Rules.BOARD_RANGE, "Reichweite zum Einsteigen")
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


## Hängt der Server, verwirft Godot alles über 8 Physikschritte (0,13 s), und _elapsed geht nach. Wer währenddessen im Takt seiner
## Waffe weiterschießt oder zuschlägt, dem darf der Server trotzdem nichts streichen. Wer schneller schießt, bekommt nicht mehr
## durch als ohne Hänger.
func _test_server_hang() -> void:
	var game := _start(4, 2)
	_park(game, [])
	var swipe := func() -> void: game._server_attack(2, Rules.Attack.SWIPE, 0.0, 0.0)
	var fire := func() -> void: game._server_fire(1, 0.0, 1.0)
	for shots: bool in [true, false]:
		var cooldown := int(1000.0 * (Rules.UNIT_COOLDOWN[Rules.Unit.FOOT] if shots else Rules.SWIPE_COOLDOWN))
		var lost := {}
		# Dauer des Hängers und wann er nach dem ersten Schuss beginnt (Anteil der Nachladezeit)
		for case: Array in [[0, 0.5], [200, 0.5], [500, 0.1], [500, 0.9], [1000, 0.5]]:
			var sent := [0]
			var got := await _under_hang(game, fire if shots else swipe, sent, cooldown, cooldown, case[0], int(cooldown * case[1]))
			if got < sent[0]:
				lost[case[0]] = maxi(lost.get(case[0], 0), sent[0] - got)
		print("  %s: verworfen nach Hängern (ms -> Anzahl) %s" % ["Schüsse" if shots else "Hiebe", lost])
		_check(lost.is_empty(), "%s nach einem Serverhänger verworfen (ms -> Anzahl): %s" % ["Schüsse" if shots else "Hiebe", lost])
		for hang: int in [0, 1000]:
			var began := Time.get_ticks_msec() + cooldown # so lange wartet _under_hang mindestens
			var got := await _under_hang(game, fire if shots else swipe, [0], 10, cooldown, hang, cooldown / 2)
			var most := 1 + (Time.get_ticks_msec() - began + ceili(get_process_delta_time() * 1000.0)) / (cooldown - int(game.COOLDOWN_SLACK * 1000.0))
			print("  Dauerfeuer, Hänger %d ms: %d angenommen, höchstens %d erlaubt" % [hang, got, most])
			_check(got <= most, "Dauerfeuer bei Hänger %d ms: %d statt höchstens %d" % [hang, got, most])
	await _stop(game)
	_done.append("hänger")


## Ein Spieler meldet alle every ms etwas. start ms nach der ersten Meldung hängt der Server: Was so lange eintrifft, kommt im
## nächsten Bild auf einmal dran, bevor das Spiel seine Zeit weiterzählt. Zurück kommt, wie viele Meldungen galten.
func _under_hang(game: Kaiju, report: Callable, sent: Array, every: int, cooldown: int, hang: int, start: int) -> int:
	var loaded := Time.get_ticks_msec() + cooldown + 50
	while Time.get_ticks_msec() < loaded:
		await get_tree().process_frame
	var before: int = game.event_counts["schuss"] + game.event_counts["angriff"]
	var began := Time.get_ticks_msec()
	var hung := false
	while Time.get_ticks_msec() < began + start + hang + cooldown + 100:
		await get_tree().process_frame
		var now := Time.get_ticks_msec() - began
		while sent[0] * every <= now:
			sent[0] += 1
			report.call()
		if not hung and now >= start:
			hung = true
			await get_tree().create_timer(0.0).timeout # nach der Arbeit dieses Bilds
			OS.delay_msec(hang)
	return game.event_counts["schuss"] + game.event_counts["angriff"] - before


## Wer ein- oder aussteigt, darf es SWITCH_LOCK lang nicht noch einmal. Hängt der Server in dieser Zeit, zählt sie trotzdem weiter:
## Der nächste Tastendruck danach muss gelten. Ohne Hänger kommt keiner zu früh durch.
func _test_switch_lock() -> void:
	var game := _start(4, 2)
	_park(game, [1])
	_put(game, 1, Rules.TANK_SPOTS[0] + Vector3(2, 0, 0))
	var lock := int(game.SWITCH_LOCK * 1000.0)
	var lost := []
	# Dauer des Hängers und wann er nach dem Einsteigen beginnt (ms)
	for case: Array in [[0, 0], [200, 700], [500, 100], [500, 1300], [1000, 700], [2500, 700]]:
		await _board(game)
		var began := Time.get_ticks_msec()
		while Time.get_ticks_msec() < began + case[1]:
			await get_tree().process_frame
		await get_tree().create_timer(0.0).timeout # nach der Arbeit dieses Bilds
		OS.delay_msec(case[0])
		await get_tree().process_frame # hier kommen Meldungen aus dem Hänger an
		while Time.get_ticks_msec() < began + lock + 40: # gut zwei Bilder Luft: Ohne Hänger gilt die Sperre nach Bildern
			await get_tree().process_frame
		game._server_interact(1)
		if game._unit[1] != Rules.Unit.FOOT:
			lost.append(case[0])
	print("  Aussteigen %d ms nach dem Einsteigen: verworfen nach Hängern (ms) %s" % [lock + 40, lost])
	_check(lost.is_empty(), "Aussteigen nach einem Serverhänger verworfen (ms): %s" % [lost])
	# Dauerdrücken ohne Hänger: Der Wechsel kommt erst, wenn die Sperre nach einer der beiden Uhren ganz um ist
	await _board(game)
	var from := Time.get_ticks_msec()
	var elapsed := game._elapsed
	game._server_interact(1)
	_check(game._unit[1] == Rules.Unit.TANK, "zwei Tastendrücke im selben Bild: beide gelten")
	from = mini(from, _boarded)
	while game._unit[1] == Rules.Unit.TANK and Time.get_ticks_msec() < from + 4 * lock:
		await get_tree().process_frame
		game._server_interact(1)
	var waited := Time.get_ticks_msec() - from
	print("  Dauerdrücken: ausgestiegen nach %d ms" % waited)
	_check(game._unit[1] == Rules.Unit.FOOT and (waited >= lock or game._elapsed - elapsed >= game.SWITCH_LOCK - 0.001),
			"Sperre ohne Hänger zu kurz oder ohne Ende (%d ms)" % waited)
	await _stop(game)
	_done.append("sperre")


var _boarded := 0 # Wanduhr (ms) kurz vor dem Einsteigen


## Spieler 1 steigt in den ersten Panzer; eine alte Sperre ist da längst um.
func _board(game: Kaiju) -> void:
	if game._unit[1] != Rules.Unit.FOOT:
		game._switch_ready.clear()
		game._server_interact(1)
	game._switch_ready.clear()
	_put(game, 1, (game._tanks[0]["pos"] as Vector3) + Vector3(2, 0, 0))
	await _frames(2)
	_boarded = Time.get_ticks_msec()
	game._server_interact(1)
	_check(game._unit[1] == Rules.Unit.TANK, "Einsteigen klappt nicht")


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


## Strahl abschicken und die Ladezeit überspringen, bis er geschossen hat.
func _beam(game: Kaiju, yaw: float, pitch: float) -> void:
	game._server_attack(1, Rules.Attack.BEAM, yaw, pitch)
	if not game._beam_shot.is_empty():
		game._elapsed = game._beam_shot["at"]
		await _physics(2)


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
	await _beam(game, down.x, down.y)
	_check(game._unit[2] == Rules.Unit.DOWN, "Strahl trifft den Soldaten nicht")
	_check(game._unit_hp[3] == Rules.UNIT_HP[Rules.Unit.TANK], "Strahl trifft daneben")
	# Quer über die Stadt: mehrere Häuser
	_put(game, 1, Vector3(-70, 0, -48))
	var before := game._srv_hp.duplicate()
	game._elapsed = 30.0
	await _beam(game, -PI / 2.0, -0.2)
	var hit := 0
	for k in before.size():
		if game._srv_hp[k] < before[k]:
			hit += 1
	_check(hit >= 2, "Strahl trifft nur %d Häuser" % hit)
	await _beam(game, -PI / 2.0, -0.2)
	_check(game.event_counts["ladung"] == 2 and game.event_counts["angriff"] == 2, "Strahl ohne Abklingzeit")
	# Jet in der Luft
	game._set_unit_all(3, Rules.Unit.JET, 1.0, false, Vector3.ZERO)
	_put(game, 3, Vector3(-70, Rules.JET_Y, -10))
	_put(game, 1, Vector3(-70, 0, -48))
	game._elapsed = 60.0
	var head := Vector3(-70, Rules.MONSTER_HEAD, -48)
	var aim := Rules.aim_angles(head, Vector3(-70, Rules.JET_Y + 1.0, -10))
	await _beam(game, aim.x, aim.y)
	_check(game._unit[3] == Rules.Unit.DOWN, "Strahl holt den Jet nicht herunter")
	await _stop(game)
	_done.append("strahl_spiel")


## Der Strahl kündigt sich an und trifft erst danach, und zwar genau dort, wo er angekündigt war.
func _test_beam_charge() -> void:
	var game := _start(5, 1)
	var fx := game._beam_fx
	var own := game._avatars.local_avatar
	_park(game, [1, 2, 3, 4])
	var stand := Vector3(-12, 0, -70)
	_put(game, 1, stand)
	_put(game, 2, Vector3(-12, 0, -30)) # bleibt stehen
	_put(game, 3, Vector3(-12, 0, -30)) # läuft hinaus
	_put(game, 4, Vector3(-20, 0, -30)) # läuft hinein
	game._elapsed = 10.0
	var hp := game._srv_hp.duplicate()
	var aim := Rules.aim_angles(stand + Vector3(0, Rules.MONSTER_HEAD, 0), Vector3(-12, 1, -30))
	_check(not fx.active(), "Ankündigung ohne Strahl")
	game._try_attack(Rules.Attack.BEAM, aim.x, aim.y)
	_check(game.event_counts["ladung"] == 1 and game.event_counts["angriff"] == 0, "Strahl lädt nicht")
	_check(game._unit[2] == Rules.Unit.FOOT and game._srv_hp == hp, "Strahl trifft schon beim Laden")
	_check(fx.active() and fx._ball.visible and fx._line.visible and fx._wide.visible and fx._core.visible, "Ankündigung nicht zu sehen")
	_check(is_instance_valid(fx._sound), "Ankündigung nicht zu hören")
	# Der Streifen liegt da, wo es trifft: Ziel darin, vorher und daneben nicht
	var ends := game._beam_ends(stand, aim.x, aim.y)
	_check(fx.zone.x > 10.0 and fx.zone.x < 38.0 and fx.zone.y >= 40.0, "Streifen am Boden falsch: %s" % fx.zone)
	_check(absf(fx._wide.position.x + 12.0) < 0.01 and absf(fx._wide.position.z - (stand.z + (fx.zone.x + fx.zone.y) / 2.0)) < 0.01, "Streifen liegt woanders")
	for s: float in [fx.zone.x + 0.1, (fx.zone.x + fx.zone.y) / 2.0, fx.zone.y - 0.1]:
		_check(Rules.beam_hits(Rules.Unit.TANK, stand + Vector3(0, 0, s), ends[0], ends[1]), "Streifen ohne Treffer bei %.1f m" % s)
	_check(not Rules.beam_hits(Rules.Unit.TANK, stand + Vector3(0, 0, fx.zone.x - 1.0), ends[0], ends[1]), "Treffer vor dem Streifen")
	_check(not Rules.beam_hits(Rules.Unit.FOOT, Vector3(-12.0 + Rules.BEAM_FOOT_RADIUS + 0.1, 0, -31), ends[0], ends[1]), "Treffer neben dem Streifen")
	# Zeit genug: Aus der Mitte kommt man zu Fuß mit 0,2 s Reaktion noch heraus
	_check(Rules.BEAM_FOOT_RADIUS / PlayerAvatar.SPEED + PlayerAvatar.SPEED / PlayerAvatar.GROUND_ACCEL / 2.0 + 0.2 < Rules.BEAM_CHARGE, "Ausweichen zu Fuß unmöglich")
	# Beim Laden: Monster steht still und schaut in Strahlrichtung, darf hauen, aber nicht noch einmal laden
	_check(not own.controls_enabled, "Monster läuft beim Laden")
	game._try_attack(Rules.Attack.SWIPE, 0.0, 0.0)
	_check(game.event_counts["angriff"] == 1 and is_equal_approx(own.facing, aim.x), "Hieb beim Laden fehlt oder dreht das Monster weg")
	_check(fx.active(), "Hieb löscht die Ankündigung")
	game._server_attack(1, Rules.Attack.BEAM, 0.0, 0.0)
	_check(game.event_counts["ladung"] == 1, "zweite Ladung beim Laden")
	# Spielzeit messen: kurz vor Schluss noch nichts, danach Treffer am angekündigten Ort
	var began := game._elapsed
	while game._elapsed < began + Rules.BEAM_CHARGE * 0.8:
		await get_tree().process_frame
	if game._elapsed < began + Rules.BEAM_CHARGE:
		_check(game._unit[2] == Rules.Unit.FOOT and game.event_counts["angriff"] == 1, "Strahl trifft zu früh")
	_put(game, 3, Vector3(-17, 0, -30))
	_put(game, 4, Vector3(-12, 0, -31))
	_put(game, 1, stand + Vector3(30, 0, 0)) # das Monster selbst ist egal, die Bahn steht fest
	while game.event_counts["angriff"] == 1 and game._elapsed < began + 3.0:
		await get_tree().process_frame
	_check(game._elapsed - began >= Rules.BEAM_CHARGE - 0.001 and game._elapsed - began < 1.5, "Ladezeit %.2f s" % (game._elapsed - began))
	_check(game._unit[2] == Rules.Unit.DOWN and game._unit[4] == Rules.Unit.DOWN, "Strahl trifft nicht, wer in der Bahn steht")
	_check(game._unit[3] == Rules.Unit.FOOT, "Strahl trifft, wer ausgewichen ist")
	await _frames(3)
	_check(not fx.active() and not fx._wide.visible and not fx._ball.visible, "Ankündigung bleibt stehen")
	_check(own.controls_enabled, "Monster nach dem Schuss gelähmt")
	# In die Luft gezielt: kein Streifen am Boden
	_put(game, 1, stand)
	game._elapsed += 30.0
	game._server_attack(1, Rules.Attack.BEAM, PI, 0.3)
	_check(fx.active() and not fx._wide.visible and not fx._core.visible, "Streifen am Boden, obwohl der Strahl in die Luft geht")
	# Rundenende beim Laden: nichts trifft mehr, nichts bleibt stehen
	game.on_player_left(5)
	hp = game._srv_hp.duplicate()
	game._end(false)
	_check(game._beam_shot.is_empty() and not fx.active(), "Ladung läuft nach dem Ende weiter")
	await _physics(3)
	_check(game.event_counts["angriff"] == 2 and game._srv_hp == hp, "Strahl schießt nach dem Ende")
	await _stop(game)
	# Als Soldat: Warnung nur, wenn man in der Bahn steht
	game = _start(4, 2)
	_park(game, [1, 2])
	_put(game, 2, stand)
	_put(game, 1, Vector3(-12, 0, -30))
	game._elapsed = 10.0
	game._show_message("", 0.0)
	game._server_attack(2, Rules.Attack.BEAM, 0.0, -0.4)
	_check(game._center_label.text == "", "Warnung, obwohl der Strahl woanders hingeht")
	game._elapsed = 40.0
	game._beam_shot = {}
	game._server_attack(2, Rules.Attack.BEAM, aim.x, aim.y)
	_check(game._center_label.text.begins_with("Der Strahl zielt auf dich"), "keine Warnung in der Bahn")
	_check(game._avatars.local_avatar.controls_enabled, "Soldat kann beim Laden nicht laufen")
	await _stop(game)
	_done.append("ladung")


## Bots der Armee laufen aus der Bahn, aber nicht immer und nicht alle zugleich; der Monster-Bot hält vor.
func _test_bot_dodge() -> void:
	var game := _start(4, 2)
	var own := game._avatars.local_avatar
	own.bot = true
	own.bot_brain = game._bot_brain
	own.face_camera = false
	_park(game, [1, 2])
	for vehicle: Dictionary in game._tanks + game._jets + [game._mecha]:
		vehicle["ready"] = false
	var stand := Vector3(-12, 0, -80)
	var aim := Rules.aim_angles(stand + Vector3(0, Rules.MONSTER_HEAD, 0), Vector3(-12, 1, -36))
	var ends := game._beam_ends(stand, aim.x, aim.y) # Kreuzung, zu beiden Seiten frei
	_put(game, 2, stand)
	_put(game, 1, Vector3(-11, 0, -36))
	game._elapsed = 10.0
	seed(7)
	var noticed := 0
	var times: Array[float] = []
	for k in 200:
		game._bot_notice_beam(own, ends[0], ends[1])
		if not game._bot_dodge.is_empty():
			noticed += 1
			times.append(float(game._bot_dodge["from"]) - game._elapsed)
			_check(game._bot_dodge["goal"].x > -11.0, "weicht auf der weiten Seite aus")
	_check(noticed > 110 and noticed < 170, "Bots bemerken den Strahl %d-mal von 200" % noticed)
	_check(times.max() - times.min() > 0.25 and times.min() > 0.05, "alle Bots weichen zugleich aus (%.2f bis %.2f s)" % [times.min(), times.max()])
	_put(game, 1, Vector3(-30, 0, -36))
	await _physics(1)
	for k in 20:
		game._bot_notice_beam(own, ends[0], ends[1])
		_check(game._bot_dodge.is_empty(), "weicht aus, obwohl der Strahl woanders hingeht")
	# Echt laufen: Mit früher Reaktion entkommt er, ohne Bemerken wird er getroffen
	for early: bool in [true, false]:
		_put(game, 1, Vector3(-12.0, 0, -36))
		await _physics(1)
		game._elapsed += 30.0
		game._protect_until.clear()
		game._bot_think = 100.0
		game._bot_goal = own.global_position
		game._server_attack(2, Rules.Attack.BEAM, aim.x, aim.y)
		game._bot_dodge = { "from": game._elapsed + 0.12, "until": game._elapsed + 0.8, "goal": Vector3(-3, 0, -36) } if early else {}
		var shots: int = game.event_counts["angriff"]
		for k in 200:
			await get_tree().physics_frame
			if game.event_counts["angriff"] > shots:
				break
		_check((game._unit[1] == Rules.Unit.FOOT) == early, "Bot %s (bei %s)" % ["entkommt nicht" if early else "wird nicht getroffen", own.global_position.snappedf(0.1)])
	await _stop(game)
	# Monster-Bot: zielt auf fahrende Ziele mit Vorhalt
	game = _start(3, 1)
	_park(game, [1, 2])
	_put(game, 1, Vector3(0, 0, -76))
	game._set_unit_all(2, Rules.Unit.TANK, 80.0, false, Vector3.ZERO)
	game._elapsed = 20.0
	var tank := game._avatars.get_avatar(2)
	tank.global_position = Vector3(10, 0, -30)
	game._bot_seen[2] = [19.5, Vector3(5, 0, -30)] # 10 m/s nach Osten
	var shot := game._bot_beam_aim(Vector3(0, 0, -76))
	var want := Rules.aim_angles(Vector3(0, Rules.MONSTER_HEAD, -76), Vector3(10.0 + 10.0 * Rules.BEAM_CHARGE, 1, -30))
	_check(shot.is_equal_approx(want), "Monster-Bot ohne Vorhalt: %s statt %s" % [shot, want])
	await _stop(game)
	_done.append("bot_ausweichen")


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
	var own := game._avatars.local_avatar
	# Freier Panzer in Reichweite leuchtet grün, das Schild zeigt die Taste
	_put(game, 1, Rules.TANK_SPOTS[0] + Vector3(2, 0, 0))
	await _frames(2)
	var parked: Node3D = game._tank_nodes[0]
	var mesh: MeshInstance3D = parked.find_children("*", "MeshInstance3D", true, false)[0]
	_check(game._board_key == "tank0", "Panzer in Reichweite nicht erkannt (%s)" % game._board_key)
	_check(mesh.material_overlay == TankVehicle.glow_material(), "Panzer leuchtet nicht")
	_check("einsteigen" in (game._parked_labels["tank0"] as Label3D).text, "Schild ohne Hinweis")
	_check("einsteigen" in game._hint_label.text, "kein Hinweis unten")
	_put(game, 1, Rules.TANK_SPOTS[0] + Vector3(0, 0, -12))
	await _frames(2)
	_check(game._board_key == "" and mesh.material_overlay == null, "Leuchten geht nicht aus")
	_put(game, 1, Rules.TANK_SPOTS[0] + Vector3(2, 0, 0))
	game._server_interact(1)
	_check(game._unit[1] == Rules.Unit.TANK and game._tanks[0]["driver"] == 1, "kein Einsteigen")
	_check(game._vehicle_nodes.get(1) is TankVehicle and not game._tank_nodes[0].visible, "Panzer nicht an der Figur")
	_check(not own.is_physics_processing() and own.get_node_or_null(^"TankHull") != null, "Panzer fährt nicht selbst")
	_put(game, 3, Rules.TANK_SPOTS[0])
	game._server_interact(3)
	_check(game._unit[3] == Rules.Unit.FOOT, "zwei in einem Panzer")
	# Fahren: Gas gibt Schwung nach vorn, lenken dreht die Wanne, der Turm folgt dem Ziel für sich
	var tank: TankVehicle = game._vehicle_nodes[1]
	_put(game, 1, Vector3(-60, 0, 86))
	own.facing = -PI / 2.0 # nach Osten
	own.controls_enabled = true
	# Die Wanne dreht im Physikschritt, das Modell im Bild danach: immer beides im Wechsel, auch auf vollem Rechner
	var steps := Engine.max_physics_steps_per_frame
	Engine.max_physics_steps_per_frame = 1
	Input.action_press(&"move_forward")
	await _physics(90)
	_check(own.global_position.x > -60.0 + 4.0 and absf(own.global_position.z - 86.0) < 0.5,
			"Panzer fährt nicht geradeaus (%s)" % own.global_position.snappedf(0.1))
	_check(tank.drive.speed > 5.0, "Panzer nimmt keinen Schwung auf (%.1f)" % tank.drive.speed)
	Input.action_release(&"move_forward")
	Input.action_press(&"move_left")
	await _physics(30)
	Input.action_release(&"move_left")
	_check(own.facing > -PI / 2.0 + 0.3, "Panzer lenkt nicht (%.2f)" % own.facing)
	_check(absf(wrapf(tank.rotation.y - own.facing, -PI, PI)) < 0.01, "Modell dreht nicht mit")
	Engine.max_physics_steps_per_frame = steps
	# Turm und Lage gehen an die anderen (für fremde Panzer)
	_check(game._local_pose(own, Rules.Unit.TANK) == Vector2(tank.drive.turret_yaw, tank.drive.barrel_pitch), "Lage des Turms")
	game._rpc_pose_of(3, 0.7, 0.2)
	_check(game._pose[3].is_equal_approx(Vector2(0.7, 0.2)), "fremde Turmlage nicht übernommen")
	# Lackierung: wählbar, Unsinn wird Standard, bleibt beim Neubau mit Turmlage
	tank.drive.turret_yaw = 0.4
	game._server_tank_skin(1, "wald")
	_check(game._skin_of(1) == "wald" and tank.skin == "wald", "Lackierung nicht gewechselt")
	_check(absf(tank.get_node("Body/Turret").rotation.y - 0.4) < 0.01, "Turm nach dem Umlackieren verdreht")
	game._server_tank_skin(1, "gibtsnicht")
	_check(game._skin_of(1) == "standard", "unbekannte Lackierung angenommen")
	# Panzer trifft stärker
	_put(game, 1, Vector3(0, 0, -30))
	var hp := game._monster_hp
	var aim := Rules.aim_angles(Vector3(0, 2.0, -30), Vector3(0, 8, -76))
	game._server_fire(1, aim.x, aim.y)
	_check(is_equal_approx(game._monster_hp, hp - Rules.UNIT_DAMAGE[Rules.Unit.TANK]), "Kanone trifft nicht")
	_check(game._hp_flash > 0.9, "Lebensbalken blitzt nicht auf")
	var color := game._hp_fill.color
	game._update_hud(0.05)
	_check(game._hp_fill.color != Kaiju.HP_COLOR and game._hp_fill.color.r > color.r * 0.5, "Lebensbalken ändert die Farbe nicht")
	_check(game._hp_trail.size.x > game._hp_fill.size.x, "kein heller Rest für den Schaden")
	# Aussteigen: Panzer bleibt in seiner Richtung stehen, man steht daneben
	own.facing = 1.0
	game._server_interact(1)
	_check(game._unit[1] == Rules.Unit.FOOT and game._tanks[0]["driver"] < 0, "kein Aussteigen")
	_check(game._tanks[0]["pos"].distance_to(Vector3(0, 0, -30)) < 0.5 and game._tank_nodes[0].visible, "Panzer nicht abgestellt")
	_check(is_equal_approx(game._tanks[0]["yaw"], 1.0) and is_equal_approx(game._tank_nodes[0].rotation.y, 1.0), "Panzer verliert seine Richtung")
	_check(own.global_position.distance_to(Vector3(0, 0, -30)) > 2.0, "beim Aussteigen im Panzer stehen geblieben")
	_check(own.is_physics_processing() and own.get_node_or_null(^"TankHull") == null, "nach dem Aussteigen noch Panzer")
	# Kein Schutz durch dauerndes Umsteigen: kurze Sperre, Aussteigen schützt nicht, der Schaden bleibt
	_put(game, 1, Vector3(0, 0, -30))
	game._server_interact(1)
	_check(game._unit[1] == Rules.Unit.FOOT, "sofort wieder eingestiegen")
	_check(not game._protect_until.has(1), "Aussteigen schützt")
	game._elapsed += game.SWITCH_LOCK
	game._server_interact(1)
	_check(game._protect_until.has(1), "Einsteigen schützt nicht")
	game._protect_until.clear()
	game._hurt_unit(1, 10.0)
	game._elapsed += game.SWITCH_LOCK
	game._server_interact(1)
	game._elapsed += game.SWITCH_LOCK
	_put(game, 1, Vector3(0, 0, -30))
	game._server_interact(1)
	_check(is_equal_approx(game._unit_hp[1], Rules.UNIT_HP[Rules.Unit.TANK] - 10.0), "Umsteigen repariert den Panzer")
	# Zerstört: kommt später in der Basis wieder
	_check(game._unit[1] == Rules.Unit.TANK and is_equal_approx(own.facing, 1.0), "Einsteigen in alter Richtung")
	game._protect_until.clear()
	_put(game, 2, Vector3(0, 0, -36))
	for k in 4:
		game._next_attack = [0.0, 0.0, 0.0]
		game._server_attack(2, Rules.Attack.SWIPE, PI, 0.0)
	_check(game._unit[1] == Rules.Unit.DOWN and not game._tanks[0]["ready"], "Panzer hält zu viel aus")
	game._elapsed += Rules.TANK_RESPAWN + 1.0
	game._tick_units(0.1)
	_check(game._tanks[0]["ready"] and game._tanks[0]["pos"] == Rules.TANK_SPOTS[0], "Panzer kommt nicht wieder")
	_check(game._tanks[0]["hp"] == Rules.UNIT_HP[Rules.Unit.TANK], "neuer Panzer ist beschädigt")
	await _stop(game)
	_done.append("panzer")


func _test_jet() -> void:
	# Wer einsteigt, fliegt sein eigenes Flugzeug aus der Kosmetik
	NetworkManager.players[1]["cosmetics"] = { "plane": PLANE_SKIN }
	var game := _start(3, 2)
	_park(game, [1, 2])
	_put(game, 2, Vector3(0, 0, 0)) # auf dem Platz in der Mitte
	_check((game._jet_nodes[0] as Biplane).model == "", "geparktes Flugzeug nicht Standard")
	_put(game, 1, Rules.JET_SPOTS[0] + Vector3(2, 0, 0))
	await _frames(2)
	_check(game._board_key == "jet0", "Flugzeug in Reichweite leuchtet nicht")
	game._server_interact(1)
	_check(game._unit[1] == Rules.Unit.JET and game._jets[0]["driver"] == 1, "kein Flugzeug")
	var plane := game._vehicle_nodes.get(1) as Biplane
	_check(plane != null and plane.model == PLANE_SKIN, "Flugzeug ohne Skin des Spielers")
	var own := game._avatars.local_avatar
	own.controls_enabled = false # ohne Maus: geradeaus
	_check(not own.is_physics_processing() and own.hide_model, "Figur nicht im Flugzeug")
	_check(plane and plane.get_children().filter(func(c: Node) -> bool: return c is StaticBody3D and c.collision_layer != 0).is_empty(),
			"Trefferzonen stören die Häuser")
	var start := own.global_position
	await _physics(40)
	_check(own.global_position.x > start.x + 10.0 and own.global_position.y > start.y + 2.0,
			"Flugzeug hebt nicht ab (%s)" % own.global_position.snappedf(0.1))
	_check(game._unit[1] == Rules.Unit.JET, "beim Start abgestürzt")
	# Raketen suchen das Monster, wenn es vorn ist, sonst nicht
	_put(game, 1, Vector3(0, Rules.JET_Y, 45))
	var hp := game._monster_hp
	game._server_fire(1, 0.0, 0.0)
	_check(game._monster_hp < hp, "Rakete trifft nicht")
	game._elapsed += 1.0
	hp = game._monster_hp
	game._server_fire(1, PI, 0.0)
	_check(game._monster_hp == hp, "Flugzeug trifft nach hinten")
	# Lage geht an die anderen
	var pose := game._local_pose(own, Rules.Unit.JET)
	var euler := game._flight.basis.get_euler()
	_check(pose.is_equal_approx(Vector2(euler.x, euler.z)), "Lage des Flugzeugs")
	# Treibstoff alle: landen, aussteigen
	game._fuel[1] = 0.05
	game._tick_units(0.1)
	_check(game._unit[1] == Rules.Unit.FOOT and own.is_physics_processing() and not own.hide_model, "Flugzeug landet nicht")
	_check(not game._jets[0]["ready"], "Flugzeug sofort wieder bereit")
	game._elapsed += 4.0
	game._tick_units(0.1)
	_check(game._jets[0]["ready"], "Flugzeug kommt nicht wieder")
	# Absturz in ein Haus: Flugzeug kaputt, Pilot erwischt
	_put(game, 1, Rules.JET_SPOTS[0])
	game._server_interact(1)
	own.controls_enabled = false
	var house := _house(game, Vector3.ZERO)
	var box := Rules.building_box(game._city[house])
	own.global_position = box.get_center() + Vector3(0, 0, box.size.z * 0.5 + 8.0)
	game._flight_time = 10.0
	game._protect_until.clear()
	game._flight.basis = Basis() # nach -Z, auf das Haus zu
	await _physics(30)
	_check(game._unit[1] == Rules.Unit.DOWN and not game._jets[0]["ready"], "Flugzeug fliegt durch Häuser")
	_check(Rules.plane_crashes(game._city, game._srv_hp, Vector3(-80, 0.3, 0), Vector3(40, 0, 0)), "Boden zählt nicht")
	_check(Rules.plane_crashes(game._city, game._srv_hp, Vector3(40, 10, 1), Vector3(40, 0, 0)), "Monster zählt nicht")
	_check(not Rules.plane_crashes(game._city, game._srv_hp, Vector3(-80, 30, 0), Vector3(40, 0, 0)), "Absturz in der Luft")
	await _stop(game)
	NetworkManager.players[1]["cosmetics"] = {}
	_done.append("jet")


func _test_mecha() -> void:
	var game := _start(6, 2)
	_park(game, [1, 2])
	_put(game, 2, Vector3(0, 0, -76))
	# Allein einsteigen
	_put(game, 1, Rules.MECHA_PAD + Vector3(3, 0, 0))
	await _frames(2)
	_check(game._board_key == "mecha", "Mecha in Reichweite leuchtet nicht")
	game._server_interact(1)
	_check(game._mecha["driver"] == 1 and game._unit[1] == Rules.Unit.MECHA, "Mecha lässt sich nicht allein entern")
	_check(game._avatars.local_avatar.collision_mask & 4 == 0, "Mecha bleibt an Häusern hängen")
	_put(game, 3, Rules.MECHA_PAD)
	game._server_interact(3)
	_check(game._unit[3] == Rules.Unit.FOOT, "zwei im Mecha")
	# Faustschlag nur aus der Nähe
	_put(game, 1, Vector3(0, 0, -50))
	var hp := game._monster_hp
	game._server_fire(1, PI, 0.0)
	_check(game._monster_hp == hp, "Faust reicht zu weit")
	_put(game, 1, Vector3(0, 0, -64))
	game._elapsed += 2.0
	game._server_fire(1, PI, 0.0)
	_check(is_equal_approx(game._monster_hp, hp - Rules.UNIT_DAMAGE[Rules.Unit.MECHA]), "Faust trifft nicht")
	# Aussteigen: Mecha geht zurück auf die Plattform
	game._server_interact(1)
	_check(game._unit[1] == Rules.Unit.FOOT and game._mecha["driver"] < 0 and not game._mecha["ready"], "kein Aussteigen aus dem Mecha")
	game._elapsed += Rules.MECHA_RETURN + 0.5
	game._tick_units(0.1)
	_check(game._mecha["ready"] and game._mecha_node.visible, "Mecha kommt nicht zurück")
	# Im Haus aussteigen: man landet daneben auf der Straße
	_put(game, 1, Rules.MECHA_PAD + Vector3(0, 0, 2))
	game._server_interact(1)
	_check(game._unit[1] == Rules.Unit.MECHA, "Mecha nach der Rückkehr nicht frei")
	var house := _house(game, Vector3.ZERO)
	var inside: Vector3 = game._city[house]["pos"]
	_put(game, 1, inside)
	game._elapsed += game.SWITCH_LOCK
	game._server_interact(1)
	var out := game._avatars.local_avatar.global_position
	_check(game._unit[1] == Rules.Unit.FOOT and not Rules.inside_building(game._city, game._srv_hp, out, 0.5),
			"im Haus ausgestiegen (%s)" % out.snappedf(0.1))
	game._elapsed += Rules.MECHA_RETURN + 0.5
	game._tick_units(0.1)
	# Kaputt: Pilot raus, Mecha kommt später wieder
	_put(game, 3, Rules.MECHA_PAD)
	game._server_interact(3)
	_check(game._unit[3] == Rules.Unit.MECHA, "zweiter Pilot kommt nicht rein")
	game._protect_until.clear()
	game._hurt_unit(3, 10000.0)
	_check(game._unit[3] == Rules.Unit.DOWN and not game._mecha["ready"], "Mecha nicht kaputt")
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


## Bots im Panzer und im Flugzeug: fahren bzw. fliegen das Monster an und treffen.
func _test_bot_vehicles() -> void:
	for u in [Rules.Unit.TANK, Rules.Unit.JET]:
		var game := _start(3, 2)
		var own := game._avatars.local_avatar
		own.bot = true
		own.bot_brain = game._bot_brain
		own.face_camera = false
		_put(game, 3, Vector3(60, 0, 88))
		_put(game, 2, Vector3(0, 0, -20))
		if u == Rules.Unit.TANK:
			_put(game, 1, Rules.TANK_SPOTS[0])
		else:
			_put(game, 1, Rules.JET_SPOTS[0])
		game._server_interact(1)
		_check(game._unit[1] == u, "Bot steigt nicht ein (%d)" % u)
		var start := own.global_position
		Engine.time_scale = 4.0
		for k in 100:
			await get_tree().create_timer(0.25, true, false, false).timeout
			if game._damage[1] > 0.0 or game._unit[1] != u:
				break
		Engine.time_scale = 1.0
		print("%s-Bot: von %s nach %s, Schaden %.0f" % [Rules.UNIT_NAMES[u], start.snappedf(0.1), own.global_position.snappedf(0.1), game._damage[1]])
		_check(game._damage[1] > 0.0, "%s-Bot trifft nicht (bei %s, Einheit %d)" % [Rules.UNIT_NAMES[u], own.global_position.snappedf(0.1), game._unit[1]])
		await _stop(game)
	_done.append("bot_fahrzeuge")


func _test_twelve() -> void:
	var game := _start(PLAYERS, 7)
	await _physics(3)
	_check(game._army.size() == 11 and game._tanks.size() == 3, "12 Spieler: Armee oder Panzer")
	var spots := {}
	for id in game.players:
		spots[game._avatars.get_avatar(id).global_position.snappedf(0.1)] = true
	_check(spots.size() == PLAYERS, "12 Spieler: Startplätze doppelt")
	# Lebensbalken mit den höchsten Werten: voll, halb und Text passt in den Balken
	game._update_hud(0.0)
	_check(game._hp_label.text == "Monster: 6700 / 6700" and is_equal_approx(game._hp_fill.size.x, 480.0), "12 Spieler: voller Lebensbalken")
	game._monster_hp = game._monster_max / 2.0
	game._update_hud(0.0)
	_check(game._hp_label.text == "Monster: 3350 / 6700" and is_equal_approx(game._hp_fill.size.x, 240.0), "12 Spieler: halber Lebensbalken")
	_check(game._hp_label.get_minimum_size().x <= 480.0, "12 Spieler: Lebenspunkte breiter als der Balken")
	await _stop(game)
	_done.append("zwoelf")
