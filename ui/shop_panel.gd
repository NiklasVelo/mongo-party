extends Control
## Shop (docs/plan-konten.md, Etappe 7/7b): links die eigene Figur groß zum Anprobieren, rechts das
## Angebot des Tages (rotiert täglich um 0 Uhr): oben zwei große Kacheln, darunter die übrigen.
## Klick auf eine Kachel probiert an; kaufen mit Mongo-Münzen; anziehen nur, was man besitzt.
## Angebot, Preise und Münzstand kommen vom Konto-Dienst (/v1/shop), gekauft wird dort.
## Auch Emotes gibt es hier: Anprobe = die Figur führt es vor, gekauft liegt es auf dem Emote-Rad.

signal closed

const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const CosmeticThumbs := preload("res://ui/cosmetic_thumbs.gd")
const TitleFont := preload("res://assets/fonts/title_font.tres")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const CosmeticStats := preload("res://core/cosmetics/cosmetic_stats.gd")
const Unlockable := preload("res://core/unlockable.gd")

const BIG := Vector2(300, 300)
const SMALL := Vector2(196, 230)
const GREEN := Color(0.4, 0.9, 0.5)
const GOLD := Color(1.0, 0.82, 0.2)
const AMBER := Color(1.0, 0.75, 0.25)
const ERROR_COLOR := Color(1.0, 0.5, 0.5)

## In der Reiterleiste (Standard seit 7b); als Fenster mit Abdunkeln und „Fertig“, wenn false.
var embedded := false
var _thumbs: CosmeticThumbs
var _preview: CharacterPreview
var _featured: HBoxContainer
var _grid: HBoxContainer
var _status: Label
var _countdown: Label
var _try_label: Label
var _coins := 0
var _next_rotation := 0
var _clock_offset := 0
var _try_on: Unlockable = null
var _busy := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_thumbs = CosmeticThumbs.new()
	add_child(_thumbs)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	add_child(margin)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	margin.add_child(columns)
	# Links: Figur
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 400
	columns.add_child(left)
	_preview = CharacterPreview.new()
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_preview)
	_try_label = Label.new()
	_try_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_try_label.add_theme_font_size_override("font_size", 18)
	_try_label.add_theme_color_override("font_color", AMBER)
	_try_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_try_label.custom_minimum_size.y = 52
	left.add_child(_try_label)
	# Rechts: Angebot
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 12)
	columns.add_child(right)
	var head := HBoxContainer.new()
	right.add_child(head)
	var title := Label.new()
	title.text = "Angebot des Tages"
	title.add_theme_font_override("font", TitleFont)
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", GOLD)
	title.add_theme_color_override("font_outline_color", Color(0.16, 0.05, 0.3))
	title.add_theme_constant_override("outline_size", 8)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_countdown = Label.new()
	_countdown.add_theme_font_size_override("font_size", 17)
	_countdown.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_countdown)
	_featured = HBoxContainer.new()
	_featured.add_theme_constant_override("separation", 14)
	right.add_child(_featured)
	_grid = HBoxContainer.new()
	_grid.add_theme_constant_override("separation", 10)
	right.add_child(_grid)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_status)
	if not embedded:
		var close := Button.new()
		close.text = "Fertig"
		close.pressed.connect(_close)
		right.add_child(close)
	var timer := Timer.new()
	timer.wait_time = 1.0
	timer.autostart = true
	timer.timeout.connect(_tick)
	add_child(timer)
	CosmeticProgress.changed.connect(_update_preview)
	_load()


func _draw() -> void:
	if not embedded:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.8))


func _load() -> void:
	_status.text = "Lade den Shop …"
	_status.modulate = Color.WHITE
	var r: Dictionary = await Account.shop()
	if not is_inside_tree():
		return
	if not r.ok:
		_error(r.message)
		return
	_status.text = "Mongo-Münzen gibt es im Battle Pass. Klick auf ein Stück, um es anzuprobieren."
	_status.modulate = Color(1, 1, 1, 0.6)
	_show_offer(r.data)


func _show_offer(data: Dictionary) -> void:
	_coins = int(data.get("coins", 0))
	_next_rotation = int(data.get("next_rotation_at", 0))
	_clock_offset = int(data.get("server_time", Time.get_unix_time_from_system())) - int(Time.get_unix_time_from_system())
	_tick()
	for box: Container in [_featured, _grid]:
		for child in box.get_children():
			child.queue_free()
	for item: Dictionary in data.get("items", []):
		var cosmetic := CosmeticStats.find_item(String(item.get("id", "")))
		if cosmetic == null:
			continue
		var big := bool(item.get("featured", false))
		(_featured if big else _grid).add_child(_make_card(cosmetic, int(item.get("price", 0)),
				bool(item.get("owned", false)), big))


func _make_card(cosmetic: Unlockable, price: int, owned: bool, big: bool) -> Button:
	var card := Button.new()
	card.custom_minimum_size = BIG if big else SMALL
	var style := StyleBoxFlat.new()
	style.bg_color = cosmetic.rarity_color().darkened(0.72)
	style.set_corner_radius_all(10)
	style.border_color = GREEN if owned else cosmetic.rarity_color()
	style.set_border_width_all(3 if big else 2)
	var hover := style.duplicate()
	hover.bg_color = cosmetic.rarity_color().darkened(0.55)
	card.add_theme_stylebox_override("normal", style)
	card.add_theme_stylebox_override("hover", hover)
	card.add_theme_stylebox_override("pressed", hover)
	card.add_theme_stylebox_override("focus", hover)
	card.pressed.connect(_select.bind(cosmetic))
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_KEEP_SIZE, 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 2)
	card.add_child(col)
	if big:
		col.add_child(_text("TOP-ANGEBOT", 14, GOLD))
	var picture := TextureRect.new()
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_thumbs.fill(picture, cosmetic, false, "" if cosmetic.is_emote() else cosmetic.slot)
	col.add_child(picture)
	var name_label := _text(cosmetic.title, 22 if big else 17, Color.WHITE)
	name_label.clip_text = true  # Mindestbreite 0, sonst drückt ein langer Name die Karte auf
	col.add_child(name_label)
	name_label.resized.connect(_fit_name.bind(name_label, 22 if big else 17))
	card.tooltip_text = cosmetic.title
	col.add_child(_text("%s · %s" % [cosmetic.rarity_name(), _kind(cosmetic)], 14, cosmetic.rarity_color()))
	var action := Button.new()
	action.custom_minimum_size.y = 36
	if owned and cosmetic.is_emote():
		var on_wheel := CosmeticProgress.get_emote_wheel().has(cosmetic.id)
		action.text = "Auf dem Rad ✓" if on_wheel else "Aufs Emote-Rad"
		action.disabled = on_wheel
		action.pressed.connect(_put_on_wheel.bind(cosmetic))
	elif owned:
		var worn: bool = CosmeticProgress.get_equipped().get(cosmetic.slot, "") == cosmetic.id
		action.text = "Angezogen ✓" if worn else "Anziehen"
		action.disabled = worn
		action.pressed.connect(_wear.bind(cosmetic))
	else:
		action.text = Loc.n("%d Münzen", "%d Münzen", price) % price
		if price > _coins:
			action.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
			action.tooltip_text = tr("Dafür fehlen dir noch %d Münzen.") % (price - _coins)
		else:
			action.add_theme_color_override("font_color", GOLD)
		action.pressed.connect(_buy.bind(cosmetic, price))
	col.add_child(action)
	card.set_meta(&"cosmetic_id", cosmetic.id)
	return card


## Art des Stücks für die Karte, z. B. „Haare & Hüte“ oder „Emote“.
func _kind(item: Unlockable) -> String:
	return "Emote" if item.is_emote() else tr(Cosmetic.SLOT_NAMES.get(item.slot, item.slot), "Fach") # noloc


## Anprobieren: Stück an der großen Figur zeigen, ein Emote vorführen.
func _select(cosmetic: Unlockable) -> void:
	_try_on = cosmetic
	_update_preview()
	if _preview.character == null:
		return
	if cosmetic.is_emote():
		_preview.character.play_emote(cosmetic)
	else: # Stück mit eigenem Emote (z. B. Beethoven): gleich vorführen
		_preview.character.play_emote(EmoteRegistry.worn_emote({ cosmetic.slot: cosmetic.id }))


func _update_preview() -> void:
	if _preview.character == null:
		return
	var outfit := CosmeticProgress.get_equipped()
	var slot := "hair"
	_try_label.text = ""
	if _try_on:
		if not _try_on.is_emote():
			outfit[_try_on.slot] = _try_on.id
			slot = _try_on.slot
		var owned := CosmeticProgress.is_unlocked(_try_on)
		_try_label.text = ("%s – %s" % [tr(_try_on.title), tr(_try_on.description)]) if owned \
				else tr("Anprobe: %s – %s") % [tr(_try_on.title), tr(_try_on.description)]
	_preview.show_outfit(outfit, slot)


## Gekauftes Emote auf den ersten freien Platz des Rads legen (belegt wird es im Spind).
func _put_on_wheel(emote: Unlockable) -> void:
	if CosmeticProgress.add_to_wheel(emote.id):
		_status.text = tr("%s liegt jetzt auf deinem Emote-Rad.") % tr(emote.title)
		_status.modulate = GREEN
	else:
		_error("Dein Emote-Rad ist voll. Mach im Spind unter „Emotes“ einen Platz frei.")
	_load.call_deferred()


func _wear(cosmetic: Unlockable) -> void:
	CosmeticProgress.equip(cosmetic.slot, cosmetic.id)
	_try_on = cosmetic
	_status.text = tr("%s angezogen.") % tr(cosmetic.title)
	_status.modulate = GREEN
	_load.call_deferred()


func _buy(cosmetic: Unlockable, price: int) -> void:
	if _busy:
		return
	_select(cosmetic)
	if price > _coins:
		_error(tr("Für %s fehlen dir noch %d Münzen.") % [tr(cosmetic.title), price - _coins])
		return
	_busy = true
	_status.text = tr("Kaufe %s …") % tr(cosmetic.title)
	_status.modulate = Color.WHITE
	var r: Dictionary = await Account.buy(cosmetic.id, price)
	_busy = false
	if not is_inside_tree():
		return
	if not r.ok:
		_error(r.message)
		if r.error in ["price_changed", "already_owned", "not_today"]:
			_load()
		return
	_show_offer(r.data)
	NetworkManager.request_unlock_refresh() # der Spielserver prüft Emotes: Neues gleich bekannt machen
	_status.text = (tr("%s gehört jetzt dir! Ist auf deinem Emote-Rad Platz, liegt es schon darauf.") if cosmetic.is_emote()
			else tr("%s gehört jetzt dir! Mit „Anziehen“ trägst du es.")) % tr(cosmetic.title)
	_status.modulate = GREEN


func _tick() -> void:
	if _next_rotation <= 0:
		_countdown.text = ""
		return
	var left := _next_rotation - (int(Time.get_unix_time_from_system()) + _clock_offset)
	if left <= 0:
		_next_rotation = 0
		_load()
		return
	_countdown.text = tr("Neues Angebot in %d:%02d:%02d") % [left / 3600, (left / 60) % 60, left % 60]


## Lange Namen nicht abschneiden: Schrift verkleinern, bis der Name in eine Zeile passt,
## sonst in kleinster Größe auf höchstens zwei Zeilen umbrechen.
func _fit_name(label: Label, max_size: int) -> void:
	var width := label.size.x
	if width <= 1.0:
		return
	var font := label.get_theme_font("font")
	var min_size := 12
	var font_size := max_size
	while font_size > min_size and font.get_string_size(tr(label.text), HORIZONTAL_ALIGNMENT_LEFT, -1,
			font_size).x > width:
		font_size -= 1
	var fits := font.get_string_size(tr(label.text), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width
	label.add_theme_font_size_override("font_size", font_size)
	var wrap := TextServer.AUTOWRAP_OFF if fits else TextServer.AUTOWRAP_WORD_SMART
	if label.autowrap_mode != wrap:
		label.autowrap_mode = wrap
		label.max_lines_visible = -1 if fits else 2


func _text(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _error(text: String) -> void:
	_status.text = text
	_status.modulate = ERROR_COLOR


func _unhandled_input(event: InputEvent) -> void:
	if not embedded and visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	closed.emit()
	queue_free()
