class_name ConnectionIcon
extends RefCounted
## Symbol „schlechte Verbindung“: drei Balken, nur der kleinste voll, dazu ein Ausrufezeichen. Einmal gerechnet, dann geteilt.

const SIZE := 48
const BAD := Color(1.0, 0.45, 0.25)
const EMPTY := Color(1.0, 1.0, 1.0, 0.45)
const EDGE := Color(0.08, 0.04, 0.14, 0.95)
## [Kasten, Farbe]
const PARTS := [[Rect2i(4, 30, 8, 14), BAD], [Rect2i(16, 20, 8, 24), EMPTY], [Rect2i(28, 8, 8, 36), EMPTY],
		[Rect2i(40, 8, 5, 24), BAD], [Rect2i(40, 37, 5, 7), BAD]]

static var _texture: ImageTexture


static func texture() -> Texture2D:
	if _texture == null:
		var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
		for part: Array in PARTS:
			image.fill_rect((part[0] as Rect2i).grow(3), EDGE)
		for part: Array in PARTS:
			image.fill_rect(part[0], (EDGE as Color).blend(part[1]))
		_texture = ImageTexture.create_from_image(image)
	return _texture
