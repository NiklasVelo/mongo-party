extends "res://minigames/shared/hud_kit.gd".Widget
## Oben in der Mitte: wie viele noch dabei sind und wann die Zone schrumpft, mit ablaufendem Balken. Rot, solange sie schrumpft.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Draw := HudKit.Draw
const WAIT := Color(0.95, 0.95, 1.0)
const SHRINK := Color(1.0, 0.42, 0.26)

var _left := "" # „12 übrig“
var _zone := ""
var _part := 0.0
var _shrinking := false
var _pulse := 0.0


func _init() -> void:
	super()
	size = Vector2(420, 44)
	add_to_group(HudKit.TOP_GROUP)


## left: wer noch dabei ist; zone: Text zur Zone ("" = keine mehr); part: Rest 0..1.
func show_state(left: String, zone: String, part: float, shrinking: bool) -> void:
	if left == _left and zone == _zone and absf(part - _part) < 0.004 and shrinking == _shrinking:
		return
	_left = left
	_zone = zone
	_part = part
	_shrinking = shrinking
	var wide := _wide(_left, 20) + 62.0 + (_wide(_zone, 18) + 52.0 if _zone != "" else 0.0)
	size = Vector2(maxf(140.0, wide), 44)
	touch()


func text() -> String:
	return "%s · %s" % [_left, _zone]


static func _wide(what: String, font_size: int) -> float:
	return PartyTheme.TitleFont.get_string_size(what, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


func _tick(delta: float) -> bool:
	_pulse += delta
	return _shrinking


func _draw() -> void:
	var tone := SHRINK if _shrinking else WAIT
	draw_style_box(Draw.panel(Color(tone, 0.55 + 0.35 * sin(_pulse * 5.0)) if _shrinking else HudKit.PANEL_BORDER), Rect2(Vector2.ZERO, size))
	# Figur
	draw_circle(Vector2(24, 15), 6.0, PartyTheme.GOLD)
	draw_style_box(Draw.flat(PartyTheme.GOLD, 4), Rect2(15.5, 23, 17, 12))
	Draw.title(self, Vector2(42, 29), _left, 20, Color.WHITE)
	if _zone == "":
		return
	var x := _wide(_left, 20) + 60.0
	draw_line(Vector2(x, 9), Vector2(x, 35), Color(1, 1, 1, 0.2), 2.0)
	draw_arc(Vector2(x + 22, 20), 8.0, 0.0, TAU, 24, tone, 3.0, true)
	draw_arc(Vector2(x + 22, 20), 3.0, 0.0, TAU, 16, Color(tone, 0.8), 2.0, true)
	Draw.title(self, Vector2(x + 38, 27), _zone, 18, tone)
	var bar := Rect2(x + 14, 35, size.x - x - 26, 4)
	draw_style_box(Draw.flat(Color(0, 0, 0, 0.5), 2), bar)
	bar.size.x = maxf(2.0, bar.size.x * clampf(_part, 0.0, 1.0))
	draw_style_box(Draw.flat(tone, 2), bar)
