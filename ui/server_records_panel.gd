extends "res://ui/server_window.gd"
## „Rekorde dieses Servers“ aus der Lobby (docs/serverliste.md): die eigene Rekordliste eines selbst betriebenen Servers. Ansehen
## darf jeder, löschen nur der Besitzer. Die Zeilen kommen vom fremden Server, gesäubert von core/server_records.gd (clean_row).

const Highscores := preload("res://core/highscores.gd")
const DATE_WIDTH := 100.0

var list: VBoxContainer
var filter: OptionButton
var clear_button: Button
var _rows: Array = []
var _more := false
var _wanted := "" # Minispiel-ID, "" = alle
var _filter_ids: Array[String] = []


func _ready() -> void:
	build("Rekorde dieses Servers", 820)
	var server := named(GameManager.server_records.headline(), 19, PartyTheme.GOLD)
	server.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(server)
	box.add_child(hint("Diese Liste gehört zu diesem Server. Mit den zentralen Rekorden auf unseren Servern hat sie nichts zu tun."))
	filter = OptionButton.new()
	filter.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	filter.custom_minimum_size.x = 300
	filter.item_selected.connect(func(index: int) -> void:
		_wanted = _filter_ids[index]
		_show_rows())
	box.add_child(filter)
	list = make_list(330)
	box.add_child(list.get_parent())
	add_footer()
	clear_button = make_sure_button("Alle löschen", "Wirklich ALLE Rekorde löschen?", GameManager.server_records.request_clear)
	back.add_sibling(clear_button)
	box.move_child(back, -1)
	MenuPad.first(back)
	back.grab_focus.call_deferred()
	GameManager.server_records.list_received.connect(show_rows)
	GameManager.server_records.note.connect(say)
	NetworkManager.moderation_changed.connect(_show_rows)
	show_rows([], false)
	say("Lade Rekorde …")
	GameManager.server_records.request_list()


func show_rows(rows: Array, more: bool) -> void:
	say("")
	_more = more
	_rows = rows
	for row: Dictionary in _rows:
		row["title"] = Loc.t(row["info"].title)
		row["about"] = Loc.render(row["variant"])
	_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _order(a) < _order(b))
	# Auswahl: nur Minispiele, zu denen etwas da ist
	filter.clear()
	filter.add_item("Alle Minispiele")
	_filter_ids.assign([""])
	for row: Dictionary in _rows:
		if not row["info"].id in _filter_ids:
			_filter_ids.append(row["info"].id)
			filter.add_item(row["title"])
	_wanted = _wanted if _wanted in _filter_ids else ""
	filter.select(_filter_ids.find(_wanted))
	_show_rows()


static func _order(row: Dictionary) -> Array:
	return [row["title"].to_lower(), row["about"], row["board"], row["place"]]


func _show_rows() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	var lost := focus != null and list.is_ancestor_of(focus)
	var line := 0
	if lost:
		for i in list.get_child_count():
			if list.get_child(i).is_ancestor_of(focus):
				line = i
	clear(list)
	for row: Dictionary in _rows:
		if _wanted == "" or row["info"].id == _wanted:
			_add_record(row)
	if list.get_child_count() == 0:
		list.add_child(hint("Noch keine Rekorde auf diesem Server."))
	elif _more:
		list.add_child(hint("Es gibt noch mehr Einträge, als hier stehen."))
	clear_button.visible = NetworkManager.can_moderate
	clear_button.disabled = _rows.is_empty()
	if lost: # nach dem Löschen steht der Fokus in derselben Zeile
		var buttons := list.find_children("*", "Button", true, false)
		if buttons.is_empty():
			back.grab_focus()
		else:
			buttons[mini(line, buttons.size() - 1)].grab_focus()


func _add_record(row: Dictionary) -> void:
	var info: MinigameInfo = row["info"]
	var line := add_row(list)
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", 0)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(texts)
	texts.add_child(named(row["title"] if row["about"] == "" else "%s (%s)" % [row["title"], row["about"]], 17))
	texts.add_child(named("%s · %s" % [tr("%s, Platz %d") % [Loc.t(info.board_title), row["place"]] if row["board"] else tr("Rekord"), row["name"]],
			14, PartyTheme.SOFT))
	var kind := info.board if row["board"] else info.record
	var value := PartyTheme.text(Highscores.format_value(row["value"], kind == MinigameInfo.Record.FASTEST, info.record_unit), 17, PartyTheme.GOLD)
	var date := PartyTheme.text(Highscores.format_date(row["date"]), 14)
	date.custom_minimum_size.x = DATE_WIDTH
	date.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for label: Label in [value, date]:
		Loc.raw(label)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.size_flags_vertical = Control.SIZE_FILL
		line.add_child(label)
	if NetworkManager.can_moderate:
		var button := make_sure_button("Löschen", "Wirklich löschen?", GameManager.server_records.request_delete.bind(row["ref"]))
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(button)
