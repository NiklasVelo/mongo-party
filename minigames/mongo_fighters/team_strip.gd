extends "res://minigames/shared/hud_kit.gd".Widget
## Schild eines Teams im Staffelkampf: Teamname, Punkte, wie lange der Kämpfer noch drin bleibt und wer danach kommt.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const SIZE := Vector2(310, 86)

var _side := 0
var _state: Array = []


func _init(side: int) -> void:
	super()
	_side = side
	size = SIZE
	visible = false


## shift: Anteil des Einsatzes, der noch übrig ist, -1 = keine Ablösung. next: Namen der Nächsten.
func set_state(team: String, color: Color, points: int, shift: float, next: Array, own: bool) -> void:
	visible = true
	var state := [team, color, points, snappedf(shift, 0.01), next, own]
	if state != _state:
		_state = state
		touch()


func _draw() -> void:
	if _state.is_empty():
		return
	const Draw := HudKit.Draw
	var color: Color = _state[1]
	draw_style_box(Draw.panel(PartyTheme.GOLD if _state[5] else Color(color, 0.8)), Rect2(Vector2.ZERO, size))
	var align := HORIZONTAL_ALIGNMENT_LEFT if _side == 0 else HORIZONTAL_ALIGNMENT_RIGHT
	var points := str(_state[2])
	Draw.title(self, Vector2(14 if _side == 0 else 104, 29), Draw.fit(_state[0], PartyTheme.TitleFont, 19, 192), 19, color.lightened(0.25), 192, align)
	Draw.title(self, Vector2(size.x - 104 if _side == 0 else 14.0, 32), points, 28, Color.WHITE, 90,
			HORIZONTAL_ALIGNMENT_RIGHT if _side == 0 else HORIZONTAL_ALIGNMENT_LEFT)
	var bar := Rect2(14, 42, size.x - 28, 6)
	draw_rect(bar, Color(1, 1, 1, 0.12))
	if _state[3] >= 0.0:
		var wide: float = bar.size.x * _state[3]
		draw_rect(Rect2(bar.position + Vector2(0.0 if _side == 0 else bar.size.x - wide, 0), Vector2(wide, 6)), color if _state[3] > 0.25 else PartyTheme.GOLD)
	var next: Array = _state[4]
	var text := Loc.t("Kämpft allein")
	if not next.is_empty():
		text = Loc.t("Danach: %s") % next[0]
		if next.size() > 1:
			text = Loc.t("Danach: %s, dann %s") % [next[0], next[1]]
	Draw.text(self, Vector2(14, 70), Draw.fit(text, ThemeDB.fallback_font, 15, size.x - 28), 15, PartyTheme.SOFT, size.x - 28, align)
