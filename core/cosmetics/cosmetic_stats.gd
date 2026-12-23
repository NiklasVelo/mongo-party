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
##   unlocked       [Kennungen von Kosmetik und Emotes] – einmal frei, immer frei
##   equipped       { Platz: Kennung }
##   emote_wheel    [Kennung oder "" je Platz des Emote-Rads] (höchstens WHEEL_SLOTS); leer = von selbst
##                  belegt (alle freigeschalteten Emotes nach order, siehe wheel())
##   last_round / last_match   zuletzt gezählte Runde/Partie (gegen Doppelzählung)
##   pass           Battle Pass { xp, tier, coins, earned } (core/battle_pass/battle_pass.gd)
##   version        2 seit den freischaltbaren Emotes. Ein Stand mit version 1 stammt von vorher: Dort
##                  waren alle Emotes frei, deshalb bekommt er LEGACY_EMOTES dazu (Migration).
##                  3: Alle Emotes außer den vier Basis-Emotes (REVOKED_EMOTES) wurden entzogen.
##                  4: Kopfstand kam vom Erfolg (5 Siege) in den Shop; wer die Bedingung vorher erfüllt
##                  hatte, behält ihn (FORMER_WIN_EMOTES).

const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const Unlockable := preload("res://core/unlockable.gd")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const BattlePass := preload("res://core/battle_pass/battle_pass.gd")

const COUNTS: Array[String] = ["rounds", "wins", "matches", "match_wins", "last_places", "team_wins",
	"points", "best_streak", "tung_hits"]
## Zähler, die der Server direkt hochzählt (add_count) statt aus der Rundenwertung.
const EVENT_COUNTS: Array[String] = ["tung_hits"]
const MAX_COUNT := 1000000
## Aufbau der Daten. 2: Emotes sind freischaltbar (vorher waren alle frei).
## 3: REVOKED_EMOTES wurden allen entzogen (alle außer den vier Basis-Emotes).
## 4: Emotes aus FORMER_WIN_EMOTES sind jetzt im Shop; ältere Stände mit genug Siegen behalten sie.
const VERSION := 4
## Alle Emotes, die es gab, bevor Emotes freischaltbar wurden. Ein alter Stand (version 1) behält sie.
## Nie ändern (gleiche Liste in account_service/src/mongo_konten/rules/stats.py).
const LEGACY_EMOTES: Array[String] = ["haufen", "helikopter", "jubeln", "kopfstand", "lachen", "pissen",
	"rauchen", "salto", "six_seven", "tanzen", "umfallen", "weinen", "winken", "wurm"]
## Emotes, die jeder Stand vor Version 3 verliert (gleiche Liste im Konto-Dienst, rules/stats.py). Jedes
## Emote außer den Basis-Emotes gehört hinein, auch später dazugekommene: Sie wirken nur auf Stände vor
## Version 3, und jeder Kauf wird mit der aktuellen Version gespeichert, also verliert niemand einen Kauf.
const REVOKED_EMOTES: Array[String] = ["bengalo", "demon_shot", "haufen", "helikopter", "jonglieren", "kopfkreisel", "kopfstand", "pissen",
	"rauchen", "salto", "six_seven", "umfallen", "weinen", "wurm"]
## Emotes, die bis Version 3 Erfolge waren (Kennung: nötige Siege) und jetzt im Shop sind. Wer die
## Bedingung vorher erfüllt hatte, behält sie (gleiche Liste im Konto-Dienst, rules/stats.py).
const FORMER_WIN_EMOTES := { "kopfstand": 5 }
## Plätze im Emote-Rad: zwei Seiten zu je acht (die erste auf den Tasten 1 bis 8).
const WHEEL_SLOTS := 16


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
	# Stand von vor den freischaltbaren Emotes: Damals waren alle Emotes frei.
	var wheel := normalize_wheel(source.get("emote_wheel"))
	if source.get("version") is float or source.get("version") is int:
		if int(source["version"]) == 1:
			for id in LEGACY_EMOTES:
				if not unlocked.has(id):
					unlocked.append(id)
		# Vor Version 3: alle Emotes außer den Basis-Emotes werden entzogen
		if int(source["version"]) < 3:
			unlocked.assign(unlocked.filter(func(id: String) -> bool: return not REVOKED_EMOTES.has(id)))
			var cleaned: Array = []
			for id in wheel:
				cleaned.append("" if REVOKED_EMOTES.has(id) else id)
			wheel = normalize_wheel(cleaned)
		# Vor Version 4: wer ein Erfolgs-Emote schon verdient hatte, das jetzt im Shop liegt, behält es
		if int(source["version"]) < 4:
			for id: String in FORMER_WIN_EMOTES:
				if counts["wins"] >= int(FORMER_WIN_EMOTES[id]) and not unlocked.has(id):
					unlocked.append(id)
	var equipped := {}
	if source.get("equipped") is Dictionary:
		for slot in Cosmetic.SLOTS:
			if source["equipped"].get(slot) is String:
				equipped[slot] = source["equipped"][slot]
	return {
		"version": VERSION,
		"counts": counts,
		"minigame_wins": wins,
		"streak": _count(source.get("streak")),
		"unlocked": unlocked,
		"equipped": equipped,
		"emote_wheel": wheel,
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


## Fortschritt [erreicht, nötig] für eine Kosmetik oder ein Emote.
static func progress(cosmetic: Unlockable, data: Dictionary) -> Array[int]:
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


static func is_unlocked(cosmetic: Unlockable, data: Dictionary) -> bool:
	if cosmetic == null:
		return false
	if data["unlocked"].has(cosmetic.id):
		return true
	var state := progress(cosmetic, data)
	return state[0] >= state[1]


## Merkt sich alle neu erfüllten Kosmetiks und Emotes als freigeschaltet und liefert sie.
static func collect_unlocks(data: Dictionary) -> Array[Unlockable]:
	var fresh: Array[Unlockable] = []
	for item in all_items():
		if not data["unlocked"].has(item.id) and is_unlocked(item, data):
			data["unlocked"].append(item.id)
			fresh.append(item)
	return fresh


## Alles, was man freischalten kann: erst die Kosmetik, dann die Emotes.
static func all_items() -> Array[Unlockable]:
	var items: Array[Unlockable] = []
	items.assign(CosmeticRegistry.all())
	items.append_array(EmoteRegistry.all())
	return items


## Kosmetik oder Emote mit dieser Kennung (oder null).
static func find_item(id: String) -> Unlockable:
	var cosmetic := CosmeticRegistry.get_cosmetic(id)
	return cosmetic if cosmetic else EmoteRegistry.get_emote(id)


# --- Emote-Rad ---------------------------------------------------------------------------

## Gespeicherte Belegung in Form bringen: WHEEL_SLOTS Einträge (Kennung oder ""), keine doppelt.
## Ganz leer (oder Unsinn) = [] = von selbst belegt.
static func normalize_wheel(raw: Variant) -> Array[String]:
	var wheel: Array[String] = []
	if not raw is Array:
		return wheel
	for entry: Variant in raw.slice(0, WHEEL_SLOTS):
		var id := entry as String if entry is String and entry.length() <= Cosmetic.MAX_ID_LENGTH else ""
		wheel.append("" if wheel.has(id) else id)
	if wheel.all(func(id: String) -> bool: return id == ""):
		wheel.clear()
		return wheel
	while wheel.size() < WHEEL_SLOTS:
		wheel.append("")
	return wheel


## Das Rad, wie es gilt: WHEEL_SLOTS Plätze mit der Kennung eines freigeschalteten Emotes oder "".
## Ohne eigene Belegung liegen alle freigeschalteten Emotes nach order auf den Plätzen.
static func wheel(data: Dictionary, everything := false) -> Array[String]:
	var result: Array[String] = []
	var own: Array = data.get("emote_wheel", [])
	if own.is_empty():
		for emote in EmoteRegistry.all():
			if result.size() < WHEEL_SLOTS and (everything or is_unlocked(emote, data)):
				result.append(emote.id)
	else:
		for id: String in own:
			var emote := EmoteRegistry.get_emote(id)
			result.append(id if emote and (everything or is_unlocked(emote, data)) else "")
	while result.size() < WHEEL_SLOTS:
		result.append("")
	return result


static func _count(value: Variant) -> int:
	if not (value is float or value is int) or not is_finite(float(value)):
		return 0
	return int(clampf(float(value), 0.0, MAX_COUNT))
