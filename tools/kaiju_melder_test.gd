extends Node
## Test der Rückmeldung und des Schlussbilds von „Kaiju-Alarm“ ohne Fenster (als Szene, braucht die Autoloads):
##   godot --headless --path . res://tools/kaiju_melder_test.tscn
## Endet mit 0 (alles gut) oder 1. Die Regeln selbst prüft tools/kaiju_alarm_test.tscn.
## Geprüft: Trefferkreuz und Schadensbogen (nur beim Betroffenen), eigener Schaden mit Platz, Startmeldung je Rolle,
## Wegweiser zum nächsten freien Fahrzeug (nur wer noch nie eingestiegen ist), Sirene, Dampf, Schlussbild (Dauer, Rangliste genau einmal, Abbruch, Weggang),
## letzte Runde der Partie (Armee nach Schaden gereiht, Ansage, Punkte).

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
	await _test_last_round()
	_check(_done == 9, "nicht bis zum Ende gekommen: %d" % _done)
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
	GameHelp.forget_all()
	var game := await _start(6, 2)
	game._elapsed = 1.0
	await _frames(2)
	var melder: Melder = game._melder
	var first: String = melder._guide
	_check(first != "" and game._help.marker_count() == 1 and game._help.step_text() != "", "Wegweiser für Neulinge fehlt")
	_check(not (game._parked_labels[first] as Label3D).visible, "Schild und Wegweiser zugleich")
	# Es ist das nächste freie Fahrzeug
	var from := game._avatars.local_avatar.global_position
	for key: String in ["tank0", "jet0", "mecha"]:
		_check(from.distance_to(game._parked_node(key).global_position) + 0.1 >= from.distance_to(game._parked_node(first).global_position),
				"%s ist näher als %s" % [key, first])
	# Nimmt es ein anderer: weiter zum nächsten freien, ist keins frei: kein Pfeil
	for tank: Dictionary in game._tanks:
		tank["driver"] = 3
	await _frames(2)
	_check(melder._guide != "" and not melder._guide.begins_with("tank") and game._help.marker_count() == 1, "Pfeil auf besetztes Fahrzeug: " + melder._guide)
	game._mecha["ready"] = false
	for jet: Dictionary in game._jets:
		jet["ready"] = false
	await _frames(2)
	_check(melder._guide == "" and game._help.marker_count() == 0 and game._help.step_text() == "", "Pfeil ohne freies Fahrzeug")
	game._jets[0]["ready"] = true
	# Nach 20 s ist er immer noch da
	game._elapsed = 60.0
	await _frames(2)
	_check(melder._guide == "jet0", "Pfeil verschwindet, bevor man eingestiegen ist")
	# Daneben: das grüne Schild übernimmt
	_put(game, 1, Rules.JET_SPOTS[0])
	await _frames(3)
	_check(game._board_key == "jet0" and melder._guide == "" and (game._parked_labels["jet0"] as Label3D).visible, "Schild zum Einsteigen verdeckt")
	game._server_interact(1)
	await _frames(2)
	_check(game._unit[1] == Rules.Unit.JET and not melder.guiding and game._help.marker_count() == 0, "Pfeil im Flugzeug")
	# Wieder zu Fuß: Der Schritt ist getan
	game._set_unit_all(1, Rules.Unit.FOOT, Rules.UNIT_HP[Rules.Unit.FOOT], true, Vector3(0, 0, 80))
	await _frames(3)
	_check(game._help.marker_count() == 0 and not GameHelp.is_new(Melder.GUIDE_KEY), "Pfeil nach dem ersten Einsteigen")
	await _stop(game)
	# Kenner: nie ein Pfeil
	game = await _start(6, 2)
	game._elapsed = 1.0
	await _frames(2)
	_check(game._help.marker_count() == 0 and game._help.step_text() == "" and (game._parked_labels["mecha"] as Label3D).visible, "Pfeil bei Kennern")
	await _stop(game)
	GameHelp.forget_all()
	game = await _start(6, 1)
	game._elapsed = 1.0
	await _frames(2)
	_check(game._help.marker_count() == 0, "Pfeil beim Monster")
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


## Letzte Runde: Auch bei einem Sieg der Armee zählt der Schaden, damit jeder allein vorn landen kann.
func _test_last_round() -> void:
	var before := [GameManager.round_index, GameManager.rounds_total]
	GameHelp.forget_all()
	for total: int in [1, 3]: # auch in kurzen Partien ohne Finale
		GameManager.rounds_total = total
		GameManager.round_index = total
		# Schüsse über den Server, 3 fällt danach aus, 5 geht, der letzte Schuss zählt nur mit dem Rest
		var game := await _start(6, 2)
		var note: Label = game._help._card_team if total == 1 else game._help._team_label
		_check(note.is_visible_in_tree() and note.text.contains("meiste Schaden"), "Ansage der Wertung fehlt: %s" % note.text)
		_put(game, 2, Vector3(-12, 0, -76))
		for id in [1, 3, 4, 5, 6]:
			_put(game, id, Vector3(-15.0 + id, 0, -40))
		for shots: Array in [[3, 3], [5, 5], [1, 1], [4, 1]]:
			for i in shots[1]:
				_fire(game, shots[0])
		game._hurt_unit(3, 100.0)
		_check(game._unit[3] == Rules.Unit.DOWN, "Vorbereitung: Soldat 3 steht noch")
		game.on_player_left(5)
		_check(is_equal_approx(game._monster_max - game._monster_hp, 40.0) and game._damage[3] == 12.0 and game._damage[5] == 20.0
				and game._damage[1] == 4.0, "Schaden nicht vollständig gezählt: %s" % game._damage)
		game._monster_hp = 1.0
		_fire(game, 1)
		_check(game._game_over and not game._monster_won and game._damage[1] == 5.0, "Armee gewinnt nicht: %s" % game._damage)
		_check(game._finale._banner.big == "Spieler 3" and game._finale._banner.small == "Sieger"
				and game._finale._banner.note == "Das Monster ist besiegt · meister Schaden: 12",
				"Titel: %s / %s / %s" % [game._finale._banner.small, game._finale._banner.big, game._finale._banner.note])
		game._finale.finish_now()
		_check(_rankings == [[[3], [1], [4], [6], [2], [5]]], "Reihenfolge nach Schaden: %s" % [_rankings])
		_check(_points(game, 5) == ([[3, 10], [1, 7], [4, 5], [6, 3], [2, 2]] if total == 1 else [[3, 20], [1, 14], [4, 10], [6, 6], [2, 4]]),
				"Punkte: %s" % [_points(game, 5)])
		await _stop(game)
	# Gleicher Schaden teilt den Platz, die Zeit läuft ab
	var game := await _start(5, 2)
	game._damage.merge({ 1: 40.0, 3: 90.0, 4: 90.0, 5: 0.0 }, true)
	game._monster_hp = game._monster_max * 0.5
	game._end(false)
	_check(game._finale._banner.small == "Gleichstand" and game._finale._banner.big == "Spieler 3 & Spieler 4", "Titel bei Gleichstand: %s" % game._finale._banner.big)
	game._finale.finish_now()
	_check(_rankings == [[[3, 4], [1], [5], [2]]], "Gleichstand: %s" % [_rankings])
	await _stop(game)
	# Das Monster gewinnt: wie immer
	for last: bool in [true, false]:
		GameManager.round_index = 3 if last else 2
		game = await _start(4, 2)
		game._damage.merge({ 1: 40.0, 3: 90.0, 4: 40.0 }, true)
		game._end(true)
		_check(game._finale._banner.big == "Spieler 2", "Titel beim Sieg des Monsters")
		game._finale.finish_now()
		_check(_rankings == [[[2], [3], [1, 4]]], "Sieg des Monsters (letzte Runde %s): %s" % [last, _rankings])
		await _stop(game)
	# Normale Runde: gemeinsamer Sieg, alte Ansage
	game = await _start(4, 2)
	_check(not game._help._team_label.text.contains("Schaden"), "Ansage in einer normalen Runde: %s" % game._help._team_label.text)
	game._damage.merge({ 1: 40.0, 3: 90.0, 4: 10.0 }, true)
	game._end(false)
	_check(game._finale._banner.big == "Die Armee" and game._finale._banner.note == "Die Stadt ist gerettet", "Titel in einer normalen Runde")
	game._finale.finish_now()
	_check(_rankings == [[[1, 3, 4], [2]]], "normale Runde: %s" % [_rankings])
	await _stop(game)
	GameManager.round_index = before[0]
	GameManager.rounds_total = before[1]
	_done -= 5


## Punkte aus der echten Wertung des GameManagers: [Spieler, Punkte] nach Platz, ohne den, der gegangen ist.
func _points(game: Kaiju, gone: int) -> Array:
	GameManager.participants = game.players.duplicate()
	GameManager._round_names.clear()
	GameManager._scores.clear()
	for id in game.players:
		GameManager._round_names[id] = GameManager._ensure_score_entry(id)
	var info: Dictionary = NetworkManager.players[gone]
	NetworkManager.players.erase(gone)
	var results: Array = GameManager._score_round(_rankings[0])
	NetworkManager.players[gone] = info
	return results.filter(func(r: Dictionary) -> bool: return r["id"] != gone).map(func(r: Dictionary) -> Array: return [r["id"], r["points"]])
