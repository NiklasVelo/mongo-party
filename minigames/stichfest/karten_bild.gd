extends Control
## Aufdruck einer Handkarte: heller Rand, Farbfläche mit Wellenmuster, dazu das Bild der Karte (karten/*.svg,
## eigene Zeichnungen): bei Zahlen klein in den Ecken, bei Sonderkarten groß in der Mitte. Nur Zeichnung,
## liegt im Knopf der Karte und fängt keine Maus.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
## Bild je Farbe (Zahlen) und je Art (Sonderkarten), Kennungen wie in card_deck.gd
const PICTURES := {
	"crab": preload("res://minigames/stichfest/karten/krabbe.svg"),
	"anchor": preload("res://minigames/stichfest/karten/anker.svg"),
	"palm": preload("res://minigames/stichfest/karten/palme.svg"),
	"shell": preload("res://minigames/stichfest/karten/muschel.svg"),
	"gold": preload("res://minigames/stichfest/karten/gold.svg"),
	"rocket": preload("res://minigames/stichfest/karten/rakete.svg"),
	"kaiju": preload("res://minigames/stichfest/karten/kaiju.svg"),
	"cannon": preload("res://minigames/stichfest/karten/kanone.svg"),
	"potato": preload("res://minigames/stichfest/karten/kartoffel.svg"),
	"mutiny": preload("res://minigames/stichfest/karten/meuterei.svg"),
	"parrot": preload("res://minigames/stichfest/karten/papagei.svg"),
}

var color := Color.WHITE
var trump := false
var number := false
var texture: Texture2D


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func picture(card: Dictionary) -> Texture2D:
	return PICTURES[card["color"] if card.get("color", "") != "" else card["type"]]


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
	# Runder Fleck hinter Zahl oder Bild, unten ein Band für den Namen
	var middle := Vector2(size.x / 2.0, 54)
	draw_circle(middle, 31, Color(color.darkened(0.3), 0.85))
	draw_arc(middle, 31, 0, TAU, 40, PartyTheme.GOLD if trump else color.lightened(0.55), 2.0, true)
	if number:
		for x: float in [10.0, size.x - 32.0]:
			draw_texture_rect(texture, Rect2(x, 9, 22, 22), false)
	else:
		draw_texture_rect(texture, Rect2(middle - Vector2(33, 33), Vector2(66, 66)), false)
	draw_style_box(HudKit.Draw.flat(color.darkened(0.32), 6), Rect2(inner.position.x + 3, 92, inner.size.x - 6, 36))
