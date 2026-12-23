extends RefCounted
## Anzeigen der Mongo-Panzer: Leiste oben mit einem Feld je Spieler oder Team (Punkte, wer noch fährt) um die Uhr
## herum und unten rechts der Vorrat an Geschossen und Minen. Alles schmal, damit nichts auf dem Spielfeld liegt.

const HudKit := preload("res://minigames/shared/hud_kit.gd")


class Tiles extends HudKit.Widget:
	const TILE := Vector2(76, 54)
	const CLOCK := 144.0 # Lücke für die Uhr in der Mitte

	var _tiles: Array = []

	## Je Feld: name, color, points, out, own, dots (Array[bool]: wer im Team noch fährt), gain (Text)
	func set_tiles(tiles: Array) -> void:
		if tiles == _tiles:
			return
		_tiles = tiles
		var most := ceili(tiles.size() / 2.0)
		size = Vector2(CLOCK + 2.0 * most * TILE.x, 74)
		touch()

	func _draw() -> void:
		var left := ceili(_tiles.size() / 2.0)
		var middle := size.x / 2.0
		for i in _tiles.size():
			var x := middle - CLOCK / 2.0 - (left - i) * TILE.x if i < left else middle + CLOCK / 2.0 + (i - left) * TILE.x
			_draw_tile(_tiles[i], Rect2(Vector2(x + 2, 0), TILE - Vector2(4, 0)))

	func _draw_tile(tile: Dictionary, rect: Rect2) -> void:
		var color: Color = tile["color"]
		var out: bool = tile["out"]
		var fill := Color(PartyTheme.NIGHT, 0.9) if out else Color(color.darkened(0.45), 0.95)
		draw_style_box(HudKit.Draw.panel(PartyTheme.GOLD if tile["own"] else Color(color, 0.35 if out else 0.9), fill, 3 if tile["own"] else 2, 10), rect)
		HudKit.Draw.text(self, rect.position + Vector2(4, 15), tile["name"], 12, Color(1, 1, 1, 0.5 if out else 1.0), rect.size.x - 8, HORIZONTAL_ALIGNMENT_CENTER)
		var points: String = str(tile["points"]) + str(tile["gain"])
		HudKit.Draw.title(self, rect.position + Vector2(0, 42), points, 24 if tile["gain"] == "" else 18, Color(1, 1, 1, 0.45 if out else 1.0), rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		if out:
			HudKit.Draw.symbol(self, &"cross", rect.position + Vector2(rect.size.x - 13, 41), 7.0, HudKit.RED)
		var dots: Array = tile["dots"]
		for k in dots.size():
			var at := rect.position + Vector2(rect.size.x / 2.0 + (k - (dots.size() - 1) / 2.0) * 10.0, 62)
			draw_circle(at, 4.5, PartyTheme.INK)
			draw_circle(at, 3.2, color.lightened(0.2) if dots[k] else Color(0.35, 0.3, 0.4))


class Ammo extends HudKit.Widget:
	var _shots := 0
	var _mines := 0
	var _max_shots := 5
	var _max_mines := 2

	func _init() -> void:
		super()
		size = Vector2(236, 48)

	func set_ammo(shots: int, max_shots: int, mines: int, max_mines: int) -> void:
		if shots == _shots and mines == _mines and max_shots == _max_shots and max_mines == _max_mines:
			return
		_shots = shots
		_mines = mines
		_max_shots = max_shots
		_max_mines = max_mines
		touch()

	func _draw() -> void:
		draw_style_box(HudKit.Draw.panel(), Rect2(Vector2.ZERO, size))
		for i in _max_shots: # Granaten
			var at := Vector2(20 + i * 22, 24)
			var full := i < _shots
			var body := Color(1.0, 0.72, 0.25) if full else Color(0.3, 0.24, 0.38)
			draw_colored_polygon(PackedVector2Array([at + Vector2(-6, 13), at + Vector2(-6, -4), at + Vector2(0, -14), at + Vector2(6, -4), at + Vector2(6, 13)]), body)
			draw_rect(Rect2(at + Vector2(-6, 6), Vector2(12, 4)), body.darkened(0.4))
		draw_line(Vector2(137, 9), Vector2(137, 39), Color(1, 1, 1, 0.2), 2.0)
		for i in _max_mines:
			var full := i < _mines
			HudKit.Draw.symbol(self, &"bomb", Vector2(164 + i * 40, 25), 15.0, Color(0.95, 0.42, 0.32) if full else Color(0.3, 0.24, 0.38))
