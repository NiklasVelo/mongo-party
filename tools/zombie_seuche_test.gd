extends Node
## Test des Minispiels „Zombie-Seuche“ ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/zombie_seuche_test.tscn
## Endet mit 0 (alles gut) oder 1. Der Weg über das echte Netz: tools/zombie_seuche_lauf.sh

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ModeSettings := preload("res://core/mode_settings.gd")
const RemoteMotion := preload("res://core/remote_motion.gd")
const GameScene := preload("res://minigames/zombie_seuche/zombie_seuche.tscn")
const Zombie := preload("res://minigames/zombie_seuche/zombie_seuche.gd")
const Map := preload("res://minigames/zombie_seuche/zombie_map.gd")
const PLAYERS := 12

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
	await _test_map()
	await _test_start()
	await _test_grace()
	await _test_touch()
	await _test_stages()
	await _test_bats()
	await _test_bat_lost()
	await _test_last_healthy()
	await _test_time_up()
	await _test_leaving()
	await _test_three_players()
	await _test_bots()
	# Ein Skriptfehler bricht nur die eine Funktion ab, das darf nicht als bestanden gelten
	_check(_done.size() == 13, "nicht bis zum Ende gekommen: %s" % [_done])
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


## Auf Physik-Ticks warten: Der Server rechnet in `_physics_process`.
func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


## Neue Runde mit count Spielern (Spieler 1 = lokal), zero ist Patient null. grace_over: sofort loslegen.
func _start(count: int, zero: int, grace_over := true) -> Zombie:
	_ranking = []
	var game: Zombie = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	game.info = MinigameRegistry.get_info("zombie_seuche")
	game.forced_zero = zero
	game.no_auto_bats = true
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void: _ranking = ranking)
	game.setup(game.players, [])
	game.start()
	if grace_over:
		game._grace_left = 0.0
	return game


func _stop(game: Zombie) -> void:
	game.queue_free()
	await _frames(2)


## Spieler an eine Stelle stellen (fremde Figuren folgen sonst ihrem Netzwerkzustand).
func _put(game: Zombie, id: int, pos: Vector3) -> void:
	var avatar := game._avatars.get_avatar(id)
	avatar.global_position = pos
	avatar.velocity = Vector3.ZERO
	if not avatar.is_local:
		avatar.apply_remote(pos, 0.0, "idle")


## Alle weit auseinander parken (Abstand 3 m auf einer Linie), nur die Genannten nicht.
func _park(game: Zombie, except: Array) -> void:
	var i := 0
	for id in game.players:
		if not except.has(id):
			_put(game, id, _free_spot(game, i))
			i += 1


## Freie Stellen in einer Reihe am Rand, weit weg vom Brunnen (für parkende Spieler).
func _free_spot(game: Zombie, i: int) -> Vector3:
	var found := 0
	var half: float = game._map.get_half()
	var x := -half + 2.0
	while x < half - 2.0:
		for z in [-half + 2.0, half - 2.0]:
			var pos := Vector3(x, 0.05, z)
			if game._map.is_free(pos, 0.6):
				if found == i:
					return pos
				found += 1
		x += 3.0
	return Vector3(-half + 2.0, 0.05, -half + 2.0 + i)


func _rank_of(id: int) -> int:
	for i in _ranking.size():
		if (_ranking[i] as Array).has(id):
			return i
	return -1


func _test_info() -> void:
	var info := MinigameRegistry.get_info("zombie_seuche")
	_check(info != null and info.title == "Zombie-Seuche", "nicht angemeldet")
	_check(info.supports_solo and not info.supports_teams, "muss solo sein")
	_check(info.min_players == 3 and info.max_players >= PLAYERS, "Spielerzahl")
	_check(not info.off_by_default, "Host-Schalter: soll anfangs an sein")
	_check(info.description.length() < 260, "Beschreibung zu lang")
	_check(info.get_preview() != null, "kein Menübild assets/modi/zombie_seuche.webp")
	_check(info.max_duration > Zombie.time_limit(PLAYERS) + Zombie.GRACE + 10.0, "max_duration zu knapp")
	_check(MinigameRegistry.all_infos().any(func(i: MinigameInfo) -> bool: return i.id == "zombie_seuche"), "nicht in der Liste")
	var off := ModeSettings.defaults()["off"] as Array
	_check(not off.has("zombie_seuche"), "Host-Schalter: in den Vorgaben aus")
	_check(RemoteMotion.DEFAULT_MODES.get("zombie_seuche") == RemoteMotion.Mode.EXTRAPOLATION, "Netz-Sync: Standard Extrapolation")
	_check(RemoteMotion.GAMES.has("zombie_seuche") and RemoteMotion.GAMES.size() == RemoteMotion.GAME_NAMES.size(),
			"Netz-Sync: Schalter im Menü")
	_check(Zombie.time_limit(2) == 60.0 and Zombie.time_limit(12) == 110.0, "Zeitlimit")
	_check(Zombie.stage_for(0.0) == 0 and Zombie.stage_for(0.5) == 1 and Zombie.stage_for(0.7) == 2
			and Zombie.stage_for(0.99) == 3, "Stufen")
	for i in Zombie.STAGE_SPEED.size() - 1:
		_check(Zombie.STAGE_SPEED[i] < Zombie.STAGE_SPEED[i + 1], "Zombies werden nicht schneller")
	_done.append("info")


func _test_map() -> void:
	_check(Map.half(12) > Map.half(3), "Karte wächst nicht mit")
	for count in [3, 6, 12]:
		var game := _start(count, 1)
		await _ticks(3)
		var spawns := Map.spawn_points(count)
		for i in count:
			_check(game._map.is_free(spawns[i], 0.4), "%d Spieler: Startplatz %d nicht frei" % [count, i])
			for j in i:
				_check(spawns[i].distance_to(spawns[j]) > Zombie.TOUCH_RANGE + 0.5,
						"%d Spieler: Startplätze %d und %d zu nah (sofort angesteckt)" % [count, i, j])
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for k in 30:
			var spot: Vector3 = game._map.random_free_spot(rng)
			_check(game._map.is_free(spot, 0.9), "%d Spieler: Schlägerplatz %s nicht frei" % [count, spot])
			# Wirklich nichts im Weg (Kugel in Hüfthöhe)
			var query := PhysicsShapeQueryParameters3D.new()
			var sphere := SphereShape3D.new()
			sphere.radius = 0.5
			query.shape = sphere
			query.transform.origin = spot + Vector3.UP * 0.8
			query.collision_mask = 1
			_check(game.get_world_3d().direct_space_state.intersect_shape(query).is_empty(),
					"%d Spieler: Schlägerplatz %s steckt in etwas" % [count, spot])
		# Gleiche Karte auf jedem Rechner: gleiche Grundrisse bei gleicher Spielerzahl
		var scratch := Node3D.new()
		var again = Map.build(scratch, count)
		_check(again.footprints == game._map.footprints, "%d Spieler: Karte nicht gleich" % count)
		scratch.free()
		# Unsichtbare Wand: niemand kommt hinaus
		var half: float = game._map.get_half()
		var ray := PhysicsRayQueryParameters3D.create(Vector3(0, 6.0, 0), Vector3(half + 3.0, 6.0, 0), 1)
		_check(not game.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(), "%d Spieler: keine hohe Wand" % count)
		await _stop(game)
	_done.append("karte")


func _test_start() -> void:
	var game := _start(PLAYERS, 1, false)
	await _frames(2)
	_check(game._zero == 1 and game._zombies == [1], "Patient null")
	_check(game._healthy.size() == PLAYERS - 1 and not game._healthy.has(1), "Gesunde")
	_check(game._time_total == Zombie.time_limit(PLAYERS), "Zeit")
	var own := game._avatars.local_avatar
	_check(own != null and own.player_id == 1, "eigene Figur")
	_check(not own.controls_enabled, "Patient null darf in der Schonzeit nicht laufen")
	_check(own.character.holds_item, "Zombie streckt die Arme nicht vor")
	game._grace_left = 0.0
	await _frames(2)
	_check(own.controls_enabled and is_equal_approx(own.speed_factor, Zombie.STAGE_SPEED[0]), "Patient null läuft nach der Schonzeit")
	await _stop(game)
	# Gesund: läuft sofort
	game = _start(PLAYERS, 5, false)
	await _frames(2)
	_check(game._avatars.local_avatar.controls_enabled, "Gesunde laufen sofort los")
	_check(not game._avatars.local_avatar.character.holds_item, "Gesunde sehen wie Zombies aus")
	await _stop(game)
	_done.append("start")


func _test_grace() -> void:
	var game := _start(PLAYERS, 2, false)
	_park(game, [1, 2])
	_put(game, 2, Vector3(10, 0.05, 0))
	_put(game, 1, Vector3(10.6, 0.05, 0))
	await _ticks(4)
	_check(game._healthy.has(1), "Ansteckung in der Schonzeit")
	game._grace_left = 0.0
	await _ticks(4)
	_check(not game._healthy.has(1) and game._zombies.has(1), "nach der Schonzeit keine Ansteckung")
	await _stop(game)
	_done.append("schonzeit")


func _test_touch() -> void:
	var game := _start(PLAYERS, 2)
	_park(game, [2, 3, 4])
	_put(game, 2, Vector3(10, 0.05, 0))
	_put(game, 3, Vector3(10 + Zombie.TOUCH_RANGE + 0.4, 0.05, 0))
	await _ticks(4)
	_check(game._healthy.has(3), "angesteckt ohne Berührung")
	_put(game, 3, Vector3(10.9, 0.05, 0))
	await _ticks(4)
	_check(game._zombies.has(3) and not game._healthy.has(3), "Berührung steckt nicht an")
	_check(int(game._infections.get(2, 0)) == 1, "Ansteckung nicht gezählt")
	_check(game.event_counts["angesteckt"] == 1, "Ereignis fehlt")
	_check(game._avatars.get_avatar(3).character.holds_item and game._avatars.get_avatar(3).character._team_color == Zombie.ZOMBIE_BAND,
			"Angesteckter sieht nicht wie ein Zombie aus")
	# Frisch Angesteckte stecken während der Verwandlung niemanden an
	_put(game, 2, Vector3(-10, 0.05, 0))
	_put(game, 4, Vector3(10.9, 0.05, 0.5))
	await _ticks(4)
	_check(game._healthy.has(4), "Angesteckter steckt während der Verwandlung an")
	game._turn_until[3] = -1.0
	await _ticks(4)
	_check(game._zombies.has(4), "Angesteckter steckt nach der Verwandlung nicht an")
	_check(int(game._infections.get(3, 0)) == 1, "Kette nicht gezählt")
	# Höhenunterschied (z. B. auf einem Auto): keine Berührung
	await _stop(game)
	game = _start(PLAYERS, 2)
	_park(game, [2, 3])
	_put(game, 2, Vector3(10, 0.05, 0))
	_put(game, 3, Vector3(10.5, 0.05 + Zombie.TOUCH_HEIGHT + 0.3, 0))
	game._avatars.get_avatar(3).set_physics_process(false)
	await _ticks(3)
	_check(game._healthy.has(3), "Ansteckung über große Höhe")
	await _stop(game)
	_done.append("berührung")


func _test_stages() -> void:
	var game := _start(PLAYERS, 1)
	_park(game, [])
	await _ticks(2)
	_check(game._stage == 0, "Stufe am Anfang")
	game._time_left = game._time_total * 0.5
	await _ticks(2)
	_check(game._stage == 1 and game.event_counts["stufe"] == 1, "Stufe 1")
	game._time_left = game._time_total * 0.1
	await _ticks(2)
	await _frames(2)
	_check(game._stage == 3 and game.event_counts["stufe"] == 2, "Stufe 3 (Stufe 2 übersprungen zählt einmal)")
	_check(is_equal_approx(game._avatars.local_avatar.speed_factor, Zombie.STAGE_SPEED[3]), "Zombie wird nicht schneller")
	await _stop(game)
	# Gesunde bleiben gleich schnell
	game = _start(PLAYERS, 2)
	_park(game, [])
	game._time_left = game._time_total * 0.1
	await _ticks(2)
	await _frames(2)
	_check(is_equal_approx(game._avatars.local_avatar.speed_factor, 1.0), "Gesunde werden schneller")
	await _stop(game)
	# Schläger tauchen erst zum Ende hin auf
	game = _start(PLAYERS, 2)
	game.no_auto_bats = false
	_park(game, [])
	await _ticks(10)
	_check(game._bat_pos.is_empty(), "Schläger zu früh")
	game._time_left = game._time_total * (1.0 - Zombie.BAT_FROM - 0.01)
	await _ticks(3)
	# Erschienen ist er auch, wenn ein geparkter Gesunder zufällig darauf steht und ihn gleich aufhebt
	_check(game.event_counts["schlaeger"] == 1 and game._bat_pos.size() + game._carry.size() == 1, "kein Schläger zum Ende hin")
	game._srv_bat_timer = 0.0
	await _ticks(2)
	_check(game._bat_pos.size() <= 1 + int(PLAYERS / 4.0), "zu viele Schläger")
	await _stop(game)
	_done.append("stufen")


func _test_bats() -> void:
	# Spieler 1 (lokal) ist gesund, Spieler 2 Zombie
	var game := _start(PLAYERS, 2)
	_park(game, [1, 2, 3])
	_put(game, 2, Vector3(-12, 0.05, 0))
	var spot := Vector3(10, 0, 0)
	var bat := game._server_spawn_bat(spot)
	_check(game._bat_pos.has(bat) and game.event_counts["schlaeger"] == 1, "Schläger erscheint nicht")
	# Zombies heben nichts auf
	_put(game, 2, spot + Vector3(0.3, 0.05, 0))
	await _ticks(3)
	_check(game._bat_pos.has(bat), "Zombie hebt Schläger auf")
	_put(game, 2, Vector3(-12, 0.05, 0))
	_put(game, 1, spot + Vector3(0.5, 0.05, 0))
	await _ticks(3)
	_check(not game._bat_pos.has(bat) and int(game._carry.get(1, 0)) == Zombie.BAT_HITS, "Gesunder hebt Schläger nicht auf")
	_check(game._held.has(1), "Schläger nicht in der Hand")
	# Ohne Zombie in Reichweite: Schwung, kein Treffer, nichts abgenutzt
	game._try_swing(0.0)
	await _ticks(2)
	_check(game.event_counts["schlag"] == 1 and game.event_counts["treffer"] == 0, "Schwung ins Leere")
	_check(int(game._carry[1]) == Zombie.BAT_HITS, "Fehlschlag nutzt den Schläger ab")
	# Zombie vor einem (Blickrichtung yaw 0 = -z): Treffer, benommen, steckt nicht an
	game._cd_swing = 0.0
	game._srv_swing_cd.clear()
	_put(game, 1, Vector3(10, 0.05, 0))
	_put(game, 2, Vector3(10, 0.05, -1.8))
	game._try_swing(0.0)
	await _ticks(1)
	_check(game.event_counts["treffer"] == 1, "Treffer nach vorn")
	_check(int(game._carry[1]) == Zombie.BAT_HITS - 1, "Treffer nutzt den Schläger nicht ab")
	_put(game, 2, Vector3(10, 0.05, -0.8))
	await _ticks(4)
	_check(game._healthy.has(1), "benommener Zombie steckt an")
	# Zombie hinter einem: kein Treffer
	game._cd_swing = 0.0
	game._srv_swing_cd.clear()
	game._srv_stun_until.clear()
	game._stun_until.clear()
	_put(game, 2, Vector3(10, 0.05, 2.2))
	game._try_swing(0.0)
	await _ticks(1)
	_check(game.event_counts["treffer"] == 1, "Treffer nach hinten")
	# Abklingzeit: sofort nochmal geht nicht
	_put(game, 2, Vector3(10, 0.05, -1.8))
	game._server_swing(1, 0.0)
	_check(game.event_counts["treffer"] == 1, "Abklingzeit wirkt nicht")
	# Zu weit weg: kein Treffer; Zombies und Fremde ohne Schläger können nicht schlagen
	game._srv_swing_cd.clear()
	_put(game, 2, Vector3(10, 0.05, -Zombie.SWING_RANGE - 0.5))
	game._server_swing(1, 0.0)
	_check(game.event_counts["treffer"] == 1, "Treffer über zu große Entfernung")
	game._server_swing(3, 0.0)
	game._server_swing(2, 0.0)
	game._server_swing(1, NAN)
	_check(game.event_counts["schlag"] == 4, "Schlag ohne Schläger, als Zombie oder mit NAN")
	# Noch zwei Treffer: Schläger zerbricht
	for k in 2:
		game._srv_swing_cd.clear()
		_put(game, 2, Vector3(10, 0.05, -1.5))
		game._server_swing(1, 0.0)
	_check(game.event_counts["treffer"] == 3 and game.event_counts["zerbrochen"] == 1, "Schläger zerbricht nicht")
	_check(not game._carry.has(1) and not game._held.has(1), "zerbrochener Schläger noch da")
	await _stop(game)
	# Getroffener lokaler Zombie: wird weggestoßen und kann kurz nicht laufen
	game = _start(PLAYERS, 1)
	_park(game, [1, 2])
	_put(game, 1, Vector3(10, 0.05, -1.6))
	_put(game, 2, Vector3(10, 0.05, 0))
	game._carry[2] = Zombie.BAT_HITS
	game._server_swing(2, 0.0)
	await _frames(1)
	var own := game._avatars.local_avatar
	_check(game.event_counts["treffer"] == 1, "Treffer auf eigenen Zombie")
	_check(not own.controls_enabled, "benommener Zombie kann laufen")
	await _ticks(10)
	_check(own.global_position.z < -2.5, "Zombie fliegt nicht weg (%s)" % own.global_position)
	game._elapsed += Zombie.STUN_TIME + 0.1
	await _frames(2)
	_check(own.controls_enabled, "Zombie bleibt benommen")
	_check(game._healthy.has(2), "keine Heilung, aber auch keine Ansteckung beim Treffer")
	await _stop(game)
	_done.append("schläger")


func _test_bat_lost() -> void:
	var game := _start(PLAYERS, 2)
	_park(game, [1, 2])
	_put(game, 2, Vector3(-12, 0.05, 0))
	var spot := Vector3(10, 0, 0)
	game._server_spawn_bat(spot)
	_put(game, 1, spot + Vector3(0, 0.05, 0))
	await _ticks(3)
	_check(game._carry.has(1), "kein Schläger")
	_put(game, 2, spot + Vector3(0.8, 0.05, 0))
	await _ticks(3)
	_check(game._zombies.has(1) and not game._carry.has(1) and not game._held.has(1), "Angesteckter behält den Schläger")
	_check(not game._avatars.local_avatar.controls_enabled, "Angesteckter läuft während der Verwandlung")
	await _stop(game)
	_done.append("schläger weg")


func _test_last_healthy() -> void:
	var game := _start(4, 4)
	_park(game, [])
	# Nacheinander anstecken: 3 nach 1 s, 1 nach 2 s, 2 zuletzt
	game._elapsed = 1.0
	game._infect(3, 4)
	game._elapsed = 2.0
	game._infect(1, 4)
	await _frames(1)
	_check(_ranking.is_empty() and not game._game_over, "Ende zu früh")
	game._elapsed = 5.0
	game._infect(2, 3)
	await _frames(1)
	_check(game._game_over and not game._survivors_won, "kein Ende, wenn alle angesteckt sind")
	_check(_rank_of(2) == 0 and _rank_of(1) == 1 and _rank_of(3) == 2 and _rank_of(4) == 3,
			"Rangliste: zuletzt gesund gewinnt, Patient null ist Letzter (%s)" % [_ranking])
	await _stop(game)
	# Gleiche Zeit: wer mehr angesteckt hat, ist besser
	game = _start(4, 4)
	_park(game, [])
	game._elapsed = 3.0
	game._infect(1, 4)
	game._infect(2, 4)
	game._infect(3, 1)
	await _frames(1)
	_check(_rank_of(1) == 0 and _rank_of(2) == 1 and _rank_of(3) == 1 and _rank_of(4) == 2,
			"Ansteckungen als Gleichstandsregel (%s)" % [_ranking])
	await _stop(game)
	_done.append("letzter")


func _test_time_up() -> void:
	var game := _start(PLAYERS, 1)
	_park(game, [])
	game._elapsed = 4.0
	game._infect(5, 1)
	game._time_left = 0.0
	await _ticks(2)
	_check(game._game_over and game._survivors_won, "Zeit um: kein Ende")
	var first: Array = _ranking[0] if not _ranking.is_empty() else []
	_check(first.size() == PLAYERS - 2 and not first.has(1) and not first.has(5), "Zeit um: alle Gesunden teilen Platz 1 (%s)" % [first])
	_check(_rank_of(5) == 1 and _rank_of(1) == 2, "Zeit um: Angesteckte dahinter")
	_check(not game._avatars.local_avatar.controls_enabled, "läuft nach dem Ende weiter")
	await _stop(game)
	_done.append("zeit")


func _test_leaving() -> void:
	# Der einzige Zombie geht: Die Gesunden haben überlebt
	var game := _start(PLAYERS, 3)
	_park(game, [])
	game.on_player_left(3)
	await _frames(1)
	_check(game._game_over and game._survivors_won, "Zombie geht: kein Ende")
	_check(game._avatars.get_avatar(3) == null, "Figur bleibt")
	await _stop(game)
	# Gesunde gehen, bis keiner mehr da ist: Zombies gewinnen
	game = _start(4, 4)
	_park(game, [])
	game._elapsed = 2.0
	game._infect(1, 4)
	game.on_player_left(2)
	_check(not game._game_over, "Ende, obwohl noch jemand gesund ist")
	game.on_player_left(3)
	await _frames(1)
	_check(game._game_over and not game._survivors_won, "alle Gesunden weg: kein Ende")
	await _stop(game)
	_done.append("verlassen")


func _test_three_players() -> void:
	var game := _start(3, 3)
	_park(game, [])
	await _ticks(5)
	_check(game._healthy.size() == 2 and not game._game_over, "drei Spieler")
	game.force_finish()
	await _frames(1)
	_check(_ranking.size() >= 2 and _rank_of(3) == _ranking.size() - 1, "drei Spieler: Patient null Letzter")
	await _stop(game)
	_done.append("drei")


## Bots: Gesunde laufen vor Zombies weg und holen Schläger, Zombies laufen auf Gesunde zu.
func _test_bots() -> void:
	var game := _start(4, 2)
	var own := game._avatars.local_avatar
	own.bot = true
	_park(game, [1, 2])
	_put(game, 1, Vector3(10, 0.05, 0))
	_put(game, 2, Vector3(6, 0.05, 0))
	var dir: Vector2 = game._bot_flee(own, own.global_position)
	_check(dir.is_finite() and dir.x > 0.3, "gesunder Bot flieht nicht (%s)" % dir)
	_put(game, 2, Vector3(-14, 0.05, 0))
	game._server_spawn_bat(Vector3(10, 0, 6))
	dir = game._bot_flee(own, own.global_position)
	_check(dir.y > 0.5, "gesunder Bot holt keinen Schläger (%s)" % dir)
	await _stop(game)
	game = _start(4, 1)
	own = game._avatars.local_avatar
	own.bot = true
	_park(game, [1, 2])
	_put(game, 1, Vector3(10, 0.05, 0))
	_put(game, 2, Vector3(10, 0.05, 6))
	dir = game._bot_chase(own.global_position)
	_check(dir.y > 0.5, "Zombie-Bot jagt nicht (%s)" % dir)
	# Vor der Mauer: seitlich ausweichen statt dagegen laufen
	var half: float = game._map.get_half()
	_put(game, 1, Vector3(half - 1.0, 0.05, 0))
	await _ticks(1)
	dir = game._bot_steer(own, own.global_position, Vector2(1, 0))
	_check(dir.is_finite() and dir.x < 0.5, "Bot läuft gegen die Mauer (%s)" % dir)
	_check(game._bot_brain(own.global_position).is_finite(), "Bot-Richtung")
	await _stop(game)
	_done.append("bots")
