extends RefCounted
## Spezialpreise am Ende einer Partie („Pechvogel“, „Aufholjagd“ …). Reine Rechnung ohne Autoloads,
## der Server ruft build() einmal nach der letzten Runde auf (GameManager), gezeigt werden sie von
## ui/awards_screen.gd. Preise geben keine Punkte. Jeder bekommt höchstens einen, der Gesamtsieger
## keinen (der hat den Thron), und der Letzte geht nie leer aus.
## Einbinden per: const Awards := preload("res://core/awards.gd")

## So viele Preise gibt es höchstens, damit die Verleihung kurz bleibt.
const MAX_AWARDS := 5
## Unter so vielen gespielten Runden gibt es keine Preise, das wäre reiner Zufall.
const MIN_ROUNDS := 3
const TITLES := { # loc
	"pechvogel": "Pechvogel",
	"finalheld": "Finalheld",
	"aufholjagd": "Aufholjagd",
	"rekord": "Rekordjäger",
	"achterbahn": "Achterbahn",
	"rampensau": "Rampensau",
	"zweiter": "Ewiger Zweiter",
	"wunschkonzert": "Wunschkonzert",
	"sturzflug": "Sturzflug",
	"teamgeist": "Teamgeist",
	"nullnummer": "Nullnummer",
	"uhrwerk": "Uhrwerk",
	"knapp": "Knapp daneben",
	"trostpreis": "Dabei sein ist alles",
}
## Preise, die vom Rang des Einzelnen im Gesamtstand erzählen.
const RANK_AWARDS: Array[String] = ["aufholjagd", "sturzflug", "knapp"]


## history: je Runde { "team": bool, "results": [{ "key", "place", "points" }] } (key = Name klein,
## place 0 = nicht gewertet). standings: Endstand, bester zuerst, mit "key" und "total".
## extras: key -> { "emotes", "wishes", "records" }.
## skip: Preise, die es nicht gibt (Team-Modus: RANK_AWARDS, dort hat niemand einen eigenen Rang).
## Liefert [{ "id", "key", "title", "text" }] (title und text als Servernachricht, Loc.msg) in der Reihenfolge der Verleihung.
static func build(history: Array, standings: Array, extras: Dictionary, skip: Array = []) -> Array:
	if history.size() < MIN_ROUNDS or standings.size() < 2:
		return []
	var keys: Array = standings.map(func(s: Dictionary) -> String: return s["key"])
	var facts := _facts(history, keys, extras)
	var best: int = standings[0]["total"]
	var free: Array = standings.filter(func(s: Dictionary) -> bool:
		return s["total"] < best and s.get("connected", true)).map(func(s: Dictionary) -> String: return s["key"])
	if free.is_empty():
		return []
	var last: String = free.back()
	var result: Array = []
	for id: String in TITLES:
		if id == "trostpreis" or result.size() >= MAX_AWARDS:
			break
		if skip.has(id):
			continue
		# Der letzte Platz in der Liste bleibt für den Letzten frei, falls er noch nichts hat
		var pool := free
		if result.size() == MAX_AWARDS - 1 and free.has(last):
			pool = [last]
		var winner := ""
		var top := 0.0
		for key: String in pool:
			var score := _score(id, facts[key], history.size())
			if score > top:
				top = score
				winner = key
		if winner != "":
			free.erase(winner)
			result.append(_award(id, winner, _text(id, facts[winner])))
	if free.has(last) and result.size() < MAX_AWARDS:
		result.append(_award("trostpreis", last, Loc.msg("Punkte sind auch nur Zahlen.")))
	return result


static func _award(id: String, key: String, text: Dictionary) -> Dictionary:
	return { "id": id, "key": key, "title": Loc.msg(TITLES[id]), "text": text }


## Wie gut passt der Preis zum Spieler? 0 = gar nicht.
static func _score(id: String, f: Dictionary, rounds: int) -> float:
	match id:
		"pechvogel":
			return f["lasts"] if f["lasts"] >= 2 else 0
		"finalheld":
			return 1.0 if f["won_final"] else 0.0
		"aufholjagd":
			return f["climb"] if f["climb"] >= 2 else 0
		"rekord":
			return f["records"]
		"achterbahn":
			return mini(f["wins"], f["lasts"])
		"rampensau":
			return f["emotes"] if f["emotes"] >= 5 else 0
		"zweiter":
			return f["seconds"] if f["seconds"] >= 2 else 0
		"wunschkonzert":
			return f["wishes"] if f["wishes"] >= 2 else 0
		"sturzflug":
			return f["fall"] if f["fall"] >= 2 else 0
		"teamgeist":
			return f["team_points"] if f["team_rounds"] >= 2 else 0
		"nullnummer":
			return f["zeros"] if f["zeros"] >= 2 else 0
		"uhrwerk":
			# Kleiner Abstand zwischen bestem und schlechtestem Platz, nur wer (fast) immer mitgespielt hat
			return 10.0 - f["spread"] if f["rated"] >= maxi(3, rounds - 1) and f["spread"] <= 2 else 0.0
		"knapp":
			return 10.0 - f["gap"] if f["gap"] > 0 and f["gap"] <= 3 else 0.0
	return 0.0


static func _text(id: String, f: Dictionary) -> Dictionary:
	match id:
		"pechvogel":
			return Loc.msg("%d× Letzter. Irgendwer muss den Job ja machen.", [f["lasts"]])
		"finalheld":
			return Loc.msg("Das Finale gewonnen, als es doppelt zählte.")
		"aufholjagd":
			return Loc.msg("Von Platz %d auf Platz %d vorgekämpft.", [f["worst_rank"], f["rank"]])
		"rekord":
			return Loc.msg("Einen ewigen Rekord geknackt.") if f["records"] == 1 \
					else Loc.msg_n("%d ewigen Rekord geknackt.", "%d ewige Rekorde geknackt.", f["records"])
		"achterbahn":
			return Loc.msg("%d× Erster, %d× Letzter. Festhalten!", [f["wins"], f["lasts"]])
		"rampensau":
			return Loc.msg_n("%d Emote gezündet. Applaus!", "%d Emotes gezündet. Applaus!", f["emotes"])
		"zweiter":
			return Loc.msg("%d× Zweiter. So nah und doch so fern.", [f["seconds"]])
		"wunschkonzert":
			return Loc.msg("%d× das Wunschspiel durchgesetzt.", [f["wishes"]])
		"sturzflug":
			return Loc.msg("Von Platz %d auf Platz %d durchgereicht.", [f["best_rank"], f["rank"]])
		"teamgeist":
			return Loc.msg_n("%d Punkte in Teamrunden geholt.", "%d Punkte in Teamrunden geholt.", f["team_points"])
		"nullnummer":
			return Loc.msg_n("%d Runde ganz ohne Punkte. Respekt.", "%d Runden ganz ohne Punkte. Respekt.", f["zeros"])
		"uhrwerk":
			if f["low"] == f["high"]:
				return Loc.msg("Jede Runde Platz %d. Verdächtig.", [f["low"]])
			return Loc.msg("Immer zwischen Platz %d und Platz %d.", [f["low"], f["high"]])
		"knapp":
			return Loc.msg("Nur einen Punkt hinter dem nächsten Platz.") if f["gap"] == 1 \
					else Loc.msg_n("Nur %d Punkt hinter dem nächsten Platz.", "Nur %d Punkte hinter dem nächsten Platz.", f["gap"])
	return {}


static func _facts(history: Array, keys: Array, extras: Dictionary) -> Dictionary:
	var facts := {}
	var totals := {}
	for key: String in keys:
		var extra: Dictionary = extras.get(key, {})
		facts[key] = { "wins": 0, "seconds": 0, "lasts": 0, "zeros": 0, "rated": 0, "low": 99, "high": 0, "spread": 99,
				"team_points": 0, "team_rounds": 0, "won_final": false, "best_rank": 99, "worst_rank": 0, "rank": 0,
				"climb": 0, "fall": 0, "gap": 0, "emotes": int(extra.get("emotes", 0)),
				"wishes": int(extra.get("wishes", 0)), "records": int(extra.get("records", 0)) }
		totals[key] = 0
	for i in history.size():
		var round_data: Dictionary = history[i]
		var rated: Array = round_data["results"].filter(func(r: Dictionary) -> bool: return r["place"] > 0)
		var last_place := 0
		for r: Dictionary in rated:
			last_place = maxi(last_place, r["place"])
		for r: Dictionary in rated:
			if not facts.has(r["key"]):
				continue
			var f: Dictionary = facts[r["key"]]
			totals[r["key"]] += r["points"]
			f["rated"] += 1
			f["low"] = mini(f["low"], r["place"])
			f["high"] = maxi(f["high"], r["place"])
			f["zeros"] += int(r["points"] == 0)
			if last_place > 1: # sonst waren alle gleich gut
				f["wins"] += int(r["place"] == 1)
				f["seconds"] += int(r["place"] == 2 and last_place > 2)
				f["lasts"] += int(r["place"] == last_place)
				if i == history.size() - 1:
					f["won_final"] = r["place"] == 1
			if round_data["team"]:
				f["team_rounds"] += 1
				f["team_points"] += r["points"]
		# Zwischenstände erst ab Runde 2, davor springt alles
		for key: String in keys:
			var rank := 1 + keys.filter(func(other: String) -> bool: return totals[other] > totals[key]).size()
			facts[key]["rank"] = rank
			if i >= 1:
				facts[key]["best_rank"] = mini(facts[key]["best_rank"], rank)
				facts[key]["worst_rank"] = maxi(facts[key]["worst_rank"], rank)
	for key: String in keys:
		var f: Dictionary = facts[key]
		f["spread"] = f["high"] - f["low"] if f["rated"] > 0 else 99
		f["climb"] = f["worst_rank"] - f["rank"]
		f["fall"] = f["rank"] - f["best_rank"]
		var ahead := keys.filter(func(other: String) -> bool: return totals[other] > totals[key]).map(
				func(other: String) -> int: return totals[other] - totals[key])
		f["gap"] = ahead.min() if not ahead.is_empty() else 0
	return facts
