extends RefCounted
## Zeichnungen von Dateinamen-Raten: Dateisymbole je Endung, die Motive in den geöffneten Dateien und der Hintergrund des
## erfundenen Schreibtischs. Alles aus einfachen Formen, für _draw() eines Controls.

const INK := Color(0.1, 0.06, 0.16)
const PAPER := Color(0.98, 0.96, 0.9)

## Was für ein Fenster eine Datei öffnet, je Endung. Unbekanntes ist ein Text.
const KINDS := {
	"png": &"image", "jpg": &"image", "gif": &"image", "obj": &"image", "mp4": &"video", "avi": &"video", "mp3": &"audio", "wav": &"audio",
	"zip": &"archive", "rar": &"archive", "exe": &"program", "csv": &"table", "xlsx": &"table", "gpx": &"map",
}
const COLORS := {
	&"image": Color(0.32, 0.72, 0.5), &"video": Color(0.9, 0.36, 0.4), &"audio": Color(0.95, 0.6, 0.2), &"archive": Color(0.98, 0.78, 0.28),
	&"program": Color(0.5, 0.42, 0.9), &"table": Color(0.25, 0.66, 0.66), &"map": Color(0.45, 0.7, 0.3), &"text": Color(0.35, 0.56, 0.92),
	&"folder": Color(0.98, 0.78, 0.28), &"bin": Color(0.62, 0.68, 0.78),
}
const MOTIFS := ["gnome", "ghost", "sock", "potato", "toaster", "cloud", "cat", "duck", "pizza", "cake", "penguin", "cactus", "mug",
		"chicken", "spoon", "fish", "banana", "brief", "cool_cactus", "straight_banana"]


static func kind_of(file_name: String) -> StringName:
	return KINDS.get(file_name.get_extension().to_lower(), &"text")


# --- Grundformen ---------------------------------------------------------------------------------

## Vieleck mit dunklem Rand. points in Einheiten von radius um at.
static func shape(node: CanvasItem, at: Vector2, radius: float, points: Array, color: Color, edge := 0.07) -> void:
	var list := PackedVector2Array()
	for p: Vector2 in points:
		list.append(at + p * radius)
	node.draw_colored_polygon(list, color)
	if edge > 0.0:
		list.append(list[0])
		node.draw_polyline(list, INK, maxf(1.5, radius * edge), true)


static func oval(node: CanvasItem, at: Vector2, radius: float, middle: Vector2, size: Vector2, color: Color, edge := 0.07, turn := 0.0) -> void:
	var points: Array = []
	for i in 28:
		points.append(middle + (Vector2.from_angle(TAU * i / 28.0) * size).rotated(turn))
	shape(node, at, radius, points, color, edge)


static func eyes(node: CanvasItem, at: Vector2, radius: float, middle: Vector2, gap: float, size := 0.13) -> void:
	for side: float in [-1.0, 1.0]:
		var eye := at + (middle + Vector2(side * gap, 0)) * radius
		node.draw_circle(eye, size * radius, Color.WHITE)
		node.draw_circle(eye, size * radius * 0.62, INK)
		node.draw_circle(eye + Vector2(-0.3, -0.3) * size * radius, size * radius * 0.2, Color.WHITE)


static func line(node: CanvasItem, at: Vector2, radius: float, points: Array, color := INK, width := 0.07) -> void:
	var list := PackedVector2Array()
	for p: Vector2 in points:
		list.append(at + p * radius)
	node.draw_polyline(list, color, maxf(1.5, radius * width), true)


static func smile(node: CanvasItem, at: Vector2, radius: float, middle: Vector2, width := 0.16) -> void:
	var points: Array = []
	for i in 7:
		var x := -1.0 + i / 3.0
		points.append(middle + Vector2(x * width, (1.0 - x * x) * width * 0.6))
	line(node, at, radius, points)


# --- Motive ----------------------------------------------------------------------------------------

## Motiv um at, etwa so groß wie ein Kreis mit radius. time bewegt es leicht.
static func motif(node: CanvasItem, what: String, at: Vector2, radius: float, time := 0.0) -> void:
	at.y += sin(time * 2.4) * radius * 0.04
	match what:
		"gnome":
			shape(node, at, radius, [Vector2(-0.5, 0.9), Vector2(-0.42, 0.1), Vector2(0.42, 0.1), Vector2(0.5, 0.9)], Color(0.3, 0.5, 0.85))
			oval(node, at, radius, Vector2(0, -0.05), Vector2(0.36, 0.34), Color(1.0, 0.82, 0.68))
			shape(node, at, radius, [Vector2(-0.4, 0.0), Vector2(0.4, 0.0), Vector2(0.24, 0.45), Vector2(0, 0.68), Vector2(-0.24, 0.45)], Color.WHITE)
			shape(node, at, radius, [Vector2(-0.44, -0.2), Vector2(0.1, -1.0), Vector2(0.44, -0.2)], Color(0.9, 0.28, 0.3))
			oval(node, at, radius, Vector2(0, 0.02), Vector2(0.11, 0.09), Color(1.0, 0.6, 0.55))
			eyes(node, at, radius, Vector2(0, -0.12), 0.16, 0.07)
		"ghost":
			var points: Array = []
			for i in 13:
				points.append(Vector2(0, -0.2) + Vector2.from_angle(PI + PI * i / 12.0) * Vector2(0.6, 0.7))
			for i in 7:
				points.append(Vector2(0.6 - 0.2 * i, 0.85 if i % 2 == 0 else 0.62))
			shape(node, at, radius, points, Color(0.95, 0.96, 1.0))
			eyes(node, at, radius, Vector2(0, -0.2), 0.2, 0.13)
			oval(node, at, radius, Vector2(0, 0.14), Vector2(0.1, 0.13), INK, 0.0)
		"sock":
			shape(node, at, radius, [Vector2(-0.35, -0.9), Vector2(0.3, -0.9), Vector2(0.3, 0.15), Vector2(0.75, 0.35), Vector2(0.8, 0.7),
					Vector2(0.55, 0.88), Vector2(-0.1, 0.8), Vector2(-0.38, 0.5)], Color(0.4, 0.75, 0.85))
			shape(node, at, radius, [Vector2(-0.38, -0.95), Vector2(0.33, -0.95), Vector2(0.33, -0.62), Vector2(-0.38, -0.62)], Color(0.95, 0.4, 0.5))
			for y: float in [-0.4, -0.12]:
				line(node, at, radius, [Vector2(-0.34, y), Vector2(0.29, y)], Color.WHITE, 0.12)
			eyes(node, at, radius, Vector2(0.36, 0.42), 0.14, 0.09)
		"potato":
			var points: Array = []
			for i in 24:
				var a := TAU * i / 24.0
				points.append(Vector2.from_angle(a) * Vector2(0.72, 0.86) * (1.0 + 0.05 * sin(a * 3.0 + 1.0)))
			shape(node, at, radius, points, Color(0.82, 0.62, 0.36))
			for spot: Vector2 in [Vector2(-0.4, 0.35), Vector2(0.35, 0.5), Vector2(0.42, -0.45), Vector2(-0.28, -0.55)]:
				oval(node, at, radius, spot, Vector2(0.07, 0.05), Color(0.6, 0.42, 0.24), 0.0)
			eyes(node, at, radius, Vector2(0, -0.1), 0.22, 0.14)
			smile(node, at, radius, Vector2(0, 0.18))
		"toaster":
			for side: float in [-0.3, 0.3]:
				shape(node, at, radius, [Vector2(side - 0.2, -0.75), Vector2(side + 0.2, -0.75), Vector2(side + 0.2, 0.0), Vector2(side - 0.2, 0.0)], Color(0.86, 0.62, 0.34))
			shape(node, at, radius, [Vector2(-0.7, -0.35), Vector2(0.7, -0.35), Vector2(0.82, 0.7), Vector2(-0.82, 0.7)], Color(0.78, 0.82, 0.9))
			shape(node, at, radius, [Vector2(0.82, -0.05), Vector2(1.0, -0.05), Vector2(1.0, 0.15), Vector2(0.82, 0.15)], Color(0.9, 0.3, 0.35))
			eyes(node, at, radius, Vector2(0, 0.05), 0.24, 0.12)
			smile(node, at, radius, Vector2(0, 0.32))
		"cloud":
			for part: Array in [[Vector2(-0.45, 0.2), 0.4], [Vector2(0.48, 0.2), 0.38], [Vector2(-0.1, -0.15), 0.52], [Vector2(0.3, -0.05), 0.4]]:
				node.draw_circle(at + part[0] * radius, (part[1] + 0.05) * radius, INK)
			for part: Array in [[Vector2(-0.45, 0.2), 0.4], [Vector2(0.48, 0.2), 0.38], [Vector2(-0.1, -0.15), 0.52], [Vector2(0.3, -0.05), 0.4], [Vector2(0.0, 0.25), 0.36]]:
				node.draw_circle(at + part[0] * radius, part[1] * radius, Color(0.96, 0.98, 1.0))
			eyes(node, at, radius, Vector2(0, 0.0), 0.2, 0.1)
			smile(node, at, radius, Vector2(0, 0.2))
		"cat":
			for side: float in [-1.0, 1.0]:
				shape(node, at, radius, [Vector2(side * 0.62, -0.2), Vector2(side * 0.6, -0.95), Vector2(side * 0.12, -0.55)], Color(0.95, 0.62, 0.3))
			oval(node, at, radius, Vector2(0, 0.05), Vector2(0.75, 0.65), Color(0.95, 0.62, 0.3))
			eyes(node, at, radius, Vector2(0, -0.05), 0.28, 0.16)
			shape(node, at, radius, [Vector2(-0.07, 0.18), Vector2(0.07, 0.18), Vector2(0, 0.27)], Color(0.95, 0.45, 0.5), 0.0)
			for side: float in [-1.0, 1.0]:
				for tilt: float in [-0.08, 0.08]:
					line(node, at, radius, [Vector2(side * 0.3, 0.27 + tilt * 0.4), Vector2(side * 0.95, 0.22 + tilt * 2.0)], INK, 0.03)
			smile(node, at, radius, Vector2(0, 0.32), 0.12)
		"duck":
			oval(node, at, radius, Vector2(-0.08, 0.35), Vector2(0.78, 0.46), Color(1.0, 0.84, 0.25))
			oval(node, at, radius, Vector2(0.28, -0.35), Vector2(0.42, 0.42), Color(1.0, 0.84, 0.25))
			shape(node, at, radius, [Vector2(0.6, -0.4), Vector2(1.0, -0.28), Vector2(0.62, -0.14)], Color(0.98, 0.5, 0.2))
			oval(node, at, radius, Vector2(-0.2, 0.3), Vector2(0.34, 0.2), Color(0.95, 0.72, 0.15), 0.05)
			eyes(node, at, radius, Vector2(0.34, -0.42), 0.13, 0.1)
		"pizza":
			shape(node, at, radius, [Vector2(-0.8, -0.6), Vector2(0.8, -0.6), Vector2(0, 0.95)], Color(1.0, 0.8, 0.35))
			shape(node, at, radius, [Vector2(-0.88, -0.82), Vector2(0.88, -0.82), Vector2(0.8, -0.52), Vector2(-0.8, -0.52)], Color(0.82, 0.55, 0.28))
			for spot: Vector2 in [Vector2(-0.38, -0.28), Vector2(0.4, -0.3), Vector2(0.02, 0.42)]:
				oval(node, at, radius, spot, Vector2(0.15, 0.14), Color(0.85, 0.28, 0.25), 0.04)
			eyes(node, at, radius, Vector2(0, -0.12), 0.17, 0.1)
			smile(node, at, radius, Vector2(0, 0.08), 0.12)
		"cake":
			shape(node, at, radius, [Vector2(-0.75, 0.05), Vector2(0.75, 0.05), Vector2(0.75, 0.8), Vector2(-0.75, 0.8)], Color(0.95, 0.75, 0.5))
			shape(node, at, radius, [Vector2(-0.8, -0.2), Vector2(0.8, -0.2), Vector2(0.8, 0.15), Vector2(0.55, 0.3), Vector2(0.3, 0.12), Vector2(0.02, 0.32),
					Vector2(-0.28, 0.12), Vector2(-0.55, 0.28), Vector2(-0.8, 0.12)], Color(1.0, 0.6, 0.72))
			shape(node, at, radius, [Vector2(-0.07, -0.65), Vector2(0.07, -0.65), Vector2(0.07, -0.2), Vector2(-0.07, -0.2)], Color(0.5, 0.75, 1.0), 0.04)
			oval(node, at, radius, Vector2(0, -0.8), Vector2(0.08, 0.14), Color(1.0, 0.8, 0.25), 0.03, sin(time * 9.0) * 0.15)
			eyes(node, at, radius, Vector2(0, 0.45), 0.2, 0.1)
			smile(node, at, radius, Vector2(0, 0.6), 0.12)
		"penguin":
			oval(node, at, radius, Vector2(0, 0.05), Vector2(0.6, 0.85), Color(0.2, 0.22, 0.34))
			oval(node, at, radius, Vector2(0, 0.25), Vector2(0.4, 0.58), Color.WHITE, 0.0)
			for side: float in [-1.0, 1.0]:
				oval(node, at, radius, Vector2(side * 0.62, 0.15), Vector2(0.13, 0.38), Color(0.2, 0.22, 0.34), 0.05, side * -0.35)
				oval(node, at, radius, Vector2(side * 0.25, 0.9), Vector2(0.2, 0.09), Color(0.98, 0.6, 0.2), 0.05)
			eyes(node, at, radius, Vector2(0, -0.38), 0.17, 0.12)
			shape(node, at, radius, [Vector2(-0.13, -0.25), Vector2(0.13, -0.25), Vector2(0, -0.05)], Color(0.98, 0.6, 0.2), 0.04)
		"cactus":
			for side: float in [-1.0, 1.0]:
				oval(node, at, radius, Vector2(side * 0.55, -0.1 - side * 0.12), Vector2(0.15, 0.32), Color(0.35, 0.68, 0.38))
				oval(node, at, radius, Vector2(side * 0.4, 0.15 - side * 0.12), Vector2(0.24, 0.12), Color(0.35, 0.68, 0.38), 0.0)
			oval(node, at, radius, Vector2(0, -0.1), Vector2(0.34, 0.8), Color(0.4, 0.75, 0.42))
			for spot: Vector2 in [Vector2(-0.14, -0.6), Vector2(0.15, -0.5), Vector2(-0.12, 0.22), Vector2(0.14, 0.3)]:
				line(node, at, radius, [spot, spot + Vector2(0.05, -0.1)], Color.WHITE, 0.03)
			shape(node, at, radius, [Vector2(-0.45, 0.45), Vector2(0.45, 0.45), Vector2(0.33, 0.95), Vector2(-0.33, 0.95)], Color(0.85, 0.48, 0.32))
			oval(node, at, radius, Vector2(0, -0.92), Vector2(0.13, 0.1), Color(1.0, 0.5, 0.7), 0.04)
			eyes(node, at, radius, Vector2(0, -0.25), 0.14, 0.1)
			smile(node, at, radius, Vector2(0, -0.05), 0.1)
		"mug":
			node.draw_arc(at + Vector2(0.6, 0.1) * radius, 0.3 * radius, -PI / 2.0, PI / 2.0, 14, INK, 0.3 * radius, true)
			node.draw_arc(at + Vector2(0.6, 0.1) * radius, 0.3 * radius, -PI / 2.0, PI / 2.0, 14, Color(0.5, 0.65, 0.95), 0.16 * radius, true)
			shape(node, at, radius, [Vector2(-0.62, -0.5), Vector2(0.62, -0.5), Vector2(0.54, 0.75), Vector2(-0.54, 0.75)], Color(0.5, 0.65, 0.95))
			oval(node, at, radius, Vector2(0, -0.5), Vector2(0.62, 0.14), Color(0.4, 0.24, 0.16))
			for i in 2:
				var x := -0.2 + 0.4 * i
				line(node, at, radius, [Vector2(x, -0.7), Vector2(x + 0.08 * sin(time * 3.0 + i), -0.85), Vector2(x, -1.0)], Color(1, 1, 1, 0.8), 0.06)
			eyes(node, at, radius, Vector2(0, 0.05), 0.22, 0.12)
			smile(node, at, radius, Vector2(0, 0.3))
		"chicken":
			for i in 3:
				oval(node, at, radius, Vector2(-0.16 + 0.16 * i, -0.86 + 0.05 * absf(i - 1)), Vector2(0.12, 0.17), Color(0.9, 0.25, 0.28), 0.05)
			oval(node, at, radius, Vector2(0, 0.35), Vector2(0.68, 0.52), Color(0.99, 0.97, 0.92))
			oval(node, at, radius, Vector2(0, -0.38), Vector2(0.4, 0.42), Color(0.99, 0.97, 0.92))
			oval(node, at, radius, Vector2(0, 0.2), Vector2(0.38, 0.4), Color(0.99, 0.97, 0.92), 0.0)
			shape(node, at, radius, [Vector2(-0.13, -0.32), Vector2(0.13, -0.32), Vector2(0, -0.1)], Color(0.98, 0.65, 0.2), 0.04)
			oval(node, at, radius, Vector2(0, -0.02), Vector2(0.07, 0.11), Color(0.9, 0.25, 0.28), 0.03)
			eyes(node, at, radius, Vector2(0, -0.46), 0.17, 0.11)
		"spoon":
			shape(node, at, radius, [Vector2(-0.09, 0.0), Vector2(0.09, 0.0), Vector2(0.13, 0.95), Vector2(-0.13, 0.95)], Color(0.78, 0.82, 0.9))
			oval(node, at, radius, Vector2(0, -0.4), Vector2(0.42, 0.54), Color(0.78, 0.82, 0.9))
			oval(node, at, radius, Vector2(0, -0.4), Vector2(0.3, 0.41), Color(0.9, 0.93, 0.98), 0.0)
			line(node, at, radius, [Vector2(0.4, -0.5), Vector2(0.68, -0.72)], INK, 0.08)
			oval(node, at, radius, Vector2(0.76, -0.78), Vector2(0.24, 0.15), Color(0.55, 0.85, 1.0), 0.06, -0.3)
			eyes(node, at, radius, Vector2(0, -0.48), 0.14, 0.09)
			smile(node, at, radius, Vector2(0, -0.28), 0.11)
		"fish":
			shape(node, at, radius, [Vector2(-0.5, 0.0), Vector2(-0.98, -0.42), Vector2(-0.88, 0.0), Vector2(-0.98, 0.42)], Color(0.98, 0.5, 0.2))
			shape(node, at, radius, [Vector2(-0.15, -0.4), Vector2(0.1, -0.8), Vector2(0.32, -0.36)], Color(0.98, 0.5, 0.2))
			oval(node, at, radius, Vector2(0.1, 0.0), Vector2(0.72, 0.5), Color(1.0, 0.65, 0.28))
			for x: float in [-0.25, 0.05]:
				line(node, at, radius, [Vector2(x, -0.3), Vector2(x + 0.08, 0.0), Vector2(x, 0.3)], Color.WHITE, 0.1)
			eyes(node, at, radius, Vector2(0.46, -0.1), 0.13, 0.12)
			smile(node, at, radius, Vector2(0.56, 0.16), 0.1)
			for i in 3:
				var rise := fposmod(time * 0.5 + i * 0.33, 1.0)
				node.draw_arc(at + Vector2(0.9 + 0.06 * sin(rise * 9.0), 0.1 - rise * 1.0) * radius, (0.05 + 0.02 * i) * radius, 0, TAU, 14, Color(1, 1, 1, 0.9 - rise * 0.8), 1.5, true)
		"banana":
			var points: Array = []
			for i in 11:
				var a := lerpf(0.35, PI - 0.35, i / 10.0)
				points.append(Vector2(cos(a) * 0.95, sin(a) * 0.85 - 0.25))
			for i in 11:
				var a := lerpf(PI - 0.3, 0.3, i / 10.0)
				points.append(Vector2(cos(a) * 0.8, sin(a) * 0.4 - 0.32))
			shape(node, at, radius, points, Color(1.0, 0.87, 0.3))
			for side: float in [-1.0, 1.0]:
				oval(node, at, radius, Vector2(side * 0.85, -0.04), Vector2(0.09, 0.1), Color(0.5, 0.34, 0.2), 0.03)
			eyes(node, at, radius, Vector2(0, 0.25), 0.18, 0.11)
			smile(node, at, radius, Vector2(0, 0.42), 0.11)
		"cool_cactus": # getarnt mit Sonnenbrille und Schal
			motif(node, "cactus", at, radius)
			for side: float in [-1.0, 1.0]:
				shape(node, at, radius, [Vector2(side * 0.03, -0.38), Vector2(side * 0.33, -0.38), Vector2(side * 0.29, -0.14), Vector2(side * 0.07, -0.14)], Color(0.16, 0.14, 0.24), 0.05)
				line(node, at, radius, [Vector2(side * 0.12, -0.32), Vector2(side * 0.2, -0.2)], Color(1, 1, 1, 0.6), 0.03)
			shape(node, at, radius, [Vector2(-0.4, 0.12), Vector2(0.4, 0.12), Vector2(0.38, 0.32), Vector2(-0.38, 0.32)], Color(0.9, 0.3, 0.35), 0.05)
			shape(node, at, radius, [Vector2(0.1, 0.28), Vector2(0.32, 0.28), Vector2(0.36, 0.72), Vector2(0.14, 0.72)], Color(0.95, 0.4, 0.42), 0.05)
		"straight_banana":
			shape(node, at, radius, [Vector2(-0.22, -0.7), Vector2(0.22, -0.7), Vector2(0.27, 0.0), Vector2(0.2, 0.72), Vector2(-0.2, 0.72), Vector2(-0.27, 0.0)], Color(1.0, 0.87, 0.3))
			shape(node, at, radius, [Vector2(-0.1, -0.95), Vector2(0.1, -0.95), Vector2(0.14, -0.7), Vector2(-0.14, -0.7)], Color(0.5, 0.34, 0.2), 0.05)
			shape(node, at, radius, [Vector2(-0.12, 0.72), Vector2(0.12, 0.72), Vector2(0.08, 0.84), Vector2(-0.08, 0.84)], Color(0.5, 0.34, 0.2), 0.05)
			eyes(node, at, radius, Vector2(0, -0.15), 0.11, 0.09)
			smile(node, at, radius, Vector2(0, 0.06), 0.1)
		_: # Brief
			shape(node, at, radius, [Vector2(-0.85, -0.55), Vector2(0.85, -0.55), Vector2(0.85, 0.6), Vector2(-0.85, 0.6)], Color(0.99, 0.97, 0.9))
			shape(node, at, radius, [Vector2(-0.85, -0.55), Vector2(0.85, -0.55), Vector2(0, 0.12)], Color(0.92, 0.88, 0.78))
			oval(node, at, radius, Vector2(0, 0.08), Vector2(0.17, 0.17), Color(0.9, 0.28, 0.35), 0.05)
			eyes(node, at, radius, Vector2(0, 0.38), 0.22, 0.09)


# --- Symbole ---------------------------------------------------------------------------------------

## Dateisymbol: Blatt mit Eselsohr und einem Zeichen je Art, dazu Ordner und Papierkorb. rect = ganze Fläche.
static func icon(node: CanvasItem, kind: StringName, rect: Rect2) -> void:
	var at := rect.get_center()
	var r := minf(rect.size.x, rect.size.y) / 2.0
	var color: Color = COLORS[kind]
	if kind == &"folder":
		shape(node, at, r, [Vector2(-0.9, -0.62), Vector2(-0.25, -0.62), Vector2(-0.1, -0.42), Vector2(0.9, -0.42), Vector2(0.9, 0.68), Vector2(-0.9, 0.68)], color.darkened(0.15))
		shape(node, at, r, [Vector2(-0.9, -0.2), Vector2(0.9, -0.2), Vector2(0.9, 0.68), Vector2(-0.9, 0.68)], color)
		return
	if kind == &"bin":
		shape(node, at, r, [Vector2(-0.6, -0.5), Vector2(0.6, -0.5), Vector2(0.48, 0.85), Vector2(-0.48, 0.85)], color)
		shape(node, at, r, [Vector2(-0.72, -0.72), Vector2(0.72, -0.72), Vector2(0.72, -0.5), Vector2(-0.72, -0.5)], color.lightened(0.2))
		for x: float in [-0.22, 0.0, 0.22]:
			line(node, at, r, [Vector2(x * 1.1, -0.25), Vector2(x * 0.9, 0.6)], INK, 0.06)
		return
	shape(node, at, r, [Vector2(-0.7, -0.95), Vector2(0.35, -0.95), Vector2(0.72, -0.58), Vector2(0.72, 0.95), Vector2(-0.7, 0.95)], PAPER, 0.06)
	shape(node, at, r, [Vector2(0.35, -0.95), Vector2(0.35, -0.58), Vector2(0.72, -0.58)], PAPER.darkened(0.2), 0.05)
	shape(node, at, r, [Vector2(-0.7, 0.48), Vector2(0.72, 0.48), Vector2(0.72, 0.95), Vector2(-0.7, 0.95)], color, 0.06)
	match kind:
		&"image":
			node.draw_circle(at + Vector2(-0.32, -0.42) * r, 0.14 * r, Color(1.0, 0.8, 0.3))
			shape(node, at, r, [Vector2(-0.52, 0.34), Vector2(-0.15, -0.15), Vector2(0.08, 0.1), Vector2(0.25, -0.08), Vector2(0.54, 0.34)], color, 0.05)
		&"video":
			shape(node, at, r, [Vector2(-0.25, -0.45), Vector2(0.4, -0.08), Vector2(-0.25, 0.29)], color, 0.05)
		&"audio":
			line(node, at, r, [Vector2(-0.12, 0.2), Vector2(-0.12, -0.5), Vector2(0.34, -0.4), Vector2(0.34, 0.1)], color, 0.1)
			node.draw_circle(at + Vector2(-0.24, 0.2) * r, 0.14 * r, color)
			node.draw_circle(at + Vector2(0.22, 0.1) * r, 0.14 * r, color)
		&"archive":
			for i in 5:
				var y := -0.8 + i * 0.22
				node.draw_rect(Rect2(at + Vector2(-0.12 + 0.12 * (i % 2), y) * r, Vector2(0.12, 0.18) * r), color.darkened(0.2))
			shape(node, at, r, [Vector2(-0.15, 0.28), Vector2(0.15, 0.28), Vector2(0.15, 0.42), Vector2(-0.15, 0.42)], color, 0.04)
		&"program":
			shape(node, at, r, [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.3), Vector2(-0.5, 0.3)], Color.WHITE, 0.06)
			shape(node, at, r, [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, -0.26), Vector2(-0.5, -0.26)], color, 0.06)
		&"table":
			for i in 3:
				for k in 3:
					node.draw_rect(Rect2(at + Vector2(-0.5 + k * 0.35, -0.55 + i * 0.3) * r, Vector2(0.3, 0.24) * r), color if i == 0 else color.lightened(0.6))
		&"map":
			for i in 5:
				node.draw_circle(at + Vector2(-0.42 + i * 0.16, 0.22 - 0.2 * absf(sin(i * 1.4))) * r, 0.05 * r, INK)
			shape(node, at, r, [Vector2(0.36, 0.1), Vector2(0.18, -0.3), Vector2(0.36, -0.5), Vector2(0.54, -0.3)], Color(0.9, 0.3, 0.35), 0.05)
		_:
			for i in 5:
				line(node, at, r, [Vector2(-0.5, -0.62 + i * 0.22), Vector2([0.2, 0.5, 0.35, 0.5, 0.1][i], -0.62 + i * 0.22)], color.darkened(0.1), 0.08)


## Hintergrund des Schreibtischs: Abendhimmel, Mond, Hügel und ein paar Sterne.
static func wallpaper(node: CanvasItem, size: Vector2) -> void:
	const BANDS := 24
	var top := Color(0.22, 0.17, 0.46)
	var low := Color(0.93, 0.52, 0.5)
	for i in BANDS:
		node.draw_rect(Rect2(0, size.y * i / BANDS, size.x, size.y / BANDS + 1.0), top.lerp(low, pow(i / (BANDS - 1.0), 1.4)))
	for i in 26:
		var star := Vector2(fposmod(i * 211.7, size.x), fposmod(i * 73.3, size.y * 0.45))
		node.draw_circle(star, 1.0 + (i % 3) * 0.5, Color(1, 1, 1, 0.55))
	var moon := Vector2(size.x * 0.746, size.y * 0.57)
	node.draw_circle(moon, 38.0, Color(1.0, 0.93, 0.75))
	for spot: Array in [[Vector2(-14, -10), 9.0], [Vector2(16, 6), 7.0], [Vector2(-6, 18), 6.0]]:
		node.draw_circle(moon + spot[0], spot[1], Color(0.96, 0.85, 0.64))
	for layer in 3:
		var hill := PackedVector2Array([Vector2(0, size.y)])
		for i in 41:
			var x := i / 40.0
			hill.append(Vector2(x * size.x, size.y * (0.62 + 0.11 * layer) + sin(x * (5.0 + layer * 2.3) + layer * 1.9) * size.y * 0.07))
		hill.append(size)
		node.draw_colored_polygon(hill, [Color(0.5, 0.32, 0.58), Color(0.36, 0.27, 0.54), Color(0.24, 0.21, 0.45)][layer])


# --- Inhalt des geöffneten Fensters -----------------------------------------------------------------

## Was in der Datei steckt, je Art anders. time läuft ab dem Öffnen.
static func content(node: CanvasItem, kind: StringName, art: String, size: Vector2, time: float) -> void:
	var color: Color = COLORS[kind]
	var area := Rect2(Vector2.ZERO, size)
	var middle := size / 2.0
	var arrive := clampf(time / 0.45, 0.0, 1.0)
	arrive = 1.0 + 0.18 * sin(arrive * PI) if arrive < 1.0 else 1.0
	var r := size.y * 0.4 * arrive
	match kind:
		&"image", &"video":
			node.draw_rect(area, color.lightened(0.62))
			for i in 9: # Strahlen hinter dem Motiv
				var a := TAU * i / 9.0 + time * 0.15
				node.draw_colored_polygon(PackedVector2Array([middle, middle + Vector2.from_angle(a) * size.x * 0.6,
						middle + Vector2.from_angle(a + 0.34) * size.x * 0.6]), Color(1, 1, 1, 0.3))
			motif(node, art, middle - Vector2(0, 6), r, time)
			if kind == &"video":
				node.draw_rect(Rect2(0, size.y - 22, size.x, 22), Color(INK, 0.85))
				node.draw_rect(Rect2(40, size.y - 13, size.x - 60, 4), Color(1, 1, 1, 0.3))
				node.draw_rect(Rect2(40, size.y - 13, (size.x - 60) * clampf(time / 4.5, 0.0, 1.0), 4), color)
				node.draw_colored_polygon(PackedVector2Array([Vector2(14, size.y - 18), Vector2(28, size.y - 11), Vector2(14, size.y - 4)]), Color.WHITE)
		&"audio":
			node.draw_rect(area, Color(0.16, 0.12, 0.26))
			for i in 46:
				var x := size.x * 0.34 + i * (size.x * 0.63 / 46.0)
				var high := size.y * 0.38 * absf(sin(i * 0.9 + time * 6.0) * cos(i * 0.31 - time * 2.0)) + 4.0
				node.draw_rect(Rect2(x, middle.y - high, size.x * 0.63 / 46.0 - 3.0, high * 2.0), color.lerp(Color(0.95, 0.35, 0.5), i / 46.0))
			motif(node, art, Vector2(size.x * 0.17, middle.y), r * (1.0 + 0.05 * sin(time * 12.0)), time)
		&"archive":
			node.draw_rect(area, color.lightened(0.68))
			for i in 14:
				var pop := clampf((time - i * 0.11) / 0.25, 0.0, 1.0)
				if pop > 0.0:
					motif(node, art, Vector2((i % 7 + 0.5) * size.x / 7.0, (i / 7 + 0.5) * size.y / 2.0), size.y * 0.19 * (pop + 0.3 * sin(pop * PI)), time + i)
		&"program":
			node.draw_rect(area, Color(0.2, 0.34, 0.5))
			for i in 5:
				if time > i * 0.22:
					var at := Vector2(middle.x - 200 + i * 62, middle.y - 78 + i * 13)
					node.draw_rect(Rect2(at + Vector2(4, 5), Vector2(170, 104)), Color(0, 0, 0, 0.3))
					node.draw_rect(Rect2(at, Vector2(170, 104)), PAPER)
					node.draw_rect(Rect2(at, Vector2(170, 20)), color)
					node.draw_rect(Rect2(at, Vector2(170, 104)), INK, false, 2.0)
					motif(node, art, at + Vector2(85, 62), 34.0, time + i)
		&"table":
			node.draw_rect(area, PAPER)
			for i in 8:
				var high: float = (size.y - 40) * [0.3, 0.45, 0.4, 0.62, 0.55, 0.8, 0.72, 0.95][i] * clampf(time * 1.6 - i * 0.12, 0.0, 1.0)
				node.draw_rect(Rect2(40 + i * 48, size.y - 16 - high, 34, high), color.lerp(Color(0.95, 0.45, 0.4), i / 7.0))
			for i in 6:
				node.draw_line(Vector2(30, 16 + i * (size.y - 32) / 5.0), Vector2(440, 16 + i * (size.y - 32) / 5.0), Color(INK, 0.15), 1.0)
			motif(node, art, Vector2(size.x * 0.79, middle.y), r, time)
		&"map":
			node.draw_rect(area, Color(0.86, 0.92, 0.78))
			for i in 5:
				node.draw_rect(Rect2(20 + i * 150, 14 + 90 * (i % 2), 110, 70), Color(0.75, 0.83, 0.68))
			var steps := int(clampf(time / 3.0, 0.0, 1.0) * 60.0)
			for i in steps:
				var a := i * 0.32
				node.draw_circle(Vector2(size.x * 0.36 + cos(a) * (70 + i * 0.7), middle.y + sin(a) * (40 + i * 0.4)), 4.0, Color(0.9, 0.3, 0.35))
			motif(node, art, Vector2(size.x * 0.8, middle.y), r, time)
		_:
			node.draw_rect(area, Color.WHITE)
			for i in 9:
				var long: float = [0.5, 0.42, 0.55, 0.3, 0.52, 0.46, 0.56, 0.38, 0.2][i] * size.x * clampf(time * 2.4 - i * 0.22, 0.0, 1.0)
				node.draw_rect(Rect2(32, 20 + i * (size.y - 36) / 9.0, long, 8), color.lerp(Color(0.6, 0.6, 0.68), 0.55 if i > 0 else 0.0))
			motif(node, art, Vector2(size.x * 0.8, middle.y), r, time)
