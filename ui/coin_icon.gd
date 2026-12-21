extends Control
## Mongo-Münze, gezeichnet (die Schrift des Spiels kennt kein Münzzeichen): geriffelter Rand,
## goldene Fläche mit Glanz, geprägtes „M“ in der Titelschrift. Ab und zu läuft ein Glitzern drüber.
## Große Münzen (big, z. B. Battle Pass) zeichnen das Gold mit einem laufenden Shader
## (core/shaders/coin_gold.gdshader); nur das geprägte M kommt von hier und fängt das Licht.

const TitleFont := preload("res://assets/fonts/title_font.tres")
const RIM_DARK := Color(0.55, 0.32, 0.04)
const RIM := Color(0.86, 0.58, 0.1)
const FACE := Color(1.0, 0.8, 0.22)
const FACE_LIGHT := Color(1.0, 0.93, 0.55)
const EMBOSS := Color(0.68, 0.42, 0.04)
## Sekunden zwischen zwei Glitzern; 0 = nie.
const GLINT_EVERY := 4.0
const GLINT_TIME := 0.5
const GoldShader := preload("res://core/shaders/coin_gold.gdshader")

var big := false
var _time := 0.0
var _gold: ColorRect # nur big: Fläche mit Shader
var _material: ShaderMaterial
var _emboss: Control # nur big: geprägtes M über dem Shader


func _ready() -> void:
	custom_minimum_size = Vector2(56, 56) if big else Vector2(30, 30)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_time = randf() * GLINT_EVERY # nicht alle Münzen glitzern gleichzeitig
	if big:
		_time = randf() * 100.0
		_material = ShaderMaterial.new()
		_material.shader = GoldShader
		_gold = ColorRect.new()
		_gold.material = _material
		_gold.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_gold)
		_emboss = Control.new()
		_emboss.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_emboss.draw.connect(_draw_emboss)
		add_child(_emboss)
		resized.connect(_fit_square)
		_fit_square()


func _process(delta: float) -> void:
	if big:
		_time += delta
		_material.set_shader_parameter(&"time", _time)
		_emboss.queue_redraw()
		return
	_time = fmod(_time + delta, GLINT_EVERY)
	if _time < GLINT_TIME + delta:
		queue_redraw()


## Shader-Fläche und M als Quadrat mittig (die Münze bleibt rund, egal wie breit die Fläche ist)
func _fit_square() -> void:
	var side := minf(size.x, size.y)
	var rect := Rect2((size - Vector2(side, side)) / 2.0, Vector2(side, side))
	for child: Control in [_gold, _emboss]:
		child.position = rect.position
		child.size = rect.size


## Geprägtes M auf der Shader-Münze: heller Rand zeigt zum wandernden Licht des Shaders
func _draw_emboss() -> void:
	var c := _emboss.size / 2.0
	var r := c.x * 0.95
	var font_size := int(r * 1.05)
	var text_size := TitleFont.get_string_size("M", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var pos := c + Vector2(-text_size.x / 2.0, font_size * 0.21)
	var orbit := Vector2.from_angle(_time * 0.6) # wie „orbit“ im Shader
	var depth := maxf(1.0, r * 0.05)
	_emboss.draw_string(TitleFont, pos + orbit * depth, "M", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
			Color(FACE_LIGHT, 0.9))
	_emboss.draw_string(TitleFont, pos - orbit * depth, "M", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
			Color(RIM_DARK, 0.8))
	_emboss.draw_string(TitleFont, pos, "M", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, EMBOSS)


func _draw() -> void:
	if big:
		return
	var r := minf(size.x, size.y) / 2.0 - 1.0
	var c := size / 2.0
	# Schatten, Rand mit Riffeln
	draw_circle(c + Vector2(0, r * 0.08), r, Color(0, 0, 0, 0.35))
	draw_circle(c, r, RIM_DARK)
	draw_circle(c, r * 0.93, RIM)
	var ticks := 24 if big else 16
	for i in ticks:
		var a := TAU * i / ticks
		var dir := Vector2.from_angle(a)
		draw_line(c + dir * r * 0.8, c + dir * r * 0.92, RIM_DARK, maxf(1.0, r * 0.06), true)
	# Fläche: dunkler Ring, dann helle Mitte mit Lichtfleck oben links
	draw_circle(c, r * 0.78, RIM_DARK)
	draw_circle(c, r * 0.74, FACE)
	draw_circle(c + Vector2(-r, -r) * 0.16, r * 0.5, FACE.lerp(FACE_LIGHT, 0.5))
	draw_circle(c + Vector2(-r, -r) * 0.26, r * 0.26, FACE_LIGHT)
	# Geprägtes M: heller Rand unten rechts, dunkle Prägung darüber
	var font_size := int(r * 1.05)
	var text_size := TitleFont.get_string_size("M", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	# Grundlinie so, dass die Großbuchstabenhöhe mittig sitzt (gemessen; berücksichtigt
	# baseline_offset der Titelschrift-Variante)
	var pos := c + Vector2(-text_size.x / 2.0, font_size * 0.21)
	draw_string(TitleFont, pos + Vector2(1, 1) * maxf(1.0, r * 0.05), "M", HORIZONTAL_ALIGNMENT_LEFT, -1,
			font_size, FACE_LIGHT)
	draw_string(TitleFont, pos, "M", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, EMBOSS)
	# Glanzbogen oben links
	draw_arc(c, r * 0.62, PI * 1.08, PI * 1.42, 12, Color(1, 1, 1, 0.55), maxf(1.0, r * 0.09), true)
	# Glitzern: Stern, der kurz aufblitzt
	if _time < GLINT_TIME:
		var t := _time / GLINT_TIME
		var strength := sin(t * PI)
		var spot := c + Vector2(r * 0.42, -r * 0.42)
		var length := r * 0.55 * strength
		var glint := Color(1, 1, 1, 0.9 * strength)
		draw_line(spot - Vector2(length, 0), spot + Vector2(length, 0), glint, maxf(1.0, r * 0.08), true)
		draw_line(spot - Vector2(0, length), spot + Vector2(0, length), glint, maxf(1.0, r * 0.08), true)
		draw_circle(spot, r * 0.1 * strength, glint)
