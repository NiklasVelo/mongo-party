extends "res://tools/team_varianten_test.gd"
## Test: Große Texte liegen nie aufeinander. Startmeldung, Erklärungen und Meldungen der Mitte in Mongo Royale und Leck im
## U-Boot, auf Deutsch und Englisch, in mehreren Fensterformaten und mit vertauschter Reihenfolge.
##   godot --headless --path . res://tools/hinweistexte_test.tscn
## Endet mit 0 (alles gut) oder 1.

const GameHelp := preload("res://minigames/shared/game_help.gd")
const BrRules := preload("res://minigames/battle_royale/br_rules.gd")

## 16:9, 4:3 und 21:9 als logische Fläche (nie kleiner als 1280 × 720, kleine Fenster werden nur verkleinert)
const CANVASES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1280, 960), Vector2i(1720, 720)]
const LONG := "Ein ziemlich langer Satz, der umbrechen muss, damit man auch die zweite und die dritte Zeile sieht, und noch ein paar Wörter mehr."


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	PartyTheme.install()
	get_tree().node_added.connect(PartyTheme.on_node_added)
	var main := Node.new()
	main.name = "Main"
	var world := Node3D.new()
	world.name = "World"
	main.add_child(world)
	get_tree().root.add_child.call_deferred(main)
	await _frames(2)
	GameManager.set_process(false)
	load(MinigameRegistry.get_info("battle_royale").scene_path)
	load(MinigameRegistry.get_info("uboot_flut").scene_path)
	await _test_waiting()
	for language: String in ["de", "en"]:
		Languages.apply(language)
		await _test_royale(language)
		await _test_flood(language, [0, 0, 0, 1, 1])
		await _test_flood(language, [])
		await _test_flood(language, [0, 0, 1, 1], true)
	Languages.apply(Languages.ORIGINAL)
	_check(_done == 9, "nur %d von 9 Teilen liefen durch" % _done)
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


# --- Hilfe-Schicht allein --------------------------------------------------------------------------------

## Erst Startmeldung, dann Mitteilung und umgekehrt: nie beides an einer Stelle, und keine geht verloren.
func _test_waiting() -> void:
	for canvas in CANVASES:
		get_window().size = canvas
		await _frames(2)
		for note_first: bool in [false, true]:
			var help := GameHelp.make(self, "hinweise")
			help.intro_center = 0.22
			help.note_top = 0.14
			await _frames(1)
			if note_first:
				help.explain_once("a", LONG)
			help.show_goal(LONG, "Team", Color.WHITE, 2.0)
			help.explain_once("a", LONG)
			help.explain_once("b", "Zweite")
			await _frames(2)
			_check(help.is_goal_open() and help.note_text() == "", "Mitteilung liegt auf der Startmeldung (%s)" % canvas)
			_run(help, 2.2)
			_check(not help.is_goal_open() and help.note_text() == LONG, "Mitteilung kommt danach nicht: „%s“" % help.note_text())
			_run(help, GameHelp.NOTE_TIME + 0.2)
			_check(help.note_text() == "Zweite", "Die zweite Mitteilung ging verloren")
			help.show_card("Ziel", "", Color.WHITE, ["Eins"])
			_check(help.note_text() == "", "Mitteilung liegt auf der Karte")
			_run(help, GameHelp.CARD_TIME + 0.2)
			_check(help.note_text() == "Zweite", "Mitteilung kommt nach der Karte nicht")
			help.free()
	# Wer Platz für beides hat, muss nicht warten
	var both := GameHelp.make(self, "hinweise")
	both.intro_center = 0.5
	both.note_top = 0.1
	await _frames(1)
	both.show_goal("Ziel")
	both.explain_once("a", "Kurz")
	_check(both.is_goal_open() and both.note_text() == "Kurz", "Mitteilung wartet ohne Grund")
	both.free()
	_done += 1


func _run(help: CanvasLayer, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		help._process(0.05)
		t += 0.05


# --- Mongo Royale ----------------------------------------------------------------------------------------

func _test_royale(language: String) -> void:
	GameHelp.forget_all()
	await _begin("battle_royale", [], 4)
	var help: CanvasLayer = _game._help
	for canvas in CANVASES:
		get_window().size = canvas
		await _frames(2)
		var what := "Royale %s %s" % [language, canvas]
		# Gleich beim Start eine Waffe in der Hand: Die Farben werden erst nach dem Ziel erklärt
		help.clear()
		help._explained.clear()
		GameHelp.forget_all()
		help.show_goal("Wer als Letzter steht, gewinnt!", "", Color.WHITE, 3.5)
		_game._combat.own_slots[1] = BrRules.make_item("rifle", 2)
		_game._combat.own_selected = 1
		_game._guide._explain()
		_apart(what + ", Start")
		_check(help.is_goal_open(), what + ": Ziel fehlt")
		_run(help, 3.6)
		_check(help.note_text() == Loc.t("Je seltener, desto stärker: grau, grün, blau, lila, gold."), what + ": Farben nicht erklärt: „%s“" % help.note_text())
		# Lootdrop: Meldung, Erklärung und die große Karte zugleich
		for text: String in ["Je seltener, desto stärker: grau, grün, blau, lila, gold.", "Unter der Rauchsäule liegt eine Kiste mit einer lila oder goldenen Waffe."]:
			for big: bool in [false, true]:
				_game._minimap.big = big
				_game._place_map()
				help._show_note(text, 5.0)
				for center: String in [Loc.t("Lootdrop im Anflug!"), Loc.t("%s liegt am Boden – hilf auf!") % "Alexandra-Marie W"]:
					_game._show_center(center, 0.0)
					_game._center_label.scale = Vector2.ONE
					await _frames(2)
					_apart("%s, „%s“, Karte %s" % [what, text.left(20), "groß" if big else "klein"], [_game._minimap, _game._status])
					_check(Rect2(Vector2.ZERO, Vector2(canvas)).encloses(_text_rect(_game._center_label)), what + ": Meldung ragt hinaus")
		_game._center_label.text = ""
		_game._minimap.big = false
		_game._place_map()
	await _end()
	_done += 1


# --- Leck im U-Boot --------------------------------------------------------------------------------------

func _test_flood(language: String, picks: Array, watching := false) -> void:
	await _begin("uboot_flut", picks, 4)
	var help: CanvasLayer = _game._help
	help.clear() # ohne Bildschirm gibt es keinen Probealarm, sondern die Karte
	for canvas in CANVASES:
		get_window().size = canvas
		await _frames(2)
		var what := "U-Boot %s %s %s" % [language, "zuschauen" if watching else "Team" if picks else "solo", canvas]
		var team := tr(Teams.team_name(0)) if picks else ""
		help.show_goal(_game.GOAL, team)
		_game._begin_round()
		_game._update_hud()
		if watching:
			_game.show_spectating(2)
		await _frames(2)
		_check(help.is_goal_open() and help._goal_plate.visible, what + ": Startmeldung ohne Tafel")
		_check(help._goal_plate.get_global_rect().encloses(_text_rect(help._goal_label)), what + ": Tafel zu klein")
		_apart(what + ", Countdown", [_game._heads, help._goal_plate])
		if watching:
			_game.show_spectating(2)
			_check(not _text_rect(_game._countdown_label).intersects(_game._spectate_banner._panel.get_global_rect()), what + ": „Du schaust zu“ auf dem Countdown")
			_check(not help._goal_plate.get_global_rect().intersects(_game._spectate_banner._panel.get_global_rect()), what + ": Startmeldung auf „Du schaust zu“")
		# Luken zu, während sie noch steht (kommt nur, wenn ein Rechner sehr lange hängt)
		_game._on_flood(_game._pressures.map(func(pressure: Array) -> Array: return [[1, 2], pressure]))
		_game._update_hud()
		await _frames(2)
		_check(not help.is_goal_open() and not help._goal_plate.visible and _game._center_label.text != "", what + ": Startmeldung bleibt bei der Flut stehen")
		_apart(what + ", Flut")
	await _end()
	_done += 1


# --- Vergleich -------------------------------------------------------------------------------------------

## Alle sichtbaren Beschriftungen des Minispiels (und more) paarweise: Keine liegt auf einer anderen.
func _apart(what: String, more: Array = []) -> void:
	var rects: Array = []
	for label: Label in _game.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text.strip_edges() != "" and label.modulate.a > 0.05:
			rects.append([label.text, _text_rect(label)])
	for control: Control in more:
		if control is Panel:
			continue
		rects.append([control.name, control.get_global_rect()])
	for i in rects.size():
		for k in i:
			_check(not (rects[i][1] as Rect2).grow(-2.0).intersects(rects[k][1]), "%s: „%s“ %s liegt auf „%s“ %s" % [what, rects[i][0], rects[i][1], rects[k][0], rects[k][1]])
	_check(rects.size() > 1, what + ": nichts zu vergleichen")


## So groß wie die Schrift, nicht wie ihr Platz.
func _text_rect(label: Label) -> Rect2:
	var rect := label.get_global_rect()
	var font_size := label.get_theme_font_size("font_size")
	var width := rect.size.x if label.autowrap_mode != TextServer.AUTOWRAP_OFF else -1.0
	var size := label.get_theme_font("font").get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size)
	var at := rect.position
	at.x += [0.0, 0.5, 1.0, 0.0][label.horizontal_alignment] * (rect.size.x - size.x)
	at.y += [0.0, 0.5, 1.0, 0.0][label.vertical_alignment] * (rect.size.y - size.y)
	return Rect2(at, size)
