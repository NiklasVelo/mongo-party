extends RefCounted
## Alles, was man auf der Insel von Mongo Royale sieht. br_map.gd legt fest, was wo steht und was fest ist, und ruft hier für jedes
## Teil das passende Bild auf. Reine Anzeige: Hier entsteht keine Kollision, und der Server ohne Grafik baut davon nichts.
##
## Regeln, damit die Optik das Spiel nicht ändert (prüft tools/royale_optik_test.gd):
##   - Was Deckung ist, füllt genau seinen Kasten: nie größer, höchstens 25 cm kleiner (Felsen, Hecken).
##   - Zierde ohne Kollision ist entweder flach (unter 45 cm), hängt an etwas Festem oder hoch über den Köpfen, dann an
##     Stangen, die niemanden verdecken.
##
## Leistung: je 64-m-Kachel ein Netz für alles Feste, je 32-m-Kachel eins für Zierde und Einrichtung und eins für den Bewuchs;
## die beiden letzten verschwinden mit der Entfernung. Schatten werfen nicht die sichtbaren Flächen, sondern je Kachel ein eigenes
## grobes Netz (cast): Quader statt Felsen, Kegel statt Tannen. Das spart vier Fünftel der Dreiecke im Schattenbild.

const Mesher := preload("res://minigames/battle_royale/br_mesher.gd")
const BrPlaces := preload("res://minigames/battle_royale/br_places.gd")
const BigScenery := preload("res://minigames/battle_royale/br_scenery_big.gd")
const Kind := Mesher.Kind

const TILE := 64.0
const FINE_TILE := 32.0
const FINE_RANGE := 60.0
const PLANT_RANGE := 58.0
## Bewuchs höher als das darf nirgends stehen (geduckte Spieler sind 1,5 m hoch, liegende 1,1 m).
const PLANT_HEIGHT := 0.45
## So viele Pflanzen je 32-m-Kachel bei hoher, mittlerer und niedriger Grafikqualität
const PLANTS: Array[int] = [90, 190, 300]

const CAST_INSET := 0.03
const BEAM := Color(0.3, 0.2, 0.13)
const TRIM := Color(0.93, 0.89, 0.8)
const IRON := Color(0.17, 0.18, 0.21)
const GOLD := Color(1.0, 0.76, 0.2)
const LAMP := Color(1.0, 0.82, 0.48)
const SHUTTERS: Array[Color] = [Color(0.2, 0.42, 0.38), Color(0.62, 0.22, 0.18), Color(0.22, 0.36, 0.56), Color(0.44, 0.46, 0.2)]

## 0 Stadt, 1 Wald, 2 Schnee, 3 Wüste, 4 Hafen: wie BrMap.Biome
enum { TOWN, FOREST, SNOW, DESERT, HARBOR }

var rng := RandomNumberGenerator.new() # eigener Zufall: Die Karte würfelt unabhängig davon
var triangles := 0
var meshes := 0
## Bewuchs für die Prüfung: [Höhe in Metern, ...] der verwendeten Pflanzen
var plant_heights: Array[float] = []

var _map: RefCounted # br_map.gd (ohne Typ, sonst lüden sich die Skripte gegenseitig)
var _parent: Node3D
var _solid: Dictionary = {} # Vector2i -> Part
var _fine: Dictionary = {}
var _casters: Dictionary = {}
## So weit bleibt der Schattenwerfer des nächsten festen Kastens innerhalb seines Bildes (sonst läge es im eigenen Schatten).
var _inset := CAST_INSET
var _trees: Dictionary = {} # Art -> Part (Vorlage)
var _lights: Array = [] # [Lage, Reichweite]
var _signs: Array = [] # [Text, Transform3D, Farbe, Schriftgröße in m, Sichtweite]


func _init(map: RefCounted, parent: Node3D) -> void:
	_map = map
	_parent = parent
	rng.seed = 3464


func solid(pos: Vector3) -> Mesher.Part:
	return _part(_solid, Vector2i(floori(pos.x / TILE), floori(pos.z / TILE)))


func fine(pos: Vector3) -> Mesher.Part:
	return _part(_fine, Vector2i(floori(pos.x / FINE_TILE), floori(pos.z / FINE_TILE)))


## Runder Stamm in einem eckigen Kasten: nur den Schatten passend machen, das Bild malt der ganze Baum.
func round_trunk(_at: Transform3D, size: Vector3) -> void:
	_inset = size.x * 0.17


## Schattenwerfer für einen festen Kasten; ruft br_map.gd für jeden auf, gleich nach seinem Bild.
func cast(at: Transform3D, size: Vector3) -> void:
	var small := (size - Vector3.ONE * _inset * 2.0).max(Vector3.ONE * 0.04)
	_inset = CAST_INSET
	_caster(at.origin).box(at, small, Color.WHITE, Kind.PLAIN, 0.0)


func _caster(pos: Vector3) -> Mesher.Part:
	return _part(_casters, Vector2i(floori(pos.x / TILE), floori(pos.z / TILE)))


static func _part(parts: Dictionary, key: Vector2i) -> Mesher.Part:
	if not parts.has(key):
		parts[key] = Mesher.Part.new()
	return parts[key]


func _shade(color: Color, by := 0.07) -> Color:
	var k := rng.randf_range(-by, by)
	var result := color.lightened(k) if k > 0.0 else color.darkened(-k)
	result.a = color.a
	return result


func _biome(x: float, z: float) -> int:
	return _map.biome_at(x, z)


# --- Einhängen --------------------------------------------------------------------------------------

func commit() -> void:
	_backdrop()
	for part: Mesher.Part in _solid.values():
		_parent.add_child(part.node(false))
		_count(part)
	for part: Mesher.Part in _casters.values():
		var node := part.node()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		_parent.add_child(node)
		_count(part)
	for part: Mesher.Part in _fine.values():
		var node := part.node(false)
		node.visibility_range_end = FINE_RANGE
		node.visibility_range_end_margin = 6.0
		_parent.add_child(node)
		_count(part)
	_plant()
	for sign: Array in _signs:
		_label(sign)
	if Settings.quality > 0:
		for light: Array in _lights:
			var lamp := OmniLight3D.new()
			lamp.position = light[0]
			lamp.omni_range = light[1]
			lamp.light_color = LAMP
			lamp.light_energy = 1.5
			lamp.light_specular = 0.2
			lamp.distance_fade_enabled = true
			lamp.distance_fade_begin = 34.0
			lamp.distance_fade_length = 12.0
			_parent.add_child(lamp)


func _count(part: Mesher.Part) -> void:
	meshes += 1
	triangles += part.triangles()


# --- Grundkörper -----------------------------------------------------------------------------------------

func box(at: Transform3D, size: Vector3, color: Color, kind: int, skip := 0) -> void:
	solid(at.origin).box(at, size, color, kind, INF, skip)


## Fels genau in einem Kasten: Flächen zerteilt und leicht eingedrückt, Kanten gebrochen. leaf: dasselbe als Hecke.
func rock_box(at: Transform3D, size: Vector3, color: Color, kind: int, cell := 1.7) -> void:
	_inset = 0.3
	var part := solid(at.origin)
	var n := Vector3i(maxi(2, roundi(size.x / cell)), maxi(2, roundi(size.y / cell)), maxi(2, roundi(size.z / cell)))
	var salt := rng.randi() % 10000
	var points := {}
	var dent := minf(0.22, minf(size.x, size.z) * 0.09)
	var spot := func(i: int, j: int, k: int) -> Vector3:
		var key := Vector3i(i, j, k)
		if points.has(key):
			return points[key]
		var share := Vector3(float(i) / n.x, float(j) / n.y, float(k) / n.z) * 2.0 - Vector3.ONE
		var p := share * size * 0.5
		var ends := int(i == 0 or i == n.x) + int(j == n.y) + int(k == 0 or k == n.z)
		var noise := hash([salt, i, j, k])
		var inward := Vector3((noise & 255) / 255.0, ((noise >> 8) & 255) / 255.0, ((noise >> 16) & 255) / 255.0) * dent * 0.8
		if ends >= 2: # Kanten und Ecken brechen
			inward += Vector3.ONE * dent * 0.55 * (ends - 1)
		if j == 0:
			inward.y = 0.0
		for axis in 3:
			if absf(share[axis]) > 0.999:
				p[axis] -= signf(share[axis]) * minf(inward[axis], 0.25)
			else:
				p[axis] += (inward[axis] - dent * 0.4) * 1.2
		points[key] = at * p
		return points[key]
	var base := at.origin.y - size.y * 0.5
	var inside := at.origin
	var face := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		var tone := _shade(color, 0.05)
		if (int(a.x * 7.0) + int(a.y * 5.0)) % 2 == 0:
			part.tri_out(a, b, c, inside, tone, kind, base)
			part.tri_out(a, c, d, inside, tone, kind, base)
		else:
			part.tri_out(a, b, d, inside, tone, kind, base)
			part.tri_out(b, c, d, inside, tone, kind, base)
	for i in n.x:
		for j in n.y:
			for k: int in [0, n.z]:
				face.call(spot.call(i, j, k), spot.call(i + 1, j, k), spot.call(i + 1, j + 1, k), spot.call(i, j + 1, k))
		for k in n.z:
			face.call(spot.call(i, n.y, k), spot.call(i + 1, n.y, k), spot.call(i + 1, n.y, k + 1), spot.call(i, n.y, k + 1))
	for k in n.z:
		for j in n.y:
			for i: int in [0, n.x]:
				face.call(spot.call(i, j, k), spot.call(i, j, k + 1), spot.call(i, j + 1, k + 1), spot.call(i, j + 1, k))


func rock(at: Transform3D, size: Vector3, color: Color, biome: int) -> void:
	var cap := color
	cap.a = Mesher.CAP_SNOW if biome == SNOW else (Mesher.CAP_MOSS if biome in [FOREST, TOWN] else 1.0)
	rock_box(at, size, cap, Kind.ROCK, 1.7 if size.y > 3.0 else 1.25)


func hedge(at: Transform3D, size: Vector3, color: Color) -> void:
	rock_box(at, size, color, Kind.LEAF, 1.3)
	# Blüten auf der Hecke
	var part := fine(at.origin)
	var tones := [Color(0.98, 0.55, 0.65), Color(1.0, 0.92, 0.6), Color(0.95, 0.95, 1.0)]
	for i in 26:
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var p := Vector3(rng.randf_range(-0.46, 0.46) * size.x, rng.randf_range(-0.2, 0.47) * size.y, side * (size.z * 0.5 - 0.06))
		part.block(Vector3(0.13, 0.13, 0.1), at * p, tones[rng.randi() % 3], Kind.PLAIN, Vector3(0, atan2(at.basis.z.x, at.basis.z.z), rng.randf()), p.y - 1.0)


func crate(at: Transform3D, size: Vector3, color: Color) -> void:
	box(at, size, _shade(color, 0.1), Kind.CRATE)


# --- Bäume ----------------------------------------------------------------------------------------------

## Krone bleibt in der alten Hülle (ab 1,25 m, höchstens 1,9 m breit), damit sie nicht mehr verdeckt als vorher.
func pine(x: float, y: float, z: float, s: float, snowy: bool) -> void:
	var kind := "%s%d" % ["schnee" if snowy else "tanne", rng.randi() % 3]
	if not _trees.has(kind):
		_trees[kind] = _make_pine(snowy, int(kind.right(1)))
	_stamp_tree(kind, x, y, z, s)


func tree(x: float, y: float, z: float, s: float) -> void:
	var kind := "laub%d" % (rng.randi() % 3)
	if not _trees.has(kind):
		_trees[kind] = _make_tree(int(kind.right(1)))
	_stamp_tree(kind, x, y, z, s)


func cactus(x: float, y: float, z: float, s: float, turn: float) -> void:
	if not _trees.has("kaktus"):
		var part := Mesher.Part.new()
		var green := Color(0.3, 0.52, 0.27)
		part.cone(0.27, 0.3, 2.2, Vector3(0, -0.3, 0), green, Kind.BARK, 8, Vector3.ZERO, 0.0)
		part.cone(0.3, 0.12, 0.5, Vector3(0, 1.9, 0), green.lightened(0.05), Kind.BARK, 8, Vector3.ZERO, 0.0)
		for k: float in [-1.0, 1.0]:
			var level := 1.1 + 0.2 * k
			part.cone(0.17, 0.17, 0.62, Vector3(k * 0.18, level, 0), green, Kind.BARK, 6, Vector3(0, 0, -k * PI / 2.0), 0.0)
			part.cone(0.18, 0.16, 0.7, Vector3(k * 0.78, level - 0.15, 0), green, Kind.BARK, 6, Vector3.ZERO, 0.0)
			part.cone(0.16, 0.05, 0.22, Vector3(k * 0.78, level + 0.55, 0), green.lightened(0.08), Kind.BARK, 6, Vector3.ZERO, 0.0)
		part.cone(0.14, 0.02, 0.16, Vector3(0, 2.38, 0), Color(0.95, 0.35, 0.5), Kind.PLAIN, 6, Vector3.ZERO, 0.0)
		_trees["kaktus"] = part
	_stamp_tree("kaktus", x, y, z, s, turn)


func _stamp_tree(kind: String, x: float, y: float, z: float, s: float, turn := INF) -> void:
	var at := Vector3(x, y, z)
	var angle := rng.randf() * TAU if turn == INF else turn
	solid(at).stamp(_trees[kind], Transform3D(Basis(Vector3.UP, angle).scaled(Vector3.ONE * s), at))
	if kind.begins_with("laub"):
		_caster(at).cone(1.1 * s, 1.5 * s, 1.0 * s, at + Vector3(0, 2.3 * s, 0), Color.WHITE, Kind.PLAIN, 7)
		_caster(at).cone(1.5 * s, 0.6 * s, 1.0 * s, at + Vector3(0, 3.3 * s, 0), Color.WHITE, Kind.PLAIN, 7)
	elif kind != "kaktus":
		_caster(at).cone(1.45 * s, 0.7 * s, 1.5 * s, at + Vector3(0, 1.45 * s, 0), Color.WHITE, Kind.PLAIN, 7)
		_caster(at).cone(1.0 * s, 0.0, 2.1 * s, at + Vector3(0, 2.8 * s, 0), Color.WHITE, Kind.PLAIN, 7)


func _make_pine(snowy: bool, variant: int) -> Mesher.Part:
	var part := Mesher.Part.new()
	part.cone(0.27, 0.2, 2.0, Vector3(0, -0.4, 0), Color(0.36, 0.25, 0.17), Kind.BARK, 6, Vector3.ZERO, 0.0)
	var green: Color = [Color(0.13, 0.33, 0.2), Color(0.18, 0.38, 0.19), Color(0.1, 0.29, 0.22)][variant]
	var tiers := [[1.25, 1.9, 1.75], [2.2, 1.5, 1.6], [3.05, 1.1, 1.4], [3.8, 0.72, 1.35]]
	for t in tiers.size():
		var low: float = tiers[t][0]
		var wide: float = tiers[t][1]
		var tip := Vector3(0, low + float(tiers[t][2]), 0)
		var tone := green.lightened(0.05 * t)
		tone.a = Mesher.CAP_SNOW if snowy else 1.0
		var sides := 10
		for i in sides:
			var a := TAU * i / sides + t * 0.7 + variant
			var b := TAU * (i + 1) / sides + t * 0.7 + variant
			var ra := wide * (1.0 if i % 2 == 0 else 0.7)
			var rb := wide * (0.7 if i % 2 == 0 else 1.0)
			var pa := Vector3(cos(a) * ra, low + (0.0 if i % 2 == 0 else 0.22), sin(a) * ra)
			var pb := Vector3(cos(b) * rb, low + (0.22 if i % 2 == 0 else 0.0), sin(b) * rb)
			part.tri_out(pa, pb, tip, Vector3(0, low, 0), tone, Kind.LEAF, 0.0)
			var under := tone.darkened(0.45)
			under.a = 1.0
			part.tri_out(pa, pb, Vector3(0, low + 0.35, 0), Vector3(0, low + 2.0, 0), under, Kind.LEAF, 0.0)
	return part


func _make_tree(variant: int) -> Mesher.Part:
	var part := Mesher.Part.new()
	var own := RandomNumberGenerator.new()
	own.seed = 77 + variant
	part.cone(0.28, 0.18, 2.6, Vector3(0, -0.4, 0), Color(0.42, 0.3, 0.2), Kind.BARK, 7, Vector3.ZERO, 0.0)
	var green: Color = [Color(0.33, 0.55, 0.22), Color(0.45, 0.58, 0.2), Color(0.25, 0.49, 0.24)][variant]
	part.rock(Vector3(1.3, 1.05, 1.3), Vector3(0, 3.55, 0), green.lightened(0.05), Kind.LEAF, own, 0.12, 7, 4, 0.0)
	for i in 3:
		var side := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 3.0 + variant) * 0.95
		part.rock(Vector3(0.95, 0.75, 0.95), side + Vector3(0, 2.75 + 0.22 * i, 0), green.darkened(0.04 * i), Kind.LEAF, own, 0.13, 6, 3, 0.0)
	return part


# --- Schnee ----------------------------------------------------------------------------------------------

## Eissee mit Badeparadies: Schwimmbahnen, Handtücher und Schwimmringe, alles flach auf dem Eis.
func lake(center: Vector2, y: float) -> void:
	var part := solid(Vector3(center.x, y, center.y))
	part.cone(12.6, 13.0, 0.5, Vector3(center.x, y - 0.5, center.y), Color(0.42, 0.72, 0.86), Kind.ICE, 28, Vector3.ZERO, y - 3.0)
	var small := fine(Vector3(center.x, y, center.y))
	for lane in 4: # Leinen mit Schwimmern, 12 cm hoch
		for i in 26:
			var x := center.x - 9.6 + i * 0.75
			small.block(Vector3(0.5, 0.12, 0.12), Vector3(x, y + 0.04, center.y - 4.5 + lane * 3.0), Color(0.9, 0.2, 0.18) if i % 4 < 2 else Color(0.96, 0.96, 0.96), Kind.PLAIN, Vector3.ZERO, y - 1.0)
	for i in 7:
		var way := Vector2.from_angle(TAU * i / 7.0 + 0.3) * 10.8
		var at := Vector3(center.x + way.x, y + 0.015, center.y + way.y)
		var turn := rng.randf() * TAU
		var cloth: Color = [Color(0.95, 0.45, 0.35), Color(0.3, 0.65, 0.85), Color(0.98, 0.8, 0.3)][i % 3]
		if i % 2 == 0: # Handtuch
			small.block(Vector3(0.95, 0.03, 1.9), at, cloth, Kind.STRIPES, Vector3(0, turn, 0), y - 1.0)
		else: # Schwimmring
			for k in 10:
				var a := TAU * k / 10.0
				small.block(Vector3(0.36, 0.2, 0.24), at + Vector3(cos(a), 0.05, sin(a)) * Vector3(0.52, 1, 0.52), cloth if k % 2 == 0 else Color(0.97, 0.97, 0.95), Kind.PLAIN, Vector3(0, -a + PI / 2.0, 0), y - 1.0)


# --- Bewuchs und Kleinkram am Boden -----------------------------------------------------------------------

func _plant() -> void:
	var kinds := _plant_meshes()
	for kind: String in kinds:
		plant_heights.append((kinds[kind] as Mesh).get_aabb().end.y * 1.3)
	var count: int = PLANTS[Settings.quality]
	var area: Rect2 = _map.area()
	var cells := int(area.size.x / FINE_TILE)
	for cz in cells:
		for cx in cells:
			var corner := Vector2(cx, cz) * FINE_TILE + area.position
			var middle := Vector3(corner.x + FINE_TILE * 0.5, 0, corner.y + FINE_TILE * 0.5)
			var found := {} # Art -> [Transform3D]
			for i in count:
				var x := corner.x + rng.randf() * FINE_TILE
				var z := corner.y + rng.randf() * FINE_TILE
				var pick := rng.randf()
				if not _map.is_meadow(x, z):
					continue
				var y: float = _map.ground_y(x, z)
				if y < 0.8:
					continue
				var kind := _plant_kind(_biome(x, z), pick)
				if kind == "":
					continue
				if not found.has(kind):
					found[kind] = []
				var turn := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.75, 1.3))
				found[kind].append(Transform3D(turn, Vector3(x, y, z) - middle))
			for kind: String in found:
				var multi := MultiMesh.new()
				multi.transform_format = MultiMesh.TRANSFORM_3D
				multi.mesh = kinds[kind]
				multi.instance_count = found[kind].size()
				for i in found[kind].size():
					multi.set_instance_transform(i, found[kind][i])
				var node := MultiMeshInstance3D.new()
				node.multimesh = multi
				node.position = middle
				node.material_override = Mesher.material()
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				node.visibility_range_end = PLANT_RANGE
				node.visibility_range_end_margin = 5.0
				_parent.add_child(node)
				meshes += 1


static func _plant_kind(biome: int, pick: float) -> String:
	if biome > HARBOR:
		return BigScenery.plant_kind(biome, pick)
	match biome:
		FOREST:
			return "farn" if pick < 0.5 else ("pilz" if pick < 0.6 else ("gras" if pick < 0.9 else "stein"))
		SNOW:
			return "schneestein" if pick < 0.12 else ("halm" if pick < 0.3 else "")
		DESERT:
			return "duerr" if pick < 0.22 else ("stein" if pick < 0.36 else ("bluete" if pick < 0.4 else ""))
	return "gras" if pick < 0.74 else ("blume" if pick < 0.92 else "stein")


func _plant_meshes() -> Dictionary:
	var own := RandomNumberGenerator.new()
	own.seed = 5
	var result := {}
	for kind: String in ["gras", "halm", "farn", "duerr"]:
		var part := Mesher.Part.new()
		var tone: Color = { "gras": Color(0.44, 0.62, 0.24), "halm": Color(0.72, 0.7, 0.58), "farn": Color(0.26, 0.48, 0.2),
				"duerr": Color(0.62, 0.48, 0.26) }[kind]
		var blades := 7 if kind != "farn" else 6
		for i in blades:
			var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / blades + own.randf() * 0.5)
			var foot := way * own.randf_range(0.02, 0.12)
			var side := way.cross(Vector3.UP) * (0.035 if kind != "farn" else 0.08)
			var tall := own.randf_range(0.2, 0.32) if kind != "farn" else own.randf_range(0.18, 0.26)
			var tip := foot + way * own.randf_range(0.08, 0.2) * (1.6 if kind == "farn" else 1.0) + Vector3.UP * tall
			for turned: bool in [false, true]: # beide Seiten; Licht wie vom Boden
				if turned:
					part.tri(foot + side, foot - side, tip, tone, Kind.LEAF)
				else:
					part.tri(foot - side, foot + side, tip, tone, Kind.LEAF)
		for i in part.normals.size():
			part.normals[i] = Vector3.UP
		result[kind] = part.commit()
	var flower := Mesher.Part.new()
	for i in 4:
		var at := Vector3(own.randf_range(-0.22, 0.22), 0, own.randf_range(-0.22, 0.22))
		var tall := own.randf_range(0.16, 0.28)
		flower.cone(0.012, 0.01, tall, at, Color(0.35, 0.52, 0.2), Kind.LEAF, 3)
		flower.cone(0.02, 0.065, 0.05, at + Vector3(0, tall, 0), [Color(0.98, 0.9, 0.4), Color(0.95, 0.5, 0.55), Color(0.97, 0.97, 1.0), Color(0.6, 0.5, 0.95)][i], Kind.PLAIN, 5, Vector3.ZERO, -1.0)
	result["blume"] = flower.commit()
	var bloom := Mesher.Part.new()
	bloom.rock(Vector3(0.17, 0.14, 0.17), Vector3(0, 0.1, 0), Color(0.4, 0.56, 0.3), Kind.BARK, own, 0.05, 7)
	bloom.cone(0.03, 0.08, 0.07, Vector3(0, 0.23, 0), Color(0.98, 0.45, 0.6), Kind.PLAIN, 6, Vector3.ZERO, -1.0)
	result["bluete"] = bloom.commit()
	var mushroom := Mesher.Part.new()
	for i in 3:
		var at := Vector3(own.randf_range(-0.16, 0.16), 0, own.randf_range(-0.16, 0.16))
		var tall := own.randf_range(0.08, 0.16)
		mushroom.cone(0.03, 0.025, tall, at, Color(0.92, 0.88, 0.78), Kind.PLAIN, 5)
		mushroom.cone(0.1, 0.0, 0.08, at + Vector3(0, tall, 0), Color(0.82, 0.2, 0.14), Kind.PLAIN, 7, Vector3.ZERO, -1.0)
	result["pilz"] = mushroom.commit()
	for kind: String in ["stein", "schneestein"]:
		var part := Mesher.Part.new()
		var tone := Color(0.56, 0.53, 0.5, Mesher.CAP_SNOW if kind == "schneestein" else 1.0)
		part.rock(Vector3(0.24, 0.15, 0.2), Vector3(0, 0.05, 0), tone, Kind.ROCK, own, 0.2, 6, 3)
		part.rock(Vector3(0.12, 0.09, 0.13), Vector3(0.27, 0.03, 0.1), tone, Kind.ROCK, own, 0.2, 5, 3)
		result[kind] = part.commit()
	return result


# --- Häuser --------------------------------------------------------------------------------------------------

## Eine Hausseite: Ursprung in der Mitte der Außenwand auf dem Boden, x nach rechts (von außen gesehen), z nach außen.
static func _side_frame(c: Vector3, w: float, d: float, side: String) -> Transform3D:
	match side:
		"n":
			return Transform3D(Basis(Vector3.UP, PI), c + Vector3(0, 0, -d / 2.0))
		"s":
			return Transform3D(Basis.IDENTITY, c + Vector3(0, 0, d / 2.0))
		"w":
			return Transform3D(Basis(Vector3.UP, -PI / 2.0), c + Vector3(-w / 2.0, 0, 0))
	return Transform3D(Basis(Vector3.UP, PI / 2.0), c + Vector3(w / 2.0, 0, 0))


## Aufgesetztes Teil an einer Hausseite: at = Mitte (x, y), size = (Breite, Höhe, Tiefe), steht um die Tiefe vor.
static func _on(part: Mesher.Part, frame: Transform3D, at: Vector2, size: Vector3, color: Color, kind: int, tilt := 0.0, out := 0.0) -> void:
	part.box(frame * Transform3D(Basis(Vector3.BACK, tilt), Vector3(at.x, at.y, size.z / 2.0 + out)), size, color, kind, frame.origin.y - 0.3, 8)


## Wandstück: außen wie das Haus, innen heller. inner: Seite von Part.box, die nach innen zeigt.
func wall(at: Transform3D, size: Vector3, color: Color, wood: bool, inner: int, base: float) -> void:
	var part := solid(at.origin)
	var kind := Kind.WOOD if wood else Kind.PLASTER
	part.box(at, size, color, kind, base, inner)
	var inside := Color(0.86, 0.76, 0.6) if not wood else color.lightened(0.18)
	part.box(at, size, inside, Kind.PLASTER if not wood else Kind.WOOD, base - 0.5, 63 - inner)


## Bodenplatte: Sockel aus Stein, oben Dielen.
func floor_slab(c: Vector3, w: float, d: float) -> void:
	var part := solid(c)
	var at := Transform3D(Basis.IDENTITY, c - Vector3(0, 0.4, 0))
	part.box(at, Vector3(w, 0.8, d), Color(0.5, 0.47, 0.44), Kind.BRICK, c.y - 1.2, 1)
	part.box(at, Vector3(w, 0.8, d), Color(0.62, 0.44, 0.28), Kind.FLOOR, c.y - 1.0, 63 - 1)


## Decke oder Flachdach eines zweistöckigen Hauses.
func ceiling(at: Transform3D, size: Vector3, color: Color, is_roof: bool) -> void:
	var part := solid(at.origin)
	part.box(at, size, color, Kind.PLASTER if is_roof else Kind.FLOOR, at.origin.y - 1.0, 2)
	part.box(at, size, Color(0.7, 0.58, 0.42), Kind.WOOD, at.origin.y - 1.0, 63 - 2)


## Treppe auf einer Rampe: Stufen, deren Kanten auf der Lauffläche liegen (höchstens 10 cm darüber oder darunter).
func stairs(at: Transform3D, size: Vector3) -> void:
	_inset = 0.12
	var part := solid(at.origin)
	part.box(at, size, Color(0.4, 0.28, 0.19), Kind.WOOD, at.origin.y - 2.0, 1)
	var top := at * Vector3(0, size.y / 2.0, -size.z / 2.0)
	var low := at * Vector3(0, size.y / 2.0, size.z / 2.0)
	var steps := 16
	for i in steps:
		var a := top.lerp(low, float(i) / steps)
		var b := top.lerp(low, float(i + 1) / steps)
		var tall := a.y - b.y
		var y := a.y - tall * 0.5
		var x := size.x / 2.0
		part.quad(Vector3(top.x - x, y, a.z), Vector3(top.x + x, y, a.z), Vector3(top.x + x, y, b.z), Vector3(top.x - x, y, b.z),
				_shade(Color(0.66, 0.47, 0.3), 0.04), Kind.WOOD, Vector2(size.x, b.z - a.z), y - 1.0)
		part.quad(Vector3(top.x - x, y, b.z), Vector3(top.x + x, y, b.z), Vector3(top.x + x, y - tall, b.z), Vector3(top.x - x, y - tall, b.z),
				Color(0.44, 0.31, 0.2), Kind.WOOD, Vector2(size.x, tall), y - 1.0)


## Satteldach genau über seiner Kollision: Ziegel (im Schnee mit Haube), Giebel, First und Windbretter.
func gable(center: Vector3, width: float, depth: float, height: float, roof: Color, wall_color: Color, biome: int, wood: bool) -> void:
	var part := solid(center)
	var along_x := width >= depth
	var length := width if along_x else depth
	var across := depth if along_x else width
	var frame := Transform3D(Basis.IDENTITY if along_x else Basis(Vector3.UP, PI / 2.0), center) # First entlang x
	var l := length / 2.0
	var a := across / 2.0
	var slope := Vector2(a, height).length()
	var tone := roof
	if biome == SNOW:
		tone = Color(0.42, 0.3, 0.24, Mesher.CAP_SNOW)
	for s: float in [-1.0, 1.0]:
		var p := [frame * Vector3(-l, height, 0), frame * Vector3(l, height, 0), frame * Vector3(l, 0, s * a), frame * Vector3(-l, 0, s * a)]
		if s > 0.0:
			part.quad(p[0], p[1], p[2], p[3], tone, Kind.ROOF, Vector2(length, slope), center.y - 1.0)
		else:
			part.quad(p[1], p[0], p[3], p[2], tone, Kind.ROOF, Vector2(length, slope), center.y - 1.0)
		var end := [frame * Vector3(s * l, height, 0), frame * Vector3(s * l, 0, a), frame * Vector3(s * l, 0, -a)]
		part.tri_out(end[0], end[1], end[2], center + Vector3.UP * height * 0.3, wall_color, Kind.WOOD if wood else Kind.PLASTER, center.y - 1.0)
		# Windbretter am Giebel und Traufe
		for k: float in [-1.0, 1.0]:
			var tilt := atan2(height, a)
			var plank := frame * Transform3D(Basis(Vector3.RIGHT, k * tilt), Vector3(s * (l + 0.03), height / 2.0 - 0.09, k * a / 2.0))
			part.box(plank, Vector3(0.08, 0.2, slope), BEAM if not wood else TRIM.darkened(0.15), Kind.PLAIN, center.y - 1.0)
		part.box(frame * Transform3D(Basis.IDENTITY, Vector3(0, -0.02, s * a)), Vector3(length, 0.12, 0.08), BEAM, Kind.PLAIN, center.y - 1.0)
		if not wood: # Fachwerk im Giebel
			for bar: Array in [[0.0, 0.0, height * 0.86], [0.42, 0.0, height * 0.5], [-0.42, 0.0, height * 0.5]]:
				part.box(frame * Transform3D(Basis.IDENTITY, Vector3(s * (l + 0.02), bar[2] / 2.0, bar[0] * a)), Vector3(0.07, bar[2], 0.14), BEAM, Kind.PLAIN, center.y - 1.0)
	# Schatten: derselbe Körper, etwas kleiner
	var shade := _caster(center)
	for s: float in [-1.0, 1.0]:
		var q := [frame * Vector3(-l, height - 0.06, 0), frame * Vector3(l, height - 0.06, 0), frame * Vector3(l, 0.02, s * a * 0.97), frame * Vector3(-l, 0.02, s * a * 0.97)]
		for corners: Array in [[0, 1, 2], [0, 2, 3]]:
			shade.tri_out(q[corners[0]], q[corners[1]], q[corners[2]], center + Vector3.UP * 0.1, Color.WHITE, Kind.PLAIN)
		shade.tri_out(frame * Vector3(s * l, height - 0.06, 0), frame * Vector3(s * l, 0.02, a), frame * Vector3(s * l, 0.02, -a), center, Color.WHITE, Kind.PLAIN)
	# Unterseite
	part.quad(frame * Vector3(-l, 0, a), frame * Vector3(l, 0, a), frame * Vector3(l, 0, -a), frame * Vector3(-l, 0, -a), Color(0.5, 0.37, 0.25), Kind.WOOD,
			Vector2(length, across), center.y - 1.0)
	part.box(frame * Transform3D(Basis(Vector3.RIGHT, PI / 4.0), Vector3(0, height - 0.02, 0)), Vector3(length + 0.1, 0.2, 0.2), tone.darkened(0.15) if biome != SNOW else Color.WHITE,
			Kind.PLAIN, center.y - 1.0)


## Zierde rund um ein Haus. openings: Seite -> [[Lage, Breite, unten, oben, Stockwerk], ...].
func house(c: Vector3, w: float, d: float, door: String, wall_color: Color, style: String, wood: bool, openings: Dictionary, index: int) -> void:
	var biome: int = _map.house_look(c.x, c.z)
	var part := fine(c)
	var shutter: Color = SHUTTERS[index % SHUTTERS.size()]
	var floors: int = _map.FLOORS.get(style, 1)
	for side: String in ["n", "s", "w", "o"]:
		var frame := _side_frame(c, w, d, side)
		var length := w if side in ["n", "s"] else d
		var top := floors * 3.2 - 0.2
		var corner := BEAM if not wood else BEAM.lightened(0.05)
		if biome == HARBOR:
			corner = IRON
		for s: float in [-1.0, 1.0]:
			_on(part, frame, Vector2(s * (length / 2.0 - 0.09), top / 2.0), Vector3(0.18, top, 0.05), corner, Kind.PLAIN)
		_on(part, frame, Vector2(0, top - 0.1), Vector3(length, 0.2, 0.05), corner, Kind.PLAIN)
		for level in range(1, floors):
			_on(part, frame, Vector2(0, level * 3.2 - 0.1), Vector3(length + 0.1, 0.26, 0.09), TRIM.darkened(0.1), Kind.PLAIN)
		if style == "giebel" and not wood and biome == TOWN: # Fachwerk: Streben an den Ecken
			for s: float in [-1.0, 1.0]:
				_on(part, frame, Vector2(s * (length / 2.0 - 0.85), 1.9), Vector3(0.14, 1.95, 0.045), BEAM, Kind.PLAIN, s * 0.62)
				_on(part, frame, Vector2(s * (length / 2.0 - 0.9), 1.02), Vector3(1.7, 0.14, 0.05), BEAM, Kind.PLAIN)
		for hole: Array in openings.get(side, []):
			var y0: float = hole[4] * 3.2
			var at := Vector2(-hole[0] if side in ["n", "o"] else hole[0], 0) # die Lage zählt in Weltrichtung
			if hole[2] < 0.1:
				_door(part, frame, at.x, hole[1], hole[3], biome, index)
			else:
				_window(part, frame, Vector2(at.x, y0 + (hole[2] + hole[3]) / 2.0), Vector2(hole[1], hole[3] - hole[2]), shutter, biome)
	_inside(c, w, d, door, floors, biome, index, openings)


func _window(part: Mesher.Part, frame: Transform3D, at: Vector2, size: Vector2, shutter: Color, biome: int) -> void:
	var trim := TRIM if biome != DESERT else Color(0.45, 0.3, 0.2)
	for s: float in [-1.0, 1.0]:
		_on(part, frame, at + Vector2(s * (size.x / 2.0 + 0.05), 0), Vector3(0.1, size.y + 0.2, 0.07), trim, Kind.PLAIN)
		_on(part, frame, at + Vector2(0, s * (size.y / 2.0 + 0.05)), Vector3(size.x + 0.3, 0.1, 0.07 if s > 0.0 else 0.16), trim, Kind.PLAIN)
		if biome in [TOWN, FOREST, SNOW]: # Läden, aufgeklappt
			_on(part, frame, at + Vector2(s * (size.x / 2.0 + 0.42), 0), Vector3(0.6, size.y + 0.05, 0.05), shutter, Kind.WOOD)
			if biome != TOWN: # Herz
				_on(part, frame, at + Vector2(s * (size.x / 2.0 + 0.42), 0.12), Vector3(0.14, 0.14, 0.06), Color(0.95, 0.85, 0.6), Kind.PLAIN, PI / 4.0)
	if biome == TOWN: # Blumenkasten
		_on(part, frame, at + Vector2(0, -size.y / 2.0 - 0.2), Vector3(size.x, 0.2, 0.2), Color(0.5, 0.3, 0.2), Kind.WOOD)
		for i in 6:
			_on(part, frame, at + Vector2((i - 2.5) * size.x / 6.2, -size.y / 2.0 - 0.06), Vector3(0.16, 0.13, 0.17),
					[Color(0.95, 0.35, 0.4), Color(1.0, 0.8, 0.35), Color(0.4, 0.6, 0.25)][i % 3], Kind.PLAIN)


func _door(part: Mesher.Part, frame: Transform3D, x: float, wide: float, tall: float, biome: int, index: int) -> void:
	var trim: Color = [TRIM, Color(0.5, 0.36, 0.24), Color(0.62, 0.42, 0.26), Color(0.42, 0.27, 0.17), Color(0.95, 0.75, 0.15)][biome]
	for s: float in [-1.0, 1.0]:
		_on(part, frame, Vector2(x + s * (wide / 2.0 + 0.09), tall / 2.0), Vector3(0.18, tall, 0.09), trim, Kind.STRIPES if biome == HARBOR else Kind.PLAIN)
	_on(part, frame, Vector2(x, tall + 0.11), Vector3(wide + 0.5, 0.22, 0.12), trim, Kind.PLAIN)
	# Stufe und Lampen neben der Tür: So sieht man den Eingang von weitem
	_on(part, frame, Vector2(x, -0.05), Vector3(wide + 0.6, 0.1, 0.5), Color(0.55, 0.52, 0.48), Kind.BRICK)
	for s: float in [-1.0, 1.0]:
		_on(part, frame, Vector2(x + s * (wide / 2.0 + 0.42), 2.02), Vector3(0.05, 0.05, 0.2), IRON, Kind.PLAIN)
		_on(part, frame, Vector2(x + s * (wide / 2.0 + 0.42), 1.86), Vector3(0.15, 0.22, 0.15), LAMP, Kind.GLOW, 0.0, 0.1)
		_on(part, frame, Vector2(x + s * (wide / 2.0 + 0.42), 2.0), Vector3(0.2, 0.05, 0.2), IRON, Kind.PLAIN, 0.0, 0.07)
	if biome == TOWN: # Aushängeschild zwischen Türrahmen und Dachüberstand (3,0 m), sonst schneidet der die Schrift ab
		_on(part, frame, Vector2(x, tall + 0.4), Vector3(minf(3.2, wide + 1.4), 0.36, 0.1), SHUTTERS[(index + 1) % 4].darkened(0.1), Kind.PLAIN)
		_on(part, frame, Vector2(x, tall + 0.4), Vector3(minf(3.2, wide + 1.4) - 0.12, 0.29, 0.12), Color(0.96, 0.92, 0.82), Kind.PLAIN)
		_signs.append([TOWN_SIGNS[index % TOWN_SIGNS.size()], frame * Transform3D(Basis.IDENTITY, Vector3(x, tall + 0.4, 0.14)), Color(0.32, 0.12, 0.1), 0.27, 40.0])
	elif biome == SNOW: # Klotür-Herz über jeder Hütte
		_on(part, frame, Vector2(x, tall + 0.44), Vector3(0.42, 0.42, 0.08), GOLD, Kind.METAL, PI / 4.0)
		for s: float in [-1.0, 1.0]:
			_on(part, frame, Vector2(x + s * 0.15, tall + 0.6), Vector3(0.3, 0.3, 0.08), GOLD, Kind.METAL, PI / 4.0)
	elif biome == FOREST: # Hirschgeweih
		for s: float in [-1.0, 1.0]:
			for k in 3:
				_on(part, frame, Vector2(x + s * (0.12 + 0.14 * k), tall + 0.4 + 0.1 * k), Vector3(0.06, 0.3, 0.06), TRIM, Kind.PLAIN, -s * (0.9 - k * 0.35))


const TOWN_SIGNS: Array[String] = ["ZU VERMIETEN", "KAUTION x3", "NUR MIT SCHUFA", "KELLER, SEEBLICK", "VERMIETET", "WARTELISTE"] # loc


## Einrichtung ohne Kollision: Teppich, Bilder, Lampe. Schrank und Theke (fest) zeichnet furniture().
func _inside(c: Vector3, w: float, d: float, door: String, floors: int, biome: int, index: int, openings: Dictionary) -> void:
	var part := fine(c)
	var cloth: Color = [Color(0.62, 0.2, 0.2), Color(0.3, 0.42, 0.24), Color(0.24, 0.38, 0.6), Color(0.75, 0.5, 0.2), Color(0.3, 0.34, 0.4)][biome]
	for level in floors:
		var y := c.y + level * 3.2
		part.block(Vector3(w * 0.42, 0.02, d * 0.36), Vector3(c.x, y + 0.012, c.z), cloth, Kind.PLAIN, Vector3.ZERO, y - 1.0)
		part.block(Vector3(w * 0.36, 0.02, d * 0.29), Vector3(c.x, y + 0.02, c.z), cloth.lightened(0.35), Kind.PLAIN, Vector3.ZERO, y - 1.0)
		part.block(Vector3(w * 0.31, 0.02, d * 0.23), Vector3(c.x, y + 0.028, c.z), cloth.darkened(0.1), Kind.PLAIN, Vector3.ZERO, y - 1.0)
		# Hängelampe unter der Decke (Unterkante 2,45 m)
		part.block(Vector3(0.03, 0.3, 0.03), Vector3(c.x, y + 2.85, c.z), IRON, Kind.PLAIN)
		part.cone(0.32, 0.08, 0.18, Vector3(c.x, y + 2.55, c.z), cloth.darkened(0.2), Kind.PLAIN, 8, Vector3.ZERO, y)
		part.block(Vector3(0.16, 0.1, 0.16), Vector3(c.x, y + 2.52, c.z), LAMP, Kind.GLOW)
		_lights.append([Vector3(c.x, y + 2.2, c.z), maxf(w, d) * 0.72])
		# Bilder an der Wand gegenüber der Tür bzw. an einer Seite
		for k in 2:
			var side: String = [["s", "n", "o", "w"][["n", "s", "w", "o"].find(door)], "w" if door in ["n", "s"] else "n"][k]
			if level == 0 and k == 0:
				continue # dort ist das Fenster
			var frame := _side_frame(c + Vector3(0, y - c.y, 0), w - 0.6, d - 0.6, side)
			frame.basis = frame.basis * Basis(Vector3.UP, PI)
			for s: float in [-1.0, 1.0]:
				var x := s * (w if side in ["n", "s"] else d) * 0.27
				var spot := frame * Vector3(x, 0, 0) - c
				var along := spot.x if side in ["n", "s"] else spot.z
				if openings.get(side, []).any(func(hole: Array) -> bool: return hole[4] == level and absf(hole[0] - along) < hole[1] / 2.0 + 0.6):
					continue # dort ist ein Fenster
				_on(part, frame, Vector2(x, 1.75), Vector3(0.75, 0.6, 0.05), BEAM, Kind.PLAIN)
				_on(part, frame, Vector2(x, 1.75), Vector3(0.62, 0.47, 0.06), [Color(0.4, 0.62, 0.75), Color(0.85, 0.6, 0.35), Color(0.55, 0.7, 0.4), Color(0.8, 0.45, 0.5)][(index + k + int(s)) % 4], Kind.PLAIN)
				_on(part, frame, Vector2(x + 0.1, 1.66), Vector3(0.3, 0.2, 0.07), Color(0.95, 0.9, 0.75), Kind.PLAIN)


## Schrank und Theke füllen genau ihre festen Kästen.
func furniture(at: Transform3D, size: Vector3, cupboard: bool) -> void:
	var part := solid(at.origin)
	var bottom := at.origin.y - size.y / 2.0
	var wood := Color(0.5, 0.34, 0.21) if cupboard else Color(0.66, 0.48, 0.3)
	part.box(at, size, wood, Kind.WOOD, bottom - 0.5)
	var small := fine(at.origin)
	var x := size.x / 2.0
	var z := size.z / 2.0
	if cupboard:
		for s: float in [-1.0, 1.0]: # Türen und Griffe auf den beiden freien Seiten
			small.block(Vector3(0.38, 1.5, 0.03), at.origin + Vector3(s * 0.21, 0.02, z + 0.005), wood.lightened(0.14), Kind.WOOD, Vector3.ZERO, bottom - 1.0)
			small.block(Vector3(0.05, 0.16, 0.05), at.origin + Vector3(s * 0.06, 0.05, z + 0.03), GOLD, Kind.METAL)
			small.block(Vector3(0.03, 1.5, 0.38), at.origin + Vector3(-x - 0.005, 0.02, s * 0.21), wood.lightened(0.14), Kind.WOOD, Vector3.ZERO, bottom - 1.0)
		small.block(Vector3(size.x + 0.1, 0.07, size.z + 0.1), at.origin + Vector3(0, size.y / 2.0, 0), wood.darkened(0.25), Kind.PLAIN)
		small.cone(0.1, 0.07, 0.26, at.origin + Vector3(-0.15, size.y / 2.0 + 0.03, 0.1), Color(0.3, 0.5, 0.65), Kind.PLAIN, 7)
	else:
		small.block(Vector3(size.x + 0.08, 0.07, size.z + 0.08), at.origin + Vector3(0, size.y / 2.0, 0), wood.darkened(0.3), Kind.PLAIN)
		for i in 3:
			small.block(Vector3(size.x / 3.0 - 0.08, 0.5, 0.03), at.origin + Vector3((i - 1) * size.x / 3.0, 0, z + 0.005), wood.lightened(0.1), Kind.WOOD, Vector3.ZERO, bottom - 1.0)
			small.block(Vector3(0.14, 0.04, 0.05), at.origin + Vector3((i - 1) * size.x / 3.0, 0.14, z + 0.03), IRON, Kind.METAL)
		small.cone(0.07, 0.08, 0.16, at.origin + Vector3(0.4, size.y / 2.0 + 0.03, 0.1), Color(0.95, 0.93, 0.88), Kind.PLAIN, 7)
		small.block(Vector3(0.34, 0.05, 0.24), at.origin + Vector3(-0.3, size.y / 2.0 + 0.06, 0), Color(0.7, 0.25, 0.22), Kind.PLAIN, Vector3(0, 0.4, 0))


## Western: Scheinfassade und Geldsorgen.
func facade(at: Transform3D, size: Vector3, color: Color, front: float, text: String) -> void:
	box(at, size, color, Kind.WOOD)
	var part := fine(at.origin)
	var frame := Transform3D(Basis.IDENTITY if front > 0.0 else Basis(Vector3.UP, PI), at.origin + Vector3(0, 0, front * size.z / 2.0))
	_on(part, frame, Vector2(0, size.y / 2.0 - 0.07), Vector3(size.x + 0.1, 0.16, 0.1), color.darkened(0.35), Kind.PLAIN)
	_on(part, frame, Vector2(0, -0.05), Vector3(size.x * 0.72, 0.8, 0.05), Color(0.24, 0.13, 0.1), Kind.PLAIN)
	for i in 14: # Glühbirnen, ein paar sind kaputt
		var t := (i % 7) / 6.0 * 2.0 - 1.0
		_on(part, frame, Vector2(t * size.x * 0.34, 0.31 if i < 7 else -0.41), Vector3(0.09, 0.09, 0.08), LAMP if (i * 5 + int(size.x * 10.0)) % 4 != 0 else Color(0.3, 0.27, 0.24),
				Kind.GLOW if (i * 5 + int(size.x * 10.0)) % 4 != 0 else Kind.PLAIN)
	_signs.append([text, frame * Transform3D(Basis.IDENTITY, Vector3(0, -0.05, 0.08)), Color(1.0, 0.85, 0.5), 0.42, 60.0])


# --- Stadt -------------------------------------------------------------------------------------------------------

func fountain(x: float, z: float, y: float) -> void:
	_inset = 0.12
	var part := solid(Vector3(x, y, z))
	var stone := Color(0.7, 0.66, 0.6)
	part.block(Vector3(4, 1.4, 4), Vector3(x, y + 0.4, z), stone, Kind.BRICK, Vector3.ZERO, y, 1)
	for s: float in [-1.0, 1.0]:
		part.block(Vector3(4.0, 0.16, 0.42), Vector3(x, y + 1.02, z + s * 1.79), stone.lightened(0.12), Kind.PLAIN)
		part.block(Vector3(0.42, 0.16, 3.2), Vector3(x + s * 1.79, y + 1.02, z), stone.lightened(0.12), Kind.PLAIN)
	part.block(Vector3(3.2, 0.1, 3.2), Vector3(x, y + 1.0, z), Color(0.25, 0.62, 0.75), Kind.ICE)
	part.block(Vector3(1.1, 1.6, 1.1), Vector3(x, y + 1.8, z), stone.darkened(0.06), Kind.BRICK, Vector3.ZERO, y)
	for i in 4: # Wasserstrahlen aus dem Pfeiler
		var way := Vector3.RIGHT.rotated(Vector3.UP, i * PI / 2.0)
		part.block(Vector3(0.09, 0.6, 0.09), Vector3(x, y + 1.35, z) + way * 0.8, Color(0.75, 0.92, 1.0), Kind.PLAIN, Basis(Vector3.UP, -i * PI / 2.0).get_euler() + Vector3(0, 0, 0.45))
	for s: float in [-1.0, 1.0]: # Goldene Münzen am Pfeiler: Hier regiert der Mietwucher
		_coin(part, Vector3(x, y + 2.05, z + s * 0.58), 0.46)


func _coin(part: Mesher.Part, at: Vector3, r: float) -> void:
	part.cone(r, r, r * 0.2, at + Vector3(0, 0, -r * 0.1), GOLD, Kind.METAL, 14, Vector3(PI / 2.0, 0, 0), at.y - 5.0)
	for s: float in [-1.0, 1.0]:
		var out := s * r * 0.13
		for i in 7: # € aus einem Bogen und zwei Strichen
			var a := lerpf(0.75, TAU - 0.75, i / 6.0)
			part.block(Vector3(r * 0.14, r * 0.36, r * 0.1), at + Vector3(s * (cos(a) * r * 0.5 + r * 0.08), sin(a) * r * 0.55, out), Color(0.45, 0.25, 0.05), Kind.PLAIN, Vector3(0, 0, s * a if s > 0.0 else PI - a))
		for k: float in [-1.0, 1.0]:
			part.block(Vector3(r * 0.62, r * 0.12, r * 0.1), at + Vector3(-s * r * 0.24, k * r * 0.14, out), Color(0.45, 0.25, 0.05), Kind.PLAIN)


func stall(x: float, z: float, y: float, turn: float, cloth: Color) -> void:
	var frame := Transform3D(Basis(Vector3.UP, turn), Vector3(x, y, z))
	var part := solid(frame.origin)
	part.box(frame * Transform3D(Basis.IDENTITY, Vector3(0, 0.35, 0)), Vector3(3.0, 1.3, 1.4), Color(0.62, 0.45, 0.28), Kind.WOOD, y)
	part.box(frame * Transform3D(Basis.IDENTITY, Vector3(0, 2.575, 0)), Vector3(3.6, 0.15, 2.2), cloth, Kind.STRIPES, y - 1.0)
	var small := fine(frame.origin)
	for s: float in [-1.0, 1.0]:
		for i in 6: # Zacken am Rand der Plane
			small.box(frame * Transform3D(Basis(Vector3.BACK, PI / 4.0), Vector3((i - 2.5) * 0.6, 2.5, s * 1.09)), Vector3(0.3, 0.3, 0.03), cloth if i % 2 == 0 else Color(0.9, 0.9, 0.88), Kind.PLAIN, y - 1.0)
	for i in 8: # Ware auf dem Tisch
		var tone: Color = [Color(0.9, 0.3, 0.2), Color(0.95, 0.7, 0.2), Color(0.5, 0.7, 0.25), Color(0.85, 0.5, 0.6)][i / 2]
		small.box(frame * Transform3D(Basis.IDENTITY, Vector3((i % 4 - 1.5) * 0.68, 1.05, -0.32 + 0.62 * (i / 4))), Vector3(0.56, 0.1, 0.5), Color(0.45, 0.31, 0.2), Kind.PLAIN)
		for k in 3:
			small.box(frame * Transform3D(Basis(Vector3.UP, k), Vector3((i % 4 - 1.5) * 0.68 + (k - 1) * 0.16, 1.15, -0.32 + 0.62 * (i / 4))), Vector3(0.14, 0.13, 0.14), tone, Kind.PLAIN)


func church_tower(x: float, z: float, y: float) -> void:
	var part := solid(Vector3(x, y, z))
	var stone := Color(0.9, 0.86, 0.77)
	part.block(Vector3(4.5, 13.3, 4.5), Vector3(x, y + 6.35, z), stone, Kind.PLASTER, Vector3.ZERO, y)
	for level: float in [4.6, 9.2, 12.7]:
		part.block(Vector3(4.72, 0.3, 4.72), Vector3(x, y + level, z), Color(0.6, 0.54, 0.47), Kind.PLAIN)
	for i in 4:
		var frame := Transform3D(Basis(Vector3.UP, i * PI / 2.0), Vector3(x, y, z)) * Transform3D(Basis.IDENTITY, Vector3(0, 0, 2.25))
		for s: float in [-1.0, 1.0]:
			for k in 9:
				_on(part, frame, Vector2(s * (2.25 - (0.3 if k % 2 == 0 else 0.22)), 0.5 + k * 1.4), Vector3(0.6 if k % 2 == 0 else 0.44, 0.7, 0.05), Color(0.64, 0.58, 0.5), Kind.PLAIN)
		_on(part, frame, Vector2(0, 10.9), Vector3(1.5, 2.4, 0.06), Color(0.12, 0.1, 0.12), Kind.PLAIN) # Schallluken
		for k in 5:
			_on(part, frame, Vector2(0, 10.0 + k * 0.45), Vector3(1.5, 0.14, 0.12), Color(0.45, 0.36, 0.28), Kind.PLAIN)
		part.cone(1.05, 1.05, 0.1, frame * Vector3(0, 7.4, 0), Color(0.97, 0.95, 0.88), Kind.PLAIN, 16, (frame.basis * Basis(Vector3.RIGHT, PI / 2.0)).get_euler(), y)
		for k in 12:
			var a := TAU * k / 12.0
			_on(part, frame, Vector2(cos(a) * 0.85, 7.4 + sin(a) * 0.85), Vector3(0.18, 0.07, 0.14), IRON, Kind.PLAIN, a)
		_on(part, frame, Vector2(0.0, 7.72), Vector3(0.09, 0.7, 0.15), IRON, Kind.PLAIN)
		_on(part, frame, Vector2(0.24, 7.3), Vector3(0.09, 0.55, 0.15), IRON, Kind.PLAIN, 1.95)
	part.cone(3.45, 0.0, 6.4, Vector3(x, y + 13.0, z), Color(0.36, 0.46, 0.44), Kind.ROOF, 4, Vector3(0, PI / 4.0, 0), y)
	_caster(Vector3(x, y, z)).cone(3.35, 0.0, 6.2, Vector3(x, y + 13.05, z), Color.WHITE, Kind.PLAIN, 4, Vector3(0, PI / 4.0, 0))
	part.block(Vector3(0.1, 1.4, 0.1), Vector3(x, y + 19.7, z), IRON, Kind.PLAIN)
	part.rock(Vector3(0.45, 0.32, 0.12), Vector3(x, y + 20.4, z), GOLD, Kind.METAL, rng, 0.1)
	part.cone(0.22, 0.0, 0.5, Vector3(x + 0.35, y + 20.5, z), GOLD, Kind.METAL, 4, Vector3(0, 0, -0.5))


func low_wall(x: float, z: float, y: float, size: Vector3) -> void:
	var part := solid(Vector3(x, y, z))
	part.block(Vector3(size.x, size.y + 0.3, size.z), Vector3(x, y + size.y / 2.0 - 0.15, z), Color(0.62, 0.57, 0.5), Kind.BRICK, Vector3.ZERO, y, 1)
	var long := maxf(size.x, size.z)
	var count := roundi(long / 0.85)
	for i in count:
		var along := ((i + 0.5) / count - 0.5) * long
		var at := Vector3(x + (along if size.x > size.z else 0.0), y + size.y - 0.06, z + (0.0 if size.x > size.z else along))
		part.block(Vector3(long / count - 0.03, 0.13, 0.64) if size.x > size.z else Vector3(0.64, 0.13, long / count - 0.03), at, _shade(Color(0.72, 0.68, 0.61)), Kind.PLAIN)


## Autowrack: liegt auf, damit man sieht, dass unten nichts durchgeht.
func wreck(x: float, z: float, y: float, turn: float, index: int) -> void:
	var frame := Transform3D(Basis(Vector3.UP, turn), Vector3(x, y, z))
	var part := solid(frame.origin)
	var paint: Color = [Color(0.68, 0.3, 0.2), Color(0.3, 0.48, 0.55), Color(0.78, 0.62, 0.3), Color(0.45, 0.5, 0.36)][index % 4]
	part.box(frame * Transform3D(Basis.IDENTITY, Vector3(0, 0.45, 0)), Vector3(4.2, 1.5, 1.9), paint, Kind.RIBS, y, 1)
	part.box(frame * Transform3D(Basis.IDENTITY, Vector3(0, 0.45, 0)), Vector3(4.2, 1.5, 1.9), paint.lightened(0.08), Kind.METAL, y, 62)
	part.box(frame * Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0)), Vector3(2.2, 0.8, 1.7), Color(0.13, 0.16, 0.19), Kind.METAL, y - 1.0, 1)
	part.box(frame * Transform3D(Basis.IDENTITY, Vector3(0, 1.965, 0)), Vector3(2.2, 0.08, 1.7), paint, Kind.METAL, y - 1.0)
	for s: float in [-1.0, 1.0]:
		for k: float in [-1.0, 0.0, 1.0]: # Säulen zwischen den Scheiben
			part.box(frame * Transform3D(Basis.IDENTITY, Vector3(k * 1.05, 1.6, s * 0.83)), Vector3(0.1, 0.8, 0.06), paint, Kind.METAL, y - 1.0)
		for k: float in [-1.0, 1.0]: # platte Reifen in den Radkästen
			var hub := frame * Vector3(k * 1.35, 0.32, s * 0.9)
			part.cone(0.42, 0.42, 0.07, hub, Color(0.08, 0.08, 0.09), Kind.PLAIN, 10, (frame.basis * Basis(Vector3.RIGHT, s * PI / 2.0)).get_euler(), y - 0.3)
			part.cone(0.2, 0.2, 0.09, hub, Color(0.55, 0.52, 0.48), Kind.METAL, 8, (frame.basis * Basis(Vector3.RIGHT, s * PI / 2.0)).get_euler(), y - 0.3)
		part.box(frame * Transform3D(Basis.IDENTITY, Vector3(2.1, 0.72, s * 0.65)), Vector3(0.06, 0.22, 0.32), Color(1.0, 0.95, 0.75) if s > 0.0 else Color(0.25, 0.24, 0.22), Kind.PLAIN)
		part.box(frame * Transform3D(Basis.IDENTITY, Vector3(-2.1, 0.75, s * 0.72)), Vector3(0.05, 0.2, 0.28), Color(0.6, 0.08, 0.06), Kind.PLAIN)
	part.box(frame * Transform3D(Basis.IDENTITY, Vector3(2.09, 0.5, 0)), Vector3(0.09, 0.14, 1.85), Color(0.6, 0.6, 0.6), Kind.METAL)


## Wimpelketten über dem Marktplatz, weit über den Köpfen.
func pennants(from: Vector3, to: Vector3) -> void:
	var part := fine((from + to) / 2.0)
	var count := roundi(from.distance_to(to) / 0.75)
	var turn := atan2(-(to.z - from.z), to.x - from.x)
	var last := from
	for i in range(1, count + 1):
		var t := float(i) / count
		var at := from.lerp(to, t) - Vector3.UP * sin(PI * t) * 1.3
		var way := at - last
		part.box(Transform3D(Basis(Vector3.UP, turn) * Basis(Vector3.BACK, atan2(way.y, Vector2(way.x, way.z).length())), (at + last) / 2.0), Vector3(way.length(), 0.03, 0.03), IRON, Kind.PLAIN, 0.0)
		var tone: Color = [Color(0.92, 0.28, 0.25), Color(1.0, 0.8, 0.25), Color(0.25, 0.6, 0.85), Color(0.95, 0.95, 0.92), Color(0.4, 0.7, 0.35)][i % 5]
		var side := way.normalized() * 0.22
		for flip: float in [-1.0, 1.0]:
			part.tri(at - side * flip, at + side * flip, at + Vector3(0, -0.55, 0), tone, Kind.PLAIN, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, 0.0)
		last = at


# --- Wald ----------------------------------------------------------------------------------------------------------

## Stamm in einem liegenden Kasten (entlang x).
func log_in(at: Transform3D, size: Vector3, moss: bool) -> void:
	_inset = 0.14
	var part := solid(at.origin)
	var r := maxf(size.y, size.z) * 0.5
	var bark := _shade(Color(0.42, 0.29, 0.19, Mesher.CAP_MOSS if moss else 1.0))
	var turn := (at.basis * Basis(Vector3.BACK, -PI / 2.0)).get_euler()
	var foot := at * Vector3(-size.x / 2.0, 0, 0)
	part.cone(r, r * 0.98, size.x, foot, bark, Kind.BARK, 8, turn, at.origin.y - size.y / 2.0)
	for s: float in [-1.0, 1.0]: # helle Schnittflächen mit Jahresringen
		for ring in 2:
			part.cone(r * (0.86 - ring * 0.4), r * (0.86 - ring * 0.4), 0.02, at * Vector3(s * (size.x / 2.0 + 0.01 * ring), 0, 0), Color(0.82, 0.64, 0.42).darkened(0.18 * ring), Kind.PLAIN, 8,
					(at.basis * Basis(Vector3.BACK, -s * PI / 2.0)).get_euler(), at.origin.y - 2.0)


# --- Wüste ------------------------------------------------------------------------------------------------------------

func hay(at: Transform3D, size: Vector3) -> void:
	box(at, size, Color(0.86, 0.68, 0.32), Kind.BARK)
	for x: float in [-0.28, 0.28]:
		solid(at.origin).box(at * Transform3D(Basis.IDENTITY, Vector3(x * size.x, 0, 0)), Vector3(0.07, size.y + 0.04, size.z + 0.04), Color(0.6, 0.25, 0.18), Kind.PLAIN)


func trough(at: Transform3D, size: Vector3) -> void:
	box(at, size, Color(0.5, 0.35, 0.22), Kind.WOOD)
	solid(at.origin).box(at * Transform3D(Basis.IDENTITY, Vector3(0, size.y / 2.0, 0)), Vector3(size.x - 0.25, 0.03, size.z - 0.25), Color(0.3, 0.55, 0.62), Kind.ICE)


func wagon(at: Transform3D, size: Vector3) -> void:
	var part := solid(at.origin)
	var bottom := -size.y / 2.0
	part.box(at * Transform3D(Basis.IDENTITY, Vector3(0, bottom + 0.75, 0)), Vector3(size.x, 1.5, size.z), Color(0.56, 0.39, 0.24), Kind.WOOD, at.origin.y + bottom)
	part.box(at * Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.5 - 0.5, 0)), Vector3(size.x, 1.0, size.z), Color(0.92, 0.87, 0.75), Kind.PLASTER, at.origin.y - 2.0)
	for i in 5: # Spanten unter der Plane
		part.box(at * Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.5 - 0.49, (i - 2) * size.z / 4.3)), Vector3(size.x + 0.05, 1.04, 0.09), Color(0.76, 0.7, 0.58), Kind.PLAIN, at.origin.y - 2.0)
	for s: float in [-1.0, 1.0]:
		for k: float in [-1.0, 1.0]:
			var hub := at * Vector3(s * size.x / 2.0, bottom + 0.85, k * size.z * 0.3)
			var turn := (at.basis * Basis(Vector3.BACK, -s * PI / 2.0)).get_euler()
			part.cone(0.62, 0.62, 0.07, hub, BEAM, Kind.PLAIN, 12, turn, at.origin.y - 2.0)
			part.cone(0.5, 0.5, 0.075, hub, Color(0.62, 0.45, 0.28), Kind.WOOD, 12, turn, at.origin.y - 2.0)
			part.cone(0.13, 0.13, 0.11, hub, IRON, Kind.METAL, 8, turn, at.origin.y - 2.0)


# --- Hafen ------------------------------------------------------------------------------------------------------------

func container(at: Transform3D, size: Vector3, color: Color) -> void:
	var part := solid(at.origin)
	part.box(at, size, color, Kind.RIBS)
	var h := size / 2.0
	var edge := color.darkened(0.3)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			part.box(at * Transform3D(Basis.IDENTITY, Vector3(x * (h.x - 0.06), 0, z * (h.z - 0.06))), Vector3(0.16, size.y, 0.16), edge, Kind.METAL, INF, 3)
		part.box(at * Transform3D(Basis.IDENTITY, Vector3(0, h.y - 0.07, x * (h.z - 0.04))), Vector3(size.x, 0.16, 0.12), edge, Kind.METAL, at.origin.y - 2.0)
	var small := fine(at.origin)
	for z: float in [-0.62, -0.25, 0.25, 0.62]: # Riegel an der Türseite
		small.box(at * Transform3D(Basis.IDENTITY, Vector3(h.x + 0.02, 0, z * h.z * 1.2)), Vector3(0.05, size.y * 0.9, 0.05), Color(0.75, 0.75, 0.72), Kind.METAL)
	for z: float in [-1.0, 1.0]: # Firmenzeichen
		small.box(at * Transform3D(Basis.IDENTITY, Vector3(-h.x * 0.45, 0.35, z * (h.z + 0.01))), Vector3(1.1, 1.1, 0.03), Color(0.95, 0.94, 0.9), Kind.PLAIN, at.origin.y - 2.0)
		small.box(at * Transform3D(Basis(Vector3.BACK, PI / 4.0), Vector3(-h.x * 0.45, 0.35, z * (h.z + 0.015))), Vector3(0.5, 0.5, 0.04), color, Kind.PLAIN, at.origin.y - 2.0)


func quay(center: Vector3, size: Vector3, top: float) -> void:
	var part := solid(center)
	part.block(size, Vector3(center.x, top - size.y / 2.0, center.z), Color(0.58, 0.57, 0.54), Kind.BRICK, Vector3.ZERO, top - 1.5, 1)
	part.block(size, Vector3(center.x, top - size.y / 2.0, center.z), Color(0.6, 0.59, 0.56), Kind.ROCK, Vector3.ZERO, top - 2.0, 62)
	part.block(Vector3(size.x, 0.06, 0.45), Vector3(center.x, top + 0.005, center.z + size.z / 2.0 - 0.3), Color(0.95, 0.72, 0.08), Kind.STRIPES, Vector3.ZERO, top - 2.0)
	for i in 9: # Poller und Reifen an der Kante
		var x := center.x - size.x / 2.0 + 4.0 + i * 7.6
		part.cone(0.2, 0.16, 0.3, Vector3(x, top, center.z + size.z / 2.0 - 0.75), IRON, Kind.METAL, 8)
		part.cone(0.3, 0.3, 0.1, Vector3(x, top + 0.3, center.z + size.z / 2.0 - 0.75), IRON, Kind.METAL, 8)
		part.cone(0.5, 0.5, 0.2, Vector3(x + 2.0, top - 0.7, center.z + size.z / 2.0), Color(0.1, 0.1, 0.11), Kind.PLAIN, 10, Vector3(PI / 2.0, 0, 0))


func ship(center: Vector3, length: float, wide: float, bottom: float, deck: float) -> void:
	var part := solid(center)
	var x := center.x
	var z := center.z
	var h := deck - bottom
	part.block(Vector3(length, h, wide), Vector3(x, bottom + h / 2.0, z), Color(0.16, 0.2, 0.27), Kind.METAL, Vector3.ZERO, -2.0, 1)
	part.block(Vector3(length, h, wide), Vector3(x, bottom + h / 2.0, z), Color(0.6, 0.42, 0.27), Kind.FLOOR, Vector3.ZERO, deck - 2.0, 62)
	for s: float in [-1.0, 1.0]:
		part.block(Vector3(length + 0.04, 1.3, 0.05), Vector3(x, -0.1, z + s * wide / 2.0), Color(0.66, 0.2, 0.15), Kind.METAL, Vector3.ZERO, -2.0)
		part.block(Vector3(length + 0.04, 0.22, 0.07), Vector3(x, deck - 0.45, z + s * wide / 2.0), Color(0.93, 0.92, 0.88), Kind.PLAIN, Vector3.ZERO, -2.0)
		part.block(Vector3(0.05, 1.3, wide + 0.04), Vector3(x + s * length / 2.0, -0.1, z), Color(0.66, 0.2, 0.15), Kind.METAL, Vector3.ZERO, -2.0)
		for i in 12:
			part.cone(0.24, 0.24, 0.06, Vector3(x - 13.0 + i * 2.3, deck - 1.1, z + s * wide / 2.0), GOLD.darkened(0.2), Kind.METAL, 10, Vector3(s * PI / 2.0, 0, 0), -3.0)
			part.cone(0.16, 0.16, 0.08, Vector3(x - 13.0 + i * 2.3, deck - 1.1, z + s * wide / 2.0), Color(0.5, 0.75, 0.85), Kind.PLAIN, 10, Vector3(s * PI / 2.0, 0, 0), -3.0)


func ship_bridge(at: Vector3, size: Vector3) -> void:
	var part := solid(at)
	part.block(size, at, Color(0.93, 0.92, 0.88), Kind.METAL)
	for i in 4:
		var side := i % 2 == 0
		var frame := Transform3D(Basis(Vector3.UP, i * PI / 2.0), at) * Transform3D(Basis.IDENTITY, Vector3(0, 0, (size.z if side else size.x) / 2.0))
		var long := size.x if side else size.z
		for k in 5:
			_on(part, frame, Vector2((k - 2) * long / 5.4, 0.75), Vector3(long / 6.6, 0.75, 0.04), Color(0.18, 0.32, 0.42), Kind.METAL)
		_on(part, frame, Vector2(0, -0.35), Vector3(long, 0.16, 0.05), Color(0.66, 0.2, 0.15), Kind.PLAIN)


func funnel(at: Vector3, size: Vector3) -> void:
	var part := solid(at)
	part.block(size, at, Color(0.7, 0.22, 0.16), Kind.METAL)
	part.block(Vector3(size.x + 0.05, 0.5, size.z + 0.05), at + Vector3(0, 0.3, 0), Color(0.93, 0.92, 0.88), Kind.PLAIN)
	part.block(Vector3(size.x + 0.05, 0.35, size.z + 0.05), at + Vector3(0, size.y / 2.0 - 0.15, 0), IRON, Kind.PLAIN)


func rail(at: Transform3D, size: Vector3) -> void:
	box(at, size, Color(0.88, 0.87, 0.82), Kind.METAL)
	solid(at.origin).box(at * Transform3D(Basis.IDENTITY, Vector3(0, size.y / 2.0, 0)), Vector3(size.x, 0.1, size.z + 0.1), Color(0.55, 0.36, 0.22), Kind.PLAIN)


## Kranhaken hoch über dem Schiff (Unterkante gut 4 m über Deck).
func hook(at: Vector3) -> void:
	var part := solid(at)
	for s: float in [-0.16, 0.16]:
		part.block(Vector3(0.04, 4.6, 0.04), at + Vector3(s, -2.3, 0), IRON, Kind.PLAIN)
	part.block(Vector3(0.6, 0.6, 0.35), at + Vector3(0, -4.8, 0), Color(0.96, 0.7, 0.1), Kind.STRIPES)
	for i in 6:
		var a := lerpf(-0.4, PI + 0.5, i / 5.0)
		part.block(Vector3(0.14, 0.34, 0.14), at + Vector3(cos(a) * 0.32, -5.45 - sin(a) * 0.32, 0), IRON, Kind.METAL, Vector3(0, 0, -a))


func crane_part(at: Transform3D, size: Vector3) -> void:
	box(at, size, Color(0.96, 0.7, 0.1), Kind.STRIPES if size.y > 10.0 else Kind.METAL)


# --- Wahrzeichen: je Ort ein Schild hoch über den Köpfen --------------------------------------------------------------------

## foot: worauf die beiden Stangen stehen; tall: so hoch über foot liegt die Unterkante der Tafel.
func landmark(id: String, foot: Vector3, tall: float, turn: float) -> void:
	var part := solid(foot)
	var frame := Transform3D(Basis(Vector3.UP, turn), foot)
	var name := BrPlaces.name_of(id)
	var tones: Dictionary = { "town": Color(0.62, 0.14, 0.16), "forest": Color(0.16, 0.34, 0.2), "mountain": Color(0.24, 0.3, 0.55), "lake": Color(0.05, 0.42, 0.55),
			"western": Color(0.5, 0.22, 0.1), "harbor": Color(0.16, 0.17, 0.2) }
	var tone: Color = tones[id] if tones.has(id) else BigScenery.SIGNS[id]
	var wide := 9.0
	for s: float in [-1.0, 1.0]:
		part.box(frame * Transform3D(Basis.IDENTITY, Vector3(s * 3.4, tall / 2.0, 0)), Vector3(0.14, tall, 0.14), IRON, Kind.METAL)
	var board := frame * Transform3D(Basis.IDENTITY, Vector3(0, tall + 0.9, 0))
	part.box(board, Vector3(wide, 1.8, 0.24), tone, Kind.PLAIN)
	_caster(foot).box(board, Vector3(wide - 0.1, 1.7, 0.16), Color.WHITE, Kind.PLAIN)
	for s: float in [-1.0, 1.0]:
		part.box(board * Transform3D(Basis.IDENTITY, Vector3(0, s * 0.94, 0)), Vector3(wide + 0.2, 0.12, 0.32), GOLD, Kind.METAL, foot.y - 5.0)
		part.box(board * Transform3D(Basis.IDENTITY, Vector3(s * (wide / 2.0 + 0.04), 0, 0)), Vector3(0.12, 1.9, 0.32), GOLD, Kind.METAL, foot.y - 5.0)
		for i in 16: # Glühbirnen
			part.box(board * Transform3D(Basis.IDENTITY, Vector3((i - 7.5) * wide / 16.4, s * 0.78, 0)), Vector3(0.13, 0.13, 0.34), LAMP, Kind.GLOW)
	for flip in 2:
		_signs.append([name, board * Transform3D(Basis(Vector3.UP, PI * flip), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.17)), Color(1.0, 0.95, 0.82), 0.95, 190.0, wide - 0.8])
	_emblem(part, id, board * Transform3D(Basis.IDENTITY, Vector3(0, 1.0, 0)))


func _emblem(part: Mesher.Part, id: String, at: Transform3D) -> void:
	var base := at.origin.y - 5.0
	var put := func(size: Vector3, pos: Vector3, color: Color, kind: int, turn := Vector3.ZERO) -> void:
		part.box(at * Transform3D(Basis.from_euler(turn), pos), size, color, kind, base)
	if BigScenery.SIGNS.has(id):
		BigScenery.emblem(id, put)
	match id:
		"town": # Münze
			var coin := Mesher.Part.new()
			_coin(coin, Vector3.ZERO, 1.5)
			part.stamp(coin, at * Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0)))
		"forest": # Sendemast ohne Empfang
			for s: float in [-1.0, 1.0]:
				put.call(Vector3(0.12, 4.0, 0.12), Vector3(s * 0.45, 1.95, 0), Color(0.8, 0.8, 0.78), Kind.METAL, Vector3(0, 0, s * 0.11))
			for i in 4:
				put.call(Vector3(0.95 - i * 0.2, 0.08, 0.08), Vector3(0, 0.5 + i * 0.85, 0), Color(0.8, 0.8, 0.78), Kind.METAL)
			put.call(Vector3(0.24, 0.24, 0.24), Vector3(0, 4.05, 0), Color(1.0, 0.2, 0.12), Kind.GLOW)
			for i in 4: # Balken, nur der erste ist voll
				put.call(Vector3(0.45, 0.6 + i * 0.5, 0.2), Vector3(1.6 + i * 0.62, 0.35 + i * 0.25, 0), Color(0.4, 0.95, 0.4) if i == 0 else Color(0.25, 0.29, 0.27), Kind.GLOW if i == 0 else Kind.PLAIN)
			for s: float in [-1.0, 1.0]:
				put.call(Vector3(0.3, 2.2, 0.25), Vector3(-2.3, 1.2, 0), Color(0.95, 0.2, 0.16), Kind.PLAIN, Vector3(0, 0, s * PI / 4.0))
		"mountain": # goldener Thron
			part.cone(0.5, 0.42, 0.75, at * Vector3(0, 0, 0.1), GOLD, Kind.METAL, 10, at.basis.get_euler(), base)
			part.cone(0.5, 1.0, 0.65, at * Vector3(0, 0.7, 0.25), GOLD, Kind.METAL, 12, at.basis.get_euler(), base)
			part.cone(1.08, 1.08, 0.14, at * Vector3(0, 1.35, 0.25), Color(1.0, 0.95, 0.8), Kind.PLAIN, 12, at.basis.get_euler(), base)
			part.cone(0.7, 0.7, 0.16, at * Vector3(0, 1.36, 0.25), Color(0.35, 0.7, 0.85), Kind.PLAIN, 12, at.basis.get_euler(), base)
			put.call(Vector3(1.7, 1.5, 0.6), Vector3(0, 2.1, -0.95), GOLD, Kind.METAL)
			put.call(Vector3(1.85, 0.16, 0.75), Vector3(0, 2.92, -0.95), GOLD.lightened(0.3), Kind.METAL)
			for i in 5: # Krone auf dem Spülkasten
				put.call(Vector3(0.2, 0.55, 0.12), Vector3((i - 2) * 0.36, 3.2, -0.95), GOLD, Kind.METAL, Vector3(0, 0, PI / 4.0))
		"lake": # Schwimmring
			for i in 16:
				var a := TAU * i / 16.0
				put.call(Vector3(0.75, 0.66, 0.66), Vector3(cos(a) * 1.35, 1.75 + sin(a) * 1.35, 0), Color(0.95, 0.25, 0.22) if i / 2 % 2 == 0 else Color(0.97, 0.97, 0.95), Kind.PLAIN, Vector3(0, 0, a + PI / 2.0))
			for i in 3: # Eiszapfen an der Tafel
				put.call(Vector3(0.3, 0.9, 0.2), Vector3(-3.4 + i * 3.4, -2.2, 0), Color(0.75, 0.93, 1.0), Kind.ICE, Vector3(0, 0, PI / 4.0 * 0.3))
		"western": # zwei Würfel, pleite
			for k in 2:
				var die := at * Transform3D(Basis.from_euler(Vector3(0.3 - k * 0.5, 0.6 + k, 0.35 - k * 0.8)), Vector3(-1.0 + k * 2.1, 1.25, 0))
				part.box(die, Vector3.ONE * 1.5, Color(0.93, 0.9, 0.84) if k == 0 else Color(0.8, 0.16, 0.14), Kind.PLAIN, base)
				for axis in 3:
					for s: float in [-1.0, 1.0]:
						var n := Vector3.ZERO
						n[axis] = s * 0.76
						var dot := Vector3.ONE * 0.32
						dot[axis] = 0.04
						part.box(die * Transform3D(Basis.IDENTITY, n), dot, Color(0.12, 0.1, 0.1) if k == 0 else Color(0.96, 0.94, 0.9), Kind.PLAIN, base)
		"harbor": # Achtung, Baustelle
			for flip: float in [-1.0, 1.0]:
				var z := 0.12 * flip
				var tip := [at * Vector3(0, 3.3, z), at * Vector3(-1.95 * flip, 0.05, z), at * Vector3(1.95 * flip, 0.05, z)]
				part.tri_out(tip[0], tip[1], tip[2], at * Vector3(0, 1.0, -z), Color(0.9, 0.16, 0.1), Kind.PLAIN, base)
				var inner := [at * Vector3(0, 2.6, z * 1.1), at * Vector3(-1.3 * flip, 0.42, z * 1.1), at * Vector3(1.3 * flip, 0.42, z * 1.1)]
				part.tri_out(inner[0], inner[1], inner[2], at * Vector3(0, 1.0, -z), Color(0.98, 0.95, 0.88), Kind.PLAIN, base)
			put.call(Vector3(0.26, 0.95, 0.3), Vector3(0, 1.42, 0), IRON, Kind.PLAIN)
			put.call(Vector3(0.28, 0.26, 0.3), Vector3(0, 0.7, 0), IRON, Kind.PLAIN)


func _label(sign: Array) -> void:
	var label := Label3D.new()
	label.text = Loc.t(sign[0]).to_upper()
	label.font = PartyTheme.TitleFont
	label.font_size = 96
	label.outline_size = 0
	var size: float = sign[3]
	label.pixel_size = size / 96.0
	if sign.size() > 5: # so breit ist die Tafel
		var wide := PartyTheme.TitleFont.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x * label.pixel_size
		label.pixel_size *= minf(1.0, float(sign[5]) / maxf(wide, 0.1))
	label.modulate = sign[2]
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.transform = sign[1]
	label.visibility_range_end = sign[4]
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_parent.add_child(label)


# --- Ringsum, unerreichbar -------------------------------------------------------------------------------------------------------

func _backdrop() -> void:
	var part := Mesher.Part.new()
	var own := RandomNumberGenerator.new()
	own.seed = 9
	var middle := Vector3(_map.center.x, 0, _map.center.y)
	var more: float = _map.half - 128.0 # große Insel: alles weiter draußen
	for i in 17: # Felsen und kleine Inseln im Meer
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 17.0 + own.randf() * 0.25)
		var far := own.randf_range(190.0, 380.0)
		var size := far * own.randf_range(0.03, 0.09)
		var green := i % 3 == 0
		var rock_at := middle + way * (far + more * 1.5)
		part.rock(Vector3(size * 1.6, size * (0.45 if green else 0.9), size * 1.3), rock_at + Vector3(0, -1.0, 0), Color(0.5, 0.44, 0.4, Mesher.CAP_MOSS if green else 1.0), Kind.ROCK, own, 0.22, 9, 5, -4.0)
		if green:
			for k in 6:
				var spot := rock_at + Vector3(own.randf_range(-0.8, 0.8) * size, size * 0.3, own.randf_range(-0.7, 0.7) * size)
				part.cone(size * 0.12, 0.0, size * 0.5, spot, Color(0.16, 0.36, 0.2), Kind.LEAF, 6)
	# Leuchtturm im Nordwesten
	var foot := middle + Vector3(-152 - more, -0.7, -150 - more)
	part.rock(Vector3(13, 5, 11), foot, Color(0.5, 0.46, 0.43, Mesher.CAP_MOSS), Kind.ROCK, own, 0.18, 10, 5, -4.0)
	for i in 5:
		part.cone(2.6 - i * 0.28, 2.32 - i * 0.28, 3.6, foot + Vector3(0, 4.4 + i * 3.6, 0), Color(0.86, 0.2, 0.17) if i % 2 == 0 else Color(0.95, 0.94, 0.9), Kind.PLASTER, 12, Vector3.ZERO, -4.0)
	part.cone(2.0, 2.0, 0.35, foot + Vector3(0, 22.4, 0), IRON, Kind.METAL, 12)
	part.cone(0.95, 0.95, 1.7, foot + Vector3(0, 22.7, 0), LAMP, Kind.GLOW, 10)
	part.cone(1.5, 0.0, 1.3, foot + Vector3(0, 24.4, 0), Color(0.86, 0.2, 0.17), Kind.PLAIN, 10)
	for i in 5: # Segelboote
		var way := Vector3.RIGHT.rotated(Vector3.UP, 0.7 + i * 1.23)
		var at := middle + way * (185.0 + i * 13.0 + more * 1.5) + Vector3(0, -0.6, 0)
		var turn := own.randf() * TAU
		var spot := Transform3D(Basis(Vector3.UP, turn), at)
		part.box(spot * Transform3D(Basis.IDENTITY, Vector3(0, 0.4, 0)), Vector3(7, 1.2, 2.2), Color(0.95, 0.94, 0.9), Kind.PLAIN)
		part.box(spot * Transform3D(Basis.IDENTITY, Vector3(0, 5.5, 0)), Vector3(0.18, 10, 0.18), BEAM, Kind.PLAIN)
		for flip: float in [-1.0, 1.0]:
			part.tri_out(spot * Vector3(0.3, 1.6, 0.03 * flip), spot * Vector3(0.3, 10, 0.03 * flip), spot * Vector3(4.4, 1.6, 0.03 * flip), spot * Vector3(1, 3, -flip), [Color(0.95, 0.4, 0.3), Color(0.98, 0.96, 0.9), Color(0.3, 0.6, 0.85)][i % 3], Kind.PLAIN, -9.0)
			part.tri_out(spot * Vector3(-0.3, 1.9, 0.03 * flip), spot * Vector3(-0.3, 8.6, 0.03 * flip), spot * Vector3(-3.0, 1.9, 0.03 * flip), spot * Vector3(-1, 3, -flip), Color(0.98, 0.96, 0.9), Kind.PLAIN, -9.0)
	_parent.add_child(part.node(false))
	_count(part)
