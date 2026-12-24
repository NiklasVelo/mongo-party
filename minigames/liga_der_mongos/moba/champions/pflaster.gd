extends RefCounted
## Pflaster, Unterstützer (Fernkampf): Glocke an einem Stab, heilt und schützt das Team.

const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")
const ChampionDef := preload("res://minigames/liga_der_mongos/moba/champion_def.gd")


static func make() -> ChampionDef:
	var c := ChampionDef.new()
	c.id = "pflaster"
	c.display_name = "Pflaster" # loc
	c.role = "Unterstützer" # loc
	c.description = "Glocke an einem Stab: heilt und schützt das Team, hält Gegner fest." # loc
	c.color = Color(0.95, 0.75, 0.85)
	c.max_health = 520.0
	c.armor = 15.0
	c.move_speed = 1.0
	c.attack_damage = 30.0
	c.attack_range = 7.5
	c.attack_interval = 0.9
	c.abilities = [ # loc
		AbilityDef.build("Heilwelle", "Heilt einen Verbündeten nahe der Maus (oder dich selbst).",
				AbilityDef.Targeting.UNIT, { "cooldown": 8.0, "range": 7.0, "heal": 130.0, "target_allies": true,
				"color": Color(0.4, 1.0, 0.55) }),
		AbilityDef.build("Schutzkuppel", "Ein Schild für alle Verbündeten in der Fläche.",
				AbilityDef.Targeting.GROUND, { "cooldown": 14.0, "range": 8.0, "radius": 3.5, "ally_shield": 110.0,
				"ally_shield_time": 4.0, "color": Color(0.5, 0.8, 1.0) }),
		AbilityDef.build("Fessel", "Ein Band, das den Ersten Getroffenen 1,25 Sekunden festhält.",
				AbilityDef.Targeting.DIRECTION, { "cooldown": 12.0, "range": 12.0, "radius": 0.6, "speed": 22.0, "damage": 20.0,
				"root_time": 1.25, "color": Color(0.85, 0.5, 0.95) }),
		AbilityDef.build("Hymne", "Verbündete in der Nähe laufen 4 Sekunden schneller und werden geheilt.",
				AbilityDef.Targeting.SELF, { "cooldown": 45.0, "range": 8.0, "radius": 8.0, "haste_factor": 1.3, "haste_time": 4.0,
				"hot_per_second": 30.0, "hot_time": 4.0, "color": Color(1.0, 0.9, 0.5) }),
	]
	return c
