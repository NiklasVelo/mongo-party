extends RefCounted
## Symbole der Einheiten von Mongo-Taktik, aus Code gezeichnet: eine runde Plakette in der Farbe der
## Einheit mit dunklem Rand und darauf eine weiße Form, die es nur einmal gibt (Helm, Schwert, Kreuz,
## Schild, Schleuder, Flamme). Im Laden groß auf der Karte, auf dem Brett über jeder Figur, damit man
## die Einheiten ohne Lesen auseinanderhält.
##
## Gezeichnet wird per Abstandsfunktion (negativ = innen) je Pixel, mit weichen Kanten.

const Rules := preload("res://minigames/mongo_taktik/taktik_rules.gd")

const SIZE := 128
const BADGE_RADIUS := 0.92
const BORDER := 0.11
const GLYPH_OUTLINE := 0.08
const DARK := Color(0.07, 0.07, 0.1)
const GLYPH := Color(1.0, 1.0, 1.0)


## Alle Symbole: Typ -> ImageTexture (mit Mipmaps, für Laden und Brett).
static func make_all() -> Dictionary:
	var icons := {}
	for type in Rules.UNIT_TYPES:
		icons[type] = ImageTexture.create_from_image(make_image(type))
	return icons


static func make_image(type: String) -> Image:
	var base := Rules.def_of(type).color
	var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var aa := 2.0 / SIZE # ein Pixel in Symbol-Koordinaten (-1 … 1)
	for y in SIZE:
		for x in SIZE:
			var p := Vector2((x + 0.5) / SIZE * 2.0 - 1.0, (y + 0.5) / SIZE * 2.0 - 1.0)
			var badge := p.length() - BADGE_RADIUS
			var alpha := _cover(badge, aa)
			if alpha <= 0.0:
				image.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			# Rand dunkel, innen die Farbe der Einheit
			var color := DARK.lerp(base, _cover(badge + BORDER, aa))
			var glyph := glyph_distance(type, p)
			color = color.lerp(DARK, _cover(glyph - GLYPH_OUTLINE, aa))
			color = color.lerp(GLYPH, _cover(glyph, aa))
			color.a = alpha
			image.set_pixel(x, y, color)
	image.generate_mipmaps()
	return image


## Wie viel eines Pixels innen liegt (0 … 1) bei Abstand d.
static func _cover(d: float, aa: float) -> float:
	return clampf(0.5 - d / aa, 0.0, 1.0)


## Abstand zur weißen Form des Typs (negativ = innen), p in -1 … 1, y nach unten.
static func glyph_distance(type: String, p: Vector2) -> float:
	match type:
		"rekrut": # Helm: Kuppel mit Krempe
			var dome := maxf(_circle(p, Vector2(0.0, 0.12), 0.46), p.y - 0.12)
			return minf(dome, _box(p, Vector2(0.0, 0.2), Vector2(0.62, 0.09)))
		"saebel": # Schwert, schräg: Klinge, Parierstange, Griff, Knauf
			var q := p.rotated(-PI / 4.0)
			var blade := _polygon(q, PackedVector2Array([Vector2(-0.1, 0.22), Vector2(-0.1, -0.5),
					Vector2(0.0, -0.66), Vector2(0.1, -0.5), Vector2(0.1, 0.22)]))
			var guard := _box(q, Vector2(0.0, 0.28), Vector2(0.3, 0.07))
			var grip := _box(q, Vector2(0.0, 0.47), Vector2(0.06, 0.15))
			return minf(minf(blade, guard), minf(grip, _circle(q, Vector2(0.0, 0.66), 0.1)))
		"pflaster": # Kreuz (Heilen)
			return minf(_box(p, Vector2.ZERO, Vector2(0.17, 0.52)), _box(p, Vector2.ZERO, Vector2(0.52, 0.17)))
		"brocken": # Schild, unten spitz
			return _polygon(p, PackedVector2Array([Vector2(-0.48, -0.52), Vector2(0.48, -0.52), Vector2(0.48, 0.06),
					Vector2(0.0, 0.62), Vector2(-0.48, 0.06)]))
		"schleuder": # Y-Schleuder mit Kiesel
			var stem := _capsule(p, Vector2(0.0, 0.62), Vector2(0.0, 0.12), 0.1)
			var arms := minf(_capsule(p, Vector2(0.0, 0.12), Vector2(-0.38, -0.42), 0.1),
					_capsule(p, Vector2(0.0, 0.12), Vector2(0.38, -0.42), 0.1))
			return minf(minf(stem, arms), _circle(p, Vector2(0.0, -0.5), 0.13))
		"zunder": # Flamme: rund unten, spitz oben
			var drop := minf(_circle(p, Vector2(0.0, 0.24), 0.38), _polygon(p, PackedVector2Array([
					Vector2(-0.36, 0.14), Vector2(0.0, -0.66), Vector2(0.36, 0.14)])))
			return maxf(drop, -_circle(p, Vector2(0.0, 0.34), 0.14)) # Loch: innerer Kern
	return _circle(p, Vector2.ZERO, 0.4)


static func _circle(p: Vector2, center: Vector2, radius: float) -> float:
	return p.distance_to(center) - radius


static func _box(p: Vector2, center: Vector2, half: Vector2) -> float:
	var d := (p - center).abs() - half
	return Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length() + minf(maxf(d.x, d.y), 0.0)


static func _capsule(p: Vector2, a: Vector2, b: Vector2, radius: float) -> float:
	return Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) - radius


static func _polygon(p: Vector2, points: PackedVector2Array) -> float:
	var best := INF
	for i in points.size():
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, points[i], points[(i + 1) % points.size()]).distance_to(p))
	return -best if Geometry2D.is_point_in_polygon(p, points) else best
