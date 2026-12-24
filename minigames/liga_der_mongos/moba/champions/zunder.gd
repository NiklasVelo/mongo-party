extends RefCounted
## Zunder, Magier (Fernkampf): wenig Leben, viel Flächenschaden. Vorlage für weitere Champions.

const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")
const ChampionDef := preload("res://minigames/liga_der_mongos/moba/champion_def.gd")


static func make() -> ChampionDef:
	var c := ChampionDef.new()
	c.id = "zunder"
	c.display_name = "Zunder" # loc
	c.role = "Magier" # loc
	c.description = "Stab mit glühender Spitze: wenig Leben, viel Flächenschaden." # loc
	c.color = Color(1.0, 0.45, 0.12)
	c.max_health = 560.0
	c.armor = 15.0
	c.move_speed = 0.95
	c.attack_damage = 38.0
	c.attack_range = 7.5
	c.attack_interval = 0.8
	c.abilities = [ # loc
		_ability("Feuerball", "Ein Feuerball fliegt in Mausrichtung und trifft den Ersten.",
				AbilityDef.Targeting.DIRECTION, { "cooldown": 4.0, "range": 14.0, "radius": 0.6, "speed": 20.0, "damage": 85.0 }),
		_ability("Glutfeld", "Nach kurzer Warnung brennt der Boden: Schaden und langsamer.",
				AbilityDef.Targeting.GROUND, { "cooldown": 9.0, "range": 10.0, "radius": 3.0, "delay": 0.8, "damage": 60.0,
				"slow_factor": 0.6, "slow_time": 2.0, "color": Color(1.0, 0.6, 0.15) }),
		_ability("Funkensprung", "Springt sofort an die Zielstelle.",
				AbilityDef.Targeting.BLINK, { "cooldown": 12.0, "range": 6.0, "color": Color(0.5, 0.85, 1.0) }),
		_ability("Meteor", "Nach langer Warnung schlägt ein Meteor ein: sehr großer Schaden.",
				AbilityDef.Targeting.GROUND, { "cooldown": 40.0, "range": 14.0, "radius": 4.0, "delay": 1.2, "damage": 230.0,
				"color": Color(1.0, 0.25, 0.1) }),
	]
	return c


static func _ability(ability_name: String, text: String, targeting: AbilityDef.Targeting, values: Dictionary) -> AbilityDef:
	var a := AbilityDef.new()
	a.name = ability_name
	a.description = text
	a.targeting = targeting
	a.color = Color(1.0, 0.55, 0.15)
	for key: String in values:
		a.set(key, values[key])
	return a
