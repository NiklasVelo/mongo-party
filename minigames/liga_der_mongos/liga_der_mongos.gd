extends Minigame
## Liga der Mongos (Etappe 2): kleines MOBA für zwei Teams auf einer Bahn. Rechtsklick läuft und
## greift an, Q W E R sind Fähigkeiten. Vor der Runde wählt jeder
## in 15 s einen Champion (Brocken, Säbel, Zunder, Schleuder, Pflaster), sonst bekommt er einen zufälligen.
## Vasallenwellen laufen die Bahn entlang, je Team gibt es einen Turm und einen Kern. Gewonnen hat
## das Team, das den gegnerischen Kern zerstört; nach Ablauf der Zeit zählt das Kern-Leben, dann das
## Turm-Leben, dann die Besiegten.
##
## Die Steuerung selbst liegt unter moba/ (MobaArena) und kennt dieses Spiel nicht; hier stehen
## nur Karte, Teams und Regeln. Gerade Spielerzahl: die Teams lost das Framework aus. Bei
## ungerader Zahl (das Framework kennt dann keine Teams) teilt das Spiel selbst in zwei Teams,
## das kleinere bekommt 20 % mehr Leben.

const Champions := preload("res://minigames/liga_der_mongos/moba/champions.gd")
const CmdLine := preload("res://core/cmdline.gd")
const LigaMap := preload("res://minigames/liga_der_mongos/liga_map.gd")
const MobaAvatarSync := preload("res://minigames/liga_der_mongos/moba/moba_avatar_sync.gd")
const MobaArena := preload("res://minigames/liga_der_mongos/moba/moba_arena.gd")
const MobaPathing := preload("res://minigames/liga_der_mongos/moba/moba_pathing.gd")
const MobaUnit := preload("res://minigames/liga_der_mongos/moba/moba_unit.gd")

const TEAM_NAMES: Array[String] = ["Team Sonne", "Team Mond"] # loc
const TEAM_COLORS: Array[Color] = [Color(1.0, 0.76, 0.15), Color(0.2, 0.82, 0.86)]
const GAME_TIME := 180.0
## So lange steht die Siegmeldung da, bevor die Ergebnistafel kommt
const OVER_TIME := 3.0
## Zum Testen: --moba-time S (Spielzeit) und --moba-struct F (Faktor auf Leben von Turm und Kern).
const SMALL_TEAM_HEALTH := 1.2
const PATH_MARGIN := 0.55

@onready var _avatars: AvatarSync = $Avatars
@onready var _map_root: Node3D = $Map

var _map := LigaMap.new()
var _pathing := MobaPathing.new()
var _arena: MobaArena
## Die zwei Teams dieser Runde (vom Framework oder selbst geteilt), Spieler-IDs sortiert.
var _split: Array = []
var _team_of: Dictionary = {}
var _game_time := GAME_TIME
var _time_left := GAME_TIME
var _over_left := 0.0 # nur Server
var _ranking: Array = []
var _playing := false
var _log_timer := 0.0
var _structure_scale := 1.0


func setup(p_players: Array[int], p_teams: Array) -> void:
	_split = _make_split(p_players, p_teams)
	for team in 2:
		for id: int in _split[team]:
			_team_of[id] = team
	_structure_scale = maxf(0.05, CmdLine.get_value("moba-struct", "1.0").to_float())
	_game_time = maxf(5.0, CmdLine.get_value("moba-time", str(GAME_TIME)).to_float())
	_time_left = _game_time
	_map.build(_map_root, not NetworkManager.is_dedicated_server(), TEAM_COLORS)
	_pathing.build(_map.bounds, _map.obstacles, PATH_MARGIN)
	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	for id in p_players:
		var team: int = _team_of[id]
		var points: Array = _map.spawn_points[team]
		positions.append(points[_split[team].find(id) % points.size()])
		facings.append(-PI * 0.5 if team == 0 else PI * 0.5) # zur Gegenseite
	_avatars.spawn(p_players, positions, facings)
	# Netz-Sync: fremde Figuren beim Spieler vorhersagen (Standard Hybrid; Treffer prüft der Server wie bisher)
	_avatars.use_remote_motion("liga_der_mongos")
	var units: Array = []
	for id in p_players:
		var unit := MobaUnit.new(id, _team_of[id])
		if _split[unit.team].size() < _split[1 - unit.team].size():
			unit.hp_scale = SMALL_TEAM_HEALTH
		units.append(unit)
		_avatars.get_avatar(id).character.set_team_color(TEAM_COLORS[unit.team])
	for team in 2:
		units.append(MobaUnit.make_tower(LigaMap.TOWER_IDS[team], team, _map.tower_pos[team], _structure_scale))
		units.append(MobaUnit.make_core(LigaMap.CORE_IDS[team], team, _map.core_pos[team], _structure_scale))
	_arena = MobaArena.new()
	_arena.name = "Arena"
	add_child(_arena)
	_arena.setup(self, _avatars, _pathing, _map.spawn_points, units, _map.lane, _map.pack_points, _map.structure_nodes)
	_arena.set_team_colors(TEAM_COLORS)
	_arena.unit_died.connect(_on_unit_died)
	if _avatars is MobaAvatarSync:
		_avatars.bounds = _map.bounds.grow(2.0)
		_avatars.max_speed = _max_speed
		_avatars.correct = func(id: int, pos: Vector3) -> void: _arena.server_correct(id, pos)


func start() -> void:
	_playing = true
	_time_left = _game_time
	Sfx.play("gong", -8.0)
	_arena.begin()


func on_player_left(id: int) -> void:
	_arena.remove_unit(id)
	if not _playing:
		return
	for team in 2:
		if _active_members(team) == 0:
			_finish_with(1 - team)
			return


func force_finish() -> void:
	_finish_by_score()
	finish(_ranking)


func _physics_process(delta: float) -> void:
	if _over_left > 0.0:
		_over_left -= delta
		if _over_left <= 0.0:
			finish(_ranking)
	if not _playing or _finished:
		return
	if _arena.picking:
		if _arena.hud:
			# Wer wählt, sieht die Zeit im Auswahlfenster; Zuschauer hier oben
			_arena.hud.top_text = "" if _arena.pick_panel else tr("Champion-Wahl: noch %d s") % ceili(_arena.pick_left)
		return # die Spielzeit läuft erst nach der Wahl
	_time_left = maxf(0.0, _time_left - delta)
	if _arena.hud:
		_arena.hud.top_text = tr("%s Kern %d %%  ·  %d:%02d  ·  Kern %d %% %s") % [tr(TEAM_NAMES[0]), _core_percent(0),
				int(_time_left) / 60, int(_time_left) % 60, _core_percent(1), tr(TEAM_NAMES[1])]
	if is_server():
		_log_timer -= delta
		if _log_timer <= 0.0:
			_log_timer = 20.0
			NetworkManager.log_info("Liga der Mongos: noch %d s, Kern %d %% : %d %%, Turm %d %% : %d %%, Vasallen %d, Besiegte %d : %d, Zauber %d" % [
					ceili(_time_left), _core_percent(0), _core_percent(1), _tower_percent(0), _tower_percent(1),
					_arena.units.values().filter(func(u: MobaUnit) -> bool: return u.kind == MobaUnit.Kind.MINION).size(),
					_team_kills(0), _team_kills(1), _arena.cast_count])
	if is_server() and _time_left <= 0.0:
		_finish_by_score()


# --- Regeln ----------------------------------------------------------------------------------

func _on_unit_died(unit: MobaUnit, _killer_id: int) -> void:
	if unit.kind == MobaUnit.Kind.CORE and _playing:
		_finish_with(1 - unit.team)


func _team_kills(team: int) -> int:
	return _arena.team_kills(team)


func _active_members(team: int) -> int:
	return _arena.champions().filter(func(u: MobaUnit) -> bool: return u.team == team and not u.left).size()


## Höchstens so schnell (m/s) kann der Champion von id laufen (für die Bewegungsprüfung).
func _max_speed(id: int) -> float:
	return PlayerAvatar.SPEED * _arena.max_speed_factor(id)


func _tower_percent(team: int) -> int:
	var tower: MobaUnit = _arena.towers.get(team)
	return ceili(tower.hp / tower.max_hp * 100.0) if tower else 0


func _core_percent(team: int) -> int:
	var core: MobaUnit = _arena.cores.get(team)
	return ceili(core.hp / core.max_hp * 100.0) if core else 0


## Zeitlimit: mehr Kern-Leben (Anteil) gewinnt, dann mehr Turm-Leben, dann mehr Besiegte; sonst alle Platz 1.
func _finish_by_score() -> void:
	if not _playing:
		return
	var scores: Array = []
	for team in 2:
		var core: MobaUnit = _arena.cores[team]
		var tower: MobaUnit = _arena.towers[team]
		scores.append([core.hp / core.max_hp, tower.hp / tower.max_hp, _team_kills(team)])
	NetworkManager.log_info("Liga der Mongos: Zeitende, Kern %d %% : %d %%, Besiegte %d : %d, Zauber %d" % [_core_percent(0), _core_percent(1),
			_team_kills(0), _team_kills(1), _arena.cast_count])
	for i in 3:
		if not is_equal_approx(scores[0][i], scores[1][i]):
			_finish_with(0 if scores[0][i] > scores[1][i] else 1)
			return
	_end([players.duplicate()], -1) # unentschieden: alle teilen Platz 1


## Sieger-Team auf Platz 1, das andere auf Platz 2.
func _finish_with(winner: int) -> void:
	if not _playing:
		return
	NetworkManager.log_info("Liga der Mongos: Sieger %s, Kern %d %% : %d %%, Besiegte %d : %d, Zauber %d" % [TEAM_NAMES[winner],
			_core_percent(0), _core_percent(1), _team_kills(0), _team_kills(1), _arena.cast_count])
	_end([_split[winner].duplicate(), _split[1 - winner].duplicate()], winner)


## Server: Siegmeldung an alle, die Rangliste folgt nach OVER_TIME.
func _end(ranking: Array, winner: int) -> void:
	_ranking = ranking
	_over_left = OVER_TIME
	rpc_clients(&"_rpc_over", winner)
	_on_over(winner)


@rpc("authority", "call_remote", "reliable")
func _rpc_over(winner: int) -> void:
	_on_over(winner)


func _on_over(winner: int) -> void:
	_playing = false
	_arena.running = false
	if _arena.hud:
		_arena.hud.big_text = tr("%s gewinnt!") % tr(TEAM_NAMES[winner]) if winner >= 0 else tr("Unentschieden!")
		_arena.hud.big_text_left = 6.0


## Zwei Teams: die des Frameworks, sonst abwechselnd nach Spieler-ID (auf allen Rechnern gleich).
func _make_split(p_players: Array[int], p_teams: Array) -> Array:
	var result: Array = [[], []]
	if p_teams.size() == 2:
		for team in 2:
			result[team] = p_teams[team].duplicate()
			result[team].sort()
		return result
	var sorted := p_players.duplicate()
	sorted.sort()
	for i in sorted.size():
		result[i % 2].append(sorted[i])
	return result
