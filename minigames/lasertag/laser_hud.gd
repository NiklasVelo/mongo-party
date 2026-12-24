extends RefCounted
## Anzeigen von Lasertag im Stil von PartyTheme: Leben als Herzen, Energiezellen mit Ladebalken und ein gezeichnetes
## Fadenkreuz, das bei eigenen Treffern kurz aufleuchtet.

const HudKit := preload("res://minigames/shared/hud_kit.gd")


class Lives extends HudKit.Widget:
	var _left := 3
	var _most := 3
	var _beat := 0.0

	func set_lives(left: int, most: int) -> void:
		if left == _left and most == _most:
			return
		if left < _left:
			_beat = 1.0
		_left = left
		_most = most
		size = Vector2(28 + most * 40, 52)
		touch()

	func _init() -> void:
		super()
		size = Vector2(148, 52)

	func _tick(delta: float) -> bool:
		if _beat <= 0.0:
			return false
		_beat = maxf(0.0, _beat - delta * 2.0)
		return true

	func _draw() -> void:
		draw_style_box(HudKit.Draw.panel(HudKit.RED if _left <= 1 and _most > 1 else HudKit.PANEL_BORDER), Rect2(Vector2.ZERO, size))
		for i in _most:
			var full := i < _left
			HudKit.Draw.symbol(self, &"heart", Vector2(34 + i * 40, 26), 14.0 + (4.0 * _beat if i == _left else 0.0),
					Color(1.0, 0.3, 0.45) if full else Color(0.32, 0.24, 0.42).lerp(Color.WHITE, _beat if i == _left else 0.0))


class Cells extends HudKit.Widget:
	var color := Color.CYAN
	var _shots := 0
	var _most := 15
	var _reload := 0.0 # 0 = lädt nicht, sonst Fortschritt bis 1

	func _init() -> void:
		super()
		size = Vector2(272, 52)

	func set_cells(shots: int, most: int, reload: float) -> void:
		if shots == _shots and most == _most and reload == _reload:
			return
		_shots = shots
		_most = most
		_reload = reload
		touch()

	func _draw() -> void:
		draw_style_box(HudKit.Draw.panel(HudKit.RED if _shots <= 3 and _reload <= 0.0 else HudKit.PANEL_BORDER), Rect2(Vector2.ZERO, size))
		HudKit.Draw.symbol(self, &"bolt", Vector2(22, 26), 14.0, PartyTheme.GOLD)
		var step := 220.0 / _most
		if _reload > 0.0:
			draw_rect(Rect2(40, 12, 220, 28), Color(PartyTheme.INK, 0.7))
			draw_rect(Rect2(40, 12, 220.0 * _reload, 28), Color(PartyTheme.GOLD, 0.85))
			HudKit.Draw.title(self, Vector2(40, 33), Loc.t("Lädt"), 18, Color.WHITE, 220, HORIZONTAL_ALIGNMENT_CENTER)
			return
		var tint := HudKit.RED if _shots <= 3 else color.lightened(0.15)
		for i in _most:
			var rect := Rect2(40 + i * step, 12, step - 3.0, 28)
			draw_rect(rect, tint if i < _shots else Color(0.3, 0.24, 0.42, 0.8))
			if i < _shots:
				draw_rect(Rect2(rect.position, Vector2(rect.size.x, 6)), Color(1, 1, 1, 0.35))


class Cross extends HudKit.Widget:
	var _hit := 0.0
	var _kill := false
	var _spread := 0.0

	func _init() -> void:
		super()
		size = Vector2(60, 60)

	## Eigener Treffer; kill = ausgeschaltet.
	func hit(kill: bool) -> void:
		_hit = 1.0
		_kill = kill
		touch()

	func shot() -> void:
		_spread = 1.0
		touch()

	func _tick(delta: float) -> bool:
		if _hit <= 0.0 and _spread <= 0.0:
			return false
		_hit = maxf(0.0, _hit - delta * 3.5)
		_spread = maxf(0.0, _spread - delta * 7.0)
		return true

	func _draw() -> void:
		var middle := size / 2.0
		for i in 4:
			var way := Vector2.RIGHT.rotated(PI / 2.0 * i)
			var from := middle + way * (6.0 + 5.0 * _spread)
			draw_line(from - way, from + way * 9.0, PartyTheme.INK, 5.0)
			draw_line(from, from + way * 8.0, Color.WHITE, 2.0)
		draw_circle(middle, 2.6, PartyTheme.INK)
		draw_circle(middle, 1.5, Color.WHITE)
		if _hit > 0.0:
			var tint := Color(HudKit.RED if _kill else PartyTheme.GOLD, _hit)
			for i in 4:
				var way := Vector2.RIGHT.rotated(PI / 4.0 + PI / 2.0 * i)
				draw_line(middle + way * 11.0, middle + way * (22.0 + (6.0 if _kill else 0.0)), tint, 4.0)
