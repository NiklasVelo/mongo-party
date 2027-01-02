extends CanvasLayer
## Hilfen im Spiel: eine eigene Schicht über dem HUD eines Minispiels, damit man einen Modus beim
## ersten Spielen sofort versteht (Konzept: docs/konzept-verstaendlichkeit.md, Variante A). Sie
## ändert keine Spielregeln und schickt nichts übers Netz; was sie anzeigt, entscheidet das
## Minispiel. Fünf Bausteine:
##
## 1. Startmeldung (intro): Ziel und Team bzw. Rolle groß in der Mitte. Hat der Spieler den Modus auf
##    diesem Rechner noch nie gespielt, wird daraus eine Karte „So geht's“ mit bis zu drei
##    Schritten (Erklärung beim ersten Mal, lokal gemerkt in user://hilfen.cfg).
## 2. Hinweiszeile (step): eine kurze Zeile unten mit dem nächsten Schritt, passend zur Lage.
## 3. Erklären, wenn es zuschlägt (explain_once): eine Mitteilung, sobald eine Regel zum ersten Mal
##    wirkt, einmal pro Runde.
## 4. Wegweiser (add_marker): Schild über einem Ziel in der Welt (durch Wände sichtbar), am
##    Bildschirmrand ein Pfeil, wenn das Ziel außer Sicht ist. Dazu Rückmeldung auf die eigene
##    Handlung (float_text, z. B. „+5 T“ über der eigenen Bude).
## 5. Zeiger (point): hüpfender Pfeil auf einen Knopf oder eine Stelle im Bild, wahlweise mit einer Punktelinie dorthin.
##
## Führung für Neulinge: Schritte, die der Spieler auf diesem Rechner noch nie getan hat, fragt das Minispiel mit
## is_new("mein_spiel_schritt") ab, zeigt so lange Wegweiser, Hinweiszeile oder Zeiger und ruft mark_seen(…), sobald er getan ist.
##
## Einbinden (Beispiel in minigames/mongo_kueche/):
##   const GameHelp := preload("res://minigames/shared/game_help.gd")
##   _help = GameHelp.make(self, "mongo_kueche")   # in setup()
##   _help.intro("Ziel", "Team", farbe, ["Schritt 1", "Schritt 2"])   # in start(), nicht in setup()
## Auf dem dedizierten Server baut die Schicht nichts auf; alle Aufrufe sind dort folgenlos.
## Ohne Bildschirm (Tests) merkt sie sich Gesehenes nur im Speicher. Testbots (--bot) kennen alles.

const CmdLine := preload("res://core/cmdline.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const CARD_FOOT := "Klick oder Taste: weiter" # loc
const SELF_PATH := "res://minigames/shared/game_help.gd"

## So lange steht die Startmeldung bzw. höchstens die Karte beim ersten Mal.
const GOAL_TIME := 4.5
const CARD_TIME := 12.0
## Die Karte schließt ein Klick oder eine Taste, aber erst nach so vielen Sekunden (nicht aus Versehen).
const CARD_MIN_TIME := 1.5
const NOTE_TIME := 4.0
## So lange steht eine verdrängte Mitteilung beim zweiten Mal mindestens, und so viel Luft bleibt zur Startmeldung.
const NOTE_AGAIN := 2.5
const NOTE_GAP := 6.0
const FADE := 0.35
const GOLD := Color(1, 0.85, 0.35)
const NOTE_COLOR := Color(1, 0.72, 0.35)
const SCREEN := Vector2(1280, 720)
const EDGE_MARGIN := 46.0

## Datei für „schon gesehen“ (pro Rechner). Tests setzen einen eigenen Pfad oder nutzen den Speicher.
static var store_path := "user://hilfen.cfg"
static var _seen: Dictionary = {}
static var _loaded := false

var mode_id := ""
## Sekunden seit start() (bzw. seit intro()).
var elapsed := 0.0
## Abstand der Hinweiszeile vom unteren Rand (Mitte der Zeile), je Spiel einstellbar.
var step_bottom := 118.0
## So breit ist rechts eine Tafel, unter die keine Pfeile zu Zielen außer Sicht rutschen sollen.
var edge_right := 0.0
## Höhe (Anteil von oben) der Mitte der Startmeldung und der Karte; 0.5 = Bildschirmmitte.
var intro_center := 0.42
## Höhe (Anteil von oben) der Oberkante der Erklärungen (explain_once).
var note_top := 0.24
## Breite der Erklärungen; schmaler, wenn rechts oder links eine Tafel steht.
var note_width := 900.0
## Breite der Startmeldung, ebenso.
var goal_width := 1000.0
## Höhe der Mitte nur der Startmeldung, wenn sie woanders stehen soll als die Karte (-1 = intro_center).
var goal_center := -1.0
## Startmeldung auf einer dunklen Tafel: für Modi, in denen dahinter Namen oder Schilder aus der Welt stehen.
var goal_plate := false

var _quiet := false
var _running := false
var _root: Control
var _goal_box: VBoxContainer
var _goal_plate: Panel
var _goal_label: Label
var _team_label: Label
var _goal_left := 0.0
var _card: PanelContainer
var _card_title: Label
var _card_team: Label
var _card_steps: Array[Label] = []
var _card_bar: ProgressBar
var _card_left := 0.0
var _card_time := CARD_TIME
var _card_shown := 0.0
var _step_panel: PanelContainer
var _step_label: Label
var _note_label: Label
var _note_left := 0.0
var _notes: Array = [] # wartende Mitteilungen [Text, Sekunden]
var _explained: Dictionary = {}
## Gezeigte Texte mit ihren Platzhaltern, für refill_keys()
var _goal_text := ""
var _card_texts: Array = [] # Ziel, dann die Schritte
var _step_source := ""
var _note_text := ""
var _card_foot: Label
var _pointer: Pointer
var _markers: Array = [] # { "target": Node3D, "label": Label3D, "edge": Label, "text": String, "height": float }


## Hilfe-Schicht für ein Minispiel anlegen und unter ihm einhängen.
static func make(game: Node, p_mode_id: String) -> CanvasLayer:
	var help: CanvasLayer = load(SELF_PATH).new()
	help.mode_id = p_mode_id
	help.name = "GameHelp"
	game.add_child(help)
	return help


# --- Gemerkt: was dieser Spieler schon kennt --------------------------------------------------

## Kennt der Spieler das noch nicht? (z. B. den Modus "mongo_kueche"; Testbots kennen alles)
static func is_new(key: String) -> bool:
	if CmdLine.has_flag("bot"):
		return false
	_load_store()
	return not _seen.has(key)


static func mark_seen(key: String) -> void:
	_load_store()
	if _seen.has(key):
		return
	_seen[key] = true
	if not _persistent():
		return
	var file := ConfigFile.new()
	for seen_key: String in _seen:
		file.set_value("gesehen", seen_key, true)
	file.save(store_path)


## Alles vergessen (nur im Speicher, z. B. für Tests).
static func forget_all() -> void:
	_seen.clear()
	_loaded = true


static func _load_store() -> void:
	if _loaded:
		return
	_loaded = true
	if not _persistent():
		return
	var file := ConfigFile.new()
	if file.load(store_path) == OK and file.has_section("gesehen"):
		for key in file.get_section_keys("gesehen"):
			_seen[key] = true


## Ohne Bildschirm (Tests, Server) wird nichts in die Datei geschrieben: Ein Testlauf auf dem
## eigenen Rechner soll einem nicht die Erklärungen wegnehmen.
static func _persistent() -> bool:
	return DisplayServer.get_name() != "headless"


# --- Lebenszyklus ------------------------------------------------------------------------------

func _ready() -> void:
	layer = 4 # über dem HUD der Minispiele, unter „Du schaust zu“ und den Screens
	_quiet = NetworkManager.is_dedicated_server()
	if not _quiet:
		_build()


func _process(delta: float) -> void:
	if _quiet:
		return
	if _running:
		elapsed += delta
	# Erst nach dem Umbruch kennen die Container ihre Höhe: jedes Bild neu mittig setzen
	if _goal_box.visible:
		_place_intro(_goal_box, _goal_height())
		_place_plate()
	if _card.visible:
		_place_intro(_card, intro_center)
	if _goal_left > 0.0:
		_goal_left -= delta
		_goal_box.modulate.a = clampf(_goal_left / FADE, 0.0, 1.0)
		_goal_box.visible = _goal_left > 0.0
		_goal_plate.modulate.a = _goal_box.modulate.a
		_goal_plate.visible = goal_plate and _goal_box.visible
	if _card_left > 0.0:
		_card_left -= delta
		_card_shown += delta
		_card_bar.value = maxf(0.0, _card_left) / _card_time * 100.0
		_card.modulate.a = clampf(_card_left / FADE, 0.0, 1.0)
		_card.visible = _card_left > 0.0
		# Die Karte sagt mehr als die Hinweiszeile; die kommt danach
		_step_panel.visible = not _card.visible and _step_label.text != ""
	if _note_left > 0.0:
		_note_left -= delta
		_note_label.modulate.a = clampf(_note_left / FADE, 0.0, 1.0)
		if _note_left <= 0.0:
			_note_label.visible = false
		else:
			_place_note() # die Breite darf sich ändern, während sie steht
	if _note_left <= 0.0 and not _notes.is_empty() and not _intro_covers(_notes[0][0]):
		var next: Array = _notes.pop_front()
		_show_note(next[0], next[1])
	_update_markers()


## Klick oder Taste schließt die Karte (das Ereignis geht trotzdem ans Spiel weiter).
func _input(event: InputEvent) -> void:
	if _quiet or _card_left <= FADE or _card_shown < CARD_MIN_TIME or MenuPad.skips(event):
		return
	var pressed := (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton) \
			and event.is_pressed() and not event.is_echo()
	if pressed:
		_card_left = FADE


# --- 1. Startmeldung und Erklärung beim ersten Mal -----------------------------------------------

## Beim Start des Spiels (in start(), nicht in setup(): sonst läuft sie hinter dem Ladescreen ab).
## goal: Ziel in einem Satz. team: eigenes Team bzw. Rolle ("" = keins), in team_color.
## steps: bis zu drei Schritte für die Karte beim ersten Mal. Gibt true zurück, wenn die Karte kam.
func intro(goal: String, team := "", team_color := Color.WHITE, steps: Array = []) -> bool:
	_running = true
	if _quiet:
		return false
	var first := not steps.is_empty() and is_new(mode_id)
	if first:
		mark_seen(mode_id)
		show_card(goal, team, team_color, steps)
	else:
		show_goal(goal, team, team_color)
	return first


## Wie intro(), aber ohne die Karte (z. B. für eine Rolle, die mitten im Spiel wechselt).
func show_goal(goal: String, team := "", team_color := Color.WHITE, seconds := GOAL_TIME) -> void:
	if _quiet:
		return
	_goal_text = goal
	_goal_label.text = _filled(goal)
	_team_label.text = team
	_team_label.visible = team != ""
	_team_label.add_theme_color_override("font_color", team_color.lightened(0.25))
	_goal_left = seconds
	for part: Control in [_goal_box, _goal_label, _team_label]:
		part.custom_minimum_size.x = goal_width
	_goal_box.visible = true
	_goal_box.modulate.a = 1.0
	_goal_box.reset_size()
	_place_intro(_goal_box, _goal_height())
	_goal_plate.modulate.a = 1.0
	_goal_plate.visible = goal_plate
	_place_plate()
	_hold_note()


## Startmeldung vorzeitig weg, z. B. wenn das Minispiel an ihrer Stelle etwas Wichtigeres sagt.
func end_goal() -> void:
	_goal_left = 0.0
	if _quiet:
		return
	_goal_box.visible = false
	_goal_plate.visible = false


## Karte „So geht's“ mit Ziel, Team und Schritten.
func show_card(goal: String, team: String, team_color: Color, steps: Array, seconds := CARD_TIME) -> void:
	if _quiet:
		return
	end_goal()
	_card_texts = [goal] + steps
	_card_foot.text = _filled(CARD_FOOT)
	_card_title.text = _filled(goal)
	_card_team.text = team
	_card_team.visible = team != ""
	_card_team.add_theme_color_override("font_color", team_color.lightened(0.25))
	for i in _card_steps.size():
		var on := i < steps.size()
		_card_steps[i].visible = on
		_card_steps[i].text = "%d.  %s" % [i + 1, _filled(str(steps[i]))] if on else ""
	_card_left = seconds
	_card_time = seconds
	_card_shown = 0.0
	_card.visible = true
	_card.modulate.a = 1.0
	_card.reset_size()
	_place_intro(_card, intro_center)
	_hold_note()


func is_card_open() -> bool:
	return _card != null and _card.visible


func is_goal_open() -> bool:
	return _goal_box != null and _goal_box.visible


# --- 2. Hinweiszeile -----------------------------------------------------------------------------

## Nächster Schritt unten ("" = Zeile aus). Darf jedes Bild aufgerufen werden.
func step(text: String) -> void:
	if _quiet:
		return
	_step_source = text
	var filled := _filled(text) if text != "" else ""
	if filled == _step_label.text:
		return
	_step_label.text = filled
	_step_panel.visible = filled != "" and not _card.visible
	_step_panel.reset_size()
	var screen := _screen()
	_step_panel.position = Vector2((screen.x - _step_panel.size.x) / 2.0, screen.y - step_bottom - _step_panel.size.y / 2.0)


## Text der Hinweiszeile (auch wenn sie gerade unter der Karte wartet).
func step_text() -> String:
	return _step_label.text if _step_label else ""


# --- 3. Erklären, wenn es zuschlägt --------------------------------------------------------------

## Einmal pro Runde je key; weitere warten, bis die vorige weg ist, und alle, bis Karte oder Startmeldung den Platz
## freigeben. Gibt true zurück, wenn neu.
func explain_once(key: String, text: String, seconds := NOTE_TIME) -> bool:
	if _explained.has(key):
		return false
	_explained[key] = true
	if _quiet:
		return true
	if _note_left > 0.0 or not _notes.is_empty() or _intro_covers(text):
		_notes.append([text, seconds])
	else:
		_show_note(text, seconds)
	return true


func was_explained(key: String) -> bool:
	return _explained.has(key)


func note_text() -> String:
	return _note_label.text if _note_label and _note_label.visible else ""


func _show_note(text: String, seconds: float) -> void:
	_note_text = text
	_note_label.text = _filled(text)
	_place_note()
	_note_label.visible = true
	_note_label.modulate.a = 1.0
	_note_left = seconds


func _place_note() -> void:
	if _note_label.custom_minimum_size.x != note_width:
		_note_label.custom_minimum_size.x = note_width
		_note_label.size = Vector2(note_width, 0)
	_note_label.position = Vector2((_screen().x - note_width) / 2.0, _screen().y * note_top)


## Läge diese Mitteilung auf der Karte oder der Startmeldung? Beide stehen mittig, also zählt nur die Höhe. Gerechnet
## statt abgelesen: Ihre echte Größe kennen die Anzeigen erst nach dem Umbruch.
func _intro_covers(text: String) -> bool:
	if _card.visible:
		return true
	if not _goal_box.visible:
		return false
	var tall := _text_height(_goal_label, goal_width)
	if _team_label.visible:
		tall += _goal_box.get_theme_constant("separation") + _text_height(_team_label, goal_width)
	var goal_top := _intro_top(tall, _goal_height()) - NOTE_GAP
	var top := _screen().y * note_top
	return top < goal_top + tall + 2.0 * NOTE_GAP and top + _text_height(_note_label, note_width, _filled(text)) > goal_top


## Höhe eines Textes in der Schrift dieser Anzeige, umgebrochen auf width ("" = ihr eigener Text).
func _text_height(label: Label, width: float, text := "") -> float:
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	var tall := font.get_multiline_string_size(text if text != "" else label.text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size).y
	return tall + roundf(tall / font.get_height(font_size) - 1.0) * label.get_theme_constant("line_spacing")


## Karte oder Startmeldung kommt, während eine Mitteilung dort steht: Die Mitteilung kommt danach noch einmal.
func _hold_note() -> void:
	if _note_left <= 0.0 or not _intro_covers(_note_text):
		return
	_notes.push_front([_note_text, maxf(_note_left, NOTE_AGAIN)])
	_note_left = 0.0
	_note_label.visible = false


## Text für das Gerät, das gerade gilt, in der eigenen Sprache und mit dessen Tasten.
func _filled(text: String) -> String:
	return Keybinds.fill(Loc.t(PadPlay.text(text)))


## Anderes Eingabegerät (pad_play.gd): was gerade steht, mit dessen Tasten neu füllen.
func refill_keys() -> void:
	if _quiet:
		return
	if _goal_box.visible:
		_goal_label.text = _filled(_goal_text)
		_goal_box.reset_size()
	if _card.visible:
		_card_title.text = _filled(_card_texts[0])
		_card_foot.text = _filled(CARD_FOOT)
		for i in mini(_card_texts.size() - 1, _card_steps.size()):
			_card_steps[i].text = "%d.  %s" % [i + 1, _filled(str(_card_texts[i + 1]))]
		_card.reset_size()
	if _note_label.visible:
		_note_label.text = _filled(_note_text)
		_note_label.size = Vector2(note_width, 0)
	step(_step_source)


# --- 4. Wegweiser -----------------------------------------------------------------------------------

## Schild über target (folgt ihm, auch durch Wände sichtbar); edge: Pfeil am Bildschirmrand, wenn
## target außer Sicht ist. Verschwindet von selbst mit target.
## size: Schriftgröße relativ (1 = etwas größer als die Namen über den Figuren, gleich groß in jeder Entfernung).
func add_marker(target: Node3D, text: String, color: Color, height := 3.0, edge := true, size := 1.0) -> void:
	if _quiet or target == null or has_marker(target):
		return
	var label := _make_label_3d(text, color, 0.0011 * size)
	label.position = Vector3(0, height, 0)
	target.add_child(label)
	var arrow: Label = null
	if edge:
		arrow = _make_label(roundi(22 * size), color)
		arrow.visible = false
		_root.add_child(arrow)
	_markers.append({ "target": target, "label": label, "edge": arrow, "text": Loc.t(text).trim_suffix(" ▼"), "height": height })


func remove_marker(target: Node3D) -> void:
	for marker: Dictionary in _markers.duplicate():
		if is_same(marker["target"], target):
			_drop_marker(marker)


func has_marker(target: Node3D) -> bool:
	return _markers.any(func(m: Dictionary) -> bool: return is_same(m["target"], target))


func marker_count() -> int:
	return _markers.size()


func _drop_marker(marker: Dictionary) -> void:
	_markers.erase(marker)
	var label = marker["label"] # ungetypt: ging evtl. schon mit dem Ziel weg
	if is_instance_valid(label):
		label.queue_free()
	var arrow = marker["edge"]
	if arrow != null and is_instance_valid(arrow):
		arrow.queue_free()


func _update_markers() -> void:
	if _markers.is_empty():
		return
	var camera := get_viewport().get_camera_3d()
	var bob := sin(Time.get_ticks_msec() / 260.0) * 0.25
	for marker: Dictionary in _markers.duplicate():
		var target = marker["target"] # ungetypt: darf schon freigegeben sein
		var label = marker["label"]
		if not is_instance_valid(target) or not is_instance_valid(label) or not (target as Node3D).is_inside_tree():
			_drop_marker(marker)
			continue
		label.position.y = float(marker["height"]) + bob
		var arrow: Label = marker["edge"]
		if arrow == null:
			continue
		arrow.visible = false
		if camera == null or not (target as Node3D).is_visible_in_tree():
			continue
		var spot: Vector3 = label.global_position
		var size := _screen() - Vector2(edge_right, 0.0)
		var behind := camera.is_position_behind(spot)
		var point := camera.unproject_position(spot)
		var inside := Rect2(Vector2.ZERO, size).grow(-EDGE_MARGIN).has_point(point)
		if inside and not behind:
			continue
		# Außer Sicht: Pfeil am Rand in Richtung des Ziels
		var center := size / 2.0
		var dir := point - center
		if behind:
			dir = -dir
		if dir.length() < 1.0:
			dir = Vector2.DOWN
		var half := center - Vector2(EDGE_MARGIN, EDGE_MARGIN) * 1.6
		var scale_to_edge := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
		var at := center + dir * scale_to_edge
		var symbol := "▶" if dir.x > 0.0 else "◀"
		if absf(dir.y) > absf(dir.x):
			symbol = "▼" if dir.y > 0.0 else "▲"
		arrow.text = ("%s %s" % [symbol, marker["text"]]) if symbol != "▶" else ("%s %s" % [marker["text"], symbol])
		arrow.reset_size()
		arrow.position = (at - arrow.size / 2.0).clamp(Vector2(4, 4), size - arrow.size - Vector2(4, 4))
		arrow.visible = true


# --- 5. Zeiger ---------------------------------------------------------------------------------------------

## Pfeil auf eine Stelle im Bild (Bildschirmkoordinaten). Darf jedes Bild aufgerufen werden.
## from: Von dort läuft eine Punktelinie zum Ziel (z. B. „zieh das hierhin“), ohne: nur der Pfeil.
## along: Der Pfeil liegt in Richtung der Linie („da lang“), statt von oben auf das Ziel zu hüpfen.
func point(to: Vector2, text := "", from := Vector2.INF, along := false) -> void:
	if _quiet:
		return
	_pointer.aim(to, _filled(text) if text != "" else "", from, along)


## Pfeil auf die Oberkante eines Bedienelements.
func point_at(control: Control, text := "", from := Vector2.INF) -> void:
	if _quiet or control == null or not control.is_visible_in_tree():
		point_off()
		return
	var rect := control.get_global_rect()
	point(Vector2(rect.get_center().x, rect.position.y), text, from)


func point_off() -> void:
	if not _quiet:
		_pointer.visible = false


func is_pointing() -> bool:
	return _pointer != null and _pointer.visible


## Wohin er gerade zeigt (nur sinnvoll, solange is_pointing()).
func pointed_at() -> Vector2:
	return _pointer.target


## Rückmeldung auf die eigene Handlung: Text steigt über parent auf und verblasst (z. B. „+5 T“).
func float_text(parent: Node3D, text: String, color: Color, height := 3.0) -> void:
	if _quiet or parent == null or not parent.is_inside_tree():
		return
	var label := _make_label_3d(text, color, 0.0011)
	label.position = Vector3(randf_range(-0.4, 0.4), height, 0)
	parent.add_child(label)
	var tween := label.create_tween()
	tween.tween_property(label, "position:y", height + 1.4, 1.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 1.1).set_ease(Tween.EASE_IN)
	tween.tween_callback(label.queue_free)


## Alles aus (z. B. am Spielende, damit nichts über dem Endstand hängt).
func clear() -> void:
	_running = false
	end_goal()
	_card_left = 0.0
	_note_left = 0.0
	_notes.clear()
	if _quiet:
		return
	_card.visible = false
	_note_label.visible = false
	point_off()
	step("")
	for marker: Dictionary in _markers.duplicate():
		_drop_marker(marker)


# --- Aufbau ----------------------------------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	_pointer = Pointer.new() # zuerst: Karte und Meldungen liegen darüber
	_root.add_child(_pointer)
	# Startmeldung
	_goal_plate = Panel.new()
	_goal_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var plate_style := StyleBoxFlat.new()
	plate_style.bg_color = Color(0.06, 0.07, 0.1, 0.94)
	plate_style.border_color = Color(GOLD, 0.8)
	plate_style.set_border_width_all(2)
	plate_style.set_corner_radius_all(12)
	_goal_plate.add_theme_stylebox_override("panel", plate_style)
	_goal_plate.visible = false
	_root.add_child(_goal_plate)
	_goal_box = VBoxContainer.new()
	_goal_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_goal_box.add_theme_constant_override("separation", 6)
	_goal_box.custom_minimum_size = Vector2(1000, 0)
	_goal_label = _make_label(38, GOLD)
	_goal_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_goal_label.custom_minimum_size = Vector2(1000, 0)
	_goal_box.add_child(_goal_label)
	_team_label = _make_label(28, Color.WHITE)
	_team_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_team_label.custom_minimum_size = Vector2(1000, 0)
	_goal_box.add_child(_team_label)
	_goal_box.visible = false
	_root.add_child(_goal_box)
	# Karte beim ersten Mal
	_card = PanelContainer.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.1, 0.86)
	style.border_color = GOLD
	style.set_border_width_all(3)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(18)
	_card.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 8)
	_card.add_child(box)
	var head := _make_label(18, Color(0.8, 0.85, 0.95))
	head.text = "Zum ersten Mal hier? So geht's:"
	box.add_child(head)
	_card_title = _make_label(30, GOLD)
	_card_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_title.custom_minimum_size = Vector2(780, 0)
	box.add_child(_card_title)
	_card_team = _make_label(24, Color.WHITE)
	_card_team.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_team.custom_minimum_size = Vector2(780, 0)
	box.add_child(_card_team)
	for i in 3:
		var line := _make_label(20, Color.WHITE)
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.custom_minimum_size = Vector2(780, 0)
		box.add_child(line)
		_card_steps.append(line)
	var foot := _make_label(15, Color(0.75, 0.75, 0.8))
	_card_foot = foot
	box.add_child(foot)
	_card_bar = ProgressBar.new()
	_card_bar.show_percentage = false
	_card_bar.custom_minimum_size = Vector2(780, 5)
	_card_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = GOLD
	var back := StyleBoxFlat.new()
	back.bg_color = Color(1, 1, 1, 0.12)
	_card_bar.add_theme_stylebox_override("fill", fill)
	_card_bar.add_theme_stylebox_override("background", back)
	box.add_child(_card_bar)
	_card.visible = false
	_root.add_child(_card)
	# Hinweiszeile
	_step_panel = PanelContainer.new()
	_step_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var step_style := StyleBoxFlat.new()
	step_style.bg_color = Color(0.05, 0.05, 0.08, 0.62)
	step_style.border_color = Color(GOLD, 0.8)
	step_style.border_width_left = 4
	step_style.set_corner_radius_all(8)
	step_style.content_margin_left = 14
	step_style.content_margin_right = 14
	step_style.content_margin_top = 4
	step_style.content_margin_bottom = 4
	_step_panel.add_theme_stylebox_override("panel", step_style)
	_step_label = _make_label(21, Color(1, 0.95, 0.75))
	_step_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_step_panel.add_child(_step_label)
	_step_panel.visible = false
	_root.add_child(_step_panel)
	# Mitteilung, wenn eine Regel zuschlägt
	_note_label = _make_label(26, NOTE_COLOR)
	_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note_label.custom_minimum_size = Vector2(900, 0)
	_note_label.visible = false
	_root.add_child(_note_label)


## Mittig setzen; die Größe ist die echte nach dem Umbruch (deshalb jedes Bild, solange sichtbar).
func _place_intro(node: Control, center: float) -> void:
	node.position = Vector2((_screen().x - node.size.x) / 2.0, _intro_top(node.size.y, center))


func _intro_top(tall: float, center: float) -> float:
	var screen := _screen()
	return clampf(screen.y * center - tall / 2.0, 8.0, screen.y - tall - 8.0)


func _goal_height() -> float:
	return goal_center if goal_center >= 0.0 else intro_center


## Die Tafel ist so breit wie der Text, nicht wie sein Platz.
func _place_plate() -> void:
	if not _goal_plate.visible:
		return
	var wide := 0.0
	for label: Label in [_goal_label, _team_label]:
		if label.visible:
			wide = maxf(wide, label.get_theme_font("font").get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_CENTER, goal_width, label.get_theme_font_size("font_size")).x)
	_goal_plate.size = Vector2(minf(wide, goal_width) + 44.0, _goal_box.size.y + 16.0)
	_goal_plate.position = Vector2((_screen().x - _goal_plate.size.x) / 2.0, _goal_box.position.y - 8.0)


## Größe der Zeichenfläche (1280×720, bei breiteren Fenstern breiter: Stretch „expand“).
func _screen() -> Vector2:
	var size := get_viewport().get_visible_rect().size if is_inside_tree() else SCREEN
	return size if size.x > 0.0 else SCREEN


## Schild in der Welt: dieselben Material-Schalter wie die Namen über den Figuren (character.tscn:
## Billboard, ohne Tiefentest, feste Bildschirmgröße), also keine neue Shader-Variante.
func _make_label_3d(text: String, color: Color, pixel_size: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 48
	label.outline_size = 12
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = pixel_size
	label.render_priority = 10
	label.outline_render_priority = 9
	return label


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Der Zeiger: goldener Pfeil, der auf das Ziel hüpft, darüber ein kurzes Wort, dazu die Punktelinie.
class Pointer extends Control:
	const HALF := 17.0
	const HEIGHT := 30.0
	const FONT := 20
	const DOTS := 9
	var target := Vector2.ZERO
	var _from := Vector2.INF
	var _along := false
	var _text := ""

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		visible = false

	func aim(to: Vector2, text: String, from: Vector2, along: bool) -> void:
		_along = along and from.is_finite()
		target = to
		_text = text
		_from = from
		visible = true

	func _process(_delta: float) -> void:
		if visible:
			queue_redraw()

	func _draw() -> void:
		var time := Time.get_ticks_msec() / 1000.0
		var font := get_theme_default_font()
		var width := font.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT).x if _text != "" else 0.0
		var x := clampf(target.x - width / 2.0, 8.0, maxf(8.0, size.x - width - 8.0))
		var at := Vector2(x, target.y - 18.0 - HEIGHT - 10.0) # der Text hüpft nicht mit
		if _from.is_finite():
			_draw_way(time, Rect2(at - Vector2(0, FONT), Vector2(width, FONT * 1.3)).grow(9.0) if _text != "" else Rect2())
		var tip := Vector2(0, -6.0 - 12.0 * absf(sin(time * 5.0)))
		var arrow := PackedVector2Array([tip, tip + Vector2(-HALF, -HEIGHT * 0.55), tip + Vector2(-HALF * 0.42, -HEIGHT * 0.55),
				tip + Vector2(-HALF * 0.42, -HEIGHT), tip + Vector2(HALF * 0.42, -HEIGHT),
				tip + Vector2(HALF * 0.42, -HEIGHT * 0.55), tip + Vector2(HALF, -HEIGHT * 0.55)])
		var turn := (target - _from).angle() - PI / 2.0 if _along else 0.0
		for i in arrow.size():
			arrow[i] = target + arrow[i].rotated(turn)
		var edge := arrow.duplicate()
		edge.append(arrow[0])
		draw_polyline(edge, Color.BLACK, 7.0, true)
		draw_colored_polygon(arrow, GOLD)
		if _text == "":
			return
		draw_string_outline(font, at, _text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT, 8, Color.BLACK)
		draw_string(font, at, _text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT, GOLD)

	## Punkte wandern im Bogen vom Start zum Ziel, hinter dem Text (words) her.
	func _draw_way(time: float, words: Rect2) -> void:
		var end := target + (Vector2(0, -HEIGHT * 0.5) if not _along else (_from - target).normalized() * HEIGHT)
		var middle := (_from + end) / 2.0
		if not _along:
			middle += Vector2(0, -minf(90.0, _from.distance_to(end) * 0.3))
		for i in DOTS:
			var t := fposmod((i + time * 2.2) / DOTS, 1.0)
			var at := _from.lerp(middle, t).lerp(middle.lerp(end, t), t)
			if words.has_point(at):
				continue
			var fade := minf(1.0, minf(t, 1.0 - t) * 6.0)
			draw_circle(at, 7.5, Color(0, 0, 0, 0.7 * fade))
			draw_circle(at, 5.0, Color(GOLD, fade))
