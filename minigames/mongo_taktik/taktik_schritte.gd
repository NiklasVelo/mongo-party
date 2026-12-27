extends Control
## Führung für Neulinge in Mongo-Taktik: Leiste oben im Bild mit drei Schritten zum Abhaken (kaufen, aufs Brett, „Bereit“).
## Zeigt nur an; was gerade dran ist, entscheidet mongo_taktik.gd (_update_guide).

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const SIZE := Vector2(740, 52)
const TEXTS := ["Helden kaufen: %d/%d", "Aufs Brett ziehen: %d/%d", "Bereit"] # loc

var _bought := 0
var _placed := 0
var _wanted := 0
var _done: Array[bool] = [false, false, false]


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -SIZE.x / 2.0
	offset_right = SIZE.x / 2.0
	offset_top = 62.0
	offset_bottom = 62.0 + SIZE.y
	visible = false


## bought, placed: Helden gekauft und auf dem Brett, wanted: so viele dürfen darauf.
func show_steps(bought: int, placed: int, wanted: int, done: Array[bool]) -> void:
	if bought != _bought or placed != _placed or wanted != _wanted or done != _done or not visible:
		_bought = bought
		_placed = placed
		_wanted = wanted
		_done = done.duplicate()
		queue_redraw()
	visible = true


## Der Schritt, der gerade dran ist (0 bis 2).
func current() -> int:
	return maxi(0, _done.find(false))


func _draw() -> void:
	draw_style_box(HudKit.Draw.panel(PartyTheme.GOLD, Color(PartyTheme.NIGHT, 0.92), 3), Rect2(Vector2.ZERO, SIZE))
	var x := 16.0
	for i in 3:
		var width: float = [266.0, 302.0, 140.0][i]
		var now := i == current()
		var color := HudKit.GREEN if _done[i] else (PartyTheme.GOLD if now else Color(1, 1, 1, 0.45))
		var middle := Vector2(x + 15, SIZE.y / 2.0)
		if _done[i]:
			HudKit.Draw.symbol(self, &"check", middle, 12.0, color)
		else:
			draw_circle(middle, 15.0, color)
			HudKit.Draw.title(self, middle + Vector2(-15, 8), str(i + 1), 20, Color.WHITE, 30, HORIZONTAL_ALIGNMENT_CENTER)
		var text := Loc.t(TEXTS[i])
		HudKit.Draw.title(self, Vector2(x + 40, SIZE.y / 2.0 + 7), text % [[_bought, _placed][i], _wanted] if i < 2 else text, 20, color, width - 44)
		x += width
