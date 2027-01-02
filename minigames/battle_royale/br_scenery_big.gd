extends RefCounted
## Bilder für die neuen Orte der großen Insel von Mongo Royale (br_map_big.gd). Gleiche Regeln wie in br_scenery.gd: Was fest ist, füllt
## seinen Kasten, Zierde ist flach, hängt an etwas Festem oder hoch über den Köpfen. Alles landet in den Netzen von br_scenery.gd, je
## 64-m-Kachel eins, kostet also keine eigenen Zeichenaufrufe. Der Server ohne Bild baut davon nichts.

const Mesher := preload("res://minigames/battle_royale/br_mesher.gd")
const Kind := Mesher.Kind

## Gebiete wie in br_map_big.gd
enum { VOLCANO = 5, AIRFIELD, TEMPLE, POWER, FAIR, SWAMP, BLOCKS, FARM, CASTLE, CAMP, MEADOW }

## Bodenfarbe je Gebiet (wo keine steht, wächst Gras)
const SOIL := {
	VOLCANO: Color(0.24, 0.22, 0.22), AIRFIELD: Color(0.56, 0.56, 0.36), TEMPLE: Color(0.24, 0.38, 0.16), FAIR: Color(0.66, 0.54, 0.36),
	SWAMP: Color(0.27, 0.29, 0.16), BLOCKS: Color(0.46, 0.5, 0.4), FARM: Color(0.5, 0.58, 0.26), CASTLE: Color(0.36, 0.38, 0.33), CAMP: Color(0.84, 0.72, 0.47),
}
## Farbe der Tafel je Ort
const SIGNS := {
	"power": Color(0.2, 0.2, 0.22), "temple": Color(0.1, 0.34, 0.26), "airfield": Color(0.16, 0.3, 0.46), "volcano": Color(0.42, 0.1, 0.05),
	"blocks": Color(0.3, 0.32, 0.36), "castle": Color(0.22, 0.12, 0.3), "camp": Color(0.06, 0.42, 0.52), "farm": Color(0.34, 0.38, 0.1),
	"swamp": Color(0.2, 0.26, 0.12), "fair": Color(0.62, 0.1, 0.34),
}
const IRON := Color(0.17, 0.18, 0.21)
const STEEL := Color(0.6, 0.62, 0.64)
const CREAM := Color(0.93, 0.89, 0.8)
const CONCRETE := Color(0.66, 0.66, 0.63)
const GOLD := Color(1.0, 0.76, 0.2)
const LAMP := Color(1.0, 0.82, 0.48)
const WOOD := Color(0.5, 0.38, 0.26)
const YELLOW := Color(0.96, 0.74, 0.12)
const TEMPLE_STONE := Color(0.66, 0.62, 0.48, Mesher.CAP_MOSS)
const CASTLE_STONE := Color(0.5, 0.49, 0.5)
const BRIGHT: Array[Color] = [Color(0.88, 0.25, 0.2), Color(0.2, 0.5, 0.75), Color(0.95, 0.75, 0.25), Color(0.3, 0.62, 0.38)]

var _s: RefCounted # br_scenery.gd (ohne Typ, sonst lüden sich die Skripte gegenseitig)
var _rng := RandomNumberGenerator.new()
var _models: Dictionary = {} # Vorlagen: Palmen, kahle Bäume


func _init(scenery: RefCounted) -> void:
	_s = scenery
	_rng.seed = 3751


# --- Werkzeug ----------------------------------------------------------------------------------------------

## Quader in einem Rahmen; off = Lage seiner Mitte darin.
func _b(at: Transform3D, off: Vector3, size: Vector3, color: Color, kind: int = Kind.PLAIN, turn := Vector3.ZERO, base := INF) -> void:
	_s.solid(at.origin).box(at * Transform3D(Basis.from_euler(turn), off), size, color, kind, base)


## Dasselbe für Kleinkram, der in der Ferne verschwindet.
func _f(at: Transform3D, off: Vector3, size: Vector3, color: Color, kind: int = Kind.PLAIN, turn := Vector3.ZERO) -> void:
	_s.fine(at.origin).box(at * Transform3D(Basis.from_euler(turn), off), size, color, kind, INF)


static func _at(pos: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, pos)


func cast_round(bottom: Vector3, radius: float, height: float) -> void:
	_s._caster(bottom).cone(radius, radius, height - 0.05, bottom, Color.WHITE, Kind.PLAIN, 8)


## Scheibe: liegend (turn null) oder gekippt
func _disc(pos: Vector3, radius: float, color: Color, kind: int = Kind.PLAIN, thick := 0.05, turn := Vector3.ZERO, sides := 12) -> void:
	_s.solid(pos).cone(radius, radius, thick, pos, color, kind, sides, turn, pos.y - 3.0)


## Strebe zwischen zwei Punkten
func _bar(part: Mesher.Part, from: Vector3, to: Vector3, wide: float, color: Color, kind: int = Kind.METAL) -> void:
	var way := to - from
	var up := Vector3.UP if absf(way.normalized().y) < 0.98 else Vector3.RIGHT
	part.box(Transform3D(Basis.looking_at(way, up), (from + to) / 2.0), Vector3(wide, wide, way.length()), color, kind, from.y - 9.0)


# --- Bewuchs --------------------------------------------------------------------------------------------------

static func plant_kind(biome: int, pick: float) -> String:
	match biome:
		VOLCANO:
			return "stein" if pick < 0.16 else ("halm" if pick < 0.2 else "")
		AIRFIELD:
			return "halm" if pick < 0.4 else ("gras" if pick < 0.55 else "")
		TEMPLE:
			return "farn" if pick < 0.75 else ("bluete" if pick < 0.8 else "gras")
		POWER:
			return "halm" if pick < 0.1 else ""
		FAIR:
			return "halm" if pick < 0.18 else ("stein" if pick < 0.22 else "")
		SWAMP:
			return "farn" if pick < 0.4 else ("pilz" if pick < 0.5 else ("halm" if pick < 0.85 else "stein"))
		BLOCKS:
			return "gras" if pick < 0.4 else ("stein" if pick < 0.44 else "")
		CASTLE:
			return "duerr" if pick < 0.35 else ("gras" if pick < 0.5 else ("stein" if pick < 0.6 else ""))
		CAMP:
			return "stein" if pick < 0.06 else ("halm" if pick < 0.2 else "")
	return "gras" if pick < 0.7 else ("blume" if pick < 0.94 else "stein")


## Acker als MultiMesh in Reihen. kind 0: Getreide, 1: niedrige Rüben zwischen dem Mais.
func crops(field: Rect2, kind: int, map: RefCounted) -> void:
	var part := Mesher.Part.new()
	var own := RandomNumberGenerator.new()
	own.seed = 50 + kind
	var tone := Color(0.85, 0.7, 0.3) if kind == 0 else Color(0.3, 0.52, 0.2)
	for i in 5:
		var foot := Vector3(own.randf_range(-0.2, 0.2), 0, own.randf_range(-0.14, 0.14))
		var tall := own.randf_range(0.34, 0.43) if kind == 0 else own.randf_range(0.16, 0.26)
		var side := Vector3.RIGHT.rotated(Vector3.UP, own.randf() * PI) * (0.045 if kind == 0 else 0.1)
		var tip := foot + Vector3(own.randf_range(-0.1, 0.1), tall, own.randf_range(-0.1, 0.1))
		part.tri(foot - side, foot + side, tip, tone, Kind.LEAF)
		part.tri(foot + side, foot - side, tip, tone, Kind.LEAF)
	for i in part.normals.size():
		part.normals[i] = Vector3.UP
	var mesh := part.commit()
	const PIECE := 21.0
	var nx := ceili(field.size.x / PIECE)
	var nz := ceili(field.size.y / PIECE)
	for cz in nz:
		for cx in nx:
			var box := Rect2(field.position + field.size * Vector2(float(cx) / nx, float(cz) / nz), field.size / Vector2(nx, nz)).grow(-0.4)
			var middle := Vector3(box.get_center().x, map.ground_y(box.get_center().x, box.get_center().y), box.get_center().y)
			var spots: Array[Transform3D] = []
			var x := ceilf(box.position.x / 0.9) * 0.9 # auf den Furchen des Bodens
			while x < box.end.x:
				var z := box.position.y
				while z < box.end.y:
					z += own.randf_range(0.5, 0.75)
					if map.is_free(x, z, 0.2) and map.road_distance(x, z) > 3.0:
						var at := Vector3(x + own.randf_range(-0.1, 0.1), map.ground_y(x, z), z)
						spots.append(Transform3D(Basis(Vector3.UP, own.randf() * TAU), at - middle))
				x += 0.9
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.mesh = mesh
			multi.instance_count = spots.size()
			for i in spots.size():
				multi.set_instance_transform(i, spots[i])
			var node := MultiMeshInstance3D.new()
			node.multimesh = multi
			node.position = middle
			node.material_override = Mesher.material()
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = 70.0
			node.visibility_range_end_margin = 6.0
			_s._parent.add_child(node)
			_s.meshes += 1


func palm(x: float, y: float, z: float, s: float) -> void:
	var kind := "palme%d" % (_rng.randi() % 3)
	if not _models.has(kind):
		_models[kind] = _make_palm(int(kind.right(1)))
	_s.solid(Vector3(x, y, z)).stamp(_models[kind], Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(x, y, z)))
	_s._caster(Vector3(x, y, z)).cone(1.5 * s, 0.3 * s, 0.9 * s, Vector3(x, y + 3.1 * s, z), Color.WHITE, Kind.PLAIN, 7)


func _make_palm(variant: int) -> Mesher.Part:
	var part := Mesher.Part.new()
	var bark := Color(0.52, 0.4, 0.27)
	for i in 5: # Stamm aus Ringen
		part.cone(0.26 - i * 0.02, 0.2 - i * 0.015, 0.85, Vector3(0, -0.4 + i * 0.75, 0), bark.darkened(0.08 * (i % 2)), Kind.BARK, 7, Vector3.ZERO, 0.0)
	var green: Color = [Color(0.22, 0.5, 0.2), Color(0.32, 0.55, 0.2), Color(0.18, 0.44, 0.24)][variant]
	var count := 8
	for i in count:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / count + variant)
		var side := way.cross(Vector3.UP)
		var spine: Array[Vector3] = [Vector3(0, 3.35, 0), way * 0.8 + Vector3(0, 3.8 + 0.15 * (i % 2), 0), way * 1.7 + Vector3(0, 3.55 + 0.1 * (i % 2), 0), way * 2.35 + Vector3(0, 2.8, 0)]
		var wide := [0.1, 0.38, 0.36, 0.02]
		for k in 3:
			for flip: float in [-1.0, 1.0]: # zwei Hälften, zum Rand hin hängend
				var a := spine[k]
				var b := spine[k + 1]
				var c: Vector3 = b + side * flip * wide[k + 1] - Vector3.UP * 0.16
				var d: Vector3 = a + side * flip * wide[k] - Vector3.UP * 0.16
				var tone := green.lightened(0.06 * k)
				part.tri_out(a, b, c, Vector3(0, -9, 0), tone, Kind.LEAF, 0.0)
				part.tri_out(a, c, d, Vector3(0, -9, 0), tone, Kind.LEAF, 0.0)
				part.tri_out(a, b, c, Vector3(0, 99, 0), tone.darkened(0.3), Kind.LEAF, 0.0)
				part.tri_out(a, c, d, Vector3(0, 99, 0), tone.darkened(0.3), Kind.LEAF, 0.0)
	for i in 3: # Kokosnüsse
		var at := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 3.0) * 0.24 + Vector3(0, 3.2, 0)
		part.block(Vector3.ONE * 0.24, at, Color(0.36, 0.24, 0.15), Kind.PLAIN, Vector3(0.5, i, 0.4))
	return part


func dead_tree(x: float, y: float, z: float, s: float) -> void:
	var kind := "kahl%d" % (_rng.randi() % 3)
	if not _models.has(kind):
		var part := Mesher.Part.new()
		var own := RandomNumberGenerator.new()
		own.seed = 90 + int(kind.right(1))
		var bark := Color(0.33, 0.28, 0.25)
		part.cone(0.3, 0.17, 3.3, Vector3(0, -0.4, 0), bark, Kind.BARK, 7, Vector3.ZERO, 0.0)
		for i in 6:
			var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 6.0 + own.randf() * 0.6)
			var from := Vector3(0, 2.3 + i * 0.12, 0)
			var knee := from + way * own.randf_range(0.6, 1.0) + Vector3.UP * own.randf_range(0.3, 0.7)
			var tip := knee + way.rotated(Vector3.UP, own.randf_range(-0.8, 0.8)) * own.randf_range(0.5, 0.9) + Vector3.UP * own.randf_range(0.2, 0.7)
			_bar(part, from, knee, 0.13, bark, Kind.BARK)
			_bar(part, knee, tip, 0.08, bark.lightened(0.05), Kind.BARK)
			_bar(part, knee, knee + Vector3(own.randf_range(-0.5, 0.5), 0.5, own.randf_range(-0.5, 0.5)), 0.06, bark, Kind.BARK)
		_models[kind] = part
	_s.solid(Vector3(x, y, z)).stamp(_models[kind], Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(x, y, z)))


# --- Vulkan -----------------------------------------------------------------------------------------------------

func lava(at: Vector3, radius: float) -> void:
	_s.solid(at).cone(radius + 0.5, radius, 0.4, at - Vector3(0, 0.4, 0), Color(1.0, 0.27, 0.04), Kind.LAVA, 30, Vector3.ZERO, at.y - 3.0)
	for i in 22: # erkalteter Rand
		var a := TAU * i / 22.0
		_s.fine(at).rock(Vector3(0.7, 0.3, 0.55) * _rng.randf_range(0.7, 1.2), at + Vector3(cos(a) * (radius + 0.3), -0.18, sin(a) * (radius + 0.3)), Color(0.2, 0.18, 0.19), Kind.ROCK, _rng, 0.25, 6, 3)


func lava_stream(points: Array[Vector3]) -> void:
	var part: Mesher.Part = _s.solid(points[0])
	for i in points.size() - 1:
		var way := (points[i + 1] - points[i]).normalized()
		var side := way.cross(Vector3.UP).normalized()
		var a := lerpf(2.0, 0.7, float(i) / points.size())
		var b := lerpf(2.0, 0.7, float(i + 1) / points.size())
		var p := [points[i] - side * a, points[i] + side * a, points[i + 1] + side * b, points[i + 1] - side * b]
		part.tri_out(p[0], p[1], p[2], points[i] - Vector3.UP * 5.0, Color(1.0, 0.25, 0.03), Kind.LAVA, points[i].y - 3.0)
		part.tri_out(p[0], p[2], p[3], points[i] - Vector3.UP * 5.0, Color(1.0, 0.25, 0.03), Kind.LAVA, points[i].y - 3.0)


## Stehende Rauchsäule, weit über den Köpfen: So findet man den Vulkan von überall. Darunter wird sie dünn bis in den Krater, sonst
## schwebte sie von außen gesehen über dem Rand.
func smoke(from: Vector3) -> void:
	var own := RandomNumberGenerator.new()
	own.seed = 3780
	for i in 4:
		var r := 2.2 - i * 0.35
		_s.solid(from).rock(Vector3(r, r * 1.15, r), from + Vector3(own.randf_range(-0.5, 0.5), -3.4 * (i + 1), own.randf_range(-0.5, 0.5)),
				Color(0.34, 0.31, 0.32), Kind.PLAIN, own, 0.16, 8, 5, from.y - 23.0)
	for i in 8:
		var r := 2.6 + i * 1.1
		var at := from + Vector3(i * i * 0.45 + _rng.randf_range(-1, 1), i * 4.6, -i * 1.6 + _rng.randf_range(-1, 1))
		_s.solid(from).rock(Vector3(r, r * 0.8, r), at, Color(0.36, 0.33, 0.34).lightened(i * 0.06), Kind.PLAIN, _rng, 0.16, 8, 5, from.y - 9.0)


func basalt(at: Vector3, r: float, h: float) -> void:
	_s.solid(at).cone(r, r, h, at, _s._shade(Color(0.26, 0.25, 0.28), 0.12), Kind.ROCK, 6, Vector3(0, 0.3, 0))
	_s.solid(at).cone(r * 0.86, r * 0.8, 0.05, at + Vector3(0, h, 0), Color(0.36, 0.35, 0.38), Kind.PLAIN, 6, Vector3(0, 0.3, 0), at.y - 3.0)


## Kasten mit Blech, Anzeige und Lüftung
func machine(at: Transform3D, size: Vector3, color: Color) -> void:
	_b(at, Vector3.ZERO, size, color, Kind.METAL)
	_b(at, Vector3(0, size.y / 2.0, 0), Vector3(size.x + 0.08, 0.1, size.z + 0.08), IRON, Kind.METAL)
	for s: float in [-1.0, 1.0]:
		_f(at, Vector3(-size.x * 0.22, size.y * 0.15, s * size.z / 2.0), Vector3(size.x * 0.4, size.y * 0.35, 0.06), IRON)
		_f(at, Vector3(-size.x * 0.22, size.y * 0.15, s * (size.z / 2.0 + 0.02)), Vector3(size.x * 0.3, size.y * 0.22, 0.05), Color(0.25, 0.95, 0.5), Kind.GLOW)
		for i in 4:
			_f(at, Vector3(size.x * 0.24, size.y * (0.28 - i * 0.14), s * size.z / 2.0), Vector3(size.x * 0.34, 0.07, 0.06), IRON)


# --- Flugplatz ----------------------------------------------------------------------------------------------------

## Markierungen auf der Startbahn, flach aufgemalt
func runway(area: Rect2, y: float) -> void:
	var c := area.get_center()
	var white := Color(0.9, 0.9, 0.86)
	var i := area.position.x + 14.0
	while i < area.end.x - 14.0:
		_s.fine(Vector3(i, y, c.y)).block(Vector3(5.0, 0.03, 0.5), Vector3(i, y, c.y), white, Kind.PLAIN, Vector3.ZERO, y - 3.0)
		i += 9.0
	for s: float in [-1.0, 1.0]:
		var x := c.x + s * (area.size.x / 2.0 - 7.0)
		for k in 6: # Zebra an den Enden
			_s.fine(Vector3(x, y, c.y)).block(Vector3(7.0, 0.03, 1.1), Vector3(x, y, c.y - 6.2 + k * 2.48), white, Kind.PLAIN, Vector3.ZERO, y - 3.0)
		for k in 4:
			var at := Vector3(c.x - 46.0 + k * 31.0, y, c.y + s * (area.size.y / 2.0 - 0.9))
			_s.solid(at).block(Vector3(31.0, 0.03, 0.3), at, YELLOW, Kind.PLAIN, Vector3.ZERO, y - 3.0)


func windsock(foot: Vector3) -> void:
	_b(_at(foot), Vector3(0, 3.0, 0), Vector3(0.2, 6.0, 0.2), STEEL, Kind.METAL)
	for i in 4:
		_s.solid(foot).cone(0.5 - i * 0.07, 0.43 - i * 0.07, 0.7, foot + Vector3(0.1 + i * 0.68, 5.7 - i * 0.05, 0), Color(0.95, 0.35, 0.15) if i % 2 == 0 else CREAM, Kind.PLAIN, 8, Vector3(0, 0, -PI / 2.0), foot.y - 3.0)


func hall_front(c: Vector3, number: String) -> void:
	var at := _at(c + Vector3(0, 0, 8.0))
	for s: float in [-1.0, 1.0]:
		_b(at, Vector3(s * 5.9, 2.35, 0.04), Vector3(0.3, 4.7, 0.3), YELLOW, Kind.STRIPES)
		for i in 3: # Stahlträger innen an der Wand
			_b(_at(c), Vector3(s * 10.5, 3.0, -5.5 + i * 5.0), Vector3(0.25, 6.0, 0.3), IRON, Kind.METAL)
	_b(at, Vector3(0, 4.7, 0.04), Vector3(12.0, 0.3, 0.3), YELLOW, Kind.STRIPES)
	_disc(c + Vector3(0, 5.42, 7.98), 0.54, CREAM, Kind.PLAIN, 0.1, Vector3(PI / 2.0, 0, 0), 14) # auf dem Sturz über dem Tor
	for x: float in ([0.0] if number == "1" else [-0.15, 0.15]):
		_b(at, Vector3(x, 5.42, 0.1), Vector3(0.14, 0.6, 0.06), IRON)


func tower(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, size, CREAM, Kind.PLASTER)
	for i in 3:
		_b(at, Vector3(0, -size.y / 2.0 + 2.6 + i * 3.0, 0), Vector3(size.x + 0.1, 0.9, size.z + 0.1), Color(0.8, 0.22, 0.16), Kind.PLASTER)
	for i in 4:
		var side := at * Transform3D(Basis(Vector3.UP, i * PI / 2.0), Vector3.ZERO)
		for k in 3:
			_b(side, Vector3(0, -size.y / 2.0 + 1.4 + k * 3.0, size.z / 2.0 + 0.03), Vector3(0.9, 0.9, 0.08), Color(0.2, 0.32, 0.4), Kind.METAL)


func tower_cabin(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3(0, -size.y / 2.0 + 0.5, 0), Vector3(size.x, 1.0, size.z), CREAM, Kind.PLASTER)
	_b(at, Vector3(0, 0.25, 0), Vector3(size.x - 0.2, 1.8, size.z - 0.2), Color(0.2, 0.42, 0.52), Kind.METAL)
	_b(at, Vector3(0, size.y / 2.0 - 0.3, 0), Vector3(size.x + 0.6, 0.6, size.z + 0.6), Color(0.8, 0.22, 0.16), Kind.METAL)
	for x: float in [-1.0, -0.33, 0.33, 1.0]:
		for z: float in [-1.0, -0.33, 0.33, 1.0]:
			if absf(x) == 1.0 or absf(z) == 1.0:
				_b(at, Vector3(x * (size.x / 2.0 - 0.1), 0.25, z * (size.z / 2.0 - 0.1)), Vector3(0.14, 1.8, 0.14), CREAM)
	_b(at, Vector3(2.4, size.y / 2.0 + 1.0, 2.4), Vector3(0.1, 2.0, 0.1), IRON, Kind.METAL)


func tank(at: Vector3, r: float, h: float) -> void:
	var part: Mesher.Part = _s.solid(at)
	part.cone(r, r, h, at, Color(0.9, 0.9, 0.86), Kind.METAL, 16)
	part.cone(r + 0.03, r + 0.03, 0.5, at + Vector3(0, h * 0.55, 0), Color(0.8, 0.22, 0.16), Kind.METAL, 16)
	part.cone(r, 0.3, 0.5, at + Vector3(0, h, 0), Color(0.75, 0.75, 0.72), Kind.METAL, 16, Vector3.ZERO, at.y)


func luggage(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3(0, -size.y / 2.0 + 0.35, 0), Vector3(size.x, 0.4, size.z), IRON, Kind.METAL)
	for i in 6:
		var x := (i % 3 - 1.0) * size.x / 3.1
		var tall := size.y - 0.55 - (0.16 if i % 2 == 0 else 0.0)
		_b(at, Vector3(x, -size.y / 2.0 + 0.55 + tall / 2.0, (i / 3 - 0.5) * size.z * 0.5), Vector3(size.x / 3.2, tall, size.z * 0.48), BRIGHT[i % 4].darkened(0.1), Kind.PLAIN)


func runway_lamp(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, size, YELLOW, Kind.STRIPES)
	_b(at, Vector3(0, size.y / 2.0 + 0.1, 0), Vector3(0.3, 0.2, 0.3), Color(0.4, 0.75, 1.0), Kind.GLOW)


## frame: Mitte auf dem Boden, vorn ist -Z
func plane(frame: Transform3D, long: float, color: Color, tail: bool) -> void:
	var part: Mesher.Part = _s.solid(frame.origin)
	var along := (frame.basis * Basis(Vector3.RIGHT, -PI / 2.0)).get_euler() # Kegelachse nach vorn
	var back := frame * Vector3(0, 1.15, long / 2.0)
	part.cone(1.05 if not tail else 0.7, 1.15, long * 0.3, back, color, Kind.RIBS, 12, along, frame.origin.y)
	part.cone(1.15, 1.15, long * 0.5, frame * Vector3(0, 1.15, long * 0.2), color, Kind.RIBS, 12, along, frame.origin.y)
	part.cone(1.15, 0.45 if not tail else 1.05, long * 0.2, frame * Vector3(0, 1.15, -long * 0.3), IRON if tail else CREAM, Kind.METAL, 12, along, frame.origin.y)
	if tail:
		_b(frame, Vector3(0, 2.9, long / 2.0 - 0.9), Vector3(0.28, 2.2, 1.6), BRIGHT[0], Kind.METAL)
		_b(frame, Vector3(0, 1.9, long / 2.0 - 0.8), Vector3(3.6, 0.16, 1.2), color, Kind.RIBS)
		return
	_b(frame, Vector3(0, 2.2, -long * 0.18), Vector3(1.2, 0.5, 1.6), Color(0.2, 0.42, 0.52), Kind.METAL)
	for s: float in [-1.0, 1.0]:
		_b(frame, Vector3(s * 4.2, 0.75 if s > 0.0 else 0.4, -0.8), Vector3(6.4, 0.45, 2.2), color, Kind.RIBS)
		_b(frame, Vector3(s * 7.0, 0.77 if s > 0.0 else 0.42, -0.8), Vector3(0.8, 0.5, 2.25), CREAM, Kind.METAL)
		for i in 4:
			_f(frame, Vector3(s * 1.08, 1.5, -1.6 + i * 1.2), Vector3(0.12, 0.45, 0.45), Color(0.2, 0.42, 0.52), Kind.METAL)
	_b(frame, Vector3(0.1, 1.2, -long / 2.0 - 0.05), Vector3(0.24, 2.0, 0.14), IRON, Kind.METAL, Vector3(0, 0, 0.5)) # Propeller, verbogen


# --- Tempel -------------------------------------------------------------------------------------------------------

func temple_step(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, size, TEMPLE_STONE, Kind.BRICK)
	if size.x > 3.0: # Gesims mit Zierband
		_b(at, Vector3(0, size.y / 2.0 - 0.22, 0), Vector3(size.x + 0.16, 0.24, size.z + 0.16), Color(0.72, 0.68, 0.54), Kind.PLAIN)
		var count := int(size.x / 2.0)
		for i in 4:
			var side := at * Transform3D(Basis(Vector3.UP, i * PI / 2.0), Vector3.ZERO)
			for k in count:
				_f(side, Vector3((k - (count - 1) / 2.0) * 2.0, 0.15, size.z / 2.0 + 0.04), Vector3(0.8, 0.8, 0.1), Color(0.5, 0.46, 0.34) if k % 2 == 0 else Color(0.24, 0.5, 0.42), Kind.PLAIN)


func temple_stairs(at: Transform3D, size: Vector3) -> void:
	_s._inset = 0.15
	_b(at, Vector3(0, -0.05, 0), size - Vector3(0, 0.1, 0), TEMPLE_STONE.darkened(0.2), Kind.BRICK)
	var low := at * Vector3(0, size.y / 2.0, size.z / 2.0)
	var high := at * Vector3(0, size.y / 2.0, -size.z / 2.0)
	var steps := 34
	for i in steps:
		var a := low.lerp(high, float(i) / steps)
		var b := low.lerp(high, float(i + 1) / steps)
		var box := Transform3D(Basis.IDENTITY, Vector3(a.x, (a.y + b.y) / 2.0 - 0.1, (a.z + b.z) / 2.0))
		_b(box, Vector3.ZERO, Vector3(size.x, absf(b.y - a.y), absf(a.z - b.z) + 0.02), TEMPLE_STONE.lightened(0.05 * (i % 2)), Kind.PLAIN)


func idol(at: Transform3D, size: Vector3) -> void:
	var low := -size.y / 2.0
	_b(at, Vector3(0, low + 0.3, 0), Vector3(size.x, 0.6, size.z), TEMPLE_STONE, Kind.BRICK)
	_b(at, Vector3(0, low + 0.95, 0), Vector3(0.8, 0.8, 0.6), GOLD, Kind.METAL)
	_b(at, Vector3(0, low + 1.6, 0), Vector3(1.0, 0.65, 0.75), GOLD, Kind.METAL)
	for s: float in [-1.0, 1.0]:
		_b(at, Vector3(s * 0.24, low + 1.68, 0.38), Vector3(0.2, 0.2, 0.06), Color(0.2, 1.0, 0.7), Kind.GLOW)
		_b(at, Vector3(s * 0.52, low + 1.0, 0.1), Vector3(0.22, 0.7, 0.3), GOLD, Kind.METAL)
	_b(at, Vector3(0, low + 1.42, 0.38), Vector3(0.5, 0.1, 0.06), IRON)


func column(at: Vector3, r: float, h: float, whole: bool) -> void:
	var part: Mesher.Part = _s.solid(at)
	part.cone(r, r * 0.92, h, at, TEMPLE_STONE, Kind.BRICK, 10)
	part.cone(r + 0.15, r + 0.1, 0.35, at + Vector3(0, 0.25, 0), TEMPLE_STONE.darkened(0.1), Kind.PLAIN, 10, Vector3.ZERO, at.y)
	if whole:
		part.block(Vector3(r * 2.4, 0.4, r * 2.4), at + Vector3(0, h - 0.2, 0), TEMPLE_STONE, Kind.PLAIN, Vector3.ZERO, at.y)
	else:
		part.rock(Vector3(r * 0.85, 0.3, r * 0.85), at + Vector3(0, h, 0), TEMPLE_STONE, Kind.ROCK, _rng, 0.3, 7, 3, at.y)


func stone_head(at: Transform3D, size: Vector3) -> void:
	var tone := Color(0.55, 0.53, 0.47, Mesher.CAP_MOSS)
	_b(at, Vector3.ZERO, size, tone, Kind.ROCK)
	_b(at, Vector3(0, size.y * 0.2, size.z / 2.0 + 0.02), Vector3(size.x + 0.1, 0.4, 0.3), tone, Kind.ROCK) # Brauen
	_b(at, Vector3(0, -size.y * 0.02, size.z / 2.0 + 0.1), Vector3(0.5, 1.2, 0.3), tone.lightened(0.05), Kind.ROCK)
	_b(at, Vector3(0, -size.y * 0.28, size.z / 2.0 + 0.03), Vector3(1.3, 0.34, 0.16), tone.darkened(0.25), Kind.ROCK)
	for s: float in [-1.0, 1.0]:
		_b(at, Vector3(s * 0.65, size.y * 0.07, size.z / 2.0 + 0.01), Vector3(0.5, 0.34, 0.1), Color(0.13, 0.13, 0.12))
		_b(at, Vector3(s * (size.x / 2.0 + 0.06), 0, 0.1), Vector3(0.16, 1.3, 0.7), tone.darkened(0.1), Kind.ROCK)


func ruin(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3(0, -0.12, 0), size - Vector3(0, 0.24, 0), TEMPLE_STONE, Kind.BRICK)
	var count := maxi(3, roundi(size.x / 1.1))
	for i in count: # bröckelige Krone
		_b(at, Vector3(((i + 0.5) / count - 0.5) * size.x, size.y / 2.0 - 0.14, 0), Vector3(size.x / count * _rng.randf_range(0.7, 0.98), _rng.randf_range(0.16, 0.3), size.z * 0.96), TEMPLE_STONE.lightened(0.06), Kind.PLAIN)
	_f(at, Vector3(0, 0.1, size.z / 2.0 + 0.02), Vector3(0.9, 0.9, 0.08), Color(0.24, 0.5, 0.42))
	_f(at, Vector3(0, 0.1, -size.z / 2.0 - 0.02), Vector3(0.9, 0.9, 0.08), Color(0.24, 0.5, 0.42))


# --- Kraftwerk ------------------------------------------------------------------------------------------------------

func cooling_wall(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, size, CONCRETE, Kind.PLASTER)
	_b(at, Vector3(0, 0, size.z / 2.0), Vector3(0.3, size.y, 0.16), CONCRETE.darkened(0.15), Kind.PLAIN)


## Der geschwungene Teil ab 7 m Höhe, innen und außen, dazu Dampf
func cooling_tower(c: Vector3) -> void:
	var part: Mesher.Part = _s.solid(c)
	var shape := [[6.9, 10.0], [10.0, 9.3], [14.0, 8.7], [18.0, 8.6], [23.0, 9.2]]
	var sides := 24
	for i in shape.size() - 1:
		for k in sides:
			var a := TAU * k / sides
			var b := TAU * (k + 1) / sides
			var ring := func(angle: float, row: Array, less: float) -> Vector3: return c + Vector3(cos(angle) * (row[1] - less), row[0], sin(angle) * (row[1] - less))
			var tone := CONCRETE.darkened(0.05 * (k % 2))
			if i == shape.size() - 2 and k % 4 < 2:
				tone = Color(0.8, 0.2, 0.15)
			var middle := c + Vector3(0, (shape[i][0] + shape[i + 1][0]) / 2.0, 0)
			for less: float in [0.0, 0.4]:
				var p := [ring.call(a, shape[i], less), ring.call(b, shape[i], less), ring.call(b, shape[i + 1], less), ring.call(a, shape[i + 1], less)]
				# innen zeigt die Fläche zur Mitte
				var behind: Vector3 = middle if less == 0.0 else middle + (p[0] + p[2] - middle * 2.0) * 2.0
				part.tri_out(p[0], p[1], p[2], behind, tone if less == 0.0 else CONCRETE.darkened(0.3), Kind.PLASTER, c.y - 2.0)
				part.tri_out(p[0], p[2], p[3], behind, tone if less == 0.0 else CONCRETE.darkened(0.3), Kind.PLASTER, c.y - 2.0)
	_disc(c + Vector3(0, 0.02, 0), 8.8, Color(0.32, 0.5, 0.4), Kind.ICE, 0.03, Vector3.ZERO, 20)
	for i in 5: # Dampf
		part.rock(Vector3(5.6 + i * 0.9, 3.0, 5.6 + i * 0.9), c + Vector3(i * 2.0, 25.5 + i * 3.6, -i * 1.1), Color(0.93, 0.94, 0.96), Kind.PLAIN, _rng, 0.15, 8, 4, c.y - 9.0)


func chimney(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, size, CREAM, Kind.PLASTER)
	for i in 5:
		_b(at, Vector3(0, size.y / 2.0 - 1.6 - i * 6.0, 0), Vector3(size.x + 0.06, 3.0, size.z + 0.06), Color(0.82, 0.2, 0.15), Kind.PLASTER)
	_b(at, Vector3(0, size.y / 2.0 + 0.1, 0), Vector3(size.x + 0.4, 0.5, size.z + 0.4), IRON, Kind.METAL)
	_b(at, Vector3(0, size.y / 2.0 + 0.7, 0), Vector3(0.4, 0.5, 0.4), Color(1.0, 0.2, 0.12), Kind.GLOW)


func transformer(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, size, Color(0.42, 0.5, 0.46), Kind.RIBS)
	_b(at, Vector3(0, size.y / 2.0, 0), Vector3(size.x + 0.1, 0.14, size.z + 0.1), IRON, Kind.METAL)
	for x: float in [-0.9, 0.0, 0.9]: # Isolatoren
		for k in 3:
			_s.solid(at.origin).cone(0.24 - k * 0.03, 0.2 - k * 0.03, 0.22, at * Vector3(x, size.y / 2.0 + 0.06 + k * 0.26, 0), Color(0.62, 0.3, 0.2), Kind.METAL, 8, Vector3.ZERO, at.origin.y - 3.0)
	for s: float in [-1.0, 1.0]:
		_f(at, Vector3(0.7, 0.1, s * (size.z / 2.0 + 0.03)), Vector3(0.7, 0.7, 0.05), YELLOW, Kind.PLAIN, Vector3(0, 0, PI / 4.0))
		_f(at, Vector3(0.7, 0.1, s * (size.z / 2.0 + 0.05)), Vector3(0.12, 0.5, 0.05), IRON, Kind.PLAIN, Vector3(0, 0, -0.5))


func pylon(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, Vector3(size.x, size.y, size.z), STEEL, Kind.RIBS)
	for i in 2:
		_b(at, Vector3(0, size.y / 2.0 - 0.8 - i * 2.0, 0), Vector3(5.4 - i * 1.0, 0.25, 0.25), STEEL, Kind.METAL)
		for x: float in [-1.0, 1.0]:
			_b(at, Vector3(x * (2.5 - i * 0.5), size.y / 2.0 - 1.3 - i * 2.0, 0), Vector3(0.16, 0.8, 0.16), Color(0.62, 0.3, 0.2), Kind.METAL)


## Rohr entlang der längeren waagerechten Seite, füllt seinen Kasten
func pipe(at: Transform3D, size: Vector3) -> void:
	_s._inset = 0.15
	var along_x := size.x > size.z
	var long := size.x if along_x else size.z
	var r := size.y / 2.0 + 0.04
	var way := Vector3.RIGHT if along_x else Vector3.BACK
	var turn := (at.basis * (Basis(Vector3.BACK, -PI / 2.0) if along_x else Basis(Vector3.RIGHT, PI / 2.0))).get_euler()
	var part: Mesher.Part = _s.solid(at.origin)
	part.cone(r, r, long, at * (way * -long / 2.0), Color(0.5, 0.56, 0.58), Kind.METAL, 12, turn, at.origin.y - size.y / 2.0)
	for i in 4:
		part.cone(r + 0.1, r + 0.1, 0.24, at * (way * (long * (i / 3.0 - 0.5) * 0.94 - 0.12)), Color(0.72, 0.3, 0.16), Kind.METAL, 12, turn, at.origin.y - 3.0)


func beam(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, size, Color(0.42, 0.44, 0.48), Kind.METAL)


func barrier(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, size, CONCRETE, Kind.PLASTER)
	_b(at, Vector3(0, size.y * 0.22, 0), Vector3(size.x + 0.02, 0.34, size.z + 0.04), Color(0.9, 0.3, 0.1), Kind.STRIPES)


# --- Rummel ------------------------------------------------------------------------------------------------------------

func wheel_leg(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, size, Color(0.25, 0.42, 0.62), Kind.METAL)
	for i in 7:
		_b(at, Vector3(0, -size.y / 2.0 + 1.6 + i * 2.05, 0), Vector3(size.x + 0.06, 0.5, size.z + 0.06), CREAM if i % 2 == 0 else BRIGHT[0], Kind.METAL)


func ferris_wheel(hub: Vector3, radius: float) -> void:
	var part: Mesher.Part = _s.solid(hub)
	part.cone(1.0, 1.0, 4.0, hub - Vector3(0, 0, 2.0), GOLD, Kind.METAL, 12, Vector3(PI / 2.0, 0, 0), hub.y - 9.0)
	var count := 12
	for i in count:
		var a := TAU * i / count + 0.13
		var b := TAU * (i + 1) / count + 0.13
		var p := hub + Vector3(cos(a), sin(a), 0) * radius
		var q := hub + Vector3(cos(b), sin(b), 0) * radius
		for z: float in [-0.9, 0.9]:
			if i != 4 or z > 0.0: # ein Stück Felge fehlt
				_bar(part, p + Vector3(0, 0, z), q + Vector3(0, 0, z), 0.24, BRIGHT[i % 4])
			_bar(part, hub + Vector3(0, 0, z), p + Vector3(0, 0, z), 0.16, CREAM)
			part.block(Vector3.ONE * 0.3, p + Vector3(0, 0, z * 1.1), LAMP if i % 3 != 1 else Color(0.3, 0.27, 0.24), Kind.GLOW if i % 3 != 1 else Kind.PLAIN)
		if i == 9: # eine Gondel ist weg
			continue
		var cabin := p - Vector3(0, 0.75, 0)
		part.block(Vector3(1.5, 0.7, 1.3), cabin - Vector3(0, 0.25, 0), BRIGHT[(i + 1) % 4], Kind.METAL, Vector3(0, 0, 0.12 * ((i % 3) - 1)), hub.y - 30.0)
		part.block(Vector3(1.6, 0.14, 1.4), cabin + Vector3(0, 0.85, 0), CREAM, Kind.PLAIN, Vector3.ZERO, hub.y - 30.0)
		for x: float in [-0.65, 0.65]:
			part.block(Vector3(0.08, 0.9, 0.08), cabin + Vector3(x, 0.4, 0), IRON, Kind.METAL)
	_s._caster(hub).cone(radius, radius, 0.3, hub - Vector3(0, 0, 0.15), Color.WHITE, Kind.PLAIN, 14, Vector3(PI / 2.0, 0, 0))


func carousel(c: Vector3) -> void:
	var part: Mesher.Part = _s.solid(c)
	_disc(c + Vector3(0, 0.02, 0), 5.3, Color(0.8, 0.66, 0.44), Kind.FLOOR, 0.05, Vector3.ZERO, 18)
	part.cone(1.0, 1.0, 4.4, c, Color(0.9, 0.3, 0.35), Kind.STRIPES, 12)
	for i in 12: # Dach aus bunten Keilen
		var a := TAU * i / 12.0
		var b := TAU * (i + 1) / 12.0
		var p := c + Vector3(cos(a) * 5.6, 3.5, sin(a) * 5.6)
		var q := c + Vector3(cos(b) * 5.6, 3.5, sin(b) * 5.6)
		part.tri_out(p, q, c + Vector3(0, 5.6, 0), c, BRIGHT[0] if i % 2 == 0 else CREAM, Kind.PLAIN, c.y - 5.0)
		part.tri_out(p, q, c + Vector3(0, 3.6, 0), c + Vector3(0, 9, 0), Color(0.5, 0.2, 0.22), Kind.PLAIN, c.y - 5.0)
		part.box(Transform3D(Basis(Vector3.UP, -(a + b) / 2.0 + PI / 2.0), (p + q) / 2.0), Vector3(2.95, 0.6, 0.12), GOLD if i % 2 == 0 else BRIGHT[1], Kind.METAL, c.y - 5.0)
		part.block(Vector3.ONE * 0.2, p, LAMP, Kind.GLOW)
	part.cone(0.3, 0.0, 1.0, c + Vector3(0, 5.5, 0), GOLD, Kind.METAL, 8)
	_s._caster(c).cone(5.5, 0.1, 2.0, c + Vector3(0, 3.55, 0), Color.WHITE, Kind.PLAIN, 10)


func horse(at: Transform3D, size: Vector3, index: int) -> void:
	var low := -size.y / 2.0
	var coat: Color = [CREAM, Color(0.35, 0.24, 0.18), Color(0.75, 0.55, 0.35)][index % 3]
	_b(at, Vector3(0, low + 1.0, 0), Vector3(0.5, 0.55, 1.15), coat)
	_b(at, Vector3(0, low + 1.32, 0), Vector3(0.54, 0.14, 0.5), BRIGHT[index % 4])
	_b(at, Vector3(0, low + 1.42, -0.58), Vector3(0.3, 0.7, 0.32), coat, Kind.PLAIN, Vector3(0.35, 0, 0))
	_b(at, Vector3(0, low + 1.66, -0.78), Vector3(0.26, 0.28, 0.5), coat)
	_b(at, Vector3(0, low + 1.5, -0.44), Vector3(0.1, 0.6, 0.16), coat.darkened(0.4))
	for x: float in [-0.17, 0.17]:
		for z: float in [-0.4, 0.42]:
			_b(at, Vector3(x, low + 0.38, z), Vector3(0.14, 0.76, 0.16), coat.darkened(0.1))
	_b(at, Vector3(0, low + 1.8, 0), Vector3(0.07, 3.6, 0.07), GOLD, Kind.METAL)


func tent_wall(at: Transform3D, size: Vector3) -> void:
	for i in 4:
		_b(at, Vector3((i - 1.5) * size.x / 4.0, 0, 0), Vector3(size.x / 4.0, size.y, size.z), BRIGHT[0] if i % 2 == 0 else CREAM)


func tent_roof(c: Vector3, radius: float, tall: float) -> void:
	var part: Mesher.Part = _s.solid(c)
	for i in 24:
		var a := TAU * i / 24.0
		var b := TAU * (i + 1) / 24.0
		var tone := BRIGHT[0] if i % 2 == 0 else CREAM
		var p := [c + Vector3(sin(a), 0, cos(a)) * radius, c + Vector3(sin(b), 0, cos(b)) * radius, c + Vector3(sin(b) * 1.2, tall, cos(b) * 1.2), c + Vector3(sin(a) * 1.2, tall, cos(a) * 1.2)]
		part.tri_out(p[0], p[1], p[2], c, tone, Kind.PLAIN, c.y - 5.0)
		part.tri_out(p[0], p[2], p[3], c, tone, Kind.PLAIN, c.y - 5.0)
		part.tri_out(p[0], p[1], c + Vector3(0, 0.02, 0), c + Vector3(0, 5, 0), tone.darkened(0.3), Kind.PLAIN, c.y - 5.0)
	part.cone(1.25, 0.1, 1.0, c + Vector3(0, tall, 0), GOLD, Kind.METAL, 10)
	part.block(Vector3(0.1, 2.0, 0.1), c + Vector3(0, tall + 1.8, 0), IRON, Kind.METAL)
	part.block(Vector3(1.3, 0.7, 0.05), c + Vector3(0.7, tall + 2.4, 0), BRIGHT[2], Kind.PLAIN)
	_disc(c - Vector3(0, 3.38, 0), 6.5, Color(0.82, 0.62, 0.36), Kind.PLAIN, 0.03, Vector3.ZERO, 20) # Manege
	_s._caster(c).cone(radius - 0.1, 1.1, tall, c, Color.WHITE, Kind.PLAIN, 12)


func podium(at: Vector3, r: float, h: float) -> void:
	_s.solid(at).cone(r, r * 0.85, h, at, BRIGHT[1], Kind.STRIPES, 12)
	_s.solid(at).cone(r * 0.9, r * 0.9, 0.08, at + Vector3(0, h - 0.04, 0), GOLD, Kind.METAL, 12)


## Gleis der Achterbahn: zwei Rohre und Schwellen; am Ende bricht es ab.
func coaster(track: Array[Vector3]) -> void:
	for i in track.size() - 1:
		var before := track[maxi(0, i - 1)]
		var after := track[mini(track.size() - 1, i + 2)]
		var last := track[i]
		for k in range(1, 7):
			if i == track.size() - 2 and k > 3:
				break
			var p := track[i].cubic_interpolate(track[i + 1], before, after, k / 6.0)
			var part: Mesher.Part = _s.solid(last)
			var side := (p - last).cross(Vector3.UP).normalized() * 0.6
			for s: float in [-1.0, 1.0]:
				_bar(part, last + side * s + Vector3.UP * 0.2, p + side * s + Vector3.UP * 0.2, 0.16, BRIGHT[0])
			_bar(part, last, p, 0.26, Color(0.25, 0.42, 0.62))
			_bar(part, p - side, p + side, 0.12, CREAM)
			last = p
	var top := track[3] + Vector3(0, 0.75, 0) # ein Wagen hängt noch oben
	_b(_at(top), Vector3.ZERO, Vector3(3.0, 0.8, 1.3), BRIGHT[2], Kind.METAL)
	_b(_at(top), Vector3(-0.4, 0.6, 0), Vector3(0.3, 0.9, 1.1), IRON)


func coaster_car(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3(0, -size.y * 0.15, 0), Vector3(size.x, size.y * 0.7, size.z), BRIGHT[2], Kind.METAL)
	_b(at, Vector3(0, -size.y * 0.1, 0), Vector3(size.x + 0.05, 0.25, size.z + 0.05), BRIGHT[0], Kind.METAL)
	for z: float in [-0.3, 0.3]:
		_b(at, Vector3(0, size.y * 0.3, z * size.z), Vector3(size.x * 0.9, size.y * 0.5, 0.3), IRON)
	_b(at, Vector3(0, -size.y * 0.1, -size.z / 2.0 - 0.1), Vector3(size.x * 0.7, 0.5, 0.3), CREAM, Kind.METAL)


func teacup(at: Vector3, r: float, h: float, index: int) -> void:
	var part: Mesher.Part = _s.solid(at)
	part.cone(r * 0.85, r, h, at, [CREAM, Color(0.55, 0.78, 0.85), Color(0.95, 0.7, 0.72)][index], Kind.METAL, 14)
	part.cone(r * 0.98, r * 1.02, 0.14, at + Vector3(0, h * 0.72, 0), BRIGHT[index], Kind.PLAIN, 14, Vector3.ZERO, at.y)
	part.cone(r * 0.88, r * 0.88, 0.04, at + Vector3(0, h, 0), Color(0.45, 0.26, 0.14), Kind.PLAIN, 14, Vector3.ZERO, at.y)
	part.cone(r * 1.25, r * 1.3, 0.1, at + Vector3(0, 0.28, 0), CREAM, Kind.METAL, 14, Vector3.ZERO, at.y)


func show_wagon(at: Transform3D, size: Vector3, tone: int) -> void:
	_b(at, Vector3.ZERO, size, BRIGHT[tone], Kind.WOOD)
	_b(at, Vector3(0, size.y / 2.0 - 0.1, 0), Vector3(size.x + 0.2, 0.24, size.z + 0.2), GOLD, Kind.METAL)
	for s: float in [-1.0, 1.0]:
		_b(at, Vector3(0, 0.25, s * (size.z / 2.0 + 0.02)), Vector3(size.x * 0.62, size.y * 0.3, 0.08), CREAM)
		for i in 5:
			_f(at, Vector3((i - 2) * size.x * 0.13, 0.25, s * (size.z / 2.0 + 0.05)), Vector3(0.34, 0.34, 0.07), BRIGHT[(i + tone + 1) % 4], Kind.PLAIN, Vector3(0, 0, PI / 4.0))
		for x: float in [-1.0, 1.0]:
			_s.solid(at.origin).cone(0.5, 0.5, 0.1, at * Vector3(x * size.x * 0.32, -size.y / 2.0 + 0.7, s * size.z / 2.0), GOLD.darkened(0.2), Kind.METAL, 10, (at.basis * Basis(Vector3.RIGHT, s * PI / 2.0)).get_euler(), at.origin.y - 3.0)


# --- Moor -----------------------------------------------------------------------------------------------------------------

func pool(at: Vector3, radius: float) -> void:
	_s.solid(at).cone(radius + 0.4, radius, 0.35, at - Vector3(0, 0.35, 0), Color(0.16, 0.2, 0.12), Kind.MUD, 22, Vector3.ZERO, at.y - 3.0)
	for i in int(radius * 2.2): # Seerosen und Schilfbüschel am Rand
		var a := _rng.randf() * TAU
		var p := at + Vector3(cos(a), 0, sin(a)) * radius * sqrt(_rng.randf()) * 0.9
		_s.fine(at).cone(0.34, 0.34, 0.03, p, Color(0.28, 0.48, 0.18), Kind.PLAIN, 7, Vector3.ZERO, at.y - 3.0)
		if i % 4 == 0:
			_s.fine(at).cone(0.05, 0.16, 0.12, p + Vector3(0, 0.03, 0), Color(0.95, 0.75, 0.85), Kind.PLAIN, 6, Vector3.ZERO, at.y - 3.0)


## Bohlen über dem Wasser, flach genug zum Darüberlaufen
func boardwalk(from: Vector3, to: Vector3) -> void:
	var way := to - from
	var count := int(way.length() / 0.55)
	var turn := atan2(-way.z, way.x)
	for i in count:
		var p := from.lerp(to, (i + 0.5) / count)
		_s.fine(p).block(Vector3(0.48, 0.06, 1.7 + 0.2 * (i % 3)), p, Color(0.45, 0.35, 0.24).darkened(0.08 * (i % 3)), Kind.WOOD, Vector3(0, turn + 0.03 * ((i % 3) - 1), 0), p.y - 1.0)


func barge(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3(0, -0.05, 0), Vector3(size.x, size.y - 0.1, size.z), Color(0.42, 0.34, 0.25), Kind.WOOD)
	_b(at, Vector3(0, size.y / 2.0 - 0.08, 0), Vector3(size.x - 0.3, 0.06, size.z - 0.4), Color(0.2, 0.16, 0.12))
	for s: float in [-1.0, 1.0]:
		_b(at, Vector3(s * (size.x / 2.0 - 0.06), size.y / 2.0, 0), Vector3(0.16, 0.14, size.z + 0.06), BRIGHT[3].darkened(0.2), Kind.WOOD)
	for z: float in [-1.0, 0.3, 1.3]:
		_b(at, Vector3(0, size.y / 2.0 - 0.02, z), Vector3(size.x - 0.1, 0.07, 0.3), Color(0.55, 0.44, 0.3), Kind.WOOD)


## Riesenpilz: der Hut ist höher als jeder Kopf
func big_mushroom(at: Vector3, r: float, h: float) -> void:
	var part: Mesher.Part = _s.solid(at)
	var cap: Color = [Color(0.62, 0.2, 0.3), Color(0.45, 0.3, 0.55), Color(0.72, 0.45, 0.2)][_rng.randi() % 3]
	part.cone(r, r * 0.75, h, at, Color(0.82, 0.78, 0.66), Kind.PLASTER, 9)
	part.cone(2.0, 1.5, 0.45, at + Vector3(0, h - 0.1, 0), cap, Kind.PLAIN, 12, Vector3.ZERO, at.y)
	part.cone(1.5, 0.35, 0.6, at + Vector3(0, h + 0.35, 0), cap.lightened(0.08), Kind.PLAIN, 12, Vector3.ZERO, at.y)
	for i in 6:
		var a := TAU * i / 6.0
		part.cone(0.2, 0.16, 0.06, at + Vector3(cos(a) * 1.2, h + 0.46, sin(a) * 1.2), Color(0.95, 0.92, 0.8), Kind.PLAIN, 7, Vector3(sin(a) * 0.5, 0, -cos(a) * 0.5), at.y)
		part.block(Vector3(0.14, 0.14, 0.14), at + Vector3(cos(a + 0.5) * 1.5, h - 0.16, sin(a + 0.5) * 1.5), Color(0.5, 1.0, 0.7), Kind.GLOW)
	_s._caster(at).cone(1.9, 0.4, 0.9, at + Vector3(0, h, 0), Color.WHITE, Kind.PLAIN, 8)


func cauldron(at: Vector3, r: float, h: float) -> void:
	var part: Mesher.Part = _s.solid(at)
	part.cone(r * 0.75, r, h, at, IRON, Kind.METAL, 12)
	part.cone(r + 0.06, r + 0.06, 0.14, at + Vector3(0, h - 0.12, 0), IRON.lightened(0.1), Kind.METAL, 12, Vector3.ZERO, at.y)
	part.cone(r * 0.86, r * 0.86, 0.05, at + Vector3(0, h, 0), Color(0.4, 1.0, 0.3), Kind.GLOW, 12)
	for i in 5:
		part.cone(0.13, 0.06, 0.12, at + Vector3(cos(i * 2.1) * 0.5, h + 0.04, sin(i * 2.1) * 0.5), Color(0.6, 1.0, 0.5), Kind.GLOW, 6)


## Rampe aus Bohlen
func plank_ramp(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, size, Color(0.42, 0.33, 0.23), Kind.WOOD)
	var count := int(size.z / 0.6)
	for i in count:
		_f(at, Vector3(0, size.y / 2.0 + 0.01, ((i + 0.5) / count - 0.5) * size.z), Vector3(size.x, 0.05, 0.1), Color(0.56, 0.45, 0.31), Kind.PLAIN)


# --- Plattenbau --------------------------------------------------------------------------------------------------------------

func slide(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, size, BRIGHT[1], Kind.METAL)
	_b(at, Vector3(0, size.y / 2.0 + 0.04, 0), Vector3(size.x + 0.1, 0.1, size.z + 0.1), BRIGHT[2], Kind.METAL)
	_b(at, Vector3(0, -size.y * 0.34, size.z * 0.5 + 0.1), Vector3(0.9, 0.5, 0.2), BRIGHT[0], Kind.METAL)
	for i in 5:
		_f(at, Vector3(0, -size.y / 2.0 + 0.4 + i * 0.36, -size.z / 2.0 - 0.03), Vector3(0.9, 0.08, 0.1), CREAM, Kind.METAL)


func sandbox(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, size, Color(0.62, 0.46, 0.3), Kind.WOOD)
	_b(at, Vector3(0, size.y / 2.0 + 0.01, 0), Vector3(size.x - 0.5, 0.04, size.z - 0.5), Color(0.86, 0.74, 0.5), Kind.PLAIN)
	_f(at, Vector3(0.6, size.y / 2.0 + 0.15, 0.5), Vector3(0.3, 0.3, 0.3), BRIGHT[0])


## Wand mit Graffiti
func wall_art(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, size, CONCRETE, Kind.PLASTER)
	for s: float in [-1.0, 1.0]:
		for i in 7:
			_b(at, Vector3((i - 3) * 0.46, 0.1 + 0.3 * sin(i * 2.0), s * (size.z / 2.0 + 0.01)), Vector3(0.5, 0.9, 0.04), BRIGHT[i % 4], Kind.PLAIN, Vector3(0, 0, 0.5 * cos(i * 1.7)))


func garage(at: Transform3D, size: Vector3, index: int) -> void:
	_b(at, Vector3.ZERO, size, CONCRETE.lightened(0.05), Kind.PLASTER)
	_b(at, Vector3(0, size.y / 2.0, 0), Vector3(size.x + 0.12, 0.2, size.z + 0.2), Color(0.35, 0.35, 0.37), Kind.PLAIN)
	_b(at, Vector3(0, -0.15, size.z / 2.0 + 0.02), Vector3(size.x - 0.6, size.y - 0.6, 0.08), BRIGHT[index % 4].darkened(0.25), Kind.RIBS)


func bin(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3(0, -0.1, 0), Vector3(size.x, size.y - 0.2, size.z), Color(0.25, 0.42, 0.3), Kind.RIBS)
	_b(at, Vector3(0, size.y / 2.0 - 0.1, 0), Vector3(size.x + 0.1, 0.2, size.z + 0.1), IRON, Kind.PLAIN)


func street_lamp(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, size, STEEL, Kind.METAL)
	_b(at, Vector3(0.7, size.y / 2.0, 0), Vector3(1.6, 0.14, 0.14), STEEL, Kind.METAL)
	_b(at, Vector3(1.3, size.y / 2.0 - 0.12, 0), Vector3(0.7, 0.14, 0.3), LAMP, Kind.GLOW)


func concrete_wall(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, size, CONCRETE, Kind.PLASTER)
	var along_x := size.x > size.z
	_b(at, Vector3(0, size.y / 2.0, 0), Vector3(size.x + 0.1, 0.16, size.z + 0.1), CONCRETE.darkened(0.25), Kind.PLAIN)
	var long := maxf(size.x, size.z)
	for i in 3:
		for s: float in [-1.0, 1.0]:
			var off := Vector3((i - 1) * long * 0.3, 0, s * size.z / 2.0) if along_x else Vector3(s * size.x / 2.0, 0, (i - 1) * long * 0.3)
			_f(at, off + Vector3(0, 0.12 * (i - 1), 0), Vector3(0.9, 0.5, 0.05) if along_x else Vector3(0.05, 0.5, 0.9), BRIGHT[(i + int(s) + 1) % 4], Kind.PLAIN, Vector3(0, 0, 0.3 * s) if along_x else Vector3(0.3 * s, 0, 0))


# --- Koppel --------------------------------------------------------------------------------------------------------------------

func cowpat(at: Vector3, index: int) -> void:
	for i in 3:
		_s.fine(at).cone(0.34 - i * 0.1, 0.28 - i * 0.1, 0.05, at + Vector3(0.03 * i, i * 0.045, 0.02 * (index % 3)), Color(0.34, 0.24, 0.12).lightened(0.04 * i), Kind.PLAIN, 8, Vector3.ZERO, at.y - 1.0)


func silo(at: Vector3, r: float, h: float) -> void:
	var part: Mesher.Part = _s.solid(at)
	part.cone(r, r, h, at, Color(0.78, 0.8, 0.82), Kind.RIBS, 16)
	for i in int(h / 2.2):
		part.cone(r + 0.04, r + 0.04, 0.12, at + Vector3(0, 1.4 + i * 2.2, 0), STEEL.darkened(0.3), Kind.METAL, 16, Vector3.ZERO, at.y - 3.0)
	part.cone(r + 0.15, 0.4, 1.7, at + Vector3(0, h, 0), Color(0.62, 0.2, 0.15), Kind.METAL, 16, Vector3.ZERO, at.y)


func windmill(at: Vector3, r: float, h: float) -> void:
	_s._inset = 0.4
	var part: Mesher.Part = _s.solid(at)
	part.cone(r, r * 0.8, h, at, Color(0.92, 0.89, 0.8), Kind.PLASTER, 12)
	part.cone(r * 0.98, r * 0.98, 0.5, at + Vector3(0, 0.1, 0), Color(0.5, 0.47, 0.44), Kind.BRICK, 12)
	part.cone(r * 0.95, 0.2, 2.8, at + Vector3(0, h, 0), Color(0.5, 0.22, 0.16), Kind.ROOF, 12, Vector3.ZERO, at.y)
	part.block(Vector3(1.3, 2.3, 0.2), at + Vector3(0, 1.45, r - 0.05), Color(0.36, 0.5, 0.42), Kind.WOOD)
	for level: float in [4.2, 7.0]:
		part.block(Vector3(0.9, 0.9, 0.3), at + Vector3(0, level, r * (1.0 - level / h * 0.2) - 0.1), Color(0.2, 0.3, 0.36), Kind.METAL)
	var hub := at + Vector3(0, h - 0.4, r + 0.5)
	part.cone(0.35, 0.3, 1.2, hub - Vector3(0, 0, 0.9), IRON, Kind.METAL, 8, Vector3(PI / 2.0, 0, 0))
	for i in 4: # Flügel: Holm, Gitter, Tuch
		var blade := Transform3D(Basis(Vector3.BACK, 0.35 + i * PI / 2.0), hub)
		part.box(blade * _at(Vector3(0, 2.9, 0)), Vector3(0.18, 5.4, 0.14), WOOD, Kind.WOOD, at.y - 9.0)
		part.box(blade * _at(Vector3(0.55, 3.3, 0.02)), Vector3(1.0, 4.2, 0.05), CREAM, Kind.PLAIN, at.y - 9.0)
		for k in 6:
			part.box(blade * _at(Vector3(0.5, 1.35 + k * 0.8, 0.05)), Vector3(1.15, 0.08, 0.08), WOOD, Kind.PLAIN, at.y - 9.0)
	_s._caster(at).cone(r * 0.9, 0.2, 2.7, at + Vector3(0, h, 0), Color.WHITE, Kind.PLAIN, 8)


func cow(at: Transform3D, size: Vector3, index: int) -> void:
	var low := -size.y / 2.0 + 0.3 # so tief steckt der Kasten im Boden
	var coat := Color(0.95, 0.94, 0.9) if index % 2 == 0 else Color(0.5, 0.3, 0.18)
	var spot := Color(0.12, 0.1, 0.1) if index % 2 == 0 else Color(0.93, 0.9, 0.84)
	_b(at, Vector3(0, low + 0.95, 0.15), Vector3(size.x - 0.1, 0.85, 1.75), coat)
	for p: Array in [[0.3, 1.1, 0.5, 0.5, 0.4], [-0.3, 1.0, -0.2, 0.6, 0.5], [0.2, 1.2, -0.35, 0.5, 0.35]]:
		_b(at, Vector3(p[0], low + p[1], p[2]), Vector3(size.x * 0.5, p[4], p[3]), spot)
	_b(at, Vector3(0, low + 1.25, -0.95), Vector3(0.5, 0.55, 0.55), coat)
	_b(at, Vector3(0, low + 1.12, -1.22), Vector3(0.42, 0.3, 0.2), Color(0.95, 0.68, 0.66))
	for s: float in [-1.0, 1.0]:
		_b(at, Vector3(s * 0.34, low + 1.45, -0.85), Vector3(0.3, 0.1, 0.16), coat.darkened(0.15))
		_b(at, Vector3(s * 0.2, low + 1.62, -0.9), Vector3(0.08, 0.24, 0.08), Color(0.9, 0.86, 0.7))
		_b(at, Vector3(s * 0.16, low + 1.32, -1.23), Vector3(0.1, 0.1, 0.05), Color(0.06, 0.05, 0.05))
		for z: float in [-0.5, 0.85]:
			_b(at, Vector3(s * 0.28, low + 0.28, z), Vector3(0.2, 0.56, 0.22), coat.darkened(0.06))
	_b(at, Vector3(0, low + 0.5, 0.5), Vector3(0.4, 0.16, 0.4), Color(0.95, 0.68, 0.66))
	_b(at, Vector3(0, low + 1.0, 1.06), Vector3(0.07, 0.7, 0.07), spot)


func fence(at: Transform3D, size: Vector3) -> void:
	var along := 0 if size.x > size.z else 2
	var long := size[along]
	var count := maxi(2, roundi(long / 1.7))
	for i in count + 1:
		var off := Vector3.ZERO
		off[along] = (float(i) / count - 0.5) * (long - 0.18)
		_b(at, off, Vector3(0.2, size.y + 0.1, 0.2), WOOD.darkened(0.12), Kind.WOOD)
	for level: float in [-0.25, 0.12, 0.44]:
		var plank := Vector3(0.1, 0.26, 0.1)
		plank[along] = long
		_b(at, Vector3(0, level, 0), plank, WOOD.lightened(0.12), Kind.WOOD)


func tractor(at: Transform3D, size: Vector3) -> void:
	var low := -size.y / 2.0 + 0.3
	_b(at, Vector3(0, low + 0.95, -0.7), Vector3(1.0, 0.8, 1.9), Color(0.2, 0.5, 0.22), Kind.METAL)
	_b(at, Vector3(0, low + 0.8, 0.9), Vector3(1.2, 0.7, 1.5), Color(0.2, 0.5, 0.22), Kind.METAL)
	_b(at, Vector3(0, low + 1.65, 0.9), Vector3(1.25, 1.0, 1.3), Color(0.3, 0.46, 0.52), Kind.METAL)
	_b(at, Vector3(0, low + 2.18, 0.9), Vector3(1.5, 0.12, 1.6), YELLOW, Kind.METAL)
	_b(at, Vector3(0.3, low + 1.7, -1.0), Vector3(0.12, 0.8, 0.12), IRON, Kind.METAL)
	for s: float in [-1.0, 1.0]:
		for wheel: Array in [[0.95, 0.85, 0.36], [-1.2, 0.55, 0.26]]:
			var hub := at * Vector3(s * (size.x / 2.0 - wheel[2]), low + wheel[1], wheel[0])
			var turn := (at.basis * Basis(Vector3.BACK, -s * PI / 2.0)).get_euler()
			_s.solid(at.origin).cone(wheel[1], wheel[1], wheel[2], hub, Color(0.1, 0.1, 0.11), Kind.PLAIN, 12, turn, at.origin.y - 3.0)
			_s.solid(at.origin).cone(wheel[1] * 0.5, wheel[1] * 0.5, wheel[2] + 0.03, hub, YELLOW, Kind.METAL, 10, turn, at.origin.y - 3.0)


## Mais: eine dichte Reihe Stängel, so undurchsichtig wie eine Hecke
func corn(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3(0, -0.15, 0), size - Vector3(0.1, 0.3, 0.2), Color(0.28, 0.46, 0.15), Kind.LEAF)
	var count := int(size.x / 0.42)
	for i in count:
		var x := ((i + 0.5) / count - 0.5) * size.x
		for s: float in [-1.0, 1.0]:
			_f(at, Vector3(x + 0.1 * s, 0, s * (size.z / 2.0 - 0.06)), Vector3(0.16, size.y - 0.1, 0.1), Color(0.42, 0.58, 0.2), Kind.LEAF, Vector3(0.06 * s, 0, 0.1 * ((i % 3) - 1)))
			if i % 2 == 0:
				_f(at, Vector3(x, 0.25 + 0.12 * (i % 3), s * (size.z / 2.0 + 0.02)), Vector3(0.14, 0.34, 0.14), Color(0.96, 0.8, 0.25), Kind.PLAIN, Vector3(0.4 * s, 0, 0))


func haystack(at: Transform3D, size: Vector3) -> void:
	_s.rock_box(at, size, Color(0.84, 0.67, 0.32), Kind.BARK, 1.3)


# --- Burg -----------------------------------------------------------------------------------------------------------------------

func castle_wall(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, size, Color(CASTLE_STONE, Mesher.CAP_MOSS), Kind.BRICK)
	if size.y > 4.0:
		var along := 0 if size.x >= size.z else 2
		var count := maxi(1, int(size[along] / 6.0))
		for i in count: # Schießscharten und Fackeln
			for s: float in [-1.0, 1.0]:
				var off := Vector3(0, size.y * 0.12, 0)
				off[along] = ((i + 0.5) / count - 0.5) * size[along]
				off[2 - along] = s * size[2 - along] / 2.0
				var slit := Vector3(0.24, 1.3, 0.24)
				slit[2 - along] = 0.06
				_f(at, off, slit, Color(0.07, 0.06, 0.08))
				off[along] += 1.5
				off.y -= 0.3
				var torch := Vector3(0.14, 0.5, 0.14)
				_f(at, off, torch, IRON)
				_f(at, off + Vector3(0, 0.36, 0), Vector3(0.2, 0.26, 0.2), Color(1.0, 0.55, 0.15), Kind.GLOW)


func tower_roof(at: Vector3, radius: float) -> void:
	_s.solid(at).cone(radius, 0.0, 5.0, at, Color(0.3, 0.22, 0.36), Kind.ROOF, 8, Vector3(0, PI / 8.0, 0), at.y - 5.0)
	_s._caster(at).cone(radius - 0.1, 0.0, 4.9, at, Color.WHITE, Kind.PLAIN, 8)
	_b(_at(at), Vector3(0, 5.5, 0), Vector3(0.08, 1.6, 0.08), IRON, Kind.METAL)
	_b(_at(at), Vector3(0.55, 5.9, 0), Vector3(1.1, 0.6, 0.05), Color(0.5, 0.15, 0.5))


func well(at: Vector3, r: float, h: float) -> void:
	var part: Mesher.Part = _s.solid(at)
	part.cone(r, r, h, at, CASTLE_STONE, Kind.BRICK, 12)
	part.cone(r - 0.3, r - 0.3, 0.05, at + Vector3(0, h, 0), Color(0.06, 0.08, 0.1), Kind.PLAIN, 12)
	for s: float in [-1.0, 1.0]:
		part.block(Vector3(0.16, 2.3, 0.16), at + Vector3(s * (r - 0.15), h + 1.1, 0), WOOD, Kind.WOOD, Vector3.ZERO, at.y)
	part.cone(r * 1.25, 0.1, 0.9, at + Vector3(0, h + 2.2, 0), Color(0.3, 0.22, 0.36), Kind.ROOF, 4, Vector3(0, PI / 4.0, 0), at.y - 3.0)


func cart(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3(0, -0.1, 0), Vector3(size.x - 0.3, size.y - 0.4, size.z), WOOD, Kind.WOOD)
	_b(at, Vector3(0, size.y / 2.0 - 0.2, 0), Vector3(size.x - 0.6, 0.3, size.z - 0.4), Color(0.8, 0.64, 0.32), Kind.BARK)
	for s: float in [-1.0, 1.0]:
		_s.solid(at.origin).cone(0.6, 0.6, 0.12, at * Vector3(s * (size.x / 2.0 - 0.12), -size.y / 2.0 + 0.85, 0), WOOD.darkened(0.3), Kind.WOOD, 12, (at.basis * Basis(Vector3.BACK, -s * PI / 2.0)).get_euler(), at.origin.y - 3.0)


func tombstone(at: Transform3D, size: Vector3) -> void:
	var tone: Color = _s._shade(Color(0.5, 0.51, 0.53, Mesher.CAP_MOSS), 0.1)
	_b(at, Vector3(0, -0.14, 0), Vector3(size.x, size.y - 0.28, size.z), tone, Kind.ROCK)
	_b(at, Vector3(0, size.y / 2.0 - 0.14, 0), Vector3(size.x, 0.28, size.z * 0.64), tone, Kind.ROCK)
	for s: float in [-1.0, 1.0]:
		_f(at, Vector3(s * size.x / 2.0, size.y * 0.2, 0), Vector3(0.05, 0.5, 0.1), Color(0.2, 0.2, 0.22))
		_f(at, Vector3(s * size.x / 2.0, size.y * 0.26, 0), Vector3(0.05, 0.1, 0.34), Color(0.2, 0.2, 0.22))
	_f(at, Vector3(0.9, -size.y / 2.0 + 0.36 + (size.y - 1.4) * 0.5, 0), Vector3(1.5, 0.2, 0.8), Color(0.3, 0.24, 0.17), Kind.PLAIN) # Grabhügel


func crypt(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, size, Color(CASTLE_STONE.darkened(0.1), Mesher.CAP_MOSS), Kind.BRICK)
	_s.solid(at.origin).cone(size.z * 0.76, 0.3, 1.4, at * Vector3(0, size.y / 2.0, 0), Color(0.34, 0.33, 0.38), Kind.ROOF, 4, (at.basis * Basis(Vector3.UP, PI / 4.0)).get_euler(), at.origin.y - 5.0)
	for s: float in [-1.0, 1.0]:
		_b(at, Vector3(s * (size.x / 2.0 + 0.02), -size.y / 2.0 + 1.6, 0), Vector3(0.1, 2.2, 1.3), Color(0.1, 0.09, 0.11))
		_b(at, Vector3(s * (size.x / 2.0 + 0.05), -size.y / 2.0 + 1.8, 0), Vector3(0.1, 0.3, 0.3), Color(0.4, 1.0, 0.6), Kind.GLOW)
		for z: float in [-0.85, 0.85]:
			_b(at, Vector3(s * (size.x / 2.0 + 0.1), -size.y / 2.0 + 1.6, z), Vector3(0.3, 2.6, 0.3), CASTLE_STONE.lightened(0.15))


# --- Camping ---------------------------------------------------------------------------------------------------------------------

## Zelt genau über seiner festen Form (3,2 x 2,2 x 4 m); frame: Mitte am Boden, First entlang z
func tent(frame: Transform3D, tone: int) -> void:
	var part: Mesher.Part = _s.solid(frame.origin)
	var color := BRIGHT[tone]
	var base := frame.origin.y - 1.0
	var inside := frame * Vector3(0, 0.5, 0)
	for s: float in [-1.0, 1.0]:
		var p := [frame * Vector3(s * 1.6, 0, -2), frame * Vector3(s * 1.6, 0, 2), frame * Vector3(0, 2.2, 2), frame * Vector3(0, 2.2, -2)]
		part.tri_out(p[0], p[1], p[2], inside, color, Kind.PLAIN, base)
		part.tri_out(p[0], p[2], p[3], inside, color, Kind.PLAIN, base)
		part.tri_out(frame * Vector3(-1.6, 0, s * 2), frame * Vector3(1.6, 0, s * 2), frame * Vector3(0, 2.2, s * 2), inside, color.lightened(0.25), Kind.PLAIN, base)
		part.tri_out(frame * Vector3(-0.5, 0, s * 2.02), frame * Vector3(0.5, 0, s * 2.02), frame * Vector3(0, 1.6, s * 2.02), inside, color.darkened(0.6), Kind.PLAIN, base)
		var shade: Mesher.Part = _s._caster(frame.origin)
		shade.tri_out(frame * Vector3(s * 1.55, 0, -1.9), frame * Vector3(s * 1.55, 0, 1.9), frame * Vector3(0, 2.1, 1.9), inside, Color.WHITE, Kind.PLAIN)
		shade.tri_out(frame * Vector3(s * 1.55, 0, -1.9), frame * Vector3(0, 2.1, 1.9), frame * Vector3(0, 2.1, -1.9), inside, Color.WHITE, Kind.PLAIN)
	_b(frame, Vector3(0, 2.2, 0), Vector3(0.1, 0.1, 4.2), CREAM)


func caravan(at: Transform3D, size: Vector3, tone: int) -> void:
	_b(at, Vector3(0, 0.15, 0), Vector3(size.x, size.y - 0.3, size.z), CREAM, Kind.METAL)
	_b(at, Vector3(0, -0.1, 0), Vector3(size.x + 0.04, 0.5, size.z + 0.04), BRIGHT[tone], Kind.METAL)
	_b(at, Vector3(0, size.y / 2.0 + 0.03, 0), Vector3(size.x - 0.5, 0.16, size.z - 0.3), Color(0.8, 0.8, 0.76), Kind.METAL)
	for s: float in [-1.0, 1.0]:
		_b(at, Vector3(-1.0, 0.55, s * (size.z / 2.0 + 0.02)), Vector3(1.7, 0.7, 0.06), Color(0.2, 0.4, 0.5), Kind.METAL)
		_b(at, Vector3(1.3, 0.1, s * (size.z / 2.0 + 0.03)), Vector3(0.9, 1.9, 0.06), Color(0.75, 0.72, 0.62), Kind.PLAIN)
		_s.solid(at.origin).cone(0.42, 0.42, 0.1, at * Vector3(0, -size.y / 2.0 + 0.55, s * size.z / 2.0), Color(0.1, 0.1, 0.11), Kind.PLAIN, 10, (at.basis * Basis(Vector3.RIGHT, s * PI / 2.0)).get_euler(), at.origin.y - 3.0)


func parasol(at: Transform3D, size: Vector3, tone: int) -> void:
	_b(at, Vector3.ZERO, size, CREAM, Kind.WOOD)
	var part: Mesher.Part = _s.solid(at.origin)
	var top := at * Vector3(0, size.y / 2.0 + 0.35, 0)
	for i in 10:
		var a := TAU * i / 10.0
		var b := TAU * (i + 1) / 10.0
		var p := top + Vector3(cos(a) * 1.9, -0.75, sin(a) * 1.9)
		var q := top + Vector3(cos(b) * 1.9, -0.75, sin(b) * 1.9)
		part.tri_out(p, q, top, top - Vector3(0, 5, 0), BRIGHT[tone] if i % 2 == 0 else CREAM, Kind.PLAIN, at.origin.y - 5.0)
		part.tri_out(p, q, top - Vector3(0, 0.05, 0), top + Vector3(0, 5, 0), BRIGHT[tone].darkened(0.3), Kind.PLAIN, at.origin.y - 5.0)
	_s._caster(top).cone(1.8, 0.05, 0.7, top - Vector3(0, 0.74, 0), Color.WHITE, Kind.PLAIN, 8)
	var ground := at.origin - Vector3(0, size.y / 2.0 - 0.32, 0)
	for s: float in [-1.0, 1.0]: # Handtücher
		_s.fine(ground).block(Vector3(0.9, 0.03, 1.9), ground + Vector3(s * 1.4, 0, 0.4), BRIGHT[(tone + int(s) + 2) % 4], Kind.STRIPES, Vector3(0, s * 0.2, 0), ground.y - 1.0)


func picnic(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3(0, size.y / 2.0 - 0.06, 0), Vector3(size.x, 0.12, size.z * 0.5), WOOD.lightened(0.15), Kind.WOOD)
	_b(at, Vector3(0, -0.05, 0), Vector3(size.x - 0.5, size.y - 0.1, size.z * 0.4), WOOD.darkened(0.1), Kind.WOOD)
	for s: float in [-1.0, 1.0]:
		_b(at, Vector3(0, 0.02, s * size.z * 0.4), Vector3(size.x, 0.1, size.z * 0.2), WOOD.lightened(0.15), Kind.WOOD)
		for x: float in [-0.7, 0.7]:
			_b(at, Vector3(x, -size.y * 0.25, s * size.z * 0.4), Vector3(0.12, size.y * 0.5, size.z * 0.18), WOOD.darkened(0.1), Kind.WOOD)
	_f(at, Vector3(0.5, size.y / 2.0 + 0.12, 0), Vector3(0.24, 0.24, 0.24), BRIGHT[0])
	_f(at, Vector3(-0.4, size.y / 2.0 + 0.03, 0.1), Vector3(0.4, 0.05, 0.4), CREAM)


func campfire(at: Vector3, r: float, h: float) -> void:
	var part: Mesher.Part = _s.solid(at)
	for i in 8:
		var a := TAU * i / 8.0
		part.rock(Vector3(0.28, 0.24, 0.26), at + Vector3(cos(a) * (r - 0.15), 0.35, sin(a) * (r - 0.15)), Color(0.48, 0.46, 0.45), Kind.ROCK, _rng, 0.2, 6, 3)
	for i in 4:
		part.block(Vector3(1.3, 0.16, 0.16), at + Vector3(0, h * 0.7, 0), Color(0.3, 0.2, 0.13), Kind.BARK, Vector3(0, i * 0.8, 0.2))
	for i in 3:
		part.cone(0.3 - i * 0.06, 0.0, 0.5 + i * 0.16, at + Vector3(0.12 * (i - 1), h * 0.7, 0.1 * (i % 2)), [Color(1.0, 0.35, 0.05), Color(1.0, 0.55, 0.1), Color(1.0, 0.8, 0.3)][i], Kind.GLOW, 6)


# --- Am Wegrand --------------------------------------------------------------------------------------------------------------------

func canopy_roof(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, size, CREAM, Kind.METAL)
	_b(at, Vector3.ZERO, Vector3(size.x + 0.08, 0.3, size.z + 0.08), BRIGHT[0], Kind.METAL)
	for x: float in [-3.0, 0.0, 3.0]:
		_b(at, Vector3(x, -size.y / 2.0 - 0.02, 0), Vector3(1.4, 0.06, 0.5), LAMP, Kind.GLOW)


func pump(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, size, BRIGHT[0], Kind.METAL)
	_b(at, Vector3(0, size.y / 2.0 - 0.1, 0), Vector3(size.x + 0.06, 0.3, size.z + 0.06), CREAM, Kind.METAL)
	for s: float in [-1.0, 1.0]:
		_f(at, Vector3(0, 0.25, s * (size.z / 2.0 + 0.01)), Vector3(0.6, 0.4, 0.05), Color(0.1, 0.12, 0.13))
		_f(at, Vector3(0.2, -0.2, s * (size.z / 2.0 + 0.04)), Vector3(0.1, 0.4, 0.1), IRON)


func water_tank(at: Vector3, r: float, h: float) -> void:
	var part: Mesher.Part = _s.solid(at)
	part.cone(r, r, h, at, Color(0.6, 0.44, 0.28), Kind.WOOD, 14, Vector3.ZERO, at.y - 5.0)
	for level: float in [0.3, 1.5, 2.7]:
		part.cone(r + 0.04, r + 0.04, 0.14, at + Vector3(0, level, 0), IRON, Kind.METAL, 14, Vector3.ZERO, at.y - 5.0)
	part.cone(r + 0.3, 0.1, 1.5, at + Vector3(0, h, 0), Color(0.5, 0.25, 0.18), Kind.ROOF, 14, Vector3.ZERO, at.y - 5.0)


## Jägerstand: verkleideter Sockel, oben eine Brüstung mit Dach
func lookout(at: Transform3D, size: Vector3) -> void:
	_b(at, Vector3.ZERO, size, Color(0.44, 0.33, 0.22), Kind.WOOD)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			_b(at, Vector3(x * (size.x / 2.0 - 0.05), 0.9, z * (size.z / 2.0 - 0.05)), Vector3(0.18, size.y + 1.8, 0.18), WOOD.darkened(0.25), Kind.WOOD)
	_b(at, Vector3(0, size.y / 2.0 + 1.9, 0), Vector3(size.x + 0.6, 0.16, size.z + 0.6), Color(0.3, 0.32, 0.2), Kind.ROOF)
	for i in 7:
		_f(at, Vector3(0, -size.y / 2.0 + 0.5 + i * 0.45, size.z / 2.0 + 0.05), Vector3(0.7, 0.08, 0.1), WOOD.lightened(0.2), Kind.WOOD)


# --- Wahrzeichen --------------------------------------------------------------------------------------------------------------------

## Figur auf der Tafel eines Ortes. put(Größe, Lage, Farbe, Art, Drehung) setzt einen Quader, Ursprung ist die Oberkante der Tafel.
static func emblem(id: String, put: Callable) -> void:
	match id:
		"volcano":
			for i in 6:
				put.call(Vector3(3.6 - i * 0.48, 0.45, 1.3 - i * 0.12), Vector3(0, 0.22 + i * 0.44, 0), Color(0.3, 0.27, 0.28), Kind.ROCK)
			for i in 5:
				put.call(Vector3(0.3, 0.9 + 0.3 * (i % 2), 0.3), Vector3((i - 2) * 0.35, 3.0 + 0.3 * (i % 2), 0), Color(1.0, 0.4, 0.06), Kind.GLOW, Vector3(0, 0, -(i - 2) * 0.35))
			for s: float in [-1.0, 1.0]:
				put.call(Vector3(0.3, 2.0, 0.2), Vector3(0.5 * s, 1.5, 0.62 * s), Color(1.0, 0.35, 0.05), Kind.GLOW, Vector3(0, 0, 0.25 * s))
		"airfield": # Flieger mit der Nase in der Tafel
			put.call(Vector3(0.8, 3.0, 0.8), Vector3(0, 1.6, 0), BRIGHT[0], Kind.METAL, Vector3(0, 0, 0.3))
			put.call(Vector3(4.6, 0.8, 0.2), Vector3(0.05, 1.35, 0), CREAM, Kind.METAL, Vector3(0, 0, 0.3))
			put.call(Vector3(1.8, 0.5, 0.16), Vector3(-0.42, 2.9, 0), CREAM, Kind.METAL, Vector3(0, 0, 0.3))
			put.call(Vector3(0.16, 0.7, 0.9), Vector3(-0.42, 2.9, 0), BRIGHT[1], Kind.METAL, Vector3(0, 0, 0.3))
		"temple":
			for i in 4:
				put.call(Vector3(3.8 - i * 0.9, 0.6, 1.4 - i * 0.25), Vector3(0, 0.3 + i * 0.6, 0), TEMPLE_STONE.darkened(0.06 * (i % 2)), Kind.BRICK)
			put.call(Vector3(1.2, 1.2, 0.3), Vector3(0, 3.1, 0), GOLD, Kind.METAL, Vector3(0, 0, PI / 4.0))
			put.call(Vector3(0.5, 0.5, 0.4), Vector3(0, 3.1, 0), Color(0.2, 1.0, 0.7), Kind.GLOW, Vector3(0, 0, PI / 4.0))
		"power": # Blitz
			for bit: Array in [[0.35, 2.95, -0.5], [0.0, 1.95, 1.15], [-0.3, 1.0, -0.5]]:
				put.call(Vector3(0.6, 1.9 if bit[2] < 0.0 else 1.5, 0.35), Vector3(bit[0], bit[1], 0), Color(1.0, 0.85, 0.2), Kind.GLOW, Vector3(0, 0, bit[2]))
		"fair": # Riesenrad
			for i in 10:
				var a := TAU * i / 10.0
				put.call(Vector3(0.95, 0.16, 0.3), Vector3(cos(a) * 1.5, 1.9 + sin(a) * 1.5, 0), GOLD, Kind.METAL, Vector3(0, 0, a + PI / 2.0))
				put.call(Vector3(0.42, 0.42, 0.5), Vector3(cos(a) * 1.5, 1.8 + sin(a) * 1.5, 0), BRIGHT[i % 4], Kind.PLAIN)
				if i < 5:
					put.call(Vector3(3.0, 0.1, 0.1), Vector3(0, 1.9, 0), CREAM, Kind.METAL, Vector3(0, 0, a))
		"swamp": # Frosch
			put.call(Vector3(2.6, 1.3, 1.2), Vector3(0, 0.7, 0), Color(0.36, 0.56, 0.2), Kind.PLAIN)
			for s: float in [-1.0, 1.0]:
				put.call(Vector3(0.8, 0.8, 0.9), Vector3(s * 0.75, 1.6, 0), Color(0.36, 0.56, 0.2), Kind.PLAIN)
				for face: float in [-1.0, 1.0]:
					put.call(Vector3(0.55, 0.55, 0.1), Vector3(s * 0.75, 1.65, face * 0.47), CREAM, Kind.PLAIN)
					put.call(Vector3(0.22, 0.4, 0.12), Vector3(s * 0.75, 1.65, face * 0.49), IRON, Kind.PLAIN)
				put.call(Vector3(2.0, 0.14, 0.1), Vector3(0, 0.6, s * 0.61), Color(0.2, 0.3, 0.1), Kind.PLAIN)
				put.call(Vector3(0.7, 0.4, 1.5), Vector3(s * 1.4, 0.2, 0), Color(0.3, 0.48, 0.17), Kind.PLAIN)
		"blocks": # drei Hochhäuser
			for tower: Array in [[-1.3, 2.4], [0.0, 3.4], [1.3, 1.9]]:
				put.call(Vector3(1.1, tower[1], 1.0), Vector3(tower[0], tower[1] / 2.0, 0), CONCRETE, Kind.PLASTER)
				for row in int(tower[1] / 0.6):
					for s: float in [-1.0, 1.0]:
						for x: float in [-0.25, 0.25]:
							var on: bool = (row + int(x * 4.0) + int(tower[1] * 10.0)) % 3 != 0
							put.call(Vector3(0.3, 0.3, 0.06), Vector3(tower[0] + x, 0.45 + row * 0.6, s * 0.51), LAMP if on else IRON, Kind.GLOW if on else Kind.PLAIN)
		"castle": # Gespenst
			put.call(Vector3(1.7, 1.9, 0.9), Vector3(0, 1.7, 0), Color(0.95, 0.96, 1.0), Kind.PLAIN)
			put.call(Vector3(1.2, 0.5, 0.8), Vector3(0, 2.9, 0), Color(0.95, 0.96, 1.0), Kind.PLAIN)
			for i in 3:
				put.call(Vector3(0.42, 0.7, 0.8), Vector3((i - 1) * 0.6, 0.5, 0), Color(0.95, 0.96, 1.0), Kind.PLAIN)
			for s: float in [-1.0, 1.0]:
				put.call(Vector3(0.7, 0.35, 0.4), Vector3(s * 1.1, 1.8, 0), Color(0.95, 0.96, 1.0), Kind.PLAIN, Vector3(0, 0, s * 0.6))
				for face: float in [-1.0, 1.0]:
					put.call(Vector3(0.3, 0.45, 0.06), Vector3(s * 0.36, 2.3, face * 0.46), IRON, Kind.PLAIN)
				put.call(Vector3(0.4, 0.5, 0.06), Vector3(0, 1.55, s * 0.46), IRON, Kind.PLAIN)
		"camp": # Zelt unter der Sonne
			for s: float in [-1.0, 1.0]:
				put.call(Vector3(0.24, 2.9, 1.5), Vector3(s * 0.85, 1.15, 0), BRIGHT[0] if s < 0.0 else CREAM, Kind.PLAIN, Vector3(0, 0, s * 0.72))
			put.call(Vector3(1.1, 1.1, 0.3), Vector3(2.1, 2.9, 0), Color(1.0, 0.8, 0.25), Kind.GLOW)
			put.call(Vector3(1.1, 1.1, 0.32), Vector3(2.1, 2.9, 0), Color(1.0, 0.8, 0.25), Kind.GLOW, Vector3(0, 0, PI / 4.0))
		"farm": # Kuhkopf
			put.call(Vector3(1.5, 1.7, 1.1), Vector3(0, 1.5, 0), Color(0.95, 0.94, 0.9), Kind.PLAIN)
			put.call(Vector3(0.7, 0.9, 1.14), Vector3(-0.42, 1.9, 0), Color(0.13, 0.11, 0.11), Kind.PLAIN)
			put.call(Vector3(1.3, 0.7, 1.4), Vector3(0, 0.6, 0), Color(0.95, 0.66, 0.66), Kind.PLAIN)
			for s: float in [-1.0, 1.0]:
				put.call(Vector3(0.8, 0.36, 0.4), Vector3(s * 1.1, 2.0, 0), Color(0.85, 0.82, 0.78), Kind.PLAIN, Vector3(0, 0, -s * 0.3))
				put.call(Vector3(0.22, 0.7, 0.22), Vector3(s * 0.5, 2.6, 0), GOLD, Kind.PLAIN, Vector3(0, 0, -s * 0.3))
				for face: float in [-1.0, 1.0]:
					put.call(Vector3(0.24, 0.34, 0.06), Vector3(s * 0.4, 1.8, face * 0.58), Color(0.05, 0.05, 0.05) if s > 0.0 else CREAM, Kind.PLAIN)
					put.call(Vector3(0.2, 0.2, 0.06), Vector3(s * 0.32, 0.65, face * 0.71), Color(0.45, 0.2, 0.22), Kind.PLAIN)
