extends Control
## Champion-Wahl vor der Runde: eine Karte je Champion (Farbe, Name, Rolle, kurze Beschreibung,
## Nah- oder Fernkampf, die vier Fähigkeiten) mit Knopf zum Wählen. Was ein Mitspieler schon hat,
## ist gesperrt; darunter steht, wer im Team was gewählt hat. Die Zeit läuft oben mit; wer bis
## zum Ende nicht wählt, bekommt zufällig einen Champion. Nur Anzeige: Die Wahl prüft der Server.

const Champions := preload("res://minigames/liga_der_mongos/moba/champions.gd")
const MobaActions := preload("res://minigames/liga_der_mongos/moba/moba_actions.gd")

const CARD_WIDTH := 210.0

var arena: Node3D

var _title: Label
var _team_line: Label
var _buttons: Dictionary = {}
var _cards: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	center.add_child(column)
	_title = _label("", 30, Color.WHITE)
	column.add_child(_title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(row)
	for def in Champions.all():
		row.add_child(_make_card(def))
	_team_line = _label("", 18, Color(1, 1, 1, 0.9))
	# Lange Namen (bis zu sechs je Team) brechen um, statt das Fenster zu verbreitern
	_team_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_team_line.custom_minimum_size = Vector2(Champions.all().size() * (CARD_WIDTH + 12.0) - 12.0, 0.0)
	column.add_child(_team_line)
	refresh()


func _process(_delta: float) -> void:
	_title.text = tr("Wähle deinen Champion – noch %d s") % ceili(arena.pick_left)


func _make_card(def) -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(CARD_WIDTH, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.07, 0.1, 0.94)
	style.border_color = def.color.darkened(0.2)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(8)
	card.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)
	var swatch := ColorRect.new()
	swatch.color = def.color
	swatch.custom_minimum_size = Vector2(0.0, 10.0)
	box.add_child(swatch)
	box.add_child(_label(def.display_name, 26, def.color.lightened(0.3)))
	var kind := tr("Nahkampf") if def.attack_range < 4.0 else tr("Fernkampf")
	box.add_child(_label("%s · %s" % [tr(def.role), kind], 15, Color(1, 1, 1, 0.85)))
	var text := _label(def.description, 14, Color(1, 1, 1, 0.8))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(CARD_WIDTH - 16.0, 0.0)
	box.add_child(text)
	var abilities := PackedStringArray()
	for slot in def.abilities.size():
		abilities.append("%s  %s" % [MobaActions.ability_label(slot), tr(def.abilities[slot].name)])
	var list := _label("\n".join(abilities), 14, Color(1.0, 0.92, 0.7))
	list.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(list)
	var button := Button.new()
	button.custom_minimum_size = Vector2(0.0, 40.0)
	button.add_theme_font_size_override("font_size", 18)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void: arena.local_pick(def.id))
	box.add_child(button)
	_buttons[def.id] = button
	_cards[def.id] = card
	return card


## Knöpfe und Teamzeile neu beschriften (nach jeder Meldung des Servers).
func refresh() -> void:
	var me := NetworkManager.local_id()
	var mine: String = arena.picks.get(me, "")
	for champion_id: String in _buttons:
		var button: Button = _buttons[champion_id]
		var mate: int = arena.picked_by_mate(me, champion_id)
		if champion_id == mine:
			button.text = "Deine Wahl"
			button.disabled = true
		elif not arena.can_pick(me, champion_id):
			button.text = tr("%s hat ihn") % _short_name(mate)
			button.disabled = true
		else:
			button.text = "Wählen" if mate == 0 else tr("Wählen (auch %s)") % _short_name(mate)
			button.disabled = false
		(_cards[champion_id] as Control).modulate = Color(1, 1, 1, 0.45) if button.disabled and champion_id != mine else Color.WHITE
	var parts := PackedStringArray()
	var team: int = arena.team_of(me)
	var ids: Array = arena.champions().filter(func(u) -> bool: return u.team == team and not u.left).map(func(u) -> int: return u.id)
	ids.sort()
	for id: int in ids:
		var def = Champions.get_def(arena.picks.get(id, ""))
		parts.append("%s: %s" % [arena.host.get_player_name(id), tr(def.display_name) if def else "…"])
	_team_line.text = tr("Dein Team – %s\nWer nicht wählt, bekommt einen zufälligen Champion.") % "  ·  ".join(parts)


func _short_name(id: int) -> String:
	return arena.host.get_player_name(id) if id != 0 else tr("jemand")


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	return label
