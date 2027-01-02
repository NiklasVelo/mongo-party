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
const Finale := preload("res://minigames/shared/finale.gd")
const Fuehrung := preload("res://minigames/liga_der_mongos/liga_fuehrung.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const LigaMap := preload("res://minigames/liga_der_mongos/liga_map.gd")
const MobaAvatarSync := preload("res://minigames/liga_der_mongos/moba/moba_avatar_sync.gd")
const MobaArena := preload("res://minigames/liga_der_mongos/moba/moba_arena.gd")
const MobaPathing := preload("res://minigames/liga_der_mongos/moba/moba_pathing.gd")
const MobaUnit := preload("res://minigames/liga_der_mongos/moba/moba_unit.gd")

const PadPlay := preload("res://minigames/shared/pad_play.gd")

const TEAM_NAMES: Array[String] = ["Team Sonne", "Team Mond"] # loc
const TEAM_COLORS: Array[Color] = [Color(1.0, 0.76, 0.15), Color(0.2, 0.82, 0.86)]
const GAME_TIME := 180.0
## So lange sieht man den Kern zerbrechen und die Siegmeldung, dann folgt das Schlussbild mit den Siegern …
const OVER_TIME := 2.2
## … und danach die Ergebnistafel.
const FINALE_TIME := 4.0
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
var _help: GameHelp
var _guide: Fuehrung # nur beim Spieler selbst
var _finale: Finale
var _introduced := false


func setup(p_players: Array[int], p_teams: Array) -> void:
	PadPlay.make(self)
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
	_arena.death_shown.connect(_on_death_shown)
	_help = GameHelp.make(self, "liga_der_mongos")
	_help.step_bottom = 190.0
	_help.note_top = 0.62 # unter der eigenen Figur, über den Fähigkeiten
	_help.intro_center = 0.32
	_help.goal_width = 560.0 # links steht das Blatt mit den Fähigkeiten
	_help.note_width = 560.0
	_finale = Finale.make(self)
	if _arena.hud:
		_map.scenery.use_light($Sun, $WorldEnvironment.environment)
		_arena.hud.chart.blocks = _map.blocks()
		for unit: MobaUnit in units:
			if unit.is_structure():
				_map.structure_nodes[unit.id].watch(unit)
		if _avatars.local_avatar and not CmdLine.has_flag("bot"):
			_guide = Fuehrung.new(_help, _arena)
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
	if _finale.finish_now():
		return
	_finish_by_score()
	finish(_ranking)


func _physics_process(delta: float) -> void:
	if _over_left > 0.0:
		_over_left -= delta
		if _over_left <= 0.0:
			_finale.play(_ranking, "", FINALE_TIME)
	if not _playing or _finished:
		return
	if _arena.picking:
		if _arena.hud:
			# Wer wählt, sieht die Zeit im Auswahlfenster; Zuschauer hier oben
			_arena.hud.top_text = "" if _arena.pick_panel else tr("Champion-Wahl: noch %d s") % ceili(_arena.pick_left)
		return # die Spielzeit läuft erst nach der Wahl
	_time_left = maxf(0.0, _time_left - delta)
	if _arena.hud:
		_show_state(delta)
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


# --- Anzeige ---------------------------------------------------------------------------------

func _show_state(delta: float) -> void:
	_arena.hud.top_text = ""
	_arena.hud.score.show_time(_time_left)
	Sfx.countdown(_time_left + delta, _time_left, self)
	if not _introduced:
		_introduced = true
		_introduce()
	if _guide:
		_guide.update()
	# Kulisse: Licht und Mosaik kippen zum führenden Team, die Tribünen werden zum Ende hin lauter
	var health: Array[float] = [0.0, 0.0]
	for team in 2:
		health[team] = (_core_percent(team) + _tower_percent(team)) / 200.0
	_map.scenery.set_lead(clampf((health[1] - health[0]) * 1.5, -1.0, 1.0))
	_map.scenery.set_mood(0.2 + 0.5 * (1.0 - minf(health[0], health[1])) + (0.2 if _time_left < 30.0 else 0.0))


## Startmeldung: Ziel und eigenes Team, auf dem Spielfeld gesagt statt im Regeltext.
func _introduce() -> void:
	var team: int = _team_of.get(NetworkManager.local_id(), -1)
	if team < 0:
		return
	_help.show_goal(tr("Zerstört den Kern von %s!") % tr(TEAM_NAMES[1 - team]), tr("Du spielst für %s") % tr(TEAM_NAMES[team]), TEAM_COLORS[team], 4.0)


## Auf jedem Rechner: Jubel auf der Tribüne, Ansage beim Turm, Kamerafahrt zum Kern.
func _on_death_shown(unit: MobaUnit, _killer_id: int) -> void:
	if _arena.hud == null:
		return
	var winner := 1 - unit.team
	match unit.kind:
		MobaUnit.Kind.CHAMPION:
			_map.scenery.cheer(winner, 1.6)
		MobaUnit.Kind.TOWER:
			_map.scenery.cheer(winner, 4.0)
			_arena.hud.sheet.close()
			_map.structure_nodes[LigaMap.CORE_IDS[unit.team]].unlock()
			_arena.hud.announce(tr("Der Kern von %s ist offen!") % tr(TEAM_NAMES[unit.team]), 3.5, TEAM_COLORS[winner])
			Sfx.play("gong", -9.0)
		MobaUnit.Kind.CORE:
			_map.scenery.cheer(winner, 8.0)
			_arena.camera.look_to(_map.core_pos[unit.team])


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
	# Fürs Schlussbild zur Kamera drehen; jeder dreht seine Figur, die anderen sehen es über die Bewegungsmeldungen
	if _avatars.local_avatar:
		var from := _avatars.local_avatar.facing
		create_tween().tween_method(func(t: float) -> void:
			if _avatars.local_avatar:
				_avatars.local_avatar.facing = lerp_angle(from, PI, t), 0.0, 1.0, 0.8).set_delay(0.4)
	if _arena.hud:
		if _guide:
			_guide.clear()
		_help.clear()
		_arena.hud.sheet.close()
		if winner >= 0:
			create_tween().tween_callback(_melt.bind(1 - winner)).set_delay(OVER_TIME * 0.5)
		_arena.hud.announce(tr("%s gewinnt!") % tr(TEAM_NAMES[winner]) if winner >= 0 else tr("Unentschieden!"), 6.0,
				TEAM_COLORS[winner] if winner >= 0 else PartyTheme.GOLD)


## Die Verlierer lösen sich mit ihrem Kern auf. So stehen fürs Schlussbild nur die Sieger da, und die Kamera findet sie von vorn.
func _melt(team: int) -> void:
	for unit: MobaUnit in _arena.champions():
		var avatar := _avatars.get_avatar(unit.id)
		if unit.team == team and unit.alive and avatar and not avatar.hide_model:
			_arena.fx.died(avatar.global_position, TEAM_COLORS[team])
			_arena.auras[unit.id].hide()
			_arena.auras[unit.id].set_process(false)
			avatar.hide_model = true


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
