extends RefCounted
## Feinheiten der U-Bahn von Mongo Royale: Wandschmuck, Decke, Gleise, Treppen, Eingänge, Tunnel, Zug außen und innen. Alles reine
## Deko ohne Kollision, gebaut nur von br_metro_view.gd (der Server ohne Bild lädt das nicht). Was im Weg stünde, gibt es hier
## nicht: Alles hängt an Wänden und Decke (höchstens 20 cm tief), liegt flach oder sitzt auf festen Teilen aus br_metro.gd.
## Jedes Stück landet im Netz seiner Halle, seines Tunnelstücks oder Wagens (br_mesher.gd), kostet also keinen Zeichenaufruf.

const BrMetro := preload("res://minigames/battle_royale/br_metro.gd")
const Mesher := preload("res://minigames/battle_royale/br_mesher.gd")
const Line := BrMetro.Line
const Kind := Line.Kind

## Arten der Flächen (br_metro.gdshader)
enum { PLAIN, TILE, CONCRETE, SLABS, BALLAST, GLOW, METAL, STRIPE, BEAM, GRILLE, HAZARD, FABRIC }

const BRIGHT := 0.92
const CREAM := Color(0.93, 0.91, 0.84)
const DARK := Color(0.13, 0.14, 0.17)
const STEEL := Color(0.62, 0.64, 0.67)
const GREY := Color(0.46, 0.46, 0.46)
const RED := Color(0.78, 0.12, 0.1)
const YELLOW := Color(0.96, 0.78, 0.16)
const SIGNAL_GREEN := Color(0.1, 0.95, 0.4)
const WARM := Color(1.0, 0.88, 0.62)
const PAPER := Color(0.95, 0.94, 0.9)
const TAU8 := TAU / 8.0

## Kennfarbe je Haltestelle
var tones: Array[Color] = []
var _metro: BrMetro
var _part: Mesher.Part # wohin gerade gebaut wird
var _stop := 0
var _light := BRIGHT


func _init(metro: BrMetro, colors: Dictionary) -> void:
	_metro = metro
	for stop in metro.line.count:
		tones.append(colors[Line.station(stop)["place"]])


# --- Werkzeug ------------------------------------------------------------------------------------------------

static func _at(stop: int, u: float, v: float, y: float) -> Vector3:
	var p := Line.place(stop, u, v)
	return Vector3(p.x, y, p.y)


static var _units: Dictionary = {} # weggelassene Seiten -> Vorlage eines Würfels


## Wie Mesher.Part.box, nur viel schneller: kopiert eine Vorlage, statt jede Ecke zu rechnen. Hier unten braucht der Shader die
## Höhe über dem Fuß (UV2.y) nicht.
static func _box(part: Mesher.Part, at: Transform3D, size: Vector3, color: Color, look: int, skip := 0) -> void:
	if not _units.has(skip):
		var unit := Mesher.Part.new()
		unit.box(Transform3D.IDENTITY, Vector3.ONE, Color.WHITE, 0, 0.0, skip)
		_units[skip] = unit
	var unit: Mesher.Part = _units[skip]
	part.verts.append_array(at * Transform3D(Basis.from_scale(size), Vector3.ZERO) * unit.verts)
	part.normals.append_array(Transform3D(at.basis, Vector3.ZERO) * unit.normals)
	var count := unit.verts.size()
	var tint := color.srgb_to_linear()
	tint.a = color.a
	var colors := PackedColorArray()
	colors.resize(count)
	colors.fill(tint)
	part.colors.append_array(colors)
	var looks := PackedVector2Array()
	looks.resize(count)
	looks.fill(Vector2(look, 9.0))
	part.uv2s.append_array(looks)
	var from := 0
	for side in 6: # oben, unten, +z, -z, +x, -x: Muster in Metern
		if skip & (1 << side):
			continue
		var meters := Vector2(size.z if side > 3 else size.x, size.z if side < 2 else size.y)
		part.uvs.append_array(Transform2D(0.0, meters, 0.0, Vector2.ZERO) * unit.uvs.slice(from, from + 6))
		from += 6


## Quader in den Achsen der Haltestelle; size: quer, hoch, längs.
func _bar(u: float, v: float, y: float, size: Vector3, color: Color, look: int, light := -1.0) -> void:
	_box(_part, Transform3D(Basis.IDENTITY, _at(_stop, u, v, y)), size if Line.station(_stop)["axis"] == 1 else Vector3(size.z, size.y, size.x),
			Color(color, _light if light < 0.0 else light), look)


## An der Seitenwand s, steht depth weit heraus.
func _on_wall(s: float, v: float, y: float, long: float, tall: float, depth: float, color: Color, look: int) -> void:
	_bar(s * (Line.HALL_WIDE[Line.station(_stop)["kind"]] - depth / 2.0), v, y, Vector3(depth, tall, long), color, look)


## Rahmen für etwas an einer Wand: Ursprung auf der Wand, +Z zeigt heraus (Richtung way in u/v), +X nach rechts.
func _frame(u: float, v: float, y: float, way: Vector2) -> Transform3D:
	var d := Line.place(_stop, way.x, way.y) - Line.place(_stop, 0, 0)
	return Transform3D(Basis(Vector3.UP, atan2(d.x, d.y)), _at(_stop, u, v, y))


func _put(frame: Transform3D, at: Vector3, size: Vector3, color: Color, look: int, turn := Vector3.ZERO) -> void:
	_box(_part, frame * Transform3D(Basis.from_euler(turn), at), size, Color(color, _light), look)


## Flache Scheibe auf einer Wand
func _disc(frame: Transform3D, at: Vector3, radius: float, color: Color, look: int = PLAIN, sides := 10) -> void:
	var tint := Color(color, _light)
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		_part.tri_out(frame * at, frame * (at + Vector3(cos(a), sin(a), 0) * radius), frame * (at + Vector3(cos(b), sin(b), 0) * radius),
				frame * (at - Vector3(0, 0, 1)), tint, look)


func _triangle(frame: Transform3D, a: Vector2, b: Vector2, c: Vector2, z: float, color: Color) -> void:
	_part.tri_out(frame * Vector3(a.x, a.y, z), frame * Vector3(b.x, b.y, z), frame * Vector3(c.x, c.y, z), frame * Vector3(a.x, a.y, z - 1.0),
			Color(color, _light), PLAIN)


## Liegt diese Stelle der Decke über einer Treppe?
func _is_hole(u: float, v: float, more_u := 0.0, more_v := 0.0) -> bool:
	return is_hole(_stop, u, v, more_u, more_v)


func is_hole(stop: int, u: float, v: float, more_u := 0.0, more_v := 0.0) -> bool:
	for stair: Array in _metro.stairs:
		if stair[0] != stop:
			continue
		var low: float = stair[4] - stair[2] * Line.HOLE_LONG
		if absf(u - stair[1]) < Line.HOLE_WIDE / 2.0 + more_u and v > minf(low, stair[4]) - more_v and v < maxf(low, stair[4]) + more_v:
			return true
	return false


func _own_stairs() -> Array:
	return _metro.stairs.filter(func(stair: Array) -> bool: return stair[0] == _stop)


# --- Haltestelle ---------------------------------------------------------------------------------------------

## part: Großes, von überall zu sehen. fine: Kleinkram, blendet in der Ferne aus.
func hall(stop: int, part: Mesher.Part, fine: Mesher.Part) -> void:
	_stop = stop
	_light = BRIGHT
	var kind: Kind = Line.station(stop)["kind"]
	_part = part
	_walls(kind)
	_ceiling(kind)
	_ends(kind)
	_part = fine
	_wall_things(kind)
	_edges(kind)
	_tracks(kind)
	for stair: Array in _own_stairs():
		_stair_things(stair)
	if kind == Kind.MAIN:
		_dead_ends()


func _walls(kind: Kind) -> void:
	var tone := tones[_stop]
	var deep := tone.darkened(0.45)
	var low := Line.PLATFORM if kind == Kind.SIDE else Line.BED
	for s: float in [-1.0, 1.0]:
		for y: float in [-2.925, -3.475]:
			_on_wall(s, 0.0, y, 36.0, 0.05, 0.07, deep, PLAIN)
		_on_wall(s, 0.0, low + 0.16, 36.0, 0.32, 0.06, DARK.lightened(0.12), TILE)
		if kind != Kind.SIDE: # unten am Gleis: Betonsockel
			_on_wall(s, 0.0, Line.PLATFORM - 0.45, 36.0, 0.9, 0.05, Color(0.42, 0.41, 0.4), CONCRETE)
			_on_wall(s, 0.0, Line.PLATFORM + 0.02, 36.0, 0.06, 0.08, CREAM, PLAIN)
		for i in 12: # Gesims mit Rohr, nicht quer durch die Treppen
			var v := -16.5 + i * 3.0
			if _is_hole(s * (Line.HALL_WIDE[kind] - 0.3), v, 0.0, 1.4):
				continue
			_on_wall(s, v, Line.CEILING - 0.13, 3.0, 0.26, 0.2, CREAM.darkened(0.12), CONCRETE)
			_on_wall(s, v, Line.CEILING - 0.3, 3.0, 0.09, 0.1, tone, PLAIN)
			_bar(s * (Line.HALL_WIDE[kind] - 0.42), v, Line.CEILING - 0.14, Vector3(0.12, 0.12, 3.0), STEEL.darkened(0.2), METAL)
			_bar(s * (Line.HALL_WIDE[kind] - 0.42), v, Line.CEILING - 0.12, Vector3(0.17, 0.2, 0.08), DARK, METAL)
		for v: float in [-17.3, -8.75, 0.0, 8.75, 17.3]: # Wandpfeiler
			var tall := Line.CEILING - 0.26 - low
			_on_wall(s, v, low + tall / 2.0, 0.6, tall, 0.12, tone, TILE)
			_on_wall(s, v, low + 0.2, 0.72, 0.4, 0.15, deep, TILE)
			_on_wall(s, v, Line.CEILING - 0.42, 0.74, 0.16, 0.17, CREAM, PLAIN)
			_on_wall(s, v, Line.CEILING - 0.58, 0.68, 0.06, 0.145, deep, PLAIN)


func _ceiling(kind: Kind) -> void:
	var wide: float = Line.HALL_WIDE[kind]
	var cells := ceili(wide * 2.0 / 1.0)
	for i in 7: # Unterzüge zwischen den Lampen, mit Lücken über den Treppen
		var v := -18.0 + i * 6.0
		v = clampf(v, -17.85, 17.85)
		var from := -wide
		var open := false
		for k in cells + 1:
			var u := -wide + 2.0 * wide * k / cells
			var hole := k == cells or _is_hole(u + wide / cells, v, 0.1, 0.16)
			if hole and not open and u - from > 0.05:
				_bar((from + u) / 2.0, v, Line.CEILING - 0.14, Vector3(u - from, 0.28, 0.3), Color(0.66, 0.66, 0.64), CONCRETE, BRIGHT * 0.78)
				_bar((from + u) / 2.0, v, Line.CEILING - 0.3, Vector3(u - from, 0.04, 0.16), tones[_stop], PLAIN)
			if not hole and open:
				from = u
			open = hole
	for u: float in lamps(kind):
		for i in 6:
			var v := -15.0 + i * 6.0
			if _is_hole(u, v, 0.2, 1.8):
				continue
			_bar(u, v, Line.CEILING - 0.02, Vector3(0.5, 0.04, 3.7), STEEL, METAL)
			for side: float in [-1.0, 1.0]:
				_bar(u + side * 0.2, v, Line.CEILING - 0.08, Vector3(0.05, 0.14, 3.7), CREAM, METAL)
				_bar(u, v + side * 1.8, Line.CEILING - 0.08, Vector3(0.44, 0.14, 0.08), STEEL.darkened(0.3), METAL)


## Abstand der Lampenreihen von der Mitte
static func lamps(kind: Kind) -> Array[float]:
	match kind:
		Kind.SIDE:
			return [-4.55, 4.55, 0.0]
		Kind.ISLAND:
			return [-2.45, 2.45]
	return [-2.45, 2.45, -7.75, 7.75, -12.5, 12.5]


## Stirnwände: Portal um den Tunnel, Farbband, Signale, Türen für das Personal.
func _ends(kind: Kind) -> void:
	var wide: float = Line.HALL_WIDE[kind]
	var open := BrMetro.mouth(_stop)
	var tone := tones[_stop]
	for s: float in [-1.0, 1.0]:
		var v := s * (Line.HALF_HALL - 0.05)
		_bar(0.0, v, -2.45, Vector3(wide * 2.0, 0.34, 0.1), tone, TILE)
		for y: float in [-2.25, -2.65]:
			_bar(0.0, v, y, Vector3(wide * 2.0, 0.05, 0.13), tone.darkened(0.45), PLAIN)
		var gates: Array = [[-open, open]]
		if kind == Kind.MAIN:
			gates.append_array([[-wide, -9.4], [9.4, wide]])
		for gate: Array in gates:
			var middle: float = (gate[0] + gate[1]) / 2.0
			_bar(middle, v, Line.TUNNEL_TOP + 0.14, Vector3(gate[1] - gate[0] + 0.5, 0.28, 0.2), Color(0.5, 0.49, 0.47), CONCRETE)
			_bar(middle, v - s * 0.02, Line.TUNNEL_TOP + 0.03, Vector3(gate[1] - gate[0], 0.07, 0.22), YELLOW, HAZARD)
			for edge: float in gate:
				if absf(edge) > wide - 0.1:
					continue
				var side := signf(edge - middle)
				_bar(edge + side * 0.13, v, (Line.BED + Line.TUNNEL_TOP) / 2.0, Vector3(0.26, Line.TUNNEL_TOP - Line.BED, 0.18), Color(0.5, 0.49, 0.47), CONCRETE)
				_bar(edge + side * 0.05, v - s * 0.02, Line.PLATFORM + 1.0, Vector3(0.1, 2.0, 0.19), YELLOW, HAZARD)
		# Signale: grün an der Ausfahrt, rot gegenüber
		var track := Line.TRACK if kind == Kind.SIDE else Line.TRACK_ISLAND
		for side: float in [-1.0, 1.0]:
			var leaves: bool = (side * Line.station(_stop)["way"] > 0.0) == (s * Line.station(_stop)["way"] > 0.0)
			_signal(side * track, v - s * 0.1, -2.86, s, SIGNAL_GREEN if leaves else Color(1.0, 0.1, 0.06))
		if kind == Kind.MAIN:
			for u: float in [-12.5, 12.5]:
				_signal(u, v - s * 0.1, -2.86, s, Color(1.0, 0.1, 0.06))
		if kind == Kind.SIDE:
			for side: float in [-1.0, 1.0]:
				_door(_frame(side * 6.9, s * Line.HALF_HALL, Line.PLATFORM, Vector2(0, -s)))


func _signal(u: float, v: float, y: float, s: float, color: Color) -> void:
	_bar(u, v, y, Vector3(0.78, 0.3, 0.16), DARK, METAL)
	_bar(u - 0.19, v - s * 0.085, y, Vector3(0.18, 0.18, 0.03), color, GLOW)
	_bar(u + 0.19, v - s * 0.085, y, Vector3(0.18, 0.18, 0.03), color.darkened(0.8), PLAIN)
	_bar(u, v - s * 0.12, y + 0.14, Vector3(0.78, 0.03, 0.18), DARK, METAL)


## Tür für das Personal (nur aufgemalt), Ursprung am Boden
func _door(frame: Transform3D) -> void:
	_put(frame, Vector3(0, 1.1, 0.03), Vector3(1.26, 2.24, 0.06), DARK.lightened(0.1), METAL)
	_put(frame, Vector3(0, 1.06, 0.05), Vector3(1.06, 2.08, 0.06), Color(0.4, 0.47, 0.5), METAL)
	_put(frame, Vector3(0, 0.3, 0.085), Vector3(0.9, 0.34, 0.02), STEEL, GRILLE)
	_put(frame, Vector3(0.4, 1.05, 0.11), Vector3(0.14, 0.04, 0.06), STEEL, METAL)
	_put(frame, Vector3(0, 1.62, 0.085), Vector3(0.42, 0.28, 0.02), YELLOW, PLAIN)
	_triangle(frame, Vector2(-0.1, 1.52), Vector2(0.1, 1.52), Vector2(0, 1.72), 0.1, DARK)
	_put(frame, Vector3(0, 2.4, 0.07), Vector3(0.5, 0.2, 0.1), SIGNAL_GREEN.darkened(0.25), GLOW)


func _wall_things(kind: Kind) -> void:
	var wide: float = Line.HALL_WIDE[kind]
	for s: float in [-1.0, 1.0]:
		var way := Vector2(-s, 0)
		for v: float in [-13.0, -4.5, 4.5, 13.0]: # Rahmen um die Namensschilder
			for y: float in [-3.62, -4.28]:
				_on_wall(s, v, y, 4.56, 0.05, 0.09, PAPER, PLAIN)
			for end: float in [-2.25, 2.25]:
				_on_wall(s, v + end, -3.95, 0.06, 0.7, 0.09, PAPER, PLAIN)
		if kind == Kind.SIDE:
			# Hier ist die Wand hinter dem Bahnsteig; die andere Hälfte verdeckt die Treppe
			var away: float = -Line.station(_stop)["stairs"][0][1]
			line_map(_frame(s * wide, away * 2.3, -5.0, way), 2.6, 0.95)
			_poster(_frame(s * wide, away * 7.95, -5.05, way), 1.0, 1.36, _stop * 2 + (1 if s > 0.0 else 0))
			_poster(_frame(s * wide, away * 14.2, -5.02, way), 2.1, 1.36, _stop * 2 + (4 if s > 0.0 else 3))
			_help_point(_frame(s * wide, away * 9.25, -5.0, way))
			_ticket_machine(_frame(s * wide, away * 16.2, Line.PLATFORM, way))
		else:
			var number := 0
			for v: float in [-13.9, -12.1, -4.5, 3.6, 5.4, 13.0]:
				var big := v in [-4.5, 13.0]
				_poster(_frame(s * wide, v, -5.15, way), 2.6 if big else 1.15, 1.5, _stop * 3 + number + (3 if s > 0.0 else 0))
				number += 1
		for v: float in [-10.2, 10.2]: # Lautsprecher und Kamera am Gesims
			if _is_hole(s * (wide - 0.3), v, 0.0, 0.3):
				continue
			var frame := _frame(s * wide, v, -2.25, way)
			_put(frame, Vector3(0, 0, 0.14), Vector3(0.44, 0.24, 0.2), CREAM.darkened(0.2), METAL)
			_put(frame, Vector3(0, 0, 0.25), Vector3(0.38, 0.18, 0.02), DARK, GRILLE)
			_put(frame, Vector3(0.62, 0.04, 0.16), Vector3(0.12, 0.12, 0.3), PAPER, METAL, Vector3(0.35, 0.3, 0))
			_put(frame, Vector3(0.66, -0.01, 0.31), Vector3(0.08, 0.08, 0.03), DARK, PLAIN, Vector3(0.35, 0.3, 0))
	if kind != Kind.SIDE: # an den Seiten der Treppen ist Platz für Plan und Notruf
		for stair: Array in _own_stairs():
			for side: float in [-1.0, 1.0]:
				var u: float = stair[1] + side * (Line.STAIR_WIDE / 2.0)
				line_map(_frame(u, stair[3] + stair[2] * 9.2, -4.95, Vector2(side, 0)), 2.4, 0.95)
				_help_point(_frame(u, stair[3] + stair[2] * 7.1, -5.1, Vector2(side, 0)))


## Linienplan: der Ring als Band mit allen Haltestellen in ihren Farben, die eigene groß. Auch im Zug und oben am Eingang.
func line_map(frame: Transform3D, wide: float, tall: float, back: int = PLAIN, own := true) -> void:
	_put(frame, Vector3(0, 0, 0.02), Vector3(wide + 0.1, tall + 0.1, 0.04), STEEL.darkened(0.3), back)
	_put(frame, Vector3(0, 0, 0.032), Vector3(wide, tall, 0.04), PAPER, back)
	_put(frame, Vector3(0, tall * 0.4, 0.055), Vector3(wide, tall * 0.2, 0.01), Color(0.08, 0.2, 0.5), back)
	var all := tones.size()
	var gaps := all - 1.0
	var step := wide * 0.84 / gaps
	var dot := minf(1.0, 9.0 / gaps) # viele Haltestellen: kleinere Punkte
	var y := -tall * 0.05
	var thick := tall * 0.075
	_put(frame, Vector3(0, y, 0.056), Vector3(step * gaps + thick, thick, 0.01), YELLOW.darkened(0.1), back)
	for x: float in [-1.0, 1.0]: # der Ring schließt sich unten herum
		_put(frame, Vector3(x * step * gaps / 2.0, y - tall * 0.13, 0.056), Vector3(thick, tall * 0.3, 0.01), YELLOW.darkened(0.1), back)
	_put(frame, Vector3(0, y - tall * 0.28, 0.056), Vector3(step * gaps + thick, thick, 0.01), YELLOW.darkened(0.1), back)
	for i in all:
		var stop := _metro.line.ring[i]
		var here := own and stop == _stop
		var at := Vector3(step * (i - gaps / 2.0), y, 0.064)
		_disc(frame, at, tall * dot * (0.14 if here else 0.095), RED if here else DARK, back)
		_disc(frame, at + Vector3(0, 0, 0.004), tall * dot * (0.1 if here else 0.068), tones[stop], back)
		_put(frame, at + Vector3(0, tall * 0.19, -0.006), Vector3(step * 0.6, tall * 0.05, 0.008), GREY, back)


## Werbung: sechs Motive aus einfachen Formen
func _poster(frame: Transform3D, wide: float, tall: float, motif: int) -> void:
	_put(frame, Vector3(0, 0, 0.03), Vector3(wide + 0.12, tall + 0.12, 0.06), STEEL.darkened(0.35), METAL)
	var back: Color = [Color(0.45, 0.72, 0.9), Color(0.95, 0.55, 0.16), Color(0.12, 0.55, 0.55), Color(0.36, 0.2, 0.5), Color(0.98, 0.8, 0.25), Color(0.75, 0.16, 0.16)][posmod(motif, 6)]
	_put(frame, Vector3(0, 0, 0.045), Vector3(wide, tall, 0.05), back, PLAIN)
	var z := 0.074
	var k := tall / 1.4
	match posmod(motif, 6):
		0: # Urlaub in den Bergen
			_disc(frame, Vector3(wide * 0.25, 0.36 * k, z), 0.17 * k, Color(1.0, 0.9, 0.45))
			for hill: Array in [[-0.24, 0.62, 0.86], [0.2, 0.74, 0.62]]:
				var x: float = hill[0] * wide
				var half: float = minf(hill[1] * k, wide * 0.5 - absf(x))
				var top: float = (hill[2] - 0.55) * k
				_triangle(frame, Vector2(x - half, -0.42 * k), Vector2(x + half, -0.42 * k), Vector2(x, top), z + 0.002, Color(0.3, 0.36, 0.5))
				_triangle(frame, Vector2(x - half * 0.3, lerpf(top, -0.42 * k, 0.3)), Vector2(x + half * 0.3, lerpf(top, -0.42 * k, 0.3)), Vector2(x, top), z + 0.005, PAPER)
				z += 0.006
		1: # Limonade
			_put(frame, Vector3(0, 0.06 * k, z), Vector3(0.36, 0.74, 0.03) * k, RED, PLAIN)
			_put(frame, Vector3(0, 0.08 * k, z + 0.014), Vector3(0.36, 0.2, 0.02) * k, PAPER, PLAIN)
			for y: float in [0.46, -0.34]:
				_put(frame, Vector3(0, y * k, z), Vector3(0.3, 0.06, 0.03) * k, STEEL, METAL)
			for i in 7:
				_disc(frame, Vector3((fposmod(i * 0.37, 1.0) - 0.5) * wide * 0.85, (fposmod(i * 0.61, 1.0) - 0.45) * tall * 0.8, z - 0.002), (0.03 + 0.012 * (i % 3)) * k, Color(1.0, 0.85, 0.6), PLAIN, 6)
		2: # Fallschirmspringen
			for i in 6:
				var a := PI * i / 6.0
				var b := PI * (i + 1) / 6.0
				var middle := Vector2(0, 0.1 * k)
				_triangle(frame, middle, middle + Vector2(cos(a), sin(a)) * 0.42 * k, middle + Vector2(cos(b), sin(b)) * 0.42 * k, z, YELLOW if i % 2 == 0 else PAPER)
			for x: float in [-1.0, 1.0]:
				_put(frame, Vector3(x * 0.17 * k, -0.07 * k, z), Vector3(0.015, 0.4 * k, 0.01), PAPER, PLAIN, Vector3(0, 0, -x * 0.75))
			_put(frame, Vector3(0, -0.28 * k, z), Vector3(0.12, 0.2, 0.02) * k, RED, PLAIN)
			_put(frame, Vector3(0, -0.14 * k, z), Vector3(0.1, 0.1, 0.02) * k, RED.lightened(0.3), PLAIN)
		3: # Konzert
			for i in 8:
				_put(frame, Vector3((i - 3.5) * wide * 0.11, -0.2 * k, z), Vector3(wide * 0.1, 0.46 * k, 0.02), PAPER, PLAIN)
				if i not in [2, 6, 7]:
					_put(frame, Vector3((i - 3.0) * wide * 0.11, -0.1 * k, z + 0.012), Vector3(wide * 0.06, 0.28 * k, 0.02), DARK, PLAIN)
			for i in 5:
				var a := TAU * i / 5.0 + PI / 2.0
				_triangle(frame, Vector2(0, 0.36 * k) + Vector2(cos(a), sin(a)) * 0.24 * k, Vector2(0, 0.36 * k) + Vector2(cos(a + 2.2), sin(a + 2.2)) * 0.1 * k,
						Vector2(0, 0.36 * k) + Vector2(cos(a - 2.2), sin(a - 2.2)) * 0.1 * k, z, YELLOW)
		4: # Rundflug
			_put(frame, Vector3(0, 0.1 * k, z), Vector3(minf(0.95, wide * 0.8), 0.14, 0.03) * Vector3(1, k, 1), RED, PLAIN, Vector3(0, 0, 0.16))
			_put(frame, Vector3(0.04, 0.16 * k, z + 0.01), Vector3(0.2, 0.52 * k, 0.03), PAPER, PLAIN, Vector3(0, 0, 0.5))
			_put(frame, Vector3(-minf(0.4, wide * 0.34), 0.13 * k, z), Vector3(0.1, 0.24 * k, 0.03), PAPER, PLAIN, Vector3(0, 0, 0.3))
			for i in 3:
				_put(frame, Vector3((i - 1) * wide * 0.3, (-0.3 + 0.08 * (i % 2)) * k, z), Vector3(wide * 0.2, 0.1 * k, 0.02), PAPER, PLAIN)
		5: # Imbiss
			var rows := [[0.26, 0.2, Color(0.88, 0.6, 0.28)], [0.13, 0.07, Color(0.35, 0.7, 0.25)], [0.06, 0.07, Color(0.95, 0.8, 0.3)], [-0.03, 0.13, Color(0.36, 0.2, 0.12)], [-0.16, 0.14, Color(0.88, 0.6, 0.28)]]
			for row: Array in rows:
				var long := minf(0.8, wide * 0.78) - (0.1 if row[1] > 0.13 else 0.0)
				_put(frame, Vector3(0, row[0] * k, z), Vector3(long, row[1] * k, 0.03), row[2], PLAIN)
	# Fußzeile statt Schrift: Die müsste man übersetzen
	_put(frame, Vector3(0, -tall * 0.42, 0.08), Vector3(wide, tall * 0.16, 0.02), PAPER if motif % 2 == 0 else DARK, PLAIN)
	_put(frame, Vector3(-wide * 0.12, -tall * 0.4, 0.093), Vector3(wide * 0.56, tall * 0.035, 0.01), DARK if motif % 2 == 0 else PAPER, PLAIN)
	_put(frame, Vector3(-wide * 0.2, -tall * 0.455, 0.093), Vector3(wide * 0.4, tall * 0.022, 0.01), GREY, PLAIN)


func _help_point(frame: Transform3D) -> void:
	_put(frame, Vector3(0, 0.05, 0.07), Vector3(0.42, 0.9, 0.14), YELLOW, METAL)
	_put(frame, Vector3(0, 0.26, 0.145), Vector3(0.3, 0.24, 0.02), DARK, GRILLE)
	_put(frame, Vector3(0, 0.03, 0.15), Vector3(0.12, 0.12, 0.04), Color(1.0, 0.12, 0.08), GLOW)
	_put(frame, Vector3(0, -0.2, 0.145), Vector3(0.3, 0.16, 0.02), PAPER, PLAIN)
	_put(frame, Vector3(0.48, -0.08, 0.06), Vector3(0.36, 0.62, 0.12), RED, METAL) # Feuerlöscher
	_put(frame, Vector3(0.48, -0.08, 0.125), Vector3(0.26, 0.5, 0.02), Color(0.5, 0.62, 0.68), PLAIN)
	_put(frame, Vector3(0.48, -0.12, 0.138), Vector3(0.13, 0.36, 0.02), RED.lightened(0.1), PLAIN)


func _ticket_machine(frame: Transform3D) -> void:
	_put(frame, Vector3(0, 0.95, 0.08), Vector3(0.95, 1.9, 0.16), tones[_stop].darkened(0.2), METAL)
	_put(frame, Vector3(0, 1.76, 0.17), Vector3(0.95, 0.24, 0.03), YELLOW, PLAIN)
	_put(frame, Vector3(-0.14, 1.32, 0.17), Vector3(0.5, 0.42, 0.03), Color(0.3, 0.62, 0.8), GLOW)
	for i in 3:
		_put(frame, Vector3(-0.14, 1.42 - i * 0.1, 0.19), Vector3(0.38 - i * 0.07, 0.04, 0.01), PAPER, PLAIN)
	_put(frame, Vector3(0.3, 1.36, 0.17), Vector3(0.16, 0.26, 0.03), DARK, GRILLE)
	_put(frame, Vector3(0.3, 1.08, 0.18), Vector3(0.14, 0.05, 0.03), SIGNAL_GREEN, GLOW)
	_put(frame, Vector3(0, 0.66, 0.17), Vector3(0.56, 0.2, 0.03), DARK, PLAIN)
	_put(frame, Vector3(0, 0.08, 0.17), Vector3(0.95, 0.16, 0.03), DARK, METAL)


## Bank an der Wand: Latten statt Klotz. box ist ihre Kollision.
func bench(part: Mesher.Part, stop: int, box: AABB, tone: Color) -> void:
	_stop = stop
	_part = part
	_light = BRIGHT
	var spot := Line.local(stop, Vector2(box.get_center().x, box.get_center().z))
	var s := signf(spot.x)
	var top := box.end.y
	for i in 4:
		_bar(spot.x + (i - 1.5) * 0.14, spot.y, top - 0.025, Vector3(0.115, 0.05, 2.2), Color(0.66, 0.42, 0.22).lightened(0.05 * (i % 2)), CONCRETE)
	for i in 3:
		_bar(s * 8.53, spot.y, top + 0.16 + i * 0.13, Vector3(0.05, 0.1, 2.2), Color(0.66, 0.42, 0.22).lightened(0.05 * (i % 2)), CONCRETE)
	for v: float in [-0.95, 0.0, 0.95]:
		_bar(spot.x, spot.y + v, top - 0.08, Vector3(0.54, 0.07, 0.08), tone.darkened(0.3), METAL)
		_bar(spot.x - s * 0.12, spot.y + v, top - 0.27, Vector3(0.08, 0.36, 0.08), tone.darkened(0.3), METAL)
		_bar(s * 8.57, spot.y + v, top + 0.2, Vector3(0.04, 0.52, 0.08), tone.darkened(0.3), METAL)
	for v: float in [-0.48, 0.48]: # Armlehnen
		_bar(spot.x, spot.y + v, top + 0.16, Vector3(0.44, 0.04, 0.06), STEEL, METAL)
		_bar(spot.x - s * 0.2, spot.y + v, top + 0.07, Vector3(0.04, 0.16, 0.06), STEEL, METAL)


## Pfeiler im Hauptbahnhof: Sockel, Fliesenbänder, Kapitell. box ist seine Kollision.
func pillar(part: Mesher.Part, stop: int, box: AABB, tone: Color) -> void:
	_part = part
	_light = BRIGHT
	var at := box.get_center()
	var low := box.position.y
	for row: Array in [[0.18, 0.36, 0.1, tone.darkened(0.45)], [0.39, 0.06, 0.13, CREAM], [1.45, 0.07, 0.03, CREAM], [1.9, 0.38, 0.04, Color(0.08, 0.2, 0.5)], [2.35, 0.07, 0.03, CREAM],
			[3.95, 0.07, 0.06, CREAM], [4.12, 0.2, 0.14, tone.darkened(0.25)], [4.34, 0.24, 0.3, CREAM]]:
		_box(part, Transform3D(Basis.IDENTITY, Vector3(at.x, low + row[0], at.z)), Vector3(box.size.x + row[2], row[1], box.size.z + row[2]), Color(row[3], BRIGHT), PLAIN)
	for turn in 4: # kleine Tafel in der Farbe der Haltestelle auf jeder Seite
		var frame := Transform3D(Basis(Vector3.UP, turn * PI / 2.0), Vector3(at.x, low + 1.9, at.z))
		_disc(frame, Vector3(0, 0, box.size.x / 2.0 + 0.03), 0.13, PAPER)
		_disc(frame, Vector3(0, 0, box.size.x / 2.0 + 0.035), 0.09, tones[stop])


## Bahnsteigkanten und Boden
func _edges(kind: Kind) -> void:
	var wide: float = Line.HALL_WIDE[kind]
	for platform: Array in Line.PLATFORMS[kind]:
		for edge: float in platform:
			if absf(edge) > wide - 0.1:
				continue
			var inward: float = signf((platform[0] + platform[1]) / 2.0 - edge)
			_bar(edge - inward * 0.01, 0.0, Line.PLATFORM - 0.1, Vector3(0.05, 0.18, 36.0), CREAM.darkened(0.1), CONCRETE)
			_bar(edge - inward * 0.005, 0.0, Line.PLATFORM - 0.32, Vector3(0.03, 0.05, 36.0), DARK, PLAIN, 0.5)
			for i in 13:
				_bar(edge - inward * 0.005, -18.0 + i * 3.0, Line.PLATFORM - 0.66, Vector3(0.03, 0.7, 0.07), DARK, PLAIN, 0.5)
			for i in 18: # Fugen der Kantensteine
				_bar(edge + inward * 0.11, -17.0 + i * 2.0, Line.PLATFORM + 0.008, Vector3(0.22, 0.008, 0.03), GREY.darkened(0.2), PLAIN)
			_bar(edge + inward * 0.85, 0.0, Line.PLATFORM + 0.003, Vector3(0.05, 0.008, 36.0), tones[_stop], PLAIN)
		if kind == Kind.SIDE: # Entwässerung an der Wand
			_bar(signf(platform[0]) * (wide - 0.75), 0.0, Line.PLATFORM + 0.003, Vector3(0.14, 0.01, 36.0), DARK.lightened(0.15), GRILLE)
	# In den Boden eingelassene Rauten in der Farbe der Haltestelle
	for u: float in ([-5.1, 5.1] if kind == Kind.SIDE else ([0.0, -7.75, 7.75] if kind == Kind.MAIN else [0.0])):
		for i in 6:
			var v := -15.0 + i * 6.0
			if _metro.stairs_at(_at(_stop, u, v, Line.PLATFORM), 0.7) >= 0:
				continue
			_box(_part, Transform3D(Basis(Vector3.UP, PI / 4.0), _at(_stop, u, v, Line.PLATFORM + 0.002)), Vector3(0.62, 0.008, 0.62), Color(tones[_stop].darkened(0.15), BRIGHT), PLAIN)
			_box(_part, Transform3D(Basis(Vector3.UP, PI / 4.0), _at(_stop, u, v, Line.PLATFORM + 0.006)), Vector3(0.36, 0.008, 0.36), Color(CREAM, BRIGHT), PLAIN)


func _tracks(kind: Kind) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3748 + _stop
	var track := Line.TRACK if kind == Kind.SIDE else Line.TRACK_ISLAND
	var all: Array[float] = [track]
	if kind == Kind.MAIN:
		all.append_array(Line.DEAD_TRACKS)
	for at: float in all:
		for s: float in [-1.0, 1.0]:
			for rail: float in [-0.72, 0.72]:
				_bar(s * at + rail, 0.0, Line.BED + 0.1, Vector3(0.17, 0.03, 36.0), Color(0.42, 0.34, 0.29), METAL, 0.55)
				for i in 40: # Platten auf den Schwellen
					_box(_part, Transform3D(Basis.IDENTITY, _at(_stop, s * at + rail, -17.55 + i * 0.9, Line.BED + 0.1)), Vector3(0.24, 0.05, 0.24), Color(0.3, 0.27, 0.25, 0.55), METAL, 2)
			if at == track: # Stromschiene auf der Seite ohne Bahnsteig
				var u := s * (at + (-1.12 if kind == Kind.SIDE else 1.12))
				_bar(u, 0.0, Line.BED + 0.24, Vector3(0.09, 0.09, 36.0), STEEL, METAL, 0.7)
				_bar(u, 0.0, Line.BED + 0.33, Vector3(0.2, 0.035, 36.0), YELLOW.darkened(0.2), PLAIN, 0.7)
				for i in 12:
					_bar(u, -16.5 + i * 3.0, Line.BED + 0.11, Vector3(0.12, 0.2, 0.12), Color(0.5, 0.26, 0.18), PLAIN, 0.6)
			for i in 34: # größere Schottersteine
				var size := rng.randf_range(0.07, 0.17)
				_box(_part, Transform3D(Basis.from_euler(Vector3(rng.randf() * 3.0, rng.randf() * 3.0, rng.randf() * 3.0)),
						_at(_stop, s * at + rng.randf_range(-1.3, 1.3), rng.randf_range(-17.5, 17.5), Line.BED + size * 0.2)),
						Vector3(size, size * 0.7, size * 0.85), Color(Color(0.4, 0.37, 0.34).lightened(rng.randf_range(0.0, 0.15)), 0.6), CONCRETE)
			for i in 3: # Müll: Zeitung, Dose, Becher
				var spot := _at(_stop, s * at + rng.randf_range(-0.5, 0.5), rng.randf_range(-16.0, 16.0), Line.BED + 0.1)
				_box(_part, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), spot), [Vector3(0.34, 0.02, 0.26), Vector3(0.18, 0.08, 0.08), Vector3(0.1, 0.13, 0.1)][i],
						Color([PAPER, RED, CREAM][i], 0.6), PLAIN)
	if kind == Kind.SIDE: # Rinne zwischen den Gleisen
		_bar(0.0, 0.0, Line.BED + 0.03, Vector3(0.5, 0.06, 36.0), Color(0.45, 0.44, 0.42), CONCRETE, 0.55)
		_bar(0.0, 0.0, Line.BED + 0.065, Vector3(0.26, 0.02, 36.0), DARK, GRILLE, 0.5)


func _stair_things(stair: Array) -> void:
	var index := _metro.stairs.find(stair)
	var level: float = _metro.levels[index]
	var half := Line.STAIR_WIDE / 2.0
	var way := Vector2(0, -stair[2])
	var slope := func(t: float, side: float, lift: float) -> Vector3:
		return _at(_stop, stair[1] + side, lerpf(stair[3], stair[4], t), lerpf(Line.PLATFORM, level, t) + lift)
	for side: float in [-1.0, 1.0]:
		for rail: Array in [[half - 0.06, 0.13, 0.13, 0.22, CREAM], [half - 0.08, 0.5, 0.045, 0.045, STEEL]]: # Abschluss der Wange, unterer Handlauf
			var from: Vector3 = slope.call(0.0, side * rail[0], rail[1])
			var to: Vector3 = slope.call(1.0, side * rail[0], rail[1])
			_box(_part, Transform3D(Basis.looking_at(to - from), (from + to) / 2.0), Vector3(rail[2], rail[3], from.distance_to(to)), Color(rail[4], 1.0), METAL)
		# Farbband und Lampen im Schacht
		var a: Vector3 = slope.call(0.56, side * (half - 0.03), 1.5)
		var b: Vector3 = slope.call(1.0 - 1.7 / (level - Line.PLATFORM), side * (half - 0.03), 1.5) # endet unter der Brüstung
		_box(_part, Transform3D(Basis.looking_at(b - a), (a + b) / 2.0), Vector3(0.05, 0.22, a.distance_to(b)), Color(tones[_stop], 1.0), TILE)
		for t: float in [0.62, 0.8]:
			var at: Vector3 = slope.call(t, side * (half - 0.06), 2.05)
			if at.y > level - 0.2:
				continue
			_box(_part, Transform3D(Basis.looking_at(b - a), at), Vector3(0.1, 0.16, 0.7), Color(STEEL, 1.0), METAL)
			_box(_part, Transform3D(Basis.looking_at(b - a), at - Basis.IDENTITY * (slope.call(0.5, side * 0.05, 0.0) - slope.call(0.5, 0.0, 0.0))), Vector3(0.05, 0.1, 0.6), Color(WARM, 1.0), GLOW)
	# Rückwand: Sonst sähe man von hinten in den hohlen Keil (fest ist er schon immer)
	var tall := Line.CEILING - Line.PLATFORM
	_bar(stair[1], stair[4] - stair[2] * 0.06, Line.PLATFORM + tall / 2.0, Vector3(Line.STAIR_WIDE, tall, 0.1), CREAM.darkened(0.05), TILE)
	_bar(stair[1], stair[4], Line.PLATFORM + 0.16, Vector3(Line.STAIR_WIDE + 0.04, 0.32, 0.06), tones[_stop].darkened(0.45), TILE)
	_bar(stair[1], stair[4], -3.2, Vector3(Line.STAIR_WIDE + 0.04, 0.5, 0.06), tones[_stop], TILE)
	_poster(_frame(stair[1], stair[4], -4.75, Vector2(0, stair[2])), 2.2, 1.4, index + 2)
	# Leitplatte vor der ersten Stufe
	_bar(stair[1], stair[3] - stair[2] * 0.45, Line.PLATFORM + 0.005, Vector3(Line.STAIR_WIDE, 0.012, 0.6), YELLOW, STRIPE)
	# Ausgangsschild: Tafel mit Treppe und Pfeil nach oben
	var frame := _frame(stair[1], stair[3] - stair[2] * 0.1, -2.5, way)
	_put(frame, Vector3(0, 0, 0), Vector3(1.9, 0.52, 0.12), Color(0.06, 0.42, 0.22), PLAIN)
	for x: float in [-0.7, 0.7]:
		_put(frame, Vector3(x, 0.55, 0), Vector3(0.05, 0.62, 0.05), STEEL, METAL)
	for i in 4:
		_put(frame, Vector3(-0.68 + i * 0.13, -0.14 + i * 0.045, 0.065), Vector3(0.13, 0.09 + i * 0.09, 0.02), PAPER, PLAIN)
	_put(frame, Vector3(0.68, -0.06, 0.065), Vector3(0.09, 0.24, 0.02), PAPER, PLAIN)
	_triangle(frame, Vector2(0.52, 0.03), Vector2(0.84, 0.03), Vector2(0.68, 0.2), 0.076, PAPER)


## Hauptbahnhof: die stillgelegten Gleise. Dunkel bleibt es dort, aber man erkennt, wie weit es geht.
func _dead_ends() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for side: float in [-1.0, 1.0]:
		for s: float in [-1.0, 1.0]:
			var end := s * (Line.HALF_HALL + Line.STUB)
			_light = 0.16
			for i in 3: # Gewölberippen
				var v := s * (Line.HALF_HALL + 2.5 + i * 3.4)
				_bar(side * 12.6, v, Line.TUNNEL_TOP - 0.06, Vector3(6.4, 0.12, 0.4), Color(0.5, 0.48, 0.45), CONCRETE)
				for u: float in [9.47, 15.73]:
					_bar(side * u, v, (Line.BED + Line.TUNNEL_TOP) / 2.0, Vector3(0.14, Line.TUNNEL_TOP - Line.BED, 0.4), Color(0.5, 0.48, 0.45), CONCRETE)
			for u: float in [9.5, 15.7]: # Kabel
				for y: float in [-4.2, -4.36]:
					_bar(side * u, s * (Line.HALF_HALL + Line.STUB / 2.0), y, Vector3(0.07, 0.07, Line.STUB), DARK, PLAIN)
			# Bretter vor dem Ende
			_light = 0.24
			for i in 6:
				_box(_part, Transform3D(_frame(0, 0, 0, Vector2(0, -s)).basis * Basis(Vector3.BACK, rng.randf_range(-0.05, 0.05)), _at(_stop, side * 12.6, end - s * 0.06, -6.9 + i * 0.62)),
						Vector3(rng.randf_range(5.4, 6.2), 0.34, 0.06), Color(Color(0.45, 0.3, 0.17).lightened(rng.randf_range(0.0, 0.15)), _light), CONCRETE)
			_light = 0.5
			for track in Line.DEAD_TRACKS: # Prellböcke: Streben, Warnbalken, rotes Licht
				var v := end - s * 4.0
				var u := side * track
				_bar(u, v - s * 0.33, Line.BED + 0.82, Vector3(2.3, 0.34, 0.06), PAPER, HAZARD)
				for x: float in [-0.72, 0.72]:
					var from := _at(_stop, u + x, v + s * 1.7, Line.BED + 0.2)
					var to := _at(_stop, u + x, v + s * 0.2, Line.BED + 0.95)
					_box(_part, Transform3D(Basis.looking_at(to - from), (from + to) / 2.0), Vector3(0.12, 0.12, from.distance_to(to)), Color(RED.darkened(0.3), 0.3), METAL)
					_bar(u + x, v - s * 0.4, Line.BED + 0.62, Vector3(0.3, 0.3, 0.14), DARK, METAL)
				_bar(u, v, Line.BED + 1.2, Vector3(0.2, 0.2, 0.2), Color(1.0, 0.1, 0.06), GLOW)
			for u: float in [9.56, 15.64]:
				_bar(side * u, s * (Line.HALF_HALL + 5.0), -4.9, Vector3(0.12, 0.16, 0.4), Color(1.0, 0.55, 0.2), GLOW)
	_light = BRIGHT


# --- Tunnel --------------------------------------------------------------------------------------------------

## Ein Stück Tunnel von Ring first bis last: Rippen, Kabel, Stromschiene, Kabelkanal, Notausstieg. bright(Ring) = Helligkeit dort.
func tunnel(part: Mesher.Part, rings: Array, first: int, last: int, bright: Callable) -> void:
	_part = part
	for k in range(first, last):
		var a := BrMetro.ring_corners(rings[k])
		var b := BrMetro.ring_corners(rings[k + 1])
		var light: float = bright.call(k)
		var ahead := (b[0] + b[1] - a[0] - a[1]).normalized()
		var turn := Basis.looking_at(ahead)
		var rib := k % 2 == 0
		if rib:
			var top := (a[2] + a[3]) / 2.0 + Vector3.DOWN * 0.03
			_box(part, Transform3D(turn, top), Vector3(a[2].distance_to(a[3]), 0.06, 0.34), Color(0.56, 0.54, 0.5, light), CONCRETE, 1)
		for side in 2:
			var low0: Vector3 = a[side]
			var low1: Vector3 = b[side]
			var inward := (a[1 - side] - a[side]).normalized()
			if rib:
				_box(part, Transform3D(turn, low0 + inward * 0.05 + Vector3.UP * (Line.TUNNEL_TOP - Line.BED) / 2.0), Vector3(0.1, Line.TUNNEL_TOP - Line.BED, 0.34),
						Color(0.56, 0.54, 0.5, light), CONCRETE, 3)
				_box(part, Transform3D(turn, low0 + inward * 0.11 + Vector3.UP * 2.72), Vector3(0.1, 0.5, 0.1), Color(DARK.lightened(0.2), light), METAL, 3)
			for cable: Array in [[2.55, 0.07, 0.07, Color(0.1, 0.1, 0.12)], [2.7, 0.07, 0.07, Color(0.42, 0.14, 0.1)], [2.85, 0.07, 0.07, Color(0.1, 0.1, 0.12)], [3.55, 0.15, 0.15, Color(0.34, 0.42, 0.4)]]:
				_run(low0 + inward * 0.15 + Vector3.UP * cable[0], low1 + inward * 0.15 + Vector3.UP * cable[0], cable[1], cable[2], cable[3], light, PLAIN)
			_run(low0 + inward * 0.14 + Vector3.UP * 0.1, low1 + inward * 0.14 + Vector3.UP * 0.1, 0.28, 0.2, Color(0.5, 0.48, 0.45), light, CONCRETE) # Kabelkanal
			if k % 24 == 12: # Notausstieg mit grünem Licht
				var door := Transform3D(Basis(Vector3.UP, atan2(inward.x, inward.z)), low0 + Vector3.UP * 0.06)
				_light = light + 0.16
				_put(door, Vector3(0, 1.05, 0.07), Vector3(1.1, 2.1, 0.14), DARK, METAL)
				_put(door, Vector3(0, 1.02, 0.1), Vector3(0.92, 1.96, 0.12), Color(0.34, 0.42, 0.44), METAL)
				_put(door, Vector3(0.34, 1.0, 0.18), Vector3(0.14, 0.05, 0.06), STEEL, METAL)
				_put(door, Vector3(0, 2.32, 0.12), Vector3(0.62, 0.24, 0.1), SIGNAL_GREEN.darkened(0.2), GLOW)
			elif k % 12 == 6: # Tafel mit Streckenkilometer
				var plate := Transform3D(Basis(Vector3.UP, atan2(inward.x, inward.z)), low0 + Vector3.UP * 1.7)
				_light = light + 0.1
				_put(plate, Vector3(0, 0, 0.03), Vector3(0.5, 0.34, 0.05), PAPER, PLAIN)
				_put(plate, Vector3(0, 0.05, 0.06), Vector3(0.3, 0.07, 0.01), DARK, PLAIN)
				_put(plate, Vector3(0, -0.07, 0.06), Vector3(0.2, 0.05, 0.01), RED, PLAIN)
		# Stromschiene in der Mitte je Gleis, innen
		for way: int in [-1, 1]:
			var inner: float = _metro.line.track_offset(rings[k][0]) - 1.12
			var next: float = _metro.line.track_offset(rings[k + 1][0]) - 1.12
			var p := _metro.line.beside(rings[k][0], way * inner)
			var q := _metro.line.beside(rings[k + 1][0], way * next)
			_run(Vector3(p.x, Line.BED + 0.24, p.y), Vector3(q.x, Line.BED + 0.24, q.y), 0.09, 0.09, STEEL, light + 0.05, METAL)
			_run(Vector3(p.x, Line.BED + 0.33, p.y), Vector3(q.x, Line.BED + 0.33, q.y), 0.2, 0.035, YELLOW.darkened(0.25), light, PLAIN)
			if rib:
				_box(part, Transform3D(turn, Vector3(p.x, Line.BED + 0.1, p.y)), Vector3(0.12, 0.2, 0.12), Color(0.5, 0.26, 0.18, light), PLAIN, 3)
	_light = BRIGHT


func _run(from: Vector3, to: Vector3, wide: float, tall: float, color: Color, light: float, look: int) -> void:
	_box(_part, Transform3D(Basis.looking_at(to - from), (from + to) / 2.0), Vector3(wide, tall, from.distance_to(to) + 0.02), Color(color, light), look, 12)


# --- Eingang oben --------------------------------------------------------------------------------------------

## Hängt an der Insel, also mit deren Material (Mesher.Kind). box: ein Stück Brüstung oder das Dach.
func rim(part: Mesher.Part, box: AABB, tone: Color) -> void:
	var kinds := Mesher.Kind
	var along := 0 if box.size.x > box.size.z else 2
	var count := maxi(2, roundi(box.size[along] / 1.25))
	for i in count + 1:
		var at := Vector3(box.get_center().x, box.end.y - 0.5, box.get_center().z)
		at[along] = lerpf(box.position[along] + 0.12, box.end[along] - 0.12, float(i) / count)
		var size := box.size + Vector3(0.1, 0, 0.1)
		size.y = 1.0
		size[along] = 0.2
		part.box(Transform3D(Basis.IDENTITY, at), size, Color(0.6, 0.58, 0.55), kinds.PLASTER, box.end.y - 1.4)
		if i < count: # Gitterfeld dazwischen
			var gap := at
			gap[along] += box.size[along] / count / 2.0
			var field := Vector3(box.size.x + 0.05, 0.56, box.size.z + 0.05)
			field[along] = box.size[along] / count - 0.4
			part.box(Transform3D(Basis.IDENTITY, gap + Vector3.UP * 0.02), field, tone.darkened(0.3), kinds.RIBS, box.end.y - 1.4)


func roof(part: Mesher.Part, box: AABB, tone: Color) -> void:
	var kinds := Mesher.Kind
	var at := box.get_center()
	var long := 0 if box.size.x > box.size.z else 2
	var cross := 2 - long
	# Laternendach: Glasstreifen mit Sprossen und Firstblech
	var glass := Vector3(1, 0.16, 1)
	glass[long] = box.size[long] - 1.6
	glass[cross] = 1.7
	part.box(Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.15), glass, Color(0.55, 0.76, 0.84), kinds.METAL, -9.0, 2)
	var cap := glass
	cap[cross] = 0.24
	cap.y = 0.08
	part.box(Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.25), cap, tone, kinds.METAL, -9.0)
	for i in 7:
		var bar := at + Vector3.UP * 0.17
		bar[long] += (i / 6.0 - 0.5) * glass[long]
		var size := Vector3(0.07, 0.17, 0.07)
		size[cross] = 1.76
		part.box(Transform3D(Basis.IDENTITY, bar), size, Color(0.24, 0.27, 0.32), kinds.METAL, -9.0)
	for i in 6: # Träger und Lampen darunter
		var beam := at + Vector3.DOWN * 0.11
		beam[long] += (i / 5.0 - 0.5) * (box.size[long] - 0.5)
		var size := Vector3(0.1, 0.1, 0.1)
		size[cross] = box.size[cross] - 0.3
		part.box(Transform3D(Basis.IDENTITY, beam), size, Color(0.3, 0.32, 0.36), kinds.METAL, -9.0)
		if i in [1, 3]:
			var lamp := beam + Vector3.DOWN * 0.07
			lamp[long] += (box.size[long] - 0.5) / 10.0
			var bulb := Vector3(0.16, 0.08, 0.16)
			bulb[long] = 1.1
			part.box(Transform3D(Basis.IDENTITY, lamp), bulb, WARM, kinds.GLOW, -9.0)
	for a: float in [-1.0, 1.0]: # Streben von den Pfosten zum Dach
		for b: float in [-1.0, 1.0]:
			var foot := Vector3(at.x, box.position.y - 0.62, at.z)
			foot[cross] += a * 1.8
			foot[long] += b * (box.size[long] / 2.0 - 0.4)
			var head := foot + Vector3.UP * 0.6
			head[long] -= b * 0.6
			part.box(Transform3D(Basis.looking_at(head - foot, Vector3.RIGHT if long == 2 else Vector3.BACK), (foot + head) / 2.0), Vector3(0.09, 0.09, foot.distance_to(head)), tone, kinds.METAL, -9.0)


## Rahmen um den leuchtenden U-Würfel; middle ist seine Mitte, half die halbe Kante.
func cube(part: Mesher.Part, middle: Vector3, half: float) -> void:
	for x: float in [-half, half]:
		for z: float in [-half, half]:
			part.block(Vector3(0.09, half * 2.0 + 0.09, 0.09), middle + Vector3(x, 0, z), PAPER, Mesher.Kind.METAL, Vector3.ZERO, -9.0)
	for y: float in [-half, half]:
		for s: float in [-half, half]:
			part.block(Vector3(half * 2.0, 0.09, 0.09), middle + Vector3(0, y, s), PAPER, Mesher.Kind.METAL, Vector3.ZERO, -9.0)
			part.block(Vector3(0.09, 0.09, half * 2.0), middle + Vector3(s, y, 0), PAPER, Mesher.Kind.METAL, Vector3.ZERO, -9.0)
	part.block(Vector3(0.3, 0.12, 0.3), middle + Vector3.DOWN * (half + 0.08), Color(0.3, 0.32, 0.36), Mesher.Kind.METAL, Vector3.ZERO, -9.0)


## Linienplan außen an der Rückwand der Brüstung
func outside_map(part: Mesher.Part, stair: Array, level: float) -> void:
	_part = part
	_stop = stair[0]
	_light = 1.0 # Haube aus
	var low: float = stair[4] - stair[2] * Line.HOLE_LONG
	line_map(_frame(stair[1], low - stair[2] * 0.06, level + 0.6, Vector2(0, -stair[2])), 1.8, 0.66, Mesher.Kind.PLAIN)


# --- Zug -----------------------------------------------------------------------------------------------------

## Ein Wagen: außen (part) und innen (fine). wagon: 0 vorn, letzter hinten.
func wagon(part: Mesher.Part, fine: Mesher.Part, number: int, body: Color, stripe: Color) -> void:
	_light = 0.9
	var x := BrMetro.INSIDE.x
	var y := BrMetro.INSIDE.y
	var z := BrMetro.INSIDE.z - 0.12
	var here := Transform3D.IDENTITY
	_part = part
	for s: float in [-1.0, 1.0]:
		# Dachschräge, Regenrinne, Schürze mit Klappen
		_put(here, Vector3(s * (x - 0.13), y + 0.12, 0), Vector3(0.3, 0.13, z * 2.0), PAPER, METAL, Vector3(0, 0, -s * 0.5))
		_put(here, Vector3(s * (x + 0.005), y + 0.03, 0), Vector3(0.05, 0.05, z * 2.0), DARK, METAL)
		for span: Array in [[-z, -3.4], [-1.8, 1.8], [3.4, z]]:
			var middle: float = (span[0] + span[1]) / 2.0
			var long: float = span[1] - span[0]
			_put(here, Vector3(s * (x + 0.008), 0.72, middle), Vector3(0.02, 0.16, long), stripe, PLAIN)
			_put(here, Vector3(s * (x + 0.008), 0.58, middle), Vector3(0.02, 0.05, long), PAPER, PLAIN)
			_put(here, Vector3(s * (x + 0.008), 0.09, middle), Vector3(0.025, 0.16, long), DARK, METAL)
			# Fensterrahmen innen und außen, oben ein Klappfenster
			_put(here, Vector3(s * (x - 0.05), 1.875, middle), Vector3(0.13, 0.05, long), DARK, METAL)
			_put(here, Vector3(s * (x - 0.05), 1.62, middle), Vector3(0.05, 0.035, long), DARK, METAL)
			for end: float in [span[0] + 0.155, span[1] - 0.155]:
				_put(here, Vector3(s * (x - 0.05), 1.42, end), Vector3(0.125, 0.94, 0.035), DARK, METAL)
			if long > 3.0:
				_put(here, Vector3(s * (x - 0.05), 1.42, middle), Vector3(0.11, 0.94, 0.07), PAPER, METAL)
		for door in BrMetro.DOORS_Z:
			_put(here, Vector3(s * (x - 0.03), 0.006, door), Vector3(0.16, 0.014, BrMetro.DOOR_WIDE), STEEL, GRILLE) # Trittblech
			_put(here, Vector3(s * (x + 0.02), -0.03, door), Vector3(0.06, 0.05, BrMetro.DOOR_WIDE), YELLOW, PLAIN)
			_put(here, Vector3(s * (x + 0.008), 2.3, door), Vector3(0.02, 0.2, BrMetro.DOOR_WIDE), stripe, PLAIN)
			_put(here, Vector3(s * (x + 0.02), 2.3, door), Vector3(0.04, 0.09, 0.16), Color(1.0, 0.6, 0.15), GLOW)
			for edge: float in [-1.0, 1.0]:
				_put(here, Vector3(s * (x - 0.05), 1.05, door + edge * (BrMetro.DOOR_WIDE / 2.0 + 0.02)), Vector3(0.125, 2.1, 0.04), STEEL, METAL)
		for box: Array in [[-1.3, 1.1, DARK], [0.1, 1.3, Color(0.3, 0.33, 0.36)], [1.4, 0.8, DARK]]: # Geräte unter dem Boden
			_put(here, Vector3(s * 1.1, -0.42, box[0]), Vector3(0.42, 0.44, box[1]), box[2], METAL)
			_put(here, Vector3(s * 1.315, -0.42, box[0]), Vector3(0.02, 0.28, box[1] - 0.2), GREY, GRILLE)
		for middle: float in [-Line.BOGIE, Line.BOGIE]: # Drehgestell: Rahmen, Federn, Räder
			_put(here, Vector3(s * 0.98, -0.5, middle), Vector3(0.12, 0.2, 2.1), Color(0.24, 0.25, 0.28), METAL)
			_put(here, Vector3(s * 1.0, -0.33, middle), Vector3(0.2, 0.22, 0.42), GREY, GRILLE)
			for axle: float in [-0.72, 0.72]:
				_part.cone(0.37, 0.37, 0.13, Vector3(s * 0.66, -0.53, middle + axle), Color(0.4, 0.38, 0.37, _light), METAL, 12, Vector3(0, 0, -s * PI / 2.0))
				_part.cone(0.15, 0.11, 0.1, Vector3(s * 1.03, -0.53, middle + axle), Color(0.55, 0.53, 0.5, _light), METAL, 8, Vector3(0, 0, -s * PI / 2.0))
	for middle: float in [-2.7, 2.7]: # Klimageräte auf dem Dach
		_put(here, Vector3(0, y + 0.2, middle), Vector3(1.5, 0.11, 2.3), STEEL, METAL)
		_put(here, Vector3(0, y + 0.258, middle), Vector3(1.1, 0.012, 1.9), DARK.lightened(0.1), GRILLE)
	_put(here, Vector3(0, y + 0.17, 0), Vector3(0.3, 0.05, z * 2.0 - 0.4), GREY, METAL)
	for s: float in [-1.0, 1.0]:
		var end := Transform3D(Basis.IDENTITY if s > 0.0 else Basis(Vector3.UP, PI), Vector3(0, 0, s * z)) # +Z zeigt aus dem Wagen
		if (number == 0 and s < 0.0) or (number == Line.WAGONS - 1 and s > 0.0):
			_cab(end, body, stripe)
		else: # Übergang: Faltenbalg und Kupplung
			for i in 3:
				var fold := 0.06 * (i % 2)
				var tint := DARK.lightened(0.05 * (i % 2))
				for side: float in [-1.0, 1.0]:
					_put(end, Vector3(side * 0.6, 1.05, 0.02 + i * 0.045), Vector3(0.16 - fold, 2.16 - fold, 0.045), tint, PLAIN)
					_put(end, Vector3(0, 1.05 + side * 1.03, 0.02 + i * 0.045), Vector3(1.3 - fold, 0.14 - fold, 0.045), tint, PLAIN)
			_put(end, Vector3(0, -0.4, 0.05), Vector3(0.3, 0.24, 0.3), GREY, METAL)
	_part = fine
	_inside(x, y, z, number)


## Stirnseite des Zuges, +Z zeigt nach vorn
func _cab(end: Transform3D, body: Color, stripe: Color) -> void:
	_put(end, Vector3(0, 0.02, 0.1), Vector3(2.5, 0.2, 0.24), DARK, METAL) # Stoßfänger
	_put(end, Vector3(0, 0.02, 0.225), Vector3(2.3, 0.07, 0.03), YELLOW, HAZARD)
	_put(end, Vector3(0, 0.74, 0.03), Vector3(2.6, 0.17, 0.08), stripe, PLAIN)
	_put(end, Vector3(0, 0.45, 0.0), Vector3(2.5, 0.36, 0.06), body.darkened(0.12), METAL)
	for side: float in [-1.0, 1.0]:
		_put(end, Vector3(side * 0.95, 0.45, 0.0), Vector3(0.5, 0.34, 0.076), DARK, METAL) # um die Scheinwerfer
		_put(end, Vector3(side * 1.25, 1.1, 0.04), Vector3(0.12, 2.1, 0.1), body.darkened(0.08), METAL)
		_put(end, Vector3(side * 0.42, 1.22, 0.05), Vector3(0.025, 0.56, 0.025), DARK, METAL, Vector3(0, 0, side * 0.45)) # Scheibenwischer
		_put(end, Vector3(side * 0.95, 2.28, 0.04), Vector3(0.24, 0.12, 0.06), DARK, PLAIN)
		_put(end, Vector3(side * 0.55, -0.3, 0.1), Vector3(0.1, 0.1, 0.34), DARK.lightened(0.1), PLAIN, Vector3(0.5, 0, 0)) # Schläuche
	_put(end, Vector3(0, 1.02, 0.03), Vector3(2.3, 0.07, 0.08), DARK, METAL)
	_put(end, Vector3(0, 1.98, 0.03), Vector3(2.3, 0.07, 0.08), DARK, METAL)
	_put(end, Vector3(0, 1.5, 0.02), Vector3(0.07, 0.95, 0.06), DARK, METAL)
	_put(end, Vector3(0, 2.26, 0.05), Vector3(1.5, 0.3, 0.06), DARK, PLAIN) # Zielanzeige, die Schrift setzt br_metro_view.gd
	_put(end, Vector3(0, -0.38, 0.14), Vector3(0.36, 0.26, 0.34), GREY, METAL)
	_put(end, Vector3(0, -0.38, 0.32), Vector3(0.24, 0.16, 0.04), DARK, METAL)
	_disc(end, Vector3(0, 0.45, 0.065), 0.17, PAPER, PLAIN, 12) # Wappen: M
	for m: Array in [[-0.075, 0.0, 0.17, 0.0], [0.075, 0.0, 0.17, 0.0], [-0.035, 0.02, 0.13, 0.5], [0.035, 0.02, 0.13, -0.5]]:
		_put(end, Vector3(m[0], 0.45 + m[1], 0.072), Vector3(0.032, m[2], 0.012), RED, PLAIN, Vector3(0, 0, m[3]))


func _inside(x: float, y: float, z: float, number: int) -> void:
	var here := Transform3D.IDENTITY
	_light = 0.98
	# Boden: helle Bahn in der Mitte, gelbe Felder vor den Türen
	_put(here, Vector3(0, 0.003, 0), Vector3(0.62, 0.006, z * 2.0 - 0.3), Color(0.47, 0.49, 0.54), STRIPE)
	for s: float in [-1.0, 1.0]:
		var wall := s * (x - 0.1)
		for door in BrMetro.DOORS_Z:
			_put(here, Vector3(s * (x - 0.28), 0.003, door), Vector3(0.3, 0.006, BrMetro.DOOR_WIDE), YELLOW, STRIPE)
			# Linienplan über der Tür, daneben der Warnton-Kasten
			var above := Transform3D(Basis(Vector3.UP, -s * PI / 2.0), Vector3(wall, 2.3, door))
			line_map(above, 1.42, 0.25, PLAIN, false)
			for edge: float in [-1.0, 1.0]:
				_put(here, Vector3(s * (x - 0.13), 1.25, door + edge * 0.93), Vector3(0.05, 0.16, 0.1), YELLOW, METAL) # Türknopf
				_put(here, Vector3(s * (x - 0.16), 1.25, door + edge * 0.93), Vector3(0.02, 0.07, 0.06), SIGNAL_GREEN if edge > 0.0 else RED, GLOW)
		# Sechs Sitze je Bank mit Muster und Rahmen
		for i in 6:
			var at := -1.335 + i * 0.534
			_put(here, Vector3(s * (x - 0.37), 0.425, at), Vector3(0.48, 0.07, 0.49), Color(0.16, 0.34, 0.62), FABRIC)
			_put(here, Vector3(s * (x - 0.16), 0.74, at), Vector3(0.07, 0.56, 0.49), Color(0.16, 0.34, 0.62), FABRIC, Vector3(0, 0, -s * 0.1))
			_put(here, Vector3(s * (x - 0.15), 1.03, at), Vector3(0.06, 0.05, 0.49), YELLOW, PLAIN)
		for i in 7:
			_put(here, Vector3(s * (x - 0.33), 0.47, -1.6 + i * 0.534), Vector3(0.4, 0.04, 0.03), STEEL, METAL)
		_put(here, Vector3(s * (x - 0.6), 0.2, 0), Vector3(0.03, 0.26, 3.1), GREY, GRILLE) # Heizung
		for end: float in [-1.0, 1.0]: # Trennwand neben der Tür
			_put(here, Vector3(s * (x - 0.34), 0.68, end * 1.66), Vector3(0.5, 0.86, 0.03), Color(0.5, 0.68, 0.74), PLAIN)
			_put(here, Vector3(s * (x - 0.34), 1.13, end * 1.66), Vector3(0.52, 0.04, 0.05), STEEL, METAL)
			_put(here, Vector3(s * (x - 0.6), 1.25, end * 1.66), Vector3(0.04, 2.5, 0.04), YELLOW, METAL)
			# Nische am Wagenende: Klappsitz und Feuerlöscher
			_put(here, Vector3(wall, 0.62, end * 4.25), Vector3(0.08, 0.5, 0.9), Color(0.16, 0.34, 0.62), FABRIC)
			_put(here, Vector3(wall, 0.33, end * 4.25), Vector3(0.12, 0.06, 0.96), STEEL, METAL)
		# Werbung über den Fenstern
		for card: Array in [[-1.15, 0], [0.0, 3], [1.15, 1], [-4.25, 4], [4.25, 5]]:
			var at := Transform3D(Basis(Vector3.UP, -s * PI / 2.0), Vector3(wall, 2.2, card[0]))
			_card(at, posmod(card[1] + number * 2 + (1 if s > 0.0 else 0), 6))
		# Haltegriffe
		for i in 15:
			var at := -3.85 + i * 0.55
			_put(here, Vector3(s * 0.8, 1.93, at), Vector3(0.016, 0.1, 0.035), DARK, PLAIN)
			for high: float in [1.77, 1.87]:
				_put(here, Vector3(s * 0.8, high, at), Vector3(0.022, 0.018, 0.12), YELLOW, PLAIN)
			for end: float in [-1.0, 1.0]:
				_put(here, Vector3(s * 0.8, 1.82, at + end * 0.052), Vector3(0.022, 0.1, 0.018), YELLOW, PLAIN)
		for i in 6: # Halter der Stangen
			_put(here, Vector3(s * 0.8, 2.24, -4.5 + i * 1.8), Vector3(0.03, 0.52, 0.03), STEEL, METAL)
		# Decke
		_put(here, Vector3(s * 0.55, y - 0.02, 0), Vector3(0.26, 0.03, z * 2.0 - 0.5), STEEL, METAL)
		_put(here, Vector3(s * (x - 0.2), y - 0.06, 0), Vector3(0.24, 0.03, z * 2.0 - 0.3), PAPER, METAL, Vector3(0, 0, s * 0.5))
		# Stirnwand: Tür zum nächsten Wagen
		var end := Transform3D(Basis(Vector3.UP, PI) if s > 0.0 else Basis.IDENTITY, Vector3(0, 0, s * (z - 0.11))) # +Z zeigt in den Wagen
		for side: float in [-1.0, 1.0]:
			_put(end, Vector3(side * 0.5, 1.0, 0.015), Vector3(0.07, 2.0, 0.05), STEEL, METAL)
			_put(end, Vector3(side * 1.0, 0.62, 0.01), Vector3(0.5, 0.6, 0.03), GREY, GRILLE)
		_put(end, Vector3(0, 2.0, 0.015), Vector3(1.07, 0.07, 0.05), STEEL, METAL)
		_put(end, Vector3(0, 0.5, 0.01), Vector3(0.9, 0.86, 0.03), Color(0.55, 0.6, 0.64), METAL)
		_put(end, Vector3(0.34, 1.0, 0.05), Vector3(0.05, 0.2, 0.05), DARK, METAL)
		_put(end, Vector3(-1.12, 1.5, 0.04), Vector3(0.14, 0.42, 0.1), RED, METAL) # Feuerlöscher und Notbremse
		_put(end, Vector3(1.12, 1.55, 0.03), Vector3(0.2, 0.24, 0.05), PAPER, PLAIN)
		_put(end, Vector3(1.12, 1.55, 0.065), Vector3(0.13, 0.05, 0.05), RED, PLAIN)
	_put(here, Vector3(0, y - 0.02, 0), Vector3(0.5, 0.02, z * 2.0 - 1.2), GREY, GRILLE)


## Kleine Werbetafel im Wagen
func _card(frame: Transform3D, motif: int) -> void:
	var back: Color = [Color(0.45, 0.72, 0.9), Color(0.95, 0.55, 0.16), Color(0.12, 0.55, 0.55), Color(0.36, 0.2, 0.5), Color(0.98, 0.8, 0.25), Color(0.75, 0.16, 0.16)][motif]
	_put(frame, Vector3(0, 0, 0.01), Vector3(0.96, 0.34, 0.02), STEEL, METAL)
	_put(frame, Vector3(0, 0, 0.018), Vector3(0.9, 0.28, 0.02), back, PLAIN)
	_disc(frame, Vector3(-0.28, 0, 0.032), 0.1, PAPER, PLAIN, 8)
	_disc(frame, Vector3(-0.28, 0, 0.036), 0.06, back.darkened(0.3), PLAIN, 6)
	_put(frame, Vector3(0.12, 0.05, 0.03), Vector3(0.42, 0.05, 0.01), PAPER, PLAIN)
	_put(frame, Vector3(0.06, -0.05, 0.03), Vector3(0.3, 0.035, 0.01), PAPER, PLAIN)
