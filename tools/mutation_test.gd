extends Node
## Test der Mutationen und des Menüs „Modi & Mutationen“ ohne Fenster (als Szene, weil das
## Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/mutation_test.tscn
## Endet mit 0 (alles gut) oder 1.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ModeSettings := preload("res://core/mode_settings.gd")
const ModeMenu := preload("res://ui/mode_menu.gd")
const CardGrid := preload("res://ui/card_grid.gd")
const MutationSplash := preload("res://ui/mutation_splash.gd")
const LobbyScene := preload("res://lobby/lobby_screen.tscn")
const GameScene := preload("res://minigames/tasten_duell/tasten_duell.tscn")
const KEY := "tasten_duell/zufallstasten"
const KEY2 := "tasten_duell/jede_taste"
## Zweite Mutation des Tasten-Duells; in den Würfeltests aus, damit nur KEY würfelt.
const OTHER := "tasten_duell/marathon"
const LEFT_CLICK := "tasten_duell/linksklick"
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
	_test_arrange()
	await _test_card_grid()
	await _test_menu()
	await _test_lobby()
	_test_phases()
	await _test_splash()
	await _test_random_keys()
	await _test_any_key()
	await _test_left_click()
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
	mutation = _duell().get_mutation("jede_taste")
	_check(mutation != null and mutation.chance == 15, "Jede Taste kommt nicht zu 15 %")
	mutation = _duell().get_mutation("linksklick")
	_check(mutation != null and mutation.chance == 10 and mutation.replaces_description
			and Keybinds.fill(mutation.controls) == "Linksklick", "Linksklick falsch eingetragen")


func _test_sanitize() -> void:
	_check(ModeSettings.sanitize({}) == ModeSettings.defaults(), "leer ist nicht der Standard")
	_check(ModeSettings.sanitize({ "off": "x", "chances": 5 }) == ModeSettings.defaults(), "falsche Typen angenommen")
	_check(ModeSettings.sanitize({ "off": ["gibtsnicht", 3, null, ["x"]], "chances": { 3: 4, KEY: "viel" } })
			== { "off": [], "chances": {} }, "Unbekanntes angenommen")
	_check(ModeSettings.sanitize({ "off": _all_ids() }).is_empty(), "alle Modi aus angenommen")
	_check(ModeSettings.defaults()["off"].is_empty(), "anfangs aus: %s" % [ModeSettings.defaults()["off"]])
	_check(ModeSettings.sanitize({ "off": ["battle_royale"] })["off"] == ["battle_royale"], "Ausgeschaltetes geht wieder an")
	_test_off_by_default()
	_check(ModeSettings.sanitize({ "off": _all_but("sumo_ring") })["off"].size() == _all_ids().size() - 1,
			"ein Modus an abgelehnt")
	_check(ModeSettings.sanitize({ "chances": { KEY: 900 } })["chances"] == { KEY: 100 }, "über 100 %")
	_check(ModeSettings.sanitize({ "chances": { KEY: -5 } })["chances"] == { KEY: 0 }, "unter 0 %")
	_check(ModeSettings.sanitize({ "chances": { KEY: 30 } })["chances"].is_empty(), "Standard gespeichert")
	_check(ModeSettings.sanitize({ "off": [KEY, "*", "sumo_ring"] })["off"].size() == 3, "Ausgeschaltetes fehlt")


## off_by_default nutzt zurzeit kein Modus, muss aber weiter gehen: Hier ist der Sumo-Ring so lange anfangs aus.
func _test_off_by_default() -> void:
	var info := MinigameRegistry.get_info("sumo_ring")
	info.off_by_default = true
	_check(ModeSettings.defaults()["off"] == ["sumo_ring"], "off_by_default wirkt nicht: %s" % [ModeSettings.defaults()["off"]])
	_check(ModeSettings.sanitize({ "chances": { KEY: 80 } })["off"] == ["sumo_ring"], "ohne „off“ gilt nicht der Standard")
	_check(ModeSettings.sanitize({ "off": ["tasten_duell"] })["off"] == ["tasten_duell"], "anfangs Ausgeschaltetes lässt sich nicht einschalten")
	_check(ModeSettings.is_minigame_on(ModeSettings.sanitize({ "off": [] }), info), "anfangs Ausgeschaltetes bleibt aus")
	# Ohne Zutun des Spielleiters kommt es nie, auch nicht mit --test-minigames. Alle anderen waren schon dran.
	var others: Array[String] = []
	others.assign(_all_but("sumo_ring"))
	for test: bool in [false, true]:
		_check(MinigameRegistry.pick(4, others, test, ModeSettings.defaults()["off"]).id != "sumo_ring", "anfangs Ausgeschaltetes kommt ungefragt")
		_check(MinigameRegistry.pick(4, others, test, []).id == "sumo_ring", "Eingeschaltetes kommt nicht")
	var menu := ModeMenu.new()
	_check(menu._players_text(info).ends_with("anfangs aus"), "Menü sagt nicht „anfangs aus“")
	info.off_by_default = false
	_check(not menu._players_text(info).contains("anfangs aus"), "Menü sagt „anfangs aus“ bei einem Modus, der an ist")
	menu.free()


func _test_roll() -> void:
	var info := _duell()
	var settings := ModeSettings.defaults()
	settings["chances"][OTHER] = 0
	settings["chances"][LEFT_CLICK] = 0
	_check(ModeSettings.roll_mutation(settings, info, 1, 0.29) != null, "29 % ist keine Mutation")
	_check(ModeSettings.roll_mutation(settings, info, 1, 0.31) != null, "31 % ist keine Mutation (Jede Taste)")
	_check(ModeSettings.roll_mutation(settings, info, 1, 0.31).id == "jede_taste", "31 % ist nicht Jede Taste")
	_check(ModeSettings.roll_mutation(settings, info, 1, 0.46) == null, "46 % ist eine Mutation")
	settings["chances"][KEY] = 100
	_check(ModeSettings.roll_mutation(settings, info, 1, 0.999) != null, "100 % kommt nicht immer")
	settings["chances"][KEY] = 0
	settings["chances"][KEY2] = 0
	_check(ModeSettings.roll_mutation(settings, info, 1, 0.0) == null, "0 % kommt vor")
	settings["chances"][KEY] = 100
	settings["off"] = [KEY, KEY2]
	_check(ModeSettings.roll_mutation(settings, info, 1, 0.0) == null, "ausgeschaltete Mutation kommt vor")
	settings["off"] = ["*"]
	_check(ModeSettings.roll_mutation(settings, info, 1, 0.0) == null, "Mutation trotz Hauptschalter")
	settings["off"] = []
	_check(ModeSettings.roll_mutation(settings, MinigameRegistry.get_info("plattform_fallen"), 4, 0.0) == null,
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
	# Battle Royale ist anfangs an: Waren alle anderen schon dran, kommt es
	var others: Array[String] = []
	others.assign(_all_but("battle_royale"))
	_check(MinigameRegistry.pick(4, others, false, ModeSettings.defaults()["off"]).id == "battle_royale", "Battle Royale kommt nicht von selbst")
	off = _all_but("battle_royale")
	_check(MinigameRegistry.pick(2, none, false, off).id == "battle_royale", "Battle Royale kommt nicht")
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
	_check_menu_grid(menu, "Menü")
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
	# Battle Royale ist anfangs an, lässt sich ausschalten und bleibt dann aus
	var royale: Dictionary = cards.filter(func(c: Dictionary) -> bool: return c["info"].id == "battle_royale")[0]
	_check(royale["on"].button_pressed and not royale["on"].disabled, "Battle Royale ist nicht anfangs an")
	_check(not GameManager.mode_settings["off"].has("battle_royale"), "andere Schalter schalten Battle Royale aus")
	royale["on"].button_pressed = false
	await get_tree().create_timer(0.3).timeout
	_check(GameManager.mode_settings["off"].has("battle_royale"), "Battle Royale lässt sich nicht ausschalten")
	duell["mutations"][0]["slider"].value = 70
	await get_tree().create_timer(0.3).timeout
	_check(GameManager.mode_settings["off"].has("battle_royale"), "andere Schalter schalten Battle Royale wieder ein")
	royale["on"].button_pressed = true
	await get_tree().create_timer(0.3).timeout
	_check(not GameManager.mode_settings["off"].has("battle_royale"), "Battle Royale lässt sich nicht einschalten")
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
	# Längster Hinweis bei der Spielerzahl, und ein anderes Seitenverhältnis des Fensters
	_players(10)
	NetworkManager.players_changed.emit()
	await _frames(3)
	_check_menu_grid(menu, "Menü mit 10 Spielern")
	_check(_inside(menu), "Menü mit 10 Spielern passt nicht in 1280x720")
	for window_size: Vector2i in [Vector2i(1024, 768), Vector2i(1920, 800)]:
		get_window().size = window_size
		await _frames(3)
		_check_menu_grid(menu, "Menü in %s" % window_size)
		var panel: PanelContainer = menu.find_children("*", "PanelContainer", false, false)[0]
		_check(menu.get_viewport_rect().encloses(panel.get_global_rect()), "Menü passt nicht in %s" % window_size)
	get_window().size = Vector2i(1280, 720)
	_players(4)
	menu.queue_free()
	await get_tree().create_timer(0.1).timeout
	GameManager.request_set_modes({})
	await _test_future_menu()


# --- Raster der Karten -------------------------------------------------------------

## Anordnung, nur gerechnet: keine Lücke mitten im Raster, so wenige Zeilen wie möglich.
func _test_arrange() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2063
	for run in 400:
		var columns := rng.randi_range(2, 4)
		var spans: Array[int] = []
		for i in rng.randi_range(1, 30):
			spans.append(2 if rng.randf() < 0.25 else 1)
		var order := CardGrid.arrange(spans, columns)
		var sorted: Array[int] = []
		sorted.assign(order.map(func(i: int) -> int: return spans[i]))
		var all := order.duplicate()
		all.sort()
		_check(all == range(spans.size()), "Anordnung verliert Karten: %s" % [spans])
		var taken := {}
		var cells := CardGrid.place(sorted, columns)
		for i in cells.size():
			_check(i == 0 or cells[i].y * columns + cells[i].x > cells[i - 1].y * columns + cells[i - 1].x,
					"Karten stehen nicht in der Reihenfolge: %s" % [sorted])
			for row in sorted[i]:
				var cell := cells[i] + Vector2i(0, row)
				_check(not taken.has(cell) and cell.x < columns, "Feld doppelt belegt: %s" % [sorted])
				taken[cell] = true
		var rows := CardGrid.row_count(sorted, columns)
		for index in (rows - 2) * columns: # nur in den letzten beiden Zeilen darf etwas frei sein
			_check(taken.has(Vector2i(index % columns, index / columns)), "Lücke im Raster: %s" % [sorted])
		_check(rows <= CardGrid.row_count(spans, columns), "Umstellen macht es länger: %s" % [spans])
		# Mit genug normalen Karten bleibt keine Zeile überhängen
		if spans.count(1) >= 2 * columns:
			_check(rows == ceili(taken.size() / float(columns)), "Unnötige Zeile: %s" % [spans])
	var plain: Array[int] = [1, 2, 1, 1, 2, 1, 1, 1, 1]
	_check(CardGrid.arrange(plain, 3) == range(9), "Reihenfolge ohne Not geändert")
	var overhang: Array[int] = [1, 1, 1, 2]
	_check(CardGrid.arrange(overhang, 3) == [0, 1, 3, 2], "Überhängende Karte rückt nicht vor")


## Ist eine Karte zu hoch, werden alle Felder höher, auch nachträglich.
func _test_card_grid() -> void:
	var grid := CardGrid.new()
	add_child(grid)
	var cards: Array[Control] = []
	var spans: Array[int] = [1, 2, 1, 1, 1]
	for span in spans:
		var card := Control.new()
		card.custom_minimum_size = Vector2(100, 200)
		cards.append(card)
		grid.add_card(card, span == 2)
	for height: float in [200.0, 655.0]:
		cards[1].custom_minimum_size.y = height
		await _frames(3)
		_check_grid(cards, spans, grid.gap, "Raster mit %d" % height)
		_check(grid.get_combined_minimum_size().y == 2 * grid.cell_height() + grid.gap, "Höhe des Rasters falsch")
	_check(cards[0].size.y == 323.0, "Grundhöhe steigt nicht mit (%s)" % cards[0].size.y)
	grid.queue_free()


## So viele Mutationen und so lange Texte gibt es (noch) nicht: Das Raster muss trotzdem stimmen.
func _test_future_menu() -> void:
	var infos := MinigameRegistry.all_infos()
	var changed: Array = infos.slice(0, 5)
	var old := changed.map(func(info: MinigameInfo) -> Array: return info.mutations)
	var long := "Ein ziemlich langer Text, der sich über mehrere Zeilen der schmalen Karte zieht. ".repeat(2)
	for i in changed.size():
		var mutations: Array[MutationInfo] = []
		for number in i + 1:
			var mutation := MutationInfo.new()
			mutation.id = "test%d" % number
			mutation.title = "Testmutation %d" % number
			mutation.description = long
			mutations.append(mutation)
		changed[i].mutations = mutations
	var menu := ModeMenu.new()
	add_child(menu)
	await _frames(4)
	_check_menu_grid(menu, "Menü mit vielen Mutationen")
	_check(_inside(menu), "Menü mit vielen Mutationen passt nicht in 1280x720")
	menu.queue_free()
	await _frames(2)
	for i in changed.size():
		changed[i].mutations = old[i]


func _check_menu_grid(menu: ModeMenu, what: String) -> void:
	var cards: Array[Control] = []
	var spans: Array[int] = []
	for entry: Dictionary in menu._cards:
		cards.append(entry["card"])
		spans.append(1 if entry["info"].mutations.is_empty() else 2)
	_check_grid(cards, spans, ModeMenu.CARD_GAP, what)


## Doppelte Karte = 2 normale + Abstand, nichts überlappt, kein Inhalt ragt heraus.
func _check_grid(cards: Array[Control], spans: Array[int], gap: float, what: String) -> void:
	var normal := cards[spans.find(1)].size
	for i in cards.size():
		var card := cards[i]
		var wanted := normal.y if spans[i] == 1 else 2.0 * normal.y + gap
		_check(card.size.is_equal_approx(Vector2(normal.x, wanted)), "%s: Karte %d ist %s statt %s hoch" % [what, i, card.size, wanted])
		var needed := card.get_combined_minimum_size()
		_check(card.size.x >= needed.x and card.size.y >= needed.y, "%s: Karte %d ist zu klein" % [what, i])
		for j in i:
			_check(not card.get_rect().grow(gap - 0.1).intersects(cards[j].get_rect()), "%s: Karten %d und %d zu nah" % [what, i, j])
		_check(card.get_rect().position.x >= 0 and card.get_rect().end.x <= card.get_parent_area_size().x + 0.5
				and card.get_rect().end.y <= card.get_parent_area_size().y + 0.5, "%s: Karte %d ragt aus der Liste" % [what, i])
		for part: Control in card.find_children("*", "Control", true, false):
			if not part.is_visible_in_tree():
				continue
			_check(card.get_global_rect().grow(0.5).encloses(part.get_global_rect()), "%s: %s ragt aus Karte %d" % [what, part, i])
			if part is Label:
				_check((part as Label).get_visible_line_count() >= (part as Label).get_line_count(),
						"%s: Text abgeschnitten: %s" % [what, part.text])
				var font := part.get_theme_font("font")
				if part.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING:
					_check(font.get_string_size(part.text, HORIZONTAL_ALIGNMENT_LEFT, -1, part.get_theme_font_size("font_size")).x
							<= part.size.x, "%s: Text gekürzt: %s" % [what, part.text])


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
	GameManager.mode_settings = { "off": _all_but("tasten_duell"), "chances": { KEY: 100, KEY2: 0, OTHER: 0, LEFT_CLICK: 0 } }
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
	GameManager.mode_settings["chances"] = { KEY: 0, KEY2: 0, OTHER: 0, LEFT_CLICK: 0 }
	GameManager._start_round()
	_check(GameManager.phase == GameManager.Phase.INTRO and GameManager.mutation_id == "", "Ansage ohne Mutation")
	# Wer während der Ansage geht, hält die anderen im Spiel nicht auf
	GameManager.mode_settings["chances"] = { KEY: 100, KEY2: 0, OTHER: 0, LEFT_CLICK: 0 }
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


# --- Tasten-Duell mit Jede Taste ---------------------------------------------------

func _test_any_key() -> void:
	var game := _start_duell("jede_taste", [])
	_check(game._any_key and not game._random_keys and game._key_panel == null, "Jede Taste nicht eingerichtet")
	# Beliebige Tasten zählen, je genau einmal
	for physical: Key in [KEY_SPACE, KEY_Q, KEY_F, KEY_ENTER, KEY_5, KEY_SHIFT]:
		await _press_physical(physical)
	_check(game._counts[1] == 6 and game._my_count == 6, "beliebige Tasten zählen nicht: %d" % game._counts[1])
	# Echo (Gedrückthalten) zählt nicht, Loslassen auch nicht, Esc und Maus nicht
	var echo := InputEventKey.new()
	echo.physical_keycode = KEY_X
	echo.pressed = true
	echo.echo = true
	Input.parse_input_event(echo)
	var up := InputEventKey.new()
	up.physical_keycode = KEY_X
	up.pressed = false
	Input.parse_input_event(up)
	await _press_physical(KEY_ESCAPE)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	Input.parse_input_event(click)
	await _frames(2)
	_check(game._counts[1] == 6, "Echo, Loslassen, Esc oder Maus zählt: %d" % game._counts[1])
	_check(not game._counts_as_any_key(echo) and not game._counts_as_any_key(up) and not game._counts_as_any_key(click),
			"_counts_as_any_key lässt Falsches durch")
	# Der Server zählt das Paket genau einmal, auch ohne Zufallstasten-Schritte
	game._rpc_press()
	_check(game._counts[1] == 7, "Paket zählt nicht genau einmal")
	game._rpc_press_key(0, 0)
	_check(game._counts[1] == 7, "Zufallstasten-Paket zählt bei Jede Taste")
	game.free()

	# Ohne Mutation zählt nur die Leertaste
	game = _start_duell("", [])
	for physical: Key in [KEY_Q, KEY_F, KEY_ENTER]:
		await _press_physical(physical)
	_check(game._counts[1] == 0 and not game._any_key, "Normalmodus: andere Taste als Leertaste zählt")
	await _press_physical(KEY_SPACE)
	_check(game._counts[1] == 1, "Normalmodus: Leertaste zählt nicht")
	game.free()
	# Mit Zufallstasten zählt eine beliebige Taste nicht
	game = _start_duell("zufallstasten", [])
	await _press_physical(KEY_Q)
	_check(game._counts[1] == 0 and not game._any_key, "Zufallstasten: Q zählt")
	game.free()


# --- Tasten-Duell mit Linksklick ---------------------------------------------------

func _test_left_click() -> void:
	var game := _start_duell("linksklick", [])
	_check(game._left_click and not game._any_key and not game._random_keys and game._key_panel == null,
			"Linksklick nicht eingerichtet")
	# Jeder Linksklick zählt genau einmal (Loslassen nicht, Doppelklick als ein Druck)
	for i in 3:
		await _click(MOUSE_BUTTON_LEFT, false)
	await _click(MOUSE_BUTTON_LEFT, true)
	_check(game._counts[1] == 4 and game._my_count == 4, "Linksklick zählt nicht genau einmal: %d" % game._counts[1])
	# Leertaste, andere Tasten und andere Maustasten zählen nicht
	for physical: Key in [KEY_SPACE, KEY_Q, KEY_ENTER]:
		await _press_physical(physical)
	await _click(MOUSE_BUTTON_RIGHT, false)
	_check(game._counts[1] == 4, "Leertaste oder anderes zählt bei Linksklick: %d" % game._counts[1])
	_check(game._hud_label.text.begins_with("LINKSKLICK!"), "Hinweis nennt den Linksklick nicht: " + game._hud_label.text)
	# Im offenen Menü zählt der Klick nicht
	GameManager.local_menu_open = true
	await _click(MOUSE_BUTTON_LEFT, false)
	GameManager.local_menu_open = false
	_check(game._counts[1] == 4, "Klick im Menü zählt")
	# Server: dasselbe Paket wie sonst, mit derselben Ratengrenze
	game._rpc_press()
	_check(game._counts[1] == 5, "Paket zählt nicht genau einmal")
	game._rpc_press_key(0, 0)
	_check(game._counts[1] == 5, "Zufallstasten-Paket zählt bei Linksklick")
	game._time_left = game._duration # Die Grenze wächst mit der Spielzeit, und die hängt hier davon ab, wie voll der Rechner ist
	for i in 100:
		game._rpc_press()
	_check(game._counts[1] < 20, "Ratengrenze greift bei Linksklick nicht: %d" % game._counts[1])
	_check(game._hint_time > 0.0 and game._my_count == game._counts[1] and game._hud_label.text.contains("Autoklicker"),
			"Kein Hinweis „Zu schnell“: " + game._hud_label.text)
	# Paket mit Client-Zeit und Bilddauer (so schickt es der Client)
	game._hint_time = 0.0
	var before: int = game._counts[1]
	game._time_left = game._duration - 30.0
	game._guard.forget(1)
	game._rpc_press(Time.get_ticks_usec(), 6.9)
	_check(game._counts[1] == before + 1, "Paket mit Client-Zeit zählt nicht")
	game.free()

	# Ohne Mutation zählt der Linksklick nicht
	game = _start_duell("", [])
	await _click(MOUSE_BUTTON_LEFT, false)
	_check(game._counts[1] == 0 and not game._left_click, "Normalmodus: Linksklick zählt")
	game.free()


func _click(button: MouseButton, double: bool) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = pressed
		event.double_click = double and pressed
		event.position = Vector2(640, 360)
		event.global_position = event.position
		Input.parse_input_event(event)
	await _frames(2)


func _press_physical(physical: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = physical
		event.keycode = physical
		event.pressed = pressed
		Input.parse_input_event(event)
	await _frames(2)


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
