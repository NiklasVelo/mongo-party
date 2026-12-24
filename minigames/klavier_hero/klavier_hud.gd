extends RefCounted
## Anzeigen von Klavier-Hero im Aussehen von HudKit: Notenblatt mit Titel und Fortschritt, eigene Punkte, Serienrad mit dem
## Faktor und das Urteil zum letzten Anschlag. Alles liegt neben der Notenbahn, nie darauf.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Judge := preload("res://minigames/klavier_hero/judge.gd")


## Titel, Komponist und Fortschritt als Notenzeile: Der Notenkopf läuft über die fünf Linien.
class Sheet extends HudKit.Widget:
	var title := ""
	var composer := ""
	var level := ""
	var _share := 0.0

	func _init() -> void:
		super()
		size = Vector2(540, 84)

	func _level_text() -> String:
		match level:
			"leicht": return Loc.t("leicht", "Schwierigkeit")
			"mittel": return Loc.t("mittel", "Schwierigkeit")
			"schwer": return Loc.t("schwer", "Schwierigkeit")
		return level

	func set_progress(share: float) -> void:
		if absf(share - _share) > 0.0008:
			_share = share
			touch()

	func _draw() -> void:
		draw_style_box(HudKit.Draw.panel(), Rect2(Vector2.ZERO, size))
		HudKit.Draw.title(self, Vector2(16, 31), Loc.t(title), 23, PartyTheme.GOLD, size.x - 32, HORIZONTAL_ALIGNMENT_CENTER)
		var line := composer + ("  ·  " if composer != "" and level != "" else "") + _level_text()
		HudKit.Draw.text(self, Vector2(16, 50), line, 13, PartyTheme.SOFT, size.x - 32, HORIZONTAL_ALIGNMENT_CENTER)
		var left := 22.0
		var wide := size.x - 44.0
		var x := left + wide * _share
		for k in 5:
			var y := 58.0 + k * 4.5
			draw_line(Vector2(x, y), Vector2(left + wide, y), Color(1, 1, 1, 0.22), 1.0)
			draw_line(Vector2(left, y), Vector2(x, y), PartyTheme.GOLD, 1.5)
		for end: float in [left, left + wide]:
			draw_line(Vector2(end, 57), Vector2(end, 77), Color(1, 1, 1, 0.45), 2.0)
		draw_line(Vector2(x + 6, 69), Vector2(x + 6, 52), Color.WHITE, 2.5, true)
		draw_set_transform(Vector2(x, 70), -0.35, Vector2(1.35, 1.0))
		draw_circle(Vector2.ZERO, 6.5, PartyTheme.INK)
		draw_circle(Vector2.ZERO, 5.2, Color.WHITE)
		draw_set_transform(Vector2.ZERO)


class Points extends HudKit.Widget:
	var _score := 0
	var _shown := 0.0
	var _pop := 0.0
	var _note := ""

	func _init() -> void:
		super()
		size = Vector2(250, 92)

	func set_score(score: int) -> void:
		if score != _score:
			_score = score
			_pop = 1.0

	func set_note(text: String) -> void:
		if text != _note:
			_note = text
			touch()

	func _tick(delta: float) -> bool:
		if _pop <= 0.0 and _shown == _score:
			return false
		_pop = maxf(0.0, _pop - delta * 4.0)
		_shown = lerpf(_shown, _score, 1.0 - exp(-16.0 * delta))
		if absf(_shown - _score) < 1.0:
			_shown = _score
		return true

	func _draw() -> void:
		draw_style_box(HudKit.Draw.panel(), Rect2(Vector2.ZERO, size))
		HudKit.Draw.title(self, Vector2(16, 23), Loc.t("Punkte"), 16, PartyTheme.GOLD, size.x - 32)
		HudKit.Draw.title(self, Vector2(16, 62), str(roundi(_shown)), 40 + int(_pop * 4.0), Color.WHITE.lerp(PartyTheme.GOLD, _pop), size.x - 32)
		HudKit.Draw.text(self, Vector2(16, 82), _note, 12, PartyTheme.SOFT, size.x - 28)


## Rad mit dem Faktor in der Mitte; der Bogen zeigt, wie weit es bis zur nächsten Stufe ist.
class Dial extends HudKit.Widget:
	const RADIUS := 58.0
	var _streak := 0
	var _color := Color.WHITE
	var _pop := 0.0
	var _drop := 0.0
	var _time := 0.0

	func _init() -> void:
		super()
		size = Vector2(150, 164)

	func set_streak(streak: int, color: Color) -> void:
		if streak == _streak and color == _color:
			return
		if Judge.multiplier_for(streak) > Judge.multiplier_for(_streak):
			_pop = 1.0
		elif streak < _streak and _streak >= Judge.STREAKS[0]:
			_drop = 1.0
		_streak = streak
		_color = color
		touch()

	func _tick(delta: float) -> bool:
		_time += delta
		var moving := _pop > 0.0 or _drop > 0.0 or _streak >= Judge.STREAKS[-1]
		_pop = maxf(0.0, _pop - delta * 2.0)
		_drop = maxf(0.0, _drop - delta * 2.5)
		return moving

	func _draw() -> void:
		var factor := Judge.multiplier_for(_streak)
		var middle := Vector2(size.x / 2.0 + sin(_drop * 30.0) * 6.0 * _drop, RADIUS + 8.0)
		var top := factor > Judge.STREAKS.size()
		if _pop > 0.0:
			draw_arc(middle, RADIUS + 26.0 * (1.0 - _pop), 0.0, TAU, 48, Color(_color, _pop), 6.0, true)
		draw_circle(middle, RADIUS + 3.0, Color(PartyTheme.INK, 0.9))
		draw_circle(middle, RADIUS - 11.0, Color(0.16, 0.1, 0.26).lerp(_color, 0.16 + 0.3 * _pop))
		draw_arc(middle, RADIUS - 4.0, 0.0, TAU, 56, Color(1, 1, 1, 0.13), 10.0, true)
		var from := 0 if factor == 1 else Judge.STREAKS[factor - 2]
		var share := 1.0 if top else float(_streak - from) / (Judge.STREAKS[factor - 1] - from)
		if share > 0.0:
			var glow := 0.12 + 0.12 * sin(_time * 8.0) if top else 0.0
			draw_arc(middle, RADIUS - 4.0, -PI / 2.0, -PI / 2.0 + TAU * share, 56, _color.lightened(glow), 10.0, true)
		HudKit.Draw.title(self, middle + Vector2(-RADIUS, 17), "×%d" % factor, 44 + int(_pop * 14.0), _color, RADIUS * 2.0, HORIZONTAL_ALIGNMENT_CENTER)
		HudKit.Draw.title(self, Vector2(0, size.y - 10), Loc.t("Serie %d") % _streak, 25, HudKit.RED if _drop > 0.3 else _color, size.x, HORIZONTAL_ALIGNMENT_CENTER)


## Urteil zum letzten Anschlag, rechts neben den Tasten auf Höhe der Trefferlinie.
class Verdict extends HudKit.Widget:
	var _text := ""
	var _note := ""
	var _color := Color.WHITE
	var _left := 0.0
	var _age := 0.0

	func _init() -> void:
		super()
		size = Vector2(300, 84)

	func say(text: String, color: Color, note := "") -> void:
		_text = text
		_note = note
		_color = color
		_left = 0.75
		_age = 0.0
		touch()

	func clear() -> void:
		_left = 0.0
		touch()

	func _tick(delta: float) -> bool:
		if _left <= 0.0:
			return false
		_left -= delta
		_age += delta
		return true

	func _draw() -> void:
		if _left <= 0.0:
			return
		var alpha := minf(1.0, _left * 3.5)
		var pop := 1.0 + 0.35 * maxf(0.0, 1.0 - _age * 9.0)
		draw_set_transform(Vector2(4, 40), -0.05, Vector2.ONE * pop)
		HudKit.Draw.title(self, Vector2.ZERO, Loc.t(_text), 34 if _text.length() < 12 else 25, Color(_color, alpha), size.x - 20)
		draw_set_transform(Vector2.ZERO)
		if _note != "":
			HudKit.Draw.text(self, Vector2(8, 66), _note, 18, Color(PartyTheme.SOFT, alpha), size.x - 16)
