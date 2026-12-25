extends Node3D
## Ziele fürs Hafenmanöver (Probe der Piratenschiffe): Flöße mit Fässern und Fahne, drei auf jeder Seite jedes Schiffs. Sie
## liegen gut in Reichweite, aber nie genau vor einem Rohr, man muss also zielen. Getroffen versinkt eins und taucht nach
## kurzer Zeit wieder auf. Lage und Treffer rechnen alle Rechner gleich; was getroffen ist, sagt der Server.

const Rules := preload("res://minigames/piratenschiffe/schiff_rules.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")

## Querab vom Schiff (näher als jede Insel) und entlang des Schiffs (m)
const SIDE := 33.0
const ALONG: Array[float] = [-17.0, 9.0, 18.0]
## So nah (waagerecht) und so niedrig muss die Kugel vorbeifliegen
const RADIUS := 2.4
const HEIGHT := 3.2
const BACK_AFTER := 2.5
const SINK_TIME := 0.7

var _spots: Array[Vector3] = []
var _down: Array[float] = [] # Sekunden, bis es wieder auftaucht (0 = schwimmt)
var _nodes: Array[Node3D] = [] # ohne Bild leer
var _time := 0.0


## Sechs Flöße um ein Schiff.
func add_ship(pos: Vector3, yaw: float, visible_here: bool) -> void:
	for side: float in [-1.0, 1.0]:
		for along in ALONG:
			var spot := Rules.to_world(pos, yaw, Vector3(side * SIDE, 0, along))
			_spots.append(spot)
			_down.append(0.0)
			if visible_here:
				var raft := _build()
				add_child(raft)
				raft.position = spot
				raft.rotation.y = yaw + along
				_nodes.append(raft)


func _process(delta: float) -> void:
	_time += delta
	for i in _spots.size():
		_down[i] = maxf(0.0, _down[i] - delta)
		if i >= _nodes.size():
			continue
		var gone := minf((BACK_AFTER - _down[i]) / SINK_TIME, 1.0) if _down[i] > 0.0 else 0.0
		var rise := clampf(1.0 - _down[i] / SINK_TIME, 0.0, 1.0)
		var depth := gone * (1.0 - rise)
		_nodes[i].position.y = 0.15 + sin(_time * 1.6 + i) * 0.12 - depth * 5.0
		_nodes[i].rotation.z = sin(_time * 1.2 + i * 2.0) * 0.05 + depth * 0.6


## Welches schwimmende Floß trifft die Kugel auf dem Stück from → to? -1 = keins.
func hit_by(from: Vector3, to: Vector3) -> int:
	for i in _spots.size():
		if _down[i] > 0.0:
			continue
		var at := Geometry3D.get_closest_point_to_segment(_spots[i] + Vector3.UP, from, to)
		if at.y < HEIGHT and Vector2(at.x - _spots[i].x, at.z - _spots[i].z).length() < RADIUS:
			return i
	return -1


## Floß versenken; liefert, wo es lag.
func sink(index: int) -> Vector3:
	if index < 0 or index >= _spots.size():
		return Vector3.ZERO
	_down[index] = BACK_AFTER
	return _spots[index]


func spot(index: int) -> Vector3:
	return _spots[index]


## Floß auf dieser Seite des Schiffs, das der Zielrichtung am nächsten liegt (für den Pfeil).
func nearest(ship: Dictionary, side: int, rel: float) -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for i in _nodes.size():
		var local := Rules.to_local(ship["pos"], ship["yaw"], _spots[i])
		if _down[i] > 0.0 or local.length() > SIDE * 1.5 or local.x * side > 0.0:
			continue
		var d := absf(angle_difference(rel, atan2(-local.x, -local.z)))
		if d < best_d:
			best_d = d
			best = _nodes[i]
	return best


static func _build() -> Node3D:
	var root := Node3D.new()
	var poly := LowPoly.new(11)
	var plank := Color(0.62, 0.45, 0.27)
	for k in 5:
		poly.block(Vector3(0.62, 0.3, 3.6), Vector3((k - 2) * 0.68, 0.1, 0), plank.darkened(0.08 * (k % 2)))
	for spot: Vector3 in [Vector3(-0.75, 0.25, -0.7), Vector3(0.8, 0.25, -0.5), Vector3(0, 0.25, 0.9)]:
		poly.cone(0.5, 0.6, 0.55, spot, Color(0.75, 0.24, 0.16), 10)
		poly.cone(0.6, 0.5, 0.55, spot + Vector3(0, 0.55, 0), Color(0.75, 0.24, 0.16), 10)
		poly.cone(0.62, 0.62, 0.14, spot + Vector3(0, 0.48, 0), Color(0.95, 0.9, 0.8), 10)
	poly.cone(0.08, 0.06, 3.4, Vector3(0, 0.25, 0), plank.darkened(0.3), 6)
	poly.block(Vector3(0.06, 0.8, 1.3), Vector3(0, 3.2, 0.68), Color(0.98, 0.78, 0.2))
	poly.commit(root)
	return root
