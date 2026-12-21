extends CenterContainer
## Shop (docs/plan-konten.md, Etappe 7): alle Stücke mit source "shop" für Mongo-Münzen. Angebot,
## Preise und Münzstand kommen vom Konto-Dienst (/v1/shop), gekauft wird dort (/v1/shop/buy).
## „Anprobieren“ öffnet die Garderobe mit dem Stück an der Figur.

signal closed

const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const CosmeticThumbs := preload("res://ui/cosmetic_thumbs.gd")
const Wardrobe := preload("res://ui/wardrobe.gd")
const TitleFont := preload("res://assets/fonts/LuckiestGuy-Regular.ttf")

const COLUMNS := 4
const CARD_SIZE := Vector2(214, 236)
const GREEN := Color(0.4, 0.9, 0.5)
const GOLD := Color(1.0, 0.82, 0.2)
const ERROR_COLOR := Color(1.0, 0.5, 0.5)

var _thumbs: CosmeticThumbs
var _grid: GridContainer
var _status: Label
var _coins := 0
var _items: Array = []
var _busy := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_thumbs = CosmeticThumbs.new()
	add_child(_thumbs)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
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
	# Kopf: Titel links, Münzstand rechts
	var head := HBoxContainer.new()
	box.add_child(head)
	var title := Label.new()
	title.text = "Shop"
	title.add_theme_font_override("font", TitleFont)
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	# Der Münzstand steht oben rechts (CoinDisplay im Hauptmenü), nicht noch einmal hier.
	var hint := Label.new()
	hint.text = "Mongo-Münzen gibt es im Battle Pass. Gekauftes gehört für immer zu deinem Konto."
	hint.modulate = Color(1, 1, 1, 0.6)
	box.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(COLUMNS * (CARD_SIZE.x + 10), 2 * CARD_SIZE.y + 12)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(_grid)
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_status)
	var close := Button.new()
	close.text = "Fertig"
	close.custom_minimum_size = Vector2(0, 38)
	close.pressed.connect(_close)
	box.add_child(close)
	close.grab_focus.call_deferred()
	_load()


func _load() -> void:
	_status.text = "Lade den Shop …"
	_status.modulate = Color.WHITE
	var r: Dictionary = await Account.shop()
	if not is_inside_tree():
		return
	if not r.ok:
		_error(r.message)
		return
	_status.text = ""
	_show_offer(r.data)


func _show_offer(data: Dictionary) -> void:
	_coins = int(data.get("coins", 0))
	_items = data.get("items", [])
	for child in _grid.get_children():
		child.queue_free()
	for item: Dictionary in _items:
		var cosmetic := CosmeticRegistry.get_cosmetic(String(item.get("id", "")))
		if cosmetic:
			_grid.add_child(_make_card(cosmetic, int(item.get("price", 0)), bool(item.get("owned", false))))


func _make_card(cosmetic: Cosmetic, price: int, owned: bool) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = CARD_SIZE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.18, 0.18, 0.23)
	style.set_corner_radius_all(8)
	style.border_color = GREEN if owned else cosmetic.rarity_color()
	style.set_border_width_all(2)
	style.set_content_margin_all(8)
	card.add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	card.add_child(col)
	var picture := TextureRect.new()
	picture.custom_minimum_size = Vector2(0, 104)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_thumbs.fill(picture, cosmetic, false, cosmetic.slot)
	col.add_child(picture)
	var name_label := Label.new()
	name_label.text = cosmetic.title
	name_label.clip_text = true
	col.add_child(name_label)
	var rarity := Label.new()
	rarity.text = "%s · %s" % [cosmetic.rarity_name(), Cosmetic.SLOT_NAMES.get(cosmetic.slot, cosmetic.slot)]
	rarity.add_theme_font_size_override("font_size", 13)
	rarity.add_theme_color_override("font_color", cosmetic.rarity_color())
	col.add_child(rarity)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	col.add_child(row)
	var buy := Button.new()
	buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if owned:
		buy.text = "Im Besitz ✓"
		buy.disabled = true
	else:
		buy.text = "%d Münzen" % price
		buy.icon = null
		if price > _coins:
			buy.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
			buy.tooltip_text = "Dafür fehlen dir noch %d Münzen." % (price - _coins)
		buy.pressed.connect(_buy.bind(cosmetic, price))
	row.add_child(buy)
	var try := Button.new()
	try.text = "Anprobe"
	try.tooltip_text = "In der Garderobe an deiner Figur ansehen"
	try.pressed.connect(_try_on.bind(cosmetic))
	row.add_child(try)
	return card


func _buy(cosmetic: Cosmetic, price: int) -> void:
	if _busy:
		return
	if price > _coins:
		_error("Für %s fehlen dir noch %d Münzen." % [cosmetic.title, price - _coins])
		return
	_busy = true
	_status.text = "Kaufe %s …" % cosmetic.title
	_status.modulate = Color.WHITE
	var r: Dictionary = await Account.buy(cosmetic.id, price)
	_busy = false
	if not is_inside_tree():
		return
	if not r.ok:
		_error(r.message)
		if r.error == "price_changed" or r.error == "already_owned":
			_load()
		return
	_show_offer(r.data)
	_status.text = "%s gehört jetzt dir! In der Garderobe anziehen." % cosmetic.title
	_status.modulate = GREEN


func _try_on(cosmetic: Cosmetic) -> void:
	var wardrobe := Wardrobe.new()
	visible = false
	wardrobe.closed.connect(func() -> void: visible = true)
	add_sibling(wardrobe)
	wardrobe.try_on.call_deferred(cosmetic)


func _error(text: String) -> void:
	_status.text = text
	_status.modulate = ERROR_COLOR


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	closed.emit()
	queue_free()
