extends RefCounted
## Feste Farbpalette, aus der Spieler in der Lobby wählen können.
## Einbinden per: const PlayerColors := preload("res://core/player_colors.gd")

const COLORS: Array[Color] = [
	Color(0.90, 0.20, 0.20), # Rot
	Color(0.20, 0.45, 0.95), # Blau
	Color(0.10, 0.62, 0.22), # Grün (dunkler als Hellgrün)
	Color(0.98, 0.85, 0.15), # Gelb
	Color(0.95, 0.50, 0.10), # Orange
	Color(0.60, 0.25, 0.85), # Lila
	Color(0.10, 0.80, 0.85), # Türkis
	Color(0.95, 0.40, 0.75), # Pink
	Color(0.55, 0.35, 0.15), # Braun
	Color(0.95, 0.95, 0.95), # Weiß
	Color(0.55, 0.55, 0.55), # Grau
	Color(0.60, 0.90, 0.30), # Hellgrün
]

const NAMES: Array[String] = [ # loc
	"Rot", "Blau", "Grün", "Gelb", "Orange", "Lila",
	"Türkis", "Pink", "Braun", "Weiß", "Grau", "Hellgrün",
]


static func get_color(index: int) -> Color:
	if index < 0 or index >= COLORS.size():
		return Color.GRAY
	return COLORS[index]
