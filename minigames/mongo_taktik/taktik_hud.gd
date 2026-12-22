extends Control
## Bildschirm von Mongo-Taktik: Runde und Zeit oben, links Gold, Brettplätze, die vier Banden und die
## eigenen Fundstücke, rechts die Siegpunkte, unten der Laden (fünf Karten mit Symbol, Bande und Stand
## bis zum Verschmelzen), Neu würfeln, Verkaufen und Bereit. Vor Runde 2 und 3 oben die Auswahl der
## Fundstücke. Zeigt die Maus auf Karte, Bande oder Fundstück, steht die Erklärung über dem Laden. Zeigt nur an und meldet Klicks
## per Signal; was gilt, entscheidet der Server (mongo_taktik.gd).

const Rules := preload("res://minigames/mongo_taktik/taktik_rules.gd")

signal buy_pressed(index: int)
signal reroll_pressed
signal sell_pressed
signal ready_pressed
signal perk_pressed(index: int)

const SCORE_ROWS := 12
const CARD_SIZE := Vector2(176, 92)
const CARD_ICON := 64
## Oben links steht auf jedem Bildschirm schon „Runde 2 / 8 – Mongo-Taktik“ (ui/round_overlay.gd,
## bis y = 52): Alles Eigene links beginnt darunter.
const LEFT_TOP := 60.0
const LEFT_WIDTH := 250.0
const BANDS_TOP := LEFT_TOP + 84.0
const PERKS_TOP := BANDS_TOP + 158.0
const OFFER_CARD := Vector2(236, 118)
const GOLD_COLOR := Color(1.0, 0.82, 0.3)

var _title: Label
var _gold: Label
var _count: Label
var _info: Label
var _banner: Label
var _banner_left := 0.0
var _shop_panel: PanelContainer
var _cards: Array[Button] = []
var _reroll: Button
var _sell: Button
var _ready_button: Button
var _score_names: Array[Label] = []
var _score_values: Array[Label] = []
var _shop_types: Array = []
var _badges: Array[TextureRect] = []
var _band_rows: Dictionary = {} # Bande -> { "row", "name", "text" }
var _perk_box: HBoxContainer
var _perks: Array = []
var _offer_panel: PanelContainer
var _offer_cards: Array[Button] = []
var _offer: Array = []
var _score_panel: PanelContainer
var _base_info := ""
var _hover := ""
## Symbole je Typ (ImageTexture), vom Spiel gesetzt
var icons: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_title = _label(26, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_title)
	_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_title.offset_left = -360
	_title.offset_right = 360
	_title.offset_top = 8
	_title.offset_bottom = 44

	var left := _panel(self, Vector2(16, LEFT_TOP), Vector2(LEFT_WIDTH, 76))
	var left_box := VBoxContainer.new()
	left.add_child(left_box)
	_gold = _label(24)
	left_box.add_child(_gold)
	_count = _label(16)
	_count.clip_text = true
	left_box.add_child(_count)

	_build_bands()
	_perk_box = HBoxContainer.new()
	_perk_box.position = Vector2(16, PERKS_TOP)
	add_child(_perk_box)

	var right := _panel(self, Vector2.ZERO, Vector2(240, 0)) # so hoch wie sein Inhalt
	_score_panel = right
	right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right.offset_left = -250
	right.offset_right = -10
	right.offset_top = 10
	right.offset_bottom = 10
	var score_box := VBoxContainer.new()
	score_box.add_theme_constant_override("separation", -3) # zwölf Zeilen müssen hineinpassen
	right.add_child(score_box)
	for i in SCORE_ROWS:
		var row := HBoxContainer.new()
		score_box.add_child(row)
		var name_label := _label(13)
		name_label.clip_text = true
		name_label.custom_minimum_size.x = 150
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var value_label := _label(13, HORIZONTAL_ALIGNMENT_RIGHT)
		value_label.custom_minimum_size.x = 70
		row.add_child(value_label)
		_score_names.append(name_label)
		_score_values.append(value_label)

	_banner = _label(48, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_banner)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_banner.offset_left = -400
	_banner.offset_right = 400
	_banner.offset_top = -150
	_banner.offset_bottom = -90
	_banner.visible = false

	# Laden unten
	_shop_panel = PanelContainer.new()
	_style(_shop_panel)
	add_child(_shop_panel)
	_shop_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_shop_panel.offset_left = -560
	_shop_panel.offset_right = 560
	_shop_panel.offset_top = -118
	_shop_panel.offset_bottom = -8
	var shop_box := HBoxContainer.new()
	shop_box.add_theme_constant_override("separation", 8)
	_shop_panel.add_child(shop_box)
	for i in Rules.SHOP_SIZE:
		var card := Button.new()
		card.custom_minimum_size = CARD_SIZE
		card.add_theme_font_size_override("font_size", 15)
		card.add_theme_constant_override("icon_max_width", CARD_ICON)
		card.expand_icon = true
		card.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.focus_mode = Control.FOCUS_NONE
		card.pressed.connect(func() -> void: buy_pressed.emit(i))
		card.clip_text = true
		card.mouse_entered.connect(func() -> void: _set_hover(_unit_text(_shop_types[i] if i < _shop_types.size() else "")))
		card.mouse_exited.connect(_set_hover.bind(""))
		for state: String in ["normal", "hover", "pressed", "disabled"]:
			var style := StyleBoxFlat.new()
			style.set_corner_radius_all(8)
			style.set_border_width_all(3 if state == "hover" else 2)
			style.set_content_margin_all(6)
			card.add_theme_stylebox_override(state, style)
		for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
			card.add_theme_color_override(state, Color.WHITE)
		card.add_theme_color_override("icon_disabled_color", Color.WHITE) # abgeblendet wird per modulate
		card.add_theme_color_override("font_outline_color", Color.BLACK)
		card.add_theme_constant_override("outline_size", 4)
		shop_box.add_child(card)
		_cards.append(card)
		var badge := _icon_rect(card, 26.0) # Bande, oben rechts
		badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		badge.offset_left = -31.0
		badge.offset_right = -5.0
		badge.offset_top = 5.0
		badge.offset_bottom = 31.0
		_badges.append(badge)
	var buttons := VBoxContainer.new()
	buttons.custom_minimum_size.x = 160
	shop_box.add_child(buttons)
	_reroll = _button(buttons, "Neu würfeln (%d)" % Rules.REROLL_COST, reroll_pressed)
	_sell = _button(buttons, "Verkaufen", sell_pressed)
	_ready_button = _button(buttons, "Bereit", ready_pressed)

	_info = _label(15, HORIZONTAL_ALIGNMENT_CENTER)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_info)
	_info.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_info.offset_left = -560
	_info.offset_right = 560
	_info.offset_top = -170
	_info.offset_bottom = -122
	_build_offer()


func _build_bands() -> void:
	var panel := _panel(self, Vector2(16, BANDS_TOP), Vector2(LEFT_WIDTH, 0))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	panel.add_child(box)
	for band in Rules.Units.BANDS:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		box.add_child(row)
		var icon := _icon_rect(row, 30.0)
		icon.texture = icons.get(band)
		var texts := VBoxContainer.new()
		texts.add_theme_constant_override("separation", -5)
		texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(texts)
		var title := _label(14)
		texts.add_child(title)
		var text := _label(12)
		text.clip_text = true
		texts.add_child(text)
		var members := PackedStringArray()
		for type: String in Rules.Units.BAND_MEMBERS[band]:
			members.append(Rules.def_of(type).display_name)
		var hint := "%s (%s): ab 2 verschiedenen auf dem Brett: %s, ab 3: %s. Gilt für alle deine Helden." % [
				Rules.Units.BAND_NAMES[band], ", ".join(members), Rules.Units.band_text(band, 2), Rules.Units.band_text(band, 3)]
		row.mouse_entered.connect(_set_hover.bind(hint))
		row.mouse_exited.connect(_set_hover.bind(""))
		_band_rows[band] = { "row": row, "name": title, "text": text }
	set_bands({})


## Auswahl der Fundstücke: über der gegnerischen Bretthälfte, die beim Einkaufen leer ist.
func _build_offer() -> void:
	_offer_panel = PanelContainer.new()
	_style(_offer_panel)
	add_child(_offer_panel)
	_offer_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_offer_panel.offset_left = -368
	_offer_panel.offset_right = 368
	_offer_panel.offset_top = 52
	_offer_panel.offset_bottom = 52
	var box := VBoxContainer.new()
	_offer_panel.add_child(box)
	var title := _label(20, HORIZONTAL_ALIGNMENT_CENTER)
	title.text = "Such dir ein Fundstück aus! Es gilt bis zum Ende."
	title.add_theme_color_override("font_color", GOLD_COLOR)
	box.add_child(title)
	var row := HBoxContainer.new()
	box.add_child(row)
	for i in Rules.OFFER_SIZE:
		var card := Button.new()
		card.custom_minimum_size = OFFER_CARD
		card.focus_mode = Control.FOCUS_NONE
		card.pressed.connect(func() -> void: perk_pressed.emit(i))
		for state: String in ["normal", "hover", "pressed", "disabled"]:
			var style := StyleBoxFlat.new()
			style.set_corner_radius_all(8)
			style.set_border_width_all(4 if state == "hover" else 2)
			card.add_theme_stylebox_override(state, style)
		row.add_child(card)
		var inner := HBoxContainer.new()
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(inner)
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
		var icon := _icon_rect(inner, 52.0)
		var texts := VBoxContainer.new()
		texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texts.alignment = BoxContainer.ALIGNMENT_CENTER
		texts.add_theme_constant_override("separation", 0)
		inner.add_child(texts)
		var name_label := _label(16)
		texts.add_child(name_label)
		var text := _label(13)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
static func _unit_text(type: String, star := 1) -> String:
	if type == "":
		return ""
	var def := Rules.def_of(type)
	return "%s %s (%s, %s): %s Mit voller Mana: %s" % [def.display_name, Rules.stars(star), def.role,
			Rules.Units.band_label(type), def.description, Rules.SIGNATURE_TEXT[type]]


func _set_hover(text: String) -> void:
	_hover = text
	_info.text = _hover if _hover != "" else _base_info


func _process(delta: float) -> void:
	if _banner_left > 0.0:
		_banner_left -= delta
		_banner.visible = _banner_left > 0.0


func set_title(text: String) -> void:
	_title.text = text


func set_own(gold: int, on_board: int, limit: int, bench: int) -> void:
	_gold.text = "Gold: %d" % gold
	_count.text = "Brett: %d/%d Helden · Bank: %d" % [on_board, limit, bench]


## counts: { Bande: verschiedene Helden auf dem Brett }
func set_bands(counts: Dictionary) -> void:
	for band: String in _band_rows:
		var count: int = counts.get(band, 0)
		var row: Dictionary = _band_rows[band]
		(row["name"] as Label).text = "%s %d/3" % [Rules.Units.BAND_NAMES[band], count]
		(row["text"] as Label).text = ("Ab 2: " if count < 2 else "") + Rules.Units.band_text(band, count)
		(row["name"] as Label).add_theme_color_override("font_color", GOLD_COLOR if count >= 2 else Color.WHITE)
		(row["row"] as Control).modulate = Color.WHITE if count >= 2 else Color(1, 1, 1, 0.75 if count == 1 else 0.5)


## Die eigenen Fundstücke als kleine Symbole.
func set_perks(perks: Array) -> void:
	if perks == _perks:
		return
	_perks = perks.duplicate()
	for child in _perk_box.get_children():
		_perk_box.remove_child(child)
		child.queue_free()
	for perk: String in perks:
		var icon := _icon_rect(_perk_box, 40.0)
		icon.texture = icons.get(perk)
		icon.mouse_filter = Control.MOUSE_FILTER_PASS
		icon.mouse_entered.connect(_set_hover.bind("%s: %s" % [Rules.Perks.title(perk), Rules.Perks.text(perk)]))
		icon.mouse_exited.connect(_set_hover.bind(""))


## Auswahl zeigen (leer = weg).
func set_offer(offer: Array) -> void:
	_offer_panel.visible = not offer.is_empty()
	if offer.is_empty() or offer == _offer:
		return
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
		_tint(card, Rules.Perks.color(offer[i]))


## have: { Typ: wie viele davon mit einem Stern man schon hat }, für „2/3“ auf der Karte.
## shop: Typen (leer = verkauft). active: Laden bedienbar (Einkaufsphase, Teilnehmer, nicht bereit).
func set_shop(shop: Array, gold: int, active: bool, can_sell: bool, sell_value: int, is_ready: bool, have := {}) -> void:
	_shop_panel.visible = active or is_ready
	_shop_types = shop
	for i in _cards.size():
		var card := _cards[i]
		var type: String = shop[i] if i < shop.size() else ""
		if type == "":
			card.text = "–"
			card.icon = null
			_badges[i].texture = null
			card.disabled = true
			_tint(card, Color(0.2, 0.22, 0.28))
			card.modulate = Color(1, 1, 1, 0.5)
			continue
		var def := Rules.def_of(type)
		var owned: int = have.get(type, 0)
		var progress := "" if owned == 0 else (" · %d/3" % owned if owned < 2 else " · ★★!")
		card.text = "%s\n%s\n%d Gold%s" % [def.display_name, Rules.Units.band_label(type), Rules.COSTS[type], progress]
		card.add_theme_font_size_override("font_size", 15 if owned < 2 else 13)
		_badges[i].texture = icons.get(Rules.Units.band_of(type))
		card.icon = icons.get(type)
		card.disabled = not active or gold < Rules.COSTS[type]
		# Farbe der Einheit als Hintergrund (nicht modulate: das würde das Symbol mitfärben)
		_tint(card, def.color, owned >= 2)
		card.modulate = Color(1, 1, 1, 0.55) if card.disabled else Color.WHITE
	_reroll.disabled = not active or gold < Rules.REROLL_COST
	_sell.disabled = not active or not can_sell
	_sell.text = "Verkaufen (+%d)" % sell_value if can_sell else "Verkaufen"
	_ready_button.disabled = not active
	_ready_button.text = "Warte auf andere …" if is_ready else "Bereit"


## merges: Der Kauf macht drei gleiche voll, goldener Rand.
func _tint(card: Button, color: Color, merges := false) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var style: StyleBoxFlat = card.get_theme_stylebox(state)
		style.bg_color = color.darkened(0.45 if state != "hover" else 0.3)
		style.border_color = color.lightened(0.25) if state == "hover" else color.darkened(0.1)
		if merges:
			style.border_color = GOLD_COLOR


func set_info(text: String) -> void:
	_base_info = text
	_info.text = _hover if _hover != "" else _base_info


## entries: [[Name, Siegpunkte, Farbe, ist man selbst], …], schon sortiert.
func set_scores(entries: Array) -> void:
	for i in SCORE_ROWS:
		var shown := i < entries.size()
		(_score_names[i].get_parent() as Control).visible = shown # die ganze Zeile, sonst zählt ihr Abstand mit
		if not shown:
			continue
		var entry: Array = entries[i]
		_score_names[i].text = ("▶ " if entry[3] else "") + entry[0]
		_score_names[i].add_theme_color_override("font_color", entry[2])
		_score_values[i].text = "%d Pkt." % entry[1]
	_score_panel.set_deferred("size", Vector2(_score_panel.size.x, 0.0)) # schrumpft auf den Inhalt


func show_banner(text: String, color: Color, seconds := 3.0) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	_banner.visible = true
	_banner_left = seconds


## Liegt der Punkt (Bildschirm) auf einem Bedienelement? Dann kein Klick aufs Brett.
func blocks(point: Vector2) -> bool:
	return [_shop_panel, _offer_panel].any(func(panel: Control) -> bool: return panel.visible and panel.get_global_rect().has_point(point))


func _button(parent: Control, text: String, sig: Signal) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 15)
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.pressed.connect(func() -> void: sig.emit())
	parent.add_child(button)
	# Schmale Ränder: Drei Knöpfe übereinander müssen in die Höhe des Ladens passen, sonst ragt er unten aus dem Bild
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var style := button.get_theme_stylebox(state).duplicate() as StyleBox
		style.content_margin_top = 2.0
		style.content_margin_bottom = 2.0
		button.add_theme_stylebox_override(state, style)
	return button


func _label(font_size: int, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _style(panel: PanelContainer) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.06, 0.12, 0.86)
	style.border_color = Color(0.3, 0.4, 0.6, 0.8)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	panel.clip_contents = true


func _panel(parent: Control, pos: Vector2, size_px: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	_style(panel)
	parent.add_child(panel)
	panel.position = pos
	panel.size = size_px
	panel.custom_minimum_size = size_px
	return panel
