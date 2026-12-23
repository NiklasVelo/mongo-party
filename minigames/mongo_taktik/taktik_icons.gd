extends RefCounted
## Symbole der Einheiten von Mongo-Taktik, aus Code gezeichnet: eine runde Plakette in der Farbe der
## Einheit mit dunklem Rand und darauf eine weiße Form, die es nur einmal gibt (Helm, Schwert, Kreuz,
## Schild, Schleuder, Flamme …). Dazu Symbole für Banden, Fundstücke und das Kraftfeld. Im Laden groß auf der Karte, auf dem Brett über jeder Figur, damit man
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


## Kraftfeld auf dem Brett
const BOOST := "stern"
const BOOST_COLOR := Color(1.0, 0.72, 0.15)


## Alle Symbole: Kennung -> ImageTexture mit Mipmaps (Einheiten, Roboter, Banden, Fundstücke, Kraftfeld).
static func make_all() -> Dictionary:
	var icons := {}
	for id: String in Rules.UNIT_TYPES + [Rules.Units.ROBOT] + Rules.Units.BANDS + Rules.Perks.ALL.keys() + [BOOST]:
		# Banden und Fundstücke stehen nur klein auf dem Bildschirm
		var small: bool = Rules.Units.BANDS.has(id) or Rules.Perks.ALL.has(id)
		icons[id] = ImageTexture.create_from_image(make_image(id, SIZE / 2 if small else SIZE))
	return icons


static func color_of(id: String) -> Color:
	if id == BOOST:
		return BOOST_COLOR
	if Rules.Perks.ALL.has(id):
		return Rules.Perks.color(id)
	return Rules.Units.BAND_COLORS[id] if Rules.Units.BAND_COLORS.has(id) else Rules.def_of(id).color


static func make_image(id: String, size := SIZE) -> Image:
	var base := color_of(id)
	var image := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var aa := 2.0 / size # ein Pixel in Symbol-Koordinaten (-1 … 1)
	for y in size:
		for x in size:
			var p := Vector2((x + 0.5) / size * 2.0 - 1.0, (y + 0.5) / size * 2.0 - 1.0)
			var badge := p.length() - BADGE_RADIUS
			var alpha := _cover(badge, aa)
			if alpha <= 0.0:
				continue
			# Rand dunkel, innen die Farbe der Einheit
			var color := DARK.lerp(base, _cover(badge + BORDER, aa))
			if badge < -BORDER * 0.5:
				var glyph := glyph_distance(id, p)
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
		"trommler": # Trommel mit zwei gekreuzten Schlägeln
			var drum := maxf(_box(p, Vector2(0.0, 0.24), Vector2(0.44, 0.3)), -_box(p, Vector2(0.0, 0.1), Vector2(0.5, 0.03)))
			var sticks := minf(_capsule(p, Vector2(-0.5, -0.5), Vector2(0.12, -0.2), 0.06), _capsule(p, Vector2(0.5, -0.5), Vector2(-0.12, -0.2), 0.06))
			return minf(drum, minf(sticks, minf(_circle(p, Vector2(-0.5, -0.5), 0.11), _circle(p, Vector2(0.5, -0.5), 0.11))))
		"knallkopf": # Bombe mit Zündschnur
			var fuse := _capsule(p, Vector2(0.18, -0.2), Vector2(0.36, -0.44), 0.08)
			return minf(minf(_circle(p, Vector2(-0.08, 0.16), 0.44), fuse), _circle(p, Vector2(0.44, -0.52), 0.12))
		"volta": # Blitz
			return _polygon(p, PackedVector2Array([Vector2(0.16, -0.68), Vector2(-0.4, 0.1), Vector2(-0.05, 0.1),
					Vector2(-0.16, 0.68), Vector2(0.4, -0.14), Vector2(0.05, -0.14)]))
		"angler": # Angelhaken mit Öse und Widerhaken
			var bow := maxf(absf(p.distance_to(Vector2(-0.08, 0.2)) - 0.32) - 0.09, 0.2 - p.y)
			var shaft := _capsule(p, Vector2(0.24, 0.2), Vector2(0.24, -0.4), 0.09)
			var eye := absf(p.distance_to(Vector2(0.24, -0.52)) - 0.11) - 0.05
			var barb := _polygon(p, PackedVector2Array([Vector2(-0.56, 0.24), Vector2(-0.4, -0.14), Vector2(-0.18, 0.24)]))
			return minf(minf(bow, shaft), minf(eye, barb))
		"frosti": # Schneeflocke
			var best := INF
			for i in 3:
				var q := p.rotated(i * PI / 3.0)
				q.y = -absf(q.y)
				best = minf(best, _capsule(q, Vector2.ZERO, Vector2(0.0, -0.6), 0.06))
				best = minf(best, _capsule(Vector2(absf(q.x), q.y), Vector2(0.0, -0.32), Vector2(0.16, -0.48), 0.05))
			return best
		"tueftler": # Zahnrad
			var wheel := _circle(p, Vector2.ZERO, 0.42)
			var angle := fposmod(p.angle() + PI / 8.0, PI / 4.0) - PI / 8.0
			wheel = minf(wheel, _box(Vector2.from_angle(angle) * p.length(), Vector2(0.46, 0.0), Vector2(0.14, 0.1)))
			return maxf(wheel, -_circle(p, Vector2.ZERO, 0.18))
		"gaukler": # Narrenkappe
			var cap := _polygon(p, PackedVector2Array([Vector2(-0.42, 0.3), Vector2(-0.56, -0.26), Vector2(-0.18, 0.0),
					Vector2(0.0, -0.44), Vector2(0.18, 0.0), Vector2(0.56, -0.26), Vector2(0.42, 0.3)]))
			var balls := minf(_circle(p, Vector2(0.0, -0.52), 0.12), minf(_circle(p, Vector2(-0.56, -0.3), 0.12), _circle(p, Vector2(0.56, -0.3), 0.12)))
			return minf(minf(cap, balls), _box(p, Vector2(0.0, 0.46), Vector2(0.44, 0.08)))
		"blechkumpel": # Roboterkopf
			var head := maxf(_box(p, Vector2(0.0, 0.14), Vector2(0.44, 0.36)), -minf(_circle(p, Vector2(-0.19, 0.06), 0.1), _circle(p, Vector2(0.19, 0.06), 0.1)))
			head = maxf(head, -_box(p, Vector2(0.0, 0.32), Vector2(0.22, 0.04)))
			return minf(head, minf(_capsule(p, Vector2(0.0, -0.2), Vector2(0.0, -0.46), 0.05), _circle(p, Vector2(0.0, -0.52), 0.1)))
		"raufbolde": # gekreuzte Klingen
			var q := Vector2(absf(p.x), p.y)
			return minf(minf(_capsule(p, Vector2(-0.42, 0.46), Vector2(0.42, -0.5), 0.08), _capsule(p, Vector2(0.42, 0.46), Vector2(-0.42, -0.5), 0.08)),
					_capsule(q, Vector2(0.14, 0.42), Vector2(0.46, 0.14), 0.06))
		"dickschaedel": # Schädel wie ein Klotz: Augen und Zähne
			var head := minf(_box(p, Vector2(0.0, -0.1), Vector2(0.48, 0.36)), _box(p, Vector2(0.0, 0.36), Vector2(0.28, 0.2)))
			head = maxf(head, -minf(_circle(p, Vector2(-0.22, -0.06), 0.13), _circle(p, Vector2(0.22, -0.06), 0.13)))
			return maxf(head, -_box(Vector2(absf(p.x), p.y), Vector2(0.1, 0.46), Vector2(0.03, 0.12)))
		"elemente": # Funke mit vier Zacken
			return _star(p, 4, 0.68, 0.2)
		"helfer": # Herz
			return minf(_circle(Vector2(absf(p.x), p.y), Vector2(0.25, -0.16), 0.29),
					_polygon(p, PackedVector2Array([Vector2(-0.51, -0.02), Vector2(0.51, -0.02), Vector2(0.0, 0.6)])))
		"banane": # liegt wie ein Lächeln, Stiel rechts oben
			var fruit := maxf(_circle(p, Vector2(0.0, -0.2), 0.7), -_circle(p, Vector2(0.0, -0.62), 0.74))
			return minf(fruit, _capsule(p, Vector2(0.58, -0.16), Vector2(0.52, -0.42), 0.08))
		"zaehne": # zwei spitze Eckzähne
			return minf(_box(p, Vector2(0.0, -0.32), Vector2(0.5, 0.09)), _polygon(Vector2(absf(p.x), p.y),
					PackedVector2Array([Vector2(0.14, -0.26), Vector2(0.46, -0.26), Vector2(0.3, 0.5)])))
		"kaktus":
			var arms := minf(_capsule(p, Vector2(-0.4, 0.14), Vector2(-0.4, -0.16), 0.1), _capsule(p, Vector2(0.4, 0.0), Vector2(0.4, -0.32), 0.1))
			arms = minf(arms, minf(_capsule(p, Vector2(-0.4, 0.16), Vector2(0.0, 0.16), 0.08), _capsule(p, Vector2(0.4, 0.02), Vector2(0.0, 0.02), 0.08)))
			return minf(_capsule(p, Vector2(0.0, 0.52), Vector2(0.0, -0.44), 0.15), arms)
		"stehauf": # Pfeil nach oben
			return minf(_polygon(p, PackedVector2Array([Vector2(-0.46, -0.04), Vector2(0.0, -0.6), Vector2(0.46, -0.04)])),
					_box(p, Vector2(0.0, 0.24), Vector2(0.17, 0.32)))
		"kuchen": # zwei Etagen mit Kerze
			var cake := minf(_box(p, Vector2(0.0, 0.34), Vector2(0.5, 0.18)), _box(p, Vector2(0.0, 0.0), Vector2(0.32, 0.12)))
			return minf(cake, minf(_box(p, Vector2(0.0, -0.26), Vector2(0.06, 0.14)), _circle(p, Vector2(0.0, -0.54), 0.1)))
		"stuhl":
			var chair := minf(_capsule(p, Vector2(-0.3, -0.56), Vector2(-0.3, 0.56), 0.08), _capsule(p, Vector2(0.32, 0.1), Vector2(0.32, 0.56), 0.08))
			return minf(chair, minf(_box(p, Vector2(0.0, 0.08), Vector2(0.4, 0.09)), _box(p, Vector2(-0.3, -0.4), Vector2(0.14, 0.16))))
		"schwein": # Rüssel mit Ohren
			var snout := maxf(_circle(p, Vector2(0.0, 0.08), 0.48), -_circle(Vector2(absf(p.x), p.y), Vector2(0.15, 0.12), 0.09))
			return minf(snout, _polygon(Vector2(absf(p.x), p.y), PackedVector2Array([Vector2(0.14, -0.34), Vector2(0.5, -0.56), Vector2(0.46, -0.06)])))
		"kopierer": # zwei Blätter
			var front := _box(p, Vector2(0.14, 0.14), Vector2(0.32, 0.38))
			return minf(front, maxf(_box(p, Vector2(-0.2, -0.18), Vector2(0.32, 0.38)), 0.1 - front))
		"konfetti": # Tüte und Schnipsel
			var cone := _polygon(p, PackedVector2Array([Vector2(-0.54, 0.54), Vector2(-0.3, -0.16), Vector2(0.18, 0.3)]))
			return minf(cone, minf(minf(_circle(p, Vector2(0.06, -0.3), 0.1), _circle(p, Vector2(0.4, 0.06), 0.1)),
					minf(_circle(p, Vector2(0.42, -0.42), 0.12), _circle(p, Vector2(-0.16, -0.54), 0.09))))
		"keks": # angebissen, mit Schokostücken
			var cookie := maxf(_circle(p, Vector2.ZERO, 0.54), -_circle(p, Vector2(0.46, -0.42), 0.27))
			return maxf(cookie, -minf(_circle(p, Vector2(-0.2, -0.18), 0.09), minf(_circle(p, Vector2(0.16, 0.22), 0.09), _circle(p, Vector2(-0.22, 0.26), 0.07))))
		BOOST:
			return _star(p, 5, 0.66, 0.29)
	return _circle(p, Vector2.ZERO, 0.4)


static func _star(p: Vector2, tips: int, outer: float, inner: float) -> float:
	var points := PackedVector2Array()
	for i in tips * 2:
		points.append(Vector2.from_angle(i * PI / tips - PI * 0.5) * (outer if i % 2 == 0 else inner))
	return _polygon(p, points)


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
