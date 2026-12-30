extends Node
## Test der Schadensstufen und Einstürze von „Kaiju-Alarm“ ohne Fenster (als Szene, braucht die Autoloads):
##   godot --headless --path . res://tools/kaiju_schaden_test.tscn
## Endet mit 0 (alles gut) oder 1. Prüfbilder: tools/schau/kaiju_alarm.gd (Lagen haus_…, stadt_…, sicht_…).
## Geprüft: Stufe folgt den Lebenspunkten, gleiche Saat und gleiche Lebenspunkte ergeben dasselbe Bild (egal auf welchem
## Weg), Obergrenzen (Brände, Einstürze, keine neuen Knoten), Bruchstücke ergeben das ganze Haus und verschwinden,
## Kollision, Lebenspunkte und Neigung wie bisher, nichts davon auf dem dedizierten Server.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/kaiju_alarm/kaiju_alarm.tscn")
const Kaiju := preload("res://minigames/kaiju_alarm/kaiju_alarm.gd")
const Rules := preload("res://minigames/kaiju_alarm/kaiju_rules.gd")
const Look := preload("res://minigames/kaiju_alarm/kaiju_look.gd")
const Ruins := preload("res://minigames/kaiju_alarm/kaiju_schaden.gd")

var _failed := 0
var _checks := 0
var _done := 0


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in range(1, 5):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 10000.0
	await _frames(2)
	_test_stages()
	_test_plans()
	await _test_follows_hp()
	await _test_same_look()
	await _test_limits()
	_test_pieces()
	await _test_collision()
	await _test_dedicated()
	_check(_done == 8, "nicht bis zum Ende gekommen: %d" % _done)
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


func _start(seed_value := 12345) -> Kaiju:
	var game: Kaiju = GameScene.instantiate()
	for id in range(1, 5):
		game.players.append(id)
	game.info = MinigameRegistry.get_info("kaiju_alarm")
	game.forced_monster = 2
	game.forced_seed = seed_value
	NetworkManager._last_requests.clear()
	add_child(game)
	game.setup(game.players, [])
	return game # ohne start(): Die Runde ruht, nur die Häuser zählen


func _stop(game: Kaiju) -> void:
	game.queue_free()
	await _frames(2)


## Haus auf diesen Rest bringen, auf dem Weg des Servers.
func _hurt(game: Kaiju, index: int, rest: float) -> void:
	game._damage_building(index, game._srv_hp[index] - float(game._city[index]["hp"]) * rest)


func _test_stages() -> void:
	var last := -1
	for hp in range(100, -1, -1):
		var stage: int = Ruins.stage_of(hp, 100.0)
		_check(stage >= last, "Stufe sinkt bei %d %%" % hp)
		last = stage
	_check(Ruins.stage_of(100.0, 100.0) == Ruins.Stage.INTACT, "volle Lebenspunkte: heil")
	_check(Ruins.stage_of(80.0, 100.0) == Ruins.Stage.CRACKED, "80 %: Risse")
	_check(Ruins.stage_of(50.0, 100.0) == Ruins.Stage.BROKEN, "50 %: Stücke fehlen")
	_check(Ruins.stage_of(20.0, 100.0) == Ruins.Stage.BURNING, "20 %: Brand")
	_check(Ruins.stage_of(1.0, 170.0) == Ruins.Stage.BURNING, "ein Lebenspunkt: steht noch")
	_check(Ruins.stage_of(0.0, 100.0) == Ruins.Stage.DOWN, "0: eingestürzt")
	for height: float in [6.0, 16.0, 26.0]: # ein Prankenhieb ist an jedem Haus sofort zu sehen
		var full := Rules.building_hp(height)
		_check(Ruins.stage_of(full - Rules.SWIPE_BUILDING, full) >= Ruins.Stage.CRACKED, "ein Hieb zeigt nichts (%d m)" % height)
	_done += 1


func _test_plans() -> void:
	var city := Rules.build_city(77)
	var again := Rules.build_city(77)
	var seen := {}
	for i in city.size():
		var plan := Ruins.plan_of(city[i])
		_check(str(plan) == str(Ruins.plan_of(again[i])), "gleiches Haus, anderer Schaden (%d)" % i)
		seen[str(plan["small"])] = true
		var half: float = city[i]["size"].x / 2.0
		var h: float = city[i]["size"].y
		for bite: String in ["small", "large", "other"]:
			var inner: Vector3 = plan[bite]["at"] * Vector3.ZERO
			var outer: Vector3 = plan[bite]["at"] * Vector3.ONE
			_check(absf(absf(outer.x) - half) < 0.1 and absf(absf(outer.z) - half) < 0.1 and absf(outer.y - h) < 0.1, "%s liegt nicht an der Hausecke" % bite)
			_check(inner.y > 2.0 and inner.y < h, "%s reicht bis ins Erdgeschoss" % bite)
			var middle: Vector3 = plan[bite]["at"] * (Vector3.ONE * 0.5)
			var lo: Vector3 = plan[bite]["lo"]
			var hi: Vector3 = plan[bite]["hi"]
			_check(AABB(lo, hi - lo).has_point(middle), "%s: Shader schneidet woanders" % bite)
		for hole: Transform3D in plan["holes"]:
			_check(hole.origin.y > 1.0 and hole.origin.y < h - 1.0, "Loch außerhalb der Wand")
	_check(seen.size() > city.size() / 2, "alle Häuser brechen gleich")
	_done += 1


func _test_follows_hp() -> void:
	var game := _start()
	var ruins: Ruins = game._ruins
	var i := 4
	var mesh: MeshInstance3D = ruins._meshes[i]
	_check(mesh.get_surface_override_material(0) == null, "heiles Haus trägt schon den Schadens-Shader")
	for step: Array in [[0.8, Ruins.Stage.CRACKED], [0.5, Ruins.Stage.BROKEN], [0.2, Ruins.Stage.BURNING]]:
		_hurt(game, i, step[0])
		game._flush_buildings()
		_check(ruins.stages[i] == step[1], "Stufe bei %.1f ist %d" % [step[0], ruins.stages[i]])
		_check(ruins.stages[i] == Ruins.stage_of(game._hp[i], game._city[i]["hp"]), "Stufe passt nicht zu den Lebenspunkten")
		_check(mesh.get_surface_override_material(0) != null, "beschädigtes Haus sieht heil aus")
		_check(mesh.is_visible_in_tree(), "beschädigtes Haus fehlt")
	_check(ruins.layout()["flames"].size() == Ruins.FLAMES, "kein Feuer kurz vor dem Einsturz")
	_hurt(game, i, 0.0)
	game._flush_buildings()
	_check(ruins.stages[i] == Ruins.Stage.DOWN and not mesh.is_visible_in_tree(), "eingestürztes Haus steht noch")
	var now := ruins.layout()
	_check(now["flames"].is_empty() and now["corners"].is_empty(), "Feuer oder Ecke bleibt in der Luft")
	_check(now["rubble0"].size() + now["rubble1"].size() == 1, "kein Schutthaufen")
	await _stop(game)
	_done += 1


## Einer sieht jeden Treffer, der andere bekommt alles in einer einzigen Meldung und in anderer Reihenfolge.
func _test_same_look() -> void:
	var a := _start()
	var b := _start()
	var data := PackedInt32Array()
	for round_index in 4:
		for i in a._city.size():
			if i % 4 >= round_index:
				_hurt(a, i, [0.9, 0.55, 0.3, 0.1][round_index] if i % 5 else 0.7 - round_index * 0.2)
		a._flush_buildings()
		await _frames(1)
	for i in range(a._city.size() - 1, -1, -1):
		data.append(i)
		data.append(int(a._hp[i]))
	b._apply_buildings(data)
	_check(a._ruins.stages == b._ruins.stages, "andere Stufen bei gleichen Lebenspunkten")
	_check(str(a._ruins.layout()) == str(b._ruins.layout()), "anderes Bild bei gleichen Lebenspunkten")
	_check(a._ruins.burning() == b._ruins.burning() and a._ruins.burning().size() > 0, "andere Häuser brennen")
	b._apply_buildings(data)
	_check(str(a._ruins.layout()) == str(b._ruins.layout()), "dieselbe Meldung noch einmal ändert das Bild")
	var c := _start(999)
	_check(str(c._ruins.plans) != str(a._ruins.plans), "andere Saat, gleicher Schaden")
	await _stop(a)
	await _stop(b)
	await _stop(c)
	_done += 1


func _test_limits() -> void:
	var game := _start()
	var ruins: Ruins = game._ruins
	await _frames(Ruins.WARM_FRAMES + 2)
	var nodes := ruins.find_children("*", "", true, false).size()
	for i in game._city.size():
		_hurt(game, i, 0.2)
	game._flush_buildings()
	var now := ruins.layout()
	_check(ruins.burning().size() == Ruins.MAX_BURNING, "%d Brände zugleich" % ruins.burning().size())
	_check(now["flames"].size() <= Ruins.MAX_BURNING * Ruins.FLAMES and now["smoke"].size() <= Ruins.MAX_BURNING * Ruins.PUFFS, "zu viel Feuer oder Rauch")
	_check(ruins._corners.multimesh.instance_count >= now["corners"].size() and ruins._holes.multimesh.instance_count >= now["holes"].size(), "zu wenig Plätze für Bruchstellen")
	for i in 12: # zwölf Häuser auf einen Schlag
		_hurt(game, i, 0.0)
	game._flush_buildings()
	_check(ruins.falling() == Ruins.MAX_FALLING, "%d Einstürze zugleich" % ruins.falling())
	await _frames(2)
	var pieces := 0
	for fall: Dictionary in ruins._falls:
		for piece: MeshInstance3D in fall["pieces"]:
			pieces += 1 if piece.visible else 0
	_check(pieces > 0 and pieces <= Ruins.MAX_FALLING * Ruins.PIECES, "%d Bruchstücke" % pieces)
	ruins._process(1.0)
	_check(ruins._smoke.multimesh.visible_instance_count <= ruins._smoke.multimesh.instance_count, "zu viel Rauch")
	for i in 4:
		ruins._process(1.0)
	_check(ruins.falling() == 0 and not ruins._dust.visible and not ruins._lumps.visible, "Einsturz endet nicht")
	for fall: Dictionary in ruins._falls:
		_check(fall["pieces"].all(func(piece: MeshInstance3D) -> bool: return not piece.visible), "Bruchstück bleibt stehen")
	_check(ruins.find_children("*", "", true, false).size() == nodes, "Schaden legt im Spiel neue Knoten an")
	for i in game._city.size():
		_hurt(game, i, 0.0)
	game._flush_buildings()
	now = ruins.layout()
	_check(now["rubble0"].size() + now["rubble1"].size() == game._city.size(), "Schutthaufen fehlen")
	await _stop(game)
	_done += 1


func _test_pieces() -> void:
	var rng := RandomNumberGenerator.new()
	for building in Rules.build_city(5):
		rng.seed = Look.seed_of(building)
		var moves := Ruins.moves_of(building, rng)
		_check(moves.size() >= 3 and moves.size() <= Ruins.PIECES, "%d Bruchstücke" % moves.size())
		var size: Vector3 = building["size"]
		for n in 20: # jede Stelle gehört zu genau einem Stück
			var p := Vector3(rng.randf_range(-0.5, 0.5) * size.x, rng.randf() * size.y, rng.randf_range(-0.5, 0.5) * size.z)
			var owners := 0
			for move: Dictionary in moves:
				var lo: Vector3 = move["lo"]
				var hi: Vector3 = move["hi"]
				owners += 1 if AABB(lo, hi - lo).has_point(p) else 0
			_check(owners == 1, "Stelle %s gehört zu %d Stücken" % [p, owners])
		for move: Dictionary in moves:
			var start := Ruins.pose_of(move, 0.0)
			_check(start.origin.length() < 0.2 and start.basis.is_equal_approx(Basis()), "Bruchstück springt am Anfang")
			var gone := float(move["delay"]) + sqrt(2.0 * float(move["depth"]) / Ruins.GRAVITY)
			_check(gone < 2.6, "Einsturz dauert %.1f s" % gone)
			var top := Vector3(0, minf((move["hi"] as Vector3).y, size.y), 0)
			_check((Ruins.pose_of(move, gone) * top).y < 0.0, "Bruchstück ragt am Ende noch aus dem Boden")
	_done += 1


func _test_collision() -> void:
	var game := _start()
	var bodies := game.find_children("*", "CollisionObject3D", true, false).size()
	_check(game._ruins.find_children("*", "CollisionObject3D", true, false).is_empty() and game._ruins.find_children("*", "CollisionShape3D", true, false).is_empty(), "Trümmer haben Kollision")
	for i in 8:
		var full := float(game._city[i]["hp"])
		var body := game._building_nodes[i].get_node("Body") as StaticBody3D
		var shape := (body.get_child(0) as CollisionShape3D).shape as BoxShape3D
		for rest: float in [0.8, 0.5, 0.2]:
			_hurt(game, i, rest)
			game._flush_buildings()
			_check(game._hp[i] == ceilf(full * rest - 0.001), "Lebenspunkte: %.1f statt %.1f" % [game._hp[i], full * rest])
			_check(body.collision_layer == Look.HOUSE_LAYER and body.collision_mask == 0, "beschädigtes Haus hält nicht mehr auf")
			_check(shape.size == game._city[i]["size"] and body.position == Vector3.ZERO, "Kollisionskasten hat sich geändert")
			var lost := 1.0 - game._hp[i] / full
			_check(game._building_nodes[i].rotation.is_equal_approx(Vector3((0.04 if i % 3 == 0 else -0.04) * lost, 0, (0.05 if i % 2 == 0 else -0.05) * lost)), "Neigung (sie dreht den Kollisionskasten mit) ist anders als bisher")
		_hurt(game, i, 0.0)
		game._flush_buildings()
		_check(body.collision_layer == 0, "eingestürztes Haus hält noch auf")
	_check(game.event_counts["haus"] == 8, "Einstürze gezählt: %d" % game.event_counts["haus"])
	_check(game.find_children("*", "CollisionObject3D", true, false).size() == bodies, "Zahl der Kollisionskörper hat sich geändert")
	await _stop(game)
	_done += 1


func _test_dedicated() -> void:
	NetworkManager.mode = NetworkManager.Mode.SERVER
	var game := _start()
	_check(game._ruins == null and not game.has_node("Schaden"), "dedizierter Server baut Optik")
	_hurt(game, 0, 0.2)
	_hurt(game, 1, 0.0)
	game._flush_buildings()
	_check(game._hp[1] == 0.0 and (game._building_nodes[1].get_node("Body") as StaticBody3D).collision_layer == 0, "Server: Haus hält noch auf")
	_check((game._building_nodes[0].get_node("Body") as StaticBody3D).collision_layer == Look.HOUSE_LAYER, "Server: Haus hält nicht mehr auf")
	await _stop(game)
	NetworkManager.mode = NetworkManager.Mode.HOST
	_done += 1
