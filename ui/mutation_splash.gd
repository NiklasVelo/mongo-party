extends Control
## Ansage vor einem Minispiel mit Mutation: groß „MUTATION“, ihr Name und was sie ändert.
## Wie lange sie steht, bestimmt der Server (GameManager.PHASE_DURATIONS).

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const TITLE_FONT := preload("res://assets/fonts/title_font.tres")
const GREEN := Color(0.55, 1.0, 0.35)
const BackShader := preload("res://core/shaders/mutation.gdshader")
## Bei diesem Zeitpunkt kommt der Schlag im Sound, dann erscheint der Name.
const IMPACT := 1.0

var _time := 0.0
var _title: Label
var _material := ShaderMaterial.new()
var _hit := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var info := GameManager.get_current_info()
	var mutation := GameManager.get_current_mutation()
	if info == null or mutation == null:
		return
	var back := ColorRect.new()
	_material.shader = BackShader
	back.material = _material
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	box.add_child(_label(info.title, 34, Color(0.85, 0.8, 1.0)))
	_title = _label("MUTATION", 150, GREEN)
	_title.add_theme_font_override("font", TITLE_FONT)
	_title.add_theme_color_override("font_outline_color", Color(0.03, 0.0, 0.06))
	_title.add_theme_constant_override("outline_size", 30)
	box.add_child(_title)
	var mutation_name := PartyTheme.title(mutation.title, 60, Color.WHITE)
	box.add_child(mutation_name)
	var description := _label(PadPlay.text(mutation.description), 28, Color(0.9, 0.9, 0.95))
	description.custom_minimum_size.x = 900
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(description)

	Sfx.play("mutation", -4.0, 0.0, self)
	# Schnell genug auch für --quick: sichtbar ist alles sofort, der Rest ist Bewegung.
	for label: Label in [mutation_name, description]:
		label.modulate.a = 0.25
		create_tween().tween_property(label, "modulate:a", 1.0, 0.3).set_delay(IMPACT - 0.2)


func _process(delta: float) -> void:
	_time += delta
	if _title == null:
		return
	_material.set_shader_parameter(&"time", _time)
	_material.set_shader_parameter(&"aspect", size.x / maxf(size.y, 1.0))
	_material.set_shader_parameter(&"impact", _time - IMPACT if _time >= IMPACT else -1.0)
	if not _hit and _time >= IMPACT:
		_hit = true
		PartyTheme.burst(self, _title.global_position + _title.size / 2.0, _title.size / 2.0, GREEN, 90)
	# Erst zitternd anschwellen, mit dem Schlag aufploppen, dann ruhig pulsieren
	_title.pivot_offset = _title.size / 2.0
	var size_now := 0.75 + 0.15 * minf(_time / IMPACT, 1.0)
	var tilt := sin(_time * 45.0) * 0.02 * minf(_time / IMPACT, 1.0)
	if _time >= IMPACT:
		var after := _time - IMPACT
		size_now = 1.0 + 0.35 * exp(-after * 6.0) + 0.02 * sin(after * 5.0)
		tilt = sin(after * 30.0) * 0.06 * exp(-after * 5.0)
	_title.scale = Vector2.ONE * size_now
	_title.rotation = tilt


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", PartyTheme.INK)
	label.add_theme_constant_override("outline_size", 8)
	return label
