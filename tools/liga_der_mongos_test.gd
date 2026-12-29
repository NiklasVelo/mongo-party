extends Node
## Test der Liga der Mongos ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/liga_der_mongos_test.tscn
## Prüft Eintrag (nur auf Wunsch des Spielleiters), Champions, Karte und Wegsuche, Teamaufteilung
## bei gerader und ungerader Spielerzahl, Fähigkeiten (Abklingzeit, Reichweite, Treffer, kein
## Eigenbeschuss), Angriff, Tod und Wiederbelebung, Bauwerke (Kern erst nach dem Turm), Vasallen-
## wellen, Turmziele, Heilpakete, Basisheilung, Stufen, Bewegungsprüfung des Servers sowie Sieg
## (Kern), Zeitlimit (Kern-Leben, Turm-Leben, Besiegte), Weggang, Champion-Wahl, Lauftempo und die
## Anzeige normaler Angriffe (Ausholen, Hiebspur, Geschoss, Trefferblitz).
## Endet mit 0 (alles gut) oder 1.

const Champions := preload("res://minigames/liga_der_mongos/moba/champions.gd")
const GameScene := preload("res://minigames/liga_der_mongos/liga_der_mongos.tscn")
const LigaMap := preload("res://minigames/liga_der_mongos/liga_map.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ModeSettings := preload("res://core/mode_settings.gd")
const MobaActions := preload("res://minigames/liga_der_mongos/moba/moba_actions.gd")
const MobaBotScript := preload("res://minigames/liga_der_mongos/moba/moba_bot.gd")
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
	await _test_brocken()
	await _test_saebel()
	await _test_schleuder()
	await _test_pflaster()
	await _test_status_rules()
	await _test_assignment()
	_test_bot_logic()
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
func _start(count: int, teams: Array, with_lane := false, champion := "zunder") -> Minigame:
	var game: Minigame = GameScene.instantiate()
	game.info = MinigameRegistry.get_info(ID)
	for id in range(1, count + 1):
		game.players.append(id)
	add_child(game)
	game.set_physics_process(false)
	game.setup(game.players, teams)
	game._arena.set_process(false)
	game._arena.set_physics_process(false)
	game._arena.forced_champion = champion # sonst würfelt der Server (Prüfungen rechnen mit festen Werten)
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


## Erst steht die Siegmeldung da (auf Clients per _rpc_over), dann kommt die Rangliste.
func _check_verdict(game: Minigame, winner: int) -> void:
	_check(not game._playing and _rankings.is_empty(), "Rangliste kommt ohne Siegmeldung")
	_check(game._arena.hud == null or game._arena.hud.big_text == "%s gewinnt!" % game.TEAM_NAMES[winner], "keine Siegmeldung")
	game._physics_process(game.OVER_TIME + 0.1)


func _finish_game(game: Minigame) -> void:
	game.queue_free()
	await _frames(1)


# --- Bausteine -------------------------------------------------------------------------------

func _test_info() -> void:
	var info := MinigameRegistry.get_info(ID)
	_check(info != null and info.title == "Liga der Mongos", "nicht angemeldet")
	if info == null:
		return
	var off: Array = ModeSettings.defaults()["off"]
	_check(not info.off_by_default and not off.has(ID), "nicht anfangs eingeschaltet")
	_check(not info.supports_solo and info.supports_teams and info.max_teams == 2, "nur zwei Teams")
	_check(info.min_players == 4 and info.max_players == 12, "Spielerzahl")
	_check(info.team_names.size() == 2 and info.team_colors.size() == 2, "Teamnamen und -farben")
	_check(info.record == MinigameInfo.Record.NONE, "Rekord ohne Wertung")
	# Auslosung mit den Standard-Einstellungen: nur, wenn zwei gleich große Teams aufgehen. Alle anderen Modi waren schon
	# dran, die Liga käme also sicher, wenn sie dürfte.
	var others: Array[String] = []
	others.assign(MinigameRegistry.all_infos().map(func(i: MinigameInfo) -> String: return i.id).filter(
			func(id: String) -> bool: return id != ID))
	for count in range(1, 13):
		var even := count >= 4 and count % 2 == 0
		_check((MinigameRegistry.pick(count, others, false, off).id == ID) == even, "%d Spieler: Auslosung falsch" % count)
		_check(MinigameRegistry.fits(info, count, off) == even, "%d Spieler: Abstimmung falsch" % count)
		_check(MinigameRegistry.pick_several(100, count, others, false, off).has(ID) == even, "%d Spieler: Vorschläge falsch" % count)
		_check(MinigameRegistry.pick(count, others, false, off, true).id != ID, "%d Spieler: kommt in der Solo-Runde" % count)
	# Feste Teams (Team-Modus): nur zwei gleich große
	var fixed: Array[Array] = [[2, 2], [6, 6], [3, 2], [1, 1], [3, 1], [2, 2, 2]]
	for i in fixed.size():
		var sizes: Array[int] = []
		sizes.assign(fixed[i])
		var total: int = sizes.reduce(func(sum: int, size: int) -> int: return sum + size)
		_check((MinigameRegistry.pick(total, others, false, off, false, sizes).id == ID) == (i < 2), "feste Teams %s: Auslosung falsch" % [sizes])


func _test_champions() -> void:
	var ids: Array = Champions.all().map(func(def) -> String: return def.id)
	_check(ids == ["brocken", "saebel", "zunder", "schleuder", "pflaster"], "Champions: %s" % [ids])
	for def in Champions.all():
		# gut 30 % langsamer als eine normale Figur (vorher wirkte alles zu schnell)
		var meters: float = def.speed() * PlayerAvatar.SPEED
		_check(meters >= 3.5 and meters <= 4.8, "%s läuft %.1f m/s (soll 3,5 bis 4,8)" % [def.id, meters])
	var roles := {}
	for def in Champions.all():
		_check(def.problems().is_empty(), "Champion unvollständig: %s" % [def.problems()])
		_check(Champions.get_def(def.id) == def, "%s nicht über die Kennung zu finden" % def.id)
		roles[def.role] = true
		_check(def.abilities.size() == 4 and def.abilities[3].cooldown >= 30.0, "%s: R nicht „groß“ (Abklingzeit ab 30 s)" % def.id)
		for ability in def.abilities:
			_check(ability.description != "" and ability.description.length() < 100, "%s/%s: Beschreibung fehlt oder zu lang" % [def.id, ability.name])
	_check(roles.size() == 5, "Rollen nicht alle verschieden: %s" % [roles.keys()])
	# jede Zielart kommt vor, damit die Bots und die Anzeige sie alle können müssen
	var kinds := {}
	for def in Champions.all():
		for ability in def.abilities:
			kinds[ability.targeting] = true
	_check(kinds.size() == 6, "nicht alle Zielarten benutzt: %s" % [kinds.keys()])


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
	_check_verdict(game, 0)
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
	_check_verdict(game, 1)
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


# --- Die vier weiteren Champions -----------------------------------------------------------------

func _give(game: Minigame, id: int, champion_id: String) -> void:
	game._arena.units[id].assign(Champions.get_def(champion_id))


## Alle vier Spieler weit weg voneinander (mitten auf der Bahn stören keine Bauwerke).
func _spread(game: Minigame) -> void:
	_place(game, 1, Vector3(-20, 0, -10))
	_place(game, 2, Vector3(-20, 0, 10))
	_place(game, 3, Vector3(20, 0, -10))
	_place(game, 4, Vector3(20, 0, 10))


## Schaden, den die Einheit id von „roh“ wirklich nimmt (Rüstung).
func _dmg(game: Minigame, id: int, raw: float) -> float:
	return raw * 100.0 / (100.0 + game._arena.units[id].armor)


func _close(a: float, b: float, what: String) -> void:
	_check(absf(a - b) < 0.2, "%s: %s statt %s" % [what, snappedf(a, 0.01), snappedf(b, 0.01)])


func _test_brocken() -> void:
	var game := _start(4, [[1, 2], [3, 4]])
	await _frames(1)
	var arena = game._arena
	_give(game, 1, "brocken")
	var b = arena.units[1]
	_check(b.max_hp == 940.0 and b.hp == 940.0 and b.def.attack_range < 4.0, "Brocken: Werte")
	_spread(game)
	# Q Schildwurf: Schaden und langsamer
	_place(game, 1, Vector3(-3, 0, -8))
	_place(game, 3, Vector3(-3, 0, -2))
	arena._server_cast(1, 0, Vector3(-3, 0, -2))
	_tick(game, 1.0)
	_close(_hp(game, 3), 560.0 - _dmg(game, 3, 70.0), "Schildwurf: Schaden")
	_check(arena.units[3].slow_left > 0.0 and absf(arena.units[3].slow_factor - 0.6) < 0.01, "Schildwurf verlangsamt nicht")
	# W Steinhaut: Schild nimmt Schaden zuerst auf, läuft nach 3 s aus
	arena._server_cast(1, 1, Vector3.ZERO)
	_close(b.shield, 940.0 * 0.15, "Steinhaut: Schild")
	arena.server_damage(1, 100.0, 3)
	_check(b.hp == 940.0 and absf(b.shield - (141.0 - _dmg(game, 1, 100.0))) < 0.2, "Schild nimmt den Schaden nicht auf (hp %s, Schild %s)" % [b.hp, b.shield])
	arena.server_damage(1, 200.0, 3)
	_check(b.shield == 0.0 and b.hp < 940.0 and b.hp > 940.0 - _dmg(game, 1, 200.0), "Rest des Schildes nicht verbraucht (hp %s)" % b.hp)
	arena._server_cast(1, 1, Vector3.ZERO)
	_check(b.shield == 0.0, "Steinhaut trotz Abklingzeit")
	_tick(game, 12.0)
	arena._server_cast(1, 1, Vector3.ZERO)
	_check(b.shield > 0.0, "Steinhaut nach Abklingzeit nicht möglich")
	_tick(game, 3.2)
	_check(b.shield == 0.0, "Schild läuft nicht aus")
	# E Stampfer: Schaden und Betäubung nur in der Nähe
	b.hp = b.max_hp
	_place(game, 1, Vector3(-3, 0, -8))
	_place(game, 3, Vector3(-3, 0, -6))
	_place(game, 4, Vector3(-3, 0, -3.5))
	arena.units[3].hp = 560.0
	arena._server_cast(1, 2, Vector3.ZERO)
	_close(_hp(game, 3), 560.0 - _dmg(game, 3, 50.0), "Stampfer: Schaden")
	_check(_hp(game, 4) == 560.0, "Stampfer trifft zu weit weg")
	_check(arena.units[3].stun_until > 0.0 and arena.units[3].is_stunned() and arena.units[4].stun_until == 0.0, "Stampfer betäubt falsch")
	arena._server_cast(3, 0, Vector3(-3, 0, -8))
	_check(arena._projectiles.is_empty() and arena.units[3].cd_ready[0] == 0.0, "Betäubter wirkt eine Fähigkeit")
	_place(game, 1, Vector3(-3, 0, -7))
	arena._server_attack(3, 1)
	_check(_hp(game, 1) == b.max_hp, "Betäubter greift an")
	_tick(game, 0.8)
	arena._server_cast(3, 0, Vector3(-3, 0, -8))
	_check(arena._projectiles.size() == 1, "Betäubung hört nicht auf")
	_tick(game, 1.0)
	# R Lawine: Sprung 8 m auf die Bahn, Schaden und Rückstoß im Umkreis
	_spread(game)
	_place(game, 1, Vector3(-6, 0, 0))
	_place(game, 3, Vector3(3, 0, 0.5))
	arena.units[3].hp = 560.0
	arena._server_cast(1, 3, Vector3(20, 0, 0)) # weiter als 8 m: gekürzt
	var landed: Vector3 = game._avatars.get_avatar(1).global_position
	_check(absf(landed.x - 2.0) < 0.8 and absf(landed.z) < 0.8, "Lawine: Landung %s" % landed)
	_close(_hp(game, 3), 560.0 - _dmg(game, 3, 120.0), "Lawine: Schaden")
	_check(game._avatars._jumps.has(3) and game._avatars._jumps[3]["to"].x > 5.0, "Lawine: kein Rückstoß weg vom Aufprall (%s)" % [game._avatars._jumps.get(3)])
	await _finish_game(game)


func _test_saebel() -> void:
	var game := _start(4, [[1, 2], [3, 4]])
	await _frames(1)
	var arena = game._arena
	_give(game, 1, "saebel")
	var s = arena.units[1]
	_check(s.max_hp == 720.0 and s.def.attack_range < 4.0, "Säbel: Werte")
	_spread(game)
	# Q Wirbel: nur wer nah ist
	_place(game, 1, Vector3(-3, 0, -8))
	_place(game, 3, Vector3(-3, 0, -6))
	_place(game, 4, Vector3(-3, 0, -4.5))
	arena._server_cast(1, 0, Vector3.ZERO)
	_close(_hp(game, 3), 560.0 - _dmg(game, 3, 75.0), "Wirbel: Schaden")
	_check(_hp(game, 4) == 560.0, "Wirbel trifft zu weit weg")
	# W Blutdurst: Angriffe heilen um die Hälfte des Schadens, aber nur solange es wirkt
	s.hp = 300.0
	_place(game, 3, Vector3(-3, 0, -6.5))
	arena._server_attack(1, 3)
	_check(s.hp == 300.0, "Heilung ohne Blutdurst")
	_tick(game, 1.0)
	arena._server_cast(1, 1, Vector3.ZERO)
	var before := _hp(game, 3)
	arena._server_attack(1, 3)
	var dealt := before - _hp(game, 3)
	_close(s.hp, 300.0 + dealt * 0.5, "Blutdurst: Heilung")
	_tick(game, 4.5)
	s.hp = 300.0
	arena._server_attack(1, 3)
	_check(s.hp == 300.0, "Blutdurst wirkt zu lange")
	# E Satz: Sprung 6 m, Schaden am Landeplatz, kein Rückstoß
	_spread(game)
	arena.units[3].hp = 560.0
	_place(game, 1, Vector3(-6, 0, 0))
	_place(game, 3, Vector3(0.8, 0, 0.5))
	arena._server_cast(1, 2, Vector3(5, 0, 0))
	_close(_hp(game, 3), 560.0 - _dmg(game, 3, 60.0), "Satz: Schaden")
	_check(not game._avatars._jumps.has(3), "Satz stößt zurück")
	# R Richtspruch: Einheit nahe der Maus, mehr gegen Angeschlagene, nichts in Reichweite = bleibt bereit
	_spread(game)
	_place(game, 1, Vector3(-3, 0, -8))
	_place(game, 3, Vector3(-3, 0, -5))
	arena.units[3].hp = 560.0
	arena._server_cast(1, 3, Vector3(-3, 0, -5))
	_close(_hp(game, 3), 560.0 - _dmg(game, 3, 150.0), "Richtspruch: Schaden")
	s.cd_ready[3] = 0.0
	arena.units[3].hp = 220.0
	arena._server_cast(1, 3, Vector3(-3, 0, -5))
	_close(_hp(game, 3), 220.0 - _dmg(game, 3, 225.0), "Richtspruch gegen Angeschlagene: +50 %")
	s.cd_ready[3] = 0.0
	_place(game, 3, Vector3(-3, 0, 2))
	arena._server_cast(1, 3, Vector3(-3, 0, 2))
	_check(s.cd_ready[3] == 0.0, "Richtspruch ohne Ziel in Reichweite verbraucht die Abklingzeit")
	await _finish_game(game)


func _test_schleuder() -> void:
	var game := _start(4, [[1, 2], [3, 4]])
	await _frames(1)
	var arena = game._arena
	_give(game, 1, "schleuder")
	var s = arena.units[1]
	_check(s.max_hp == 480.0 and s.def.attack_range >= 8.0, "Schleuder: Werte")
	_spread(game)
	# Q Durchschlag: beide Gegner in der Linie, Mitspieler bleiben heil
	_place(game, 1, Vector3(-3, 0, -8))
	_place(game, 2, Vector3(-3, 0, -6))
	_place(game, 3, Vector3(-3, 0, -4))
	_place(game, 4, Vector3(-3, 0, 1))
	arena._server_cast(1, 0, Vector3(-3, 0, 5))
	_tick(game, 1.0)
	_close(_hp(game, 3), 560.0 - _dmg(game, 3, 80.0), "Durchschlag: erster Gegner")
	_close(_hp(game, 4), 560.0 - _dmg(game, 4, 80.0), "Durchschlag: zweiter Gegner")
	_check(_hp(game, 2) == 560.0 and arena._projectiles.is_empty(), "Durchschlag: Eigenbeschuss oder hängt")
	# W Dauerfeuer: Angriffe kommen schneller
	_spread(game)
	_place(game, 1, Vector3(-3, 0, -8))
	_place(game, 3, Vector3(-3, 0, -3))
	arena.units[3].hp = 560.0
	arena._server_attack(1, 3)
	var after_first := _hp(game, 3)
	_tick(game, 0.5)
	arena._server_attack(1, 3)
	_check(_hp(game, 3) == after_first, "ohne Dauerfeuer zu schneller Angriff")
	_tick(game, 0.5)
	arena._server_cast(1, 1, Vector3.ZERO)
	arena._server_attack(1, 3)
	var second := _hp(game, 3)
	_tick(game, 0.5)
	arena._server_attack(1, 3)
	_check(_hp(game, 3) < second, "Dauerfeuer: Angriff nach 0,5 s nicht möglich")
	_tick(game, 4.5)
	arena._server_attack(1, 3)
	var third := _hp(game, 3)
	_tick(game, 0.5)
	arena._server_attack(1, 3)
	_check(_hp(game, 3) == third, "Dauerfeuer wirkt zu lange")
	# E Hechtrolle: höchstens 4 m, kein Schaden
	_place(game, 1, Vector3(-3, 0, -8))
	_place(game, 3, Vector3(-3, 0, -4))
	arena.units[3].hp = 560.0
	arena._server_cast(1, 2, Vector3(-3, 0, 8))
	var rolled: Vector3 = game._avatars.get_avatar(1).global_position
	_check(absf(rolled.z - (-4.0)) < 0.8 and _hp(game, 3) == 560.0, "Hechtrolle: Ziel %s" % rolled)
	# R Riesenkiesel: weit, Schaden und Betäubung
	_spread(game)
	_place(game, 1, Vector3(-9, 0, 0))
	_place(game, 3, Vector3(9, 0, 0))
	arena._server_cast(1, 3, Vector3(9, 0, 0))
	_tick(game, 1.0)
	_close(_hp(game, 3), 560.0 - _dmg(game, 3, 140.0), "Riesenkiesel: Schaden")
	_check(arena.units[3].is_stunned() or arena.units[3].stun_until > 0.0, "Riesenkiesel betäubt nicht")
	await _finish_game(game)


func _test_pflaster() -> void:
	var game := _start(4, [[1, 2], [3, 4]])
	await _frames(1)
	var arena = game._arena
	_give(game, 1, "pflaster")
	var p = arena.units[1]
	_check(p.max_hp == 520.0 and p.def.attack_range >= 7.0, "Pflaster: Werte")
	_spread(game)
	# Q Heilwelle: der Verbündete nahe der Maus, höchstens bis zum höchsten Leben, sonst die eigene Figur
	_place(game, 1, Vector3(-3, 0, -8))
	_place(game, 2, Vector3(-3, 0, -4))
	arena.units[2].hp = 200.0
	arena._server_cast(1, 0, Vector3(-3, 0, -4))
	_close(_hp(game, 2), 330.0, "Heilwelle: Heilung")
	p.cd_ready[0] = 0.0
	arena.units[2].hp = 540.0
	arena._server_cast(1, 0, Vector3(-3, 0, -4))
	_close(_hp(game, 2), 560.0, "Heilwelle über das höchste Leben")
	p.cd_ready[0] = 0.0
	_place(game, 2, Vector3(-3, 0, 5)) # außer Reichweite
	arena.units[2].hp = 200.0
	p.hp = 300.0
	arena._server_cast(1, 0, Vector3(-3, 0, 5))
	_check(_hp(game, 2) == 200.0 and absf(p.hp - 430.0) < 0.2, "Heilwelle außer Reichweite (Ziel %s, selbst %s)" % [_hp(game, 2), p.hp])
	arena._server_cast(1, 0, Vector3(-3, 0, 5))
	_check(p.cd_ready[0] > 0.0, "Heilwelle hat keine Abklingzeit")
	# W Schutzkuppel: Schild für Verbündete in der Fläche, nicht für Gegner
	_spread(game)
	_place(game, 1, Vector3(-3, 0, -8))
	_place(game, 2, Vector3(-3, 0, -6.5))
	_place(game, 3, Vector3(-3, 0, -6))
	arena._server_cast(1, 1, Vector3(-3, 0, -7))
	_tick(game, 0.1)
	_check(arena.units[1].shield == 110.0 and arena.units[2].shield == 110.0 and arena.units[3].shield == 0.0, "Schutzkuppel: Schilde %s/%s/%s" % [
			arena.units[1].shield, arena.units[2].shield, arena.units[3].shield])
	# E Fessel: festgehalten (Sprung gesperrt, Zauber und Angriff nicht)
	_spread(game)
	_give(game, 3, "saebel")
	_place(game, 1, Vector3(-3, 0, -8))
	_place(game, 3, Vector3(-3, 0, -3))
	arena.units[3].hp = arena.units[3].max_hp
	arena._server_cast(1, 2, Vector3(-3, 0, -3))
	_tick(game, 1.0)
	var rooted = arena.units[3]
	_check(rooted.root_until > 0.0 and rooted.is_rooted() and not rooted.is_stunned(), "Fessel hält nicht fest")
	_check(rooted.hp < rooted.max_hp, "Fessel macht keinen Schaden")
	arena._server_cast(3, 2, Vector3(-3, 0, -8)) # Satz
	_check(rooted.cd_ready[2] == 0.0, "Festgehaltener springt")
	arena._server_cast(3, 0, Vector3.ZERO) # Wirbel geht
	_check(rooted.cd_ready[0] > 0.0, "Festgehaltener kann nicht zaubern")
	_tick(game, 0.5)
	_check(not rooted.is_rooted() or rooted.root_left > 0.0, "Festhalten (Anzeige) ungeprüft")
	# R Hymne: Tempo und Heilung über Zeit für Verbündete in der Nähe
	_spread(game)
	_place(game, 1, Vector3(-3, 0, -8))
	_place(game, 2, Vector3(-3, 0, -2))
	_place(game, 3, Vector3(-3, 0, -4))
	arena.units[2].hp = 300.0
	var base: float = arena.units[2].def.speed()
	arena._server_cast(1, 3, Vector3.ZERO)
	_close(arena.max_speed_factor(2), base * 1.3, "Hymne: Tempo")
	_check(arena.max_speed_factor(3) == arena.units[3].def.speed(), "Hymne beschleunigt Gegner")
	_tick(game, 1.1)
	_close(_hp(game, 2), 330.0, "Hymne: erste Heilung")
	_tick(game, 3.0)
	_close(_hp(game, 2), 420.0, "Hymne: Heilung über 4 s")
	_check(arena.max_speed_factor(2) == base, "Tempo-Schub hört nicht auf")
	await _finish_game(game)


func _test_status_rules() -> void:
	var game := _start(4, [[1, 2], [3, 4]])
	await _frames(1)
	var arena = game._arena
	_give(game, 1, "brocken")
	_spread(game)
	# Tod löscht alle Statuseffekte (auch Schild)
	var victim = arena.units[3]
	arena._server_status(victim, arena.Status.STUN, 1.0, 5.0)
	arena._server_status(victim, arena.Status.SHIELD, 50.0, 5.0)
	_check(victim.is_stunned() and victim.shield == 50.0, "Status wird nicht gesetzt")
	arena.server_damage(3, 9999.0, 1)
	_check(not victim.alive and not victim.is_stunned() and victim.shield == 0.0 and victim.stun_until == 0.0, "Tod behält Statuseffekte")
	arena._server_status(victim, arena.Status.STUN, 1.0, 5.0)
	_check(not victim.is_stunned(), "Toter wird betäubt")
	# Statuseffekte laufen auch auf der Anzeige ab
	var other = arena.units[4]
	arena._server_status(other, arena.Status.ROOT, 1.0, 0.3)
	other.tick_client(0.5)
	_check(not other.is_rooted(), "Festhalten läuft in der Anzeige nicht ab")
	# Wiederholter Schild ersetzt nie durch Schwächeres
	arena._server_status(other, arena.Status.SHIELD, 100.0, 3.0)
	arena._server_status(other, arena.Status.SHIELD, 40.0, 3.0)
	_check(other.shield == 100.0, "schwächerer Schild ersetzt den stärkeren")
	# Kontrolleffekte treffen Vasallen und Bauwerke nicht (nur Champions), Schaden schon
	var tower = arena.towers[1]
	var tower_hp: float = tower.hp
	arena._server_hit(tower, arena.units[1].def.abilities[2], 1, 1.0, tower.pos)
	_check(tower.hp < tower_hp and tower.stun_until == 0.0, "Turm wird betäubt oder nicht getroffen")
	await _finish_game(game)


func _test_assignment() -> void:
	# Ohne Wahl zufällig: im Team nie doppelt, über viele Läufe nicht immer dasselbe
	var game := _start(4, [[1, 2], [3, 4]], false, "")
	await _frames(1)
	var arena = game._arena
	var seen := {}
	for run in 25:
		arena.begin()
		_tick(game, arena.PICK_TIME + 0.1)
		_check(not arena.picking and arena.running, "Wahl endet nicht nach der Zeit")
		for team in [[1, 2], [3, 4]]:
			_check(arena.units[team[0]].def.id != arena.units[team[1]].def.id, "Team mit doppeltem Champion: %s" % arena.units[team[0]].def.id)
		seen[arena.units[1].def.id] = true
		for id in range(1, 5):
			_check(arena.units[id].hp == arena.units[id].max_hp and arena.units[id].alive, "Spieler %d nach der Verteilung nicht bereit" % id)
	_check(seen.size() >= 3, "Verteilung nicht zufällig: %s" % [seen.keys()])
	await _finish_game(game)
	# erzwungen (Tests, Botläufe): keine Wahl
	game = _start(4, [[1, 2], [3, 4]], false, "pflaster")
	await _frames(1)
	_check(not game._arena.picking and game._arena.pick_panel == null, "mit --moba-champion trotzdem eine Wahl")
	_check(game._arena.units.values().filter(func(u: MobaUnit) -> bool: return u.kind == MobaUnit.Kind.CHAMPION).all(
			func(u: MobaUnit) -> bool: return u.def.id == "pflaster"), "erzwungener Champion nicht übernommen")
	await _finish_game(game)
	# 12 Spieler: sechs je Team, fünf Champions: alle kommen vor, einer doppelt
	game = _start(12, [[1, 2, 3, 4, 5, 6], [7, 8, 9, 10, 11, 12]], false, "")
	await _frames(1)
	arena = game._arena
	_check(arena.can_pick(1, "zunder") and arena.can_pick(2, "zunder"), "12 Spieler: zwei gleiche im Team erlaubt")
	arena._server_pick(1, "zunder")
	arena._server_pick(2, "zunder")
	_check(not arena.can_pick(3, "zunder"), "12 Spieler: drei gleiche im Team")
	arena._server_pick(3, "zunder")
	_check(not arena.picks.has(3), "12 Spieler: dritte gleiche Wahl angenommen")
	_tick(game, arena.PICK_TIME + 0.1)
	for team in [range(1, 7), range(7, 13)]:
		var ids := {}
		for id in team:
			ids[arena.units[id].def.id] = true
		_check(ids.size() == 5, "12 Spieler: Team ohne genug verschiedene Champions (%s)" % [ids.keys()])
	_check(arena.units[1].def.id == "zunder" and arena.units[2].def.id == "zunder", "12 Spieler: Wahl nicht übernommen")
	await _finish_game(game)
	await _test_pick()


## Champion-Wahl: Wahl, Sperre im Team, Gegner dürfen dasselbe, Zeit, Fenster, früheres Ende.
func _test_pick() -> void:
	var game := _start(4, [[1, 2], [3, 4]], false, "")
	await _frames(1)
	var arena = game._arena
	_check(arena.picking and not arena.running, "keine Wahl vor der Runde")
	_check(arena.units[1].def == null, "Champion schon vor der Wahl vergeben")
	_check(arena.pick_panel != null, "kein Auswahlfenster für den Spieler")
	# die Spielzeit steht während der Wahl
	var before: float = game._time_left
	game._physics_process(3.0)
	_check(game._time_left == before, "Spielzeit läuft während der Wahl")
	_check(arena.hud.top_text == "", "Kopfzeile doppelt zum Auswahlfenster")
	arena._server_pick(1, "saebel")
	_check(arena.picks.get(1) == "saebel", "Wahl nicht angenommen")
	_check(not arena.can_pick(2, "saebel"), "Mitspieler darf denselben Champion")
	arena._server_pick(2, "saebel")
	_check(not arena.picks.has(2), "doppelte Wahl im Team angenommen")
	_check(arena.can_pick(3, "saebel"), "Gegner darf denselben Champion nicht")
	arena._server_pick(3, "saebel")
	arena._server_pick(1, "zunder") # umentscheiden
	_check(arena.picks.get(1) == "zunder" and arena.can_pick(2, "saebel"), "Umentscheiden gibt den alten Champion nicht frei")
	arena._server_pick(2, "nichts")
	_check(not arena.picks.has(2), "unbekannter Champion angenommen")
	arena._server_pick(2, "zunder")
	_check(not arena.picks.has(2), "Mitspieler bekommt den gewählten Champion")
	var panel = arena.pick_panel
	panel.refresh()
	_check(panel._buttons["zunder"].disabled and not panel._buttons["saebel"].disabled, "Fenster: Knöpfe falsch gesperrt")
	arena._server_pick(2, "pflaster")
	_check(arena._server_pick_left > arena.PICK_ALL_DONE, "endet, obwohl noch jemand wählt")
	arena._server_pick(4, "brocken")
	_check(arena._server_pick_left <= arena.PICK_ALL_DONE, "alle haben gewählt, die Wahl läuft trotzdem weiter")
	_tick(game, arena.PICK_ALL_DONE + 0.1)
	_check(arena.running and not arena.picking, "Runde beginnt nach der Wahl nicht")
	var got: Array = range(1, 5).map(func(id: int) -> String: return arena.units[id].def.id)
	_check(got == ["zunder", "pflaster", "saebel", "brocken"], "Wahl nicht übernommen: %s" % [got])
	_check(not is_instance_valid(panel) or panel.is_queued_for_deletion(), "Auswahlfenster bleibt offen")
	arena._server_pick(1, "brocken")
	_check(arena.units[1].def.id == "zunder", "Wahl nach dem Start angenommen")
	# Angriffe sichtbar: Nahkampf holt aus und zieht eine Hiebspur, Fernkampf schießt ein Geschoss
	_place(game, 1, Vector3(0, 0, 0))
	_place(game, 3, Vector3(2, 0, 0))
	arena._rpc_attack_done(3, 1) # Säbel (Nahkampf) schlägt Spieler 1
	_check(arena.slashes.size() == 1, "Nahkampf ohne Hiebspur")
	_check(game._avatars.get_avatar(3).character.is_striking(), "Nahkampf ohne Ausholbewegung")
	arena._rpc_attack_done(1, 3) # Zunder (Fernkampf)
	_check(arena.shot_trails().size() == 1, "Fernkampf ohne Geschoss")
	_check(game._avatars.get_avatar(1).character.is_striking(), "Fernkampf ohne Ausholbewegung")
	arena._update_effects(0.2)
	_check(arena.shot_trails().is_empty() and arena.impacts.size() >= 2, "kein Trefferblitz am Ziel (%d)" % arena.impacts.size())
	arena._update_effects(1.0)
	_check(arena.slashes.is_empty() and arena.impacts.is_empty(), "Angriffsanzeige verschwindet nicht")
	await _finish_game(game)


# --- Bots: wann setzen sie welche Fähigkeit ein? ---------------------------------------------------

## Stand-in für die Arena: nur das, was die Bot-Logik anfragt. Merkt sich die Zauber.
class FakeArena extends Node3D:
	var units := {}
	var positions := {}
	var casts: Array = []
	var towers := {}
	var cores := {}

	func pos_of(id: int) -> Vector3:
		return positions.get(id, Vector3.ZERO)

	func is_targetable(unit) -> bool:
		return unit.alive

	func champions() -> Array:
		return units.values().filter(func(u) -> bool: return u.kind == 0)

	func local_cast(slot: int, at: Vector3) -> void:
		casts.append([slot, at])


func _bot_world(champion_id: String, enemy_id: String, gap: float) -> Array:
	var arena := FakeArena.new()
	var me := MobaUnit.new(1, 0)
	me.assign(Champions.get_def(champion_id))
	var enemy := MobaUnit.new(3, 1)
	enemy.assign(Champions.get_def(enemy_id))
	arena.units = { 1: me, 3: enemy }
	arena.positions = { 1: Vector3.ZERO, 3: Vector3(gap, 0, 0) }
	var bot := MobaBotScript.new(arena, 1)
	return [arena, bot, me, enemy]


func _fight(world: Array, gap: float) -> Array:
	var me = world[2]
	var enemy = world[3]
	var fired: Array = []
	for slot in [3, 1, 0, 2]:
		if world[1]._try_ability(slot, me, Vector3.ZERO, enemy, Vector3(gap, 0, 0), gap - enemy.radius):
			fired.append(slot)
	return fired


func _test_bot_logic() -> void:
	# Im Nahkampf mit einem Champion setzt jeder Champion mindestens eine Fähigkeit ein
	for def in Champions.all():
		var gap := 1.8 if def.attack_range < 4.0 else 5.0 # Nahkämpfer stehen dicht dran
		var world := _bot_world(def.id, "zunder", gap)
		_check(not _fight(world, gap).is_empty(), "%s: Bot setzt in keinem Kampf eine Fähigkeit ein" % def.id)
	# Abklingzeit wird beachtet
	var world := _bot_world("brocken", "zunder", 2.0)
	for slot in 4:
		world[2].cd_left[slot] = 1.0
	_check(_fight(world, 2.0).is_empty(), "Bot wirkt trotz Abklingzeit")
	# Richtspruch erst bei angeschlagenem Ziel
	world = _bot_world("saebel", "zunder", 3.0)
	_check(not _fight(world, 3.0).has(3), "Richtspruch gegen vollen Gegner")
	world[3].hp = world[3].max_hp * 0.3
	_check(_fight(world, 3.0).has(3), "Richtspruch gegen angeschlagenen Gegner bleibt aus")
	# Große Fähigkeiten nicht an Vasallen
	world = _bot_world("zunder", "zunder", 5.0)
	var minion := MobaUnit.make_minion(-100, 1, Vector3(5, 0, 0))
	_check(not world[1]._try_ability(3, world[2], Vector3.ZERO, minion, minion.pos, 4.5), "Meteor an einen Vasallen verschwendet")
	# Reine Fluchtsprünge nicht im Kampf; Angriffssprünge (Lawine) gegen Champions mit Abstand
	world = _bot_world("schleuder", "zunder", 5.0)
	_check(not _fight(world, 5.0).has(2), "Hechtrolle im Kampf")
	world = _bot_world("brocken", "zunder", 5.0)
	_check(_fight(world, 5.0).has(3), "Lawine gegen einen Champion in Sprungweite bleibt aus")
	# Ein Gegner-Champion, der nicht vorankommt (wird geheilt), wird nach einer Weile in Ruhe gelassen
	world = _bot_world("pflaster", "pflaster", 5.0)
	var stall_bot = world[1]
	_check(stall_bot._check_stall(world[3], world[2], Vector3.ZERO, null, true) == world[3], "Stall: erstes Ziel nicht übernommen")
	_check(stall_bot._check_stall(world[3], world[2], Vector3.ZERO, null, true) == world[3], "Stall: zu früh aufgegeben")
	stall_bot._focus_since -= 20.0
	_check(stall_bot._check_stall(world[3], world[2], Vector3.ZERO, null, true) == null, "Stall: Bot hängt am nicht verwundbaren Champion")
	_check(stall_bot._pick_target(world[2], Vector3.ZERO, null, true) == null, "Stall: Champion wird in der Pause wieder gewählt")
	# Pflaster: Heilwelle auf den angeschlagenen Verbündeten, sonst nichts
	world = _bot_world("pflaster", "zunder", 20.0)
	var ally := MobaUnit.new(2, 0)
	ally.assign(Champions.get_def("brocken"))
	world[0].units[2] = ally
	world[0].positions[2] = Vector3(4, 0, 0)
	_check(not world[1]._try_support(world[2], Vector3.ZERO), "Bot heilt Gesunde oder wirkt ohne Gegner")
	ally.hp = ally.max_hp * 0.3
	_check(world[1]._try_support(world[2], Vector3.ZERO) and world[0].casts[0][0] == 0 and world[0].casts[0][1].is_equal_approx(Vector3(4, 0, 0)),
			"Bot heilt den angeschlagenen Verbündeten nicht: %s" % [world[0].casts])
	# Schutzkuppel/Hymne erst, wenn ein Gegner-Champion in der Nähe ist und jemand Hilfe braucht
	world[0].casts.clear()
	world[2].cd_left[0] = 1.0 # Heilwelle in Abklingzeit
	world[0].positions[3] = Vector3(10, 0, 0)
	_check(world[1]._try_support(world[2], Vector3.ZERO), "Bot schützt im Kampf nicht")
	for world_free in [world[0], world[1], world[2], world[3]]:
		if world_free is Node:
			world_free.free()
