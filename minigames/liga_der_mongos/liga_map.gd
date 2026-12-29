extends RefCounted
## Karte der Liga der Mongos (Etappe 2): eine gerade Bahn von links (Team 0) nach rechts
## (Team 1). Je Team von hinten nach vorn: Kern, Startplätze (Basis), Turm; an der Bahn zwei
## Heilpakete. Spiegelsymmetrisch, damit kein Team im Vorteil ist.
## Feste Zahlen statt Zufall: überall dieselbe Karte. Hier stehen Maße und Kollision; wie es aussieht, steht in
## liga_kulisse.gd (Boden, Ruinen, Umgebung) und liga_bauten.gd (Turm, Kern).

const Kulisse := preload("res://minigames/liga_der_mongos/liga_kulisse.gd")
const Bauten := preload("res://minigames/liga_der_mongos/liga_bauten.gd")

## Begehbare Fläche (x/z), Mitte bei (0, 0).
const HALF_X := 28.0
const HALF_Z := 13.0
const WALL_HEIGHT := 1.6
const WALL_THICKNESS := 1.0
## Steinblöcke: Mitte x, Mitte z, halbe Breite x, halbe Breite z (die linke Hälfte und die
## Mitte; Blöcke mit x != 0 werden an der Mitte gespiegelt).
const BLOCKS: Array[Array] = [
	[-10.0, 6.0, 5.0, 1.0], # Bahnwand
	[-10.0, -6.0, 5.0, 1.0],
	[0.0, 8.8, 1.8, 1.4], # Deckung vor den Heilpaketen
	[0.0, -8.8, 1.8, 1.4],
	[-21.0, 9.5, 1.6, 1.6], # Ecken der Basis
	[-21.0, -9.5, 1.6, 1.6],
]
const BLOCK_HEIGHT := 2.4
## Basis: Startplätze (links; rechts gespiegelt) und ihr Abstand.
const SPAWN_X := -21.0
const SPAWN_SPACING := 1.6
const SPAWNS_PER_TEAM := 6
## Bauwerke (links; rechts gespiegelt) und die halbe Breite ihres Hindernisses für die Wegsuche.
const TOWER_X := -13.0
const CORE_X := -25.0
const TOWER_HALF := 1.0
const CORE_HALF := 1.6
## Heilpakete (neutral, in der Mitte der Karte, je Seite eines).
const PACK_POINTS: Array[Vector3] = [Vector3(0.0, 0.0, 11.4), Vector3(0.0, 0.0, -11.4)]

## IDs der Bauwerke: Turm und Kern je Team.
const TOWER_IDS: Array[int] = [-1, -3]
const CORE_IDS: Array[int] = [-2, -4]

var bounds := Rect2(-HALF_X, -HALF_Z, HALF_X * 2.0, HALF_Z * 2.0)
## Blöcke, danach (je Team) Turm und Kern.
var obstacles: Array[Rect2] = []
## Team -> Array[Vector3]
var spawn_points: Dictionary = {}
## Weg der Vasallen von der Basis von Team 0 zu der von Team 1.
var lane: Array[Vector3] = [Vector3(-19.0, 0.0, 0.0), Vector3(19.0, 0.0, 0.0)]
var tower_pos: Array[Vector3] = []
var core_pos: Array[Vector3] = []
var pack_points: Array[Vector3] = PACK_POINTS
## Bauwerk-ID -> Node3D (nur mit Bild), damit das Spiel zerstörte Bauwerke ausblenden kann.
var structure_nodes: Dictionary = {}
## Kulisse (nur mit Bild, sonst null): reagiert über set_lead() und cheer() auf den Spielstand.
var scenery: Kulisse

var _block_count := 0


func _init() -> void:
	for block in BLOCKS:
		obstacles.append(_rect(block[0], block[1], block[2], block[3]))
		if block[0] != 0.0:
			obstacles.append(_rect(-block[0], block[1], block[2], block[3]))
	_block_count = obstacles.size()
	for team in 2:
		var side := 1.0 if team == 0 else -1.0 # Team 1 ist an der Mitte gespiegelt
		var points: Array[Vector3] = []
		for i in SPAWNS_PER_TEAM:
			var z := (i - (SPAWNS_PER_TEAM - 1) * 0.5) * SPAWN_SPACING
			points.append(Vector3(SPAWN_X * side, 0.0, z))
		spawn_points[team] = points
		tower_pos.append(Vector3(TOWER_X * side, 0.0, 0.0))
		core_pos.append(Vector3(CORE_X * side, 0.0, 0.0))
		obstacles.append(_rect(tower_pos[team].x, 0.0, TOWER_HALF, TOWER_HALF))
		obstacles.append(_rect(core_pos[team].x, 0.0, CORE_HALF, CORE_HALF))


## Baut Kollision, Kulisse (liga_kulisse.gd) und Bauwerke (liga_bauten.gd) unter root. Kollision immer, alles andere nur mit Bild.
func build(root: Node3D, visuals: bool, team_colors: Array[Color]) -> void:
	var body := StaticBody3D.new()
	body.name = "Collision"
	root.add_child(body)
	_box(body, Vector3(0.0, -0.5, 0.0), Vector3(HALF_X * 2.0 + 8.0, 1.0, HALF_Z * 2.0 + 8.0))
	var long := Vector3(HALF_X * 2.0 + WALL_THICKNESS * 2.0, WALL_HEIGHT, WALL_THICKNESS)
	var short := Vector3(WALL_THICKNESS, WALL_HEIGHT, HALF_Z * 2.0)
	for side: float in [-1.0, 1.0]:
		_box(body, Vector3(0.0, WALL_HEIGHT * 0.5, side * (HALF_Z + WALL_THICKNESS * 0.5)), long)
		_box(body, Vector3(side * (HALF_X + WALL_THICKNESS * 0.5), WALL_HEIGHT * 0.5, 0.0), short)
	for rect in blocks():
		_box(body, Vector3(rect.get_center().x, BLOCK_HEIGHT * 0.5, rect.get_center().y), Vector3(rect.size.x, BLOCK_HEIGHT, rect.size.y))
	for team in 2:
		_box(body, tower_pos[team] + Vector3.UP * 1.5, Vector3(TOWER_HALF * 2.0, 3.0, TOWER_HALF * 2.0))
		_box(body, core_pos[team] + Vector3.UP * 1.5, Vector3(CORE_HALF * 2.0, 3.0, CORE_HALF * 2.0))
	if not visuals:
		return
	scenery = Kulisse.new()
	scenery.name = "Kulisse"
	root.add_child(scenery)
	scenery.build(self, team_colors)
	for team in 2:
		var tower := Bauten.Tower.new()
		tower.name = "Tower"
		tower.position = tower_pos[team]
		root.add_child(tower)
		tower.build(team, team_colors[team])
		structure_nodes[TOWER_IDS[team]] = tower
		var core := Bauten.Core.new()
		core.name = "Core"
		core.position = core_pos[team]
		root.add_child(core)
		core.build(team, team_colors[team])
		structure_nodes[CORE_IDS[team]] = core


## Nur die Steinblöcke (ohne Turm und Kern).
func blocks() -> Array[Rect2]:
	var list: Array[Rect2] = []
	for i in _block_count:
		list.append(obstacles[i])
	return list


func _rect(cx: float, cz: float, hx: float, hz: float) -> Rect2:
	return Rect2(cx - hx, cz - hz, hx * 2.0, hz * 2.0)


func _box(body: StaticBody3D, center: Vector3, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = center
	body.add_child(shape)
