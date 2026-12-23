extends Node
## Test der Rückmeldung und des Schlussbilds von „Kaiju-Alarm“ ohne Fenster (als Szene, braucht die Autoloads):
##   godot --headless --path . res://tools/kaiju_melder_test.tscn
## Endet mit 0 (alles gut) oder 1. Die Regeln selbst prüft tools/kaiju_alarm_test.tscn.
## Geprüft: Trefferkreuz und Schadensbogen (nur beim Betroffenen), eigener Schaden mit Platz, Startmeldung je Rolle,
## Wegweiser zu freien Fahrzeugen, Sirene, Dampf, Schlussbild (Dauer, Rangliste genau einmal, Abbruch, Weggang).

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/kaiju_alarm/kaiju_alarm.tscn")
const Kaiju := preload("res://minigames/kaiju_alarm/kaiju_alarm.gd")
const Rules := preload("res://minigames/kaiju_alarm/kaiju_rules.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const Melder := preload("res://minigames/kaiju_alarm/kaiju_melder.gd")

var _failed := 0
var _checks := 0
var _done := 0
var _rankings: Array = []


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in range(1, 13):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 10000.0
	GameManager._phase_end_msec = Time.get_ticks_msec() + 3600000 # sonst entfällt das Schlussbild
	await _frames(2)
	await _test_hits()
	await _test_hurt()
	await _test_intro()
	await _test_guides()
	await _test_tension()
	await _test_finale_army()
	await _test_finale_monster()
	await _test_finale_cut()
	_check(_done == 8, "nicht bis zum Ende gekommen: %d" % _done)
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


func _start(count: int, monster: int) -> Kaiju:
	_rankings = []
	var game: Kaiju = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	game.info = MinigameRegistry.get_info("kaiju_alarm")
	game.forced_monster = monster
	game.forced_seed = 12345
	NetworkManager._last_requests.clear()
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void: _rankings.append(ranking))
	game.setup(game.players, [])
	await _frames(2)
	game.start()
	return game


func _stop(game: Kaiju) -> void:
	game.queue_free()
	await _frames(2)
	_done += 1


func _put(game: Kaiju, id: int, pos: Vector3) -> void:
	var avatar := game._avatars.get_avatar(id)
	avatar.teleport(pos, 0.0)
	if not avatar.is_local:
		avatar.apply_remote(pos, 0.0, "idle")
	game._avatars._latest[id] = [pos, 0.0, "idle", 0.0]


func _fire(game: Kaiju, id: int, aside := 0.0) -> void:
	game._next_fire.clear()
	var from := game._unit_pos(id) + Vector3(0, Rules.EYE_Y, 0)
	var aim := Rules.aim_angles(from, game._unit_pos(game._monster) + Vector3(0, 8, 0))
	game._server_fire(id, aim.x + aside, aim.y)


func _test_hits() -> void:
	var game := await _start(4, 2)
	_put(game, 2, Vector3(-12, 0, -76)) # freie Sicht die Straße entlang
	for id in [1, 3, 4]:
		_put(game, id, Vector3(-14.0 + id, 0, -40))
	var line: Melder.DamageLine = game._melder.damage
	_check(line.text() == "Dein Schaden 0", "Anzeige am Anfang: %s" % line.text())
	_fire(game, 1, 0.6)
	_check(not game._melder.marks.is_hit_visible(), "Kreuz trotz Fehlschuss")
	_fire(game, 3)
	_check(not game._melder.marks.is_hit_visible(), "Kreuz beim Treffer eines anderen")
	_check(line.text() == "Dein Schaden 0", "fremder Schaden gezählt")
	_fire(game, 1)
	_check(game._melder.marks.is_hit_visible(), "kein Kreuz beim eigenen Treffer")
	_check(line.text() == "Dein Schaden 4 · Platz 1", "Gleichstand teilt Platz 1: %s" % line.text())
	_fire(game, 3)
	_check(line.text() == "Dein Schaden 4 · Platz 2", "überholt: %s" % line.text())
	_check(game._melder.marks.arc_count() == 0, "Schadensbogen beim Schützen")
	await _stop(game)


func _test_hurt() -> void:
	# Das Monster sieht, woher es beschossen wird, und hat keine Schadenszeile
	var game := await _start(4, 1)
	_check(game._melder.damage == null, "Monster hat eine Schadenszeile")
	_put(game, 1, Vector3(0, 0, -76))
	_put(game, 2, Vector3(0, 0, -40))
	_put(game, 3, Vector3(40, 0, -76))
	_fire(game, 2)
	_fire(game, 3)
	_check(game._melder.marks.arc_count() == 2, "Bögen am Monster: %d" % game._melder.marks.arc_count())
	_check(not game._melder.marks.is_hit_visible(), "Trefferkreuz beim Beschossenen")
	await _stop(game)
	# Soldat: Einsteigen ist kein Schaden, ein Hieb schon, der eines anderen nicht
	game = await _start(4, 2)
	_put(game, 2, Vector3(0, 0, 0))
	_put(game, 1, Rules.TANK_SPOTS[0])
	game._tanks[0]["hp"] = 50.0
	game._server_interact(1)
	_check(game._unit[1] == Rules.Unit.TANK and game._melder.marks.arc_count() == 0, "Bogen beim Einsteigen")
	game._protect_until.clear()
	game._hurt_unit(3, 5.0)
	_check(game._melder.marks.arc_count() == 0, "Bogen beim Treffer eines anderen")
	game._hurt_unit(1, 20.0)
	_check(game._melder.marks.arc_count() == 1, "kein Bogen beim Treffer am eigenen Panzer")
	_check((game._melder.marks._arcs[0]["from"] as Vector3).is_finite(), "Bogen ohne Richtung")
	game._melder.marks.clear()
	# Absturz: war nicht das Monster, also ohne Richtung
	game._set_unit_all(1, Rules.Unit.JET, 1.0, false, Vector3.ZERO)
	game._flight_time = -1000.0
	game._server_crash(1)
	_check(game._melder.marks.arc_count() == 1 and not (game._melder.marks._arcs[0]["from"] as Vector3).is_finite(), "Absturz zeigt aufs Monster")
	await _stop(game)
	_done -= 1


func _test_intro() -> void:
	GameHelp.forget_all()
	for monster in [1, 2]:
		var game := await _start(4, monster)
		var wanted := "Du bist das MONSTER!" if monster == 1 else "Haltet das Monster auf!"
		_check(game._help.is_card_open() and game._help._card_title.text == wanted, "Karte beim ersten Mal, Monster %d: %s" % [monster, game._help._card_title.text])
		await _stop(game)
		_done -= 1
		game = await _start(4, monster)
		_check(game._help.is_goal_open() and game._help._goal_label.text == wanted, "Startmeldung beim zweiten Mal")
		await _stop(game)
		_done -= 1
	_done += 1


func _test_guides() -> void:
	var game := await _start(6, 2)
	game._elapsed = 1.0
	await _frames(2)
	_check(game._melder._guides.size() == 3 and game._help.marker_count() == 3, "Wegweiser: %s" % [game._melder._guides.keys()])
	_check(not (game._parked_labels["mecha"] as Label3D).visible, "Schild und Wegweiser zugleich")
	# Besetztes Fahrzeug: weiter zum nächsten freien
	var before: Array = game._melder._guides.keys().filter(func(k: String) -> bool: return k.begins_with("tank"))
	game._tanks[int(before[0].substr(4))]["driver"] = 3
	game._mecha["ready"] = false
	await _frames(2)
	_check(not game._melder._guides.has(before[0]) and game._melder._guides.size() == 2, "Pfeil auf besetztes Fahrzeug: %s" % [game._melder._guides.keys()])
	# Daneben: das grüne Schild übernimmt
	_put(game, 1, Rules.JET_SPOTS[0])
	await _frames(3)
	_check(game._board_key == "jet0" and not game._melder._guides.has("jet0") and (game._parked_labels["jet0"] as Label3D).visible, "Schild zum Einsteigen verdeckt")
	game._server_interact(1)
	await _frames(2)
	_check(game._unit[1] == Rules.Unit.JET and game._melder._guides.is_empty(), "Pfeile im Flugzeug")
	await _stop(game)
	game = await _start(6, 2)
	game._elapsed = Melder.GUIDE_TIME + 0.1
	await _frames(2)
	_check(game._help.marker_count() == 0 and (game._parked_labels["mecha"] as Label3D).visible, "Pfeile nach 20 s")
	await _stop(game)
	game = await _start(6, 1)
	game._elapsed = 1.0
	await _frames(2)
	_check(game._help.marker_count() == 0, "Pfeile beim Monster")
	await _stop(game)
	_done -= 2


func _test_tension() -> void:
	var game := await _start(4, 2)
	_ruin(game, 0.36)
	await _frames(2)
	_check(not game._melder._alerted and not game._melder._steam.emitting, "Sirene oder Dampf zu früh")
	_ruin(game, 0.401)
	await _frames(2)
	_check(game._melder._alerted and game._center_label.text.begins_with("Noch 10 %!"), "keine Warnung bei 40 %%: %s" % game._center_label.text)
	game._show_message("", 0.0)
	await _frames(3)
	_check(game._center_label.text == "", "Warnung kommt mehrmals")
	game._monster_hp = game._monster_max * 0.29
	await _frames(2)
	_check(game._melder._steam.emitting, "Monster dampft nicht")
	await _stop(game)


func _ruin(game: Kaiju, share: float) -> void:
	for i in game._city.size():
		if Rules.destruction(game._city, game._srv_hp) >= share:
			break
		game._damage_building(i, 1000.0)
	game._flush_buildings()


## Wartet in Spielzeit auf das Ergebnis und gibt die Dauer zurück.
func _wait_ranking(limit: float) -> float:
	var time := 0.0
	while _rankings.is_empty() and time < limit:
		await get_tree().process_frame
		time += get_process_delta_time()
	return time


func _test_finale_army() -> void:
	var info := MinigameRegistry.get_info("kaiju_alarm")
	_check(Rules.time_limit(12) + Kaiju.FINALE_TIME + 1.0 < info.max_duration, "Schlussbild passt nicht mehr ins Zeitlimit")
	var game := await _start(4, 2)
	_put(game, 2, Vector3(0, 0, -76))
	_put(game, 1, Vector3(0, 0, -40))
	game._monster_hp = 1.0
	_fire(game, 1)
	_check(game._game_over and _rankings.is_empty(), "Ergebnis sofort statt nach dem Schlussbild")
	_check(not game._hud.get_parent().visible, "Anzeigen im Schlussbild")
	_check(game._finale._banner.note == "Das Monster ist besiegt", "Text: %s" % game._finale._banner.note)
	_check(game._finale._banner.big == "Die Armee" and game._finale._banner.small == "Gemeinsamer Sieg",
			"Titel der Armee: %s / %s" % [game._finale._banner.small, game._finale._banner.big])
	var hp := game._monster_hp
	_fire(game, 3)
	_check(game._monster_hp == hp, "Schüsse zählen im Schlussbild")
	game.on_player_left(4) # im Schlussbild gehen ändert nichts
	Engine.time_scale = 4.0
	var time := await _wait_ranking(8.0)
	Engine.time_scale = 1.0
	_check(absf(time - Kaiju.FINALE_TIME) < 0.8, "Schlussbild dauert %.1f s" % time)
	var body := game._avatars.get_avatar(2).character
	_check(absf(absf(body.rotation.x) + absf(body.rotation.z) - PI / 2.0) < 0.05, "Monster liegt nicht: %s" % body.rotation)
	await _frames(5)
	_check(_rankings.size() == 1 and _rankings[0].size() == 2 and _rankings[0][1] == [2], "Rangliste: %s" % [_rankings])
	await _stop(game)


func _test_finale_monster() -> void:
	var game := await _start(4, 2)
	_ruin(game, 0.51)
	await get_tree().physics_frame
	await _frames(2)
	_check(game._game_over and game._monster_won and _rankings.is_empty(), "Monster gewinnt nicht")
	_check(game._finale._banner.big == game.get_player_name(2) and game._finale._banner.small == "Sieger",
			"Titel des Monsters: %s / %s" % [game._finale._banner.small, game._finale._banner.big])
	Engine.time_scale = 4.0
	while game.get_node("Schluss")._time < 2.0:
		await get_tree().process_frame
	var model := game._avatars.get_avatar(2).character.get_node("Model")
	_check(model.get_node("ArmL").rotation.x > 1.8 and model.get_node("Head").rotation.x > 0.3, "Monster brüllt nicht")
	game.on_player_left(2) # der Sieger geht mitten im Bild
	await _wait_ranking(8.0)
	Engine.time_scale = 1.0
	_check(_rankings.size() == 1 and _rankings[0][0] == [2], "Rangliste nach Weggang: %s" % [_rankings])
	await _stop(game)
	# Monster geht mitten im Spiel: Bild mit den Soldaten, Ergebnis kommt
	game = await _start(4, 2)
	game.on_player_left(2)
	_check(game._game_over and game._finale.is_running() and not game.has_node("Schluss"), "Weggang des Monsters")
	_check(game._finale._banner.big == "Die Armee", "Titel ohne Monster: %s" % game._finale._banner.big)
	Engine.time_scale = 4.0
	await _wait_ranking(8.0)
	Engine.time_scale = 1.0
	_check(_rankings.size() == 1, "kein Ergebnis nach dem Weggang des Monsters")
	await _stop(game)
	_done -= 1


## Zeitlimit des Frameworks: sofort ein Ergebnis, auch mitten im Schlussbild, und nur eins.
func _test_finale_cut() -> void:
	var game := await _start(4, 2)
	game.force_finish()
	_check(_rankings.size() == 1, "force_finish ohne sofortiges Ergebnis")
	await _stop(game)
	game = await _start(4, 2)
	game._time_left = 0.0
	await get_tree().physics_frame
	await _frames(2)
	_check(game._finale.is_running() and _rankings.is_empty(), "Zeit um: kein Schlussbild")
	game.force_finish()
	await _frames(3)
	_check(_rankings.size() == 1, "force_finish im Schlussbild: %d Ergebnisse" % _rankings.size())
	await _stop(game)
	_done -= 1
