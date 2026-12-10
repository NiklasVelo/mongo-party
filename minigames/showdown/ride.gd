extends RefCounted
## Showdown-Mutation „Zu Pferd“: die Bahn der beiden Reiter als reine Funktion der Serverzeit.
## Server und Clients rechnen mit denselben Werten (to_data), also sehen alle dasselbe, und der
## Server kann prüfen, wo jemand zu einem beliebigen Zeitpunkt war.
##
## Beide reiten auf demselben Kreis in dieselbe Richtung, einander gegenüber (Index 0 startet
## links, 1 rechts). Jeder wird mal schneller, mal langsamer, immer spiegelgleich: So wandert
## der Gegner im Blickfeld hin und her, für beide gleich weit und gleich schnell.

## Passt zwischen Fässer/Veranden (z < -5,7) und Tribüne (z > 5,7).
const RADIUS := 4.8
## Umlauftempo (rad/s): ein Umlauf dauert 7,4 s.
const SPEED := 0.85
## Schwankung um das Umlauftempo: [Ausschlag (rad), Frequenz (rad/s)]
const SWAY := [[0.16, 1.9], [0.1, 3.1]]
## Höhe der Figur über dem Boden (Füße), so dass sie im Sattel sitzt.
const RIDER_HEIGHT := 0.62
const EYE := 1.67
const STRIDES := 1.9 # Galoppsprünge pro Sekunde
const BOB := 0.06
## So lange (s) läuft ein Pferd nach dem Anhalten noch ungefähr aus.
const BRAKE := 0.8
## Körper der Figur, Füße im Ursprung (wie im Duell zu Fuß)
const BODY := AABB(Vector3(-0.38, 0.0, -0.38), Vector3(0.76, 1.95, 0.76))

var start := 0.0 # Serverzeit (s)
var base := 0.0 # schon gerittene Zeit bei start
var rate := 1.0 # Tempo, 1 = normal
var direction := 1.0 # 1 oder -1
var sway_phase := Vector2.ZERO
var stopped := INF # ab dieser Serverzeit bremsen die Pferde


## Neue Bahn mit zufälliger Richtung (nur Server).
static func create(now: float) -> RefCounted:
	return from_data([now, 0.0, 1.0, 1.0 if randf() < 0.5 else -1.0,
			Vector2(randf() * TAU, randf() * TAU)])


static func from_data(data: Array) -> RefCounted:
	var ride := new()
	ride.start = data[0]
	ride.base = data[1]
	ride.rate = data[2]
	ride.direction = data[3]
	ride.sway_phase = data[4]
	return ride


func to_data() -> Array:
	return [start, base, rate, direction, sway_phase]


## Dieselbe Bahn ab now mit anderem Tempo, ohne Sprung.
func continued(now: float, new_rate: float) -> RefCounted:
	return from_data([now, ride_time(now), new_rate, direction, sway_phase])


## Gerittene Zeit zur Serverzeit time (steht nach dem Bremsen still).
func ride_time(time: float) -> float:
	var ridden := maxf(minf(time, stopped) - start, 0.0)
	if time > stopped:
		ridden += BRAKE * (1.0 - exp(-(time - stopped) / BRAKE))
	return base + ridden * rate


## Wie flott es gerade vorwärtsgeht (0..1), für die Galopp-Bewegung.
func pace(time: float) -> float:
	var value := clampf(0.4 + 0.6 * rate, 0.0, 1.0)
	return value * exp(-(time - stopped) / BRAKE) if time > stopped else value


func _sway(t: float) -> float:
	return SWAY[0][0] * sin(SWAY[0][1] * t + sway_phase.x) + SWAY[1][0] * sin(SWAY[1][1] * t + sway_phase.y)


## Stelle des Pferds auf dem Boden.
func ground(index: int, time: float) -> Vector3:
	var t := ride_time(time)
	var sway := _sway(t) * (1.0 if index == 0 else -1.0)
	var angle := (PI if index == 0 else 0.0) + direction * (SPEED * t + sway)
	return Vector3(cos(angle), 0.0, sin(angle)) * RADIUS


## Auf und Ab des Galopps (m).
func bob(index: int, time: float) -> float:
	return BOB * sin(stride(index, time)) * pace(time)


## Schrittphase (rad) für die Beine.
func stride(index: int, time: float) -> float:
	return TAU * STRIDES * ride_time(time) + index * 1.7


## Füße der Figur im Sattel.
func rider(index: int, time: float) -> Vector3:
	return ground(index, time) + Vector3.UP * (RIDER_HEIGHT + bob(index, time))


## Augen: Das Auf und Ab kommt nur gedämpft an, damit man zielen kann.
func eye(index: int, time: float) -> Vector3:
	return ground(index, time) + Vector3.UP * (RIDER_HEIGHT + EYE + bob(index, time) * 0.4)


## Gierwinkel des Pferds (Laufrichtung; vorn ist -Z).
func heading(index: int, time: float) -> float:
	var pos := ground(index, time)
	return yaw_of(Vector3(-pos.z, 0.0, pos.x) * direction)


## Gierwinkel vom Pferd zur Kreismitte: dahin schaut der Reiter von sich aus.
func inward(index: int, time: float) -> float:
	return yaw_of(-ground(index, time))


## Gierwinkel zum Gegner.
func facing(index: int, time: float) -> float:
	return yaw_of(ground(1 - index, time) - ground(index, time))


## Trifft der Strahl den Reiter, so wie er zur Serverzeit time saß? Trefferpunkt oder null.
func hit(index: int, time: float, origin: Vector3, dir: Vector3) -> Variant:
	var body := Transform3D(Basis(Vector3.UP, facing(index, time)), rider(index, time))
	var to_body := body.affine_inverse()
	var point: Variant = BODY.intersects_ray(to_body * origin, to_body.basis * dir)
	return body * (point as Vector3) if point != null else null


static func yaw_of(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)
