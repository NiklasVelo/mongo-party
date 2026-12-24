extends RefCounted
## Karte der drei Sandebenen von Sand Run am linken Rand: oben die oberste. Löcher sind dunkel, Spieler Punkte in ihrer
## Farbe, die eigene Ebene ist hell umrandet. So sieht man, wo noch Sand liegt und was unter einem wartet.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Field := preload("res://minigames/sand_run/sand_field.gd")


class Maps extends HudKit.Widget:
	const SIDE := 104.0
	const GAP := 8.0
	const TONES: Array[Color] = [Color(0.95, 0.76, 0.42), Color(0.88, 0.47, 0.29), Color(0.62, 0.48, 0.76)]

	var _field: Field
	var _images: Array[Image] = []
	var _textures: Array[ImageTexture] = []
	var _changed := [false, false, false]
	var _dots: Array = [] # [Position, Farbe, eigener]
	var _own_layer := -1

	func _init(field: Field) -> void:
		super()
		_field = field
		size = Vector2(SIDE + 16.0, (SIDE + GAP) * Field.LAYERS + 8.0)
		for layer in Field.LAYERS:
			var image := Image.create(field.size, field.size, false, Image.FORMAT_RGBA8)
			_images.append(image)
			for i in field.per_layer:
				_paint(layer * field.per_layer + i)
			_textures.append(ImageTexture.create_from_image(image))

	## Ein Feld hat sich geändert.
	func update_tile(index: int) -> void:
		_paint(index)
		_changed[index / _field.per_layer] = true
		touch()

	func _paint(index: int) -> void:
		var layer := index / _field.per_layer
		var local := index % _field.per_layer
		var color := Color.TRANSPARENT
		match _field.states[index]:
			Field.State.SAND: color = TONES[layer]
			Field.State.SINKING: color = TONES[layer].darkened(0.45)
			Field.State.GONE: color = Color(0.05, 0.02, 0.09, 0.9)
		_images[layer].set_pixel(local % _field.size, local / _field.size, color)

	func set_dots(dots: Array, own_layer: int) -> void:
		_dots = dots
		_own_layer = own_layer
		touch()

	func _draw() -> void:
		draw_style_box(HudKit.Draw.panel(), Rect2(Vector2.ZERO, size))
		for layer in Field.LAYERS:
			if _changed[layer]:
				_changed[layer] = false
				_textures[layer].update(_images[layer])
			var box := Rect2(8, 8 + layer * (SIDE + GAP), SIDE, SIDE)
			if layer == _own_layer:
				draw_style_box(HudKit.Draw.flat(Color(1, 1, 1, 0.12), 8, Color(1, 1, 1, 0.85), 2), box.grow(2))
			draw_texture_rect(_textures[layer], box.grow(-3), false, Color(1, 1, 1, 1.0 if layer == _own_layer else 0.6))
		for own in 2:
			for dot: Array in _dots:
				if int(dot[2]) != own:
					continue
				var pos: Vector3 = dot[0]
				var layer := mini(Field.layer_below(pos.y), Field.LAYERS - 1)
				var flat := Vector2(pos.x, pos.z) / (_field.size * Field.TILE) + Vector2(0.5, 0.5)
				var at := Vector2(8, 8 + layer * (SIDE + GAP)) + Vector2(3, 3) + flat.clampf(0.0, 1.0) * (SIDE - 6.0)
				draw_circle(at, 6.0 if own else 4.5, Color.WHITE if own else PartyTheme.INK)
				draw_circle(at, 4.2 if own else 3.3, dot[1])
