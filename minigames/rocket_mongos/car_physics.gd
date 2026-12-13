extends RefCounted
## Fahrphysik eines Raketenautos (Rocket Mongos), ohne Physik-Engine und ohne Autoloads.
## Jeder Spieler rechnet sein eigenes Auto (wie im Kartrennen), der Server bekommt nur den Zustand.
##
## Am Boden: Gas, Bremse, Lenkung, Haftung (seitliches Rutschen wird abgebaut, nach einem Rempler
## langsamer). Springen hebt ab; ein zweiter Sprung in der Luft mit Richtung ist ein Salto in diese
## Richtung (Schub), ohne Richtung ein Doppelsprung. In der Luft kippt Vor/Zurück die Nase, Links/Rechts
## dreht, der Boost schiebt in Richtung der Nase (so fliegt man zum Ball). Vorne ist -Z.

const MAX_SPEED := 16.0
const BOOST_SPEED := 27.0
const ACCEL := 15.0
const BOOST_ACCEL := 24.0
const BRAKE := 32.0
const REVERSE_MAX := 9.0
const COAST := 4.0
## Über dem Höchsttempo wird so stark (m/s²) abgebremst, z. B. nach einem Rempler von hinten
const OVERSPEED_DRAG := 10.0
## Lenkung in rad/s: bei wenig Tempo, bei Höchsttempo
const TURN_SLOW := 2.6
const TURN_FAST := 1.6
const GRIP := 10.0
## Rutscht das Auto schneller als das seitwärts (z. B. nach einem Rempler), hält es schlechter
const SLIDE_SPEED := 6.0
const SLIDE_GRIP := 2.5
const GRAVITY := 22.0
const JUMP_SPEED := 8.0
const DOUBLE_JUMP := 6.5
const FLIP_IMPULSE := 10.0
const FLIP_TIME := 0.55
## So lange nach dem Absprung geht der zweite Sprung
const FLIP_WINDOW := 1.4
const AIR_PITCH := 3.6
const AIR_YAW := 2.6
const AIR_MAX := 32.0
## Boost: Verbrauch und Nachfüllen je Sekunde (Unterzahl bekommt mehr, siehe regen)
const BOOST_USE := 33.0
const BOOST_REGEN := 2.9
const BOOST_START := 34.0
## Kollisionskugel für Wände (Mitte so hoch über dem Boden)
const BODY_RADIUS := 1.1

var pos := Vector3.ZERO
var vel := Vector3.ZERO
## Ausrichtung des Autos (Physik); am Boden nur gedreht um die Hochachse
var basis := Basis.IDENTITY
var on_ground := true
var boost := BOOST_START
var boosting := false
## Nachfüllen je Sekunde (Unterzahl: mehr)
var regen := BOOST_REGEN
var steer_shown := 0.0
var _air_time := 0.0
var _can_flip := false
var _flip_left := 0.0
var _flip_axis := Vector3.RIGHT
var _flip_total := 0.0


## Auto an einen Startplatz stellen (Anstoß).
func place(p: Vector3, yaw: float) -> void:
	pos = p
	vel = Vector3.ZERO
	basis = Basis(Vector3.UP, yaw)
	on_ground = true
	boosting = false
	_flip_left = 0.0
	_can_flip = false


func yaw() -> float:
	var f := forward_flat()
	return atan2(-f.x, -f.z)


## Nase waagerecht (am Boden = Fahrtrichtung).
func forward_flat() -> Vector3:
	var f := -basis.z
	f.y = 0.0
	if f.length() < 0.05:
		f = basis.y * signf(-basis.z.y) # Nase senkrecht: Dach zeigt die Richtung
		f.y = 0.0
	return f.normalized() if f.length() > 0.001 else Vector3.FORWARD


## Gezeigte Ausrichtung: mit Salto-Drehung.
func shown_basis() -> Basis:
	if _flip_left <= 0.0:
		return basis
	var angle := TAU * (1.0 - _flip_left / FLIP_TIME)
	return Basis(_flip_axis, angle) * basis


## Ein Schritt. input: { "throttle": -1..1, "steer": -1..1 (links +), "jump": gerade gedrückt,
## "boost": gehalten }. Liefert Ereignisse: { "jumped", "flipped", "landed", "wall": Aufprall (m/s) }.
func step(input: Dictionary, delta: float, arena: RefCounted) -> Dictionary:
	var events := { "jumped": false, "flipped": false, "landed": false, "wall": 0.0 }
	var throttle := clampf(float(input.get("throttle", 0.0)), -1.0, 1.0)
	var steer := clampf(float(input.get("steer", 0.0)), -1.0, 1.0)
	steer_shown = lerpf(steer_shown, steer, 1.0 - exp(-10.0 * delta))
	var jump: bool = input.get("jump", false)
	boosting = bool(input.get("boost", false)) and boost > 0.0
	if boosting:
		boost = maxf(0.0, boost - BOOST_USE * delta)
	else:
		boost = minf(100.0, boost + regen * delta)
	_flip_left = maxf(0.0, _flip_left - delta)
	if on_ground and vel.y > 1.0:
		on_ground = false # von einem Rempler angehoben
		_air_time = 0.0
		_can_flip = true
	if on_ground:
		_drive(throttle, steer, delta)
		if jump:
			vel.y = JUMP_SPEED
			on_ground = false
			_air_time = 0.0
			_can_flip = true
			events["jumped"] = true
	else:
		_air_time += delta
		if jump and _can_flip and _air_time < FLIP_WINDOW and _air_time > 0.05:
			_can_flip = false
			var dir := forward_flat() * throttle + forward_flat().cross(Vector3.UP) * -steer
			if dir.length() > 0.3:
				dir = dir.normalized()
				vel += dir * FLIP_IMPULSE
				vel.y = maxf(vel.y, 2.0)
				_flip_axis = Vector3.UP.cross(dir).normalized()
				_flip_left = FLIP_TIME
				events["flipped"] = true
			else:
				vel.y = maxf(vel.y, 0.0) + DOUBLE_JUMP
				events["jumped"] = true
		elif _flip_left <= 0.0:
			basis = basis.rotated(basis.x, -throttle * AIR_PITCH * delta)
			basis = basis.rotated(basis.y, steer * AIR_YAW * delta).orthonormalized()
		if boosting:
			vel += -basis.z * BOOST_ACCEL * delta
			vel = vel.limit_length(AIR_MAX)
		vel.y -= GRAVITY * delta
	pos += vel * delta
	# Landen
	if not on_ground and pos.y <= 0.0 and vel.y <= 0.0:
		pos.y = 0.0
		vel.y = 0.0
		on_ground = true
		_flip_left = 0.0
		basis = Basis(Vector3.UP, yaw())
		events["landed"] = true
	elif on_ground:
		pos.y = 0.0
	# Wände und Decke (Kugel um die Mitte des Autos)
	var center := pos + Vector3.UP * BODY_RADIUS
	var hit: Array = arena.collide(center, vel, BODY_RADIUS, 0.25, 0.1, false)
	pos = hit[0] - Vector3.UP * BODY_RADIUS
	vel = hit[1]
	events["wall"] = hit[2]
	if pos.y < 0.0:
		pos.y = 0.0
	return events


## Tempoänderung von außen (Rempler, Explosion).
func push(dv: Vector3) -> void:
	vel += dv
	if dv.y > 1.0 and on_ground:
		on_ground = false
		_air_time = 0.0
		_can_flip = true


func _drive(throttle: float, steer: float, delta: float) -> void:
	var forward := forward_flat()
	var speed := vel.dot(forward)
	var lateral := vel - forward * speed
	lateral.y = 0.0
	var top := BOOST_SPEED if boosting else MAX_SPEED
	if boosting:
		speed = move_toward(speed, BOOST_SPEED, BOOST_ACCEL * delta) if speed < BOOST_SPEED else speed
	elif throttle > 0.0:
		if speed < top * throttle:
			speed = move_toward(speed, top * throttle, (ACCEL if speed >= 0.0 else BRAKE) * delta)
	elif throttle < 0.0:
		speed = move_toward(speed, -REVERSE_MAX, (BRAKE if speed > 0.0 else ACCEL * 0.7) * delta)
	else:
		speed = move_toward(speed, 0.0, COAST * delta)
	if speed > top:
		speed = move_toward(speed, top, OVERSPEED_DRAG * delta)
	var grip_speed := clampf(absf(speed) / 5.0, 0.0, 1.0)
	var rate := lerpf(TURN_SLOW, TURN_FAST, clampf(absf(speed) / BOOST_SPEED, 0.0, 1.0))
	var turn := steer * rate * grip_speed * (signf(speed) if absf(speed) > 0.1 else 1.0) * delta
	basis = Basis(Vector3.UP, yaw() + turn)
	var grip := GRIP if lateral.length() < SLIDE_SPEED else SLIDE_GRIP
	lateral = lateral.lerp(Vector3.ZERO, 1.0 - exp(-grip * delta))
	vel = forward_flat() * speed + lateral
