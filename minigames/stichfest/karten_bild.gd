extends Control
## Aufdruck einer Handkarte: heller Rand, Farbfläche mit Wellenmuster. Nur Zeichnung,
## liegt im Knopf der Karte und fängt keine Maus.

const HudKit := preload("res://minigames/shared/hud_kit.gd")

var color := Color.WHITE
var ink := Color.WHITE
var trump := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var inner := Rect2(Vector2(7, 7), size - Vector2(14, 14))
	draw_style_box(HudKit.Draw.flat(color, 7), inner)
	var tint := Color(PartyTheme.GOLD if trump else color.lightened(0.5), 0.3)
	for row in 6:
		var points := PackedVector2Array()
		for i in 13:
			var x := inner.position.x + 3 + (inner.size.x - 6) * i / 12.0
			points.append(Vector2(x, inner.position.y + 14 + row * 19 + sin(i * PI / 3.0 + row * PI) * 3.0))
		draw_polyline(points, tint, 1.5, true)
	# Runder Fleck hinter dem Symbol, unten ein Band für den Namen
	draw_circle(Vector2(size.x / 2.0, 54), 31, Color(color.darkened(0.3), 0.85))
	draw_arc(Vector2(size.x / 2.0, 54), 31, 0, TAU, 40, PartyTheme.GOLD if trump else color.lightened(0.55), 2.0, true)
	draw_style_box(HudKit.Draw.flat(color.darkened(0.32) if ink == Color.WHITE else color.lightened(0.5), 6),
			Rect2(inner.position.x + 3, 92, inner.size.x - 6, 36))
