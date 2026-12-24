extends RefCounted
## Die drei Karten der Scharfschützen: Kennung, Baupläne und Stimmung. Welche dran ist, folgt aus der Saat der Runde;
## zum Ausprobieren --map bauernhof | bergdorf | hafen. Bau und Wegesuche: sniper_map.gd, Kulisse: sniper_kulisse.gd.

const MAPS: Array = [
	{ "id": "bauernhof", "name": "Bauernhof", "plan": preload("res://minigames/scharfschuetzen/karten/bauernhof.gd"), # loc
		"sky": [Color(0.3, 0.55, 0.9), Color(0.82, 0.88, 0.92)], "sun": Color(1.0, 0.95, 0.84), "sun_energy": 1.15, "sun_turn": Vector3(-0.85, 0.75, 0),
		"ambient": Color(0.62, 0.68, 0.78), "ambient_energy": 0.75, "fog": Color(0.8, 0.87, 0.93), "fog_density": 0.0018, "map_ground": Color(0.3, 0.42, 0.22) },
	{ "id": "bergdorf", "name": "Bergdorf", "plan": preload("res://minigames/scharfschuetzen/karten/bergdorf.gd"),
		"sky": [Color(0.42, 0.58, 0.8), Color(0.86, 0.9, 0.96)], "sun": Color(1.0, 0.94, 0.88), "sun_energy": 0.95, "sun_turn": Vector3(-0.6, -0.7, 0),
		"ambient": Color(0.62, 0.7, 0.84), "ambient_energy": 0.62, "fog": Color(0.84, 0.89, 0.96), "fog_density": 0.0042, "map_ground": Color(0.62, 0.7, 0.8) },
	{ "id": "hafen", "name": "Hafen", "plan": preload("res://minigames/scharfschuetzen/karten/hafen.gd"),
		"sky": [Color(0.16, 0.2, 0.44), Color(0.98, 0.6, 0.4)], "sun": Color(1.0, 0.66, 0.4), "sun_energy": 1.25, "sun_turn": Vector3(-0.32, 2.2, 0),
		"ambient": Color(0.56, 0.56, 0.7), "ambient_energy": 0.85, "fog": Color(0.66, 0.48, 0.46), "fog_density": 0.0022, "map_ground": Color(0.24, 0.24, 0.32) },
]


static func index(seed_value: int, wanted := "") -> int:
	for i in MAPS.size():
		if MAPS[i]["id"] == wanted:
			return i
	return posmod(seed_value, MAPS.size())


static func find(map_id: String) -> Dictionary:
	return MAPS[index(0, map_id)]
