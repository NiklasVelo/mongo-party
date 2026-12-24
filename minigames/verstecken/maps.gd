extends RefCounted
## Karten für Verstecken: Bauernhof (die ursprüngliche), Wald und Stadt.
##
## Welche Karte drankommt, bestimmt der Server über GameManager.round_seed (wird beim
## Rundenstart ausgelost und an alle Clients geschickt, auch an später Verbundene). Jeder
## Rechner baut dieselbe Karte daraus mit fester Saat, die Layouts sind also überall gleich.
## Mit `--map hof|wald|stadt` (Server und alle Clients) lässt sich eine Karte erzwingen.
##
## Jede Karte ist ein Quadrat mit Kantenlänge 2 * half, Startplätze in der Mitte (8 x 8 m frei),
## und ringsum eine unsichtbare, 40 m hohe Wand ohne Mesh (build_boundary), damit niemand von
## der Karte springt. Test: tools/verstecken_karten_test.tscn, tools/verstecken_wand_test.tscn.
##
## Große Hindernisse (Gebäude, Silo, Hochsitz, Felsbrocken, Stämme, Brunnen) entstehen mit big()
## als Objekte, in die man sich auch verwandeln kann (props.gd, add_extra).

const Props := preload("res://minigames/verstecken/props.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")

const IDS: Array[String] = ["hof", "wald", "stadt"]
const NAMES: Array[String] = ["Bauernhof", "Wald", "Stadt"] # loc
## Unsichtbare Wand: Höhe und Dicke (Zäune und Mauern am Rand sind höchstens 2,5 m hoch)
const WALL_HEIGHT := 40.0
const WALL_THICKNESS := 2.0
## Halbe Kantenlänge jeder Karte (alle gleich groß): 78,4 x 78,4 m, das 1,5-fache der früheren 64 x 64 m.
## Boden, Wege, Zaun, Wand, Verteilung und Umland richten sich danach; feste Plätze (Häuser …) stehen unten je Karte.
const HALF_SIZE := 39.2
## Innerer Teil jeder Karte (halbe Kante). Der Streifen darum hat ein Drittel der Fläche und bekommt jedes dritte
## verteilte Objekt: Sonst ziehen die Häufchen alles zur Mitte, und am Rand gäbe es kaum Verstecke.
const INNER_HALF := 32.0
## Mitte bleibt frei für die Startplätze
const START_AREA := Rect2(-4, -4, 8, 8)

var world: Node3D
var half := HALF_SIZE


func _init(p_world: Node3D) -> void:
	world = p_world


## Index der Karte aus dem gemeinsamen Zufallswert der Runde; `forced` (Kennung) hat Vorrang.
static func pick(random: int, forced := "") -> int:
	if IDS.has(forced):
		return IDS.find(forced)
	return posmod(random, IDS.size())


## Baut die Karte in `world`. Ergebnis: { "id", "name", "half", "prop_spots" }
## (prop_spots = verteilte Objekte, Ziele für die Testbots).
func build(index: int) -> Dictionary:
	var spots: Array[Vector3] = []
	Props.clear_extra()
	match index:
		1: spots = _build_forest()
		2: spots = _build_city()
		_:
			index = 0
			spots = _build_farm()
	build_boundary()
	return { "id": IDS[index], "name": NAMES[index], "half": half, "prop_spots": spots }


## Unsichtbare, rundum geschlossene Wand knapp außerhalb des Randes (ohne Mesh), damit niemand
## über Zaun oder Mauer von der Karte springen kann. Die Ecken überlappen sich, es gibt keine Lücke.
func build_boundary() -> void:
	var holder := Node3D.new()
	holder.name = "Boundary"
	world.add_child(holder)
	var reach := half + 0.3 # Außenkante von Zaun bzw. Mauer
	var length := (reach + WALL_THICKNESS) * 2.0
	var offset := reach + WALL_THICKNESS / 2.0
	for i in 4:
		var along_x := i < 2
		var side := -1.0 if i % 2 == 0 else 1.0
		var body := StaticBody3D.new()
		body.name = "Wall%d" % i
		body.collision_layer = 1
		body.collision_mask = 0
		var shape := BoxShape3D.new()
		shape.size = Vector3(length, WALL_HEIGHT, WALL_THICKNESS) if along_x \
				else Vector3(WALL_THICKNESS, WALL_HEIGHT, length)
		var col := CollisionShape3D.new()
		col.shape = shape
		body.add_child(col)
		body.position = Vector3(0, WALL_HEIGHT / 2.0, side * offset) if along_x \
				else Vector3(side * offset, WALL_HEIGHT / 2.0, 0)
		holder.add_child(body)


# --- Bauernhof ----------------------------------------------------------------------

func _build_farm() -> Array[Vector3]:
	# Boden (Gras) und Wege
	var G := SurfaceMaterial.Kind
	block(Vector3(0, -0.5, 0), Vector3(half * 2 + 4, 1, half * 2 + 4), Color(0.45, 0.68, 0.32), G.GRASS)
	deco(Vector3(0, 0.01, 0), Vector3(5, 0.02, half * 2), Color(0.66, 0.56, 0.4), G.DIRT)
	deco(Vector3(0, 0.012, 0), Vector3(half * 2, 0.02, 4), Color(0.66, 0.56, 0.4), G.DIRT)
	deco(Vector3(-16, 0.011, -half / 2.0), Vector3(3, 0.02, half), Color(0.66, 0.56, 0.4), G.DIRT)
	_edge(1.2, 0.3, Color(0.72, 0.55, 0.36), G.WOOD) # Zaun ringsum
	# Gebäude als Sichtschutz: [Mitte, Größe, Wand, Dach]
	var buildings := [ # loc
		[Vector3(-20, 0, -21), Vector3(12, 6, 9), Color(0.72, 0.22, 0.18), Color(0.4, 0.3, 0.28), "Scheune"],
		[Vector3(21, 0, 19), Vector3(8, 4, 7), Color(0.92, 0.88, 0.78), Color(0.5, 0.25, 0.2), "Wohnhaus"],
		[Vector3(20, 0, -21), Vector3(6, 3, 5), Color(0.55, 0.42, 0.3), Color(0.35, 0.3, 0.28), "Schuppen"],
		[Vector3(-21, 0, 19), Vector3(5, 2.5, 8), Color(0.6, 0.5, 0.36), Color(0.38, 0.32, 0.26), "Stall"],
		[Vector3(-33, 0, 0), Vector3(4, 3, 6), Color(0.5, 0.45, 0.4), Color(0.32, 0.3, 0.3), "Geräteschuppen"],
		[Vector3(32.5, 0, 1), Vector3(6, 4, 9), Color(0.7, 0.3, 0.2), Color(0.38, 0.3, 0.28), "Scheune"],
		[Vector3(-9, 0, 25), Vector3(5, 2.5, 4), Color(0.8, 0.8, 0.75), Color(0.45, 0.45, 0.5), "Werkstatt"],
		[Vector3(30, 0, -32.5), Vector3(9, 4, 6), Color(0.72, 0.26, 0.2), Color(0.4, 0.3, 0.28), "Scheune"],
		[Vector3(30, 0, 33.5), Vector3(8, 3, 5), Color(0.62, 0.46, 0.32), Color(0.38, 0.3, 0.26), "Schuppen"],
		[Vector3(-34, 0, -29), Vector3(5, 3, 8), Color(0.9, 0.86, 0.76), Color(0.46, 0.28, 0.22), "Stall"],
		[Vector3(-32, 0, 33), Vector3(8, 3.5, 5), Color(0.58, 0.46, 0.34), Color(0.36, 0.3, 0.26), "Stall"],
	]
	var blocked: Array[Rect2] = [START_AREA]
	for b: Array in buildings:
		building(b[0], b[1], b[2], b[3], b[4])
		blocked.append(Rect2(b[0].x - b[1].x / 2.0, b[0].z - b[1].z / 2.0, b[1].x, b[1].z))
	# Hühnerstall: kleinstes Haus, als Objekt gebaut, damit man sich in ihn verwandeln kann
	prop(Props.HUT, Vector3(9, 0, 26), 0.0)
	blocked.append(Rect2(7, 24.5, 4, 3))
	# Silos (rund, hoch)
	for p in [Vector3(-8, 0, -27), Vector3(-26, 0, -33.5)]:
		_silo(p)
		blocked.append(Rect2(p.x - 2.5, p.z - 2.5, 5, 5))
	# Bäume
	for p in [Vector3(-4, 0, -17), Vector3(6, 0, -8), Vector3(-17, 0, 3), Vector3(16, 0, -2),
			Vector3(-6, 0, 9), Vector3(5, 0, 16), Vector3(-28, 0, -12), Vector3(28, 0, -14),
			Vector3(12, 0, -28), Vector3(-15, 0, 28), Vector3(27, 0, 28), Vector3(-27, 0, 27),
			Vector3(14, 0, 8), Vector3(-13, 0, -7),
			Vector3(35.5, 0, -21), Vector3(35.5, 0, 16), Vector3(16, 0, -35), Vector3(-15, 0, -35),
			Vector3(-35.5, 0, 13), Vector3(7, 0, 35), Vector3(-19, 0, 34.5)]:
		# Verschieden gedreht, sonst fiele ein Verwandelter an seiner Drehung auf
		prop(Props.TREE, p, p.x * 1.7 + p.z * 0.9)
		blocked.append(Rect2(p.x - 0.5, p.z - 0.5, 1.0, 1.0))
	var kinds: Array[int] = []
	for k in Props.SCATTERED:
		kinds.append(k)
	return scatter(5150, kinds, 330, blocked)


func _silo(center: Vector3) -> void:
	big("Silo", center, [ # loc
		["cyl", Vector3(2.3, 9.0, 0), Vector3(0, 4.5, 0), Color(0.75, 0.75, 0.78), SurfaceMaterial.Kind.PLASTER],
		["cone", Vector3(2.5, 1.6, 0.2), Vector3(0, 9.8, 0), Color(0.72, 0.28, 0.24)],
		["cyl", Vector3(2.36, 0.2, 0), Vector3(0, 0.6, 0), Color(0.5, 0.52, 0.56)],
		["cyl", Vector3(2.36, 0.2, 0), Vector3(0, 3.0, 0), Color(0.5, 0.52, 0.56)],
		["cyl", Vector3(2.36, 0.2, 0), Vector3(0, 5.6, 0), Color(0.5, 0.52, 0.56)],
		["cyl", Vector3(2.36, 0.2, 0), Vector3(0, 8.2, 0), Color(0.5, 0.52, 0.56)],
		["box", Vector3(0.5, 8.6, 0.1), Vector3(0, 4.4, 2.34), Color(0.4, 0.42, 0.46)],
	], [[Vector3(0, 4.5, 0), Vector3(4.6, 9.0, 4.6)]])


# --- Wald ---------------------------------------------------------------------------

## Lichtung in der Mitte, ringsum Laub- und Nadelbäume, Försterhütte, Hochsitz, Teich,
## Felsbrocken und umgestürzte Stämme; am Rand ein Wildzaun.
func _build_forest() -> Array[Vector3]:
	var G := SurfaceMaterial.Kind
	block(Vector3(0, -0.5, 0), Vector3(half * 2 + 4, 1, half * 2 + 4), Color(0.33, 0.5, 0.24), G.GRASS)
	_edge(1.4, 0.3, Color(0.5, 0.36, 0.22), G.WOOD) # Wildzaun
	# Waldwege (Erde), in Stücken, damit sie sich schlängeln
	var path := [Vector3(0, 0, 0), Vector3(6, 0, -8), Vector3(4, 0, -18), Vector3(12, 0, -26), Vector3(17, 0, -37),
			Vector3(0, 0, 0), Vector3(-9, 0, 6), Vector3(-14, 0, 16), Vector3(-22, 0, 22), Vector3(-26, 0, 37),
			Vector3(0, 0, 0), Vector3(10, 0, 6), Vector3(18, 0, 12), Vector3(27, 0, 12), Vector3(37, 0, 19)]
	for i in path.size() - 1:
		if path[i + 1] == Vector3.ZERO:
			continue
		_strip(path[i], path[i + 1], 2.6, Color(0.5, 0.4, 0.28), G.DIRT)
	deco(Vector3(0, 0.013, 0), Vector3(9, 0.02, 9), Color(0.42, 0.58, 0.28), G.GRASS) # Lichtung
	var blocked: Array[Rect2] = [START_AREA.grow(1.0)]
	# Försterhütte und zwei Holzschuppen
	building(Vector3(-19, 0, -19), Vector3(8, 3.5, 6), Color(0.52, 0.36, 0.22), Color(0.3, 0.24, 0.2), "Försterhütte") # loc
	blocked.append(Rect2(-23, -22, 8, 6))
	building(Vector3(-25, 0, -8), Vector3(4, 2.5, 5), Color(0.46, 0.32, 0.2), Color(0.28, 0.22, 0.18), "Holzschuppen") # loc
	blocked.append(Rect2(-27, -10.5, 4, 5))
	building(Vector3(31, 0, -31), Vector3(6, 2.6, 5), Color(0.5, 0.35, 0.22), Color(0.3, 0.23, 0.18), "Holzschuppen") # loc
	blocked.append(Rect2(28, -33.5, 6, 5))
	# Hochsitze
	for p in [Vector3(21, 0, -18), Vector3(-34, 0, 27)]:
		_stand(p)
		blocked.append(Rect2(p.x - 1.5, p.z - 1.5, 3, 3))
	# Teich mit Steinen am Ufer (flach, man kann durchlaufen)
	deco(Vector3(15, 0.015, 18), Vector3(9, 0.02, 7), Color(0.2, 0.42, 0.55))
	deco(Vector3(15, 0.016, 18), Vector3(7, 0.02, 9), Color(0.2, 0.42, 0.55))
	blocked.append(Rect2(10.5, 13.5, 9, 9))
	# Große Felsbrocken und umgestürzte Stämme als Sichtschutz
	for r: Array in [[Vector3(-6, 0, -24), Vector3(4, 2.2, 3)], [Vector3(26, 0, 4), Vector3(3, 2.6, 4)],
			[Vector3(-27, 0, 12), Vector3(3.5, 2.0, 3)], [Vector3(6, 0, 27), Vector3(4, 1.8, 2.5)],
			[Vector3(-12, 0, -4), Vector3(2.5, 1.6, 2.5)], [Vector3(34.5, 0, -14), Vector3(3, 2.2, 4)],
			[Vector3(-34, 0, -29), Vector3(3.5, 2.4, 3)], [Vector3(-13, 0, 34), Vector3(4, 2.0, 2.5)]]:
		var size: Vector3 = r[1]
		var cap := Vector3(size.x * 0.5, 0.6, size.z * 0.6)
		var cap_center := Vector3(size.x * 0.3, size.y + 0.3, 0)
		big("Felsbrocken", r[0], [ # loc
			["box", size, Vector3(0, size.y / 2.0, 0), Color(0.5, 0.5, 0.48), G.STONE],
			["box", cap, cap_center, Color(0.56, 0.56, 0.54), G.STONE],
		], [[Vector3(0, size.y / 2.0, 0), size], [cap_center, cap]])
		blocked.append(Rect2(r[0].x - r[1].x / 2.0, r[0].z - r[1].z / 2.0, r[1].x, r[1].z))
	for l: Array in [[Vector3(14, 0, -6), Vector3(7, 0.9, 0.9)], [Vector3(-16, 0, 6), Vector3(0.9, 0.9, 8)],
			[Vector3(-4, 0, 20), Vector3(6, 0.8, 0.8)], [Vector3(8, 0, -27), Vector3(0.8, 0.8, 5)],
			[Vector3(27, 0, 33), Vector3(7, 0.9, 0.9)], [Vector3(-35, 0, 1), Vector3(0.9, 0.9, 7)]]:
		big("Baumstamm", l[0], [["box", l[1], Vector3(0, l[1].y / 2.0, 0), Color(0.42, 0.3, 0.2), G.WOOD]], # loc
				[[Vector3(0, l[1].y / 2.0, 0), l[1]]])
		blocked.append(Rect2(l[0].x - l[1].x / 2.0, l[0].z - l[1].z / 2.0, l[1].x, l[1].z))
	# Bäume an festen (gesäten) Plätzen, je verschieden gedreht
	var rng := RandomNumberGenerator.new()
	rng.seed = 7331
	var trees: Array[Vector3] = []
	var tries := 0
	while trees.size() < 78 and tries < 6000:
		tries += 1
		var p := Vector3(rng.randf_range(-half + 2.0, half - 2.0), 0, rng.randf_range(-half + 2.0, half - 2.0))
		var free := true
		for r in blocked:
			if r.grow(1.6).has_point(Vector2(p.x, p.z)):
				free = false
		for t in trees:
			if t.distance_to(p) < 3.4:
				free = false
		if not free:
			continue
		trees.append(p)
		prop(Props.FIR if rng.randf() < 0.55 else Props.TREE, p, rng.randf() * TAU)
	for t in trees:
		blocked.append(Rect2(t.x - 0.5, t.z - 0.5, 1.0, 1.0))
	var kinds: Array[int] = [Props.STUMP, Props.ROCK, Props.MUSHROOM, Props.FERN, Props.LEAVES,
			6, 8, Props.STUMP, Props.FERN] # dazu Busch und Holzstapel
	return scatter(8642, kinds, 285, blocked)


## Hochsitz: vier Pfosten, Plattform und Dach (oben kommt niemand hin, nur Sichtschutz).
func _stand(center: Vector3) -> void:
	var wood := Color(0.45, 0.32, 0.2)
	var parts: Array = []
	var boxes: Array = []
	for dx in [-1.2, 1.2]:
		for dz in [-1.2, 1.2]:
			parts.append(["box", Vector3(0.25, 4.0, 0.25), Vector3(dx, 2.0, dz), wood, SurfaceMaterial.Kind.WOOD])
			boxes.append([Vector3(dx, 2.0, dz), Vector3(0.25, 4.0, 0.25)])
	parts.append(["box", Vector3(2.9, 0.2, 2.9), Vector3(0, 3.0, 0), wood, SurfaceMaterial.Kind.WOOD])
	boxes.append([Vector3(0, 3.0, 0), Vector3(2.9, 0.2, 2.9)])
	parts.append(["box", Vector3(2.9, 0.9, 0.1), Vector3(0, 3.5, 1.4), wood, SurfaceMaterial.Kind.WOOD])
	boxes.append([Vector3(0, 3.5, 1.4), Vector3(2.9, 0.9, 0.1)])
	parts.append(["box", Vector3(3.3, 0.2, 3.3), Vector3(0, 4.6, 0), Color(0.3, 0.24, 0.2)])
	big("Hochsitz", center, parts, boxes) # loc


# --- Stadt --------------------------------------------------------------------------

## Kreuzung in der Mitte, vier Viertel mit Häusern, Hochhaus, Park mit Brunnen, Parkplatz,
## Baustelle; am Rand eine Backsteinmauer.
func _build_city() -> Array[Vector3]:
	var G := SurfaceMaterial.Kind
	var asphalt := Color(0.3, 0.3, 0.32)
	var walk := Color(0.62, 0.6, 0.57)
	block(Vector3(0, -0.5, 0), Vector3(half * 2 + 4, 1, half * 2 + 4), walk, G.STONE)
	# Straßenkreuz mit Mittelstreifen
	deco(Vector3(0, 0.01, 0), Vector3(8, 0.02, half * 2), asphalt, G.STONE)
	deco(Vector3(0, 0.012, 0), Vector3(half * 2, 0.02, 8), asphalt, G.STONE)
	for i in 17:
		var t := -half + 2.4 + i * 4.3
		if absf(t) < 5.0:
			continue
		deco(Vector3(0, 0.02, t), Vector3(0.2, 0.02, 2.0), Color(0.95, 0.95, 0.9))
		deco(Vector3(t, 0.021, 0), Vector3(2.0, 0.02, 0.2), Color(0.95, 0.95, 0.9))
	# Zebrastreifen um die Kreuzung
	for s in [-1.0, 1.0]:
		for k in 5:
			var o := -3.0 + k * 1.5
			deco(Vector3(o, 0.022, s * 5.0), Vector3(0.7, 0.02, 1.6), Color(0.95, 0.95, 0.9))
			deco(Vector3(s * 5.0, 0.023, o), Vector3(1.6, 0.02, 0.7), Color(0.95, 0.95, 0.9))
	_edge(2.5, 0.5, Color(0.62, 0.3, 0.22), G.STONE) # Backsteinmauer
	var blocked: Array[Rect2] = [START_AREA]
	# Häuser: [Mitte, Größe, Farbe]
	var houses := [ # loc
		[Vector3(12, 0, 33), Vector3(12, 9, 8), Color(0.86, 0.78, 0.62), "Wohnblock"],
		[Vector3(33, 0, 27), Vector3(8, 6, 12), Color(0.7, 0.45, 0.38), "Stadthaus"],
		[Vector3(25, 0, 10), Vector3(10, 12, 8), Color(0.78, 0.8, 0.84), "Bürohaus"],
		[Vector3(10, 0, 13), Vector3(4, 3, 3), Color(0.95, 0.7, 0.3), "Kiosk"],
		[Vector3(21, 0, 21), Vector3(6, 6, 6), Color(0.84, 0.72, 0.56), "Stadthaus"],
		[Vector3(23.5, 0, 34), Vector3(6, 7, 6), Color(0.62, 0.7, 0.76), "Stadthaus"],
		[Vector3(-32, 0, 33), Vector3(8, 7, 6), Color(0.82, 0.62, 0.5), "Stadthaus"],
		[Vector3(-16, 0, 34), Vector3(10, 8, 6), Color(0.74, 0.58, 0.5), "Wohnblock"],
		[Vector3(-34, 0, 21), Vector3(3, 3, 4), Color(0.5, 0.74, 0.7), "Kiosk"],
		[Vector3(11, 0, -32), Vector3(10, 16, 10), Color(0.55, 0.62, 0.7), "Hochhaus"],
		[Vector3(31, 0, -32), Vector3(8, 5, 8), Color(0.9, 0.86, 0.7), "Stadthaus"],
		[Vector3(31.5, 0, -10), Vector3(10, 7, 6), Color(0.66, 0.72, 0.58), "Stadthaus"],
		[Vector3(22, 0, -21), Vector3(8, 9, 8), Color(0.8, 0.54, 0.42), "Wohnblock"],
		[Vector3(-12, 0, -32.5), Vector3(14, 8, 8), Color(0.78, 0.55, 0.45), "Wohnblock"],
		[Vector3(-33.5, 0, -12), Vector3(6, 6, 14), Color(0.88, 0.84, 0.78), "Wohnblock"],
		[Vector3(-30, 0, -30), Vector3(10, 6, 8), Color(0.7, 0.76, 0.66), "Stadthaus"],
		[Vector3(-33.5, 0, 9), Vector3(6, 5, 6), Color(0.72, 0.7, 0.82), "Stadthaus"],
	]
	for h: Array in houses:
		_house(h[0], h[1], h[2], h[3])
		blocked.append(Rect2(h[0].x - h[1].x / 2.0, h[0].z - h[1].z / 2.0, h[1].x, h[1].z))
	# Park mit Brunnen (Viertel links vorn)
	deco(Vector3(-17, 0.014, 18), Vector3(24, 0.02, 20), Color(0.4, 0.62, 0.3), G.GRASS)
	big("Brunnen", Vector3(-15, 0, 15), [ # loc
		["box", Vector3(4, 0.7, 4), Vector3(0, 0.35, 0), Color(0.7, 0.7, 0.68), G.STONE],
		["box", Vector3(3.4, 0.02, 3.4), Vector3(0, 0.72, 0), Color(0.3, 0.55, 0.75)],
		["box", Vector3(0.6, 1.0, 0.6), Vector3(0, 1.2, 0), Color(0.7, 0.7, 0.68), G.STONE],
	], [[Vector3(0, 0.35, 0), Vector3(4, 0.7, 4)], [Vector3(0, 1.2, 0), Vector3(0.6, 1.0, 0.6)]])
	blocked.append(Rect2(-17, 13, 4, 4))
	for p in [Vector3(-22, 0, 12), Vector3(-9, 0, 20), Vector3(-20, 0, 21), Vector3(-10, 0, 10),
			Vector3(-23, 0, 18), Vector3(-6, 0, 15), Vector3(-26, 0, 25), Vector3(-13, 0, 26), Vector3(-27.5, 0, 13)]:
		prop(Props.TREE, p, p.x * 1.3 + p.z * 0.7)
		blocked.append(Rect2(p.x - 0.5, p.z - 0.5, 1.0, 1.0))
	# Straßenbäume
	for p in [Vector3(5.5, 0, 20), Vector3(-5.5, 0, -14), Vector3(17, 0, 5.5), Vector3(-18, 0, -5.5),
			Vector3(-5.5, 0, 31), Vector3(28, 0, -5.5)]:
		prop(Props.TREE, p, p.x * 0.9 - p.z)
		blocked.append(Rect2(p.x - 0.5, p.z - 0.5, 1.0, 1.0))
	# Parkende Autos am Straßenrand und auf den Parkplätzen (rechts hinten und hinter dem Bürohaus)
	var cars: Array[Vector3] = [Vector3(2.6, 0, 11), Vector3(-2.6, 0, 17), Vector3(2.6, 0, -12),
			Vector3(-2.6, 0, -22), Vector3(-2.6, 0, 26), Vector3(2.6, 0, 34)]
	for i in cars.size():
		prop(Props.CAR, cars[i], PI / 2.0 if i % 2 == 0 else -PI / 2.0)
	var lot: Array[Vector3] = [Vector3(9, 0, -8), Vector3(9, 0, -13), Vector3(15, 0, -15),
			Vector3(22, 0, 2.6), Vector3(34.5, 0, 9), Vector3(34.5, 0, 14)]
	for i in lot.size():
		prop(Props.CAR, lot[i], 0.0 if i % 2 == 0 else PI)
	for c in cars + lot:
		blocked.append(Rect2(c.x - 2.0, c.z - 2.0, 4.0, 4.0))
	for k in 4:
		deco(Vector3(6.5 + k * 3.0, 0.015, -13), Vector3(0.15, 0.02, 4.5), Color(0.95, 0.95, 0.9))
	for k in 3:
		deco(Vector3(34.5, 0.015, 6.5 + k * 5.0), Vector3(4.5, 0.02, 0.15), Color(0.95, 0.95, 0.9))
	# Baustelle (links hinten): Bauzaun-Stücke und Container
	for f: Array in [[Vector3(-14, 0, -14), Vector3(8, 1.6, 0.15)], [Vector3(-18, 0, -10.5), Vector3(0.15, 1.6, 5)],
			[Vector3(-13, 0, -25), Vector3(10, 1.6, 0.15)]]:
		block(f[0] + Vector3(0, f[1].y / 2.0, 0), f[1], Color(0.95, 0.75, 0.2))
	blocked.append(Rect2(-18.5, -14.5, 9, 0.9))
	blocked.append(Rect2(-18.5, -13.5, 0.9, 6))
	blocked.append(Rect2(-18.5, -25.5, 11, 0.9))
	prop(Props.SKIP, Vector3(-12, 0, -10), 0.3)
	prop(Props.SKIP, Vector3(-21, 0, -18), 1.7)
	prop(Props.SKIP, Vector3(-11, 0, -20), 1.2)
	blocked.append(Rect2(-13.5, -11.5, 3, 3))
	blocked.append(Rect2(-22.5, -19.5, 3, 3))
	blocked.append(Rect2(-12.5, -21.5, 3, 3))
	var kinds: Array[int] = [Props.BIN, Props.HYDRANT, Props.MAILBOX, Props.BENCH, Props.CONE,
			Props.COLUMN, Props.PLANTER, Props.SKIP, Props.BIN, Props.CONE, Props.PLANTER,
			0, 1, 4, 6, 10] # dazu Kiste, Fass, Sack, Busch und Reifen
	return scatter(4711, kinds, 270, blocked)


## Stadthaus: Block mit Flachdach, Fensterreihen pro Stockwerk vorn und hinten, Tür vorn.
func _house(center: Vector3, size: Vector3, wall: Color, label: String) -> void:
	var parts: Array = [
		["box", size, Vector3(0, size.y / 2.0, 0), wall, SurfaceMaterial.Kind.PLASTER],
		["box", Vector3(size.x + 0.3, 0.3, size.z + 0.3), Vector3(0, size.y + 0.15, 0), wall.darkened(0.35)],
	]
	var glass := Color(0.5, 0.68, 0.82)
	var trim := Color(0.95, 0.92, 0.85)
	# Sockel, Gesimse je Stockwerk, Ecksteine und Dachaufbau (nur Bild, höchstens 0,15 m vor der Wand)
	parts.append(["box", Vector3(size.x + 0.16, 0.5, size.z + 0.16), Vector3(0, 0.25, 0), wall.darkened(0.45), SurfaceMaterial.Kind.STONE])
	for level in range(1, int(size.y / 3.0)):
		parts.append(["box", Vector3(size.x + 0.14, 0.14, size.z + 0.14), Vector3(0, level * 3.0 + 0.3, 0), trim])
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			parts.append(["box", Vector3(0.36, size.y, 0.36), Vector3(x * (size.x / 2.0 - 0.13), size.y / 2.0, z * (size.z / 2.0 - 0.13)), wall.lightened(0.25)])
	parts.append(["box", Vector3(1.4, 0.9, 1.2), Vector3(size.x * 0.22, size.y + 0.7, -size.z * 0.2), Color(0.7, 0.71, 0.74)])
	parts.append(["box", Vector3(0.08, 2.2, 0.08), Vector3(-size.x * 0.3, size.y + 1.3, 0), Color(0.3, 0.3, 0.33)])
	parts.append(["box", Vector3(0.9, 0.06, 0.06), Vector3(-size.x * 0.3, size.y + 2.1, 0), Color(0.3, 0.3, 0.33)])
	if label in ["Kiosk", "Wohnblock", "Stadthaus"]: # Vordach über der Tür, 2,6 m hoch # noloc
		for k in 5:
			parts.append(["box", Vector3(0.44, 0.12, 0.8), Vector3((k - 2) * 0.44, 2.62, size.z / 2.0 + 0.4), Color(0.85, 0.32, 0.28) if k % 2 == 0 else trim])
	for level in int(size.y / 3.0): # Seitenfenster
		for side: float in [-1.0, 1.0]:
			for z: float in [-size.z * 0.24, size.z * 0.24]:
				_window(parts, Vector3(side * (size.x / 2.0 + 0.02), 1.7 + level * 3.0, z), true)
	for side: float in [-1.0, 1.0]:
		var z := side * (size.z / 2.0 + 0.02)
		if side > 0.0:
			parts.append(["box", Vector3(1.3, 2.2, 0.05), Vector3(0, 1.1, z), Color(0.3, 0.22, 0.16)])
		var floors := int(size.y / 3.0)
		var cols := maxi(1, int(size.x / 2.6))
		for f in floors:
			for c in cols:
				var x := (c - (cols - 1) / 2.0) * 2.4
				if f == 0 and absf(x) < 1.2 and side > 0.0:
					continue # Tür
				parts.append(["box", Vector3(1.34, 1.44, 0.05), Vector3(x, 1.7 + f * 3.0, z), trim])
				parts.append(["box", Vector3(1.1, 1.2, 0.09), Vector3(x, 1.7 + f * 3.0, z), glass])
	big(label, center, parts, [[Vector3(0, size.y / 2.0, 0), size]])


## Fenster mit hellem Rahmen, Kreuz und Sims; side_wall: liegt an einer Seitenwand (x).
func _window(parts: Array, at: Vector3, side_wall: bool) -> void:
	var trim := Color(0.95, 0.92, 0.85)
	for layer: Array in [[Vector3(1.1, 1.0, 0.05), trim, 0.0], [Vector3(0.9, 0.8, 0.08), Color(0.5, 0.7, 0.86), 0.0],
			[Vector3(0.07, 0.8, 0.12), trim, 0.0], [Vector3(1.24, 0.1, 0.2), trim, -0.52]]:
		var size: Vector3 = layer[0]
		parts.append(["box", Vector3(size.z, size.y, size.x) if side_wall else size, at + Vector3(0, layer[2], 0), layer[1]])


# --- Bausteine ----------------------------------------------------------------------

## Zaun bzw. Mauer am Kartenrand (Mitte der Wandstärke auf dem Rand).
func _edge(height: float, thickness: float, color: Color, kind: int) -> void:
	for side in [-1.0, 1.0]:
		block(Vector3(0, height / 2.0, side * half), Vector3(half * 2 + thickness, height, thickness), color, kind)
		block(Vector3(side * half, height / 2.0, 0), Vector3(thickness, height, half * 2 + thickness), color, kind)
	# Pfosten und Handlauf außen und obenauf (nur Bild; nach innen steht nichts vor)
	if NetworkManager.is_dedicated_server():
		return
	var poly := LowPoly.new(2)
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI / 2.0)
		poly.box(Vector3(half * 2 + thickness, 0.12, thickness + 0.1), Transform3D(turn, turn * Vector3(0, height + 0.05, -half - 0.05)), color.lightened(0.15))
		var gaps := roundi(half / 2.0) # alle 4 m ein Pfosten
		for k in gaps + 1:
			poly.box(Vector3(0.36, height + 0.3, 0.3), Transform3D(turn, turn * Vector3(-half + k * half * 2.0 / gaps, (height + 0.3) / 2.0, -half - thickness / 2.0 - 0.1)), color.darkened(0.18))
	poly.commit(world)


## Flacher Streifen (Weg) von a nach b.
func _strip(a: Vector3, b: Vector3, width: float, color: Color, kind: int) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, 0.02, a.distance_to(b) + width)
	mi.mesh = mesh
	mi.material_override = surface(color, kind)
	mi.position = (a + b) / 2.0 + Vector3(0, 0.011, 0)
	mi.rotation.y = atan2(b.x - a.x, b.z - a.z)
	world.add_child(mi)


## Objekte verteilen. Feste Saat und NUR rng benutzen: Das Layout muss auf allen Rechnern
## gleich sein (sonst stünden Versteckte hinter Objekten, die andere nicht sehen).
func scatter(seed_value: int, kinds: Array[int], count: int, blocked: Array[Rect2]) -> Array[Vector3]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var placed: Array[Vector3] = []
	var tries := 0
	while placed.size() < count and tries < 20000:
		tries += 1
		var kind := kinds[rng.randi() % kinds.size()]
		var pos := Vector3(rng.randf_range(-half + 1.5, half - 1.5), 0,
				rng.randf_range(-half + 1.5, half - 1.5))
		# Häufchen: oft neben ein schon liegendes Objekt
		if placed.size() > 0 and rng.randf() < 0.55:
			pos = placed[rng.randi() % placed.size()] + Vector3(rng.randf_range(-2.2, 2.2), 0, rng.randf_range(-2.2, 2.2))
		var free := absf(pos.x) < half - 1.0 and absf(pos.z) < half - 1.0
		if (maxf(absf(pos.x), absf(pos.z)) > INNER_HALF) != (placed.size() % 3 == 2):
			free = false
		for r in blocked:
			if r.grow(0.8).has_point(Vector2(pos.x, pos.z)):
				free = false
		for other in placed:
			if other.distance_to(pos) < 1.5:
				free = false
		if not free:
			continue
		placed.append(pos)
		prop(kind, pos, rng.randf() * TAU)
	return placed


func prop(kind: int, pos: Vector3, yaw: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("prop_kind", kind)
	body.position = pos
	body.rotation.y = yaw
	body.add_child(Props.build_visual(kind))
	var def := Props.info(kind)
	if def.has("boxes"):
		for b: Array in def["boxes"]:
			var part_shape := BoxShape3D.new()
			part_shape.size = b[1]
			var part_col := CollisionShape3D.new()
			part_col.shape = part_shape
			part_col.position = b[0]
			body.add_child(part_col)
		world.add_child(body)
		return
	var size: Vector3 = def["size"]
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = size.y / 2.0
	body.add_child(col)
	if def.has("top"):
		var top: Array = def["top"]
		var top_shape := BoxShape3D.new()
		top_shape.size = top[1]
		var top_col := CollisionShape3D.new()
		top_col.shape = top_shape
		top_col.position = top[0]
		body.add_child(top_col)
	world.add_child(body)


func building(center: Vector3, size: Vector3, wall: Color, roof: Color, label: String) -> void:
	# Der Dachraum ist nicht höher als 1 m: Auf dem Haus (Kollision endet an der Wand) soll niemand darin verschwinden
	var trim := Color(0.95, 0.91, 0.82)
	var parts: Array = [
		["box", size, Vector3(0, size.y / 2.0, 0), wall,
				SurfaceMaterial.Kind.WOOD if wall.r > wall.g * 1.3 else SurfaceMaterial.Kind.PLASTER],
		["box", Vector3(size.x + 0.7, 0.2, size.z + 0.7), Vector3(0, size.y + 0.1, 0), roof.darkened(0.25)],
		["gable", Vector3(size.x + 0.6, 0.8, size.z + 0.6), Vector3(0, size.y + 0.6, 0), roof.lightened(0.08)],
		["box", Vector3(size.x + 0.12, 0.35, size.z + 0.12), Vector3(0, 0.175, 0), Color(0.55, 0.54, 0.52), SurfaceMaterial.Kind.STONE],
		["box", Vector3(0.5, 0.9, 0.5), Vector3(size.x * 0.28, size.y + 0.8, -size.z * 0.2), Color(0.6, 0.42, 0.36)],
	]
	for x: float in [-1.0, 1.0]: # Eckbalken
		for z: float in [-1.0, 1.0]:
			parts.append(["box", Vector3(0.24, size.y - 0.35, 0.24), Vector3(x * (size.x / 2.0 - 0.07), size.y / 2.0 + 0.175, z * (size.z / 2.0 - 0.07)), trim])
	var front := size.z / 2.0 + 0.02
	if label == "Scheune": # großes Tor mit Kreuzstreben
		parts.append(["box", Vector3(3.2, 2.9, 0.05), Vector3(0, 1.45, front), wall.darkened(0.3)])
		for x: float in [-1.6, 0.0, 1.6]:
			parts.append(["box", Vector3(0.16, 2.9, 0.09), Vector3(x, 1.45, front), trim])
		for y: float in [0.1, 1.5, 2.85]:
			parts.append(["box", Vector3(3.3, 0.16, 0.09), Vector3(0, y, front), trim])
	else:
		parts.append(["box", Vector3(1.45, 2.12, 0.06), Vector3(0, 1.06, front), trim])
		parts.append(["box", Vector3(1.2, 2.0, 0.1), Vector3(0, 1.0, front), Color(0.3, 0.2, 0.14)])
		parts.append(["box", Vector3(0.09, 0.09, 0.16), Vector3(0.42, 1.0, front), Color(0.9, 0.75, 0.35)])
	for x: float in [-size.x / 3.0, size.x / 3.0]:
		_window(parts, Vector3(x, size.y * 0.6, front), false)
		_window(parts, Vector3(x, size.y * 0.6, -front), false)
	for side: float in [-1.0, 1.0]:
		_window(parts, Vector3(side * (size.x / 2.0 + 0.02), size.y * 0.6, 0), true)
	big(label, center, parts, [[Vector3(0, size.y / 2.0, 0), size]])


## Großes Hindernis als Objekt zum Verwandeln: Bauteile wie in props.gd (relativ zu `center`,
## Unterkante y = 0), `boxes` = Kollision [Mitte, Größe]. Die Hüllbox (Trefferfläche des
## Verwandelten, Kameraabstand) ergibt sich aus den Kollisionsboxen.
func big(label: String, center: Vector3, parts: Array, boxes: Array) -> void:
	var reach := Vector3.ZERO
	for b: Array in boxes:
		var c: Vector3 = b[0]
		var s: Vector3 = b[1]
		reach.x = maxf(reach.x, absf(c.x) + s.x / 2.0)
		reach.y = maxf(reach.y, c.y + s.y / 2.0)
		reach.z = maxf(reach.z, absf(c.z) + s.z / 2.0)
	var kind := Props.add_extra({ "name": label, "size": Vector3(reach.x * 2.0, reach.y, reach.z * 2.0),
			"parts": parts, "boxes": boxes })
	prop(kind, center, 0.0)


func block(center: Vector3, size: Vector3, color: Color, kind := -1) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = surface(color, kind)
	body.add_child(mi)
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	world.add_child(body)


## Oberflächen-Shader für große Flächen, sonst schlichtes Material
func surface(color: Color, kind: int) -> Material:
	if kind < 0:
		return Props.material(color)
	return SurfaceMaterial.make(color, kind as SurfaceMaterial.Kind, 0.0)


func deco(center: Vector3, size: Vector3, color: Color, kind := -1) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = surface(color, kind)
	mi.position = center
	world.add_child(mi)
