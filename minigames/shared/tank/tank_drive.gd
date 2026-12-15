extends RefCounted
## Fahrmodell der Panzer-Vorlage (docs/panzer.md): reine Rechnung ohne Szene, damit Tests und Bots
## es ohne Fenster nutzen können.
##
## Gesteuert wird wie bei einem echten Panzer: Gas vor/zurück (mit Schwung, Bremsen und Ausrollen),
## lenken dreht die Wanne (auch im Stand, bei voller Fahrt etwas träger), der Turm dreht mit
## begrenztem Tempo unabhängig davon zum Ziel, das Rohr hebt und senkt sich in Grenzen.
## Winkel wie bei PlayerAvatar.facing: 0 = Blick nach -Z, positiv = nach links gedreht.

# --- Fahrwerte (je Panzermodell anpassbar) ---------------------------------------------
## Höchsttempo vorwärts und rückwärts (m/s)
var max_forward := 12.0
var max_reverse := 6.0
## Beschleunigung mit Gas, Bremsen gegen die Fahrtrichtung, Ausrollen ohne Gas (m/s²)
var accel := 9.0
var brake := 20.0
var coast := 5.0
## Drehtempo der Wanne im Stand und bei voller Fahrt (rad/s)
var turn_rate := 1.9
var turn_rate_fast := 1.15
## Wie schnell das Drehen einsetzt und aufhört (1/s); klein = träger
var turn_response := 8.0
## Turm: Drehtempo (rad/s), Rohr: Höhenrichten (rad/s) und Grenzen (rad, + = nach oben)
var turret_rate := 2.6
var pitch_rate := 1.4
var pitch_min := -0.12
var pitch_max := 0.5

# --- Zustand ----------------------------------------------------------------------------
## Tempo entlang der Wanne (m/s, negativ = rückwärts)
var speed := 0.0
## Richtung der Wanne (rad)
var hull_yaw := 0.0
## Aktuelles Drehtempo der Wanne (rad/s), z. B. für das Schaukeln des Modells
var turn_speed := 0.0
## Turm relativ zur Wanne (rad) und Rohrneigung (rad)
var turret_yaw := 0.0
var barrel_pitch := 0.0


## Einen Schritt fahren. throttle: -1 (zurück) .. 1 (vor), steer: -1 (links) .. 1 (rechts),
## aim_yaw/aim_pitch: wohin Turm und Rohr in der Welt zeigen sollen.
func step(delta: float, throttle: float, steer: float, aim_yaw: float, aim_pitch: float) -> void:
	throttle = clampf(throttle, -1.0, 1.0) if is_finite(throttle) else 0.0
	steer = clampf(steer, -1.0, 1.0) if is_finite(steer) else 0.0
	# Tempo: Gas in Fahrtrichtung beschleunigt, Gas dagegen bremst, ohne Gas rollt er aus
	var target := throttle * (max_forward if throttle >= 0.0 else max_reverse)
	var rate := coast
	if absf(throttle) > 0.05:
		rate = brake if speed * throttle < -0.1 else accel
	speed = move_toward(speed, target, rate * delta)
	# Lenken: im Stand schnell, bei voller Fahrt träger; rückwärts wie ein Auto (Heck schwenkt)
	var fast := clampf(absf(speed) / maxf(max_forward, 0.1), 0.0, 1.0)
	var want_turn := -steer * lerpf(turn_rate, turn_rate_fast, fast)
	if speed < -0.5:
		want_turn = -want_turn
	turn_speed = move_toward(turn_speed, want_turn, turn_response * maxf(turn_rate, 0.1) * delta)
	hull_yaw = wrapf(hull_yaw + turn_speed * delta, -PI, PI)
	aim(delta, aim_yaw, aim_pitch)


## Nur Turm und Rohr nachführen (z. B. im Stand oder bei fremden Panzern).
func aim(delta: float, aim_yaw: float, aim_pitch: float) -> void:
	if is_finite(aim_yaw):
		var want := wrapf(aim_yaw - hull_yaw, -PI, PI)
		var diff := wrapf(want - turret_yaw, -PI, PI)
		turret_yaw = wrapf(turret_yaw + clampf(diff, -turret_rate * delta, turret_rate * delta), -PI, PI)
	if is_finite(aim_pitch):
		var goal := clampf(aim_pitch, pitch_min, pitch_max)
		barrel_pitch = move_toward(barrel_pitch, goal, pitch_rate * delta)


## Vorwärtsrichtung der Wanne (waagerecht).
func forward() -> Vector3:
	return Vector3(-sin(hull_yaw), 0.0, -cos(hull_yaw))


## Waagerechte Geschwindigkeit in der Welt.
func velocity() -> Vector3:
	return forward() * speed


## Richtung des Turms in der Welt (rad).
func turret_world_yaw() -> float:
	return wrapf(hull_yaw + turret_yaw, -PI, PI)


## Richtung, in die das Rohr gerade zeigt (Einheitsvektor).
func barrel_direction() -> Vector3:
	var yaw := turret_world_yaw()
	return Vector3(-sin(yaw) * cos(barrel_pitch), sin(barrel_pitch), -cos(yaw) * cos(barrel_pitch))


## Zeigt das Rohr ungefähr dorthin? (tolerance in rad, z. B. für Bots vor dem Schuss)
func aimed_at(aim_yaw: float, aim_pitch: float, tolerance := 0.06) -> bool:
	var pitch_goal := clampf(aim_pitch, pitch_min, pitch_max)
	return absf(wrapf(aim_yaw - turret_world_yaw(), -PI, PI)) <= tolerance \
			and absf(pitch_goal - barrel_pitch) <= tolerance * 2.0


## Ist der Panzer gegen etwas gefahren, bleibt nur so viel Tempo, wie er wirklich geschafft hat.
## moved = tatsächliche waagerechte Geschwindigkeit nach move_and_slide.
func absorb_collision(moved: Vector3) -> void:
	var real := moved.dot(forward())
	if speed > 0.0:
		speed = clampf(real, 0.0, speed)
	elif speed < 0.0:
		speed = clampf(real, speed, 0.0)


## Eingabe für einen Bot oder Autopiloten: Vector2(Gas, Lenkung), um in Weltrichtung dir
## (x/z, muss nicht normiert sein) zu fahren. Liegt das Ziel weit hinten, dreht er auf der Stelle.
static func input_towards(hull_yaw_now: float, dir: Vector2) -> Vector2:
	if dir.length() < 0.01:
		return Vector2.ZERO
	var want := atan2(-dir.x, -dir.y)
	var diff := wrapf(want - hull_yaw_now, -PI, PI)
	var steer := clampf(-diff * 2.0, -1.0, 1.0)
	var throttle := clampf(cos(diff) * 1.4, 0.0, 1.0) if absf(diff) < 1.3 else 0.0
	return Vector2(throttle, steer)
