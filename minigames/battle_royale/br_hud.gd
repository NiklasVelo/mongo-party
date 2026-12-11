extends Control
## Anzeige der eigenen Waffen: fünf Plätze, Leben und Schild, Fadenkreuz, Munition, Fortschritt
## beim Nachladen/Heilen, Treffer. Zeichnet nur, was br_combat.gd hier einträgt.

const Rules := preload("res://minigames/battle_royale/br_rules.gd")

const SLOT := Vector2(96, 60)
const GAP := 6.0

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
var prompt := ""
var prompt_color := Color.WHITE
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


func show_hit(amount: float) -> void:
	_hit_time = 0.5
	_hit_text = str(roundi(amount))


func show_hurt() -> void:
	_hurt = 1.0


func _process(delta: float) -> void:
	_hit_time = maxf(0.0, _hit_time - delta)
	_hurt = maxf(0.0, _hurt - delta * 2.5)
	queue_redraw()


func _draw() -> void:
	if _hurt > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.9, 0.05, 0.05, 0.22 * _hurt))
	_draw_team()
	var c := size / 2.0
	if down_part >= 0.0:
		var bar := Rect2(c + Vector2(-160, 90), Vector2(320, 16))
		draw_rect(bar.grow(3.0), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(down_part, 0.0, 1.0), bar.size.y)), down_color)
		_text(c + Vector2(-300, 80), down_text, 26, down_color.lightened(0.2), 600.0, HORIZONTAL_ALIGNMENT_CENTER)
	if not active:
		return
	if crosshair:
		for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(c + d * 6.0, c + d * 14.0, Color(0, 0, 0, 0.7), 4.0)
			draw_line(c + d * 6.0, c + d * 14.0, Color.WHITE, 2.0)
	if _hit_time > 0.0:
		for d: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			draw_line(c + d * 7.0, c + d * 15.0, Color(1, 0.35, 0.25), 3.0)
		_text(c + Vector2(24, -14), _hit_text, 24, Color(1.0, 0.85, 0.4))
	if progress >= 0.0:
		var bar := Rect2(c + Vector2(-110, 60), Vector2(220, 12))
		draw_rect(bar.grow(3.0), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(progress, 0.0, 1.0), bar.size.y)), Color(1.0, 0.9, 0.5))
		_text(c + Vector2(-110, 52), progress_text, 18, Color.WHITE)
	if prompt != "":
		_text(c + Vector2(-200, 110), prompt, 24, prompt_color, 400.0, HORIZONTAL_ALIGNMENT_CENTER)
	_draw_inventory()


func _draw_inventory() -> void:
	var width := SLOT.x * Rules.SLOTS + GAP * (Rules.SLOTS - 1)
	var start := size - Vector2(width + 16.0, SLOT.y + 16.0)
	for i in mini(slots.size(), Rules.SLOTS):
		var item: Dictionary = slots[i]
		var rect := Rect2(start + Vector2(i * (SLOT.x + GAP), -8.0 if i == selected else 0.0), SLOT)
		var color := Color(0.35, 0.37, 0.4) if item.is_empty() else Rules.color(item)
		draw_rect(rect, Color(0, 0, 0, 0.55))
		if not item.is_empty():
			draw_rect(rect, Color(color, 0.4))
		draw_rect(rect, Color.WHITE if i == selected else color, false, 4.0 if i == selected else 2.0)
		draw_rect(Rect2(rect.position + Vector2(0, SLOT.y - 6.0), Vector2(SLOT.x, 6.0)), color)
		_text(rect.position + Vector2(5, 16), str(i + 1), 13, Color(1, 1, 1, 0.8))
		if item.is_empty():
			continue
		var weapon := Rules.is_weapon(item)
		var title: String = Rules.WEAPONS[item["kind"]]["name"] if weapon else Rules.ITEMS[item["kind"]]["name"]
		_text(rect.position + Vector2(2, 34), title, 12, Color.WHITE, SLOT.x - 4.0, HORIZONTAL_ALIGNMENT_CENTER)
		var amount := "x%d" % item["count"]
		if weapon:
			amount = "%d / %s" % [item["ammo"], "∞" if item["reserve"] < 0 else str(item["reserve"])]
		_text(rect.position + Vector2(2, 50), amount, 13, Color.WHITE, SLOT.x - 4.0, HORIZONTAL_ALIGNMENT_CENTER)
	# Leben und Schild darüber, mit dem Namen des gewählten Gegenstands
	var y := start.y - 22.0
	_bar(Rect2(start.x, y, width, 14), health / Rules.MAX_HEALTH, Color(0.3, 0.85, 0.35), ceili(health))
	_bar(Rect2(start.x, y - 18, width, 14), shield / Rules.MAX_SHIELD, Color(0.3, 0.6, 1.0), ceili(shield))
	var chosen: Dictionary = slots[selected] if selected < slots.size() else {}
	if not chosen.is_empty():
		_text(Vector2(start.x, y - 28), Rules.label(chosen), 20, Rules.color(chosen).lightened(0.2))
	_text(Vector2(start.x, y - 28), "Abschüsse: %d" % kills, 18, Color.WHITE, width, HORIZONTAL_ALIGNMENT_RIGHT)


## Links unten: je Mitspieler Name, Leben und Schild.
func _draw_team() -> void:
	for i in team.size():
		var mate: Dictionary = team[i]
		var at := Vector2(20, size.y - 62.0 - 52.0 * (team.size() - 1 - i))
		draw_rect(Rect2(at, Vector2(200, 46)), Color(0, 0, 0, 0.45))
		draw_rect(Rect2(at, Vector2(6, 46)), mate["color"])
		_text(at + Vector2(14, 17), mate["name"], 16, (mate["color"] as Color).lightened(0.4), 180.0)
		if mate["state"] != "":
			_text(at + Vector2(14, 38), mate["state"], 16, Color(1.0, 0.5, 0.4))
			continue
		_bar(Rect2(at + Vector2(14, 24), Vector2(178, 5)), mate["shield"] / Rules.MAX_SHIELD, Color(0.3, 0.6, 1.0))
		_bar(Rect2(at + Vector2(14, 31), Vector2(178, 10)), mate["health"] / Rules.MAX_HEALTH, Color(0.3, 0.85, 0.35))


func _bar(rect: Rect2, part: float, color: Color, value := -1) -> void:
	draw_rect(rect, Color(0, 0, 0, 0.55))
	draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(part, 0.0, 1.0), rect.size.y)), color)
	if value >= 0:
		_text(rect.position + Vector2(6, 12), str(value), 13, Color.WHITE)


func _text(pos: Vector2, text: String, font_size: int, color: Color, width := -1.0,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := get_theme_default_font()
	draw_string_outline(font, pos, text, align, width, font_size, 5, Color(0, 0, 0, color.a))
	draw_string(font, pos, text, align, width, font_size, color)
