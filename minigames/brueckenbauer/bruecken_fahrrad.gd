extends Node3D
## Das Fahrrad der Kolonne von „Brückenbauer“: Rahmen und Fahrer in Spielerfarbe, vorn ein Korb mit Baguette.
## Räder, Kurbel und Beine bewegen sich. Alles folgt allein aus dem gefahrenen Weg (roll), sieht also überall gleich aus.
## Ursprung wie bei allen Fahrzeugen: Vorderachse auf der Straße, Blick nach +x, Hinterachse gap dahinter.

const Poly := preload("res://minigames/brueckenbauer/bruecken_poly.gd")

const DARK := Color(0.15, 0.14, 0.18)
const CHROME := Color(0.8, 0.82, 0.86)
const SKIN := Color(0.96, 0.78, 0.62)
const TROUSERS := Color(0.24, 0.3, 0.5)

const WHEEL := 0.36 # Radius
const CRANK := 0.15
const GEAR := 2.0 # Raddrehungen je Kurbeldrehung
const THIGH := 0.47
const SHIN := 0.47
const SADDLE := 0.98

var _wheels: Array[Node3D] = []
var _crank: Node3D
var _legs: Array = [] # je Seite [Oberschenkel, Unterschenkel, z]
var _pedals := Vector2.ZERO # Tretlager
var _hip := Vector2.ZERO


func setup(gap: float, color: Color) -> void:
	_pedals = Vector2(-gap * 0.56, 0.34)
	_hip = Vector2(-gap * 0.76, SADDLE + 0.1)
	_build_frame(gap, color)
	for x: float in [0.0, -gap]:
		_wheels.append(_build_wheel(Vector3(x, WHEEL, 0)))
	_crank = _build_crank()
	for side: float in [-1.0, 1.0]:
		_legs.append([_build_leg(THIGH, 0.17, TROUSERS, false), _build_leg(SHIN, 0.13, TROUSERS, true), side * 0.15])
	roll(0.0)


## Räder, Kurbel und Beine für die Stelle x (m).
func roll(x: float) -> void:
	for wheel in _wheels:
		wheel.rotation.z = -x / WHEEL
	var turn := -x / WHEEL / GEAR
	_crank.rotation.z = turn
	for i in _legs.size():
		var foot := _pedals + Vector2.from_angle(turn + i * PI) * CRANK + Vector2(-0.03, 0.06)
		var way := foot - _hip
		var reach := minf(way.length(), THIGH + SHIN - 0.01)
		# Knie nach vorn: Winkel an der Hüfte aus den drei Seiten
		var bend := acos(clampf((THIGH * THIGH + reach * reach - SHIN * SHIN) / (2.0 * THIGH * reach), -1.0, 1.0))
		var knee := _hip + Vector2.from_angle(way.angle() + bend) * THIGH
		_place(_legs[i][0], _hip, knee, _legs[i][2])
		_place(_legs[i][1], knee, foot, _legs[i][2])


static func _place(node: Node3D, from: Vector2, to: Vector2, z: float) -> void:
	node.position = Vector3(from.x, from.y, z)
	node.rotation.z = (to - from).angle()


## Rohr zwischen zwei Punkten der Seitenansicht.
static func _tube(poly: Poly, a: Vector2, b: Vector2, r: float, color: Color, z := 0.0) -> void:
	poly.cone(r, r, a.distance_to(b), Vector3(a.x, a.y, z), color, 6, Vector3(0, 0, (b - a).angle() - PI / 2.0))


func _build_frame(gap: float, color: Color) -> void:
	var poly := Poly.new()
	var front := Vector2(0, WHEEL)
	var rear := Vector2(-gap, WHEEL)
	var seat := Vector2(-gap * 0.74, SADDLE - 0.12)
	var head := Vector2(-gap * 0.2, SADDLE - 0.08)
	var bar := head + Vector2(-0.05, 0.24)
	_tube(poly, _pedals, seat, 0.045, color)
	_tube(poly, _pedals, head, 0.05, color)
	_tube(poly, seat, head, 0.045, color)
	for s: float in [-0.08, 0.08]: # Gabel und Hinterbau links und rechts vom Rad
		_tube(poly, head, front, 0.03, color.lightened(0.15), s)
		_tube(poly, rear, _pedals, 0.026, color, s)
		_tube(poly, rear, seat, 0.026, color, s)
	_tube(poly, head, bar, 0.035, CHROME)
	poly.block(Vector3(0.06, 0.06, 0.62), Vector3(bar.x, bar.y, 0), CHROME)
	for s: float in [-1.0, 1.0]:
		poly.block(Vector3(0.18, 0.07, 0.07), Vector3(bar.x - 0.06, bar.y, s * 0.29), DARK)
	poly.block(Vector3(0.32, 0.08, 0.22), Vector3(seat.x - 0.02, SADDLE - 0.05, 0), DARK)
	poly.block(Vector3(0.05, 0.1, 0.12), Vector3(-gap - 0.1, SADDLE - 0.28, 0), Color(0.9, 0.15, 0.12)) # Rücklicht am Schutzblech
	poly.block(Vector3(0.5, 0.04, 0.16), Vector3(-gap - 0.02, WHEEL * 2.0 + 0.06, 0), color.darkened(0.15))
	# Korb mit Baguette
	var basket := Vector3(bar.x + 0.3, bar.y - 0.08, 0)
	poly.block(Vector3(0.34, 0.24, 0.42), basket, Color(0.68, 0.46, 0.26))
	poly.block(Vector3(0.38, 0.05, 0.46), basket + Vector3(0, 0.12, 0), Color(0.82, 0.6, 0.36))
	poly.cone(0.06, 0.04, 0.5, basket + Vector3(0.02, 0.02, 0.08), Color(0.93, 0.7, 0.36), 6, Vector3(0.25, 0, -0.4))
	poly.cone(0.06, 0.04, 0.44, basket + Vector3(-0.02, 0.02, -0.08), Color(0.88, 0.63, 0.3), 6, Vector3(-0.2, 0, -0.2))
	# Fahrer: nach vorn gebeugt, Hände am Lenker, Helm
	var shoulder := _hip + Vector2(0.2, 0.52)
	var lean := (shoulder - _hip).angle() - PI / 2.0
	var middle := (_hip + shoulder) / 2.0
	poly.block(Vector3(0.28, 0.62, 0.42), Vector3(middle.x, middle.y, 0), color.lightened(0.12), Vector3(0, 0, lean))
	poly.block(Vector3(0.3, 0.12, 0.43), Vector3(_hip.x, _hip.y, 0), TROUSERS, Vector3(0, 0, lean))
	for s: float in [-1.0, 1.0]:
		var arm := bar - shoulder + Vector2(-0.04, 0.12)
		poly.block(Vector3(arm.length() + 0.08, 0.12, 0.12), Vector3(shoulder.x + arm.x / 2.0, shoulder.y - 0.06 + arm.y / 2.0, s * 0.27),
				color, Vector3(0, 0, arm.angle()))
		poly.block(Vector3(0.12, 0.12, 0.13), Vector3(bar.x - 0.04, bar.y + 0.05, s * 0.28), SKIN)
	var face := shoulder + Vector2(0.08, 0.26)
	poly.block(Vector3(0.34, 0.34, 0.34), Vector3(face.x, face.y, 0), SKIN)
	for s: float in [-1.0, 1.0]:
		poly.block(Vector3(0.09, 0.1, 0.09), Vector3(face.x + 0.135, face.y + 0.02, s * 0.135), DARK) # um die Ecke, auch von der Seite zu sehen
	poly.block(Vector3(0.42, 0.14, 0.4), Vector3(face.x - 0.01, face.y + 0.21, 0), Color(0.98, 0.95, 0.88))
	poly.block(Vector3(0.32, 0.08, 0.3), Vector3(face.x - 0.02, face.y + 0.3, 0), color)
	poly.commit(self)


func _build_wheel(at: Vector3) -> Node3D:
	const SIDES := 14
	var poly := Poly.new()
	for i in SIDES:
		var angle := TAU * i / SIDES
		var out := Vector3(cos(angle), sin(angle), 0)
		poly.block(Vector3(0.07, WHEEL * TAU / SIDES + 0.01, 0.08), out * (WHEEL - 0.035), DARK, Vector3(0, 0, angle))
	for i in 4: # Speichen quer durch die Nabe
		poly.block(Vector3(WHEEL * 2.0 - 0.12, 0.022, 0.022), Vector3.ZERO, CHROME, Vector3(0, 0, PI * i / 4.0))
	poly.cone(0.06, 0.06, 0.2, Vector3(0, 0, -0.1), CHROME, 7, Vector3(PI / 2.0, 0, 0))
	return _part(poly, at)


func _build_crank() -> Node3D:
	var poly := Poly.new()
	poly.cone(0.1, 0.1, 0.03, Vector3(0, 0, 0.06), CHROME, 9, Vector3(PI / 2.0, 0, 0))
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var end := Vector2.from_angle(i * PI) * CRANK
		poly.block(Vector3(CRANK, 0.04, 0.03), Vector3(end.x / 2.0, 0, s * 0.1), CHROME)
		poly.block(Vector3(0.12, 0.04, 0.12), Vector3(end.x, 0, s * 0.16), DARK)
	return _part(poly, Vector3(_pedals.x, _pedals.y, 0))


## Beinstück vom Gelenk aus nach +x.
func _build_leg(length: float, wide: float, color: Color, shoe: bool) -> Node3D:
	var poly := Poly.new()
	poly.block(Vector3(length + 0.06, wide, wide), Vector3(length / 2.0, 0, 0), color)
	if shoe:
		poly.block(Vector3(0.1, 0.26, 0.15), Vector3(length, 0.06, 0), Color(0.95, 0.93, 0.9))
	return _part(poly, Vector3.ZERO)


func _part(poly: Poly, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	add_child(node)
	poly.commit(node)
	return node
