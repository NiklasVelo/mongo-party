extends Node3D
## Bewegliche Gruppe einer Kosmetik: wippt gefedert mit (Zöpfe, Bart) oder dreht sich
## (Propeller). Nur Optik, jeder Rechner rechnet für sich.

## Stärke des Wippens (0 = aus, negativ = neigt sich andersherum, für stehende Ohren).
@export var swing := 0.0
## Drehung um die Hochachse in Grad pro Sekunde.
@export var spin := 0.0
## Wie weit die Gruppe bei geneigtem Kopf der Schwerkraft folgt (0 = gar nicht, 1 = ganz).
@export var hang := 0.0
## Der Kopf kreiselt (Emote „Kopfkreisel“, emote_head.gd setzt es): So weit fliegt die Gruppe nach außen, 0 bis 1,
## und in diese Richtung dreht er (1 = nach links). Nur für Gruppen mit hang.
var whirl := 0.0
var whirl_turn := -1.0
## Maße der Gruppe für das Hängen, siehe make_profile().
var profile: Dictionary = {}

const STIFFNESS := 90.0
const DAMPING := 9.0
const MAX_ANGLE := 0.6

# Hängen: Bis HANG_FROM Grad Kopfneigung gilt allein das Wippen, ab HANG_FULL zieht die Schwerkraft ganz.
const HANG_FROM := 25.0
const HANG_FULL := 60.0
## Kreiseln: so hoch zeigt die Gruppe über die Waagerechte und so weit schleppt sie hinterher (Bogenmaß)
const WHIRL_RISE := 0.06
const WHIRL_DRAG := 0.3
## Boden und Rumpf halten die Gruppe nicht schlagartig auf, sondern so schnell (Anteil je Sekunde), und lassen
## sie nach dem Aufrichten langsamer wieder los.
const HOLD_IN := 10.0
const HOLD_OUT := 2.5
const HANG_DAMPING := 14.0
## Halbe Maße des Rumpfs (character.tscn) samt etwas Luft
const TORSO := Vector3(0.33, 0.35, 0.24)
## So weit zeigt eine Gruppe kopfüber mindestens vom Kopf weg (Anteil): Bärte mehr, sonst hingen sie im Gesicht.
const OUT := 0.15
const OUT_FRONT := 0.8
## Abstand zum Boden (m) und höchster Winkel, um den die Spitze dafür über die Waagerechte steigt.
const FLOOR_GAP := 0.012
const MAX_RISE := 0.2
## So viel rückt eine Gruppe höchstens hoch, deren Ansatz selbst im Boden steckt (m).
const MAX_LIFT := 0.2

var _last := Vector3.ZERO
var _has_last := false
var _angle := Vector2.ZERO # x: vor/zurück, y: seitlich
var _speed := Vector2.ZERO
var _time := randf() * 10.0
## Die Schwerkraft wirkt gerade oder klingt noch aus.
var _hanging := false
## Richtung der Gruppe in der Welt: Dreht sich nur der Kopf (Salto), hängt sie träge weiter nach unten.
var _dir := Vector3.DOWN
var _dir_speed := Vector3.ZERO
var _hold := 0.0


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_has_last = false
		return
	if spin != 0.0:
		rotate_y(deg_to_rad(spin) * delta)
		return
	_time += delta
	var now := global_position
	var fresh := not _has_last # gerade erschienen: ohne Schwung gleich in die Ruhelage
	var velocity := Vector3.ZERO
	if _has_last and delta > 0.0:
		velocity = (now - _last) / delta
		if velocity.length() > 40.0: # Teleport
			velocity = Vector3.ZERO
			fresh = true
	_last = now
	_has_last = true
	# Geschwindigkeit aus Sicht des Kopfes: Beim Vorwärtslaufen (-Z) hängen Zöpfe nach hinten,
	# beim Fallen fliegen sie nach außen.
	var head := (get_parent() as Node3D).global_basis.orthonormalized()
	var local := head.inverse() * velocity
	var side := signf(position.x) if absf(position.x) > 0.05 else 0.0
	var target := Vector2(
			local.z * 0.045 + sin(_time * 2.1) * 0.03,
			-local.x * 0.045 + side * clampf(-local.y * 0.05, -0.1, 0.5) + sin(_time * 1.6) * 0.02)
	target = target.clampf(-MAX_ANGLE, MAX_ANGLE)
	var dt := minf(delta, 0.033)
	_speed += ((target - _angle) * STIFFNESS - _speed * DAMPING) * dt
	_angle = (_angle + _speed * dt).clampf(-MAX_ANGLE, MAX_ANGLE)
	if hang > 0.0 and not profile.is_empty():
		var tilt := rad_to_deg(acos(clampf(head.y.y, -1.0, 1.0)))
		if tilt > HANG_FROM or _hanging:
			_hang(tilt, head, local, dt, fresh)
			return
	rotation = Vector3(_angle.x, 0.0, _angle.y) * swing
	if whirl > 0.0 and not profile.is_empty():
		var rest: Vector3 = profile["dir"]
		var out: Vector3 = profile["out"]
		var goal := out.rotated(Vector3.UP, -whirl_turn * WHIRL_DRAG) * cos(WHIRL_RISE) + Vector3.UP * sin(WHIRL_RISE)
		basis = _turn(rest, rest.slerp(goal, whirl), out) * basis


## Maße einer Gruppe (Punkte relativ zum Drehpunkt), einmal je Kosmetik gerechnet: "dir" zeigt vom Ansatz
## zur Spitze, "out" waagerecht vom Kopf weg, "reach" ist die Länge, "near" und "far" sind die äußersten
## Punkte der Hälfte am Ansatz und der an der Spitze (für den Boden).
static func make_profile(points: PackedVector3Array, pivot: Vector3) -> Dictionary:
	var reach := 0.0
	for p in points:
		reach = maxf(reach, p.length())
	var tip := Vector3.ZERO
	for p in points:
		if p.length() > reach * 0.6:
			tip += p
	if tip.length() < 0.001:
		return {}
	var dir := tip.normalized()
	var out := Vector3(pivot.x, 0.0, pivot.z)
	out = out.normalized() if out.length() > 0.05 else Vector3.BACK
	var side := dir.cross(out).normalized()
	var flat := side.cross(dir)
	const PARTS := 8
	var best := {}
	for p in points:
		var part := clampi(int(p.dot(dir) / reach * PARTS), 0, PARTS - 1)
		for i in 9: # rundum und dazu das Ende
			var axis := dir if i == 8 else flat * cos(TAU * i / 8.0) + side * sin(TAU * i / 8.0)
			var key := part * 9 + i
			if not best.has(key) or p.dot(axis) > (best[key] as Vector3).dot(axis):
				best[key] = p
	var near := PackedVector3Array()
	var far := PackedVector3Array()
	for key: int in best:
		var list := near if key < PARTS * 9 / 2 else far
		if not list.has(best[key]):
			list.append(best[key])
	# Runde, gebogene Zöpfe rollen am Boden auf die Seite, sonst stünde ihre Spitze hoch. Breites Haar nicht.
	var wide := 0.0
	var deep := 0.0
	for p in best.values():
		wide = maxf(wide, absf(p.dot(side)))
		deep = maxf(deep, absf(p.dot(flat)))
	var roll := signf(pivot.x) if absf(pivot.x) > 0.05 and wide < deep * 1.2 else 0.0
	return { "dir": dir, "out": out, "reach": reach, "near": near, "far": far, "roll": roll,
			"gap": FLOOR_GAP + wide * 0.07 } # 8 Richtungen treffen breite Ecken nicht ganz


## Kopf stark geneigt: Die Gruppe hängt nach unten statt am Kopf zu kleben. Sie weicht Kopf und Rumpf nach
## außen aus und legt sich auf den Boden der Figur. Alles aus Sicht des Kopfs gerechnet.
func _hang(tilt: float, head: Basis, local: Vector3, dt: float, fresh: bool) -> void:
	var weight := hang * smoothstep(HANG_FROM, HANG_FULL, tilt)
	var rest: Vector3 = profile["dir"]
	var out: Vector3 = profile["out"]
	var reach: float = profile["reach"]
	var gap: float = profile["gap"]
	if not _hanging or fresh:
		_dir_speed = Vector3.ZERO
		_dir = head * rest
		_hold = 1.0 if fresh and tilt > HANG_FROM else 0.0
	_hanging = true
	_hold = move_toward(_hold, 1.0 if tilt > HANG_FROM else 0.0, (HOLD_IN if tilt > HANG_FROM else HOLD_OUT) * dt)

	# Boden: waagerecht auf Höhe der Füße (Ursprung der Figur), die Welt wird nicht abgesucht. Wer sitzt oder ganz
	# kopfüber hängt (Flugzeug im Looping), hat keinen.
	var up := Vector3.ZERO
	var height := INF
	var figure := get_parent().get_parent().owner as Node3D if get_parent().get_parent() else null
	var torso := figure.get_node_or_null(^"Model/Torso") as Node3D if figure else null
	if torso and figure.get(&"anim") != "sit" and figure.global_basis.y.y > -0.3:
		up = head.inverse() * Vector3.UP
		height = (global_position.y - figure.global_position.y) / maxf(global_basis.get_scale().y, 0.01)
	var away := out + Vector3(0.0, 0.6, 0.0) # am Boden vom Körper weg
	away = (away - up * away.dot(up)).normalized()

	# Ziel: Schwerkraft und Fahrtwind (so stark wie beim Wippen)
	var down := head.inverse() * Vector3.DOWN
	var wind := (-local * 0.045 * absf(swing)).limit_length(MAX_ANGLE)
	wind.x += sin(_time * 1.6) * 0.02 * absf(swing)
	var pull := down + wind
	var low := clampf(2.0 * (1.0 - height / reach), 0.0, 1.0)
	pull += away * low * 1.5
	# Auf dem Rücken oder der Brust liegend rutscht sie erst über den Kopf, wenn der deutlich nach unten zeigt
	pull += rest * 0.5 * (1.0 - smoothstep(0.2, 0.8, down.y)) * smoothstep(-0.5, 0.0, down.y)
	var room := lerpf(clampf(rest.dot(out), 0.0, OUT), lerpf(OUT, OUT_FRONT, clampf(-out.z, 0.0, 1.0)),
			smoothstep(0.0, 0.7, down.y))
	var target := rest.lerp(_keep_out(pull.normalized(), rest, out, room), weight)
	# Von oben nach unten geht es außen herum, nie durch den Kopf
	target = (target + out * 2.0 * weight * (1.0 - weight) * smoothstep(0.0, 1.0, down.y)).normalized()
	target = head * target
	if fresh:
		_dir = target
	else:
		# Liegt das Ziel gegenüber, schwingt sie außen herum statt mitten hindurch
		target = (target + head * out * 1.5 * smoothstep(0.0, 1.0, -_dir.dot(target))).normalized()
		_dir_speed += ((target - _dir) * STIFFNESS - _dir_speed * HANG_DAMPING) * dt
		_dir = (_dir + _dir_speed * dt).normalized()
	if weight == 0.0 and _hold == 0.0 and _dir.dot(target) > 0.99995 and _dir_speed.length() < 0.05:
		_hanging = false

	var dir := _keep_out(head.inverse() * _dir, rest, out, lerpf(minf(room, rest.dot(out)), room, weight))
	_dir = head * dir # rutscht am Kopf entlang, statt sich innen aufzustauen
	var sway := Basis.from_euler(Vector3(_angle.x, 0.0, _angle.y) * swing * (1.0 - weight))
	if profile["roll"] != 0.0:
		sway = Basis(rest, float(profile["roll"]) * PI / 2.0 * low * weight) * sway
	var turn := _turn(rest, dir, out) * sway
	var lift := 0.0
	if _hold > 0.0:
		var to_torso := Transform3D()
		var push := out
		if torso:
			to_torso = torso.global_transform.affine_inverse() * (get_parent() as Node3D).global_transform
			to_torso = to_torso.translated_local(position)
			# Quer aus dem Rumpf heraus: nach hinten, vorn oder zur Seite, je nachdem, wo sie am Kopf sitzt
			var across := Vector3(signf(out.x), 0, 0) if absf(out.x) > absf(out.z) else Vector3(0, 0, signf(out.z))
			push = (to_torso.basis.inverse() * across).normalized()
		push = (push + away * low).normalized()
		for i in 5:
			var aside := _way_out(turn, to_torso, push) * _hold if torso else 0.0
			if aside > 0.005:
				dir = (dir + push * minf(aside / (reach * 0.75), 0.6)).normalized()
				turn = _turn(rest, dir, out) * sway
			if height > reach + gap:
				if aside <= 0.005:
					break
				continue
			lift = 0.0
			for p: Vector3 in profile["near"]:
				lift = maxf(lift, gap - height - (turn * p).dot(up))
			lift = minf(lift, MAX_LIFT) * _hold
			var rise := 0.0
			for p: Vector3 in profile["far"]:
				var q := turn * p
				var deep := gap - height - lift - q.dot(up)
				if deep > 0.0:
					rise = maxf(rise, deep / maxf((q - up * q.dot(up)).length(), reach * 0.3))
			var now := asin(clampf(dir.dot(up), -1.0, 1.0))
			if rise < 0.005 or now >= MAX_RISE:
				break
			now = minf(now + rise * _hold, MAX_RISE)
			var level := dir - up * dir.dot(up)
			level = (level + away * maxf(0.0, 0.3 - level.length())).normalized()
			dir = level * cos(now) + up * sin(now)
			turn = _turn(rest, dir, out) * sway
		if height < reach + gap: # was dann noch im Boden steckt, rückt ganz hoch
			for p: Vector3 in profile["far"]:
				lift = maxf(lift, (gap - height - (turn * p).dot(up)) * _hold)
			lift = minf(lift, MAX_LIFT)
	basis = turn
	var offset := turn.inverse() * up * lift
	for child: Node3D in get_children():
		child.position = offset


## So weit (m) muss die Spitze in Richtung push rücken, damit sie aus dem Rumpf kommt (0 = steckt nicht drin).
func _way_out(turn: Basis, to_torso: Transform3D, push: Vector3) -> float:
	var way := (to_torso.basis * push).normalized()
	var result := 0.0
	for share: float in [0.45, 0.7, 0.95]:
		var q := to_torso * (turn * (profile["dir"] as Vector3) * float(profile["reach"]) * share)
		if absf(q.x) >= TORSO.x or absf(q.y) >= TORSO.y or absf(q.z) >= TORSO.z:
			continue
		var exit := INF
		for axis in 3:
			if absf(way[axis]) > 0.01:
				exit = minf(exit, (TORSO[axis] * signf(way[axis]) - q[axis]) / way[axis])
		result = maxf(result, exit)
	return result


## Dreht dir so weit nach außen, dass sie mindestens den Anteil room vom Kopf weg zeigt. Zeigt sie genau in
## den Kopf hinein, bleibt die Gruppe lieber in ihrer Ruhelage liegen.
static func _keep_out(dir: Vector3, rest: Vector3, out: Vector3, room: float) -> Vector3:
	var share := dir.dot(out)
	if share >= room:
		return dir
	var flat := dir - out * share
	flat += (rest - out * rest.dot(out)) * (1.0 - flat.length()) * clampf(-2.0 * share, 0.0, 1.0)
	return flat.normalized() * sqrt(1.0 - room * room) + out * room


## Kürzeste Drehung von a nach b; zeigen sie fast entgegengesetzt, führt sie über out.
static func _turn(a: Vector3, b: Vector3, out: Vector3) -> Basis:
	var middle := (a + b + out * smoothstep(0.3, 1.0, -a.dot(b))).normalized()
	return Basis(Quaternion(middle, b) * Quaternion(a, middle))
