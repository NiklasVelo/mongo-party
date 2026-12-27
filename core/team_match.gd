extends RefCounted
## Rechenregeln des Team-Modus für die ganze Partie (docs/framework.md, „Team-Modus“): feste Teams aus der
## Lobby, Punkte zählen fürs Team. Reine Rechnung ohne Autoloads, den Zustand führt der GameManager.
## Ein Team ist hier immer sein fester Index 0 bis 3 (Farbe und Name: Teams.fixed_name/fixed_color).
## Einbinden per: const TeamMatch := preload("res://core/team_match.gd")

const Teams := preload("res://core/teams.gd")
const MIN_TEAMS := 2


## Mitgliederzahl je Team. picks: { Spieler-ID: Team }, ids: wer gerade da ist.
static func head_counts(picks: Dictionary, ids: Array, count: int) -> Array[int]:
	var result: Array[int] = []
	result.resize(count)
	result.fill(0)
	for id: int in ids:
		var team: int = picks.get(id, -1)
		if team >= 0 and team < count:
			result[team] += 1
	return result


## Besetzte Teams, der Reihe nach.
static func occupied(picks: Dictionary, ids: Array, count: int) -> Array[int]:
	var heads := head_counts(picks, ids, count)
	var result: Array[int] = []
	for team in count:
		if heads[team] > 0:
			result.append(team)
	return result


## Mitglieder der Teams aus slots, je Team gemischt: So wechseln Rollen (Zeichner, Startplatz) von Runde zu Runde.
static func groups(picks: Dictionary, ids: Array, slots: Array[int]) -> Array:
	var result: Array = []
	for team in slots:
		var members: Array = ids.filter(func(id: int) -> bool: return picks.get(id, -1) == team)
		members.shuffle()
		result.append(members)
	return result


## Kleinstes der erlaubten Teams, bei Gleichstand das erste.
static func smallest(heads: Array[int], allowed: Array) -> int:
	var best := -1
	for team: int in allowed:
		if best < 0 or heads[team] < heads[best]:
			best = team
	return best


## Zufällig und so gleichmäßig wie möglich: { Spieler-ID: Team }.
static func distribute(ids: Array[int], count: int) -> Dictionary:
	var made := Teams.make_teams(ids, count)
	var picks := {}
	for team in made.size():
		for id: int in made[team]:
			picks[id] = team
	return picks


## Wertung einer Runde: [{ "team", "place", "points", "average", "members" }], bestes Team zuerst.
## members: { Team: [Einträge aus round_results] }. Nach Team-Runden (team_round) zählt der Platz, den das Minispiel dem Team
## gegeben hat. Nach Solo-Runden zählt der Durchschnitt der Einzelpunkte ("points") je Kopf; wer nicht gewertet wurde
## (Verbindung verloren), zählt nicht mit. Gleicher Wert = gleicher Platz, der nächste folgt direkt. Ein Team ohne
## gewertetes Mitglied hat Platz 0 und keine Punkte. table: Punkte je Platz.
static func score_round(members: Dictionary, team_round: bool, table: Array[int], factor: int) -> Array:
	var rows: Array = []
	for team: int in members:
		var rated: Array = members[team].filter(func(r: Dictionary) -> bool: return r["place"] > 0)
		var row := { "team": team, "place": 0, "points": 0, "average": -1.0, "members": members[team], "value": -INF }
		if not rated.is_empty():
			if team_round:
				row["value"] = -float(rated.map(func(r: Dictionary) -> int: return r["place"]).min())
			else:
				var total := 0
				for r: Dictionary in rated:
					total += r["points"]
				row["average"] = float(total) / rated.size()
				row["value"] = row["average"]
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["value"] > b["value"] if a["value"] != b["value"] else a["team"] < b["team"])
	var place := 0
	var last := INF
	for row: Dictionary in rows:
		if row["value"] == -INF:
			break
		if not is_equal_approx(row["value"], last):
			place += 1
			last = row["value"]
		row["place"] = place
		row["points"] = (table[place - 1] if place <= table.size() else 0) * factor
	for row: Dictionary in rows:
		row.erase("value")
	return rows
