extends RefCounted
## Der große Ball von Rocket Mongos: Flug, Aufprall an Boden, Wänden und Torrahmen und der Stoß
## durch ein Auto. Der Server rechnet den echten Ball; jeder Client rechnet mit denselben Regeln
## eine Vorhersage (siehe rocket_mongos.gd, „Ball“). Keine Autoloads.

const RADIUS := 1.9
const GRAVITY := 13.0
const BOUNCE := 0.62
## Beim Aufprall verlorener Anteil des seitlichen Tempos
const FRICTION := 0.08
## Rollwiderstand am Boden und Luftwiderstand (1/s)
const ROLL_DRAG := 0.35
const AIR_DRAG := 0.04
const MAX_SPEED := 42.0
## Stoß: Annäherung des Autos wird so stark zurückgegeben ...
const HIT_BOUNCE := 0.5
## ... dazu ein Schub in Stoßrichtung (etwas angehoben), Anteil des Auto-Tempos
const HIT_PUSH := 0.45
const HIT_LIFT := 0.22
## So stark zählt die Höhe der Berührung für die Richtung (1 = genau weg von der Berührung)
const HIT_FLATTEN := 0.45
## Ein Auto als Kapsel: Mittellinie von hinten nach vorne, Radius
const CAR_REAR := 1.0
const CAR_FRONT := 1.35
const CAR_HEIGHT := 0.6
const CAR_RADIUS := 0.8

var pos := Vector3(0, RADIUS, 0)
var vel := Vector3.ZERO


## Zum Anstoß über die Mitte legen (x: seitlich versetzt, bei zwei Bällen).
func reset(x := 0.0) -> void:
	pos = Vector3(x, RADIUS + 1.5, 0)
	vel = Vector3.ZERO


## Zwei Bälle prallen voneinander ab (gleich schwer). Liefert das Aufprall-Tempo, 0 = keine Berührung.
static func collide_pair(a: RefCounted, b: RefCounted) -> float:
	var off: Vector3 = b.pos - a.pos
	var d := off.length()
	if d >= RADIUS * 2.0:
		return 0.0
	var n := off / d if d > 0.001 else Vector3.RIGHT
	var overlap := RADIUS * 2.0 - d
	a.pos -= n * overlap * 0.5
	b.pos += n * overlap * 0.5
	var approach: float = (a.vel - b.vel).dot(n)
	if approach <= 0.0:
		return 0.0
	var impulse := n * approach * (1.0 + BOUNCE) * 0.5
	a.vel -= impulse
	b.vel += impulse
	return approach


## Ein Schritt. Liefert das Aufprall-Tempo (m/s) an Boden oder Wand, 0 = nichts berührt.
func step(delta: float, arena: RefCounted) -> float:
	vel.y -= GRAVITY * delta
	var on_floor := pos.y <= RADIUS + 0.05 and absf(vel.y) < 2.0
	vel *= exp(-(ROLL_DRAG if on_floor else AIR_DRAG) * delta)
	vel = vel.limit_length(MAX_SPEED)
	pos += vel * delta
	var hit: Array = arena.collide(pos, vel, RADIUS, BOUNCE, FRICTION)
	pos = hit[0]
	vel = hit[1]
	# Kleine Hüpfer ausrollen lassen statt endlos zu zittern
	if pos.y <= RADIUS + 0.01 and absf(vel.y) < 1.2:
		vel.y = 0.0
		pos.y = RADIUS
	return hit[2]


## Simuliert seconds voraus (in kleinen Schritten), ohne Autos.
func advance(seconds: float, arena: RefCounted) -> void:
	var left := clampf(seconds, 0.0, 1.0)
	while left > 0.0001:
		var dt := minf(left, 1.0 / 60.0)
		step(dt, arena)
		left -= dt


## Berührt das Auto (Position am Boden, Ausrichtung, Tempo) den Ball? Dann bekommt der Ball den Stoß.
## Liefert die Annäherung (m/s, >= 0) oder -1, wenn sie sich nicht berühren.
func hit_by_car(car_pos: Vector3, car_basis: Basis, car_vel: Vector3) -> float:
	var center := car_pos + car_basis.y * CAR_HEIGHT
	var a := center + car_basis.z * CAR_REAR
	var b := center - car_basis.z * CAR_FRONT
	var ab := b - a
	var t := clampf((pos - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	var closest := a + ab * t
	var off := pos - closest
	var d := off.length()
	var reach := RADIUS + CAR_RADIUS
	if d >= reach:
		return -1.0
	var n := off / d if d > 0.001 else -car_basis.z
	pos = closest + n * (reach + 0.02)
	var approach := (car_vel - vel).dot(n)
	if approach <= 0.0:
		return 0.0
	# Flacher als die Berührung: Der Ball ist viel größer als das Auto und flöge sonst fast nur hoch
	var flat_n := Vector3(n.x, n.y * HIT_FLATTEN, n.z).normalized()
	vel += flat_n * approach * (1.0 + HIT_BOUNCE)
	var dir := Vector3(n.x, n.y * 0.4 + HIT_LIFT, n.z).normalized()
	vel += dir * car_vel.length() * HIT_PUSH * clampf(approach / 8.0, 0.2, 1.0)
	vel = vel.limit_length(MAX_SPEED)
	return approach


func copy_from(other: RefCounted) -> void:
	pos = other.pos
	vel = other.vel
