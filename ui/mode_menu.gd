extends CenterContainer
## Fenster „Modi & Mutationen“ in der Lobby: je Minispiel eine Karte mit Bild, Erklärung,
## Schalter und seinen Mutationen (Schalter und Wahrscheinlichkeit). Nur der Spielleiter kann
## etwas ändern, alle anderen sehen zu. Der Server prüft jede Änderung (GameManager).

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ModeSettings := preload("res://core/mode_settings.gd")
const CmdLine := preload("res://core/cmdline.gd")
const CardGrid := preload("res://ui/card_grid.gd")
const MenuPad := preload("res://ui/menu_pad.gd")

const COLUMNS := 3
const CARD_WIDTH := 368.0
const CARD_GAP := 10.0
const PICTURE_HEIGHT := 198.0 # 16:9 bei dieser Kartenbreite
const GREEN := Color(0.4, 0.9, 0.5)
const AMBER := Color(1.0, 0.75, 0.25)
const GRAY := Color(0.62, 0.62, 0.66)
const MUTATION_COLOR := Color(0.62, 1.0, 0.42)
## Änderungen so lange sammeln, bevor sie zum Server gehen (Schieberegler).
const SEND_DELAY := 0.15

## Eigener Stand, solange noch nicht alles beim Server ist, sonst leer.
var _draft: Dictionary = {}
var _send_timer: Timer
var _hint: Label
var _count: Label
var _all_button: Button
var _master: CheckButton
## Ein Regler für die Chance aller Mutationen auf einmal, daneben ihr Wert („–“ = unterschiedlich)
var _all_slider: HSlider
var _all_percent: Label
## [{ info, card, picture, title, on, only, players, mutations: [{ mutation, on, slider, percent, box }] }]
var _cards: Array[Dictionary] = []


## Kurzer Stand für den Knopf in der Lobby.
static func summary() -> String:
	var infos := MinigameRegistry.all_infos()
	var on := infos.filter(func(info: MinigameInfo) -> bool:
		return ModeSettings.is_minigame_on(GameManager.mode_settings, info) \
				and info.has_content_in(GameManager.server_language)).size()
	return Loc.t("Modi (%d/%d) & Mutationen") % [on, infos.size()]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	MenuPad.window(self)
	_send_timer = Timer.new()
	_send_timer.one_shot = true
	_send_timer.wait_time = SEND_DELAY
	_send_timer.timeout.connect(_send)
	add_child(_send_timer)
	var panel := PanelContainer.new()
	var style := _box(Color(0.13, 0.13, 0.17), Color(1, 1, 1, 0.12), 1)
	style.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 18)
	box.add_child(top)
	top.add_child(_label("Modi & Mutationen", 26, Color.WHITE))
	_count = _label("", 18, GREEN)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_count)
	_all_button = Button.new()
	_all_button.text = "Alle Modi an"
	_all_button.pressed.connect(_on_all_on)
	top.add_child(_all_button)
	_master = CheckButton.new()
	_master.text = "Mutationen"
	_master.toggled.connect(_set_off.bind(ModeSettings.ALL_MUTATIONS))
	top.add_child(_master)
	top.add_child(_label("Alle Chancen", 15, GRAY))
	_all_slider = HSlider.new()
	_all_slider.min_value = 0
	_all_slider.max_value = 100
	_all_slider.step = 5
	_all_slider.scrollable = false
	_all_slider.custom_minimum_size.x = 160
	_all_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_all_slider.tooltip_text = "Setzt die Chance jeder Mutation auf diesen Wert"
	_all_slider.value_changed.connect(_set_all_chances)
	top.add_child(_all_slider)
	_all_percent = _label("", 15, Color.WHITE)
	_all_percent.custom_minimum_size.x = 48
	top.add_child(_all_percent)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(COLUMNS * (CARD_WIDTH + CARD_GAP) + 16.0, 520)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	box.add_child(scroll)
	var grid := CardGrid.new()
	grid.columns = COLUMNS
	grid.column_width = CARD_WIDTH
	grid.gap = CARD_GAP
	scroll.add_child(grid)
	var infos := MinigameRegistry.all_infos()
	infos.sort_custom(func(a: MinigameInfo, b: MinigameInfo) -> bool:
		return tr(a.title).naturalnocasecmp_to(tr(b.title)) < 0)
	# Modi mit Mutationen bekommen eine doppelt so hohe Karte. Die Reihenfolge im Baum ist auch
	# die, in der man mit Tab durchgeht.
	var spans: Array[int] = []
	for info in infos:
		spans.append(1 if info.mutations.is_empty() else 2)
	var order := CardGrid.arrange(spans, COLUMNS)
	for i in order:
		grid.add_card(_make_card(infos[i]), spans[i] == 2)
	_link_down(order.map(func(i: int) -> int: return spans[i]))

	_hint = _label("", 16, GRAY)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_hint)
	var close := Button.new()
	close.text = "Fertig"
	close.pressed.connect(_close)
	box.add_child(close)
	close.grab_focus.call_deferred()
	GameManager.state_changed.connect(_refresh)
	NetworkManager.players_changed.connect(_refresh)
	_refresh()


## Abdunkeln (gezeichnet statt als Kind, damit es jeder Fenstergröße folgt).
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.7))


## Controller: „Runter“ führt vom Ende einer Karte auf die Karte darunter. Von selbst nimmt Godot das nächstgelegene Element,
## oft in der Nachbarspalte, und je nach Zahl der Modi war dann eine Karte gar nicht zu erreichen. heights: Felder je Karte,
## in der Reihenfolge von _cards.
func _link_down(heights: Array) -> void:
	var spans: Array[int] = []
	spans.assign(heights)
	var cells := CardGrid.place(spans, COLUMNS)
	for i in cells.size():
		var below := cells.find(cells[i] + Vector2i.DOWN * spans[i])
		if below < 0:
			continue
		if spans[i] == 1:
			for part: String in ["on", "only"]:
				_cards[i][part].focus_neighbor_bottom = _cards[i][part].get_path_to(_cards[below][part])
		else: # unten steht die Chance der letzten Mutation
			var last: Control = _cards[i]["card"].find_children("*", "HSlider", true, false).back()
			last.focus_neighbor_bottom = last.get_path_to(_cards[below]["on"])


# --- Karten --------------------------------------------------------------------

func _make_card(info: MinigameInfo) -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size.x = CARD_WIDTH
	# Oben das Minispiel, darunter seine Mutationen; freier Platz gleicht die Hälften an
	var halves := VBoxContainer.new()
	halves.add_theme_constant_override("separation", 4)
	card.add_child(halves)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 4)
	lines.size_flags_vertical = Control.SIZE_EXPAND_FILL
	halves.add_child(lines)
	var picture := _make_picture(info)
	lines.add_child(picture)

	var head := HBoxContainer.new()
	lines.add_child(head)
	var title := _label(info.title, 20, Color.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	PartyTheme.keep_name_fitting(title)
	head.add_child(title)
	var only := Button.new()
	only.text = "Nur diesen"
	only.tooltip_text = "Alle anderen Modi ausschalten"
	only.flat = true
	only.add_theme_font_size_override("font_size", 13)
	only.pressed.connect(_on_only.bind(info.id))
	head.add_child(only)
	var on := CheckButton.new()
	on.toggled.connect(_set_off.bind(info.id))
	head.add_child(on)

	var text := _label(info.description, 14, Color(0.85, 0.85, 0.9))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lines.add_child(text)
	var players := _label("", 13, GRAY)
	players.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART # sonst macht ein langer Hinweis alle Karten breiter
	lines.add_child(players)

	var entry := { "info": info, "card": card, "picture": picture, "title": title, "on": on, "only": only,
			"players": players, "mutations": [] }
	var mutations := VBoxContainer.new()
	mutations.add_theme_constant_override("separation", 4)
	mutations.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mutations.visible = not info.mutations.is_empty()
	halves.add_child(mutations)
	for mutation in info.mutations:
		mutations.add_child(_make_mutation(entry, info, mutation))
	_cards.append(entry)
	return card


func _make_mutation(entry: Dictionary, info: MinigameInfo, mutation: MutationInfo) -> Control:
	var key := ModeSettings.key(info, mutation)
	var box := PanelContainer.new()
	var style := _box(Color(0.1, 0.16, 0.1), MUTATION_COLOR.darkened(0.5), 1)
	style.set_content_margin_all(8)
	box.add_theme_stylebox_override("panel", style)
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 3)
	box.add_child(lines)
	var head := HBoxContainer.new()
	lines.add_child(head)
	var image := info.get_preview(mutation.id)
	var many := info.mutations.size() > 4 # Bild klein in die Kopfzeile, sonst werden alle Karten im Menü höher
	if image and many:
		var tiny := _make_image(image, 36.0)
		tiny.custom_minimum_size.x = 64
		head.add_child(tiny)
	var title := _label(tr("Mutation: %s") % tr(mutation.title), 15, MUTATION_COLOR)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(title)
	var on := CheckButton.new()
	on.toggled.connect(_set_off.bind(key))
	head.add_child(on)
	var text := _label(mutation.description, 14, Color(0.8, 0.88, 0.8))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if image and info.mutations.size() == 1:
		lines.add_child(_make_image(image, PICTURE_HEIGHT * 0.95))
		lines.add_child(text)
	elif image and not many:
		# Mehrere Mutationen: kleines Bild neben dem Text, damit alle auf die Karte passen
		var beside := HBoxContainer.new()
		beside.add_theme_constant_override("separation", 8)
		lines.add_child(beside)
		var small := _make_image(image, 63.0)
		small.custom_minimum_size.x = 112
		small.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		beside.add_child(small)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		beside.add_child(text)
	else:
		lines.add_child(text)
	var note := _label("", 13, AMBER) # warum sie gerade nicht vorkommt
	note.visible = false
	lines.add_child(note)
	var row := HBoxContainer.new()
	lines.add_child(row)
	row.add_child(_label("Chance", 13, GRAY))
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 5
	slider.scrollable = false # das Mausrad scrollt die Liste
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(_set_chance.bind(key))
	row.add_child(slider)
	var percent := _label("", 14, Color.WHITE)
	percent.custom_minimum_size.x = 48
	percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(percent)
	entry["mutations"].append({ "mutation": mutation, "on": on, "slider": slider, "percent": percent, "box": box, "note": note })
	return box


## Bild des Minispiels (assets/modi/<id>.webp) oder eine bunte Ersatzkachel.
func _make_picture(info: MinigameInfo) -> Control:
	var image := info.get_preview()
	if image:
		return _make_image(image, PICTURE_HEIGHT)
	var tile := Placeholder.new()
	tile.text = info.title
	tile.custom_minimum_size.y = PICTURE_HEIGHT
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.clip_contents = true
	return tile


func _make_image(image: Texture2D, height: float) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = image
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.custom_minimum_size.y = height
	rect.clip_contents = true
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


# --- Stand anzeigen --------------------------------------------------------------

func _settings() -> Dictionary:
	return GameManager.mode_settings if _draft.is_empty() else _draft


func _refresh() -> void:
	if not NetworkManager.has_joined():
		return
	var settings := _settings()
	var leader := NetworkManager.is_local_leader()
	if not leader:
		_draft = {} # nicht (mehr) Spielleiter: Angefangenes verfällt
		settings = _settings()
	var count := NetworkManager.players.size()
	var active := 0
	for entry in _cards:
		active += int(ModeSettings.is_minigame_on(settings, entry["info"]))
	var master := ModeSettings.mutations_on(settings)
	_master.set_pressed_no_signal(master)
	_master.disabled = not leader
	var chances := {}
	for entry in _cards:
		for item: Dictionary in entry["mutations"]:
			chances[ModeSettings.get_chance(settings, entry["info"], item["mutation"])] = true
	if chances.size() == 1:
		_all_slider.set_value_no_signal(chances.keys()[0])
	_all_percent.text = "%d %%" % chances.keys()[0] if chances.size() == 1 else "–"
	_all_slider.editable = leader
	_all_button.disabled = not leader or active == _cards.size()
	_count.text = tr("%d von %d Modi an") % [active, _cards.size()]
	for entry in _cards:
		_refresh_card(entry, settings, leader, active, count, master)
	_set_hint("" if leader else "Nur der Spielleiter kann hier etwas ändern.", GRAY)
	if _team_sizes().size() > 0:
		if not MinigameRegistry.any_playable(count, CmdLine.has_flag("test-minigames"), GameManager.unavailable_modes(settings), false, _team_sizes()):
			_set_hint("Kein eingeschalteter Modus passt zu diesen Teams, so lässt sich nicht starten.", AMBER)
	elif not MinigameRegistry.any_playable(count, CmdLine.has_flag("test-minigames"), GameManager.unavailable_modes(settings)):
		_set_hint(Loc.n("Kein eingeschalteter Modus passt zu %d Spielern, so lässt sich nicht starten.",
				"Kein eingeschalteter Modus passt zu %d Spielern, so lässt sich nicht starten.", count) % count, AMBER)
	elif leader and active == 1:
		_set_hint("Mindestens ein Modus bleibt an.", GRAY)


func _refresh_card(entry: Dictionary, settings: Dictionary, leader: bool, active: int, count: int,
		master: bool) -> void:
	var info: MinigameInfo = entry["info"]
	var on := ModeSettings.is_minigame_on(settings, info)
	var card: PanelContainer = entry["card"]
	var style := _box(Color(0.2, 0.19, 0.3) if on else Color(0.1, 0.1, 0.12),
			Color(0.52, 0.46, 0.88) if on else Color(0.26, 0.26, 0.29), 2)
	style.set_content_margin_all(8)
	card.add_theme_stylebox_override("panel", style)
	var server_language := GameManager.server_language
	var has_content := info.has_content_in(server_language)
	entry["picture"].modulate = Color.WHITE if on and has_content else Color(0.35, 0.35, 0.38)
	entry["title"].add_theme_color_override("font_color", Color.WHITE if on else GRAY)
	var toggle: CheckButton = entry["on"]
	toggle.set_pressed_no_signal(on)
	toggle.disabled = not leader or (on and active == 1) # der letzte bleibt an
	entry["only"].visible = leader
	entry["only"].disabled = on and active == 1
	var fits := count >= info.min_players and count <= info.max_players
	var players: Label = entry["players"]
	players.text = _players_text(info) + ("" if fits else tr(" – passt nicht zu %d") % count)
	if fits and _team_sizes().size() > 0 and not info.fits_teams(_team_sizes()):
		fits = false
		players.text += tr(" – passt nicht zu diesen Teams")
	if not has_content:
		fits = false
		players.text += tr(" – gibt es nicht auf %s") % Languages.get_language_name(server_language)
	players.add_theme_color_override("font_color", GRAY if fits else AMBER)
	for item: Dictionary in entry["mutations"]:
		var mutation: MutationInfo = item["mutation"]
		var mutation_on := ModeSettings.is_mutation_on(settings, info, mutation)
		item["on"].set_pressed_no_signal(mutation_on)
		item["on"].disabled = not leader
		item["slider"].set_value_no_signal(ModeSettings.get_chance(settings, info, mutation))
		item["slider"].editable = leader
		item["percent"].text = "%d %%" % ModeSettings.get_chance(settings, info, mutation)
		var possible := has_content and mutation.fits_language(server_language)
		item["note"].visible = has_content and not possible # sonst steht es schon beim Minispiel
		item["note"].text = tr("Gibt es nicht auf %s") % Languages.get_language_name(server_language)
		item["box"].modulate.a = 1.0 if on and mutation_on and master and possible else 0.7 if item["note"].visible else 0.45


## Team-Modus: Größe der Teams, sobald jeder eins hat (vorher und ohne Team-Modus leer).
func _team_sizes() -> Array[int]:
	var sizes := GameManager.get_team_sizes()
	return sizes if sizes.size() >= 2 and GameManager.get_teamless().is_empty() else ([] as Array[int])


func _players_text(info: MinigameInfo) -> String:
	var mode := tr("Solo oder Team") if info.supports_solo and info.supports_teams \
			else (tr("nur Team") if info.supports_teams else tr("Solo, im Team-Modus als Team") if info.team_match_variant else tr("nur Solo"))
	var range_text := str(info.min_players) if info.min_players == info.max_players \
			else tr("%d bis %d") % [info.min_players, info.max_players]
	return tr("%s Spieler, %s%s") % [range_text, mode, tr(", anfangs aus") if info.off_by_default else ""]


func _set_hint(text: String, color: Color) -> void:
	_hint.text = text
	_hint.add_theme_color_override("font_color", color)


# --- Änderungen --------------------------------------------------------------------

func _edit() -> Dictionary:
	if _draft.is_empty():
		_draft = GameManager.mode_settings.duplicate(true)
	return _draft


func _set_off(on: bool, key: String) -> void:
	var off: Array = _edit()["off"]
	off.erase(key)
	if not on:
		off.append(key)
	_changed()


func _on_only(id: String) -> void:
	var off: Array = _edit()["off"]
	for entry in _cards:
		var other: String = entry["info"].id
		off.erase(other)
		if other != id:
			off.append(other)
	_changed()


func _on_all_on() -> void:
	var off: Array = _edit()["off"]
	for entry in _cards:
		off.erase(entry["info"].id)
	_changed()


func _set_all_chances(value: float) -> void:
	var chances: Dictionary = _edit()["chances"]
	for entry in _cards:
		for item: Dictionary in entry["mutations"]:
			chances[ModeSettings.key(entry["info"], item["mutation"])] = roundi(value)
	_changed()


func _set_chance(value: float, key: String) -> void:
	_edit()["chances"][key] = roundi(value)
	_changed()


func _changed() -> void:
	_refresh()
	_send_timer.start()


func _send() -> void:
	if _draft.is_empty():
		return
	var settings := _draft
	_draft = {} # ab jetzt gilt wieder, was der Server schickt
	GameManager.request_set_modes(settings)


# --- Bausteine ---------------------------------------------------------------------

func _box(back: Color, border: Color, width: int) -> StyleBoxFlat:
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


## Ersatz für ein fehlendes Bild: Streifen in einer Farbe, die zum Namen gehört, und der
## Anfangsbuchstabe jedes Wortes.
class Placeholder:
	extends Control

	const TITLE_FONT := preload("res://assets/fonts/title_font.tres")
	var text := ""

	func _draw() -> void:
		var hue := float(absi(text.hash()) % 360) / 360.0
		draw_rect(Rect2(Vector2.ZERO, size), Color.from_hsv(hue, 0.55, 0.42))
		var x := -size.y
		while x < size.x:
			draw_colored_polygon(PackedVector2Array([Vector2(x, size.y), Vector2(x + 28, size.y),
					Vector2(x + 28 + size.y, 0), Vector2(x + size.y, 0)]), Color.from_hsv(hue, 0.6, 0.5))
			x += 56.0
		var letters := ""
		for word in text.replace("-", " ").split(" ", false):
			letters += word.left(1).to_upper()
		var where := Vector2(0, size.y / 2.0 + 28.0)
		draw_string_outline(TITLE_FONT, where, letters, HORIZONTAL_ALIGNMENT_CENTER, size.x, 76, 16, Color(0, 0, 0, 0.45))
		draw_string(TITLE_FONT, where, letters, HORIZONTAL_ALIGNMENT_CENTER, size.x, 76, Color(1, 1, 1, 0.92))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	_send()
	queue_free()
