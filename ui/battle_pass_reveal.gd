extends CanvasLayer
## Effekte über dem Battle-Pass-Fenster: Funken an der Leiste, aufleuchtende Karte und die
## Belohnung, die groß in der Bildschirmmitte schwebt, bis man sie per Klick abholt.

const BattlePass := preload("res://core/battle_pass/battle_pass.gd")
const Unlockable := preload("res://core/unlockable.gd")
const CosmeticThumbs := preload("res://ui/cosmetic_thumbs.gd")
const CoinIcon := preload("res://ui/coin_icon.gd")
const TitleFont := preload("res://assets/fonts/title_font.tres")

const PICTURE := Vector2(576, 336)
const FLY_TIME := 0.7

## Belohnung angeklickt und eingesammelt. all: gleich alle wartenden.
signal claimed(all: bool)

## Schwebt gerade eine Belohnung?
var showing := false

var _thumbs: CosmeticThumbs
var _glow: Glow
var _sparks: Sparks
var _stage: Control
var _rays: Rays
var _picture: Control
var _texts: VBoxContainer
var _click: Button
var _all: Button
var _from := Rect2()
var _fly := 0.0 # 0 = noch auf der Karte, 1 = in der Mitte
var _time := 0.0
var _color := Color.WHITE


func _init() -> void:
	layer = 55 # über den Screens und dem Emote-Rad, unter der Freischalt-Meldung


func _ready() -> void:
	_thumbs = CosmeticThumbs.new()
	_thumbs.detail = 3
	add_child(_thumbs)
	_glow = Glow.new()
	_glow.material = additive()
	_add_full(_glow, self)
	_stage = Control.new()
	_add_full(_stage, self)
	_stage.visible = false
	var dark := ColorRect.new()
	dark.color = Color(0.02, 0.01, 0.05, 0.94)
	_add_full(dark, _stage)
	_rays = Rays.new()
	_rays.material = additive()
	_add_full(_rays, _stage)
	_texts = VBoxContainer.new()
	_texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texts.add_theme_constant_override("separation", 4)
	_stage.add_child(_texts)
	_click = Button.new()
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		_click.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_click.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_stage.add_child(_click)
	_click.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_click.pressed.connect(_collect.bind(false))
	_all = Button.new()
	_all.text = "Alle abholen"
	_stage.add_child(_all)
	_all.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	_all.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_all.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_all.pressed.connect(_collect.bind(true))
	# _click füllt das ganze Bild, von selbst findet das Steuerkreuz den Knopf darin nicht
	_click.focus_neighbor_right = _click.get_path_to(_all)
	_click.focus_neighbor_bottom = _click.get_path_to(_all)
	_all.focus_neighbor_left = _all.get_path_to(_click)
	_all.focus_neighbor_top = _all.get_path_to(_click)
	_sparks = Sparks.new()
	_sparks.material = additive()
	_add_full(_sparks, self)


## Dunkle Bühne mit der Belohnung; sichtbar, solange eine schwebt.
func stage() -> Control:
	return _stage


## Funken an einer Stelle des Bildschirms.
func burst(pos: Vector2, color: Color, count: int, speed := 260.0) -> void:
	_sparks.burst(pos, color, count, speed)


## Fläche (Karte) aufleuchten lassen.
func light_up(rect: Rect2, color: Color, time: float) -> void:
	_glow.rect = rect
	_glow.color = color
	var tween := _glow.create_tween()
	tween.tween_property(_glow, "strength", 1.0, time).set_trans(Tween.TRANS_SINE)
	tween.tween_property(_glow, "strength", 0.0, 0.3)


## Belohnung von from (ihrer Karte) in die Mitte schweben lassen. Danach kommt claimed.
## coins: alle Münzen der Stufe. extra: so viele davon gibt es zum Stück dazu; der Rest ist der Ersatz für
## ein schon vorhandenes Stück (oder ohne Stück die Belohnung selbst).
func reveal(header: String, cosmetic: Unlockable, coins: int, more: bool, from: Rect2, extra := 0) -> void:
	showing = true
	_from = from
	_fly = 0.0
	_time = 0.0
	_color = cosmetic.rarity_color() if cosmetic else Color(1.0, 0.82, 0.2)
	if cosmetic:
		var rect := TextureRect.new()
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_thumbs.fill(rect, cosmetic, false)
		_picture = rect
	else:
		var coin := CoinIcon.new()
		coin.big = true
		_picture = coin
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_picture)
	_stage.move_child(_picture, _rays.get_index() + 1)
	_picture.size = PICTURE if cosmetic else Vector2(220, 220)
	_picture.pivot_offset = _picture.size / 2.0
	for child in _texts.get_children():
		_texts.remove_child(child)
		child.queue_free()
	_add_text(header, 24, Color.WHITE)
	_add_text(cosmetic.title if cosmetic else BattlePass.coins_text(coins), 46, _color, true)
	if cosmetic:
		_add_text(cosmetic.rarity_name(), 20, _color)
		_add_text(tr("Hast du schon, dafür gibt es %s") % BattlePass.coins_text(coins - extra) if coins > extra
				else cosmetic.description, 16, Color(0.85, 0.85, 0.95))
		if extra > 0:
			_add_text(tr("Dazu %s") % BattlePass.coins_text(extra), 20, Color(1.0, 0.82, 0.2))
	_add_text("Klicken zum Abholen", 18, Color(1.0, 0.82, 0.2))
	_texts.modulate.a = 0.0
	_rays.color = _color
	_stage.modulate.a = 0.0
	_stage.visible = true
	_all.visible = more
	_click.disabled = true
	_all.disabled = true
	_place()
	var tween := create_tween()
	tween.tween_property(_stage, "modulate:a", 1.0, 0.25)
	tween.parallel().tween_property(self, "_fly", 1.0, FLY_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void:
		Sfx.play("checkpoint", -4.0)
		burst(_center(), _color, 90, 520.0)
		_click.disabled = false
		_all.disabled = false
		_click.grab_focus())
	tween.tween_property(_texts, "modulate:a", 1.0, 0.25)


func _collect(all: bool) -> void:
	if not showing or _click.disabled:
		return
	_click.disabled = true
	_all.disabled = true
	Sfx.play("item", -2.0)
	burst(_center(), _color.lightened(0.3), 140, 700.0)
	var tween := create_tween().set_parallel()
	tween.tween_property(_picture, "modulate:a", 0.0, 0.25)
	tween.tween_property(_stage, "modulate:a", 0.0, 0.35)
	await tween.finished
	_stage.visible = false
	_picture.queue_free()
	_picture = null
	showing = false
	claimed.emit(all)


func _process(delta: float) -> void:
	if showing:
		_time += delta
		_place()


func _center() -> Vector2:
	return get_viewport().get_visible_rect().size * Vector2(0.5, 0.38)


## Bild schwebt: von der Karte zur Mitte, dort sanft auf und ab.
func _place() -> void:
	var middle := _center()
	_rays.center = middle
	_rays.strength = clampf(_fly, 0.0, 1.0)
	var bob := Vector2(0, sin(_time * 2.2) * 12.0) * clampf(_fly, 0.0, 1.0)
	var start := _from.size.x / _picture.size.x
	_picture.scale = Vector2.ONE * maxf(lerpf(start, 1.0, _fly), 0.05)
	_picture.rotation = sin(_time * 1.4) * 0.05 * _fly
	_picture.position = _from.get_center().lerp(middle, _fly) + bob - _picture.size / 2.0
	_texts.size.x = get_viewport().get_visible_rect().size.x
	_texts.position = Vector2(0, middle.y + PICTURE.y / 2.0 + 10.0)


func _add_text(text: String, font_size: int, color: Color, title := false) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if title:
		label.add_theme_font_override("font", TitleFont)
		label.add_theme_color_override("font_outline_color", Color(0.1, 0.03, 0.2))
		label.add_theme_constant_override("outline_size", 10)
	_texts.add_child(label)


func _add_full(control: Control, parent: Node) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(control)
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


static func additive() -> CanvasItemMaterial:
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return mat


## Fliegende Funken, als kurze Striche in Flugrichtung gezeichnet.
class Sparks:
	extends Control
	const MAX := 500
	const GRAVITY := 520.0
	var _all: Array[Dictionary] = []

	func burst(pos: Vector2, color: Color, count: int, speed: float) -> void:
		for i in mini(count, MAX - _all.size()):
			var life := randf_range(0.35, 0.9)
			_all.append({ "pos": pos, "vel": Vector2.from_angle(randf() * TAU) * speed * randf_range(0.25, 1.0),
					"life": life, "full": life, "color": color.lerp(Color.WHITE, randf() * 0.5) })

	func _process(delta: float) -> void:
		if _all.is_empty():
			return
		for spark in _all:
			spark["life"] -= delta
			spark["vel"] += Vector2(0, GRAVITY) * delta
			spark["pos"] += spark["vel"] * delta
		_all.assign(_all.filter(func(s: Dictionary) -> bool: return s["life"] > 0.0))
		queue_redraw()

	func _draw() -> void:
		for spark in _all:
			var fade: float = spark["life"] / spark["full"]
			var color: Color = spark["color"]
			color.a = fade
			var tail: Vector2 = spark["vel"] * 0.035
			draw_line(spark["pos"], spark["pos"] - tail, color, 1.0 + 2.5 * fade, true)
			draw_circle(spark["pos"], 1.0 + 2.0 * fade, color)


## Leuchten über einer Karte.
class Glow:
	extends Control
	var rect := Rect2()
	var color := Color.WHITE
	var strength := 0.0:
		set(value):
			strength = value
			queue_redraw()

	func _draw() -> void:
		if strength <= 0.0:
			return
		draw_rect(rect, Color(color, strength * 0.55))
		for i in range(1, 13):
			draw_rect(rect.grow(i * 2.5), Color(color, strength * 0.4 * (1.0 - i / 13.0)), false, 3.0)


## Langsam drehende Lichtstrahlen hinter der Belohnung.
class Rays:
	extends Control
	const COUNT := 14
	var center := Vector2.ZERO
	var color := Color.WHITE
	var strength := 0.0
	var _angle := 0.0

	func _process(delta: float) -> void:
		if is_visible_in_tree():
			_angle += delta * 0.25
			queue_redraw()

	func _draw() -> void:
		if strength <= 0.01:
			return
		var reach := size.length() * 0.55 * strength
		var inner := Color(color, 0.32 * strength)
		var outer := Color(color, 0.0)
		for i in COUNT:
			var angle := _angle + TAU * i / COUNT
			var half := TAU / COUNT * 0.22
			draw_polygon(PackedVector2Array([center, center + Vector2.from_angle(angle - half) * reach,
					center + Vector2.from_angle(angle + half) * reach]), PackedColorArray([inner, outer, outer]))
