extends CenterContainer
## Battle-Pass-Fenster (aus Hauptmenü und Lobby): oben Stufe und Mongo-Münzen, darunter immer acht
## Stufen als Karten mit ihrer Belohnung (blättern mit „Zurück“ und „Weiter“) und unter den Karten
## eine Leiste, die mit den EP wächst und beim Erreichen einer Marke die Stufe darüber freischaltet.
## Erreichte Stufen grün mit Häkchen, die nächste mit gelbem Rahmen, der Rest gedämpft. Zeigt nur an, was der Server
## führt (CosmeticProgress.get_pass()); anklicken oder kaufen kann man hier nichts.

const BattlePass := preload("res://core/battle_pass/battle_pass.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const CosmeticThumbs := preload("res://ui/cosmetic_thumbs.gd")
const TitleFont := preload("res://assets/fonts/LuckiestGuy-Regular.ttf")

const PER_PAGE := 8
const PAGES := ceili(float(BattlePass.TIERS) / PER_PAGE)
const CARD_SIZE := Vector2(140, 200)
const GAP := 8
const ROW_WIDTH := PER_PAGE * (CARD_SIZE.x + GAP) - GAP
const GREEN := Color(0.4, 0.9, 0.5)
const AMBER := Color(1.0, 0.75, 0.25)
const GOLD := Color(1.0, 0.82, 0.2)
const GRAY := Color(0.62, 0.62, 0.66)

signal closed

var _thumbs: CosmeticThumbs
var _tier_label: Label
var _coins_label: Label
var _track: Track
var _bar_label: Label
var _row: HBoxContainer
var _back: Button
var _next: Button
var _page_label: Label
## Angezeigte Seite, ab 0
var _page := 0
## Stufe -> Karte der angezeigten Seite (zum Testen)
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

	_tier_label = _label("", 22, Color.WHITE)
	box.add_child(_tier_label)

	var how := _label(("Erfahrung (EP) gibt es für jede gespielte Runde, mehr für Punkte, Siege und lange Runden, "
			+ "dazu für jede zu Ende gespielte Partie. Der Pass läuft nicht ab. Ab Stufe %d gibt jede "
			+ "weitere Stufe %d Mongo-Münzen.") % [BattlePass.TIERS, BattlePass.BONUS_COINS], 14, Color(0.8, 0.9, 1.0))
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.custom_minimum_size.x = ROW_WIDTH
	box.add_child(how)

	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", GAP)
	box.add_child(_row)
	_track = Track.new()
	box.add_child(_track)
	_bar_label = _label("", 16, Color.WHITE)
	_bar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_bar_label)

	var pages := HBoxContainer.new()
	pages.alignment = BoxContainer.ALIGNMENT_CENTER
	pages.add_theme_constant_override("separation", 16)
	box.add_child(pages)
	_back = _page_button("Zurück", -1)
	pages.add_child(_back)
	_page_label = _label("", 16, Color(0.8, 0.9, 1.0))
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_label.custom_minimum_size.x = 260
	pages.add_child(_page_label)
	_next = _page_button("Weiter", 1)
	pages.add_child(_next)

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
	# Gleich die Seite mit der nächsten Stufe zeigen, die Leiste wächst beim Öffnen bis zum Stand
	var tier := BattlePass.tier_for_xp(CosmeticProgress.get_pass()["xp"])
	_page = mini(tier, BattlePass.TIERS - 1) / PER_PAGE
	_track.value = _page * PER_PAGE
	_refresh()


func _page_button(text: String, step: int) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.x = 150
	button.pressed.connect(func() -> void: _show_page(_page + step))
	return button


func _show_page(page: int) -> void:
	_page = clampi(page, 0, PAGES - 1)
	_show_cards()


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
	_coins_label.text = "%d Mongo-Münzen" % pass_data["coins"]
	_track.grow_to(minf(tier + float(state[0]) / state[1], BattlePass.TIERS))
	_show_cards()


## Die acht Karten der Seite, dazu Leiste und Knöpfe passend.
func _show_cards() -> void:
	_thumbs.clear_queue()
	for child in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	_cards.clear()
	var tier := BattlePass.tier_for_xp(CosmeticProgress.get_pass()["xp"])
	var first := _page * PER_PAGE + 1
	var last := mini(first + PER_PAGE - 1, BattlePass.TIERS)
	for t in range(first, last + 1):
		var card := _make_card(t, t <= tier, t == tier + 1)
		_cards[t] = card
		_row.add_child(card)
	_track.first = first
	_track.count = last - first + 1
	_track.queue_redraw()
	_page_label.text = "Stufe %d bis %d (Seite %d von %d)" % [first, last, _page + 1, PAGES]
	_back.disabled = _page == 0
	_next.disabled = _page == PAGES - 1


func _make_card(tier: int, reached: bool, is_next: bool) -> PanelContainer:
	var cosmetic := BattlePass.reward_cosmetic(tier)
	var grade := cosmetic.rarity_color() if cosmetic else GOLD
	var card := PanelContainer.new()
	card.custom_minimum_size = CARD_SIZE
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.tooltip_text = cosmetic.description if cosmetic else "Mongo-Münzen (kaufen kann man damit noch nichts)"
	var back := Color(0.13, 0.33, 0.21) if reached else Color(0.25, 0.22, 0.43) if is_next else Color(0.1, 0.1, 0.13)
	var border: Color = GREEN if reached else AMBER if is_next else grade.darkened(0.55)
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
	var kind := _label(cosmetic.rarity_name() if cosmetic else "Münzen", 13, grade)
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


## Leiste unter den Karten: wächst mit den EP. Unter jeder Karte sitzt eine Marke; ist die Leiste
## dort angekommen, ist die Stufe frei. Links beginnt sie bei der letzten Stufe der Seite davor.
class Track:
	extends Control
	const THICK := 16.0
	const MARK := 15.0
	## Erste Stufe und Anzahl der Stufen auf der Seite
	var first := 1
	var count := PER_PAGE
	## Angezeigter Stand in Stufen, z. B. 12,4 (läuft weich zum Ziel)
	var value := 0.0:
		set(new_value):
			value = new_value
			queue_redraw()
	var _tween: Tween

	func _ready() -> void:
		custom_minimum_size = Vector2(ROW_WIDTH, 2.0 * MARK + 4.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func grow_to(target: float) -> void:
		if _tween:
			_tween.kill()
		_tween = create_tween()
		_tween.tween_property(self, "value", target, 0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	## Mitte der Karte dieser Stufe
	func mark_x(tier: int) -> float:
		return (tier - first) * (CARD_SIZE.x + GAP) + CARD_SIZE.x / 2.0

	## Ende der Füllung auf dieser Seite
	func fill_x() -> float:
		var last := first + count - 1
		if value >= last:
			return mark_x(last)
		if value < first:
			return maxf(value - (first - 1), 0.0) * mark_x(first)
		return mark_x(first) + (value - first) * (CARD_SIZE.x + GAP)

	func _draw() -> void:
		var middle := size.y / 2.0
		_bar(mark_x(first + count - 1), middle, Color(0.07, 0.07, 0.1))
		_bar(fill_x(), middle, GREEN.darkened(0.15))
		var font := ThemeDB.fallback_font
		for tier in range(first, first + count):
			var reached := value >= tier
			var center := Vector2(mark_x(tier), middle)
			draw_circle(center, MARK, GREEN if reached else Color(0.35, 0.35, 0.42))
			draw_circle(center, MARK - 3.0, Color(0.13, 0.33, 0.21) if reached else Color(0.1, 0.1, 0.13))
			draw_string(font, center + Vector2(-MARK, 5), str(tier), HORIZONTAL_ALIGNMENT_CENTER, 2.0 * MARK, 14,
					Color.WHITE if reached else GRAY)

	func _bar(width: float, middle: float, color: Color) -> void:
		if width > 0.0:
			draw_rect(Rect2(0, middle - THICK / 2.0, width, THICK), color)
