extends Control
## Shop (docs/plan-konten.md, Etappe 7/7b): links die eigene Figur groß zum Anprobieren, rechts das
## Angebot des Tages (rotiert täglich um 0 Uhr): oben zwei große Kacheln, darunter die übrigen.
## Klick auf eine Kachel probiert an; kaufen mit Mongo-Münzen; anziehen nur, was man besitzt.
## Angebot, Preise und Münzstand kommen vom Konto-Dienst (/v1/shop), gekauft wird dort.
## Auch Emotes gibt es hier: Anprobe = die Figur führt es vor, gekauft liegt es auf dem Emote-Rad.
## Mit dem Controller ist jede Karte ein einziger Halt: Hinsteuern probiert an, A kauft (mit Rückfrage) oder zieht an.

signal closed
## Das Angebot steht neu da
signal filled

const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const CosmeticThumbs := preload("res://ui/cosmetic_thumbs.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const PadGlyph := preload("res://ui/pad_glyph.gd")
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
## So lange liegt der Fokus auf einer Karte, bis die Figur das Stück anprobiert: Beim schnellen Durchlaufen soll es nicht ruckeln
const TRY_DELAY := 0.15

## In der Reiterleiste (Standard seit 7b); als Fenster mit Abdunkeln und „Fertig“, wenn false.
var embedded := false
## Dorthin führt das Steuerkreuz von der oberen Reihe nach oben (Reiter der Leiste)
var above: Control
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
var _idle := false # unten steht nur die Erklärung, keine Meldung
var _question: Control = null # offene Rückfrage vor dem Kauf
var _hints: HBoxContainer
var _act_hint: HBoxContainer
var _try_timer: Timer
## Karte, auf der der Fokus zuletzt lag
var _marked := ""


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
	_hints = HBoxContainer.new()
	_hints.alignment = BoxContainer.ALIGNMENT_CENTER
	_hints.add_theme_constant_override("separation", 18)
	left.add_child(_hints)
	_act_hint = PadGlyph.hint(&"a", "")
	_hints.add_child(_act_hint)
	_hints.add_child(PadGlyph.hint(&"b", "Zurück"))
	_hints.add_child(PadGlyph.hint(&"rs", "Drehen"))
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
		MenuPad.window(self)
		var close := Button.new()
		close.text = "Fertig"
		close.pressed.connect(_close)
		right.add_child(close)
	var timer := Timer.new()
	timer.wait_time = 1.0
	timer.autostart = true
	timer.timeout.connect(_tick)
	add_child(timer)
	_try_timer = Timer.new()
	_try_timer.one_shot = true
	_try_timer.wait_time = TRY_DELAY
	_try_timer.timeout.connect(_try_marked)
	add_child(_try_timer)
	CosmeticProgress.changed.connect(_update_preview)
	add_to_group(MenuPad.DEVICE)
	pad_changed()
	_load()


func _draw() -> void:
	if not embedded:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.8))


## quiet: Die Meldung, die unten steht, bleibt (nach dem Anziehen).
func _load(quiet := false) -> void:
	if not quiet:
		_say("Lade den Shop …", Color.WHITE)
	var r: Dictionary = await Account.shop()
	if not is_inside_tree():
		return
	if not r.ok:
		_error(r.message)
		return
	if not quiet:
		_explain()
	_show_offer(r.data)


func _show_offer(data: Dictionary) -> void:
	_coins = int(data.get("coins", 0))
	_next_rotation = int(data.get("next_rotation_at", 0))
	_clock_offset = int(data.get("server_time", Time.get_unix_time_from_system())) - int(Time.get_unix_time_from_system())
	_tick()
	var marked := _card_of(get_viewport().gui_get_focus_owner()) if MenuPad.using else null
	var marked_id: String = marked.get_meta(&"cosmetic_id") if marked else ""
	for box: Container in [_featured, _grid]:
		for child in box.get_children():
			box.remove_child(child) # sonst stehen alte und neue Karten ein Bild lang nebeneinander
			child.queue_free()
	for item: Dictionary in data.get("items", []):
		var cosmetic := CosmeticStats.find_item(String(item.get("id", "")))
		if cosmetic == null:
			continue
		var big := bool(item.get("featured", false))
		(_featured if big else _grid).add_child(_make_card(cosmetic, int(item.get("price", 0)),
				bool(item.get("owned", false)), big))
	_link_cards()
	if marked: # dasselbe Stück, nach einem Wechsel des Angebots das erste
		var card := first_focus()
		for other in _cards():
			if other.get_meta(&"cosmetic_id") == marked_id:
				card = other
		if card:
			card.grab_focus()
	filled.emit()


func _cards() -> Array[Button]:
	var cards: Array[Button] = []
	for box: Container in [_featured, _grid]:
		for card in box.get_children():
			cards.append(card)
	return cards


## Karte, auf oder in der dieses Element liegt.
func _card_of(control: Control) -> Button:
	for card in _cards():
		if control and (card == control or card.is_ancestor_of(control)):
			return card
	return null


## Hier landet man von der Reiterleiste aus: oben links, von ihren rechten Knöpfen aus oben rechts.
func first_focus(right := false) -> Control:
	for box: Container in [_featured, _grid]:
		if box.get_child_count() > 0:
			return box.get_child(-1 if right else 0)
	return null


## Der Controller wurde übernommen oder weggelegt.
func pad_changed() -> void:
	_hints.visible = MenuPad.using
	var inside := _card_of(get_viewport().gui_get_focus_owner())
	if inside and MenuPad.using:
		inside.grab_focus() # lag er auf dem Knopf in der Karte: den gibt es für den Controller nicht
	_link_cards()
	_update_hint()
	if _idle:
		_explain()


## Wege des Steuerkreuzes. Von selbst nähme Godot das nächstgelegene Element, und das ist hier fast immer das falsche: Die
## Karten sind verschieden groß, und in jeder steckt noch ein Knopf. Mit dem Controller führt deshalb jede Richtung zur
## Nachbarkarte, am Rand bleibt der Fokus stehen. Mit der Tastatur geht es wie immer von der Karte nach unten zum Knopf.
func _link_cards() -> void:
	var rows: Array = [_featured, _grid].map(func(box: Container) -> Array: return box.get_children()).filter(
			func(row: Array) -> bool: return not row.is_empty())
	for r in rows.size():
		var row: Array = rows[r]
		for i in row.size():
			var card: Button = row[i]
			var action: Button = card.get_meta(&"action")
			action.focus_mode = Control.FOCUS_NONE if MenuPad.using else Control.FOCUS_ALL
			if not MenuPad.using:
				card.focus_neighbor_left = NodePath()
				card.focus_neighbor_right = NodePath()
				card.focus_neighbor_top = NodePath()
				card.focus_neighbor_bottom = card.get_path_to(action)
				action.focus_neighbor_top = action.get_path_to(card)
				continue
			card.focus_neighbor_left = card.get_path_to(row[maxi(i - 1, 0)])
			card.focus_neighbor_right = card.get_path_to(row[mini(i + 1, row.size() - 1)])
			var up: Control = _beside(rows[r - 1], i, row.size()) if r > 0 else above if above else card
			card.focus_neighbor_top = card.get_path_to(up)
			card.focus_neighbor_bottom = card.get_path_to(_beside(rows[r + 1], i, row.size()) if r + 1 < rows.size() else card)


## Karte einer anderen Reihe, die unter bzw. über Nummer index von count steht.
func _beside(row: Array, index: int, count: int) -> Control:
	return row[index * row.size() / count]


func _on_marked(card: Button) -> void:
	if not MenuPad.using:
		return
	_update_hint()
	var id: String = card.get_meta(&"cosmetic_id")
	if id == _marked:
		return
	_marked = id
	_try_timer.start()
	if not _idle and not _busy:
		_explain() # die Meldung galt dem Stück davor


func _try_marked() -> void:
	var card := _card_of(get_viewport().gui_get_focus_owner())
	if card and MenuPad.using and (_try_on == null or _try_on.id != card.get_meta(&"cosmetic_id")):
		_select(card.get_meta(&"item"))


## Was A auf der Karte tut, steht neben dem Knopfzeichen.
func _update_hint() -> void:
	var card := _card_of(get_viewport().gui_get_focus_owner())
	var text: String = card.get_meta(&"act") if card else "Auswählen"
	_act_hint.visible = text != ""
	(_act_hint.get_child(1) as Label).text = text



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
	card.pressed.connect(_on_card_pressed.bind(card, cosmetic))
	card.focus_entered.connect(_on_marked.bind(card))
	card.focus_exited.connect(_update_hint.call_deferred)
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
	name_label.resized.connect(PartyTheme.fit_name.bind(name_label, 22 if big else 17))
	card.tooltip_text = cosmetic.title
	col.add_child(_text("%s · %s" % [cosmetic.rarity_name(), _kind(cosmetic)], 14, cosmetic.rarity_color()))
	var action := Button.new()
	action.custom_minimum_size.y = 36
	var act := "Kaufen" # loc
	if owned and cosmetic.is_emote():
		var on_wheel := CosmeticProgress.get_emote_wheel().has(cosmetic.id)
		action.text = "Auf dem Rad ✓" if on_wheel else "Aufs Emote-Rad"
		action.disabled = on_wheel
		act = "" if on_wheel else "Aufs Emote-Rad" # loc
		action.pressed.connect(_put_on_wheel.bind(cosmetic))
	elif owned:
		var worn: bool = CosmeticProgress.get_equipped().get(cosmetic.slot, "") == cosmetic.id
		action.text = "Angezogen ✓" if worn else "Anziehen"
		action.disabled = worn
		act = "" if worn else "Anziehen" # loc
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
	card.set_meta(&"item", cosmetic)
	card.set_meta(&"price", 0 if owned else price)
	card.set_meta(&"action", action) # Wege dorthin: _link_cards
	card.set_meta(&"act", act)
	return card


## Klick probiert an. A tut, was auf dem Knopf der Karte steht (anprobiert ist das Stück schon).
func _on_card_pressed(card: Button, cosmetic: Unlockable) -> void:
	if not MenuPad.using:
		_select(cosmetic)
		return
	if _busy:
		return
	if _try_on != cosmetic:
		_select(cosmetic)
	var price: int = card.get_meta(&"price")
	if price > 0 and price <= _coins:
		_ask(cosmetic, price)
	elif price > 0:
		_buy(cosmetic, price) # sagt, wie viel fehlt
	elif card.get_meta(&"act") != "":
		(card.get_meta(&"action") as Button).pressed.emit()


## Rückfrage vor dem Kauf mit dem Controller: Dort ist A zugleich der Knopf, mit dem man alles andere auswählt.
func _ask(cosmetic: Unlockable, price: int) -> void:
	_question = Control.new()
	_question.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_question.mouse_filter = Control.MOUSE_FILTER_STOP
	var dark := ColorRect.new()
	dark.color = Color(0, 0, 0, 0.6)
	dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_question.add_child(dark)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_question.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", PartyTheme.box(Color(PartyTheme.NIGHT, 1.0), cosmetic.rarity_color(), 2, 16, 26, 20))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	panel.add_child(box)
	var text := _text(tr("%s für %s kaufen?") % [tr(cosmetic.title), Loc.n("%d Münzen", "%d Münzen", price) % price], 22, Color.WHITE)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(text)
	var rest := _text(tr("Danach hast du noch %d.") % (_coins - price), 16, Color(1, 1, 1, 0.7))
	rest.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(rest)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var yes := Button.new()
	yes.text = "Kaufen"
	yes.pressed.connect(func() -> void:
		_close_question()
		_buy(cosmetic, price))
	var no := Button.new()
	no.text = "Abbrechen"
	no.pressed.connect(_close_question)
	for button: Button in [yes, no]:
		button.custom_minimum_size = Vector2(170, 46)
		row.add_child(button)
	for button: Button in [yes, no]: # am Rand bleibt der Fokus stehen
		button.focus_neighbor_left = button.get_path_to(yes)
		button.focus_neighbor_right = button.get_path_to(no)
	MenuPad.window(_question, _close_question)
	MenuPad.first(yes)
	add_child(_question)
	yes.grab_focus()


func _close_question() -> void:
	if is_instance_valid(_question):
		_question.queue_free()
	_question = null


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
		_say(tr("%s liegt jetzt auf deinem Emote-Rad.") % tr(emote.title), GREEN)
	else:
		_error("Dein Emote-Rad ist voll. Mach im Spind unter „Emotes“ einen Platz frei.")
	_load.call_deferred(true)


func _wear(cosmetic: Unlockable) -> void:
	CosmeticProgress.equip(cosmetic.slot, cosmetic.id)
	_try_on = cosmetic
	_say(tr("%s angezogen.") % tr(cosmetic.title), GREEN)
	_load.call_deferred(true)


func _buy(cosmetic: Unlockable, price: int) -> void:
	if _busy:
		return
	_select(cosmetic)
	if price > _coins:
		_error(tr("Für %s fehlen dir noch %d Münzen.") % [tr(cosmetic.title), price - _coins])
		return
	_busy = true
	_say(tr("Kaufe %s …") % tr(cosmetic.title), Color.WHITE)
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
	_say((tr("%s gehört jetzt dir! Ist auf deinem Emote-Rad Platz, liegt es schon darauf.") if cosmetic.is_emote()
			else tr("%s gehört jetzt dir! Mit „Anziehen“ trägst du es.")) % tr(cosmetic.title), GREEN)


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


func _text(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _error(text: String) -> void:
	_say(text, ERROR_COLOR)


func _say(text: String, color: Color) -> void:
	_idle = false
	_status.text = text
	_status.modulate = color


func _explain() -> void:
	_say("Mongo-Münzen gibt es im Battle Pass." if MenuPad.using
			else "Mongo-Münzen gibt es im Battle Pass. Klick auf ein Stück, um es anzuprobieren.", Color(1, 1, 1, 0.6))
	_idle = true


func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(_question) and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_question()
	elif not embedded and visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	closed.emit()
	queue_free()
