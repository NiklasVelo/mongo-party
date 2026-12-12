extends Node
## Test der Liga der Mongos ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/liga_der_mongos_test.tscn
## Prüft Eintrag (nur auf Wunsch des Spielleiters), Champions, Karte und Wegsuche, Teamaufteilung
## bei gerader und ungerader Spielerzahl, Fähigkeiten (Abklingzeit, Reichweite, Treffer, kein
## Eigenbeschuss), Angriff, Tod und Wiederbelebung, Bauwerke (Kern erst nach dem Turm), Vasallen-
## wellen, Turmziele, Heilpakete, Basisheilung, Stufen, Bewegungsprüfung des Servers sowie Sieg
## (Kern), Zeitlimit (Kern-Leben, Turm-Leben, Besiegte) und Weggang.
## Endet mit 0 (alles gut) oder 1.

const Champions := preload("res://minigames/liga_der_mongos/moba/champions.gd")
const GameScene := preload("res://minigames/liga_der_mongos/liga_der_mongos.tscn")
const LigaMap := preload("res://minigames/liga_der_mongos/liga_map.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ModeSettings := preload("res://core/mode_settings.gd")
const MobaActions := preload("res://minigames/liga_der_mongos/moba/moba_actions.gd")
const MobaAvatarSync := preload("res://minigames/liga_der_mongos/moba/moba_avatar_sync.gd")
const MobaLevels := preload("res://minigames/liga_der_mongos/moba/moba_levels.gd")
const MobaUnit := preload("res://minigames/liga_der_mongos/moba/moba_unit.gd")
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
	await _test_structures()
	await _test_lane()
	await _test_levels_and_heal()
	await _test_move_check()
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
func _start(count: int, teams: Array, with_lane := false) -> Minigame:
	var game: Minigame = GameScene.instantiate()
	game.info = MinigameRegistry.get_info(ID)
	for id in range(1, count + 1):
		game.players.append(id)
	add_child(game)
	game.set_physics_process(false)
	game.setup(game.players, teams)
	game._arena.set_process(false)
	game._arena.set_physics_process(false)
	if not with_lane:
		game._arena.lane = null # keine Vasallen: die Kampfprüfungen rechnen mit festen Zahlen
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
	# Quer durch den Turm: der Weg muss ihn umgehen, die Bahn selbst ist frei
	var across := pathing.find_path(Vector3(-17, 0, 0), Vector3(-9, 0, 0))
	_check(across.size() >= 2, "Turm nicht umgangen: %s" % [across])
	_check(pathing.line_clear(map.lane[0], Vector3(-15, 0, 0)) and pathing.line_clear(Vector3(-9, 0, 0), Vector3(9, 0, 0)), "Bahn ist nicht frei")
	for point in map.pack_points:
		_check(not pathing.is_solid_at(point), "Heilpaket im Hindernis: %s" % point)
	for team in 2:
		_check(pathing.is_solid_at(map.tower_pos[team]) and pathing.is_solid_at(map.core_pos[team]), "Bauwerk ohne Hindernis")
		_check(absf(map.tower_pos[0].x + map.tower_pos[1].x) < 0.01 and absf(map.core_pos[0].x + map.core_pos[1].x) < 0.01, "Bauwerke nicht gespiegelt")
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
	_place(game, 1, Vector3(-3, 0, -8))
	_place(game, 2, Vector3(-3, 0, -6))
	_place(game, 3, Vector3(-3, 0, -2))
	_place(game, 4, Vector3(10, 0, 9))
	arena._server_cast(1, 0, Vector3(-3, 0, -2))
	_check(arena._projectiles.size() == 1 and arena.units[1].cd_ready[0] > 0.0, "Q wirkt nicht")
	arena._server_cast(1, 0, Vector3(-3, 0, -2))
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
		for unit in game._arena.champions():
			var expected: float = 560.0 * (1.2 if unit.team == small else 1.0)
			_check(absf(unit.max_hp - expected) < 0.01, "%d Spieler: Leben %s statt %s" % [count, unit.max_hp, expected])
		game._arena.server_damage(game._split[1 - small][0], 9999.0, game._split[small][0])
		game.force_finish()
		_check(_rankings.size() == 1 and _rankings[0].size() == 2 and _rankings[0][0] == game._split[small], "%d Spieler: %s" % [count, _rankings])
		await _finish_game(game)


## Bauwerke: Kern erst nach dem Turm angreifbar, Kern weg = Sieg des anderen Teams.
func _test_structures() -> void:
	var game := _start(4, [[1, 2], [3, 4]])
	var arena = game._arena
	var tower0: MobaUnit = arena.towers[0]
	var core0: MobaUnit = arena.cores[0]
	_check(tower0.id == -1 and core0.id == -2 and tower0.alive and core0.alive, "Bauwerke fehlen")
	_check(tower0.max_hp == 800.0 and core0.max_hp == 1200.0, "Bauwerks-Leben")
	arena.server_damage(core0.id, 500.0, 3)
	_check(core0.hp == core0.max_hp, "Kern verletzt, obwohl der Turm steht")
	_check(not arena.is_targetable(core0) and arena.is_targetable(tower0), "Ziel-Regel Kern/Turm")
	# Angriff eines Champions auf den Turm (Reichweite: Rand zu Rand)
	_place(game, 3, tower0.pos + Vector3(6, 0, 0))
	arena._server_attack(3, tower0.id)
	_check(absf(tower0.hp - (800.0 - 38.0 * 100.0 / 125.0)) < 0.1, "Angriff auf den Turm: hp %s" % tower0.hp)
	_place(game, 3, tower0.pos + Vector3(14, 0, 0))
	var before := tower0.hp
	_tick(game, 1.0)
	arena._server_attack(3, tower0.id)
	_check(tower0.hp == before, "Angriff auf den Turm außer Reichweite")
	# Teamgenosse greift den eigenen Turm nicht an
	_place(game, 1, tower0.pos + Vector3(3, 0, 0))
	arena._server_attack(1, tower0.id)
	_check(tower0.hp == before, "Angriff auf den eigenen Turm")
	# Turm fällt: Kern angreifbar
	arena.server_damage(tower0.id, 99999.0, 3)
	_check(not tower0.alive and arena.is_targetable(core0), "Turm fällt nicht")
	_check(_rankings.is_empty(), "Runde endet schon mit dem Turm")
	arena.server_damage(core0.id, 99999.0, 3)
	_check(_rankings == [[[3, 4], [1, 2]]], "Kern zerstört: Rangliste %s" % [_rankings])
	await _finish_game(game)
	# Zeitlimit: mehr Kern-Leben gewinnt, dann Turm-Leben, dann Besiegte
	game = _start(4, [[1, 2], [3, 4]])
	game._arena.cores[0].hp = 600.0
	game._arena.server_damage(1, 9999.0, 3) # Besiegte für Team Mond zählen nicht vor dem Kern
	game._arena.server_damage(3, 9999.0, 1)
	game._arena.server_damage(3, 9999.0, 2)
	game.force_finish()
	_check(_rankings == [[[3, 4], [1, 2]]], "Zeitlimit nach Kern-Leben: %s" % [_rankings])
	await _finish_game(game)
	game = _start(4, [[1, 2], [3, 4]])
	game._arena.towers[1].hp = 100.0
	game._arena.server_damage(1, 9999.0, 3)
	game.force_finish()
	_check(_rankings == [[[1, 2], [3, 4]]], "Zeitlimit nach Turm-Leben: %s" % [_rankings])
	await _finish_game(game)


## Vasallenwellen, Turmziele, Zählung.
func _test_lane() -> void:
	var game := _start(4, [[1, 2], [3, 4]], true)
	var arena = game._arena
	_tick(game, 3.5)
	_check(arena.units.size() == 4 + 4, "Vasallen vor der ersten Welle")
	_tick(game, 1.0)
	var minions: Array = arena.units.values().filter(func(u: MobaUnit) -> bool: return u.kind == MobaUnit.Kind.MINION)
	_check(minions.size() == 6, "erste Welle: %d Vasallen" % minions.size())
	for m: MobaUnit in minions:
		_check(m.id <= -100 and m.alive and m.hp == m.max_hp, "Vasall falsch angelegt")
	var team0 := minions.filter(func(u: MobaUnit) -> bool: return u.team == 0)
	var x0: float = team0[0].pos.x
	_tick(game, 3.0)
	_check(team0[0].pos.x > x0 + 6.0, "Vasall läuft nicht die Bahn entlang (%s -> %s)" % [x0, team0[0].pos.x])
	# sie treffen sich, kämpfen, und niemand zählt als Besiegter eines Spielers
	_tick(game, 20.0)
	_check(game._team_kills(0) == 0 and game._team_kills(1) == 0, "Vasallentod zählt als Besiegter")
	_check(arena.units.values().filter(func(u: MobaUnit) -> bool: return u.kind == MobaUnit.Kind.MINION).size() < 18, "Vasallen sterben nie")
	_check(arena.units.keys().all(func(id: int) -> bool: return arena.units[id].alive or id > 0 or arena.units[id].is_structure()),
			"Toter Vasall bleibt in der Liste")
	# Wellen werden stärker
	_tick(game, 30.0)
	var strong: Array = arena.units.values().filter(func(u: MobaUnit) -> bool: return u.kind == MobaUnit.Kind.MINION and u.max_hp > 170.5)
	_check(not strong.is_empty(), "spätere Wellen nicht stärker")
	await _finish_game(game)
	# Turm: Vasall vor Champion; Angreifer eines Champions wird Ziel
	game = _start(4, [[1, 2], [3, 4]], true)
	arena = game._arena
	var tower0: MobaUnit = arena.towers[0]
	_place(game, 3, tower0.pos + Vector3(5, 0, 2))
	var minion: MobaUnit = MobaUnit.make_minion(-500, 1, tower0.pos + Vector3(6, 0, -2))
	arena.units[minion.id] = minion
	var champ_hp := _hp(game, 3)
	_tick(game, 0.2)
	_check(minion.hp < minion.max_hp and _hp(game, 3) == champ_hp, "Turm: Vasall geht vor Champion")
	arena.server_damage(1, 10.0, 3) # Gegner greift einen Champion an
	_tick(game, 1.3)
	_check(_hp(game, 3) < champ_hp, "Turm schießt nicht auf den Angreifer")
	await _finish_game(game)
	# Turm schießt auf einen Champion, wenn kein Vasall da ist
	game = _start(4, [[1, 2], [3, 4]], true)
	arena = game._arena
	_place(game, 3, arena.towers[0].pos + Vector3(5, 0, 0))
	_tick(game, 0.2)
	_check(_hp(game, 3) < 560.0, "Turm schießt nicht auf Champion ohne Vasallen")
	_place(game, 4, arena.towers[0].pos + Vector3(14, 0, 0))
	_tick(game, 3.0)
	_check(_hp(game, 4) == 560.0, "Turm schießt außerhalb der Reichweite")
	await _finish_game(game)


func _test_levels_and_heal() -> void:
	var game := _start(4, [[1, 2], [3, 4]], true)
	var arena = game._arena
	var unit: MobaUnit = arena.units[1]
	_place(game, 1, Vector3(-5, 0, 0))
	var count := 0
	while unit.level < 2 and count < 20:
		var m: MobaUnit = MobaUnit.make_minion(-600 - count, 1, Vector3(-4, 0, 0))
		arena.units[m.id] = m
		arena.server_damage(m.id, 9999.0, 1)
		count += 1
	_check(unit.level == 2 and count == 3, "Stufe 2 nach %d Vasallen (erwartet 3: 3 x %s von %s)" % [count, MobaLevels.XP_MINION, MobaLevels.xp_needed(1)])
	_check(absf(unit.max_hp - 560.0 * 1.08) < 0.1 and absf(unit.damage_scale - 1.07) < 0.001, "Stufenwerte: %s %s" % [unit.max_hp, unit.damage_scale])
	_check(unit.hp == unit.max_hp, "Stufe heilt nicht den Zuwachs")
	# weit weg: keine Erfahrung
	var far: MobaUnit = arena.units[2]
	_place(game, 2, Vector3(20, 0, 10))
	var m2: MobaUnit = MobaUnit.make_minion(-700, 1, Vector3(-4, 0, 0))
	arena.units[m2.id] = m2
	arena.server_damage(m2.id, 9999.0, 1)
	_check(far.xp == 0.0 and far.level == 1, "Erfahrung für einen weit entfernten Champion")
	# Heilpaket
	var pack_pos: Vector3 = arena.lane.packs[0]["pos"]
	arena.units[3].hp = 100.0
	_place(game, 3, pack_pos)
	_tick(game, 0.2)
	_check(absf(arena.units[3].hp - (100.0 + 560.0 * 0.35)) < 1.0 and not arena.lane.packs[0]["active"], "Heilpaket: hp %s" % arena.units[3].hp)
	arena.units[3].hp = 100.0
	_tick(game, 0.2)
	_check(arena.units[3].hp < 110.0, "Heilpaket zweimal benutzt")
	_place(game, 3, Vector3(0, 0, 0))
	_tick(game, 25.0)
	_check(arena.lane.packs[0]["active"], "Heilpaket kommt nicht wieder")
	# volle Leben: Paket bleibt liegen
	_place(game, 3, pack_pos)
	arena.units[3].hp = arena.units[3].max_hp
	_tick(game, 0.2)
	_check(arena.lane.packs[0]["active"], "Heilpaket bei vollem Leben verbraucht")
	# Basis heilt
	_place(game, 4, arena.cores[1].pos + Vector3(-3, 0, 0))
	arena.units[4].hp = 100.0
	_tick(game, 2.0)
	_check(arena.units[4].hp > 100.0 + 560.0 * 0.2, "Basis heilt nicht: %s" % arena.units[4].hp)
	await _finish_game(game)


## Bewegungsprüfung des Servers (wie im Battle Royale): Sprünge und Rennen werden verworfen.
func _test_move_check() -> void:
	var game := _start(4, [[1, 2], [3, 4]])
	var sync = game._avatars
	_check(sync is MobaAvatarSync, "Avatare ohne Bewegungsprüfung")
	var corrections := []
	sync.correct = func(id: int, pos: Vector3) -> void: corrections.append([id, pos])
	var start: Vector3 = sync.position_of(2)
	sync._store_state(2, start + Vector3(1, 0, 0), 0.0, "run", 1.0)
	_check(sync.position_of(2).distance_to(start + Vector3(1, 0, 0)) < 0.01, "kleiner Schritt abgelehnt")
	sync._store_state(2, start + Vector3(15, 0, 0), 0.0, "run", 1.1)
	_check(sync.rejected == 1 and sync.position_of(2).distance_to(start + Vector3(1, 0, 0)) < 0.01, "Teleport angenommen")
	_check(corrections.size() == 1 and corrections[0][0] == 2, "Spieler nicht zurückgesetzt")
	sync._store_state(2, start + Vector3(300, 0, 0), 0.0, "run", 1.2)
	_check(sync.rejected == 2, "Position außerhalb der Karte angenommen")
	sync._store_state(2, Vector3(NAN, 0, 0), 0.0, "run", 1.3)
	_check(sync.rejected == 3, "NaN angenommen")
	sync._store_state(2, start + Vector3(1, 8, 0), 0.0, "run", 1.4)
	_check(sync.rejected == 4, "Flug angenommen")
	# angemeldeter Sprung (Funkensprung, Wiederbelebung) geht durch
	sync.allow_jump(2, start + Vector3(15, 0, 0))
	sync._store_state(2, start + Vector3(15, 0, 0), 0.0, "run", 1.5)
	_check(sync.rejected == 4 and sync.position_of(2).distance_to(start + Vector3(15, 0, 0)) < 0.01, "angemeldeter Sprung abgelehnt")
	# der Funkensprung des Servers meldet ihn selbst an
	game._arena.server_damage(1, 0.0, 3)
	var jump_from: Vector3 = sync.position_of(1)
	game._arena._server_cast(1, 2, jump_from + Vector3(0, 0, 5))
	var landed: Vector3 = game._avatars.get_avatar(1).global_position
	sync._store_state(1, landed, 0.0, "idle", 2.0) # Spieler 1 ist der Host: immer angenommen
	_check(sync.rejected == 4, "Host geprüft")
	await _finish_game(game)
