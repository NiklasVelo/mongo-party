extends RefCounted
## Einstellungen des Spielleiters: welche Minispiele und Mutationen an sind und wie oft die
## Mutationen kommen. Nur Daten und Regeln, ohne Autoloads (tools/mutation_test.gd).
## Einbinden per: const ModeSettings := preload("res://core/mode_settings.gd")
##
## Aufbau: { "off": [Kennungen], "chances": { Schlüssel: Prozent } }
##   off      ausgeschaltete Minispiele ("sumo_ring"), Mutationen ("sumo_ring/eis") und
##            ALL_MUTATIONS (alle Mutationen auf einmal aus)
##   chances  nur, was vom Standard der Mutation abweicht

const MinigameRegistry := preload("res://core/minigame_registry.gd")

## Eintrag in "off", der alle Mutationen abschaltet.
const ALL_MUTATIONS := "*"


## Alles an, bis auf die Minispiele mit off_by_default.
static func defaults() -> Dictionary:
	var off := []
	for info in MinigameRegistry.all_infos():
		if info.off_by_default:
			off.append(info.id)
	return { "off": off, "chances": {} }


## Schlüssel einer Mutation, z. B. "tasten_duell/zufallstasten".
static func key(info: MinigameInfo, mutation: MutationInfo) -> String:
	return info.id + "/" + mutation.id


## Bringt Daten aus dem Netzwerk in die richtige Form; Unbekanntes fällt weg.
## Leeres Ergebnis = ungültig, weil kein Minispiel mehr an wäre. Ohne "off" gilt der Standard.
static func sanitize(raw: Dictionary) -> Dictionary:
	var raw_off: Array = raw["off"] if raw.get("off") is Array else defaults()["off"]
	var raw_chances: Dictionary = raw["chances"] if raw.get("chances") is Dictionary else {}
	var result := { "off": [], "chances": {} }
	var any_on := false
	if raw_off.has(ALL_MUTATIONS):
		result["off"].append(ALL_MUTATIONS)
	for info in MinigameRegistry.all_infos():
		if raw_off.has(info.id):
			result["off"].append(info.id)
		else:
			any_on = true
		for mutation in info.mutations:
			var mutation_key := key(info, mutation)
			if raw_off.has(mutation_key):
				result["off"].append(mutation_key)
			var value: Variant = raw_chances.get(mutation_key)
			if value is int and clampi(value, 0, 100) != mutation.chance:
				result["chances"][mutation_key] = clampi(value, 0, 100)
	return result if any_on else {}


static func is_minigame_on(settings: Dictionary, info: MinigameInfo) -> bool:
	return not settings["off"].has(info.id)


## Ist diese Mutation selbst eingeschaltet? (ohne den Schalter für alle)
static func is_mutation_on(settings: Dictionary, info: MinigameInfo, mutation: MutationInfo) -> bool:
	return not settings["off"].has(key(info, mutation))


static func mutations_on(settings: Dictionary) -> bool:
	return not settings["off"].has(ALL_MUTATIONS)


static func get_chance(settings: Dictionary, info: MinigameInfo, mutation: MutationInfo) -> int:
	return settings["chances"].get(key(info, mutation), mutation.chance)


## Würfelt die Mutation einer Runde aus: höchstens eine, null = keine. roll ist eine
## Zufallszahl von 0 bis 1. Ergeben mehrere Mutationen zusammen mehr als 100 %, teilen sie
## sich die 100 % im selben Verhältnis. language ist die Serversprache.
static func roll_mutation(settings: Dictionary, info: MinigameInfo, player_count: int, roll: float,
		language := Languages.ORIGINAL) -> MutationInfo:
	if not mutations_on(settings):
		return null
	var options := info.mutations.filter(func(m: MutationInfo) -> bool:
		return is_mutation_on(settings, info, m) and player_count >= m.min_players and m.fits_language(language))
	var total := 0
	for mutation: MutationInfo in options:
		total += get_chance(settings, info, mutation)
	var rest := roll * maxi(total, 100)
	for mutation: MutationInfo in options:
		rest -= get_chance(settings, info, mutation)
		if rest < 0.0:
			return mutation
	return null
