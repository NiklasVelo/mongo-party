extends RefCounted
## Die Einheiten, die es nur in Mongo-Taktik gibt (Werte im Maßstab der Liga der Mongos, das Brett
## rechnet sie um), und die vier Banden. Neue Einheit: hier anlegen, in taktik_rules.gd bei
## UNIT_TYPES, COSTS, WEIGHTS und SIGNATURE_TEXT eintragen, eine Form in taktik_icons.gd zeichnen,
## ein Ausrüstungsteil in taktik_gear.gd bauen. Was die Fähigkeit nicht aus den Werten kann, steht in
## taktik_battle.gd (_cast_special).

const ChampionDef := preload("res://minigames/liga_der_mongos/moba/champion_def.gd")
const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")

## Der Roboter, den der Tüftler baut. Nicht im Laden, erscheint nur im Kampf.
const ROBOT := "blechkumpel"

## Banden in fester Reihenfolge. Jede hat drei Helden: einen für 1, einen für 2 und einen für 3 Gold.
## Der Bonus gilt für alle Helden auf dem Brett, ab 2 verschiedenen Helden der Bande, stark ab 3.
const BANDS: Array[String] = ["raufbolde", "dickschaedel", "elemente", "helfer"]
const BAND_NAMES := { "raufbolde": "Raufbolde", "dickschaedel": "Dickschädel", "elemente": "Elemente", "helfer": "Helfer" } # loc
const BAND_COLORS := {
	"raufbolde": Color(0.92, 0.3, 0.25), "dickschaedel": Color(0.45, 0.58, 0.85),
	"elemente": Color(0.95, 0.72, 0.2), "helfer": Color(0.35, 0.8, 0.45),
}
const BAND_MEMBERS := {
	"raufbolde": ["rekrut", "saebel", "schleuder"], "dickschaedel": ["knallkopf", "angler", "brocken"],
	"elemente": ["volta", "frosti", "zunder"], "helfer": ["trommler", "pflaster", "tueftler"],
}
## Zählt zu jeder Bande.
const JOKER := "gaukler"
## Stärke des Bonus bei 2 und bei 3 Helden: Angriffsschaden, Schild (Anteil am Leben), Mana zu Beginn,
## Heilung pro Sekunde (Anteil am Leben).
const BAND_VALUES := {
	"raufbolde": [0.15, 0.3], "dickschaedel": [0.14, 0.3], "elemente": [30.0, 55.0], "helfer": [0.02, 0.035],
}

static var _cache: Dictionary = {}


## ChampionDef einer eigenen Einheit oder null.
static func get_def(type: String) -> ChampionDef:
	if _cache.is_empty():
		for def: ChampionDef in _make_all():
			_cache[def.id] = def
	return _cache.get(type)


static func band_of(type: String) -> String:
	for band in BANDS:
		if type in BAND_MEMBERS[band]:
			return band
	return ""


static func band_label(type: String) -> String:
	if type == JOKER:
		return Loc.t("Alle Banden")
	var band := band_of(type)
	return Loc.t(BAND_NAMES[band]) if BAND_NAMES.has(band) else ""


## Verschiedene Helden je Bande: { Bande: 0 … 3 }.
static func band_counts(types: Array) -> Dictionary:
	var counts := {}
	for band in BANDS:
		var count := int(JOKER in types)
		for member: String in BAND_MEMBERS[band]:
			count += int(member in types)
		counts[band] = mini(count, 3)
	return counts


## Bonus einer Bande bei so vielen Helden (0 = keiner).
static func band_value(band: String, count: int) -> float:
	return 0.0 if count < 2 else BAND_VALUES[band][mini(count, 3) - 2]


static func band_text(band: String, count: int) -> String:
	var value: float = BAND_VALUES[band][1 if count >= 3 else 0]
	match band:
		"raufbolde": return Loc.t("+%d %% Angriffsschaden") % roundi(value * 100.0)
		"dickschaedel": return Loc.t("Start mit Schild (%d %%)") % roundi(value * 100.0)
		"elemente": return Loc.t("Start mit %d Mana") % roundi(value)
	return Loc.t("Alle heilen sich langsam") if count < 3 else Loc.t("Alle heilen sich schneller")


static func _make_all() -> Array:
	return [ # loc
		_unit("rekrut", "Rekrut", "Mongo", "Ein ganz normaler Mongo mit viel Mut und wenig Plan.",
				Color(0.72, 0.62, 0.4), # khaki: deutlich anders als Brocken (graublau)
				[560.0, 15.0, 1.0, 34.0, 2.4, 0.9],
				_ability("Kopfnuss", AbilityDef.Targeting.UNIT, { "range": 3.0, "damage": 110.0, "stun_time": 1.0,
				"color": Color(1.0, 0.9, 0.6) })),
		_unit("trommler", "Trommler", "Taktgeber", "Gibt den Takt an und macht alle in der Nähe schneller.",
				Color(0.6, 0.35, 0.85), [560.0, 18.0, 1.0, 30.0, 6.0, 0.9],
				_ability("Trommelwirbel", AbilityDef.Targeting.SELF, { "range": 7.0, "radius": 7.0, "haste_factor": 1.3,
				"haste_time": 5.0, "color": Color(0.8, 0.55, 1.0) })),
		_unit("knallkopf", "Knallkopf", "Bombe", "Rennt mit einer Bombe los. Fällt er um, knallt es auch.",
				Color(0.3, 0.3, 0.36), [540.0, 12.0, 1.25, 32.0, 2.4, 0.9],
				_ability("Rumms", AbilityDef.Targeting.SELF, { "range": 3.2, "radius": 3.2, "damage": 95.0,
				"color": Color(1.0, 0.55, 0.15) })),
		_unit("volta", "Volta", "Blitzwerferin", "Wirft Blitze, die von Gegner zu Gegner springen.",
				Color(0.98, 0.86, 0.2), [460.0, 12.0, 1.0, 33.0, 7.0, 0.85],
				_ability("Kettenblitz", AbilityDef.Targeting.UNIT, { "range": 7.0, "damage": 90.0,
				"color": Color(1.0, 0.95, 0.35) })),
		_unit("angler", "Angler", "Fallensteller", "Zieht sich die Hintersten einfach heran.",
				Color(0.2, 0.35, 0.8), [760.0, 28.0, 0.95, 36.0, 2.6, 0.95],
				_ability("Angelhaken", AbilityDef.Targeting.UNIT, { "range": 12.0, "damage": 95.0, "stun_time": 1.4,
				"color": Color(0.4, 0.65, 1.0) })),
		_unit("frosti", "Frosti", "Eiszauberin", "Friert ganze Gruppen ein.",
				Color(0.35, 0.8, 0.95), [500.0, 12.0, 0.95, 34.0, 7.0, 0.9],
				_ability("Eiszeit", AbilityDef.Targeting.GROUND, { "range": 10.0, "radius": 3.0, "damage": 60.0,
				"stun_time": 1.5, "color": Color(0.55, 0.9, 1.0) })),
		_unit("tueftler", "Tüftler", "Erfinder", "Schraubt sich seine Freunde selbst zusammen.",
				Color(0.12, 0.48, 0.48), [580.0, 18.0, 0.95, 38.0, 6.5, 0.85],
				_ability("Blechkumpel", AbilityDef.Targeting.SELF, { "range": 2.0, "radius": 1.0, "self_shield": 0.1, "buff_time": 1.0,
				"color": Color(0.5, 0.95, 0.85) })),
		_unit("gaukler", "Gaukler", "Joker", "Zählt zu jeder Bande.",
				Color(0.95, 0.3, 0.75), [560.0, 15.0, 1.0, 36.0, 6.5, 0.9],
				_ability("Hokuspokus", AbilityDef.Targeting.UNIT, { "range": 12.0, "damage": 60.0, "stun_time": 2.5,
				"color": Color(1.0, 0.5, 0.9) })),
		_unit(ROBOT, "Blechkumpel", "Roboter", "Vom Tüftler gebaut.",
				Color(0.66, 0.7, 0.74), [600.0, 25.0, 1.05, 38.0, 2.4, 0.9],
				_ability("Blechschaden", AbilityDef.Targeting.UNIT, { "range": 3.0, "damage": 80.0,
				"color": Color(0.8, 0.9, 0.95) })),
	]


## values: Leben, Rüstung, Tempo, Angriffsschaden, Reichweite, Sekunden je Angriff
static func _unit(id: String, title: String, role: String, text: String, color: Color, values: Array, ability: AbilityDef) -> ChampionDef:
	var c := ChampionDef.new()
	c.id = id
	c.display_name = title
	c.role = role
	c.description = text
	c.color = color
	c.max_health = values[0]
	c.armor = values[1]
	c.move_speed = values[2]
	c.attack_damage = values[3]
	c.attack_range = values[4]
	c.attack_interval = values[5]
	c.abilities = [ability, ability, ability, ability]
	return c


static func _ability(title: String, targeting: AbilityDef.Targeting, values: Dictionary) -> AbilityDef:
	return AbilityDef.build(title, title, targeting, values)
