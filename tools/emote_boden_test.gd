extends Node
## Test: Haltung aller Emotes auf der stehenden Figur (als Szene, weil die Figur Autoloads nutzt):
##   godot --headless --path . res://tools/emote_boden_test.tscn
##   … -- --werte      zusätzlich die Messwerte aller Emotes ausgeben
## Fußkanten höchstens 3 cm im Boden, am Anfang und am Ende keine Hand über 8 m/s (sonst ruckt es), Arme höchstens
## 3 cm in Kopf oder Rumpf. Bei Winken, Jubeln, Lachen, Six Seven und Weinen dazu: Füße gleiten nicht, das Konfetti kommt am höchsten
## Punkt, und auch im Sitzen und Laufen tun Arme und Kopf etwas. Tanzen: Zwischen den Schritten steht jeder Fuß fest. Umfallen: Der Körper liegt
## über dem Platz, federt einmal nach, ein Bein zuckt zweimal, nichts steckt im Boden. Endet mit 0 oder 1.

const CharacterScene := preload("res://core/character/character.tscn")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const Emote := preload("res://core/emotes/emote.gd")
const Schau := preload("res://tools/emote_schau.gd")
const EmoteEffect := preload("res://core/emotes/emote_effect.gd")
const STEP := 1.0 / 60.0
## Grenzen: Fußkante im Boden (m), Hand am Anfang und Ende (m/s), Arm im Körper (m)
const LIMITS := { "fuss": 0.03, "anfang": 8.0, "ende": 8.0, "arm": 0.03 }
## Noch nicht umgebaut: heutiger Wert, aufgerundet, oder so gewollt („bleibt“). Wer ein Emote überarbeitet, streicht
## seine Einträge hier (der Test meldet auch Einträge, die nicht mehr nötig sind). Nie erhöhen.
const EXCEPTIONS := {
	"kopfstand": { "ende": 10.0 }, # bleibt: die Arme sinken nach dem letzten Hüpfer zügig, ohne Ruck
	"pissen": { "anfang": 9.0, "arm": 0.13 }, # bleibt: die Bewegung gehört Josh
	"haufen": { "fuss": 0.18 },
	"rauchen": { "arm": 0.1 },
	"demon_shot": { "arm": 0.14 },
	"bengalo": { "fuss": 0.035, "arm": 0.1 }, # bleibt: nur kurz beim Ausholen
	"jonglieren": { "ende": 11.5, "arm": 0.04 }, # endlos, das Ende ist der Abbruch
	"klavier": { "fuss": 0.165, "arm": 0.065 },
}
## So lange gelten Anfang und Ende (s); das Ende beginnt kurz vor dem Schluss und schließt den Rückfall in den Stand ein.
const START := 0.15
const END_BEFORE := 0.1
const END_AFTER := 0.4
## Diese stehen fest auf dem Boden, solange sie nicht springen.
const STEADY: Array[String] = ["winken", "jubeln", "lachen", "six_seven", "weinen"]

var _failed := 0
var _checks := 0


func _ready() -> void:
	var emotes: Array[Emote] = []
	emotes.append_array(EmoteRegistry.all())
	emotes.append_array(EmoteRegistry.all_worn())
	for emote in emotes:
		_test_limits(emote)
	for id: String in EXCEPTIONS:
		_check(emotes.any(func(e: Emote) -> bool: return e.id == id), "Ausnahme für unbekanntes Emote " + id)
	for id in STEADY:
		_test_feet(id)
		for anim: String in ["sit", "run"]:
			_test_upper_body(id, anim)
	_test_steps()
	for anim: String in ["sit", "run"]:
		_test_upper_body("tanzen", anim)
		_test_upper_body("umfallen", anim)
	_test_falling()
	_test_confetti()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		if _failed <= 40:
			printerr("FEHLER: ", what)


func _figure(anim := "idle") -> Character:
	var figure: Character = CharacterScene.instantiate()
	add_child(figure)
	figure.set_process(false)
	figure._time = 0.0 # beginnt sonst zufällig, die Messwerte schwankten
	figure.anim = anim
	for i in 30:
		figure._process(STEP)
	return figure


func _hand(figure: Character, side: String) -> Vector3:
	return figure.to_local((figure.get_node("Model/%s/Mesh" % side) as Node3D).global_transform * Vector3(0, -0.3, 0))


## Tiefste Ecke einer Sohle über dem Boden (m)
func _sole_low(figure: Character, leg: String) -> float:
	var mesh: MeshInstance3D = figure.get_node("Model/%s/Mesh" % leg)
	var half := mesh.mesh.get_aabb().size / 2.0
	var low := INF
	for x: float in [-half.x, half.x]:
		for z: float in [-half.z, half.z]:
			low = minf(low, figure.to_local(mesh.global_transform * Vector3(x, -half.y, z)).y)
	return low


func _measure(emote: Emote) -> Dictionary:
	var worst := { "fuss": 0.0, "anfang": 0.0, "ende": 0.0, "arm": 0.0 }
	var figure := _figure()
	var hands := { "ArmL": _hand(figure, "ArmL"), "ArmR": _hand(figure, "ArmR") }
	figure.play_emote(emote)
	var time := 0.0
	while time < emote.duration + END_AFTER:
		figure._process(STEP)
		time += STEP
		if emote.is_endless() and time >= emote.duration:
			figure.stop_emote()
		for leg: String in ["LegL", "LegR"]:
			worst["fuss"] = maxf(worst["fuss"], -_sole_low(figure, leg))
		for side: String in hands:
			var hand := _hand(figure, side)
			var speed: float = hand.distance_to(hands[side]) / STEP
			hands[side] = hand
			if time <= START:
				worst["anfang"] = maxf(worst["anfang"], speed)
			elif time >= emote.duration - END_BEFORE:
				worst["ende"] = maxf(worst["ende"], speed)
			var arm: Node3D = figure.get_node("Model/" + side)
			for part: String in ["Head", "Torso"]:
				worst["arm"] = maxf(worst["arm"], Schau.arm_depth(arm, figure.get_node("Model/" + part)))
	figure.free()
	return worst


func _test_limits(emote: Emote) -> void:
	var worst := _measure(emote)
	var allowed: Dictionary = EXCEPTIONS.get(emote.id, {})
	if "--werte" in OS.get_cmdline_user_args():
		print("WERTE %-12s Fuß %.3f m, Anfang %.1f m/s, Ende %.1f m/s, Arm %.3f m" % [emote.id, worst["fuss"], worst["anfang"],
				worst["ende"], worst["arm"]])
	for key: String in LIMITS:
		var value: float = worst[key]
		_check(value <= float(allowed.get(key, LIMITS[key])), "%s: %s %.3f, erlaubt %s" % [emote.id, key, value, allowed.get(key, LIMITS[key])])
		_check(not allowed.has(key) or value > float(LIMITS[key]), "%s: Ausnahme '%s' ist nicht mehr nötig (%.3f)" % [emote.id, key, value])


## Solange ein Fuß am Boden ist, bleibt er an seiner Stelle.
func _test_feet(id: String) -> void:
	var emote := EmoteRegistry.get_emote(id)
	var figure := _figure()
	figure.play_emote(emote)
	var time := 0.0
	var planted := 0
	while time < emote.duration + END_AFTER:
		figure._process(STEP)
		time += STEP
		for leg: String in ["LegL", "LegR"]:
			var mesh: MeshInstance3D = figure.get_node("Model/%s/Mesh" % leg)
			var sole := figure.to_local(mesh.global_transform * Vector3(0, -mesh.mesh.get_aabb().size.y / 2.0, 0))
			if _sole_low(figure, leg) > 0.015:
				continue
			planted += 1
			var home := Vector2(-0.16 if leg == "LegL" else 0.16, 0)
			_check(Vector2(sole.x, sole.z).distance_to(home) < 0.03, "%s: %s gleitet bei %.2f s um %.3f m" % [
					id, leg, time, Vector2(sole.x, sole.z).distance_to(home)])
	_check(planted * STEP / 2.0 > emote.duration * 0.5, "%s: Füße kaum am Boden" % id)
	figure.free()


## Tanzen macht Schritte: Ein Fuß, der am Boden ist, bleibt bis zum nächsten Abheben, wo er aufgesetzt hat.
func _test_steps() -> void:
	var emote := EmoteRegistry.get_emote("tanzen")
	var figure := _figure()
	figure.play_emote(emote)
	var spots := {}
	var landings := 0
	var time := 0.0
	while time < emote.duration + END_AFTER:
		figure._process(STEP)
		time += STEP
		for leg: String in ["LegL", "LegR"]:
			var mesh: MeshInstance3D = figure.get_node("Model/%s/Mesh" % leg)
			var sole := figure.to_local(mesh.global_transform * Vector3(0, -mesh.mesh.get_aabb().size.y / 2.0, 0))
			if _sole_low(figure, leg) > 0.012:
				spots.erase(leg)
				continue
			var at := Vector2(sole.x, sole.z)
			if not spots.has(leg):
				spots[leg] = at
				landings += 1
			_check(at.distance_to(spots[leg]) < 0.03, "tanzen: %s gleitet bei %.2f s um %.3f m" % [leg, time, at.distance_to(spots[leg])])
	_check(landings == 8, "tanzen: %d statt 8 Mal aufgesetzt (Stand, je zwei Schritte, Sprung)" % landings)
	figure.free()


## Umfallen: steif kippen, einmal nachfedern, liegen, zucken, aufstehen.
func _test_falling() -> void:
	var emote := EmoteRegistry.get_emote("umfallen")
	var figure := _figure()
	var model: Node3D = figure.get_node("Model")
	figure.play_emote(emote)
	var time := 0.0
	var lying := 0.0
	var bounce := 0.0
	var kicks := 0
	var kicking := false
	var hit_at := INF
	while time < emote.duration + END_AFTER:
		figure._process(STEP)
		time += STEP
		_check(figure._lowest_point() > -0.03, "umfallen: %.3f m im Boden bei %.2f s" % [-figure._lowest_point(), time])
		var middle := model.transform * Vector3(0, 1, 0)
		_check(Vector2(middle.x, middle.z).length() < 0.42, "umfallen: Körpermitte bei %.2f s %.2f m neben dem Platz" % [time, Vector2(middle.x, middle.z).length()])
		var flat := model.transform.basis.y.y < 0.12
		if flat and hit_at == INF:
			hit_at = time
		if time > hit_at and time < hit_at + 0.3:
			bounce = maxf(bounce, middle.y)
		if time > hit_at + 0.35 and flat:
			lying += STEP
			_check(Vector2(middle.x, middle.z).length() < 0.15, "umfallen: liegt neben dem Platz")
			var up := (figure.get_node("Model/LegR") as Node3D).rotation.x
			if up > 0.15 and not kicking:
				kicks += 1
			kicking = up > 0.15
	_check(lying > 0.6, "umfallen: liegt nur %.2f s" % lying)
	_check(bounce > 0.3, "umfallen: federt nicht nach (%.2f)" % bounce)
	_check(kicks == 2, "umfallen: Bein zuckt %d statt 2 Mal" % kicks)
	_check(emote.thuds.any(func(thud: Array) -> bool: return thud[1] == 1.0 and absf(thud[0] - hit_at) < 0.08), "umfallen: Aufprall ohne Staub und Ton")
	figure.free()


## Im Sitzen und Laufen wirken nur Kopf und Arme: Die Hände müssen trotzdem weit ausholen und der Kopf mitgehen.
func _test_upper_body(id: String, anim: String) -> void:
	var figure := _figure(anim)
	figure.play_emote(EmoteRegistry.get_emote(id))
	var low := Vector3.INF
	var high := -Vector3.INF
	var head := 0.0
	while figure.is_emoting():
		figure._process(STEP)
		var hand := (figure.get_node("Model/ArmR") as Node3D).transform * Vector3(0, -0.57, 0)
		low = low.min(hand)
		high = high.max(hand)
		head = maxf(head, figure._head.rotation.length())
	_check(low.distance_to(high) > 0.6, "%s (%s): Hand bewegt sich nur %.2f m" % [id, anim, low.distance_to(high)])
	_check(head > 0.2, "%s (%s): Kopf bewegt sich kaum" % [id, anim])
	figure.free()


## Ein Stoß, wenn der Kopf am höchsten ist; nach einem Abbruch davor keiner.
func _test_confetti() -> void:
	var figure := _figure()
	figure.play_emote(EmoteRegistry.get_emote("jubeln"))
	var effect := figure._emote_effect
	effect.set_process(false)
	var time := 0.0
	var top := 0.0
	var top_at := 0.0
	var burst_at := -1.0
	while time < 1.6:
		figure._process(STEP)
		effect._process(STEP)
		time += STEP
		var model: Node3D = figure.get_node("Model")
		var middle := (model.transform * Vector3(0, 1, 0)).y
		if middle > top:
			top = middle
			top_at = time
		if effect.emitting and burst_at < 0.0:
			burst_at = time
	_check(top > 1.4, "Jubeln: Sprung nur %.2f m hoch" % (top - 1.0))
	_check(absf(burst_at - top_at) < 0.05, "Konfetti bei %.2f s, höchster Punkt bei %.2f s" % [burst_at, top_at])
	_check(effect.one_shot and effect.explosiveness == 1.0, "Konfetti ist kein einzelner Stoß")
	figure.play_emote(EmoteRegistry.get_emote("jubeln"))
	effect = figure._emote_effect
	effect.set_process(false)
	effect._process(EmoteEffect.CONFETTI_AT / 2.0)
	figure.stop_emote()
	effect._process(EmoteEffect.CONFETTI_AT)
	_check(not effect.emitting, "Konfetti trotz Abbruch")
	figure.free()
