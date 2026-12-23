extends Node
## Test des Minispiels „U-Boot im Dunkeln“ ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/uboot_sonar_test.tscn
## Endet mit 0 (alles gut) oder 1. Geprüft: Anmeldung, Becken und Felsen (gleich je Saat, nie auf
## Start- und Wiederauftauch-Plätzen), Startplätze für 1–12, Fahrphysik und Kollision, Sonar (Welle
## deckt erst auf, wenn sie ankommt; nicht hinter Felsen, nicht über die Reichweite), Ping im Spiel
## (Echo beim Pinger, Abklingzeit, Ping verrät den Pinger bei den anderen), Torpedo (Treffer,
## Versenken, Wiederauftauchen mit Schutz, Fels fängt ihn ab), Rundenende und Platzierung,
## Verlassen, Zeitablauf, Klänge aus Code und der Bot (schießt auf einen Kontakt vor dem Bug).

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/uboot_sonar/uboot_sonar.tscn")
const Game := preload("res://minigames/uboot_sonar/uboot_sonar.gd")
const Rules := preload("res://minigames/uboot_sonar/sonar_rules.gd")
const Sounds := preload("res://minigames/uboot_sonar/sonar_sounds.gd")
const Look := preload("res://minigames/uboot_sonar/sonar_look.gd")

var _failed := 0
var _checks := 0
var _done: Array[String] = []
var _ranking: Array = []


func _ready() -> void:
	# Host ohne Netzwerk: Spieler 1 ist man selbst.
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in range(1, 13):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 10000.0
	GameManager._phase_end_msec = Time.get_ticks_msec() + 3600000 # sonst fehlt dem Schlussbild die Zeit
	await _frames(2)
	_test_info()
	_test_arena()
	_test_motion()
	_test_rock_hitbox()
	_test_sonar_rules()
	_test_torpedo_rules()
	_test_sounds()
	await _test_ping()
	await _test_torpedo()
	await _test_rock_blocks_torpedo()
	await _test_round_end()
	await _test_leaving()
	await _test_bot()
	_check(_done.size() == 13, "nicht bis zum Ende gekommen: %s" % [_done])
	print("uboot_sonar_test: %d Prüfungen, %d Fehler" % [_checks, _failed])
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


func _start(count: int) -> Game:
	_ranking = []
	var game: Game = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	game.info = MinigameRegistry.get_info("uboot_sonar")
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void: _ranking = ranking)
	game.setup(game.players, [])
	game.start()
	return game


func _stop(game: Game) -> void:
	game.queue_free()
	await _frames(2)


## Boot an eine Stelle setzen (Server rechnet direkt mit pos), still und mit Blickrichtung.
func _put(game: Game, id: int, pos: Vector3, yaw := 0.0) -> void:
	var sub: Dictionary = game._subs[id]
	sub["pos"] = pos
	sub["yaw"] = yaw
	sub["speed"] = 0.0
	sub["throttle"] = 0.0
	sub["rudder"] = 0.0
	sub["shown_pos"] = pos
	sub["shown_yaw"] = yaw


## Eine Stelle für Tests, die freies Wasser brauchen: Die Strecken von dort near Meter nach vorn (-Z)
## und nach rechts (+X) halten Abstand zu allen Felsen und zum Rand (auch im kleinen Becken).
func _free_spot(game: Game, near: float) -> Vector3:
	for ring in 14:
		for k in 24:
			var angle := TAU * k / 24.0
			var pos := Vector3(sin(angle), 0, cos(angle)) * (ring * 2.5)
			var ok := true
			for step in int(near) + 1:
				for point: Vector3 in [pos + Vector3(0, 0, -step), pos + Vector3(step, 0, 0)]:
					if Rules.flat(point).length() > game._arena - 5.0:
						ok = false
					for rock: Array in game._rocks:
						if ok and Rules.flat(point).distance_to(Rules.flat(rock[0])) < float(rock[1]) + 4.0:
							ok = false
			if ok:
				return pos
	return Vector3.INF


# --- Regeln --------------------------------------------------------------------------

func _test_info() -> void:
	var info := MinigameRegistry.get_info("uboot_sonar")
	_check(info != null, "nicht angemeldet")
	if info:
		_check(info.supports_solo and not info.supports_teams, "nur solo")
		_check(info.min_players == 2 and info.max_players == 12, "2 bis 12 Spieler")
		_check(info.description.length() < 200, "Beschreibung zu lang")
		_check(info.get_preview() != null, "Menübild fehlt (assets/modi/uboot_sonar.webp)")
		_check(info.title == "U-Boot im Dunkeln", "Titel: " + info.title)
		_check(info.max_duration > Game.ROUND_TIME + Game.END_TIME, "Zeitlimit des Frameworks zu kurz")
	_done.append("info")


func _test_arena() -> void:
	var last_arena := 0.0
	var last_rocks := 0
	for count in range(1, 13):
		var arena := Rules.arena_radius(count)
		# Becken wächst mit der Spielerzahl, die Fläche je Spieler bleibt ähnlich
		_check(arena >= last_arena and (count < 3 or arena > last_arena), "Becken wächst nicht (%d Spieler)" % count)
		last_arena = arena
		var per_player := PI * arena * arena / maxi(2, count)
		_check(per_player > 900.0 and per_player < 1600.0, "%d Spieler: %d m² je Spieler" % [count, int(per_player)])
		var spawns := Rules.spawn_points(count, arena)
		_check(spawns.size() == count, "%d Startplätze" % count)
		if count == 2:
			# Zu zweit erreicht ein Ping vom Startplatz das andere Boot
			_check((spawns[0][0] as Vector3).distance_to(spawns[1][0]) < Rules.PING_RANGE, "Zu zweit zu weit auseinander")
		var rocks := Rules.make_rocks(4242 + count, count, arena)
		_check(rocks.size() == Rules.rock_count(arena), "%d Spieler: nur %d von %d Felsen" % [count, rocks.size(), Rules.rock_count(arena)])
		_check(rocks.size() >= last_rocks, "Weniger Felsen bei mehr Spielern (%d)" % count)
		last_rocks = rocks.size()
		_check(Rules.make_rocks(4242 + count, count, arena) == rocks, "Felsen hängen nicht nur an der Saat")
		_check(Rules.make_rocks(4243 + count, count, arena) != rocks, "Andere Saat, gleiche Felsen")
		# Mit vielen Saaten: alle Felsen gesetzt, keiner auf einem Start- oder Wiederauftauch-Platz
		for seed_value in range(100, 140):
			var some := Rules.make_rocks(seed_value * 7919, count, arena)
			_check(some.size() == Rules.rock_count(arena), "Saat %d, %d Spieler: nur %d Felsen" % [seed_value, count, some.size()])
			for place: Array in spawns + Rules.spawn_points(maxi(count, 6), arena):
				for rock: Array in some:
					_check((place[0] as Vector3).distance_to(rock[0]) > Rules.rock_radius(rock) + Rules.HALF_LENGTH + Rules.HULL_RADIUS + 2.0,
						"Saat %d: Fels zu nah an einem Startplatz (%d Spieler)" % [seed_value, count])
		var places: Array = spawns + Rules.spawn_points(maxi(count, 6), arena)
		for i in spawns.size():
			var pos: Vector3 = spawns[i][0]
			_check(Rules.flat(pos).length() < arena - 3.0, "Startplatz %d außerhalb" % i)
			# Bug zeigt zur Mitte
			_check(absf(Rules.turn_to(pos, spawns[i][1], Vector3.ZERO)) < 0.01, "Startplatz %d schaut nicht zur Mitte" % i)
			for j in i:
				_check(pos.distance_to(spawns[j][0]) > 8.0, "Startplätze %d und %d zu nah (%d Spieler)" % [j, i, count])
		for place: Array in places:
			for rock: Array in rocks:
				_check((place[0] as Vector3).distance_to(rock[0]) > float(rock[1]) + 3.0, "Fels auf einem Startplatz (%d Spieler)" % count)
		for rock: Array in rocks:
			_check(Rules.flat(rock[0]).length() + float(rock[1]) < arena - 2.0, "Fels ragt aus dem Becken")
	_done.append("arena")


func _test_motion() -> void:
	var sub := { "pos": Vector3.ZERO, "yaw": 0.0, "speed": 0.0 }
	for i in 120:
		Rules.step(sub, 1.0, 0.0, 1.0 / 60.0)
	_check(is_equal_approx(float(sub["speed"]), Rules.MAX_SPEED) and (sub["pos"] as Vector3).z < -5.0, "fährt nicht nach vorn: %s" % [sub])
	# rückwärts: gleiche Richtung wie hinten, aber nur mit REVERSE_SHARE des Höchsttempos
	var back := { "pos": Vector3.ZERO, "yaw": 0.0, "speed": 0.0 }
	for i in 120:
		Rules.step(back, -1.0, 0.0, 1.0 / 60.0)
	_check(is_equal_approx(float(back["speed"]), -Rules.MAX_SPEED * Rules.REVERSE_SHARE) and (back["pos"] as Vector3).z > 4.0, "fährt nicht rückwärts: %s" % [back])
	_check(is_equal_approx(Rules.PING_COOLDOWN, 4.5), "Sonar-Abklingzeit nicht 4,5 s")
	Rules.step(sub, 1.0, 1.0, 0.1)
	_check(float(sub["yaw"]) < 0.0, "Ruder rechts dreht nicht nach rechts")
	# Fels und Rand schieben hinaus, Boote einander
	var rock := [Vector3(10, 0, 0), 2.0]
	var a := { "pos": Vector3(10.5, 0, 0), "yaw": 0.0, "speed": 5.0 }
	var b := { "pos": Vector3(0, 0, 49.5), "yaw": 0.0, "speed": 5.0 }
	var c := { "pos": Vector3(-10, 0, 0), "yaw": 0.0, "speed": 0.0 }
	var d := { "pos": Vector3(-10.5, 0, 0), "yaw": 0.0, "speed": 0.0 }
	Rules.resolve([a, b, c, d], [rock], 40.0)
	_check(Rules.hull_distance(a["pos"], a["yaw"], rock[0]) >= Rules.rock_radius(rock) + Rules.HULL_RADIUS - 0.001, "steckt im Fels")
	_check(Rules.flat(b["pos"]).length() < 40.0, "außerhalb des Beckens")
	_check((c["pos"] as Vector3).distance_to(d["pos"]) > 2.0, "Boote stecken ineinander")
	_done.append("motion")


func _test_sonar_rules() -> void:
	var origin := Vector3.ZERO
	var target := Vector3(0, 0, -15)
	var arrive := 15.0 / Rules.PING_SPEED
	_check(not Rules.ping_reveals(origin, target, arrive - 0.05, []), "Welle deckt auf, bevor sie ankommt")
	_check(Rules.ping_reveals(origin, target, arrive + 0.01, []), "Welle deckt nicht auf")
	var far := Vector3(0, 0, -(Rules.PING_RANGE + 2.0))
	_check(not Rules.ping_reveals(origin, far, 10.0, []), "über die Reichweite hinaus aufgedeckt")
	var rock := [Vector3(0, 0, -7), 2.0]
	_check(not Rules.ping_reveals(origin, target, 10.0, [rock]), "durch einen Fels hindurch aufgedeckt")
	_check(Rules.ping_reveals(origin, Vector3(8, 0, -15), 10.0, [rock]), "Fels verdeckt auch daneben")
	_check(Rules.ping_reveals_rock(origin, rock, 5.0 / Rules.PING_SPEED + 0.01), "Fels zeigt sich nicht")
	_check(not Rules.ping_reveals_rock(origin, rock, 4.0 / Rules.PING_SPEED), "Fels zeigt sich zu früh")
	_done.append("sonar_rules")


func _test_torpedo_rules() -> void:
	_check(Rules.hits_sub(Vector3.ZERO, 0.0, Vector3(0, 0, -2.0)), "Bug wird nicht getroffen")
	_check(Rules.hits_sub(Vector3.ZERO, 0.0, Vector3(1.0, 0, 0)), "Flanke wird nicht getroffen")
	_check(not Rules.hits_sub(Vector3.ZERO, 0.0, Vector3(1.6, 0, 0)), "Treffer daneben")
	_check(Rules.hits_sub(Vector3.ZERO, PI / 2.0, Vector3(-2.0, 0, 0)), "gedrehtes Boot nicht getroffen")
	var torpedo := { "pos": Rules.torpedo_start(Vector3.ZERO, 0.0), "yaw": 0.0, "age": 0.0 }
	_check(not Rules.hits_sub(Vector3.ZERO, 0.0, torpedo["pos"]), "eigener Torpedo trifft beim Abschuss")
	Rules.torpedo_step(torpedo, 0.5)
	_check(is_equal_approx((torpedo["pos"] as Vector3).z, -Rules.TORPEDO_OFFSET - Rules.TORPEDO_SPEED * 0.5), "Torpedo fliegt falsch")
	_check(Rules.hits_rock(Vector3(10, 0, 0.8), [[Vector3(10, 0, 0), 1.4]]), "Fels fängt nicht")
	_check(not Rules.hits_rock(Vector3(10, 0, 1.5), [[Vector3(10, 0, 0), 1.4]]), "Fels fängt neben dem Sichtbaren")
	var s := Rules.score(2, 5)
	_check(s > Rules.score(1, 0) and Rules.score(1, 0) > Rules.score(1, 1), "Wertung: Versenkte, dann weniger versenkt worden")
	_done.append("torpedo_rules")


func _test_sounds() -> void:
	var sounds := Sounds.new()
	for stream: AudioStreamWAV in [sounds.ping(), sounds.echo(), sounds.hum(), sounds.whirr()]:
		_check(stream.get_length() > 0.1, "Klang zu kurz")
		var peak := Sounds.peak(stream)
		_check(peak > 0.3 and peak <= 1.0, "Klang stumm oder übersteuert (%.2f)" % peak)
	_check(sounds.ping().get_length() > 1.0, "Ping ohne Nachhall")
	_check(sounds.hum().loop_mode == AudioStreamWAV.LOOP_FORWARD and sounds.ping().loop_mode == AudioStreamWAV.LOOP_DISABLED, "Schleifen falsch")
	_check(sounds.ping() == sounds.ping(), "Ping wird jedes Mal neu gerechnet")
	_done.append("sounds")


# --- Ablauf -----------------------------------------------------------------------------

## Ping: Die Welle findet das Boot erst, wenn sie ankommt (versenkte nicht); Abklingzeit; fremder Ping
## verrät den Pinger.
func _test_ping() -> void:
	var game := _start(3)
	await _physics(2)
	var spot := _free_spot(game, 16.0)
	_check(spot.is_finite(), "kein freies Wasser gefunden")
	_put(game, 1, spot)
	_put(game, 2, spot + Vector3(0, 0, -12)) # 12 m voraus, kein Fels dazwischen
	# Versenkte Boote antworten nicht
	game._subs[3]["alive"] = false
	game._subs[3]["respawn"] = 999.0
	game._update_visuals(0.0)
	var root2: Node3D = game._subs[2]["look"]["root"]
	_check(not root2.visible, "fremdes Boot ohne Ping sichtbar")
	# Das Licht fürs eigene Boot trifft kein fremdes, Lampen und Kegel sind bei fremden aus
	var look2: Dictionary = game._subs[2]["look"]
	_check(not (look2["lights"] as Node3D).visible and not (look2["windows"] as Node3D).visible, "fremdes Boot leuchtet im Dunkeln")
	_check((look2["meshes"] as Array).all(func(m: VisualInstance3D) -> bool: return m.layers == 1), "fremdes Boot liegt im Licht des eigenen")
	_check(game._subs[1]["look"]["own"] and not (game._subs[1]["look"]["meshes"] as Array).is_empty(), "eigenes Boot ohne eigenes Licht")
	# Ganz nah ist es wie immer zu sehen, aber dunkel
	_put(game, 2, spot + Vector3(0, 0, -7))
	game._update_visuals(0.0)
	_check(root2.visible and not (look2["windows"] as Node3D).visible, "nahes Boot leuchtet, obwohl es sich nicht verraten hat")
	_put(game, 2, spot + Vector3(0, 0, -12))
	_check(game._server_ping(1), "Ping wird nicht angenommen")
	_check(not game._server_ping(1), "Ping ohne Abklingzeit")
	_check(game._waves.size() == 1, "keine Welle")
	_check(game._echoes.is_empty(), "Echo sofort da")
	await get_tree().create_timer(12.0 / Rules.PING_SPEED + 0.25).timeout
	var found: Array = game._echoes.map(func(e: Dictionary) -> int: return e["id"])
	_check(found == [2], "Echos nach dem Ping: %s" % [found])
	if not game._echoes.is_empty():
		_check((game._echoes[0]["pos"] as Vector3).distance_to(spot + Vector3(0, 0, -12)) < 0.5, "Echo an falscher Stelle")
	_check(not game._seen.has(1), "eigener Ping verrät einen sich selbst")
	# Ein anderer pingt: Er ist für mich zu sehen
	_check(game._server_ping(2), "Ping von Spieler 2")
	game._update_visuals(0.0)
	_check(game._seen.has(2) and root2.visible, "Ping verrät den Pinger nicht")
	# Den Grund tastet nur die eigene Welle ab: Der Ping eines anderen zeigt mir keine Felsen
	_check(Vector2(game._ground.get_shader_parameter(&"scan_at")).distance_to(Vector2(spot.x, spot.z)) < 0.01, "fremder Ping tastet meinen Grund ab")
	_check(game._waves[-1]["owner"] == 2 and (game._waves[-1]["node"].material_override as ShaderMaterial).get_shader_parameter(&"trail") == 0.0, "fremde Welle mit Schleier")
	# Nach der Abklingzeit geht es wieder
	game._sim_time += Rules.PING_COOLDOWN
	_check(game._server_ping(1), "Ping nach der Abklingzeit")
	_check(game.event_counts["ping"] == 3, "Ping-Zähler: %d" % game.event_counts["ping"])
	await _stop(game)
	_done.append("ping")


## Torpedo: zwei Treffer versenken, der Schütze bekommt den Punkt, das Boot taucht wieder auf.
func _test_torpedo() -> void:
	var game := _start(2)
	await _physics(2)
	var spot := _free_spot(game, 14.0)
	_check(spot.is_finite(), "kein freies Wasser gefunden")
	_put(game, 1, spot, 0.0)
	_put(game, 2, spot + Vector3(0, 0, -9), PI / 2.0)
	_check(game._server_fire(1), "Torpedo nicht abgefeuert")
	_check(not game._server_fire(1), "Torpedo ohne Abklingzeit")
	_check(game._torpedoes.size() == 1, "kein Torpedo unterwegs")
	await _physics(40)
	_check(game._torpedoes.is_empty(), "Torpedo fliegt durch")
	_check(int(game._subs[2]["hp"]) == Rules.MAX_HP - 1, "Treffer zieht nichts ab: %s" % game._subs[2]["hp"])
	_check(game._seen.has(2), "Treffer zeigt das Ziel nicht")
	game._sim_time += Rules.TORPEDO_COOLDOWN
	_put(game, 1, spot, 0.0)
	_put(game, 2, spot + Vector3(0, 0, -9), PI / 2.0)
	_check(game._server_fire(1), "zweiter Torpedo")
	await _physics(40)
	var sub2: Dictionary = game._subs[2]
	_check(not sub2["alive"] and int(sub2["deaths"]) == 1, "nicht versenkt: %s" % [sub2])
	_check(int(game._subs[1]["kills"]) == 1, "Schütze bekommt den Punkt nicht")
	_check(not game._server_fire(2) and not game._server_ping(2), "Versenkter kann noch schießen/pingen")
	await get_tree().create_timer(Rules.RESPAWN_TIME + 0.3).timeout
	_check(sub2["alive"] and int(sub2["hp"]) == Rules.MAX_HP and float(sub2["shield"]) > 0.0, "taucht nicht wieder auf: %s" % [sub2])
	_check((sub2["pos"] as Vector3).distance_to(game._subs[1]["pos"]) > 15.0, "taucht direkt neben dem Gegner auf")
	# Schutz nach dem Auftauchen: Torpedo läuft durch
	game._sim_time += Rules.TORPEDO_COOLDOWN
	_put(game, 1, spot, 0.0)
	_put(game, 2, spot + Vector3(0, 0, -9), PI / 2.0)
	sub2["shield"] = 5.0
	game._server_fire(1)
	await _physics(30)
	_check(int(sub2["hp"]) == Rules.MAX_HP, "Schutz wirkt nicht")
	await _stop(game)
	_done.append("torpedo")


func _test_rock_blocks_torpedo() -> void:
	var game := _start(2)
	await _physics(2)
	var rock: Array = game._rocks[0]
	var center: Vector3 = rock[0]
	var radius: float = rock[1]
	# Schütze vor dem Fels, Ziel dahinter
	_put(game, 1, center + Vector3(0, 0, radius + 5.0), 0.0)
	_put(game, 2, center + Vector3(0, 0, -radius - 4.0), 0.0)
	game._server_fire(1)
	await _physics(60)
	_check(game._torpedoes.is_empty(), "Torpedo im Fels nicht weg")
	_check(int(game._subs[2]["hp"]) == Rules.MAX_HP, "Torpedo durch den Fels hindurch")
	await _stop(game)
	_done.append("rock")


## Felsen (Meldung Niklas: man bleibt hängen, ohne den Stein zu berühren): Der feste Kern liegt
## in Tauchtiefe überall innerhalb des sichtbaren Felsens, wächst mit dem Radius, der ganze Rumpf
## (auch der Bug) prallt ab, und streifend gleitet man am Fels entlang statt kleben zu bleiben.
func _test_rock_hitbox() -> void:
	var worst := INF
	var mean_visible := 0.0
	for seed_value: int in [777, 4243, 90210]:
		var arena := Rules.arena_radius(12)
		var rocks := Rules.make_rocks(seed_value, 12, arena)
		var margin := _rock_margins(rocks, arena, seed_value)
		worst = minf(worst, margin[0])
		mean_visible = maxf(mean_visible, margin[1])
	print("uboot_sonar_test: Fels-Kern schmalste Stelle %.2f m innerhalb, im Mittel bis %.2f r sichtbar" % [worst, mean_visible])
	_check(worst >= 0.0, "Fels-Kern ragt aus dem sichtbaren Fels")
	# nicht zu nachsichtig: im Mittel deckt der Kern den Großteil des Felsens ab
	_check(mean_visible - Rules.ROCK_SOLID_SHARE < 0.25, "Fels-Kern viel kleiner als sichtbar")
	_check(is_equal_approx(Rules.rock_radius([Vector3.ZERO, 3.0]), 2.0 * Rules.rock_radius([Vector3.ZERO, 1.5])), "Kern wächst nicht mit dem Fels")
	var rock := [Vector3(0, 0, -6), 2.0]
	# Frontal: Bug stößt an, kommt aber nicht in den Fels
	var head := { "pos": Vector3.ZERO, "yaw": 0.0, "speed": 0.0 }
	for k in 180:
		Rules.step(head, 1.0, 0.0, 1.0 / 60.0)
		Rules.resolve([head], [rock], 40.0)
	_check(Rules.hull_distance(head["pos"], head["yaw"], rock[0]) >= Rules.rock_radius(rock) + Rules.HULL_RADIUS - 0.01, "Bug steckt im Fels")
	_check(absf(float(head["speed"])) < 0.5, "frontal am Fels nicht gestoppt: %s" % [head])
	# Streifend (Kurs knapp am Fels vorbei): gleitet daran vorbei, ohne stecken zu bleiben
	var graze := { "pos": Vector3(1.5, 0, 0), "yaw": 0.0, "speed": Rules.MAX_SPEED }
	var touched := false
	for k in 180:
		Rules.step(graze, 1.0, 0.0, 1.0 / 60.0)
		var before: Vector3 = graze["pos"]
		Rules.resolve([graze], [rock], 40.0)
		touched = touched or not (graze["pos"] as Vector3).is_equal_approx(before)
	_check(touched, "streifendes Boot berührt den Fels gar nicht")
	_check((graze["pos"] as Vector3).z < -14.0, "bleibt am Fels hängen: %s" % [graze])
	_done.append("rock_hitbox")


## Felsen bauen wie im Spiel und je Fels in Tauchtiefe messen. Ergebnis: [kleinster Abstand Kern zum
## sichtbaren Rand (m, negativ = Kern ragt heraus), mittlere sichtbare Breite als Anteil des Radius].
func _rock_margins(rocks: Array, arena: float, seed_value: int) -> Array:
	var root := Node3D.new()
	add_child(root)
	Look.build_world(root, arena, rocks, seed_value)
	var bodies: Array = []
	for child in root.get_children():
		if child.name.begins_with("Fels"):
			bodies.append(child)
	_check(bodies.size() == rocks.size(), "Felsen nicht gefunden: %d statt %d" % [bodies.size(), rocks.size()])
	var worst := INF
	var mean_sum := 0.0
	for i in mini(bodies.size(), rocks.size()):
		var rock: Array = rocks[i]
		var points := _cut_at_depth(bodies[i], 0.0)
		# Sichtbare Breite je Richtung (Stützfunktion des Schnitts in Tauchtiefe)
		var narrowest := INF
		for step in 72:
			var dir := Vector2.from_angle(TAU * step / 72.0)
			var reach := -INF
			for p: Vector2 in points:
				reach = maxf(reach, (p - Rules.flat(rock[0])).dot(dir))
			narrowest = minf(narrowest, reach)
			mean_sum += reach / float(rock[1]) / 72.0
		worst = minf(worst, narrowest - Rules.rock_radius(rock))
		_check(Rules.rock_radius(rock) <= narrowest, "Fels %d: Kern %.2f größer als sichtbar (%.2f)" % [i, Rules.rock_radius(rock), narrowest])
	root.free()
	return [worst, mean_sum / maxf(1.0, rocks.size())]


## Punkte, an denen die Brocken eines Felsens die Höhe y schneiden (Kanten der Dreiecke, flach).
func _cut_at_depth(body: Node3D, y: float) -> Array:
	var points: Array = []
	for part in [body.get_child(0)]: # der Fels selbst, ohne die etwas größere Echo-Hülle
		var xf := body.transform * (part as MeshInstance3D).transform
		var faces := (part as MeshInstance3D).mesh.get_faces()
		for t in range(0, faces.size(), 3):
			for e in 3:
				var a: Vector3 = xf * faces[t + e]
				var b: Vector3 = xf * faces[t + (e + 1) % 3]
				if (a.y - y) * (b.y - y) <= 0.0 and absf(a.y - b.y) > 0.0001:
					points.append(Rules.flat(a.lerp(b, (y - a.y) / (b.y - a.y))))
	return points


## Rundenende: Wer am meisten versenkt hat, gewinnt; Gleichstand entscheidet, wer seltener sank.
func _test_round_end() -> void:
	var game := _start(4)
	await _physics(2)
	game._subs[1]["kills"] = 3
	game._subs[2]["kills"] = 1
	game._subs[2]["deaths"] = 1
	game._subs[3]["kills"] = 1
	game._subs[3]["deaths"] = 2
	game._subs[4]["deaths"] = 2
	game._timer = 0.0
	await _frames(2)
	_check(game._state == Game.State.END, "Zeit um, aber kein Ende")
	await get_tree().create_timer(Game.END_TIME + 0.3).timeout
	_check(_ranking.is_empty() and game._finale.is_running(), "kein Schlussbild vor der Tafel")
	_check(game._surface.visible and not game._terrain.visible, "Boote sind nicht aufgetaucht")
	_check((game._subs[1]["look"]["root"] as Node3D).get_parent() == game._surface, "Sieger liegt nicht an der Oberfläche")
	game.force_finish()
	_check(_ranking == [[1], [2], [3], [4]], "Rangliste: %s" % [_ranking])
	_check(game._state == Game.State.DONE, "nicht fertig")
	await _stop(game)
	# Gleicher Stand: gemeinsamer Platz
	game = _start(3)
	game._subs[1]["kills"] = 1
	game._subs[2]["kills"] = 1
	game.force_finish()
	_check(_ranking.size() == 2 and _ranking[0].size() == 2 and _ranking[1] == [3], "Gleichstand: %s" % [_ranking])
	await _stop(game)
	_done.append("round_end")


func _test_leaving() -> void:
	var game := _start(3)
	game.on_player_left(2)
	_check(game._state == Game.State.FIGHT and game._subs[2]["left"], "Verlassen eines von dreien")
	_check(not game._server_fire(2), "wer weg ist, schießt")
	game.on_player_left(3)
	game.force_finish()
	_check(game._state == Game.State.DONE and not _ranking.is_empty(), "nur noch einer da, Spiel endet nicht")
	await _stop(game)
	_done.append("leaving")


## Der Bot dreht zum Kontakt und schießt, wenn der Bug zeigt; ohne Kontakt pingt er.
func _test_bot() -> void:
	var game := _start(2)
	await _physics(2)
	game._bot = true
	var spot := _free_spot(game, 16.0)
	_check(spot.is_finite(), "kein freies Wasser gefunden")
	_put(game, 1, spot, 0.0)
	_put(game, 2, spot + Vector3(0, 0, -14), 0.0)
	game._bot_think = 0.0
	game._bot_tick(0.016)
	_check(game.event_counts["ping"] == 1, "Bot pingt nicht, obwohl er nichts weiß")
	game._bot_note(2, spot + Vector3(0, 0, -14))
	game._bot_think = 0.0
	var helm: Vector2 = game._bot_tick(0.016)
	_check(game.event_counts["torpedo"] == 1, "Bot schießt nicht auf den Kontakt vor dem Bug")
	_check(absf(helm.y) < 0.2, "Bot dreht weg vom Ziel: %s" % helm)
	# Kontakt rechts: Ruder nach rechts
	game._bot_note(2, spot + Vector3(14, 0, 0))
	helm = game._bot_tick(0.016)
	_check(helm.y > 0.5, "Bot dreht nicht nach rechts zum Kontakt: %s" % helm)
	# Fels direkt voraus: Bot weicht aus
	var rock: Array = game._rocks[0]
	_put(game, 1, (rock[0] as Vector3) + Vector3(0, 0, float(rock[1]) + 4.0), 0.0)
	_check(game._bot_avoid(game._subs[1]["pos"], 0.0) != 0.0, "Bot fährt auf den Fels")
	await _stop(game)
	_done.append("bot")
