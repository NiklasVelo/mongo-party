extends RefCounted
## Karte für „Tung Tung Tung Sahur“: ein Bahnsteig mit Gleisen links und rechts, einem
## stehenden Zug auf der einen Seite, Säulen, Bänken, Automaten und einem Kiosk. Hier stehen nur Maße,
## Plätze und Kollision (auf jedem Rechner gleich, ohne Zufall); wie es aussieht, bauen bahnhof.gd,
## bahnhof_moebel.gd und zug_modell.gd um dieselben Zahlen herum.
##
## Maße (Meter): Bahnsteigkante bei z = ±HALF_Z, Oberkante des Bahnsteigs y = 0, Gleisbett
## y = GROUND_Y (gut einen Meter tiefer: Man kommt mit einem Sprung wieder hinauf).

const HALF_X := 32.0
const HALF_Z := 6.0
const TRACK_Z := 9.0
const GROUND_Y := -1.1
const WALL_X := 36.0
const WALL_Z := 15.0

## Zug auf Gleis 1: Wagen (der letzte ist die Lok), Mitte des ersten und Abstand; Länge und Breite eines Wagens
const TRAIN_WAGONS := 5
const TRAIN_X := -26.0
const TRAIN_STEP := 10.4
const WAGON := Vector2(9.0, 2.8)
const TRAIN_TOP := 3.05
const COLUMN := 0.7
const COLUMN_Z := 2.6
## Bänke: [x, z, Drehung]
const BENCHES: Array[Array] = [[-22.0, -4.3, 0.0], [-6.0, 4.3, 0.0], [10.0, -4.3, 0.0], [24.0, 4.3, 0.0],
		[-14.0, 0.0, PI / 2.0], [4.0, 0.0, PI / 2.0], [-28.5, 3.5, PI / 2.0]]
## Automaten: Mitte am Boden, Vorderseite zur Bahnsteigmitte
const MACHINES: Array[Vector2] = [Vector2(-17.0, 5.0), Vector2(-1.0, -5.0), Vector2(8.0, 5.0), Vector2(19.0, -5.0), Vector2(-29.5, -5.0)]
const MACHINE_SIZE := Vector3(1.1, 2.1, 0.9)
const KIOSK := Vector2(26.0, 0.0)
const KIOSK_SIZE := Vector3(5.0, 3.0, 3.0)
const BINS: Array[Vector2] = [Vector2(-9.0, -5.2), Vector2(14.0, 5.2), Vector2(-25.0, 5.2), Vector2(30.0, -5.0)]
const CARTS: Array[Vector2] = [Vector2(-11.0, 3.0), Vector2(17.0, -3.0)]
## Aufzugschächte an den Enden
const LIFTS: Array[Vector2] = [Vector2(-30.5, 4.0), Vector2(30.5, -4.0)]
const LIFT_SIZE := Vector3(2.4, 4.0, 2.4)

var _world: Node3D


## Baut die Kollision des ganzen Levels unter world.
static func build(world: Node3D) -> void:
	var map := new()
	map._world = world
	map._build_ground()
	map._build_platform()
	map._build_train()
	map._build_furniture()
	map._build_walls()


## Säulen in zwei Reihen (Fußpunkte).
static func columns() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for row: float in [-COLUMN_Z, COLUMN_Z]:
		for i in 7:
			result.append(Vector3(-27.0 + i * 9.0, 0.0, row))
	return result


## Startplätze für count Spieler: gleichmäßig über den Bahnsteig verteilt.
static func spawn_points(count: int) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for i in count:
		var t := 0.5 if count == 1 else float(i) / (count - 1)
		result.append(Vector3(lerpf(-27.0, 27.0, t), 0.05, 1.85 if i % 2 == 0 else -1.85))
	return result


## Mögliche Plätze für versteckte Kisten (Boden-Mitte der Kiste): hinter Aufzugschächten, Automaten,
## Kiosk und Gepäckwagen, zwischen Zugwagen und unten im Gleisbett. Fest, ohne Zufall; welche davon
## in einer Runde benutzt werden, würfelt der Server.
const CRATE_SPOTS: Array[Vector3] = [
	Vector3(-30.5, 0.0, 5.45),   # hinter dem Aufzugschacht links
	Vector3(30.5, 0.0, -5.45),   # hinter dem Aufzugschacht rechts
	Vector3(30.3, 0.0, 0.0),     # hinter dem Kiosk
	Vector3(8.0, 0.0, 5.65),     # hinter dem Automaten
	Vector3(-29.5, 0.0, -5.65),  # hinter dem Automaten am Ende
	Vector3(-11.0, 0.0, 4.15),   # hinter dem Gepäckwagen
	Vector3(-20.8, GROUND_Y, -9.0), # zwischen zwei Zugwagen
	Vector3(18.0, GROUND_Y, 7.4),   # im Gleisbett unter der Kante
]


## Höhe des Bodens an dieser Stelle: Bahnsteig oder Gleisbett (der Zug zählt nicht).
static func ground_height(pos: Vector3) -> float:
	return 0.0 if absf(pos.x) <= HALF_X and absf(pos.z) <= HALF_Z else GROUND_Y


## Liegt die Stelle innerhalb der Karte (für Bots und Tests)?
static func inside(pos: Vector3, margin := 0.0) -> bool:
	return absf(pos.x) <= WALL_X - margin and absf(pos.z) <= WALL_Z - margin


# --- Kollision -----------------------------------------------------------------------------

func _build_ground() -> void:
	# Riesiger Boden unter allem (hier landen auch die weggeschlagenen Spieler)
	_box(Vector3(0, GROUND_Y - 0.5, 0), Vector3(400, 1, 400))
	# Prellböcke nur am Gleis des stehenden Zugs, das freie führt in den Tunnel (tung_zug.gd)
	for end: float in [-1.0, 1.0]:
		_box(Vector3(end * (WALL_X - 1.5), GROUND_Y + 0.5, -TRACK_Z), Vector3(0.8, 1.0, 2.4))


func _build_platform() -> void:
	_box(Vector3(0, GROUND_Y / 2.0, 0), Vector3(HALF_X * 2.0, -GROUND_Y, HALF_Z * 2.0))
	for at in columns():
		_box(at + Vector3(0, 3.0, 0), Vector3(COLUMN, 6.0, COLUMN))


## Bis zum Boden, damit niemand unter den Zug schlüpft.
func _build_train() -> void:
	for i in TRAIN_WAGONS:
		_box(Vector3(TRAIN_X + i * TRAIN_STEP, (GROUND_Y + TRAIN_TOP) / 2.0, -TRACK_Z), Vector3(WAGON.x, TRAIN_TOP - GROUND_Y, WAGON.y))


func _build_furniture() -> void:
	for b in BENCHES:
		_box(Vector3(b[0], 0.45, b[1]), Vector3(2.4, 0.9, 0.6), b[2])
	for m in MACHINES:
		_box(Vector3(m.x, MACHINE_SIZE.y / 2.0, m.y), MACHINE_SIZE)
	_box(Vector3(KIOSK.x, KIOSK_SIZE.y / 2.0, KIOSK.y), KIOSK_SIZE)
	for b in BINS:
		var shape := CylinderShape3D.new()
		shape.radius = 0.32
		shape.height = 1.0
		_body(Vector3(b.x, 0.5, b.y), shape)
	for c in CARTS:
		_box(Vector3(c.x, 0.5, c.y), Vector3(1.6, 1.0, 0.9))
		_box(Vector3(c.x, 1.2, c.y), Vector3(1.0, 0.4, 0.7))
	for l in LIFTS:
		_box(Vector3(l.x, LIFT_SIZE.y / 2.0, l.y), LIFT_SIZE)


## Unsichtbar hoch (12 m): Weggeschlagene fliegen trotzdem durch, ihr Flug kennt keine Wände.
func _build_walls() -> void:
	for side: float in [-1.0, 1.0]:
		_box(Vector3(0, 5.0, side * (WALL_Z + 0.3)), Vector3(WALL_X * 2.0 + 2.0, 12.0, 0.6))
		_box(Vector3(side * (WALL_X + 0.3), 5.0, 0), Vector3(0.6, 12.0, WALL_Z * 2.0 + 2.0))


func _box(center: Vector3, size: Vector3, turn := 0.0) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_body(center, shape, turn)


func _body(center: Vector3, shape: Shape3D, turn := 0.0) -> void:
	var body := StaticBody3D.new()
	body.position = center
	body.rotation.y = turn
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	_world.add_child(body)
