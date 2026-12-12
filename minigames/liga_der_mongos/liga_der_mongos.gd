extends Minigame
## Liga der Mongos (Etappe 1): kleines MOBA für zwei Teams. Rechtsklick läuft und greift an,
## Q W E R sind Fähigkeiten mit Zielen und Abklingzeiten. Jeder bekommt zufällig einen Champion
## (bisher gibt es einen: Zunder). Gewonnen hat das Team, das zuerst genug Gegner besiegt hat
## oder nach Ablauf der Zeit mehr besiegt hat. Karte mit Türmen und Vasallen folgt später.
##
## Die Steuerung selbst liegt unter moba/ (MobaArena) und kennt dieses Spiel nicht; hier stehen
## nur Karte, Teams und Regeln. Gerade Spielerzahl: die Teams lost das Framework aus. Bei
## ungerader Zahl (das Framework kennt dann keine Teams) teilt das Spiel selbst in zwei Teams,
## das kleinere bekommt 20 % mehr Leben.

const Champions := preload("res://minigames/liga_der_mongos/moba/champions.gd")
const CmdLine := preload("res://core/cmdline.gd")
const LigaMap := preload("res://minigames/liga_der_mongos/liga_map.gd")
const MobaArena := preload("res://minigames/liga_der_mongos/moba/moba_arena.gd")
const MobaPathing := preload("res://minigames/liga_der_mongos/moba/moba_pathing.gd")
const MobaUnit := preload("res://minigames/liga_der_mongos/moba/moba_unit.gd")

const TEAM_NAMES: Array[String] = ["Team Sonne", "Team Mond"]
const TEAM_COLORS: Array[Color] = [Color(1.0, 0.76, 0.15), Color(0.2, 0.82, 0.86)]
const GAME_TIME := 150.0
## So viele besiegte Gegner entscheiden die Runde sofort (zum Testen: --moba-kills N).
const KILLS_TO_WIN := 10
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
var _time_left := GAME_TIME
var _playing := false
var _kills_to_win := KILLS_TO_WIN


func setup(p_players: Array[int], p_teams: Array) -> void:
	_split = _make_split(p_players, p_teams)
	for team in 2:
		for id: int in _split[team]:
			_team_of[id] = team
	_kills_to_win = maxi(1, CmdLine.get_value("moba-kills", str(KILLS_TO_WIN)).to_int())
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
	var units: Array = []
	for id in p_players:
		var unit := MobaUnit.new(id, _team_of[id])
		if _split[unit.team].size() < _split[1 - unit.team].size():
			unit.hp_scale = SMALL_TEAM_HEALTH
		units.append(unit)
		_avatars.get_avatar(id).character.set_team_color(TEAM_COLORS[unit.team])
	_arena = MobaArena.new()
	_arena.name = "Arena"
	add_child(_arena)
	_arena.setup(self, _avatars, _pathing, _map.spawn_points, units)
	_arena.unit_died.connect(_on_unit_died)
	if _arena.hud:
		_arena.hud.team_colors = TEAM_COLORS


func start() -> void:
	_playing = true
	_time_left = GAME_TIME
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


func _physics_process(delta: float) -> void:
	if not _playing or _finished:
		return
	_time_left = maxf(0.0, _time_left - delta)
	if _arena.hud:
		_arena.hud.top_text = "%s %d : %d %s   %d:%02d" % [TEAM_NAMES[0], _team_kills(0), _team_kills(1), TEAM_NAMES[1],
				int(_time_left) / 60, int(_time_left) % 60]
	if is_server() and _time_left <= 0.0:
		_finish_by_score()


# --- Regeln ----------------------------------------------------------------------------------

func _on_unit_died(_unit: MobaUnit, _killer_id: int) -> void:
	for team in 2:
		if _team_kills(team) >= _kills_to_win:
			_finish_with(team)
			return


func _team_kills(team: int) -> int:
	return _arena.team_kills(team)


func _active_members(team: int) -> int:
	return _arena.units.values().filter(func(u: MobaUnit) -> bool: return u.team == team and not u.left).size()


func _finish_by_score() -> void:
	var a := _team_kills(0)
	var b := _team_kills(1)
	NetworkManager.log_info("Liga der Mongos: Spielende, Besiegte %d : %d" % [a, b])
	if a == b:
		_playing = false
		_arena.running = false
		finish([players.duplicate()]) # unentschieden: alle teilen Platz 1
	else:
		_finish_with(0 if a > b else 1)


## Sieger-Team auf Platz 1, das andere auf Platz 2.
func _finish_with(winner: int) -> void:
	_playing = false
	_arena.running = false
	NetworkManager.log_info("Liga der Mongos: Sieger %s, Besiegte %d : %d" % [TEAM_NAMES[winner], _team_kills(0), _team_kills(1)])
	if _arena.hud:
		_arena.hud.big_text = "%s gewinnt!" % TEAM_NAMES[winner]
		_arena.hud.big_text_left = 6.0
	finish([_split[winner].duplicate(), _split[1 - winner].duplicate()])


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
