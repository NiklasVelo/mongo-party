extends Control
## Bildschirm von Mongo-Taktik: oben Runden, Phase und Zeit, links Gold, Brettplätze, die vier Banden und
## die eigenen Fundstücke, rechts die Punktetafel und im Kampf der Schaden der eigenen Helden, unten der
## Laden (fünf Karten), Neu würfeln, Verkaufen und Bereit. Vor Runde 2 und 3 oben die Auswahl der
## Fundstücke. Zeigt die Maus auf Karte, Bande oder Fundstück, steht die Erklärung über dem Laden.
## Die gezeichneten Teile stehen in taktik_hud_parts.gd. Zeigt nur an und meldet Klicks per Signal; was
## gilt, entscheidet der Server (mongo_taktik.gd).

const Rules := preload("res://minigames/mongo_taktik/taktik_rules.gd")
const Parts := preload("res://minigames/mongo_taktik/taktik_hud_parts.gd")
const Steps := preload("res://minigames/mongo_taktik/taktik_schritte.gd")
const Fields := preload("res://minigames/mongo_taktik/taktik_felder.gd")
const MenuPad := preload("res://ui/menu_pad.gd")

signal buy_pressed(index: int)
signal reroll_pressed
signal sell_pressed
## „Bereit“ oder „Doch nicht bereit“
signal ready_pressed
signal perk_pressed(index: int)
## Platz auf Bank oder Brett am Controller gewählt
signal slot_pressed(slot: int)

const CARD_SIZE := Vector2(176, 92)
## Oben links steht auf jedem Bildschirm schon „Runde 2 / 8 – Mongo-Taktik“ (ui/round_overlay.gd,
## bis y = 52): Alles Eigene links beginnt darunter.
const LEFT_TOP := 60.0
const LEFT_WIDTH := 250.0
const BANDS_TOP := LEFT_TOP + 84.0
const PERKS_TOP := BANDS_TOP + 162.0
const OFFER_CARD := Vector2(236, 122)
const SHOP_WIDTH := 1112.0
const ALERT_TIME := 2.5

## Symbole je Kennung (ImageTexture), vom Spiel gesetzt
var icons: Dictionary = {}

## Führung für Neulinge und Plätze für den Controller
var steps: Steps
var fields: Fields

var _title: Parts.TopBar
var _purse: Parts.Purse
var _places: Parts.Places
var _bands: Parts.Bands
var _scores: Parts.Scores
var _meter: Parts.Meter
var _versus: Parts.Versus
var _info_box: PanelContainer
var _info: Label
var _banner: Label
var _banner_left := 0.0
var _shop_panel: PanelContainer
var _shop_shown := false
var _shop_tween: Tween
var _shop_types: Array = []
var _cards: Array[Parts.Card] = []
var _reroll: Button
var _sell: Button
var _ready_button: Button
var _shown_ready := false
var _perk_box: HBoxContainer
var _perks: Array = []
var _offer_panel: PanelContainer
var _offer_cards: Array[Button] = []
var _offer: Array = []
var _base_info := ""
var _alert := "" # Meldung statt der Erklärung
var _alert_left := 0.0
var _hover := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	fields = Fields.new() # zuerst: alle Tafeln liegen darüber
	fields.slot_pressed.connect(func(slot: int) -> void: slot_pressed.emit(slot))
	add_child(fields)

	_title = Parts.TopBar.new()
	add_child(_title)
	_place(_title, Control.PRESET_CENTER_TOP, Rect2(-250, 6, 500, 48))

	_purse = Parts.Purse.new()
	add_child(_purse)
	_place(_purse, Control.PRESET_TOP_LEFT, Rect2(16, LEFT_TOP, LEFT_WIDTH, 76))

	_bands = Parts.Bands.new()
	_bands.icons = icons
	add_child(_bands)
	_place(_bands, Control.PRESET_TOP_LEFT, Rect2(16, BANDS_TOP, LEFT_WIDTH, 4 * Parts.Bands.ROW + 10))
	_bands.hovered.connect(func(band: String) -> void: _set_hover(_band_hint(band)))

	_places = Parts.Places.new()
	_places.icons = icons
	add_child(_places)

	_perk_box = HBoxContainer.new()
	_perk_box.position = Vector2(16, PERKS_TOP)
	add_child(_perk_box)

	_scores = Parts.Scores.new()
	add_child(_scores)
	_place(_scores, Control.PRESET_TOP_RIGHT, Rect2(-256, 10, 240, 30))

	_meter = Parts.Meter.new()
	_meter.icons = icons
	add_child(_meter)
	_place(_meter, Control.PRESET_TOP_RIGHT, Rect2(-226, 300, 210, 30))
	_meter.visible = false

	_versus = Parts.Versus.new()
	_versus.icons = icons
	add_child(_versus)
	_versus.set_anchors_and_offsets_preset(Control.PRESET_HCENTER_WIDE)
	_versus.offset_top = -150
	_versus.offset_bottom = -40

	_build_shop()

	_info_box = PanelContainer.new()
	_info_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_info_box)
	_info_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_info_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_info_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_info_box.offset_top = -126
	_info_box.offset_bottom = -126
	_info = _label(14, HORIZONTAL_ALIGNMENT_CENTER)
	_info_box.add_child(_info)
	_style_info()

	_build_offer()
	steps = Steps.new()
	add_child(steps)
	MenuPad.first(_cards[0])

	_banner = PartyTheme.title("", 46, Color.WHITE)
	add_child(_banner)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_banner.offset_left = -480
	_banner.offset_right = 480
	_banner.offset_top = -150
	_banner.offset_bottom = -90
	_banner.visible = false


static func _place(node: Control, preset: Control.LayoutPreset, rect: Rect2) -> void:
	node.set_anchors_preset(preset)
	node.offset_left = rect.position.x
	node.offset_top = rect.position.y
	node.offset_right = rect.end.x
	node.offset_bottom = rect.end.y


func _build_shop() -> void:
	_shop_panel = PanelContainer.new()
	_shop_panel.add_theme_stylebox_override("panel", _shop_style())
	add_child(_shop_panel)
	_place(_shop_panel, Control.PRESET_CENTER_BOTTOM, Rect2(-SHOP_WIDTH * 0.5, -118, SHOP_WIDTH, 110))
	var shop_box := HBoxContainer.new()
	shop_box.add_theme_constant_override("separation", 8)
	_shop_panel.add_child(shop_box)
	for i in Rules.SHOP_SIZE:
		var card := Parts.Card.new()
		card.custom_minimum_size = CARD_SIZE
		card.pressed.connect(func() -> void: buy_pressed.emit(i))
		card.mouse_entered.connect(func() -> void: _set_hover(unit_text(card.type)))
		card.mouse_exited.connect(_set_hover.bind(""))
		card.focus_entered.connect(func() -> void: _set_hover(unit_text(card.type)))
		card.focus_exited.connect(_set_hover.bind(""))
		MenuPad.reach(card)
		shop_box.add_child(card)
		_cards.append(card)
	var buttons := VBoxContainer.new()
	buttons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_theme_constant_override("separation", 3)
	shop_box.add_child(buttons)
	_reroll = _button(buttons, tr("Neu würfeln (%d)") % Rules.REROLL_COST, reroll_pressed)
	_sell = _button(buttons, "Verkaufen", sell_pressed)
	_ready_button = _button(buttons, "Bereit", ready_pressed)
	_style_ready(false)


## Grün lädt zum „Bereit“ ein, Orange nimmt es zurück.
func _style_ready(is_ready: bool) -> void:
	var fill := Color(0.55, 0.31, 0.08) if is_ready else Color(0.16, 0.45, 0.24)
	var edge := Color(1.0, 0.7, 0.3, 0.8) if is_ready else Color(0.45, 1.0, 0.55, 0.8)
	_ready_button.add_theme_stylebox_override("normal", _slim(PartyTheme.box(fill, edge, 2, 10, 12, 2)))
	_ready_button.add_theme_stylebox_override("hover", _slim(PartyTheme.box(fill.lightened(0.15), PartyTheme.GOLD, 2, 10, 12, 2)))


## Auswahl der Fundstücke: über der gegnerischen Bretthälfte, die beim Einkaufen leer ist.
func _build_offer() -> void:
	_offer_panel = PanelContainer.new()
	_offer_panel.add_theme_stylebox_override("panel", _shop_style())
	add_child(_offer_panel)
	_place(_offer_panel, Control.PRESET_CENTER_TOP, Rect2(-371, 62, 742, 0))
	PartyTheme.glow(_offer_panel, PartyTheme.GOLD, 0.35)
	var box := VBoxContainer.new()
	_offer_panel.add_child(box)
	box.add_child(PartyTheme.title("Such dir ein Fundstück aus!", 21))
	var row := HBoxContainer.new()
	box.add_child(row)
	for i in Rules.OFFER_SIZE:
		var card := Button.new()
		card.custom_minimum_size = OFFER_CARD
		MenuPad.reach(card)
		card.pressed.connect(func() -> void: perk_pressed.emit(i))
		row.add_child(card)
		var inner := HBoxContainer.new()
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(inner)
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
		var icon := _icon_rect(inner, 54.0)
		var texts := VBoxContainer.new()
		texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texts.alignment = BoxContainer.ALIGNMENT_CENTER
		texts.add_theme_constant_override("separation", 1)
		inner.add_child(texts)
		var name_label := PartyTheme.title("", 16, Color.WHITE)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		texts.add_child(name_label)
		var text := _label(13)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_theme_constant_override("line_spacing", -2)
		texts.add_child(text)
		card.set_meta("parts", [icon, name_label, text])
		_offer_cards.append(card)
	_offer_panel.visible = false


func _icon_rect(parent: Control, size_px: float) -> TextureRect:
	var rect := TextureRect.new()
	rect.custom_minimum_size = Vector2.ONE * size_px
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	return rect


## Erklärung einer Einheit in einer Zeile (Laden und Auswahl auf dem Brett).
static func unit_text(type: String, star := 1) -> String:
	if type == "":
		return ""
	var def := Rules.def_of(type)
	return Loc.t("%s %s (%s, %s): %s\nMit voller Mana: %s") % [Loc.t(def.display_name), Rules.stars(star), Loc.t(def.role),
			Rules.Units.band_label(type), Loc.t(def.description), Loc.t(Rules.SIGNATURE_TEXT[type])]


static func _band_hint(band: String) -> String:
	if band == "":
		return ""
	var members := PackedStringArray()
	for type: String in Rules.Units.BAND_MEMBERS[band]:
		members.append(Loc.t(Rules.def_of(type).display_name))
	return Loc.t("%s: %s. Verschiedene davon auf dem Brett stärken alle deine Helden.\nAb 2: %s. Ab 3: %s.") % [Loc.t(Rules.Units.BAND_NAMES[band]),
			", ".join(members), Rules.Units.band_text(band, 2), Rules.Units.band_text(band, 3)]


## Karte im Laden, die man sich leisten kann (die erste von links), sonst null.
func affordable_card() -> Button:
	for card in _cards:
		if card.type != "" and not card.disabled:
			return card
	return null


func ready_button() -> Button:
	return _ready_button


## Zeigt die Maus (oder der Controller) gerade auf eine Karte?
func is_hovering() -> bool:
	return _hover != ""


func _set_hover(text: String) -> void:
	_hover = text
	_show_info()


func _show_info() -> void:
	_info.text = _alert if _alert != "" else (_hover if _hover != "" else _base_info)
	_info_box.visible = _info.text != ""
	# Wächst von hier nach beiden Seiten und oben; ohne Laden rückt sie ganz nach unten
	_place(_info_box, Control.PRESET_CENTER_BOTTOM, Rect2(0, -126 if _shop_shown else -12, 0, 0))


## Kurz statt der Erklärung über dem Laden: warum etwas nicht geht.
func show_alert(text: String) -> void:
	_alert = text
	_alert_left = ALERT_TIME if text != "" else 0.0
	_style_info()
	_show_info()


func _style_info() -> void:
	var hot := _alert != ""
	_info_box.add_theme_stylebox_override("panel", PartyTheme.box(Color(0.38, 0.07, 0.09, 0.92) if hot else Color(PartyTheme.NIGHT, 0.72),
			Parts.RED if hot else Color(PartyTheme.VIOLET, 0.25), 2 if hot else 1, 10, 14, 3))
	_info.add_theme_font_size_override("font_size", 20 if hot else 14)


## Zähler der Brettplätze: types = wer auf dem Brett steht. Liefert, wie viele Plätze dazugekommen sind.
func set_places(types: Array, limit: int) -> int:
	return _places.set_places(types, limit)


## Der Zähler steht links neben der Bank; corner ist die Ecke oben rechts (Bildschirm).
func place_places(shown: bool, corner: Vector2) -> void:
	_places.visible = shown
	_places.position = corner - Vector2(Parts.Places.SIZE.x, 0.0)


## Brett voll: Der Zähler wackelt rot, über dem Laden steht, was trotzdem geht.
func warn_full() -> void:
	_places.warn()
	show_alert(tr("Brett voll (%d/%d): tauschen oder verkaufen") % [_places.types.size(), _places.limit])


func _process(delta: float) -> void:
	if _alert_left > 0.0:
		_alert_left -= delta
		if _alert_left <= 0.0:
			show_alert("")
	if _banner_left > 0.0:
		_banner_left -= delta
		_banner.visible = _banner_left > 0.0
		_banner.modulate.a = clampf(_banner_left / 0.3, 0.0, 1.0)


## Am Controller: Steuerkreuz und A bedienen diese Anzeige, B tut nichts. Aus, sobald es nichts mehr zu wählen gibt, sonst hielte
## sie den Controller auf der Ergebnistafel fest.
func set_pad(on: bool) -> void:
	if on == is_in_group(MenuPad.WINDOW):
		return
	if on:
		MenuPad.window(self, func() -> void: pass)
	else:
		remove_from_group(MenuPad.WINDOW)


func set_title(text: String, time_left := 0.0, time_total := 0.0, hurry := false) -> void:
	_title.text = text
	_title.time_left = time_left
	_title.time_total = time_total
	_title.hurry = hurry


## results je Runde: 0 = offen, 1 = gewonnen, 2 = verloren, 3 = unentschieden
func set_rounds(index: int, results: Array[int]) -> void:
	_title.round_index = index
	_title.results = results


func set_own(gold: int, on_board: int, limit: int, bench: int) -> void:
	_purse.set_values(gold, on_board, limit, bench)


## counts: { Bande: verschiedene Helden auf dem Brett }
func set_bands(counts: Dictionary) -> void:
	_bands.set_counts(counts)


## Die eigenen Fundstücke als kleine Symbole.
func set_perks(perks: Array) -> void:
	if perks == _perks:
		return
	var before := _perks.size()
	_perks = perks.duplicate()
	for child in _perk_box.get_children():
		_perk_box.remove_child(child)
		child.queue_free()
	for i in perks.size():
		var icon := _icon_rect(_perk_box, 42.0)
		icon.texture = icons.get(perks[i])
		icon.size = Vector2.ONE * 42.0
		icon.mouse_filter = Control.MOUSE_FILTER_PASS
		icon.mouse_entered.connect(_set_hover.bind("%s: %s" % [Rules.Perks.title(perks[i]), Rules.Perks.text(perks[i])]))
		icon.mouse_exited.connect(_set_hover.bind(""))
		if i >= before:
			PartyTheme.pop(icon, 2.4, 0.5)


## Auswahl zeigen (leer = weg).
func set_offer(offer: Array) -> void:
	var was := _offer_panel.visible
	_offer_panel.visible = not offer.is_empty()
	if offer.is_empty():
		_offer = []
		return
	if offer != _offer:
		_offer = offer.duplicate()
		for i in _offer_cards.size():
			var card := _offer_cards[i]
			card.visible = i < offer.size()
			if not card.visible:
				continue
			var parts: Array = card.get_meta("parts")
			parts[0].texture = icons.get(offer[i])
			parts[1].text = Rules.Perks.title(offer[i])
			parts[2].text = Rules.Perks.text(offer[i])
			var tint := Rules.Perks.color(offer[i])
			var fill := Color(0.12, 0.07, 0.2).lerp(tint, 0.35)
			card.add_theme_stylebox_override("normal", PartyTheme.box(fill, tint.lightened(0.1), 2, 12))
			card.add_theme_stylebox_override("hover", PartyTheme.box(fill.lightened(0.12), PartyTheme.GOLD, 3, 12))
			card.add_theme_stylebox_override("pressed", PartyTheme.box(fill.darkened(0.15), PartyTheme.GOLD, 3, 12))
	if not was and is_inside_tree():
		_offer_panel.modulate.a = 0.0
		_offer_panel.create_tween().tween_property(_offer_panel, "modulate:a", 1.0, 0.25)
		for i in _offer_cards.size(): # eine nach der anderen aufploppen
			var card := _offer_cards[i]
			card.pivot_offset = OFFER_CARD * 0.5
			card.scale = Vector2.ONE * 0.4
			var tween := card.create_tween()
			tween.tween_interval(0.1 + i * 0.12)
			tween.tween_property(card, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## have: { Typ: wie viele davon mit einem Stern man schon hat }, für die drei Punkte auf der Karte.
## shop: Typen (leer = verkauft). active: Laden bedienbar (Einkaufsphase, Teilnehmer, nicht bereit).
## is_ready: „Bereit“ gedrückt; dann geht nur noch der Knopf, der das zurücknimmt.
func set_shop(shop: Array, gold: int, active: bool, can_sell: bool, sell_value: int, is_ready: bool, have := {}) -> void:
	var shown := active or is_ready
	if shown != _shop_shown:
		_shop_shown = shown
		_slide_shop(shown)
		_show_info()
	# Ein Kauf leert eine Karte; steht irgendwo etwas Neues, wurde gewürfelt
	var fresh := shop.size() != _shop_types.size()
	for i in mini(shop.size(), _shop_types.size()):
		fresh = fresh or (shop[i] != "" and shop[i] != _shop_types[i])
	_shop_types = shop.duplicate()
	for i in _cards.size():
		var card := _cards[i]
		card.type = shop[i] if i < shop.size() else ""
		card.owned = have.get(card.type, 0)
		card.icon_texture = icons.get(card.type)
		card.band_texture = icons.get(Rules.Units.band_of(card.type))
		card.disabled = card.type == "" or not active or gold < Rules.COSTS[card.type]
		if fresh:
			card.reveal(i * 0.07)
	_reroll.disabled = not active or gold < Rules.REROLL_COST
	_sell.disabled = not active or not can_sell
	_sell.text = tr("Verkaufen (+%d)") % sell_value if can_sell else "Verkaufen"
	_ready_button.disabled = not shown
	_ready_button.text = "Doch nicht bereit" if is_ready else "Bereit"
	if is_ready != _shown_ready:
		_shown_ready = is_ready
		_style_ready(is_ready)


## Der Laden fährt von unten herein und wieder hinaus.
func _slide_shop(shown: bool) -> void:
	_shop_panel.visible = shown
	if shown and is_inside_tree():
		_shop_panel.offset_top = 10
		_shop_panel.offset_bottom = 120
		_shop_tween = _shop_panel.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_shop_tween.tween_property(_shop_panel, "offset_top", -118.0, 0.4)
		_shop_tween.tween_property(_shop_panel, "offset_bottom", -8.0, 0.4)


func set_info(text: String) -> void:
	_base_info = text
	_show_info()


## entries: [[Name, Siegpunkte, Farbe, ist man selbst, Schaden, bereit], …], schon sortiert.
func set_scores(entries: Array) -> void:
	_scores.set_rows(entries)
	_meter.offset_top = _scores.offset_top + _scores.size.y + 10.0


## units: [[uid, Typ, Stern, Schaden, lebt noch], …], leer = weg.
func set_meter(units: Array) -> void:
	_meter.visible = not units.is_empty()
	if units.is_empty():
		_meter.reset()
	else:
		_meter.set_units(units)


func show_versus(left: Array, right: Array) -> void:
	_banner_left = 0.0
	_banner.visible = false
	_versus.open(left, right)


func show_banner(text: String, color: Color, seconds := 3.0) -> void:
	_banner.text = text
	_banner.add_theme_font_size_override("font_size", Parts.Draw.fit(text, 46, 940.0))
	_banner.add_theme_color_override("font_color", color)
	_banner.visible = true
	_banner.modulate.a = 1.0
	_banner_left = seconds
	if is_inside_tree():
		PartyTheme.pop(_banner, 1.7, 0.35)


## Sieg: Funken aus der Meldung.
func celebrate() -> void:
	if is_inside_tree():
		PartyTheme.burst(self, _banner.position + _banner.size * 0.5, Vector2(260, 20), Parts.GREEN, 70)


## Liegt der Punkt (Bildschirm) auf einem Bedienelement? Dann kein Klick aufs Brett.
func blocks(point: Vector2) -> bool:
	return [_shop_panel, _offer_panel, _bands].any(func(panel: Control) -> bool: return panel.visible and panel.get_global_rect().has_point(point))


func _button(parent: Control, text: String, sig: Signal) -> Button:
	var button := Button.new()
	button.text = text
	MenuPad.reach(button)
	button.add_theme_font_size_override("font_size", 15)
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.pressed.connect(func() -> void: sig.emit())
	parent.add_child(button)
	# Schmale Ränder: Drei Knöpfe übereinander müssen in die Höhe des Ladens passen, sonst ragt er unten aus dem Bild
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, _slim(button.get_theme_stylebox(state).duplicate()))
	return button


static func _slim(style: StyleBox) -> StyleBox:
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	return style


static func _shop_style() -> StyleBoxFlat:
	var style := Parts.Draw.panel(Color(PartyTheme.VIOLET, 0.5), Color(0.09, 0.05, 0.16, 0.93), 2, 14)
	style.set_content_margin_all(8)
	return style


func _label(font_size: int, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := PartyTheme.text("", font_size, Color.WHITE)
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label
