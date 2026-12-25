extends Node
## Test der Hilfen im Spiel (minigames/shared/game_help.gd) ohne Fenster:
##   godot --headless --path . res://tools/hilfen_test.tscn
## Prüft die vier Bausteine (Startmeldung bzw. Karte beim ersten Mal, Hinweiszeile, Erklären beim
## ersten Auftreten, Wegweiser mit Randpfeil, Rückmeldung), dass „schon gesehen“ ohne Bildschirm nicht
## in eine Datei geschrieben wird, dass alles auf 1280×720 passt, und dass die Hinweistexte der Modi
## zu ihren Regeln passen (Wertung, Preisgrenzen, nächster Schritt in der Küche).
## Endet mit 0 (alles gut) oder 1.

const GameHelp := preload("res://minigames/shared/game_help.gd")
const KuecheScene := preload("res://minigames/mongo_kueche/mongo_kueche.tscn")
const KuecheRules := preload("res://minigames/mongo_kueche/kueche_rules.gd")
const StichfestScript := preload("res://minigames/stichfest/stichfest.gd")
const CardDeck := preload("res://minigames/stichfest/card_deck.gd")
const ImbissScript := preload("res://minigames/mongo_imbiss/mongo_imbiss.gd")
const ImbissRules := preload("res://minigames/mongo_imbiss/imbiss_rules.gd")

const STORE := "user://hilfen_test.cfg"

var _failed := 0
var _checks := 0


func _ready() -> void:
	get_window().size = Vector2i(1280, 720) # wie im Spiel (ohne Bildschirm sonst 1280×1280)
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameHelp.store_path = STORE
	GameHelp.forget_all()
	await _frames(1)
	await _test_store()
	await _test_intro()
	await _test_step_and_notes()
	await _test_markers()
	await _test_pointer()
	await _test_layout()
	await _test_quiet()
	_test_mode_texts()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _make(mode_id := "testmodus") -> CanvasLayer:
	var host := Node3D.new()
	add_child(host)
	return GameHelp.make(host, mode_id)


func _drop(help: CanvasLayer) -> void:
	help.get_parent().free()


## Spult die Hilfe um seconds vor (in kleinen Schritten, wie Bilder).
func _advance(help: CanvasLayer, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		help._process(0.05)
		t += 0.05


# --- „Schon gesehen“ ----------------------------------------------------------------------

func _test_store() -> void:
	_check(GameHelp.is_new("a"), "unbekannter Modus gilt als gesehen")
	GameHelp.mark_seen("a")
	_check(not GameHelp.is_new("a") and GameHelp.is_new("b"), "gesehen falsch gemerkt")
	_check(not FileAccess.file_exists(STORE), "ohne Bildschirm in die Datei geschrieben")
	GameHelp.forget_all()
	_check(GameHelp.is_new("a"), "vergessen klappt nicht")


# --- 1. Startmeldung und Karte beim ersten Mal -----------------------------------------------

func _test_intro() -> void:
	var help := _make()
	await _frames(1)
	var first: bool = help.intro("Ziel {primary}", "Team Gold", Color.GOLD, ["Eins", "Zwei {interact}", "Drei"])
	_check(first and help.is_card_open() and not help.is_goal_open(), "keine Karte beim ersten Mal")
	_check(not GameHelp.is_new("testmodus"), "Karte nicht gemerkt")
	_check(not help._card_title.text.contains("{") and not help._card_steps[1].text.contains("{"), "Platzhalter in der Karte")
	_check(help._card_steps[0].text.begins_with("1.") and help._card_steps[2].visible, "Schritte fehlen")
	_check(help._card_team.text == "Team Gold" and help._card_team.visible, "Team fehlt auf der Karte")
	# Taste schließt erst nach der Mindestzeit
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_SPACE
	help._input(key)
	_check(help._card_left > GameHelp.FADE, "Karte sofort weggeklickt")
	_advance(help, GameHelp.CARD_MIN_TIME + 0.1)
	help._input(key)
	_advance(help, GameHelp.FADE + 0.1)
	_check(not help.is_card_open(), "Taste schließt die Karte nicht")
	# Von selbst zu
	help.show_card("Ziel", "", Color.WHITE, ["Eins"])
	_advance(help, GameHelp.CARD_TIME + 0.2)
	_check(not help.is_card_open(), "Karte bleibt stehen")
	_drop(help)
	# Zweites Mal: nur die Startmeldung, die von selbst verschwindet
	help = _make()
	await _frames(1)
	first = help.intro("Ziel", "Rolle", Color.RED, ["Eins"])
	_check(not first and help.is_goal_open() and not help.is_card_open(), "zweites Mal wieder Karte")
	_check(help._team_label.visible and help._team_label.text == "Rolle", "Rolle fehlt in der Startmeldung")
	_advance(help, GameHelp.GOAL_TIME + 0.2)
	_check(not help.is_goal_open(), "Startmeldung bleibt stehen")
	_drop(help)
	# Ohne Schritte (Zuschauer): nie Karte und nichts gemerkt
	help = _make("zuschauermodus")
	await _frames(1)
	help.intro("Ziel")
	_check(help.is_goal_open() and not help.is_card_open() and GameHelp.is_new("zuschauermodus"), "Zuschauer bekommt Karte")
	_check(not help._team_label.visible, "leere Teamzeile sichtbar")
	_drop(help)


# --- 2. und 3. Hinweiszeile und Erklärungen -----------------------------------------------------

func _test_step_and_notes() -> void:
	var help := _make("schritte")
	await _frames(1)
	help.step("{interact}: nehmen")
	_check(help._step_panel.visible and help.step_text() != "" and not help.step_text().contains("{"), "Hinweiszeile fehlt")
	help.step("")
	_check(not help._step_panel.visible, "Hinweiszeile geht nicht aus")
	# Unter der Karte wartet die Zeile, danach erscheint sie
	help.intro("Ziel", "", Color.WHITE, ["Eins"])
	help.step("Danach")
	_check(not help._step_panel.visible and help.step_text() == "Danach", "Hinweiszeile liegt über der Karte")
	_advance(help, GameHelp.CARD_TIME + 0.2)
	_check(help._step_panel.visible, "Hinweiszeile kommt nach der Karte nicht")
	_check(help.elapsed > GameHelp.CARD_TIME, "Zeit seit dem Start läuft nicht")
	# Erklärungen: je Schlüssel einmal, weitere warten
	_check(help.explain_once("a", "Erste {jump}"), "Erklärung nicht gezeigt")
	_check(not help.explain_once("a", "Erste nochmal"), "Erklärung doppelt")
	_check(help.note_text() == Keybinds.fill("Erste {jump}"), "falscher Text: " + help.note_text())
	_check(help.explain_once("b", "Zweite"), "zweite Erklärung verworfen")
	_check(help.note_text().begins_with("Erste"), "zweite drängelt sich vor")
	_advance(help, GameHelp.NOTE_TIME + 0.2)
	_check(help.note_text() == "Zweite", "zweite Erklärung kommt nicht: " + help.note_text())
	_advance(help, GameHelp.NOTE_TIME + 0.2)
	_check(help.note_text() == "" and help.was_explained("b"), "Erklärung bleibt stehen")
	# Alles aus
	help.explain_once("c", "Dritte")
	help.clear()
	_check(help.note_text() == "" and not help._step_panel.visible and not help.is_goal_open(), "clear lässt etwas stehen")
	_drop(help)


# --- 4. Wegweiser und Rückmeldung ------------------------------------------------------------

func _test_markers() -> void:
	var help := _make("wegweiser")
	var world: Node3D = help.get_parent()
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(0, 2, 10)
	camera.make_current()
	var near := Node3D.new()
	world.add_child(near)
	var behind := Node3D.new()
	world.add_child(behind)
	behind.position = Vector3(0, 0, 40) # hinter der Kamera (sie schaut nach -Z)
	await _frames(1)
	help.add_marker(near, "Ziel ▼", Color.GREEN)
	help.add_marker(near, "doppelt", Color.GREEN)
	help.add_marker(behind, "Truhe", Color.GOLD, 3.0)
	_check(help.marker_count() == 2, "Wegweiser doppelt angelegt: %d" % help.marker_count())
	var label: Label3D = near.get_child(0) if near.get_child_count() > 0 else null
	_check(label != null and label.no_depth_test and label.billboard == BaseMaterial3D.BILLBOARD_ENABLED, "Schild fehlt oder verdeckt")
	await _frames(2)
	var near_edge: Label = help._markers[0]["edge"]
	var far_edge: Label = help._markers[1]["edge"]
	_check(not near_edge.visible, "Randpfeil, obwohl das Ziel zu sehen ist")
	_check(far_edge.visible and far_edge.text.contains("Truhe"), "kein Randpfeil für ein Ziel hinter der Kamera")
	_check(Rect2(Vector2.ZERO, Vector2(1280, 720)).encloses(far_edge.get_global_rect()), "Randpfeil außerhalb: %s" % far_edge.get_global_rect())
	_check(far_edge.text.begins_with("▼") or far_edge.text.begins_with("▲") or far_edge.text.begins_with("◀") or far_edge.text.ends_with("▶"),
			"Randpfeil ohne Richtung: " + far_edge.text)
	help.remove_marker(near)
	_check(help.marker_count() == 1 and not help.has_marker(near), "Wegweiser lässt sich nicht entfernen")
	behind.free()
	await _frames(2)
	_check(help.marker_count() == 0, "Wegweiser bleibt nach dem Ziel")
	help.float_text(near, "+5 T", Color.YELLOW)
	var floats := near.get_children().filter(func(n: Node) -> bool: return n is Label3D and n.text == "+5 T")
	_check(floats.size() == 1, "keine Rückmeldung über dem Ziel")
	_drop(help)


# --- 5. Zeiger -----------------------------------------------------------------------------------

func _test_pointer() -> void:
	var help := _make("zeiger")
	await _frames(1)
	var button := Button.new()
	button.position = Vector2(300, 400)
	button.size = Vector2(100, 40)
	help.add_child(button)
	_check(not help.is_pointing(), "Zeiger ohne Auftrag")
	help.point_at(button, "{interact}", Vector2(50, 50))
	_check(help.is_pointing() and help.pointed_at() == Vector2(350, 400), "Zeiger zeigt nicht auf den Knopf: %s" % help.pointed_at())
	await _frames(2)
	button.visible = false
	help.point_at(button)
	_check(not help.is_pointing(), "Zeiger auf einem unsichtbaren Knopf")
	help.point(Vector2(10, 10))
	help.clear()
	_check(not help.is_pointing(), "clear lässt den Zeiger stehen")
	_drop(help)


# --- Passt alles auf den Bildschirm? ---------------------------------------------------------

func _test_layout() -> void:
	var help := _make("layout")
	await _frames(1)
	var long := "Ein ziemlich langer Satz, der in der Karte umbrechen muss, damit er nicht über den Rand ragt, auch mit {primary} und {interact}."
	for center: float in [0.36, 0.42, 0.56]:
		help.intro_center = center
		help.show_card(long, long, Color.WHITE, [long, long, long])
		await _frames(3)
		_check_inside(help, "Karte bei %.2f" % center)
		help.clear()
		help.show_goal(long, long)
		await _frames(3)
		_check_inside(help, "Startmeldung bei %.2f" % center)
	help.clear()
	help.step("Genau getroffen: 10 + 5 je Stich  ·  daneben: −5 je Stich  ·  Ansage 0: ±10 je Karte")
	help.explain_once("lang", long)
	await _frames(1)
	_check_inside(help, "Hinweiszeile und Erklärung")
	_drop(help)


func _check_inside(help: CanvasLayer, what: String) -> void:
	var screen := Rect2(Vector2.ZERO, Vector2(1280, 720)).grow(6.0)
	for node: Control in help.find_children("*", "Control", true, false):
		if node is Label and node.is_visible_in_tree() and node.text != "":
			_check(screen.encloses(node.get_global_rect()), "%s ragt hinaus: „%s“ %s" % [what, node.text.left(30), node.get_global_rect()])


## Auf dem dedizierten Server baut die Hilfe nichts und alle Aufrufe gehen gut.
func _test_quiet() -> void:
	NetworkManager.mode = NetworkManager.Mode.SERVER
	var help := _make("server")
	await _frames(1)
	_check(help.get_child_count() == 0, "Server baut Anzeigen")
	help.intro("Ziel", "Team", Color.WHITE, ["Eins"])
	help.step("x")
	help.explain_once("x", "y")
	help.add_marker(help.get_parent(), "z", Color.WHITE)
	help.float_text(help.get_parent(), "+1", Color.WHITE)
	help.point(Vector2.ZERO, "z")
	help.point_off()
	help.clear()
	_check(GameHelp.is_new("server") and help.marker_count() == 0, "Server merkt sich etwas")
	_drop(help)
	NetworkManager.mode = NetworkManager.Mode.HOST


# --- Texte der Modi passen zu den Regeln ----------------------------------------------------------

func _test_mode_texts() -> void:
	# Stichfest: Wertung in der Hinweiszeile
	_check(CardDeck.calculate_score(2, 2, 4) == 10 + 5 * 2, "Stichfest: „10 + 5 je Stich“ stimmt nicht")
	_check(CardDeck.calculate_score(2, 4, 4) == -5 * 2, "Stichfest: „−5 je Stich“ stimmt nicht")
	_check(CardDeck.calculate_score(0, 0, 3) == 30 and CardDeck.calculate_score(0, 1, 3) == -30, "Stichfest: „Ansage 0: ±10 je Karte“ stimmt nicht")
	_check(StichfestScript.SCORING_TEXT.contains("10 + 5 je Stich"), "Stichfest: Wertung fehlt")
	_check(ImbissScript.SERVE_HINT.contains("grün") and ImbissRules.tip_for(1.0) == ImbissRules.TIP_GREEN, "Imbiss: Hinweis „grün = Trinkgeld“")
	# Küche: nächster Schritt passend zur Hand
	var kueche: Node = KuecheScene.instantiate()
	var cases := {
		"": "Kiste",
		"tomate:r": "Brett",
		"fleisch:r": "Herd",
		"fleisch:v": "Müll",
		"brot:r": "Teller",
		"salat:g": "Teller",
		KuecheRules.PLATE: "Leerer Teller",
		KuecheRules.make_plate(["salat:g", "tomate:g"]): "Ausgabe",
		KuecheRules.make_plate(["brot:r"]): "Noch nicht fertig",
	}
	for hand: String in cases:
		var text: String = kueche._next_step(hand)
		_check(text.contains(cases[hand]), "Küche: Hand „%s“ → „%s“" % [hand, text])
	kueche.free()
