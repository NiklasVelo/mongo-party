class_name PartyTheme
extends RefCounted
## Gemeinsames Aussehen aller Fenster, Knöpfe und Felder: dunkles Violett, Gold, runde Ecken. install()
## legt es über das Standard-Theme von Godot, es gilt damit überall, auch in den Anzeigen der
## Minispiele; eigene StyleBoxen (theme_override) gehen weiter vor.
## on_node_added gibt jedem Knopf Gefühl: Er federt unter der Maus, gibt beim Klick nach und tickt leise.
## Ausnahme für einen Knopf: Meta "ruhig" = true.

const TitleFont := preload("res://assets/fonts/title_font.tres")
const GlowShader := preload("res://core/shaders/vote_card.gdshader")

const GOLD := Color(1.0, 0.82, 0.25)
const VIOLET := Color(0.62, 0.4, 1.0)
const NIGHT := Color(0.11, 0.06, 0.19, 0.96)
const INK := Color(0.05, 0.02, 0.1)
const SOFT := Color(0.86, 0.84, 0.93)
const SILVER := Color(0.82, 0.87, 0.95)
const BRONZE := Color(0.9, 0.56, 0.3)
const QUIET := &"ruhig"


static func install() -> void:
	# Der Titelschrift fehlen ẞ und die rumänischen Ș ș Ț ț: dafür springt Godots eingebaute Schrift ein
	var title_font: Font = TitleFont
	title_font.fallbacks = [ThemeDB.fallback_font] as Array[Font]
	var theme := ThemeDB.get_default_theme()
	var panel := box(NIGHT, Color(VIOLET, 0.35), 2, 16)
	panel.shadow_color = Color(0, 0, 0, 0.4)
	panel.shadow_size = 12
	panel.shadow_offset = Vector2(0, 6)
	theme.set_stylebox("panel", "PanelContainer", panel)
	theme.set_stylebox("panel", "Panel", panel)
	var popup := box(Color(0.13, 0.08, 0.22, 1.0), Color(VIOLET, 0.5), 2, 8, 6, 6)
	theme.set_stylebox("panel", "PopupMenu", popup)
	theme.set_stylebox("hover", "PopupMenu", box(Color(VIOLET, 0.4), Color.TRANSPARENT, 0, 5))
	theme.set_stylebox("panel", "TooltipPanel", box(Color(0.08, 0.04, 0.15, 0.97), Color(GOLD, 0.6), 1, 7, 9, 5))
	for type: String in ["Button", "OptionButton", "MenuButton"]:
		theme.set_stylebox("normal", type, box(Color(0.25, 0.16, 0.42), Color(VIOLET, 0.55), 2, 10, 12, 5))
		theme.set_stylebox("hover", type, box(Color(0.36, 0.23, 0.6), GOLD, 2, 10, 12, 5))
		theme.set_stylebox("pressed", type, box(Color(0.52, 0.34, 0.12), GOLD, 2, 10, 12, 5))
		theme.set_stylebox("hover_pressed", type, box(Color(0.6, 0.4, 0.14), GOLD, 2, 10, 12, 5))
		theme.set_stylebox("disabled", type, box(Color(0.16, 0.13, 0.22, 0.7), Color(1, 1, 1, 0.1), 2, 10, 12, 5))
		theme.set_stylebox("focus", type, box(Color.TRANSPARENT, Color(1, 1, 1, 0.55), 2, 10))
		theme.set_color("font_color", type, Color(0.95, 0.93, 1.0))
		theme.set_color("font_hover_color", type, Color.WHITE)
		theme.set_color("font_pressed_color", type, Color(1.0, 0.93, 0.7))
		theme.set_color("font_hover_pressed_color", type, Color.WHITE)
	theme.set_stylebox("normal", "LineEdit", box(Color(0.05, 0.03, 0.1, 0.85), Color(VIOLET, 0.4), 2, 8, 10, 5))
	theme.set_stylebox("focus", "LineEdit", box(Color.TRANSPARENT, GOLD, 2, 8))
	theme.set_stylebox("read_only", "LineEdit", box(Color(0.1, 0.08, 0.15, 0.7), Color(1, 1, 1, 0.1), 2, 8, 10, 5))
	theme.set_color("caret_color", "LineEdit", GOLD)
	theme.set_color("selection_color", "LineEdit", Color(VIOLET, 0.6))
	var groove := box(Color(0.05, 0.03, 0.1, 0.9), Color(VIOLET, 0.3), 1, 5)
	groove.content_margin_top = 5
	groove.content_margin_bottom = 5
	theme.set_stylebox("slider", "HSlider", groove)
	theme.set_stylebox("grabber_area", "HSlider", box(VIOLET, Color.TRANSPARENT, 0, 5))
	theme.set_stylebox("grabber_area_highlight", "HSlider", box(GOLD, Color.TRANSPARENT, 0, 5))
	theme.set_stylebox("background", "ProgressBar", box(Color(0.05, 0.03, 0.1, 0.85), Color(VIOLET, 0.3), 1, 7))
	theme.set_stylebox("fill", "ProgressBar", box(GOLD, Color.TRANSPARENT, 0, 7))
	for type: String in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", type, box(Color(0, 0, 0, 0.25), Color.TRANSPARENT, 0, 5, 4, 4))
		theme.set_stylebox("grabber", type, box(Color(VIOLET, 0.55), Color.TRANSPARENT, 0, 5, 4, 4))
		theme.set_stylebox("grabber_highlight", type, box(Color(VIOLET, 0.85), Color.TRANSPARENT, 0, 5, 4, 4))
		theme.set_stylebox("grabber_pressed", type, box(GOLD, Color.TRANSPARENT, 0, 5, 4, 4))
	for type: String in ["HSeparator", "VSeparator"]:
		var line := StyleBoxLine.new()
		line.color = Color(VIOLET, 0.45)
		line.thickness = 2
		line.vertical = type == "VSeparator"
		theme.set_stylebox("separator", type, line)


static func box(fill: Color, border: Color, width: int, radius: int, side := 0.0, top := 0.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	if side > 0.0:
		style.content_margin_left = side
		style.content_margin_right = side
	if top > 0.0:
		style.content_margin_top = top
		style.content_margin_bottom = top
	return style


## Beschriftung in der Titelschrift mit dunklem Rand.
static func title(text: String, font_size: int, color := GOLD) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	make_title(label, font_size, color)
	return label


static func make_title(label: Label, font_size: int, color := GOLD) -> void:
	label.add_theme_font_override("font", TitleFont)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", INK)
	label.add_theme_constant_override("outline_size", maxi(6, font_size / 4))


static func text(content: String, font_size: int, color := SOFT) -> Label:
	var label := Label.new()
	label.text = content
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", INK)
	label.add_theme_constant_override("outline_size", 5)
	return label


## Lange Namen nicht abschneiden: Schrift verkleinern, bis der Name in eine Zeile passt,
## sonst in kleinster Größe auf höchstens zwei Zeilen umbrechen.
static func fit_name(label: Label, max_size: int) -> void:
	var width := label.size.x
	if width <= 1.0:
		return
	var font := label.get_theme_font("font")
	var min_size := 12
	var font_size := max_size
	while font_size > min_size and font.get_string_size(label.atr(label.text), HORIZONTAL_ALIGNMENT_LEFT, -1,
			font_size).x > width:
		font_size -= 1
	var fits := font.get_string_size(label.atr(label.text), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width
	label.add_theme_font_size_override("font_size", font_size)
	var wrap := TextServer.AUTOWRAP_OFF if fits else TextServer.AUTOWRAP_WORD_SMART
	if label.autowrap_mode != wrap:
		label.autowrap_mode = wrap
		label.max_lines_visible = -1 if fits else 2


## Dasselbe für eine Beschriftung, deren Breite erst der Container bestimmt.
static func keep_name_fitting(label: Label) -> void:
	var fit := fit_name.bind(label, label.get_theme_font_size("font_size"))
	label.resized.connect(fit)


## Leuchtrahmen mit umlaufendem Licht um ein Feld (derselbe wie an den Karten der Abstimmung). Folgt
## Größe, Skalierung und Deckkraft des Felds. active 0 = dezent, 1 = kräftig.
static func glow(target: Control, tint := VIOLET, active := 0.25, radius := 16.0) -> ShaderMaterial:
	const MARGIN := 40.0
	var holder := Node2D.new() # kein Control: Container ordnen es nicht mit an
	holder.name = "Glow"
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.position = -Vector2.ONE * MARGIN
	var material := ShaderMaterial.new()
	material.shader = GlowShader
	material.set_shader_parameter(&"margin", MARGIN)
	material.set_shader_parameter(&"radius", radius)
	material.set_shader_parameter(&"tint", tint)
	material.set_shader_parameter(&"active", active)
	material.set_shader_parameter(&"self_time", true)
	rect.material = material
	holder.add_child(rect)
	target.add_child(holder)
	var fit := func() -> void:
		rect.size = target.size + Vector2.ONE * MARGIN * 2.0
		material.set_shader_parameter(&"rect_size", rect.size)
	target.resized.connect(fit)
	fit.call()
	return material


## Fenster (Einstellungen, Konto, Spind …): Leuchtrahmen und ein kleiner Auftritt.
static func window(panel: Control) -> void:
	glow(panel, VIOLET, 0.45)
	panel.modulate.a = 0.0
	panel.ready.connect(func() -> void:
		panel.pivot_offset = panel.size / 2.0
		panel.scale = Vector2.ONE * 0.94
		var tween := panel.create_tween().set_parallel()
		tween.tween_property(panel, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(panel, "modulate:a", 1.0, 0.14), CONNECT_ONE_SHOT)


## Verdunkelung hinter einem Fenster als Milchglas (core/shaders/glass.gdshader).
static func make_glass(rect: ColorRect, darkness := 0.55) -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://core/shaders/glass.gdshader")
	material.set_shader_parameter(&"darkness", darkness)
	rect.material = material


## Fläche hinter einem Fenster, dessen Wurzel ein Container ist (der sie sonst auf Größe 0 zusammenschiebt).
static func behind(rect: ColorRect, root: Control) -> Node2D:
	var holder := Node2D.new()
	holder.add_child(rect)
	var fit := func() -> void: rect.size = root.size
	root.resized.connect(fit)
	fit.call_deferred()
	return holder


## Von oben hereinfallen und kurz nachfedern (für Überschriften ohne Container).
static func drop_in(node: Control, delay := 0.0) -> void:
	var goal := node.position.y
	node.position.y = goal - 160.0
	node.modulate.a = 0.0
	var tween := node.create_tween().set_parallel()
	tween.tween_property(node, "position:y", goal, 0.5).set_delay(delay) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "modulate:a", 1.0, 0.15).set_delay(delay)


## Aus der Mitte aufploppen.
static func pop(node: Control, from := 1.5, time := 0.4) -> void:
	node.pivot_offset = node.size / 2.0
	node.scale = Vector2.ONE * from
	node.create_tween().tween_property(node, "scale", Vector2.ONE, time) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Funken aus einer Fläche (Siegerzeile, Gewinnerkarte …). Räumt sich selbst weg.
static func burst(parent: Node, at: Vector2, extents: Vector2, tint: Color, amount := 50) -> CPUParticles2D:
	var sparks := CPUParticles2D.new()
	sparks.emitting = false
	sparks.one_shot = true
	sparks.explosiveness = 0.95
	sparks.amount = amount
	sparks.lifetime = 1.2
	sparks.position = at
	sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	sparks.emission_rect_extents = extents
	sparks.spread = 180.0
	sparks.gravity = Vector2(0, 600)
	sparks.initial_velocity_min = 100.0
	sparks.initial_velocity_max = 420.0
	sparks.angular_velocity_min = -400.0
	sparks.angular_velocity_max = 400.0
	sparks.scale_amount_min = 3.0
	sparks.scale_amount_max = 7.0
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	ramp.colors = PackedColorArray([Color.WHITE, tint, GOLD])
	sparks.color_initial_ramp = ramp
	parent.add_child(sparks)
	sparks.emitting = true
	sparks.finished.connect(sparks.queue_free)
	return sparks


static func on_node_added(node: Node) -> void:
	if not node is Button or node.has_meta(&"gefuehl"):
		return
	node.set_meta(&"gefuehl", true)
	var button: Button = node
	button.mouse_entered.connect(func() -> void:
		if not button.disabled and not button.has_meta(QUIET):
			_swell(button, 1.04, 0.12)
			Sfx.play("lampe_tick", -24.0, 0.0, button, 1.4))
	button.mouse_exited.connect(func() -> void: _swell(button, 1.0, 0.15))
	button.button_down.connect(func() -> void:
		if not button.has_meta(QUIET):
			_swell(button, 0.95, 0.05))
	button.button_up.connect(func() -> void:
		if not button.has_meta(QUIET):
			_swell(button, 1.04 if button.is_hovered() else 1.0, 0.25))
	button.pressed.connect(func() -> void:
		if button.is_inside_tree() and not button.has_meta(QUIET):
			Sfx.play("lampe_klick", -18.0, 0.04, button.get_tree().root))


static func _swell(button: Button, to: float, time: float) -> void:
	if not button.is_inside_tree() or is_equal_approx(button.scale.x, to):
		return
	button.pivot_offset = button.size / 2.0
	button.create_tween().tween_property(button, "scale", Vector2.ONE * to, time) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
