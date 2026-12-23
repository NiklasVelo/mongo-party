extends Node3D
## Test: Effekte, Ruf und Töne der Emotes sitzen am Körper (als Szene, weil die Figur Autoloads nutzt):
##   godot --headless --path . res://tools/emote_koerper_test.tscn
## Tränen an den Augen, Rauch und Stichflamme am Mund, Konfetti über dem Kopf, Strahl an der Hüfte: im Stehen, Beugen,
## Sitzen und Laufen, auch gedreht und vergrößert (Siegerthron). Spritzer und Pfütze erst nach der Flugzeit; im Sitzen
## kein Strahl, Plätschern oder Haufen und nur Luftklavier. Ruf und Name über dem Kopf, über Liegenden mittig. Feld
## "sounds": prüft falsche Einträge, spielt einmal, endet beim Abbruch, klingt sonst aus. Vorschaubilder haben ihre
## Requisite, die Figur zeigt ihr Gesicht. Endet mit 0 oder 1.

const CharacterScene := preload("res://core/character/character.tscn")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const Emote := preload("res://core/emotes/emote.gd")
const EmoteEffect := preload("res://core/emotes/emote_effect.gd")
const EmoteCigarette := preload("res://core/emotes/emote_cigarette.gd")
const EmoteDemonShot := preload("res://core/emotes/emote_demon_shot.gd")
const EmoteHeap := preload("res://core/emotes/emote_heap.gd")
const EmotePiano := preload("res://core/emotes/emote_piano.gd")
const EmoteStill := preload("res://core/emotes/emote_still.gd")
const STEP := 1.0 / 30.0
const NEAR := 0.08
## Mund am Kopf: unterhalb der Augen, vorn (Kopf-Koordinaten)
const MOUTH_ON_HEAD := Vector3(0, -0.12, -0.25)

var _failed := 0
var _checks := 0


func _ready() -> void:
	for anim: String in ["idle", "sit", "run", "crouch", "crawl"]:
		_test_places(anim)
	_test_pee()
	_test_tears()
	await _test_sitting()
	await _test_piano_sitting()
	_test_juggle()
	_test_rotor()
	_test_tags()
	_test_sound_field()
	await _test_sounds()
	_test_stills()
	await _frames(3)
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## Eine Figur, die nur _step bewegt: gedreht und wie auf dem Siegerthron vergrößert.
func _figure(anim := "idle") -> Character:
	var figure: Character = CharacterScene.instantiate()
	add_child(figure)
	figure.set_process(false)
	figure.position = Vector3(3, 0.5, -2)
	figure.rotation.y = 0.7
	figure.scale = Vector3.ONE * 1.2
	figure.anim = anim
	for i in 30:
		figure._process(STEP)
	return figure


func _play(figure: Character, id: String) -> CPUParticles3D:
	figure.play_emote(EmoteRegistry.get_emote(id))
	if figure._emote_effect:
		figure._emote_effect.set_process(false)
	return figure._emote_effect


## Wie im Spiel: erst die Figur, dann ihr Effekt.
func _step(figure: Character) -> void:
	var effect := figure._emote_effect
	figure._process(STEP)
	if effect and is_instance_valid(effect):
		effect._process(STEP)


func _test_places(anim: String) -> void:
	for id: String in ["weinen", "rauchen", "demon_shot", "jubeln", "pissen"]:
		var figure := _figure(anim)
		var effect := _play(figure, id)
		var head: Node3D = figure.get_node("Model/Head")
		var far := 0.0
		for i in int(EmoteRegistry.get_emote(id).duration / STEP) - 2:
			_step(figure)
			match id:
				"weinen":
					for eye in 2:
						var at := effect.global_transform * effect.emission_points[eye]
						var ball: Node3D = head.get_node("EyeL" if eye == 0 else "EyeR")
						# Vorderseite des Augapfels (Halbmesser 0,085)
						far = maxf(far, at.distance_to(ball.global_transform * Vector3(0, 0, -0.085)))
				"rauchen", "demon_shot":
					far = maxf(far, effect.global_position.distance_to(head.global_transform * MOUTH_ON_HEAD))
				"jubeln":
					var above := figure.to_local(effect.global_position) - figure.to_local(head.global_position)
					_check(above.y > 0.3 and Vector2(above.x, above.z).length() < 0.05, "Konfetti nicht über dem Kopf (%s)" % anim)
				"pissen":
					var hip := figure.to_local((figure.get_node("Model") as Node3D).global_transform * EmoteEffect.PEE_START)
					var at := figure.to_local(effect.global_position)
					far = maxf(far, Vector2(at.x - hip.x, at.z - hip.z).length())
			_check(effect.global_basis.z.normalized().dot(figure.global_basis.z.normalized()) > 0.999, "%s: Richtung nicht die der Figur" % id)
		_check(far < NEAR, "%s (%s): Effekt %.2f m neben dem Körper" % [id, anim, far])
		figure.free()


## Spritzer und Pfütze erst, wenn der Strahl unten ist, und nach einer Pause im Sitzen wieder von vorn.
func _test_pee() -> void:
	var figure := _figure()
	var effect := _play(figure, "pissen")
	_check(effect.emitting and effect.get_child_count() == 2, "Strahl fehlt")
	var flight := EmoteEffect.pee_flight()
	_check(flight > 0.3 and flight < 0.7 and is_equal_approx(effect.lifetime, flight), "Flugzeit unklar: %.2f" % flight)
	for part in 2:
		var t := 0.0
		while t < flight + 0.2:
			var landed: bool = (effect.get_child(0) as CPUParticles3D).emitting or (effect.get_child(1) as CPUParticles3D).emitting
			if t < flight - 0.001:
				_check(not landed, "Spritzer schon nach %.2f s" % t)
			elif t > flight + 0.1:
				_check(landed, "keine Spritzer nach %.2f s" % t)
			_step(figure)
			t += STEP
		figure.anim = "sit"
		_step(figure)
		_check(not effect.emitting and not (effect.get_child(0) as CPUParticles3D).emitting and effect._sound == null,
				"Strahl läuft beim Hinsetzen weiter")
		figure.anim = "idle"
		_step(figure)
		_check(effect.emitting and effect._sound != null, "Strahl kommt nach dem Aufstehen nicht wieder")
	figure.free()


## Tränen nach Zeitplan: erst Tropfen, dann zwei Bögen nach außen, Pfütze an den Füßen und nur im Stehen.
func _test_tears() -> void:
	for anim: String in ["idle", "sit", "run"]:
		var figure := _figure(anim)
		var effect := _play(figure, "weinen")
		var puddle: CPUParticles3D = effect.get_child(0)
		var wet := false
		var t := 0.0
		while figure.is_emoting() and t < 4.3:
			_step(figure)
			t += STEP
			if absf(t - EmoteEffect.TEARS_FROM) > 0.05 and absf(t - EmoteEffect.TEARS_TO) > 0.05:
				_check(effect.emitting == (t > EmoteEffect.TEARS_FROM and t < EmoteEffect.TEARS_TO), "Tränen (%s) falsch bei %.2f s" % [anim, t])
			wet = wet or puddle.emitting
			_check(figure.to_local(puddle.global_position).length() < 0.03, "Pfütze nicht an den Füßen (%s)" % anim)
			if t > EmoteEffect.TEARS_WAIL + 0.05:
				_check(effect.emission_normals[0].x < -0.2 and effect.emission_normals[1].x > 0.2 and effect.emission_normals[0].y > 0.5
						and effect.initial_velocity_min > 2.0, "keine zwei Bögen")
		_check(wet == (anim == "idle"), "Pfütze im falschen Moment (%s)" % anim)
		figure.play_emote(EmoteRegistry.get_emote("weinen"))
		effect = figure._emote_effect
		effect.set_process(false)
		for i in 60:
			_step(figure)
		figure.stop_emote()
		effect._process(STEP)
		_check(not effect.emitting and not (effect.get_child(0) as CPUParticles3D).emitting, "Tränen trotz Abbruch")
		figure.free()


func _test_sitting() -> void:
	var figure := _figure("sit")
	var effect := _play(figure, "pissen")
	for i in 60:
		_step(figure)
		_check(not effect.emitting, "Strahl im Sitzen")
	_check(figure.find_children("*", "AudioStreamPlayer3D", true, false).is_empty(), "Plätschern im Sitzen")
	figure.stop_emote()
	var before := EmoteHeap.count()
	figure.set_process(true)
	figure.play_emote(EmoteRegistry.get_emote("haufen"))
	await get_tree().create_timer(EmoteEffect.HEAP_AT + 0.2).timeout
	_check(EmoteHeap.count() == before, "Haufen im Sitzen")
	_check(figure.find_children("*", "AudioStreamPlayer3D", true, false).is_empty(), "Plopp im Sitzen")
	figure.queue_free()
	await _frames(1)


## Luftklavier: spielt durch, Noten über den Händen, kein Flügel.
func _test_piano_sitting() -> void:
	var figure := _figure("sit")
	_play(figure, "klavier")
	var piano: EmotePiano = figure._emote_effect._piano
	await _frames(1)
	var notes := false
	for i in int(7.8 / STEP):
		_step(figure)
		if not figure.is_emoting():
			break
		_check(not piano.piano.visible and not piano.stool.visible and not piano.case_node.visible, "Flügel im Sitzen")
		if piano._notes.emitting:
			notes = true
			var hand := figure.to_local(figure._arm_r.global_transform * Vector3(0, -0.57, 0))
			var from := piano._notes.position
			_check(absf(from.x) < 0.3 and from.y > hand.y and from.y < hand.y + 0.5 and absf(from.z - hand.z) < 0.25,
					"Noten nicht über den Händen: %s" % from)
	_check(figure.is_emoting() and piano.player.playing and notes, "Luftklavier spielt nicht durch")
	figure.anim = "run"
	for i in 12:
		if figure.is_emoting():
			_step(figure)
	_check(not figure.is_emoting(), "Klavier läuft beim Weglaufen weiter")
	figure.queue_free()
	await _frames(1)


## Jonglieren in jeder Haltung: Die Bälle bleiben bei den Schultern der Figur, endlos und bis zum Abbruch.
func _test_juggle() -> void:
	for anim: String in ["idle", "sit", "run"]:
		var figure := _figure(anim)
		var effect := _play(figure, "jonglieren")
		for i in int(9.0 / STEP):
			_step(figure)
			var balls: Node3D = effect._juggle.balls
			if i * STEP < 1.0 or i % 3 != 0:
				continue
			for ball: Node3D in balls.get_children():
				var at := (figure.get_node("Model") as Node3D).to_local(ball.global_position) - Vector3(0, 1.3, 0)
				_check(ball.is_visible_in_tree() and at.length() < 1.2 and at.z < -0.2, "Ball fern der Figur (%s): %s" % [anim, at])
		_check(figure.is_emoting(), "Jonglieren endet von selbst (%s)" % anim)
		var held: Node3D = effect._juggle.balls
		figure.stop_emote()
		_check(held.is_queued_for_deletion(), "Bälle bleiben nach Abbruch (%s)" % anim)
		figure.free()


## Helikopter: Luftring am Boden nur im Stehen, der Ton folgt der Drehung und endet beim Abbruch.
func _test_rotor() -> void:
	for anim: String in ["idle", "sit", "run"]:
		var figure := _figure(anim)
		var effect := _play(figure, "helikopter")
		var rotor: RefCounted = effect._rotor
		var windy := false
		var pitches := {}
		for i in int(4.5 / STEP):
			_step(figure)
			windy = windy or rotor.rings.emitting
			_check(rotor.rings.emitting == false or rotor.speed > 0.0, "Luftring ohne Drehung")
			_check(absf(figure.to_local(rotor.rings.global_position).y) < 0.05, "Luftring nicht am Boden (%s)" % anim)
			for t: float in [0.8, 2.2, 4.2]:
				if absf((i + 1) * STEP - t) < STEP / 2.0:
					pitches[t] = [rotor._sound.pitch_scale, rotor._sound.volume_db]
		_check(windy == (anim == "idle"), "Luftring im falschen Moment (%s)" % anim)
		_check(pitches[2.2][0] > pitches[0.8][0] + 0.3 and pitches[2.2][1] > pitches[0.8][1] and pitches[4.2][1] < -60.0,
				"Propellerton folgt der Drehung nicht: %s" % [pitches])
		figure.play_emote(EmoteRegistry.get_emote("helikopter"))
		rotor = figure._emote_effect._rotor
		var sound: Node = rotor._sound
		figure.stop_emote()
		_check(sound.is_queued_for_deletion(), "Propeller läuft nach dem Abbruch weiter (%s)" % anim)
		figure.free()


## Ruf und Name: nie im Kopf, nie tiefer als ohne Emote, ohne Sprung, über Liegenden mittig und am Ende wieder daheim.
func _test_tags() -> void:
	var emotes: Array[Emote] = []
	emotes.append_array(EmoteRegistry.all())
	emotes.append_array(EmoteRegistry.all_worn())
	for i in emotes.size() * 2:
		_test_tag(emotes[i >> 1], "idle" if i % 2 == 0 else "sit")


func _test_tag(emote: Emote, anim: String) -> void:
	var figure := _figure(anim)
	_play(figure, emote.id)
	var tag: Node3D = figure._name_tag
	var home := figure._tag_home if anim == "idle" else figure._tag_home - Vector3(0, 0.5, 0)
	var last := home
	for i in int((emote.duration + 1.0) / STEP):
		_step(figure)
		if emote.is_endless() and i * STEP > emote.duration:
			figure.stop_emote()
		if not figure._emote_pose:
			break
		var at := figure.to_local(tag.global_position)
		_check(at.y >= _head_top(figure) + 0.15, "%s: Ruf im Kopf bei %.2f s" % [emote.id, i * STEP])
		_check(at.y >= home.y - 0.001, "%s: Ruf zu tief (%s)" % [emote.id, anim])
		_check(at.distance_to(last) < 0.4, "%s: Ruf springt um %.2f m" % [emote.id, at.distance_to(last)])
		last = at
		if figure._emote_label:
			_check(figure._emote_label.position.distance_to(at) < 0.001, "%s: Ruf und Name getrennt" % emote.id)
		if emote.id == "umfallen" and anim == "idle" and absf(i * STEP - 2.4) < 0.02:
			var middle := figure._model.transform * Character.BODY_MIDDLE
			_check(figure._model.transform.basis.y.y < 0.1 and Vector2(at.x - middle.x, at.z - middle.z).length() < 0.05,
					"umfallen: Ruf nicht über der Körpermitte (%s, %s)" % [at, middle])
	_check(not figure._emote_pose and tag.position == figure._tag_home, "%s: Name am Ende nicht daheim" % emote.id)
	figure.free()


func _head_top(figure: Character) -> float:
	var top := -INF
	for x: float in [-0.26, 0.26]:
		for y: float in [-0.25, 0.25]:
			for z: float in [-0.24, 0.24]:
				top = maxf(top, figure.to_local(figure._head.global_transform * Vector3(x, y, z)).y)
	return top


func _emote_with(sounds: Variant) -> Array:
	var emote := Emote.new()
	var why := emote.read("x", { "name": "X", "duration": 1.5, "cycle": 0.5, "rarity": "common", "source": "start",
		"unlock": { "type": "start" }, "pose": { "head": [[0, 1, 2, 3]] }, "sounds": sounds })
	return [emote, why]


func _test_sound_field() -> void:
	_check(_emote_with([[0, "landung", -6, 1.5], [0.5, "gewehr", -20, 1]])[1] == "", "gute Töne abgelehnt")
	_check(_emote_with([])[1] == "", "leere Töne abgelehnt")
	var many := []
	many.resize(11)
	many.fill([0, "landung", 0, 1])
	for bad: Variant in [5, "landung", [5], [[0, "landung", 0]], [["0", "landung", 0, 1]], [[0, "gibtsnicht", 0, 1]],
			[[0, "../sounds/landung", 0, 1]], [[1, "landung", 0, 1], [0.5, "landung", 0, 1]], [[-1, "landung", 0, 1]],
			[[0, "landung", 40, 1]], [[0, "landung", 0, 0]], many]:
		_check(_emote_with(bad)[1] != "", "falsche Töne angenommen: %s" % [bad])
	for sound: String in Sfx.SOUNDS: # jeder Ton des Spiels geht auch in einem Emote
		_check(Emote.sound_exists(sound), "Ton %s nicht gefunden" % sound)


func _test_sounds() -> void:
	var emote: Emote = _emote_with([[0, "landung", -6, 1.5], [0.4, "mondschein" if Sfx.SOUNDS.has("mondschein") else "pissen", -20, 0.5]])[0]
	for anim: String in ["idle", "sit"]:
		var figure := _figure(anim)
		figure.play_emote(emote)
		var heard := {}
		for i in int(1.2 / STEP): # länger als zwei Durchgänge (cycle)
			figure._process(STEP)
			for player in _players(figure):
				heard[player] = [player.pitch_scale, player.volume_db]
			if i == 2:
				_check(heard.size() == 1, "Ton bei 0 s fehlt oder zweiter zu früh (%d)" % heard.size())
		_check(heard.size() == 2, "Töne nicht genau einmal: %d (%s)" % [heard.size(), anim])
		if heard.size() == 2:
			_check(heard.values()[0] == [1.5, -6.0] and heard.values()[1] == [0.5, -20.0], "Tonhöhe oder Lautstärke falsch: %s" % [heard.values()])
		figure.stop_emote()
		await _frames(2)
		_check(_players(figure).is_empty(), "Ton läuft nach Abbruch weiter")
		# Von selbst zu Ende: der letzte Ton klingt aus
		figure.play_emote(_emote_with([[1.4, "pissen", -20, 1]])[0])
		for i in int(1.6 / STEP):
			figure._process(STEP)
		await _frames(1)
		_check(not figure.is_emoting() and _players(figure).size() == 1, "letzter Ton abgeschnitten")
		figure.queue_free()
		await _frames(1)


func _players(figure: Node) -> Array[Node]:
	return figure.find_children("*", "AudioStreamPlayer3D", true, false).filter(
			func(n: Node) -> bool: return not n.is_queued_for_deletion())


## Vorschaubilder: mit Requisite, ohne laufende Teilchen, Gesicht zur Kamera (Rücken nie).
func _test_stills() -> void:
	for emote in EmoteRegistry.all() + EmoteRegistry.all_worn():
		var figure: Character = CharacterScene.instantiate()
		add_child(figure)
		figure.set_process(false)
		figure.hold_emote_pose(emote, emote.thumb * emote.duration)
		var before := figure.find_children("*", "VisualInstance3D", true, false).size()
		EmoteStill.add_to(figure, emote, emote.thumb * emote.duration)
		var added := figure.find_children("*", "VisualInstance3D", true, false).size() - before
		_check(added > 0 or (emote.effect == "" and emote.hand_text_l == ""), emote.id + ": Vorschaubild ohne Requisite")
		for p: CPUParticles3D in figure.find_children("*", "CPUParticles3D", true, false):
			_check(not p.is_visible_in_tree(), emote.id + ": Teilchen im Vorschaubild")
		if not emote.id in ["umfallen", "wurm", "kopfstand", "salto"]:
			_check(-figure._head.global_basis.z.normalized().dot(Vector3(-1.4, 0.6, -3.6).normalized()) > 0.5, emote.id + ": Rücken im Vorschaubild")
		figure.free()
