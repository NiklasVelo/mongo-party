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

## Mutation „Flummi“: kleiner Ball, der kaum Tempo verliert
const BOUNCY_RADIUS := 1.05
const BOUNCY_BOUNCE := 0.93
const BOUNCY_FRICTION := 0.01
const BOUNCY_DROP := 7.0

var radius := RADIUS
var bounce := BOUNCE
var friction := FRICTION
## So hoch liegt der Ball beim Anstoß über dem Boden
var drop := 1.5
var pos := Vector3(0, RADIUS, 0)
var vel := Vector3.ZERO


func make_bouncy() -> void:
	radius = BOUNCY_RADIUS
	bounce = BOUNCY_BOUNCE
	friction = BOUNCY_FRICTION
	drop = BOUNCY_DROP


## Zum Anstoß über die Mitte legen.
func reset() -> void:
	pos = Vector3(0, radius + drop, 0)
	vel = Vector3.ZERO


## Ein Schritt. Liefert das Aufprall-Tempo (m/s) an Boden oder Wand, 0 = nichts berührt.
func step(delta: float, arena: RefCounted) -> float:
	vel.y -= GRAVITY * delta
	var on_floor := pos.y <= radius + 0.05 and absf(vel.y) < 2.0
	vel *= exp(-(ROLL_DRAG if on_floor else AIR_DRAG) * delta)
	vel = vel.limit_length(MAX_SPEED)
	pos += vel * delta
	var hit: Array = arena.collide(pos, vel, radius, bounce, friction)
	pos = hit[0]
	vel = hit[1]
	# Kleine Hüpfer ausrollen lassen statt endlos zu zittern
	if pos.y <= radius + 0.01 and absf(vel.y) < 1.2:
		vel.y = 0.0
		pos.y = radius
	return hit[2]


## Simuliert seconds voraus (in kleinen Schritten), ohne Autos.
func advance(seconds: float, arena: RefCounted) -> void:
	var left := clampf(seconds, 0.0, 1.0)
	while left > 0.0001:
		var dt := minf(left, 1.0 / 60.0)
		step(dt, arena)
		left -= dt


## Berührt das Auto (Position am Boden, Ausrichtung, Tempo) den Ball? Dann bekommt der Ball den Stoß.
## Liefert die Annäherung (m/s, >= 0) oder -1, wenn sie sich nicht berühren. push = false: nur aus dem
## Auto schieben, ohne Stoß (kurz nach dem letzten Stoß desselben Autos).
func hit_by_car(car_pos: Vector3, car_basis: Basis, car_vel: Vector3, push := true) -> float:
	var off := _from_car(car_pos, car_basis)
	var d := off.length()
	var reach := radius + CAR_RADIUS
	if d >= reach:
		return -1.0
	var n := off / d if d > 0.001 else -car_basis.z
	pos += n * (reach + 0.02 - d)
	var approach := (car_vel - vel).dot(n)
	if approach <= 0.0 or not push:
		return 0.0
	# Flacher als die Berührung: Der Ball ist viel größer als das Auto und flöge sonst fast nur hoch
	var flat_n := Vector3(n.x, n.y * HIT_FLATTEN, n.z).normalized()
	vel += flat_n * approach * (1.0 + HIT_BOUNCE)
	# Der Schub wächst mit der Annäherung: Wer nur mitrollt oder klemmt, pumpt kein Tempo hinein
	var dir := Vector3(n.x, n.y * 0.4 + HIT_LIFT, n.z).normalized()
	vel += dir * car_vel.length() * HIT_PUSH * clampf(approach / 8.0, 0.0, 1.0)
	vel = vel.limit_length(MAX_SPEED)
	return approach


## Vom nächsten Punkt des Autos (Kapsel) zur Ballmitte.
func _from_car(car_pos: Vector3, car_basis: Basis) -> Vector3:
	var center := car_pos + car_basis.y * CAR_HEIGHT
	var a := center + car_basis.z * CAR_REAR
	var b := center - car_basis.z * CAR_FRONT
	var ab := b - a
	return pos - (a + ab * clampf((pos - a).dot(ab) / ab.length_squared(), 0.0, 1.0))


## Klemmt der Ball zwischen Auto und Wand, muss das Auto zurück: so weit (m), sonst null.
func squeeze_out(car_pos: Vector3, car_basis: Basis) -> Vector3:
	var off := _from_car(car_pos, car_basis)
	var deep := radius + CAR_RADIUS - off.length()
	if deep <= 0.0:
		return Vector3.ZERO
	var back := Vector3(-off.x, 0.0, -off.z)
	return back.normalized() * deep if back.length() > 0.05 else Vector3.ZERO


## Stoß eines anderen Rechners dazurechnen: dv = Tempoänderung dort, after = Tempo dort danach.
## Entlang der Stoßrichtung wird höchstens bis zum gemeldeten Tempo beschleunigt. Allein kommt so genau
## das gemeldete Tempo heraus; zwei Stöße gegeneinander heben sich auf, zwei in dieselbe Richtung
## zählen nicht doppelt.
func add_impulse(dv: Vector3, after: Vector3) -> void:
	var strength := dv.length()
	if strength < 0.01:
		return
	var n := dv / strength
	vel += n * clampf(after.dot(n) - vel.dot(n), 0.0, strength)
	vel = vel.limit_length(MAX_SPEED)


func copy_from(other: RefCounted) -> void:
	pos = other.pos
	vel = other.vel
