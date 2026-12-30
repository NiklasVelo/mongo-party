extends RefCounted
## Kleine Fenster zum eigenen Server (server_own_page.gd): Einladungen, Gesperrte, Schlüssel. Vorher server_id setzen.

const PrivateRoundPanel := preload("res://ui/private_round_panel.gd")


class Invites extends "res://ui/server_window.gd":
	## Stunden -> Text
	const TIMES := { 1: "1 Stunde", 24: "1 Tag", 168: "7 Tage", 720: "30 Tage" } # loc
	var server_id := ""
	var list: VBoxContainer
	var _time: OptionButton

	func _ready() -> void:
		build("Einladungen", 640)
		box.add_child(hint("Wer einen Code hat, darf auf deinen Server, bis der Code abläuft oder du ihn widerrufst. Gesperrte bleiben draußen."))
		list = make_list(260)
		box.add_child(list.get_parent())
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		box.add_child(row)
		var label := PartyTheme.text("Gilt", 17, Color.WHITE)
		row.add_child(label)
		_time = OptionButton.new()
		for hours: int in TIMES:
			_time.add_item(TIMES[hours])
		_time.select(1)
		row.add_child(_time)
		var create := make_button("Neue Einladung", _create, true)
		create.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(create)
		add_footer()
		MenuPad.first(create)
		create.grab_focus.call_deferred()
		_load()

	func _load() -> void:
		var r: Dictionary = await Account.server_invites(server_id)
		if not is_inside_tree():
			return
		if not r.ok:
			say(r.message, true)
			return
		show_invites(r.data["invites"] if r.data.get("invites") is Array else [])

	func show_invites(found: Array) -> void:
		clear(list)
		if found.is_empty():
			list.add_child(hint("Noch keine Einladung."))
		for invite: Dictionary in found:
			var row := add_row(list)
			var code := str(invite.get("code", ""))
			row.add_child(named(code, 22, PartyTheme.GOLD))
			var left := maxi(int(invite.get("expires_at", 0)) - int(Time.get_unix_time_from_system()), 0)
			var time := PartyTheme.text("", 15)
			Loc.raw(time)
			time.text = tr("noch %d Tage") % (left / 86400) if left >= 2 * 86400 else tr("noch %d h") % ceili(left / 3600.0)
			time.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			time.size_flags_vertical = Control.SIZE_FILL
			row.add_child(time)
			row.add_child(PrivateRoundPanel.copy_button(func() -> String: return code, "Kopieren"))
			row.add_child(make_button("Widerrufen", func() -> void:
				if check(await Account.revoke_invite(server_id, int(invite.get("id", 0))), "Widerrufen."):
					_load()))

	func _create() -> void:
		if check(await Account.create_invite(server_id, TIMES.keys()[_time.selected]), "Neue Einladung, gilt ab sofort."):
			_load()


class Bans extends "res://ui/server_window.gd":
	var server_id := ""
	var list: VBoxContainer

	func _ready() -> void:
		build("Gesperrte Spieler", 560)
		box.add_child(hint("Sperren geht im Spiel: in der Lobby unter „Spieler verwalten …“. Es gilt nur für diesen Server."))
		list = make_list(300)
		box.add_child(list.get_parent())
		add_footer()
		MenuPad.first(back)
		back.grab_focus.call_deferred()
		_load()

	func _load() -> void:
		var r: Dictionary = await Account.server_bans(server_id)
		if not is_inside_tree():
			return
		if not r.ok:
			say(r.message, true)
			return
		show_bans(r.data["bans"] if r.data.get("bans") is Array else [])

	func show_bans(found: Array) -> void:
		clear(list)
		if found.is_empty():
			list.add_child(hint("Niemand ist gesperrt."))
		for ban: Dictionary in found:
			var row := add_row(list)
			row.add_child(named(str(ban.get("name", "")), 18))
			row.add_child(make_button("Entsperren", func() -> void:
				if check(await Account.unban(server_id, str(ban.get("player_id", ""))), "Entsperrt."):
					back.grab_focus()
					_load()))


class Key extends "res://ui/server_window.gd":
	var server_id := ""
	var _copy: Button

	func _ready() -> void:
		build("Server-Schlüssel", 640)
		box.add_child(hint("Der Schlüssel macht einen Server zu deinem. Gib ihn niemandem. Für einen Server auf einem anderen Rechner "
				+ "speicherst du ihn dort in eine Datei. Im Serverpaket trägst du sie bei key_file ein, ohne Paket startest du das Spiel so:"))
		var line := named("--headless -- --server --port 7777 --server-key-file %s" % tr("DATEI"), 15, PartyTheme.GOLD)
		box.add_child(line)
		_copy = PrivateRoundPanel.copy_button(func() -> String: return Account.hosted_key(server_id), "Schlüssel kopieren")
		box.add_child(_copy)
		box.add_child(hint("Erneuern: Der alte Schlüssel gilt sofort nicht mehr, ein laufender Server fliegt aus der Liste. "
				+ "Widerrufen: Der Server kann nicht mehr laufen, bis du den Schlüssel erneuerst."))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		box.add_child(row)
		row.add_child(make_sure_button("Erneuern", "Wirklich erneuern?", _renew))
		row.add_child(make_sure_button("Widerrufen", "Wirklich widerrufen?", _revoke))
		for button: Button in row.get_children():
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_footer()
		MenuPad.first(back)
		back.grab_focus.call_deferred()
		_show_copy()

	func _show_copy() -> void:
		_copy.disabled = Account.hosted_key(server_id) == ""
		if _copy.disabled:
			say("Auf diesem PC liegt kein gültiger Schlüssel.")

	func _renew() -> void:
		if check(await Account.renew_server_key(server_id), "Neuer Schlüssel, er liegt jetzt auf diesem PC."):
			_show_copy()

	func _revoke() -> void:
		if check(await Account.revoke_server_key(server_id), ""):
			_show_copy()
			say("Der Schlüssel ist widerrufen.")
