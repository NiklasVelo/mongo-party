extends "res://minigames/battle_royale/br_map.gd"
## Große Insel von Mongo Royale, ab 4 Spielern (battle_royale.gd, BIG_FROM): 512 x 512 m, also doppelt so lang und doppelt so breit.
## Die kleine Insel ist unverändert ihr Südosten, mit denselben Koordinaten. Im Westen und Norden schließt statt des Strands neues Land
## an, mit zehn eigenen Orten (br_places.gd, MORE_PLACES). Alles hier ist in denselben Metern gebaut wie dort, nichts ist gestreckt.
##
##   Vulkan · Flugplatz · Tempel           (Norden)
##   Plattenbau · Moor · Rummel · Kraftwerk
##   Burg · Koppel · [ alte Insel ]
##   Camping am Südstrand
##
## Wie in br_map.gd steht hier, was wo steht und was fest ist; die Bilder dazu sind in br_scenery_big.gd (_look). Alles aus fester Saat.

const BigScenery := preload("res://minigames/battle_royale/br_scenery_big.gd")

## Neue Gebiete; die Nummern laufen hinter Biome weiter. MEADOW ist das Land dazwischen.
enum { VOLCANO = 5, AIRFIELD, TEMPLE, POWER, FAIR, SWAMP, BLOCKS, FARM, CASTLE, CAMP, MEADOW }

const MIDDLE := Vector2(-128, -128)
## Westlich bzw. nördlich davon beginnt das neue Land; auf so vielen Metern gehen die beiden ineinander über.
const SEAM := -130.0
const SEAM_WIDE := 12.0

const CRATER := Vector2(-304, -300)
const PYRAMID := Vector2(20, -316)
const CASTLE_AT := Vector2(-306, 50)

## Gebiete: [Kennung, Mitte, Radius]
const REGIONS: Array = [
	[VOLCANO, CRATER, 84.0], [AIRFIELD, Vector2(-140, -322), 62.0], [TEMPLE, Vector2(20, -300), 58.0], [POWER, Vector2(84, -206), 44.0],
	[FAIR, Vector2(-62, -206), 46.0], [SWAMP, Vector2(-206, -188), 50.0], [BLOCKS, Vector2(-320, -128), 50.0], [FARM, Vector2(-200, -24), 58.0],
	[CASTLE, CASTLE_AT, 52.0], [CAMP, Vector2(-206, 100), 50.0],
]

## Eingeebnet: [von, nach, Radius innen, Radius außen, Höhe]
const FLATS: Array = [
	[Vector2(-192, -332), Vector2(-92, -332), 32.0, 48.0, 2.4], [Vector2(20, -306), Vector2(20, -306), 30.0, 52.0, 3.0],
	[Vector2(84, -208), Vector2(84, -208), 34.0, 54.0, 2.2], [Vector2(-76, -206), Vector2(-50, -206), 34.0, 52.0, 2.4],
	[Vector2(-210, -200), Vector2(-206, -192), 46.0, 64.0, 1.0], [Vector2(-320, -130), Vector2(-320, -130), 38.0, 60.0, 2.6],
	[Vector2(-206, -24), Vector2(-194, -24), 40.0, 60.0, 2.6], [CASTLE_AT, CASTLE_AT, 36.0, 66.0, 7.0],
	[Vector2(-222, 92), Vector2(-186, 92), 20.0, 36.0, 1.6], [CRATER, CRATER, 11.0, 17.0, 13.6],
]
## Hügelrücken zwischen den Orten, wie RIDGES; wo ein Weg durchführt, ist ein Einschnitt.
const MORE_RIDGES: Array = [
	[Vector2(-218, -352), Vector2(-212, -282), 5.5], [Vector2(-58, -352), Vector2(-54, -268), 5.5], [Vector2(58, -262), Vector2(112, -256), 5.0],
	[Vector2(16, -238), Vector2(20, -172), 5.0], [Vector2(-130, -240), Vector2(-124, -166), 5.0], [Vector2(-264, -204), Vector2(-260, -130), 5.0],
	[Vector2(-356, -206), Vector2(-292, -206), 5.0], [Vector2(-356, -60), Vector2(-282, -56), 5.0], [Vector2(-246, -106), Vector2(-160, -98), 5.0],
	[Vector2(-258, -44), Vector2(-256, 14), 5.5], [Vector2(-250, 42), Vector2(-132, 38), 4.5], [Vector2(-130, -96), Vector2(-132, -20), 4.5],
]

## Wege durch das neue Land (Punkte, dazwischen rund), sie schließen an die alten an.
const ROADS: Array = [
	[Vector2(-106, 0), Vector2(-140, 4), Vector2(-176, 4), Vector2(-204, -4), Vector2(-236, 4), Vector2(-268, 18), Vector2(-290, 16), Vector2(-305, 20), Vector2(-306, 40)],
	[Vector2(0, -106), Vector2(-4, -140), Vector2(-14, -176), Vector2(-28, -204), Vector2(-20, -236), Vector2(6, -262), Vector2(14, -282)],
	[Vector2(-28, -204), Vector2(-62, -206), Vector2(-96, -224), Vector2(-114, -262), Vector2(-110, -304)],
	[Vector2(-184, -306), Vector2(-212, -292), Vector2(-236, -264), Vector2(-262, -268), Vector2(-284, -284)],
	[Vector2(-236, -264), Vector2(-246, -226), Vector2(-280, -192), Vector2(-304, -170), Vector2(-317, -148), Vector2(-317, -104), Vector2(-310, -62), Vector2(-298, -20), Vector2(-290, 16)],
	[Vector2(-304, -170), Vector2(-262, -170), Vector2(-232, -176), Vector2(-206, -174), Vector2(-172, -184), Vector2(-126, -186), Vector2(-96, -194), Vector2(-62, -206)],
	[Vector2(-204, -4), Vector2(-224, -50), Vector2(-226, -100), Vector2(-222, -140), Vector2(-206, -174)],
	[Vector2(-204, -4), Vector2(-188, 30), Vector2(-188, 62), Vector2(-196, 82), Vector2(-230, 92), Vector2(-256, 82), Vector2(-270, 50), Vector2(-290, 16)],
	[Vector2(-188, 62), Vector2(-150, 66), Vector2(-118, 72), Vector2(-96, 74)],
	[Vector2(-20, -236), Vector2(20, -224), Vector2(50, -212), Vector2(75, -206), Vector2(75, -160), Vector2(82, -124)],
	[Vector2(-226, -100), Vector2(-190, -116), Vector2(-152, -120), Vector2(-112, -114)],
]
const ROAD_FREE := 3.6 # so nah (m) an der Mitte eines Weges steht nichts

## Beton (1) und Asphalt (2), Rechtecke auf dem 2-m-Raster
const HARD: Array = [
	[Rect2(-206, -328, 124, 16), 2.0], [Rect2(-124, -312, 30, 12), 2.0], [Rect2(-194, -358, 70, 30), 1.0], [Rect2(54, -238, 62, 64), 1.0],
	[Rect2(-324, -168, 14, 74), 2.0], [Rect2(-356, -138, 32, 12), 2.0], [Rect2(-310, -120, 22, 14), 2.0], [Rect2(-164, -138, 30, 22), 2.0],
]
## Äcker: [Fläche, Frucht]
const FIELDS: Array = [[Rect2(-184, 12, 40, 20), 0], [Rect2(-256, -88, 26, 40), 1], [Rect2(-212, -86, 42, 24), 0]]
## Hier bleibt es frei von Bäumen und Deckung: Startbahn, Burghof, Äcker, Treppe der Pyramide
const CLEAR: Array = [Rect2(-206, -328, 124, 16), Rect2(-326, 30, 40, 40), Rect2(-184, 12, 40, 20), Rect2(-212, -86, 42, 24), Rect2(-256, -88, 26, 40), Rect2(4, -300, 32, 24),
	Rect2(-318, -314, 28, 28), Rect2(-84, -214, 50, 16)]

const STONE := Color(0.52, 0.5, 0.49)
const DARK_STONE := Color(0.27, 0.25, 0.26)
const TEMPLE_STONE := Color(0.62, 0.58, 0.45)
const PLATE := Color(0.72, 0.72, 0.69)
const SHEET := Color(0.46, 0.52, 0.55)
const BARN_RED := Color(0.6, 0.17, 0.13)

## Wie HOUSES
const MORE_HOUSES: Array = [
	# Vulkan: Messstationen
	[Vector2(-250, -286), 9.0, 8.0, "w", SHEET, Color(0.7, 0.36, 0.14), "stock"],
	[Vector2(-346, -236), 7.0, 6.0, "o", SHEET, Color(0.34, 0.33, 0.34), "giebel"],
	[Vector2(-236, -334), 8.0, 7.0, "w", SHEET, Color(0.34, 0.33, 0.34), "giebel"],
	# Flugplatz: Abfertigung und Baracke
	[Vector2(-88, -300), 12.0, 9.0, "w", Color(0.82, 0.82, 0.78), Color(0.4, 0.44, 0.5), "stock"],
	[Vector2(-160, -300), 10.0, 7.0, "n", Color(0.56, 0.6, 0.5), Color(0.36, 0.4, 0.34), "giebel"],
	# Tempel: Hütten der Ausgrabung
	[Vector2(-14, -320), 7.0, 6.0, "o", LIGHT_WOOD, Color(0.35, 0.42, 0.2), "giebel"],
	[Vector2(56, -304), 7.0, 7.0, "w", LIGHT_WOOD, Color(0.35, 0.42, 0.2), "giebel"],
	# Kraftwerk: Turbinenhalle und Leitwarte
	[Vector2(101, -194), 15.0, 11.0, "w", Color(0.62, 0.64, 0.62), Color(0.3, 0.34, 0.38), "giebel"],
	[Vector2(58, -194), 9.0, 9.0, "o", Color(0.74, 0.74, 0.7), Color(0.4, 0.42, 0.45), "stock"],
	# Rummel: Kassenhaus und Werkstatt
	[Vector2(-36, -192), 7.0, 6.0, "s", Color(0.86, 0.4, 0.36), Color(0.95, 0.85, 0.6), "flach"],
	[Vector2(-108, -206), 8.0, 7.0, "o", Color(0.3, 0.5, 0.62), Color(0.5, 0.2, 0.25), "giebel"],
	# Moor
	[Vector2(-176, -164), 7.0, 7.0, "s", Color(0.36, 0.3, 0.2), Color(0.25, 0.32, 0.15), "giebel"],
	[Vector2(-242, -158), 6.0, 6.0, "o", Color(0.36, 0.3, 0.2), Color(0.25, 0.32, 0.15), "giebel"],
	# Plattenbau: vier Hochhäuser und der Kiosk
	[Vector2(-340, -152), 12.0, 11.0, "o", PLATE, Color(0.38, 0.38, 0.4), "block"],
	[Vector2(-340, -112), 12.0, 11.0, "o", Color(0.74, 0.68, 0.56), Color(0.38, 0.38, 0.4), "block"],
	[Vector2(-294, -144), 11.0, 12.0, "w", Color(0.6, 0.7, 0.7), Color(0.38, 0.38, 0.4), "block"],
	[Vector2(-292, -100), 12.0, 11.0, "w", PLATE, Color(0.38, 0.38, 0.4), "block"],
	[Vector2(-334, -84), 9.0, 7.0, "o", Color(0.8, 0.5, 0.3), Color(0.45, 0.45, 0.47), "flach"],
	# Koppel: Scheune und Bauernhaus
	[Vector2(-188, -38), 16.0, 11.0, "s", BARN_RED, Color(0.3, 0.27, 0.27), "giebel"],
	[Vector2(-222, 20), 10.0, 9.0, "n", Color(0.9, 0.88, 0.8), Color(0.45, 0.3, 0.24), "stock"],
	# Burg: Wohnturm, Totengräber, Torwächter
	[Vector2(-306, 59), 11.0, 9.0, "n", STONE, Color(0.32, 0.3, 0.33), "stock"],
	[Vector2(-338, 84), 6.0, 6.0, "n", WOOD, Color(0.25, 0.23, 0.27), "giebel"],
	[Vector2(-284, 90), 7.0, 7.0, "n", STONE, Color(0.25, 0.23, 0.27), "giebel"],
	# Camping: Kiosk und Waschhaus
	[Vector2(-162, 82), 8.0, 7.0, "w", Color(0.3, 0.66, 0.7), Color(0.95, 0.9, 0.75), "flach"],
	[Vector2(-240, 72), 7.0, 6.0, "s", Color(0.9, 0.9, 0.86), Color(0.3, 0.5, 0.62), "flach"],
	# Am Wegrand
	[Vector2(-144, -142), 9.0, 7.0, "s", Color(0.9, 0.86, 0.74), Color(0.7, 0.2, 0.16), "flach"],
	[Vector2(-86, -262), 7.0, 6.0, "w", WOOD, Color(0.32, 0.24, 0.17), "giebel"],
	[Vector2(-252, -98), 7.0, 6.0, "o", LIGHT_WOOD, Color(0.4, 0.28, 0.2), "giebel"],
	[Vector2(-346, -20), 7.0, 7.0, "o", Color(0.78, 0.74, 0.64), Color(0.5, 0.27, 0.2), "giebel"],
	[Vector2(-354, -184), 6.0, 6.0, "o", WOOD, Color(0.3, 0.3, 0.22), "giebel"],
	[Vector2(-146, 92), 8.0, 7.0, "n", Color(0.82, 0.66, 0.46), Color(0.6, 0.45, 0.3), "flach"],
	[Vector2(106, -296), 7.0, 6.0, "w", WOOD, SNOW, "giebel"],
	[Vector2(48, -144), 7.0, 6.0, "w", WOOD, SNOW, "giebel"],
	[Vector2(-152, -228), 7.0, 6.0, "s", WOOD, Color(0.3, 0.3, 0.22), "giebel"],
	[Vector2(-268, -30), 6.0, 7.0, "o", LIGHT_WOOD, Color(0.4, 0.28, 0.2), "giebel"],
	[Vector2(-40, -332), 7.0, 6.0, "s", WOOD, Color(0.3, 0.3, 0.22), "giebel"],
]
## Wie SIGNS
const MORE_SIGNS: Array = [
	["power", Vector2(82, -216), 0.0, 6.4, 0.0], ["temple", Vector2(20, -316), 13.1, 1.3, 0.0], ["airfield", Vector2(-106, -340), 14.3, 1.5, 0.0],
	["volcano", Vector2(-274, -270), 0.0, 5.6, 0.7], ["blocks", Vector2(-340, -112), 13.4, 2.4, PI / 2.0], ["castle", Vector2(-306, 30), 5.8, 2.6, 0.0],
	["camp", Vector2(-204, 78), 0.0, 5.0, 0.2], ["farm", Vector2(-188, -38), 5.6, 2.8, 0.0], ["swamp", Vector2(-218, -186), 0.0, 5.0, 0.15],
	["fair", Vector2(-30, -204), 0.0, 5.4, PI / 2.0],
]

const DIRT := 0.3 # so tief steckt etwas mindestens im Boden

var _look: BigScenery # nur mit Bild
var _roads := PackedFloat32Array() # je Ecke des Geländes der Abstand zum nächsten neuen Weg, höchstens ROAD_MAX
var _regions := PackedByteArray() # je Ecke das Gebiet im neuen Land, OLD auf der alten Insel
var _meadow := PackedByteArray() # je Ecke: Wächst dort etwas? (nur mit Bild)
var _hills: Dictionary = {} # 32-m-Feld -> Rücken (MORE_RIDGES), die hineinreichen
var _plains: Dictionary = {} # 32-m-Feld -> ebene Flächen (FLATS)
var _hole_cells: Dictionary = {} # Felder des Geländes, die über einer Treppe fehlen
var _pad_cells: Dictionary = {} # 32-m-Feld -> ebene Plätze (_house_pads), die hineinreichen
var _pads_sorted := 0
var _print_cells: Dictionary = {} # 16-m-Feld -> Grundrisse (_footprints)
var _prints_sorted := 0
const ROAD_MAX := 14.0
const OLD := 255
const PAD_CELL := 32.0
const PRINT_CELL := 16.0


func _init() -> void:
	center = MIDDLE
	half = HALF * 2.0
	cells = CELLS * 2
	houses = HOUSES + MORE_HOUSES
	signs = SIGNS + MORE_SIGNS
	loot_area = Rect2(-370, -370, 478, 470)
	chest_count = Rules.BIG_CHESTS
	ground_count = Rules.BIG_GROUND_SPOTS


func is_big() -> bool:
	return true


func build(parent: Node3D, visual: bool) -> void:
	_lay_roads()
	super.build(parent, visual)
	if visual:
		ground_material.set_shader_parameter(&"big", true)
	_look = null


# --- Gelände --------------------------------------------------------------------------

## 1 auf der alten Insel, 0 im neuen Land.
static func _old_share(x: float, z: float) -> float:
	return smoothstep(SEAM - SEAM_WIDE, SEAM + SEAM_WIDE, minf(x, z))


func _base_height(x: float, z: float) -> float:
	var old := _old_share(x, z)
	var h := _inland(x, z) if old > 0.0 else 0.0
	if old < 1.0:
		h = lerpf(_new_land(x, z), h, old)
	# Küste wie auf der kleinen Insel, nur weiter draußen
	var south := lerpf(125.0, 106.0, smoothstep(8.0, 36.0, x))
	var coast := minf(minf(125.0 - x, x + 381.0), minf(z + 381.0, south - z))
	if coast > 12.0:
		return h
	coast += _rough.get_noise_2d(x, z) * 2.0
	return lerpf(SEABED, h, smoothstep(0.0, 10.0, coast))


func _new_land(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var rough := _rough.get_noise_2d(x, z)
	var h := 2.9 + _noise.get_noise_2d(x, z) * 2.6 + rough * 1.6
	if x < CRATER.x + 80.0 and z < CRATER.y + 80.0:
		h += _volcano(p, rough)
	var field := Vector2i(floori(x / PAD_CELL), floori(z / PAD_CELL))
	for ridge: Array in _hills.get(field, []):
		var near := Geometry2D.get_closest_point_to_segment(p, ridge[0], ridge[1])
		var far := p.distance_to(near)
		if far < RIDGE_W:
			h += ridge[2] * (1.0 - smoothstep(0.0, RIDGE_W, far)) * lerpf(0.15, 1.0, smoothstep(4.0, ROAD_MAX, road_distance(x, z)))
	for flat: Array in _plains.get(field, []):
		var far := p.distance_to(Geometry2D.get_closest_point_to_segment(p, flat[0], flat[1]))
		if far < flat[3]:
			h = lerpf(h, flat[4], 1.0 - smoothstep(flat[2], flat[3], far))
	return h


## Kegel mit Krater; nach Südosten ist der Rand ausgebrochen, dort führt der Weg hinein.
static func _volcano(p: Vector2, rough: float) -> float:
	var off := p - CRATER
	var d := off.length()
	if d > 80.0:
		return 0.0
	var gap := smoothstep(0.55, 0.2, absf(wrapf(off.angle() - PI / 4.0, -PI, PI)))
	var rim := lerpf(20.0, 12.5, gap)
	if d < 26.0:
		return lerpf(10.5, rim, smoothstep(11.0, 26.0, d))
	var down := 1.0 - (d - 26.0) / 54.0
	return rim * lerpf(down, down * down, 0.35) + rough * 1.6 * smoothstep(26.0, 34.0, d) * down


func _height(x: float, z: float) -> float:
	while _pads_sorted < _house_pads.size():
		var pad: Array = _house_pads[_pads_sorted]
		_pads_sorted += 1
		_sort_in(_pad_cells, Rect2(pad[0], Vector2.ZERO).grow(pad[2]), PAD_CELL, pad)
	var h := _base_height(x, z)
	for pad: Array in _pad_cells.get(Vector2i(floori(x / PAD_CELL), floori(z / PAD_CELL)), []):
		var d := Vector2(x, z).distance_to(pad[0])
		if d < pad[2]:
			h = lerpf(h, pad[3], 1.0 - smoothstep(pad[1], pad[2], d))
	return h


static func _sort_in(grid: Dictionary, rect: Rect2, size: float, entry: Variant) -> void:
	for cz in range(floori(rect.position.y / size), floori(rect.end.y / size) + 1):
		for cx in range(floori(rect.position.x / size), floori(rect.end.x / size) + 1):
			var key := Vector2i(cx, cz)
			if not grid.has(key):
				grid[key] = []
			grid[key].append(entry)


# --- Wege -----------------------------------------------------------------------------

## Runde Linie durch die Punkte eines Weges.
static func road_points(road: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in road.size() - 1:
		var before: Vector2 = road[maxi(0, i - 1)]
		var after: Vector2 = road[mini(road.size() - 1, i + 2)]
		for k in 5:
			points.append((road[i] as Vector2).cubic_interpolate(road[i + 1], before, after, k / 5.0))
	points.append(road[-1])
	return points


func _lay_roads() -> void:
	var line := cells + 1
	var origin := area().position
	_roads.resize(line * line)
	_roads.fill(ROAD_MAX)
	for road: Array in ROADS:
		var points := road_points(road)
		for i in points.size() - 1:
			var box := Rect2(points[i], Vector2.ZERO).expand(points[i + 1]).grow(ROAD_MAX)
			var from := ((box.position - origin) / STEP).ceil().maxf(0.0)
			var to := ((box.end - origin) / STEP).floor().minf(cells)
			for iz in range(int(from.y), int(to.y) + 1):
				for ix in range(int(from.x), int(to.x) + 1):
					var p := Vector2(ix, iz) * STEP + origin
					var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, points[i], points[i + 1]))
					if d < _roads[iz * line + ix]:
						_roads[iz * line + ix] = d
	# Gebiete des neuen Landes, mit ausgefranstem Rand
	_rough.seed = SEED + 1
	_rough.frequency = 0.035
	_rough.fractal_octaves = 2
	_regions.resize(line * line)
	for iz in line:
		for ix in line:
			var p := Vector2(ix, iz) * STEP + origin
			var new := p.x < SEAM + 9.0 or p.y < SEAM + 9.0
			if new and (p.x > SEAM - 9.0 or p.y > SEAM - 9.0): # ausgefranste Grenze zur alten Insel
				new = minf(p.x + _rough.get_noise_2d(p.y, 90.0) * 8.0, p.y + _rough.get_noise_2d(p.x, -90.0) * 8.0) < SEAM
			_regions[iz * line + ix] = _region_of(p) if new else OLD
	for ridge: Array in MORE_RIDGES:
		_sort_in(_hills, Rect2(ridge[0], Vector2.ZERO).expand(ridge[1]).grow(RIDGE_W), PAD_CELL, ridge)
	for flat: Array in FLATS:
		_sort_in(_plains, Rect2(flat[0], Vector2.ZERO).expand(flat[1]).grow(flat[3]), PAD_CELL, flat)


func _region_of(p: Vector2) -> int:
	var wobble := _rough.get_noise_2d(p.x, p.y) * 9.0
	for region: Array in REGIONS:
		if p.distance_to(region[1]) < region[2] + wobble:
			return region[0]
	return Biome.FOREST if _rough.get_noise_2d(p.x * 0.35 + 400.0, p.y * 0.35) > 0.06 else MEADOW


func _corner(x: float, z: float) -> int:
	return clampi(roundi((z - center.y + half) / STEP), 0, cells) * (cells + 1) + clampi(roundi((x - center.x + half) / STEP), 0, cells)


## Meter bis zur Mitte des nächsten neuen Weges, höchstens ROAD_MAX.
func road_distance(x: float, z: float) -> float:
	return _roads[_corner(x, z)]


# --- Gebiete und Boden ----------------------------------------------------------------

func is_new(x: float, z: float) -> bool:
	return _regions[_corner(x, z)] != OLD


func biome_at(x: float, z: float) -> Biome:
	var region := _regions[_corner(x, z)]
	return region as Biome if region != OLD else super.biome_at(x, z)


func house_look(x: float, z: float) -> Biome:
	var region := biome_at(x, z)
	if region in [VOLCANO, AIRFIELD, POWER]:
		return Biome.HARBOR
	if region == BLOCKS:
		return Biome.TOWN
	if region in [FAIR, CAMP]:
		return Biome.DESERT
	return Biome.FOREST if region > Biome.HARBOR else region


func hard_at(x: float, z: float) -> float:
	for patch: Array in HARD:
		if (patch[0] as Rect2).grow(0.01).has_point(Vector2(x, z)):
			return patch[1]
	return 0.0


func ground_color(x: float, z: float, y: float) -> Color:
	if not is_new(x, z) or y < 0.45:
		return super.ground_color(x, z, y)
	if hard_at(x, z) > 0.0:
		return CONCRETE if hard_at(x, z) < 1.5 else CONCRETE.darkened(0.5)
	if road_distance(x, z) < 2.4:
		return PATH
	if FIELDS.any(func(field: Array) -> bool: return (field[0] as Rect2).has_point(Vector2(x, z))):
		return PATH.darkened(0.25)
	var region := biome_at(x, z)
	return BigScenery.SOIL.get(region, FOREST_FLOOR if region == Biome.FOREST else GRASS)


## Je Ecke: Bodenfarbe, Wege, Beton, Acker und Glut (br_ground.gdshader, „Große Insel“).
func _paint(arrays: Array, from_x: int, from_z: int, per: int) -> int:
	var soil := PackedByteArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	_meadow.resize((cells + 1) * (cells + 1))
	var origin := area().position
	for iz in range(from_z, from_z + per + 1):
		for ix in range(from_x, from_x + per + 1):
			var p := Vector2(ix, iz) * STEP + origin
			var tint := Color(0, 0, 0, 0)
			var field := 0.0
			var at := iz * (cells + 1) + ix
			var region: int = _regions[at]
			var hard := 0.0
			if region != OLD:
				hard = hard_at(p.x, p.y)
				if BigScenery.SOIL.has(region):
					tint = (BigScenery.SOIL[region] as Color).srgb_to_linear()
				for entry: Array in FIELDS: # auch wo der ausgefranste Rand der Koppel davor endet
					if (entry[0] as Rect2).grow(0.01).has_point(p):
						field = 1.0
						tint = Color(0.3, 0.2, 0.11).srgb_to_linear()
			for value: float in [tint.r, tint.g, tint.b, tint.a]:
				soil.append(clampi(roundi(value * 255.0), 0, 255))
			uv.append(Vector2(_roads[at], hard))
			if region != OLD and _roads[at] > 3.5 and hard == 0.0 and _heights[at] > 0.8 and ix < cells and iz < cells:
				_meadow[at] = int(absf(_heights[at + 1] - _heights[at]) + absf(_heights[at + cells + 1] - _heights[at]) < 1.8)
			uv2.append(Vector2(field, 1.0 - smoothstep(20.0, 46.0, p.distance_to(CRATER))))
	arrays[Mesh.ARRAY_CUSTOM0] = soil
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	return Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT


func is_meadow(x: float, z: float) -> bool:
	var at := _corner(x, z)
	if _regions[at] == OLD:
		return super.is_meadow(x, z)
	if _meadow[at] == 0:
		return false
	var side := int(half * 2.0)
	return _taken[clampi(int(z - center.y + half), 0, side - 1) * side + clampi(int(x - center.x + half), 0, side - 1)] == 0 \
			and Vector2(x, z).distance_squared_to(CRATER) > 144.0


## Wie in br_map.gd, nur ohne alle Treppen durchzugehen: Die Löcher liegen auf dem Raster des Geländes.
func is_hole(x: float, z: float) -> bool:
	if _hole_cells.is_empty():
		for hole in _holes:
			for iz in int(hole.size.y / STEP):
				for ix in int(hole.size.x / STEP):
					_hole_cells[Vector2i(((hole.position + Vector2(ix + 0.5, iz + 0.5) * STEP) / STEP).floor())] = true
	return _hole_cells.has(Vector2i(floori(x / STEP), floori(z / STEP)))


# --- Was ist frei? ----------------------------------------------------------------------

## Grundrisse in der Nähe; neue sortiert es beim Fragen ein.
func _prints_near(x: float, z: float, margin: float) -> Array:
	while _prints_sorted < _footprints.size():
		_sort_in(_print_cells, _footprints[_prints_sorted].grow(4.0), PRINT_CELL, _footprints[_prints_sorted])
		_prints_sorted += 1
	return _footprints if margin > 4.0 else _print_cells.get(Vector2i(floori(x / PRINT_CELL), floori(z / PRINT_CELL)), [])


func is_free(x: float, z: float, margin := 0.5) -> bool:
	if ground_y(x, z) < 0.5:
		return false
	for rect: Rect2 in _prints_near(x, z, margin):
		if rect.grow(margin).has_point(Vector2(x, z)):
			return false
	return true


func _blocked(x: float, z: float, margin: float) -> bool:
	var in_new := is_new(x, z)
	if road_distance(x, z) < ROAD_FREE or (not in_new and minf(absf(x), absf(z)) < 3.5):
		return true
	if in_new and CLEAR.any(func(rect: Rect2) -> bool: return rect.has_point(Vector2(x, z))):
		return true
	return not is_free(x, z, margin)


# --- Bausteine ------------------------------------------------------------------------

## Blickt von den Bauplätzen aus auf die Höhe des Geländes.
func _spot(x: float, z: float, lift := 0.0) -> Vector3:
	return Vector3(x, ground_y(x, z) + lift, z)


func _print(x: float, z: float, wide: float, deep: float) -> void:
	_footprints.append(Rect2(x - wide / 2.0, z - deep / 2.0, wide, deep))


func _paint_box(color: Color, kind: int) -> Callable:
	return func(at: Transform3D, size: Vector3) -> void: _scenery.box(at, size, color, kind)


## Stehender Zylinder; bottom = Mitte der Unterkante.
func _round(bottom: Vector3, radius: float, height: float, look: Callable) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	_solid(shape, Transform3D(Basis.IDENTITY, bottom + Vector3(0, height / 2.0, 0)))
	if _visual:
		if look.is_valid():
			look.call(bottom, radius, height)
		_look.cast_round(bottom, radius - 0.05, height)


## Runde Sache auf dem Boden, etwas eingesunken.
func _drum(x: float, z: float, radius: float, height: float, look: Callable) -> void:
	_round(_spot(x, z, -DIRT), radius, height + DIRT, look)
	_print(x, z, radius * 2.0, radius * 2.0)


## Ring aus geraden Wandstücken; gaps: Nummern der Stücke, die fehlen. look(at, size)
func _ring_wall(middle: Vector3, radius: float, count: int, height: float, thick: float, gaps: Array, look: Callable) -> void:
	var long := 2.0 * radius * tan(PI / count) + 0.06
	for i in count:
		if i in gaps:
			continue
		var turn := TAU * i / count
		var out := Vector3(sin(turn), 0, cos(turn)) * (radius - thick / 2.0)
		_box(middle + out, Vector3(long, height, thick), look, turn)


## Schräge von a nach b (Lauffläche), nur nach oben oder unten geneigt entlang einer Achse
func _ramp(low: Vector3, high: Vector3, wide: float, look: Callable) -> void:
	var way := high - low
	var flat := Vector2(way.x, way.z).length()
	var turn := atan2(-way.x, -way.z)
	var tilt := atan2(way.y, flat)
	var at := Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, tilt)
	var size := Vector3(wide, 0.3, way.length())
	var middle := (low + high) / 2.0 - at.y * 0.15
	_box(middle - Vector3(0, 0.15, 0), size, look, turn, tilt)


# --- Orte -----------------------------------------------------------------------------

func _build_more() -> void:
	if _visual:
		_look = BigScenery.new(_scenery)
	_build_volcano()
	_build_airfield()
	_build_temple()
	_build_power()
	_build_fair()
	_build_swamp()
	_build_blocks()
	_build_farm()
	_build_castle()
	_build_camp()
	_build_wayside()


func _build_volcano() -> void:
	var floor_y := ground_y(CRATER.x, CRATER.y)
	if _visual:
		_look.lava(Vector3(CRATER.x, floor_y + 0.03, CRATER.y), 9.0)
		_look.smoke(Vector3(CRATER.x, floor_y + 22.0, CRATER.y))
		for stream: Array in [[-2.2, 46.0], [2.6, 52.0], [-0.9, 40.0]]: # erstarrte Lavaströme an der Flanke
			var way := Vector2.from_angle(stream[0])
			var points: Array[Vector3] = []
			for i in 9:
				var p := CRATER + way.rotated(sin(i * 1.3) * 0.06) * lerpf(25.0, 25.0 + stream[1] * 0.7, i / 8.0)
				points.append(_spot(p.x, p.y, 0.05))
			_look.lava_stream(points)
	# Basaltsäulen: im Krater und rund um den Berg
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 20
	for spot: Array in [[-314, -309, 4], [-296, -310, 3], [-313, -291, 3], [-334, -262, 6], [-356, -290, 5], [-350, -322, 6], [-318, -352, 6], [-286, -350, 5],
			[-262, -310, 5], [-268, -336, 6], [-298, -248, 5], [-322, -240, 4], [-360, -262, 4], [-240, -304, 4]]:
		for i: int in spot[2]:
			var off := Vector2.from_angle(TAU * i / spot[2] + rng.randf() * 0.5) * (1.35 if i > 0 else 0.0)
			_drum(spot[0] + off.x, spot[1] + off.y, 0.85, rng.randf_range(1.6, 4.6), func(at: Vector3, r: float, h: float) -> void: _look.basalt(at, r, h))
	for p: Array in [[-250, -262, 0.2], [-336, -226, 0.9], [-262, -290, 1.2]]: # Messgeräte und Kisten
		_prop(p[0], p[1], Vector3(2.2, 1.5, 1.2), func(at: Transform3D, size: Vector3) -> void: _look.machine(at, size, Color(0.85, 0.5, 0.12)), p[2])
	more_chests.append(_spot(-304, -312.5))
	more_chests.append(_spot(-316, -299))


func _build_airfield() -> void:
	var y := 2.4
	if _visual:
		_look.runway(Rect2(-206, -328, 124, 16), y + 0.02)
		_look.windsock(_spot(-200, -306))
	_prop(-200, -306, Vector3(0.2, 6.0, 0.2), _drawn_elsewhere())
	# Zwei Hallen, nach Süden offen
	for hall: Array in [[-178.0, Color(0.5, 0.56, 0.6), "1"], [-146.0, Color(0.6, 0.5, 0.42), "2"]]:
		var c := _spot(hall[0], -346, 0.0)
		var sheet := _paint_box(hall[1], BigScenery.Kind.RIBS)
		_box(c + Vector3(0, -DIRT, -7.8), Vector3(22, 6.0 + DIRT, 0.4), sheet)
		for s: float in [-1.0, 1.0]:
			_box(c + Vector3(s * 10.8, -DIRT, 0), Vector3(0.4, 6.0 + DIRT, 15.2), sheet)
			_box(c + Vector3(s * 8.3, -DIRT, 7.8), Vector3(5.0, 6.0 + DIRT, 0.4), sheet)
		_box(c + Vector3(0, 4.6, 7.8), Vector3(11.6, 1.4, 0.4), sheet)
		_gable(c + Vector3(0, 6.0, 0), 22.8, 16.8, 2.6, Color(0.36, 0.4, 0.44), hall[1], false)
		_print(c.x, c.z, 24, 18)
		if _visual:
			_look.hall_front(c, hall[2])
		more_chests.append(c + Vector3(-8.5, 0, -5.5))
		for box: Array in [[7.5, -5.5, 0.2], [8.0, -3.4, 0.0], [-8.6, 2.5, 0.4]]:
			_box(c + Vector3(box[0], 0, box[1]), Vector3.ONE * 1.5, _crate_look(), box[2])
	_plane_wreck(-178, -347, 0.25, Color(0.3, 0.46, 0.6), false)
	# Auf der Bahn ist einer liegengeblieben, sein Heck weiter hinten
	_plane_wreck(-150, -319, 1.9, Color(0.86, 0.5, 0.18), false)
	_plane_wreck(-126, -338, -0.7, Color(0.82, 0.8, 0.74), true)
	_plane_wreck(-196, -338, 2.6, Color(0.35, 0.48, 0.32), true)
	# Tower: Schaft und Kanzel
	_prop(-106, -340, Vector3(5, 10.5, 5), func(at: Transform3D, size: Vector3) -> void: _look.tower(at, size))
	_box(_spot(-106, -340, 10.5), Vector3(7.4, 3.6, 7.4), func(at: Transform3D, size: Vector3) -> void: _look.tower_cabin(at, size))
	# Tanklager, Koffer, Poller
	for i in 3:
		_drum(-88.0 - (i % 2) * 5.2, -334.0 - i * 4.6, 2.1, 3.4, func(at: Vector3, r: float, h: float) -> void: _look.tank(at, r, h))
	for p: Array in [[-118, -306, 0.3], [-100, -308, 1.2], [-130, -310, -0.4]]:
		_prop(p[0], p[1], Vector3(3.2, 1.3, 1.5), func(at: Transform3D, size: Vector3) -> void: _look.luggage(at, size), p[2])
	for x: float in [-190, -166, -142, -118, -94]:
		for z: float in [-329.5, -310.5]:
			_prop(x, z, Vector3(0.5, 0.9, 0.5), func(at: Transform3D, size: Vector3) -> void: _look.runway_lamp(at, size))


## Flugzeugwrack: Rumpf und Flügel fest. small: nur das Heck.
func _plane_wreck(x: float, z: float, turn: float, color: Color, small: bool) -> void:
	var base := _spot(x, z)
	var frame := Transform3D(Basis(Vector3.UP, turn), base)
	var long := 5.0 if small else 9.5
	_box(base + Vector3(0, -DIRT, 0), Vector3(2.1, 2.3 + DIRT, long), _drawn_elsewhere(), turn)
	_print(x, z, long, long)
	if not small:
		for s: float in [-1.0, 1.0]:
			_box(frame * Vector3(s * 4.2, 0.5 if s > 0.0 else 0.15, -0.8), Vector3(6.4, 0.5, 2.2), _drawn_elsewhere(), turn)
			_print((frame * Vector3(s * 4.2, 0, -0.8)).x, (frame * Vector3(s * 4.2, 0, -0.8)).z, 6, 6)
	else:
		_box(frame * Vector3(0, 2.0, long / 2.0 - 0.9), Vector3(0.3, 2.0, 1.6), _drawn_elsewhere(), turn)
	if _visual:
		_look.plane(frame, long, color, small)


func _build_temple() -> void:
	var base := _spot(PYRAMID.x, PYRAMID.y)
	for i in 4: # Stufen, 2,4 m hoch
		var wide := 28.0 - i * 6.0
		_box(base + Vector3(0, i * 2.4 - (DIRT if i == 0 else 0.0), 0), Vector3(wide, 2.4 + (DIRT if i == 0 else 0.0), wide),
				func(at: Transform3D, size: Vector3) -> void: _look.temple_step(at, size))
	_print(PYRAMID.x, PYRAMID.y, 30, 30)
	# Treppe auf der Südseite, vom Vorplatz bis ganz nach oben
	_ramp(base + Vector3(0, 0, 17.2), base + Vector3(0, 9.6, 4.9), 5.0, func(at: Transform3D, size: Vector3) -> void: _look.temple_stairs(at, size))
	_print(PYRAMID.x, PYRAMID.y + 16.0, 6, 5)
	for s: float in [-1.0, 1.0]: # Wangen neben der Treppe
		for i in 4:
			_box(base + Vector3(s * 3.1, i * 2.4, 15.0 - i * 3.0), Vector3(1.2, 2.9, 3.0), func(at: Transform3D, size: Vector3) -> void: _look.temple_step(at, size))
	# Schrein
	var top := base + Vector3(0, 9.6, 0)
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_box(top + Vector3(s.x * 2.9, 0, s.y * 2.9 - 0.9), Vector3(0.8, 3.0, 0.8), func(at: Transform3D, size: Vector3) -> void: _look.temple_step(at, size))
	_box(top + Vector3(0, 3.0, -0.9), Vector3(7.4, 0.5, 7.4), func(at: Transform3D, size: Vector3) -> void: _look.temple_step(at, size))
	_box(top + Vector3(0, 0, -2.6), Vector3(1.2, 1.9, 1.2), func(at: Transform3D, size: Vector3) -> void: _look.idol(at, size))
	more_chests.append(top + Vector3(1.6, 0, 0.2))
	# Säulen am Vorplatz, manche abgebrochen
	var tall := [4.6, 2.2, 4.6, 1.3, 3.4, 4.6, 1.7, 4.6, 2.8, 4.6]
	for i in 10:
		_drum(11.0 if i % 2 == 0 else 29.0, -297.0 + (i / 2) * 5.0, 0.7, tall[i], func(at: Vector3, r: float, h: float) -> void: _look.column(at, r, h, h > 4.0))
	for p: Array in [[2, -288, 0.5], [40, -290, -0.5], [-6, -304, 1.2], [46, -322, -1.4]]: # steinerne Köpfe
		_prop(p[0], p[1], Vector3(2.4, 3.6, 2.2), func(at: Transform3D, size: Vector3) -> void: _look.stone_head(at, size), p[2])
	for p: Array in [[-2, -334, 7, 0.0], [44, -334, 7, 0.2], [52, -290, 6, 1.4], [-14, -290, 6, 1.7], [6, -270, 5, 0.3], [-20, -302, 5, 1.5]]: # Mauerreste
		_sunk_prop(p[0], p[1], Vector3(p[2], 2.6, 1.0), func(at: Transform3D, size: Vector3) -> void: _look.ruin(at, size), p[3])


func _build_power() -> void:
	for tower: Array in [[66.0, -226.0, 3], [98.0, -224.0, 9]]: # Kühltürme, innen hohl, mit Tor
		var c := _spot(tower[0], tower[1])
		var wall := func(at: Transform3D, size: Vector3) -> void: _look.cooling_wall(at, size)
		_ring_wall(c - Vector3(0, DIRT, 0), 10.0, 16, 7.0 + DIRT, 0.5, [tower[2], (tower[2] + 8) % 16], wall)
		_ring_wall(c + Vector3(0, 7.0, 0), 9.6, 16, 7.0, 0.5, [], _drawn_elsewhere())
		_ring_wall(c + Vector3(0, 14.0, 0), 8.9, 16, 9.0, 0.5, [], _drawn_elsewhere())
		for i: int in [tower[2], (tower[2] + 8) % 16]: # Sturz über dem Tor
			var turn := TAU * i / 16
			_box(c + Vector3(sin(turn) * 9.75, 3.0, cos(turn) * 9.75), Vector3(4.0, 4.0, 0.5), wall, turn)
		_print(c.x, c.z, 21, 21)
		if _visual:
			_look.cooling_tower(c)
		more_chests.append(c + Vector3(0, 0, 0))
		for i in 4:
			var at := c + Vector3(5.6, 0, 0).rotated(Vector3.UP, TAU * i / 4.0 + 0.4)
			_box(at, Vector3(1.6, 1.4, 1.6), func(place: Transform3D, size: Vector3) -> void: _look.machine(place, size, Color(0.3, 0.52, 0.44)), TAU * i / 4.0)
	# Schornstein
	_prop(113, -212, Vector3(2.8, 30, 2.8), func(at: Transform3D, size: Vector3) -> void: _look.chimney(at, size))
	# Umspannwerk: Trafos und Masten
	for p: Array in [[82, -234], [82, -227], [82, -208.5], [90, -208.5], [112, -228]]:
		_prop(p[0], p[1], Vector3(3.0, 2.5, 2.2), func(at: Transform3D, size: Vector3) -> void: _look.transformer(at, size))
	for p: Array in [[56, -210], [112, -180]]:
		_prop(p[0], p[1], Vector3(0.9, 11, 0.9), func(at: Transform3D, size: Vector3) -> void: _look.pylon(at, size))
	# Rohre: eines als Deckung am Boden, eines hoch zur Halle
	for p: Array in [[62, -207, 9.0, 0.0], [92, -182, 8.0, 0.0], [110, -204.5, 7.0, 0.1]]:
		_prop(p[0], p[1], Vector3(p[2], 1.3, 1.3), func(at: Transform3D, size: Vector3) -> void: _look.pipe(at, size), p[3])
	_box(_spot(98, -206.6, 4.2), Vector3(1.2, 1.2, 15.4), func(at: Transform3D, size: Vector3) -> void: _look.pipe(at, size))
	for z: float in [-202.5, -211.0]:
		_prop(98, z, Vector3(0.5, 4.2, 0.5), func(at: Transform3D, size: Vector3) -> void: _look.beam(at, size))
	for p: Array in [[52, -182, 0.2], [60, -180, -0.1], [88, -176, 0.1], [96, -178, -0.2], [70, -214, 0.9], [106, -184, 1.5], [54, -236, 0.7], [112, -238, -0.7]]:
		_prop(p[0], p[1], Vector3(3.2, 1.15, 0.7), func(at: Transform3D, size: Vector3) -> void: _look.barrier(at, size), p[2])


func _build_fair() -> void:
	# Riesenrad: zwei feste Stützen, Rad hoch über den Köpfen
	var wheel := _spot(-52, -230)
	for s: float in [-1.0, 1.0]:
		_box(wheel + Vector3(0, -DIRT, s * 2.4), Vector3(1.6, 15.4 + DIRT, 1.0), func(at: Transform3D, size: Vector3) -> void: _look.wheel_leg(at, size))
	_print(-52, -230, 8, 8)
	_box(wheel + Vector3(0, -DIRT, 0), Vector3(5.0, 0.9 + DIRT, 3.0), _paint_box(Color(0.62, 0.45, 0.28), BigScenery.Kind.FLOOR))
	if _visual:
		_look.ferris_wheel(wheel + Vector3(0, 15.0, 0), 11.2)
	# Karussell
	var carousel := _spot(-80, -222)
	_round(carousel - Vector3(0, DIRT, 0), 1.0, 6.6, _drawn_elsewhere())
	for i in 6:
		var turn := TAU * i / 6.0
		_box(carousel + Vector3(cos(turn) * 3.8, 0, -sin(turn) * 3.8), Vector3(0.6, 1.7, 1.5), func(at: Transform3D, size: Vector3) -> void: _look.horse(at, size, i), turn)
	_print(carousel.x, carousel.z, 11, 11)
	if _visual:
		_look.carousel(carousel)
	# Zirkuszelt mit zwei Eingängen
	var tent := _spot(-82, -176)
	_ring_wall(tent - Vector3(0, DIRT, 0), 9.0, 12, 3.4 + DIRT, 0.3, [0, 5], func(at: Transform3D, size: Vector3) -> void: _look.tent_wall(at, size))
	var roof := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for i in 12:
		points.append(Vector3(sin(TAU * (i + 0.5) / 12.0), 0, cos(TAU * (i + 0.5) / 12.0)) * 9.6)
		points.append(Vector3(sin(TAU * i / 12.0) * 1.2, 5.2, cos(TAU * i / 12.0) * 1.2))
	roof.points = points
	_solid(roof, Transform3D(Basis.IDENTITY, tent + Vector3(0, 3.4, 0)))
	_print(tent.x, tent.z, 20, 20)
	if _visual:
		_look.tent_roof(tent + Vector3(0, 3.4, 0), 9.6, 5.2)
	more_chests.append(tent)
	for p: Vector2 in [Vector2(-5, 3), Vector2(4, -4)]:
		_drum(tent.x + p.x, tent.z + p.y, 1.1, 0.9, func(at: Vector3, r: float, h: float) -> void: _look.podium(at, r, h))
	# Achterbahn: feste Stützen, die Schienen hoch oben, das letzte Stück fehlt
	var track: Array[Vector3] = []
	for p: Array in [[-96, -240, 4.6], [-88, -248, 7.0], [-76, -252, 10.5], [-62, -251, 12.5], [-48, -250, 10.0], [-36, -247, 6.5], [-27, -240, 5.0], [-23, -230, 7.5], [-22, -220, 9.0]]:
		track.append(_spot(p[0], p[1], p[2]))
	for i in track.size():
		_prop(track[i].x, track[i].z, Vector3(0.7, track[i].y - ground_y(track[i].x, track[i].z), 0.7), func(at: Transform3D, size: Vector3) -> void: _look.beam(at, size))
	if _visual:
		_look.coaster(track)
	_prop(-30, -216, Vector3(2.0, 1.5, 3.4), func(at: Transform3D, size: Vector3) -> void: _look.coaster_car(at, size), 0.7) # abgestürzter Wagen
	# Buden entlang der Gasse
	for s: Array in [[-44, -199, 0.0, RUST], [-54, -213, 0.1, CONTAINERS[1]], [-66, -198, -0.1, CONTAINERS[3]], [-68, -215, 0.05, CONTAINERS[2]], [-42, -213, -0.15, CONTAINERS[3]], [-92, -207, 1.1, RUST]]:
		_prop(s[0], s[1], Vector3(3.0, 1.0, 1.4), func(_at: Transform3D, _size: Vector3) -> void: _scenery.stall(s[0], s[1], ground_y(s[0], s[1]), s[2], s[3]), s[2])
		_prop(s[0], s[1], Vector3(3.6, 0.15, 2.2), _drawn_elsewhere(), s[2], 2.5)
		for k: float in [-1.0, 1.0]:
			_prop(s[0] + cos(s[2]) * 1.5 * k, s[1] - sin(s[2]) * 1.5 * k, Vector3(0.15, 2.5, 0.15), _paint_box(TRIM_WOOD, BigScenery.Kind.WOOD), s[2])
	for p: Array in [[-58, -190, 0], [-63, -187, 1], [-56, -185, 2]]: # Tassenkarussell
		_drum(p[0], p[1], 1.5, 1.2, func(at: Vector3, r: float, h: float) -> void: _look.teacup(at, r, h, p[2]))


func _build_swamp() -> void:
	if _visual:
		for pool: Array in POOLS:
			_look.pool(_spot(pool[0], pool[1], 0.03), pool[2])
		for walk: Array in [[Vector2(-238, -200), Vector2(-214, -208)], [Vector2(-206, -214), Vector2(-178, -206)], [Vector2(-226, -226), Vector2(-194, -224)]]:
			_look.boardwalk(_spot(walk[0].x, walk[0].y, 0.1), _spot(walk[1].x, walk[1].y, 0.1))
	# Hütten auf Stelzen, unten kann man durch
	for hut: Array in [[-230.0, -212.0, 1.0], [-192.0, -212.0, -1.0], [-208.0, -234.0, 1.0]]:
		_stilt_hut(hut[0], hut[1], hut[2])
	for p: Array in [[-214, -196, 0.4], [-184, -222, 2.2], [-246, -218, 1.1]]: # Kähne
		_prop(p[0], p[1], Vector3(1.6, 0.9, 4.2), func(at: Transform3D, size: Vector3) -> void: _look.barge(at, size), p[2])
	for p: Array in [[-198, -190], [-236, -190], [-176, -194], [-218, -218], [-200, -226], [-244, -206], [-166, -212], [-190, -240], [-252, -186], [-164, -192]]:
		_drum(p[0], p[1], 0.45, 3.9, func(at: Vector3, r: float, h: float) -> void: _look.big_mushroom(at, r, h - 0.9)) # Riesenpilze
	_drum(-212, -182, 1.1, 1.2, func(at: Vector3, r: float, h: float) -> void: _look.cauldron(at, r, h))


const POOLS: Array = [[-226, -203, 9.0], [-196, -208, 9.0], [-213, -224, 8.0], [-180, -200, 6.0], [-186, -228, 7.0], [-246, -210, 7.0], [-236, -232, 6.0], [-208, -162, 5.0]]


func _stilt_hut(x: float, z: float, side: float) -> void:
	var c := _spot(x, z, 2.5)
	var wood := Color(0.4, 0.32, 0.22)
	var plank := _paint_box(wood, BigScenery.Kind.WOOD)
	_box(c - Vector3(0, 0.3, 0), Vector3(8.0, 0.3, 8.0), _paint_box(Color(0.48, 0.38, 0.26), BigScenery.Kind.FLOOR))
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_box(c + Vector3(s.x * 3.6, -3.0, s.y * 3.6), Vector3(0.35, 2.75, 0.35), plank)
	# Rampe auf der Türseite (Osten oder Westen)
	_ramp(Vector3(x + side * 8.4, ground_y(x + side * 8.4, z + 2.9), z + 2.9), c + Vector3(side * 3.9, 0, 2.9), 1.8, func(at: Transform3D, size: Vector3) -> void: _look.plank_ramp(at, size))
	_print(x + side * 2.0, z, 13.0, 9.0)
	# Stube: kleiner als die Plattform, davor bleibt eine Veranda
	var room := c - Vector3(side * 0.9, 0, 0)
	_wall(room + Vector3(0, 0, -3.0), 5.6, true, 2.6, [], plank)
	_wall(room + Vector3(0, 0, 1.6), 5.6, true, 2.6, [[0.0, 1.4, 1.1, 2.0]], plank)
	_wall(room + Vector3(-side * 2.65, 0, -0.7), 4.3, false, 2.6, [], plank)
	_wall(room + Vector3(side * 2.65, 0, -0.7), 4.3, false, 2.6, [[0.0, 1.5, 0.0, 2.2]], plank)
	_gable(room + Vector3(0, 2.6, -0.7), 6.6, 6.0, 2.2, Color(0.24, 0.3, 0.14), wood, true)
	more_chests.append(room + Vector3(-side * 1.6, 0, -2.0))


func _build_blocks() -> void:
	# Spielplatz zwischen den Häusern
	_prop(-300, -124, Vector3(1.3, 2.0, 1.3), func(at: Transform3D, size: Vector3) -> void: _look.slide(at, size))
	_prop(-304, -128, Vector3(3.0, 0.9, 3.0), func(at: Transform3D, size: Vector3) -> void: _look.sandbox(at, size))
	_prop(-296, -130, Vector3(3.6, 2.4, 0.3), func(at: Transform3D, size: Vector3) -> void: _look.wall_art(at, size))
	# Garagenhof
	for i in 5:
		_prop(-354.0 + i * 3.4, -131.5, Vector3(3.3, 2.5, 5.0), func(at: Transform3D, size: Vector3) -> void: _look.garage(at, size, i))
	for car: Array in [[-322, -160, 1.5], [-312, -152, 1.6], [-346, -126, 0.1], [-312, -98, 1.7], [-300, -113, 0.1], [-330, -130, 0.1]]:
		_prop(car[0], car[1], Vector3(4.2, 1.2, 1.9), func(_at: Transform3D, _size: Vector3) -> void: _scenery.wreck(car[0], car[1], ground_y(car[0], car[1]), car[2], absi(int(car[0] + car[1]))), car[2])
		_prop(car[0], car[1], Vector3(2.2, 0.8, 1.7), _drawn_elsewhere(), car[2], 1.2)
	for p: Array in [[-328, -142], [-328, -102], [-306, -134], [-306, -106], [-346, -96]]: # Müllcontainer
		_prop(p[0], p[1], Vector3(2.4, 1.5, 1.3), func(at: Transform3D, size: Vector3) -> void: _look.bin(at, size))
	for z: float in [-162, -138, -94]: # Laternen
		_prop(-325, z, Vector3(0.25, 5.2, 0.25), func(at: Transform3D, size: Vector3) -> void: _look.street_lamp(at, size))
	for m: Array in [[-318, -172, 7, 0.5], [-300, -84, 7, 0.5], [-352, -98, 0.5, 6], [-276, -118, 0.5, 7]]:
		var size := Vector3(m[2], 1.5, m[3])
		_prop(m[0], m[1], size, func(at: Transform3D, full: Vector3) -> void: _look.concrete_wall(at, full))


func _build_farm() -> void:
	if _visual:
		for field: Array in FIELDS:
			_look.crops(field[0], field[1], self)
		for i in 26: # was der Koppel ihren Namen gibt
			var a := i * 2.4
			var p := Vector2(-206, -22) + Vector2(cos(a), sin(a)) * (6.0 + i * 1.1)
			if is_free(p.x, p.y, 0.6):
				_look.cowpat(_spot(p.x, p.y, 0.02), i)
	for p: Array in [[-172, -48, 11.0], [-166.5, -48, 9.0]]: # Silos
		_drum(p[0], p[1], 2.3, p[2], func(at: Vector3, r: float, h: float) -> void: _look.silo(at, r, h))
	_drum(-244, -24, 3.0, 9.5, func(at: Vector3, r: float, h: float) -> void: _look.windmill(at, r, h)) # Windmühle
	for cow: Array in [[-208, -28, 0.3], [-214, -20, 1.9], [-200, -16, -0.8], [-212, -36, 2.7], [-198, -26, 1.2], [-232, -12, 0.6]]:
		_prop(cow[0], cow[1], Vector3(0.9, 1.5, 2.3), func(at: Transform3D, size: Vector3) -> void: _look.cow(at, size, int(cow[0])), cow[2])
	# Zaun mit Lücken
	for f: Array in [[-214, -46, 8, 0], [-204, -46, 7, 0], [-220, -12, 7, 0], [-196, -8, 7, 0], [-184, -22, 7, 1], [-184, -12, 6, 1], [-232, -38, 7, 1]]:
		var size := Vector3(f[2], 1.15, 0.2) if f[3] == 0 else Vector3(0.2, 1.15, f[2])
		_prop(f[0], f[1], size, func(at: Transform3D, full: Vector3) -> void: _look.fence(at, full))
	for h: Array in [[-178, -28, 0.3], [-176, -30.5, 0.1], [-202, 10, 1.1], [-170, 36, 0.5], [-218, -60, 0.8], [-214, -92, 0.2], [-152, 8, 1.3], [-240, 8, 0.4]]:
		_prop(h[0], h[1], Vector3(2.4, 1.4, 1.6), func(at: Transform3D, size: Vector3) -> void: _scenery.hay(at, size), h[2])
	_prop(-200, -40, Vector3(2.6, 0.8, 1.0), func(at: Transform3D, size: Vector3) -> void: _scenery.trough(at, size))
	_prop(-172, -20, Vector3(1.9, 2.3, 3.6), func(at: Transform3D, size: Vector3) -> void: _look.tractor(at, size), 0.5)
	# Mais, mannshoch: Deckung in Reihen
	for row in 4:
		for k in 3:
			if (row + k) % 4 != 3:
				_prop(-243.0 + (k - 1) * 8.4, -80.0 + row * 8.0, Vector3(7.0, 2.3, 1.1), func(at: Transform3D, size: Vector3) -> void: _look.corn(at, size))


func _build_castle() -> void:
	var c := _spot(CASTLE_AT.x, CASTLE_AT.y)
	var stone := func(at: Transform3D, size: Vector3) -> void: _look.castle_wall(at, size)
	const R := 20.0
	const H := 5.5
	# Ringmauer: Tor im Norden, Breschen im Osten und Westen. [Mitte längs, Länge]
	for part: Array in [["n", -11.0, 16.0], ["n", 11.0, 16.0], ["s", 0.0, 40.0], ["o", -8.0, 22.0], ["o", 13.0, 12.0], ["w", -13.0, 12.0], ["w", 7.0, 24.0]]:
		var flat: bool = part[0] in ["n", "s"]
		var out := Vector3(0, 0, -R if part[0] == "n" else R) if flat else Vector3(-R if part[0] == "w" else R, 0, 0)
		var at := c + out + (Vector3(part[1], 0, 0) if flat else Vector3(0, 0, part[1]))
		_box(at - Vector3(0, 1.5, 0), Vector3(part[2], H + 1.5, 1.8) if flat else Vector3(1.8, H + 1.5, part[2]), stone)
		_print(at.x, at.z, part[2] if flat else 1.8, 1.8 if flat else part[2])
		var steps := int(part[2] / 2.2)
		for i in steps: # Zinnen außen
			var along := (i - (steps - 1) / 2.0) * 2.2
			_box(at + Vector3(0, H, 0) + out.normalized() * 0.65 + (Vector3(along, 0, 0) if flat else Vector3(0, 0, along)), Vector3(1.1, 0.95, 0.5) if flat else Vector3(0.5, 0.95, 1.1), stone)
	_box(c + Vector3(0, 4.0, -R), Vector3(6.4, 1.5, 1.8), stone) # Torbogen
	# Ecktürme
	for s: Array in [[-1.0, -1.0, 6.5, false], [1.0, -1.0, 9.5, true], [-1.0, 1.0, 9.5, true], [1.0, 1.0, 9.5, false]]:
		var at := c + Vector3(s[0] * R, -1.5, s[1] * R)
		_box(at, Vector3(5.4, s[2] + 1.5, 5.4), stone)
		_print(at.x, at.z, 5.4, 5.4)
		if s[3] and _visual:
			_look.tower_roof(at + Vector3(0, s[2] + 1.5, 0), 4.2)
		elif not s[3]:
			for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				_box(at + Vector3(k.x * 2.1, s[2] + 1.5, k.y * 2.1), Vector3(1.2, 1.0, 1.2), stone)
	# Aufgang zum Wehrgang, innen an der Südmauer
	_ramp(c + Vector3(-14.6, 0, R - 2.2), c + Vector3(-5.6, H, R - 2.2), 2.2, func(at: Transform3D, size: Vector3) -> void: _look.plank_ramp(at, size))
	_box(c + Vector3(-3.9, H - 0.4, R - 2.0), Vector3(3.6, 0.4, 2.6), _paint_box(Color(0.42, 0.32, 0.22), BigScenery.Kind.FLOOR))
	_print(c.x - 9.0, c.z + R - 2.2, 14, 2.6)
	more_chests.append(c + Vector3(12.0, H, R - 0.2))
	# Brunnen und Karren im Hof
	_drum(c.x + 9.0, c.z - 6.0, 1.3, 1.0, func(at: Vector3, r: float, h: float) -> void: _look.well(at, r, h))
	_prop(c.x - 10.0, c.z - 8.0, Vector3(1.8, 1.4, 3.0), func(at: Transform3D, size: Vector3) -> void: _look.cart(at, size), 0.6)
	_prop(c.x - 12.0, c.z + 4.0, Vector3.ONE * 1.5, _crate_look(), 0.3)
	# Friedhof vor der Westmauer
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 21
	for row in 4:
		for k in 5:
			if rng.randf() < 0.12:
				continue
			var x := -345.0 + row * 4.0 + rng.randf_range(-0.4, 0.4)
			var z := 34.0 + k * 5.0 + rng.randf_range(-0.4, 0.4)
			_sunk_prop(x, z, Vector3(0.3, rng.randf_range(1.1, 1.5), 1.0), func(at: Transform3D, size: Vector3) -> void: _look.tombstone(at, size), rng.randf_range(-0.2, 0.2))
	_sunk_prop(-341, 62, Vector3(4.2, 3.2, 5.0), func(at: Transform3D, size: Vector3) -> void: _look.crypt(at, size), 0.1)
	_box(_spot(-341, 62, 3.1), Vector3(3.6, 1.2, 4.2), _drawn_elsewhere(), 0.1)
	for p: Array in [[-350, 30], [-349, 56], [-329, 28], [-280, 26], [-276, 74], [-322, 84], [-352, 74]]:
		_dead_tree(p[0], p[1], 1.2)


func _build_camp() -> void:
	for t: Array in [[-196, 98, 0.4, 0], [-206, 103, 1.3, 1], [-216, 100, -0.5, 2], [-226, 104, 0.9, 3], [-238, 98, 0.2, 1], [-180, 98, 1.7, 2], [-170, 102, 0.6, 0], [-246, 90, 1.2, 3], [-214, 84, 0.3, 0]]:
		var base := _spot(t[0], t[1], -0.15)
		var shape := ConvexPolygonShape3D.new()
		shape.points = PackedVector3Array([Vector3(-1.6, 0, -2), Vector3(1.6, 0, -2), Vector3(-1.6, 0, 2), Vector3(1.6, 0, 2), Vector3(0, 2.2, -2), Vector3(0, 2.2, 2)])
		_solid(shape, Transform3D(Basis(Vector3.UP, t[2]), base))
		_print(t[0], t[1], 4.4, 4.4)
		if _visual:
			_look.tent(Transform3D(Basis(Vector3.UP, t[2]), base), t[3])
	for v: Array in [[-224, 80, 0.2, 0], [-180, 82, 1.4, 1], [-172, 92, 0.1, 2], [-250, 100, 0.8, 3]]: # Wohnwagen
		_prop(v[0], v[1], Vector3(5.2, 2.6, 2.2), func(at: Transform3D, size: Vector3) -> void: _look.caravan(at, size, v[3]), v[2])
	for p: Array in [[-188, 104, 0], [-200, 110, 1], [-212, 109, 2], [-232, 110, 0], [-176, 108, 1], [-244, 107, 2]]: # Sonnenschirme
		_prop(p[0], p[1], Vector3(0.16, 2.7, 0.16), func(at: Transform3D, size: Vector3) -> void: _look.parasol(at, size, p[2]))
	for p: Array in [[-208, 92, 0.3], [-190, 90, -0.4], [-232, 97, 1.0]]: # Picknicktische
		_prop(p[0], p[1], Vector3(2.2, 0.85, 1.7), func(at: Transform3D, size: Vector3) -> void: _look.picnic(at, size), p[2])
	_drum(-200, 91, 0.9, 0.45, func(at: Vector3, r: float, h: float) -> void: _look.campfire(at, r, h))
	_prop(-222, 112, Vector3(1.7, 0.9, 4.0), func(at: Transform3D, size: Vector3) -> void: _look.barge(at, size), 1.2)


## Kleines zwischen den Orten, damit man auch unterwegs etwas findet.
func _build_wayside() -> void:
	# Tankstelle an der Kreuzung zum Wald
	var c := _spot(-152, -130)
	_box(c + Vector3(0, 4.0, 0), Vector3(11, 0.6, 7), func(at: Transform3D, size: Vector3) -> void: _look.canopy_roof(at, size))
	for s: float in [-1.0, 1.0]:
		_prop(c.x + s * 4.4, c.z, Vector3(0.5, 4.0, 0.5), func(at: Transform3D, size: Vector3) -> void: _look.beam(at, size))
		_prop(c.x + s * 1.7, c.z, Vector3(0.9, 1.7, 0.6), func(at: Transform3D, size: Vector3) -> void: _look.pump(at, size))
	# Wassertürme: Sockel und Kessel
	for p: Array in [[-38, -270], [-344, 4]]:
		for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			_sunk_prop(p[0] + s.x * 1.7, p[1] + s.y * 1.7, Vector3(0.35, 7.0, 0.35), func(at: Transform3D, size: Vector3) -> void: _look.beam(at, size), 0.0)
		_round(_spot(p[0], p[1], 6.6), 2.5, 4.4, func(at: Vector3, r: float, h: float) -> void: _look.water_tank(at, r, h - 1.2))
	# Steinkreise
	for p: Array in [[-268, -78], [100, -268], [-360, -90]]:
		for i in 7:
			var at := Vector2(p[0], p[1]) + Vector2.from_angle(TAU * i / 7.0) * 6.0
			_sunk_prop(at.x, at.y, Vector3(1.3, 2.4 + (i * 7 % 3) * 0.5, 0.8), _rock_look(ROCK, Biome.FOREST), -TAU * i / 7.0 + PI / 2.0)
		_sunk_prop(p[0], p[1], Vector3(2.2, 0.9, 1.3), _rock_look(ROCK, Biome.FOREST), 0.4)
	# Hochsitze, Holzstapel
	for p: Array in [[-112, -150], [-276, -228], [-236, 60], [-10, -250]]:
		_sunk_prop(p[0], p[1], Vector3(1.9, 3.4, 1.9), func(at: Transform3D, size: Vector3) -> void: _look.lookout(at, size), 0.3)
		_box(_spot(p[0], p[1], 5.2), Vector3(2.5, 0.3, 2.5), _drawn_elsewhere(), 0.3)
	for p: Array in [[-94, -146, 0.3], [-246, -130, 1.1], [-356, -8, 0.0], [-140, -214, 0.6], [-60, -140, 1.3], [106, -284, 0.4]]:
		for i in 3:
			_prop(p[0], p[1], Vector3(4.6, 0.8, 0.9), func(at: Transform3D, size: Vector3) -> void: _scenery.log_in(at, size, false), p[2], 0.0 if i == 0 else i * 0.8 - 0.1)


# --- Bewuchs und Deckung im neuen Land ------------------------------------------------------

## Sieht es hier nach neuem Land aus und ist Platz?
func _plantable(x: float, z: float, margin: float) -> bool:
	return is_new(x, z) and ground_y(x, z) > 0.8 and not _blocked(x, z, margin) and not _at_entrance(x, z) and hard_at(x, z) == 0.0


func _scatter() -> void:
	super._scatter()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 22
	# So dicht stehen Bäume und Kleines je Gebiet, ab VOLCANO
	var density: Array[float] = [0.22, 0.14, 0.85, 0.06, 0.1, 0.55, 0.12, 0.1, 0.24, 0.16, 0.3]
	for i in 3600:
		var x := rng.randf_range(-378.0, 118.0)
		var z := rng.randf_range(-378.0, 120.0)
		var turn := rng.randf() * TAU
		var size := rng.randf_range(0.8, 1.3)
		var roll := rng.randf()
		var luck := rng.randf()
		if not is_new(x, z):
			continue
		var region: int = biome_at(x, z)
		if luck > (density[region - VOLCANO] if region >= VOLCANO else 0.8) or not _plantable(x, z, 1.4):
			continue
		_grow(region, x, z, size, roll, turn)


func _grow(region: int, x: float, z: float, size: float, roll: float, turn: float) -> void:
	var y := ground_y(x, z)
	if roll > 0.93:
		_prop(x, z, Vector3.ONE * 1.5, _crate_look(), turn)
		return
	match region:
		VOLCANO:
			if roll < 0.3:
				_dead_tree(x, z, size)
			else:
				_prop(x, z, Vector3(2.4, 1.7, 2.0) * size, _rock_look(DARK_STONE, Biome.DESERT), turn)
		TEMPLE, CAMP:
			if roll < 0.8:
				_trunk(x, y, z, 3.0 * size, 0.42 * size)
				if _visual:
					_look.palm(x, y, z, size)
			else:
				_prop(x, z, Vector3(2.0, 1.5, 1.8) * size, _rock_look(TEMPLE_STONE, Biome.FOREST), turn)
		SWAMP:
			if roll < 0.7:
				_dead_tree(x, z, size)
			else:
				_prop(x, z, Vector3(2.0, 1.2, 1.8) * size, _rock_look(ROCK.darkened(0.2), Biome.FOREST), turn)
		CASTLE:
			if roll < 0.55:
				_dead_tree(x, z, size)
			else:
				_prop(x, z, Vector3(2.2, 1.6, 1.8) * size, _rock_look(DARK_STONE.lightened(0.1), Biome.FOREST), turn)
		Biome.FOREST:
			if roll < 0.84:
				_pine(x, y, z, size, false)
			else:
				_prop(x, z, Vector3(2.2, 1.6, 1.8) * size, _rock_look(ROCK, Biome.FOREST), turn)
		_:
			if roll < 0.75:
				_tree(x, y, z, size)
			else:
				_prop(x, z, Vector3(2.0, 1.5, 1.8) * size, _rock_look(ROCK, Biome.FOREST), turn)


## Kahler Baum: fester Stamm, die Äste hoch über den Köpfen.
func _dead_tree(x: float, z: float, size: float) -> void:
	var y := ground_y(x, z)
	_trunk(x, y, z, 2.8 * size, 0.45 * size)
	if _visual:
		_look.dead_tree(x, y, z, size)


## Mannshohe Deckung auf einem lockeren Raster, je Gebiet anders. Auf freiem Feld steht sie dichter als zwischen den Häusern.
func _build_cover() -> void:
	super._build_cover()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 23
	const GAP := 19.0
	for iz in 26:
		for ix in 26:
			var x := -376.0 + ix * GAP + rng.randf_range(-6.0, 6.0)
			var z := -376.0 + iz * GAP + rng.randf_range(-6.0, 6.0)
			var turn := rng.randf() * TAU
			var tone := rng.randi() % 4
			var size := rng.randf_range(0.85, 1.1)
			if x > 120.0 or z > 118.0 or not _plantable(x, z, 3.4):
				continue
			_cover_at(biome_at(x, z), x, z, turn, tone, size)


func _cover_at(region: int, x: float, z: float, turn: float, tone: int, size: float) -> void:
	match region:
		VOLCANO:
			_sunk_prop(x, z, Vector3(4.6, 3.8, 3.2) * size, _rock_look(DARK_STONE, Biome.DESERT), turn)
		TEMPLE:
			_sunk_prop(x, z, Vector3(5.0, 3.4, 1.3) * size, func(at: Transform3D, full: Vector3) -> void: _look.ruin(at, full), turn)
		POWER, AIRFIELD:
			_sunk_prop(x, z, Vector3(6, 2.6, 2.5), _container_look(CONTAINERS[tone]), turn)
		FAIR:
			_sunk_prop(x, z, Vector3(5.0, 2.8, 2.3), func(at: Transform3D, full: Vector3) -> void: _look.show_wagon(at, full, tone), turn)
		BLOCKS:
			_sunk_prop(x, z, Vector3(5.4, 2.4, 0.5), func(at: Transform3D, full: Vector3) -> void: _look.concrete_wall(at, full), turn)
		SWAMP, CASTLE:
			_sunk_prop(x, z, Vector3(4.4, 3.6, 3.0) * size, _rock_look(DARK_STONE.lightened(0.08), Biome.FOREST), turn)
		CAMP:
			_sunk_prop(x, z, Vector3(4.0, 3.0, 2.8) * size, _rock_look(Color(0.68, 0.6, 0.48), Biome.DESERT), turn)
		Biome.FOREST:
			_sunk_prop(x, z, Vector3(4.6, 4.0, 3.2) * size, _rock_look(ROCK, Biome.FOREST), turn)
		FARM:
			_sunk_prop(x, z, Vector3(4.8, 2.8, 2.6), func(at: Transform3D, full: Vector3) -> void: _look.haystack(at, full), turn)
		_:
			if tone == 0:
				_sunk_prop(x, z, Vector3(4.4, 3.8, 3.0) * size, _rock_look(ROCK, Biome.FOREST), turn)
			else:
				_sunk_prop(x, z, Vector3(5.4, 3.6, 2.2), func(at: Transform3D, full: Vector3) -> void: _scenery.hedge(at, full, HEDGE), turn)
