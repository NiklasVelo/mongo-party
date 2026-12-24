extends "res://minigames/shared/hud_kit.gd".Widget
## Tafel oben links in „Schleuder-Mongos“: Karte und Level, Punkte, übrige Schüsse als Kugeln und die Pokale
## des Levels (golden = geholt), darunter der Bonus für übrige Schüsse.

const HudKit := preload("res://minigames/shared/hud_kit.gd")

var _data: Array = [] # [Überschrift, Punkte, Schüsse, Schüsse gesamt, Pokale geholt, Pokale gesamt, Bonus]
var _flash := 0.0


func _init() -> void:
	super()
	size = Vector2(300, 142)


func show_state(data: Array) -> void:
	if data == _data:
		return
	if not _data.is_empty() and data[4] > _data[4]:
		_flash = 1.0
	_data = data
	touch()


func _tick(delta: float) -> bool:
	if _flash <= 0.0:
		return false
	_flash = maxf(0.0, _flash - delta * 1.6)
	return true


func _draw() -> void:
	if _data.is_empty():
		return
	var gold := PartyTheme.GOLD
	draw_style_box(HudKit.Draw.panel(HudKit.PANEL_BORDER.lerp(gold, _flash)), Rect2(Vector2.ZERO, size))
	HudKit.Draw.title(self, Vector2(14, 27), _data[0], 19, gold, size.x - 28)
	HudKit.Draw.title(self, Vector2(14, 69), str(_data[1]), 36, Color.WHITE)
	for i: int in _data[3]:
		var at := Vector2(size.x - 24 - (int(_data[3]) - 1 - i) * 27.0, 56)
		draw_circle(at, 11.0, PartyTheme.INK)
		draw_circle(at, 9.0, Color(1.0, 0.45, 0.35) if i < _data[2] else Color(1, 1, 1, 0.13))
		if i < _data[2]:
			draw_circle(at - Vector2(3, 3), 2.6, Color(1.0, 0.85, 0.8))
	var gap := minf(26.0, (size.x - 40.0) / maxf(1.0, _data[5]))
	for i: int in _data[5]:
		_cup(Vector2(26 + i * gap, 95), gold.lerp(Color.WHITE, _flash) if i < _data[4] else Color(1, 1, 1, 0.2))
	HudKit.Draw.text(self, Vector2(14, 129), Loc.t("Alle Pokale: +%d je übrigem Schuss") % _data[6], 14, PartyTheme.SOFT, size.x - 28)


## Kleiner Pokal um at.
func _cup(at: Vector2, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([at + Vector2(-7, -9), at + Vector2(7, -9), at + Vector2(3, 2), at + Vector2(-3, 2)]), color)
	draw_rect(Rect2(at + Vector2(-1.5, 2), Vector2(3, 4)), color)
	draw_rect(Rect2(at + Vector2(-5, 6), Vector2(10, 3)), color)
