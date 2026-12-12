extends Node
## Test der Liga der Mongos ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/liga_der_mongos_test.tscn
## Prüft Eintrag (nur auf Wunsch des Spielleiters), Champions, Karte und Wegsuche, Teamaufteilung
## bei gerader und ungerader Spielerzahl, Fähigkeiten (Abklingzeit, Reichweite, Treffer, kein
## Eigenbeschuss), Angriff, Tod und Wiederbelebung sowie Sieg, Zeitlimit und Weggang.
## Endet mit 0 (alles gut) oder 1.

const Champions := preload("res://minigames/liga_der_mongos/moba/champions.gd")
const GameScene := preload("res://minigames/liga_der_mongos/liga_der_mongos.tscn")
const LigaMap := preload("res://minigames/liga_der_mongos/liga_map.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ModeSettings := preload("res://core/mode_settings.gd")
const MobaActions := preload("res://minigames/liga_der_mongos/moba/moba_actions.gd")
const MobaMover := preload("res://minigames/liga_der_mongos/moba/moba_mover.gd")
const MobaPathing := preload("res://minigames/liga_der_mongos/moba/moba_pathing.gd")

const ID := "liga_der_mongos"
const TICK := 0.05

var _failed := 0
var _checks := 0
var _rankings: Array = []


func _ready() -> void:
	# Host ohne Netzwerk: Anfragen landen direkt beim „Server“, der Host ist Spieler 1
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in range(1, 13):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	await _frames(2)
	_test_info()
	_test_champions()
	_test_map_and_paths()
	_test_actions()
	_test_split()
	await _test_flow()
	await _test_endings()
	await _test_odd_count()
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


## Spiel mit count Spielern (teams leer = das Spiel teilt selbst). Zeit läuft nur per _tick.
func _start(count: int, teams: Array) -> Minigame:
	var game: Minigame = GameScene.instantiate()
	game.info = MinigameRegistry.get_info(ID)
	for id in range(1, count + 1):
		game.players.append(id)
	add_child(game)
	game.set_physics_process(false)
	game.setup(game.players, teams)
	game._arena.set_process(false)
	game._arena.set_physics_process(false)
	game.start()
	_rankings.clear()
	game.finished.connect(func(ranking: Array) -> void: _rankings.append(ranking))
	return game


func _tick(game: Minigame, seconds: float) -> void:
	for i in roundi(seconds / TICK):
		game._arena._server_tick(TICK)


func _place(game: Minigame, id: int, pos: Vector3) -> void:
	var avatar: PlayerAvatar = game._avatars.get_avatar(id)
	avatar.global_position = pos
	game._avatars._latest[id][0] = pos


func _hp(game: Minigame, id: int) -> float:
	return game._arena.units[id].hp


func _finish_game(game: Minigame) -> void:
	game.queue_free()
	await _frames(1)


# --- Bausteine -------------------------------------------------------------------------------

func _test_info() -> void:
	var info := MinigameRegistry.get_info(ID)
	_check(info != null and info.title == "Liga der Mongos", "nicht angemeldet")
	if info == null:
		return
	_check(info.off_by_default and ModeSettings.defaults()["off"].has(ID), "nicht anfangs ausgeschaltet")
	_check(not info.supports_solo and info.supports_teams and info.max_teams == 2, "nur zwei Teams")
	_check(info.min_players == 4 and info.max_players == 12, "Spielerzahl")
	_check(info.team_names.size() == 2 and info.team_colors.size() == 2, "Teamnamen und -farben")
	_check(info.record == MinigameInfo.Record.NONE, "Rekord ohne Wertung")
	for count in range(1, 13):
		var fits := MinigameRegistry._fitting(count, false, ModeSettings.defaults()["off"]).any(
				func(i: MinigameInfo) -> bool: return i.id == ID)
		_check(not fits, "kommt mit %d Spielern ungefragt dran" % count)
		fits = MinigameRegistry._fitting(count, false, []).any(func(i: MinigameInfo) -> bool: return i.id == ID)
		_check(fits == (count >= 4), "%d Spieler: Auswahl nach Einschalten falsch" % count)


func _test_champions() -> void:
	_check(Champions.all().size() >= 1, "kein Champion")
	for def in Champions.all():
		_check(def.problems().is_empty(), "Champion unvollständig: %s" % [def.problems()])
		_check(Champions.get_def(def.id) == def, "%s nicht über die Kennung zu finden" % def.id)


func _test_map_and_paths() -> void:
	var map := LigaMap.new()
	var pathing := MobaPathing.new()
	pathing.build(map.bounds, map.obstacles, 0.55)
	# Spiegelbildlich: zu jedem Block gibt es den gespiegelten
	for rect in map.obstacles:
		var mirrored := Rect2(-rect.end.x, rect.position.y, rect.size.x, rect.size.y)
		_check(map.obstacles.any(func(o: Rect2) -> bool: return o.is_equal_approx(mirrored)), "Block ohne Gegenstück: %s" % rect)
	for team in 2:
		var points: Array = map.spawn_points[team]
		_check(points.size() >= 6, "Team %d: nur %d Startplätze (12 Spieler = 2 x 6)" % [team, points.size()])
		for i in points.size():
			_check(not pathing.is_solid_at(points[i]), "Startplatz %s liegt im Hindernis" % points[i])
			for j in i:
				_check(points[i].distance_to(points[j]) >= 0.75, "Startplätze zu nah")
	var from: Vector3 = map.spawn_points[0][0]
	var to: Vector3 = map.spawn_points[1][0]
	var path := pathing.find_path(from, to)
	_check(not path.is_empty(), "kein Weg von Basis zu Basis")
	var here := from
	for point in path:
		_check(not pathing.is_solid_at(point), "Wegpunkt im Hindernis: %s" % point)
		_check(pathing.line_clear(here, point), "Weg geht durch ein Hindernis: %s -> %s" % [here, point])
		here = point
	_check(here.distance_to(to) < 0.6, "Weg endet nicht am Ziel")
	# Quer durch den Mittelblock: der Weg muss ihn umgehen
	var across := pathing.find_path(Vector3(-5, 0, 0), Vector3(5, 0, 0))
	_check(across.size() >= 2, "Mittelblock nicht umgangen: %s" % [across])
	# Ziel im Hindernis: endet am nächsten freien Punkt
	var inside := pathing.find_path(Vector3(-10, 0, 0), Vector3(0, 0, 0))
	_check(not inside.is_empty() and not pathing.is_solid_at(inside[-1]), "Ziel im Block: kein freier Endpunkt")
	_check(not pathing.is_solid_at(pathing.nearest_free(Vector3(100, 0, 100))), "Ziel außerhalb: nicht zurück auf die Karte")
	# Mover läuft die Wegpunkte ab und bleibt am Ende stehen
	var mover := MobaMover.new(pathing)
	mover.move_to(Vector3(-10, 0, -3), Vector3(-6, 0, -3))
	_check(mover.is_moving() and mover.direction(Vector3(-10, 0, -3)).x > 0.9, "Mover läuft nicht Richtung Ziel")
	_check(mover.direction(Vector3(-6, 0, -3)) == Vector2.ZERO and not mover.is_moving(), "Mover bleibt am Ziel nicht stehen")


func _test_actions() -> void:
	MobaActions.register()
	MobaActions.register() # zweimal ist harmlos
	var wanted := { MobaActions.MOVE: MOUSE_BUTTON_RIGHT, MobaActions.ABILITIES[0]: KEY_Q, MobaActions.ABILITIES[1]: KEY_W,
			MobaActions.ABILITIES[2]: KEY_E, MobaActions.ABILITIES[3]: KEY_R, MobaActions.STOP: KEY_S }
	for action: StringName in wanted:
		_check(InputMap.has_action(action) and InputMap.action_get_events(action).size() == 1, "Aktion %s fehlt" % action)
	_check((InputMap.action_get_events(MobaActions.MOVE)[0] as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT,
			"Laufen ist nicht der Rechtsklick")
	_check((InputMap.action_get_events(MobaActions.ABILITIES[3])[0] as InputEventKey).physical_keycode == KEY_R, "R fehlt")


func _test_split() -> void:
	var game: Minigame = GameScene.instantiate()
	for count in range(4, 13):
		var ids: Array[int] = []
		for id in range(1, count + 1):
			ids.append(id)
		var split: Array = game._make_split(ids, [])
		var all: Array = split[0] + split[1]
		all.sort()
		_check(all == ids and absi(split[0].size() - split[1].size()) <= 1, "%d Spieler: Aufteilung %s" % [count, split])
		_check(game._make_split(ids, []) == split, "%d Spieler: Aufteilung nicht stabil (muss überall gleich sein)" % count)
	var framework := [[4, 2], [3, 1]]
	_check(game._make_split([1, 2, 3, 4] as Array[int], framework) == [[2, 4], [1, 3]], "Teams des Frameworks nicht übernommen")
	game.free()


# --- Spielablauf -------------------------------------------------------------------------------

func _test_flow() -> void:
	var game := _start(4, [[1, 2], [3, 4]])
	await _frames(1)
	var arena = game._arena
	_check(arena.running, "Spiel läuft nicht nach dem Start")
	for id in range(1, 5):
		var unit = arena.units[id]
		_check(unit.alive and unit.def != null and unit.hp == unit.max_hp and unit.max_hp == 560.0, "Spieler %d nicht bereit" % id)
		_check(unit.team == (0 if id <= 2 else 1), "Spieler %d im falschen Team" % id)
	_check(game._avatars.local_avatar.bot_brain.is_valid() and game._avatars.local_avatar.jump_factor == 0.0,
			"eigene Figur nicht auf Klick-Bewegung umgestellt")
	var defense: float = 100.0 / 115.0
	# Q: ein Feuerball trifft den Ersten (Gegner), die Mitspielerin im Weg bleibt heil
	_place(game, 1, Vector3(-5, 0, -8))
	_place(game, 2, Vector3(-5, 0, -6))
	_place(game, 3, Vector3(-5, 0, -2))
	_place(game, 4, Vector3(10, 0, 9))
	arena._server_cast(1, 0, Vector3(-5, 0, -2))
	_check(arena._projectiles.size() == 1 and arena.units[1].cd_ready[0] > 0.0, "Q wirkt nicht")
	arena._server_cast(1, 0, Vector3(-5, 0, -2))
	_check(arena._projectiles.size() == 1, "Q trotz Abklingzeit ein zweites Mal gewirkt")
	_tick(game, 1.0)
	_check(arena._projectiles.is_empty(), "Feuerball trifft nichts")
	_check(absf(_hp(game, 3) - (560.0 - 85.0 * defense)) < 0.1, "Feuerball: falscher Schaden (hp %s)" % _hp(game, 3))
	_check(_hp(game, 2) == 560.0 and _hp(game, 4) == 560.0, "Eigenbeschuss oder falsches Ziel")
	# Abklingzeit läuft ab
	_tick(game, 4.0)
	arena._server_cast(1, 0, Vector3(-5, 0, 30))
	_check(arena._projectiles.size() == 1, "Q nach der Abklingzeit nicht möglich")
	_tick(game, 2.0)
	# W: Bodenfläche mit Verzögerung, weiter weg als die Reichweite -> wird auf 10 m gekürzt
	_place(game, 1, Vector3(-20, 0, 0))
	_place(game, 3, Vector3(-10, 0, 3))
	var before := _hp(game, 3)
	arena._server_cast(1, 1, Vector3(-10, 0, 3))
	_check(arena._areas.size() == 1, "W wirkt nicht")
	_tick(game, 0.5)
	_check(_hp(game, 3) == before, "Glutfeld wirkt vor der Warnzeit")
	_tick(game, 0.5)
	_check(absf(_hp(game, 3) - (before - 60.0 * defense)) < 0.1, "Glutfeld: falscher Schaden")
	_check(arena.units[3].slow_left > 0.0 and arena.units[3].slow_factor < 1.0, "Glutfeld verlangsamt nicht")
	_check(arena.units[3].speed_factor() < arena.units[1].speed_factor(), "Verlangsamung ohne Wirkung auf das Tempo")
	_place(game, 3, Vector3(-10, 0, 30))
	arena._server_cast(1, 3, Vector3(0, 0, 0)) # R auf 20 m: Reichweite 14
	_check(arena._areas.size() == 1 and absf(Vector2(arena._areas[0]["pos"].x + 20.0, arena._areas[0]["pos"].z).length() - 14.0) < 0.01,
			"Meteor nicht auf die Reichweite gekürzt: %s" % [arena._areas])
	_tick(game, 1.5)
	# E: Sprung höchstens 6 m, landet auf freiem Boden, eigene Figur wird versetzt
	_place(game, 1, Vector3(-20, 0, 0))
	arena._server_cast(1, 2, Vector3(-20, 0, 12))
	var jumped: Vector3 = game._avatars.get_avatar(1).global_position
	_check(absf(jumped.distance_to(Vector3(-20, 0, 6))) < 0.7 and not game._pathing.is_solid_at(jumped), "Funkensprung: Ziel %s" % jumped)
	# Angriff: Reichweite, Tempo, kein Angriff auf Mitspieler
	_place(game, 1, Vector3(-20, 0, 0))
	_place(game, 3, Vector3(-15, 0, 0))
	before = _hp(game, 3)
	arena._server_attack(1, 3)
	_check(absf(_hp(game, 3) - (before - 38.0 * defense)) < 0.1, "Angriff: falscher Schaden")
	arena._server_attack(1, 3)
	_check(absf(_hp(game, 3) - (before - 38.0 * defense)) < 0.1, "Angriff trotz Angriffstempo")
	_tick(game, 1.0)
	arena._server_attack(1, 2)
	_check(_hp(game, 2) == 560.0, "Angriff auf Mitspieler")
	_place(game, 3, Vector3(5, 0, 0))
	arena._server_attack(1, 3)
	_check(absf(_hp(game, 3) - (before - 38.0 * defense)) < 0.1, "Angriff außer Reichweite")
	# Tod, Besiegte zählen, Wiederbelebung
	_place(game, 3, Vector3(-15, 0, 0))
	arena.server_damage(3, 9999.0, 1)
	_check(not arena.units[3].alive and arena.units[3].deaths == 1 and arena.units[1].kills == 1 and arena.team_kills(0) == 1,
			"Tod wird nicht gewertet")
	arena.server_damage(3, 10.0, 1)
	_check(arena.units[1].kills == 1 and _hp(game, 3) == 0.0, "Toter wird noch einmal besiegt")
	arena._server_cast(3, 0, Vector3(-20, 0, 0))
	_check(arena._projectiles.is_empty(), "Toter wirkt eine Fähigkeit")
	_check(game._avatars.get_avatar(3).hide_model, "Toter bleibt sichtbar")
	_tick(game, 4.0)
	_check(not arena.units[3].alive, "zu früh wiederbelebt")
	_tick(game, 1.2)
	_check(arena.units[3].alive and _hp(game, 3) == 560.0 and not game._avatars.get_avatar(3).hide_model, "nicht wiederbelebt")
	_check(arena.units[3].kills == 0 and arena.units[1].kills == 1, "Wiederbelebung ändert den Stand")
	# Sieg nach zehn Besiegten: Sieger-Team Platz 1
	for i in 9:
		arena.server_damage(3, 9999.0, 1)
		_tick(game, 5.2)
	_check(_rankings.size() == 1 and _rankings[0] == [[1, 2], [3, 4]], "Sieg: Rangliste %s" % [_rankings])
	await _finish_game(game)


func _test_endings() -> void:
	# Zeitlimit ohne Besiegte: alle teilen Platz 1
	var game := _start(6, [[1, 2, 3], [4, 5, 6]])
	game.force_finish()
	_check(_rankings == [[[1, 2, 3, 4, 5, 6]]], "Unentschieden: %s" % [_rankings])
	await _finish_game(game)
	# Zeitlimit mit mehr Besiegten für Team Mond
	game = _start(4, [[1, 2], [3, 4]])
	game._arena.server_damage(1, 9999.0, 3)
	game.force_finish()
	_check(_rankings == [[[3, 4], [1, 2]]], "Zeitlimit: %s" % [_rankings])
	await _finish_game(game)
	# Ein Team ist weg
	game = _start(4, [[1, 2], [3, 4]])
	game.on_player_left(3)
	_check(_rankings.is_empty(), "Runde endet, obwohl ein Spieler noch da ist")
	game.on_player_left(4)
	_check(_rankings == [[[1, 2], [3, 4]]], "Team weg: %s" % [_rankings])
	_check(game._arena.units[3].left and not game._arena.units[3].alive, "Weggegangener bleibt im Spiel")
	await _finish_game(game)
	# Nach dem Ende kommt keine zweite Rangliste
	game = _start(4, [[1, 2], [3, 4]])
	game._arena.server_damage(3, 9999.0, 1)
	game.force_finish()
	game.force_finish()
	_check(_rankings.size() == 1 and _rankings[0] == [[1, 2], [3, 4]], "doppeltes Ende: %s" % [_rankings])
	await _finish_game(game)


## Ungerade Zahl: Das Framework kennt keine Teams, das Spiel teilt selbst; das kleinere Team ist zäher.
func _test_odd_count() -> void:
	for count in [5, 7, 9, 11]:
		var game := _start(count, [])
		var sizes := [game._split[0].size(), game._split[1].size()]
		_check(absi(sizes[0] - sizes[1]) == 1, "%d Spieler: Teams %s" % [count, sizes])
		var small: int = 0 if sizes[0] < sizes[1] else 1
		for unit in game._arena.units.values():
			var expected: float = 560.0 * (1.2 if unit.team == small else 1.0)
			_check(absf(unit.max_hp - expected) < 0.01, "%d Spieler: Leben %s statt %s" % [count, unit.max_hp, expected])
		game._arena.server_damage(game._split[1 - small][0], 9999.0, game._split[small][0])
		game.force_finish()
		_check(_rankings.size() == 1 and _rankings[0].size() == 2 and _rankings[0][0] == game._split[small], "%d Spieler: %s" % [count, _rankings])
		await _finish_game(game)
