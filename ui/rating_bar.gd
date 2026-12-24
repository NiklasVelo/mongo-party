extends Control
## Daumen hoch oder runter für das eben gespielte Minispiel, unten rechts bei Ergebnis, Zwischenstand und
## Siegerehrung. Anonym: Niemand sieht, wer wie bewertet hat; gemeldet werden nur Summen (GameManager).
## Nochmal klicken nimmt die Bewertung zurück.

const TITLE_FONT := preload("res://assets/fonts/title_font.tres")
const CmdLine := preload("res://core/cmdline.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const UP := Color(0.36, 0.88, 0.48)
const DOWN := Color(1.0, 0.38, 0.38)
const SIZE := Vector2(166, 128)
const BUTTON := 68.0

var _time := 0.0
var _question: Label
var _thumbs: Array[Control] = []
var _shown: Array[float] = [0.0, 0.0] # 0..1, wie stark der Knopf leuchtet
var _hover: Array[bool] = [false, false]
var _bot_at := -1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_left = -SIZE.x - 12.0
	offset_top = -SIZE.y - 18.0
	offset_right = -12.0
	offset_bottom = -18.0
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.06, 0.19, 0.92)
	style.border_color = Color(1, 1, 1, 0.16)
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	_question = Label.new()
	_question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_question.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_question.add_theme_font_override("font", TITLE_FONT)
	_question.add_theme_font_size_override("font_size", 17)
	_question.position = Vector2(0, 11)
	_question.size = Vector2(SIZE.x, 24)
	add_child(_question)
	for i in 2:
		var thumb := Control.new()
		thumb.size = Vector2.ONE * BUTTON
		thumb.pivot_offset = thumb.size / 2.0
		thumb.position = Vector2(11.0 + i * (BUTTON + 8.0), 44)
		thumb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		thumb.tooltip_text = "Hat Spaß gemacht (anonym)" if i == 0 else "War nichts (anonym)"
		thumb.draw.connect(_draw_thumb.bind(thumb, i))
		thumb.mouse_entered.connect(func() -> void: _hover[i] = true)
		thumb.mouse_exited.connect(func() -> void: _hover[i] = false)
		thumb.focus_entered.connect(func() -> void: _hover[i] = true)
		thumb.focus_exited.connect(func() -> void: _hover[i] = false)
		MenuPad.reach(thumb, true) # nie von selbst: Wer noch auf A hämmert, soll nicht aus Versehen bewerten
		thumb.gui_input.connect(func(event: InputEvent) -> void:
			if event.is_action_pressed("ui_accept") \
					or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
				_rate(1 if i == 0 else -1))
		add_child(thumb)
		_thumbs.append(thumb)
	_update_text()
	if CmdLine.has_flag("bot") and GameManager.local_rating == 0:
		_bot_at = randf_range(0.4, 2.0)


func _rate(value: int) -> void:
	var wanted := 0 if GameManager.local_rating == value else value
	GameManager.request_rating(wanted)
	_update_text()
	if wanted == 0:
		return
	var index := 0 if value > 0 else 1
	var thumb := _thumbs[index]
	Sfx.play("richtig" if value > 0 else "daneben", -8.0, 0.0, self)
	var tween := thumb.create_tween()
	tween.tween_property(thumb, "scale", Vector2(1.35, 1.35), 0.1)
	tween.parallel().tween_property(thumb, "rotation", -0.35 if value > 0 else 0.35, 0.1)
	tween.tween_property(thumb, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(thumb, "rotation", 0.0, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_sparks(thumb.position + thumb.size / 2.0, UP if value > 0 else DOWN, value)


func _update_text() -> void:
	_question.text = "Wie war’s?" if GameManager.local_rating == 0 else "Danke!"
	_question.add_theme_color_override("font_color", [DOWN, Color(1.0, 0.86, 0.4), UP][GameManager.local_rating + 1])


func _process(delta: float) -> void:
	_time += delta
	if _bot_at >= 0.0 and _time >= _bot_at:
		_bot_at = -1.0
		_rate(1 if randf() < 0.7 else -1)
	for i in 2:
		var own := GameManager.local_rating == (1 if i == 0 else -1)
		_shown[i] = lerpf(_shown[i], 1.0 if own else (0.4 if _hover[i] else 0.0), 1.0 - exp(-14.0 * delta))
		_thumbs[i].queue_redraw()


func _draw_thumb(thumb: Control, index: int) -> void:
	var color := UP if index == 0 else DOWN
	var lit := _shown[index]
	var middle := thumb.size / 2.0
	var radius := BUTTON / 2.0 - 3.0
	for ring in 3: # Glühen
		thumb.draw_circle(middle, radius + 3.0 + ring * 3.0, Color(color, 0.12 * lit * (0.8 + 0.2 * sin(_time * 5.0))))
	thumb.draw_circle(middle, radius, Color(0.2, 0.13, 0.31).lerp(color, lit * 0.85))
	thumb.draw_arc(middle, radius, 0.0, TAU, 48, color, 3.0, true)
	# Hand: geschlossene Faust mit Daumen, für „runter“ auf den Kopf gestellt
	var flip := 1.0 if index == 0 else -1.0
	var ink := color.lerp(Color.WHITE, 0.25 + 0.75 * lit)
	thumb.draw_set_transform(middle, 0.0, Vector2(radius * 0.62, radius * 0.62 * flip))
	thumb.draw_colored_polygon(PackedVector2Array([Vector2(-0.38, -0.08), Vector2(-0.08, -0.42), Vector2(0.0, -0.92),
			Vector2(0.2, -0.98), Vector2(0.34, -0.8), Vector2(0.24, -0.26), Vector2(0.8, -0.26), Vector2(0.92, -0.08),
			Vector2(0.78, 0.62), Vector2(0.6, 0.78), Vector2(-0.12, 0.78), Vector2(-0.38, 0.62)]), ink)
	thumb.draw_rect(Rect2(-0.88, -0.14, 0.36, 0.92), ink)


func _sparks(at: Vector2, color: Color, direction: int) -> void:
	var sparks := CPUParticles2D.new()
	sparks.emitting = false
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.amount = 26
	sparks.lifetime = 0.8
	sparks.position = at
	sparks.direction = Vector2(0, -direction)
	sparks.spread = 70.0
	sparks.gravity = Vector2(0, 240 * direction)
	sparks.initial_velocity_min = 90.0
	sparks.initial_velocity_max = 260.0
	sparks.scale_amount_min = 3.0
	sparks.scale_amount_max = 6.0
	sparks.color = color
	add_child(sparks)
	sparks.emitting = true
	sparks.finished.connect(sparks.queue_free)
