extends Control
## Eine Zeile einer Rangliste (Ergebnis, Zwischenstand, Warten): Medaille mit Platz, Gesicht, Name und Punkte
## auf einer Leiste in Spielerfarbe, dahinter ein leuchtender Balken (share). Die Zeile federt zu
## target_position, so tauschen Zeilen sichtbar die Plätze.

const BarShader := preload("res://core/shaders/shine_bar.gdshader")
const FaceThumbs := preload("res://ui/face_thumbs.gd")

var target_position := Vector2.ZERO
var place := 0 # 0 = nicht gewertet
var color := Color.WHITE
var own := false
## Anteil 0..1 des Balkens; wächst weich mit.
var share := 0.0
## Plätze gutgemacht (> 0) oder verloren, 0 = kein Pfeil.
var moved := 0
var name_label: Label
var value_label: Label

var _velocity := Vector2.ZERO
var _share_shown := 0.0
var _bar := ColorRect.new()
var _bar_material := ShaderMaterial.new()
var _face := TextureRect.new()
var _back := StyleBoxFlat.new()
var _arrow_age := 0.0


func setup(player_name: String, player_color: Color, row_size: Vector2, faces: FaceThumbs, active := true) -> void:
	size = row_size
	pivot_offset = size / 2.0
	color = player_color
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 1.0 if active else 0.5
	var id := id_of(player_name)
	own = id != 0 and id == NetworkManager.local_id()
	_back.bg_color = Color(0.12, 0.07, 0.21, 0.94).lerp(color, 0.1)
	_back.border_color = Color(color, 0.75)
	_back.border_width_left = 6
	if own:
		mark_own()
	_back.set_corner_radius_all(int(minf(size.y * 0.3, 14.0)))
	_back.shadow_color = Color(0, 0, 0, 0.35)
	_back.shadow_size = 5
	_back.shadow_offset = Vector2(0, 3)
	_bar_material.shader = BarShader
	_bar_material.set_shader_parameter(&"tint", Color(color, 0.42))
	_bar_material.set_shader_parameter(&"strength", 0.7)
	_bar_material.set_shader_parameter(&"radius", _back.corner_radius_top_left * 0.8)
	_bar.material = _bar_material
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.position = Vector2(6, 3)
	add_child(_bar)
	var h := size.y
	_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_face.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.position = Vector2(h + 12.0, 2)
	_face.size = Vector2.ONE * (h - 4.0)
	add_child(_face)
	if faces and id != 0:
		faces.fill(_face, id)
	var font_size := int(clampf(h * 0.46, 15.0, 24.0))
	name_label = PartyTheme.text(player_name, font_size, Color.WHITE)
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.position = Vector2(h * 2.0 + 18.0, 0)
	name_label.size = Vector2(size.x - h * 2.0 - 150.0, h)
	Loc.raw(name_label)
	add_child(name_label)
	value_label = PartyTheme.title("", font_size + 4, Color.WHITE)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value_label.position = Vector2(size.x - 134.0, 2)
	value_label.size = Vector2(118, h)
	value_label.pivot_offset = Vector2(100, h / 2.0)
	add_child(value_label)


## Weißer Rahmen: Das bin ich (bzw. mein Team).
func mark_own() -> void:
	own = true
	_back.border_color = Color.WHITE
	_back.set_border_width_all(2)
	_back.border_width_left = 6


## Höhe, nach der sich die Medaille richtet; in hohen Zeilen (Teams) bleibt sie klein.
func _head() -> float:
	return minf(size.y, 64.0)


static func id_of(player_name: String) -> int:
	for id: int in NetworkManager.players:
		if NetworkManager.get_player_name(id).to_lower() == player_name.to_lower():
			return id
	return 0


## Sofort an Ort und Stelle, ohne Bewegung.
func snap() -> void:
	position = target_position
	_velocity = Vector2.ZERO
	_share_shown = share


func show_move(places: int) -> void:
	moved = places
	_arrow_age = 0.0


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	_velocity += (target_position - position) * 170.0 * delta
	_velocity *= exp(-16.0 * delta)
	position += _velocity * delta
	rotation = clampf(_velocity.x * 0.00003, -0.05, 0.05)
	_share_shown = lerpf(_share_shown, share, 1.0 - exp(-5.0 * delta))
	_arrow_age += delta
	var width := (size.x - 9.0) * clampf(_share_shown, 0.0, 1.0)
	_bar.visible = width > 14.0
	_bar.size = Vector2(maxf(width, 14.0), size.y - 6.0)
	_bar_material.set_shader_parameter(&"rect_size", _bar.size)
	queue_redraw()


func _draw() -> void:
	draw_style_box(_back, Rect2(Vector2.ZERO, size))
	_draw_medal()
	if moved != 0:
		_draw_arrow()


func _draw_medal() -> void:
	var middle := Vector2(_head() * 0.5 + 10.0, size.y * 0.5)
	var radius := _head() * 0.4
	var metal: Color = [Color(0.3, 0.22, 0.45), PartyTheme.GOLD, PartyTheme.SILVER, PartyTheme.BRONZE][place if place in [1, 2, 3] else 0]
	draw_circle(middle, radius, metal.darkened(0.35))
	draw_circle(middle, radius * 0.84, metal)
	if place in [1, 2, 3]: # Lichtreflex wandert über die Medaille
		var a := Time.get_ticks_msec() / 1000.0 * 1.3 + place
		draw_arc(middle, radius * 0.68, a, a + 1.1, 10, Color(1, 1, 1, 0.65), 2.5, true)
	var text := str(place) if place > 0 else "–"
	var font_size := int(radius * 1.15)
	var width := PartyTheme.TitleFont.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(PartyTheme.TitleFont, middle + Vector2(-width / 2.0, font_size * 0.24), text, HORIZONTAL_ALIGNMENT_LEFT,
			-1, font_size, PartyTheme.INK if place in [1, 2, 3] else Color.WHITE)


## Pfeil neben den Punkten: grün nach oben, rot nach unten, mit der Zahl der Plätze.
func _draw_arrow() -> void:
	var grow := minf(_arrow_age / 0.25, 1.0)
	var up := moved > 0
	var tint := Color(0.4, 1.0, 0.5) if up else Color(1.0, 0.42, 0.4)
	var middle := Vector2(size.x + 22.0, size.y / 2.0 + sin(_arrow_age * 5.0) * 2.0 * (-1.0 if up else 1.0))
	var r := 9.0 * grow
	var dir := -1.0 if up else 1.0
	draw_colored_polygon(PackedVector2Array([middle + Vector2(0, dir * r), middle + Vector2(-r, -dir * r * 0.6),
			middle + Vector2(r, -dir * r * 0.6)]), tint)
	draw_string_outline(PartyTheme.TitleFont, middle + Vector2(14, 7), str(absi(moved)), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 6, PartyTheme.INK)
	draw_string(PartyTheme.TitleFont, middle + Vector2(14, 7), str(absi(moved)), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, tint)
