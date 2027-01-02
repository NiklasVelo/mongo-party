extends Node
## Test der Sumo-Mutation „Schneebälle“ ohne Fenster (als Szene, weil das Spiel die Autoloads
## braucht):
##   godot --headless --path . res://tools/sumo_schnee_test.tscn
## Endet mit 0 (alles gut) oder 1. Der Weg über das echte Netz: tools/sumo_schnee_lauf.sh

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ModeSettings := preload("res://core/mode_settings.gd")
const GameScene := preload("res://minigames/sumo_ring/sumo_ring.tscn")
const Sumo := preload("res://minigames/sumo_ring/sumo_ring.gd")
const Snowballs := preload("res://minigames/sumo_ring/snowballs.gd")
const KEY := "sumo_ring/schneebaelle"
const PLAYERS := 12

var _failed := 0
var _checks := 0
var _done: Array[String] = []
var _frame_ends: Array[int] = [0, 0] # wann die letzten beiden Bilder fertig waren (ms), das neueste hinten


func _ready() -> void:
	# Host ohne Netzwerk: Meldungen landen direkt beim „Server“
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in range(1, PLAYERS + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 10000.0
	process_priority = 1000 # nach dem Spiel, für _frame_ends
	await _frames(2)
	_test_info()
	await _test_without()
	await _test_hit_and_miss()
	await _test_server_checks()
	await _test_server_hang()
	await _test_density()
	await _test_same_everywhere()
	await _test_cleanup()
	# Ein Skriptfehler bricht nur die eine Funktion ab, das darf nicht als bestanden gelten
	_check(_done.size() == 8, "nicht bis zum Ende gekommen: %s" % [_done])
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _process(_delta: float) -> void:
	_frame_ends = [_frame_ends[1], Time.get_ticks_msec()]


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Runde, in der von selbst nichts fällt.
func _start(mutation: String, count := 4) -> Sumo:
	var game: Sumo = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	game.info = MinigameRegistry.get_info("sumo_ring")
	game.mutation = mutation
	add_child(game)
	game.setup(game.players, [])
	game._start_round()
	game._begin_fight()
	game._snow_wait = 10000.0
	game._shrink_timer = 10000.0
	game._timer = 10000.0
	return game


## Eigene Figur ruhig hinstellen.
func _put(game: Sumo, pos: Vector3) -> PlayerAvatar:
	var own := game._avatars.local_avatar
	own.teleport(pos, 0.0)
	await _wait(0.3)
	own.velocity = Vector3.ZERO
	return own


## Wirft einen Ball und wartet bis kurz nach dem Einschlag. Ergebnis: waagerechter Stoß.
func _drop(game: Sumo, pos: Vector3, radius := Sumo.SNOW_RADIUS) -> Vector3:
	game._last_snow.clear()
	var own := game._avatars.local_avatar
	var before := own.global_position
	game._throw_snowball(pos, radius, Vector3(3, 0, 0))
	await _wait(Snowballs.FALL_TIME - 0.15)
	_check(own.global_position.distance_to(before) < 0.1, "schon vor dem Einschlag bewegt")
	var strongest := Vector3.ZERO
	for i in 40:
		await get_tree().physics_frame
		var flat := Vector3(own.velocity.x, 0, own.velocity.z)
		if flat.length() > strongest.length():
			strongest = flat
	return strongest


func _test_info() -> void:
	var info := MinigameRegistry.get_info("sumo_ring")
	var mutation := info.get_mutation("schneebaelle")
	_check(mutation != null and mutation.chance == 20 and mutation.title == "Schneebälle", "nicht mit 20 % angemeldet")
	_check(info.get_preview("schneebaelle") != null, "kein Bild im Menü")
	var settings := ModeSettings.defaults()
	_check(ModeSettings.roll_mutation(settings, info, 2, 0.19) == mutation, "kommt nicht vor")
	_check(ModeSettings.roll_mutation(settings, info, 2, 0.21) == null, "kommt zu oft vor")
	settings["off"].append(KEY)
	_check(ModeSettings.roll_mutation(settings, info, 2, 0.0) == null, "ausgeschaltet, kommt trotzdem vor")
	_check(ModeSettings.sanitize({ "off": [KEY], "chances": { KEY: 70 } }) == { "off": [KEY], "chances": { KEY: 70 } },
			"Einstellung des Spielleiters geht verloren")
	_done.append("info")


## Ohne Mutation ändert sich nichts.
func _test_without() -> void:
	var game := _start("")
	game._snow_wait = 0.0
	await _wait(0.3)
	_check(game._snowballs == null and game._snow_live.is_empty(), "Schneebälle ohne Mutation")
	game._rpc_snowball(1, Vector3.ZERO, 1.0, Vector3.ZERO)
	game._rpc_snow_hit(1, Vector3.ZERO)
	_check(game._last_snow.is_empty(), "Treffer ohne Mutation")
	game.free()
	_done.append("ohne")


func _test_hit_and_miss() -> void:
	var game := _start("schneebaelle")
	_check(game._snowballs != null, "keine Schneebälle trotz Mutation")
	# Daneben: knapp außerhalb des Schattens
	var own := await _put(game, Vector3(0, 0.05, 0))
	var start := own.global_position
	var push := await _drop(game, Vector3(Sumo.SNOW_RADIUS + 0.1, 0, 0))
	_check(push.length() < 0.01 and own.global_position.distance_to(start) < 0.05, "kein Treffer und trotzdem geschubst")
	# Treffer: weg von der Mitte des Einschlags
	push = await _drop(game, Vector3(-0.6, 0, 0))
	_check(push.length() > 5.0, "Treffer schubst nicht (%s)" % push)
	_check(push.normalized().dot(Vector3.RIGHT) > 0.99, "Stoß in die falsche Richtung (%s)" % push)
	await _wait(0.8)
	var distance := own.global_position.distance_to(start)
	print("  Treffer schiebt %.1f m weit" % distance)
	_check(distance > 2.0 and distance < 7.0, "nicht spürbar oder zu weit geschubst: %.1f m" % distance)
	# Mitte stärker als Rand, beides schwächer als ein Rempler
	await _put(game, Vector3(0, 0.05, 0))
	var edge := await _drop(game, Vector3(0, 0, 1.15))
	await _put(game, Vector3(0, 0.05, 0))
	var center := await _drop(game, Vector3.ZERO)
	_check(center.length() > edge.length() + 1.0 and center.length() < Sumo.KNOCK_SPEED, "Mitte %s, Rand %s" % [center, edge])
	_check(center.normalized().dot(Vector3.LEFT) > 0.99, "in der Mitte nicht in Flugrichtung gestoßen (%s)" % center)
	# Die dicken treffen weiter
	await _put(game, Vector3(0, 0.05, 0))
	push = await _drop(game, Vector3(0, 0, -1.8), Sumo.SNOW_RADIUS_BIG)
	_check(push.length() > 5.0, "dicker Ball trifft nicht in seinem ganzen Schatten")
	# Wer rechtzeitig weggeht, wird nicht getroffen
	own = await _put(game, Vector3(0, 0.05, 0))
	game._last_snow.clear()
	game._throw_snowball(Vector3.ZERO, Sumo.SNOW_RADIUS, Vector3.ZERO)
	await _wait(1.0)
	own.teleport(Vector3(2, 0.05, 0), 0.0)
	await _wait(0.8)
	_check(game._last_snow.is_empty() and own.global_position.x < 2.05, "trotz Ausweichen getroffen")
	# Ausgeschieden: nichts mehr
	game._eliminate(1, "")
	push = await _drop(game, own.global_position * Vector3(1, 0, 1))
	_check(game._last_snow.is_empty() and push.length() < 0.01, "Ausgeschiedene werden getroffen")
	# Meldung: kein Rempler, aber eben getroffen. Mit Rempler bekommt der Rempler es gutgeschrieben.
	game._last_snow[2] = game._fight_time
	_check(_message(game, 2) == "Spieler 2 wurde vom Schneeball erwischt", "Schneeball steht nicht in der Meldung")
	game.free()
	game = _start("schneebaelle")
	game._last_snow[2] = game._fight_time
	game._last_bump[2] = [3, Time.get_ticks_msec()]
	_check(_message(game, 2) == "Spieler 3  →  Spieler 2", "Rempler geht leer aus")
	_check(_message(game, 4) == "Spieler 4 ist abgerutscht", "Abrutschen falsch gemeldet")
	game.free()
	_done.append("Treffer")


## Meldung, die beim Ausscheiden erscheint.
func _message(game: Sumo, victim: int) -> String:
	game._eliminate(victim, "")
	var label: Label = game._feed.get_child(-1)
	return label.text


## Der Server glaubt nicht jede Meldung.
func _test_server_checks() -> void:
	var game := _start("schneebaelle")
	game.set_process(false) # sonst meldet die eigene Figur selbst
	game._snowballs.set_process(false)
	var own := await _put(game, Vector3(0, 0.05, 0))
	var hits := func(offset: Vector3) -> bool:
		game._last_snow.clear()
		own.velocity = Vector3.ZERO
		game._rpc_snow_hit(game._snow_id, offset)
		return not game._last_snow.is_empty() and own.velocity.length() > 5.0
	game._throw_snowball(Vector3.ZERO, 1.25, Vector3(2, 0, 0))
	_check(not hits.call(Vector3.ZERO), "Treffer gleich nach dem Wurf")
	game._fight_time += Snowballs.FALL_TIME
	_check(not hits.call(Vector3(1.4, 0, 0)), "Treffer außerhalb des Schattens")
	_check(not hits.call(Vector3(NAN, 0, 0)), "NaN angenommen")
	game._last_snow.clear()
	game._rpc_snow_hit(game._snow_id + 1, Vector3.ZERO)
	_check(game._last_snow.is_empty(), "Ball, den es nicht gibt, trifft")
	own.global_position = Vector3(8, 0.05, 0)
	_check(not hits.call(Vector3.ZERO), "Treffer, obwohl die Figur weit weg ist")
	own.global_position = Vector3(0, 0.05, 0)
	_check(hits.call(Vector3(0.5, 0, 0)), "echter Treffer abgelehnt")
	_check(not hits.call(Vector3(0.5, 0, 0)), "derselbe Ball trifft zweimal")
	# Schutz direkt nach einem Treffer
	for gap: float in [Sumo.SNOW_IMMUNE - 0.2, Sumo.SNOW_IMMUNE + 0.2]:
		game._throw_snowball(Vector3.ZERO, 1.25, Vector3.ZERO)
		game._fight_time += Snowballs.FALL_TIME
		game._last_snow = { 1: game._fight_time - gap }
		game._rpc_snow_hit(game._snow_id, Vector3.ZERO)
		_check((game._last_snow[1] == game._fight_time) == (gap > Sumo.SNOW_IMMUNE), "Schutz nach einem Treffer stimmt nicht (%.1f s)" % gap)
	# Zu spät
	game._throw_snowball(Vector3.ZERO, 1.25, Vector3.ZERO)
	game._fight_time += Snowballs.FALL_TIME + Sumo.SNOW_LATE + 0.1
	_check(not hits.call(Vector3.ZERO), "Treffer lange nach dem Einschlag")
	# Der letzte Überlebende hat gewonnen und wird nicht mehr getroffen
	game._throw_snowball(Vector3.ZERO, 1.25, Vector3.ZERO)
	game._fight_time += Snowballs.FALL_TIME
	for id in [2, 3, 4]:
		game._eliminate(id, "")
	_check(not hits.call(Vector3.ZERO), "Sieger wird noch getroffen")
	game.free()
	_done.append("Server")


## Hängt der Server, verwirft Godot alles über 8 Physikschritte (0,13 s), und _fight_time geht nach. Bei den Spielern läuft die Zeit
## weiter: Ein Treffer genau beim Einschlag (nach der Wanduhr) muss gelten und ebenso einer genau nach dem Schutz, früher keiner.
func _test_server_hang() -> void:
	# Godot glättet delta: Die Spielzeit weicht bis zu einen halben Physikschritt nach oben und unten von der Wanduhr ab, holt also bis zu
	# 17 ms auf (gemessen 15). Die Prüfung „zu früh“ vergleicht beide Uhren auf 5 ms genau und braucht delta ungeglättet.
	var jitter_fix := Engine.physics_jitter_fix
	Engine.physics_jitter_fix = 0.0
	var game := _start("schneebaelle")
	game._snowballs.set_process(false) # sonst meldet die eigene Figur selbst
	for shield: bool in [false, true]:
		var refused: Array[int] = []
		for hang: int in [0, 200, 500, 1000]:
			game._last_snow.clear()
			await _put(game, Vector3(0, 0.05, 0))
			await get_tree().process_frame
			game._throw_snowball(Vector3.ZERO, 1.25, Vector3.ZERO)
			var from := Time.get_ticks_msec()
			# _fight_time zählt noch mit, was seit dem Anfang des vorigen Bilds vergangen ist, so viel darf der Server zu früh annehmen.
			# Gemessen, nicht mit der Dauer des vorigen Bilds geschätzt: Auf einem vollen Rechner stockt auch das laufende.
			var opens := _frame_ends[0]
			var ends := from + int(Snowballs.FALL_TIME * 1000.0)
			if shield:
				game._snow_live[game._snow_id]["lands"] = game._fight_time # schon unten, hier geht es nur um den Schutz
				_check(_snow_counts(game), "erster Treffer abgelehnt")
				ends = from + int(Sumo.SNOW_IMMUNE * 1000.0)
				opens += ends - from
			else:
				opens += ends - from - int(Sumo.SNOW_EARLY * 1000.0)
			await _hang(hang)
			var early := false
			while Time.get_ticks_msec() < ends + 5:
				if Time.get_ticks_msec() < opens - 5:
					early = _snow_counts(game) or early
				await get_tree().process_frame
			_check(not early, "Hänger %d ms: Treffer zu früh angenommen (Schutz: %s)" % [hang, shield])
			if not early and not _snow_counts(game):
				refused.append(hang)
		print("  %s: verworfen nach Hängern von %s ms" % ["Treffer gleich nach dem Schutz" if shield else "Treffer beim Einschlag", refused])
		_check(refused.is_empty(), "Treffer nach Hängern von %s ms verworfen (Schutz: %s)" % [refused, shield])
	game.free()
	Engine.physics_jitter_fix = jitter_fix
	_done.append("Hänger")


## Meldet einen Treffer des letzten Balls. Zählt er? Derselbe Ball darf es danach noch einmal versuchen.
func _snow_counts(game: Sumo) -> bool:
	var own := game._avatars.local_avatar
	own.teleport(Vector3(0, 0.05, 0), 0.0)
	own.velocity = Vector3.ZERO
	game._rpc_snow_hit(game._snow_id, Vector3(0.1, 0, 0))
	game._snow_live[game._snow_id]["hit"].clear()
	return own.velocity.length() > 5.0


## Der Server hängt, und zwar nach der Arbeit eines Bilds: Was so lange eintrifft, kommt im nächsten Bild dran, bevor das Spiel
## seine Zeit weiterzählt. Danach geht es genau dort weiter.
func _hang(msec: int) -> void:
	await get_tree().create_timer(0.0).timeout
	OS.delay_msec(msec)
	await get_tree().process_frame


## Zwölf Spieler, ein ganzer Durchgang im Zeitraffer: wie viele, wohin, wie teuer.
func _test_density() -> void:
	var game := _start("schneebaelle", PLAYERS)
	game.set_process(false)
	game._snowballs.set_process(false)
	await _frames(2)
	game._fight_time = 0.0
	game._snow_wait = Sumo.SNOW_START
	var thrown: Array[float] = []
	var most := 0
	var outside := 0
	var cost := 0
	var ticks := 0
	var step := 1.0 / 60.0
	while game._fight_time < Sumo.ROUND_TIME:
		game._fight_time += step
		var last := game._snow_id
		var started := Time.get_ticks_usec()
		game._server_snow_tick(step)
		game._snowballs._process(step)
		cost += Time.get_ticks_usec() - started
		ticks += 1
		if game._snow_id > last:
			thrown.append(game._fight_time)
			if (game._snow_live[game._snow_id]["pos"] as Vector3).length() > game._safe_radius() + 0.01:
				outside += 1
		most = maxi(most, game._snowballs.active.size())
	var early := thrown.filter(func(t: float) -> bool: return t < 20.0).size()
	var late := thrown.filter(func(t: float) -> bool: return t > Sumo.ROUND_TIME - 20.0).size()
	print("  12 Spieler: %d Bälle, davon %d in den ersten und %d in den letzten 20 s, höchstens %d zugleich, %.3f ms je Bild" % [
			thrown.size(), early, late, most, cost / 1000.0 / ticks])
	_check(thrown[0] >= Sumo.SNOW_START - 0.1, "erster Ball zu früh")
	_check(late > early * 1.5, "wird nicht dichter")
	_check(most <= Sumo.SNOW_MAX, "zu viele zugleich: %d" % most)
	_check(outside == 0, "%d Bälle neben der Scholle" % outside)
	_check(cost / 1000.0 / ticks < 2.0, "kostet zu viel Rechenzeit")
	_check(game._snowballs.get_child_count() <= Sumo.SNOW_MAX * 2, "Bälle werden nicht wiederverwendet: %d" % game._snowballs.get_child_count())
	# Steht der Sieger fest, fällt nichts Neues
	while game._alive.size() > 1:
		game._eliminate(game._alive[-1], "")
	var before := game._snow_id
	game._snow_wait = 0.0
	game._server_snow_tick(5.0)
	_check(game._snow_id == before, "Bälle, obwohl der Sieger feststeht")
	game.free()
	_done.append("Menge")


## Was beim Client ankommt, zeigt dort denselben Ball (im echten Netz: sumo_schnee_lauf.sh).
func _test_same_everywhere() -> void:
	var server := _start("schneebaelle")
	var client := _start("schneebaelle")
	for game: Sumo in [server, client]:
		game.set_process(false)
		game._snowballs.set_process(false)
	for i in 8:
		server._snow_wait = 0.0
		server._server_snow_tick(0.01)
		var id := server._snow_id
		var ball: Dictionary = server._snow_live[id]
		# So kommt er beim Client an
		var sent: Array = bytes_to_var(var_to_bytes([id, ball["pos"], ball["radius"], ball["drift"]]))
		client._rpc_snowball(sent[0], sent[1], sent[2], sent[3])
		for game: Sumo in [server, client]:
			game._snowballs._process(0.1)
	_check(server._snowballs.active.size() == 8 and client._snowballs.active.keys() == server._snowballs.active.keys(), "nicht dieselben Bälle")
	for id: int in server._snowballs.active:
		var a: Dictionary = server._snowballs.active[id]
		var b: Dictionary = client._snowballs.active[id]
		_check(a["pos"] == b["pos"] and a["radius"] == b["radius"] and a["age"] == b["age"], "Ball %d anders" % id)
		_check(a["slot"]["ball"].position == b["slot"]["ball"].position and a["slot"]["shadow"].scale == b["slot"]["shadow"].scale, "Ball %d sieht anders aus" % id)
	server.free()
	client.free()
	_done.append("überall gleich")


func _test_cleanup() -> void:
	var game := _start("schneebaelle")
	for what: String in ["Durchgang vorbei", "nächster Durchgang", "Spiel vorbei"]:
		game._state = Sumo.State.FIGHT
		for i in 25: # mehr als der Vorrat
			game._throw_snowball(Vector3(i * 0.1, 0, 0), 1.0, Vector3.ZERO)
		# Die erste Hälfte ist schon eingeschlagen und stiebt
		for id: int in game._snowballs.active.keys().slice(0, 12):
			game._snowballs.active[id]["age"] = 5.0
		await _frames(2)
		_check(game._snowballs.active.size() == 13 and game._snowballs._puffs.size() == 12, what + ": Ausgangslage stimmt nicht")
		var landed := [0]
		var count := func(_id: int, _pos: Vector3, _radius: float) -> void: landed[0] += 1
		game._snowballs.landed.connect(count)
		match what:
			"Durchgang vorbei":
				game._end_round()
			"nächster Durchgang":
				game._start_round()
			"Spiel vorbei":
				game.force_finish()
		_check(game._snowballs.active.is_empty() and game._snowballs._puffs.is_empty() and game._snow_live.is_empty(), what + ": Schneebälle bleiben")
		var parts: Array = game._snowballs.find_children("*", "MeshInstance3D", true, false)
		_check(not parts.is_empty(), what + ": keine Figuren gefunden")
		_check(not parts.any(func(p: MeshInstance3D) -> bool: return p.visible and p.global_position.y > -20.0), what + ": noch etwas zu sehen")
		_check(game._snowballs._free.size() == game._snowballs.get_child_count(), what + ": Vorrat unvollständig")
		# Ein verspätetes Paket lässt nichts mehr fallen
		game._rpc_snowball(999, Vector3.ZERO, 1.0, Vector3.ZERO)
		_check(game._snowballs.active.is_empty(), what + ": verspäteter Ball fällt noch")
		await _wait(0.2)
		_check(landed[0] == 0, what + ": Ball schlägt noch ein")
		game._snowballs.landed.disconnect(count)
		game._timer = 10000.0
	var snow: Node = game._snowballs
	game.free()
	_check(not is_instance_valid(snow), "Schneebälle überleben das Minispiel")
	_done.append("aufgeräumt")
