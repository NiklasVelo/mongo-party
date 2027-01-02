extends Node
## Optik von Mongo Royale: Die Zierde darf am Spiel nichts ändern, und Neulinge sehen immer genau den nächsten Schritt.
##   godot --headless --path . res://tools/royale_optik_test.tscn
## Testlauf-Zeit: 400

const BrMap := preload("res://minigames/battle_royale/br_map.gd")
const BrModels := preload("res://minigames/battle_royale/br_models.gd")
const BrScenery := preload("res://minigames/battle_royale/br_scenery.gd")
const BrEffects := preload("res://minigames/battle_royale/br_effects.gd")
const BrPlaces := preload("res://minigames/battle_royale/br_places.gd")
const Mesher := preload("res://minigames/battle_royale/br_mesher.gd")
const Rules := preload("res://minigames/battle_royale/br_rules.gd")
const Kollision := preload("res://tools/royale_kollision.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const CmdLine := preload("res://core/cmdline.gd")
## Alle Formen der Insel (zuletzt geändert für die Eingänge der U-Bahn, Task 3634). Wer Deckung oder Wände absichtlich ändert, trägt hier die neue
## Zahl ein; wer nur etwas verschönert, darf sie nicht ändern.
const SHAPES := "6bf28afa3217fa41"

var _failed := 0
var _checks := 0


func _ready() -> void:
	await _test_map()
	_test_crowns()
	_test_models()
	await _test_effects()
	await _test_guide()
	await _test_finale()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


# --- Insel --------------------------------------------------------------------------------------------

func _test_map() -> void:
	var bare := BrMap.new()
	var bare_root := Node3D.new()
	add_child(bare_root)
	bare.build(bare_root, false)
	var lines := Kollision.describe(bare_root)
	_check("\n".join(lines).sha256_text().left(16) == SHAPES, "Kollision der Insel geändert: %s (%d Formen)" % ["\n".join(lines).sha256_text().left(16), lines.size()])
	_check(bare_root.find_children("*", "MeshInstance3D", true, false).is_empty(), "Der Server baut Bilder")
	bare_root.free()
	var map := BrMap.new()
	var root := Node3D.new()
	add_child(root)
	map.build(root, true)
	_check(Kollision.describe(root) == lines and map.checksum() == bare.checksum(), "Mit Bild steht etwas anderes fest als ohne")
	_check(map.stats["meshes"] <= 330 and map.stats["triangles"] <= 200000, "Insel zu teuer: %s" % map.stats)
	for i in 3:
		await get_tree().physics_frame
	_test_decoration(map, root)
	_test_signs(root)
	for id: String in ["town", "forest", "mountain", "lake", "western", "harbor"]:
		_check(BrMap.SIGNS.any(func(s: Array) -> bool: return s[0] == id) and BrPlaces.PLACES.any(func(p: Dictionary) -> bool: return p["id"] == id), "kein Wahrzeichen: " + id)
	root.free()


## Jede Schrift passt auf ihre Tafel, auf Deutsch und Englisch. Die Tafeln sind für beide gleich breit.
func _test_signs(root: Node3D) -> void:
	for language: String in ["de", "en"]:
		Languages.apply(language)
		var holder := Node3D.new()
		root.add_child(holder)
		var scenery := BrScenery.new(null, holder)
		for text: String in BrScenery.TOWN_SIGNS:
			scenery._door(Mesher.Part.new(), Transform3D.IDENTITY, 0.0, 1.6, 2.4, BrScenery.TOWN, BrScenery.TOWN_SIGNS.find(text))
		for text: String in BrMap.FACADES:
			scenery.facade(Transform3D.IDENTITY, Vector3(6.3, 1.4, 0.2), Color.WHITE, 1.0, text)
		for place in BrPlaces.PLACES:
			scenery.landmark(place["id"], Vector3.ZERO, 3.0, 0.0)
		_check(scenery._signs.size() == BrScenery.TOWN_SIGNS.size() + BrMap.FACADES.size() + 2 * BrPlaces.PLACES.size(), "Schilder: %d" % scenery._signs.size())
		for sign: Array in scenery._signs:
			scenery._label(sign)
			var label: Label3D = holder.get_child(-1)
			var board := 8.6 if sign[3] > 0.9 else 6.3 * 0.72 - 0.1 if sign[3] > 0.4 else 2.88
			var wide := label.font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x * label.pixel_size
			_check(wide <= board and wide > board * 0.3, "%s: „%s“ ist %.2f m breit, die Tafel %.2f m" % [language, label.text, wide, board])
			if sign[3] < 0.4: # Türschild: Wand 3,0 m hoch, darüber ragt das Dach vor
				_check(label.position.y + float(sign[3]) / 2.0 < BrMap.WALL_H, "%s: „%s“ steckt unter dem Dach" % [language, label.text])
			_check(label.pixel_size * 96.0 >= float(sign[3]) * 0.6, "%s: „%s“ winzig" % [language, label.text])
		holder.free()
	Languages.apply(Languages.ORIGINAL)


## Jede Fläche zwischen Knie und Kopf muss an etwas Festem sitzen. Sonst sähe sie aus wie Deckung oder verdeckte jemanden.
func _test_decoration(map: BrMap, root: Node3D) -> void:
	var space := root.get_world_3d().direct_space_state
	var probe := SphereShape3D.new()
	probe.radius = 0.42
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = probe
	query.collision_mask = 1
	var loose := {}
	var tested := 0
	var plants := 0
	for node: Node in root.find_children("*", "GeometryInstance3D", true, false):
		if node is MultiMeshInstance3D:
			plants += node.multimesh.instance_count
			var tall: float = node.multimesh.mesh.get_aabb().end.y * 1.3
			_check(tall <= BrScenery.PLANT_HEIGHT, "Bewuchs %.2f m hoch" % tall)
			continue
		if not node is MeshInstance3D or node.material_override != Mesher.material() or node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var arrays: Array = node.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var kinds: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		for i in range(0, verts.size(), 3):
			var middle: Vector3 = (verts[i] + verts[i + 1] + verts[i + 2]) / 3.0
			if absf(middle.x) > 126.0 or absf(middle.z) > 126.0:
				continue
			var over := middle.y - map.ground_y(middle.x, middle.z)
			if over < 0.5 or over > 13.0 or roundi(kinds[i].x) == Mesher.Kind.LEAF:
				continue # flach, sehr hoch oder Laub (Baumkronen gab es schon, siehe _test_crowns; Hecken füllen ihren Kasten)
			tested += 1
			# Die Arme der Kakteen standen schon immer ohne Kollision neben dem Stamm (bis 1 m)
			probe.radius = 1.1 if roundi(kinds[i].x) == Mesher.Kind.BARK else 0.42
			query.transform.origin = middle
			if not space.intersect_shape(query, 1).is_empty():
				continue
			# Hoch über allem, worauf man stehen kann, darf etwas hängen
			var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(middle, middle + Vector3.DOWN * 20.0, 1))
			var free: float = middle.y - down["position"].y if not down.is_empty() else 0.0
			var edge := maxf(verts[i].distance_to(verts[i + 1]), maxf(verts[i + 1].distance_to(verts[i + 2]), verts[i].distance_to(verts[i + 2])))
			var thin := (verts[i + 1] - verts[i]).cross(verts[i + 2] - verts[i]).length() / maxf(edge, 0.001) # Höhe des Dreiecks
			if free < 2.2 and thin > 0.16:
				var key := Vector3i(middle / 3.0)
				loose[key] = [middle, free, roundi(kinds[i].x)]
	_check(tested > 3000, "nur %d Flächen geprüft" % tested)
	_check(plants > 2000, "nur %d Pflanzen" % plants)
	_check(loose.is_empty(), "Zierde ohne etwas Festes dahinter an %d Stellen: %s" % [loose.size(), loose.values().slice(0, 12)])


## Baumkronen bleiben in der alten Hülle: Sie beginnen nicht tiefer und sind nicht breiter als vor dem Umbau.
func _test_crowns() -> void:
	var scenery := BrScenery.new(null, null)
	for tree: Array in [["Tanne", scenery._make_pine(false, 0), 1.24, 1.95], ["Schneetanne", scenery._make_pine(true, 2), 1.24, 1.95],
			["Laubbaum", scenery._make_tree(0), 1.8, 2.15], ["Laubbaum 2", scenery._make_tree(1), 1.8, 2.15], ["Laubbaum 3", scenery._make_tree(2), 1.8, 2.15]]:
		var part: Mesher.Part = tree[1]
		var low := INF
		var wide := 0.0
		for i in part.verts.size():
			if roundi(part.uv2s[i].x) == Mesher.Kind.LEAF:
				low = minf(low, part.verts[i].y)
				wide = maxf(wide, Vector2(part.verts[i].x, part.verts[i].z).length())
		_check(low >= tree[2] and wide <= tree[3], "%s: Krone ab %.2f m, %.2f m breit" % [tree[0], low, wide])


# --- Waffen und Effekte ----------------------------------------------------------------------------------

func _test_models() -> void:
	for kind: String in Rules.KINDS + ["chest", "chest_open", "drop"]:
		var box := BrModels.mesh(kind).get_aabb()
		_check(box.size.length() > 0.2 and box.size.length() < 3.0, "Modell %s: %s" % [kind, box])
	for kind: String in Rules.WEAPONS:
		var glows := {}
		for rarity in 5:
			var item := BrModels.make_item(kind, rarity)
			_check(item.get_child_count() == 2, kind + " leuchtet nicht in der Farbe der Stufe")
			glows[item.get_child(1).material_override.albedo_color.to_rgba32()] = true
			item.free()
		_check(glows.size() == 5, kind + ": Stufen sehen gleich aus")
		# Die Leuchtstreifen stehen vor, sonst sieht man die Stufe nicht
		_check(BrModels.GLOW_PARTS[kind].any(func(p: Array) -> bool: return p[0].x >= 0.05), kind + ": Leuchtstreifen zu schmal")
	for rarity in range(1, 5):
		_check(BrModels.BEAM[rarity] > BrModels.BEAM[rarity - 1], "seltener heißt nicht weiter zu sehen")
	# Kisten so groß wie ihre Kollision
	var chest := BrModels.mesh("chest").get_aabb()
	_check(absf(chest.size.x - 1.0) < 0.1 and absf(chest.end.y - 0.7) < 0.08 and absf(chest.size.z - 0.62) < 0.1, "Truhe passt nicht zu ihrer Kollision: %s" % chest)


func _test_effects() -> void:
	var camera := Camera3D.new()
	add_child(camera)
	var effects := BrEffects.new()
	add_child(effects)
	for i in 400:
		effects.add_shot(Vector3(i % 7, 1, 0), Vector3(0, 1, -20), ["pistol", "sniper", "shotgun", "rocket"][i % 4], true, i % 4)
	_check(effects.shot_count() <= BrEffects.MAX_SHOTS, "%d Schüsse zugleich" % effects.shot_count())
	for i in 5:
		effects.trail("a", Vector3(i, 3, -5), Color.RED)
		await get_tree().process_frame
	effects._process(5.0)
	_check(effects.shot_count() == 0 and effects._trails.is_empty(), "Effekte bleiben stehen")
	effects.free()
	camera.free()


# --- Echte Runde ----------------------------------------------------------------------------------------------

func _start(ids: Array, teams: Array = []) -> Minigame:
	var script: Variant = load("res://minigames/battle_royale/battle_royale.gd")
	script.big_from = 5 # die Stellen hier gehören zur kleinen Insel, auch mit 4 Spielern
	if not get_tree().root.has_node("Main"):
		var main := Node.new()
		main.name = "Main"
		var world := Node3D.new()
		world.name = "World"
		main.add_child(world)
		get_tree().root.add_child.call_deferred(main)
		await get_tree().process_frame
	get_window().size = Vector2i(1280, 720)
	GameManager.set_process(false)
	CmdLine.get_args()["minigame"] = "battle_royale"
	CmdLine.get_args()["mode"] = "solo"
	CmdLine.get_args()["mutation"] = "aus"
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.players.clear()
	for id: int in ids:
		NetworkManager.players[id] = { "name": "S%d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
	GameManager._start_round()
	if not teams.is_empty():
		GameManager._unload_minigame()
		GameManager._loaded_round = 0
		GameManager.teams = teams
		GameManager._set_phase(GameManager.Phase.INTRO)
	for i in 300:
		await get_tree().physics_frame
		if is_instance_valid(GameManager.minigame) and GameManager.minigame.has_node("Finale"):
			break
	var game: Minigame = GameManager.minigame
	GameManager._set_phase(GameManager.Phase.PLAYING)
	game.set_process(false)
	game.set_physics_process(false)
	for id: int in game._avatars.avatars:
		game._avatars.get_avatar(id).set_physics_process(false)
	game._loot._drop_times.clear()
	return game


func _stop() -> void:
	GameManager._on_disconnected("")
	NetworkManager.mode = NetworkManager.Mode.OFFLINE
	await get_tree().process_frame


func _place(game: Minigame, id: int, at: Vector3) -> void:
	game._avatars.force_position(id, at)
	game._avatars.get_avatar(id).global_position = at


func _test_guide() -> void:
	GameHelp.forget_all()
	var game := await _start([1, 2])
	var guide = game._guide
	var help: GameHelp = game._help
	_check(guide != null, "keine Führung für Neulinge")
	if guide == null:
		return
	game._clock = 3.0
	guide.update(0.1)
	_check(guide.current == guide.JUMP and help.is_pointing() and help.step_text() != "", "Absprung wird nicht gezeigt: „%s“" % guide.current)
	var spot := Vector3(26, game._map.ground_y(26, -104) + 0.02, -104)
	game._phase[1] = game.Phase.CHUTE
	_place(game, 1, spot + Vector3.UP * 20.0)
	guide.update(0.1)
	_check(guide.current == guide.LAND and help.marker_count() == 1 and not GameHelp.is_new(guide.JUMP), "Landung wird nicht gezeigt: „%s“" % guide.current)
	game._phase[1] = game.Phase.GROUND
	game._phase[2] = game.Phase.GROUND
	_place(game, 1, spot)
	_place(game, 2, spot + Vector3(0, 0, 60))
	guide.update(1.0)
	_check(guide.current == guide.WEAPON and help.marker_count() == 1 and help.step_text().contains("Messer"), "Waffe wird nicht gezeigt: „%s“" % guide.current)
	# Bewaffnet, der Gegner taucht auf
	game._combat.own_slots[1] = Rules.make_item("rifle", 3)
	guide.update(1.0)
	_check(guide.current == "" and help.marker_count() == 0 and not GameHelp.is_new(guide.WEAPON), "Führung geht nach der Waffe nicht weg: „%s“" % guide.current)
	_place(game, 2, spot + Vector3(0, 0, 9))
	await get_tree().physics_frame
	guide.update(1.0)
	_check(guide.current == guide.SHOOT, "Schießen wird nicht gezeigt: „%s“" % guide.current)
	# Die Zone geht vor
	game._zone.centers.assign([Vector2.ZERO, Vector2(0, 20), Vector2(0, 20), Vector2(0, 20), Vector2(0, 20)])
	game._clock = 80.0
	guide.update(1.0)
	_check(guide.current == guide.ZONE and help.marker_count() == 1, "Zone wird nicht gezeigt: „%s“" % guide.current)
	_place(game, 1, Vector3(0, game._map.ground_y(0, 9) + 0.02, 9))
	_place(game, 2, spot)
	guide.update(1.0)
	_check(not GameHelp.is_new(guide.ZONE) and guide.current != guide.ZONE, "im Kreis angekommen, der Hinweis bleibt")
	# Verletzt mit Verband
	game._combat.own_shots = 5
	game._health[1] = 40.0
	game._combat.own_slots[2] = Rules.make_item("bandage", -1, 2)
	guide.update(1.0)
	_check(guide.current == guide.HEAL and help.step_text().contains("2"), "Heilen wird nicht gezeigt: „%s“ %s" % [guide.current, help.step_text()])
	game._combat.own_selected = 2
	guide.update(1.0)
	_check(help.step_text().contains("benutzen"), "Heilen, Verband in der Hand: %s" % help.step_text())
	game._combat._own_use = 1.0
	guide.update(1.0)
	_check(guide.current == "" and guide.STEPS.all(func(key: String) -> bool: return not GameHelp.is_new(key)), "nicht alle Schritte abgehakt")
	await _stop()
	# Kenner sehen nichts mehr davon
	game = await _start([1, 2])
	game._clock = 3.0
	game._guide.update(0.1)
	_check(game._guide.current == "" and not game._help.is_pointing(), "Führung bei Kennern")
	await _stop()


## Vom letzten Treffer über das Schlussbild bis zur Ergebnistafel, solo und im Team.
func _test_finale() -> void:
	for teams: Array in [[], [[1, 2], [3, 4]]]:
		var game := await _start([1, 2, 3, 4], teams)
		game._clock = 100.0
		for id: int in [1, 2, 3, 4]:
			game._phase[id] = game.Phase.GROUND
			_place(game, id, Vector3(20 + id * 2, game._map.ground_y(26, -104) + 0.02, -104))
		for id: int in ([2, 3, 4] if teams.is_empty() else [3, 4]):
			game.server_damage(id, 500.0, game.Cause.PLAYER, 1)
		game._combat._on_held(1, Rules.KINDS.find("rifle"), 4)
		var done: Array = []
		game.finished.connect(func(ranking: Array) -> void: done.append(ranking))
		var time := 0.0
		while time < 3.0:
			game._server_tick(0.1)
			time += 0.1
			if game._state == game.State.DONE:
				break
		_check(game._state == game.State.DONE and game._finale.is_shown() and done.is_empty(), "%s: Schlussbild kommt nicht" % ("Team" if teams else "solo"))
		var gun: Node3D = game._combat._holders[1]
		_check(gun.get_parent().name == "ArmR" and gun.get_child_count() > 0, "Die Waffe des Siegers schwebt vor der Brust, während er die Arme hebt")
		_check(game._combat._holders[3].get_parent().name == "Model", "Auch Verlierer heben die Waffe")
		_check(game._guide == null and game._help.marker_count() == 0, "Führung liegt über dem Schlussbild")
		game.force_finish()
		_check(done.size() == 1 and done[0][0] == ([1] if teams.is_empty() else [1, 2]), "Rangliste: %s" % [done])
		await _stop()
