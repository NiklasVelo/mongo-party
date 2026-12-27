extends VBoxContainer
## Lobby, rechts: Teams des Team-Modus (docs/framework.md, „Team-Modus“). Klick auf ein Team = beitreten; der Spielleiter
## kann außerdem jeden Namen anklicken und ihn in ein anderes Team verschieben. Es gilt nur, was der Server schickt.

const Teams := preload("res://core/teams.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const WIDTH := 250.0
const AMBER := Color(1.0, 0.8, 0.3)

var _boxes: Array[Control] = []
var _heads: Array[Button] = []
var _lists: Array[VBoxContainer] = []
var _rest := VBoxContainer.new() # wer noch kein Team hat
var _rest_box: Control
var _note: Label
var _note_box: Control
var _shown := ""


func _ready() -> void:
	custom_minimum_size.x = WIDTH
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	for team in Teams.MAX_TEAMS:
		var list := VBoxContainer.new()
		var color := Teams.fixed_color(team)
		var box := _make_box(color)
		var head := Button.new()
		head.toggle_mode = true
		head.add_theme_font_override("font", PartyTheme.TitleFont)
		head.add_theme_font_size_override("font_size", 18)
		head.add_theme_color_override("font_color", color.lightened(0.25))
		head.tooltip_text = "In dieses Team wechseln"
		head.pressed.connect(func() -> void:
			head.set_pressed_no_signal(GameManager.get_fixed_team(NetworkManager.local_id()) == team) # erst der Server entscheidet
			GameManager.request_set_team(NetworkManager.local_id(), team))
		box.get_child(0).add_child(head)
		box.get_child(0).add_child(list)
		add_child(box)
		_boxes.append(box)
		_heads.append(head)
		_lists.append(list)
	_rest_box = _make_box(Color(0.6, 0.6, 0.68))
	_rest_box.get_child(0).add_child(_label("Noch ohne Team", 15, Color(0.85, 0.85, 0.9)))
	_rest_box.get_child(0).add_child(_rest)
	add_child(_rest_box)
	_note = _label("", 13, PartyTheme.SOFT)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.x = WIDTH - 14.0
	_note_box = _make_box(Color(0.6, 0.6, 0.68)) # sonst steht der Text auf dem unruhigen Himmel
	_note_box.get_child(0).add_child(_note)
	add_child(_note_box)
	for list: VBoxContainer in _lists + [_rest]:
		list.add_theme_constant_override("separation", 0)


func refresh() -> void:
	visible = GameManager.team_match
	if not visible:
		return
	var ids := NetworkManager.get_sorted_ids()
	var leader := NetworkManager.is_local_leader()
	var mine := GameManager.get_fixed_team(NetworkManager.local_id())
	# Nur neu bauen, wenn sich etwas geändert hat: Sonst schlösse jede Kleinigkeit das offene Auswahlmenü
	var shown := "%s|%s|%d|%s|%s" % [GameManager.team_picks, ids.map(NetworkManager.get_player_name), GameManager.team_count, leader, tr("Noch ohne Team")]
	if shown != _shown:
		_shown = shown
		for list: VBoxContainer in _lists + [_rest]:
			for child in list.get_children():
				list.remove_child(child)
				child.queue_free()
		for id in ids:
			var team := GameManager.get_fixed_team(id)
			(_lists[team] if team >= 0 else _rest).add_child(_make_member(id, team, leader))
	for team in _boxes.size():
		_boxes[team].visible = team < GameManager.team_count
		_heads[team].text = "%s · %d" % [tr(Teams.fixed_name(team)), _lists[team].get_child_count()]
		_heads[team].set_pressed_no_signal(team == mine)
	_rest_box.visible = _rest.get_child_count() > 0
	_update_note()


## Wie viele der eingeschalteten Modi gehen mit diesen Teams?
func _update_note() -> void:
	var sizes := GameManager.get_team_sizes()
	_note_box.visible = sizes.size() >= 2 and not _rest_box.visible
	if not _note_box.visible:
		return
	var off := GameManager.unavailable_modes()
	var count := NetworkManager.players.size()
	var on := MinigameRegistry.all_infos().filter(func(info: MinigameInfo) -> bool: return not off.has(info.id))
	var fitting := on.filter(func(info: MinigameInfo) -> bool: return MinigameRegistry.fits(info, count, off, sizes)).size()
	var uneven: bool = sizes.min() != sizes.max()
	_note.text = tr("%d von %d Modi passen zu diesen Teams.") % [fitting, on.size()]
	if uneven:
		_note.text += " " + tr("Mit gleich großen Teams sind es mehr.")
	_note.add_theme_color_override("font_color", AMBER if uneven else PartyTheme.SOFT)


func _make_member(id: int, team: int, leader: bool) -> Control:
	var player_name := NetworkManager.get_player_name(id)
	var color := NetworkManager.get_player_color(id).lightened(0.35)
	if not leader:
		var label := _label("  " + player_name, 15, color)
		Loc.raw(label)
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		return label
	var button := MenuButton.new()
	Loc.raw(button)
	button.text = "  " + player_name
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_ALL
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.tooltip_text = tr("In ein anderes Team verschieben")
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", color)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(1, 1, 1, 0.14 if state != "normal" and state != "disabled" else 0.0)
		style.set_corner_radius_all(4)
		button.add_theme_stylebox_override(state, style)
	var popup := button.get_popup()
	for target in GameManager.team_count:
		if target != team:
			popup.add_item(Teams.fixed_name(target), target)
	popup.id_pressed.connect(func(target: int) -> void: GameManager.request_set_team(id, target))
	return button


func _make_box(color: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.06, 0.14, 0.78).lerp(color, 0.1)
	style.border_color = Color(color, 0.75)
	style.set_border_width_all(2)
	style.set_corner_radius_all(9)
	style.set_content_margin_all(5)
	panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	panel.add_child(box)
	return panel


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
