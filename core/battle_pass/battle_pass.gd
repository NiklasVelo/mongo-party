extends RefCounted
## Battle Pass als reine Daten: Erfahrung (EP) sammeln, Stufen aufsteigen, Belohnungen vergeben.
## Ohne Autoloads, damit tools/battle_pass_test.gd alles prüfen kann. Gezählt wird nur im
## Konto-Dienst (account_service/, gleiche Regeln aus assets/battle_pass.json); das Spiel zeigt an.
## Anleitung: docs/battle_pass.md
##
## Der Pass bleibt dauerhaft (keine Saison). 40 Stufen mit Belohnungen, danach Bonusstufen, die
## je BONUS_COINS Mongo-Münzen bringen. Kaufen kann man mit den Münzen noch nichts.
##
## Aufbau (unter "pass" in den Kosmetik-Daten, siehe CosmeticStats.normalize):
##   xp      gesammelte EP insgesamt
##   tier    bis zu dieser Stufe sind die Belohnungen vergeben
##   coins   Mongo-Münzen (Stand)
##   earned  Mongo-Münzen insgesamt verdient (bleibt, wenn später etwas ausgegeben wird)

const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const Unlockable := preload("res://core/unlockable.gd")

## Zahlen und Belohnungen stehen in assets/battle_pass.json. Der Konto-Dienst liest dieselbe Datei
## und rechnet damit (account_service/src/mongo_konten/rules/battle_pass.py); hier nur für die Anzeige
## und für Server ohne Konten (Übergang bis Etappe 8 in docs/plan-konten.md).
const DATA_PATH := "res://assets/battle_pass.json"
static var _CFG: Dictionary = _read_config()

static var TIERS: int = _CFG.get("tiers", 40)
## EP für Stufe 1, jede weitere Stufe kostet TIER_STEP mehr; Bonusstufen kosten wie Stufe 40.
static var FIRST_TIER_XP: int = _CFG.get("first_tier_xp", 100)
static var TIER_STEP: int = _CFG.get("tier_step", 5)
static var BONUS_COINS: int = _CFG.get("bonus_coins", 50)
## Stück schon vorhanden (aus der Zeit, als es dafür noch einen Erfolg gab): stattdessen so viele Münzen.
static var OWNED_COINS: int = _CFG.get("owned_coins", 50)

## EP: jede gezählte Runde, dazu je Punkt aus der Runde, ein Rundensieg, je angefangene Minute
## Spielzeit der Runde (höchstens MAX_MINUTES), jede zu Ende gespielte Partie und ein Partiesieg.
static var XP_ROUND: int = _CFG.get("xp_round", 10)
static var XP_PER_POINT: int = _CFG.get("xp_per_point", 1)
static var XP_WIN: int = _CFG.get("xp_win", 10)
static var XP_PER_MINUTE: int = _CFG.get("xp_per_minute", 2)
static var MAX_MINUTES: int = _CFG.get("max_minutes", 10)
static var XP_MATCH: int = _CFG.get("xp_match", 25)
static var XP_MATCH_WIN: int = _CFG.get("xp_match_win", 25)
static var MAX_XP: int = _CFG.get("max_xp", 100000000)

## Stufe -> Kennung einer Kosmetik oder eines Emotes oder Anzahl Mongo-Münzen. Seltenes (Autos, vor allem
## Flugzeuge) kommt selten und spät, Kopfsachen oft. Was hier steht, gibt es nur im
## Pass (im JSON "source": "pass", "type": "pass" mit derselben Stufe), nie zusätzlich über einen Erfolg.
static var REWARDS: Dictionary = _read_rewards(_CFG.get("rewards"))
## Stufe -> Münzen, die es zusätzlich zum Stück gibt (frühere Münz-Stufe, die ihre Münzen behält).
static var EXTRA_COINS: Dictionary = _read_rewards(_CFG.get("extra_coins"))

## Vorsilbe in der Liste „fresh“, die der Server mit dem Stand schickt: „battle_pass:12“ = Stufe 12
## gerade erreicht. Ältere Spielstände kennen keine Kosmetik mit diesem Namen und überspringen es.
const FRESH_PREFIX := "battle_pass:"


## Zahlen aus der JSON als int (JSON kennt nur float).
static func _read_config() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not parsed is Dictionary:
		push_error("Battle Pass: %s fehlt oder ist kaputt" % DATA_PATH)
		return {}
	var result := {}
	for key: String in parsed:
		var value: Variant = parsed[key]
		result[key] = int(value) if value is float else value
	return result


static func _read_rewards(raw: Variant) -> Dictionary:
	var rewards := {}
	if raw is Dictionary:
		for tier: String in raw:
			var reward: Variant = raw[tier]
			if tier.is_valid_int() and (reward is String or reward is float or reward is int):
				rewards[tier.to_int()] = int(reward) if reward is float else reward
	return rewards


static func normalize(raw: Variant) -> Dictionary:
	var source: Dictionary = raw if raw is Dictionary else {}
	var data := {}
	for key: String in ["xp", "tier", "coins", "earned"]:
		var value: Variant = source.get(key)
		data[key] = int(clampf(float(value), 0.0, MAX_XP)) \
				if (value is int or value is float) and is_finite(float(value)) else 0
	# Belohnungen gibt es nur für erreichte Stufen
	data["tier"] = mini(data["tier"], tier_for_xp(data["xp"]))
	return data


# --- Stufen ------------------------------------------------------------------------------

## EP, die man von Stufe tier - 1 bis Stufe tier braucht.
static func tier_cost(tier: int) -> int:
	return FIRST_TIER_XP + TIER_STEP * (mini(tier, TIERS) - 1)


## EP insgesamt bis Stufe tier.
static func xp_for_tier(tier: int) -> int:
	var total := 0
	for t in range(1, mini(tier, TIERS) + 1):
		total += tier_cost(t)
	if tier > TIERS:
		total += (tier - TIERS) * tier_cost(TIERS)
	return total


## Erreichte Stufe bei so vielen EP (über 40: Bonusstufen).
static func tier_for_xp(xp: int) -> int:
	var tier := 0
	var needed := 0
	while tier < TIERS:
		needed += tier_cost(tier + 1)
		if xp < needed:
			return tier
		tier += 1
	return TIERS + (xp - needed) / tier_cost(TIERS)


## [EP seit der erreichten Stufe, EP bis zur nächsten]
static func progress(xp: int) -> Array[int]:
	var tier := tier_for_xp(xp)
	var result: Array[int] = [xp - xp_for_tier(tier), tier_cost(tier + 1)]
	return result


# --- EP sammeln ---------------------------------------------------------------------------

## EP für eine gezählte Runde. seconds: Spielzeit der Runde (vom Server gemessen).
static func round_xp(points: int, won: bool, seconds: float) -> int:
	var minutes := mini(ceili(maxf(seconds, 0.0) / 60.0), MAX_MINUTES)
	return XP_ROUND + maxi(points, 0) * XP_PER_POINT + (XP_WIN if won else 0) + minutes * XP_PER_MINUTE


static func match_xp(won: bool) -> int:
	return XP_MATCH + (XP_MATCH_WIN if won else 0)


## EP gutschreiben. cosmetics: der ganze Kosmetik-Stand (mit "pass" und "unlocked").
static func add_xp(cosmetics: Dictionary, amount: int) -> void:
	var pass_data: Dictionary = cosmetics["pass"]
	pass_data["xp"] = clampi(pass_data["xp"] + maxi(amount, 0), 0, MAX_XP)


## Vergibt die Belohnungen aller neu erreichten Stufen: Kosmetik und Emotes nach "unlocked" (schon
## vorhanden: OWNED_COINS stattdessen), Münzen auf den Stand. Liefert die neu erreichten Stufen.
static func advance(cosmetics: Dictionary) -> Array[int]:
	var pass_data: Dictionary = cosmetics["pass"]
	var reached: Array[int] = []
	var target := tier_for_xp(pass_data["xp"])
	while pass_data["tier"] < target:
		pass_data["tier"] += 1
		var tier: int = pass_data["tier"]
		reached.append(tier)
		var cosmetic := reward_cosmetic(tier)
		var coins := reward_coins(tier)
		if cosmetic:
			if cosmetics["unlocked"].has(cosmetic.id):
				coins += OWNED_COINS
			else:
				cosmetics["unlocked"].append(cosmetic.id)
		pass_data["coins"] = mini(pass_data["coins"] + coins, MAX_XP)
		pass_data["earned"] = mini(pass_data["earned"] + coins, MAX_XP)
	return reached


# --- Belohnungen --------------------------------------------------------------------------

## Kosmetik oder Emote der Stufe oder null (Münzen, Bonusstufe).
static func reward_cosmetic(tier: int) -> Unlockable:
	var reward: Variant = REWARDS.get(tier)
	if not reward is String:
		return null
	var cosmetic := CosmeticRegistry.get_cosmetic(reward)
	return cosmetic if cosmetic else EmoteRegistry.get_emote(reward)


## Münzen der Stufe (bei einem Stück 0, außer die Stufe steht in EXTRA_COINS).
static func reward_coins(tier: int) -> int:
	if tier > TIERS:
		return BONUS_COINS
	var reward: Variant = REWARDS.get(tier)
	return reward if reward is int else int(EXTRA_COINS.get(tier, 0))


## Stufe, auf der es diese Kosmetik oder dieses Emote gibt, oder 0.
static func tier_of(cosmetic_id: String) -> int:
	for tier: int in REWARDS:
		if REWARDS[tier] is String and REWARDS[tier] == cosmetic_id:
			return tier
	return 0


## Belohnung als kurzer Text, z. B. „Rote Wollmütze“ oder „75 Mongo-Münzen“.
static func reward_text(tier: int) -> String:
	var cosmetic := reward_cosmetic(tier)
	var coins := coins_text(reward_coins(tier))
	if cosmetic == null:
		return coins
	var title := Loc.t("Emote %s") % Loc.t(cosmetic.title) if cosmetic.is_emote() else Loc.t(cosmetic.title)
	return title if reward_coins(tier) == 0 else Loc.t("%s und %s") % [title, coins]


static func coins_text(coins: int) -> String:
	return Loc.n("%d Mongo-Münzen", "%d Mongo-Münzen", coins) % coins


## Stufen aus der Liste „fresh“ des Servers.
static func fresh_tiers(fresh: Array) -> Array[int]:
	var tiers: Array[int] = []
	for entry: Variant in fresh:
		var text := str(entry)
		if text.begins_with(FRESH_PREFIX) and text.trim_prefix(FRESH_PREFIX).is_valid_int():
			tiers.append(text.trim_prefix(FRESH_PREFIX).to_int())
	return tiers
