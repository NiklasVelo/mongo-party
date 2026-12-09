extends RefCounted
## Die drei Jump-and-Run-Strecken. Pro Runde wird eine zufällig gewählt.
## Abschnitte siehe CourseBuilder. Zwischen zwei Abschnitten liegt immer ein Checkpoint.
## Ziel: ca. 1 Minute für einen geübten Spieler.

const ALL: Array[Dictionary] = [
	{
		"name": "Wolkenpfad",
		"sky_top": Color(0.35, 0.6, 0.95), "sky_horizon": Color(0.85, 0.9, 1.0),
		"main": Color(0.95, 0.95, 1.0), "main2": Color(0.78, 0.86, 1.0),
		"accent": Color(1.0, 0.75, 0.85), "crumble": Color(0.85, 0.75, 0.55),
		"hazard": Color(0.95, 0.35, 0.4),
		"floor": "clouds",
		"sections": [
			["steps", 5, 0.5, 1.5],
			["movers_x", 3, 3.5, 3.0],
			["beam", 14.0, 2],
			["crumble", 6],
			["movers_y", 3, 1.4, 2.6],
			["stairs", 5, 0.9],
		],
	},
	{
		"name": "Lavafestung",
		"sky_top": Color(0.12, 0.05, 0.08), "sky_horizon": Color(0.55, 0.18, 0.08),
		"main": Color(0.38, 0.36, 0.38), "main2": Color(0.3, 0.28, 0.3),
		"accent": Color(0.55, 0.42, 0.32), "crumble": Color(0.6, 0.3, 0.2),
		"hazard": Color(1.0, 0.45, 0.1),
		"floor": "lava",
		"sections": [
			["pillars", 7, 1.6],
			["beam", 16.0, 3],
			["sweeper", 5.5, 1.4, 2],
			["movers_x", 4, 4.0, 2.4],
			["crumble", 7],
			["steps", 5, 0.7, 2.0],
		],
	},
	{
		"name": "Dschungeltempel",
		"sky_top": Color(0.3, 0.6, 0.6), "sky_horizon": Color(0.8, 0.9, 0.75),
		"main": Color(0.62, 0.58, 0.45), "main2": Color(0.5, 0.6, 0.4),
		"accent": Color(0.35, 0.55, 0.3), "crumble": Color(0.55, 0.42, 0.3),
		"hazard": Color(0.85, 0.65, 0.2),
		"floor": "water",
		"sections": [
			["stairs", 4, 1.0],
			["movers_y", 3, 1.6, 3.0],
			["pillars", 8, 1.8],
			["sweeper", 6.0, 1.1, 3],
			["movers_x", 3, 3.0, 2.8],
			["beam", 14.0, 2],
		],
	},
]
