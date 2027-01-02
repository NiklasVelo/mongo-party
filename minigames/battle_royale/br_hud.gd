extends Control
## Anzeige der eigenen Waffen: fünf Plätze, Leben und Schild, Fadenkreuz, Munition, Fortschritt
## beim Nachladen/Heilen, Treffer. Zeichnet nur, was br_combat.gd hier einträgt.

const MenuPad := preload("res://ui/menu_pad.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const Rules := preload("res://minigames/battle_royale/br_rules.gd")
const BrIcons := preload("res://minigames/battle_royale/br_icons.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Draw := HudKit.Draw

const SLOT := Vector2(92, 60)
const GAP := 6.0
const HEALTH := Color(0.42, 0.92, 0.42)
const HEALTH_LOW := Color(1.0, 0.36, 0.28)
const SHIELD := Color(0.35, 0.68, 1.0)
const PANEL := Color(0.07, 0.05, 0.12, 0.72)

var active := false
var slots: Array = []
var selected := 0
var health := Rules.MAX_HEALTH
var shield := 0.0
var kills := 0
## 0..1, -1 = nichts läuft
var progress := -1.0
var progress_text := ""
var crosshair := false
## Lücke im Fadenkreuz: so breit streut die Waffe ungefähr
var crosshair_gap := 6.0
## So weit rücken Fortschritt und Hinweis nach oben (das offene Inventar liegt sonst darüber).
var lift := 0.0
var prompt := ""
var prompt_color := Color.WHITE
## Kleine Zeile darunter: wie man benutzt, was man in der Hand hat
var hint := ""
## Eigene Figur am Boden: Balken 0..1, -1 = steht
var down_part := -1.0
var down_text := ""
var down_color := Color.WHITE
## Mitspieler: [{ "name", "color", "health", "shield", "state" (Text statt der Balken, sonst "") }]
var team: Array = []

var _hit_time := 0.0
var _hit_text := ""
var _hurt := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func show_hit(amount: float) -> void:
	_hit_time = 0.5
	_hit_text = str(roundi(amount))


func show_hurt() -> void:
	_hurt = 1.0


func _process(delta: float) -> void:
	_hit_time = maxf(0.0, _hit_time - delta)
	_hurt = maxf(0.0, _hurt - delta * 2.5)
	_gap = lerpf(_gap, crosshair_gap, 1.0 - exp(-14.0 * delta))
	_health_trail = maxf(health, move_toward(_health_trail, health, delta * 45.0))
	_time += delta
	queue_redraw()


var _gap := 6.0
var _health_trail := Rules.MAX_HEALTH
var _time := 0.0


func _draw() -> void:
	var c := size / 2.0
	var low := active and health < 30.0 and health > 0.0
	if _hurt > 0.0 or low:
		_edges(Color(0.95, 0.06, 0.04, maxf(0.46 * _hurt, 0.18 + 0.12 * sin(_time * 5.0) if low else 0.0)))
	_draw_team()
	if down_part >= 0.0:
		_progress(c + Vector2(0, 98), 320.0, down_part, down_color, down_text, 24)
	if not active:
		return
	if crosshair:
		for border: bool in [true, false]:
			var ink := Color(0, 0, 0, 0.65) if border else Color.WHITE
			for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				draw_line(c + d * (_gap - (1.0 if border else 0.0)), c + d * (_gap + 8.0 + (1.0 if border else 0.0)), ink, 4.5 if border else 2.0)
			draw_circle(c, 2.4 if border else 1.3, ink)
	if _hit_time > 0.0:
		var pop := 1.0 + _hit_time * 0.9
		for border: bool in [true, false]:
			for d: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				draw_line(c + d * 7.0 * pop, c + d * 15.0 * pop, Color(0, 0, 0, 0.6) if border else Color(1, 0.36, 0.24), 6.0 if border else 3.0)
		Draw.title(self, c + Vector2(24, -14.0 - (0.5 - _hit_time) * 36.0), _hit_text, 26, Color(1.0, 0.85, 0.4, minf(1.0, _hit_time * 5.0)))
	if progress >= 0.0:
		_progress(c + Vector2(0, 66 - lift), 230.0, progress, PartyTheme.GOLD, progress_text, 18)
	if prompt != "":
		_pill(c + Vector2(0, 104 - lift), prompt, 22, prompt_color)
	if hint != "":
		text(self, c + Vector2(-300, 148 - lift), hint, 18, Color(1, 1, 1, 0.9), 600.0, HORIZONTAL_ALIGNMENT_CENTER)
	_draw_inventory()


## Rötlicher Rand rundum, in der Mitte bleibt die Sicht frei.
func _edges(color: Color) -> void:
	var clear := Color(color, 0.0)
	var deep := size.y * 0.24
	var inner := Rect2(Vector2.ZERO, size).grow(-deep)
	var o := [Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]
	var n := [inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)]
	for i in 4:
		var k := (i + 1) % 4
		draw_polygon(PackedVector2Array([o[i], o[k], n[k], n[i]]), PackedColorArray([color, color, clear, clear]))


## Hinweis in einem dunklen Schild, links ein Streifen in der Farbe des Gegenstands.
func _pill(middle: Vector2, what: String, font_size: int, color: Color) -> void:
	var wide := PartyTheme.TitleFont.get_string_size(what, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 36.0
	var rect := Rect2(middle - Vector2(wide / 2.0, 18), Vector2(wide, 36))
	draw_style_box(Draw.flat(PANEL, 10, Color(color, 0.9), 2), rect)
	Draw.title(self, Vector2(rect.position.x, middle.y + font_size * 0.36), what, font_size, color.lerp(Color.WHITE, 0.25), wide, HORIZONTAL_ALIGNMENT_CENTER)


func _progress(middle: Vector2, wide: float, part: float, color: Color, what: String, font_size: int) -> void:
	var rect := Rect2(middle - Vector2(wide / 2.0, 7), Vector2(wide, 14))
	draw_style_box(Draw.flat(PANEL, 8), rect.grow(4.0))
	var fill := rect
	fill.size.x = maxf(8.0, wide * clampf(part, 0.0, 1.0))
	draw_style_box(Draw.flat(color, 6), fill)
	Draw.title(self, Vector2(middle.x - 300.0, rect.position.y - 10.0), what, font_size, color.lerp(Color.WHITE, 0.5), 600.0, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_inventory() -> void:
	var width := SLOT.x * Rules.SLOTS + GAP * (Rules.SLOTS - 1)
	var start := size - Vector2(width + 16.0, SLOT.y + 16.0)
	for i in mini(slots.size(), Rules.SLOTS):
		var raised := -8.0 if i == selected else 0.0
		draw_slot(self, Rect2(start + Vector2(i * (SLOT.x + GAP), raised), SLOT), i, slots[i], i == selected)
	_text(Vector2(start.x - 232.0, size.y - 22.0), Keybinds.fill(Loc.t(PadPlay.text("Tab: Inventar"))), 14, Color(1, 1, 1, 0.75), 220.0, HORIZONTAL_ALIGNMENT_RIGHT) # loc
	# Leben und Schild darüber, mit dem Namen des gewählten Gegenstands
	var y := start.y - 32.0
	var tone := HEALTH if health >= 30.0 else HEALTH_LOW
	draw_style_box(Draw.flat(PANEL, 9), Rect2(start.x - 4, y - 24, width + 8, 46))
	_bar(Rect2(start.x + 26, y, width - 74, 16), health / Rules.MAX_HEALTH, tone, _health_trail / Rules.MAX_HEALTH)
	_bar(Rect2(start.x + 26, y - 19, width - 74, 12), shield / Rules.MAX_SHIELD, SHIELD)
	Draw.symbol(self, &"heart", Vector2(start.x + 11, y + 8), 8.0, tone)
	Draw.symbol(self, &"shield", Vector2(start.x + 11, y - 12), 8.0, SHIELD)
	Draw.title(self, Vector2(start.x + width - 44, y + 15), str(ceili(health)), 18, tone.lerp(Color.WHITE, 0.3), 42.0, HORIZONTAL_ALIGNMENT_RIGHT)
	Draw.title(self, Vector2(start.x + width - 44, y - 7), str(ceili(shield)), 14, SHIELD.lerp(Color.WHITE, 0.3), 42.0, HORIZONTAL_ALIGNMENT_RIGHT)
	var chosen: Dictionary = slots[selected] if selected < slots.size() else {}
	if not chosen.is_empty():
		Draw.title(self, Vector2(start.x, y - 34), Rules.label(chosen), 20, Rules.color(chosen).lightened(0.25), width * 0.62)
		if Rules.is_weapon(chosen): # Munition groß, die braucht man im Gefecht
			var left := "∞" if chosen["reserve"] < 0 else str(chosen["reserve"])
			var empty: bool = chosen["ammo"] <= 0
			Draw.title(self, Vector2(start.x, y - 34), "%d / %s" % [chosen["ammo"], left], 24, HEALTH_LOW if empty else Color.WHITE, width - 70.0, HORIZONTAL_ALIGNMENT_RIGHT)
	Draw.title(self, Vector2(start.x, y - 34), str(kills), 22, Color.WHITE, width, HORIZONTAL_ALIGNMENT_RIGHT)
	_skull(Vector2(start.x + width - 42.0, y - 42.0), 9.0)


## Kleiner Totenkopf neben der Zahl der Abschüsse.
func _skull(at: Vector2, r: float) -> void:
	draw_circle(at, r + 1.5, PartyTheme.INK)
	draw_rect(Rect2(at + Vector2(-r * 0.55 - 1.5, r * 0.5), Vector2(r * 1.1 + 3.0, r * 0.75 + 1.5)), PartyTheme.INK)
	draw_circle(at, r, Color.WHITE)
	draw_rect(Rect2(at + Vector2(-r * 0.55, r * 0.5), Vector2(r * 1.1, r * 0.75)), Color.WHITE)
	for x: float in [-1.0, 1.0]:
		draw_circle(at + Vector2(x * r * 0.4, 0), r * 0.27, PartyTheme.INK)
	draw_line(at + Vector2(0, r * 0.75), at + Vector2(0, r * 1.25), PartyTheme.INK, 1.5)


## Beschriftung eines Platzes: das Messer zeigt seine Taste, die Beuteplätze 1 bis 5.
static func _slot_key(index: int) -> String:
	if index == Rules.KNIFE_SLOT:
		return Keybinds.first_label(&"melee") if MenuPad.pad() < 0 else "" # „Kreuz hoch“ passt nicht in das Kästchen
	return str(index)


## Ein Platz mit Vorschaubild, Nummer, Farbe der Stufe und Munition oder Stückzahl. Große Felder
## (Inventarfenster) zeigen dazu den Namen; ohne Bild steht er auch in kleinen.
static func draw_slot(on: Control, rect: Rect2, index: int, item: Dictionary, chosen: bool) -> void:
	var color := Color(0.35, 0.37, 0.4) if item.is_empty() else Rules.color(item)
	on.draw_style_box(Draw.flat(PANEL if item.is_empty() else PANEL.lerp(Color(color, 0.85), 0.42), 9, Color.WHITE if chosen else Color(color, 0.85), 3 if chosen else 2), rect)
	var big := rect.size.y > 80.0
	var weapon := Rules.is_weapon(item)
	var icon := BrIcons.icon(item)
	if icon:
		var room := rect.size - Vector2(6.0, 34.0 if big else 10.0)
		var drawn := icon.get_size() * minf(room.x / icon.get_width(), room.y / icon.get_height())
		on.draw_texture_rect(icon, Rect2(rect.position + Vector2((rect.size.x - drawn.x) / 2.0, 2.0), drawn), false)
	if not item.is_empty():
		on.draw_style_box(Draw.flat(color, 3), Rect2(rect.position + Vector2(8, rect.size.y - 7.0), Vector2(rect.size.x - 16.0, 4.0)))
	var key := _slot_key(index)
	if key != "":
		on.draw_style_box(Draw.flat(Color(PartyTheme.INK, 0.75), 5), Rect2(rect.position + Vector2(4, 4), Vector2(17, 17)))
		text(on, rect.position + Vector2(4, 17), key, 12, Color.WHITE if chosen else Color(1, 1, 1, 0.8), 17.0, HORIZONTAL_ALIGNMENT_CENTER)
	if item.is_empty():
		return
	if Rules.is_knife(item): # keine Munition, keine Anzahl
		if big or icon == null:
			text(on, rect.position + Vector2(2, rect.size.y - 10.0), Rules.title("knife"), 13 if big else 12, # noloc
					Color.WHITE, rect.size.x - 4.0, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var amount := "x%d" % item["count"]
	if weapon:
		amount = "%d / %s" % [item["ammo"], "∞" if item["reserve"] < 0 else str(item["reserve"])]
	var amount_at := rect.position + Vector2(2, rect.size.y - 10.0)
	if big or icon == null:
		text(on, amount_at - Vector2(0, 16), Rules.title(item["kind"]), 13 if big else 12, Color.WHITE, rect.size.x - 4.0, HORIZONTAL_ALIGNMENT_CENTER)
		text(on, amount_at, amount, 13, Color.WHITE, rect.size.x - 4.0, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		text(on, amount_at, amount, 13, Color.WHITE, rect.size.x - 7.0, HORIZONTAL_ALIGNMENT_RIGHT)


## Links unten: je Mitspieler Name, Leben und Schild.
func _draw_team() -> void:
	for i in team.size():
		var mate: Dictionary = team[i]
		var at := Vector2(20, size.y - 62.0 - 52.0 * (team.size() - 1 - i))
		draw_style_box(Draw.flat(PANEL, 9, Color(mate["color"], 0.9), 2), Rect2(at, Vector2(200, 46)))
		_text(at + Vector2(14, 17), mate["name"], 16, (mate["color"] as Color).lightened(0.4), 180.0)
		if mate["state"] != "":
			_text(at + Vector2(14, 38), mate["state"], 16, Color(1.0, 0.5, 0.4))
			continue
		_bar(Rect2(at + Vector2(14, 24), Vector2(178, 5)), mate["shield"] / Rules.MAX_SHIELD, SHIELD)
		_bar(Rect2(at + Vector2(14, 31), Vector2(178, 10)), mate["health"] / Rules.MAX_HEALTH, HEALTH)


## trail: Verlust, der hell nachläuft
func _bar(rect: Rect2, part: float, color: Color, trail := 0.0) -> void:
	draw_style_box(Draw.flat(Color(0, 0, 0, 0.55), 4), rect)
	for bar: Array in [[trail, Color(1, 1, 1, 0.75)], [part, color]]:
		var wide := rect.size.x * clampf(bar[0], 0.0, 1.0)
		if wide > 1.0:
			draw_style_box(Draw.flat(bar[1], 4), Rect2(rect.position, Vector2(wide, rect.size.y)))
	if part > 0.02:
		draw_rect(Rect2(rect.position + Vector2(3, 2), Vector2(maxf(0.0, rect.size.x * clampf(part, 0.0, 1.0) - 6.0), rect.size.y * 0.24)), Color(1, 1, 1, 0.28))


func _text(pos: Vector2, what: String, font_size: int, color: Color, width := -1.0,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	text(self, pos, what, font_size, color, width, align)


static func text(on: Control, pos: Vector2, what: String, font_size: int, color: Color, width := -1.0,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := on.get_theme_default_font()
	on.draw_string_outline(font, pos, what, align, width, font_size, 5, Color(0, 0, 0, color.a))
	on.draw_string(font, pos, what, align, width, font_size, color)
