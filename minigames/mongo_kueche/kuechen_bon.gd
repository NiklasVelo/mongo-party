extends Control
## Inhalt eines Bestellzettels: Gericht, Punkte und die Zutaten als Bild. Messer = geschnitten, Flamme = gebraten.

const R := preload("res://minigames/mongo_kueche/kueche_rules.gd")
const COLUMN := 57.0
const PAPER_INK := Color(0.2, 0.12, 0.2)

var _recipe := 0


func _init(recipe := 0) -> void:
	_recipe = recipe
	custom_minimum_size = Vector2(230, 80)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var recipe: Dictionary = R.RECIPES[_recipe]
	draw_string(PartyTheme.TitleFont, Vector2(3, 18), Loc.t(recipe["name"]), HORIZONTAL_ALIGNMENT_LEFT, 172, 18, PAPER_INK)
	draw_circle(Vector2(208, 13), 15, Color(0.75, 0.5, 0.1))
	draw_circle(Vector2(208, 12), 13, PartyTheme.GOLD)
	draw_string(PartyTheme.TitleFont, Vector2(193, 18), str(recipe["points"]), HORIZONTAL_ALIGNMENT_CENTER, 30, 16, PAPER_INK)
	for x in 28:
		draw_line(Vector2(2 + x * 8.2, 29), Vector2(6 + x * 8.2, 29), Color(PAPER_INK, 0.3), 1.0)
	var parts: Array = recipe["parts"]
	for i in parts.size():
		var part: String = parts[i]
		var what := R.ingredient_of(part)
		var at := Vector2(COLUMN * (i + 0.5), 49)
		_food(what, at)
		if R.state_of(part) == "g":
			_knife(at + Vector2(17, 5))
		elif R.state_of(part) == "b":
			_flame(at + Vector2(17, 5))
		draw_string(ThemeDB.fallback_font, Vector2(COLUMN * i, 78), R.ingredient_name(what), HORIZONTAL_ALIGNMENT_CENTER, COLUMN, 12, PAPER_INK)


func _food(what: String, at: Vector2) -> void:
	match what:
		"tomate":
			_ball(at, Vector2(13, 12), Color(0.9, 0.22, 0.16))
			draw_circle(at + Vector2(-4, -4), 2.6, Color(1, 0.7, 0.6))
			for a: float in [-0.5, 0.0, 0.5]:
				draw_line(at + Vector2(0, -10), at + Vector2(0, -10) + Vector2(a * 14, 3), Color(0.24, 0.55, 0.18), 3.0)
		"salat":
			for a in 6:
				_ball(at + Vector2.from_angle(TAU * a / 6.0) * 6.5, Vector2(7.5, 7), Color(0.36, 0.7, 0.24))
			_ball(at, Vector2(8, 7), Color(0.66, 0.9, 0.42), false)
		"brot":
			_ball(at, Vector2(16, 11), Color(0.88, 0.6, 0.3))
			for x in 3:
				draw_circle(at + Vector2(x * 7 - 7, -4 - (x % 2) * 2), 1.5, Color(1, 0.94, 0.78))
		"kaese":
			var wedge := PackedVector2Array([at + Vector2(-15, 4), at + Vector2(12, -10), at + Vector2(15, 4)])
			var side := PackedVector2Array([at + Vector2(-15, 4), at + Vector2(15, 4), at + Vector2(15, 12), at + Vector2(-15, 12)])
			draw_colored_polygon(wedge, Color(1.0, 0.88, 0.42))
			draw_colored_polygon(side, Color(0.98, 0.74, 0.18))
			draw_circle(at + Vector2(-5, 8), 2.4, Color(0.82, 0.55, 0.08))
			draw_circle(at + Vector2(7, 7), 2.0, Color(0.82, 0.55, 0.08))
			draw_polyline(PackedVector2Array([side[3], side[0], wedge[1], wedge[2], side[2], side[3]]), PAPER_INK, 1.5)
		_:
			_ball(at + Vector2(0, 2), Vector2(16, 9), Color(0.46, 0.25, 0.14))
			_ball(at + Vector2(0, -1), Vector2(14, 6.5), Color(0.64, 0.37, 0.2), false)


func _ball(at: Vector2, radius: Vector2, color: Color, edge := true) -> void:
	var points := PackedVector2Array()
	for i in 20:
		points.append(at + Vector2.from_angle(TAU * i / 20.0) * radius)
	draw_colored_polygon(points, color)
	if edge:
		points.append(points[0])
		draw_polyline(points, PAPER_INK, 1.5)


func _knife(at: Vector2) -> void:
	draw_circle(at, 9, Color.WHITE)
	draw_arc(at, 9, 0, TAU, 20, PAPER_INK, 1.5)
	draw_colored_polygon(PackedVector2Array([at + Vector2(-1, 1), at + Vector2(5, -6), at + Vector2(3, 1.5), at + Vector2(1, 3)]), Color(0.45, 0.55, 0.68))
	draw_line(at + Vector2(-0.5, 1.5), at + Vector2(-5, 6), Color(0.7, 0.2, 0.18), 3.0)


func _flame(at: Vector2) -> void:
	draw_circle(at, 9, Color.WHITE)
	draw_arc(at, 9, 0, TAU, 20, PAPER_INK, 1.5)
	draw_colored_polygon(PackedVector2Array([at + Vector2(0, -7), at + Vector2(4.5, 0), at + Vector2(3, 5), at + Vector2(-3, 5), at + Vector2(-4.5, 0)]), Color(1.0, 0.42, 0.1))
	draw_colored_polygon(PackedVector2Array([at + Vector2(0, -1), at + Vector2(2, 3), at + Vector2(0, 5), at + Vector2(-2, 3)]), Color(1.0, 0.85, 0.3))
