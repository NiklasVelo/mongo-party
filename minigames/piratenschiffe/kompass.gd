extends RefCounted
## Kompass der Piratenschiffe: ein Streifen mit den Himmelsrichtungen vor einem, darauf die Schiffe. Rechnet nur in Blickrichtungen,
## welche Schiffe er zeigen darf, entscheidet piratenschiffe.gd (_update_compass).

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Rules := preload("res://minigames/piratenschiffe/schiff_rules.gd")
## So lange (s) bleibt ein Gegner stehen, den man aus den Augen verloren hat
const MEMORY := 15.0
## Der Streifen zeigt so viel (rad) links und rechts der Blickrichtung; was weiter hinten liegt, steht als Pfeil am Rand
const REACH := PI * 0.5
## Auf dem Streifen steht nur der Anfangsbuchstabe
const POINTS: Array = [["Nord", 0.0], ["West", PI / 2.0], ["Süd", PI], ["Ost", -PI / 2.0]] # loc: Himmelsrichtung


class Strip extends HudKit.Widget:
	const Draw := HudKit.Draw
	var _view := 0.0
	var _marks: Array = []
	var _lonely := false # kein Gegner zu sehen

	func _init() -> void:
		super()
		size = Vector2(400, 60)

	## Gier einer Blickrichtung (0 = Norden = -Z, positiv nach links).
	static func yaw_of(dir: Vector3) -> float:
		return atan2(-dir.x, -dir.z)

	## Ein Schiff auf dem Streifen: wo es von from aus liegt.
	static func mark(from: Vector3, to: Vector3, color: Color, ours: bool, age: float) -> Dictionary:
		var way := to - from
		return { "yaw": yaw_of(way), "distance": Vector2(way.x, way.z).length(), "color": color, "ours": ours, "age": age }

	## Platz auf dem Streifen für diese Richtung, von -1 (links) bis 1 (rechts); darüber hinaus liegt es außerhalb des Bilds.
	static func place(view: float, yaw: float) -> float:
		return -wrapf(yaw - view, -PI, PI) / REACH

	func show_marks(view: float, marks: Array, lonely: bool) -> void:
		_view = view
		_marks = marks
		_lonely = lonely
		touch() # dreht sich mit dem Blick, also fast jedes Bild

	func _draw() -> void:
		draw_style_box(Draw.panel(), Rect2(Vector2.ZERO, size))
		var middle := size.x / 2.0
		var half := middle - 24.0
		for k in 24: # Striche alle 15 Grad
			var x := place(_view, TAU * k / 24.0)
			if absf(x) <= 1.0:
				draw_line(Vector2(middle + x * half, 8), Vector2(middle + x * half, 13 if k % 6 else 9), Color(1, 1, 1, 0.35), 1.5)
		for point: Array in POINTS:
			var x := place(_view, point[1])
			if absf(x) <= 1.0:
				Draw.title(self, Vector2(middle + x * half - 14, 23), Loc.t(point[0], "Himmelsrichtung").left(1), 16, PartyTheme.GOLD, 28, HORIZONTAL_ALIGNMENT_CENTER)
		draw_colored_polygon(PackedVector2Array([Vector2(middle - 6, 2), Vector2(middle + 6, 2), Vector2(middle, 10)]), Color.WHITE)
		if _lonely:
			Draw.text(self, Vector2(10, 52), Loc.t("Kein Gegner in Sicht. Vom Mast siehst du weiter."), 13, PartyTheme.SOFT, size.x - 20, HORIZONTAL_ALIGNMENT_CENTER)
		for entry: Dictionary in _marks:
			_draw_mark(entry, middle, half)

	func _draw_mark(entry: Dictionary, middle: float, half: float) -> void:
		var x := place(_view, entry["yaw"])
		var fade := 1.0 - 0.65 * minf(1.0, float(entry["age"]) / MEMORY)
		if float(entry["age"]) <= 0.0:
			fade = 1.0
		var at := Vector2(middle + clampf(x, -1.0, 1.0) * half, 35)
		var color := Color(entry["color"], fade)
		if absf(x) > 1.0: # seitlich hinter einem: Pfeil am Rand
			var out := signf(x)
			draw_colored_polygon(PackedVector2Array([at + Vector2(out * 12, 0), at + Vector2(-out * 4, -9), at + Vector2(-out * 4, 9)]), color)
		elif entry["ours"]:
			Draw.symbol(self, &"shield", at, 8.0, color)
		else:
			draw_circle(at, 9.0, Color(PartyTheme.INK, fade))
			if float(entry["age"]) > 0.0: # nur noch, wo man ihn zuletzt sah
				draw_arc(at, 6.0, 0, TAU, 20, color, 2.5)
			else:
				draw_circle(at, 7.0, color)
		if not (_lonely and entry["ours"]):
			var left := clampf(at.x - 30, 4, size.x - 64)
			Draw.text(self, Vector2(left, 55), "%d m" % (roundi(float(entry["distance"]) / 5.0) * 5), 12, Color(1, 1, 1, fade), 60, HORIZONTAL_ALIGNMENT_CENTER)
