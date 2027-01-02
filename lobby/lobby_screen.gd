extends Control
## Lobby (Etappe 7b, docs/plan-konten.md): Alle Spieler stehen groß nebeneinander auf der Bühne
## (PartyBackground.show_lineup), Name darüber, Spielleiter und „bereit“ markiert. Oben die
## Reiterleiste (Lobby · Spind · Shop · Battle Pass), unten rechts „Bereit“ bzw. „Spiel starten“,
## links klein die Einstellungen des Spielleiters (Runden, Serversprache, Modi, Team-Modus, Bots), im Team-Modus
## rechts die Teams (team_panel.gd). Die Spielerfarbe gibt es im Spind.

const CmdLine := preload("res://core/cmdline.gd")
const SettingsPanel := preload("res://ui/settings_panel.gd")
const EmoteWheel := preload("res://ui/emote_wheel.gd")
const ModeMenu := preload("res://ui/mode_menu.gd")
const TeamPanel := preload("res://lobby/team_panel.gd")
const HubBar := preload("res://ui/hub_bar.gd")
const PrivateRoundPanel := preload("res://ui/private_round_panel.gd")
const ModerationPanel := preload("res://ui/moderation_panel.gd")
const ServerRecordsPanel := preload("res://ui/server_records_panel.gd")
const OverallPanel := preload("res://ui/overall_panel.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const TitleFont := preload("res://assets/fonts/title_font.tres")

const GOLD := Color(1.0, 0.82, 0.2)
const GREEN := Color(0.4, 0.9, 0.5)

var _background: PartyBackground
var _bar: HubBar
var _info_label: Label
var _unofficial_label: Label
## Nur auf dem eigenen Server der Serverliste
var _reach_label: Label
## Nur beim Host mit eingeschalteter Portfreigabe: Hat sie geklappt?
var _forward_label: Label
var _moderate_button: Button
## Auf Servern der Serverliste, für alle: ihre eigene Rekordliste
var _records_button: Button
## Für alle: die zentrale Rangliste über alle Minispiele
var _overall_button: Button
var _rounds_spin: SpinBox
var _language_row: Control
var _language_option: OptionButton
var _language_ids: Array[String] = []
var _modes_button: Button
var _team_switch: CheckButton
var _team_options: Control
var _team_count_spin: SpinBox
var _shuffle_button: Button
var _team_panel: TeamPanel
var _bot_add_button: Button
var _bot_remove_button: Button
var _hint_label: Label
var _ready_button: Button
var _start_button: Button
## Leuchtrahmen: kräftig, wo man als Nächstes klicken soll
var _start_glow: ShaderMaterial
var _ready_glow: ShaderMaterial


func _ready() -> void:
	_background = PartyBackground.new()
	add_child(_background)
	NetworkManager.players_changed.connect(_refresh)
	GameManager.state_changed.connect(_refresh)

	var side := _build_side_panel()
	var bottom := _build_bottom()
	_bar = HubBar.new("Lobby", "Verlassen") # loc
	var team_frame := _build_team_panel()
	_bar.home_nodes = [side, bottom, team_frame]
	_bar.settings_pressed.connect(_open_settings)
	_bar.exit_pressed.connect(NetworkManager.leave)
	_bar.tab_changed.connect(func(id: String) -> void: _background.set_lineup_visible(id == "home"))
	add_child(_bar)
	MenuPad.page(self, _bar.go_back)
	MenuPad.first(_ready_button)
	_bar.home_below = _ready_button

	get_window().title = tr("Partyspiel – %s") % NetworkManager.get_player_name(NetworkManager.local_id())
	PlayerProfiles.server_info_changed.connect(_update_unofficial)
	_update_unofficial()
	PreferredColor.request_on_join()
	_refresh()
	if CmdLine.has_flag("auto-ready"):
		NetworkManager.request_set_ready(true)
	# --add-bots N: als Host (nur Entwicklerbuilds) gleich N Bots wie per Knopf starten
	if DevBots.available() and CmdLine.has_flag("add-bots"):
		for i in CmdLine.get_value("add-bots", "1").to_int():
			DevBots.get_instance(get_tree()).add_bot()
	for tab in ["spind", "shop", "pass"]: # nur zum Testen: --lobby-tab spind
		if CmdLine.get_value("lobby-tab") == tab:
			_bar.select.call_deferred(tab)


## Links oben, klein: Server, Runden, Modi & Mutationen, Bots.
func _build_side_panel() -> Control:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.06, 0.14, 0.72)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(12)
	style.border_color = Color(PartyTheme.VIOLET, 0.4)
	style.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", style)
	PartyTheme.glow(panel, PartyTheme.VIOLET, 0.1, 10.0)
	panel.position = Vector2(14, HubBar.HEIGHT + 14)
	panel.custom_minimum_size.x = 236
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	_info_label = _label("", 14, Color(1, 1, 1, 0.7))
	box.add_child(_info_label)
	if NetworkManager.round_code != "":
		var row := HBoxContainer.new()
		var code := _label(NetworkManager.round_code, 24, GOLD)
		Loc.raw(code)
		code.name = "RoundCode"
		code.add_theme_font_override("font", TitleFont)
		code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(code)
		row.add_child(PrivateRoundPanel.copy_button(func() -> String: return NetworkManager.round_code, "Kopieren"))
		box.add_child(row)
	_unofficial_label = _label("Inoffizieller Server: Runden zählen nicht für Fortschritt.", 13,
			Color(1.0, 0.8, 0.3))
	_unofficial_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_unofficial_label.custom_minimum_size.x = 212
	box.add_child(_unofficial_label)
	_reach_label = _label("", 13, Color(1.0, 0.8, 0.3))
	_reach_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reach_label.custom_minimum_size.x = 212
	box.add_child(_reach_label)
	_forward_label = _label("", 13, Color(1.0, 0.8, 0.3))
	_forward_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_forward_label.custom_minimum_size.x = 212
	Loc.raw(_forward_label) # schon übersetzt
	box.add_child(_forward_label)
	NetworkManager.port_forward.changed.connect(_update_forward)
	_update_forward()
	_moderate_button = Button.new()
	_moderate_button.text = "Spieler verwalten …"
	_moderate_button.pressed.connect(func() -> void: add_child(ModerationPanel.new()))
	box.add_child(_moderate_button)
	_records_button = Button.new()
	_records_button.text = "Rekorde dieses Servers …"
	_records_button.pressed.connect(func() -> void: add_child(ServerRecordsPanel.new()))
	box.add_child(_records_button)
	_overall_button = Button.new()
	_overall_button.text = "Gesamtrangliste …"
	_overall_button.visible = Account.enabled()
	_overall_button.pressed.connect(func() -> void: add_child(OverallPanel.new()))
	box.add_child(_overall_button)
	NetworkManager.moderation_changed.connect(_update_own_server)
	Account.hosted_changed.connect(_update_own_server)
	_update_own_server()
	var rounds := HBoxContainer.new()
	box.add_child(rounds)
	var rounds_label := _label("Runden", 16, Color.WHITE)
	rounds_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rounds.add_child(rounds_label)
	_rounds_spin = SpinBox.new()
	_rounds_spin.min_value = GameManager.MIN_ROUNDS
	_rounds_spin.max_value = GameManager.MAX_ROUNDS
	_rounds_spin.value_changed.connect(func(v: float) -> void: GameManager.request_set_rounds(int(v)))
	rounds.add_child(_rounds_spin)
	box.add_child(_build_language_row())
	_modes_button = Button.new()
	_modes_button.pressed.connect(func() -> void: add_child(ModeMenu.new()))
	box.add_child(_modes_button)
	_team_switch = CheckButton.new()
	_team_switch.text = "Team-Modus"
	_team_switch.tooltip_text = "Feste Teams für die ganze Partie, die Punkte zählen fürs Team"
	_team_switch.toggled.connect(func(on: bool) -> void: GameManager.request_set_team_match(on, GameManager.team_count))
	box.add_child(_team_switch)
	box.add_child(_build_team_options())
	if DevBots.available():
		var bots := HBoxContainer.new()
		box.add_child(bots)
		_bot_add_button = Button.new()
		_bot_add_button.text = "+ Bot"
		_bot_add_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_bot_add_button.pressed.connect(func() -> void:
			DevBots.get_instance(get_tree()).add_bot()
			_refresh_bot_buttons.call_deferred(true))
		bots.add_child(_bot_add_button)
		_bot_remove_button = Button.new()
		_bot_remove_button.text = "− Bot"
		_bot_remove_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_bot_remove_button.pressed.connect(func() -> void:
			DevBots.get_instance(get_tree()).remove_bot()
			_refresh_bot_buttons.call_deferred(true))
		bots.add_child(_bot_remove_button)
	return panel


## Team-Modus: wie viele Teams, und alle zufällig verteilen (nur der Spielleiter).
func _build_team_options() -> Control:
	_team_options = VBoxContainer.new()
	_team_options.add_theme_constant_override("separation", 6)
	var row := HBoxContainer.new()
	_team_options.add_child(row)
	var label := _label("Teams", 16, Color.WHITE)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	_team_count_spin = SpinBox.new()
	_team_count_spin.min_value = GameManager.TeamMatch.MIN_TEAMS
	_team_count_spin.max_value = GameManager.Teams.MAX_TEAMS
	_team_count_spin.value_changed.connect(func(v: float) -> void: GameManager.request_set_team_match(true, int(v)))
	row.add_child(_team_count_spin)
	_shuffle_button = Button.new()
	_shuffle_button.text = "Zufällig verteilen"
	_shuffle_button.pressed.connect(GameManager.request_shuffle_teams)
	_team_options.add_child(_shuffle_button)
	return _team_options


## Rechts die Teams, in einem Rahmen über die ganze Bildhöhe (der Rahmen selbst fängt keine Klicks).
func _build_team_panel() -> Control:
	var frame := Control.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	frame.offset_left = -TeamPanel.WIDTH - 14
	frame.offset_right = -14
	frame.offset_top = HubBar.HEIGHT + 14
	_team_panel = TeamPanel.new()
	frame.add_child(_team_panel)
	return frame


func _refresh_teams(is_leader: bool) -> void:
	_team_switch.set_pressed_no_signal(GameManager.team_match)
	_team_switch.disabled = not is_leader
	_team_options.visible = GameManager.team_match and is_leader
	_team_count_spin.set_value_no_signal(GameManager.team_count)
	_team_panel.refresh()
	_background.lineup_narrow = GameManager.team_match
	# Testbots wählen kein Team, der Server steckt sie ins kleinste
	var my_id := NetworkManager.local_id()
	if CmdLine.has_flag("bot") and GameManager.team_match and not GameManager.team_picks.has(my_id):
		GameManager.request_set_team.call_deferred(my_id, -1)


## Warum die Partie so nicht starten kann, "" = sie kann.
func _block_text(is_leader: bool) -> String:
	var total := NetworkManager.players.size()
	var who := tr("Schalte unter „Modi“ einen dazu.") if is_leader else tr("Der Spielleiter muss einen dazuschalten.")
	match GameManager.start_block():
		GameManager.StartBlock.NO_TEAM:
			var missing := GameManager.get_teamless()
			if missing.has(NetworkManager.local_id()):
				return tr("Such dir rechts ein Team aus!")
			return tr("Noch ohne Team: %s") % ", ".join(missing.map(NetworkManager.get_player_name))
		GameManager.StartBlock.ONE_TEAM:
			return tr("Alle sind im selben Team. Mindestens zwei Teams brauchen Spieler.")
		GameManager.StartBlock.LANGUAGE:
			return tr("Kein eingeschalteter Modus geht auf %s. Andere Serversprache oder andere Modi wählen.") \
					% Languages.get_language_name(GameManager.server_language)
		GameManager.StartBlock.NO_MODE:
			if GameManager.team_match:
				return tr("Kein eingeschalteter Modus passt zu diesen Teams (%s). %s") % ["/".join(GameManager.get_team_sizes().map(str)), who]
			return Loc.n("Kein eingeschalteter Modus passt zu %d Spielern. %s", "Kein eingeschalteter Modus passt zu %d Spielern. %s", total) % [
					total, who]
	return ""


## Serversprache (nur der Spielleiter kann sie ändern). Ausgeblendet, solange es bloß eine gibt.
func _build_language_row() -> Control:
	_language_row = HBoxContainer.new()
	var label := _label("Serversprache", 16, Color.WHITE)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_language_row.add_child(label)
	_language_option = OptionButton.new()
	Loc.raw(_language_option) # jede Sprache steht in sich selbst da
	_language_option.item_selected.connect(func(index: int) -> void:
		GameManager.request_set_server_language(_language_ids[index]))
	_language_row.add_child(_language_option)
	_language_row.tooltip_text = "In dieser Sprache wird gemeinsam getippt, vorgelesen und geraten"
	return _language_row


func _refresh_language(is_leader: bool) -> void:
	var ids := GameManager.server_language_choices()
	if ids != _language_ids:
		_language_ids = ids
		_language_option.clear()
		for id in ids:
			_language_option.add_item(Languages.get_language_name(id))
	_language_option.select(ids.find(GameManager.server_language))
	_language_option.disabled = not is_leader
	_language_row.visible = ids.size() > 1


## Unten: Emotes links, Hinweis in der Mitte, Bereit/Starten rechts.
func _build_bottom() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_left = 14
	row.offset_right = -18
	row.offset_top = -86
	row.offset_bottom = -16
	var emotes := Button.new()
	emotes.text = "Emotes (T)"
	MenuPad.reach(emotes)
	emotes.size_flags_vertical = Control.SIZE_SHRINK_END
	emotes.pressed.connect(func() -> void: get_tree().call_group(EmoteWheel.GROUP, "toggle"))
	row.add_child(emotes)
	_hint_label = _label("", 17, Color.WHITE)
	_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_hint_label.add_theme_constant_override("outline_size", 6)
	row.add_child(_hint_label)
	_start_button = _big_button("Spiel starten", GOLD)
	_start_button.pressed.connect(GameManager.request_start_game)
	row.add_child(_start_button)
	_start_glow = PartyTheme.glow(_start_button, GOLD, 0.0, 12.0)
	_ready_button = _big_button("Bereit", GREEN)
	_ready_button.toggle_mode = true
	_ready_button.toggled.connect(NetworkManager.request_set_ready)
	row.add_child(_ready_button)
	_ready_glow = PartyTheme.glow(_ready_button, GREEN, 0.0, 12.0)
	emotes.focus_neighbor_right = emotes.get_path_to(_start_button)
	_start_button.focus_neighbor_left = _start_button.get_path_to(emotes)
	return row


func _update_unofficial() -> void:
	_unofficial_label.visible = Account.enabled() and PlayerProfiles.server_info_known \
			and not PlayerProfiles.server_official
	if NetworkManager.joined_as_guest and Account.is_logged_in():
		_unofficial_label.text = "Inoffizieller Server: Du spielst hier ohne Konto und ohne deine Kosmetik."


## Eigener Server der Serverliste: Spieler verwalten; steht er nicht in der Liste, warum.
func _update_forward() -> void:
	var forward := NetworkManager.port_forward
	_forward_label.visible = forward.state != forward.State.OFF
	_forward_label.text = Loc.render(forward.message())
	_forward_label.add_theme_color_override("font_color", GREEN if forward.state == forward.State.OPEN else Color(1.0, 0.8, 0.3))
	if _moderate_button: # beim Aufbau noch nicht da
		_update_own_server()


func _update_own_server() -> void:
	_moderate_button.visible = NetworkManager.can_moderate
	_records_button.visible = GameManager.server_records.shown()
	var hosting := NetworkManager.mode == NetworkManager.Mode.HOST and Account.is_hosted_server()
	var forward := NetworkManager.port_forward
	var forward_open := forward.state == forward.State.OPEN
	# Sagt schon die Portfreigabe, was zu tun ist, steht es nicht doppelt da.
	_reach_label.visible = hosting and Account.hosted.get("reachable") != true and (forward_open or forward.state == forward.State.OFF)
	if not hosting:
		return
	if Account.hosted.is_empty():
		_reach_label.text = "Dein Server meldet sich beim Konto-Dienst an …"
	elif Account.hosted.get("reachable") == false and forward_open:
		_reach_label.text = "Von außen noch nicht erreichbar, obwohl der Port frei ist. Das wird jede Minute neu geprüft."
	elif Account.hosted.get("reachable") == false:
		_reach_label.text = tr("Von außen nicht erreichbar. Gib im Router Port %d (UDP) frei.") % NetworkManager.server_port
	else:
		_reach_label.text = "Ob dein Server von außen erreichbar ist, wird noch geprüft."


func _refresh_bot_buttons(is_leader: bool) -> void:
	if _bot_add_button == null:
		return
	var bots := DevBots.get_instance(get_tree())
	# Prozesse gibt es nur auf dem Host-Rechner; ein Client zeigt die Knöpfe nicht.
	_bot_add_button.get_parent().visible = NetworkManager.mode == NetworkManager.Mode.HOST and is_leader
	_bot_add_button.disabled = not bots.can_add()
	_bot_remove_button.disabled = bots.bot_count() == 0


func _refresh() -> void:
	if not NetworkManager.has_joined():
		return
	var my_id := NetworkManager.local_id()
	var me := NetworkManager.get_player(my_id)
	var leader_id := NetworkManager.get_leader_id()
	var is_leader := leader_id == my_id
	_background.show_lineup(NetworkManager.get_sorted_ids())

	var am_ready: bool = me.get("ready", false)
	_ready_button.set_pressed_no_signal(am_ready)
	_ready_button.text = "Bereit!" if am_ready else "Bereit?"

	_rounds_spin.set_value_no_signal(GameManager.rounds_total)
	_rounds_spin.editable = is_leader
	_info_label.text = tr("Du bist Host (Port %d)") % NetworkManager.server_port \
			if NetworkManager.mode == NetworkManager.Mode.HOST \
			else tr("Server %s:%d") % [NetworkManager.server_address, NetworkManager.server_port]
	if NetworkManager.round_code != "":
		_info_label.text = tr("Private Runde, Einladungscode:")
	_refresh_language(is_leader)
	_modes_button.text = ModeMenu.summary()
	_modes_button.disabled = false # Nicht-Spielleiter sehen die Auswahl nur an (ModeMenu prüft selbst)
	_refresh_teams(is_leader)
	_refresh_bot_buttons(is_leader)
	_records_button.visible = GameManager.server_records.shown()

	var total := NetworkManager.players.size()
	var ready_count := NetworkManager.players.values().filter(func(p: Dictionary) -> bool: return p["ready"]).size()
	var everyone_ready := NetworkManager.all_ready()
	_start_button.visible = is_leader
	var block := _block_text(is_leader)
	_start_button.disabled = not everyone_ready or block != ""
	_start_glow.set_shader_parameter(&"active", 0.0 if _start_button.disabled else 1.0)
	_ready_glow.set_shader_parameter(&"active", 0.15 if am_ready else 0.8)
	if block != "":
		_hint_label.text = block
	elif is_leader:
		_hint_label.text = "Alle sind bereit – du kannst starten!" if everyone_ready \
				else tr("Du bist Spielleiter. Warte, bis alle bereit sind (%d/%d).") % [ready_count, total]
	else:
		_hint_label.text = tr("Warte auf Spielleiter %s ... (%d/%d bereit)") % [
				NetworkManager.get_player_name(leader_id), ready_count, total]

	# Nur zum automatisierten Testen
	# --auto-start [N]: starten, sobald alle bereit und mindestens N Spieler da sind
	if is_leader and everyone_ready and CmdLine.has_flag("auto-start") \
			and total >= CmdLine.get_value("auto-start", "1").to_int():
		GameManager.request_start_game.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _ready_button and is_node_ready():
		_refresh() # zusammengesetzte Texte


func _open_settings() -> void:
	if not find_children("*", "", false, false).any(func(n: Node) -> bool: return n.get_script() == SettingsPanel):
		add_child(SettingsPanel.new())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_open_settings()


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _big_button(text: String, color: Color) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(230, 64)
	button.add_theme_font_override("font", TitleFont)
	button.add_theme_font_size_override("font_size", 26)
	var normal := StyleBoxFlat.new()
	normal.bg_color = color.darkened(0.35)
	normal.border_color = color
	normal.set_border_width_all(3)
	normal.set_corner_radius_all(12)
	var hover := normal.duplicate()
	hover.bg_color = color.darkened(0.15)
	var pressed := normal.duplicate()
	pressed.bg_color = color.darkened(0.05)
	pressed.border_color = Color.WHITE
	var disabled := normal.duplicate()
	disabled.bg_color = Color(0.25, 0.25, 0.3, 0.8)
	disabled.border_color = Color(1, 1, 1, 0.2)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	button.add_theme_constant_override("outline_size", 6)
	return button
