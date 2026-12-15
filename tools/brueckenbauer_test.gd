extends Node
## Test des Minispiels „Brückenbauer“ ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/brueckenbauer_test.tscn
## Endet mit 0 (alles gut) oder 1. Der Weg über das echte Netz: tools/brueckenbauer_lauf.sh AUSGABEORDNER [PORT [BOTS]]
## Geprüft: Anmeldung, Kosten und Bauschritte, Statik (Pfeiler, Streben, Felder, Löcher, Angesägtes),
## die Bauweisen der Bots, Raster und Mausfeld, Bauen mit Holzgrenze, Sägen (Grenzen, Sperre kurz
## vor Schluss), Reparieren, eine ganze Partie bis zur Rangliste, Termiten, Verlassen, Zeitablauf,
## der Bot und 12 Spieler. Dazu die Bauteile (Brett, Balken, Strebe, Pfeiler) mit Preis, Tausch und
## Reparatur, Abreißen per Bauteil, Färbung schon beim Bau, Geisterbild, Holzstücke mit Kostenvorschau,
## Auswahl per Mausrad und Karte, Vorhersage und die kurze Hinweiszeile. Außerdem, dass die Bauteile
## sichtbar zusammenhängen (bis an die Rasterlinien, Fachwerk bis unter die Fahrbahn, Knotenbleche,
## Anschluss an Widerlager und Fels).

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/brueckenbauer/brueckenbauer.tscn")
const Game := preload("res://minigames/brueckenbauer/brueckenbauer.gd")
const Rules := preload("res://minigames/brueckenbauer/bruecken_rules.gd")
const Look := preload("res://minigames/brueckenbauer/bruecken_look.gd")

const PLANK := Rules.Part.PLANK
const BEAM := Rules.Part.BEAM

var _failed := 0
var _checks := 0
var _done: Array[String] = []
var _ranking: Array = []
var _finished_count := 0


func _ready() -> void:
	# Host ohne Netzwerk: Spieler 1 ist man selbst.
	NetworkManager.mode = NetworkManager.Mode.HOST
	get_window().size = Vector2i(1280, 720)
	for id in range(1, 13):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 10000.0
	await _frames(2)
	_test_info()
	_test_costs()
	_test_statics()
	_test_plans()
	_test_geometry()
	_test_joints()
	_test_tools()
	await _test_build()
	await _test_tool_game()
	await _test_saw()
	await _test_full_game()
	await _test_termites()
	await _test_leaving()
	await _test_timeout()
	await _test_bot()
	await _test_twelve()
	_check(_done.size() == 16, "nicht bis zum Ende gekommen: %s" % [_done])
	print("brueckenbauer_test: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _physics(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _start(count: int, mutation := "") -> Game:
	_ranking = []
	_finished_count = 0
	var game: Game = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	game.info = MinigameRegistry.get_info("brueckenbauer")
	game.mutation = mutation
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void:
		_ranking = ranking
		_finished_count += 1)
	game.setup(game.players, [])
	game.start()
	return game


func _stop(game: Game) -> void:
	game.queue_free()
	await _frames(2)


## Baut einen Plan auf der Brücke von id über den Server (wie Klicks).
func _build_plan(game: Game, id: int, plan: Array) -> void:
	for step: Array in plan:
		for i in 2:
			if Rules.part_at(game._grids[id], step[0], step[1]) != step[2]:
				game._server_build(id, step[0], step[1])


func _place_of(id: int) -> int:
	for i in _ranking.size():
		if _ranking[i].has(id):
			return i
	return -1


# --- Regeln --------------------------------------------------------------------------

func _test_info() -> void:
	var info := MinigameRegistry.get_info("brueckenbauer")
	_check(info != null, "nicht angemeldet")
	if info:
		_check(info.supports_solo and not info.supports_teams, "nur solo")
		_check(info.min_players == 2 and info.max_players == 12, "2 bis 12 Spieler")
		_check(info.get_preview() != null, "Menübild fehlt (assets/modi/brueckenbauer.webp)")
		_check(info.description.length() < 200, "Beschreibung zu lang")
		_check(info.get_mutation("termiten") != null, "Mutation Termiten fehlt")
		_check(info.max_duration > Rules.BUILD_TIME + Game.DRIVE_TIME + Game.END_DELAY + 5.0, "Zeitlimit zu knapp")
		_check(info.record == MinigameInfo.Record.HIGHEST and info.record_max == Rules.start_wood(true), "Rekord: Holz übrig")
	_done.append("info")


func _test_costs() -> void:
	var grid := Rules.empty_grid()
	_check(Rules.build_step(grid, 0, 0) == [PLANK, 1], "leere Fahrbahn: Brett für 1")
	_check(Rules.build_step(grid, 1, 0) == [BEAM, 2], "unten: Balken für 2")
	Rules.set_cell(grid, 0, 0, PLANK, false)
	_check(Rules.build_step(grid, 0, 0) == [BEAM, 1], "Brett zum Balken für 1")
	Rules.set_cell(grid, 0, 0, BEAM, false)
	_check(Rules.build_step(grid, 0, 0).is_empty(), "Balken lässt sich nicht weiter ausbauen")
	_check(Rules.refund(grid, 0, 0) == 2, "Balken gibt 2 zurück")
	Rules.set_cell(grid, 0, 0, BEAM, true)
	_check(Rules.is_sawn(grid, 0, 0) and Rules.part_at(grid, 0, 0) == BEAM, "angesägt gemerkt")
	_check(Rules.build_step(grid, 0, 0) == [BEAM, Rules.REPAIR_COST], "Angesägtes reparieren")
	_check(Rules.refund(grid, 0, 0) == 0, "Angesägtes gibt nichts zurück")
	_check(not Rules.valid_cell(Rules.ROWS, 0) and not Rules.valid_cell(0, Rules.COLS) and not Rules.valid_cell(-1, 0), "Rand")
	_check(Rules.build_step(grid, 0, Rules.COLS).is_empty(), "außerhalb nichts")
	Rules.set_cell(grid, 1, 1, Rules.Part.EMPTY, true)
	_check(not Rules.is_sawn(grid, 1, 1), "leeres Feld ist nie angesägt")
	_done.append("costs")


func _test_statics() -> void:
	var grid := Rules.empty_grid()
	var result := Rules.drive(grid)
	_check(result["reached"] == 0 and result["hole"], "ohne Brücke: Loch am Anfang")
	# Nur Bretter: das ganze Feld bricht sofort
	for col in Rules.COLS:
		Rules.set_cell(grid, 0, col, PLANK, false)
	result = Rules.drive(grid)
	_check(result["reached"] == 0 and not result["hole"] and result["collapse"].size() == Rules.COLS, "nur Bretter brechen ein")
	_check(not Rules.holds(Rules.stress_at(grid, 3)), "Bretter allein: rot")
	# Zwei Pfeiler (Spalte 2 und 5): drei kurze Felder halten
	for col in [2, 5]:
		for row in range(1, Rules.ROWS):
			Rules.set_cell(grid, row, col, BEAM, false)
	_check(Rules.is_pillar(grid, 2) and Rules.is_pillar(grid, 5) and not Rules.is_pillar(grid, 3), "Pfeiler erkannt")
	_check(Rules.span_of(grid, 3) == Vector2i(3, 4) and Rules.span_of(grid, 0) == Vector2i(0, 1), "Felder zwischen Stützen")
	_check(Rules.stress_at(grid, 2) == 0.0, "Pfeiler trägt ganz")
	result = Rules.drive(grid)
	_check(Rules.arrived(result), "zwei Pfeiler mit Brettern tragen")
	# Ansägen: das Feld bricht, genau dieses Feld fällt
	Rules.set_cell(grid, 0, 4, PLANK, true)
	result = Rules.drive(grid)
	_check(result["reached"] == 3 and result["collapse"] == [3, 4], "angesägtes Brett: Einsturz bei 3–4 (%s)" % [result])
	Rules.set_cell(grid, 0, 4, PLANK, false)
	# Pfeiler angesägt: zählt nicht mehr, zwei Felder werden eins
	Rules.set_cell(grid, 2, 5, BEAM, true)
	_check(not Rules.is_pillar(grid, 5), "angesägter Pfeiler trägt nicht")
	result = Rules.drive(grid)
	_check(not Rules.arrived(result) and result["reached"] == 3, "angesägter Pfeiler: Einsturz (%s)" % [result])
	Rules.set_cell(grid, 2, 5, BEAM, false)
	# Loch in der Mitte
	Rules.set_cell(grid, 0, 6, Rules.Part.EMPTY, false)
	result = Rules.drive(grid)
	_check(result["reached"] == 6 and result["hole"], "Loch bei 6")
	# Streben: Bretter mit vier Streben halten genau
	var braces := Rules.empty_grid()
	for col in Rules.COLS:
		Rules.set_cell(braces, 0, col, PLANK, false)
	for col in [1, 3, 4]:
		Rules.set_cell(braces, 1, col, BEAM, false)
	_check(not Rules.arrived(Rules.drive(braces)), "drei Streben reichen nicht")
	Rules.set_cell(braces, 1, 6, BEAM, false)
	_check(Rules.is_brace(braces, 6) and Rules.arrived(Rules.drive(braces)), "vier Streben reichen")
	_check(Rules.stress_at(braces, 0) > Rules.WARN, "knapp: gelb")
	# Schwerere Last bricht dieselbe Brücke
	_check(not Rules.arrived(Rules.drive(braces, 1.5)), "Schwerlast")
	# Wertung: weiter schlägt sparsamer, bei gleicher Strecke gewinnt mehr Holz
	_check(Rules.score(Rules.COLS, 0) > Rules.score(Rules.COLS - 1, Rules.WOOD), "Strecke zählt zuerst")
	_check(Rules.score(3, 5) > Rules.score(3, 4), "dann Holz")
	_done.append("statics")


func _test_plans() -> void:
	var plans := Rules.bot_plans()
	_check(plans.size() >= 3, "mehrere Bauweisen")
	for i in plans.size():
		_check(Rules.plan_cost(plans[i]) <= Rules.WOOD, "Bauweise %d zu teuer: %d" % [i, Rules.plan_cost(plans[i])])
		_check(Rules.arrived(Rules.drive(Rules.plan_grid(plans[i]))), "Bauweise %d trägt nicht" % i)
		# Ein angesägtes Fahrbahnteil bringt jede Bauweise zum Einsturz (Sabotage wirkt)
		var grid := Rules.plan_grid(plans[i])
		Rules.set_cell(grid, 0, 0, Rules.part_at(grid, 0, 0), true)
		_check(not Rules.arrived(Rules.drive(grid)), "Bauweise %d übersteht eine Säge" % i)
	# Alles aus Balken mit Streben geht nicht mit dem Holz
	var all := 0
	for col in Rules.COLS:
		all += Rules.cost(BEAM) * 2
	_check(all > Rules.WOOD, "Holz begrenzt")
	_done.append("plans")


func _test_geometry() -> void:
	for row in Rules.ROWS:
		for col in Rules.COLS:
			var center := Rules.cell_center(row, col)
			_check(Rules.cell_at(center.x, center.y) == Vector2i(col, row), "Feld %d/%d" % [row, col])
	_check(Rules.cell_at(-0.1, -0.5) == Vector2i(-1, -1), "links neben der Schlucht")
	_check(Rules.cell_at(1.0, 0.1) == Vector2i(-1, -1), "über der Fahrbahn")
	_check(Rules.cell_at(1.0, -Rules.ROWS * Rules.CELL_H - 0.1) == Vector2i(-1, -1), "unter dem Grund")
	for count in range(2, 13):
		_check(absf(Rules.lane_z(0, count) + Rules.lane_z(count - 1, count)) < 0.01, "Brücken mittig (%d)" % count)
		_check(Rules.lane_z(1, count) - Rules.lane_z(0, count) >= Rules.ROAD_WIDTH + 1.0, "Brücken zu eng")
	_done.append("geometry")


## Bauteile hängen sichtbar zusammen: Holz reicht bis an die Rasterlinien bzw. in die Nachbarn,
## das Fachwerk unter der Fahrbahn reicht bis in die Bretter, jedes Teil hat Bleche, die beim
## Färben Metall bleiben, und am Ufer reicht das Metall bis aufs Widerlager bzw. an den Fels.
func _test_joints() -> void:
	var look := Look.new()
	var top := Rules.cell_center(0, 0).y + Rules.CELL_H / 2.0 # Oberkante Fahrbahn
	for col in Rules.COLS:
		for part: int in [PLANK, BEAM]:
			var deck := look.make_piece(0, col, part, false)
			var wood := _piece_box(deck, false)
			_check(wood.position.x <= col * Rules.CELL + 0.001 and wood.end.x >= (col + 1) * Rules.CELL - 0.001,
					"Fahrbahn %d reicht bis an beide Nachbarn" % col)
			var metal := _piece_box(deck, true)
			_check(metal.size.x > 0.0, "Fahrbahn %d hat Laschen" % col)
			if col == 0:
				_check(metal.position.x < -0.3, "Lasche links bis aufs Widerlager (%.2f)" % metal.position.x)
			if col == Rules.COLS - 1:
				_check(metal.end.x > Rules.COLS * Rules.CELL + 0.3, "Lasche rechts bis aufs Widerlager")
			deck.free()
	var plank_bottom := top - 0.2
	for col in Rules.COLS:
		var below: Array[AABB] = []
		for row in range(1, Rules.ROWS):
			var piece := look.make_piece(row, col, BEAM, false)
			var wood := _piece_box(piece, false)
			_check(wood.position.x < col * Rules.CELL and wood.end.x > (col + 1) * Rules.CELL,
					"Fachwerk %d/%d: Pfosten auf den Rasterlinien" % [row, col])
			_check(_piece_box(piece, true).size.x > 0.0, "Fachwerk %d/%d hat Knotenbleche" % [row, col])
			if row == 1:
				_check(wood.end.y > plank_bottom, "Strebe %d reicht bis in die Fahrbahn (%.2f)" % [col, wood.end.y])
			if col == 0:
				_check(_piece_box(piece, true).position.x <= 0.0, "Felsanker links")
			below.append(wood)
			# Färben lässt das Metall Metall
			look.tint_piece(piece, 0.5)
			for child in piece.get_children():
				if child.has_meta("metal"):
					_check((child as MeshInstance3D).material_override == look.metal_material, "Bleche bleiben Metall")
			piece.free()
		for i in range(1, below.size()):
			_check(absf(below[i - 1].position.y - below[i].end.y) < 0.001, "Pfeiler %d ohne Lücke" % col)
		_check(absf(below[-1].position.y + Rules.ROWS * Rules.CELL_H) < 0.001, "Pfeiler %d steht auf dem Grund" % col)
	_done.append("joints")


## Umriss der Holz- (metal = false) oder Metallteile eines Bauteils in Brückenkoordinaten
## (ohne die gedrehten Diagonalen, deren Ecken im Knoten verschwinden).
func _piece_box(piece: Node3D, metal: bool) -> AABB:
	var box := AABB()
	var first := true
	for child in piece.get_children():
		var mesh := child as MeshInstance3D
		if mesh == null or mesh.has_meta("metal") != metal or mesh.rotation != Vector3.ZERO:
			continue
		var part := Transform3D(Basis.IDENTITY, piece.position) * mesh.transform * mesh.mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box


func _test_tools() -> void:
	var grid := Rules.empty_grid()
	_check(Rules.tool_cost(Rules.Tool.PLANK) == 1 and Rules.tool_cost(Rules.Tool.DECK_BEAM) == 2, "Fahrbahn kostet 1 bzw. 2")
	_check(Rules.tool_cost(Rules.Tool.BRACE) == 2 and Rules.tool_cost(Rules.Tool.PILLAR) == 2 * (Rules.ROWS - 1), "Strebe 2, Pfeiler 4")
	_check(Rules.TOOLS.size() == 4 and Rules.TOOL_NAMES.size() == 4 and Rules.TOOL_INFO.size() == 4, "vier Bauteile mit Namen")
	# Jedes Bauteil setzt sich in seine Reihe, egal wo in der Spalte die Maus ist
	for row in Rules.ROWS:
		_check(Rules.place_steps(grid, Rules.Tool.PLANK, row, 3) == [[0, 3, PLANK, 1]], "Brett geht auf die Fahrbahn (Reihe %d)" % row)
		_check(Rules.place_steps(grid, Rules.Tool.BRACE, row, 3) == [[1, 3, BEAM, 2]], "Strebe unter die Fahrbahn (Reihe %d)" % row)
	var pillar := Rules.place_steps(grid, Rules.Tool.PILLAR, 0, 4)
	_check(pillar.size() == Rules.ROWS - 1 and Rules.steps_cost(pillar) == 4, "Pfeiler: alle Reihen darunter für 4")
	_check(Rules.is_pillar(Rules.apply_steps(grid, pillar), 4), "Pfeiler steht bis zum Grund")
	_check(Rules.place_steps(grid, 99, 0, 0).is_empty() and Rules.place_steps(grid, Rules.Tool.PLANK, 0, Rules.COLS).is_empty(), "ungültig")
	# Tauschen: Brett -> Balken kostet 1, Balken -> Brett gibt 1 zurück, Gleiches nichts
	Rules.set_cell(grid, 0, 0, PLANK, false)
	_check(Rules.place_steps(grid, Rules.Tool.DECK_BEAM, 0, 0) == [[0, 0, BEAM, 1]], "Brett zum Balken für 1")
	_check(Rules.place_steps(grid, Rules.Tool.PLANK, 0, 0).is_empty(), "Brett auf Brett: nichts")
	Rules.set_cell(grid, 0, 0, BEAM, false)
	_check(Rules.place_steps(grid, Rules.Tool.PLANK, 0, 0) == [[0, 0, PLANK, -1]], "Balken zum Brett gibt 1 zurück")
	# Aus einer Strebe wird mit dem Pfeiler ein Pfeiler für 2
	Rules.set_cell(grid, 1, 1, BEAM, false)
	_check(Rules.steps_cost(Rules.place_steps(grid, Rules.Tool.PILLAR, 2, 1)) == 2, "Strebe zum Pfeiler für 2")
	# Angesägtes unter der Maus wird repariert, mit jedem Bauteil
	Rules.set_cell(grid, 0, 2, PLANK, true)
	for tool: int in Rules.TOOLS:
		_check(Rules.place_steps(grid, tool, 0, 2) == [[0, 2, PLANK, Rules.REPAIR_COST]], "Reparieren mit Bauteil %d" % tool)
	Rules.set_cell(grid, 1, 5, BEAM, true)
	var fix := Rules.place_steps(grid, Rules.Tool.PILLAR, 0, 5)
	_check(fix.size() == 2 and Rules.steps_cost(fix) == Rules.REPAIR_COST + 2, "Pfeiler über angesägter Strebe: reparieren und ergänzen")
	# Abreißen trifft, was das Bauteil belegt
	_check(Rules.take_cells(grid, Rules.Tool.PILLAR, 1) == [[1, 1]], "Abreißen: nur Belegtes")
	_check(Rules.take_cells(grid, Rules.Tool.PLANK, 0) == [[0, 0]], "Abreißen: Fahrbahn auch als Balken")
	_check(Rules.take_cells(grid, Rules.Tool.BRACE, 7).is_empty(), "Abreißen: leer")
	# Färbung: Pfeiler grün (0), Balken unten ohne Wirkung naturfarben (-1), Fahrbahn nach Feld
	var plan := Rules.plan_grid(Rules.bot_plans()[0])
	_check(Rules.piece_stress(plan, 1, 2) == 0.0 and Rules.piece_stress(plan, 2, 5) == 0.0, "Pfeiler ohne Last")
	_check(Rules.holds(Rules.piece_stress(plan, 0, 0)), "Fahrbahn hält")
	var lone := Rules.empty_grid()
	Rules.set_cell(lone, 2, 3, BEAM, false)
	_check(Rules.piece_stress(lone, 2, 3) < 0.0, "Balken unten allein trägt nichts")
	# Vorhersage
	_check(Rules.forecast(Rules.empty_grid())[1] == 2, "ohne Brücke rot")
	_check(Rules.forecast(plan)[1] < 2 and Rules.forecast(plan)[0].contains("kommt"), "Bauweise kommt an")
	var planks := Rules.empty_grid()
	for col in Rules.COLS:
		Rules.set_cell(planks, 0, col, PLANK, false)
	_check(Rules.forecast(planks)[1] == 2 and Rules.forecast(planks)[0].contains("Feld 1"), "nur Bretter: bricht (%s)" % [Rules.forecast(planks)])
	Rules.set_cell(plan, 0, 6, Rules.Part.EMPTY, false)
	_check(Rules.forecast(plan)[0].contains("Loch") and Rules.forecast(plan)[0].contains("7"), "Loch bei Feld 7")
	_done.append("tools")


# --- Partie --------------------------------------------------------------------------

func _test_build() -> void:
	var game := _start(3)
	await _physics(2)
	_check(game._phase == Game.Phase.BUILD, "Bauzeit läuft")
	_check(game._characters.size() == 3 and game._trucks.size() == 3, "Figuren und Laster")
	game._server_build(2, 0, 0)
	_check(Rules.part_at(game._grids[2], 0, 0) == PLANK and game._wood[2] == Rules.WOOD - 1, "Brett gebaut")
	await _physics(1)
	_check(game._pieces[2].size() == 1, "Brett zu sehen")
	game._server_build(2, 0, 0)
	_check(Rules.part_at(game._grids[2], 0, 0) == BEAM and game._wood[2] == Rules.WOOD - 2, "zum Balken")
	game._server_remove(2, 0, 0)
	_check(Rules.part_at(game._grids[2], 0, 0) == Rules.Part.EMPTY and game._wood[2] == Rules.WOOD, "abgerissen, Holz zurück")
	game._server_build(2, 5, 5)
	game._server_build(2, 0, Rules.COLS)
	_check(game._wood[2] == Rules.WOOD, "außerhalb nicht gebaut")
	# Holz geht aus: 10 Balken unten kosten 20, der 11. geht nicht
	for col in Rules.COLS:
		game._server_build(2, 1, col)
	game._server_build(2, 2, 0)
	game._server_build(2, 2, 1)
	game._server_build(2, 2, 2)
	_check(game._wood[2] == 0, "Holz aufgebraucht (%d)" % game._wood[2])
	_check(Rules.part_at(game._grids[2], 2, 2) == Rules.Part.EMPTY, "ohne Holz kein Bau")
	_check(Rules.is_pillar(game._grids[2], 0) and Rules.is_pillar(game._grids[2], 1), "Pfeiler gebaut")
	await _physics(1)
	var piece: Node3D = game._pieces[2][Rules.index(1, 4)]
	_check(piece != null and piece.get_child_count() > 0, "Strebe zu sehen")
	# Gezeigte Brücke und Mausfeld
	_check(game._view == 0, "man sieht zuerst die eigene Brücke")
	await _physics(3)
	var z := Rules.lane_z(0, 3)
	var center := Rules.cell_center(1, 3)
	var screen := game._camera.unproject_position(Vector3(center.x, center.y, z + Rules.ROAD_WIDTH / 2.0))
	_check(game._cell_from_screen(screen, z) == Vector2i(3, 1), "Mausfeld (%s)" % game._cell_from_screen(screen, z))
	center = Rules.cell_center(0, Rules.COLS - 1)
	screen = game._camera.unproject_position(Vector3(center.x, center.y, z + Rules.ROAD_WIDTH / 2.0))
	_check(game._cell_from_screen(screen, z) == Vector2i(Rules.COLS - 1, 0), "Mausfeld am rechten Rand")
	for corner in [Vector3(0, 0.5, z), Vector3(Rules.COLS * Rules.CELL, -Rules.ROWS * Rules.CELL_H, z)]:
		var pos := game._camera.unproject_position(corner)
		_check(Rect2(0, 0, 1280, 720).has_point(pos) and not game._camera.is_position_behind(corner),
				"Brücke nicht ganz im Bild: %s" % pos)
	# Nach Abgabe: nichts mehr bauen
	game._time_left = 0.0
	await _physics(2)
	_check(game._phase == Game.Phase.DRIVE, "Fahrt beginnt")
	game._server_build(3, 0, 0)
	_check(Rules.part_at(game._grids[3], 0, 0) == Rules.Part.EMPTY, "nach der Bauzeit kein Bau")
	await _stop(game)
	_done.append("build")


## Bauen mit Bauteilen wie ein Spieler: Auswahl, Klick, Vorschau, Anzeigen.
func _test_tool_game() -> void:
	var game := _start(3)
	game._help.clear()
	await _physics(3)
	_check(game._tool == Rules.Tool.PLANK and game._tool_bar.selected == Rules.Tool.PLANK, "zuerst das Brett")
	_check(game._tool_bar.visible and game._wood_bar.visible and game._forecast_label.visible, "Bauteile, Holz und Vorhersage zu sehen")
	# Mausrad und Karte wählen
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	game._unhandled_input(wheel)
	_check(game._tool == Rules.Tool.DECK_BEAM, "Mausrad runter: nächstes Bauteil")
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	game._unhandled_input(wheel)
	game._unhandled_input(wheel)
	_check(game._tool == Rules.Tool.PILLAR, "Mausrad hoch: rundherum")
	game._tool_bar.picked.emit(Rules.Tool.BRACE)
	_check(game._tool == Rules.Tool.BRACE and game._tool_bar.selected == Rules.Tool.BRACE, "Karte anklicken wählt")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = game._tool_bar.card_rect(3).get_center()
	game._tool_bar._gui_input(click)
	_check(game._tool == Rules.Tool.PILLAR, "Klick auf die Pfeiler-Karte")
	# Karten passen ins Bild, über die Hinweiszeile, und verdecken die Brücke nicht
	var bar := game._tool_bar.get_global_rect()
	_check(Rect2(0, 0, 1280, 720).encloses(bar), "Bauteile passen nicht ins Bild: %s" % bar)
	_check(bar.end.y <= game._view_label.get_global_rect().position.y + 1.0, "Bauteile über der Hinweiszeile")
	var z := Rules.lane_z(0, 3)
	var bottom := game._camera.unproject_position(Vector3(0.0, -Rules.ROWS * Rules.CELL_H, z + Rules.ROAD_WIDTH / 2.0))
	_check(bottom.y < bar.position.y, "Brücke endet über den Bauteilen (%s / %s)" % [bottom, bar])
	_check(Rect2(0, 0, 1280, 720).encloses(game._wood_bar.get_global_rect()), "Holzanzeige im Bild")
	# Pfeiler über den Server setzen: beide Balken auf einmal, 4 Holz
	game._server_place(1, Rules.Tool.PILLAR, 0, 3)
	_check(Rules.is_pillar(game._grids[1], 3) and game._wood[1] == Rules.WOOD - 4, "Pfeiler gesetzt (%d Holz)" % game._wood[1])
	game._server_place(1, Rules.Tool.PILLAR, 0, 3)
	_check(game._wood[1] == Rules.WOOD - 4, "doppelt setzen kostet nichts")
	game._server_place(1, Rules.Tool.PLANK, 2, 3)
	_check(Rules.part_at(game._grids[1], 0, 3) == PLANK and game._wood[1] == Rules.WOOD - 5, "Brett aus jeder Reihe der Spalte")
	game._server_place(1, 42, 0, 0)
	_check(game._wood[1] == Rules.WOOD - 5, "unbekanntes Bauteil")
	# Zu wenig Holz: alles oder nichts
	game._wood[1] = 3
	game._server_place(1, Rules.Tool.PILLAR, 0, 6)
	_check(Rules.part_at(game._grids[1], 1, 6) == Rules.Part.EMPTY and game._wood[1] == 3, "Pfeiler ohne genug Holz: gar nichts")
	game._wood[1] = Rules.WOOD - 5
	# Abreißen mit dem Pfeiler nimmt den ganzen Pfeiler, Holz zurück
	game._server_take(1, Rules.Tool.PILLAR, 3)
	_check(not Rules.is_pillar(game._grids[1], 3) and Rules.part_at(game._grids[1], 0, 3) == PLANK and game._wood[1] == Rules.WOOD - 1,
			"Pfeiler abgerissen, Brett bleibt")
	game._server_take(2, Rules.Tool.PLANK, 3)
	_check(Rules.part_at(game._grids[1], 0, 3) == PLANK, "fremde Brücke nicht abreißen")
	# Über die echten RPC-Namen (Host ruft direkt auf)
	game.rpc_server(&"_rpc_place", Rules.Tool.BRACE, 1, 4)
	_check(Rules.is_brace(game._grids[1], 4), "RPC setzt Strebe")
	game.rpc_server(&"_rpc_take", Rules.Tool.BRACE, 4)
	_check(Rules.part_at(game._grids[1], 1, 4) == Rules.Part.EMPTY, "RPC reißt ab")
	await _physics(1)
	# Färbung schon beim Bau: nur Bretter -> rot, Pfeiler grün; Loch rot markiert
	for col in Rules.COLS:
		game._server_place(1, Rules.Tool.PLANK, 0, col)
	await _physics(1)
	var deck: MeshInstance3D = game._pieces[1][Rules.index(0, 0)].get_child(0)
	_check(deck.material_override == game._look.wood_bad, "Bretter allein: rot beim Bau")
	game._server_place(1, Rules.Tool.PILLAR, 0, 2)
	game._server_place(1, Rules.Tool.PILLAR, 0, 5)
	await _physics(1)
	deck = game._pieces[1][Rules.index(0, 0)].get_child(0)
	var post: MeshInstance3D = game._pieces[1][Rules.index(2, 2)].get_child(0)
	_check(deck.material_override == game._look.wood_warn and post.material_override == game._look.wood_good, "zwei Pfeiler: Fahrbahn gelb (knapp), Pfeiler grün")
	game._server_place(1, Rules.Tool.DECK_BEAM, 0, 0)
	game._server_place(1, Rules.Tool.DECK_BEAM, 0, 1)
	await _physics(1)
	deck = game._pieces[1][Rules.index(0, 0)].get_child(0)
	_check(deck.material_override == game._look.wood_good, "mit Balken als Fahrbahn: grün")
	_check(game._forecast_label.text.contains("kommt"), "Vorhersage: kommt an (%s)" % game._forecast_label.text)
	game._server_take(1, Rules.Tool.PLANK, 6)
	await _physics(2)
	_check(game._look.hole_marks[6].visible and not game._look.hole_marks[5].visible, "Loch rot markiert")
	_check(game._forecast_label.text.contains("Loch"), "Vorhersage: Loch (%s)" % game._forecast_label.text)
	# Maus über Spalte 6 mit dem Brett: Geisterbild, Kosten blinken in der Holzanzeige, Text am Zeiger
	game._select_tool(Rules.Tool.PLANK)
	var center := Rules.cell_center(2, 6)
	var screen := game._camera.unproject_position(Vector3(center.x, center.y, z + Rules.ROAD_WIDTH / 2.0))
	Input.warp_mouse(screen)
	get_viewport().warp_mouse(screen)
	await _physics(2)
	if game._hover.x == 6:
		_check(game._preview == [[0, 6, PLANK, 1]], "Vorschau: Brett (%s)" % [game._preview])
		_check(game._look.ghost_node.get_child_count() == 1, "Geisterbild zu sehen")
		_check(game._wood_bar.preview == 1 and game._wood_bar.spend_count() == 1, "Holzanzeige zeigt die Kosten")
		_check(game._cursor_label.visible and game._cursor_label.text.contains("1 Holz"), "Zeiger: %s" % game._cursor_label.text)
		game._wood[1] = 0
		await _physics(2)
		_check(game._wood_bar.missing_count() == 1 and game._cursor_label.text.contains("zu wenig"), "zu wenig Holz gezeigt")
		var ghost: MeshInstance3D = game._look.ghost_node.get_child(game._look.ghost_node.get_child_count() - 1).get_child(0)
		_check(ghost.material_override == game._look.ghost_poor, "Geisterbild grau ohne Holz")
		game._wood[1] = 10
	else:
		print("Hinweis: Maus lässt sich ohne Fenster nicht setzen, Vorschau über _hover geprüft")
		game._hover = Vector2i(6, 2)
	# Vorschau ohne Maus: direkt gesetztes Feld
	game._preview = Rules.place_steps(game._grids[1], Rules.Tool.PLANK, 2, 6)
	game._show_ghost(z, 1)
	_check(game._look.ghost_node.get_child_count() >= 1, "Geisterbild (direkt)")
	# Kurze Hinweiszeile, Karten bleiben bei fremden Brücken weg
	_check(game._hint_label.text.length() <= 90, "Hinweiszeile zu lang: %s" % game._hint_label.text)
	game._view = 1
	await _physics(2)
	_check(not game._tool_bar.visible and game._wood_bar.visible, "bei fremden Brücken keine Bauteile")
	_check(game._hint_label.text.contains("ansägen"), "Hinweis zum Ansägen")
	game._time_left = 0.0
	await _physics(3)
	_check(not game._tool_bar.visible and not game._wood_bar.visible and game._look.ghost_node.get_child_count() == 0 \
			or game._look.ghost_node.get_children().all(func(n: Node) -> bool: return n.is_queued_for_deletion()), "Fahrt: Bauanzeigen weg")
	deck = game._pieces[1][Rules.index(0, 0)].get_child(0)
	_check(deck.material_override == game._look.wood_ok, "in der Fahrt naturfarben")
	await _stop(game)
	_done.append("tool_game")


func _test_saw() -> void:
	var game := _start(3)
	_build_plan(game, 1, Rules.bot_plans()[0])
	_build_plan(game, 3, Rules.bot_plans()[0])
	var wood: int = game._wood[1]
	game._server_saw(2, 1, 0, 0)
	_check(Rules.is_sawn(game._grids[1], 0, 0) and game._saws[2] == Rules.SAWS - 1, "gesägt")
	game._server_saw(2, 1, 0, 0)
	_check(game._saws[2] == Rules.SAWS - 1, "dasselbe Teil nicht zweimal")
	game._server_saw(2, 2, 0, 0)
	game._server_saw(1, 1, 0, 1)
	_check(game._saws[1] == Rules.SAWS and game._saws[2] == Rules.SAWS - 1, "eigene Brücke nicht ansägen")
	game._server_saw(2, 1, 0, 7)
	game._server_saw(2, 1, 0, 6)
	game._server_saw(2, 1, 0, 5)
	_check(game._saws[2] == 0 and not Rules.is_sawn(game._grids[1], 0, 5), "nur drei Sägen")
	game._server_saw(2, 1, 1, 6) # leeres Feld
	_check(game._saws[2] == 0, "leeres Feld")
	await _physics(1)
	var tinted: MeshInstance3D = game._pieces[1][Rules.index(0, 0)].get_child(0)
	_check(tinted.material_override == game._look.wood_bad, "Angesägtes ist rot")
	# Reparieren kostet 1 Holz
	game._server_build(1, 0, 0)
	_check(not Rules.is_sawn(game._grids[1], 0, 0) and game._wood[1] == wood - Rules.REPAIR_COST, "repariert")
	# Kurz vor Schluss ist Sägen gesperrt, Reparieren nicht
	game._time_left = Rules.SAW_LOCK - 1.0
	game._server_saw(3, 1, 0, 3)
	_check(not Rules.is_sawn(game._grids[1], 0, 3), "Sägen kurz vor Schluss gesperrt")
	game._server_build(1, 0, 6)
	_check(not Rules.is_sawn(game._grids[1], 0, 6), "Reparieren kurz vor Schluss geht")
	await _stop(game)
	_done.append("saw")


func _test_full_game() -> void:
	var game := _start(4)
	var plans := Rules.bot_plans()
	_build_plan(game, 1, plans[0]) # 16 Holz, kommt an, 4 übrig
	_build_plan(game, 2, plans[2]) # 20 Holz, kommt an, 0 übrig
	_build_plan(game, 3, plans[1]) # wird angesägt und bricht ein
	game._server_saw(4, 3, 0, 2)
	_build_plan(game, 4, plans[0])
	game._server_remove(4, 0, 3) # Spieler 4 lässt ein Loch bei 3
	game._time_left = 0.0
	await _physics(2)
	_check(game._phase == Game.Phase.DRIVE and game._results.size() == 4, "alle gewertet")
	_check(Rules.arrived(game._results[1]) and Rules.arrived(game._results[2]), "zwei kommen an")
	_check(game._results[3]["reached"] == 0 and not game._results[3]["hole"], "Spieler 3: Einsturz")
	_check(game._results[4]["reached"] == 3 and game._results[4]["hole"], "Spieler 4: Loch")
	_check(game._characters[1].get_parent() == game._trucks[1][1], "Figur sitzt im Laster")
	game._drive_time = Game.DRIVE_TIME - 0.45
	await _physics(3)
	_check(game._phase == Game.Phase.OVER and game._result_label.text.contains("Spieler 3"), "Ergebnis zu sehen")
	_check(game._trucks[3][0].position.y < -1.0, "Laster 3 liegt im Fluss")
	_check(game._trucks[1][0].position.x > Rules.COLS * Rules.CELL, "Laster 1 ist drüben")
	_check(game._characters[1].anim == "cheer", "Fahrer jubelt")
	_check(_finished_count == 0, "zu früh beendet")
	game._drive_time = Game.DRIVE_TIME + Game.END_DELAY
	await _physics(2)
	_check(_finished_count == 1, "Partie nicht beendet")
	_check(_ranking == [[1], [2], [4], [3]], "Rangliste: %s" % [_ranking])
	_check(game._record_entries.size() == 2, "Rekordwerte nur für Angekommene")
	await _physics(3)
	_check(_finished_count == 1, "doppelt beendet")
	await _stop(game)
	_done.append("full_game")


func _test_termites() -> void:
	var game := _start(3, "termiten")
	for id in range(1, 4):
		_build_plan(game, id, Rules.bot_plans()[0])
	game._termite_timer = 0.01
	await _physics(3)
	for id in range(1, 4):
		var sawn := Rules.pieces(game._grids[id]).filter(func(c: Array) -> bool:
			return Rules.is_sawn(game._grids[id], c[0], c[1]))
		_check(sawn.size() == 1, "Termiten: Brücke %d hat %d angenagte Teile" % [id, sawn.size()])
	_check(game._saws[1] == Rules.SAWS, "Termiten verbrauchen keine Sägen")
	_check(Rules.start_wood(true) > Rules.WOOD and game._wood[1] == Rules.start_wood(true) - Rules.plan_cost(Rules.bot_plans()[0]),
			"mit Termiten mehr Holz")
	# Ohne Mutation keine Termiten
	await _stop(game)
	game = _start(2)
	_build_plan(game, 1, Rules.bot_plans()[0])
	game._termite_timer = 0.01
	await _physics(3)
	_check(Rules.pieces(game._grids[1], true).size() == Rules.pieces(game._grids[1]).size(), "ohne Mutation keine Termiten")
	await _stop(game)
	_done.append("termites")


func _test_leaving() -> void:
	var game := _start(3)
	_build_plan(game, 2, Rules.bot_plans()[0])
	game.on_player_left(2)
	game._server_build(2, 1, 0)
	_check(Rules.part_at(game._grids[2], 1, 0) == Rules.Part.EMPTY, "Gegangene bauen nicht")
	game._server_saw(2, 1, 0, 0)
	_check(game._saws[2] == Rules.SAWS, "Gegangene sägen nicht")
	game._time_left = 0.0
	await _physics(2)
	game._drive_time = Game.DRIVE_TIME + Game.END_DELAY
	await _physics(2)
	_check(_finished_count == 1 and _place_of(2) == _ranking.size() - 1 and _ranking[-1] == [2], "Gegangener zuletzt: %s" % [_ranking])
	await _stop(game)
	# Alle weg: sofort Schluss
	game = _start(2)
	game.on_player_left(1)
	game.on_player_left(2)
	_check(_finished_count == 1, "alle weg: Ende")
	await _stop(game)
	_done.append("leaving")


func _test_timeout() -> void:
	var game := _start(3)
	_build_plan(game, 3, Rules.bot_plans()[0])
	game.force_finish()
	_check(_finished_count == 1 and _ranking.size() == 2 and _ranking[0] == [3], "Zeitablauf wertet den Stand: %s" % [_ranking])
	game.force_finish()
	_check(_finished_count == 1, "Zeitablauf doppelt")
	await _stop(game)
	_done.append("timeout")


func _test_bot() -> void:
	for plan in Rules.bot_plans().size():
		var game := _start(2)
		game._bot_plan = Rules.bot_plans()[plan]
		game._time_left = Rules.BUILD_TIME # nicht sägen
		for i in 40:
			game._bot_act()
		_check(Rules.arrived(Rules.drive(game._grids[1])), "Bot baut Bauweise %d nicht fertig" % plan)
		# Angesägtes repariert er zuerst (wenn noch Holz da ist)
		game._server_saw(2, 1, 0, 0)
		var wood: int = game._wood[1]
		game._bot_act()
		_check(Rules.is_sawn(game._grids[1], 0, 0) == (wood < Rules.REPAIR_COST), "Bot repariert nicht (Holz %d)" % wood)
		# Und er sägt bei anderen, wenn er fertig ist und Zeit ist
		_build_plan(game, 2, Rules.bot_plans()[0])
		game._time_left = 30.0
		for i in 60:
			game._bot_act()
		_check(game._saws[1] < Rules.SAWS, "Bot sägt nie")
		await _stop(game)
	_done.append("bot")


func _test_twelve() -> void:
	var game := _start(12)
	await _physics(2)
	var spots: Array[Vector3] = []
	for id in range(1, 13):
		spots.append(game._characters[id].global_position)
	for i in spots.size():
		for j in i:
			_check(spots[i].distance_to(spots[j]) > 2.0, "Figuren %d und %d zu nah" % [i, j])
	for id in range(1, 13):
		_build_plan(game, id, Rules.bot_plans()[id % 3])
	game._time_left = 0.0
	await _physics(2)
	game._drive_time = Game.DRIVE_TIME
	await _physics(2)
	_check(game._result_label.text.split("\n").size() == 12, "12 Zeilen im Ergebnis")
	var rect := game._result_label.get_global_rect()
	_check(Rect2(0, 0, 1280, 720).encloses(rect), "Ergebnis passt nicht ins Bild: %s" % rect)
	game._drive_time = Game.DRIVE_TIME + Game.END_DELAY
	await _physics(2)
	var all: Array = []
	for place: Array in _ranking:
		all.append_array(place)
	all.sort()
	_check(all == range(1, 13), "alle 12 in der Rangliste")
	_check(_ranking[0].size() == 8 and _ranking[1].size() == 4, "die sparsamen Bauweisen gewinnen geteilt: %s" % [_ranking])
	await _stop(game)
	_done.append("twelve")
