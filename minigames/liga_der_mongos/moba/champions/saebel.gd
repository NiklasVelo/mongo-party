extends RefCounted
## Säbel, Kämpfer (Nahkampf): breites Schwert, hält lange durch, wenn er trifft.

const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")
const ChampionDef := preload("res://minigames/liga_der_mongos/moba/champion_def.gd")


static func make() -> ChampionDef:
	var c := ChampionDef.new()
	c.id = "saebel"
	c.display_name = "Säbel" # loc
	c.role = "Kämpfer" # loc
	c.description = "Breites Schwert: mittleres Leben, heilt sich im Kampf." # loc
	c.color = Color(0.85, 0.2, 0.25)
	c.max_health = 720.0
	c.armor = 25.0
	c.move_speed = 1.0
	c.attack_damage = 48.0
	c.attack_range = 2.4
	c.attack_interval = 0.8
	c.abilities = [ # loc
		AbilityDef.build("Wirbel", "Ein Wirbel um dich herum: Schaden an allen in der Nähe.",
				AbilityDef.Targeting.SELF, { "cooldown": 6.0, "range": 2.5, "radius": 2.5, "damage": 75.0, "color": Color(1.0, 0.45, 0.4) }),
		AbilityDef.build("Blutdurst", "4 Sekunden lang heilen deine Angriffe dich um die Hälfte des Schadens.",
				AbilityDef.Targeting.SELF, { "cooldown": 14.0, "self_lifesteal": 0.5, "buff_time": 4.0, "color": Color(0.9, 0.15, 0.3) }),
		AbilityDef.build("Satz", "Ein kurzer Sprung zum Ort: Schaden dort.",
				AbilityDef.Targeting.DASH, { "cooldown": 10.0, "range": 6.0, "radius": 2.0, "damage": 60.0, "color": Color(1.0, 0.6, 0.5) }),
		AbilityDef.build("Richtspruch", "Großer Schaden an einem Gegner nahe der Maus, mehr bei wenig Leben.",
				AbilityDef.Targeting.UNIT, { "cooldown": 38.0, "range": 4.5, "damage": 150.0, "execute_below": 0.4, "execute_bonus": 0.5,
				"color": Color(1.0, 0.85, 0.3) }),
	]
	return c
