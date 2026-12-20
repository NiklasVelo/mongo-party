extends RefCounted
## Battle Pass als reine Daten: Erfahrung (EP) sammeln, Stufen aufsteigen, Belohnungen vergeben.
## Ohne Autoloads, damit tools/battle_pass_test.gd alles prüfen kann. Gezählt wird nur auf dem
## Server (PlayerStore, je UID in user://spieler.json), der Client zeigt den Stand nur an.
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
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")

const TIERS := 40
## EP für Stufe 1, jede weitere Stufe kostet TIER_STEP mehr; Bonusstufen kosten wie Stufe 40.
const FIRST_TIER_XP := 100
const TIER_STEP := 5
const BONUS_COINS := 50
## Schon vorher (über einen Erfolg) freigeschaltetes Stück: stattdessen so viele Münzen.
const OWNED_COINS := 50

## EP: jede gezählte Runde, dazu je Punkt aus der Runde, ein Rundensieg, je angefangene Minute
## Spielzeit der Runde (höchstens MAX_MINUTES), jede zu Ende gespielte Partie und ein Partiesieg.
const XP_ROUND := 10
const XP_PER_POINT := 1
const XP_WIN := 10
const XP_PER_MINUTE := 2
const MAX_MINUTES := 10
const XP_MATCH := 25
const XP_MATCH_WIN := 25
const MAX_XP := 100000000

## Stufe -> Kennung einer Kosmetik oder Anzahl Mongo-Münzen. Seltenes (Autos, vor allem
## Flugzeuge) kommt selten und spät, Kopfsachen oft. Stücke mit eigenem Erfolg bleiben auch
## darüber frei; der Pass ist ein zweiter Weg zu ihnen.
const REWARDS := {
	1: 50, 2: "wollmuetze_rot", 3: 50, 4: "spaghettibart", 5: 75,
	6: "bienenbart", 7: 75, 8: "wollmuetze_blau", 9: 75, 10: "schnorchel",
	11: 100, 12: "teto_bohrer", 13: 100, 14: "anzug_blau", 15: 100,
	16: "wollmuetze_gruen", 17: 100, 18: "irokese", 19: 125, 20: "auto_haifisch",
	21: 125, 22: "wikingerbart", 23: 125, 24: "zweifingerbart", 25: 150,
	26: "wollmuetze_gelb", 27: 150, 28: "grinsemaske", 29: 150, 30: "anzug_schwarz",
	31: 175, 32: "generalsmuetze", 33: 175, 34: "ufo", 35: "auto_porsche_gt3rs",
	36: 200, 37: "wikingerhelm", 38: 200, 39: 250, 40: "flieger_papierflieger",
}

## Seltenheit nach Platz: [Name, Farbe]
const RARITIES := {
	"common": ["Gewöhnlich", Color(0.75, 0.85, 1.0)],
	"rare": ["Selten", Color(0.35, 0.75, 1.0)],
	"epic": ["Episch", Color(0.8, 0.45, 1.0)],
	"legendary": ["Legendär", Color(1.0, 0.7, 0.15)],
}

## Vorsilbe in der Liste „fresh“, die der Server mit dem Stand schickt: „battle_pass:12“ = Stufe 12
## gerade erreicht. Ältere Spielstände kennen keine Kosmetik mit diesem Namen und überspringen es.
const FRESH_PREFIX := "battle_pass:"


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


## Vergibt die Belohnungen aller neu erreichten Stufen: Kosmetik nach "unlocked" (schon vorhanden:
## OWNED_COINS stattdessen), Münzen auf den Stand. Liefert die neu erreichten Stufen.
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
				coins = OWNED_COINS
			else:
				cosmetics["unlocked"].append(cosmetic.id)
		pass_data["coins"] = mini(pass_data["coins"] + coins, MAX_XP)
		pass_data["earned"] = mini(pass_data["earned"] + coins, MAX_XP)
	return reached


# --- Belohnungen --------------------------------------------------------------------------

## Kosmetik der Stufe oder null (Münzen, Bonusstufe).
static func reward_cosmetic(tier: int) -> Cosmetic:
	var reward: Variant = REWARDS.get(tier)
	return CosmeticRegistry.get_cosmetic(reward) if reward is String else null


## Münzen der Stufe (0 bei einer Kosmetik).
static func reward_coins(tier: int) -> int:
	if tier > TIERS:
		return BONUS_COINS
	var reward: Variant = REWARDS.get(tier)
	return reward if reward is int else 0


## Stufe, auf der es diese Kosmetik gibt, oder 0.
static func tier_of(cosmetic_id: String) -> int:
	for tier: int in REWARDS:
		if REWARDS[tier] is String and REWARDS[tier] == cosmetic_id:
			return tier
	return 0


static func rarity(cosmetic: Cosmetic) -> String:
	if cosmetic == null:
		return "common"
	match cosmetic.slot:
		Cosmetic.PLANE_SLOT:
			return "legendary"
		Cosmetic.KART_SLOT:
			return "epic"
		Cosmetic.BODY_SLOT, Cosmetic.FEET_SLOT:
			return "rare"
	return "common"


## Belohnung als kurzer Text, z. B. „Rote Wollmütze“ oder „75 Mongo-Münzen“.
static func reward_text(tier: int) -> String:
	var cosmetic := reward_cosmetic(tier)
	return cosmetic.title if cosmetic else "%d Mongo-Münzen" % reward_coins(tier)


## Stufen aus der Liste „fresh“ des Servers.
static func fresh_tiers(fresh: Array) -> Array[int]:
	var tiers: Array[int] = []
	for entry: Variant in fresh:
		var text := str(entry)
		if text.begins_with(FRESH_PREFIX) and text.trim_prefix(FRESH_PREFIX).is_valid_int():
			tiers.append(text.trim_prefix(FRESH_PREFIX).to_int())
	return tiers
