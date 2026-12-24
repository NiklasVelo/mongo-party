extends RefCounted
## Brocken, Tank (Nahkampf): großer Schild am Arm, viel Leben, langsam.

const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")
const ChampionDef := preload("res://minigames/liga_der_mongos/moba/champion_def.gd")


static func make() -> ChampionDef:
	var c := ChampionDef.new()
	c.id = "brocken"
	c.display_name = "Brocken" # loc
	c.role = "Tank" # loc
	c.description = "Großer Schild am Arm: viel Leben, langsam, hält die Gegner auf." # loc
	c.color = Color(0.55, 0.62, 0.72)
	c.max_health = 940.0
	c.armor = 40.0
	c.move_speed = 0.88
	c.attack_damage = 40.0
	c.attack_range = 2.4
	c.attack_interval = 1.0
	c.abilities = [ # loc
		AbilityDef.build("Schildwurf", "Wirft den Schild: Schaden und die Getroffenen werden langsamer.",
				AbilityDef.Targeting.DIRECTION, { "cooldown": 7.0, "range": 11.0, "radius": 0.7, "speed": 22.0, "damage": 70.0,
				"slow_factor": 0.6, "slow_time": 1.5, "color": Color(0.7, 0.78, 0.9) }),
		AbilityDef.build("Steinhaut", "Ein Schild aus Stein (15 % deines Lebens) für 3 Sekunden.",
				AbilityDef.Targeting.SELF, { "cooldown": 12.0, "self_shield": 0.15, "buff_time": 3.0, "color": Color(0.7, 0.62, 0.5) }),
		AbilityDef.build("Stampfer", "Ein Stampfer um dich herum: Schaden und kurz betäubt.",
				AbilityDef.Targeting.SELF, { "cooldown": 11.0, "range": 3.0, "radius": 3.0, "damage": 50.0, "stun_time": 0.75,
				"color": Color(0.85, 0.7, 0.4) }),
		AbilityDef.build("Lawine", "Springt zum Zielort: Schaden und Rückstoß im Umkreis.",
				AbilityDef.Targeting.DASH, { "cooldown": 40.0, "range": 8.0, "radius": 3.5, "damage": 120.0, "knockback": 3.0,
				"color": Color(0.8, 0.75, 0.65) }),
	]
	return c
