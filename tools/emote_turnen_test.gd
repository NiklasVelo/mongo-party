extends Node
## Test der Turn-Emotes Kopfstand und Salto (als Szene, weil die Figur Autoloads nutzt):
##   godot --headless --path . res://tools/emote_turnen_test.tscn
## Nichts versinkt oder schwebt, Hände und Kopf liegen beim Kopfstand fest auf, der Salto dreht um die
## Körpermitte, ein Abbruch führt sauber zurück in den Stand, Hüte werden platt und wieder normal.
## Endet mit 0 oder 1.

const CharacterScene := preload("res://core/character/character.tscn")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const CosmeticMesh := preload("res://core/cosmetics/cosmetic_mesh.gd")
const EmoteHat := preload("res://core/emotes/emote_hat.gd")
const STEP := 1.0 / 60.0
## So tief darf höchstens eine Ecke in den Boden (m)
const SINK := 0.03

var _failed := 0
var _checks := 0


func _ready() -> void:
	for shoes: String in ["", "high_heels"]:
		_test_headstand(shoes)
		_test_somersault(shoes)
	for id: String in ["kopfstand", "salto"]:
		_test_abort(id)
	_test_hat()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _figure(shoes := "") -> Character:
	var c: Character = CharacterScene.instantiate()
	add_child(c)
	c.set_process(false)
	if shoes != "": # set_cosmetics tut ohne Grafik nichts
		c._put_on_shoes(CosmeticRegistry.get_cosmetic(shoes))
	for i in 30:
		c._process(STEP)
	return c


## Ende von Arm oder Bein (Mitte der Handfläche bzw. Sohle)
func _tip(c: Character, limb: String) -> Vector3:
	var mesh: MeshInstance3D = c.get_node("Model/%s/Mesh" % limb)
	return mesh.global_transform * Vector3(0, -(mesh.mesh as BoxMesh).size.y / 2.0, 0)


func _test_headstand(shoes: String) -> void:
	var c := _figure(shoes)
	var emote := EmoteRegistry.get_emote("kopfstand")
	_check(emote.flow and emote.duration <= 5.5, "Kopfstand zu lang oder nicht fließend")
	c.play_emote(emote)
	var head: Node3D = c.get_node("Model/Head")
	var torso: Node3D = c.get_node("Model/Torso")
	var home := {}
	var time := 0.0
	var upright := true
	while c.is_emoting():
		c._process(STEP)
		time += STEP
		if not c.is_emoting():
			break
		var low := c._lowest_point()
		_check(low > -SINK, "Kopfstand: %.3f m im Boden bei %.2f s" % [low, time])
		_check(low < 0.2, "Kopfstand: schwebt %.2f m hoch bei %.2f s" % [low, time])
		if time > 1.25 and time < 4.2:
			_check(low < SINK, "Kopfstand: liegt nicht auf bei %.2f s" % time)
			_check(head.global_position.y < 0.36 and head.global_basis.y.y < -0.5, "Kopf nicht unten bei %.2f s" % time)
			if not home.has("Kopf"):
				home["Kopf"] = head.global_position
			var slid := head.global_position - (home["Kopf"] as Vector3)
			_check(Vector2(slid.x, slid.z).length() < 0.03, "Kopf rutscht bei %.2f s" % time)
		for arm: String in ["ArmL", "ArmR"]:
			if (time > 1.25 and time < 2.4) or (time > 3.3 and time < 4.2):
				var tip := _tip(c, arm)
				if not home.has(arm):
					home[arm] = tip
				_check(tip.y < 0.12, "%s hängt %.2f m über dem Boden bei %.2f s" % [arm, tip.y, time])
				_check(tip.distance_to(home[arm]) < 0.05, "%s rutscht bei %.2f s" % [arm, time])
		for leg: String in ["LegL", "LegR"]:
			if (time > 0.52 and time < 1.2) or (time > 4.12 and time < 4.76):
				var sole := _tip(c, leg)
				if not home.has(leg):
					home[leg] = sole
				_check(sole.distance_to(home[leg]) < 0.06, "%s rutscht bei %.2f s" % [leg, time])
		if time > 1.8 and time < 3.4:
			upright = upright and torso.global_basis.y.y < -0.95
			_check(-head.global_basis.z.dot(c.global_basis.z) < 0.0, "Gesicht zeigt nach hinten bei %.2f s" % time)
	_check(upright, "Körper steht im Kopfstand nicht senkrecht")
	_check_home(c, "Kopfstand " + shoes, 60)
	c.free()


func _test_somersault(shoes: String) -> void:
	var c := _figure(shoes)
	var emote := EmoteRegistry.get_emote("salto")
	c.play_emote(emote)
	var model: Node3D = c.get_node("Model")
	var time := 0.0
	var highest := 0.0
	var turned := 0.0
	var last := model.rotation.x
	var off: float = emote.thuds[0][0]
	var land: float = emote.thuds[1][0]
	while c.is_emoting():
		c._process(STEP)
		time += STEP
		if not c.is_emoting():
			break
		turned += angle_difference(last, model.rotation.x)
		last = model.rotation.x
		var low := c._lowest_point()
		var middle := model.transform * Vector3(0, 1, 0)
		_check(low > -SINK, "Salto: %.3f m im Boden bei %.2f s" % [low, time])
		if time < off - 0.02 or time > land + 0.02:
			_check(low < SINK, "Salto: schwebt am Boden bei %.2f s" % time)
		elif time > off + 0.1 and time < land - 0.1:
			_check(low > 0.05, "Salto: streift den Boden bei %.2f s" % time)
			highest = maxf(highest, middle.y)
			_check(absf(middle.z) < 0.35 and absf(middle.x) < 0.01, "Salto: Körpermitte weicht aus bei %.2f s" % time)
	_check(absf(turned - TAU) < 0.2, "Salto: keine ganze Drehung (%.2f)" % turned)
	_check(highest > 1.7, "Salto: zu niedrig (%.2f m)" % highest)
	_check_home(c, "Salto " + shoes, 60)
	c.free()


## Mittendrin abbrechen: loslaufen, stehen bleiben oder ein anderes Emote, zu jeder Zeit.
func _test_abort(id: String) -> void:
	var emote := EmoteRegistry.get_emote(id)
	var c := _figure()
	var at := 0.1
	while at < emote.duration:
		for how: String in ["stop", "run", "winken"]:
			c.anim = "idle"
			c.play_emote(emote)
			while c._emote_time < at:
				c._process(STEP)
			if how == "run":
				c.anim = "run"
			elif how == "winken":
				c.play_emote(EmoteRegistry.get_emote("winken"))
			else:
				c.stop_emote()
			var before := (c.get_node("Model") as Node3D).position
			for i in 60:
				c._process(STEP)
				var low := c._lowest_point()
				# Laufen und Winken gehen selbst nicht tiefer als ein paar Zentimeter
				_check(low > -0.12 if how == "run" else low > -SINK, "%s, %s bei %.1f s: %.3f m im Boden" % [id, how, at, low])
				var now := (c.get_node("Model") as Node3D).position
				_check(now.distance_to(before) < 0.6, "%s, %s bei %.1f s: springt" % [id, how, at])
				before = now
			c.stop_emote()
			c.anim = "idle"
			_check_home(c, "%s, %s bei %.1f s" % [id, how, at], 60)
		at += 0.35
	c.free()


## Steht wieder wie ohne Emote: nicht versetzt, Arme und Beine an ihrem Platz.
func _check_home(c: Character, what: String, frames: int) -> void:
	for i in frames:
		c._process(STEP)
	var model: Node3D = c.get_node("Model")
	_check(not c._emote_acrobatic and not c._emote_pose, what + ": Haltung bleibt hängen")
	_check(absf(model.position.x) + absf(model.position.z) == 0.0 and absf(model.position.y) < 0.03, what + ": steht versetzt")
	_check(model.rotation.length() < 0.02, what + ": steht schief")
	for limb: String in ["ArmL", "ArmR", "LegL", "LegR"]:
		var mesh: MeshInstance3D = c.get_node("Model/%s/Mesh" % limb)
		var home: float = Character.ARM_MESH_Y if limb.begins_with("Arm") else -(mesh.mesh as BoxMesh).size.y / 2.0
		_check(is_equal_approx(mesh.position.y, home), "%s: %s verschoben" % [what, limb])


func _test_hat() -> void:
	for id: String in ["zylinder", "femme_soule", "propellermuetze"]:
		var node := CosmeticMesh.make_node({ "hair": id })
		add_child(node)
		var meshes := node.find_children("*", "MeshInstance3D", true, false)
		var before := meshes.map(func(m: MeshInstance3D) -> Mesh: return m.mesh)
		var hat: RefCounted = EmoteHat.make(node)
		hat.amount = 1.0
		_check(is_equal_approx(hat.lift(), EmoteHat.FLAT), id + ": Figur steht nicht auf dem Hut")
		var changed := 0
		for i in meshes.size():
			var mesh := (meshes[i] as MeshInstance3D).mesh as ArrayMesh
			if mesh == before[i]:
				continue
			changed += 1
			_check((meshes[i] as MeshInstance3D).get_blend_shape_value(0) == 1.0, id + ": nicht platt")
			_check(mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == (before[i] as Mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX],
					id + ": Grundform verändert")
		_check(changed > 0, id + ": nichts zum Plattdrücken gefunden")
		hat.restore()
		_check(meshes.map(func(m: MeshInstance3D) -> Mesh: return m.mesh) == before, id + ": Hut bleibt platt")
		node.free()
	var bare: RefCounted = EmoteHat.make(null)
	bare.amount = 1.0
	_check(bare.lift() == 0.0, "ohne Hut angehoben")


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		if _failed <= 40:
			printerr("FEHLER: ", what)
