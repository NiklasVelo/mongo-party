extends RefCounted
## Insel für das Battle Royale: 256 x 256 m, begehbar ±EDGE (gut die 9-fache Fläche der
## Scharfschützen-Karte). -Z ist Norden, +X Osten.
##   Mitte Kleinstadt · Nordwest Wald · Nordost Schnee · Südwest Wüste · Südost Hafen
## Ab 5 Spielern gilt stattdessen br_map_big.gd: diese Insel als Südosten einer doppelt so langen und breiten.
## Alles entsteht aus fester Saat, also auf Server und Clients gleich (checksum() prüft das).
##
## Hier steht, was wo steht und was fest ist; wie es aussieht, macht br_scenery.gd. Beides ist getrennt: Jeder feste Kasten entsteht
## in _box, das Bild dazu ist ein look (Transform3D, Größe), der genau diesen Kasten füllt. Vergleich zweier Fassungen der
## Kollision: tools/royale_kollision.gd. Formen je Kachel (TILE m) in einem StaticBody3D (Ebene 1); der dedizierte Server baut
## nur die Kollision (visual = false).

const BrScenery := preload("res://minigames/battle_royale/br_scenery.gd")
const Mesher := preload("res://minigames/battle_royale/br_mesher.gd")
const MetroLine := preload("res://minigames/battle_royale/br_metro_line.gd")
const Rules := preload("res://minigames/battle_royale/br_rules.gd")
const GroundShader := preload("res://minigames/battle_royale/br_ground.gdshader")
const SeaShader := preload("res://minigames/battle_royale/br_sea.gdshader")

const HALF := 128.0
## Unsichtbare Wand: weiter kommt niemand.
const EDGE := 127.0
const STEP := 2.0
const CELLS := 128
const TILE := 64.0
const SEED := 1939
const SEA_Y := -0.7
const SEABED := -1.6
const WALL_H := 3.0
const WALL_T := 0.3
## Deckenloch über einer Rampe: Breite, Länge und Abstand von der Nordkante des Hauses
const HOLE_W := 1.7
const HOLE_D := 4.6
const HOLE_FROM := 1.0

enum Biome { TOWN, FOREST, SNOW, DESERT, HARBOR }

const GRASS := Color(0.4, 0.56, 0.3)
const FOREST_FLOOR := Color(0.26, 0.42, 0.22)
const SNOW := Color(0.9, 0.93, 0.97)
const SAND := Color(0.84, 0.7, 0.45)
const BEACH := Color(0.8, 0.74, 0.55)
const PATH := Color(0.55, 0.45, 0.32)
const COBBLE := Color(0.55, 0.54, 0.53)
const ROCK := Color(0.5, 0.49, 0.48)
const RED_ROCK := Color(0.66, 0.4, 0.26)
const WATER := Color(0.2, 0.45, 0.65)
const CONCRETE := Color(0.6, 0.6, 0.58)
const WOOD := Color(0.45, 0.32, 0.2)
const LIGHT_WOOD := Color(0.62, 0.45, 0.28)
const CRATE := Color(0.62, 0.43, 0.22)
const RUST := Color(0.62, 0.28, 0.18)
const CONTAINERS: Array[Color] = [
	Color(0.65, 0.25, 0.2), Color(0.2, 0.36, 0.58), Color(0.25, 0.5, 0.32), Color(0.8, 0.6, 0.2),
]

## Häuser: [Mitte x/z, Breite (x), Tiefe (z), Tür "n"/"s"/"w"/"o", Wandfarbe, Dachfarbe, Dach]
## Dach: "giebel", "flach" oder mehrere Stockwerke mit Rampen und begehbarem Dach (FLOORS)
const FLOORS := { "stock": 2, "block": 4 }
const HOUSES: Array = [
	# Kleinstadt rund um den Marktplatz
	[Vector2(-15, -15), 9.0, 8.0, "s", Color(0.85, 0.74, 0.56), Color(0.6, 0.28, 0.22), "giebel"],
	[Vector2(15, -15), 10.0, 9.0, "w", Color(0.7, 0.5, 0.42), Color(0.4, 0.38, 0.38), "stock"],
	[Vector2(-15, 14), 9.0, 8.0, "n", Color(0.78, 0.8, 0.7), Color(0.6, 0.28, 0.22), "giebel"],
	[Vector2(15, 15), 8.0, 9.0, "w", Color(0.88, 0.82, 0.7), Color(0.35, 0.36, 0.42), "giebel"],
	[Vector2(-29, -10), 8.0, 8.0, "o", Color(0.68, 0.75, 0.8), Color(0.55, 0.3, 0.25), "giebel"],
	[Vector2(-29, 12), 10.0, 9.0, "o", Color(0.8, 0.66, 0.5), Color(0.42, 0.4, 0.4), "stock"],
	[Vector2(30, -11), 8.0, 8.0, "w", Color(0.85, 0.7, 0.62), Color(0.6, 0.28, 0.22), "giebel"],
	[Vector2(30, 11), 9.0, 9.0, "w", Color(0.75, 0.72, 0.64), Color(0.42, 0.4, 0.4), "stock"],
	[Vector2(-11, -31), 9.0, 7.0, "s", Color(0.86, 0.8, 0.64), Color(0.35, 0.36, 0.42), "giebel"],
	[Vector2(13, -30), 8.0, 7.0, "s", Color(0.72, 0.62, 0.52), Color(0.6, 0.28, 0.22), "giebel"],
	# Kirche (der Turm kommt in _build_town dazu)
	[Vector2(-13, 34), 9.0, 14.0, "n", Color(0.9, 0.88, 0.82), Color(0.35, 0.33, 0.36), "giebel"],
	# Wald: Hütten und Sägewerk
	[Vector2(-72, -58), 6.0, 6.0, "s", WOOD, Color(0.32, 0.24, 0.17), "giebel"],
	[Vector2(-96, -88), 7.0, 6.0, "o", WOOD, Color(0.3, 0.3, 0.22), "giebel"],
	[Vector2(-48, -96), 6.0, 7.0, "w", WOOD, Color(0.32, 0.24, 0.17), "giebel"],
	[Vector2(-102, -42), 6.0, 6.0, "o", WOOD, Color(0.3, 0.3, 0.22), "giebel"],
	[Vector2(-58, -28), 14.0, 9.0, "s", LIGHT_WOOD, Color(0.4, 0.28, 0.2), "giebel"],
	# Schnee: Skihütte auf dem Berg und Hütten
	[Vector2(74, -70), 9.0, 8.0, "s", LIGHT_WOOD, SNOW, "giebel"],
	[Vector2(46, -46), 7.0, 7.0, "w", WOOD, SNOW, "giebel"],
	[Vector2(104, -42), 7.0, 6.0, "w", WOOD, SNOW, "giebel"],
	[Vector2(102, -104), 7.0, 7.0, "s", WOOD, SNOW, "giebel"],
	# Wüste: Westerndorf an einer Straße
	[Vector2(-86, 64), 11.0, 9.0, "s", Color(0.6, 0.42, 0.28), Color(0.45, 0.32, 0.22), "stock"],
	[Vector2(-70, 64), 8.0, 8.0, "s", Color(0.7, 0.52, 0.36), Color(0.5, 0.38, 0.28), "flach"],
	[Vector2(-86, 84), 8.0, 8.0, "n", Color(0.75, 0.6, 0.42), Color(0.5, 0.38, 0.28), "flach"],
	[Vector2(-70, 84), 9.0, 8.0, "n", Color(0.8, 0.66, 0.48), Color(0.5, 0.38, 0.28), "flach"],
	[Vector2(-40, 100), 7.0, 7.0, "o", Color(0.82, 0.66, 0.46), Color(0.6, 0.45, 0.3), "flach"],
	# Hafen: Lagerhalle, Büro, Bootshaus
	[Vector2(52, 58), 16.0, 10.0, "s", Color(0.5, 0.54, 0.58), Color(0.35, 0.38, 0.42), "giebel"],
	[Vector2(84, 54), 9.0, 8.0, "s", Color(0.72, 0.74, 0.74), Color(0.4, 0.42, 0.45), "stock"],
	[Vector2(108, 74), 8.0, 8.0, "w", Color(0.4, 0.5, 0.6), Color(0.6, 0.28, 0.22), "giebel"],
]

## Eingeebnete Flächen: [Mitte x/z, Radius innen, Radius außen, Höhe]
const PADS: Array = [
	[Vector2(0, 2), 40.0, 58.0, 2.0],     # Stadt
	[Vector2(-76, 75), 24.0, 36.0, 2.2],  # Westerndorf
	[Vector2(80, 76), 38.0, 52.0, 1.2],   # Hafen
	[Vector2(26, -104), 14.0, 36.0, 1.6], # Eissee
]
const LAKE := Vector2(26, -104)
const MOUNTAIN := Vector2(74, -70)
const MOUNTAIN_H := 16.0
## Hügelrücken als Sichtschutz neben den langen Wegen zwischen den Gebieten: [von, bis, Höhe]
const RIDGES: Array = [
	[Vector2(-114, 11), Vector2(-66, 11), 5.0], # Wald / Wüste
	[Vector2(-14, -114), Vector2(-14, -62), 5.0], # Wald / Schnee
	[Vector2(-12, 66), Vector2(-12, 112), 5.0], # Wüste / Hafen
	[Vector2(64, 13), Vector2(114, 13), 5.0], # Schnee / Hafen
]
const RIDGE_W := 10.0
## Hohe Deckung auf den langen Sichtlinien [x, z]: Fels, Hecke oder Container, je nach Gebiet.
## Nach Messung ausgesucht (tools/battle_royale_sicht.gd): Stellen, die am meisten verdecken.
const COVER: Array = [
	[-90, 46], [-86, 38], [-78, -94], [-74, 22], [-70, -42], [-70, -10], [-62, 18], [-62, 30], [-54, -42],
	[-54, -18], [-54, 38], [-50, 14], [-46, -34], [-42, -58], [-42, -50], [-42, 62], [-38, -14], [-38, 42],
	[-30, 54], [-26, -62], [-22, 30], [-14, -98], [-14, -82], [-14, -74], [-14, -42], [-14, 50], [-10, 58],
	[10, -66], [10, -54], [10, 54], [10, 66], [10, 86], [14, 30], [14, 42], [18, -54], [18, 82],
	[18, 94], [22, 62], [30, 34], [30, 78], [34, -46], [34, 22], [38, -34], [38, 42], [42, -54],
	[46, -78], [46, -26], [46, 22], [50, -14], [54, -78], [54, -42], [58, -94], [58, 10], [58, 42],
	[62, -86], [62, -50], [62, -42], [62, -10], [62, 34], [63, -64], [70, -58], [70, 14], [78, -58],
	[86, -54], [86, -46], [86, 14], [94, 14], [102, 58], [110, 46],
]
const COVER_H := 4.5
## Wahrzeichen: [Ort (br_places.gd), Mitte x/z, Höhe des Standplatzes über dem Boden, Höhe der Tafel darüber, Drehung]
const SIGNS: Array = [
	["town", Vector2(15, -15), 6.4, 3.4, 0.0], ["forest", Vector2(-58, -28), 5.8, 2.6, 0.0], ["mountain", Vector2(74, -70), 5.5, 2.6, 0.0],
	["lake", Vector2(26, -119), 0.0, 4.6, 0.0], ["western", Vector2(-86, 64), 6.4, 3.4, 0.0], ["harbor", Vector2(97, 88), 12.8, 2.2, 0.0],
]

## Kai und Schiff (Hafen)
const QUAY := Rect2(42, 98, 70, 10)

## Häuser nach dem Bauen: [Mitte (Vector3, Bodenhöhe), Breite, Tiefe, Stockwerke] – Plätze für
## Kisten und Fundstellen (Schritt 2).
var house_spots: Array = []
## Eingänge der U-Bahn: [Treppe (br_metro_line.gd, stairs()), Höhe des Bodens davor]. Dort hat das Gelände ein Loch (is_hole).
var entrances: Array = []
## Messwerte des Aufbaus
var stats := { "ms": 0, "shapes": 0, "bodies": 0, "meshes": 0, "triangles": 0, "windows": 0 }

## Nur mit Bild: Boden (Zone einzeichnen) und Höhen der Insel für die anderen Shader
var ground_material: ShaderMaterial
var heights_texture: ImageTexture

## Mitte und halbe Kantenlänge dieser Insel, Felder des Geländes je Seite (STEP m). Nur die große Insel ändert das.
var center := Vector2.ZERO
var half := HALF
var cells := CELLS
var houses: Array = HOUSES
var signs: Array = SIGNS
## Hier liegt Beute im Freien, und so viele Kisten und Fundstellen sind es (br_loot.gd)
var loot_area := Rect2(-108, -108, 216, 208)
var chest_count := Rules.CHESTS
var ground_count := Rules.GROUND_SPOTS
## Feste Plätze für Kisten außerhalb der Häuser (Türme, Burg …)
var more_chests: Array[Vector3] = []

var _visual := true
var _parent: Node3D
var _noise := FastNoiseLite.new()
var _rough := FastNoiseLite.new()
var _heights := PackedFloat32Array()
var _house_pads: Array = []
var _holes: Array[Rect2] = []
var _bodies: Dictionary = {}   # Vector2i -> StaticBody3D
var _scenery: BrScenery # nur mit Bild
var _taken := PackedByteArray() # je Quadratmeter: steht dort etwas? (nur für den Bewuchs)
var _footprints: Array[Rect2] = []
var _hash := 0


# --- Öffentlich ---------------------------------------------------------------------

func is_big() -> bool:
	return false


## Die ganze Insel (x/z), samt Strand und Wasser am Rand.
func area() -> Rect2:
	return Rect2(center - Vector2(half, half), Vector2(half, half) * 2.0)


## Diesseits der unsichtbaren Wände?
func has_room(x: float, z: float) -> bool:
	return absf(x - center.x) <= half - HALF + EDGE and absf(z - center.y) <= half - HALF + EDGE


func build(parent: Node3D, visual: bool) -> void:
	var started := Time.get_ticks_msec()
	_visual = visual
	_parent = Node3D.new() # erst am Ende einhängen: so entstehen die Körper in einem Rutsch
	_noise.seed = SEED
	_noise.frequency = 0.012
	_noise.fractal_octaves = 2
	_rough.seed = SEED + 1
	_rough.frequency = 0.035
	_rough.fractal_octaves = 2
	for house: Array in houses:
		var c: Vector2 = house[0]
		var r := Vector2(house[1], house[2]).length() / 2.0
		# Höhe: Mittel des Geländes ringsum (auf Kuppen und Hängen keine steilen Kanten)
		var level := 0.0
		for i in 8:
			var q := c + Vector2.from_angle(TAU * i / 8.0) * (r + 4.0)
			level += _base_height(q.x, q.y) / 8.0
		_house_pads.append([c, r + 1.5, r + 13.0, level])
	_level_entrances()
	_build_terrain()
	if _visual:
		_scenery = BrScenery.new(self, _parent)
		_build_ground()
	_build_border()
	for house: Array in houses:
		_build_house(house)
	_build_town()
	_build_forest()
	_build_snow()
	_build_desert()
	_build_harbor()
	_build_more()
	_scatter()
	_build_cover()
	for entry: Array in entrances:
		_footprints.append(MetroLine.entrance(entry[0]))
	for tile: Vector2i in _bodies:
		_parent.add_child(_bodies[tile])
	stats["bodies"] = _bodies.size()
	if _visual:
		_build_sea()
		_place_signs()
		_mark_taken()
		_scenery.commit()
		stats["meshes"] += _scenery.meshes
		stats["triangles"] += _scenery.triangles
		_scenery = null # die beiden kennen sich gegenseitig, sonst bliebe die Karte ewig im Speicher
	parent.add_child(_parent)
	stats["ms"] = Time.get_ticks_msec() - started


## Muss auf allen Rechnern gleich sein.
func checksum() -> int:
	return _hash


## Bodenhöhe des Geländes (ohne Häuser), genau wie das Dreiecksnetz.
func ground_y(x: float, z: float) -> float:
	var gx := clampf((x - center.x + half) / STEP, 0.0, cells - 0.001)
	var gz := clampf((z - center.y + half) / STEP, 0.0, cells - 0.001)
	var ix := int(gx)
	var iz := int(gz)
	var fx := gx - ix
	var fz := gz - iz
	var a := _h(ix, iz)
	var b := _h(ix + 1, iz)
	var c := _h(ix, iz + 1)
	var d := _h(ix + 1, iz + 1)
	if fx + fz <= 1.0:
		return a + fx * (b - a) + fz * (c - a)
	return d + (1.0 - fx) * (c - d) + (1.0 - fz) * (b - d)


## Grundrisse von allem, was auf der Insel steht (x/z).
func footprints() -> Array[Rect2]:
	return _footprints


## Steht hier nichts (Haus, Baum, Fels, Kiste ...) und ist es Land?
func is_free(x: float, z: float, margin := 0.5) -> bool:
	if ground_y(x, z) < 0.5:
		return false
	for rect in _footprints:
		if rect.grow(margin).has_point(Vector2(x, z)):
			return false
	return true


func biome_at(x: float, z: float) -> Biome:
	if Vector2(x, z - 2.0).length() < 48.0 + _rough.get_noise_2d(x, z) * 6.0:
		return Biome.TOWN
	var bx := x + _rough.get_noise_2d(z, 50.0) * 10.0
	var bz := z + _rough.get_noise_2d(x, -50.0) * 10.0
	if bz < 0.0:
		return Biome.FOREST if bx < 0.0 else Biome.SNOW
	return Biome.DESERT if bx < 0.0 else Biome.HARBOR


## Wie ein Haus an dieser Stelle aussieht (Rahmen, Läden, Schilder): eines der fünf Gebiete.
func house_look(x: float, z: float) -> Biome:
	return biome_at(x, z)


## Farbe des Bodens (auch für die Minikarte).
func ground_color(x: float, z: float, y: float) -> Color:
	if y < -0.35:
		return BEACH.darkened(0.15)
	if y < 0.45:
		return BEACH
	var c := Vector2(x, z)
	if c.distance_to(Vector2.ZERO) < 10.0:
		return COBBLE
	var axis := minf(absf(x + sin(z * 0.06) * 2.0), absf(z + sin(x * 0.06) * 2.0))
	if axis < 2.4 and c.length() < 112.0:
		return PATH
	match biome_at(x, z):
		Biome.FOREST:
			return FOREST_FLOOR
		Biome.SNOW:
			# Schnee bleibt an steilen Stellen nicht liegen
			var slope := absf(_base_height(x + 1.5, z) - _base_height(x - 1.5, z)) \
					+ absf(_base_height(x, z + 1.5) - _base_height(x, z - 1.5))
			return ROCK if slope > 2.1 else SNOW
		Biome.DESERT:
			return SAND
		Biome.HARBOR:
			return CONCRETE if Rect2(42, 48, 70, 60).has_point(c) else GRASS
	return GRASS


## Karte als Bild für die Minikarte (nur Anzeige).
func make_image(size: int) -> Image:
	var image := Image.create_empty(size, size, false, Image.FORMAT_RGB8)
	for py in size:
		for px in size:
			var x := (px + 0.5) / size * half * 2.0 - half + center.x
			var z := (py + 0.5) / size * half * 2.0 - half + center.y
			var y := ground_y(x, z)
			image.set_pixel(px, py, WATER if y < SEA_Y else ground_color(x, z, y))
	var scale := size / (half * 2.0)
	for house: Array in houses:
		var reach := Vector2(house[1], house[2]) / 2.0
		var from: Vector2 = (house[0] - reach - area().position) * scale
		image.fill_rect(Rect2i(Vector2i(from), Vector2i(reach * 2.0 * scale)), house[5])
	return image


# --- Gelände --------------------------------------------------------------------------

func _h(ix: int, iz: int) -> float:
	return _heights[iz * (cells + 1) + ix]


## Landschaft ohne Küste und ohne Haus-Plätze.
func _inland(x: float, z: float) -> float:
	var h := 2.4 + _noise.get_noise_2d(x, z) * 2.2
	var p := Vector2(x, z)
	# Wald hügelig, Wüste mit Dünen, Schnee mit Berg
	h += smoothstep(0.0, 60.0, -x) * smoothstep(0.0, 60.0, -z) * (_rough.get_noise_2d(x, z) * 3.5 + 1.0)
	h += smoothstep(10.0, 50.0, -x) * smoothstep(10.0, 50.0, z) * sin(x * 0.09 + z * 0.05 + _noise.get_noise_2d(x, z) * 3.0) * 1.1
	h += MOUNTAIN_H * exp(-p.distance_squared_to(MOUNTAIN) / (34.0 * 34.0))
	for ridge: Array in RIDGES:
		var near := Geometry2D.get_closest_point_to_segment(p, ridge[0], ridge[1])
		h += ridge[2] * (1.0 - smoothstep(0.0, RIDGE_W, p.distance_to(near)))
	for pad: Array in PADS:
		var k := 1.0 - smoothstep(pad[1], pad[2], p.distance_to(pad[0]))
		h = lerpf(h, pad[3], k)
	return h


## Landschaft ohne Haus-Plätze.
func _base_height(x: float, z: float) -> float:
	var h := _inland(x, z)
	# Küste: am Rand fällt das Land zum flachen Meer ab, im Südosten schon vor dem Hafen
	var south := lerpf(125.0, 106.0, smoothstep(8.0, 36.0, x))
	var coast := minf(minf(125.0 - absf(x), 125.0 + z), south - z) + _rough.get_noise_2d(x, z) * 2.0
	return lerpf(SEABED, h, smoothstep(0.0, 10.0, coast))


func _height(x: float, z: float) -> float:
	var h := _base_height(x, z)
	for pad: Array in _house_pads:
		var d := Vector2(x, z).distance_to(pad[0])
		if d < pad[2]:
			h = lerpf(h, pad[3], 1.0 - smoothstep(pad[1], pad[2], d))
	return h


## Rund um jeden Eingang der U-Bahn eben, damit die oberste Stufe bündig ist.
func _level_entrances() -> void:
	var pads: Array = []
	for stair: Array in MetroLine.stairs(is_big()):
		var spot := MetroLine.entrance(stair)
		var level := 0.0
		for i in 9:
			var q := spot.position + spot.size * Vector2(i % 3, i / 3) / 2.0
			level += _height(q.x, q.y) / 9.0
		level = snappedf(level, 0.1)
		entrances.append([stair, level])
		_holes.append(MetroLine.hole(stair))
		pads.append([spot.get_center(), 7.4, 15.0, level])
	_house_pads.append_array(pads)


## Fehlt das Gelände hier (Treppe zur U-Bahn)?
func is_hole(x: float, z: float) -> bool:
	return _holes.any(func(hole: Rect2) -> bool: return hole.has_point(Vector2(x, z)))


func _build_terrain() -> void:
	var origin := area().position
	_heights.resize((cells + 1) * (cells + 1))
	for iz in cells + 1:
		for ix in cells + 1:
			# gerundet, damit winzige Rechenunterschiede nichts ausmachen
			var h := snappedf(_height(ix * STEP + origin.x, iz * STEP + origin.y), 0.01)
			_heights[iz * (cells + 1) + ix] = h
			_hash = hash([_hash, roundi(h * 100.0)])
	var faces := PackedVector3Array()
	for iz in cells:
		for ix in cells:
			var x := ix * STEP + origin.x
			var z := iz * STEP + origin.y
			if is_hole(x + STEP / 2.0, z + STEP / 2.0):
				continue
			var a := Vector3(x, _h(ix, iz), z)
			var b := Vector3(x + STEP, _h(ix + 1, iz), z)
			var c := Vector3(x, _h(ix, iz + 1), z + STEP)
			var d := Vector3(x + STEP, _h(ix + 1, iz + 1), z + STEP)
			for v: Vector3 in [a, b, c, b, d, c]:
				faces.append(v)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var body := _new_body()
	_add_shape(body, shape, Transform3D.IDENTITY)
	_parent.add_child(body)


## Unsichtbare Wände bis über die Flughöhe und ein Auffangboden unter der Karte und der U-Bahn.
func _build_border() -> void:
	var body := _new_body()
	var more := half - HALF
	var middle := Vector3(center.x, 0, center.y)
	for s: float in [-1.0, 1.0]:
		var wall := BoxShape3D.new()
		wall.size = Vector3(20, 240, 320 + more * 2.0)
		_add_shape(body, wall, Transform3D(Basis.IDENTITY, middle + Vector3(s * (EDGE + more + 10.0), 100, 0)))
		_add_shape(body, wall, Transform3D(Basis(Vector3.UP, PI / 2.0), middle + Vector3(0, 100, s * (EDGE + more + 10.0))))
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(340 + more * 2.0, 20, 340 + more * 2.0)
	_add_shape(body, floor_shape, Transform3D(Basis.IDENTITY, middle + Vector3(0, SEABED - 21.0, 0)))
	_parent.add_child(body)


## Sichtbarer Boden: dieselben Höhen wie die Kollision, weiche Normalen, je Ecke das Gebiet (br_ground.gdshader malt den Rest).
func _build_ground() -> void:
	var line := cells + 1
	var origin := area().position
	var image := Image.create_from_data(line, line, false, Image.FORMAT_RF, _heights.to_byte_array())
	image.convert(Image.FORMAT_RH)
	heights_texture = ImageTexture.create_from_image(image)
	ground_material = ShaderMaterial.new()
	ground_material.shader = GroundShader
	ground_material.set_shader_parameter(&"noise_tex", Mesher.noise())
	var tones := PackedColorArray()
	tones.resize(line * line)
	for iz in line:
		for ix in line:
			var tone := Color(0, 0, 0, 0)
			match biome_at(ix * STEP + origin.x, iz * STEP + origin.y):
				Biome.FOREST:
					tone.r = 1.0
				Biome.SNOW:
					tone.g = 1.0
				Biome.DESERT:
					tone.b = 1.0
			tones[iz * line + ix] = tone
	for pad: Array in _house_pads.slice(0, houses.size()): # Höfe
		var c: Vector2 = pad[0]
		var r: float = pad[1]
		for iz in range(floori((c.y - r - 3.0 - origin.y) / STEP), ceili((c.y + r + 3.0 - origin.y) / STEP) + 1):
			for ix in range(floori((c.x - r - 3.0 - origin.x) / STEP), ceili((c.x + r + 3.0 - origin.x) / STEP) + 1):
				if ix >= 0 and iz >= 0 and ix < line and iz < line:
					var d := Vector2(ix * STEP + origin.x, iz * STEP + origin.y).distance_to(c)
					tones[iz * line + ix].a = maxf(tones[iz * line + ix].a, 1.0 - smoothstep(r - 1.0, r + 2.5, d))
	var per := int(TILE / STEP)
	var indices := PackedInt32Array()
	for z in per:
		for x in per:
			var i := z * (per + 1) + x
			for k: int in [i, i + 1, i + per + 1, i + 1, i + per + 2, i + per + 1]:
				indices.append(k)
	for tz in cells / per:
		for tx in cells / per:
			var verts := PackedVector3Array()
			var normals := PackedVector3Array()
			var colors := PackedColorArray()
			for z in per + 1:
				for x in per + 1:
					var ix := tx * per + x
					var iz := tz * per + z
					verts.append(Vector3(ix * STEP + origin.x, _h(ix, iz), iz * STEP + origin.y))
					normals.append(Vector3(_h(maxi(ix - 1, 0), iz) - _h(mini(ix + 1, cells), iz), STEP * 2.0,
							_h(ix, maxi(iz - 1, 0)) - _h(ix, mini(iz + 1, cells))).normalized())
					colors.append(tones[iz * line + ix])
			var used := indices
			var tile := Rect2(tx * TILE + origin.x, tz * TILE + origin.y, TILE, TILE)
			if _holes.any(func(hole: Rect2) -> bool: return hole.intersects(tile)):
				used = PackedInt32Array()
				for i in range(0, indices.size(), 6):
					var corner := verts[indices[i]]
					if not is_hole(corner.x + STEP / 2.0, corner.z + STEP / 2.0):
						used.append_array(indices.slice(i, i + 6))
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_COLOR] = colors
			arrays[Mesh.ARRAY_INDEX] = used
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, _paint(arrays, tx * per, tz * per, per))
			var node := MeshInstance3D.new()
			node.mesh = mesh
			node.material_override = ground_material
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_parent.add_child(node)
			stats["meshes"] += 1
			stats["triangles"] += used.size() / 3


## Weitere Angaben je Ecke für den Boden der großen Insel; liefert die Format-Bits dazu.
func _paint(_arrays: Array, _from_x: int, _from_z: int, _per: int) -> int:
	return 0


func _build_sea() -> void:
	var sea := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (1800.0 + (half - HALF) * 4.0)
	sea.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = SeaShader
	mat.set_shader_parameter(&"noise_tex", Mesher.noise())
	mat.set_shader_parameter(&"heights", heights_texture)
	mat.set_shader_parameter(&"level", SEA_Y)
	fit_shader(mat)
	sea.material_override = mat
	sea.position = Vector3(center.x, SEA_Y, center.y)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_parent.add_child(sea)


## Den Shadern von Meer und Zone sagen, wo die Höhenkarte liegt.
func fit_shader(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter(&"half_size", half)
	mat.set_shader_parameter(&"middle", center)
	mat.set_shader_parameter(&"cells", float(cells))


## Wahrzeichen über den Orten: Tafeln auf Stangen, auf einem Dach, dem Kran oder am Ufer des Sees.
func _place_signs() -> void:
	for spot: Array in signs:
		var at: Vector2 = spot[1]
		var y := ground_y(at.x, at.y)
		_scenery.landmark(spot[0], Vector3(at.x, y + float(spot[2]), at.y), spot[3], spot[4])
	var y := ground_y(0, 0)
	for chain: Array in [[Vector3(-9.7, 5.5, -15), Vector3(9.6, 6.9, -11)], [Vector3(9.6, 6.9, -10.8), Vector3(-9.7, 5.7, 14)],
			[Vector3(-9.7, 5.5, -15), Vector3(-9.7, 5.5, 14)], [Vector3(9.6, 6.9, -10.6), Vector3(15, 5.5, 9.6)]]:
		_scenery.pennants(chain[0] + Vector3.UP * y, chain[1] + Vector3.UP * y)


## Welche Quadratmeter belegt sind (Bewuchs soll nicht in Häusern und Felsen stehen).
func _mark_taken() -> void:
	var side := int(half * 2.0)
	var origin := area().position
	_taken.resize(side * side)
	for rect in _footprints:
		var from := (rect.position - origin).floor()
		var to := (rect.end - origin).ceil()
		for z in range(maxi(0, int(from.y)), mini(side, int(to.y))):
			for x in range(maxi(0, int(from.x)), mini(side, int(to.x))):
				_taken[z * side + x] = 1


## Wächst hier etwas? Nicht auf Wegen, Pflaster, Beton, am Steilhang oder unter Hindernissen.
func is_meadow(x: float, z: float) -> bool:
	var side := int(half * 2.0)
	if _taken[clampi(int(z - center.y + half), 0, side - 1) * side + clampi(int(x - center.x + half), 0, side - 1)] == 1:
		return false
	var c := Vector2(x, z)
	if c.length() < 14.0 or Rect2(41, 47, 72, 62).has_point(c):
		return false
	if minf(absf(x + sin(z * 0.06) * 2.0), absf(z + sin(x * 0.06) * 2.0)) < 3.0:
		return false
	var y := ground_y(x, z)
	return absf(ground_y(x + 1.0, z) - y) + absf(ground_y(x, z + 1.0) - y) < 0.9


# --- Bausteine ------------------------------------------------------------------------

func _tile(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / TILE), floori(pos.z / TILE))


func _new_body() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	return body


func _add_shape(body: StaticBody3D, shape: Shape3D, at: Transform3D) -> void:
	var col := CollisionShape3D.new()
	col.shape = shape
	col.transform = at
	body.add_child(col)
	stats["shapes"] += 1


func _solid(shape: Shape3D, at: Transform3D) -> void:
	var tile := _tile(at.origin)
	if not _bodies.has(tile):
		_bodies[tile] = _new_body()
	_add_shape(_bodies[tile], shape, at)
	_hash = hash([_hash, Vector3i((at.origin * 100.0).round())])


## Fester Quader: bottom = Mitte der Unterkante, rot_y = Drehung, tilt = Neigung um die eigene X-Achse.
## look: func(at: Transform3D, size: Vector3) zeichnet ihn (nur mit Bild).
func _box(bottom: Vector3, size: Vector3, look: Callable, rot_y := 0.0, tilt := 0.0) -> void:
	var at := Transform3D(Basis(Vector3.UP, rot_y) * Basis(Vector3.RIGHT, tilt), bottom + Vector3(0, size.y / 2.0, 0))
	var shape := BoxShape3D.new()
	shape.size = size
	_solid(shape, at)
	if _visual:
		if look.is_valid():
			look.call(at, size)
		_scenery.cast(at, size)


## Massives Satteldach; der First läuft entlang der längeren Seite.
func _gable(center: Vector3, width: float, depth: float, height: float, color: Color, wall: Color, wood: bool) -> void:
	var along_x := width >= depth
	var e := Vector3(width / 2.0, 0, depth / 2.0)
	var p: Array[Vector3] = [
		center + Vector3(-e.x, 0, -e.z), center + Vector3(e.x, 0, -e.z),
		center + Vector3(e.x, 0, e.z), center + Vector3(-e.x, 0, e.z),
	]
	var up := Vector3(0, height, 0)
	var r0 := center + up + (Vector3(-e.x, 0, 0) if along_x else Vector3(0, 0, -e.z))
	var r1 := center + up + (Vector3(e.x, 0, 0) if along_x else Vector3(0, 0, e.z))
	var shape := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for v: Vector3 in p + [r0, r1]:
		points.append(v - center)
	shape.points = points
	_solid(shape, Transform3D(Basis.IDENTITY, center))
	if _visual:
		_scenery.gable(center, width, depth, height, color, wall, biome_at(center.x, center.z), wood)


## Wand mit Öffnungen: holes = [[Lage längs, Breite, unten, oben], ...], von links nach rechts.
func _wall(center: Vector3, length: float, along_x: bool, height: float, holes: Array, look: Callable) -> void:
	var from := -length / 2.0
	for hole: Array in holes:
		var left: float = hole[0] - hole[1] / 2.0
		_wall_piece(center, along_x, from, left, 0.0, height, look)
		_wall_piece(center, along_x, left, left + hole[1], 0.0, hole[2], look)
		_wall_piece(center, along_x, left, left + hole[1], hole[3], height, look)
		from = left + hole[1]
	_wall_piece(center, along_x, from, length / 2.0, 0.0, height, look)


## Wenige Fenster: unten hinten und auf einer Seite, oben vorn und auf der anderen Seite.
func _has_window(side: String, door: String, level: int) -> bool:
	var opposite := { "n": "s", "s": "n", "w": "o", "o": "w" }
	var turned := { "n": "o", "o": "s", "s": "w", "w": "n" }
	if level == 0:
		return side == opposite[door] or side == turned[door]
	return side == door or side == opposite[turned[door]]


func _wall_piece(center: Vector3, along_x: bool, from: float, to: float, bottom: float, top: float, look: Callable) -> void:
	if to - from < 0.01 or top - bottom < 0.01:
		return
	var mid := (from + to) / 2.0
	var size := Vector3(to - from, top - bottom, WALL_T) if along_x else Vector3(WALL_T, top - bottom, to - from)
	_box(center + (Vector3(mid, bottom, 0) if along_x else Vector3(0, bottom, mid)), size, look)


func _build_house(house: Array) -> void:
	var c2: Vector2 = house[0]
	var w: float = house[1]
	var d: float = house[2]
	var door: String = house[3]
	var wall: Color = house[4]
	var roof: Color = house[5]
	var style: String = house[6]
	var wood := wall in [WOOD, LIGHT_WOOD] or style == "flach"
	var base := ground_y(c2.x, c2.y)
	var c := Vector3(c2.x, base + 0.04, c2.y)
	_footprints.append(Rect2(c2 - Vector2(w, d) / 2.0, Vector2(w, d)).grow(1.0))
	var floors: int = FLOORS.get(style, 1)
	house_spots.append([c, w, d, floors])
	var ramp := 1.0 if door == "w" else -1.0 # Seite der unteren Rampe, die obere liegt gegenüber
	# Bodenplatte
	_box(c - Vector3(0, 0.8, 0), Vector3(w, 0.8, d), func(_at: Transform3D, _size: Vector3) -> void: _scenery.floor_slab(c, w, d))
	var openings := {} # für Rahmen und Läden: Seite -> [[Lage, Breite, unten, oben, Stockwerk], ...]
	for level in floors:
		var y := c + Vector3(0, level * (WALL_H + 0.2), 0)
		for side: String in ["n", "s", "w", "o"]:
			var along_x := side in ["n", "s"]
			var length := w if along_x else d - 2.0 * WALL_T
			var s := -1.0 if side in ["n", "w"] else 1.0
			var off := Vector3(0, 0, s * (d - WALL_T) / 2.0) if along_x else Vector3(s * (w - WALL_T) / 2.0, 0, 0)
			var holes: Array = []
			if side == door and level == 0:
				holes = [[0.0, 3.0 if w > 13.0 else 1.6, 0.0, 2.4]]
			elif _has_window(side, door, level):
				# Neben einer Rampe hinter deren Fuß, sonst klafft das Fenster knapp über den Stufen
				var beside := floors > 1 and not along_x and s == (ramp if level % 2 == 0 else -ramp)
				holes = [[(HOLE_FROM + HOLE_D - WALL_T) / 2.0 if beside else 0.0, 1.4, 1.1, 2.1]]
				stats["windows"] += 1
			var inner: int = { "n": 4, "s": 8, "w": 16, "o": 32 }[side] # Innenseite der Wand (Bits: br_mesher.gd, box)
			_wall(y + off, length, along_x, WALL_H, holes,
					func(at: Transform3D, size: Vector3) -> void: _scenery.wall(at, size, wall, wood, inner, y.y - 0.3))
			if not openings.has(side):
				openings[side] = []
			for hole: Array in holes:
				openings[side].append(hole + [level])
	var top := c + Vector3(0, floors * (WALL_H + 0.2) - 0.2, 0)
	if style == "giebel":
		_gable(top, w + 0.8, d + 0.8, minf(w, d) * 0.32, roof, wall, wood)
	elif style == "flach":
		_box(top, Vector3(w + 0.3, 0.25, d + 0.3), func(at: Transform3D, size: Vector3) -> void: _scenery.ceiling(at, size, roof, false))
		# Scheinfassade wie im Western
		var s := -1.0 if door == "n" else 1.0
		if door in ["n", "s"]:
			var text: String = FACADES[house_spots.size() % FACADES.size()]
			_box(top + Vector3(0, 0.25, s * (d / 2.0)), Vector3(w + 0.3, 1.4, 0.2),
					func(at: Transform3D, size: Vector3) -> void: _scenery.facade(at, size, wall.darkened(0.1), s, text))
	else:
		_build_upper_floors(c, w, d, wall, roof, wood, ramp, floors)
	# Einrichtung: Regal und Tisch
	if floors == 1:
		_box(c + Vector3(w / 2.0 - 0.9, 0, -d / 2.0 + 0.9), Vector3(0.9, 1.8, 0.9), func(at: Transform3D, size: Vector3) -> void: _scenery.furniture(at, size, true))
		_box(c + Vector3(-w / 4.0, 0, d / 4.0 - 0.6), Vector3(1.5, 0.8, 0.9), func(at: Transform3D, size: Vector3) -> void: _scenery.furniture(at, size, false))
	if _visual:
		_scenery.house(c, w, d, door, wall, style, wood, openings, house_spots.size())


const FACADES: Array[String] = ["PFANDHAUS", "BANKROTT", "ALLES WEG"] # loc


## Zwischendecke und begehbares Flachdach: je eine Rampe an der West- bzw. Ostwand.
## first: auf welcher Seite die untere liegt (-1 Westen, 1 Osten), nie vor der Tür.
func _build_upper_floors(c: Vector3, w: float, d: float, wall: Color, roof: Color, wood: bool, first: float, floors := 2) -> void:
	for level in floors:
		var y := (level + 1) * (WALL_H + 0.2)
		var side := first if level % 2 == 0 else -first
		var slab := func(at: Transform3D, size: Vector3) -> void: _scenery.ceiling(at, size, roof if level == floors - 1 else LIGHT_WOOD, level == floors - 1)
		var hole_x := side * (w / 2.0 - WALL_T - HOLE_W / 2.0)
		# Loch in der Decke: an der Wand, von der Nordwand aus HOLE_D lang (mit 0,9 m Rand)
		var hole_from := -d / 2.0 + HOLE_FROM
		var main_w := w - HOLE_W - WALL_T
		_box(c + Vector3(-side * (HOLE_W + WALL_T) / 2.0, y - 0.2, 0), Vector3(main_w, 0.2, d), slab)
		var strip_x := side * (w / 2.0 - (HOLE_W + WALL_T) / 2.0)
		_box(c + Vector3(strip_x, y - 0.2, (HOLE_FROM - d) / 2.0), Vector3(HOLE_W + WALL_T, 0.2, HOLE_FROM), slab)
		var rest := d - HOLE_FROM - HOLE_D
		_box(c + Vector3(strip_x, y - 0.2, d / 2.0 - rest / 2.0), Vector3(HOLE_W + WALL_T, 0.2, rest), slab)
		# Das Loch endet an der Wand: Deren Lücke in Deckenhöhe schließen, innen als Wand, außen als Deckenkante
		var gap := func(at: Transform3D, size: Vector3) -> void: _scenery.wall(at, size, wall, wood, 0, c.y - 0.3)
		for part: Array in [[0.0, 0.1], [0.1, WALL_T - 0.1]]:
			_box(c + Vector3(side * (w / 2.0 - part[0] - part[1] / 2.0), y - 0.2, hole_from + HOLE_D / 2.0),
					Vector3(part[1], 0.2, HOLE_D), gap)
		# Rampe: unten am Südende des Lochs, oben an dessen Nordende
		var rise := WALL_H + 0.2
		var length := sqrt(rise * rise + HOLE_D * HOLE_D)
		var tilt := atan2(rise, HOLE_D)
		var mid := c + Vector3(hole_x, y - rise / 2.0, hole_from + HOLE_D / 2.0)
		var normal := Vector3(0, cos(tilt), sin(tilt))
		_box(mid - normal * 0.1 - Vector3(0, 0.1, 0), Vector3(HOLE_W - 0.1, 0.2, length),
				func(at: Transform3D, size: Vector3) -> void: _scenery.stairs(at, size), 0.0, tilt)
	# Brüstung auf dem Dach
	var top := c + Vector3(0, floors * (WALL_H + 0.2), 0)
	var parapet := func(at: Transform3D, size: Vector3) -> void: _scenery.wall(at, size, wall.darkened(0.08), wood, 0, c.y - 0.3)
	for s: float in [-1.0, 1.0]:
		_box(top + Vector3(0, 0, s * (d / 2.0 - 0.1)), Vector3(w, 0.6, 0.2), parapet)
		_box(top + Vector3(s * (w / 2.0 - 0.1), 0, 0), Vector3(0.2, 0.6, d), parapet)


## Block auf dem Gelände (Unterkante etwas eingesunken).
func _prop(x: float, z: float, size: Vector3, look: Callable, rot := 0.0, lift := 0.0) -> void:
	_box(Vector3(x, ground_y(x, z) + lift - (0.3 if lift == 0.0 else 0.0), z),
			size + Vector3(0, 0.3 if lift == 0.0 else 0.0, 0), look, rot)
	if lift == 0.0:
		var r := Vector2(size.x, size.z).length() / 2.0
		_footprints.append(Rect2(x - r, z - r, r * 2.0, r * 2.0))


## Wie _prop, aber bis unter die tiefste Ecke eingesunken: Am Hang klafft unten kein Spalt.
func _sunk_prop(x: float, z: float, size: Vector3, look: Callable, rot: float) -> void:
	var y := ground_y(x, z)
	var low := y
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var at := Vector2(x, z) + (corner * Vector2(size.x, size.z) / 2.0).rotated(-rot)
		low = minf(low, ground_y(at.x, at.y))
	var sink := y - low + 0.3
	_box(Vector3(x, y - sink, z), size + Vector3(0, sink, 0), look, rot)
	var r := Vector2(size.x, size.z).length() / 2.0
	_footprints.append(Rect2(x - r, z - r, r * 2.0, r * 2.0))


# --- Bilder für häufige Teile ------------------------------------------------------------------

func _rock_look(color: Color, biome: Biome) -> Callable:
	return func(at: Transform3D, size: Vector3) -> void: _scenery.rock(at, size, color, biome)


func _crate_look() -> Callable:
	return func(at: Transform3D, size: Vector3) -> void: _scenery.crate(at, size, CRATE)


func _container_look(color: Color) -> Callable:
	return func(at: Transform3D, size: Vector3) -> void: _scenery.container(at, size, color)


## Teile eines Ganzen, das ein anderer look schon zeichnet
func _drawn_elsewhere() -> Callable:
	return Callable()


# --- Gebiete -------------------------------------------------------------------------

## Was die große Insel dazustellt.
func _build_more() -> void:
	pass


func _build_town() -> void:
	# Brunnen und Marktstände
	_prop(0, 0, Vector3(4, 1.1, 4), func(_at: Transform3D, _size: Vector3) -> void: _scenery.fountain(0, 0, ground_y(0, 0)))
	_prop(0, 0, Vector3(1.1, 2.6, 1.1), _drawn_elsewhere())
	for s: Array in [[-7, -6, 0.2, RUST], [7, -6, -0.2, CONTAINERS[1]], [-7, 7, -0.2, CONTAINERS[2]], [7, 7, 0.2, CONTAINERS[3]]]:
		_prop(s[0], s[1], Vector3(3.0, 1.0, 1.4), func(_at: Transform3D, _size: Vector3) -> void: _scenery.stall(s[0], s[1], ground_y(s[0], s[1]), s[2], s[3]), s[2])
		_prop(s[0], s[1], Vector3(3.6, 0.15, 2.2), _drawn_elsewhere(), s[2], 2.5)
		for k: float in [-1.0, 1.0]:
			_prop(s[0] + cos(s[2]) * 1.5 * k, s[1] - sin(s[2]) * 1.5 * k, Vector3(0.15, 2.5, 0.15),
					func(at: Transform3D, size: Vector3) -> void: _scenery.box(at, size, TRIM_WOOD, BrScenery.Kind.WOOD))
	# Kirchturm neben dem Schiff, mit Spitze
	_prop(-5.5, 34, Vector3(4.5, 13, 4.5), func(_at: Transform3D, _size: Vector3) -> void: _scenery.church_tower(-5.5, 34, ground_y(-5.5, 34)))
	# Mauern und Autowracks als Deckung
	for m: Array in [[0, -20, 6, 0.6], [22, 0, 0.6, 5], [-22, 1, 0.6, 5], [3, 22, 6, 0.6], [40, -2, 0.6, 7], [-41, 0, 0.6, 7]]:
		var size := Vector3(m[2], 1.4, m[3])
		_prop(m[0], m[1], size, func(_at: Transform3D, _size: Vector3) -> void: _scenery.low_wall(m[0], m[1], ground_y(m[0], m[1]), size))
	for car: Array in [[6, -24, 0.4], [-22, 24, 1.2], [24, 25, -0.3], [-38, -22, 0.9]]:
		_prop(car[0], car[1], Vector3(4.2, 1.2, 1.9),
				func(_at: Transform3D, _size: Vector3) -> void: _scenery.wreck(car[0], car[1], ground_y(car[0], car[1]), car[2], absi(int(car[0]))), car[2])
		_prop(car[0], car[1], Vector3(2.2, 0.8, 1.7), _drawn_elsewhere(), car[2], 1.2)


const TRIM_WOOD := Color(0.5, 0.36, 0.24)


func _build_forest() -> void:
	# Holzstapel am Sägewerk
	for i in 4:
		for k in 3:
			_prop(-70.0 + i * 0.1, -22.0 + k * 1.0, Vector3(5.0, 0.8, 0.9), func(at: Transform3D, size: Vector3) -> void: _scenery.log_in(at, size, false),
					0.0, 0.0 if i == 0 else i * 0.8 - 0.1)
	_prop(-46, -24, Vector3(2.2, 1.6, 4.5), func(at: Transform3D, size: Vector3) -> void: _scenery.box(at, size, LIGHT_WOOD.lightened(0.15), BrScenery.Kind.WOOD), 0.3)
	# Umgestürzte Stämme
	for log: Array in [[-85, -70, 0.7], [-60, -80, -0.4], [-110, -65, 1.4], [-35, -60, 0.2]]:
		_prop(log[0], log[1], Vector3(7, 0.9, 0.9), func(at: Transform3D, size: Vector3) -> void: _scenery.log_in(at, size, true), log[2])


func _build_snow() -> void:
	# Eissee (nur Optik, der Boden darunter ist eben)
	if _visual:
		_scenery.lake(LAKE, ground_y(LAKE.x, LAKE.y) + 0.03)
	_footprints.append(Rect2(LAKE - Vector2(13, 13), Vector2(26, 26)))
	for p: Array in [[60, -60, 0.4], [86, -60, 1.0], [88, -88, -0.3], [56, -86, 0.2], [72, -52, 0.0], [95, -74, 0.8]]:
		_prop(p[0], p[1], Vector3(3.2, 2.4, 2.6), _rock_look(ROCK, Biome.SNOW), p[2])


func _build_desert() -> void:
	# Felsbögen
	var red := _rock_look(RED_ROCK, Biome.DESERT)
	for arch: Array in [[-104, 40], [-34, 72], [-108, 108]]:
		var x: float = arch[0]
		var z: float = arch[1]
		_prop(x - 4, z, Vector3(2.8, 6, 3.4), red, 0.2)
		_prop(x + 4, z, Vector3(2.8, 6, 3.0), red, -0.2)
		_box(Vector3(x, maxf(ground_y(x - 4, z), ground_y(x + 4, z)) + 5.4, z), Vector3(11.5, 2.2, 3.2), red)
	# Westernstraße: Wassertrog, Heuballen, Planwagen
	var hay := func(at: Transform3D, size: Vector3) -> void: _scenery.hay(at, size)
	_prop(-78, 70, Vector3(2.6, 0.8, 1.0), func(at: Transform3D, size: Vector3) -> void: _scenery.trough(at, size))
	_prop(-78, 78, Vector3(2.4, 1.3, 1.6), hay, 0.3)
	_prop(-60, 75, Vector3(2.2, 2.2, 4.0), func(at: Transform3D, size: Vector3) -> void: _scenery.wagon(at, size), 0.2)
	_prop(-97, 75, Vector3(2.4, 1.3, 1.6), hay, 1.0)
	for r: Array in [[-50, 45, 0.3], [-118, 70, 0.9], [-60, 112, 0.1], [-92, 102, 1.2], [-25, 88, 0.5]]:
		_prop(r[0], r[1], Vector3(4.5, 3.0, 3.6), red, r[2])


func _build_harbor() -> void:
	# Kai
	var top := 1.25
	var q := QUAY.get_center()
	_box(Vector3(q.x, top - 3.5, q.y), Vector3(QUAY.size.x, 3.5, QUAY.size.y), func(at: Transform3D, size: Vector3) -> void: _scenery.quay(at.origin, size, top))
	_footprints.append(QUAY)
	# Schiff: Rumpf, Aufbau, Landungssteg
	var deck := 2.6
	_box(Vector3(76, -3, 114), Vector3(34, deck + 3.0, 9), func(at: Transform3D, size: Vector3) -> void: _scenery.ship(at.origin, size.x, size.z, -3.0, deck))
	_box(Vector3(64, deck, 114), Vector3(7, 3.2, 6), func(at: Transform3D, size: Vector3) -> void: _scenery.ship_bridge(at.origin, size))
	_box(Vector3(64, deck + 3.2, 114), Vector3(2.2, 2.4, 2.2), func(at: Transform3D, size: Vector3) -> void: _scenery.funnel(at.origin, size))
	for s: float in [109.65, 118.35]:
		if s > 115.0:
			_box(Vector3(76, deck, s), Vector3(34, 0.9, 0.3), func(at: Transform3D, size: Vector3) -> void: _scenery.rail(at, size))
	_box(Vector3(84, deck, 113), Vector3(6, 1.6, 2.5), _container_look(CONTAINERS[1]))
	# Steg vom Kai (z 107) zur Deckkante (z 109,5); oben am Süd-Ende
	var run := 4.5
	var rise := deck - top
	var tilt := -atan2(rise, run)
	_box(Vector3(76, (top + deck) / 2.0 - 0.2, 109.6 - run / 2.0), Vector3(2.0, 0.2, sqrt(run * run + rise * rise)),
			func(at: Transform3D, size: Vector3) -> void: _scenery.box(at, size, LIGHT_WOOD, BrScenery.Kind.FLOOR), 0.0, tilt)
	# Kran: vier Beine, Ausleger über das Schiff
	var steel := func(at: Transform3D, size: Vector3) -> void: _scenery.crane_part(at, size)
	for x: float in [94.0, 100.0]:
		for z: float in [84.0, 92.0]:
			_prop(x, z, Vector3(0.8, 12, 0.8), steel)
	_box(Vector3(97, ground_y(97, 88) + 12.0, 88), Vector3(7.6, 0.8, 9.6), steel)
	_box(Vector3(97, ground_y(97, 88) + 12.8, 100), Vector3(1.6, 1.0, 34), steel)
	if _visual:
		_scenery.hook(Vector3(97, ground_y(97, 88) + 12.8, 113.5))
	# Container, teils gestapelt
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 5
	for row in 3:
		for i in 5:
			if rng.randf() < 0.15:
				continue
			var x := 48.0 + i * 9.0
			var z := 74.0 + row * 8.0
			var rot := rng.randf_range(-0.06, 0.06)
			_prop(x, z, Vector3(6, 2.6, 2.5), _container_look(CONTAINERS[rng.randi() % 4]), rot)
			if rng.randf() < 0.4:
				_prop(x, z, Vector3(6, 2.6, 2.5), _container_look(CONTAINERS[rng.randi() % 4]), rot + 0.04, 2.6)
	for c: Array in [[60, 101], [61.8, 101.4], [104, 102], [50, 103], [88, 100]]:
		_box(Vector3(c[0], top, c[1]), Vector3(1.6, 1.6, 1.6), _crate_look(), c[0])


## Bäume, Kakteen, Felsen und Kisten (feste Saat).
func _scatter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 9
	var tries := 0
	var placed := 0
	while placed < 520 and tries < 5000:
		tries += 1
		var x := rng.randf_range(-118, 118)
		var z := rng.randf_range(-118, 118)
		var turn := rng.randf() * TAU
		var size := rng.randf_range(0.8, 1.3)
		var roll := rng.randf()
		var y := ground_y(x, z)
		var biome := biome_at(x, z)
		# Wald dicht, sonst locker
		var density: float = [0.12, 1.0, 0.35, 0.28, 0.2][biome]
		if rng.randf() > density or y < 0.5 or _blocked(x, z, 1.4):
			continue
		placed += 1
		if _at_entrance(x, z): # erst nach dem Zählen: Alles andere bleibt, wo es war
			if biome == Biome.FOREST and roll < 0.82:
				rng.randf()
			continue
		match biome:
			Biome.FOREST:
				if roll < 0.82:
					rng.randf() # früher der Farbton: Der Zufall muss gleich weiterlaufen, sonst stünde alles woanders
					_pine(x, y, z, size, false)
				elif roll < 0.92:
					_prop(x, z, Vector3(2.2, 1.6, 1.8) * size, _rock_look(ROCK, biome), turn)
				else:
					_prop(x, z, Vector3.ONE * 1.5, _crate_look(), turn)
			Biome.SNOW:
				if roll < 0.65:
					_pine(x, y, z, size, true)
				elif roll < 0.9:
					_prop(x, z, Vector3(2.4, 1.7, 2.0) * size, _rock_look(ROCK, biome), turn)
				else:
					_prop(x, z, Vector3.ONE * 1.5, _crate_look(), turn)
			Biome.DESERT:
				if roll < 0.6:
					_cactus(x, y, z, size, turn)
				elif roll < 0.9:
					_prop(x, z, Vector3(2.6, 1.8, 2.2) * size, _rock_look(RED_ROCK, biome), turn)
				else:
					_prop(x, z, Vector3.ONE * 1.5, _crate_look(), turn)
			_:
				if roll < 0.55:
					_tree(x, y, z, size)
				else:
					_prop(x, z, Vector3.ONE * 1.5, _crate_look(), turn)


## Sichtschutz, mannshoch und mehr. Erst nach _scatter: so bleiben alle Bäume, wo sie waren.
func _build_cover() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 11
	for spot: Array in COVER:
		var at := Vector2(spot[0], spot[1])
		# Breitseite zum Berg, denn von dort sieht man am weitesten
		var turn := (MOUNTAIN - at).angle_to(Vector2.DOWN) + rng.randf_range(-0.3, 0.3)
		var side := Vector2.RIGHT.rotated(-turn)
		var lump := Vector3(rng.randf_range(2.6, 3.2), rng.randf_range(1.8, 2.6), rng.randf_range(2.4, 3.0))
		var off := side * (2.2 if rng.randf() < 0.5 else -2.2)
		var biome := biome_at(at.x, at.y)
		var color := RED_ROCK if biome == Biome.DESERT else ROCK
		if biome in [Biome.TOWN, Biome.HARBOR]:
			if ground_color(at.x, at.y, ground_y(at.x, at.y)) == CONCRETE:
				_prop(at.x, at.y, Vector3(6, 2.6, 2.5), _container_look(CONTAINERS[rng.randi() % 4]), turn)
				_prop(at.x, at.y, Vector3(6, 2.6, 2.5), _container_look(CONTAINERS[rng.randi() % 4]), turn + 0.04, 2.6)
			else:
				_sunk_prop(at.x, at.y, Vector3(5.4, COVER_H, 2.4), func(place: Transform3D, size: Vector3) -> void: _scenery.hedge(place, size, HEDGE), turn)
			continue
		# Fels: ein hoher Block, einer schräg davor; im Schnee mit weißer Haube
		_sunk_prop(at.x, at.y, Vector3(4.8, COVER_H, 3.4), _rock_look(color, biome), turn)
		_sunk_prop(at.x + off.x, at.y + off.y, lump, _rock_look(color.darkened(0.06), biome), turn + 0.6)
		if biome == Biome.SNOW:
			_box(Vector3(at.x, ground_y(at.x, at.y) + COVER_H, at.y), Vector3(4.4, 0.35, 3.0),
					func(place: Transform3D, size: Vector3) -> void: _scenery.rock_box(place, size, SNOW, BrScenery.Kind.PLAIN), turn + 0.05)


const HEDGE := Color(0.3, 0.5, 0.22)


func _at_entrance(x: float, z: float) -> bool:
	return entrances.any(func(entry: Array) -> bool: return MetroLine.entrance(entry[0]).grow(1.6).has_point(Vector2(x, z)))


func _blocked(x: float, z: float, margin: float) -> bool:
	if minf(absf(x), absf(z)) < 3.5:
		return true # Wege frei halten
	for rect in _footprints:
		if rect.grow(margin).has_point(Vector2(x, z)):
			return true
	return false


func _trunk(x: float, y: float, z: float, height: float, width: float) -> void:
	_box(Vector3(x, y - 0.4, z), Vector3(width, height + 0.4, width), func(at: Transform3D, size: Vector3) -> void: _scenery.round_trunk(at, size))
	_footprints.append(Rect2(x - 0.6, z - 0.6, 1.2, 1.2))


func _pine(x: float, y: float, z: float, s: float, snowy: bool) -> void:
	_trunk(x, y, z, 1.8 * s, 0.5 * s)
	if _visual:
		_scenery.pine(x, y, z, s, snowy)


func _tree(x: float, y: float, z: float, s: float) -> void:
	_trunk(x, y, z, 2.6 * s, 0.5 * s)
	if _visual:
		_scenery.tree(x, y, z, s)


func _cactus(x: float, y: float, z: float, s: float, turn: float) -> void:
	_box(Vector3(x, y - 0.3, z), Vector3(0.6, 3.0, 0.6) * s, func(at: Transform3D, size: Vector3) -> void: _scenery.round_trunk(at, size), turn)
	_footprints.append(Rect2(x - 0.6, z - 0.6, 1.2, 1.2))
	if _visual:
		_scenery.cactus(x, y, z, s, turn)
