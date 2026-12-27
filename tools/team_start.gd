extends RefCounted
## Für Tests und Prüfbilder: startet eine Runde mit so vielen Teams. Team-Varianten (MinigameInfo.team_match_variant) gibt es nur im
## Team-Modus der Partie, deshalb ist er dafür kurz an; gewertet wird danach wie in jeder anderen Team-Runde.

const TeamMatch := preload("res://core/team_match.gd")


static func start_round(info: MinigameInfo, ids: Array[int], team_count: int) -> void:
	var variant := team_count > 0 and info.team_match_variant
	if variant:
		GameManager.team_match = true
		GameManager.team_picks = TeamMatch.distribute(ids, team_count)
		for team in team_count:
			GameManager._team_totals[team] = 0
	GameManager._start_round(info)
	if variant:
		GameManager.team_match = false
		GameManager.team_picks = {}
		GameManager._team_totals.clear()
