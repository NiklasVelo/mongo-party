extends RefCounted
## Team-Namen, -Farben und Aufteilung (zwei bis vier Teams).
## Einbinden per: const Teams := preload("res://core/teams.gd")

## Höchstens so viele Teams; jedes Team hat mindestens MIN_TEAM_SIZE Spieler.
const MAX_TEAMS := 4
const MIN_TEAM_SIZE := 2
const NAMES: Array[String] = ["Team Gold", "Team Türkis", "Team Violett", "Team Limette"] # loc
const COLORS: Array[Color] = [
	Color(1.0, 0.76, 0.15), Color(0.2, 0.82, 0.86), Color(0.72, 0.45, 1.0), Color(0.62, 0.95, 0.3),
]

## Zeiten der Auslosungs-Animation (siehe ui/team_draw.gd).
const ROULETTE_TIME := 2.4
const REVEAL_HOLD := 0.9
const CARD_INTERVAL := 0.35
const TEAMS_HOLD := 2.0


## Vom aktuellen Minispiel festgelegte Namen/Farben (siehe MinigameInfo), sonst leer.
static var _names_override: PackedStringArray = []
static var _colors_override: PackedColorArray = []


## Eigene Team-Namen und -Farben für die aktuelle Runde setzen (leer = Standard).
static func set_override(names: PackedStringArray, colors: PackedColorArray) -> void:
	_names_override = names
	_colors_override = colors


static func team_name(index: int) -> String:
	if index >= 0 and index < _names_override.size():
		return _names_override[index]
	return NAMES[index] if index >= 0 and index < NAMES.size() else "?"


static func team_color(index: int) -> Color:
	if index >= 0 and index < _colors_override.size():
		return _colors_override[index]
	return COLORS[index] if index >= 0 and index < COLORS.size() else Color.WHITE


## Feste Teams (Team-Modus): immer die Standardnamen und -farben, egal wie das laufende Minispiel seine Teams nennt.
static func fixed_name(index: int) -> String:
	return NAMES[index] if index >= 0 and index < NAMES.size() else "?"


static func fixed_color(index: int) -> Color:
	return COLORS[index] if index >= 0 and index < COLORS.size() else Color.WHITE


## Mögliche Team-Anzahlen für so viele Spieler. Damit kein Team im Nachteil ist,
## sind nur exakt gleich große Teams erlaubt (z. B. 6 Spieler: 2x3 oder 3x2).
static func valid_team_counts(player_count: int) -> Array[int]:
	var result: Array[int] = []
	for count in range(2, MAX_TEAMS + 1):
		if player_count % count == 0 and player_count / count >= MIN_TEAM_SIZE:
			result.append(count)
	return result


## Wie valid_team_counts; mit uneven dürfen sich die Teams um einen Spieler unterscheiden
## (MinigameInfo.uneven_teams), jedes hat trotzdem mindestens MIN_TEAM_SIZE.
static func team_counts(player_count: int, uneven := false) -> Array[int]:
	if not uneven:
		return valid_team_counts(player_count)
	var result: Array[int] = []
	for count in range(2, MAX_TEAMS + 1):
		if player_count / count >= MIN_TEAM_SIZE:
			result.append(count)
	return result


## Zufällige Aufteilung in count Teams (bei ungerader Zahl unterscheiden sich die
## Größen um höchstens 1 – nur bei uneven_teams oder --mode team).
static func make_teams(ids: Array[int], count: int) -> Array:
	var shuffled := ids.duplicate()
	shuffled.shuffle()
	var result: Array = []
	for i in count:
		result.append([])
	for i in shuffled.size():
		result[i % count].append(shuffled[i])
	return result


## Kurzbeschreibung der Aufteilung in der eigenen Sprache, z. B. "Team Gold gegen Team Türkis" oder "3 Teams à 2".
static func versus_text(teams: Array) -> String:
	if teams.size() == 2:
		return Loc.t("%s gegen %s") % [Loc.t(team_name(0)), Loc.t(team_name(1))]
	var sizes := teams.map(func(team: Array) -> String: return str(team.size()))
	if sizes.count(sizes[0]) != sizes.size():
		return Loc.t("%d Teams (%s)") % [teams.size(), "/".join(sizes)]
	return Loc.t("%d Teams à %d") % [teams.size(), teams[0].size()]


## Wie lange die Auslosung angezeigt wird.
static func draw_duration(drawn: bool, teams: Array) -> float:
	var t := (ROULETTE_TIME + REVEAL_HOLD) if drawn else 0.6
	if teams.is_empty():
		return t + 0.6
	var count := 0
	for team: Array in teams:
		count += team.size()
	return t + count * CARD_INTERVAL + TEAMS_HOLD
