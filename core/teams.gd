extends RefCounted
## Team-Namen, -Farben und Aufteilung. Es gibt immer zwei Teams.
## Einbinden per: const Teams := preload("res://core/teams.gd")

## Team-Modus wird erst ab so vielen Spielern ausgelost.
const MIN_PLAYERS := 4
const NAMES: Array[String] = ["Team Gold", "Team Türkis"]
const COLORS: Array[Color] = [Color(1.0, 0.76, 0.15), Color(0.2, 0.82, 0.86)]

## Zeiten der Auslosungs-Animation (siehe ui/team_draw.gd).
const ROULETTE_TIME := 2.4
const REVEAL_HOLD := 0.9
const CARD_INTERVAL := 0.35
const TEAMS_HOLD := 2.0


static func team_name(index: int) -> String:
	return NAMES[index] if index >= 0 and index < NAMES.size() else "?"


static func team_color(index: int) -> Color:
	return COLORS[index] if index >= 0 and index < COLORS.size() else Color.WHITE


## Zufällige, möglichst gleich große Teams.
static func make_teams(ids: Array[int]) -> Array:
	var shuffled := ids.duplicate()
	shuffled.shuffle()
	var result: Array = [[], []]
	for i in shuffled.size():
		result[i % 2].append(shuffled[i])
	return result


## Wie lange die Auslosung angezeigt wird.
static func draw_duration(drawn: bool, teams: Array) -> float:
	var t := (ROULETTE_TIME + REVEAL_HOLD) if drawn else 0.6
	if teams.is_empty():
		return t + 0.6
	var count := 0
	for team: Array in teams:
		count += team.size()
	return t + count * CARD_INTERVAL + TEAMS_HOLD
