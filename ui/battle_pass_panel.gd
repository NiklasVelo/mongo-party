extends CenterContainer
## Battle-Pass-Fenster (aus Hauptmenü und Lobby): oben Stufe, Fortschritt bis zur nächsten und
## Mongo-Münzen, darunter alle 40 Stufen als Karten mit ihrer Belohnung. Erreichte Stufen grün
## mit Häkchen, die nächste mit gelbem Rahmen, der Rest gedämpft. Zeigt nur an, was der Server
## führt (CosmeticProgress.get_pass()); anklicken oder kaufen kann man hier nichts.

const BattlePass := preload("res://core/battle_pass/battle_pass.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const CosmeticThumbs := preload("res://ui/cosmetic_thumbs.gd")
const TitleFont := preload("res://assets/fonts/LuckiestGuy-Regular.ttf")

const COLUMNS := 8
const CARD_SIZE := Vector2(128, 150)
const GREEN := Color(0.4, 0.9, 0.5)
const AMBER := Color(1.0, 0.75, 0.25)
const GOLD := Color(1.0, 0.82, 0.2)
const GRAY := Color(0.62, 0.62, 0.66)

signal closed

var _thumbs: CosmeticThumbs
var _tier_label: Label
var _coins_label: Label
var _bar: ProgressBar
var _bar_label: Label
var _grid: GridContainer
var _scroll: ScrollContainer
## Stufe -> Karte (zum Testen und zum Hinrollen)
var _cards: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_thumbs = CosmeticThumbs.new()
	add_child(_thumbs)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.13, 0.17, 1.0)
	style.set_corner_radius_all(10)
	style.border_color = Color(1, 1, 1, 0.12)
	style.set_border_width_all(1)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	box.add_child(top)
	var title := _label("Battle Pass", 34, GOLD)
	title.add_theme_font_override("font", TitleFont)
	title.add_theme_color_override("font_outline_color", Color(0.16, 0.05, 0.3))
	title.add_theme_constant_override("outline_size", 8)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(CoinIcon.new())
	_coins_label = _label("", 22, GOLD)
	_coins_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_coins_label.tooltip_text = "Mongo-Münzen gibt es auf vielen Stufen. Kaufen kann man damit noch nichts."
	_coins_label.mouse_filter = Control.MOUSE_FILTER_PASS
	top.add_child(_coins_label)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	_tier_label = _label("", 22, Color.WHITE)
	_tier_label.custom_minimum_size.x = 260
	row.add_child(_tier_label)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 26)
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_bar)
	_bar_label = _label("", 14, Color.WHITE)
	_bar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bar_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_bar.add_child(_bar_label)
	_bar_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var how := _label(("Erfahrung (EP) gibt es für jede gespielte Runde, mehr für Punkte, Siege und lange Runden, "
			+ "dazu für jede zu Ende gespielte Partie. Der Pass läuft nicht ab. Ab Stufe %d gibt jede "
			+ "weitere Stufe %d Mongo-Münzen.") % [BattlePass.TIERS, BattlePass.BONUS_COINS], 14, Color(0.8, 0.9, 1.0))
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.custom_minimum_size.x = COLUMNS * (CARD_SIZE.x + 8.0)
	box.add_child(how)

	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(COLUMNS * (CARD_SIZE.x + 8.0) + 16.0, 2 * (CARD_SIZE.y + 8.0) + 40.0)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	_scroll.add_child(_grid)

	var bottom := HBoxContainer.new()
	box.add_child(bottom)
	if NetworkManager.get_identity().uid == "":
		bottom.add_child(_label("Gast: Fortschritt wird nicht gespeichert", 13, GRAY))
	elif not NetworkManager.has_joined():
		bottom.add_child(_label("Stand vom letzten Server. Gezählt wird auf dem Server.", 13, GRAY))
	var close := Button.new()
	close.text = "Fertig"
	close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close.pressed.connect(_close)
	bottom.add_child(close)
	close.grab_focus.call_deferred()
	CosmeticProgress.changed.connect(_refresh)
	_refresh()
	_scroll_to_current.call_deferred()


func _refresh() -> void:
	var pass_data := CosmeticProgress.get_pass()
	var xp: int = pass_data["xp"]
	var tier := BattlePass.tier_for_xp(xp)
	var state := BattlePass.progress(xp)
	if tier >= BattlePass.TIERS:
		_tier_label.text = "Stufe %d erreicht!" % BattlePass.TIERS
		if tier > BattlePass.TIERS:
			_tier_label.text += " +%d Bonus" % (tier - BattlePass.TIERS)
		_bar_label.text = "%d / %d EP bis zur nächsten Bonusstufe (+%d Münzen)" % [state[0], state[1], BattlePass.BONUS_COINS]
	else:
		_tier_label.text = "Stufe %d von %d" % [tier, BattlePass.TIERS]
		_bar_label.text = "%d / %d EP bis Stufe %d: %s" % [state[0], state[1], tier + 1, BattlePass.reward_text(tier + 1)]
	_bar.max_value = state[1]
	_bar.value = state[0]
	_coins_label.text = "%d Mongo-Münzen" % pass_data["coins"]
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_cards.clear()
	for t in range(1, BattlePass.TIERS + 1):
		var card := _make_card(t, t <= tier, t == tier + 1)
		_cards[t] = card
		_grid.add_child(card)


func _scroll_to_current() -> void:
	var tier := mini(BattlePass.tier_for_xp(CosmeticProgress.get_pass()["xp"]) + 1, BattlePass.TIERS)
	if _cards.has(tier) and is_inside_tree():
		_scroll.ensure_control_visible(_cards[tier])


func _make_card(tier: int, reached: bool, is_next: bool) -> PanelContainer:
	var cosmetic := BattlePass.reward_cosmetic(tier)
	var rarity: Array = BattlePass.RARITIES[BattlePass.rarity(cosmetic)]
	var card := PanelContainer.new()
	card.custom_minimum_size = CARD_SIZE
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.tooltip_text = cosmetic.description if cosmetic else "Mongo-Münzen (kaufen kann man damit noch nichts)"
	var back := Color(0.13, 0.33, 0.21) if reached else Color(0.25, 0.22, 0.43) if is_next else Color(0.1, 0.1, 0.13)
	var border: Color = GREEN if reached else AMBER if is_next else (rarity[1] as Color).darkened(0.55)
	var style := StyleBoxFlat.new()
	style.bg_color = back
	style.border_color = border
	style.set_border_width_all(4 if is_next else 2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(6)
	card.add_theme_stylebox_override("panel", style)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 1)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(lines)
	var head := _label("Stufe %d" % tier, 14, GREEN if reached else AMBER if is_next else GRAY)
	lines.add_child(head)
	if cosmetic:
		var picture := TextureRect.new()
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.add_child(picture)
		_thumbs.fill(picture, cosmetic, false, cosmetic.slot)
	else:
		var coin := CoinIcon.new()
		coin.big = true
		coin.size_flags_vertical = Control.SIZE_EXPAND_FILL
		coin.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		lines.add_child(coin)
	var name_label := _label(BattlePass.reward_text(tier), 13, Color.WHITE if reached or is_next else Color(0.85, 0.85, 0.9))
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.custom_minimum_size.x = CARD_SIZE.x - 12.0
	lines.add_child(name_label)
	var kind := _label(rarity[0] if cosmetic else "Münzen", 12, rarity[1] if cosmetic else GOLD)
	lines.add_child(kind)
	if reached:
		var badge := Check.new()
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.custom_minimum_size = Vector2(22, 22)
		badge.size_flags_horizontal = Control.SIZE_SHRINK_END
		badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		card.add_child(badge)
	if not reached and not is_next:
		lines.modulate = Color(1, 1, 1, 0.75)
	return card


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Abdunkeln (gezeichnet statt als Kind, damit es jeder Fenstergröße folgt).
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.7))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	closed.emit()
	queue_free()


## Mongo-Münze, gezeichnet (die Schrift des Spiels kennt kein Münzzeichen).
class CoinIcon:
	extends Control
	var big := false

	func _ready() -> void:
		custom_minimum_size = Vector2(56, 56) if big else Vector2(30, 30)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var radius := minf(size.x, size.y) / 2.0 - 1.0
		var center := size / 2.0
		draw_circle(center, radius, Color(0.75, 0.5, 0.08))
		draw_circle(center, radius * 0.82, Color(1.0, 0.8, 0.2))
		var font := ThemeDB.fallback_font
		var font_size := int(radius * 1.1)
		var text_size := font.get_string_size("M", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		draw_string(font, center + Vector2(-text_size.x / 2.0, text_size.y * 0.32), "M",
				HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.55, 0.33, 0.02))


## Häkchen für erreichte Stufen.
class Check:
	extends Control

	func _draw() -> void:
		draw_circle(Vector2(11, 11), 11.0, GREEN)
		draw_polyline(PackedVector2Array([Vector2(5.5, 11.5), Vector2(9.5, 15.5), Vector2(16.5, 7)]),
				Color(0.04, 0.18, 0.08), 3.0, true)
