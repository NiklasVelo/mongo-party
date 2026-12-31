extends "res://minigames/shared/hud_kit.gd".Widget
## Tippzettel der Zuschauerbank: je Kampf eine Zeile mit beiden Kämpfern, Klick oder links/rechts tippt. Nach dem
## Tippen schrumpft er auf die eigenen Tipps mit Haken oder Kreuz.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const WIDTH := 620.0
const ROW := 50.0
const HEAD := 48.0
const FOOT := 28.0
const SMALL_WIDTH := 330.0
const SMALL_ROW := 28.0

signal picked(fight: int, winner: int)

var is_open := false
## Zeilen: { "ids": [a, b], "names", "heroes", "colors", "pick": id oder -1, "result": 0 offen, 1 richtig, -1 falsch, 2 zählt nicht }
var rows: Array = []
var _left := 0.0
var _total := 1.0
var _score := [0, 0]
var _hover := Vector2i(-1, -1) # Zeile, Seite
var _pop := 0.0


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func open(p_rows: Array, seconds: float) -> void:
	rows = p_rows
	is_open = true
	_left = seconds
	_total = maxf(seconds, 0.01)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = not rows.is_empty()
	_pop = 1.0
	_fit()


## Annahmeschluss: nur noch die gezählten Tipps zeigen (picks: Kampf -> Sieger).
func close(picks: Dictionary) -> void:
	if not is_open:
		return
	is_open = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in rows.size():
		rows[i]["pick"] = picks.get(i, -1)
	visible = not picks.is_empty() or _score[1] > 0
	_fit()


func set_left(seconds: float) -> void:
	_left = seconds


func set_pick(fight: int, winner: int) -> void:
	if fight >= 0 and fight < rows.size():
		rows[fight]["pick"] = winner
		touch()


func set_result(fight: int, result: int, right: int, total: int) -> void:
	_score = [right, total]
	if fight >= 0 and fight < rows.size():
		rows[fight]["result"] = result
	touch()


## Zeile, die links/rechts als Nächstes tippt: die erste ohne Tipp, sonst -1.
func next_row() -> int:
	for i in rows.size():
		if rows[i]["pick"] < 0 and rows[i]["result"] == 0:
			return i
	return -1


func _fit() -> void:
	size = Vector2(WIDTH, HEAD + rows.size() * ROW + FOOT) if is_open else Vector2(SMALL_WIDTH, 40.0 + _picked().size() * SMALL_ROW)
	touch()


func _picked() -> Array:
	return rows.filter(func(row: Dictionary) -> bool: return row["pick"] >= 0)


func _tick(delta: float) -> bool:
	_pop = maxf(0.0, _pop - delta * 4.0)
	return is_open or _pop > 0.0


func _side_rect(row: int, side: int) -> Rect2:
	var wide := (size.x - 24.0 - 44.0) / 2.0
	return Rect2(12.0 + side * (wide + 44.0), HEAD + row * ROW, wide, ROW - 6.0)


func _at(pos: Vector2) -> Vector2i:
	for i in rows.size():
		for side in 2:
			if _side_rect(i, side).has_point(pos):
				return Vector2i(i, side)
	return Vector2i(-1, -1)


func _gui_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventMouseMotion:
		_hover = _at(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var hit := _at(event.position)
		if hit.x >= 0 and rows[hit.x]["result"] == 0:
			picked.emit(hit.x, rows[hit.x]["ids"][hit.y])


func _draw() -> void:
	if is_open:
		_draw_open()
	else:
		_draw_small()


func _draw_open() -> void:
	const Draw := HudKit.Draw
	draw_style_box(Draw.panel(Color(PartyTheme.GOLD, 0.45 + 0.5 * _pop)), Rect2(Vector2.ZERO, size))
	Draw.title(self, Vector2(16, 31), Loc.t("Wer gewinnt?"), 24, PartyTheme.GOLD)
	Draw.text(self, Vector2(size.x - 216, 29), Loc.t("Dein Tipp, nur für die Ehre"), 14, PartyTheme.SOFT, 200, HORIZONTAL_ALIGNMENT_RIGHT)
	var share := clampf(_left / _total, 0.0, 1.0)
	draw_rect(Rect2(16, 40, size.x - 32, 3), Color(1, 1, 1, 0.12))
	draw_rect(Rect2(16, 40, (size.x - 32) * share, 3), PartyTheme.GOLD if share > 0.3 else HudKit.RED)
	var next := next_row()
	for i in rows.size():
		var row: Dictionary = rows[i]
		for side in 2:
			var box := _side_rect(i, side)
			var chosen: bool = row["pick"] == row["ids"][side]
			var other: bool = row["pick"] >= 0 and not chosen
			var color: Color = row["colors"][side]
			var hover := _hover == Vector2i(i, side)
			var fill := Color(color, 0.42 if chosen else (0.3 if hover else 0.14))
			var border := PartyTheme.GOLD if chosen else Color(color.lightened(0.2), 0.9 if hover or i == next else 0.35)
			draw_style_box(Draw.flat(fill, 8, border, 3 if chosen else 2), box)
			var ink := Color(1, 1, 1, 0.45 if other else 1.0)
			var align := HORIZONTAL_ALIGNMENT_LEFT if side == 0 else HORIZONTAL_ALIGNMENT_RIGHT
			Draw.title(self, box.position + Vector2(12, 21), row["names"][side], 18, color.lightened(0.45) * ink, box.size.x - 24, align)
			Draw.text(self, box.position + Vector2(12, 37), row["heroes"][side], 13, PartyTheme.SOFT * ink, box.size.x - 24, align)
			if chosen:
				Draw.symbol(self, &"check", Vector2(box.end.x - 20 if side == 0 else box.position.x + 20, box.get_center().y), 9, PartyTheme.GOLD)
		Draw.title(self, Vector2(size.x / 2.0 - 22, HEAD + i * ROW + 28), "vs", 16, PartyTheme.SOFT, 44, HORIZONTAL_ALIGNMENT_CENTER)
	Draw.text(self, Vector2(16, size.y - 10), hint(), 14, PartyTheme.SOFT, size.x - 32,
			HORIZONTAL_ALIGNMENT_CENTER)


func hint() -> String:
	return Keybinds.fill(Loc.t(PadPlay.text("Klick oder {move_left} / {move_right}"))) # loc


func _draw_small() -> void:
	const Draw := HudKit.Draw
	draw_style_box(Draw.panel(), Rect2(Vector2.ZERO, size))
	Draw.title(self, Vector2(14, 26), Loc.t("Deine Tipps"), 17, PartyTheme.GOLD)
	if _score[1] > 0:
		Draw.text(self, Vector2(size.x - 164, 25), Loc.t("%d von %d richtig") % _score, 14, PartyTheme.SOFT, 150, HORIZONTAL_ALIGNMENT_RIGHT)
	var y := 36.0
	for row: Dictionary in _picked():
		var side: int = (row["ids"] as Array).find(row["pick"])
		var result: int = row["result"]
		var symbol: StringName = [&"cross", &"dot", &"check", &"dot"][result + 1]
		var tint: Color = [HudKit.RED, PartyTheme.SOFT, HudKit.GREEN, Color(0.5, 0.48, 0.56)][result + 1]
		Draw.symbol(self, symbol, Vector2(24, y + 13), 8, tint)
		var color: Color = row["colors"][side]
		Draw.text(self, Vector2(42, y + 18), row["names"][side], 16, color.lightened(0.45), size.x - 170)
		Draw.text(self, Vector2(size.x - 124, y + 18), Loc.t("gegen %s") % row["names"][1 - side], 13, PartyTheme.SOFT, 110, HORIZONTAL_ALIGNMENT_RIGHT)
		y += SMALL_ROW
