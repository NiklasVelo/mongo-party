extends "res://ui/server_window.gd"
## „Spieler verwalten“ auf dem eigenen Server der Serverliste (Lobby und Einstellungen im Spiel): rauswerfen, sperren.
## Ob wir das dürfen, prüft der Server bei jeder Anfrage noch einmal (NetworkManager.request_remove_player).

var list: VBoxContainer


func _ready() -> void:
	build("Spieler verwalten", 640)
	box.add_child(hint("Rausgeworfene dürfen nach 5 Minuten wiederkommen. Gesperrte erst, wenn du sie in der Serverliste unter „Mein Server“ entsperrst."))
	list = make_list(330)
	box.add_child(list.get_parent())
	add_footer()
	MenuPad.first(back)
	back.grab_focus.call_deferred()
	NetworkManager.players_changed.connect(_show_players)
	NetworkManager.moderation_note.connect(say)
	NetworkManager.moderation_changed.connect(func() -> void:
		if not NetworkManager.can_moderate:
			on_back())
	_show_players()


func _show_players() -> void:
	var others := NetworkManager.get_sorted_ids().filter(func(id: int) -> bool: return id != NetworkManager.local_id())
	var shown: Array = list.get_children().filter(func(n: Node) -> bool: return n.has_meta(&"id")).map(func(n: Node) -> int: return n.get_meta(&"id"))
	if shown == others and list.get_child_count() > 0:
		return # jemand hat nur „Bereit“ gedrückt: „Wirklich sperren?“ und Fokus stehen lassen
	var focus := get_viewport().gui_get_focus_owner()
	var lost := focus != null and list.is_ancestor_of(focus)
	clear(list)
	for id: int in others:
		var row := add_row(list)
		row.get_parent().set_meta(&"id", id)
		row.add_child(named(NetworkManager.get_player_name(id), 19, NetworkManager.get_player_color(id).lightened(0.35)))
		row.add_child(make_button("Rauswerfen", _remove.bind(id, false)))
		row.add_child(make_sure_button("Sperren", "Wirklich sperren?", _remove.bind(id, true)))
	if others.is_empty():
		list.add_child(hint("Außer dir ist niemand da."))
	if lost:
		back.grab_focus()


func _remove(id: int, ban: bool) -> void:
	NetworkManager.request_remove_player(id, ban)
