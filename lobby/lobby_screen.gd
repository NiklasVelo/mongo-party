extends Control
## Lobby: zeigt alle Spieler (Name, Farbe, Bereit-Status), Farbwahl,
## Rundenzahl und Start-Button für den Spielleiter.

const CmdLine := preload("res://core/cmdline.gd")
const PlayerColors := preload("res://core/player_colors.gd")
const SettingsPanel := preload("res://ui/settings_panel.gd")
const EmoteWheel := preload("res://ui/emote_wheel.gd")
const ModeMenu := preload("res://ui/mode_menu.gd")
const Wardrobe := preload("res://ui/wardrobe.gd")
const BattlePassButton := preload("res://ui/battle_pass_button.gd")
const CoinDisplay := preload("res://ui/coin_display.gd")

@onready var _info_label: Label = %InfoLabel
@onready var _player_list: GridContainer = %PlayerList
@onready var _panel: PanelContainer = $Center/Panel
@onready var _color_grid: GridContainer = %ColorGrid
@onready var _rounds_spin: SpinBox = %RoundsSpin
@onready var _hint_label: Label = %HintLabel
@onready var _leave_button: Button = %LeaveButton
@onready var _ready_button: Button = %ReadyButton
@onready var _start_button: Button = %StartButton

var _color_buttons: Array[Button] = []
var _background: PartyBackground
var _modes_button: Button
var _bot_add_button: Button
var _bot_remove_button: Button
var _unofficial_label: Label


func _ready() -> void:
	_background = PartyBackground.new()
	add_child(_background)
	move_child(_background, 0)
	NetworkManager.players_changed.connect(_refresh)
	GameManager.state_changed.connect(_refresh)
	_leave_button.pressed.connect(NetworkManager.leave)
	# Einstellungen (auch mit ESC)
	var settings_button := Button.new()
	settings_button.text = "Einstellungen"
	settings_button.pressed.connect(_open_settings)
	_leave_button.add_sibling(settings_button)
	var wardrobe_button := Button.new()
	wardrobe_button.text = "Kosmetik: Hüte, Masken & Bärte"
	wardrobe_button.pressed.connect(func() -> void: add_child(Wardrobe.new()))
	wardrobe_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Battle Pass in derselben Zeile, damit die Lobby mit vielen Spielern nicht höher wird
	var wardrobe_row := HBoxContainer.new()
	_color_grid.add_sibling(wardrobe_row)
	wardrobe_row.add_child(wardrobe_button)
	var pass_button := BattlePassButton.new(self)
	wardrobe_row.add_child(pass_button)
	add_child(CoinDisplay.new())
	var emote_button := Button.new()
	emote_button.text = "Emotes (T)"
	emote_button.focus_mode = Control.FOCUS_NONE
	emote_button.pressed.connect(func() -> void: get_tree().call_group(EmoteWheel.GROUP, "toggle"))
	wardrobe_row.add_sibling(emote_button)
	_build_bot_buttons(settings_button)
	_ready_button.toggled.connect(NetworkManager.request_set_ready)
	_start_button.pressed.connect(GameManager.request_start_game)
	_rounds_spin.min_value = GameManager.MIN_ROUNDS
	_rounds_spin.max_value = GameManager.MAX_ROUNDS
	_rounds_spin.value_changed.connect(func(v: float) -> void: GameManager.request_set_rounds(int(v)))
	# In derselben Zeile wie die Rundenzahl, damit die Lobby nicht höher wird
	_modes_button = Button.new()
	_modes_button.pressed.connect(func() -> void: add_child(ModeMenu.new()))
	_rounds_spin.add_sibling(_modes_button)
	_build_color_buttons()

	if NetworkManager.mode == NetworkManager.Mode.HOST:
		_info_label.text = "Du bist Host (Port %d)" % NetworkManager.server_port
	else:
		_info_label.text = "Server %s:%d" % [NetworkManager.server_address, NetworkManager.server_port]
	get_window().title = "Partyspiel – " + NetworkManager.get_player_name(NetworkManager.local_id())
	# Konten: Auf inoffiziellen Servern (Host-Modus, fremde Server) zählt nichts für den Fortschritt.
	_unofficial_label = Label.new()
	_unofficial_label.text = "Inoffizieller Server: Runden zählen nicht für Fortschritt."
	_unofficial_label.add_theme_color_override("font_color", Color(1.0, 0.8, 0.3))
	_unofficial_label.horizontal_alignment = _info_label.horizontal_alignment
	_info_label.add_sibling(_unofficial_label)
	PlayerProfiles.server_info_changed.connect(_update_unofficial)
	_update_unofficial()

	_refresh()
	if CmdLine.has_flag("auto-ready"):
		NetworkManager.request_set_ready(true)
	# --add-bots N: als Host (nur Entwicklerbuilds) gleich N Bots wie per Knopf starten
	if DevBots.available() and CmdLine.has_flag("add-bots"):
		for i in CmdLine.get_value("add-bots", "1").to_int():
			DevBots.get_instance(get_tree()).add_bot()


func _update_unofficial() -> void:
	_unofficial_label.visible = Account.enabled() and PlayerProfiles.server_info_known \
			and not PlayerProfiles.server_official


## Nur Entwicklerbuilds (experimentell, Debug, Editor): Bots als eigene Prozesse hinzufügen/entfernen.
func _build_bot_buttons(after: Control) -> void:
	if not DevBots.available():
		return
	_bot_add_button = Button.new()
	_bot_add_button.text = "Bot hinzufügen"
	_bot_add_button.pressed.connect(func() -> void:
		DevBots.get_instance(get_tree()).add_bot()
		_refresh_bot_buttons.call_deferred(true))
	after.add_sibling(_bot_add_button)
	_bot_remove_button = Button.new()
	_bot_remove_button.text = "Bot entfernen"
	_bot_remove_button.pressed.connect(func() -> void:
		DevBots.get_instance(get_tree()).remove_bot()
		_refresh_bot_buttons.call_deferred(true))
	_bot_add_button.add_sibling(_bot_remove_button)


func _refresh_bot_buttons(is_leader: bool) -> void:
	if _bot_add_button == null:
		return
	var bots := DevBots.get_instance(get_tree())
	# Prozesse gibt es nur auf dem Host-Rechner; ein Client zeigt die Knöpfe nicht.
	_bot_add_button.visible = NetworkManager.mode == NetworkManager.Mode.HOST and is_leader
	_bot_remove_button.visible = _bot_add_button.visible
	_bot_add_button.disabled = not bots.can_add()
	_bot_remove_button.disabled = bots.bot_count() == 0


func _build_color_buttons() -> void:
	for i in PlayerColors.COLORS.size():
		var button := Button.new()
		button.custom_minimum_size = Vector2(36, 36)
		button.tooltip_text = PlayerColors.NAMES[i]
		button.pressed.connect(NetworkManager.request_set_color.bind(i))
		_color_grid.add_child(button)
		_color_buttons.append(button)


func _refresh() -> void:
	if not NetworkManager.has_joined():
		return
	var my_id := NetworkManager.local_id()
	var me := NetworkManager.get_player(my_id)
	var leader_id := NetworkManager.get_leader_id()
	var is_leader := leader_id == my_id

	# Spielerliste neu aufbauen
	for child in _player_list.get_children():
		child.queue_free()
	var ready_count := 0
	# Ab neun Spielern zwei Spalten in einem breiteren Fenster, sonst wird die Lobby zu hoch
	var crowd := NetworkManager.players.size() > 8
	_player_list.columns = 2 if crowd else 1
	_panel.custom_minimum_size.x = 820.0 if crowd else 560.0
	for id in NetworkManager.get_sorted_ids():
		var info: Dictionary = NetworkManager.players[id]
		if info["ready"]:
			ready_count += 1
		_player_list.add_child(_make_player_row(id, info, id == leader_id, id == my_id))

	_background.show_players(NetworkManager.get_sorted_ids())

	# Farbbuttons: belegte Farben sind ausgegraut, die eigene ist umrandet
	for i in _color_buttons.size():
		var button := _color_buttons[i]
		var taken := NetworkManager.is_color_taken(i, my_id)
		var own: bool = me.get("color", -1) == i
		_style_color_button(button, PlayerColors.COLORS[i], own)
		button.disabled = taken or own
		button.modulate.a = 0.25 if taken else 1.0

	# Bereit-Button
	var am_ready: bool = me.get("ready", false)
	_ready_button.set_pressed_no_signal(am_ready)
	_ready_button.text = "Bereit ✔" if am_ready else "Bereit?"

	# Rundenzahl: nur der Spielleiter darf sie ändern
	_rounds_spin.set_value_no_signal(GameManager.rounds_total)
	_rounds_spin.editable = is_leader

	_modes_button.text = ModeMenu.summary()
	_refresh_bot_buttons(is_leader)

	# Start-Button und Hinweis
	var total := NetworkManager.players.size()
	var everyone_ready := NetworkManager.all_ready()
	_start_button.visible = is_leader
	var playable := GameManager.has_playable_minigame()
	_start_button.disabled = not everyone_ready or not playable
	if not playable:
		_hint_label.text = "Kein eingeschalteter Modus passt zu %d Spielern. %s" % [total,
				"Schalte unter „Modi“ einen dazu." if is_leader else "Der Spielleiter muss einen dazuschalten."]
	elif is_leader:
		_hint_label.text = "Alle sind bereit – du kannst starten!" if everyone_ready \
				else "Du bist Spielleiter. Warte, bis alle bereit sind (%d/%d)." % [ready_count, total]
	else:
		_hint_label.text = "Warte auf Spielleiter %s ... (%d/%d bereit)" % [
				NetworkManager.get_player_name(leader_id), ready_count, total]

	# Nur zum automatisierten Testen
	# --auto-start [N]: starten, sobald alle bereit und mindestens N Spieler da sind
	if is_leader and everyone_ready and CmdLine.has_flag("auto-start") \
			and total >= CmdLine.get_value("auto-start", "1").to_int():
		GameManager.request_start_game.call_deferred()


func _make_player_row(id: int, info: Dictionary, is_leader: bool, is_me: bool) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var swatch := ColorRect.new()
	swatch.custom_minimum_size = Vector2(24, 24)
	swatch.color = PlayerColors.get_color(info["color"])
	row.add_child(swatch)

	var name_label := Label.new()
	name_label.text = info["name"] + (" (du)" if is_me else "")
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)

	if is_leader:
		var leader_label := Label.new()
		leader_label.text = "Spielleiter"
		leader_label.modulate = Color(1, 0.85, 0.3)
		row.add_child(leader_label)

	var ready_label := Label.new()
	ready_label.custom_minimum_size = Vector2(110, 0)
	ready_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ready_label.text = "bereit" if info["ready"] else "nicht bereit"
	ready_label.modulate = Color(0.4, 1, 0.4) if info["ready"] else Color(0.6, 0.6, 0.6)
	row.add_child(ready_label)

	row.name = "Player_%d" % id
	return row


func _open_settings() -> void:
	if not find_children("*", "", false, false).any(func(n: Node) -> bool: return n.get_script() == SettingsPanel):
		add_child(SettingsPanel.new())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_open_settings()


func _style_color_button(button: Button, color: Color, selected: bool) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(4)
	if selected:
		box.set_border_width_all(3)
		box.border_color = Color.WHITE
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		button.add_theme_stylebox_override(state, box)
