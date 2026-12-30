extends RefCounted
## Bot für Rocket Mongos (--bot): Wer im Team am nächsten am Ball ist, fährt hinter den Ball und
## schiebt ihn Richtung gegnerisches Tor (springt und macht einen Salto, wenn der Ball hoch liegt),
## der zweite folgt mit Abstand, die anderen verteilen sich vor dem eigenen Tor. Ist der Ball weit weg, rammt er gern einen
## Gegner. Steckt er fest, setzt er zurück. Zu einem ruhigen Ball bremst er vor engen Kurven. Keine Autoloads.
##
## Stärke (core/bot_level.gd, je Bot): Mittel spielt genau wie vor der Einführung. Leicht sieht den Ball zu spät, zielt
## daneben, fährt langsamer und spart am Boost; Schwer boostet früher und bremst auch vor einem rollenden Ball für die
## Kurve. Weiter vorausschauen machte ihn nicht besser (gemessen: Er verfehlte den Ball öfter).

const Arena := preload("res://minigames/rocket_mongos/arena.gd")
const CarPhysics := preload("res://minigames/rocket_mongos/car_physics.gd")
## Langsamer lenkt das Auto kaum noch (CarPhysics: volle Lenkung ab 5 m/s)
const TURN_SPEED_MIN := 5.0
## Bis zu diesem Tempo (m/s) des Balls bremst er vor engen Kurven, je Stufe (leicht, mittel, schwer). Rollt der Ball, löst
## sich ein Kreis um ihn von selbst auf
const CALM_BALL := [3.0, 3.0, 30.0]
const BotLevel := preload("res://core/bot_level.gd")
## Ebenso je Stufe: so weit (s) schaut er dem Ball voraus, …
const LEAD := [0.0, 0.3, 0.3]
## … Gas, …
const THROTTLE := [0.72, 1.0, 1.0]
## … Boost erst mit so viel im Tank, ab diesem Abstand zum Ziel (m) und bis zu diesem Winkel daneben, …
const BOOST_FROM := [60.0, 15.0, 4.0]
const BOOST_DISTANCE := [18.0, 12.0, 9.0]
const BOOST_ANGLE := [0.2, 0.3, 0.3]
## … und so weit (m) zielt er am Ball vorbei (wandert langsam).
const WOBBLE := [1.6, 0.0, 0.0]

var _stuck := 0.0
var _reverse := 0.0
var _flip_wait := -1.0
var _side := 1.0
var _rng := RandomNumberGenerator.new()
var _level := BotLevel.Level.MITTEL
var _time := 0.0
var _phase := 0.0


func _init(seed_value := 0, level := BotLevel.level()) -> void:
	_level = level as BotLevel.Level
	_phase = float(seed_value % 628) / 100.0
	_rng.seed = seed_value
	_side = 1.0 if _rng.randf() < 0.5 else -1.0


## car: CarPhysics, team 0/1, mates/foes: Positionen der anderen. Liefert die Eingabe für car.step().
func think(car: RefCounted, ball_pos: Vector3, ball_vel: Vector3, team: int, arena: RefCounted,
		mates: Array, foes: Array, delta: float) -> Dictionary:
	var input := { "throttle": 0.0, "steer": 0.0, "jump": false, "boost": false }
	var me: Vector3 = car.pos
	_time += delta
	if not car.on_ground:
		# Zweiter Sprung als Salto zum Ball, sonst gerade landen
		if _flip_wait >= 0.0:
			_flip_wait -= delta
			if _flip_wait < 0.0 and _flat(me).distance_to(_flat(ball_pos)) < 5.0:
				input["throttle"] = 1.0
				input["jump"] = true
		return input
	_flip_wait = -1.0
	var lead := ball_pos + ball_vel * float(LEAD[_level])
	var ball := _flat(lead)
	if WOBBLE[_level] > 0.0:
		ball += Vector3(sin(_time * 0.9 + _phase), 0.0, sin(_time * 0.7 + _phase * 2.0)) * WOBBLE[_level]
	var d_ball := _flat(me).distance_to(ball)
	var goal: Vector3 = arena.target_goal(team)
	var own: Vector3 = arena.own_goal(team)
	# Rang im Team nach Abstand zum Ball: 0 greift an, 1 unterstützt, die anderen verteidigen verteilt
	var rank := 0
	for m: Vector3 in mates:
		if _flat(m).distance_to(ball) < d_ball - 2.0:
			rank += 1
	var target: Vector3
	var to_goal := _flat(goal) - ball
	var n := to_goal.normalized() if to_goal.length() > 0.1 else Vector3(0, 0, Arena.attack_sign(team))
	var into_field := Vector3(0, 0, Arena.attack_sign(team))
	if rank == 1 and d_ball > 7.0:
		target = ball - n * 14.0 + n.cross(Vector3.UP) * _side * 6.0
	elif rank >= 2 and d_ball > 7.0:
		var spread := float(rank - 2)
		target = own + into_field * (5.0 + 5.0 * floorf(spread / 2.0)) \
				+ Vector3(ball.x * 0.4 + _side * (2.0 + 4.0 * fmod(spread, 2.0)), 0, 0)
	elif (me - ball).dot(n) > -1.0 and d_ball < 16.0:
		# Auf der falschen Seite des Balls: außen herum dahinter
		var perp := n.cross(Vector3.UP) * _side
		target = ball - n * 7.0 + perp * 5.0
	else:
		# Von hinten anlaufen: weit weg auf einen Punkt hinter dem Ball zielen, nah durch die Mitte
		target = ball - n * clampf(d_ball * 0.35, 0.3, 6.0)
	# Ball weit weg: einen Gegner vor sich rammen
	if d_ball > 24.0:
		for f: Vector3 in foes:
			var to := _flat(f) - _flat(me)
			if to.length() < 16.0 and absf(_angle_to(car, to)) < 0.6:
				target = f
				break
	# Ziele hinter der Wand oder im Tor nützen nichts, außer der Ball liegt selbst in der Toröffnung
	var hw: float = arena.width * 0.5 - 3.0
	var hl: float = arena.length * 0.5 - 3.0
	if rank == 0 and absf(ball_pos.z) > hl and absf(ball_pos.x) < arena.goal_width * 0.5:
		hl = maxf(hl, absf(ball_pos.z))
	target = Vector3(clampf(target.x, -hw, hw), 0.0, clampf(target.z, -hl, hl))
	var to_target := target - me
	to_target.y = 0.0
	var diff := _angle_to(car, to_target)
	input["steer"] = clampf(diff * 2.5, -1.0, 1.0)
	input["throttle"] = THROTTLE[_level]
	var waiting := rank >= 1 and d_ball > 7.0
	if waiting and to_target.length() < 8.0:
		# Am Platz: langsam ausrollen und zum Ball drehen, statt im Kreis zu fahren
		input["throttle"] = clampf(to_target.length() / 8.0, 0.0, 1.0) * 0.6
		if to_target.length() < 2.5:
			input["steer"] = clampf(_angle_to(car, ball - me) * 2.5, -1.0, 1.0)
			input["throttle"] = 0.15 if absf(_angle_to(car, ball - me)) > 0.4 else 0.0
	var speed := (car.vel as Vector3).length()
	# Festgefahren (an der Wand): kurz rückwärts
	if _reverse > 0.0:
		_reverse -= delta
		input["throttle"] = -1.0
		input["steer"] = -input["steer"]
		return input
	_stuck = _stuck + delta if speed < 1.5 and input["throttle"] > 0.5 else 0.0
	if _stuck > 0.9:
		_stuck = 0.0
		_reverse = 1.1
		_side = -_side
	if rank == 0 and ball_vel.length() < CALM_BALL[_level]:
		_slow_for_turn(input, speed, diff, to_target.length())
	input["boost"] = absf(diff) < BOOST_ANGLE[_level] and to_target.length() > BOOST_DISTANCE[_level] \
			and car.boost > BOOST_FROM[_level]
	# Hoher Ball in der Nähe: springen, danach Salto
	var d_raw := _flat(me).distance_to(_flat(ball_pos))
	if ball_pos.y > 2.8 and ball_pos.y < 7.0 and d_raw < 6.0 and absf(diff) < 0.5:
		input["jump"] = true
		_flip_wait = 0.25
	elif d_raw < 4.0 and absf(diff) < 0.3 and speed > 8.0 and _rng.randf() < 0.02:
		input["jump"] = true
		_flip_wait = 0.12
	return input


## Liegt das Ziel innerhalb des Wendekreises, kommt man mit Vollgas nie hin, sondern fährt endlos darum herum (so
## kreisten beide Bots minutenlang um einen liegenden Ball). Dann nur so schnell, dass der Bogen genau zum Ziel führt.
func _slow_for_turn(input: Dictionary, speed: float, diff: float, distance: float) -> void:
	var bend := sin(minf(absf(diff), PI / 2.0))
	if bend < 0.1:
		return
	var turn := lerpf(CarPhysics.TURN_SLOW, CarPhysics.TURN_FAST, clampf(speed / CarPhysics.BOOST_SPEED, 0.0, 1.0))
	var allowed := maxf(TURN_SPEED_MIN, turn * distance / (2.0 * bend))
	if speed > allowed + 1.0:
		input["throttle"] = -1.0
	else:
		input["throttle"] = minf(input["throttle"], allowed / CarPhysics.MAX_SPEED)


func _angle_to(car: RefCounted, dir: Vector3) -> float:
	if dir.length() < 0.01:
		return 0.0
	var want := atan2(-dir.x, -dir.z)
	return wrapf(want - car.yaw(), -PI, PI)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
