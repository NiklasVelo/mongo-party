extends "res://minigames/shared/hud_kit.gd".Widget
## Turnierblatt der K.-o.-Modi (Ritterturnier, Showdown): erste Zeile Überschrift, dann die Paarungen; das laufende
## Duell ist hervorgehoben. text (Servernachricht) kommt aus _bracket_text() des
## Servers. Zwischen zwei Namen steht immer VERSUS, daran erkennt das Blatt das laufende Duell.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const LINE := 25.0
const VERSUS := "  vs  "

var _lines: PackedStringArray = []
var _current := ""


func set_sheet(text: Variant, a: String, b: String) -> void:
	_lines = Loc.render(text).split("\n")
	_current = a + VERSUS + b
	size = Vector2(286, 40 + (_lines.size() - 1) * LINE + 6)
	touch()


func _draw() -> void:
	if _lines.is_empty():
		return
	draw_style_box(HudKit.Draw.panel(), Rect2(Vector2.ZERO, size))
	HudKit.Draw.title(self, Vector2(14, 27), _lines[0], 18, PartyTheme.GOLD, size.x - 28)
	for i in range(1, _lines.size()):
		var y := 36.0 + (i - 1) * LINE
		var now := _lines[i] == _current
		if now:
			draw_style_box(HudKit.Draw.flat(Color(PartyTheme.GOLD, 0.22), 6, PartyTheme.GOLD, 1), Rect2(6, y, size.x - 12, LINE - 2))
		HudKit.Draw.text(self, Vector2(16, y + 17), _lines[i], 15, Color.WHITE if now else PartyTheme.SOFT, size.x - 32)
