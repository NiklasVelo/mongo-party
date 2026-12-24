extends "res://minigames/shared/hud_kit.gd".Widget
## Punktetafel von Stichfest in Sitzreihenfolge (so wird reihum gespielt): Name, gemachte Stiche / Ansage, Punkte.
## Stiche grün = Ansage genau getroffen, rot = schon zu viele. Goldener Pfeil: ist gerade dran.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Draw := HudKit.Draw

const WIDTH := 286.0 # schmal: In der Zwölferrunde sitzen rechts Leute dicht daneben
const HEAD := 28.0

## Je Zeile: name, color, score, tricks, bid (Text), state (-1 zu viele, 0 offen, 1 genau), own, turn, gone
var _rows: Array = []


func set_rows(rows: Array) -> void:
	if rows == _rows:
		return
	_rows = rows
	size = Vector2(WIDTH, HEAD + _line() * rows.size() + 8.0)
	touch()


func _line() -> float:
	return 24.0 if _rows.size() > 8 else 30.0


func _draw() -> void:
	draw_style_box(Draw.panel(), Rect2(Vector2.ZERO, size))
	var dim := Color(PartyTheme.SOFT, 0.75)
	Draw.text(self, Vector2(38, 20), Loc.t("Name"), 12, dim)
	Draw.text(self, Vector2(130, 20), Loc.t("Stiche/Ansage"), 12, dim, 92, HORIZONTAL_ALIGNMENT_RIGHT)
	Draw.text(self, Vector2(222, 20), Loc.t("Punkte"), 12, dim, 52, HORIZONTAL_ALIGNMENT_RIGHT)
	var line := _line()
	for i in _rows.size():
		var row: Dictionary = _rows[i]
		var rect := Rect2(5, HEAD + i * line + 1, WIDTH - 10, line - 2)
		var alpha := 0.4 if row["gone"] else 1.0
		if row["turn"]:
			draw_style_box(Draw.flat(Color(PartyTheme.GOLD, 0.24), 7, PartyTheme.GOLD, 1), rect)
		elif row["own"]:
			draw_style_box(Draw.flat(Color(1, 1, 1, 0.1), 7, Color(1, 1, 1, 0.5), 1), rect)
		var middle := rect.get_center().y
		var base := middle + 5.5
		draw_style_box(Draw.flat(Color(row["color"], alpha), 5), Rect2(13, middle - 8, 16, 16))
		if row["turn"]:
			var tip := Vector2(26, middle)
			draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-9, -6), tip + Vector2(-9, 6)]), PartyTheme.INK)
		Draw.text(self, Vector2(38, base), row["name"], 15, Color(1, 1, 1, alpha), 140)
		if row["gone"]:
			Draw.text(self, Vector2(168, base), "weg", 14, dim, 60, HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			var tint: Color = [HudKit.RED, Color.WHITE, HudKit.GREEN][int(row["state"]) + 1]
			Draw.title(self, Vector2(168, base), "%d/%s" % [row["tricks"], row["bid"]], 16, tint, 60, HORIZONTAL_ALIGNMENT_RIGHT)
		Draw.title(self, Vector2(222, base), str(row["score"]), 17, Color(PartyTheme.GOLD, alpha), 50, HORIZONTAL_ALIGNMENT_RIGHT)
