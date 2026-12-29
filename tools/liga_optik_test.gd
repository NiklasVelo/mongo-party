extends Node
## Test der Anzeige in der Liga der Mongos ohne Fenster (Regeln: tools/liga_der_mongos_test.gd):
##   godot --headless --path . res://tools/liga_optik_test.tscn
## Prüft, dass jede Fähigkeit ihr eigenes Bild und ihren eigenen Effekt hat und nichts davon liegen bleibt, dass Gefahr für
## einen selbst anders aussieht als Hilfe, Zustände an den Figuren, Turm und Kern in allen Stufen, Verlauf, Schilder,
## Ansagen, die Führung für Neulinge Schritt für Schritt und dass die Ruinen nicht über ihre Hindernisse hinausragen.
## Endet mit 0 (alles gut) oder 1.

const Champions := preload("res://minigames/liga_der_mongos/moba/champions.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const GameScene := preload("res://minigames/liga_der_mongos/liga_der_mongos.tscn")
const Guide := preload("res://minigames/liga_der_mongos/liga_fuehrung.gd")
const Kulisse := preload("res://minigames/liga_der_mongos/liga_kulisse.gd")
const LigaMap := preload("res://minigames/liga_der_mongos/liga_map.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const MobaArena := preload("res://minigames/liga_der_mongos/moba/moba_arena.gd")
const MobaFx := preload("res://minigames/liga_der_mongos/moba/moba_fx.gd")
const MobaGear := preload("res://minigames/liga_der_mongos/moba/moba_gear.gd")
const Symbols := preload("res://minigames/liga_der_mongos/moba/moba_symbols.gd")
const TICK := 0.05

var _failed := 0
var _checks := 0
var _rankings: Array = []


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in range(1, 13):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	await _frames(2)
	_test_symbols()
	_test_ruins()
	await _test_spells()
	await _test_danger()
	await _test_auras()
	await _test_structures()
	await _test_feed_and_names()
	await _test_gear()
	await _test_guide()
	await _test_guide_only_for_newcomers()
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


func _start(champion := "zunder") -> Minigame:
	var game: Minigame = GameScene.instantiate()
	game.info = MinigameRegistry.get_info("liga_der_mongos")
	for id in range(1, 5):
		game.players.append(id)
	add_child(game)
	game.set_physics_process(false)
	game.setup(game.players, [[1, 2], [3, 4]])
	game._arena.set_process(false)
	game._arena.set_physics_process(false)
	game._arena.fx.set_process(false)
	game._arena.forced_champion = champion
	game._arena.lane = null
	game.start()
	_rankings.clear()
	game.finished.connect(func(ranking: Array) -> void: _rankings.append(ranking))
	return game


func _end(game: Minigame) -> void:
	game.queue_free()
	await _frames(1)


func _tick(game: Minigame, seconds: float) -> void:
	for i in roundi(seconds / TICK):
		game._arena._server_tick(TICK)
		game._arena._process(TICK)
		game._arena.fx._process(TICK)


func _place(game: Minigame, id: int, pos: Vector3) -> void:
	game._avatars.get_avatar(id).global_position = pos
	game._avatars._latest[id][0] = pos


# --- Symbole und Karte -----------------------------------------------------------------------------------

func _test_symbols() -> void:
	var seen := {}
	for def in Champions.all():
		_check(Symbols.has_shape(def.id), "%s ohne Wappen" % def.id)
		for slot in 4:
			var key := Symbols.ability_key(def.id, slot, def.abilities[slot])
			_check(not seen.has(key) and Symbols.has_shape(key), "%s, Taste %d: kein eigenes Bild (%s)" % [def.id, slot + 1, key])
			seen[key] = true
	for key: String in Symbols.SHAPES:
		for shape: PackedVector2Array in Symbols._shapes(key):
			_check(not Geometry2D.triangulate_polygon(shape).is_empty(), "Symbol %s: Umriss lässt sich nicht füllen" % key)
			for point in shape:
				_check(absf(point.x) <= 1.0 and absf(point.y) <= 1.0, "Symbol %s ragt aus seinem Kreis" % key)


## Was man sieht, muss zu dem passen, woran man hängen bleibt: Die Ruinen bleiben über ihrer Fläche und niedrig.
func _test_ruins() -> void:
	var map := LigaMap.new()
	var scenery := Kulisse.new()
	add_child(scenery)
	_check(map.blocks().size() == 10, "Zahl der Hindernisse: %d" % map.blocks().size())
	for rect in map.blocks():
		var poly := LowPoly.new(1)
		scenery._ruin(poly, rect)
		var box := poly.commit(scenery).mesh.get_aabb()
		var seen := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		_check(rect.grow(0.2).encloses(seen), "Ruine %s ragt über ihr Hindernis hinaus: %s" % [rect, seen])
		_check(seen.grow(0.35).encloses(rect), "Ruine %s füllt ihr Hindernis nicht: %s" % [rect, seen])
		_check(box.end.y <= 2.0, "Ruine %s ist %.1f m hoch und verdeckt Figuren" % [rect, box.end.y])
	scenery.queue_free()


# --- Zauber --------------------------------------------------------------------------------------------------

## Jede Fähigkeit jedes Champions zeigt etwas, und danach ist alles wieder weg.
func _test_spells() -> void:
	for def in Champions.all():
		var game := _start(def.id)
		await _frames(1)
		var arena: MobaArena = game._arena
		_check(arena.fx != null, "ohne Effekte")
		for slot in 4:
			_place(game, 1, Vector3(-3, 0, -3.4))
			_place(game, 2, Vector3(-4, 0, -3.4))
			_place(game, 3, Vector3(-0.6, 0, -3.4))
			_check(arena.CAST_SOUNDS.has("%s%d" % [def.id, slot]), "%s, Taste %d ohne Ton" % [def.id, slot + 1])
			_check(Sfx.SOUNDS.has(arena.CAST_SOUNDS["%s%d" % [def.id, slot]][0]), "%s, Taste %d: Ton gibt es nicht" % [def.id, slot + 1])
			arena._server_cast(1, slot, Vector3(-0.6, 0, -3.4))
			_check(arena.fx.live_count() > 0, "%s, Taste %d: nichts zu sehen" % [def.id, slot + 1])
			_check(game._avatars.get_avatar(1).character.is_striking() or def.abilities[slot].is_jump(), "%s, Taste %d: Figur holt nicht aus" % [def.id, slot + 1])
			_tick(game, 6.5)
			_check(arena.fx.live_count() == 0, "%s, Taste %d: %d Effekte bleiben liegen" % [def.id, slot + 1, arena.fx.live_count()])
			_check(arena._visual_projectiles.is_empty() and arena.warnings.is_empty(), "%s, Taste %d: Geschoss oder Warnung bleibt" % [def.id, slot + 1])
			for unit in arena.champions():
				if not unit.alive:
					arena.server_finish_pick()
		# Auch bei Dauerbeschuss gibt es eine Obergrenze
		for i in 60:
			arena.fx.cast("brocken3", Champions.get_def("brocken").abilities[3], Vector3.ZERO, Vector3(3, 0, 0))
		_check(arena.fx.live_count() <= MobaFx.MAX_LIVE, "zu viele Effekte zugleich: %d" % arena.fx.live_count())
		await _end(game)


## Gegnerische Fläche: Warnmuster. Eigene und die der Mitspieler: ruhig in ihrer Farbe. Hilfe ist nie eine Gefahr.
func _test_danger() -> void:
	var game := _start("zunder")
	await _frames(1)
	var arena: MobaArena = game._arena
	for case: Array in [[1, MobaFx.Ground.ZONE], [2, MobaFx.Ground.ZONE], [3, MobaFx.Ground.DANGER]]:
		_place(game, case[0], Vector3(0, 0, 2))
		arena._server_cast(case[0], 1, Vector3(0, 0, 4))
		var zone: MeshInstance3D = arena.fx._live[-1][0]
		var mat: ShaderMaterial = zone.material_override
		_check(mat.get_shader_parameter(&"style") == int(case[1]), "Spieler %d: Fläche mit falschem Muster" % case[0])
		_check((mat.get_shader_parameter(&"tint") == MobaFx.HOSTILE) == (case[0] == 3), "Spieler %d: Fläche in falscher Farbe" % case[0])
		_check(absf(zone.scale.x - 3.12) < 0.01, "Warnfläche ist nicht so groß wie die Wirkung: %s" % zone.scale.x)
		_tick(game, 2.5)
	arena.units[3].assign(Champions.get_def("pflaster"))
	arena._server_cast(3, 1, Vector3(0, 0, 4))
	for entry: Array in arena.fx._live:
		if entry[0] is MeshInstance3D and entry[0].material_override is ShaderMaterial:
			_check(entry[0].material_override.get_shader_parameter(&"style") != int(MobaFx.Ground.DANGER), "Schutzkuppel des Gegners sieht wie eine Gefahr aus")
	await _end(game)


# --- Figuren, Bauwerke, Tafeln -----------------------------------------------------------------------------------

func _test_auras() -> void:
	var game := _start("brocken")
	await _frames(1)
	var arena: MobaArena = game._arena
	_check(arena.auras.size() == 4, "Teamring fehlt bei %d Champions" % (4 - arena.auras.size()))
	var aura = arena.auras[3]
	var unit = arena.units[3]
	aura._process(TICK)
	for what: StringName in [&"shield", &"plates", &"stars", &"vines", &"frost", &"haste", &"rapid", &"blood"]:
		_check(not aura.is_showing(what), "%s ohne Grund zu sehen" % what)
	arena._server_status(unit, MobaArena.Status.STUN, 1.0, 1.0)
	arena._server_status(unit, MobaArena.Status.ROOT, 1.0, 1.0)
	arena._server_status(unit, MobaArena.Status.HASTE, 1.3, 1.0)
	arena._server_status(unit, MobaArena.Status.SHIELD, 100.0, 1.0)
	arena._server_status(unit, MobaArena.Status.ATTACK_SPEED, 1.6, 1.0)
	arena._server_status(unit, MobaArena.Status.LIFESTEAL, 0.5, 1.0)
	arena._rpc_slow(3, 0.6, 1.0)
	aura._process(TICK)
	for what: StringName in [&"shield", &"plates", &"stars", &"vines", &"frost", &"haste", &"rapid", &"blood"]:
		_check(aura.is_showing(what), "%s ist nicht zu sehen" % what)
	for i in 24:
		unit.tick_client(TICK)
		aura._process(TICK)
	for what: StringName in [&"shield", &"plates", &"stars", &"vines", &"frost", &"haste", &"rapid", &"blood"]:
		_check(not aura.is_showing(what), "%s bleibt nach dem Ende stehen" % what)
	arena.server_damage(3, 9999.0, 1)
	aura._process(TICK)
	_check(not aura.visible, "Teamring unter einem Gefallenen")
	await _end(game)


func _test_structures() -> void:
	var game := _start()
	await _frames(1)
	var arena: MobaArena = game._arena
	var tower = game._map.structure_nodes[LigaMap.TOWER_IDS[1]]
	var core = game._map.structure_nodes[LigaMap.CORE_IDS[1]]
	tower._process(TICK)
	core._process(TICK)
	_check(not tower._cracks.visible and not tower._fire.visible and core._dome.visible, "unbeschädigte Bauwerke falsch")
	arena.server_damage(arena.towers[1].id, arena.towers[1].max_hp * 0.5, 1)
	tower._process(TICK)
	_check(tower._cracks.visible and not tower._fire.visible, "halber Turm ohne Risse")
	arena.server_damage(arena.towers[1].id, arena.towers[1].max_hp * 0.4, 1)
	tower._process(TICK)
	_check(tower._fire.visible and tower._smoke.emitting, "angeschlagener Turm brennt nicht")
	arena.server_damage(arena.towers[1].id, 99999.0, 1)
	tower._process(TICK)
	_check(tower.fallen and tower._wrecked.visible and not tower._whole.visible and not tower._smoke.emitting, "Turm stürzt nicht ein")
	_check(tower._chunks.any(func(c: Array) -> bool: return c[0].visible), "keine Brocken beim Einsturz")
	_check(arena.hud.big_text == "Der Kern von Team Mond ist offen!" and arena.hud.big_text_left > 0.0, "keine Ansage zum Turm: %s" % arena.hud.big_text)
	for i in 80:
		tower._process(TICK)
		core._process(TICK)
	_check(not tower._chunks.any(func(c: Array) -> bool: return c[0].visible), "Brocken bleiben liegen")
	_check(not core._dome.visible and not core.fallen, "Kuppel bleibt nach dem Turm stehen")
	_check(game._map.structure_nodes[LigaMap.CORE_IDS[0]]._guarded, "falsche Kuppel löst sich auf")
	arena.server_damage(arena.cores[1].id, 99999.0, 1)
	_check(core.fallen and not core._whole.visible, "Kern zerbricht nicht")
	_check(arena.camera._spot.is_finite(), "Kamera fährt nicht zum Kern")
	_check(arena.hud.big_text == "Team Sonne gewinnt!" and _rankings.is_empty(), "Siegmeldung fehlt oder Ergebnis zu früh")
	game._melt(1)
	_check(game._avatars.get_avatar(3).hide_model and not game._avatars.get_avatar(1).hide_model, "Verlierer stehen im Schlussbild")
	game._physics_process(game.OVER_TIME + 0.1)
	_check(_rankings == [[[1, 2], [3, 4]]], "Ergebnis nach dem Schlussbild: %s" % [_rankings])
	await _end(game)


func _test_feed_and_names() -> void:
	var game := _start()
	await _frames(1)
	var arena: MobaArena = game._arena
	arena.server_damage(3, 9999.0, 1)
	arena.server_damage(arena.towers[1].id, 99999.0, 2)
	_check(arena.hud.feed.count() == 2, "Verlauf: %d Zeilen" % arena.hud.feed.count())
	var row: Dictionary = arena.hud.feed._rows[1]
	_check(row["killer"] == "Spieler 1" and row["victim"] == "Spieler 3" and row["own"] and row["killer_team"] == 0 and row["victim_team"] == 1, "Verlauf: %s" % row)
	_check(not arena.hud.feed._rows[0]["own"] and arena.hud.feed._rows[0]["victim_key"] == "turm", "Verlauf Turm: %s" % arena.hud.feed._rows[0])
	for i in 12:
		arena.hud.feed.push(row.duplicate())
	_check(arena.hud.feed.count() == arena.hud.feed.MAX_ROWS, "Verlauf wächst ohne Grenze")
	for id in range(1, 5):
		_check(not game._avatars.get_avatar(id).character.get_node("Model/NameTag").visible, "Name von %d steht doppelt über der Figur" % id)
	# Eigener Schaden rot und groß, fremder klein
	arena.floaters.clear()
	arena.server_damage(1, 200.0, 4)
	arena.server_damage(2, 200.0, 4)
	_check(arena.floaters.size() == 2 and arena.floaters[0]["size"] > arena.floaters[1]["size"], "Schadenszahlen: %s" % [arena.floaters])
	await _end(game)


## Ausrüstung: mit Teamfarbe Umhang und Schulterstücke, ohne nur die Waffe (Mongo-Taktik, Piratenschiffe). Wechsel räumt auf.
func _test_gear() -> void:
	var figure: Node3D = preload("res://core/character/character.tscn").instantiate()
	add_child(figure)
	for def in Champions.all():
		for team_color: Color in [Color.TRANSPARENT, Color.GOLD]:
			MobaGear.attach(figure, def.id, team_color)
			var found := 0
			for path in MobaGear.PARTS:
				found += figure.get_node(path).get_children().filter(func(n: Node) -> bool: return n.name.begins_with(MobaGear.GEAR_NAME)).size()
			_check(found == (2 if team_color.a > 0.0 else 1), "%s: %d Teile" % [def.id, found])
	figure.queue_free()
	await _frames(1)


# --- Führung ---------------------------------------------------------------------------------------------------------

func _test_guide() -> void:
	GameHelp.forget_all()
	var game := _start()
	await _frames(1)
	var arena: MobaArena = game._arena
	var guide: Guide = game._guide
	_check(guide != null, "keine Führung für den Spieler")
	_place(game, 1, Vector3(-21, 0, 0))
	_place(game, 3, Vector3(20, 0, 8))
	_place(game, 4, Vector3(21, 0, 8))
	guide.update()
	_check(guide.current() == Guide.WALK and game._help.is_pointing() and guide._ring != null, "1. Schritt ist nicht „laufen“")
	_check(not game._pathing.is_solid_at(guide._spot), "Laufziel liegt im Hindernis")
	_place(game, 1, Vector3(-16, 0, 2.5))
	guide.update()
	guide.update()
	_check(guide.current() == Guide.FIGHT and guide._ring == null, "2. Schritt ist nicht „angreifen“")
	_check(not game._help.is_pointing() and game._help.step_text() != "", "ohne Gegner in der Nähe fehlt der Weg dorthin")
	_place(game, 3, Vector3(-11, 0, 2.5))
	guide.update()
	_check(game._help.is_pointing() and game._help.step_text() == "", "kein Pfeil auf den Gegner")
	arena._server_attack(1, 3)
	_tick(game, 1.0)
	arena._server_attack(1, 3)
	guide.update()
	_check(guide.current() == Guide.CAST, "3. Schritt ist nicht „Fähigkeit“, sondern %s" % guide.current())
	_check(game._help.is_pointing(), "kein Pfeil auf die Fähigkeit")
	arena._server_cast(1, 0, Vector3(-11, 0, 2.5))
	arena._server_cast(1, 1, Vector3(-11, 0, 2.5))
	guide.update()
	_check(guide.current() == Guide.TOWER and not game._help.is_pointing(), "4. Schritt ist nicht „Turm“")
	_check(game._help.has_marker(game._map.structure_nodes[LigaMap.TOWER_IDS[1]]), "Turm ohne Wegweiser")
	arena.server_damage(arena.towers[1].id, 99999.0, 2)
	guide.update()
	_check(game._help.has_marker(game._map.structure_nodes[LigaMap.CORE_IDS[1]]) and game._help.marker_count() == 1, "Wegweiser geht nicht zum Kern")
	_place(game, 1, Vector3(20, 0, 2))
	_tick(game, 1.0)
	arena._server_attack(1, arena.cores[1].id)
	guide.update()
	_check(guide.current() == "" and game._help.marker_count() == 0, "Führung hört nicht auf")
	await _end(game)


## In der nächsten Runde ist nichts mehr davon zu sehen, die Erklärungen im Moment kommen weiter.
func _test_guide_only_for_newcomers() -> void:
	var game := _start()
	await _frames(1)
	var guide: Guide = game._guide
	guide.update()
	_check(guide.current() == "" and not game._help.is_pointing() and game._help.marker_count() == 0 and game._help.step_text() == "", "Führung kommt noch einmal")
	game._arena._rpc_attack_done(LigaMap.TOWER_IDS[1], 1)
	guide.update()
	_check(game._help.was_explained("turm"), "Turm schießt auf einen selbst ohne Erklärung")
	await _end(game)
