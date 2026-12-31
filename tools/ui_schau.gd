extends Node
## Prüfbilder der Bildschirme zwischen den Spielen, ohne Server und ohne ganze Partie:
##   DISPLAY=:99 godot --path . res://tools/ui_schau.tscn -- --bilder ORDNER [--spieler N] [--nur warten,ergebnis,…]
##       [--tragen ID,ID+ID,…]  Kosmetiks der Spieler, der Reihe nach (mit „+“ zusammen getragen)
##       [--teams N]  Team-Modus mit N Teams, --ungleich: die Teams sind verschieden groß; dazu die Bilder „team_…“ einer Team-Runde
##       [--karte ID]  bei modi zusätzlich die Karte dieses Minispiels
##       [--lang en] [--server-lang en]  eigene Sprache und Serversprache (docs/sprachen.md)
## Namen: abstimmung, finale, warten, ergebnis, zwischenstand, laden, auslosung, mutation, countdown, sieger, pause, menue, lobby,
## einstellungen, privat, server, credits, tasten, modi, netz, konto, anmelden, preise. Je Bildschirm mehrere Bilder über die Zeit (NAME_0.png …).

const CmdLine := preload("res://core/cmdline.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const Teams := preload("res://core/teams.gd")
const TeamMatch := preload("res://core/team_match.gd")
const OverlayScene := preload("res://ui/round_overlay.tscn")
const NAMES := ["Josh", "Niklas", "Mika", "Lena", "Tim", "Nora", "Finn", "Paula", "Olli", "Emma", "Ben", "Ida", "Max"]

var _dir := ""
var _ids: Array[int] = []
var _only := PackedStringArray()


func _ready() -> void:
	get_tree().node_added.connect(VisualStyle.on_node_added)
	PartyTheme.install()
	get_tree().node_added.connect(PartyTheme.on_node_added)
	Languages.apply(CmdLine.get_value("lang", Languages.ORIGINAL))
	_dir = CmdLine.get_value("bilder", "user://schau")
	DirAccess.make_dir_recursive_absolute(_dir)
	if CmdLine.has_flag("nur"):
		_only = CmdLine.get_value("nur").split(",")
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	for i in CmdLine.get_value("spieler", "6").to_int():
		var id := i + 1
		_ids.append(id)
		NetworkManager.players[id] = { "name": NAMES[i], "color": i, "ready": i % 3 != 1, "order": id, "cosmetics": _worn(i) }
	_state()
	_team_state(false)
	await _run_vote()
	await _run("finale", GameManager.Phase.FINALE, [1.3, 3.0])
	await _run("warten", GameManager.Phase.PLAYING, [0.4, 1.5, 3.0])
	await _run("ergebnis", GameManager.Phase.ROUND_RESULTS, [0.5, 0.9, 1.4, 2.6])
	await _run("zwischenstand", GameManager.Phase.STANDINGS, [0.6, 1.3, 1.95, 3.0])
	await _run("laden", GameManager.Phase.INTRO, [1.0])
	if GameManager.team_match:
		_team_state(true)
		await _run("ergebnis", GameManager.Phase.ROUND_RESULTS, [2.6], "team_")
		await _run("laden", GameManager.Phase.INTRO, [1.0], "team_")
		_state()
		_team_state(false)
	GameManager.team_drawn = not GameManager.team_match
	if not GameManager.team_match and _ids.size() % 2 == 0:
		GameManager.teams = Teams.make_teams(_ids, 2)
	await _run("auslosung", GameManager.Phase.TEAM_DRAW, [0.6, 1.4, 2.7, 5.0])
	GameManager.teams = []
	GameManager.minigame_id = "malerei"
	GameManager.mutation_id = "regen"
	await _run("mutation", GameManager.Phase.MUTATION, [0.6, 1.15, 2.5])
	GameManager.mutation_id = ""
	GameManager.minigame = Minigame.new()
	await _run("countdown", GameManager.Phase.COUNTDOWN, [0.12, 0.3, 1.1])
	GameManager.minigame.free()
	await _run("sieger", GameManager.Phase.FINAL_RESULTS, [0.4, 2.0])
	await _run("pause", GameManager.Phase.ROUND_RESULTS, [1.5])
	for scene: Array in [["menue", "res://ui/main_menu.tscn"], ["lobby", "res://lobby/lobby_screen.tscn"]]:
		if _wanted(scene[0]):
			GameManager.phase = GameManager.Phase.LOBBY
			var node: Node = load(scene[1]).instantiate()
			add_child(node)
			await _shoot(scene[0], [1.5])
			if scene[0] == "lobby" and GameManager.team_match: # und mit Spielern ohne Team
				var picks := GameManager.team_picks.duplicate()
				for id: int in _ids.slice(_ids.size() - 2):
					GameManager.team_picks.erase(id)
				GameManager.state_changed.emit()
				await _shoot("lobby_ohne_team", [0.5])
				GameManager.team_picks = picks
			if scene[0] == "menue" and is_instance_valid(node._account_panel): # Anmeldefenster liegt darüber
				node._account_panel.queue_free()
				await _shoot("menue_frei", [0.3])
			if scene[0] == "lobby":
				for tab: String in ["spind", "shop", "pass"]:
					node._bar.select(tab)
					await _shoot("reiter_" + tab, [2.5])
			node.queue_free()
	if _wanted("privat"):
		await _run_private_round()
	if _wanted("server"):
		await _run_server_list()
	if _wanted("einstellungen"):
		var panel: Node = load("res://ui/settings_panel.gd").new()
		add_child(panel)
		await _shoot("einstellungen", [0.8])
		panel.queue_free()
	if _wanted("credits"):
		# Wie ein Spieler: aus den Einstellungen öffnen, „Fertig“ drücken, danach stehen die Einstellungen wieder da
		var settings: Control = load("res://ui/settings_panel.gd").new()
		add_child(settings)
		await get_tree().process_frame
		_press(settings, "Credits …")
		await _shoot("credits", [0.8])
		var credits := get_child(-1)
		credits._scroll.scroll_vertical = 100000
		await _shoot("credits_unten", [0.2])
		_press(credits, "Lizenztexte")
		await _shoot("credits_lizenzen", [0.3])
		credits._scroll.scroll_vertical = 1500
		await _shoot("credits_lizenzen_mitte", [0.3])
		_press(credits, "Fertig")
		await _shoot("credits_zu", [0.3])
		print("Credits geschlossen: ", not is_instance_valid(credits) and settings.visible)
	for window: Array in [["tasten", "res://ui/keybind_panel.gd"], ["modi", "res://ui/mode_menu.gd"], ["netz", "res://ui/net_sync_panel.gd"],
			["konto", "res://ui/account_settings_panel.gd"]]:
		if _wanted(window[0]):
			var panel: Node = load(window[1]).new()
			add_child(panel)
			await _shoot(window[0], [0.8])
			if window[0] == "modi" and CmdLine.has_flag("karte"):
				await _shoot_mode_card(panel, CmdLine.get_value("karte"))
			panel.queue_free()
	if _wanted("anmelden"):
		var panel: Node = load("res://ui/account_panel.gd").new()
		add_child(panel)
		for page in 6:
			panel._show(page)
			await _shoot("anmelden%d" % page, [0.4])
		panel.queue_free()
	if _wanted("preise"):
		_only.append("preise")
		GameManager.awards = GameManager.Awards.TITLES.keys().slice(0, 5).map(func(id: String) -> Dictionary:
			return { "id": id, "title": Loc.msg(GameManager.Awards.TITLES[id]), "text": GameManager.Awards._text(id, { "lasts": 3, "worst_rank": 6,
					"rank": 2, "records": 2, "wins": 2 }), "name": NAMES[0], "color": 0, "cosmetics": {} })
		await _run("preise", GameManager.Phase.AWARDS, [0.5, 3.4, 6.4])
	get_tree().quit()


## Karte eines Minispiels im Fenster „Modi & Mutationen“, oben und unten
func _shoot_mode_card(panel: Node, id: String) -> void:
	for entry: Dictionary in panel._cards:
		var card: Control = entry["card"]
		if entry["info"].id == id:
			var scroll: ScrollContainer = card.get_parent().get_parent()
			print("Karte %s: %s, alle Karten: %s" % [id, card.size,
					panel._cards.map(func(e: Dictionary) -> String: return "%s %d/%d" % [e["info"].id, e["card"].get_combined_minimum_size().y, e["card"].size.y])])
			scroll.scroll_vertical = int(card.position.y)
			await _shoot("modi_%s_oben" % id, [0.3])
			scroll.scroll_vertical = int(card.position.y + card.size.y - scroll.size.y)
			await _shoot("modi_%s_unten" % id, [0.3])


## Private Runde: Knopf im Hauptmenü, Fenster (leer, startet, Fehler, mit Controller-Tastatur), Code in der Lobby
func _run_private_round() -> void:
	const MenuPad := preload("res://ui/menu_pad.gd")
	GameManager.phase = GameManager.Phase.LOBBY
	Account.token = "schau"
	Account.display_name = NAMES[0]
	var menu: Control = load("res://ui/main_menu.tscn").instantiate()
	add_child(menu)
	await _shoot("privat_menue", [1.5])
	menu._private_button.visible = true # erst jetzt: Der Dienst antwortet hier nicht und blendet ihn aus
	menu.show_message("")
	await _shoot("privat_menue", [0.3])
	var panel: Control = menu.open_private_round()
	await _shoot("privat_fenster", [0.8])
	panel._begin("Die Runde startet, gleich geht es los …")
	panel._show_own_code("K7MQ-4XPT")
	await _shoot("privat_startet", [0.3])
	panel._fail(Loc.t("Diesen Code gibt es nicht. Bitte prüfen und noch einmal eingeben."))
	panel._code_edit.text = "K7MQ-4XPD"
	await _shoot("privat_fehler", [0.3])
	MenuPad.using = true
	panel._show("")
	await _shoot("privat_controller", [0.3])
	MenuPad.using = false
	menu.queue_free()
	NetworkManager.round_code = "K7MQ-4XPT"
	var lobby: Node = load("res://lobby/lobby_screen.tscn").instantiate()
	add_child(lobby)
	await _shoot("privat_lobby", [1.5])
	lobby.queue_free()
	NetworkManager.round_code = ""


## Serverliste (docs/serverliste.md): Knopf im Hauptmenü, Liste, Passwort, Einladungscode mit Controller, Melden, eigener Server
## mit seinen Fenstern, Lobby des Betreibers, Spieler verwalten, eigene Rekordliste (Fenster, Ladescreen, Ergebnis). Die Server kommen aus tools/serverliste_test.gd.
func _run_server_list() -> void:
	const Samples := preload("res://tools/serverliste_test.gd")
	const TextPrompt := preload("res://ui/text_prompt.gd")
	const OwnWindows := preload("res://ui/server_own_windows.gd")
	const MenuPad := preload("res://ui/menu_pad.gd")
	GameManager.phase = GameManager.Phase.LOBBY
	Account.token = "schau"
	Account.display_name = NAMES[0]
	var menu: Control = load("res://ui/main_menu.tscn").instantiate()
	add_child(menu)
	await get_tree().create_timer(1.5).timeout
	menu._servers_button.visible = true # erst jetzt: Der Dienst antwortet hier nicht und blendet ihn aus
	menu.show_message("")
	await _shoot("server_menue", [0.3])
	var panel: Control = menu.open_server_list()
	await get_tree().create_timer(1.0).timeout
	panel._servers = [Samples.entry("a", "Annas Keller", { "players": 7 }), Samples.entry("b", "Friday Night Mongos", { "access": "password", "language": "en", "players": 5 }),
			Samples.entry("c", "Nur Minigolf!", { "mine": true, "players": 2 }), Samples.entry("d", "[b]Böser[/b] [color=red]Name[/color]", { "players": 1 }),
			Samples.entry("e", "Alte Version", { "version": "3.1.0", "players": 0 }), Samples.entry("f", "Hinter dem Router", { "reachable": false, "players": 0 }),
			Samples.entry("g", "Ganz neu", { "reachable": null, "players": 1 })]
	panel._show_servers()
	panel.say("")
	await _shoot("server_liste", [0.5])
	var prompt := TextPrompt.door("server_password_wrong", func(_d: Dictionary) -> void: pass)
	panel.open_over(prompt)
	prompt.edit.text = "geheim"
	await _shoot("server_passwort", [0.6])
	prompt.on_back()
	MenuPad.using = true
	panel.ask_code()
	(menu.get_child(-1) as Control).edit.text = "K7MQ4-XP"
	await _shoot("server_code_controller", [0.6])
	menu.get_child(-1).on_back()
	MenuPad.using = false
	panel._report(Samples.entry("d", "[b]Böser[/b] [color=red]Name[/color]"))
	await _shoot("server_melden", [0.6])
	menu.get_child(-1).on_back()
	panel._show_page(1)
	await get_tree().create_timer(0.6).timeout
	for servers: Array in [[], [Samples.own({ "online": true, "reachable": true, "guests": true }), Samples.own({ "title": "Friday Night Mongos", "access": "password" })]]:
		panel.own_page.servers = servers
		panel.own_page.selected = 0
		panel.own_page._build()
		panel.say("")
		await _shoot("server_eigener%d" % servers.size(), [0.4])
	for entry: Array in [["einladungen", OwnWindows.Invites], ["gesperrte", OwnWindows.Bans], ["schluessel", OwnWindows.Key]]:
		var sub: Control = entry[1].new()
		panel.open_over(sub)
		await get_tree().create_timer(0.6).timeout
		if entry[0] == "einladungen":
			sub.show_invites([{ "id": 2, "code": "K7MQ4-XPTBC", "expires_at": Time.get_unix_time_from_system() + 7 * 86400 },
					{ "id": 1, "code": "W3HNV-9DKRB", "expires_at": Time.get_unix_time_from_system() + 5000 }])
		elif entry[0] == "gesperrte":
			sub.show_bans([{ "player_id": "1", "name": NAMES[2], "at": 0 }, { "player_id": "2", "name": NAMES[3], "at": 0 }])
		sub.say("")
		await _shoot("server_" + entry[0], [0.3])
		sub.on_back()
	menu.queue_free()
	Account._hosted_key = "schau"
	Account.hosted = { "reachable": false, "title": "Annas Keller" }
	Account.server_id = "0011223344556677"
	NetworkManager.can_moderate = true
	NetworkManager.port_forward.port = 7777
	NetworkManager.port_forward.state = NetworkManager.PortForward.State.FAILED
	NetworkManager.port_forward.problem = NetworkManager.PortForward.Problem.NO_ROUTER
	var lobby: Node = load("res://lobby/lobby_screen.tscn").instantiate()
	add_child(lobby)
	await _shoot("server_lobby", [1.5])
	lobby.add_child(load("res://ui/moderation_panel.gd").new())
	await _shoot("server_spieler", [0.6])
	lobby.get_child(-1).on_back()
	var store := GameManager.server_records.store() # nur im Speicher
	store.path = ""
	store.submit("tasten_duell", 98.0, "Mika", false, "2026-12-29")
	store.submit("jump_and_run/Himmelsleiter", 83.42, "[b]Böser Name[/b]", true, "2026-12-27")
	store.set_label("lasertag/6 Spieler", Loc.msg_n("%d Spieler", "%d Spieler", 6))
	store.submit("lasertag/6 Spieler", 17.0, "Lena & Tim", false, "2026-12-30")
	store.submit_board("kartrennen", [{ "value": 27.31, "name": "Nora" }, { "value": 28.05, "name": "Finn" }, { "value": 31.9, "name": "Josh" }], true, "2026-12-28")
	for part: Array in [["server_rekorde", true], ["server_rekorde_gast", false]]:
		NetworkManager.can_moderate = part[1]
		lobby.add_child(load("res://ui/server_records_panel.gd").new())
		await _shoot(part[0], [0.6])
		lobby.get_child(-1).on_back()
	lobby.queue_free()
	_only.append_array(["laden", "ergebnis"])
	await _run("laden", GameManager.Phase.INTRO, [1.0], "server_rekorde_")
	await _run("ergebnis", GameManager.Phase.ROUND_RESULTS, [2.6], "server_rekorde_")
	Account.server_id = ""
	Account._hosted_key = ""


func _press(root: Node, text: String) -> void:
	for button: Button in root.find_children("*", "Button", true, false):
		if button.text == text:
			button.pressed.emit()


func _worn(index: int) -> Dictionary:
	var worn := {}
	var wishes := CmdLine.get_value("tragen", "").split(",", false)
	if index < wishes.size():
		for id in wishes[index].split("+"):
			worn[CosmeticRegistry.get_cosmetic(id).slot] = id
	return worn


func _wanted(what: String) -> bool:
	return _only.is_empty() or _only.has(what)


func _state() -> void:
	GameManager.minigame_id = "tasten_duell"
	GameManager.round_index = 2
	GameManager.rounds_total = 5
	GameManager.participants.assign(_ids)
	GameManager.round_results = []
	var totals := {}
	for i in _ids.size():
		var points := GameManager.points_for_place(i + 1, _ids.size())
		GameManager.round_results.append({ "id": _ids[i], "name": NAMES[i], "color": i, "place": i + 1, "points": points })
		totals[i] = points + (i * 5) % 14 + 2
	var order: Array = totals.keys()
	order.sort_custom(func(a: int, b: int) -> bool: return totals[a] > totals[b])
	GameManager.standings = order.map(func(i: int) -> Dictionary:
		return { "name": NAMES[i], "color": i, "total": totals[i], "connected": true, "cosmetics": _worn(i) })
	GameManager.record = { "variant": "", "value": 120.0, "name": "Josh", "date": "2026-12-11", "broken": true,
			"old": { "value": 110.0, "name": "Mika", "date": "2026-12-10" } }
	GameManager.board = { "title": "Schnellste Runde", "entries": [] }
	for i in 3:
		GameManager.board["entries"].append({ "value": 20.0 + i, "name": NAMES[i], "date": "2026-12-11" })


## Team-Modus: die Spieler reihum auf N Teams verteilt (--ungleich: das erste Team bekommt die Hälfte), Wertung wie auf dem Server.
func _team_state(team_round: bool) -> void:
	var count := CmdLine.get_value("teams", "0").to_int()
	if count < 2:
		return
	GameManager.team_match = true
	GameManager.team_count = count
	var members := {}
	for i in _ids.size():
		var team := i % count
		if CmdLine.has_flag("ungleich"):
			team = 0 if i < _ids.size() / 2 else 1 + i % (count - 1)
		GameManager.team_picks[_ids[i]] = team
		members.get_or_add(team, []).append(GameManager.round_results[i])
	GameManager.round_slots.assign(TeamMatch.occupied(GameManager.team_picks, _ids, count) if team_round else [])
	GameManager.teams = TeamMatch.groups(GameManager.team_picks, _ids, GameManager.round_slots)
	GameManager.minigame_id = "rocket_mongos" if team_round and count == 2 else "malerei" if team_round else "tasten_duell"
	if team_round:
		for team: int in members:
			for r: Dictionary in members[team]:
				r["place"] = 1 + team
	GameManager._name_teams(GameManager.get_current_info())
	GameManager.team_results = TeamMatch.score_round(members, team_round, GameManager.PLACE_POINTS, 1)
	GameManager._team_totals.clear()
	for row: Dictionary in GameManager.team_results:
		GameManager._team_totals[row["team"]] = row["points"] + 20 + (row["team"] * 5) % 11
	for s: Dictionary in GameManager.standings:
		s["team"] = GameManager.team_picks[_ids[NAMES.find(s["name"])]]
		s["total"] = GameManager._team_totals[s["team"]]
	GameManager.standings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["total"] > b["total"] if a["total"] != b["total"] else a["color"] < b["color"])
	GameManager.team_standings = GameManager._build_team_standings(GameManager.standings)


func _run(what: String, phase: int, times: Array, prefix := "") -> void:
	if not _wanted(what):
		return
	GameManager.phase = phase as GameManager.Phase
	var length: float = { GameManager.Phase.PLAYING: 83.0, GameManager.Phase.COUNTDOWN: 3.0 }.get(phase, 5.0)
	GameManager._phase_end_msec = Time.get_ticks_msec() + int(length * 1000.0)
	var overlay := OverlayScene.instantiate()
	add_child(overlay)
	if what == "pause":
		overlay._set_menu_open(true)
	await _shoot(prefix + what, times)
	overlay.queue_free()
	await get_tree().process_frame


## Abstimmung: offen (ohne Stimmen, 2:1), laufende Auslosung, Gewinner, dazu einstimmig und ganz ohne Stimmen.
func _run_vote() -> void:
	if not _wanted("abstimmung"):
		return
	GameManager.phase = GameManager.Phase.VOTE
	var third := _ids.size() / 3
	var split := {}
	var same := {}
	for i in _ids.size():
		split[_ids[i]] = 2 if i < third else 0
		same[_ids[i]] = 1
	for part: Array in [["abstimmung", split, 2], ["einstimmig", same, 1], ["ohne_stimmen", {}, 0]]:
		GameManager.vote = { "options": ["sumo_ring", "kartrennen", "tasten_duell"], "votes": {}, "winner": -1, "first": 0 }
		GameManager._phase_end_msec = Time.get_ticks_msec() + 10000
		var overlay := OverlayScene.instantiate()
		add_child(overlay)
		await _shoot(part[0] + "_offen", [1.6], 10.0)
		GameManager.vote["votes"] = part[1]
		GameManager.state_changed.emit()
		await _shoot(part[0] + "_stimmen", [1.2], 7.0)
		GameManager.vote["winner"] = part[2]
		var length := GameManager.vote_reveal_time()
		GameManager._phase_end_msec = Time.get_ticks_msec() + int(length * 1000.0)
		GameManager.state_changed.emit()
		await _shoot(part[0] + "_auslosung", [0.25, 0.6, 1.0, 1.7, 2.3, 2.7, 3.7] if length > 2.0 else [0.2, 1.3], length)
		overlay.queue_free()
		await get_tree().process_frame
	GameManager.vote = {}


## Bilder zu Spielzeitpunkten: Software-Grafik ist langsam, deshalb läuft die Zeit in festen Schritten.
## Mit phase_length läuft auch die Restzeit der Phase nach dieser Zeit statt nach der Uhr (mit --fixed-fps 30).
func _shoot(what: String, times: Array, phase_length := 0.0) -> void:
	var time := 0.0
	for i in times.size():
		while time < times[i]:
			if phase_length > 0.0:
				GameManager._phase_end_msec = Time.get_ticks_msec() + int((phase_length - time) * 1000.0)
			await get_tree().process_frame
			time += get_process_delta_time()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%d.png" % [_dir, what, i])
