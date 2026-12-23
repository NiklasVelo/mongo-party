extends Node
## Test von „Tung Tung Tung Sahur“, dritter Teil: der durchfahrende Zug, die letzten 10 Sekunden und Bots, die dem
## Zug ausweichen. Ohne Fenster, als Szene:
##   godot --headless --path . res://tools/tung_sahur_zug_test.tscn
## Endet mit 0 (alles gut) oder 1. Dass alle Rechner dasselbe erleben, prüft tools/tung_sahur_lauf.sh.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/tung_sahur/tung_sahur.tscn")
const Tung := preload("res://minigames/tung_sahur/tung_sahur.gd")
const Zug := preload("res://minigames/tung_sahur/tung_zug.gd")
const Map := preload("res://minigames/tung_sahur/tung_map.gd")
const TRACK := Vector3(0, Map.GROUND_Y + 0.05, Map.TRACK_Z)

var _failed := 0
var _checks := 0
var _done: Array[String] = []


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	for id in range(1, 13):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	await get_tree().process_frame
	var tests: Array[Callable] = [_test_schedule, _test_runner_thrown, _test_hunter_thrown, _test_who_is_hit, _test_throw_lands,
			_test_final, _test_bots]
	for test in tests:
		await test.call()
	# Ein Skriptfehler bricht nur die eine Funktion ab, das darf nicht als bestanden gelten
	_check(_done.size() == tests.size(), "nicht bis zum Ende gekommen: %s" % [_done])
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Runde mit count Spielern (Spieler 1 = lokal) ohne Kisten, der Jäger ist wach; alle stehen verteilt auf dem Bahnsteig.
func _start(count: int, hunter: int) -> Tung:
	var game: Tung = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	game.info = MinigameRegistry.get_info("tung_sahur")
	game.forced_hunter = hunter
	game.forced_crates = 0
	NetworkManager._last_requests.clear()
	add_child(game)
	game.setup(game.players, [])
	game.start()
	game._grace_left = 0.0
	for id in game.players:
		_put(game, id, Vector3(-26.0 + id * 1.5, 0.05, -4.0))
	await _ticks(2)
	return game


func _put(game: Tung, id: int, pos: Vector3) -> void:
	var avatar := game._avatars.get_avatar(id)
	avatar.global_position = pos
	avatar.velocity = Vector3.ZERO
	if not avatar.is_local:
		avatar.apply_remote(pos, 0.0, "idle")


## Uhr auf den Augenblick der Warnung stellen.
func _warn(game: Tung) -> void:
	game._elapsed = Zug.INTERVAL - Zug.WARN + 0.01
	await _ticks(2)


## Wartet, bis der Zug durch ist.
func _pass(game: Tung) -> void:
	for i in 600:
		if not game._zug.is_coming():
			return
		await get_tree().physics_frame


func _test_schedule() -> void:
	_check(Zug.INTERVAL == 25.0 and Zug.WARN >= 2.5, "Abstand oder Vorwarnung")
	var game := await _start(12, 3)
	game._elapsed = Zug.INTERVAL - Zug.WARN - 0.5
	await _ticks(3)
	_check(not game._zug.is_coming() and not game._zug._edges.visible, "Zug kommt zu früh")
	await _warn(game)
	_check(game._zug.is_warning() and game._zug._edges.visible and not game._zug._train.visible, "keine Vorwarnung")
	_check("Zug" in game._center_label.text, "Meldung fehlt: " + game._center_label.text)
	_put(game, 2, TRACK)
	await _wait(Zug.WARN - 0.5)
	_check(game._zug.is_warning() and game.event_counts["geschleudert"] == 0, "Zug trifft schon während der Warnung")
	await _wait(1.0)
	_check(game._zug.is_passing() and game._zug._train.visible, "Zug fährt nach der Warnung nicht")
	await _pass(game)
	await _ticks(3)
	_check(not game._zug._train.visible and not game._zug._edges.visible, "Zug bleibt stehen")
	_check(game._alive.size() == 11 and game._out_order.is_empty(), "durch den Zug ausgeschieden")
	# Der nächste kommt 25 s später, aus der anderen Richtung
	var first := game._zug.dir
	game._elapsed = 2.0 * Zug.INTERVAL - Zug.WARN - 0.5
	await _ticks(3)
	_check(not game._zug.is_coming(), "zweiter Zug zu früh")
	game._elapsed = 2.0 * Zug.INTERVAL - Zug.WARN + 0.01
	await _ticks(2)
	_check(game._zug.is_warning() and game._zug.dir == -first and game.event_counts["zug"] == 2, "zweiter Zug")
	# Endet die Runde während der Warnung, kommt er nicht mehr
	game._end(false)
	_check(not game._zug.is_coming(), "Zug fährt ins Schlussbild")
	game.free()
	# Reicht die Zeit nicht für Warnung und Durchfahrt, kommt keiner
	game = await _start(4, 3)
	game._time_left = Zug.WARN + Zug.PASS - 0.5
	await _warn(game)
	_check(not game._zug.is_coming(), "Zug fährt erst nach dem Ende")
	game.free()
	_done.append("zeitplan")


func _test_runner_thrown() -> void:
	var game := await _start(4, 3)
	await _warn(game)
	game._zug._time = Zug.WARN - 0.05
	_put(game, 1, TRACK) # die eigene Figur, mit echter Physik
	for i in 200:
		await get_tree().physics_frame
		if game.event_counts["geschleudert"] > 0:
			break
	_check(game.event_counts["geschleudert"] == 1 and game._alive.has(1), "Gejagter nicht geschleudert oder raus")
	# Der Jäger daneben hat davon nichts, auch nicht mit einem Wurf
	_put(game, 3, game._avatars.get_avatar(1).global_position + Vector3(1, 0, 0))
	game._srv_swing_cd = 0.0
	game._server_swing(3, PI / 2.0)
	_check(game._alive.has(1), "Schlag trifft den Geschleuderten")
	game._bat_on = true
	game._bat_dir = Vector3.LEFT
	game._bat_pos = game._avatars.get_avatar(1).global_position + Vector3(0, 0.9, 0)
	game._tick_bat(0.001)
	_check(game._alive.has(1), "Wurf trifft den Geschleuderten")
	game._bat_return_done()
	_put(game, 3, Vector3(-20, 0.05, 0))
	await _wait(1.2)
	var pos := game._avatars.get_avatar(1).global_position
	_check(pos.z < Map.HALF_Z and pos.y > -0.1, "landet nicht auf dem Bahnsteig: %s" % pos)
	_check(game.event_counts["geschleudert"] == 1, "zweimal getroffen")
	# Der Schutz ist kurz
	await _wait(0.5)
	_check(not game._train_safe(1), "Schutz hört nicht auf")
	game._srv_swing_cd = 0.0
	_put(game, 3, pos + Vector3(1, 0, 0))
	game._server_swing(3, PI / 2.0)
	_check(not game._alive.has(1), "nach dem Schutz nicht mehr zu treffen")
	game.free()
	_done.append("gejagter")


func _test_hunter_thrown() -> void:
	var game := await _start(4, 1)
	await _warn(game)
	_put(game, 1, TRACK)
	game._zug._time = Zug.WARN - 0.05
	for i in 200:
		await get_tree().physics_frame
		if game.event_counts["geschleudert"] > 0:
			break
	_check(game._stun_left > 0.0 and game._stun_left <= Tung.TRAIN_STUN and game._stunned(), "Jäger nicht erwischt")
	_put(game, 2, game._avatars.get_avatar(1).global_position + Vector3(1, 0, 0))
	game._srv_swing_cd = 0.0
	game._server_swing(1, -PI / 2.0)
	_check(game._alive.size() == 3, "Jäger schlägt gleich nach dem Zug zu")
	_put(game, 2, Vector3(-20, 0.05, 0))
	await _wait(1.2)
	_check(game._avatars.get_avatar(1).global_position.z < Map.HALF_Z, "Jäger landet nicht auf dem Bahnsteig")
	await _wait(1.0)
	_check(not game._stunned() and game._stun_left <= 0.0, "Jäger sitzt zu lange fest")
	game.free()
	# In der Schonzeit nach einer Falle wirft ihn der Zug um, setzt ihn aber nicht noch einmal fest
	game = await _start(4, 1)
	await _warn(game)
	_put(game, 1, TRACK)
	game._immune_left = 3.0
	game._zug._time = Zug.WARN
	await _wait(1.8)
	_check(game.event_counts["geschleudert"] == 1 and game.event_counts["festgesetzt"] == 0, "Schonzeit gilt beim Zug nicht")
	game.free()
	_done.append("jaeger")


func _test_who_is_hit() -> void:
	var game := await _start(12, 3)
	await _warn(game)
	game._zug._time = Zug.WARN - 0.05
	var spots := { 2: TRACK + Vector3(-30, 0, 0), 4: TRACK + Vector3(30, 0, 1.0), 5: TRACK + Vector3(10, 1.5, -1.0), # im Sprung
			6: Vector3(5, 0.05, 5.9), 7: Vector3(5, Map.GROUND_Y + 0.05, 6.5), 8: Vector3(5, Map.GROUND_Y + 0.05, 12.0),
			9: Vector3(-20.8, Map.GROUND_Y + 0.05, -Map.TRACK_Z), 10: Vector3(0, 0.05, 0) }
	for id: int in spots:
		_put(game, id, spots[id])
	await _pass(game)
	var hit := game._train_hit_at.keys()
	hit.sort()
	_check(hit == [2, 4, 5], "getroffen: %s statt [2, 4, 5]" % [hit])
	# Wer in dem Augenblick gerade noch wegkommt, bleibt verschont (Laufzeit im Netz)
	for id in [4, 5]:
		_put(game, id, Vector3(id, 0.05, 0))
	game._train_hit_at.clear()
	game._zug.start(1.0)
	game._zug._time = Zug.WARN + 1.0 # die Spitze ist bei x = +15
	_put(game, 2, TRACK)
	await _ticks(3)
	_put(game, 2, Vector3(0, 0.05, 5.0))
	await _pass(game)
	_check(game._train_hit_at.is_empty(), "wer gerade noch wegkommt, wird getroffen")
	game.free()
	_done.append("wen")


## Von überall auf dem Gleis landet man oben, auch ohne selbst zu steuern.
func _test_throw_lands() -> void:
	for x: float in [-33.0, -17.0, 3.0, 8.0, 33.0]:
		for z: float in [7.2, 9.0, 10.8]:
			var game := await _start(2, 2)
			_put(game, 1, Vector3(x, TRACK.y, z))
			await _ticks(1)
			var own := game._avatars.local_avatar
			own.knockback(game._zug.impulse(own.global_position))
			await _wait(1.3)
			var pos := own.global_position
			# Neben dem Bahnsteig (|x| > HALF_X) gibt es kein Oben, dort zählt nur: runter vom Gleis
			_check(not Zug.on_track(pos) and (pos.y > -0.1 or absf(pos.x) > Map.HALF_X), "aus (%.1f, %.1f) nach %s" % [x, z, pos])
			game.free()
	_done.append("landung")


func _test_final() -> void:
	_check(Tung.FINAL_TIME == 10.0 and Tung.FINAL_SPEED > Tung.HUNTER_SPEED, "Endspurt fehlt")
	# Nicht zu stark: Wer 5 m Vorsprung hat, läuft und seinen Boost nutzt, bleibt bis zum Schluss außer Reichweite
	var runner := 1.0 + (Tung.BOOST_FACTOR - 1.0) * Tung.BOOST_TIME / Tung.BOOST_COOLDOWN
	_check(5.0 - (Tung.FINAL_SPEED - runner) * PlayerAvatar.SPEED * Tung.FINAL_TIME > Tung.SWING_RANGE, "Jäger am Ende zu schnell")
	var game := await _start(4, 1)
	var own := game._avatars.local_avatar
	game._time_left = Tung.FINAL_TIME + 0.5
	await _ticks(3)
	_check(is_equal_approx(own.speed_factor, Tung.HUNTER_SPEED) and game.event_counts["endspurt"] == 0, "Endspurt zu früh")
	game._time_left = Tung.FINAL_TIME - 0.01
	await _ticks(4)
	_check(is_equal_approx(own.speed_factor, Tung.FINAL_SPEED) and game.event_counts["endspurt"] == 1, "Jäger wird nicht schneller")
	_check("schneller" in game._center_label.text, "Meldung fehlt")
	game.free()
	# Die Gejagten bleiben, wie sie sind
	game = await _start(4, 3)
	game._time_left = Tung.FINAL_TIME - 0.01
	await _ticks(4)
	_check(is_equal_approx(game._avatars.local_avatar.speed_factor, 1.0), "Gejagter wird schneller")
	game.free()
	_done.append("endspurt")


## Bot (Spieler 1) an from, Gegenüber an other; gibt zurück, wo er steht, wenn der Zug einfährt. [-1] = getroffen
func _bot(hunting: bool, from: Vector3, other: Vector3) -> Vector3:
	var game := await _start(2, 1 if hunting else 2)
	var own := game._avatars.local_avatar
	own.bot = true
	own.bot_brain = game._bot_brain
	game._cd_drum = 99.0
	game._cd_throw = 99.0
	_put(game, 1, from)
	_put(game, 2, other)
	await _warn(game)
	game._stun_left = 0.0
	await _wait(Zug.WARN)
	var pos := own.global_position
	await _pass(game)
	_check(not game._train_hit_at.has(1), "Bot (%s) aus %s vom Zug getroffen, war bei %s" % ["Jäger" if hunting else "gejagt", from, pos])
	game.free()
	return pos


func _test_bots() -> void:
	var far := Vector3(-28, 0.05, 0)
	for from: Vector3 in [TRACK, TRACK + Vector3(8, 0, 1.4), TRACK + Vector3(20, 0, -2.0)]:
		var pos := await _bot(false, from, far)
		_check(not Zug.on_track(pos), "gejagter Bot bleibt auf dem Gleis: %s" % pos)
	# Jäger wartet an der Kante: nach hinten weg, nicht in seine Arme
	var behind := await _bot(false, TRACK + Vector3(0, 0, 0.5), Vector3(0, 0.05, 5.0))
	_check(behind.z > Map.TRACK_Z + Zug.HIT_Z, "Bot läuft dem Jäger entgegen: %s" % behind)
	# Vom Bahnsteig läuft er vor dem Jäger nicht aufs Gleis
	var stays := await _bot(false, Vector3(0, 0.05, 4.0), Vector3(0, 0.05, -2.0))
	_check(stays.y > -0.3, "Bot springt vor den Zug: %s" % stays)
	# Der Jäger-Bot lässt den Gejagten auf dem Gleis stehen
	var hunter := await _bot(true, TRACK, TRACK + Vector3(-12, 0, 0))
	_check(not Zug.on_track(hunter), "Jäger-Bot bleibt auf dem Gleis: %s" % hunter)
	_done.append("bots")
