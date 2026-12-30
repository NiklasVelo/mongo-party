extends Node3D
## Wo ist der Ball, und wo kommt er herunter? Ein Ring am Boden zeigt die Stelle, an der ein hoher Ball aufkommt (der
## äußere zieht sich bis dahin zusammen), und ein Pfeil am Bildrand die Richtung, wenn der Ball nicht im Bild ist.
## Nur Anzeige: jeder Rechner für sich, aus dem Ball, den er zeigt.

const BallPhysics := preload("res://minigames/rocket_mongos/ball_physics.gd")
const Arena := preload("res://minigames/rocket_mongos/arena.gd")
const Plays := preload("res://minigames/rocket_mongos/spielzuege.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")

## Erst wenn der Ball so hoch (m) über dem Boden schwebt, lohnt sich der Ring.
const MIN_HEIGHT := 1.4
const HORIZON := 5.0
const RECALC := 0.08
const RING_RADIUS := 1.7
const NEAR := Color(1.0, 0.86, 0.3, 0.95)

var arrow := Arrow.new()
var _inner: MeshInstance3D
var _outer: MeshInstance3D
var _outer_mat: StandardMaterial3D
var _wait := 0.0
var _spot := Vector3.ZERO
var _left := 0.0


func _ready() -> void:
	_inner = _ring(0.22, _material(NEAR))
	_outer_mat = _material(Color(1, 1, 1, 0.7))
	_outer = _ring(0.12, _outer_mat)
	visible = false


## Jedes Bild: ball ist der gezeigte Ball, on = es wird gespielt.
func follow(ball: BallPhysics, arena: Arena, on: bool, delta: float) -> void:
	_wait -= delta
	_left -= delta
	if not on or ball.pos.y < ball.radius + MIN_HEIGHT:
		visible = false
		_wait = 0.0
		return
	if _wait <= 0.0 or not visible:
		_wait = RECALC
		var found := landing(ball, arena)
		if found.is_empty():
			visible = false
			return
		var spot: Vector3 = found[0]
		_spot = spot if not visible or spot.distance_to(_spot) > 3.0 else _spot.lerp(spot, 0.6)
		_left = found[1]
		visible = true
	position = Vector3(_spot.x, 0.07, _spot.z)
	var grow := 1.0 + clampf(_left, 0.0, 2.5) * 1.1
	_outer.scale = Vector3(grow, 1.0, grow)
	_outer_mat.albedo_color.a = lerpf(0.9, 0.3, clampf(_left / 2.5, 0.0, 1.0))


## [Stelle am Boden, Sekunden bis dahin], leer, wenn der Ball in HORIZON Sekunden nicht herunterkommt.
static func landing(ball: BallPhysics, arena: Arena) -> Array:
	var probe := Plays.copy_of(ball)
	for i in roundi(HORIZON / Plays.STEP):
		probe.step(Plays.STEP, arena)
		if probe.pos.y <= probe.radius + 0.06:
			return [Vector3(probe.pos.x, 0.0, probe.pos.z), (i + 1) * Plays.STEP]
	return []


func _ring(thickness: float, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = RING_RADIUS - thickness
	torus.outer_radius = RING_RADIUS
	torus.rings = 40
	torus.ring_segments = 4
	node.mesh = torus
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material


## Pfeil am Bildrand mit Entfernung. Hält Abstand zu den Tafeln: oben Spielstand und Ansagen, rechts Mannschaften und Boost.
class Arrow extends Control:
	const MARGIN := Vector4(84.0, 214.0, 372.0, 250.0) # links, oben, rechts, unten
	const SIZE := 34.0
	var _way := Vector2.RIGHT
	var _meters := 0
	var _color := Color.WHITE

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2(120, 130)
		visible = false

	## on: Der Ball ist im Spiel. blocked: In der Bildmitte steht gerade eine Ansage.
	func aim(camera: Camera3D, ball: Vector3, radius: float, meters: float, color: Color, on: bool, blocked: bool) -> void:
		visible = false
		if not on:
			return
		var screen := get_viewport_rect().size
		var spot := place(camera.global_transform.affine_inverse() * ball, camera.unproject_position(ball), screen, radius)
		if spot.is_empty():
			return
		var at: Vector2 = spot[0]
		if blocked and at.y < screen.y * 0.5 and absf(at.x - screen.x * 0.5) < screen.x * 0.4:
			return
		visible = true
		position = at - size * 0.5
		if spot[1] != _way or roundi(meters) != _meters or color != _color:
			_way = spot[1]
			_meters = roundi(meters)
			_color = color
			queue_redraw()

	## [Stelle, Richtung] für den Pfeil, leer, wenn der Ball im Bild ist. local: Ball aus Sicht der Kamera (-z = vorn).
	static func place(local: Vector3, point: Vector2, screen: Vector2, radius: float) -> Array:
		if local.z < -0.1 and Rect2(Vector2.ZERO, screen).grow(minf(60.0, radius / -local.z * screen.y * 0.5)).has_point(point):
			return []
		var way := Vector2(local.x, -local.y)
		if local.z > 0.0: # hinter der Kamera: zur Seite, zu der man sich am schnellsten dreht
			way.y = maxf(way.y, 0.0)
		way = way.normalized() if way.length() > 0.01 else Vector2.DOWN
		var box := Rect2(MARGIN.x, MARGIN.y, screen.x - MARGIN.x - MARGIN.z, screen.y - MARGIN.y - MARGIN.w)
		var half := box.size * 0.5
		var reach := minf(half.x / maxf(absf(way.x), 0.001), half.y / maxf(absf(way.y), 0.001))
		return [box.get_center() + way * reach, way]

	func _draw() -> void:
		var middle := Vector2(size.x * 0.5, 48.0)
		var side := _way.orthogonal()
		draw_circle(middle, SIZE - 8.0, Color(PartyTheme.INK, 0.85))
		draw_arc(middle, SIZE - 8.0, 0.0, TAU, 32, _color, 4.0, true)
		draw_circle(middle, 9.0, _color.lightened(0.4))
		draw_colored_polygon(PackedVector2Array([middle + _way * (SIZE + 13.0), middle + _way * (SIZE - 5.0) + side * 15.0,
				middle + _way * (SIZE - 5.0) - side * 15.0]), _color)
		HudKit.Draw.title(self, Vector2(0, 118), "%d m" % _meters, 20, Color.WHITE, size.x, HORIZONTAL_ALIGNMENT_CENTER)
