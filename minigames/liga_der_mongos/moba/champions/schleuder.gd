extends RefCounted
## Schleuder, Schütze (Fernkampf): große Steinschleuder, stärkster Angriff auf Distanz, zerbrechlich.

const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")
const ChampionDef := preload("res://minigames/liga_der_mongos/moba/champion_def.gd")


static func make() -> ChampionDef:
	var c := ChampionDef.new()
	c.id = "schleuder"
	c.display_name = "Schleuder" # loc
	c.role = "Schütze" # loc
	c.description = "Große Steinschleuder: schießt weit und hart, hält aber wenig aus." # loc
	c.color = Color(0.45, 0.78, 0.3)
	c.max_health = 480.0
	c.armor = 10.0
	c.move_speed = 0.95
	c.attack_damage = 55.0
	c.attack_range = 9.0
	c.attack_interval = 0.75
	c.abilities = [ # loc
		AbilityDef.build("Durchschlag", "Ein Stein, der durch alle Gegner in der Linie fliegt.",
				AbilityDef.Targeting.DIRECTION, { "cooldown": 7.0, "range": 12.0, "radius": 0.5, "speed": 28.0, "damage": 80.0,
				"pierce": true, "color": Color(0.7, 0.9, 0.4) }),
		AbilityDef.build("Dauerfeuer", "4 Sekunden lang schießt du 60 % schneller.",
				AbilityDef.Targeting.SELF, { "cooldown": 13.0, "self_attack_speed": 1.6, "buff_time": 4.0, "color": Color(1.0, 0.85, 0.3) }),
		AbilityDef.build("Hechtrolle", "Eine schnelle Rolle zum Zielort.",
				AbilityDef.Targeting.DASH, { "cooldown": 9.0, "range": 4.0, "color": Color(0.7, 0.85, 0.5) }),
		AbilityDef.build("Riesenkiesel", "Ein riesiger Stein, fliegt sehr weit: Schaden und 1 Sekunde betäubt.",
				AbilityDef.Targeting.DIRECTION, { "cooldown": 40.0, "range": 30.0, "radius": 0.9, "speed": 30.0, "damage": 140.0,
				"stun_time": 1.0, "color": Color(0.85, 0.8, 0.7) }),
	]
	return c
