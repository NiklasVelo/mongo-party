extends "res://ui/server_window.gd"
## Fenster „Gesamtrangliste“ aus Hauptmenü und Lobby (docs/gesamtrangliste.md): Punkte über alle Minispiele, für Woche, Monat und
## gesamt. Alles kommt fertig gerechnet vom Konto-Dienst (GET /v1/overall), auch die Zahlen der Erklärung. Der eigene Platz
## steht immer unter der Liste. Die Zeilen nehmen den Fokus an, damit Tastatur und Controller durch die Liste rollen.

const PERIODS := ["week", "month", "all"]
const TAB_NAMES := ["Woche", "Monat", "Gesamt"] # loc: Zeitraum
const WIDTH := 860.0
const LIST_HEIGHT := 270.0
const PLACE_WIDTH := 64.0
const NUMBER_WIDTH := 92.0
const ROW_INSET := 14 # Innenabstand der Zeilen (add_row)
const MEDALS := [Color(1.0, 0.82, 0.2), Color(0.8, 0.85, 0.95), Color(0.9, 0.6, 0.35)]

var tabs: Array[Button] = []
var list: VBoxContainer
## Eigener Stand, steht fest unter der Liste
var own: VBoxContainer
var retry: Button
## Gezeigter Zeitraum (Stelle in PERIODS)
var shown := 0
var _about: Label
var _head: Control
var _own_margin: MarginContainer
## Steigt mit jeder Anfrage: Antworten auf ältere zählen nicht mehr
var _attempt := 0


func _ready() -> void:
	build("Gesamtrangliste", WIDTH)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	for text: String in TAB_NAMES:
		var tab := make_button(tr(text, "Zeitraum"), show_period.bind(tabs.size()))
		tab.toggle_mode = true
		tab.custom_minimum_size.x = 180
		row.add_child(tab)
		tabs.append(tab)
	MenuPad.switcher(row, func(step: int) -> void: show_period(posmod(shown + step, tabs.size())))
	_about = hint("")
	_about.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_about.custom_minimum_size.y = 64 # bleibt beim Umschalten gleich hoch
	box.add_child(_about)
	_head = _make_head()
	box.add_child(_head)
	list = make_list(LIST_HEIGHT)
	(list.get_parent() as ScrollContainer).follow_focus = true
	box.add_child(list.get_parent())
	own = VBoxContainer.new()
	own.custom_minimum_size.y = 46
	_own_margin = MarginContainer.new()
	_own_margin.add_child(own)
	box.add_child(_own_margin)
	list.resized.connect(_align)
	add_footer()
	retry = make_button("Noch einmal laden", func() -> void:
		tabs[shown].grab_focus() # der Knopf verschwindet gleich
		show_period(shown))
	back.add_sibling(retry)
	box.move_child(back, -1)
	MenuPad.first(tabs[0])
	tabs[0].grab_focus.call_deferred()
	show_period(0)


## Kopf und eigene Zeile so breit wie die Liste: Der Rollbalken nimmt ihr rechts Platz weg, solange er da ist.
func _align() -> void:
	var bar := maxi(0, roundi((list.get_parent() as ScrollContainer).size.x - list.size.x))
	_head.add_theme_constant_override("margin_right", ROW_INSET + bar)
	_own_margin.add_theme_constant_override("margin_right", bar)


func show_period(index: int) -> void:
	shown = index
	for i in tabs.size():
		tabs[i].set_pressed_no_signal(i == index)
	_attempt += 1
	var attempt := _attempt
	_reset()
	say("Lade Rangliste …")
	var r: Dictionary = await _fetch(PERIODS[index])
	if is_inside_tree() and attempt == _attempt:
		show_answer(r)


## Im Test ersetzt (tools/gesamtrangliste_test.gd)
func _fetch(period: String) -> Dictionary:
	return await Account.fetch_overall(period)


func _reset() -> void:
	clear(list)
	clear(own)
	_about.text = ""
	_head.visible = false
	retry.visible = false


func show_answer(r: Dictionary) -> void:
	_reset()
	say("")
	if not r.ok:
		if r.status == 404: # Dienst von vor der Gesamtrangliste
			_message("Die Gesamtrangliste gibt es noch nicht. Sie kommt mit dem nächsten Update unseres Servers.")
			return
		_message("Die Gesamtrangliste ist gerade nicht erreichbar. Prüf deine Internetverbindung oder versuch es gleich noch einmal."
				if r.status == 0 or r.status >= 500 else String(r.message))
		retry.visible = true
		return
	_about.text = _explain(r.data)
	var entries: Array = (r.data["entries"] as Array).filter(func(e: Variant) -> bool: return e is Dictionary) if r.data.get("entries") is Array else []
	for entry: Dictionary in entries:
		_add_entry(entry)
	_head.visible = not entries.is_empty()
	var total := _number(r.data.get("total"))
	if entries.is_empty():
		_message("Noch hat niemand Punkte. Spiel eine Runde und hol dir Platz 1!")
	elif total > entries.size():
		list.add_child(hint(tr("Hier stehen die ersten %d von %d Spielern.") % [entries.size(), total]))
	_show_own(r.data.get("me"))


func _explain(data: Dictionary) -> String:
	var rules: Dictionary = data["rules"] if data.get("rules") is Dictionary else {}
	var text := tr("In jedem Minispiel: bis zu %d Punkte für deinen besten Platz in einer Bestenliste und 1 Punkt pro Sieg, höchstens %d. Es zählen nur Runden auf unseren Servern.") \
			% [_number(rules.get("places")), _number(rules.get("wins"))]
	var time := ""
	match PERIODS[shown]:
		"week":
			time = tr("Die Woche läuft von Montag 0 Uhr bis Sonntag 24 Uhr (deutsche Zeit).")
		"month":
			time = tr("Der Monat beginnt am Ersten um 0 Uhr (deutsche Zeit).")
	var left := _number(data.get("ends_at")) - int(Time.get_unix_time_from_system())
	if time != "" and left > 0:
		var days := ceili(left / 86400.0)
		time += " " + (tr_n("Noch %d Tag.", "Noch %d Tage.", days) % days)
	return text if time == "" else text + "\n" + time


func _show_own(me: Variant) -> void:
	if not me is Dictionary:
		own.add_child(_centered("Melde dich an, um deinen Platz zu sehen."))
	elif _number(me.get("place")) <= 0:
		own.add_child(_centered("Du hast hier noch keine Punkte."))
	else:
		var entry: Dictionary = (me as Dictionary).merged({ "name": Account.display_name, "me": true })
		_fill(add_row(own), entry)


func _add_entry(entry: Dictionary) -> void:
	var row := add_row(list)
	_fill(row, entry)
	var card: PanelContainer = row.get_parent()
	card.focus_mode = Control.FOCUS_ALL
	var plain := card.get_theme_stylebox("panel")
	var marked: StyleBoxFlat = plain.duplicate()
	marked.border_color = PartyTheme.GOLD
	card.focus_entered.connect(func() -> void: card.add_theme_stylebox_override("panel", marked))
	card.focus_exited.connect(func() -> void: card.add_theme_stylebox_override("panel", plain))


func _fill(row: HBoxContainer, entry: Dictionary) -> void:
	var place := _number(entry.get("place"))
	var mine: bool = entry.get("me") == true
	row.add_child(_cell("%d." % place, PLACE_WIDTH, MEDALS[place - 1] if place in [1, 2, 3] else Color.WHITE, 20))
	row.add_child(named(str(entry.get("name", "")), 18, GOOD_COLOR if mine else Color.WHITE))
	row.add_child(_cell(str(_number(entry.get("wins"))), NUMBER_WIDTH, PartyTheme.SOFT))
	row.add_child(_cell(str(_number(entry.get("rounds"))), NUMBER_WIDTH, PartyTheme.SOFT))
	row.add_child(_cell(str(_number(entry.get("points"))), NUMBER_WIDTH, PartyTheme.GOLD, 20))


func _make_head() -> Control:
	var margin := MarginContainer.new() # so weit eingerückt wie die Zeilen
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, ROW_INSET)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)
	for column: Array in [["Platz", PLACE_WIDTH], ["Spieler", 0.0], ["Siege", NUMBER_WIDTH], ["Runden", NUMBER_WIDTH], ["Punkte", NUMBER_WIDTH]]: # loc
		var label := PartyTheme.text(column[0], 14)
		label.custom_minimum_size.x = column[1]
		if column[1] == 0.0:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		elif column[0] != "Platz": # noloc
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(label)
	return margin


static func _cell(text: String, width: float, color: Color, font_size := 17) -> Label:
	var label := PartyTheme.text(text, font_size, color)
	Loc.raw(label)
	label.custom_minimum_size.x = width
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if width == NUMBER_WIDTH:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return label


func _message(text: String) -> void:
	var label := _centered(text)
	label.add_theme_font_size_override("font_size", 18)
	label.custom_minimum_size.y = LIST_HEIGHT - 20.0
	list.add_child(label)


static func _centered(text: String) -> Label:
	var label := hint(text)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return label


## Zahl aus der Antwort, 0 bei allem anderen (auch null).
static func _number(value: Variant) -> int:
	return int(value) if value is int or value is float else 0
