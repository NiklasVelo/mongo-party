extends Control
## Großes Tastenbild am Start des Seifenkistenrennens für Neulinge: Die Taste zum Anschieben geht im schnellen Takt auf und ab, so wie man
## sie drücken soll. Jeder echte Druck lässt sie aufleuchten.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const SIZE := Vector2(420, 128)
const KEY_HEIGHT := 58.0
const FONT := 28
## So oft in der Sekunde geht die Taste im Bild herunter
const RATE := 5.0
const TRAVEL := 9.0

var _flash := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -SIZE.x / 2.0
	offset_right = SIZE.x / 2.0
	offset_top = 96.0
	offset_bottom = 96.0 + SIZE.y
	visible = false


func hit() -> void:
	_flash = 1.0


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta * 6.0)
	queue_redraw()


func _draw() -> void:
	var text := Keybinds.label(&"jump")
	var font := PartyTheme.TitleFont
	var width := maxf(KEY_HEIGHT + 12.0, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT).x + 56.0)
	var down := maxf(maxf(0.0, sin(Time.get_ticks_msec() / 1000.0 * TAU * RATE)), _flash)
	var left := (SIZE.x - width) / 2.0
	# Sockel, darauf die Kappe, die beim Drücken einsinkt
	draw_style_box(HudKit.Draw.flat(PartyTheme.INK, 14), Rect2(left - 4, TRAVEL - 4, width + 8, KEY_HEIGHT + 16))
	draw_style_box(HudKit.Draw.flat(Color(0.62, 0.6, 0.7), 12), Rect2(left, TRAVEL + 2, width, KEY_HEIGHT + 6))
	var cap := Rect2(left, down * TRAVEL, width, KEY_HEIGHT)
	draw_style_box(HudKit.Draw.flat(Color(0.97, 0.96, 1.0).lerp(PartyTheme.GOLD, down * 0.7), 12), cap)
	draw_string(font, cap.position + Vector2(0, KEY_HEIGHT / 2.0 + FONT * 0.36), text, HORIZONTAL_ALIGNMENT_CENTER, width, FONT, PartyTheme.INK)
	HudKit.Draw.title(self, Vector2(0, SIZE.y - 14.0), Loc.t("Schnell drücken!"), 28, PartyTheme.GOLD, SIZE.x, HORIZONTAL_ALIGNMENT_CENTER)
