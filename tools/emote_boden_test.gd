extends Node
## Test: Haltung aller Emotes auf der stehenden Figur (als Szene, weil die Figur Autoloads nutzt):
##   godot --headless --path . res://tools/emote_boden_test.tscn
##   … -- --werte      zusätzlich die Messwerte aller Emotes ausgeben
## Fußkanten höchstens 3 cm im Boden, am Anfang und am Ende keine Hand über 8 m/s (sonst ruckt es), Arme höchstens
## 3 cm in Kopf oder Rumpf. Bei Winken, Jubeln, Lachen, Six Seven, Weinen, Kopfkreisel und Oink dazu: Füße gleiten nicht, das Konfetti kommt am höchsten
## Punkt, und auch im Sitzen und Laufen tun Arme und Kopf etwas. Tanzen: Zwischen den Schritten steht jeder Fuß fest. Umfallen: Der Körper liegt
## über dem Platz, federt einmal nach, ein Bein zuckt zweimal, nichts steckt im Boden.
## Helikopter: dreht langsam an, schnell, trudelt aus, landet tief federnd, meist sieht man das Gesicht. Wurm: Die Welle läuft vom Kopf zu
## den Füßen, 0,5 m vor und zurück um den Platz, am Ende Kopf hoch. Haufen: hockt auf flachen Füßen, zittert bis zum Plopp, dann Ruhe.
## Klavier: Die Füße stehen beim Spielen am Boden. Endet mit 0 oder 1.

const CharacterScene := preload("res://core/character/character.tscn")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const Emote := preload("res://core/emotes/emote.gd")
const Schau := preload("res://tools/emote_schau.gd")
const EmoteEffect := preload("res://core/emotes/emote_effect.gd")
const EmoteRotor := preload("res://core/emotes/emote_rotor.gd")
const STEP := 1.0 / 60.0
## Grenzen: Fußkante im Boden (m), Hand am Anfang und Ende (m/s), Arm im Körper (m)
const LIMITS := { "fuss": 0.03, "anfang": 8.0, "ende": 8.0, "arm": 0.03 }
## Noch nicht umgebaut: heutiger Wert, aufgerundet, oder so gewollt („bleibt“). Wer ein Emote überarbeitet, streicht
## seine Einträge hier (der Test meldet auch Einträge, die nicht mehr nötig sind). Nie erhöhen.
const EXCEPTIONS := {
	"kopfstand": { "ende": 10.0 }, # bleibt: die Arme sinken nach dem letzten Hüpfer zügig, ohne Ruck
	"pissen": { "anfang": 9.0, "arm": 0.13 }, # bleibt: die Bewegung gehört Josh
	"bengalo": { "fuss": 0.035, "arm": 0.1 }, # bleibt: nur kurz beim Ausholen
	"jonglieren": { "ende": 11.5, "arm": 0.04 }, # endlos, das Ende ist der Abbruch
	"klavier": { "arm": 0.065 }, # bleibt: Die Hände müssen an die Tasten, kurz beim Übergreifen
}
## So lange gelten Anfang und Ende (s); das Ende beginnt kurz vor dem Schluss und schließt den Rückfall in den Stand ein.
const START := 0.15
const END_BEFORE := 0.1
const END_AFTER := 0.4
## Diese stehen fest auf dem Boden, solange sie nicht springen.
const STEADY: Array[String] = ["winken", "jubeln", "lachen", "six_seven", "weinen", "kopfkreisel", "oink"]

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
		_test_upper_body(id, "sit")
		if not EmoteRegistry.get_emote(id).takes_head_off(): # läuft die Figur, sitzt der Kopf gleich wieder
			_test_upper_body(id, "run")
	_test_steps()
	for anim: String in ["sit", "run"]:
		_test_upper_body("haufen", anim)
		_test_upper_body("rauchen", anim)
		_test_upper_body("demon_shot", anim)
		_test_upper_body("tanzen", anim)
		_test_upper_body("umfallen", anim)
		_test_upper_body("helikopter", anim)
		_test_upper_body("wurm", anim)
	_test_falling()
	_test_helicopter()
	_test_worm()
	_test_squat()
	_test_piano_feet()
	_test_abort()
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


## Helikopter: Tempo, Flug, Landung mit Gewicht und wie lange man das Gesicht von vorn sieht.
func _test_helicopter() -> void:
	var emote := EmoteRegistry.get_emote("helikopter")
	var figure := _figure()
	var model: Node3D = figure.get_node("Model")
	figure.play_emote(emote)
	var time := 0.0
	var top := 0.0
	var landed := 0.0
	var squat := INF
	var seen := 0.0
	var sway := 0.0
	while time < emote.duration + END_AFTER:
		figure._process(STEP)
		time += STEP
		_check(figure._lowest_point() > -0.03, "helikopter: %.3f m im Boden bei %.2f s" % [-figure._lowest_point(), time])
		var low := minf(_sole_low(figure, "LegL"), _sole_low(figure, "LegR"))
		var middle := model.transform * Vector3(0, 1, 0)
		top = maxf(top, low)
		if top > 0.5 and landed == 0.0 and low < 0.02:
			landed = time
		if landed > 0.0 and time < landed + 0.3:
			squat = minf(squat, middle.y)
		elif landed > 0.0:
			sway = maxf(sway, absf(middle.x))
		if (model.transform.basis * figure._head.transform.basis).z.z > 0.5:
			seen += STEP / (emote.duration + END_AFTER)
	_check(top > 0.7, "helikopter: hebt nur %.2f m ab" % top)
	_check(squat < 0.8, "helikopter: landet ohne Gewicht (%.2f)" % squat)
	_check(sway > 0.2, "helikopter: torkelt nur %.2f m" % sway)
	_check(seen > 0.6, "helikopter: Gesicht nur %.0f %% der Zeit zu sehen" % (seen * 100.0))
	_check(emote.thuds.any(func(thud: Array) -> bool: return thud[1] == 1.0 and absf(thud[0] - landed) < 0.08), "helikopter: Landung ohne Staub und Ton")
	var speeds: Array[float] = []
	for t: float in [0.6, 1.0, 1.4, 2.2, 3.0, 4.0]:
		speeds.append(EmoteRotor.speed_at(emote, t))
	_check(speeds[0] > 0.0 and speeds[0] < speeds[1] and speeds[1] < speeds[2] and speeds[2] < speeds[3] and speeds[3] > 0.9
			and speeds[4] < 0.6 and speeds[5] == 0.0, "helikopter: Tempo stimmt nicht: %s" % [speeds])
	figure.free()


## Wurm: Brust, Hüfte und Füße sind nacheinander oben; die Körpermitte bleibt um den Platz; Schlusspose mit Kopf hoch.
func _test_worm() -> void:
	var emote := EmoteRegistry.get_emote("wurm")
	var figure := _figure()
	var model: Node3D = figure.get_node("Model")
	figure.play_emote(emote)
	var time := 0.0
	var ahead := Vector2(INF, -INF)
	var parts := { "Brust": [], "Hüfte": [], "Füße": [] } # Höhe je Bild, solange die Wellen laufen
	var head_up := 0.0
	while time < emote.duration + END_AFTER:
		figure._process(STEP)
		time += STEP
		_check(figure._lowest_point() > -0.03, "wurm: %.3f m im Boden bei %.2f s" % [-figure._lowest_point(), time])
		var middle := model.transform * Vector3(0, 1, 0)
		_check(Vector2(middle.x, middle.z).length() < 0.35, "wurm: Körpermitte bei %.2f s %.2f m neben dem Platz" % [time, Vector2(middle.x, middle.z).length()])
		if time > 1.0 and time < 3.6:
			ahead = Vector2(minf(ahead.x, -middle.z), maxf(ahead.y, -middle.z))
			parts["Brust"].append((model.transform * Vector3(0, 1.3, 0)).y)
			parts["Hüfte"].append((model.transform * Vector3(0, 0.65, 0)).y)
			parts["Füße"].append((model.transform * (figure.get_node("Model/LegL") as Node3D).transform * Vector3(0, -0.65, 0)).y)
		if time > 3.7 and time < 4.5 and (model.transform.basis * figure._head.transform.basis).z.y < -0.3:
			head_up += STEP
	_check(ahead.y - ahead.x > 0.4, "wurm: kriecht nur %.2f m" % (ahead.y - ahead.x))
	_check(head_up > 0.4, "wurm: Schlusspose mit Kopf hoch nur %.2f s" % head_up)
	var last := -1
	for part: String in parts: # erster Gipfel nach dem Hinlegen
		var heights: Array = parts[part]
		var peak := 0
		for i in 40 if part != "Füße" else 60:
			if heights[i] > heights[peak]:
				peak = i
		_check(heights[peak] > heights.min() + 0.15, "wurm: %s hebt sich kaum" % part)
		_check(peak > last + 4, "wurm: Welle erreicht %s zu früh (Bild %d nach %d)" % [part, peak, last])
		last = peak
	figure.free()


## Haufen: In der Hocke stehen beide Sohlen (fast) flach und rutschen nicht. Sie zittert immer stärker, hört beim Plopp
## schlagartig auf, richtet sich auf, den Kopf im Nacken, und steht am Ende wieder auf ihrem Platz.
func _test_squat() -> void:
	var emote := EmoteRegistry.get_emote("haufen")
	var figure := _figure()
	var model: Node3D = figure.get_node("Model")
	figure.play_emote(emote)
	var time := 0.0
	var spots := {}
	var swings := 0 # Richtungswechsel der Neigung in der letzten Sekunde vor dem Plopp
	var early := 0.0
	var late := 0.0
	var calm := 0.0
	var before := Vector2.ZERO # Neigung und ihre Richtung im Bild davor
	var hip := 1.0
	while time < emote.duration + END_AFTER:
		figure._process(STEP)
		time += STEP
		var tilt := rad_to_deg(model.rotation.z)
		if time > 1.2 and time < 1.8:
			early = maxf(early, absf(tilt))
		if time > EmoteEffect.HEAP_AT - 1.0 and time < EmoteEffect.HEAP_AT:
			late = maxf(late, absf(tilt))
			var way := signf(tilt - before.x)
			if way != before.y:
				swings += 1
			before = Vector2(tilt, way)
		if time > EmoteEffect.HEAP_AT + 0.1 and time < 4.1:
			calm = maxf(calm, absf(tilt))
		if time > 0.75 and time < EmoteEffect.HEAP_AT:
			hip = minf(hip, (model.transform * Vector3(0, 0.65, 0)).y)
			_check((model.transform * Vector3(0, 0.65, 0)).y < 0.42, "haufen: hockt bei %.2f s nicht" % time)
		if time > 0.65 and time < 4.1:
			for leg: String in ["LegL", "LegR"]: # hintere obere Kante des Beins im Rumpf (halbe Tiefe 0,2)
				var top := (figure.get_node("Model/" + leg) as Node3D).transform * (figure.get_node("Model/%s/Mesh" % leg) as Node3D).transform \
						* Vector3(0, 0.325, 0.13)
				_check(top.z < 0.215, "haufen: %s ragt bei %.2f s %.3f m hinten aus dem Rumpf" % [leg, time, top.z - 0.2])
			for leg: String in ["LegL", "LegR"]:
				var mesh: MeshInstance3D = figure.get_node("Model/%s/Mesh" % leg)
				var sole := figure.to_local(mesh.global_transform * Vector3(0, -mesh.mesh.get_aabb().size.y / 2.0, 0))
				var up := (figure.global_basis.inverse() * mesh.global_basis).y.normalized().y
				_check(up > cos(deg_to_rad(20.0)), "haufen: %s bei %.2f s %.0f Grad gekippt" % [leg, time, rad_to_deg(acos(up))])
				_check(absf(_sole_low(figure, leg)) < 0.015, "haufen: %s bei %.2f s nicht am Boden" % [leg, time])
				var at := Vector2(sole.x, sole.z)
				if not spots.has(leg):
					spots[leg] = at
				_check(at.distance_to(spots[leg]) < 0.03, "haufen: %s gleitet bei %.2f s" % [leg, time])
	_check(hip > 0.3, "haufen: Hüfte im Haufen (%.2f)" % hip)
	_check(swings >= 10 and late > 2.0 and late > early * 1.4, "haufen: zittert nicht immer stärker (%d Wechsel, %.1f nach %.1f Grad)" % [swings, late, early])
	_check(calm < 0.5, "haufen: zittert nach dem Plopp weiter (%.1f Grad)" % calm)
	_check(emote.sample("head", 3.3).x < -15.0 and emote.sample("body", 4.15).x < -3.0, "haufen: richtet sich nicht erleichtert auf")
	_check(Vector2(model.position.x, model.position.z).length() < 0.02, "haufen: endet neben dem Platz")
	figure.free()


## Mitten in der Hocke, beim Trinken, Rauchen oder am Klavier abgebrochen: Der Weg zurück in den Stand führt nicht durch den Boden.
func _test_abort() -> void:
	for id: String in ["haufen", "demon_shot", "rauchen", "klavier"]:
		for at: float in [0.5, 1.6, 2.9]:
			var figure := _figure()
			figure.play_emote(EmoteRegistry.get_emote(id))
			for i in int(at / STEP):
				figure._process(STEP)
			figure.stop_emote()
			var low := 0.0
			for i in 60:
				figure._process(STEP)
				low = minf(low, figure._lowest_point())
			_check(low > -0.03, "%s: nach dem Abbruch bei %.1f s %.3f m im Boden" % [id, at, -low])
			_check(not figure._emote_pose and absf(figure._model.position.y) < 0.03, "%s: steht nach dem Abbruch nicht wieder" % id)
			figure.free()


## Klavier: Solange sie spielt, berühren die Füße den Boden, sie stecken nicht drin und schweben nicht.
func _test_piano_feet() -> void:
	var emote := EmoteRegistry.get_emote("klavier")
	var figure := _figure()
	figure.play_emote(emote)
	var time := 0.0
	while time < emote.duration:
		figure._process(STEP)
		if figure._emote_effect:
			figure._emote_effect.set_process(false)
		time += STEP
		if time > 1.2 and time < 7.3:
			for leg: String in ["LegL", "LegR"]:
				_check(absf(_sole_low(figure, leg)) < 0.03, "klavier: %s bei %.2f s %.3f m über dem Boden" % [leg, time, _sole_low(figure, leg)])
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
