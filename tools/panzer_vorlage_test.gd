extends Node
## Test der Panzer-Vorlage (minigames/shared/tank/, docs/panzer.md) und des geteilten Flugmodells
## (minigames/shared/plane_flight.gd), ohne Fenster:
##   godot --headless --path . res://tools/panzer_vorlage_test.tscn
## Endet mit 0 (alles gut) oder 1.
## Geprüft: Fahrmodell (Schwung, Höchsttempo, Bremsen, rückwärts, Drehen im Stand, Turm mit
## begrenztem Tempo, Rohrgrenzen, Bot-Eingabe, Tempoverlust an Wänden), Lackierungen, Modell
## (Knoten, Umlackieren behält Turm, Leuchten an/aus, Mündung, Sitz), Fahren eines echten
## CharacterBody3D gegen eine Wand, Flugmodell (Werte aus „Flieger“, geradeaus, steigen, Kurve).

const TankScene := preload("res://minigames/shared/tank/tank_vehicle.tscn")
const TankVehicle := preload("res://minigames/shared/tank/tank_vehicle.gd")
const TankDrive := preload("res://minigames/shared/tank/tank_drive.gd")
const TankSkins := preload("res://minigames/shared/tank/tank_skins.gd")
const PlaneFlight := preload("res://minigames/shared/plane_flight.gd")
const Flieger := preload("res://minigames/flieger/flieger.gd")

var _failed := 0
var _checks := 0
var _done: Array[String] = []


func _ready() -> void:
	_test_drive()
	_test_skins()
	_test_model()
	await _test_body()
	_test_flight()
	_check(_done.size() == 5, "nicht bis zum Ende gekommen: %s" % [_done])
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _run(drive: TankDrive, seconds: float, throttle: float, steer: float, aim_yaw := INF, aim_pitch := INF) -> void:
	for i in roundi(seconds * 60.0):
		drive.step(1.0 / 60.0, throttle, steer, drive.turret_world_yaw() if aim_yaw == INF else aim_yaw,
				drive.barrel_pitch if aim_pitch == INF else aim_pitch)


func _test_drive() -> void:
	var drive := TankDrive.new()
	_run(drive, 0.25, 1.0, 0.0)
	_check(drive.speed > 1.0 and drive.speed < drive.max_forward * 0.5, "Schwung beim Anfahren (%.1f)" % drive.speed)
	_run(drive, 4.0, 1.0, 0.0)
	_check(is_equal_approx(drive.speed, drive.max_forward), "Höchsttempo (%.1f)" % drive.speed)
	_check(drive.velocity().is_equal_approx(Vector3(0, 0, -drive.max_forward)), "fährt nicht nach -Z")
	_check(absf(drive.hull_yaw) < 0.001, "dreht ohne Lenken")
	# Gas zurück bremst kräftig, dann rückwärts langsamer
	_run(drive, 0.3, -1.0, 0.0)
	_check(drive.speed < drive.max_forward - 5.0, "Bremsen zu schwach (%.1f)" % drive.speed)
	_run(drive, 4.0, -1.0, 0.0)
	_check(is_equal_approx(drive.speed, -drive.max_reverse), "rückwärts (%.1f)" % drive.speed)
	# Ohne Gas ausrollen
	_run(drive, 3.0, 0.0, 0.0)
	_check(drive.speed == 0.0, "rollt nicht aus (%.2f)" % drive.speed)
	# Drehen auf der Stelle: links = positiver Winkel
	_run(drive, 0.5, 0.0, -1.0)
	_check(drive.hull_yaw > 0.5 and drive.speed == 0.0, "dreht nicht auf der Stelle (%.2f)" % drive.hull_yaw)
	var still_rate := drive.turn_speed
	var fast := TankDrive.new()
	_run(fast, 3.0, 1.0, -1.0)
	_check(fast.turn_speed < still_rate - 0.3, "bei voller Fahrt genauso wendig (%.2f/%.2f)" % [fast.turn_speed, still_rate])
	# Turm: unabhängig von der Wanne, mit begrenztem Tempo; Rohr in Grenzen
	var turret := TankDrive.new()
	turret.step(0.1, 0.0, 0.0, PI / 2.0, 1.5)
	_check(is_equal_approx(turret.turret_yaw, turret.turret_rate * 0.1), "Turm dreht zu schnell")
	_check(is_equal_approx(turret.barrel_pitch, turret.pitch_rate * 0.1), "Rohr hebt zu schnell")
	_run(turret, 2.0, 0.0, 0.0, PI / 2.0, 1.5)
	_check(is_equal_approx(turret.turret_world_yaw(), PI / 2.0), "Turm erreicht das Ziel nicht")
	_check(is_equal_approx(turret.barrel_pitch, turret.pitch_max), "Rohr über die Grenze")
	_check(turret.aimed_at(PI / 2.0, 1.5) and not turret.aimed_at(0.0, 0.0), "aimed_at")
	_check(turret.barrel_direction().is_equal_approx(Vector3(-cos(turret.pitch_max), sin(turret.pitch_max), 0)), "Rohrrichtung")
	_run(turret, 1.0, 0.0, 1.0, PI / 2.0, 0.0)
	_check(is_equal_approx(turret.turret_world_yaw(), PI / 2.0), "Turm hält das Ziel beim Drehen der Wanne nicht")
	# Bots: Eingabe Richtung Ziel
	var ahead := TankDrive.input_towards(0.0, Vector2(0, -1))
	_check(ahead.x > 0.9 and absf(ahead.y) < 0.01, "Bot: geradeaus %s" % ahead)
	var left := TankDrive.input_towards(0.0, Vector2(-1, -0.2))
	_check(left.y < -0.5, "Bot: lenkt nicht links %s" % left)
	var behind := TankDrive.input_towards(0.0, Vector2(0, 1))
	_check(behind.x == 0.0 and absf(behind.y) > 0.9, "Bot: Ziel hinten, dreht nicht auf der Stelle %s" % behind)
	# Wand: Tempo geht auf das, was wirklich gefahren ist
	var wall := TankDrive.new()
	_run(wall, 3.0, 1.0, 0.0)
	wall.absorb_collision(Vector3(0, 0, -2.0))
	_check(is_equal_approx(wall.speed, 2.0), "Wand bremst nicht (%.1f)" % wall.speed)
	wall.absorb_collision(Vector3(0, 0, 5.0))
	_check(wall.speed == 0.0, "Wand schiebt rückwärts")
	var junk := TankDrive.new()
	junk.step(0.1, NAN, INF, NAN, NAN)
	_check(junk.speed == 0.0 and is_finite(junk.hull_yaw) and is_finite(junk.turret_yaw), "Unsinn bei der Eingabe")
	_done.append("fahren")


func _test_skins() -> void:
	_check(TankSkins.IDS.size() == TankSkins.SKINS.size(), "Lackierungen ohne Reihenfolge")
	for id: String in TankSkins.IDS:
		_check(TankSkins.SKINS.has(id) and TankSkins.display_name(id) != "", "Lackierung %s" % id)
		_check(TankSkins.pattern(id) in ["", "spots", "stripes"], "Muster von %s" % id)
	_check(TankSkins.sanitize("gibtsnicht") == "standard", "unbekannte Lackierung")
	var seen := {}
	var id := "standard"
	for i in TankSkins.IDS.size():
		seen[id] = true
		id = TankSkins.next(id)
	_check(seen.size() == TankSkins.IDS.size() and id == "standard", "Durchschalten erreicht nicht alle")
	_check(TankSkins.base_color("player", Color.RED).r > 0.5, "Spielerfarbe als Lack")
	_check(TankSkins.default_for(5) == TankSkins.default_for(5) and TankSkins.default_for(5) != "player", "feste Lackierung")
	_done.append("lack")


func _test_model() -> void:
	var tank: TankVehicle = TankScene.instantiate()
	add_child(tank)
	tank.build(Color.BLUE, "tiger")
	_check(tank.has_node(^"Body/Turret/BarrelPivot/Barrel"), "Knoten fehlen")
	var meshes := tank.find_children("*", "MeshInstance3D", true, false)
	_check(meshes.size() > 40, "Modell zu einfach (%d Teile)" % meshes.size())
	tank.set_aim(0.5, 0.2)
	var turret: Node3D = tank.get_node(^"Body/Turret")
	_check(is_equal_approx(turret.rotation.y, 0.5) and is_equal_approx((tank.get_node(^"Body/Turret/BarrelPivot") as Node3D).rotation.x, 0.2), "set_aim")
	tank.set_aim(0.5, 5.0)
	_check(is_equal_approx(tank.drive.barrel_pitch, tank.drive.pitch_max), "set_aim hält die Rohrgrenze nicht")
	tank.set_highlight(true)
	tank.set_skin("winter")
	turret = tank.get_node(^"Body/Turret")
	_check(tank.skin == "winter" and is_equal_approx(turret.rotation.y, 0.5), "Umlackieren verliert den Turm")
	var lit := tank.find_children("*", "MeshInstance3D", true, false).filter(
			func(m: MeshInstance3D) -> bool: return m.material_overlay == TankVehicle.glow_material())
	_check(lit.size() == tank.find_children("*", "MeshInstance3D", true, false).size(), "Leuchten nach dem Umlackieren weg")
	tank.set_highlight(false)
	_check(tank.find_children("*", "MeshInstance3D", true, false).all(
			func(m: MeshInstance3D) -> bool: return m.material_overlay == null), "Leuchten geht nicht aus")
	tank.set_skin("gibtsnicht")
	_check(tank.skin == "standard", "unbekannte Lackierung im Modell")
	# Mündung vorn am Rohr, Sitz oben im Turm, Kollision groß genug
	tank.set_aim(0.0, 0.0)
	var muzzle := tank.muzzle_position()
	_check(muzzle.z < -3.0 and muzzle.y > 1.2, "Mündung %s" % muzzle)
	_check(tank.seat_position().y > 1.6, "Sitz in der Wanne")
	var col := TankVehicle.make_collision_shape()
	_check((col.shape as BoxShape3D).size.x > 2.5 and col.name == &"TankHull", "Kollisionsform")
	col.free()
	tank.fire_fx()
	_check((tank.get_node(^"Body/Turret/BarrelPivot/Barrel") as Node3D).position.z > 0.3, "kein Rückstoß")
	tank.queue_free()
	_done.append("modell")


## Echter CharacterBody3D auf einem Boden fährt mit drive_body los und bleibt an einer Wand stehen.
func _test_body() -> void:
	var world := Node3D.new()
	add_child(world)
	_static_box(world, Vector3(200, 1, 200), Vector3(0, -0.5, 0)) # Boden
	_static_box(world, Vector3(20, 6, 1), Vector3(0, 3, -20)) # Wand vorn
	var body := CharacterBody3D.new()
	world.add_child(body)
	body.add_child(TankVehicle.make_collision_shape())
	body.position = Vector3(0, 0.05, 0)
	var tank: TankVehicle = TankScene.instantiate()
	body.add_child(tank)
	tank.build(Color.GREEN)
	for i in 240:
		await get_tree().physics_frame
		tank.drive_body(body, 1.0 / 60.0, 1.0, 0.0, 0.0, 0.0)
		tank.animate(1.0 / 60.0)
	var front := body.global_position.z - TankVehicle.HULL_SHAPE.z * 0.5
	_check(body.global_position.z < -8.0, "fährt nicht los (%s)" % body.global_position.snappedf(0.1))
	_check(front > -19.6, "fährt durch die Wand (%s)" % body.global_position.snappedf(0.1))
	_check(absf(tank.drive.speed) < 1.0, "Tempo an der Wand nicht weg (%.1f)" % tank.drive.speed)
	_check(absf(body.global_position.y) < 0.3, "fällt durch den Boden oder schwebt (%.2f)" % body.global_position.y)
	world.queue_free()
	await get_tree().process_frame
	_done.append("koerper")


func _static_box(parent: Node3D, size: Vector3, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	body.position = pos
	parent.add_child(body)


func _test_flight() -> void:
	var flight := PlaneFlight.new()
	_check(flight.min_speed == Flieger.MIN_SPEED and flight.max_speed == Flieger.MAX_SPEED, "Tempo nicht aus Flieger")
	flight.speed = 30.0
	var moved := Vector3.ZERO
	for i in 60:
		moved += flight.step(1.0 / 60.0, Vector3.FORWARD)
	_check(moved.z < -20.0 and absf(moved.x) < 0.5 and absf(moved.y) < 0.5, "fliegt nicht geradeaus %s" % moved)
	_check(flight.steer(Vector3.FORWARD).is_zero_approx(), "lenkt ohne Grund")
	# Ziel oben: Nase geht hoch
	for i in 60:
		flight.step(1.0 / 60.0, Vector3(0, 1, -1))
	_check(flight.nose_pitch() > 0.3, "steigt nicht (%.2f)" % flight.nose_pitch())
	# Ziel rechts: dreht nach rechts (Winkel wird kleiner) und legt sich dabei in die Kurve
	var turn := PlaneFlight.new()
	var banked := false
	for i in 120:
		turn.step(1.0 / 60.0, Vector3.RIGHT)
		banked = banked or turn.basis.x.y < -0.2
	_check(turn.heading() < -0.5, "Kurve nach rechts fehlt (%.2f)" % turn.heading())
	_check(banked, "legt sich nicht in die Kurve")
	# Gas: W gibt mehr, im Sturz schneller
	var gas := PlaneFlight.new()
	gas.throttle = 0.5
	gas.step(1.0, Vector3.FORWARD, 1.0)
	_check(gas.throttle > 0.5, "Gas geht nicht hoch")
	var junk := PlaneFlight.new()
	var step := junk.step(0.1, Vector3(NAN, 0, 0))
	_check(step.is_finite() and junk.basis.is_finite(), "Unsinn als Ziel")
	_done.append("fliegen")
