extends Node3D
## Test der gemeinsamen Todesanimation (core/character/death_animation.gd), als Szene, weil die
## Figur Autoloads nutzt:
##   godot --headless --path . res://tools/todesanimation_test.tscn
## Rot, Umkippen vom Schützen weg, Liegezeit mit und ohne Wiedereinstieg, Verschwinden, Figur
## bleibt unverändert. Spult die Zeit vor (kein Warten). Endet mit 0 oder 1.

const CharacterScene := preload("res://core/character/character.tscn")
const STEP := 1.0 / 30.0

var _failed := 0
var _checks := 0


func _ready() -> void:
	_run.call_deferred() # Sfx hängt Klänge an die Wurzel, die ist in _ready noch belegt


func _run() -> void:
	_test_corpse()
	_test_lie_times()
	_test_hidden_figure()
	_test_flash()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _figure(pos: Vector3, yaw: float) -> Character:
	var c: Character = CharacterScene.instantiate()
	add_child(c)
	c.global_position = pos
	c.rotation.y = yaw
	c.set_color(Color(0.2, 0.5, 1.0))
	c.set_display_name("Opfer")
	return c


func _body_color(node: Node) -> Color:
	var torso: MeshInstance3D = node.find_child("Torso", true, false)
	return (torso.material_override as BaseMaterial3D).albedo_color


func _step(corpse: DeathAnimation, seconds: float) -> void:
	var t := 0.0
	while t < seconds and is_instance_valid(corpse) and corpse._tween.is_valid():
		corpse._tween.custom_step(STEP)
		t += STEP


func _test_corpse() -> void:
	var c := _figure(Vector3(4, 0, -3), 0.0)
	var before := _body_color(c)
	# Schütze rechts von der Figur (Blick -Z, rechts = +X): sie kippt nach links
	var corpse := DeathAnimation.play(c, false, c.global_position + Vector3(10, 0, 0))
	_check(corpse != null, "keine Leiche")
	if corpse == null:
		return
	_check(corpse.get_parent() == self, "Leiche hängt nicht neben der Figur")
	_check(corpse.global_position.distance_to(c.global_position) < 0.01, "Leiche liegt woanders")
	_check(corpse.side < 0.0, "kippt zum Schützen hin statt von ihm weg")
	_check(corpse.find_children("*", "Label3D", true, false).is_empty(), "Leiche trägt noch den Namen")
	_check(corpse.red_amount() > 0.99, "nicht sofort rot")
	var red := _body_color(corpse)
	_check(red.r > red.b and red.r > 0.6, "Leiche sieht nicht rot aus: %s" % red)
	_check(_body_color(c).is_equal_approx(before), "die echte Figur wurde mit eingefärbt")
	_step(corpse, DeathAnimation.TIP_TIME + 0.05)
	_check(absf(corpse.tilt_degrees() - 90.0) < 1.0, "liegt nicht nach dem Umkippen: %.1f°" % corpse.tilt_degrees())
	_step(corpse, DeathAnimation.TINT_HOLD + DeathAnimation.TINT_FADE)
	_check(corpse.red_amount() < 0.01, "Rot blasst nicht ab")
	_check(_body_color(corpse).is_equal_approx(before), "Farbe nach dem Rot nicht wieder die alte")
	c.queue_free()


## Mit Wiedereinstieg kürzer, ohne länger; danach ist die Leiche weg.
func _test_lie_times() -> void:
	for respawns: bool in [true, false]:
		var c := _figure(Vector3(-4, 0, 2), 1.2)
		var corpse := DeathAnimation.play(c, respawns)
		c.queue_free()
		if corpse == null:
			_check(false, "keine Leiche (respawns %s)" % respawns)
			continue
		var lie := DeathAnimation.LIE_RESPAWN if respawns else DeathAnimation.LIE_OUT
		_step(corpse, lie - 0.1)
		_check(not corpse.is_queued_for_deletion() and corpse._tween.is_valid(),
				"Leiche vor Ablauf der Liegezeit weg (respawns %s)" % respawns)
		_step(corpse, DeathAnimation.SINK_TIME + 0.3)
		_check(corpse.is_queued_for_deletion(), "Leiche bleibt liegen (respawns %s)" % respawns)
	_check(DeathAnimation.LIE_RESPAWN < DeathAnimation.LIE_OUT, "mit Wiedereinstieg nicht kürzer")


## Unsichtbare Figur (eigene Figur in der Ego-Sicht): keine Leiche.
func _test_hidden_figure() -> void:
	var c := _figure(Vector3.ZERO, 0.0)
	c.visible = false
	_check(DeathAnimation.play(c, true) == null, "Leiche für eine unsichtbare Figur")
	c.queue_free()
	_check(DeathAnimation.play(null) == null, "Leiche ohne Figur")


func _test_flash() -> void:
	var c := _figure(Vector3(0, 0, 5), 0.0)
	var before := _body_color(c)
	DeathAnimation.flash_red(c, false)
	_check(_body_color(c).r > 0.6, "flash_red färbt nicht rot")
	c.set_red(0.0)
	_check(_body_color(c).is_equal_approx(before), "set_red(0) bringt die Farbe nicht zurück")
	c.queue_free()
