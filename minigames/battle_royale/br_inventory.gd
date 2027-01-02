extends Control
## Inventarfenster: Tab öffnet und schließt es. Ziehen tauscht zwei Plätze, ein Klick nimmt den
## Platz in die Hand, eine Zifferntaste über einem Gegenstand legt ihn auf diesen Platz (das
## übernimmt br_combat.gd, siehe hovered()). Laufen kann man weiter; Schießen und die Kamera ruhen,
## weil die Maus frei ist und dieses Fenster alle Klicks schluckt.
##
## Controller: Steuerkreuz rechts öffnet es. Darin wählt das Steuerkreuz (oder LB/RB) einen Platz, A nimmt ihn in die Hand, X hebt den
## Gegenstand auf und setzt ihn auf dem nächsten Platz ab (Tausch), Y legt ihn auf den Boden, B schließt. Solange es offen ist, löst im
## Spiel kein Knopf etwas aus (pad_play.gd, window_open); der linke Stick läuft weiter.

const Rules := preload("res://minigames/battle_royale/br_rules.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const BrHud := preload("res://minigames/battle_royale/br_hud.gd")

const SLOT := Vector2(132, 108)
const GAP := 10.0
const EDGE := 18.0
const TITLE := 34.0
const FOOT := 28.0
## Abstand unter der Bildmitte: Oben bleibt das Fadenkreuz frei, unten der Name der Waffe in der Anzeige.
const BELOW_CENTER := 30.0
## So hoch schwebt ein mit dem Controller aufgehobener Gegenstand über dem gewählten Platz: Was dort liegt, bleibt lesbar.
const LIFT := 42.0
## Wer Tab so lange hält, schließt das Fenster mit dem Loslassen.
const HOLD_TIME := 0.35

## Tauschwunsch: Platz -> Platz
signal moved(from: int, to: int)
## Platz in die Hand nehmen
signal picked(slot: int)
## Auf den Boden legen (nur Controller; mit der Tastatur geht es über die Aktion „drop“)
signal dropped(slot: int)

## Trägt br_combat.gd jedes Bild ein.
var can_open := false
var slots: Array = []
var selected := 0

var _pressed := -1
var _mouse := Vector2.ZERO
var _opened_at := 0
# Controller
var _cursor := 0 # gewählter Platz
var _carried := -1 # aufgehobener Platz, -1 = nichts
var _padded := false # galt der Controller schon im letzten Bild?


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func is_open() -> bool:
	return visible


func open() -> void:
	if visible or not can_open or GameManager.local_menu_open:
		return
	visible = true
	_pressed = -1
	_opened_at = Time.get_ticks_msec()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_mouse = get_local_mouse_position()
	_cursor = clampi(selected, 0, Rules.SLOTS - 1)
	_carried = -1
	Sfx.play("lampe_klick", -12.0)


## Maus wieder einfangen, außer das Spiel ist vorbei oder das Pausenmenü offen.
func close() -> void:
	if not visible:
		return
	visible = false
	_pressed = -1
	if GameManager.phase == GameManager.Phase.PLAYING and not GameManager.local_menu_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Platz unter der Maus bzw. am Controller der gewählte, oder -1.
func hovered() -> int:
	return _over() if visible else -1


func _over() -> int:
	return _cursor if MenuPad.pad() >= 0 else _slot_at(_mouse)


func _process(_delta: float) -> void:
	_padded = MenuPad.pad() >= 0
	if not visible:
		return
	if not can_open or GameManager.local_menu_open:
		close()
		return
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if _padded else Input.MOUSE_MODE_VISIBLE
	if _carried >= 0 and (not _padded or _item(_carried).is_empty()):
		_carried = -1
	queue_redraw()


## Vor allen anderen, damit ESC hier nur das Fenster schließt.
func _input(event: InputEvent) -> void:
	if visible and event is InputEventAction and event.is_action_pressed("ui_cancel"): # Start am Controller
		close()
		get_viewport().set_input_as_handled()
		return
	var key := event as InputEventKey
	if key == null:
		return
	if key.physical_keycode == KEY_TAB and not (key.alt_pressed or key.ctrl_pressed or key.meta_pressed):
		if not visible and (not can_open or GameManager.local_menu_open):
			return
		if key.pressed and not key.echo:
			if visible:
				close()
			else:
				open()
		elif not key.pressed and visible and Time.get_ticks_msec() - _opened_at >= HOLD_TIME * 1000.0:
			close()
	elif visible and event.is_action_pressed("ui_cancel"):
		close()
	else:
		return
	get_viewport().set_input_as_handled()


## Controller. Der Druck, mit dem man erst zu ihm greift, tut noch nichts.
func _unhandled_input(event: InputEvent) -> void:
	var press := event as InputEventJoypadButton
	if press == null or not press.pressed or not _padded or MenuPad.skips(event) or GameManager.local_menu_open or MenuPad.wheel_open:
		return
	if not visible:
		if press.button_index == JOY_BUTTON_DPAD_RIGHT:
			open()
		return
	match press.button_index:
		JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_RIGHT_SHOULDER:
			_cursor = posmod(_cursor + 1, Rules.SLOTS)
		JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_LEFT_SHOULDER:
			_cursor = posmod(_cursor - 1, Rules.SLOTS)
		JOY_BUTTON_A:
			if _carried >= 0:
				_put()
			else:
				picked.emit(_cursor)
		JOY_BUTTON_X:
			if _carried >= 0:
				_put()
			elif not _item(_cursor).is_empty() and not _fixed(_cursor):
				_carried = _cursor
		JOY_BUTTON_Y:
			if _carried < 0 and not _item(_cursor).is_empty() and not _fixed(_cursor):
				dropped.emit(_cursor)
		JOY_BUTTON_B:
			if _carried >= 0:
				_carried = -1
			else:
				close()


## Den aufgehobenen Gegenstand auf dem gewählten Platz absetzen; auf das Messer geht es nicht.
func _put() -> void:
	if _fixed(_cursor):
		return
	var from := _carried
	_carried = -1
	if from != _cursor:
		moved.emit(from, _cursor)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse = event.position
	var click := event as InputEventMouseButton
	if click and click.button_index == MOUSE_BUTTON_LEFT:
		var slot := _slot_at(click.position)
		if click.pressed:
			_pressed = slot
			if not _panel().has_point(click.position):
				close()
		elif _pressed >= 0:
			var from := _pressed
			_pressed = -1
			if slot == from:
				picked.emit(slot)
			elif slot >= 0 and not _item(from).is_empty() and not _fixed(from) and not _fixed(slot):
				moved.emit(from, slot)
	accept_event()


## Das Messer bleibt auf seinem Platz.
func _fixed(slot: int) -> bool:
	return slot == Rules.KNIFE_SLOT


func _item(slot: int) -> Dictionary:
	return slots[slot] if slot >= 0 and slot < slots.size() else {}


func _panel() -> Rect2:
	var area := Vector2(SLOT.x * Rules.SLOTS + GAP * (Rules.SLOTS - 1) + EDGE * 2.0, TITLE + SLOT.y + FOOT)
	return Rect2(Vector2((size.x - area.x) / 2.0, size.y / 2.0 + BELOW_CENTER).floor(), area)


func slot_rect(slot: int) -> Rect2:
	return Rect2(_panel().position + Vector2(EDGE + slot * (SLOT.x + GAP), TITLE), SLOT)


func _slot_at(pos: Vector2) -> int:
	for i in Rules.SLOTS:
		if slot_rect(i).grow(GAP / 2.0).has_point(pos):
			return i
	return -1


func _draw() -> void:
	var panel := _panel()
	draw_style_box(BrHud.Draw.panel(), panel)
	var x := panel.position.x + EDGE
	var wide := panel.size.x - EDGE * 2.0
	BrHud.Draw.title(self, Vector2(x, panel.position.y + 25), Loc.t("Inventar"), 20, PartyTheme.GOLD)
	if _carried < 0: # sonst legt derselbe Knopf erst zurück
		BrHud.text(self, Vector2(x, panel.position.y + 24), Keybinds.fill(Loc.t(PadPlay.text("Tab: zurück ins Spiel"))), # loc
				15, Color(1, 1, 1, 0.8), wide, HORIZONTAL_ALIGNMENT_RIGHT)
	var hint := PadPlay.text("Ziehen: umsortieren   ·   Klick: in die Hand   ·   1–5 über einem Gegenstand: auf diesen Platz") # loc
	if _carried >= 0:
		hint = "Steuerkreuz: anderen Platz wählen   ·   {interact}: hier absetzen   ·   {crouch}: zurücklegen" # loc
	BrHud.text(self, Vector2(x, panel.end.y - 9), Keybinds.fill(Loc.t(hint)), 14, Color(1, 1, 1, 0.8), wide, HORIZONTAL_ALIGNMENT_CENTER)
	var over := _over()
	var source := _carried if _carried >= 0 else _pressed
	var dragging := source >= 0 and not _item(source).is_empty() and not _fixed(source) and (over != source or _carried >= 0)
	for i in Rules.SLOTS:
		var rect := slot_rect(i)
		BrHud.draw_slot(self, rect, i, _item(i) if not (dragging and i == source) else {}, i == selected)
		if i == over:
			draw_style_box(BrHud.Draw.flat(Color(1, 1, 1, 0.14), 9), rect)
			if dragging or _padded: # am Controller zeigt kein Mauszeiger, welcher Platz gewählt ist
				draw_style_box(BrHud.Draw.flat(Color.TRANSPARENT, 11, PartyTheme.GOLD, 4), rect.grow(3.0))
	if dragging:
		var at := slot_rect(_cursor).position - Vector2(0, LIFT) if _carried >= 0 else _mouse - SLOT / 2.0
		draw_style_box(BrHud.Draw.flat(PartyTheme.NIGHT, 9), Rect2(at, SLOT)) # sonst scheint durch, was darunter liegt
		BrHud.draw_slot(self, Rect2(at, SLOT), source, _item(source), false)
