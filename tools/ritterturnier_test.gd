extends Node
## Test des Ritterturniers ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/ritterturnier_test.tscn
## Prüft Regeln (Zeiger, Wertung, Bahn), die Lanzen-Prüfung des Servers, Abwurf, Punkte nach
## drei Ritten, Stechen, Abgang eines Spielers, den Bot, ein ganzes Turnier und den Probe-Ritt
## für Neulinge (Hilfen im Spiel).
## Endet mit 0 (alles gut) oder 1.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/ritterturnier/ritterturnier.tscn")
const Rules := preload("res://minigames/ritterturnier/ritter_rules.gd")
const ServerClock := preload("res://minigames/shared/server_clock.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")

var _failed := 0
var _checks := 0


func _ready() -> void:
	# Host ohne Netzwerk: Anfragen und Eingaben landen direkt beim „Server“
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in range(1, 7):
		NetworkManager.players[id] = { "name": "Ritter %d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
	await _frames(2)
	# Der Spieler hier kennt das Turnier schon (sonst gäbe es vorher einen Probe-Ritt, siehe _test_practice)
	GameHelp.forget_all()
	GameHelp.mark_seen("ritterturnier")
	_test_info()
	_test_aim()
	_test_lane()
	_test_scoring()
	await _test_lock()
	await _test_unhorse()
	await _test_points()
	await _test_tiebreak()
	await _test_left()
	await _test_bot()
	await _test_tournament()
	await _test_practice()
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


# --- Regeln --------------------------------------------------------------------------

func _test_info() -> void:
	var info := MinigameRegistry.get_info("ritterturnier")
	_check(info != null, "nicht angemeldet")
	if info == null:
		return
	_check(info.supports_solo and not info.supports_teams, "nicht nur solo")
	_check(info.min_players == 2 and info.max_players == 12, "Spielerzahl %d–%d" % [info.min_players, info.max_players])
	_check(not Keybinds.fill(info.controls).contains("{"), "Platzhalter in der Steuerung")
	_check(MinigameRegistry.all_infos().any(func(i: MinigameInfo) -> bool: return i.id == "ritterturnier"),
			"fehlt im Menü des Spielleiters")


## Zeiger: Dreieckswelle in [-1, 1], überall gleich schnell, jede Zone erreichbar.
func _test_aim() -> void:
	var low := INF
	var high := -INF
	var fastest := 0.0
	var zones := {}
	for step in 2000:
		var t := step * 0.001
		var v := Rules.aim(0.3, Rules.BASE_RATE, t)
		low = minf(low, v)
		high = maxf(high, v)
		fastest = maxf(fastest, absf(Rules.aim(0.3, Rules.BASE_RATE, t + 0.001) - v) / 0.001)
		zones[Rules.points(v)] = true
	_check(low < -0.99 and high > 0.99 and low >= -1.0 and high <= 1.0, "Zeiger reicht nicht von Rand zu Rand: %.2f bis %.2f" % [low, high])
	_check(fastest <= 4.0 * Rules.BASE_RATE + 0.01, "Zeiger springt: %.2f/s" % fastest)
	_check(zones.size() == 4, "nicht jede Zone erreichbar: %s" % [zones.keys()])
	# Volltreffer-Fenster: lang genug für Menschen, kurz genug, dass es Können braucht
	var window := 2.0 * Rules.FULL / (4.0 * Rules.BASE_RATE)
	_check(window > 0.06 and window < 0.15, "Volltreffer-Fenster %.3f s" % window)
	_check(Rules.rate(0) < Rules.rate(1) and Rules.rate(1) < Rules.rate(2) and Rules.rate(50) == Rules.MAX_RATE,
			"Zeiger wird nicht schneller")
	_check(Rules.points(0.0) == 3 and Rules.points(-0.2) == 2 and Rules.points(0.5) == 1 and Rules.points(-0.9) == 0,
			"Zonen falsch")
	# Zonen werden von Ritt zu Ritt schmaler, mit Untergrenze
	var prev := 2.0
	for stage in 12:
		var sc := Rules.zone_scale(1 + stage / Rules.PASSES, stage % Rules.PASSES)
		_check(sc <= prev and sc >= Rules.MIN_ZONE_SCALE, "Zonenbreite %d: %.2f" % [stage, sc])
		prev = sc
	_check(Rules.zone_scale(1, 0) == 1.0 and is_equal_approx(Rules.zone_scale(50, 0), Rules.MIN_ZONE_SCALE)
			and Rules.zone_scale(2, 0) < Rules.zone_scale(1, 2), "Zonenbreite Anfang/Ende/Rundenwechsel")
	_check(Rules.points(0.1, Rules.MIN_ZONE_SCALE) == 2 and Rules.points(0.3, Rules.MIN_ZONE_SCALE) == 1
			and Rules.points(0.5, Rules.MIN_ZONE_SCALE) == 0 and Rules.points(0.05, Rules.MIN_ZONE_SCALE) == 3,
			"Zonen bei Mindestbreite falsch")
	_check(Rules.points_text(0.1, true, Rules.MIN_ZONE_SCALE) == "Treffer", "Text bei schmalen Zonen")
	_check(Rules.points_text(0.0, false) == "Lanze nicht gesenkt" and Rules.points_text(0.0, true) == "Volltreffer",
			"Texte falsch")


## Bahn: beide treffen sich zum Zusammenstoß in der Mitte, links an links vorbei, mit Planke dazwischen.
func _test_lane() -> void:
	for i in 2:
		_check(absf(Rules.ground(i, 0.0).x) == Rules.LANE_HALF, "Reiter %d startet woanders" % i)
		_check(absf(Rules.ground(i, Rules.IMPACT).x) < 0.01, "Reiter %d nicht zum Zusammenstoß in der Mitte" % i)
		_check(absf(Rules.ground(i, 0.0).z) >= 0.9, "Reiter %d zu nah an der Planke" % i)
	_check(Rules.ground(0, 1.0).z * Rules.ground(1, 1.0).z < 0.0, "beide auf derselben Seite")
	# Links an links: Der Gegner ist für Reiter 0 (nach +x) links, also bei -z … nein, +z ist rechts von -x
	var forward := Vector3(-sin(Rules.heading(0)), 0, -cos(Rules.heading(0)))
	var left := Vector3(forward.z, 0, -forward.x)
	_check(is_equal_approx(forward.x, 1.0), "Reiter 0 schaut nicht nach +x")
	_check((Rules.ground(1, 1.0) - Rules.ground(0, 1.0)).dot(left) > 0.0, "nicht links an links vorbei")
	var last := -1.0
	var forward_only := true
	for step in 120:
		var d := Rules.distance(step * 0.05)
		forward_only = forward_only and d >= last
		last = d
	_check(forward_only, "Pferd läuft rückwärts")
	_check(is_equal_approx(Rules.distance(Rules.IMPACT + 5.0), Rules.distance(Rules.IMPACT + Rules.BRAKE)), "bremst nicht bis zum Stand")
	_check(Rules.pace(Rules.IMPACT + 5.0) == 0.0 and Rules.pace(Rules.IMPACT - 0.1) == 1.0 and Rules.pace(-1.0) == 0.0,
			"Gangart passt nicht")
	_check(Rules.distance(Rules.IMPACT + 5.0) < Rules.LANE_HALF * 2.0 + 3.0, "reitet in das Zelt")


func _test_scoring() -> void:
	_check(Rules.unhorsed(3, 2) == 1 and Rules.unhorsed(0, 3) == 0 and Rules.unhorsed(3, 3) == -1 and Rules.unhorsed(2, 1) == -1,
			"Abwurf falsch")
	_check(Rules.decide([4, 2], [0.0, 0.0], 2) == -1, "entscheidet vor drei Ritten")
	_check(Rules.decide([4, 5], [0.0, 0.0], 3) == 1, "höhere Summe gewinnt nicht")
	_check(Rules.decide([4, 4], [0.1, 0.9], 3) == -1, "kein Stechen bei Gleichstand")
	_check(Rules.decide([8, 8], [0.9, 0.1], Rules.PASSES + Rules.EXTRA_PASSES) == 1, "Genauigkeit entscheidet nicht")
	_check(Rules.decide([8, 8], [0.5, 0.5], Rules.PASSES + Rules.EXTRA_PASSES) == -2, "kein Los bei völligem Gleichstand")


# --- Im Spiel ------------------------------------------------------------------------

func _start(count := 2) -> Minigame:
	var game: Minigame = GameScene.instantiate()
	game.info = MinigameRegistry.get_info("ritterturnier")
	for id in range(1, count + 1):
		game.players.append(id)
	add_child(game)
	game.setup(game.players, [])
	game.start()
	return game


## Ritt läuft seit seconds Sekunden.
func _charge(game: Minigame, seconds := 1.0) -> void:
	game._start = ServerClock.local() - seconds
	game._state = game.State.CHARGE


func _impact(game: Minigame, a: float, b: float) -> void:
	_charge(game)
	game._locks = { 0: a, 1: b }
	game._impact()


func _test_lock() -> void:
	var game := _start()
	await _frames(3)
	_check(game._state == game.State.INTRO and game._duel.size() == 2, "kein Duell")
	var me: int = game._duel.find(1)
	for i in 2:
		var c: Character = game._characters[game._duel[i]]
		_check(c.position.distance_to(Rules.ground(i, 0.0) + Vector3.UP * Rules.RIDER_HEIGHT) < 0.01, "Ritter %d steht nicht am Start" % i)
		_check(c.get_node("Model/LegL").rotation.z < -0.4, "Ritter %d sitzt nicht rittlings" % i)
		_check(game._horses[i].visible and game._horses[i].position.is_equal_approx(Rules.ground(i, 0.0)), "Pferd %d fehlt" % i)
		_check((game._gear[game._duel[i]]["lance"] as Node3D).visible, "keine Lanze")
	_check(game._meter.visible, "kein Zeiger für den eigenen Ritter")
	# Vor dem Start zählt nichts
	game._rpc_lock(ServerClock.local())
	_check(game._locks.is_empty(), "Lanze vor dem Start gesenkt")
	_charge(game, 1.0)
	await _frames(2)
	var c: Character = game._characters[1]
	_check(c.position.distance_to(Rules.ground(me, game._elapsed()) + Vector3.UP * Rules.RIDER_HEIGHT) < 0.2, "Ritter reitet nicht mit")
	game._rpc_lock(NAN)
	_check(game._locks.is_empty(), "NaN zählt")
	# Uralte Zeit: höchstens MAX_REWIND zurück
	var now := ServerClock.local()
	game._rpc_lock(now - 5.0)
	var earliest := Rules.aim(game._phases[me], game._rate, now - game.MAX_REWIND - game._start)
	_check(game._locks.has(me) and absf(game._locks[me] - earliest) < 0.02, "Zeit nicht begrenzt: %s statt %.3f" % [game._locks.get(me), earliest])
	var first: float = game._locks[me]
	game._rpc_lock(ServerClock.local())
	_check(game._locks[me] == first, "zweimal gesenkt")
	game.free()
	# Lokal: Taste senkt sofort, Server bekommt dieselbe Zeit
	game = _start()
	await _frames(2)
	me = game._duel.find(1)
	_charge(game, 0.8)
	await _frames(1)
	game._try_lock()
	_check(game._locked_local and game._locks.has(me) and absf(game._locks[me] - game._local_value) < 0.05,
			"eigene Anzeige und Server-Wert weichen ab")
	game.free()


func _test_unhorse() -> void:
	var game := _start()
	var ends: Array = []
	game.finished.connect(func(ranking: Array) -> void: ends.append(ranking))
	await _frames(2)
	var a: int = game._duel[0]
	var b: int = game._duel[1]
	_impact(game, 0.05, 0.5) # Volltreffer gegen Streifschuss
	_check(game._state == game.State.RESULT and game._next_round == [a], "Volltreffer wirft nicht ab")
	_check(game._fallen == b, "Verlierer fällt nicht")
	await get_tree().create_timer(0.8).timeout
	_check(game._center_label.text.contains("Volltreffer (3)"), "letzter Treffer nicht zu lesen: %s" % game._center_label.text)
	var loser: Character = game._characters[b]
	_check(loser.position.y < 0.5 and absf(loser.position.z) > Rules.LANE_SIDE * 1.5, "Verlierer liegt nicht neben der Bahn")
	_check(is_equal_approx((game._gear[a]["tip"] as Node3D).scale.z, 0.35), "Lanze des Siegers nicht zersplittert")
	await get_tree().create_timer(0.6).timeout
	_check(game._center_label.text == "%s gewinnt!" % game.get_player_name(a) and game._characters[a].anim == "cheer",
			"Sieger kommt nicht: %s" % game._center_label.text)
	game._timer = 0.0
	await _frames(2)
	_check(game.is_ending() and ends.is_empty(), "Ergebnistafel kommt sofort")
	game.finish_now()
	_check(ends.size() == 1 and ends[0].size() == 2 and ends[0][0] == [a], "Wertung: %s" % [ends])
	game.free()
	# Beide voll: niemand fällt
	game = _start()
	await _frames(2)
	_impact(game, 0.0, -0.1)
	_check(game._state == game.State.PASS_RESULT and game._fallen == -1 and game._totals == [3, 3], "beide voll, trotzdem Abwurf")
	game.free()


## Ohne Abwurf: drei Ritte, die Summe zählt.
func _test_points() -> void:
	var game := _start()
	await _frames(2)
	var b: int = game._duel[1]
	for ride in 3:
		_check(game._pass == ride, "Ritt %d fehlt" % (ride + 1))
		_impact(game, 0.9, 0.2) # 0 gegen 2
		if ride < 2:
			_check(game._state == game.State.PASS_RESULT, "nach Ritt %d schon entschieden" % (ride + 1))
			game._timer = 0.0
			await _frames(2)
			_check(game._state == game.State.INTRO and game._locks.is_empty(), "nächster Ritt beginnt nicht")
			_check(game._characters[game._duel[0]].position.distance_to(Rules.ground(0, 0.0) + Vector3.UP * Rules.RIDER_HEIGHT) < 0.01,
					"Ritter nicht zurück am Start")
	_check(game._state == game.State.RESULT and game._next_round == [b] and game._totals == [0, 6], "Summe entscheidet nicht")
	game.free()
	# Lanze nicht gesenkt: null Punkte
	game = _start()
	await _frames(2)
	_charge(game)
	game._locks = { 1: 0.4 }
	game._impact()
	_check(game._totals == [0, 1], "ohne Lanze Punkte: %s" % [game._totals])
	game.free()


func _test_tiebreak() -> void:
	var game := _start()
	await _frames(2)
	for ride in Rules.PASSES + Rules.EXTRA_PASSES:
		_impact(game, 0.3 if ride > 0 else 0.2, -0.3) # immer 2 gegen 2, a ist einmal genauer
		if ride < Rules.PASSES + Rules.EXTRA_PASSES - 1:
			_check(game._state == game.State.PASS_RESULT, "nach Ritt %d bei Gleichstand entschieden" % (ride + 1))
			game._timer = 0.0
			await _frames(2)
			if ride == Rules.PASSES - 1:
				_check(game._sub_label.text.contains("Stechen"), "Stechen nicht angesagt")
	_check(game._state == game.State.RESULT and game._next_round == [game._duel[0]], "Genauigkeit entscheidet nicht")
	game.free()


func _test_left() -> void:
	var game := _start()
	await _frames(2)
	_charge(game)
	game.on_player_left(2)
	_check(game._state == game.State.RESULT and game._next_round == [1], "Gegner weg, Duell hängt")
	game.free()
	NetworkManager.players[2] = { "name": "Ritter 2", "color": 2, "ready": true, "order": 2, "cosmetics": {} }


## Der Bot senkt die Lanze selbst und trifft meistens.
func _test_bot() -> void:
	var points := 0
	for run in 4:
		var game := _start()
		game._is_bot = true
		await _frames(2)
		var me: int = game._duel.find(1)
		_charge(game, 0.0)
		var waited := 0.0
		while not game._locks.has(me) and waited < Rules.IMPACT + 0.5:
			await get_tree().process_frame
			waited += get_process_delta_time()
		_check(game._locks.has(me), "Bot senkt die Lanze nicht")
		points += Rules.points(game._locks.get(me, 1.0))
		game.free()
	_check(points >= 6, "Bot trifft kaum: %d Punkte in 4 Ritten" % points)


## Ganzes Turnier zu fünft (Freilos) bis zum Ende; danach sitzen alle, Pferde weg.
func _test_tournament() -> void:
	var game := _start(5)
	var ends: Array = []
	game.finished.connect(func(ranking: Array) -> void: ends.append(ranking))
	var champion := -1
	for duel in 8:
		if game.is_ending():
			break
		await _frames(2)
		champion = game._duel[0]
		_impact(game, 0.0, 1.0)
		game._timer = 0.0
		await _frames(2)
	game.finish_now()
	_check(ends.size() == 1 and ends[0].size() >= 3, "Turnier endet nicht: %s" % [ends])
	if ends.size() == 1:
		_check(ends[0][0] == [champion], "Sieger nicht vorn: %s" % [ends[0]])
		var all: Array = []
		for place: Array in ends[0]:
			all.append_array(place)
		all.sort()
		_check(all == [1, 2, 3, 4, 5], "nicht alle gewertet: %s" % [all])
	await _frames(2)
	_check(not game._horses.any(func(h: Node3D) -> bool: return h.visible), "Pferde bleiben stehen")
	_check(game._characters[champion].anim == "cheer", "Sieger jubelt nicht")
	for id: int in game._characters:
		if id != champion:
			_check(game._characters[id].anim == "sit" and game._characters[id].position.z > 5.0, "Ritter %d sitzt nicht auf der Tribüne" % id)
		# Blick (-Z): Die Tribüne (z > 0) schaut zur Bahn, der Sieger davor zu Tribüne und Kamera
		var facing: Vector3 = -game._characters[id].global_basis.z.normalized()
		_check(facing.dot(Vector3.BACK if id == champion else Vector3.FORWARD) > 0.7,
				"%s %d zeigt den Rücken" % ["Sieger" if id == champion else "Zuschauer", id])
	game.free()
	# Zeitlimit des Frameworks mitten im Ritt
	game = _start(4)
	var stopped: Array = []
	game.finished.connect(func(ranking: Array) -> void: stopped.append(ranking))
	await _frames(2)
	_charge(game)
	game.force_finish()
	game.force_finish()
	_check(stopped.size() == 1 and stopped[0].size() > 0, "Zeitlimit beendet die Runde nicht")
	game.free()


## Neuling: Vor dem ersten Duell üben alle, das zählt nicht; danach beginnt das Turnier wie sonst.
func _test_practice() -> void:
	GameHelp.forget_all()
	var game := _start(4)
	await _frames(2)
	_check(game._state == game.State.PRACTICE and game._duel.is_empty(), "kein Probe-Ritt für einen Neuling")
	_check(game._meter.visible and game._center_label.text.begins_with("Probe-Ritt"), "Probe-Ritt nicht zu sehen")
	_check(game._help.is_card_open(), "keine Erklärung beim ersten Mal")
	_check(not GameHelp.is_new("ritterturnier"), "Erklärung nicht gemerkt")
	# Probe-Stoß: Ergebnis wird gezeigt, nichts zählt
	game._practice_time = 0.0
	game._practice_phase = 0.25 # Zeiger steht genau in der Mitte
	var value := Rules.aim(game._practice_phase, Rules.BASE_RATE, game._practice_time)
	game._practice_lock()
	_check(game._sub_label.text.begins_with(Rules.points_text(value, true, game._zone_scale)), "Probe-Stoß ohne Ergebnis: %s" % game._sub_label.text)
	_check(game._locks.is_empty() and game._score.values().all(func(v: int) -> bool: return v == 0), "Probe zählt")
	# Nach der Probe: erstes Duell wie gewohnt
	game._timer = 0.0
	await _frames(2)
	_check(game._state == game.State.INTRO and game._duel.size() == 2 and game._tour_round == 1, "nach der Probe kein Duell")
	_check(game._meter.visible == game._duel.has(1), "Zeiger nach der Probe falsch")
	game.free()
	# Kennt es jeder: sofort das erste Duell
	game = _start(4)
	await _frames(2)
	_check(game._state == game.State.INTRO and game._duel.size() == 2, "Probe-Ritt, obwohl alle das Turnier kennen")
	_check(not game._help.is_card_open() and game._help.is_goal_open(), "Startmeldung fehlt")
	game.free()
	# Meldung eines fremden Rechners: zählt nur vor dem Start und nur für Teilnehmer
	game = GameScene.instantiate()
	game.info = MinigameRegistry.get_info("ritterturnier")
	game.players.assign([1, 2])
	add_child(game)
	game.setup(game.players, [])
	game._rpc_newcomer(true)
	_check(game._newcomers.has(1), "Neuling nicht vermerkt")
	game.start()
	_check(game._state == game.State.PRACTICE, "Meldung führt nicht zum Probe-Ritt")
	game._newcomers.clear()
	game._rpc_newcomer(true)
	_check(game._newcomers.is_empty(), "Meldung nach dem Start zählt noch")
	game.free()
	GameHelp.mark_seen("ritterturnier")
