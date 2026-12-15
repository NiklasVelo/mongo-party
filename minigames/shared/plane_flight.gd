extends RefCounted
## Flugmodell zum Wiederverwenden: dasselbe Maus-Zielen wie im Minispiel „Flieger“
## (minigames/flieger/flieger.gd, _fly_own/_steer): Ein Zielpunkt (aim_dir) bestimmt, wohin das
## Flugzeug will, es nickt, giert und rollt von selbst dorthin. Gas über throttle, Rollen von Hand
## überschreibt die Automatik. Drehraten und Gas-Tempo kommen unverändert aus flieger.gd; nur das
## Tempo ist je Spiel einstellbar (kleine Karten brauchen langsamere Flugzeuge).
## Das Flugzeug selbst zeigt Biplane (minigames/flieger/biplane.gd) mit der Kosmetik des Spielers.

const Flieger := preload("res://minigames/flieger/flieger.gd")

## Tempo (m/s); im Sturzflug schneller, im Steigflug langsamer (climb_drag je Einheit Steigung)
var min_speed := Flieger.MIN_SPEED
var max_speed := Flieger.MAX_SPEED
var climb_drag := 22.0
## Lage (Blickrichtung -Z), Tempo, Gas 0..1
var basis := Basis()
var speed := 30.0
var throttle := 0.6


## Lenkbefehle Richtung Zielpunkt: Vector3(nicken, gieren, rollen), je -1..1 (wie Flieger._steer).
func steer(aim_dir: Vector3) -> Vector3:
	var local := basis.inverse() * aim_dir
	var forward := -basis.z
	var angle_off := forward.angle_to(aim_dir)
	var pitch := clampf(local.y * 4.0, -1.0, 1.0)
	var yaw := clampf(local.x * 4.0, -1.0, 1.0)
	# Weit neben dem Ziel: in die Kurve legen. Nahe am Ziel: Flügel gerade richten.
	var aggressive := clampf(local.x * 3.0, -1.0, 1.0)
	var wings_level := clampf(basis.x.y * 2.0, -1.0, 1.0)
	var roll := lerpf(wings_level, aggressive, clampf(angle_off / 0.2, 0.0, 1.0))
	return Vector3(pitch, yaw, roll)


## Einen Schritt fliegen. throttle_axis: -1..1 (S/W), roll_axis: -1..1 (A/D, 0 = Automatik).
## Liefert die Verschiebung in der Welt (zur Position addieren).
func step(delta: float, aim_dir: Vector3, throttle_axis := 0.0, roll_axis := 0.0) -> Vector3:
	if not aim_dir.is_finite() or aim_dir.length() < 0.01:
		aim_dir = -basis.z
	throttle = clampf(throttle + throttle_axis * Flieger.THROTTLE_RATE * delta, 0.0, 1.0)
	var cmds := steer(aim_dir.normalized())
	var roll_cmd := cmds.z
	if absf(roll_axis) > 0.1:
		roll_cmd = clampf(roll_axis, -1.0, 1.0)
	var b := basis
	b = b * Basis(Vector3.RIGHT, cmds.x * Flieger.PITCH_RATE * delta)
	b = b * Basis(Vector3.UP, -cmds.y * Flieger.YAW_RATE * delta)
	b = b * Basis(Vector3.BACK, -roll_cmd * Flieger.ROLL_RATE * delta)
	basis = b.orthonormalized()
	var forward := -basis.z
	var target_speed := min_speed + throttle * (max_speed - min_speed) - forward.y * climb_drag
	speed = move_toward(speed, clampf(target_speed, min_speed * 0.8, max_speed * 1.3), 9.0 * delta)
	return forward * speed * delta


## Richtung (rad, wie PlayerAvatar.facing) und Neigung der Nase.
func heading() -> float:
	var f := -basis.z
	return atan2(-f.x, -f.z)


func nose_pitch() -> float:
	return asin(clampf(-basis.z.y, -1.0, 1.0))
