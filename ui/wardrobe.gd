extends CenterContainer
## Kosmetik-Fenster (aus Hauptmenü und Lobby): links die eigene Figur zum Drehen (bei den Autos
## im Kart, bei den Flugzeugen im Flieger), rechts die Stücke nach Platz als Karten. Oben alles, was man hat (farbig, Angezogenes mit
## Rahmen und Häkchen), darunter das Gesperrte (grau, mit Schloss, Bedingung und Fortschritt).
## Freies wird beim Klick angelegt, Gesperrtes nur anprobiert.
## Reiter „Emotes“: oben das eigene Emote-Rad (16 Plätze, zwei Seiten), darunter die Emotes als Karten.
## Ein Klick auf ein Emote führt es an der Figur vor und legt es (wenn freigeschaltet) auf den gewählten
## Platz des Rads. Gespeichert wird im Konto (CosmeticProgress.set_emote_wheel).

const CharacterScene := preload("res://core/character/character.tscn")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const Kart := preload("res://minigames/kartrennen/kart.gd")
const Biplane := preload("res://minigames/flieger/biplane.gd")
const CosmeticThumbs := preload("res://ui/cosmetic_thumbs.gd")
const PreviewFraming := preload("res://ui/preview_framing.gd")
const Unlockable := preload("res://core/unlockable.gd")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const Emote := preload("res://core/emotes/emote.gd")
const CosmeticStats := preload("res://core/cosmetics/cosmetic_stats.gd")
## Reiter der Emotes (kein Kosmetik-Platz)
const EMOTE_TAB := "emote"
const WHEEL_PER_ROW := 8

const COLUMNS := 3
const CARD_SIZE := Vector2(206, 172)
const GREEN := Color(0.4, 0.9, 0.5)
const AMBER := Color(1.0, 0.75, 0.25)
const GRAY := Color(0.62, 0.62, 0.66)
## Größe des Flugzeugs in der Vorschau (8,6 m Spannweite wären zu breit)
const PLANE_SCALE := 0.42
## Breite der Figur im Spind; wird es eng, bis hinunter auf PREVIEW_MIN_WIDTH (siehe _fit_tabs)
const PREVIEW_WIDTH := 440.0
const PREVIEW_MIN_WIDTH := 320.0
## Rand links und rechts vom Text eines Reiters: so viel, wie Platz ist (_fit_tabs)
const TAB_PADDING := 12.0
const TAB_MIN_PADDING := 4.0

signal closed

const MenuPad := preload("res://ui/menu_pad.gd")
const PadGlyph := preload("res://ui/pad_glyph.gd")
const PlayerColors := preload("res://core/player_colors.gd")

## In der Reiterleiste (Spind) statt als Fenster: kein Abdunkeln, kein „Fertig“, große Figur,
## dazu die Spielerfarbe. Vor add_child setzen.
var embedded := false
var _color_buttons: Array[Button] = []

var _slot := "hair"
## Gesperrtes Stück, das gerade anprobiert wird.
var _try_on: Cosmetic = null
var _character: Character
var _kart: Kart # Vorschau der Autos
var _plane: Biplane # Vorschau der Flugzeuge (verkleinert, damit es neben die Figur passt)
var _turntable: Node3D
var _camera: Camera3D
var _preview_view: Control
var _list: VBoxContainer
var _scroll: ScrollContainer
var _count_label: Label
var _count_bar: ProgressBar
var _try_label: Label
var _tabs: Dictionary = {} # Platz -> Button
var _tab_row: HFlowContainer
var _tab_styles: Array[StyleBox] = [] # gemeinsam für alle Reiter
## Die Karten in der Liste und wofür sie stehen: [Platz, [Kennungen oben], [Kennungen gesperrt]]
var _cards: Array[Button] = []
var _layout: Array = []
var _thumbs: CosmeticThumbs
var _hint_label: Label
var _time := 0.0
var _turned := false # Spieler hat selbst gedreht: nicht mehr von allein schwenken
## Emote-Reiter: das Rad zum Belegen, der gewählte Platz und das zuletzt vorgeführte Emote
var _wheel_box: VBoxContainer
var _wheel_buttons: Array[Button] = []
var _wheel_slot := 0
var _shown_emote: Emote = null
var _hints: HBoxContainer
var _explaining := false # siehe _explain


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_thumbs = CosmeticThumbs.new()
	add_child(_thumbs)
	var panel := PanelContainer.new()
	var style := PartyTheme.box(Color(PartyTheme.NIGHT, 1.0), Color(PartyTheme.VIOLET, 0.35), 2, 16, 18, 18)
	panel.add_theme_stylebox_override("panel", style)
	PartyTheme.window(panel)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	box.add_child(top)
	var title := _label("Spind" if embedded else "Kosmetik", 26, Color.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_count_label = _label("", 18, GREEN)
	top.add_child(_count_label)
	_count_bar = ProgressBar.new()
	_count_bar.show_percentage = false
	_count_bar.custom_minimum_size = Vector2(220, 14)
	_count_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_count_bar)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 20)
	box.add_child(columns)
	columns.add_child(_build_preview())

	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	columns.add_child(right)
	_tab_row = HFlowContainer.new() # bricht um, statt das Fenster breiter zu drücken
	_tab_row.add_theme_constant_override("h_separation", 8)
	_tab_row.add_theme_constant_override("v_separation", 6)
	right.add_child(_tab_row)
	var group := ButtonGroup.new()
	for slot: String in Cosmetic.SLOTS + [EMOTE_TAB]:
		var tab := Button.new()
		_tabs[slot] = tab
		tab.toggle_mode = true
		tab.button_group = group
		tab.button_pressed = slot == _slot
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(_show_slot.bind(slot))
		tab.add_theme_font_size_override("font_size", 14)
		_tab_row.add_child(tab)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var tab_style: StyleBox = _tabs[_slot].get_theme_stylebox(state).duplicate()
		tab_style.content_margin_left = TAB_PADDING
		tab_style.content_margin_right = TAB_PADDING
		_tab_styles.append(tab_style)
		for slot: String in _tabs:
			_tabs[slot].add_theme_stylebox_override(state, tab_style)
	# Platz für drei Karten, Abstände und die Bildlaufleiste
	var list_width := COLUMNS * (CARD_SIZE.x + 8.0) + 16.0
	_build_wheel_editor(right, list_width)
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(list_width, 470 if embedded else 420)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(_scroll)
	if embedded: # Seite füllt den Bereich unter der Reiterleiste, die Liste nimmt den Rest der Höhe
		var fill := func() -> void:
			panel.custom_minimum_size = size - Vector2(28, 28)
			_fit_tabs(panel.custom_minimum_size.x - style.get_margin(SIDE_LEFT) - style.get_margin(SIDE_RIGHT)
					- columns.get_theme_constant("separation"))
		resized.connect(fill)
		for slot: String in _tabs: # Zähler im Text ändern die Breite
			_tabs[slot].minimum_size_changed.connect(fill)
		fill.call_deferred()
		columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
		right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_scroll.custom_minimum_size.y = CARD_SIZE.y
		_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	_scroll.add_child(_list)
	_hint_label = _label("", 16, Color(0.8, 0.9, 1.0))
	# Platz für drei Zeilen, damit das Fenster bei langen Texten nicht wächst und sich verschiebt
	_hint_label.custom_minimum_size = Vector2(list_width, 75)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_hint_label)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 16)
	box.add_child(bottom)
	_build_uid(bottom)
	_build_hints(bottom)
	MenuPad.switcher(self, _turn_slot, true)
	if embedded:
		_build_colors(right)
		style.bg_color.a = 0.6
		style.border_color.a = 0.0
	else:
		MenuPad.window(self)
		var close := Button.new()
		close.text = "Fertig"
		close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		close.pressed.connect(_close)
		bottom.add_child(close)
		close.grab_focus.call_deferred()
	CosmeticProgress.changed.connect(_refresh)
	if embedded:
		NetworkManager.players_changed.connect(_refresh_colors)
	_refresh()


## Teilt die Breite zwischen Figur und Reitern auf (im Spiel ist die Oberfläche bei 16:9 immer 1280
## breit, egal wie groß das Fenster ist). Wird es eng, gibt erst die Figur Breite ab, dann der Rand der
## Reiter; reicht auch das nicht, stehen die Reiter in mehreren Reihen. Gerechnet wird mit den echten
## Texten: Weitere Reiter, längere Namen oder ein anderes Theme brauchen hier keine neue Zahl.
func _fit_tabs(width: float) -> void:
	var tabs := _tab_row.get_children()
	var padding := _tab_styles[0].content_margin_left
	var texts := (tabs.size() - 1.0) * _tab_row.get_theme_constant("h_separation")
	for tab: Button in tabs:
		texts += tab.get_combined_minimum_size().x - 2.0 * padding
	var wanted := texts + 2.0 * TAB_PADDING * tabs.size()
	_preview_view.custom_minimum_size.x = clampf(floorf(width - wanted), PREVIEW_MIN_WIDTH, PREVIEW_WIDTH)
	var fitting := floorf((width - PREVIEW_MIN_WIDTH - texts) / (2.0 * tabs.size()))
	var one_row := fitting >= TAB_MIN_PADDING
	for tab: Button in tabs: # in mehreren Reihen nicht strecken, sonst wird die letzte riesig
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL if one_row else Control.SIZE_FILL
	var next := minf(fitting, TAB_PADDING) if one_row else TAB_PADDING
	if next == padding: # nur bei Änderung: Neue Ränder melden sich wieder als neue Breite
		return
	for tab_style in _tab_styles:
		tab_style.content_margin_left = next
		tab_style.content_margin_right = next


## Wo der Fortschritt liegt: im Konto (Kontonummer nur in den Einstellungen, nie im Spielbild).
func _build_uid(row: HBoxContainer) -> void:
	if not Account.enabled():
		row.add_child(_label("Gast: Fortschritt wird nicht gespeichert", 13, GRAY))
		return
	row.add_child(_label("Gespeichert in deinem Konto"
			if Account.is_logged_in() else "Nicht angemeldet: nichts wird gespeichert", 13, GRAY))


## Knöpfe des Controllers, unten rechts und nur, solange er benutzt wird.
func _build_hints(row: HBoxContainer) -> void:
	_hints = HBoxContainer.new()
	_hints.alignment = BoxContainer.ALIGNMENT_END
	_hints.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hints.add_theme_constant_override("separation", 18)
	row.add_child(_hints)
	var parts := PadGlyph.hint(&"rt", "Bereich wechseln")
	parts.add_child(PadGlyph.new(&"lt"))
	parts.move_child(parts.get_child(-1), 0)
	_hints.add_child(parts)
	_hints.add_child(PadGlyph.hint(&"a", "Auswählen"))
	_hints.add_child(PadGlyph.hint(&"b", "Zurück"))
	_hints.add_child(PadGlyph.hint(&"rs", "Drehen"))
	add_to_group(MenuPad.DEVICE)
	pad_changed()


func pad_changed() -> void:
	_hints.visible = MenuPad.using
	_pin_edges()
	_explain()


## Erklärung unter der Liste, solange dort nichts zu einem Stück steht.
func _explain() -> void:
	if not _explaining:
		return
	if _slot == EMOTE_TAB:
		_hint_label.text = "Wähle oben einen Platz und dann ein Emote, um es dorthin zu legen. Gesperrte Emotes kannst du dir vorführen lassen." \
				if MenuPad.using else "Wähle oben einen Platz und klick dann auf ein Emote, um es dorthin zu legen. " \
				+ "Gesperrte Emotes kannst du dir vorführen lassen."
	else:
		_hint_label.text = "Gesperrte Stücke kannst du anprobieren." if MenuPad.using \
				else "Klick auf ein Stück, um es anzuziehen. Gesperrte Stücke kannst du anprobieren."


## Am Ende einer Reihe bleibt der Fokus mit dem Controller stehen. Godot suchte sonst weiter und sprang aus der Liste in die
## Reiterleiste („Lobby“ links, „Verlassen“ rechts), mit gehaltenem Stick unweigerlich.
func _pin_edges() -> void:
	var rows: Array = [_tabs.values(), _color_buttons]
	for start in range(0, _wheel_buttons.size(), WHEEL_PER_ROW):
		rows.append(_wheel_buttons.slice(start, start + WHEEL_PER_ROW))
	for grid in _list.get_children():
		if grid is GridContainer:
			for start in range(0, grid.get_child_count(), grid.columns):
				rows.append(grid.get_children().slice(start, start + grid.columns))
	for row: Array in rows:
		if not row.is_empty():
			(row[0] as Control).focus_neighbor_left = NodePath(".") if MenuPad.using else NodePath()
			(row[-1] as Control).focus_neighbor_right = NodePath(".") if MenuPad.using else NodePath()


## LT/RT: vorheriger oder nächster Bereich, im Kreis. Der Fokus geht in dessen Liste.
func _turn_slot(step: int) -> void:
	var slots := _tabs.keys()
	var slot: String = slots[wrapi(slots.find(_slot) + step, 0, slots.size())]
	for other: String in _tabs:
		_tabs[other].set_pressed_no_signal(other == slot)
	_show_slot(slot)
	first_focus().grab_focus()


## Karte, auf der man beim Öffnen und nach dem Blättern landet: was man trägt, sonst die erste.
func first_focus() -> Control:
	var worn: String = CosmeticProgress.get_equipped().get(_slot, "")
	for card in _cards:
		if card.get_meta(&"cosmetic_id") == worn:
			return card
	return _cards[0]


## Abdunkeln (gezeichnet statt als Kind, damit es jeder Fenstergröße folgt).
func _draw() -> void:
	if not embedded:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.7))


## Spielerfarbe (Etappe 7b: im Spind statt in der Lobby). In der Lobby gleich beim Server, sonst
## als Wunsch gespeichert und beim nächsten Beitreten angefragt (PreferredColor).
func _build_colors(parent: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	row.add_child(_label("Deine Farbe:", 16, Color.WHITE))
	for i in PlayerColors.COLORS.size():
		var button := Button.new()
		button.custom_minimum_size = Vector2(32, 32)
		button.tooltip_text = PlayerColors.NAMES[i]
		MenuPad.reach(button)
		button.pressed.connect(_pick_color.bind(i))
		row.add_child(button)
		_color_buttons.append(button)
	_refresh_colors()


func _pick_color(index: int) -> void:
	PreferredColor.save(index)
	if NetworkManager.has_joined():
		NetworkManager.request_set_color(index)
	_set_preview_color(PlayerColors.get_color(index))
	_refresh_colors()


func _refresh_colors() -> void:
	var mine := PreferredColor.current()
	for i in _color_buttons.size():
		var taken := NetworkManager.has_joined() and NetworkManager.is_color_taken(i, NetworkManager.local_id())
		var box := StyleBoxFlat.new()
		box.bg_color = PlayerColors.COLORS[i]
		box.set_corner_radius_all(16)
		if i == mine:
			box.set_border_width_all(3)
			box.border_color = Color.WHITE
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			_color_buttons[i].add_theme_stylebox_override(state, box)
		_color_buttons[i].disabled = taken
		_color_buttons[i].modulate.a = 0.25 if taken else 1.0
	if NetworkManager.has_joined():
		_set_preview_color(NetworkManager.get_player_color(NetworkManager.local_id()))


func _set_preview_color(color: Color) -> void:
	_character.set_color(color)
	_kart.character.set_color(color)
	_plane.character.set_color(color)


## Kleine 3D-Bühne mit der eigenen Figur.
func _build_preview() -> Control:
	var view := NativeViewport.new()
	_preview_view = view
	view.resized.connect(_frame_camera)
	view.custom_minimum_size = Vector2(PREVIEW_WIDTH, 0) if embedded else Vector2(320, 400)
	view.mouse_filter = Control.MOUSE_FILTER_STOP
	view.mouse_default_cursor_shape = Control.CURSOR_DRAG
	view.tooltip_text = "Ziehen zum Drehen"
	view.gui_input.connect(_on_preview_input)
	view.viewport.own_world_3d = true
	var stage := Node3D.new()
	view.viewport.add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.17, 0.28)
	if embedded: # im Spind steht die Figur frei vor der Partybühne, auf einem Sockel
		env.background_mode = Environment.BG_CLEAR_COLOR
		view.viewport.transparent_bg = true
		var base := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.9
		disc.bottom_radius = 0.95
		disc.height = 0.12
		var base_mat := StandardMaterial3D.new()
		base_mat.albedo_color = Color(0.32, 0.22, 0.5)
		disc.material = base_mat
		base.mesh = disc
		base.position.y = -0.06
		stage.add_child(base)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.58, 0.66)
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	stage.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, PI - 0.5, 0) # von vorn oben (die Kamera steht bei -Z)
	sun.light_energy = 1.1
	stage.add_child(sun)
	var color := PlayerColors.get_color(PreferredColor.current())
	if NetworkManager.has_joined():
		color = NetworkManager.get_player_color(NetworkManager.local_id())
	_turntable = Node3D.new()
	stage.add_child(_turntable)
	_character = CharacterScene.instantiate()
	_character.set_name_visible(false)
	_character.set_color(color)
	_turntable.add_child(_character)
	_kart = Kart.new()
	_kart.build(0, color)
	_kart.character.set_name_visible(false)
	_kart.character.set_color(color)
	_turntable.add_child(_kart)
	_plane = Biplane.new()
	_turntable.add_child(_plane)
	_plane.build(0, color)
	_plane.set_hitboxes(false)
	_plane.character.set_name_visible(false)
	_plane.character.set_color(color)
	_plane.scale = Vector3.ONE * PLANE_SCALE
	_plane.position.y = 1.2 * PLANE_SCALE # Räder bzw. Schwimmer stehen etwa auf dem Boden
	_camera = Camera3D.new()
	_camera.fov = 52.0 if embedded else 40.0 # Spind: höheres Bild, Figur ganz samt Sockel
	_camera.current = true
	stage.add_child(_camera)
	_try_label = _label("Anprobe (noch gesperrt)", 18, AMBER)
	_try_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	view.add_child(_try_label)
	_try_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 8)
	return view


func _process(delta: float) -> void:
	var turn := MenuPad.turn()
	if turn != 0.0:
		_turned = true
		_turntable.rotation.y += turn * delta
	if not _turned:
		_time += delta
		_turntable.rotation.y = sin(_time * 0.8) * 0.7
	if _plane.visible:
		_plane.spin_propeller(delta, 0.3)


func _on_preview_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_turned = true
		_turntable.rotation.y += event.relative.x * 0.012


## Von außen (Shop): Platz des Stücks öffnen und es an der Figur anprobieren.
func try_on(cosmetic: Cosmetic) -> void:
	_show_slot(cosmetic.slot)
	for slot: String in _tabs:
		_tabs[slot].button_pressed = slot == cosmetic.slot
	if not CosmeticProgress.is_unlocked(cosmetic):
		_try_on = cosmetic
		_refresh()


func _show_slot(slot: String) -> void:
	_slot = slot
	_try_on = null
	_shown_emote = null
	if _character and slot != EMOTE_TAB:
		_character.stop_emote() # ein Endlos-Emote liefe sonst beim Anprobieren weiter
	_scroll.scroll_vertical = 0
	_refresh()


func _refresh() -> void:
	_explaining = false
	var equipped := CosmeticProgress.get_equipped()
	var owned: Array[Cosmetic] = []
	var locked: Array[Cosmetic] = []
	for slot: String in _tabs:
		if slot == EMOTE_TAB:
			var emotes := EmoteRegistry.all()
			_tabs[slot].text = tr("Emotes  %d/%d") % [emotes.filter(CosmeticProgress.is_unlocked).size(), emotes.size()]
			continue
		var pieces := CosmeticRegistry.all().filter(func(c: Cosmetic) -> bool: return c.slot == slot)
		var unlocked := pieces.filter(CosmeticProgress.is_unlocked)
		_tabs[slot].text = "%s  %d/%d" % [tr(Cosmetic.SLOT_NAMES[slot], "Fach"), unlocked.size(), pieces.size()]
		if slot == _slot:
			owned.assign(unlocked)
			locked.assign(pieces.filter(func(c: Cosmetic) -> bool: return not unlocked.has(c)))
	# Seltenstes oben, in jeder Stufe nach Name (Unlockable.rarer_first)
	owned.sort_custom(Unlockable.rarer_first)
	locked.sort_custom(Unlockable.rarer_first)
	_count_label.text = tr("%d von %d freigeschaltet") % [CosmeticProgress.unlocked_count(), CosmeticRegistry.all().size()]
	_count_bar.max_value = CosmeticRegistry.all().size()
	_count_bar.value = CosmeticProgress.unlocked_count()
	_thumbs.clear_queue()
	_wheel_box.visible = _slot == EMOTE_TAB
	if not embedded: # als Fenster: Das Rad nimmt der Liste Höhe weg, sonst passt es nicht in 720 px
		_scroll.custom_minimum_size.y = 290 if _wheel_box.visible else 420
	if _slot == EMOTE_TAB:
		_refresh_emotes(equipped)
		return
	var current: String = equipped.get(_slot, "")
	var have: Array[Button] = [_make_card(null, current == "", true)]
	for cosmetic in owned:
		have.append(_make_card(cosmetic, current == cosmetic.id, true))
	var missing: Array[Button] = []
	for cosmetic in locked:
		missing.append(_make_card(cosmetic, false, false))
	_show_cards(have, missing)
	var shown := equipped.duplicate()
	_try_label.visible = _try_on != null
	if _try_on:
		shown[_try_on.slot] = _try_on.id
		_hint_label.text = tr("Anprobe, noch gesperrt: %s. %s") % [_unlock_text(_try_on), tr(_try_on.description)]
	elif current != "":
		_hint_label.text = CosmeticRegistry.get_cosmetic(current).description
	else:
		_explaining = true
		_explain()
	_character.set_cosmetics(shown)
	_kart.set_cosmetics(shown)
	_kart.character.set_cosmetics(shown)
	_plane.set_cosmetics(shown)
	_plane.character.set_cosmetics(shown)
	# Bei den Autos sitzt die Figur im Kart, bei den Flugzeugen im Flieger, die Kamera steht dafür
	# weiter weg. Blick nach +Z.
	var driving := _slot == Cosmetic.KART_SLOT
	var flying := _slot == Cosmetic.PLANE_SLOT
	_character.visible = not driving and not flying
	_kart.visible = driving
	_plane.visible = flying
	_frame_camera()


## Kamera so weit weg, dass Figur (bzw. Kart/Flieger) samt Sockel ganz zu sehen ist.
func _frame_camera() -> void:
	if _camera == null or _preview_view == null:
		return
	var aspect := _preview_view.size.x / maxf(_preview_view.size.y, 1.0)
	if _slot == Cosmetic.KART_SLOT or _slot == Cosmetic.PLANE_SLOT:
		PreviewFraming.frame(_camera, PreviewFraming.VEHICLE, -0.3, aspect)
	elif _slot == Cosmetic.FEET_SLOT: # Schuhe: Blick schräg auf die Füße
		PreviewFraming.frame(_camera, PreviewFraming.FEET, -0.3, aspect)
	else:
		PreviewFraming.frame(_camera, PreviewFraming.FIGURE, -0.1, aspect)


## Zeigt die Karten an. Solange dieselben Stücke an denselben Stellen stehen, bleiben die
## vorhandenen Karten und bekommen nur den neuen Inhalt: So springt die Liste nicht, der Fokus
## bleibt, und ein gerade gedrückter Knopf verliert seinen Klick nicht.
func _show_cards(have: Array[Button], missing: Array[Button]) -> void:
	var get_id := func(card: Button) -> String: return card.get_meta(&"cosmetic_id")
	var layout := [_slot, have.map(get_id), missing.map(get_id)]
	var fresh := have + missing
	if layout == _layout:
		for i in fresh.size():
			_redress(_cards[i], fresh[i])
		return
	var scroll := _scroll.scroll_vertical
	var focused := get_viewport().gui_get_focus_owner()
	var old := _cards.find(focused) if focused is Button else -1
	var focus_id := get_id.call(_cards[old]) as String if old >= 0 else "-"
	var focus_visible := old >= 0 and focused.has_focus(true)
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_layout = layout
	_cards = fresh
	var owned_grid := _add_section(tr("Das hast du (%d)") % (have.size() - 1), GREEN)
	for card in have:
		owned_grid.add_child(card)
	if not missing.is_empty():
		var locked_grid := _add_section(tr("Noch gesperrt (%d)") % missing.size(), GRAY)
		for card in missing:
			locked_grid.add_child(card)
	# Erst den Fokus setzen, dann verbinden: Die neuen Karten haben noch keinen Platz (alle bei
	# 0), zu ihnen zu rollen hieße ganz nach oben zu springen.
	for card in fresh:
		if get_id.call(card) == focus_id:
			card.grab_focus(not focus_visible)
		card.focus_entered.connect(_follow_focus.bind(card))
	_pin_edges()
	_scroll.scroll_vertical = scroll


## Beim Blättern mit Tastatur oder Gamepad rollt die Liste mit, bei einem Mausklick (Fokus ohne
## Rahmen) bleibt sie stehen. Das follow_focus der Liste würde bei beidem rollen.
func _follow_focus(card: Button) -> void:
	if card.has_focus(true):
		_scroll.ensure_control_visible(card)


## Gibt einer Karte Aussehen und Inhalt einer frisch gebauten, die dafür verbraucht wird.
func _redress(card: Button, fresh: Button) -> void:
	for child in card.get_children():
		card.remove_child(child)
		child.queue_free()
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		card.add_theme_stylebox_override(state, fresh.get_theme_stylebox(state))
	for child in fresh.get_children():
		fresh.remove_child(child)
		card.add_child(child)
	fresh.free()


## Überschrift mit Kartenraster darunter.
func _add_section(text: String, color: Color) -> GridContainer:
	_list.add_child(_label(text, 17, color))
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_list.add_child(grid)
	return grid


## Karte eines Stücks; null = „Nichts“ (bei den Autos das Standard-Kart, bei den Flugzeugen der
## Standard-Doppeldecker).
func _make_card(cosmetic: Unlockable, worn: bool, unlocked: bool) -> Button:
	var id := cosmetic.id if cosmetic else ""
	var standard_kart := cosmetic == null and _slot == Cosmetic.KART_SLOT
	var standard_plane := cosmetic == null and _slot == Cosmetic.PLANE_SLOT
	var standard := standard_kart or standard_plane
	var trying := cosmetic != null and (cosmetic == _try_on or cosmetic == _shown_emote)
	var card := Button.new()
	card.set_meta(&"cosmetic_id", id)
	card.custom_minimum_size = CARD_SIZE
	card.tooltip_text = cosmetic.description if cosmetic \
			else ("Das normale Kart in deiner Farbe" if standard_kart
				else "Der normale Doppeldecker in deiner Farbe" if standard_plane else "Diesen Platz leer lassen")
	card.pressed.connect(_on_pressed.bind(id))
	var back := Color(0.25, 0.22, 0.43) if unlocked else Color(0.09, 0.09, 0.11)
	var border := Color(0.52, 0.46, 0.88) if unlocked else Color(0.26, 0.26, 0.29)
	if cosmetic: # Seltenheit auf einen Blick: Rahmen in ihrer Farbe, Grund leicht danach getönt
		back = back.lerp(cosmetic.rarity_color(), 0.14 if unlocked else 0.08)
		border = cosmetic.rarity_color() if unlocked else cosmetic.rarity_color().darkened(0.45)
	if worn:
		back = Color(0.13, 0.33, 0.21)
		border = GREEN
	elif trying:
		border = AMBER
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var bright := 0.0 if state == "normal" else 0.07
		card.add_theme_stylebox_override(state, _card_style(back.lightened(bright), border, 4 if worn or trying else 3 if cosmetic else 2))
	var focus := _card_style(Color.TRANSPARENT, Color.WHITE, 2)
	focus.draw_center = false
	focus.set_expand_margin_all(2)
	card.add_theme_stylebox_override("focus", focus)

	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 1)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(lines)
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	var picture := TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(picture)
	if cosmetic or standard:
		_thumbs.fill(picture, cosmetic, not unlocked, _slot)
	var place := _wheel_place(cosmetic)
	var title := _label(cosmetic.title if cosmetic
			else ("Standard-Kart" if standard_kart else "Doppeldecker" if standard_plane else "Nichts"), 16, Color.WHITE if unlocked else GRAY)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	PartyTheme.keep_name_fitting(title)
	lines.add_child(title)
	if unlocked:
		var state_text := "Angezogen" if worn else ("Ganz ohne" if cosmetic == null and not standard else "Freigeschaltet") # loc
		if cosmetic and cosmetic.is_emote():
			state_text = tr("Auf dem Rad: Platz %d") % (place + 1) if place >= 0 else "Nicht auf dem Rad" # loc
		lines.add_child(_label(state_text, 13, GREEN if worn or place >= 0 else Color(0.78, 0.76, 0.95)))
	else:
		var condition := _label(_unlock_text(cosmetic), 13, AMBER if trying else Color(0.78, 0.78, 0.8))
		condition.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		condition.max_lines_visible = 2
		lines.add_child(condition)
		var state := CosmeticProgress.get_progress(cosmetic)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 18)
		bar.max_value = state[1]
		bar.value = state[0]
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.add_child(bar)
		var number := _label("%d/%d" % [state[0], state[1]], 13, Color.WHITE)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		bar.add_child(number)
		number.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if cosmetic:
		# Als Schildchen in der Farbe der Seltenheit (dunkle Schrift), gesperrt etwas gedämpft
		var tint := cosmetic.rarity_color() if unlocked else cosmetic.rarity_color().darkened(0.3)
		var grade := _label(cosmetic.rarity_name(), 12, Color(0.06, 0.05, 0.1))
		var pill := StyleBoxFlat.new()
		pill.bg_color = tint
		pill.set_corner_radius_all(6)
		pill.content_margin_left = 7
		pill.content_margin_right = 7
		pill.content_margin_top = 1
		pill.content_margin_bottom = 1
		grade.add_theme_stylebox_override("normal", pill)
		card.add_child(grade)
		grade.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 8)
	if worn or not unlocked:
		var badge := Badge.new()
		badge.locked = not unlocked
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(badge)
		badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
	return card


## Bedingung; liegt das Stück schon im Battle Pass bereit, der Hinweis darauf.
func _unlock_text(cosmetic: Unlockable) -> String:
	return tr("Im Battle Pass abholen") if CosmeticProgress.is_unclaimed(cosmetic) else cosmetic.unlock_text()


func _card_style(back: Color, border: Color, width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = back
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(8)
	return style


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Häkchen (angezogen) oder Schloss (gesperrt), gezeichnet statt als Schriftzeichen: Die
## Schrift des Spiels kennt kein Schloss.
class Badge:
	extends Control
	var locked := false

	## Nicht als custom_minimum_size: PRESET_MODE_MINSIZE rechnet ohne sie, das Zeichen wüchse über den Kartenrand.
	func _get_minimum_size() -> Vector2:
		return Vector2(28, 28)

	func _draw() -> void:
		draw_circle(Vector2(14, 14), 14.0, Color(0.05, 0.05, 0.07) if locked else GREEN)
		if locked:
			var metal := Color(0.95, 0.85, 0.55)
			draw_arc(Vector2(14, 11.5), 4.0, PI, TAU, 12, metal, 2.5, true)
			draw_rect(Rect2(8, 12, 12, 9), metal)
			draw_circle(Vector2(14, 16), 1.8, Color(0.05, 0.05, 0.07))
		else:
			draw_polyline(PackedVector2Array([Vector2(7, 14.5), Vector2(12, 19.5), Vector2(21, 9)]),
					Color(0.04, 0.18, 0.08), 3.5, true)


func _on_pressed(id: String) -> void:
	if _slot == EMOTE_TAB:
		_on_emote_pressed(id)
		return
	var cosmetic := CosmeticRegistry.get_cosmetic(id) if id != "" else null
	if cosmetic and not CosmeticProgress.is_unlocked(cosmetic):
		_try_on = cosmetic
		_refresh.call_deferred()
		return
	_try_on = null
	# Aufgeschoben: _refresh ändert die Liste, in der dieser Knopf gerade steckt
	CosmeticProgress.equip.call_deferred(_slot, id)


func _unhandled_input(event: InputEvent) -> void:
	if not embedded and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	closed.emit()
	queue_free()


# --- Emotes ------------------------------------------------------------------------------

## Das Rad zum Belegen: zwei Reihen (Seiten) zu je acht Plätzen, dazu „Platz leeren“ und „Wie am Anfang“.
func _build_wheel_editor(parent: Control, width: float) -> void:
	_wheel_box = VBoxContainer.new()
	_wheel_box.add_theme_constant_override("separation", 4)
	_wheel_box.custom_minimum_size.x = width
	_wheel_box.visible = false
	parent.add_child(_wheel_box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	_wheel_box.add_child(head)
	var title := _label("Dein Emote-Rad (Seite 1 auf den Tasten 1 bis 8, Seite 2 per Mausrad)", 14, Color(0.85, 0.85, 0.95))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	head.add_child(title)
	for action: Array in [["Platz leeren", _clear_wheel_slot], ["Wie am Anfang", _reset_wheel]]: # loc
		var button := Button.new()
		button.text = action[0]
		MenuPad.reach(button)
		button.add_theme_font_size_override("font_size", 13)
		button.pressed.connect(action[1])
		head.add_child(button)
	for row in CosmeticStats.WHEEL_SLOTS / WHEEL_PER_ROW:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 4)
		_wheel_box.add_child(line)
		for i in WHEEL_PER_ROW:
			var button := Button.new()
			button.custom_minimum_size = Vector2((width - 4 * (WHEEL_PER_ROW - 1)) / WHEEL_PER_ROW, 46)
			button.clip_text = true
			MenuPad.reach(button)
			button.add_theme_font_size_override("font_size", 12)
			button.pressed.connect(_pick_wheel_slot.bind(row * WHEEL_PER_ROW + i))
			line.add_child(button)
			_wheel_buttons.append(button)


func _refresh_emotes(equipped: Dictionary) -> void:
	var wheel := CosmeticProgress.get_active_wheel()
	var worn := EmoteRegistry.worn_emote(equipped) # liegt fest auf Platz 1, solange man das Stück trägt
	for i in _wheel_buttons.size():
		var emote := EmoteRegistry.get_emote(wheel[i])
		var button := _wheel_buttons[i]
		button.text = "%s\n%s" % [str(i + 1) if i < WHEEL_PER_ROW else tr("S2"), tr(emote.title) if emote else "–"]
		button.tooltip_text = tr("Platz %d: %s") % [i + 1, tr(emote.title) if emote else tr("leer")]
		var back := Color(0.25, 0.22, 0.43) if emote else Color(0.1, 0.1, 0.13)
		var border := AMBER if i == _wheel_slot else (Color(0.52, 0.46, 0.88) if emote else Color(0.3, 0.3, 0.34))
		for state in ["normal", "hover", "pressed"]:
			button.add_theme_stylebox_override(state, _card_style(back.lightened(0.0 if state == "normal" else 0.07),
					border, 3 if i == _wheel_slot else 1))
		button.add_theme_color_override("font_color", Color.WHITE if emote else GRAY)
	var owned: Array[Unlockable] = []
	var locked: Array[Unlockable] = []
	for emote in EmoteRegistry.all():
		(owned if CosmeticProgress.is_unlocked(emote) else locked).append(emote)
	owned.sort_custom(Unlockable.rarer_first)
	locked.sort_custom(Unlockable.rarer_first)
	var have: Array[Button] = []
	for emote in owned:
		have.append(_make_card(emote, false, true))
	var missing: Array[Button] = []
	for emote in locked:
		missing.append(_make_card(emote, false, false))
	_show_cards(have, missing)
	var preview := _shown_emote != null and _shown_emote != worn and not CosmeticProgress.is_unlocked(_shown_emote)
	_try_label.visible = preview
	if preview:
		_hint_label.text = tr("Vorschau, noch gesperrt: %s. %s") % [_shown_emote.unlock_text(), tr(_shown_emote.description)]
	elif _shown_emote:
		_hint_label.text = "%s: %s" % [tr(_shown_emote.title), tr(_shown_emote.description)]
	else:
		_explaining = true
		_explain()
	_character.set_cosmetics(equipped)
	if worn and _wheel_slot == 0 and (_shown_emote == null or _shown_emote == worn):
		_hint_label.text = tr("%s gehört zu deiner Kosmetik und liegt auf Platz 1, solange du sie trägst. Danach ist dein eigenes Emote wieder da.") % tr(worn.title)
	_character.visible = true
	_kart.visible = false
	_plane.visible = false
	_frame_camera() # ganze Figur samt Sockel


## Platz des Emotes auf dem Rad, -1 = nicht darauf (oder keine Emote-Karte).
func _wheel_place(item: Unlockable) -> int:
	if item == null or not item.is_emote():
		return -1
	return CosmeticProgress.get_emote_wheel().find(item.id)


func _pick_wheel_slot(index: int) -> void:
	_wheel_slot = index
	var emote := EmoteRegistry.get_emote(CosmeticProgress.get_active_wheel()[index])
	if emote:
		_shown_emote = emote
		_character.play_emote(emote)
	_refresh()


func _clear_wheel_slot() -> void:
	var wheel := CosmeticProgress.get_emote_wheel()
	wheel[_wheel_slot] = ""
	CosmeticProgress.set_emote_wheel.call_deferred(wheel)
	_refresh.call_deferred()


func _reset_wheel() -> void:
	CosmeticProgress.set_emote_wheel.call_deferred([])
	_refresh.call_deferred()


## Emote vorführen; freigeschaltet: auf den gewählten Platz legen (lag es schon woanders, tauschen die
## beiden Plätze), danach ist der nächste Platz gewählt.
func _on_emote_pressed(id: String) -> void:
	var emote := EmoteRegistry.get_emote(id)
	if emote == null:
		return
	_shown_emote = emote
	_character.play_emote(emote)
	if CosmeticProgress.is_unlocked(emote):
		var wheel := CosmeticProgress.get_emote_wheel()
		var before := wheel.find(id)
		if before != _wheel_slot:
			if before >= 0:
				wheel[before] = wheel[_wheel_slot]
			wheel[_wheel_slot] = id
			_wheel_slot = (_wheel_slot + 1) % wheel.size()
			# Aufgeschoben: _refresh ändert die Liste, in der dieser Knopf gerade steckt
			CosmeticProgress.set_emote_wheel.call_deferred(wheel)
	_refresh.call_deferred()


## Von außen (Shop): Emote-Reiter öffnen und das Emote vorführen.
func show_emote(emote: Emote) -> void:
	for slot: String in _tabs:
		_tabs[slot].button_pressed = slot == EMOTE_TAB
	_show_slot(EMOTE_TAB)
	_shown_emote = emote
	_character.play_emote(emote)
	_refresh()
