extends PanelContainer
## Reiterleiste oben in Hauptmenü und Lobby (docs/plan-konten.md, Etappe 7b): links die Reiter
## (Spielen/Lobby · Spind · Shop · Battle Pass), rechts Münzen, Einstellungen und Beenden/Verlassen.
## Der Bildschirm, der die Leiste benutzt, zeigt beim ersten Reiter seinen eigenen Inhalt
## (home_nodes); für die anderen Reiter legt die Leiste die Seite in den Bereich darunter.

signal tab_changed(id: String)
signal settings_pressed
signal exit_pressed

const Wardrobe := preload("res://ui/wardrobe.gd")
const ShopPanel := preload("res://ui/shop_panel.gd")
const BattlePassPanel := preload("res://ui/battle_pass_panel.gd")
const CoinDisplay := preload("res://ui/coin_display.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const PadGlyph := preload("res://ui/pad_glyph.gd")
const TitleFont := preload("res://assets/fonts/title_font.tres")

const HEIGHT := 58.0
const GOLD := Color(1.0, 0.82, 0.2)

## Wird beim ersten Reiter gezeigt, bei den anderen versteckt.
var _language := Languages.active()
var home_nodes: Array[Control] = []
## Dorthin geht es auf dem ersten Reiter von „Einstellungen“ und „Beenden“ nach unten (sonst nimmt das Steuerkreuz Umwege)
var home_below: Control
var current := "home"
var _home_title := ""
var _exit_text := ""
var _tabs: Dictionary = {} # id -> Button
var _page: Control
var _area: Control
var _pass_tab: Button
var _exit: Button
var _settings: Button
var _pulse: Tween


func _init(home_title: String, exit_text: String) -> void:
	_home_title = home_title
	_exit_text = exit_text


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	custom_minimum_size.y = HEIGHT
	add_to_group(BattlePassPanel.HUB)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.06, 0.14, 0.88)
	style.border_color = Color(1, 1, 1, 0.08)
	style.border_width_bottom = 2
	style.content_margin_left = 16
	style.content_margin_right = 12
	panel_style(style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	add_child(row)
	var logo := Label.new()
	logo.text = "Mongo Party"
	logo.add_theme_font_override("font", TitleFont)
	logo.add_theme_font_size_override("font_size", 24)
	logo.add_theme_color_override("font_color", GOLD)
	logo.add_theme_color_override("font_outline_color", Color(0.16, 0.05, 0.3))
	logo.add_theme_constant_override("outline_size", 6)
	logo.custom_minimum_size.x = 190
	logo.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	logo.size_flags_vertical = Control.SIZE_FILL
	row.add_child(logo)
	row.add_child(PadGlyph.new(&"lb"))
	var group := ButtonGroup.new()
	var entries: Array = [["home", _home_title], ["spind", "Spind"]] # loc
	if Account.enabled():
		entries.append(["shop", "Shop"]) # loc
	entries.append(["pass", "Battle Pass"])
	for entry: Array in entries:
		var tab := _tab_button(entry[1], group)
		tab.button_pressed = entry[0] == "home"
		tab.pressed.connect(select.bind(entry[0]))
		row.add_child(tab)
		_tabs[entry[0]] = tab
	_pass_tab = _tabs["pass"]
	row.add_child(PadGlyph.new(&"rb"))
	MenuPad.switcher(self, _turn)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var coins := CoinDisplay.new()
	coins.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(coins)
	var gap := Control.new()
	gap.custom_minimum_size.x = 6
	row.add_child(gap)
	var settings := _small_button("Einstellungen")
	settings.pressed.connect(settings_pressed.emit)
	row.add_child(settings)
	var exit := _small_button(_exit_text, Color(0.95, 0.35, 0.35))
	exit.pressed.connect(exit_pressed.emit)
	_exit = exit
	_settings = settings
	_link_below.call_deferred()
	row.add_child(exit)
	# Bereich für die Seiten unter der Leiste
	_area = Control.new()
	_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	CosmeticProgress.changed.connect(_refresh_pass_tab)
	_refresh_pass_tab()
	(func() -> void:
		get_parent().add_child(_area)
		get_parent().move_child(_area, get_index())
		_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_area.offset_top = HEIGHT).call_deferred()


## Sprache gewechselt: Die Seiten setzen viele Sätze zusammen, deshalb die offene neu aufbauen.
func _notification(what: int) -> void:
	if what != NOTIFICATION_TRANSLATION_CHANGED or not is_node_ready() or _language == Languages.active():
		return
	_language = Languages.active()
	_refresh_pass_tab()
	if is_instance_valid(_page):
		var id := current
		current = ""
		select.call_deferred(id)


func panel_style(style: StyleBoxFlat) -> void:
	add_theme_stylebox_override("panel", style)


## Reiter wechseln (auch von außen, z. B. --open-shop).
func select(id: String) -> void:
	if not _tabs.has(id):
		return
	# set_pressed_no_signal löst die ButtonGroup nicht aus: alle Reiter selbst setzen
	for tab_id: String in _tabs:
		_tabs[tab_id].set_pressed_no_signal(tab_id == id)
	if id == current and (id == "home" or is_instance_valid(_page)):
		return
	current = id
	if is_instance_valid(_page):
		_page.queue_free()
		_page = null
	for node in home_nodes:
		if is_instance_valid(node):
			node.visible = id == "home"
	match id:
		"spind":
			_page = Wardrobe.new()
		"shop":
			_page = ShopPanel.new()
		"pass":
			_page = BattlePassPanel.new()
	if _page:
		_page.set("embedded", true)
		_area.mouse_filter = Control.MOUSE_FILTER_STOP
		if _page is ShopPanel: # Karten kommen erst mit der Antwort des Dienstes
			_page.above = _tabs[id]
			_page.filled.connect(_on_filled)
		_area.add_child(_page)
	else:
		_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_link_below()
	_enter_page()
	tab_changed.emit(id)


## B am Controller: von einer Seite zurück auf den ersten Reiter, dort auf „Beenden“ bzw. „Verlassen“
## (erst A beendet dann wirklich).
func go_back() -> void:
	if current != "home":
		select("home")
		_tabs["home"].grab_focus()
	else:
		_exit.grab_focus()


## LB/RB: vorheriger oder nächster Reiter, im Kreis. Der Fokus geht in die Seite.
func _turn(step: int) -> void:
	var ids := _tabs.keys()
	var id: String = ids[wrapi(ids.find(current) + step, 0, ids.size())]
	_tabs[id].grab_focus()
	select(id)
	if id == "home":
		for control: Control in get_tree().get_nodes_in_group(MenuPad.FIRST):
			if get_parent().is_ancestor_of(control) and control.is_visible_in_tree():
				control.grab_focus()
				return


## Mit dem Controller gleich in die Seite hinein, aber nur vom eigenen Reiter aus (sonst ist der Spieler schon weiter).
func _enter_page() -> void:
	if not MenuPad.using or not is_instance_valid(_page) or not _page.has_method("first_focus") or not _tabs[current].has_focus():
		return
	var target: Control = _page.first_focus()
	if target:
		target.grab_focus()


func _on_filled() -> void:
	_link_below()
	_enter_page()


## Wege des Steuerkreuzes in der Leiste. Von selbst nähme es das Element, das am nächsten liegt, und das ist oft eine Karte darunter.
func _link_below() -> void:
	var row: Array = _tabs.values() + [_settings, _exit]
	for i in row.size():
		var button: Button = row[i]
		button.focus_neighbor_left = button.get_path_to(row[maxi(i - 1, 0)])
		button.focus_neighbor_right = button.get_path_to(row[mini(i + 1, row.size() - 1)])
		button.focus_neighbor_top = button.get_path_to(button)
		var below: Control = null
		if current == "home":
			below = home_below if i >= _tabs.size() else null
		elif _page is ShopPanel:
			below = _page.first_focus(i >= _tabs.size())
		button.focus_neighbor_bottom = button.get_path_to(below) if below else NodePath()


func page() -> Control:
	return _page


func _refresh_pass_tab() -> void:
	var waiting := CosmeticProgress.unclaimed_tiers().size()
	_pass_tab.text = "Battle Pass" if waiting == 0 else tr("Battle Pass (%d)") % waiting
	if waiting > 0 and _pulse == null:
		_pulse = create_tween().set_loops()
		_pulse.tween_property(_pass_tab, "self_modulate", Color(1.7, 1.5, 0.9), 0.5).set_trans(Tween.TRANS_SINE)
		_pulse.tween_property(_pass_tab, "self_modulate", Color.WHITE, 0.5).set_trans(Tween.TRANS_SINE)
	elif waiting == 0 and _pulse != null:
		_pulse.kill()
		_pulse = null
		_pass_tab.self_modulate = Color.WHITE


## Reiter: abgerundete Fläche, beim gewählten gold getönt mit Leiste unten. Alle Zustände haben
## dieselben Ränder, damit der Text beim Umschalten nicht springt.
func _tab_button(text: String, group: ButtonGroup) -> Button:
	var tab := Button.new()
	tab.text = text
	tab.toggle_mode = true
	tab.button_group = group
	MenuPad.reach(tab)
	tab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tab.custom_minimum_size = Vector2(124, 42)
	tab.add_theme_font_override("font", TitleFont)
	tab.add_theme_font_size_override("font_size", 20)
	tab.add_theme_color_override("font_color", Color(1, 1, 1, 0.72))
	tab.add_theme_color_override("font_hover_color", Color.WHITE)
	tab.add_theme_color_override("font_pressed_color", GOLD)
	tab.add_theme_color_override("font_hover_pressed_color", GOLD)
	tab.add_theme_color_override("font_outline_color", Color(0.1, 0.03, 0.2, 0.8))
	tab.add_theme_constant_override("outline_size", 4)
	tab.add_theme_stylebox_override("normal", _tab_style(Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.0)))
	tab.add_theme_stylebox_override("hover", _tab_style(Color(1, 1, 1, 0.13), Color(1, 1, 1, 0.25)))
	var active := _tab_style(Color(GOLD, 0.16), GOLD)
	tab.add_theme_stylebox_override("pressed", active)
	tab.add_theme_stylebox_override("hover_pressed", active)
	tab.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return tab


func _tab_style(fill: Color, line: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(10)
	style.border_color = line
	style.border_width_bottom = 3
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style


## Kleine Knöpfe rechts (Einstellungen, Beenden): dunkle Kapsel mit feinem Rand, accent beim Drüberfahren.
func _small_button(text: String, accent := Color(1, 1, 1)) -> Button:
	var button := Button.new()
	button.text = text
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	MenuPad.reach(button)
	button.custom_minimum_size.y = 38
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	for state: String in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(19)
		style.set_border_width_all(1)
		style.content_margin_left = 16
		style.content_margin_right = 16
		style.content_margin_top = 4
		style.content_margin_bottom = 4
		match state:
			"normal":
				style.bg_color = Color(1, 1, 1, 0.07)
				style.border_color = Color(1, 1, 1, 0.18)
			"hover":
				style.bg_color = Color(accent, 0.22)
				style.border_color = Color(accent, 0.7)
			"pressed":
				style.bg_color = Color(accent, 0.35)
				style.border_color = accent
		button.add_theme_stylebox_override(state, style)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return button
