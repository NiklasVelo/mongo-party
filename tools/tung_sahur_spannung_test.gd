extends Node
## Test von „Tung Tung Tung Sahur“, zweiter Teil: Schlag nicht durch Wände, Bärenfalle auf dem Boden, Farbe des
## Bildblitzes, Nähe zum Jäger, Fähigkeiten als Ringe, Durchsagen der Ausgeschiedenen,
## die Kulisse und das Schlussbild. Ohne Fenster, als Szene:
##   godot --headless --path . res://tools/tung_sahur_spannung_test.tscn
## Endet mit 0 (alles gut) oder 1. Die Regeln prüft tools/tung_sahur_test.gd.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/tung_sahur/tung_sahur.tscn")
const Tung := preload("res://minigames/tung_sahur/tung_sahur.gd")
const Map := preload("res://minigames/tung_sahur/tung_map.gd")
const TungHud := preload("res://minigames/tung_sahur/tung_hud.gd")
const TungNaehe := preload("res://minigames/tung_sahur/tung_naehe.gd")
const Bahnhof := preload("res://minigames/tung_sahur/bahnhof.gd")
const Finale := preload("res://minigames/shared/finale.gd")

var _failed := 0
var _checks := 0
var _done: Array[String] = []
var _rankings: Array = []


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	_players(12)
	GameManager.phase = GameManager.Phase.PLAYING
	await _frames(2)
	var tests: Array[Callable] = [_test_swing_walls, _test_mine_ground, _test_flash, _test_near, _test_rings, _test_say, _test_hall,
			_test_finale, _test_finale_leaving, _test_finale_limit]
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


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _players(count: int) -> void:
	NetworkManager.players.clear()
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }


## Runde mit count Spielern (Spieler 1 = lokal) ohne Kisten; der Jäger ist schon wach, die Physik kennt die Karte.
func _start(count: int, hunter: int) -> Tung:
	_rankings = []
	var game: Tung = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	game.info = MinigameRegistry.get_info("tung_sahur")
	game.forced_hunter = hunter
	game.forced_crates = 0
	game.trains = false # der Zug: tools/tung_sahur_zug_test.gd
	NetworkManager._last_requests.clear()
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void: _rankings.append(ranking))
	game.setup(game.players, [])
	game.start()
	game._grace_left = 0.0
	await _ticks(2)
	return game


func _put(game: Tung, id: int, pos: Vector3) -> void:
	var avatar := game._avatars.get_avatar(id)
	avatar.global_position = pos
	avatar.velocity = Vector3.ZERO
	if not avatar.is_local:
		avatar.apply_remote(pos, 0.0, "idle")


## Schlägt von from in Richtung to. true = der Gejagte ist raus.
func _swing(from: Vector3, to: Vector3) -> bool:
	var game := await _start(4, 3)
	_put(game, 1, Vector3(-20, 0.05, 0))
	_put(game, 2, Vector3(-18, 0.05, 0))
	_put(game, 3, from)
	_put(game, 4, to)
	game._server_swing(3, atan2(from.x - to.x, from.z - to.z))
	var hit := not game._alive.has(4)
	game.free()
	return hit


# --- Die drei Fehler ---------------------------------------------------------------------

func _test_swing_walls() -> void:
	_check(not await _swing(Vector3(-1.0, 0.05, 2.6), Vector3(1.0, 0.05, 2.6)), "Schlag geht durch die Säule")
	_check(not await _swing(Vector3(28.1, 0.05, -1.9), Vector3(28.9, 0.05, -0.4)), "Schlag geht um die Ecke durch den Kiosk")
	_check(not await _swing(Vector3(8.0, 0.05, 4.2), Vector3(8.0, 0.05, 5.8)), "Schlag geht durch den Automaten")
	# Ohne Hindernis trifft er weiter, auch knapp neben der Säule, über eine Bank und an der Bahnsteigkante
	_check(await _swing(Vector3(-1.0, 0.05, 1.8), Vector3(1.0, 0.05, 1.8)), "Schlag neben der Säule trifft nicht")
	_check(await _swing(Vector3(4.0 - 1.0, 0.05, 0.0), Vector3(4.0 + 1.0, 0.05, 0.0)), "Schlag über die Bank trifft nicht")
	_check(await _swing(Vector3(5.0, 0.05, 3.8), Vector3(5.0, Map.GROUND_Y, 6.4)), "Schlag vom Bahnsteig aufs Gleis trifft nicht")
	_check(await _swing(Vector3(5.0, Map.GROUND_Y, 6.4), Vector3(5.0, 0.05, 3.8)), "Schlag vom Gleis auf den Bahnsteig trifft nicht")
	_done.append("wand")


## Legt eine Falle, während die Figur an pos ist, und gibt ihre Höhe zurück.
func _mine_height(pos: Vector3) -> float:
	var game := await _start(4, 3)
	_put(game, 3, Vector3(-20, 0.05, 0))
	_put(game, 4, pos)
	game._carry[4] = Tung.Trap.MINE
	game._server_use_trap(4, 0.0)
	var mine: Dictionary = game._srv_mines[0]
	var node: Node3D = game._mine_nodes[mine["id"]]
	_check(node.global_position.is_equal_approx(mine["pos"]), "Falle liegt im Bild woanders")
	# Wer darüberläuft, sitzt fest: In der Luft löste sie nie aus
	mine["armed_at"] = -1.0
	_put(game, 3, Vector3(pos.x, Map.ground_height(pos), pos.z))
	await _ticks(2)
	_check(game._stun_left > 0.0, "Falle bei %s fängt den Jäger nicht" % pos)
	game.free()
	return (mine["pos"] as Vector3).y


func _test_mine_ground() -> void:
	_check(is_equal_approx(await _mine_height(Vector3(5, 1.4, 2)), 0.0), "Falle hängt nach einem Sprung in der Luft")
	_check(is_equal_approx(await _mine_height(Vector3(5, 1.2, 7.5)), Map.GROUND_Y), "Falle hängt über dem Gleis in der Luft")
	_check(is_equal_approx(await _mine_height(Vector3(4, 0.9, 0)), 0.9), "Falle steckt in der Bank")
	_done.append("falle")


func _test_flash() -> void:
	var game := await _start(4, 3)
	game._drum_fx()
	var orange := game._flash.color
	_check(orange.r > orange.b and orange.a > 0.2, "Trommelblitz nicht orange: %s" % orange)
	game._stun_fx(0.1)
	_check(game._flash.color.b > game._flash.color.r, "Betäubung blitzt nicht blau")
	await _frames(2)
	game._drum_fx()
	_check(game._flash.color.is_equal_approx(orange), "Trommelblitz bleibt nach der Betäubung blau: %s" % game._flash.color)
	game.free()
	_done.append("blitz")


# --- Nähe spüren ------------------------------------------------------------------------------

func _test_near() -> void:
	_check(TungNaehe.START == 14.0 and TungNaehe.closeness(14.0) == 0.0 and TungNaehe.closeness(3.0) == 1.0, "Stärke nach Abstand")
	var game := await _start(4, 3) # Spieler 1 ist gejagt
	_put(game, 1, Vector3(0, 0.05, 0))
	_put(game, 3, Vector3(15.0, 0.05, 0))
	await _wait(0.4)
	var before := game._naehe.beats
	await _wait(0.3)
	_check(game._naehe.strength() == 0.0 and game._naehe.beats == before, "roter Rand bei 15 m")
	_put(game, 3, Vector3(12.5, 0.05, 0))
	await _wait(0.4)
	var far := game._naehe._level
	_check(far > 0.1 and game._naehe.beats > before, "kein roter Rand bei 12,5 m")
	_put(game, 3, Vector3(4.0, 0.05, 0))
	await _wait(0.7)
	_check(game._naehe._level > far + 0.3, "Rand wird näher am Jäger nicht stärker (%.2f, %.2f)" % [far, game._naehe._level])
	before = game._naehe.beats
	await _wait(1.0)
	_check(game._naehe.beats - before >= 2, "Herz schlägt nah am Jäger nicht schneller")
	# Wer raus ist, spürt nichts mehr
	game._eliminate(1, Vector3.FORWARD)
	await _wait(0.8)
	_check(game._naehe.strength() == 0.0, "roter Rand bleibt nach dem Ausscheiden")
	game.free()
	# Der Jäger selbst auch nicht
	game = await _start(4, 1)
	_put(game, 1, Vector3(0, 0.05, 0))
	_put(game, 2, Vector3(3, 0.05, 0))
	await _wait(0.3)
	_check(game._naehe.strength() == 0.0 and game._naehe.beats == 0, "Jäger spürt sich selbst")
	game.free()
	_done.append("naehe")


# --- Ringe --------------------------------------------------------------------------------------

func _test_rings() -> void:
	var game := await _start(4, 3)
	await _frames(2)
	var hud: TungHud = game._skills
	_check(hud._runner_row.visible and not hud._hunter_row.visible, "Gejagter sieht die falschen Ringe")
	_check(hud.boost.is_ready() and not hud.trap.is_ready() and hud.caption_of(hud.trap) == "Keine Falle", "Ringe am Anfang")
	game._try_boost()
	game._carry[1] = Tung.Trap.NET
	await _frames(2)
	_check(not hud.boost.is_ready() and hud.boost._left > Tung.BOOST_COOLDOWN - 0.5, "Boost läuft nicht ab")
	_check(hud.trap.is_ready() and hud.caption_of(hud.trap) == "Fangnetz", "Netz nicht zu sehen")
	game._carry[1] = Tung.Trap.MINE
	await _frames(2)
	_check(hud.trap.is_ready() and hud.caption_of(hud.trap) == "Bärenfalle", "Bärenfalle nicht zu sehen")
	game._carry.erase(1)
	await _frames(2)
	_check(not hud.trap.is_ready(), "Falle nach dem Benutzen noch da")
	_check(not "Boost" in game._perk_label.text and game._perk_label.text == "", "alte Textzeile steht noch da: " + game._perk_label.text)
	game._drum_fx()
	await _frames(2)
	_check(game._perk_label.text == "Verlangsamt!", "Hinweis auf die Trommel fehlt")
	game._eliminate(1, Vector3.FORWARD)
	await _frames(2)
	_check(not hud._runner_row.visible and not hud._hunter_row.visible, "Ringe nach dem Ausscheiden")
	game.free()

	game = await _start(4, 1)
	for id in [2, 3, 4]:
		_put(game, id, Vector3(-20 + id, 0.05, 0))
	_put(game, 1, Vector3(4.5, 0.05, 1.8))
	game._grace_left = 5.0
	await _frames(2)
	hud = game._skills
	_check(hud._hunter_row.visible and not hud._runner_row.visible, "Jäger sieht die falschen Ringe")
	_check(not hud.swing.is_ready() and not hud.drum.is_ready() and not hud.throw.is_ready(), "Ringe in der Schonzeit bereit")
	game._grace_left = 0.0
	await _frames(2)
	_check(hud.swing.is_ready() and hud.drum.is_ready() and hud.throw.is_ready(), "Ringe des Jägers nicht bereit")
	game._try_drum()
	await _frames(2)
	_check(hud.drum._left > Tung.DRUM_COOLDOWN - 1.0 and hud.swing.is_ready(), "Trommel läuft nicht ab")
	game._try_throw()
	await _frames(2)
	_check(not hud.throw.is_ready() and not hud.swing.is_ready() and hud.caption_of(hud.throw) == "Unterwegs", "Schläger unterwegs")
	game._bat_return_done()
	await _frames(2)
	_check(hud.throw._left > Tung.THROW_COOLDOWN - 1.0 and hud.swing.is_ready() and hud.caption_of(hud.throw) == "Werfen", "Wurf läuft nicht ab")
	game._server_stun("Test")
	await _frames(2)
	_check(not hud.swing.is_ready() and game._perk_label.text.begins_with("Festgesetzt"), "festgesetzt nicht zu sehen")
	game.free()
	_done.append("ringe")


# --- Durchsagen und Kulisse ------------------------------------------------------------------------

## So viele Durchsagen kamen insgesamt an, nachdem id es versucht hat (Sperre gegen schnelle Anfragen ausgenommen).
func _say(game: Tung, id: int) -> int:
	NetworkManager._last_requests.clear()
	game._server_say(id)
	return game.event_counts["durchsage"]


func _test_say() -> void:
	var game := await _start(5, 3)
	_check(_say(game, 1) == 0 and _say(game, 3) == 0 and _say(game, 99) == 0, "Gejagter, Jäger oder Fremder macht eine Durchsage")
	game._eliminate(1, Vector3.FORWARD)
	game._eliminate(2, Vector3.FORWARD)
	await _frames(2)
	_check(game._skills._ghost_row.visible and game._skills.say._left > Tung.SAY_FIRST - 1.0, "Ausgeschiedener sieht den Ring nicht")
	_check(_say(game, 1) == 0, "Durchsage sofort nach dem Ausscheiden")
	game._out_at[1] = -10.0
	game._out_at[2] = -10.0
	var slow: float = game._slow_until
	_check(_say(game, 1) == 1, "keine Durchsage")
	var line: Label = game._feed.get_child(-1).label
	_check(not "Spieler" in line.text and line.text in Tung.SAYINGS, "Durchsage verrät jemanden: " + line.text)
	_check(game._slow_until == slow and game._alive == [4, 5] and game._stun_left == 0.0, "Durchsage greift ins Spiel ein")
	_check(_say(game, 2) == 1 and game._cd_say > Tung.SAY_COOLDOWN - 0.5, "zweite Durchsage ohne Pause")
	game._srv_say_cd = 0.0
	game._zug.start(1.0)
	_check(_say(game, 2) == 1, "Durchsage überdeckt die Zugwarnung")
	game._zug.stop()
	_check(_say(game, 2) == 2, "keine Durchsage nach dem Zug")
	game._srv_say_cd = 0.0
	game._final_begins()
	_check(_say(game, 1) == 2, "Durchsage in den letzten Sekunden")
	game.free()
	_done.append("durchsage")


func _test_hall() -> void:
	var game := await _start(4, 3)
	_check(game._hall.find_children("*", "CollisionObject3D", true, false).is_empty(), "Kulisse hat Kollision")
	_check(not Bahnhof.outside(Vector3(0, 9, 14)) and Bahnhof.outside(Vector3(0, 9, 19)) and Bahnhof.outside(Vector3(37, 2, 0))
			and Bahnhof.outside(Vector3(0, 16, 0)), "Grenze der Halle")
	# Alles, was mehr als Dach und Wand ist, bleibt über den Köpfen oder in der Kollision: Lampen höher als eine Figur
	for swing: Node3D in game._hall._swings:
		_check(swing.global_position.y - 1.6 > 3.0, "Lampe hängt zu tief")
	# Der Weggeschlagene fliegt durchs Glas, genau einmal, und kommt trotzdem draußen an
	_put(game, 4, Vector3(0, 0.05, 0))
	game._eliminate(4, Vector3(0, 0, 1))
	_check(not game._flights[0]["glass"], "Scheibe zerbricht zu früh")
	await _wait(1.6)
	_check(game._flights.size() == 1 and game._flights[0]["glass"] and Bahnhof.outside((game._flights[0]["holder"] as Node3D).global_position), "fliegt nicht durchs Glas")
	# Die Restzeit steht auf der Uhr: 15 s vor dem Ende eine Viertelstunde vor der Zwölf
	game._time_left = 15.0
	await _frames(2)
	_check(absf((game._hall._hands[0] as Node3D).rotation.z - PI / 2.0) < 0.05, "Zeiger zeigt nicht die Restzeit: %s" % game._hall._hands[0].rotation.z)
	game.free()
	_done.append("halle")


# --- Schlussbild ----------------------------------------------------------------------------------

## Wie im Spiel: Der GameManager kennt die Runde und ihre Restzeit. Die läuft in echter Zeit, deshalb erst nach dem
## Aufbau stellen: Auf einem vollen Rechner wäre ein Teil davon sonst schon weg.
func _start_round(count: int, hunter: int, seconds_left := 100.0) -> Tung:
	_players(count)
	GameManager.phase = GameManager.Phase.PLAYING
	var game := await _start(count, hunter)
	GameManager._phase_end_msec = Time.get_ticks_msec() + int(seconds_left * 1000.0)
	GameManager.minigame = game
	return game


## Lässt die Rundenzeit ablaufen: Die Uhr läuft in _process, das Ende merkt der Server in _physics_process. Beides direkt
## aufrufen statt Bilder abzuwarten: Nach einem Ruckler holt Godot bis zu acht Physikschritte ohne ein _process
## dazwischen nach, dann wäre die Zeit nach vier Schritten noch gar nicht abgelaufen.
func _run_out(game: Tung) -> void:
	game._time_left = 0.01
	game._process(0.02)
	_check(game._time_left == 0.0 and not game.is_ending(), "Uhr läuft nicht ab")
	game._physics_process(1.0 / 60.0)


func _end_round(game: Tung) -> void:
	GameManager.minigame = null
	GameManager._phase_end_msec = 0
	game.free()
	_players(12)


func _test_finale() -> void:
	# Längste Runde (12 Spieler) samt Schlussbild passt ins Zeitlimit des Frameworks
	_check(Tung.time_limit(12) + Tung.FINALE_TIME + 1.0 < MinigameRegistry.get_info("tung_sahur").max_duration, "max_duration zu knapp")
	var game := await _start_round(4, 3)
	for id in [1, 2, 4]:
		game._eliminate(id, Vector3.FORWARD)
	game._check_end()
	_check(game.is_ending() and game._finale.is_shown() and _rankings.is_empty(), "kein Schlussbild, Tafel kommt sofort")
	var expected: Array = game._end_ranking.duplicate(true)
	_check(expected[0] == [3], "Jäger ist nicht Sieger: %s" % [expected])
	await _wait(Tung.FINALE_TIME - 0.6)
	_check(_rankings.is_empty() and game._finale.is_shown(), "Schlussbild zu kurz")
	_check(_title(game) == ["Sieger", "Spieler 3", "hat alle erwischt"], "Titel des Jägers: %s" % [_title(game)])
	await _wait(1.0)
	_check(_rankings == [expected], "Ergebnis nach dem Schlussbild: %s statt [%s]" % [_rankings, expected])
	_end_round(game)
	# Zeit abgelaufen: alle Überlebenden gemeinsam
	game = await _start_round(4, 3)
	game._eliminate(2, Vector3.FORWARD)
	_run_out(game)
	_check(game.is_ending() and game._end_ranking[0].size() == 2 and game._end_ranking[-1] == [3], "Überlebende: %s" % [game._end_ranking])
	_check(_title(game) == ["Gemeinsamer Sieg", "Die Gejagten", "haben überlebt"], "Titel mehrerer Sieger: %s" % [_title(game)])
	await _frames(3)
	_check(not game._skills._runner_row.visible and game._naehe._level < 1.0, "Ringe im Schlussbild")
	_end_round(game)
	# Nur einer hält durch: Dann steht sein Name da
	game = await _start_round(4, 3)
	game._eliminate(2, Vector3.FORWARD)
	game._eliminate(4, Vector3.FORWARD)
	_run_out(game)
	_check(_title(game) == ["Sieger", "Spieler 1", "hat überlebt"], "Titel eines Überlebenden: %s" % [_title(game)])
	_end_round(game)
	_done.append("finale")


func _title(game: Tung) -> Array:
	return [game._finale._banner.small, game._finale._banner.big, game._finale._banner.note]


## Wer während des Schlussbilds geht, ändert nichts mehr und behält seinen Platz.
func _test_finale_leaving() -> void:
	var game := await _start_round(3, 3)
	for id in [1, 2]:
		game._eliminate(id, Vector3.FORWARD)
	game._check_end()
	var expected: Array = game._end_ranking.duplicate(true)
	NetworkManager.players.erase(3) # der Sieger selbst
	game.on_player_left(3)
	await _wait(0.3)
	_check(game.is_ending() and _rankings.is_empty() and game.still_counts(3), "Weggang im Schlussbild")
	# Das Zeitlimit des Frameworks beendet es sofort und zählt das Ergebnis ganz normal
	_check(game.finish_now() and _rankings == [expected], "Ergebnis nach Weggang: %s" % [_rankings])
	game.force_finish()
	await _wait(0.2)
	_check(_rankings.size() == 1, "Ergebnis kommt doppelt")
	_end_round(game)
	# Geht der Jäger mitten in der Runde, gewinnen die Gejagten, mit Schlussbild
	game = await _start_round(3, 3)
	NetworkManager.players.erase(3)
	game.on_player_left(3)
	_check(game.is_ending() and game._end_ranking[0].size() == 2, "Jäger geht: %s" % [game._end_ranking])
	_end_round(game)
	_done.append("weggang")


func _test_finale_limit() -> void:
	# force_finish() muss sofort liefern, auch wenn noch Zeit wäre
	var game := await _start_round(4, 3)
	game.force_finish()
	_check(_rankings.size() == 1 and game.is_finished(), "force_finish liefert nicht sofort")
	_end_round(game)
	# Kurz vor dem Zeitlimit: Ergebnis kommt vorher
	game = await _start_round(4, 3, 2.0)
	var before := GameManager.get_phase_time_left()
	_run_out(game)
	var after := GameManager.get_phase_time_left()
	_check(game.is_ending() and game._finale.is_shown() and _rankings.is_empty(), "kein kurzes Schlussbild")
	# Geplantes Ende gegen die Restzeit in genau diesem Augenblick, nicht gegen die Wanduhr nach dem Warten: Beide
	# Uhren (finish_after, finale.gd) enden vor dem Zeitlimit und verschenken trotzdem keine Zeit
	var timers := game.get_children().filter(func(node: Node) -> bool:
		return node is Timer and (node as Timer).timeout.is_connected(game.finish_now))
	_check(timers.size() == 1, "Wartezeit von finish_after: %d Uhren" % timers.size())
	for planned: Array in [[(timers[0] as Timer).wait_time, 0.2], [game._finale._left, Finale.RESERVE]]:
		_check(planned[0] <= before - planned[1] + 0.001 and planned[0] >= after - planned[1] - 0.001,
				"Schlussbild %.3f s bei %.3f bis %.3f s Restzeit" % [planned[0], after, before])
	var expected: Array = game._end_ranking.duplicate(true)
	await _wait(1.8) # Spielzeit wie bei den beiden Uhren, sie ruckelt also mit
	_check(_rankings == [expected], "Ergebnis kommt nicht vor dem Zeitlimit: %s" % [_rankings])
	_end_round(game)
	_done.append("zeitlimit")
