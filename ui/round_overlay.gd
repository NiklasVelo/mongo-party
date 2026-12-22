extends Control
## Overlay während einer Partie: Intro, Countdown, Rundenergebnis,
## Zwischenstand und Endstand. Inhalte kommen komplett aus dem GameManager.
## Während PLAYING ist das Overlay (bis auf die Rundenanzeige) unsichtbar;
## das Minispiel zeigt dann sein eigenes HUD.
## ESC öffnet ein kleines Menü zum Verlassen der Partie.

const PlayerColors := preload("res://core/player_colors.gd")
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

@onready var _round_label: Label = %RoundLabel
@onready var _panel: PanelContainer = %Panel
@onready var _title: Label = %Title
@onready var _subtitle: Label = %Subtitle
@onready var _body: VBoxContainer = %Body
@onready var _footer: Label = %Footer
@onready var _countdown_label: Label = %CountdownLabel
@onready var _pause_menu: Control = %PauseMenu

## Bis zu so viele Zeilen stehen untereinander, mehr in zwei Spalten.
const MAX_ROWS := 8
const RECORD_COLOR := Color(1.0, 0.82, 0.25)

## "Los!" wird kurz nach dem Countdown angezeigt.
var _go_until_msec := 0
var _last_phase := -1
var _background: PartyBackground # im Ladescreen (Intro) und im Zwischenstand sichtbar
var _rows: Control # wohin _add_row schreibt
var _load_bar: ProgressBar
var _load_label: Label
var _loading_clip: Control = null # Clip und Kurztext im Ladescreen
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
	_refresh()


func _exit_tree() -> void:
	GameManager.local_menu_open = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_set_menu_open(not _pause_menu.visible)
		get_viewport().set_input_as_handled()


func _set_menu_open(open: bool) -> void:
	_pause_menu.visible = open
	GameManager.local_menu_open = open
	_net_sync_button.visible = NetworkManager.is_local_leader()
	if open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(_delta: float) -> void:
	if GameManager.phase == GameManager.Phase.INTRO:
		_update_loading()
	var left := GameManager.get_phase_time_left()
	match GameManager.phase:
		GameManager.Phase.COUNTDOWN:
			_countdown_label.text = str(maxi(1, ceili(left)))
			_countdown_label.visible = true
		GameManager.Phase.PLAYING:
			_countdown_label.text = "Los!"
			_countdown_label.visible = Time.get_ticks_msec() < _go_until_msec
		_:
			_countdown_label.visible = false
	match GameManager.phase:
		GameManager.Phase.INTRO, GameManager.Phase.ROUND_RESULTS, GameManager.Phase.STANDINGS:
			_footer.text = "Weiter in %d …" % ceili(left)
		_:
			_footer.text = ""


func _refresh() -> void:
	_loading_clip = null
	var info := GameManager.get_current_info()
	_round_label.text = "Runde %d / %d" % [GameManager.round_index, GameManager.rounds_total] \
			if GameManager.round_index > 0 else ""
	if GameManager.is_finale():
		_round_label.text = "FINALE ×%d" % GameManager.FINALE_FACTOR
	if info:
		_round_label.text += " – " + info.title
	var mutation := GameManager.get_current_mutation()
	if mutation:
		# Kurz halten: In der Mitte oben zeigen manche Minispiele ihre Runde an
		_round_label.text += ": " + mutation.title
	_clear_body()
	_panel.visible = true
	# Intro = Ladescreen: deckender Hintergrund, dahinter wird das Minispiel aufgebaut und
	# schon gerendert (Shader kompilieren), erst beim Countdown sieht man die Szene.
	_background.visible = GameManager.phase in [GameManager.Phase.STANDINGS, GameManager.Phase.INTRO]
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
				move_child(_team_draw, _pause_menu.get_index()) # Pausenmenü bleibt oben
		GameManager.Phase.MUTATION:
			_panel.visible = false
			if _mutation_splash == null:
				_mutation_splash = MutationSplash.new()
				add_child(_mutation_splash)
				move_child(_mutation_splash, _pause_menu.get_index()) # Pausenmenü bleibt oben
		GameManager.Phase.INTRO:
			_show_intro(info)
		GameManager.Phase.COUNTDOWN:
			_panel.visible = false
		GameManager.Phase.PLAYING:
			if _last_phase == GameManager.Phase.COUNTDOWN:
				_go_until_msec = Time.get_ticks_msec() + 800
			# Wer erst während der Runde beigetreten ist, hat das Minispiel nicht geladen.
			if GameManager.minigame == null:
				_set_header("Runde läuft …", "Du steigst in der nächsten Runde ein.")
				_go_until_msec = 0
			else:
				_panel.visible = false
		GameManager.Phase.ROUND_RESULTS:
			_show_round_results(info)
			# Nur beim Wechsel ins Ergebnis: _refresh läuft auch, wenn z. B. jemand geht.
			if _last_phase == GameManager.Phase.PLAYING and GameManager.has_round_winner():
				Sfx.play("sieg", -6.0, 0.0, self)
		GameManager.Phase.STANDINGS:
			_set_header("Zwischenstand", "nach Runde %d von %d" % [GameManager.round_index, GameManager.rounds_total])
			_show_standings()
		GameManager.Phase.FINAL_RESULTS:
			_panel.visible = false
			_round_label.text = ""
			if _victory == null:
				_victory = VictoryScreen.new()
				add_child(_victory)
				move_child(_victory, _pause_menu.get_index()) # Pausenmenü bleibt oben
		_:
			_panel.visible = false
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
	move_child(_show, _pause_menu.get_index())


func _update_rating_bar() -> void:
	var wanted := GameManager.can_rate()
	if wanted and _rating_bar == null:
		_rating_bar = RatingBar.new()
		add_child(_rating_bar)
	elif not wanted and _rating_bar:
		_rating_bar.queue_free()
		_rating_bar = null
	if _rating_bar:
		move_child(_rating_bar, _pause_menu.get_index())


func _show_intro(info: MinigameInfo) -> void:
	if info == null:
		return
	var mode := Teams.versus_text(GameManager.teams) if not GameManager.teams.is_empty() else "Jeder gegen jeden"
	_set_header(info.title, "Runde %d von %d · %s" % [GameManager.round_index, GameManager.rounds_total, mode])
	if GameManager.is_finale():
		_subtitle.text = "FINALE, doppelte Punkte · " + mode
		_subtitle.modulate = RECORD_COLOR
	var mutation := GameManager.get_current_mutation()
	var notes: Array[String] = []
	var controls := mutation.controls if mutation and mutation.controls != "" else info.controls
	if controls != "":
		notes.append("Steuerung: " + Keybinds.fill(controls))
	if info.emotes_while_playing:
		notes.append(Keybinds.fill("Emotes: {emote_menu} halten oder 1 bis 8"))
	# Clip aus einer echten Runde, daneben Kurztext mit markierten Kernpunkten (auch zur Mutation)
	# und die Steuerung
	_loading_clip = LoadingClip.create(info, mutation, notes)
	_body.add_child(_loading_clip)
	for i in GameManager.teams.size():
		var names: Array = GameManager.teams[i].map(func(id: int) -> String: return NetworkManager.get_player_name(id))
		_add_text("%s: %s" % [Teams.team_name(i), ", ".join(names)], Teams.team_color(i))
	if GameManager.minigame and not GameManager.minigame.is_participant():
		_add_text("Du schaust in dieser Runde zu.", Color(1, 0.6, 0.6))
	_add_record(info)
	_add_board(info, 5, true)
	# Ladebalken
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_load_bar = ProgressBar.new()
	_load_bar.show_percentage = false
	_load_bar.custom_minimum_size = Vector2(0, 10)
	_load_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_load_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_load_bar.max_value = 1.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.45, 0.8, 1.0)
	fill.set_corner_radius_all(5)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.45)
	back.set_corner_radius_all(5)
	_load_bar.add_theme_stylebox_override("fill", fill)
	_load_bar.add_theme_stylebox_override("background", back)
	box.add_child(_load_bar)
	_load_label = Label.new()
	_load_label.custom_minimum_size = Vector2(110, 0)
	box.add_child(_load_label)
	_body.add_child(box)
	_update_loading()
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
	_load_bar.value = lerpf(_load_bar.value, shown, 0.25)
	_load_label.text = "Bereit!" if done else "Lädt … %d %%" % roundi(shown * 100.0)


func _show_round_results(info: MinigameInfo) -> void:
	_set_header("Ergebnis", info.title if info else "")
	if GameManager.is_finale():
		_subtitle.text += " · doppelte Punkte!"
		_subtitle.modulate = RECORD_COLOR
	_add_record(info)
	_begin_rows(GameManager.round_results.size())
	for r: Dictionary in GameManager.round_results:
		var place := "%d." % r["place"] if r["place"] > 0 else "–"
		_add_row(place, r["name"], r["color"], "+%d" % r["points"], r["place"] > 0)
	# Mit vielen Spielern ist weniger Platz
	_add_board(info, 5 if GameManager.round_results.size() <= 4 else 3, false)


## Ewiger Rekord des Minispiels; groß, wenn er gerade gebrochen wurde.
func _add_record(info: MinigameInfo) -> void:
	var record := GameManager.record
	if info == null or record.is_empty():
		return
	var variant: String = " (%s)" % record["variant"] if record["variant"] != "" else ""
	if not record.has("name"):
		_add_text("Rekord%s: noch keiner, hol ihn dir!" % variant, RECORD_COLOR)
	elif not record.get("broken", false):
		_add_text("Rekord%s: %s" % [variant, _record_text(record, info)], RECORD_COLOR)
	else:
		var title := _add_text("NEUER REKORD!", RECORD_COLOR)
		title.add_theme_font_size_override("font_size", 34)
		var tween := title.create_tween().set_loops(6)
		tween.tween_property(title, "modulate", Color.WHITE, 0.3)
		tween.tween_property(title, "modulate", RECORD_COLOR, 0.3)
		var line := _add_text("%s: %s%s" % [record["name"], _record_value(record, info), variant], RECORD_COLOR)
		line.add_theme_font_size_override("font_size", 22)
		var old: Dictionary = record["old"]
		_add_text("Der allererste Rekord hier" if old.is_empty() else "Vorher: " + _record_text(old, info),
				Color(0.8, 0.8, 0.8))


## Die besten Plätze der Bestenliste; was diese Runde neu ist, in Gold.
func _add_board(info: MinigameInfo, count: int, with_date: bool) -> void:
	var board := GameManager.board
	if info == null or board.is_empty():
		return
	var entries: Array = board["entries"]
	if entries.is_empty():
		_add_text("%s: noch kein Eintrag, hol dir Platz 1!" % board["title"], RECORD_COLOR)
		return
	_add_text("%s%s" % [board["title"], " – NEUER REKORD!" if entries[0].has("new") else ""], RECORD_COLOR)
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
			label.text = text
			label.modulate = RECORD_COLOR if entry.has("new") else Color(0.85, 0.85, 0.85)
			label.add_theme_font_size_override("font_size", 16)
			grid.add_child(label)
	_body.add_child(grid)


func _record_value(entry: Dictionary, info: MinigameInfo) -> String:
	return Highscores.format_value(entry["value"], info.record == MinigameInfo.Record.FASTEST, info.record_unit)


func _record_text(entry: Dictionary, info: MinigameInfo) -> String:
	return "%s von %s, %s" % [_record_value(entry, info), entry["name"], Highscores.format_date(entry["date"])]


func _show_standings() -> void:
	var place := 0
	var last_total := -1
	_begin_rows(GameManager.standings.size())
	for i in GameManager.standings.size():
		var s: Dictionary = GameManager.standings[i]
		if s["total"] != last_total:
			place = i + 1
			last_total = s["total"]
		var player_name: String = s["name"] + ("" if s["connected"] else " (getrennt)")
		_add_row("%d." % place, player_name, s["color"], "%d Pkt." % s["total"], s["connected"])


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


## Vor den Zeilen von _add_row aufrufen: legt bei vielen zwei Spalten an (erst links hinunter,
## dann rechts), damit alles auf den Bildschirm passt.
func _begin_rows(count: int) -> void:
	_rows = _body
	if count <= MAX_ROWS:
		return
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 36)
	_body.add_child(columns)
	_rows = columns
	for i in 2:
		var box := VBoxContainer.new()
		box.custom_minimum_size.x = 400
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override("separation", 6)
		columns.add_child(box)
	columns.set_meta("per_column", ceili(count / 2.0))


func _add_row(place: String, player_name: String, color: int, value: String, active: bool) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.modulate.a = 1.0 if active else 0.5

	var place_label := Label.new()
	place_label.text = place
	place_label.custom_minimum_size.x = 40
	row.add_child(place_label)

	var swatch := ColorRect.new()
	swatch.custom_minimum_size = Vector2(22, 22)
	swatch.color = PlayerColors.get_color(color)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(swatch)

	var name_label := Label.new()
	name_label.text = player_name
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)

	var value_label := Label.new()
	value_label.text = value
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.custom_minimum_size.x = 90
	row.add_child(value_label)

	for label: Label in [place_label, name_label, value_label]:
		label.add_theme_font_size_override("font_size", 20)
	if _rows.has_meta("per_column"):
		var left: Control = _rows.get_child(0)
		(left if left.get_child_count() < int(_rows.get_meta("per_column")) else _rows.get_child(1)).add_child(row)
	else:
		_rows.add_child(row)
