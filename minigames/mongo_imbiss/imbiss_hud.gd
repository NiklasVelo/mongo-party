extends Control
## Bildschirm des Mongo-Imbiss nach dem Börsen-Prinzip: unten in der Mitte eine große Anzeige mit der
## Bestellung des vordersten Kunden (farbige Kacheln, Geduld als Ampelbalken) und genau drei Knöpfen
## (Wurst rot, Pommes gelb, Limo blau). Mit Ratten in der Bude ersetzt ein roter Knopf „Ratten
## verjagen“ die drei. Rechts die Rangliste (Kasse und Schlange) und darunter ein Rattenknopf; die
## Ratten gehen an den reichsten Gegner. Zeigt nur an und meldet Klicks per Signal; was gilt, entscheidet der Server
## (mongo_imbiss.gd).

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const Rules := preload("res://minigames/mongo_imbiss/imbiss_rules.gd")

enum Action { SERVE, CHASE, RATS }

## kind: Action, arg: Gericht (SERVE) oder Ziel (RATS), sonst 0.
signal action_pressed(kind: int, arg: int)

const ROWS := 12
const KEEP_LINES := 3
const RIGHT_W := 250.0
const ORDER_W := 700.0
const ORDER_H := 196.0
const TILE := 64.0
const RAT_BUTTON_COLOR := Color(0.5, 0.3, 0.2)
const CHASE_COLOR := Color(0.78, 0.16, 0.12)
## Tastatur-Kürzel (Aktionen der Tastenbelegung, damit eigene Belegungen gelten): die drei Gerichte liegen auf den Tasten
## so nebeneinander wie auf dem Bildschirm. T und 1 bis 8 bleiben den Emotes, Esc dem Menü.
const SERVE_KEYS: Array[StringName] = [&"move_left", &"move_back", &"move_right"]
const CHASE_KEY := &"jump"
const RATS_KEY := &"interact"

var serve_buttons: Array[Button] = []
var chase_button: Button
var rat_button: Button
var _caps: Array[KeyCap] = []
var _title: Label
var _rush: Label
var _cash: Label
var _cash_caption: Label
var _feedback: Label
var _feedback_left := 0.0
var _order_title: Label
var _tiles: Array[ItemIcon] = []
var _patience: ProgressBar
var _patience_style: StyleBoxFlat
var _next_label: Label
var _next_icons: Array[QueueDots] = []
var _rank_names: Array[Label] = []
var _rank_values: Array[Label] = []
var _rank_dots: Array[QueueDots] = []
var _rank_rows: Array[HBoxContainer] = []
var _rat_hint: Label
var _rat_target := 0
var _news_lines: Array[Label] = []
var _warning: Label
var _rush_on := false
var _chase_pulse := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_title = _label(26, HORIZONTAL_ALIGNMENT_CENTER)
	PartyTheme.make_title(_title, 26, Color.WHITE)
	_title.add_theme_stylebox_override("normal", PartyTheme.box(Color(PartyTheme.NIGHT, 0.88), PartyTheme.VIOLET, 2, 12, 14.0, 3.0))
	add_child(_title)
	_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_title.offset_left = -100
	_title.offset_right = 100
	_title.offset_top = 6
	_title.offset_bottom = 46

	# Zwischen den Meldungen links (bis x = 516) und der Rangliste rechts
	_rush = _label(19, HORIZONTAL_ALIGNMENT_CENTER)
	PartyTheme.make_title(_rush, 19)
	_rush.add_theme_color_override("font_color", Color(1, 0.8, 0.3))
	_rush.text = "ANSTURM!  Mehr Kunden, größere Bestellungen"
	_rush.visible = false
	add_child(_rush)
	_rush.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_rush.offset_left = -118
	_rush.offset_right = 376
	_rush.offset_top = 50
	_rush.offset_bottom = 82

	# Meldungen oben links, ohne Kasten
	for i in KEEP_LINES:
		var line := _label(15)
		line.clip_text = true
		add_child(line)
		line.position = Vector2(16, HudKit.BELOW_ROUND + i * 25)
		line.size = Vector2(500, 23)
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_news_lines.append(line)

	_build_ranking()
	_build_order()
	# Am Controller liegt der Rahmen von selbst auf den Gerichten bzw. auf „Ratten verjagen“
	MenuPad.first(serve_buttons[1])
	MenuPad.first(chase_button)

	_warning = _label(30, HORIZONTAL_ALIGNMENT_CENTER)
	PartyTheme.make_title(_warning, 28)
	_warning.add_theme_color_override("font_color", Color(1, 0.35, 0.25))
	_warning.add_theme_constant_override("outline_size", 10)
	_warning.visible = false
	add_child(_warning)
	_warning.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_warning.offset_left = -ORDER_W / 2.0 - RIGHT_W / 2.0
	_warning.offset_right = ORDER_W / 2.0 - RIGHT_W / 2.0
	_warning.offset_top = -ORDER_H - 56
	_warning.offset_bottom = -ORDER_H - 18


func _build_ranking() -> void:
	var rank := _panel(self)
	rank.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	rank.offset_left = -RIGHT_W - 8
	rank.offset_right = -8
	rank.offset_top = 50
	rank.offset_bottom = 50 # wächst mit dem Inhalt nach unten
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	rank.add_child(box)
	var title := _label(15)
	title.text = "Kasse   ·   Schlange"
	title.modulate = Color(1, 0.85, 0.4)
	box.add_child(title)
	for i in ROWS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		box.add_child(row)
		var name_label := _label(13)
		name_label.clip_text = true
		name_label.custom_minimum_size.x = 110
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var value_label := _label(13, HORIZONTAL_ALIGNMENT_RIGHT)
		value_label.custom_minimum_size.x = 48
		row.add_child(value_label)
		var dots := QueueDots.new()
		dots.custom_minimum_size = Vector2(52, 16)
		dots.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(dots)
		_rank_names.append(name_label)
		_rank_values.append(value_label)
		_rank_dots.append(dots)
		_rank_rows.append(row)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	box.add_child(gap)
	rat_button = _button("", RIGHT_W - 16, 54, RAT_BUTTON_COLOR, 17)
	rat_button.pressed.connect(func() -> void:
		if _rat_target != 0:
			action_pressed.emit(Action.RATS, _rat_target))
	box.add_child(rat_button)
	_add_cap(rat_button, RATS_KEY)
	for state: String in ["normal", "hover", "pressed", "disabled"]: # Text rechts neben der Tastenkappe
		(rat_button.get_theme_stylebox(state) as StyleBoxFlat).content_margin_left = 34
	_rat_hint = _label(12, HORIZONTAL_ALIGNMENT_CENTER)
	_rat_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rat_hint.custom_minimum_size.x = RIGHT_W - 16
	_rat_hint.text = "Sie klauen beim Reichsten für dich und verscheuchen seine Kunden."
	box.add_child(_rat_hint)


func _build_order() -> void:
	var panel := _panel(self)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	# etwas nach links, damit rechts Platz für die Rangliste bleibt
	panel.offset_left = -ORDER_W / 2.0 - RIGHT_W / 2.0
	panel.offset_right = ORDER_W / 2.0 - RIGHT_W / 2.0
	panel.offset_top = -ORDER_H - 8
	panel.offset_bottom = -8
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	top.custom_minimum_size.y = 96
	column.add_child(top)

	var money_box := VBoxContainer.new()
	money_box.custom_minimum_size.x = 140
	money_box.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(money_box)
	_cash_caption = _label(15, HORIZONTAL_ALIGNMENT_CENTER)
	_cash_caption.text = "Deine Kasse"
	money_box.add_child(_cash_caption)
	_cash = _label(34, HORIZONTAL_ALIGNMENT_CENTER)
	PartyTheme.make_title(_cash, 30)
	_cash.add_theme_color_override("font_color", Color(1, 0.9, 0.4))
	money_box.add_child(_cash)
	_feedback = _label(17, HORIZONTAL_ALIGNMENT_CENTER)
	_feedback.custom_minimum_size.y = 22
	money_box.add_child(_feedback)

	var order_box := VBoxContainer.new()
	order_box.add_theme_constant_override("separation", 4)
	order_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(order_box)
	_order_title = _label(15, HORIZONTAL_ALIGNMENT_CENTER)
	order_box.add_child(_order_title)
	var tiles := HBoxContainer.new()
	tiles.alignment = BoxContainer.ALIGNMENT_CENTER
	tiles.add_theme_constant_override("separation", 8)
	order_box.add_child(tiles)
	for i in Rules.MAX_PER_ITEM:
		var tile := ItemIcon.new()
		tile.custom_minimum_size = Vector2(TILE, TILE)
		tile.tile = true
		tiles.add_child(tile)
		_tiles.append(tile)
	_patience = ProgressBar.new()
	_patience.show_percentage = false
	_patience.custom_minimum_size = Vector2(260, 10)
	_patience.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_patience.max_value = 1.0
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.2, 0.2, 0.22)
	back.set_corner_radius_all(4)
	_patience.add_theme_stylebox_override("background", back)
	_patience_style = StyleBoxFlat.new()
	_patience_style.set_corner_radius_all(4)
	_patience_style.bg_color = Rules.PATIENCE_COLORS[0]
	_patience.add_theme_stylebox_override("fill", _patience_style)
	order_box.add_child(_patience)

	var next_box := VBoxContainer.new()
	next_box.custom_minimum_size.x = 120
	next_box.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(next_box)
	_next_label = _label(14, HORIZONTAL_ALIGNMENT_CENTER)
	_next_label.text = "Schlange"
	next_box.add_child(_next_label)
	var dots := QueueDots.new()
	dots.custom_minimum_size = Vector2(104, 26)
	dots.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	next_box.add_child(dots)
	_next_icons.append(dots)

	# Drei große Knöpfe, mit Ratten stattdessen einer
	var buttons := Control.new()
	buttons.custom_minimum_size = Vector2(ORDER_W - 16, 74)
	column.add_child(buttons)
	var width := (ORDER_W - 16 - 2 * 10) / 3.0
	for item in 3:
		var button := _button(tr(Rules.ITEM_NAMES[item]).to_upper(), width, 74, Rules.ITEM_COLORS[item].darkened(0.25), 24)
		button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		button.position = Vector2(item * (width + 10), 0)
		button.size = Vector2(width, 74)
		var icon := ItemIcon.new()
		icon.item = item
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.position = Vector2(10, 5)
		icon.size = Vector2(64, 64)
		button.add_child(icon)
		var index := item
		button.pressed.connect(func() -> void: action_pressed.emit(Action.SERVE, index))
		buttons.add_child(button)
		serve_buttons.append(button)
		_add_cap(button, SERVE_KEYS[item], true)
	chase_button = _button("", ORDER_W - 16, 74, CHASE_COLOR, 28)
	chase_button.position = Vector2.ZERO
	chase_button.size = Vector2(ORDER_W - 16, 74)
	chase_button.visible = false
	chase_button.pressed.connect(func() -> void: action_pressed.emit(Action.CHASE, 0))
	buttons.add_child(chase_button)
	_add_cap(chase_button, CHASE_KEY)


func _process(delta: float) -> void:
	if _warning.visible:
		_warning.modulate.a = 0.55 + 0.45 * absf(sin(Time.get_ticks_msec() / 160.0))
	if _rush.visible:
		_rush.modulate.a = 0.7 + 0.3 * absf(sin(Time.get_ticks_msec() / 250.0))
	if chase_button.visible:
		_chase_pulse += delta
		chase_button.scale = Vector2.ONE * (1.0 + 0.015 * sin(_chase_pulse * 14.0))
		chase_button.pivot_offset = chase_button.size / 2.0
	if _feedback_left > 0.0:
		_feedback_left -= delta
		_feedback.modulate.a = clampf(_feedback_left / 0.4, 0.0, 1.0)


# --- Von außen -------------------------------------------------------------------------

## Am Controller: Steuerkreuz und A bedienen diese Anzeige, B tut nichts. Aus, sobald es nichts mehr zu wählen gibt, sonst hielte
## sie den Controller auf der Ergebnistafel fest.
func set_pad(on: bool) -> void:
	if on == is_in_group(MenuPad.WINDOW):
		return
	if on:
		MenuPad.window(self, func() -> void: pass)
	else:
		remove_from_group(MenuPad.WINDOW)


## Tastatur: drückt den Knopf, zu dem die Taste gehört, genau wie ein Klick (gesperrt bleibt gesperrt). true, wenn die Taste
## hierher gehört; dann darf sie nicht noch den Knopf auslösen, auf dem zuletzt geklickt wurde.
func press_key(event: InputEventKey) -> bool:
	var button: Button = null
	for item in SERVE_KEYS.size():
		if event.is_action(SERVE_KEYS[item]):
			button = serve_buttons[item]
	if event.is_action(CHASE_KEY):
		button = chase_button
	elif event.is_action(RATS_KEY):
		button = rat_button
	if button == null:
		return false
	if event.pressed and not event.echo and button.is_visible_in_tree() and not button.disabled:
		button.pressed.emit()
		button.modulate = Color(1.6, 1.6, 1.6)
		create_tween().tween_property(button, "modulate", Color.WHITE, 0.15)
	return true


## Anderes Eingabegerät (pad_play.gd): Am Controller gelten die Tasten nicht, dort wandert der Rahmen.
func refill_keys() -> void:
	for cap in _caps:
		cap.fill()


func _add_cap(button: Button, action: StringName, corner := false) -> void:
	var cap := KeyCap.new()
	cap.action = action
	button.add_child(cap)
	cap.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT if corner else Control.PRESET_CENTER_LEFT)
	cap.offset_left = -7.0 if corner else 8.0
	cap.offset_top = 5.0 if corner else -11.0
	cap.corner = corner
	cap.fill()
	_caps.append(cap)


func set_time(seconds: float, open: bool, rush: bool) -> void:
	_title.text = tr("Noch %d s") % ceili(seconds) if open else "Feierabend"
	_rush_on = rush and open
	_rush.visible = _rush_on


## Eigene Bude. line: Schlange wie Rules.line_of (die vorderste Bestellung schon mit eigener Vorhersage),
## can_act: Teilnehmer und der Markt ist offen. spectator: zuschauen.
func set_stand(cash: float, line: Array, rats: int, incoming: float, safe: float, can_act: bool,
		spectator := false) -> void:
	_cash.text = "–" if spectator else money(cash)
	_cash_caption.text = "Du schaust zu" if spectator else "Deine Kasse"
	_next_icons[0].count = maxi(0, line.size() - 1)
	_next_label.text = tr("Dahinter: %d") % maxi(0, line.size() - 1)
	var front: Dictionary = line[0] if not line.is_empty() else {}
	var items: Array = [] # [Gericht, erledigt]
	if not front.is_empty():
		var order: PackedInt32Array = front["order"]
		var done: PackedInt32Array = front["done"]
		for item in 3:
			for n in order[item]:
				items.append([item, n < done[item]])
	for i in _tiles.size():
		_tiles[i].visible = i < items.size()
		if i < items.size():
			_tiles[i].item = items[i][0]
			_tiles[i].done = items[i][1]
			_tiles[i].queue_redraw()
	if spectator:
		_order_title.text = ""
	elif rats > 0:
		_order_title.text = "Mit Ratten kauft keiner!"
	elif front.is_empty():
		_order_title.text = "Noch kein Kunde da …"
	elif front.get("walk", 0.0) > 0.0:
		_order_title.text = "Der Kunde kommt gleich …"
	else:
		_order_title.text = "Der Kunde will:"
	_patience.visible = not front.is_empty()
	if not front.is_empty():
		_patience.value = front["patience"]
		_patience_style.bg_color = Rules.PATIENCE_COLORS[Rules.patience_level(front["patience"])]
	var ratted := rats > 0 and not spectator
	chase_button.visible = ratted
	chase_button.disabled = not can_act
	chase_button.text = tr("RATTEN VERJAGEN!  (noch %d)") % rats
	for button in serve_buttons:
		button.visible = not ratted
		button.disabled = not can_act or front.is_empty() or front.get("walk", 0.0) > 0.0
	if ratted:
		_warning.text = PadPlay.text("RATTEN! Klick sie weg!") # loc
	elif incoming > 0.0 and not spectator:
		_warning.text = "Ratten kommen zu dir!"
	_warning.visible = can_act and (ratted or incoming > 0.0)
	_rat_hint.visible = not spectator


## Rattenknopf: Ziel (0: keins), dessen Name, Kosten, eigene Wartezeit und ob man es sich leisten kann.
func set_rats(target: int, target_name: String, cost: float, cooldown: float, affordable: bool, can_act: bool) -> void:
	_rat_target = target
	if cooldown > 0.0:
		rat_button.text = tr("Ratten: noch %d s") % ceili(cooldown)
	elif target == 0:
		rat_button.text = "Ratten: kein Ziel"
	else:
		rat_button.text = tr("Ratten zu %s\n(%d T)") % [target_name, roundi(cost)]
	rat_button.disabled = not can_act or target == 0 or cooldown > 0.0 or not affordable


## entries: [[Name, Kasse, Farbe, ist man selbst, Schlange, hat Ratten], …], sortiert.
func set_ranking(entries: Array) -> void:
	for i in ROWS:
		var on := i < entries.size()
		_rank_rows[i].visible = on
		if not on:
			_rank_names[i].text = ""
			_rank_values[i].text = ""
			continue
		var entry: Array = entries[i]
		_rank_names[i].text = "%d. %s%s" % [i + 1, entry[0], "  " + tr("(Ratten!)") if entry[5] else ""]
		_rank_values[i].text = money(entry[1])
		var color: Color = entry[2]
		_rank_names[i].add_theme_color_override("font_color", color.lightened(0.35) if not entry[3] else Color(1, 0.95, 0.5))
		_rank_dots[i].count = entry[4]
		_rank_dots[i].rats = entry[5]


## Kurze Rückmeldung unter der Kasse („+7 T“, „Falsch!“).
func feedback(text: String, color: Color) -> void:
	_feedback.text = text
	_feedback.add_theme_color_override("font_color", color)
	_feedback_left = 1.6
	_feedback.modulate.a = 1.0


func add_news(text: String, color: Color = Color.WHITE) -> void:
	for i in range(_news_lines.size() - 1, 0, -1):
		_news_lines[i].text = _news_lines[i - 1].text
		_news_lines[i].add_theme_color_override("font_color", _news_lines[i - 1].get_theme_color("font_color"))
		_news_lines[i].modulate.a = 1.0 - 0.25 * i
	_news_lines[0].text = text
	_news_lines[0].add_theme_color_override("font_color", color)
	for line in _news_lines: # dunkler Grund nur, wo etwas steht
		if line.text != "" and not line.has_theme_stylebox_override("normal"):
			line.add_theme_stylebox_override("normal", PartyTheme.box(Color(PartyTheme.NIGHT, 0.72), Color.TRANSPARENT, 0, 6, 8.0, 0.0))


## Taler mit Tausenderpunkt, ohne Nachkommastellen.
static func money(value: float) -> String:
	var whole := str(roundi(absf(value)))
	var out := ""
	while whole.length() > 3:
		out = ("," if Languages.decimal_sign() == "." else ".") + whole.right(3) + out
		whole = whole.left(whole.length() - 3)
	return ("-" if value < -0.5 else "") + whole + out + " T"


# --- Aufbau --------------------------------------------------------------------------

func _button(text: String, width: float, height: float, color: Color, font_size := 15) -> Button:
	var button := Button.new()
	button.text = text
	MenuPad.reach(button)
	button.custom_minimum_size = Vector2(width, height)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.clip_text = true
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_outline_color", Color.BLACK)
	button.add_theme_constant_override("outline_size", 5)
	button.add_theme_font_override("font", PartyTheme.TitleFont)
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(10)
		style.set_content_margin_all(8)
		style.content_margin_right = 18
		match state:
			"normal": style.bg_color = color
			"hover": style.bg_color = color.lightened(0.2)
			"pressed": style.bg_color = color.darkened(0.3)
			"disabled": style.bg_color = Color(0.25, 0.25, 0.28, 0.7)
		style.border_color = color.lightened(0.4) if state != "disabled" else Color(0.35, 0.35, 0.38, 0.7)
		style.set_border_width_all(2)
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


func _panel(parent: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(PartyTheme.NIGHT, 0.9)
	style.border_color = PartyTheme.VIOLET
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	panel.clip_contents = true
	parent.add_child(panel)
	return panel


## Ein Gericht als gezeichnetes Symbol (Wurst im Brötchen, Pommestüte, Limobecher); als Kachel mit
## farbigem Grund und Haken, wenn erledigt.
class ItemIcon extends Control:
	var item := 0
	var tile := false
	var done := false

	func _draw() -> void:
		var s := size
		if tile:
			var back := StyleBoxFlat.new()
			back.set_corner_radius_all(10)
			back.bg_color = Rules.ITEM_COLORS[item].darkened(0.55) if not done else Color(0.18, 0.3, 0.18)
			back.border_color = Rules.ITEM_COLORS[item] if not done else Rules.PATIENCE_COLORS[0]
			back.set_border_width_all(3)
			draw_style_box(back, Rect2(Vector2.ZERO, s))
		var u := minf(s.x, s.y) / 64.0
		var c := s / 2.0
		var alpha := 0.35 if done else 1.0
		match item:
			Rules.Item.WURST:
				_round(Rect2(c + Vector2(-24, -2) * u, Vector2(48, 18) * u), 9 * u, Color(0.93, 0.72, 0.42, alpha))
				_round(Rect2(c + Vector2(-28, -12) * u, Vector2(56, 14) * u), 7 * u, Color(Rules.ITEM_COLORS[0], alpha))
				draw_polyline(PackedVector2Array([c + Vector2(-18, -6) * u, c + Vector2(-10, -9) * u, c + Vector2(-2, -4) * u,
						c + Vector2(6, -9) * u, c + Vector2(14, -4) * u, c + Vector2(20, -7) * u]), Color(1, 0.9, 0.1, alpha), 2.5 * u)
			Rules.Item.POMMES:
				for i in 6:
					var x := -15 + i * 6
					draw_rect(Rect2(c + Vector2(x, -24 + (i % 2) * 5) * u, Vector2(4, 24) * u), Color(Rules.ITEM_COLORS[1], alpha))
				draw_colored_polygon(PackedVector2Array([c + Vector2(-20, -6) * u, c + Vector2(20, -6) * u,
						c + Vector2(15, 22) * u, c + Vector2(-15, 22) * u]), Color(0.85, 0.15, 0.15, alpha))
			_:
				draw_line(c + Vector2(4, -14) * u, c + Vector2(12, -28) * u, Color(1, 0.35, 0.45, alpha), 3.5 * u)
				draw_colored_polygon(PackedVector2Array([c + Vector2(-15, -12) * u, c + Vector2(15, -12) * u,
						c + Vector2(11, 24) * u, c + Vector2(-11, 24) * u]), Color(Rules.ITEM_COLORS[2], alpha))
				_round(Rect2(c + Vector2(-17, -16) * u, Vector2(34, 6) * u), 3 * u, Color(0.95, 0.95, 0.95, alpha))
		if done:
			draw_polyline(PackedVector2Array([c + Vector2(-16, 0) * u, c + Vector2(-4, 12) * u, c + Vector2(18, -14) * u]),
					Rules.PATIENCE_COLORS[0], 6 * u)

	func _round(rect: Rect2, radius: float, color: Color) -> void:
		var box := StyleBoxFlat.new()
		box.bg_color = color
		box.set_corner_radius_all(int(radius))
		draw_style_box(box, rect)


## Kleine Tastenkappe auf einem Knopf. Leer am Controller und wenn auf der Aktion keine Taste liegt.
class KeyCap extends Control:
	const HEIGHT := 22.0
	var action := &""
	var corner := false # rechtsbündig in der Ecke
	var text := ""

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func fill() -> void:
		text = ""
		if MenuPad.pad() < 0:
			for event: InputEvent in Keybinds.get_events(action):
				if text == "" and event is InputEventKey:
					text = Keybinds.event_name(event)
		queue_redraw()

	func _draw() -> void:
		if text == "":
			return
		var font := ThemeDB.fallback_font
		var wide := maxf(HEIGHT, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 12.0)
		var box := Rect2(-wide if corner else 0.0, 0.0, wide, HEIGHT)
		draw_style_box(HudKit.Draw.flat(Color(0.93, 0.92, 0.97), 5, Color(0.45, 0.4, 0.58), 1), box)
		draw_string(font, box.position + Vector2(0, 16), text, HORIZONTAL_ALIGNMENT_CENTER, wide, 14, PartyTheme.INK)


## Die Länge einer Schlange als Kästchen (gefüllt = wartet), rot mit Ratten.
class QueueDots extends Control:
	var count := 0:
		set(value):
			if value != count:
				count = value
				queue_redraw()
	var rats := false:
		set(value):
			if value != rats:
				rats = value
				queue_redraw()

	func _draw() -> void:
		var gap := 3.0
		var w := (size.x - gap * (Rules.MAX_QUEUE - 1)) / Rules.MAX_QUEUE
		for i in Rules.MAX_QUEUE:
			var rect := Rect2(Vector2(i * (w + gap), 0), Vector2(w, size.y))
			var on := i < count
			var color := Color(1, 0.38, 0.32) if rats and on else (Color(1, 0.9, 0.5) if on else Color(0.3, 0.3, 0.32))
			draw_rect(rect, color)
