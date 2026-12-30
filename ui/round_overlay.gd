extends Control
## Overlay während einer Partie: Intro, Countdown, Rundenergebnis,
## Zwischenstand (results_board.gd), Warten beim Beitritt (waiting_screen.gd) und Endstand.
## Inhalte kommen komplett aus dem GameManager.
## Während PLAYING ist das Overlay (bis auf die Rundenanzeige) unsichtbar;
## das Minispiel zeigt dann sein eigenes HUD.
## ESC öffnet ein kleines Menü zum Verlassen der Partie.

const Teams := preload("res://core/teams.gd")
const TeamDraw := preload("res://ui/team_draw.gd")
const MutationSplash := preload("res://ui/mutation_splash.gd")
const FinaleSplash := preload("res://ui/finale_splash.gd")
const VoteScreen := preload("res://ui/vote_screen.gd")
const AwardsScreen := preload("res://ui/awards_screen.gd")
const RatingBar := preload("res://ui/rating_bar.gd")
const VictoryScreen := preload("res://ui/victory_screen.gd")
const Highscores := preload("res://core/highscores.gd")
const SettingsPanel := preload("res://ui/settings_panel.gd")
const NetSyncPanel := preload("res://ui/net_sync_panel.gd")
const LoadingClip := preload("res://ui/loading_clip.gd")
const ResultsBoard := preload("res://ui/results_board.gd")
const WaitingScreen := preload("res://ui/waiting_screen.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const GlassShader := preload("res://core/shaders/glass.gdshader")
const BarShader := preload("res://core/shaders/shine_bar.gdshader")
const WaveShader := preload("res://core/shaders/shockwave.gdshader")

@onready var _round_label: Label = %RoundLabel
@onready var _panel: PanelContainer = %Panel
@onready var _title: Label = %Title
@onready var _subtitle: Label = %Subtitle
@onready var _body: VBoxContainer = %Body
@onready var _footer: Label = %Footer
@onready var _countdown_label: Label = %CountdownLabel
@onready var _pause_menu: Control = %PauseMenu

## Farben von 3, 2, 1 und Los
const COUNT_COLORS: Array[Color] = [Color(0.4, 1.0, 0.5), Color(1.0, 0.82, 0.25), Color(1.0, 0.55, 0.2), Color(1.0, 0.3, 0.3)]
const RECORD_COLOR := Color(1.0, 0.82, 0.25)

## "Los!" wird kurz nach dem Countdown angezeigt.
var _go_until_msec := 0
var _last_phase := -1
var _language := Languages.active()
var _background: PartyBackground # im Ladescreen (Intro) und im Zwischenstand sichtbar
var _glass: ColorRect # Milchglas über dem Hintergrund im Ladescreen
var _load_bar: ColorRect
var _load_track: Control
var _load_shown := 0.0
## Ergebnis/Zwischenstand und wofür sie gebaut sind; Warten beim Beitritt mitten in der Runde
var _board: Control = null
var _board_key := ""
var _waiting: Control = null
var _wave: ColorRect
var _pause_glass: ColorRect
var _count_shown := -1
var _count_age := 9.0
var _load_label: Label
var _loading_clip: Control = null # Clip und Kurztext im Ladescreen
var _mouse_note: Label = null # „Braucht Maus und Tastatur“, nur in Modi ohne Controller
var _team_draw: Control = null
var _mutation_splash: Control = null
## Bildschirm der Phasen FINALE, VOTE und AWARDS, und zu welcher Phase er gehört
var _show: Control = null
var _show_phase := -1
var _rating_bar: Control = null
var _victory: Control = null
var _net_sync_button: Button # nur für den Spielleiter sichtbar (Netz-Sync)


func _ready() -> void:
	_background = PartyBackground.new()
	_background.visible = false
	add_child(_background)
	move_child(_background, 0)
	_glass = ColorRect.new()
	_glass.material = ShaderMaterial.new()
	_glass.material.shader = GlassShader
	_glass.material.set_shader_parameter(&"darkness", 0.6)
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_glass.visible = false
	add_child(_glass)
	move_child(_glass, 1)
	_wave = ColorRect.new()
	_wave.material = ShaderMaterial.new()
	_wave.material.shader = WaveShader
	_wave.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wave.visible = false
	add_child(_wave)
	move_child(_wave, _countdown_label.get_index())
	PartyTheme.make_title(_title, 40)
	PartyTheme.make_title(_countdown_label, 200)
	_countdown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PartyTheme.glow(_panel, PartyTheme.VIOLET, 0.6)
	PartyTheme.make_title($PauseMenu/Panel/Margin/VBox/PauseTitle, 34)
	PartyTheme.glow($PauseMenu/Panel, PartyTheme.GOLD, 0.45)
	$PauseMenu/Dim.queue_free()
	_pause_glass = ColorRect.new()
	PartyTheme.make_glass(_pause_glass)
	_pause_glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_glass.visible = false
	_pause_menu.add_sibling(_pause_glass)
	move_child(_pause_glass, _pause_menu.get_index())
	_round_label.add_theme_stylebox_override("normal", PartyTheme.box(Color(PartyTheme.NIGHT, 0.82), Color(PartyTheme.GOLD, 0.5), 1, 10, 12, 3))
	GameManager.state_changed.connect(_refresh)
	%ResumeButton.pressed.connect(_set_menu_open.bind(false))
	%LeaveButton.pressed.connect(NetworkManager.leave)
	var settings_button := Button.new()
	settings_button.text = "Einstellungen"
	settings_button.pressed.connect(func() -> void:
		var panel := SettingsPanel.new()
		_pause_menu.visible = false
		panel.closed.connect(_set_menu_open.bind(true))
		add_child(panel))
	%LeaveButton.add_sibling(settings_button)
	settings_button.get_parent().move_child(settings_button, %LeaveButton.get_index())
	_net_sync_button = Button.new()
	_net_sync_button.text = "Netz-Sync"
	_net_sync_button.tooltip_text = "Spielleiter: Vorhersage fremder Spieler je Minispiel einstellen"
	_net_sync_button.visible = false
	_net_sync_button.pressed.connect(func() -> void:
		var panel := NetSyncPanel.new()
		_pause_menu.visible = false
		panel.closed.connect(_set_menu_open.bind(true))
		add_child(panel))
	%LeaveButton.add_sibling(_net_sync_button)
	_net_sync_button.get_parent().move_child(_net_sync_button, %LeaveButton.get_index())
	MenuPad.page(self, func() -> void: pass) # B öffnet kein Menü, das macht Start
	add_to_group(MenuPad.DEVICE)
	MenuPad.window(_pause_menu, _set_menu_open.bind(false))
	MenuPad.first(%ResumeButton)
	_refresh()


## Sprache im Pausenmenü gewechselt: Zusammengesetztes neu bauen (kurze Ansagen laufen einfach aus).
func _notification(what: int) -> void:
	if what != NOTIFICATION_TRANSLATION_CHANGED or not is_node_ready() or _language == Languages.active():
		return
	_language = Languages.active()
	_board_key = ""
	for screen: Control in [_waiting, _victory]:
		if screen:
			screen.queue_free()
	_waiting = null
	_victory = null
	_refresh()


func _exit_tree() -> void:
	GameManager.local_menu_open = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_set_menu_open(not _pause_menu.visible)
		get_viewport().set_input_as_handled()


func _set_menu_open(open: bool) -> void:
	_pause_menu.visible = open
	_pause_glass.visible = open
	GameManager.local_menu_open = open
	_net_sync_button.visible = NetworkManager.is_local_leader()
	if open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	if GameManager.phase == GameManager.Phase.INTRO:
		_update_loading()
	var left := GameManager.get_phase_time_left()
	match GameManager.phase:
		GameManager.Phase.COUNTDOWN:
			_show_count(maxi(1, ceili(left)))
		GameManager.Phase.PLAYING:
			if Time.get_ticks_msec() < _go_until_msec:
				_show_count(0)
			else:
				_countdown_label.visible = false
		_:
			_countdown_label.visible = false
	_animate_count(delta)
	match GameManager.phase:
		GameManager.Phase.INTRO:
			_footer.text = tr("Weiter in %d …") % ceili(left)
		_:
			_footer.text = ""


## Neue Zahl im Countdown (0 = Los!): knallt groß herein, dahinter eine Druckwelle in ihrer Farbe.
func _show_count(number: int) -> void:
	_countdown_label.visible = true
	if number == _count_shown:
		return
	_count_shown = number
	_count_age = 0.0
	var color := COUNT_COLORS[mini(number, 3)]
	_countdown_label.text = str(number) if number > 0 else "LOS!"
	_countdown_label.add_theme_color_override("font_color", color)
	_wave.material.set_shader_parameter(&"tint", color)


func _animate_count(delta: float) -> void:
	_count_age += delta
	_wave.visible = _count_age < 1.2 and _countdown_label.visible
	if not _countdown_label.visible:
		_count_shown = -1 if GameManager.phase != GameManager.Phase.PLAYING else _count_shown
		return
	_wave.material.set_shader_parameter(&"t", _count_age)
	_wave.material.set_shader_parameter(&"aspect", size.x / maxf(size.y, 1.0))
	_countdown_label.pivot_offset = _countdown_label.size / 2.0
	_countdown_label.scale = Vector2.ONE * (1.0 + 1.1 * exp(-_count_age * 9.0) - 0.12 * minf(_count_age, 1.0))
	_countdown_label.rotation = sin(_count_age * 26.0) * 0.07 * exp(-_count_age * 6.0)


## Ergebnis bzw. Zwischenstand aufbauen. _refresh läuft auch, wenn mittendrin jemand geht: Dann nur neu
## bauen, wenn sich etwas geändert hat, und ohne die Auftritte zu wiederholen.
func _show_board(standings: bool) -> void:
	_panel.visible = false
	var key := "%s|%d|%s|%s" % [standings, GameManager.round_index, GameManager.standings if standings else GameManager.round_results,
			GameManager.record] # im Team-Modus folgt die Teamwertung daraus
	if _board and key == _board_key:
		return
	var again := _board != null and _last_phase == GameManager.phase
	if _board:
		_board.queue_free()
	_board_key = key
	_board = ResultsBoard.create(standings, again)
	add_child(_board)
	move_child(_board, _countdown_label.get_index())


func _refresh() -> void:
	_loading_clip = null
	var info := GameManager.get_current_info()
	_round_label.text = tr("Runde %d / %d") % [GameManager.round_index, GameManager.rounds_total] \
			if GameManager.round_index > 0 else ""
	if GameManager.is_finale():
		_round_label.text = tr("FINALE ×%d") % GameManager.FINALE_FACTOR
	if info:
		_round_label.text += " – " + tr(info.title)
	var mutation := GameManager.get_current_mutation()
	if mutation:
		# Kurz halten: In der Mitte oben zeigen manche Minispiele ihre Runde an
		_round_label.text += ": " + tr(mutation.title)
	_clear_body()
	_panel.visible = true
	# Intro = Ladescreen: deckender Hintergrund, dahinter wird das Minispiel aufgebaut und
	# schon gerendert (Shader kompilieren), erst beim Countdown sieht man die Szene.
	_background.visible = GameManager.phase in [GameManager.Phase.STANDINGS, GameManager.Phase.INTRO]
	_glass.visible = GameManager.phase == GameManager.Phase.INTRO
	if _board and not GameManager.phase in [GameManager.Phase.ROUND_RESULTS, GameManager.Phase.STANDINGS]:
		_board.queue_free()
		_board = null
	var waits := GameManager.minigame == null and GameManager.phase in [GameManager.Phase.COUNTDOWN, GameManager.Phase.PLAYING]
	if waits and _waiting == null:
		_waiting = WaitingScreen.new()
		add_child(_waiting)
		move_child(_waiting, _pause_glass.get_index())
	elif not waits and _waiting:
		_waiting.queue_free()
		_waiting = null
	_load_bar = null
	if GameManager.phase != GameManager.Phase.TEAM_DRAW and _team_draw:
		_team_draw.queue_free()
		_team_draw = null
	if GameManager.phase != GameManager.Phase.MUTATION and _mutation_splash:
		_mutation_splash.queue_free()
		_mutation_splash = null
	if _show and GameManager.phase != _show_phase:
		_show.queue_free()
		_show = null
	_round_label.modulate = RECORD_COLOR if GameManager.is_finale() else Color.WHITE

	match GameManager.phase:
		GameManager.Phase.FINALE:
			_open_show(FinaleSplash)
		GameManager.Phase.VOTE:
			_open_show(VoteScreen)
		GameManager.Phase.AWARDS:
			_round_label.text = ""
			_open_show(AwardsScreen)
		GameManager.Phase.TEAM_DRAW:
			_panel.visible = false
			if _team_draw == null:
				_team_draw = TeamDraw.new()
				add_child(_team_draw)
				move_child(_team_draw, _pause_glass.get_index()) # Pausenmenü bleibt oben
		GameManager.Phase.MUTATION:
			_panel.visible = false
			if _mutation_splash == null:
				_mutation_splash = MutationSplash.new()
				add_child(_mutation_splash)
				move_child(_mutation_splash, _pause_glass.get_index()) # Pausenmenü bleibt oben
		GameManager.Phase.INTRO:
			_show_intro(info)
		GameManager.Phase.COUNTDOWN:
			_panel.visible = false
		GameManager.Phase.PLAYING:
			if _last_phase == GameManager.Phase.COUNTDOWN:
				_go_until_msec = Time.get_ticks_msec() + 800
			# Wer erst während der Runde beigetreten ist, hat das Minispiel nicht geladen.
			_panel.visible = false
			if GameManager.minigame == null:
				_go_until_msec = 0
		GameManager.Phase.ROUND_RESULTS:
			_show_board(false)
			# Nur beim Wechsel ins Ergebnis: _refresh läuft auch, wenn z. B. jemand geht.
			if _last_phase == GameManager.Phase.PLAYING and GameManager.has_round_winner():
				Sfx.play("sieg", -6.0, 0.0, self)
		GameManager.Phase.STANDINGS:
			_show_board(true)
		GameManager.Phase.FINAL_RESULTS:
			_panel.visible = false
			_round_label.text = ""
			if _victory == null:
				_victory = VictoryScreen.new()
				add_child(_victory)
				move_child(_victory, _pause_glass.get_index()) # Pausenmenü bleibt oben
		_:
			_panel.visible = false
	_round_label.visible = _round_label.text != "" and not waits and _panel.visible == false \
			and not GameManager.phase in [GameManager.Phase.FINALE, GameManager.Phase.VOTE, GameManager.Phase.TEAM_DRAW, GameManager.Phase.MUTATION]
	_round_label.reset_size()
	_update_rating_bar()
	_last_phase = GameManager.phase


## Bildschirm einer Ansage-Phase einmal aufbauen; das Pausenmenü bleibt darüber.
func _open_show(script: GDScript) -> void:
	_panel.visible = false
	if _show:
		return
	_show = script.new()
	_show_phase = GameManager.phase
	add_child(_show)
	move_child(_show, _pause_glass.get_index())


func _update_rating_bar() -> void:
	var wanted := GameManager.can_rate()
	if wanted and _rating_bar == null:
		_rating_bar = RatingBar.new()
		add_child(_rating_bar)
	elif not wanted and _rating_bar:
		_rating_bar.queue_free()
		_rating_bar = null
	if _rating_bar:
		move_child(_rating_bar, _pause_glass.get_index())


func _show_intro(info: MinigameInfo) -> void:
	if info == null:
		return
	var mode := Teams.versus_text(GameManager.teams) if not GameManager.teams.is_empty() else tr("Jeder gegen jeden")
	if GameManager.is_average_round():
		mode = tr("Jeder für sich, der Schnitt im Team zählt")
	_set_header(info.title, tr("Runde %d von %d · %s") % [GameManager.round_index, GameManager.rounds_total, mode])
	if GameManager.is_finale():
		_subtitle.text = tr("FINALE, doppelte Punkte · %s") % mode
		_subtitle.modulate = RECORD_COLOR
	var shown_names := Keybinds.pad_names
	Keybinds.pad_names = PadPlay.names_for(info.id) # im Minispiel hält sie dann PadPlay aktuell
	var mutation := GameManager.get_current_mutation()
	var notes: Array[String] = []
	var controls := mutation.controls if mutation and mutation.controls != "" else info.controls
	if controls != "":
		notes.append(tr("Steuerung: %s") % Keybinds.fill(tr(PadPlay.text(controls))))
	if info.emotes_while_playing:
		notes.append(PadPlay.emote_hint("Emotes: {emote_menu} halten oder 1 bis 8", "Emotes: {emote_menu} öffnet das Rad")) # loc
	# Clip aus einer echten Runde, daneben Kurztext mit markierten Kernpunkten (auch zur Mutation)
	# und die Steuerung
	_loading_clip = LoadingClip.create(info, mutation, notes, not GameManager.teams.is_empty())
	_body.add_child(_loading_clip)
	Keybinds.pad_names = shown_names
	for i in GameManager.teams.size():
		var names: Array = GameManager.teams[i].map(func(id: int) -> String: return NetworkManager.get_player_name(id))
		var team := tr(Teams.team_name(i))
		# Heißen die Teams hier anders als in der Lobby (z. B. Team Orange), steht das feste Team dabei
		if i < GameManager.round_slots.size() and Teams.team_name(i) != Teams.fixed_name(GameManager.round_slots[i]):
			team = "%s (%s)" % [team, tr(Teams.fixed_name(GameManager.round_slots[i]))]
		_add_text("%s: %s" % [team, ", ".join(names)], Teams.team_color(i))
	_mouse_note = null
	if not PadPlay.MODES.has(info.id):
		_mouse_note = _add_text("Braucht Maus und Tastatur", PartyTheme.GOLD)
		_mouse_note.visible = MenuPad.pad() >= 0
	if GameManager.minigame and not GameManager.minigame.is_participant():
		_add_text("Du schaust in dieser Runde zu.", Color(1, 0.6, 0.6))
	var own_records := GameManager.server_records.headline()
	if own_records != "" and not (GameManager.record.is_empty() and GameManager.board.is_empty()):
		Loc.raw(_add_text(own_records, PartyTheme.SOFT))
	_add_record(info)
	_add_board(info, 5, true)
	# Ladebalken
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_load_track = Panel.new()
	_load_track.add_theme_stylebox_override("panel", PartyTheme.box(Color(PartyTheme.INK, 0.8), Color(PartyTheme.VIOLET, 0.4), 1, 8))
	_load_track.custom_minimum_size = Vector2(0, 16)
	_load_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_load_track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_load_bar = ColorRect.new()
	_load_bar.material = ShaderMaterial.new()
	_load_bar.material.shader = BarShader
	_load_bar.material.set_shader_parameter(&"radius", 6.0)
	_load_bar.position = Vector2(2, 2)
	_load_track.add_child(_load_bar)
	_load_shown = 0.0
	box.add_child(_load_track)
	_load_label = Label.new()
	_load_label.custom_minimum_size = Vector2(110, 0)
	box.add_child(_load_label)
	_body.add_child(box)
	_update_loading()
	_fit_intro.call_deferred()


## Controller übernommen oder weggelegt (Gruppe MenuPad.DEVICE): Den Hinweis sieht nur, wer ihn gerade benutzt.
func pad_changed() -> void:
	if not is_instance_valid(_mouse_note) or not is_instance_valid(_loading_clip):
		return
	_mouse_note.visible = MenuPad.pad() >= 0
	if _mouse_note.visible and _panel.get_combined_minimum_size().y > get_viewport_rect().size.y - 16.0:
		_loading_clip.compact(1.0)
		_fit_intro.call_deferred()


## Mit vielen Teams, Rekord und Bestenliste wird der Ladescreen hoch: dann Clip und Text verkleinern.
func _fit_intro() -> void:
	if _loading_clip == null or not is_instance_valid(_loading_clip) or not _panel.is_inside_tree():
		return
	var room := get_viewport_rect().size.y - 16.0
	var height := _panel.get_combined_minimum_size().y
	if height > room:
		var clip_height := LoadingClip.CLIP_SIZE.y
		_loading_clip.compact(clampf((clip_height - (height - room)) / clip_height, 0.5, 1.0))


func _update_loading() -> void:
	if _load_bar == null or not is_instance_valid(_load_bar):
		return
	var done := GameManager.minigame != null and GameManager.loading_progress >= 1.0
	var shown := 1.0 if done else GameManager.loading_progress
	_load_shown = lerpf(_load_shown, shown, 0.25)
	_load_bar.size = Vector2(maxf((_load_track.size.x - 4.0) * _load_shown, 12.0), 12.0)
	_load_bar.material.set_shader_parameter(&"rect_size", _load_bar.size)
	_load_bar.material.set_shader_parameter(&"tint", Color(0.4, 1.0, 0.5) if done else PartyTheme.GOLD)
	_glass.material.set_shader_parameter(&"aspect", size.x / maxf(size.y, 1.0))
	_load_label.text = "Bereit!" if done else tr("Lädt … %d %%") % roundi(shown * 100.0)


## Ewiger Rekord des Minispiels (im Ladescreen).
func _add_record(info: MinigameInfo) -> void:
	var record := GameManager.record
	if info == null or record.is_empty():
		return
	var variant := Loc.render(record["variant"])
	if variant != "":
		variant = " (%s)" % variant
	if not record.has("name"):
		_add_text(tr("Rekord%s: noch keiner, hol ihn dir!") % variant, RECORD_COLOR)
	else:
		_add_text(tr("Rekord%s: %s") % [variant, _record_text(record, info)], RECORD_COLOR)


## Die besten Plätze der Bestenliste; was diese Runde neu ist, in Gold.
func _add_board(info: MinigameInfo, count: int, with_date: bool) -> void:
	var board := GameManager.board
	if info == null or board.is_empty():
		return
	var entries: Array = board["entries"]
	if entries.is_empty():
		_add_text(tr("%s: noch kein Eintrag, hol dir Platz 1!") % Loc.render(board["title"]), RECORD_COLOR)
		return
	_add_text("%s%s" % [Loc.render(board["title"]), tr(" – NEUER REKORD!") if entries[0].has("new") else ""], RECORD_COLOR)
	var grid := GridContainer.new()
	grid.columns = 4 if with_date else 3
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 0)
	for i in mini(count, entries.size()):
		var entry: Dictionary = entries[i]
		var cells: Array[String] = ["%d." % (i + 1),
				Highscores.format_value(entry["value"], info.board == MinigameInfo.Record.FASTEST, info.record_unit),
				entry["name"]]
		if with_date:
			cells.append(Highscores.format_date(entry["date"]))
		for text in cells:
			var label := Label.new()
			Loc.raw(label)
			label.text = text
			label.modulate = RECORD_COLOR if entry.has("new") else Color(0.85, 0.85, 0.85)
			label.add_theme_font_size_override("font_size", 16)
			grid.add_child(label)
	_body.add_child(grid)


func _record_value(entry: Dictionary, info: MinigameInfo) -> String:
	return Highscores.format_value(entry["value"], info.record == MinigameInfo.Record.FASTEST, info.record_unit)


func _record_text(entry: Dictionary, info: MinigameInfo) -> String:
	return tr("%s von %s, %s") % [_record_value(entry, info), entry["name"], Highscores.format_date(entry["date"])]


# --- Bausteine -----------------------------------------------------------------

func _clear_body() -> void:
	for child in _body.get_children():
		child.queue_free()
	_subtitle.modulate = Color(0.8, 0.8, 0.8)


func _set_header(title: String, subtitle: String) -> void:
	_title.text = title
	_subtitle.text = subtitle
	_subtitle.visible = subtitle != ""


func _add_text(text: String, color: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.modulate = color
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size.x = 500
	_body.add_child(label)
	return label
