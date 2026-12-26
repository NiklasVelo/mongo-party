extends Node
## Test der hängenden Haare und Bärte (Feld "hang", docs/kosmetik.md), als Szene, weil die Figur Autoloads nutzt:
##   godot --headless --path . res://tools/haare_test.tscn
## Aufrecht, beim Laufen und Springen wippt alles genau wie ohne das Feld (alte Formel steht hier im Test). Kopfüber
## hängt jede Gruppe herunter, keine Spitze steckt im Boden, im Kopf oder im Rumpf, danach liegt alles schnell wieder
## in Ruhe. Mit „-- --kosten“ misst er dazu die Rechenzeit mit 12 Figuren. Endet mit 0 oder 1.

const CharacterScene := preload("res://core/character/character.tscn")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const CosmeticMesh := preload("res://core/cosmetics/cosmetic_mesh.gd")
const CosmeticMotion := preload("res://core/cosmetics/cosmetic_motion.gd")
const STEP := 1.0 / 60.0
## So tief darf eine Spitze höchstens in den Boden (m)
const SINK := 0.03
## So weit darf eine Gruppe kopfüber höchstens über die Waagerechte zeigen
const MAX_UP := 15.0
## So lange darf eine Gruppe beim Überschlagen dafür brauchen (s)
const GRACE := 0.25
## So lange darf eine Spitze höchstens im Körper stecken, etwa wenn sich jemand bäuchlings auf seinen Bart legt (s)
const SQUEEZED := 0.35
## Größte Drehung in einem Bild, wenn der Kopf langsam kippt und die Haare überfallen (Grad)
const MAX_JUMP := 15.0
const PIECES: Array[String] = ["miku_twintails", "femme_soule", "vokuhila", "rauschebart", "wikingerbart", "spaghettibart",
	"tastaturhut", "zuckerwattebart", "tastenbart", "raeubermaske", "teto_bohrer"]

var _failed := 0
var _checks := 0


func _ready() -> void:
	for id in PIECES:
		_test_same_upright(id)
		for emote: String in ["kopfstand", "wurm", "umfallen", "salto", "weinen", "helikopter", "kopfkreisel", "oink"]:
			_test_emote(id, emote)
	_test_stiff()
	_test_tilt_limit()
	_test_lying()
	_test_first_frame()
	_test_untouched()
	if "--kosten" in OS.get_cmdline_user_args():
		_measure()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _figure(id: String) -> Character:
	var c: Character = CharacterScene.instantiate()
	add_child(c)
	c.set_process(false)
	# set_cosmetics tut ohne Grafik nichts
	var node := CosmeticMesh.make_node({ CosmeticRegistry.get_cosmetic(id).slot: id })
	c.get_node("Model/Head").add_child(node)
	for motion in _motions(c):
		motion.set_process(false)
		motion._time = 1.0 # sonst zufällig
	return c


func _motions(c: Character) -> Array:
	return c.get_node("Model/Head/Cosmetics").get_children().filter(
			func(n: Node) -> bool: return n is CosmeticMotion and n.hang > 0.0)


func _step(c: Character) -> void:
	c._process(STEP)
	for motion: CosmeticMotion in _motions(c):
		motion._process(STEP)


## Rechnung ohne Schwerkraft, wie sie vor dem Feld "hang" war.
class OldSwing:
	var last := Vector3.ZERO
	var has_last := false
	var angle := Vector2.ZERO
	var speed := Vector2.ZERO
	var time := 0.0

	func step(node: Node3D, swing: float, delta: float) -> Basis:
		time += delta
		var now := node.global_position
		var velocity := Vector3.ZERO
		if has_last and delta > 0.0:
			velocity = (now - last) / delta
			if velocity.length() > 40.0:
				velocity = Vector3.ZERO
		last = now
		has_last = true
		var local := (node.get_parent() as Node3D).global_basis.orthonormalized().inverse() * velocity
		var side := signf(node.position.x) if absf(node.position.x) > 0.05 else 0.0
		var target := Vector2(
				local.z * 0.045 + sin(time * 2.1) * 0.03,
				-local.x * 0.045 + side * clampf(-local.y * 0.05, -0.1, 0.5) + sin(time * 1.6) * 0.02)
		target = target.clampf(-0.6, 0.6)
		speed += ((target - angle) * 90.0 - speed * 9.0) * minf(delta, 0.033)
		angle = (angle + speed * minf(delta, 0.033)).clampf(-0.6, 0.6)
		return Basis.from_euler(Vector3(angle.x, 0.0, angle.y) * swing)


## Stehen, laufen mit Kurve, springen, fallen, schleichen und sitzen: auf 0,001 gleich wie vorher.
func _test_same_upright(id: String) -> void:
	var c := _figure(id)
	_check(not _motions(c).is_empty(), id + ": keine Gruppe mit hang")
	var old: Array[OldSwing] = []
	for motion: CosmeticMotion in _motions(c):
		_check(not motion.profile.is_empty(), id + ": ohne Maße")
		var swing := OldSwing.new()
		swing.time = motion._time
		old.append(swing)
	var worst := 0.0
	for anim: String in ["idle", "run", "jump", "fall", "crouch_walk", "sit", "cheer", "aim", "idle"]:
		c.anim = anim
		c.move_speed = 1.0
		for i in 60:
			var moving := anim in ["run", "jump", "fall", "crouch_walk"]
			if moving:
				c.rotation.y += 0.03
				c.position += c.basis * Vector3(0, 0, -7.0 * STEP)
				c.position.y += { "jump": 5.0, "fall": -9.0 }.get(anim, 0.0) * STEP
			_step(c)
			var motions := _motions(c)
			for k in motions.size():
				var motion: CosmeticMotion = motions[k]
				var want := old[k].step(motion, motion.swing, STEP)
				for axis in 3:
					worst = maxf(worst, (motion.basis[axis] - want[axis]).length())
				_check((motion.get_child(0) as Node3D).position == Vector3.ZERO, id + ": verschoben")
	_check(worst < 0.001, "%s: wippt aufrecht anders als vorher (%.4f)" % [id, worst])
	c.free()


## Punkte des sichtbaren Netzes an der äußeren Hälfte einer Gruppe
func _tip_points(motion: CosmeticMotion) -> PackedVector3Array:
	var result := PackedVector3Array()
	var seen := {}
	var arrays := ((motion.get_child(0) as MeshInstance3D).mesh as ArrayMesh).surface_get_arrays(0)
	for p: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		if p.length() > float(motion.profile["reach"]) * 0.6 and not seen.has(p):
			seen[p] = true
			result.append(p)
	return result


func _test_emote(id: String, emote_id: String) -> void:
	var c := _figure(id)
	for i in 30:
		_step(c)
	var motions := _motions(c)
	var tips := motions.map(_tip_points)
	var emote := EmoteRegistry.get_emote(emote_id)
	var head: Node3D = c.get_node("Model/Head")
	var torso: Node3D = c.get_node("Model/Torso")
	c.play_emote(emote)
	var time := 0.0
	var lowest := INF
	var lowest_at := 0.0
	var steepest := -90.0
	var steepest_at := 0.0
	var inside := 0.0
	var inside_at := 0.0
	var turned := 0.0 # so lange steht der Kopf schon kopfüber
	var stuck := {} # so lange steckt die Spitze schon im Körper
	while c.is_emoting():
		_step(c)
		time += STEP
		turned = turned + STEP if head.global_basis.y.y < -0.9 else 0.0
		for k in motions.size():
			var mesh: Node3D = (motions[k] as Node3D).get_child(0)
			var middle := Vector3.ZERO
			for p: Vector3 in tips[k]:
				var at := mesh.global_transform * p
				middle += at
				if at.y < lowest:
					lowest = at.y
					lowest_at = time
			middle /= tips[k].size()
			var deepest := 0.0
			for box: Array in [[head, Vector3(0.26, 0.25, 0.24)], [torso, Vector3(0.31, 0.35, 0.2)]]:
				var q: Vector3 = ((box[0] as Node3D).global_transform.affine_inverse() * middle).abs()
				var deep := minf(box[1].x - q.x, minf(box[1].y - q.y, box[1].z - q.z))
				deepest = maxf(deepest, deep)
			stuck[k] = stuck.get(k, 0.0) + STEP if deepest > SINK and head.global_basis.y.y < cos(deg_to_rad(CosmeticMotion.HANG_FROM)) else 0.0
			if stuck[k] > inside:
				inside = stuck[k]
				inside_at = time
			if turned > GRACE:
				var dir := (motions[k] as Node3D).global_basis * (motions[k].profile["dir"] as Vector3)
				var up := rad_to_deg(asin(clampf(dir.normalized().y, -1.0, 1.0)))
				if up > steepest:
					steepest = up
					steepest_at = time
	var what := "%s, %s" % [id, emote_id]
	if "--werte" in OS.get_cmdline_user_args():
		print("%-26s tiefste %6.3f @%.2f  steil %4.0f @%.2f  im Körper %.2f s @%.2f" % [what, lowest, lowest_at, steepest,
				steepest_at, inside, inside_at])
	_check(lowest > -SINK, "%s: Spitze %.3f m im Boden bei %.2f s" % [what, -lowest, lowest_at])
	_check(steepest <= MAX_UP, "%s: steht %.0f Grad nach oben bei %.2f s" % [what, steepest, steepest_at])
	_check(inside < SQUEEZED, "%s: Spitze %.2f s lang im Körper bis %.2f s" % [what, inside, inside_at])
	# Danach schnell wieder wie immer
	while head.global_basis.y.y < cos(deg_to_rad(CosmeticMotion.HANG_FROM)):
		_step(c)
	for i in 30:
		_step(c)
	for motion: CosmeticMotion in motions:
		var off := rad_to_deg((motion.basis * (motion.profile["dir"] as Vector3)).angle_to(motion.profile["dir"]))
		_check(off < 6.0, "%s: 0,5 s danach noch %.1f Grad ausgelenkt" % [what, off])
	c.free()


## Starre Bärte und Gesichter (ohne hang) kommen beim Wurm und Helikopter nicht in den Boden.
func _test_stiff() -> void:
	for cosmetic in CosmeticRegistry.all():
		if cosmetic.slot != "beard" and cosmetic.id != "beethoven":
			continue
		for emote: String in ["wurm", "helikopter"]:
			var c := _figure(cosmetic.id)
			var parts: Array[Array] = []
			for mesh: MeshInstance3D in c.get_node("Model/Head/Cosmetics").find_children("*", "MeshInstance3D", true, false):
				parts.append([mesh, mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]])
			c.play_emote(EmoteRegistry.get_emote(emote))
			var low := INF
			var low_at := 0.0
			var frame := 0
			while c.is_emoting():
				_step(c)
				frame += 1
				if frame % 3 != 0:
					continue
				for part in parts:
					var to_world := (part[0] as Node3D).global_transform
					for p: Vector3 in part[1]:
						var y := (to_world * p).y
						if y < low:
							low = y
							low_at = frame * STEP
			_check(low > -SINK, "%s, %s: %.3f m im Boden bei %.2f s" % [cosmetic.id, emote, -low, low_at])
			c.free()


## Kopf langsam neigen: Bis 25 Grad ändert sich nichts, danach wächst es ohne Sprung.
func _test_tilt_limit() -> void:
	for id: String in ["miku_twintails", "vokuhila", "rauschebart"]:
		for axis: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			var c := _figure(id)
			var motion: CosmeticMotion = _motions(c)[0]
			var model: Node3D = c.get_node("Model")
			var before := motion.basis
			for i in 361:
				var degrees := i * 0.5
				model.transform = Transform3D(Basis(axis, deg_to_rad(degrees)), Vector3(0, 3, 0))
				motion._process(STEP)
				if degrees <= CosmeticMotion.HANG_FROM - 0.01:
					_check(not motion._hanging, "%s: hängt schon bei %.1f Grad" % [id, degrees])
				if i > 0:
					var jump := rad_to_deg(before.get_rotation_quaternion().angle_to(motion.basis.get_rotation_quaternion()))
					_check(jump < MAX_JUMP, "%s: springt bei %.1f Grad um %.0f Grad" % [id, degrees, jump])
				before = motion.basis
			c.free()


## Liegt die ganze Figur (kriechen, vom Schwert gefällt), bleiben die Spitzen über dem Boden. Sitzt sie kopfüber im
## Flugzeug, hängt alles frei nach unten.
func _test_lying() -> void:
	for id in PIECES:
		for how: String in ["crawl", "fall", "sit"]:
			if how == "fall" and CosmeticRegistry.get_cosmetic(id).slot == "beard":
				continue # bäuchlings gefällt steckt schon das Kinn selbst im Boden
			var c := _figure(id)
			for i in 30:
				_step(c)
			c.anim = how
			for i in 120:
				if how != "crawl":
					c.rotation.x = -minf(i / 20.0, 1.0) * (PI / 2.0 if how == "fall" else PI)
				_step(c)
				for motion: CosmeticMotion in _motions(c):
					if how == "sit":
						continue
					var low := INF
					for p in _tip_points(motion):
						low = minf(low, ((motion.get_child(0) as Node3D).global_transform * p).y)
					_check(low > -SINK, "%s, %s: Spitze %.3f m im Boden nach %d Bildern" % [id, how, -low, i])
			if how == "sit":
				for motion: CosmeticMotion in _motions(c):
					_check((motion.global_basis * (motion.profile["dir"] as Vector3)).y < -0.4, id + ": hängt kopfüber im Sitz nicht")
			c.free()


## Vorschaubilder rechnen nur ein Bild: gleich beim ersten hängt alles fertig, auch nach einem Teleport.
func _test_first_frame() -> void:
	var c := _figure("miku_twintails")
	c.hold_emote_pose(EmoteRegistry.get_emote("kopfstand"), 2.8)
	var motions := _motions(c)
	for motion: CosmeticMotion in motions:
		motion._process(STEP)
	var first := motions.map(func(m: CosmeticMotion) -> Vector3: return m._dir)
	c.position.x += 20.0
	for motion: CosmeticMotion in motions:
		motion._process(STEP)
	for k in motions.size():
		_check(((motions[k] as Node3D).global_basis * (motions[k].profile["dir"] as Vector3)).y < 0.27, "erstes Bild: hängt nicht")
		_check((first[k] as Vector3).distance_to(motions[k]._dir) < 0.08, "nach Teleport nicht in Ruhelage")
	c.free()


## Fahrzeuge, Hüte und alles ohne das Feld bleiben, wie sie sind.
func _test_untouched() -> void:
	for cosmetic in CosmeticRegistry.all():
		var node := CosmeticMesh.make_node({ cosmetic.slot: cosmetic.id })
		for motion in node.get_children():
			if motion is CosmeticMotion:
				_check((motion.hang > 0.0) == (cosmetic.id in PIECES), cosmetic.id + ": hang unerwartet")
		node.free()


## Rechenzeit je Bild für 12 Figuren mit den teuersten Haaren und Bart, aufrecht und im Kopfstand.
func _measure() -> void:
	var figures: Array[Character] = []
	var all := []
	for i in 12:
		var c := _figure(["miku_twintails", "femme_soule"][i % 2])
		c.get_node("Model/Head/Cosmetics").add_child(CosmeticMesh.make_node({ "beard": "wikingerbart" }))
		figures.append(c)
		all.append_array(c.get_node("Model/Head").find_children("*", "Node3D", true, false).filter(
				func(n: Node) -> bool: return n is CosmeticMotion))
	for motion: CosmeticMotion in all:
		motion.set_process(false)
	for pose: String in ["aufrecht (ohne hang)", "aufrecht", "Kopfstand"]:
		for motion: CosmeticMotion in all:
			motion.hang = 0.0 if "ohne" in pose else 1.0
		for c in figures:
			c.stop_emote()
			if pose == "Kopfstand":
				c.hold_emote_pose(EmoteRegistry.get_emote("kopfstand"), 2.8)
		var best := INF
		for i in 300:
			var start := Time.get_ticks_usec()
			for motion: CosmeticMotion in all:
				motion._process(STEP)
			best = minf(best, Time.get_ticks_usec() - start)
		print("Kosten, 12 Figuren, %d Gruppen, %s: %.3f ms je Bild" % [all.size(), pose, best / 1000.0])
	for c in figures:
		c.free()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		if _failed <= 60:
			printerr("FEHLER: ", what)
