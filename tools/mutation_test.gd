extends Node
## Test der Mutationen und des Menüs „Modi & Mutationen“ ohne Fenster (als Szene, weil das
## Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/mutation_test.tscn
## Endet mit 0 (alles gut) oder 1.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ModeSettings := preload("res://core/mode_settings.gd")
const ModeMenu := preload("res://ui/mode_menu.gd")
const MutationSplash := preload("res://ui/mutation_splash.gd")
const LobbyScene := preload("res://lobby/lobby_screen.tscn")
const GameScene := preload("res://minigames/tasten_duell/tasten_duell.tscn")
const KEY := "tasten_duell/zufallstasten"
const IDS: Array[int] = [1, 2, 3, 4]

var _failed := 0
var _checks := 0


func _ready() -> void:
	# Host ohne Netzwerk: Anfragen und Eingaben landen direkt beim „Server“
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.set("_joined", true)
	get_window().size = Vector2i(1280, 720) # ohne Fenster wäre die Fläche quadratisch
	# Hier lädt der GameManager die Minispiele hinein
	var main := Node.new()
	main.name = "Main"
	var world := Node3D.new()
	world.name = "World"
	main.add_child(world)
	get_tree().root.add_child.call_deferred(main)
	await _frames(2)
	_players(4)
	_test_infos()
	_test_sanitize()
	_test_roll()
	_test_pick()
	await _test_requests()
	await _test_menu()
	await _test_lobby()
	_test_phases()
	await _test_splash()
	await _test_random_keys()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _players(count: int) -> void:
	NetworkManager.players.clear()
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Spieler Nummer %d" % id, "color": id, "ready": true, "order": id,
				"cosmetics": {} }


func _all_ids() -> Array:
	return MinigameRegistry.all_infos().map(func(info: MinigameInfo) -> String: return info.id)


func _all_but(...wanted: Array) -> Array:
	return _all_ids().filter(func(id: String) -> bool: return not wanted.has(id))


func _duell() -> MinigameInfo:
	return MinigameRegistry.get_info("tasten_duell")


# --- Regeln ------------------------------------------------------------------------

## Alle angemeldeten Mutationen sind vollständig.
func _test_infos() -> void:
	for info in MinigameRegistry.all_infos():
		var seen := []
		for mutation in info.mutations:
			var what := "%s/%s" % [info.id, mutation.id]
			_check(mutation.id != "" and mutation.id != "aus" and not mutation.id.contains("/"), what + ": Kennung ungültig")
			_check(not seen.has(mutation.id), what + ": Kennung doppelt")
			_check(mutation.title != "" and mutation.description != "", what + ": Name oder Erklärung fehlt")
			seen.append(mutation.id)
	var mutation := _duell().get_mutation("zufallstasten")
	_check(mutation != null and mutation.chance == 30, "Zufallstasten kommen nicht zu 30 %")


func _test_sanitize() -> void:
	_check(ModeSettings.sanitize({}) == ModeSettings.defaults(), "leer ist nicht der Standard")
	_check(ModeSettings.sanitize({ "off": "x", "chances": 5 }) == ModeSettings.defaults(), "falsche Typen angenommen")
	_check(ModeSettings.sanitize({ "off": ["gibtsnicht", 3, null, ["x"]], "chances": { 3: 4, KEY: "viel" } })
			== { "off": [], "chances": {} }, "Unbekanntes angenommen")
	_check(ModeSettings.sanitize({ "off": _all_ids() }).is_empty(), "alle Modi aus angenommen")
	# Battle Royale ist anfangs aus. Alle anderen auch auszuschalten, geht trotzdem nicht.
	_check(ModeSettings.defaults()["off"] == ["battle_royale"], "anfangs aus: %s" % [ModeSettings.defaults()["off"]])
	_check(ModeSettings.sanitize({ "chances": { KEY: 80 } })["off"] == ["battle_royale"], "ohne „off“ gilt nicht der Standard")
	_check(ModeSettings.sanitize({ "off": ["sumo_ring"] })["off"] == ["sumo_ring"], "Battle Royale lässt sich nicht einschalten")
	var all_on := ModeSettings.sanitize({ "off": [] })
	_check(ModeSettings.is_minigame_on(all_on, MinigameRegistry.get_info("battle_royale")), "Battle Royale bleibt aus")
	_check(ModeSettings.sanitize({ "off": _all_but("sumo_ring") })["off"].size() == _all_ids().size() - 1,
			"ein Modus an abgelehnt")
	_check(ModeSettings.sanitize({ "chances": { KEY: 900 } })["chances"] == { KEY: 100 }, "über 100 %")
	_check(ModeSettings.sanitize({ "chances": { KEY: -5 } })["chances"] == { KEY: 0 }, "unter 0 %")
	_check(ModeSettings.sanitize({ "chances": { KEY: 30 } })["chances"].is_empty(), "Standard gespeichert")
	_check(ModeSettings.sanitize({ "off": [KEY, "*", "sumo_ring"] })["off"].size() == 3, "Ausgeschaltetes fehlt")


func _test_roll() -> void:
	var info := _duell()
	var settings := ModeSettings.defaults()
	_check(ModeSettings.roll_mutation(settings, info, 1, 0.29) != null, "29 % ist keine Mutation")
	_check(ModeSettings.roll_mutation(settings, info, 1, 0.31) == null, "31 % ist eine Mutation")
	settings["chances"][KEY] = 100
	_check(ModeSettings.roll_mutation(settings, info, 1, 0.999) != null, "100 % kommt nicht immer")
	settings["chances"][KEY] = 0
	_check(ModeSettings.roll_mutation(settings, info, 1, 0.0) == null, "0 % kommt vor")
	settings["chances"][KEY] = 100
	settings["off"] = [KEY]
	_check(ModeSettings.roll_mutation(settings, info, 1, 0.0) == null, "ausgeschaltete Mutation kommt vor")
	settings["off"] = ["*"]
	_check(ModeSettings.roll_mutation(settings, info, 1, 0.0) == null, "Mutation trotz Hauptschalter")
	_check(ModeSettings.roll_mutation(settings, MinigameRegistry.get_info("sumo_ring"), 4, 0.0) == null,
			"Mutation ohne Anmeldung")
	# Zwei Mutationen mit zusammen mehr als 100 % teilen sich die 100 %
	var double := MinigameInfo.new()
	double.id = "doppelt"
	for id: String in ["a", "b"]:
		var mutation := MutationInfo.new()
		mutation.id = id
		mutation.chance = 100
		mutation.min_players = 3 if id == "b" else 1
		double.mutations.append(mutation)
	settings = ModeSettings.defaults()
	_check(ModeSettings.roll_mutation(settings, double, 4, 0.49).id == "a", "erste Hälfte ist nicht a")
	_check(ModeSettings.roll_mutation(settings, double, 4, 0.51).id == "b", "zweite Hälfte ist nicht b")
	_check(ModeSettings.roll_mutation(settings, double, 2, 0.99).id == "a", "min_players wirkt nicht")


func _test_pick() -> void:
	var off := _all_but("sumo_ring", "tasten_duell")
	var played: Array[String] = []
	for i in 10:
		played.append(MinigameRegistry.pick(4, played, false, off).id)
	_check(played.count("sumo_ring") == 5 and played.count("tasten_duell") == 5, "nicht nur eingeschaltete Modi: %s" % [played])
	var none: Array[String] = []
	off = _all_but("hot_potato") # braucht 5 Spieler
	_check(MinigameRegistry.any_playable(5, false, off), "Heiße Kartoffel passt nicht zu 5")
	_check(not MinigameRegistry.any_playable(4, false, off), "Heiße Kartoffel passt zu 4")
	_check(MinigameRegistry.pick(4, none, false, off) == null, "ausgeschalteter Modus springt ein")
	# Ohne Zutun des Spielleiters kommt Battle Royale nie, auch nicht mit --test-minigames
	var default_off: Array = ModeSettings.defaults()["off"]
	for i in 400:
		_check(MinigameRegistry.pick(4, none, i % 2 == 0, default_off).id != "battle_royale", "Battle Royale kommt ungefragt")
	off = _all_but("battle_royale")
	_check(MinigameRegistry.pick(2, none, false, off).id == "battle_royale", "eingeschaltetes Battle Royale kommt nicht")
	_check(not MinigameRegistry.any_playable(1, false, off), "Battle Royale allein spielbar")
	for count in range(1, 9):
		for i in 20:
			_check(MinigameRegistry.pick(count, none, false, []).min_players <= count, "Modus passt nicht zur Spielerzahl")


# --- Anfragen an den Server --------------------------------------------------------

func _test_requests() -> void:
	var wish := { "off": ["sumo_ring"], "chances": { KEY: 80 } }
	GameManager._server_set_modes(2, wish)
	_check(GameManager.mode_settings == ModeSettings.defaults(), "Mitspieler darf einstellen")
	GameManager._server_set_modes(99, wish)
	_check(GameManager.mode_settings == ModeSettings.defaults(), "Unbekannter darf einstellen")
	GameManager.request_set_modes(wish)
	_check(GameManager.mode_settings == wish, "Spielleiter kann nicht einstellen")
	await get_tree().create_timer(0.1).timeout
	GameManager.request_set_modes({ "off": _all_ids() })
	_check(GameManager.mode_settings == wish, "alles aus wurde übernommen")
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 10.0
	await get_tree().create_timer(0.1).timeout
	GameManager._server_set_modes(1, {})
	_check(GameManager.mode_settings == wish, "Einstellen während der Partie")
	GameManager.phase = GameManager.Phase.LOBBY
	# Kein passender Modus: kein Start
	await get_tree().create_timer(0.1).timeout
	GameManager.request_set_modes({ "off": _all_but("hot_potato") })
	_check(not GameManager.has_playable_minigame(), "Heiße Kartoffel zu viert spielbar")
	GameManager.request_start_game()
	_check(GameManager.is_in_lobby(), "Start ohne passenden Modus")
	await get_tree().create_timer(0.1).timeout
	GameManager.request_set_modes({})


# --- Menü --------------------------------------------------------------------------

func _test_menu() -> void:
	var menu := ModeMenu.new()
	add_child(menu)
	await _frames(3)
	var cards: Array = menu._cards
	_check(cards.size() == _all_ids().size(), "nicht jeder Modus hat eine Karte")
	_check(_inside(menu), "Menü passt nicht in 1280x720")
	_test_pictures(menu)
	var scroll: ScrollContainer = menu.find_children("*", "ScrollContainer", true, false)[0]
	_check(scroll.get_v_scroll_bar().max_value > scroll.size.y, "Liste ist nicht höher als das Fenster")
	_check(scroll.get_child(0).size.x <= scroll.size.x, "Karten sind zu breit")
	var duell: Dictionary = cards.filter(func(c: Dictionary) -> bool: return c["info"].id == "tasten_duell")[0]
	duell["on"].button_pressed = false
	duell["mutations"][0]["slider"].value = 75
	duell["mutations"][0]["on"].button_pressed = false
	await get_tree().create_timer(0.3).timeout
	_check(GameManager.mode_settings["off"].has("tasten_duell"), "Schalter des Modus wirkt nicht")
	_check(GameManager.mode_settings["off"].has(KEY), "Schalter der Mutation wirkt nicht")
	_check(GameManager.mode_settings["chances"] == { KEY: 75 }, "Regler wirkt nicht")
	# Battle Royale ist anfangs aus und lässt sich einschalten
	var royale: Dictionary = cards.filter(func(c: Dictionary) -> bool: return c["info"].id == "battle_royale")[0]
	_check(not royale["on"].button_pressed and not royale["on"].disabled, "Battle Royale ist nicht anfangs aus")
	_check(GameManager.mode_settings["off"].has("battle_royale"), "andere Schalter schalten Battle Royale ein")
	royale["on"].button_pressed = true
	await get_tree().create_timer(0.3).timeout
	_check(not GameManager.mode_settings["off"].has("battle_royale"), "Battle Royale lässt sich nicht einschalten")
	royale["on"].button_pressed = false
	await get_tree().create_timer(0.3).timeout
	_check(GameManager.mode_settings["off"].has("battle_royale"), "Battle Royale lässt sich nicht ausschalten")
	menu._on_only("sumo_ring")
	await get_tree().create_timer(0.3).timeout
	var sumo: Dictionary = cards.filter(func(c: Dictionary) -> bool: return c["info"].id == "sumo_ring")[0]
	_check(GameManager.mode_settings["off"].size() == _all_ids().size(), "„Nur diesen“ wirkt nicht") # 18 Modi + Mutation
	_check(sumo["on"].disabled and sumo["on"].button_pressed, "letzter Modus lässt sich ausschalten")
	menu._on_all_on()
	await get_tree().create_timer(0.3).timeout
	_check(not _all_ids().any(func(id: String) -> bool: return GameManager.mode_settings["off"].has(id)), "„Alle an“ wirkt nicht")
	# Nicht Spielleiter: nur ansehen
	NetworkManager.players[2]["order"] = 0
	NetworkManager.players_changed.emit()
	_check(sumo["on"].disabled and not duell["mutations"][0]["slider"].editable and menu._master.disabled,
			"Mitspieler kann das Menü bedienen")
	NetworkManager.players[2]["order"] = 2
	NetworkManager.players_changed.emit()
	_check(not sumo["on"].disabled, "Spielleiter kann das Menü nicht bedienen")
	menu.queue_free()
	await get_tree().create_timer(0.1).timeout
	GameManager.request_set_modes({})


## Jede Karte zeigt das Bild ihres Modus (oder die Ersatzkachel) und einen Erklärtext.
func _test_pictures(menu: ModeMenu) -> void:
	var missing := []
	for entry: Dictionary in menu._cards:
		var info: MinigameInfo = entry["info"]
		var image := info.get_preview()
		var picture: Control = entry["picture"]
		if image:
			_check(picture is TextureRect and (picture as TextureRect).texture == image, info.id + ": Karte zeigt ihr Bild nicht")
			_check(absf(image.get_width() / float(image.get_height()) - 16.0 / 9.0) < 0.02, info.id + ": Bild ist nicht 16:9")
		else:
			missing.append(info.id)
			_check(picture is ModeMenu.Placeholder, info.id + ": weder Bild noch Ersatzkachel")
		_check(picture.size.x > 300 and picture.size.y > 150, info.id + ": Bild zu klein (%s)" % picture.size)
		_check(info.description != "", info.id + ": kein Erklärtext")
		_check(entry["card"].find_children("*", "Label", true, false).any(func(l: Label) -> bool:
			return l.text == info.description and l.size.y >= l.get_combined_minimum_size().y), info.id + ": Erklärtext fehlt oder ist abgeschnitten")
	if not missing.is_empty():
		print("Ohne Bild (Ersatzkachel): ", ", ".join(missing))
	_check(MinigameInfo.new().get_preview() == null, "Bild ohne Datei")


func _test_lobby() -> void:
	_players(8)
	var lobby := LobbyScene.instantiate()
	add_child(lobby)
	await _frames(3)
	_check(_inside(lobby), "Lobby mit 8 Spielern passt nicht in 1280x720")
	_check(lobby._modes_button.text.contains("/%d" % _all_ids().size()), "Knopf zeigt den Stand nicht")
	_check(not lobby._start_button.disabled, "Start gesperrt")
	_players(4)
	GameManager.mode_settings = { "off": _all_but("hot_potato"), "chances": {} }
	GameManager.state_changed.emit()
	_check(lobby._start_button.disabled and lobby._hint_label.text.contains("passt zu 4"), "kein Hinweis ohne passenden Modus")
	GameManager.mode_settings = ModeSettings.defaults()
	lobby.queue_free()
	await _frames(2)


# --- Rundenablauf ------------------------------------------------------------------

## Mit Mutation kommt vor dem Intro die Ansage, ohne nicht.
func _test_phases() -> void:
	GameManager.mode_settings = { "off": _all_but("tasten_duell"), "chances": { KEY: 100 } }
	GameManager._start_round()
	GameManager._set_phase(GameManager.Phase.TEAM_DRAW)
	GameManager._advance()
	_check(GameManager.phase == GameManager.Phase.MUTATION, "nach der Auslosung keine Ansage")
	GameManager._start_round()
	_check(GameManager.phase == GameManager.Phase.MUTATION and GameManager.mutation_id == "zufallstasten", "keine Ansage")
	GameManager._advance()
	_check(GameManager.phase == GameManager.Phase.INTRO, "nach der Ansage kein Intro")
	_check(GameManager.minigame and GameManager.minigame.has_mutation("zufallstasten"), "Minispiel kennt die Mutation nicht")
	_check(GameManager._record_key() == "tasten_duell/Mutation Zufallstasten", "kein eigener Rekord mit Mutation")
	GameManager._server_return_to_lobby()
	_check(GameManager.mutation_id == "", "Mutation bleibt in der Lobby stehen")
	GameManager.mode_settings["chances"] = { KEY: 0 }
	GameManager._start_round()
	_check(GameManager.phase == GameManager.Phase.INTRO and GameManager.mutation_id == "", "Ansage ohne Mutation")
	# Wer während der Ansage geht, hält die anderen im Spiel nicht auf
	GameManager.mode_settings["chances"] = { KEY: 100 }
	GameManager._start_round()
	_check(GameManager.phase == GameManager.Phase.MUTATION, "keine Ansage vor dem Weggehen")
	var gone: Dictionary = NetworkManager.players[4]
	NetworkManager.players.erase(4)
	GameManager._on_player_left(4, gone)
	for i in 3: # Intro, Countdown, Spiel
		GameManager._advance()
	_check(GameManager.phase == GameManager.Phase.PLAYING and GameManager.minigame._counts.size() == 3,
			"Minispiel erfährt nicht, dass jemand während der Ansage gegangen ist")
	NetworkManager.players[4] = gone
	GameManager._server_return_to_lobby()
	# Es sind so viele gegangen, dass kein eingeschalteter Modus mehr passt
	GameManager.mode_settings = { "off": _all_but("hot_potato"), "chances": {} } # braucht 5 Spieler
	GameManager._start_round()
	_check(GameManager.phase == GameManager.Phase.FINAL_RESULTS, "Partie endet nicht, obwohl kein Modus passt")
	GameManager._server_return_to_lobby()
	GameManager.mode_settings = ModeSettings.defaults()


func _test_splash() -> void:
	GameManager.minigame_id = "tasten_duell"
	GameManager.mutation_id = "zufallstasten"
	var splash := MutationSplash.new()
	add_child(splash)
	await _frames(3)
	_check(_inside(splash), "Ansage passt nicht in 1280x720")
	var texts := splash.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	_check(texts.has("MUTATION") and texts.has("Zufallstasten"), "Ansage unvollständig: %s" % [texts])
	splash.queue_free()


# --- Tasten-Duell mit Zufallstasten ------------------------------------------------

func _test_random_keys() -> void:
	var game := _start_duell("zufallstasten", [])
	_check(game._sequence.size() > 500, "Folge zu kurz")
	for i in range(1, game._sequence.size()):
		if game._sequence[i] == game._sequence[i - 1]:
			_check(false, "zweimal dieselbe Taste hintereinander")
	# Echte Tastendrücke: richtig, falsch, gesperrt, wieder richtig
	await _press(game._key_at(0))
	await _press(game._key_at(1))
	_check(game._counts[1] == 2 and game._my_count == 2, "richtige Tasten zählen nicht")
	await _press((game._key_at(2) + 1) % 5)
	_check(game._counts[1] == 2 and game._my_stun > 1.3, "falsche Taste sperrt nicht")
	await _press(game._key_at(3))
	_check(game._counts[1] == 2 and game._my_step == 3, "Druck während der Sperre zählt")
	# Am Client vorbei: Der Server hält die Sperre selbst ein
	game._my_stun = 0.0
	await _press(game._key_at(3))
	_check(game._counts[1] == 2 and game._my_step == 3 and game._my_stun > 1.0, "Server prüft die Sperre nicht")
	await get_tree().create_timer(1.6).timeout
	await _press(game._key_at(3))
	_check(game._counts[1] == 3, "nach der Sperre geht es nicht weiter")
	# Gefälschte Pakete
	game._rpc_press()
	_check(game._counts[1] == 3, "altes Leertasten-Paket zählt")
	game._rpc_press_key(0, game._key_at(0))
	game._rpc_press_key(-1, 0)
	_check(game._counts[1] == 3, "alter Schritt zählt")
	game._rpc_press_key(50, game._key_at(50))
	_check(game._counts[1] == 3 and game._steps[1] == 4, "übersprungener Schritt zählt")
	game._rpc_press_key(4, 77)
	_check(game._counts[1] == 3 and game._stunned_until[1] > Time.get_ticks_msec(), "unbekannte Taste sperrt nicht")
	# Wertung: solo und im Team
	game._counts = { 1: 3, 2: 9, 3: 3, 4: 1 }
	_check(game.make_ranking(game._counts) == [[2], [1, 3], [4]], "Rangliste stimmt nicht")
	game.on_player_left(2)
	_check(not game._steps.has(2) and not game._counts.has(2), "Gegangener zählt weiter")
	game.free()
	game = _start_duell("zufallstasten", [[1, 4], [2, 3]])
	game._counts = { 1: 3, 2: 9, 3: 3, 4: 1 }
	_check(game.make_ranking(game._counts) == [[2, 3], [1, 4]], "Team-Wertung stimmt nicht")
	game.free()

	# Ohne Mutation bleibt alles beim Alten
	game = _start_duell("", [])
	await _press(4)
	await _press(0)
	await _press(4)
	_check(game._counts[1] == 2 and game._key_panel == null, "Tasten-Duell ohne Mutation verändert")
	game._rpc_press_key(0, 0)
	_check(game._counts[1] == 2, "Zufallstasten-Paket zählt ohne Mutation")
	game.free()


func _start_duell(mutation: String, teams: Array) -> Node:
	GameManager.round_seed = 1234
	var game := GameScene.instantiate()
	game.players.assign(IDS)
	game.teams = teams
	game.mutation = mutation
	add_child(game)
	game.setup(game.players, teams)
	game.start()
	return game


func _press(key: int) -> void:
	var physical: Key = [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE][key]
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = physical
		event.pressed = pressed
		Input.parse_input_event(event)
	await _frames(2)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## Liegen alle Beschriftungen und Fenster im sichtbaren Bereich (1280x720)?
func _inside(root: Control) -> bool:
	var screen := Rect2(Vector2.ZERO, Vector2(1280, 720)).grow(1.0)
	for panel: Control in root.find_children("*", "PanelContainer", true, false) + root.find_children("*", "Label", true, false):
		var parent := panel.get_parent()
		while parent and not parent is ScrollContainer:
			parent = parent.get_parent()
		# Was in einer scrollbaren Liste steckt, darf darüber hinausragen
		if parent == null and panel.is_visible_in_tree() and not screen.encloses(Rect2(panel.global_position, panel.size)):
			print("  außerhalb: ", panel.get_path(), " ", panel.global_position, " ", panel.size)
			return false
	return true
