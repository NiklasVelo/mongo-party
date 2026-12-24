extends Control
## Inventarfenster: Tab öffnet und schließt es. Ziehen tauscht zwei Plätze, ein Klick nimmt den
## Platz in die Hand, eine Zifferntaste über einem Gegenstand legt ihn auf diesen Platz (das
## übernimmt br_combat.gd, siehe hovered()). Laufen kann man weiter; Schießen und die Kamera ruhen,
## weil die Maus frei ist und dieses Fenster alle Klicks schluckt.

const Rules := preload("res://minigames/battle_royale/br_rules.gd")
const BrHud := preload("res://minigames/battle_royale/br_hud.gd")

const SLOT := Vector2(132, 108)
const GAP := 10.0
const EDGE := 18.0
const TITLE := 34.0
const FOOT := 28.0
## Abstand unter der Bildmitte, damit das Fadenkreuz frei bleibt.
const BELOW_CENTER := 40.0
## Wer Tab so lange hält, schließt das Fenster mit dem Loslassen.
const HOLD_TIME := 0.35

## Tauschwunsch: Platz -> Platz
signal moved(from: int, to: int)
## Platz in die Hand nehmen
signal picked(slot: int)

## Trägt br_combat.gd jedes Bild ein.
var can_open := false
var slots: Array = []
var selected := 0

var _pressed := -1
var _mouse := Vector2.ZERO
var _opened_at := 0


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
	Sfx.play("lampe_klick", -12.0)


## Maus wieder einfangen, außer das Spiel ist vorbei oder das Pausenmenü offen.
func close() -> void:
	if not visible:
		return
	visible = false
	_pressed = -1
	if GameManager.phase == GameManager.Phase.PLAYING and not GameManager.local_menu_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Platz unter der Maus oder -1.
func hovered() -> int:
	return _slot_at(_mouse) if visible else -1


func _process(_delta: float) -> void:
	if not visible:
		return
	if not can_open or GameManager.local_menu_open:
		close()
		return
	queue_redraw()


## Vor allen anderen, damit ESC hier nur das Fenster schließt.
func _input(event: InputEvent) -> void:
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
	draw_rect(panel, Color(0.03, 0.04, 0.07, 0.8))
	draw_rect(panel, Color(1, 1, 1, 0.25), false, 2.0)
	var x := panel.position.x + EDGE
	var wide := panel.size.x - EDGE * 2.0
	BrHud.text(self, Vector2(x, panel.position.y + 24), Loc.t("Inventar"), 20, Color(1.0, 0.9, 0.4))
	BrHud.text(self, Vector2(x, panel.position.y + 24), Loc.t("Tab: zurück ins Spiel"), 15, Color(1, 1, 1, 0.8), wide, HORIZONTAL_ALIGNMENT_RIGHT)
	BrHud.text(self, Vector2(x, panel.end.y - 9), Loc.t("Ziehen: umsortieren   ·   Klick: in die Hand   ·   1–5 über einem Gegenstand: auf diesen Platz"),
			14, Color(1, 1, 1, 0.8), wide, HORIZONTAL_ALIGNMENT_CENTER)
	var over := _slot_at(_mouse)
	var dragging := _pressed >= 0 and not _item(_pressed).is_empty() and not _fixed(_pressed) and over != _pressed
	for i in Rules.SLOTS:
		var rect := slot_rect(i)
		BrHud.draw_slot(self, rect, i, _item(i) if not (dragging and i == _pressed) else {}, i == selected)
		if i == over:
			draw_rect(rect, Color(1, 1, 1, 0.14))
			if dragging:
				draw_rect(rect.grow(3.0), Color(1.0, 0.9, 0.4), false, 4.0)
	if dragging:
		BrHud.draw_slot(self, Rect2(_mouse - SLOT / 2.0, SLOT), _pressed, _item(_pressed), false)
