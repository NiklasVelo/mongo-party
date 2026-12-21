extends RefCounted
## Fortschritt der Kosmetik als reine Daten: laden, prüfen, Anzeige-Rechnung. Ohne Autoloads,
## damit tools/kosmetik_test.gd alles prüfen kann. Gezählt wird nur im Konto-Dienst
## (account_service/, Regeln in rules/ mit denselben Testfällen); das Spiel zeigt den Stand an.
##
## Aufbau der Daten (wie /v1/me sie liefert):
##   counts         { rounds, wins, matches, match_wins, last_places, team_wins, points, best_streak,
##                  tung_hits (als Jäger in Tung Tung Tung Sahur getroffene Spieler, insgesamt) }
##   minigame_wins  { Minispiel-ID: Siege }
##   streak         aktuelle Siegesserie
##   unlocked       [Kennungen] – einmal frei, immer frei
##   equipped       { Platz: Kennung }
##   last_round / last_match   zuletzt gezählte Runde/Partie (gegen Doppelzählung)
##   pass           Battle Pass { xp, tier, coins, earned } (core/battle_pass/battle_pass.gd)

const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const BattlePass := preload("res://core/battle_pass/battle_pass.gd")

const COUNTS: Array[String] = ["rounds", "wins", "matches", "match_wins", "last_places", "team_wins",
	"points", "best_streak", "tung_hits"]
## Zähler, die der Server direkt hochzählt (add_count) statt aus der Rundenwertung.
const EVENT_COUNTS: Array[String] = ["tung_hits"]
const MAX_COUNT := 1000000


## Stand ohne Fortschritt: nur die Stücke, die jeder von Anfang an hat (Gäste, z. B. Testbots).
static func start_progress() -> Dictionary:
	var data := normalize(null)
	collect_unlocks(data)
	return data


## Bringt beliebige (alte, kaputte, fremde) Daten in die erwartete Form. Unbekannte
## Kennungen bleiben in "unlocked" stehen, falls jemand kurz eine ältere Version startet.
static func normalize(raw: Variant) -> Dictionary:
	var source: Dictionary = raw if raw is Dictionary else {}
	var counts := {}
	var raw_counts: Dictionary = source["counts"] if source.get("counts") is Dictionary else {}
	for key in COUNTS:
		counts[key] = _count(raw_counts.get(key))
	var wins := {}
	if source.get("minigame_wins") is Dictionary:
		for key: Variant in source["minigame_wins"]:
			wins[str(key)] = _count(source["minigame_wins"][key])
	var unlocked: Array[String] = []
	if source.get("unlocked") is Array:
		for id: Variant in source["unlocked"]:
			if id is String and not unlocked.has(id):
				unlocked.append(id)
	var equipped := {}
	if source.get("equipped") is Dictionary:
		for slot in Cosmetic.SLOTS:
			if source["equipped"].get(slot) is String:
				equipped[slot] = source["equipped"][slot]
	return {
		"version": 1,
		"counts": counts,
		"minigame_wins": wins,
		"streak": _count(source.get("streak")),
		"unlocked": unlocked,
		"equipped": equipped,
		"last_round": source["last_round"] if source.get("last_round") is String else "",
		"last_match": source["last_match"] if source.get("last_match") is String else "",
		"pass": BattlePass.normalize(source.get("pass")),
	}


## Zählt eine Runde. results kommt so vom Server (GameManager.round_results). key ist je
## Runde eindeutig; dieselbe Runde zählt nur einmal. Allein gespielte Runden zählen nicht.
static func add_round(data: Dictionary, results: Array, my_id: int, minigame_id: String, team_mode: bool,
		key: String) -> bool:
	if data["last_round"] == key:
		return false
	var mine: Dictionary = {}
	var places: Array[int] = []
	for r: Dictionary in results:
		if int(r["place"]) <= 0:
			continue
		places.append(int(r["place"]))
		if int(r.get("id", 0)) == my_id:
			mine = r
	if mine.is_empty() or places.size() < 2:
		return false
	data["last_round"] = key
	var counts: Dictionary = data["counts"]
	var place := int(mine["place"])
	var last: int = places.max()
	counts["rounds"] += 1
	counts["points"] += int(mine["points"])
	# Sind alle gemeinsam Erster (z. B. Zeit abgelaufen), hat niemand gewonnen.
	if place == 1 and last > 1:
		counts["wins"] += 1
		if team_mode:
			counts["team_wins"] += 1
		data["minigame_wins"][minigame_id] = int(data["minigame_wins"].get(minigame_id, 0)) + 1
		data["streak"] += 1
		counts["best_streak"] = maxi(counts["best_streak"], data["streak"])
	else:
		data["streak"] = 0
		if place == last and last > 1:
			counts["last_places"] += 1
	return true


## Zählt ein Ereignis außerhalb der Runden-Wertung hoch (z. B. "tung_hits"). false: kein bekannter Zähler.
static func add_count(data: Dictionary, key: String, amount := 1) -> bool:
	if not EVENT_COUNTS.has(key) or amount <= 0:
		return false
	data["counts"][key] = mini(int(data["counts"][key]) + amount, MAX_COUNT)
	return true


## Zählt eine beendete Partie. standings: GameManager.standings, absteigend sortiert.
static func add_match(data: Dictionary, standings: Array, my_name: String, key: String) -> bool:
	if data["last_match"] == key:
		return false
	var mine: Dictionary = {}
	for s: Dictionary in standings:
		if str(s["name"]).to_lower() == my_name.to_lower():
			mine = s
	if mine.is_empty() or standings.size() < 2:
		return false
	data["last_match"] = key
	data["counts"]["matches"] += 1
	var best: int = standings[0]["total"]
	if int(mine["total"]) == best and int(standings.back()["total"]) < best:
		data["counts"]["match_wins"] += 1
	return true


## Fortschritt [erreicht, nötig] für eine Kosmetik.
static func progress(cosmetic: Cosmetic, data: Dictionary) -> Array[int]:
	var value := 0
	match cosmetic.unlock_type:
		"start":
			value = cosmetic.unlock_count
		"win_minigame":
			value = int(data["minigame_wins"].get(cosmetic.unlock_minigame, 0))
		"different_wins":
			for wins: int in data["minigame_wins"].values():
				value += 1 if wins > 0 else 0
		"win_streak":
			value = data["counts"]["best_streak"]
		"pass":
			value = int(data.get("pass", {}).get("tier", 0))
		"shop":
			value = 0 # nur durch Kauf (steht dann in "unlocked")
		_:
			value = int(data["counts"].get(cosmetic.unlock_type, 0))
	var result: Array[int] = [mini(value, cosmetic.unlock_count), cosmetic.unlock_count]
	return result


static func is_unlocked(cosmetic: Cosmetic, data: Dictionary) -> bool:
	if data["unlocked"].has(cosmetic.id):
		return true
	var state := progress(cosmetic, data)
	return state[0] >= state[1]


## Merkt sich alle neu erfüllten Kosmetiks als freigeschaltet und liefert sie.
static func collect_unlocks(data: Dictionary) -> Array[Cosmetic]:
	var fresh: Array[Cosmetic] = []
	for cosmetic in CosmeticRegistry.all():
		if not data["unlocked"].has(cosmetic.id) and is_unlocked(cosmetic, data):
			data["unlocked"].append(cosmetic.id)
			fresh.append(cosmetic)
	return fresh


static func _count(value: Variant) -> int:
	if not (value is float or value is int) or not is_finite(float(value)):
		return 0
	return int(clampf(float(value), 0.0, MAX_COUNT))
