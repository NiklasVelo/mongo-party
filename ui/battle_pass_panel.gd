extends CenterContainer
## Battle-Pass-Fenster (aus Hauptmenü und Lobby): immer acht Stufen als Karten, „Zurück“ und „Weiter“
## rollen weich zur nächsten Seite. Darunter wächst eine Leiste mit den EP. Neu erreichte Stufen
## werden hier abgeholt: Die Leiste wächst langsam bis zur Marke, Funken sprühen, die Karte leuchtet
## auf und die Belohnung schwebt groß in der Mitte, bis man klickt (ui/battle_pass_reveal.gd).
## Vergeben hat sie da schon der Server; was abgeholt ist, merkt sich CosmeticProgress.

const BattlePass := preload("res://core/battle_pass/battle_pass.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const CosmeticThumbs := preload("res://ui/cosmetic_thumbs.gd")
const CoinIcon := preload("res://ui/coin_icon.gd")
const Reveal := preload("res://ui/battle_pass_reveal.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const TitleFont := preload("res://assets/fonts/title_font.tres")

## Gruppe der Reiterleiste (hub_bar.gd)
const HUB := &"hub_bar"

const PER_PAGE := 8
static var PAGES := ceili(float(BattlePass.TIERS) / PER_PAGE)
const CARD_SIZE := Vector2(140, 200)
const GAP := 8
const ROW_WIDTH := PER_PAGE * (CARD_SIZE.x + GAP) - GAP
## Breite einer Seite beim Blättern
const PAGE_STEP := PER_PAGE * (CARD_SIZE.x + GAP)
const SCROLL_TIME := 0.5
## So lange wächst die Leiste um eine ganze Stufe
const GROW_TIME := 1.8
const LIGHT_TIME := 0.6
const GREEN := Color(0.4, 0.9, 0.5)
const AMBER := Color(1.0, 0.75, 0.25)
const GOLD := Color(1.0, 0.82, 0.2)
const GRAY := Color(0.62, 0.62, 0.66)

signal closed

## In der Reiterleiste statt als Fenster: kein Abdunkeln, kein „Fertig“. Vor add_child setzen.
var embedded := false

var _thumbs: CosmeticThumbs
var _tier_label: Label
var _track: Track
var _bar_label: Label
## Alle 40 Karten samt Leiste; wird hinter dem Ausschnitt verschoben
var _strip: Control
var _row: HBoxContainer
var _reveal: Reveal
var _scroll_tween: Tween
## Gerade wächst die Leiste oder wird etwas abgeholt
var _playing := false
## EP, nach denen Texte und Karten zuletzt gebaut wurden
var _shown_xp := -1
var _back: Button
var _next: Button
var _page_label: Label
## Angezeigte Seite, ab 0
var _page := 0
## Stufe -> Karte
var _cards: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_thumbs = CosmeticThumbs.new()
	add_child(_thumbs)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", PartyTheme.box(Color(PartyTheme.NIGHT, 1.0), Color(PartyTheme.VIOLET, 0.35), 2, 16, 18, 18))
	PartyTheme.window(panel)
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

	_tier_label = _label("", 22, Color.WHITE)
	box.add_child(_tier_label)

	var how := _label(tr("Erfahrung (EP) gibt es für jede gespielte Runde, mehr für Punkte, Siege und lange Runden, "
			+ "dazu für jede zu Ende gespielte Partie. Der Pass läuft nicht ab. Ab Stufe %d gibt jede "
			+ "weitere Stufe %d Mongo-Münzen.") % [BattlePass.TIERS, BattlePass.BONUS_COINS], 14, Color(0.8, 0.9, 1.0))
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.custom_minimum_size.x = ROW_WIDTH
	box.add_child(how)

	var window := Control.new()
	window.clip_contents = true
	window.custom_minimum_size = Vector2(ROW_WIDTH, CARD_SIZE.y + 10.0 + Track.HEIGHT)
	box.add_child(window)
	_strip = Control.new()
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.add_child(_strip)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", GAP)
	_strip.add_child(_row)
	_track = Track.new()
	_track.position.y = CARD_SIZE.y + 10.0
	_strip.add_child(_track)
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
	if Account.enabled():
		var unofficial := NetworkManager.has_joined() and PlayerProfiles.server_info_known \
				and not PlayerProfiles.server_official
		bottom.add_child(_label("Inoffizieller Server: Runden zählen hier nicht." if unofficial
				else "Gespeichert in deinem Konto. Es zählen Runden auf offiziellen Servern.", 13, GRAY))
	else:
		bottom.add_child(_label("Gast: Fortschritt wird nicht gespeichert", 13, GRAY))
	if not embedded:
		MenuPad.window(self)
		var close := Button.new()
		close.text = "Fertig"
		close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		close.pressed.connect(_close)
		bottom.add_child(close)
		close.grab_focus.call_deferred()
	CosmeticProgress.changed.connect(_refresh)
	_reveal = Reveal.new()
	add_child(_reveal)
	MenuPad.window(_reveal.stage(), _leave_reveal)
	# Die Leiste steht erst dort, wo man sie zuletzt gesehen hat, und wächst dann bis zum Stand
	var target := _bar_value(CosmeticProgress.get_pass()["xp"])
	var last_seen := CosmeticProgress.get_pass_bar_xp()
	var start := target if last_seen < 0 else minf(_bar_value(last_seen), target)
	var waiting := CosmeticProgress.unclaimed_tiers()
	if not waiting.is_empty():
		start = minf(start if last_seen >= 0 else 0.0, waiting[0] - 0.02)
		start = maxf(start, mini(waiting[0] - 1, BattlePass.TIERS))
	_track.value = start
	_jump_to(_page_of(mini(_claimed_tier() + 1, BattlePass.TIERS)))
	_refresh()


## B am Controller, während eine Belohnung schwebt: Fenster zu, der Rest wartet weiter (wie Esc).
func _leave_reveal() -> void:
	if embedded:
		get_tree().call_group(HUB, "go_back")
	else:
		_close()


func _page_button(text: String, step: int) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.x = 150
	button.pressed.connect(func() -> void: _scroll_to(_page + step))
	return button


func _page_of(tier: int) -> int:
	return clampi((tier - 1) / PER_PAGE, 0, PAGES - 1)


## Stand der Leiste in Stufen, z. B. 12,4
func _bar_value(xp: int) -> float:
	var state := BattlePass.progress(xp)
	return minf(BattlePass.tier_for_xp(xp) + float(state[0]) / state[1], BattlePass.TIERS)


## Bis zu dieser Stufe ist alles abgeholt.
func _claimed_tier() -> int:
	var waiting := CosmeticProgress.unclaimed_tiers()
	return waiting[0] - 1 if not waiting.is_empty() else int(CosmeticProgress.get_pass()["tier"])


func _jump_to(page: int) -> void:
	_set_page(page)
	_strip.position.x = -_page * PAGE_STEP


## Weich zur Seite rollen.
func _scroll_to(page: int) -> void:
	_set_page(page)
	if _scroll_tween:
		_scroll_tween.kill()
	_scroll_tween = create_tween()
	_scroll_tween.tween_property(_strip, "position:x", -_page * PAGE_STEP, SCROLL_TIME) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


func _set_page(page: int) -> void:
	_page = clampi(page, 0, PAGES - 1)
	_page_label.text = tr("Stufe %d bis %d (Seite %d von %d)") % [_page * PER_PAGE + 1,
			mini((_page + 1) * PER_PAGE, BattlePass.TIERS), _page + 1, PAGES]
	_update_buttons()


func _update_buttons() -> void:
	_back.disabled = _playing or _page == 0
	_next.disabled = _playing or _page == PAGES - 1


func _refresh() -> void:
	if _playing:
		return # der Ablauf holt sich den neuen Stand selbst
	_show_state()
	_play()


## Texte und Karten nach dem, was schon abgeholt ist.
func _show_state() -> void:
	var xp: int = CosmeticProgress.get_pass()["xp"]
	_shown_xp = xp
	var tier := _claimed_tier()
	var state := BattlePass.progress(xp)
	if tier >= BattlePass.TIERS:
		_tier_label.text = tr("Stufe %d erreicht!") % BattlePass.TIERS
		if tier > BattlePass.TIERS:
			_tier_label.text += tr(" +%d Bonus") % (tier - BattlePass.TIERS)
	else:
		_tier_label.text = tr("Stufe %d von %d") % [tier, BattlePass.TIERS]
	if not CosmeticProgress.unclaimed_tiers().is_empty():
		_bar_label.text = "Bonusstufe wird freigeschaltet ..." if tier >= BattlePass.TIERS \
				else tr("Stufe %d wird freigeschaltet ...") % (tier + 1)
	elif tier >= BattlePass.TIERS:
		_bar_label.text = tr("%d / %d EP bis zur nächsten Bonusstufe (+%d Münzen)") % [state[0], state[1], BattlePass.BONUS_COINS]
	else:
		_bar_label.text = tr("%d / %d EP bis Stufe %d: %s") % [state[0], state[1], tier + 1, BattlePass.reward_text(tier + 1)]
	_thumbs.clear_queue()
	for child in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	_cards.clear()
	for t in range(1, BattlePass.TIERS + 1):
		var card := _make_card(t, t <= tier, t == tier + 1)
		_cards[t] = card
		_row.add_child(card)


## Holt alle wartenden Stufen der Reihe nach ab, danach wächst die Leiste bis zum Stand. Alle
## Tweens und Timer hängen an diesem Fenster: Schließt man es mittendrin, hört der Ablauf einfach auf,
## und beim nächsten Öffnen geht es mit derselben Stufe weiter.
func _play() -> void:
	_playing = true
	_update_buttons()
	await _wait(0.35) # erst das Fenster zeigen (und fertig anordnen)
	var waiting := CosmeticProgress.unclaimed_tiers()
	while not waiting.is_empty():
		var tier := waiting[0]
		var mark := mini(tier, BattlePass.TIERS)
		if _page != _page_of(mark):
			_scroll_to(_page_of(mark))
			await _wait(SCROLL_TIME)
		await _grow_to(mark)
		var cosmetic := BattlePass.reward_cosmetic(tier)
		var color := cosmetic.rarity_color() if cosmetic else GOLD
		var card: Rect2 = _cards[mark].get_global_rect()
		Sfx.play("fund", -6.0)
		_reveal.burst(_tip(), GREEN, 60, 420.0)
		_reveal.light_up(card, color, LIGHT_TIME)
		await _wait(LIGHT_TIME)
		_reveal.burst(card.get_center(), color, 70, 480.0)
		_reveal.reveal("Bonusstufe!" if tier > BattlePass.TIERS else tr("Stufe %d freigeschaltet!") % tier,
				cosmetic, CosmeticProgress.tier_coins(tier), waiting.size() > 1, card,
				BattlePass.reward_coins(tier) if cosmetic else 0)
		var all: bool = await _reveal.claimed
		waiting = CosmeticProgress.unclaimed_tiers()
		CosmeticProgress.claim_tier(waiting.back() if all and not waiting.is_empty() else tier)
		CosmeticProgress.set_pass_bar_xp(BattlePass.xp_for_tier(_claimed_tier()))
		_show_state()
		waiting = CosmeticProgress.unclaimed_tiers()
	# Nach dem letzten Abholen zur Seite mit der nächsten Stufe, falls die Leiste dort weiterwächst
	var xp: int = CosmeticProgress.get_pass()["xp"]
	var target := _bar_value(xp)
	if not is_equal_approx(_track.value, target):
		var page := _page_of(mini(ceili(target), BattlePass.TIERS))
		if page != _page:
			_scroll_to(page)
			await _wait(SCROLL_TIME)
		await _grow_to(target)
	CosmeticProgress.set_pass_bar_xp(xp)
	_playing = false
	_update_buttons()
	# Während des Wachsens kam ein neuer Stand
	if CosmeticProgress.get_pass()["xp"] != xp or not CosmeticProgress.unclaimed_tiers().is_empty():
		_refresh()
	elif xp != _shown_xp:
		_show_state() # Stand kam kurz nach dem Öffnen (z. B. vom Konto-Dienst): Texte nachziehen


func _wait(seconds: float) -> void:
	var tween := create_tween()
	tween.tween_interval(seconds)
	await tween.finished


func _grow_to(target: float) -> void:
	var time := clampf(absf(target - _track.value) * GROW_TIME, 0.3, 3.0)
	var tween := create_tween()
	tween.tween_method(_grow_step, _track.value, target, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tween.finished


## Leiste ein Stück weiter, mit Funken an der Spitze.
func _grow_step(value: float) -> void:
	_track.value = value
	if randf() < 0.6:
		_reveal.burst(_tip(), GREEN, 2, 170.0)


## Spitze der Leiste auf dem Bildschirm
func _tip() -> Vector2:
	return _track.global_position + Vector2(_track.fill_x(), Track.HEIGHT / 2.0)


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
	var head := _label(tr("Stufe %d") % tier, 14, GREEN if reached else AMBER if is_next else GRAY)
	lines.add_child(head)
	if cosmetic:
		var picture := TextureRect.new()
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.add_child(picture)
		_thumbs.fill(picture, cosmetic, false)
	else:
		var coin := CoinIcon.new()
		coin.big = true
		coin.size_flags_vertical = Control.SIZE_EXPAND_FILL
		coin.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		lines.add_child(coin)
	var name_label := _label(cosmetic.title if cosmetic else BattlePass.reward_text(tier), 13, Color.WHITE if reached or is_next else Color(0.85, 0.85, 0.9))
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	PartyTheme.keep_name_fitting(name_label)
	name_label.custom_minimum_size.x = CARD_SIZE.x - 12.0
	lines.add_child(name_label)
	var kind := _label(cosmetic.rarity_name() if cosmetic else "Münzen", 13, grade)
	if cosmetic and BattlePass.reward_coins(tier) > 0:
		kind.text += Loc.n(" +%d Münzen", " +%d Münzen", BattlePass.reward_coins(tier)) % BattlePass.reward_coins(tier)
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
	if not embedded:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.7))


func _unhandled_input(event: InputEvent) -> void:
	if not embedded and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	closed.emit()
	queue_free()


## Häkchen für erreichte Stufen.
class Check:
	extends Control

	func _draw() -> void:
		draw_circle(Vector2(11, 11), 11.0, GREEN)
		draw_polyline(PackedVector2Array([Vector2(5.5, 11.5), Vector2(9.5, 15.5), Vector2(16.5, 7)]),
				Color(0.04, 0.18, 0.08), 3.0, true)


## Leiste unter allen 40 Karten. Unter jeder Karte sitzt eine Marke; ist die Leiste dort
## angekommen, ist die Stufe frei.
class Track:
	extends Control
	const THICK := 16.0
	const MARK := 15.0
	const HEIGHT := 2.0 * MARK + 4.0
	## Angezeigter Stand in Stufen, z. B. 12,4
	var value := 0.0:
		set(new_value):
			value = new_value
			queue_redraw()

	func _ready() -> void:
		size = Vector2(mark_x(BattlePass.TIERS) + CARD_SIZE.x / 2.0, HEIGHT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## Mitte der Karte dieser Stufe
	func mark_x(tier: int) -> float:
		return (tier - 1) * (CARD_SIZE.x + GAP) + CARD_SIZE.x / 2.0

	## Ende der Füllung
	func fill_x() -> float:
		return value * mark_x(1) if value < 1.0 else mark_x(1) + (value - 1.0) * (CARD_SIZE.x + GAP)

	func _draw() -> void:
		var middle := HEIGHT / 2.0
		_bar(mark_x(BattlePass.TIERS), middle, Color(0.07, 0.07, 0.1))
		_bar(fill_x(), middle, GREEN.darkened(0.15))
		var font := ThemeDB.fallback_font
		for tier in range(1, BattlePass.TIERS + 1):
			var reached := value >= tier
			var center := Vector2(mark_x(tier), middle)
			draw_circle(center, MARK, GREEN if reached else Color(0.35, 0.35, 0.42))
			draw_circle(center, MARK - 3.0, Color(0.13, 0.33, 0.21) if reached else Color(0.1, 0.1, 0.13))
			draw_string(font, center + Vector2(-MARK, 5), str(tier), HORIZONTAL_ALIGNMENT_CENTER, 2.0 * MARK, 14,
					Color.WHITE if reached else GRAY)

	func _bar(width: float, middle: float, color: Color) -> void:
		if width > 0.0:
			draw_rect(Rect2(0, middle - THICK / 2.0, width, THICK), color)
