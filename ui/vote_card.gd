extends Control
## Eine Karte der Abstimmung (ui/vote_screen.gd): Bild mit Gewinnchance, Name und Beschreibung des Minispiels,
## darunter die Köpfe aller, die dafür gestimmt haben. Die Karte federt zu ihrem Ziel (target_*), kippt unter
## der Maus und trägt einen Leuchtrahmen aus core/shaders/vote_card.gdshader.

signal chosen

const TITLE_FONT := preload("res://assets/fonts/title_font.tres")
const CardShader := preload("res://core/shaders/vote_card.gdshader")
const FaceThumbs := preload("res://ui/face_thumbs.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const SIZE := Vector2(340, 440)
const PICTURE := Vector2(316, 178)
const GLOW := 40.0
const CHIP := 48.0
const BADGE := Vector2(104, 46)
const BAR := 7.0
## So viele Gesichter passen nebeneinander; mehr stehen in zwei Reihen (dann ohne Namen).
const PER_ROW := 6

## Zeichnet die Gesichter (gehört dem Abstimmungsbildschirm)
var faces: FaceThumbs
var target_position := Vector2.ZERO
var target_scale := 1.0
var target_alpha := 1.0
var target_turn := 0.0
## Grau und zurückgenommen (nicht gewählt)
var faded := false
## Gewinnchance (0 bis 1), die Anzeige zählt dorthin
var chance := 0.0:
	set(value):
		if not is_equal_approx(value, chance):
			_pop = 1.0
		chance = value
## Eigene Stimme liegt hier bzw. das Licht der Auslosung steht hier
var active := false
var clickable := true
var flash := 0.0

var _time := 0.0
var _velocity := Vector2.ZERO
var _hover := false
var _active_shown := 0.0
var _material := ShaderMaterial.new()
var _chips: Dictionary = {} # Spieler-ID -> Control
var _chip_row := Control.new()
var _count: Label
var _chance_shown := 0.0
var _pop := 0.0 # Prozentzahl hüpft, wenn sie sich ändert
var _badge := Panel.new()
var _percent: Label
var _bar := ColorRect.new()


func setup(info: MinigameInfo, tint: Color) -> void:
	size = SIZE
	pivot_offset = SIZE / 2.0
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(func() -> void:
		_hover = true
		if clickable:
			Sfx.play("lampe_tick", -16.0, 0.0, self, 1.3))
	mouse_exited.connect(func() -> void: _hover = false)
	focus_entered.connect(mouse_entered.emit)
	focus_exited.connect(mouse_exited.emit)
	MenuPad.reach(self)
	var body := Panel.new()
	body.size = SIZE
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.06, 0.19, 0.97)
	style.set_corner_radius_all(18)
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 14
	style.shadow_offset = Vector2(0, 8)
	body.add_theme_stylebox_override("panel", style)
	add_child(body)
	var picture := TextureRect.new()
	picture.texture = info.get_preview()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.position = Vector2((SIZE.x - PICTURE.x) / 2.0, 12)
	picture.size = PICTURE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)
	var title := _label(info.title, 30, tint.lightened(0.35))
	title.add_theme_font_override("font", TITLE_FONT)
	title.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.1))
	title.add_theme_constant_override("outline_size", 8)
	title.position = Vector2(10, 198)
	title.size = Vector2(SIZE.x - 20, 40)
	# Lange Namen kleiner statt umgebrochen
	while title.get_theme_font_size("font_size") > 17 and TITLE_FONT.get_string_size(tr(info.title),
			HORIZONTAL_ALIGNMENT_LEFT, -1, title.get_theme_font_size("font_size")).x > SIZE.x - 30:
		title.add_theme_font_size_override("font_size", title.get_theme_font_size("font_size") - 1)
	add_child(title)
	var text := _label(info.description, 14, Color(0.86, 0.84, 0.93))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	text.position = Vector2(18, 240)
	text.size = Vector2(SIZE.x - 36, 84)
	# Lange Beschreibungen kleiner statt abgeschnitten
	var font := ThemeDB.fallback_font
	for font_size in [14, 13, 12, 11]:
		text.add_theme_font_size_override("font_size", font_size)
		text.max_lines_visible = int(text.size.y / font.get_height(font_size))
		if font.get_multiline_string_size(tr(info.description), HORIZONTAL_ALIGNMENT_LEFT, text.size.x, font_size).y <= text.size.y:
			break
	add_child(text)
	_chip_row.position = Vector2(0, 328)
	_chip_row.size = Vector2(SIZE.x, CHIP * 2.0)
	_chip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_chip_row)
	_count = _label("", 26, Color.WHITE)
	_count.add_theme_font_override("font", TITLE_FONT)
	_count.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.1))
	_count.add_theme_constant_override("outline_size", 10)
	_count.position = Vector2(20, 18)
	_count.size = Vector2(70, 34)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_child(_count)
	# Gewinnchance: Prozent oben rechts auf dem Bild, Balken an seiner Unterkante
	var badge_style := StyleBoxFlat.new()
	badge_style.bg_color = Color(0.07, 0.03, 0.13, 0.88)
	badge_style.set_corner_radius_all(12)
	badge_style.border_color = tint
	badge_style.set_border_width_all(2)
	_badge.add_theme_stylebox_override("panel", badge_style)
	_badge.position = Vector2(picture.position.x + PICTURE.x - BADGE.x - 8, picture.position.y + 8)
	_badge.size = BADGE
	_badge.pivot_offset = BADGE / 2.0
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_badge)
	_percent = _label("", 30, Color.WHITE)
	_percent.add_theme_font_override("font", TITLE_FONT)
	_percent.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_percent.size = BADGE
	_badge.add_child(_percent)
	var track := ColorRect.new()
	track.color = Color(0.07, 0.03, 0.13, 0.8)
	track.position = picture.position + Vector2(0, PICTURE.y - BAR)
	track.size = Vector2(PICTURE.x, BAR)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(track)
	_bar.color = tint
	_bar.position = track.position
	_bar.size = Vector2(0, BAR)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)
	var frame := ColorRect.new()
	frame.position = -Vector2.ONE * GLOW
	frame.size = SIZE + Vector2.ONE * GLOW * 2.0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material.shader = CardShader
	_material.set_shader_parameter(&"rect_size", frame.size)
	_material.set_shader_parameter(&"margin", GLOW)
	_material.set_shader_parameter(&"tint", tint)
	frame.material = _material
	add_child(frame)


func _gui_input(event: InputEvent) -> void:
	if clickable and (event.is_action_pressed("ui_accept")
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)):
		chosen.emit()
		accept_event()


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	_time += delta
	# Feder zum Ziel: schwingt einmal leicht über
	_velocity += (target_position - position) * 190.0 * delta
	_velocity *= exp(-17.0 * delta)
	position += _velocity * delta
	var hovering := _hover and clickable
	var tilt := clampf((get_local_mouse_position().x / SIZE.x - 0.5) * 0.09, -0.045, 0.045) if hovering and not has_focus() else 0.0
	var weight := 1.0 - exp(-12.0 * delta)
	rotation = lerp_angle(rotation, target_turn + tilt + clampf(_velocity.x * 0.00012, -0.2, 0.2), weight)
	var grow := target_scale * (1.05 if hovering else 1.0) * (1.02 if active else 1.0)
	scale = scale.lerp(Vector2.ONE * grow, weight)
	modulate = modulate.lerp(Color(0.42, 0.40, 0.5, target_alpha) if faded else Color(1, 1, 1, target_alpha), weight)
	_active_shown = lerpf(_active_shown, 1.0 if active else (0.35 if hovering else 0.0), weight)
	flash = maxf(0.0, flash - delta * 2.5)
	_material.set_shader_parameter(&"time", _time)
	_material.set_shader_parameter(&"active", _active_shown)
	_material.set_shader_parameter(&"flash", flash)
	_chance_shown = move_toward(lerpf(_chance_shown, chance, weight), chance, delta * 0.1)
	_percent.text = "%d %%" % roundi(_chance_shown * 100.0)
	_bar.size.x = PICTURE.x * _chance_shown
	_pop = maxf(0.0, _pop - delta * 3.5)
	_badge.scale = Vector2.ONE * (1.0 + 0.28 * sin(_pop * PI))
	# Gesichter: eine Reihe mit Namen, ab sieben zwei Reihen ohne
	var ids := _chips.keys()
	var crowded := ids.size() > PER_ROW
	var per_row := maxi(ceili(ids.size() / 2.0) if crowded else ids.size(), 1)
	var step := CHIP + 4.0
	for i in ids.size():
		var chip: Control = _chips[ids[i]]
		var row := i / per_row
		var in_row := mini(per_row, ids.size() - row * per_row)
		var goal := Vector2((SIZE.x - CHIP - step * (in_row - 1)) / 2.0 + (i % per_row) * step,
				row * (CHIP + 3.0) if crowded else 14.0)
		chip.position = chip.position.lerp(goal, weight)
		chip.get_node("Tag").visible = not crowded


## Ein Stups, wenn das Licht der Auslosung hier landet.
func nudge(strength: float) -> void:
	_velocity.y -= 260.0 * strength
	flash = maxf(flash, 0.35 * strength)


## Wer gerade für diese Karte stimmt; neue Köpfe ploppen auf. Wer während der Auslosung gegangen ist, zählt
## mit, bekommt aber keinen neuen Kopf mehr.
func set_voters(ids: Array) -> void:
	for id: int in _chips.keys():
		if not ids.has(id):
			_chips[id].queue_free()
			_chips.erase(id)
	for id: int in ids:
		if not _chips.has(id) and NetworkManager.players.has(id):
			var chip := _make_chip(id)
			_chips[id] = chip
			_chip_row.add_child(chip)
			chip.position.x = (SIZE.x - CHIP) / 2.0
			chip.pivot_offset = Vector2.ONE * CHIP / 2.0
			chip.scale = Vector2.ZERO
			chip.create_tween().tween_property(chip, "scale", Vector2.ONE, 0.35) \
					.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_count.text = "×%d" % ids.size() if not ids.is_empty() else ""


## Gesicht der Spielfigur mit Hut, Maske und Bart (face_thumbs.gd) auf einer dunklen Plakette in Spielerfarbe,
## bei einem selbst mit weißem Rand; Name darunter.
func _make_chip(id: int) -> Control:
	var chip := Control.new()
	chip.size = Vector2.ONE * CHIP
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var color := NetworkManager.get_player_color(id)
	var own := id == NetworkManager.local_id()
	var box := StyleBoxFlat.new()
	box.bg_color = color.darkened(0.62)
	box.border_color = Color.WHITE if own else color
	box.set_border_width_all(3 if own else 2)
	box.set_corner_radius_all(12)
	chip.draw.connect(func() -> void:
		chip.draw_style_box(box, Rect2(Vector2.ZERO, chip.size)))
	var face := TextureRect.new()
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.position = Vector2(3, 3)
	face.size = Vector2.ONE * (CHIP - 6.0)
	chip.add_child(face)
	if faces:
		faces.fill(face, id)
	var tag := _label(NetworkManager.get_player_name(id), 11, Color.WHITE)
	Loc.raw(tag)
	tag.name = "Tag"
	tag.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tag.position = Vector2(-1, CHIP)
	tag.size = Vector2(CHIP + 2, 16)
	chip.add_child(tag)
	return chip


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
