extends Node
## Test der gemeinsamen Bausteine in minigames/shared/ (hud_kit, hit_marker, low_poly, crowd, show_stage, finale, fx):
##   godot --headless --path . res://tools/shared_bausteine_test.tscn
## Anzeigen mit 1, 4 und 12 Zeilen, langen Namen und Teams auf 1280×720, Vorrat der Effekte, Schlussbild (finish()
## genau einmal, Zeitlimit, Weggang des Siegers, übers Netz beim Client) und dass auf dem dedizierten Server nichts
## entsteht. Bilder davon macht tools/bausteine_schau.tscn. Endet mit 0 (alles gut) oder 1.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const HitMarker := preload("res://minigames/shared/hit_marker.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Crowd := preload("res://minigames/shared/crowd.gd")
const ShowStage := preload("res://minigames/shared/show_stage.gd")
const Finale := preload("res://minigames/shared/finale.gd")
const Teams := preload("res://core/teams.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const SCREEN := Vector2(1280, 720)
const LONG := "WWWWWWWWWWWWWWWW" # 16 Zeichen, länger darf ein Name nicht sein

var _failed := 0
var _checks := 0
var _game: Minigame
var _results: Array = [] # Ranglisten, mit denen finish() ankam


func _ready() -> void:
	get_window().size = Vector2i(SCREEN) # ohne Bildschirm sonst 1280×1280
	PartyTheme.install() # sonst misst der Test das falsche Aussehen
	get_tree().node_added.connect(PartyTheme.on_node_added)
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.set_process(false)
	GameManager.phase = GameManager.Phase.PLAYING
	await _frames(2)
	_test_draw()
	for count: int in [1, 4, 12]:
		await _test_board(count, 0)
	for teams: int in [2, 3, 4]:
		await _test_board(12, teams)
	await _test_board_moves()
	await _test_heads()
	await _test_small_widgets()
	await _test_hit_marker()
	_test_low_poly()
	await _test_crowd()
	await _test_stage()
	await _test_fx()
	await _test_finale()
	await _test_finale_camera()
	await _test_finale_network()
	await _test_dedicated_server()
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


## Spult einen Knoten um seconds vor, in Schritten wie Bilder.
func _advance(node: Node, seconds: float) -> void:
	var time := 0.0
	while time < seconds:
		node._process(0.05)
		time += 0.05


func _new_game(count: int, teams := 0, parent: Node = self) -> Minigame:
	if is_instance_valid(_game):
		_game.free()
	NetworkManager.players.clear()
	_results.clear()
	_game = Minigame.new()
	_game.name = "Game"
	for i in count:
		NetworkManager.players[i + 1] = { "name": LONG if i % 2 == 0 else "Spieler %d" % i, "color": i, "ready": true, "order": i + 1,
				"cosmetics": {} }
		_game.players.append(i + 1)
		_game.player_names[i + 1] = NetworkManager.players[i + 1]["name"]
	for i in teams:
		_game.teams.append([])
	for i in count if teams > 0 else 0:
		_game.teams[i % teams].append(i + 1)
	GameManager.participants = _game.players
	GameManager.teams = _game.teams
	GameManager.phase = GameManager.Phase.PLAYING
	_time_left(100.0)
	_game.finished.connect(func(ranking: Array) -> void: _results.append(ranking))
	parent.add_child(_game)
	return _game


func _time_left(seconds: float) -> void:
	GameManager._phase_end_msec = Time.get_ticks_msec() + int(seconds * 1000.0)


func _on_screen(control: Control) -> bool:
	return Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).encloses(Rect2(control.global_position, control.size))


# --- Anzeigen --------------------------------------------------------------------------------

func _test_draw() -> void:
	var font := PartyTheme.TitleFont
	for width: float in [40.0, 90.0, 200.0]:
		var short := HudKit.Draw.fit(LONG, font, 20, width)
		_check(font.get_string_size(short, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x <= width and short.ends_with("…"), "fit(%d): „%s“" % [width, short])
	_check(HudKit.Draw.fit("Ida", font, 20, 200.0) == "Ida", "kurzer Name gekürzt")
	_check(HudKit.Draw.time_text(65.2) == "1:06" and HudKit.Draw.time_text(-1.0) == "0:00", "Zeit falsch geschrieben")
	_check(HudKit.Draw.panel() == HudKit.Draw.panel(), "Kasten wird jedes Mal neu gebaut")


func _test_board(count: int, teams: int) -> void:
	var what := "%d Spieler, %d Teams" % [count, teams]
	var game := _new_game(count, teams)
	var hud := HudKit.make(game)
	var board: HudKit.Board = hud.add(HudKit.Board.new(), HudKit.TOP_RIGHT)
	board.title = "Punkte"
	var scores := {}
	var extra := {}
	for id in game.players:
		scores[id] = id % 5
		extra[id] = { "marks": [Color.RED, [&"star", Color.GOLD], [&"heart", Color.RED]], "out": id == 3 }
	board.show_scores(game, scores, true, extra)
	await _frames(3) # zeichnet wirklich
	_check(board.line_count() == count + teams, what + ": Zeilen fehlen")
	_check(_on_screen(board), what + ": ragt aus dem Bild: %s" % Rect2(board.position, board.size))
	_check(absf(board.position.x + board.size.x - (get_viewport().get_visible_rect().size.x - 16.0)) < 1.5, what + ": nicht rechts oben")
	var last := -INF
	for line: Dictionary in board._lines:
		_check(line["y"] >= last + 20.0 - 0.01, what + ": Zeilen liegen übereinander")
		last = line["y"]
	_check(last + board._line <= board.size.y, what + ": letzte Zeile ragt heraus")
	# Reihenfolge und Plätze
	var rows := HudKit.Scores.rows(game, scores)
	for i in range(1, rows.size()):
		_check(rows[i - 1]["value"] >= rows[i]["value"], what + ": falsch sortiert")
		_check((rows[i - 1]["place"] == rows[i]["place"]) == (rows[i - 1]["value"] == rows[i]["value"]), what + ": Gleichstand falsch")
	if teams > 0:
		var total := 0
		for team: Dictionary in HudKit.Scores.team_sums(game, scores):
			total += team["value"]
		_check(total == scores.values().reduce(func(a: int, b: int) -> int: return a + b), what + ": Teamsummen falsch")
	if count > 1:
		_check(HudKit.Scores.rows(game, scores, false)[0]["value"] == scores.values().min(), what + ": niedrig gewinnt nicht")


func _test_board_moves() -> void:
	var game := _new_game(12)
	var hud := HudKit.make(game)
	var board: HudKit.Board = hud.add(HudKit.Board.new(), HudKit.TOP_LEFT)
	board.max_rows = 5
	var scores := {}
	for id in game.players:
		scores[id] = id * 10
	board.show_scores(game, scores) # man selbst (1) ist Letzter
	_check(board.line_count() == 5 and board._lines[-1]["data"]["own"] and board._lines[-1]["data"]["place"] == 12, "eigene Zeile fehlt")
	_advance(board, 1.0)
	_check(not board._tick(0.05), "ruhige Liste zeichnet dauernd neu")
	scores[1] = 500
	board.show_scores(game, scores)
	var before: float = board._shown["s1"]["y"]
	_advance(board, 0.1)
	var on_way: float = board._shown["s1"]["y"]
	_check(on_way < before and on_way > board._lines[0]["y"], "Zeile springt statt zu gleiten")
	_check(board._shown["s1"]["value"] > 10 and board._shown["s1"]["value"] < 500, "Zahl springt")
	_advance(board, 3.0)
	_check(board._shown["s1"]["y"] == board._lines[0]["y"] and board._shown["s1"]["value"] == 500, "Zeile oder Zahl kommt nicht an")
	NetworkManager.players.erase(12)
	board.show_scores(game, scores)
	_check(board._lines[1]["data"]["gone"] and board._lines[1]["data"]["name"] == game.player_names[12], "Weggang fehlt")
	board.format = func(value: float) -> String: return "%.1f s" % value
	_check(board._value_text(2.25).ends_with(" s") and board._value_text("raus") == "raus", "eigenes Format")


func _test_heads() -> void:
	for teams: int in [0, 4]:
		var game := _new_game(12, teams)
		var heads: HudKit.Heads = HudKit.make(game).add(HudKit.Heads.new(), HudKit.TOP)
		heads.show_players(game, [2])
		await _frames(2)
		_check(_on_screen(heads) and heads.size.x <= heads.max_width + 0.5, "Kopfreihe zu breit: %s" % heads.size)
		_check(absf(heads.get_rect().get_center().x - get_viewport().get_visible_rect().size.x / 2.0) < 1.5, "Kopfreihe nicht mittig")
		_check(heads._drop[2] == 1.0 and heads._drop[1] == 0.0, "Ausgeschiedener falsch")
		heads.show_players(game, [2, 5])
		_advance(heads, 0.1)
		_check(heads._drop[5] > 0.0 and heads._drop[5] < 1.0, "Ausscheiden springt")
		_advance(heads, 1.0)
		_check(heads._drop[5] == 1.0 and not heads._tick(0.05), "Kopfreihe kommt nicht zur Ruhe")


func _test_small_widgets() -> void:
	var hud := HudKit.make(_new_game(2))
	var all: Array[Control] = []
	for place: Vector2 in [HudKit.TOP_LEFT, HudKit.TOP, HudKit.TOP_RIGHT, HudKit.LEFT, HudKit.CENTER, HudKit.RIGHT, HudKit.BOTTOM_LEFT,
			HudKit.BOTTOM, HudKit.BOTTOM_RIGHT]:
		all.append(hud.add(HudKit.Clock.new("Runde 1"), place))
	await _frames(1)
	for control in all:
		_check(_on_screen(control), "Platz %s liegt außerhalb" % control.position)
	var ring: HudKit.Ring = hud.add(HudKit.Ring.new(&"shield", &"interact"), HudKit.BOTTOM)
	_check(ring.is_ready(), "Ring anfangs nicht bereit")
	ring.set_cooldown(2.0, 4.0)
	await _frames(1)
	_check(not ring.is_ready(), "Abklingzeit wirkt nicht")
	_advance(ring, 2.5)
	_check(ring.is_ready(), "Abklingzeit endet nicht")
	ring.set_charges(0)
	_check(not ring.is_ready(), "ohne Ladung bereit")
	ring.set_charges(2)
	ring.set_enabled(false)
	_check(not ring.is_ready(), "gesperrt und bereit")
	for symbol: Variant in HudKit.SYMBOLS + [PartyTheme.GOLD, null]:
		if symbol is StringName:
			ring.symbol = symbol
			ring.touch()
			await _frames(1) # ungültige Vielecke melden sich beim Zeichnen
	var bar: HudKit.Bar = hud.add(HudKit.Bar.new("Leben", HudKit.GREEN, &"heart"), HudKit.BOTTOM_LEFT)
	bar.set_value(100, 100)
	_advance(bar, 1.0)
	bar.set_value(50, 100)
	_advance(bar, 0.25)
	_check(bar._trail > 0.95 and bar._shown < 0.6, "Verlust läuft nicht nach")
	_advance(bar, 3.0)
	_check(is_equal_approx(bar._trail, 0.5) and not bar._tick(0.05), "Balken kommt nicht zur Ruhe")
	bar.set_value(500, 100)
	_check(bar.share() == 1.0, "Balken läuft über")
	var clock: HudKit.Clock = all[0]
	clock.set_time(10.5)
	_check(not clock.is_urgent(), "zu früh rot")
	clock.set_time(9.9)
	_check(clock.is_urgent(), "letzte zehn Sekunden nicht rot")
	await _frames(1)


func _test_hit_marker() -> void:
	var game := _new_game(2)
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.make_current()
	var marks := HitMarker.make(game)
	await _frames(1)
	_check(absf(marks._angle_to(Vector3(0, 0, -5))) < 0.01, "vorn ist nicht oben")
	_check(absf(marks._angle_to(Vector3(5, 0, 0)) - PI / 2.0) < 0.01, "rechts ist nicht rechts")
	_check(absf(marks._angle_to(Vector3(-5, 3, 0)) + PI / 2.0) < 0.01, "links ist nicht links")
	marks.hit()
	marks.hurt(Vector3(5, 0, 0))
	marks.hurt(Vector3(6, 0, 0.2))
	_check(marks.is_hit_visible() and marks.arc_count() == 1, "gleiche Richtung gibt zwei Bögen")
	marks.hurt()
	marks.hurt()
	_check(marks.arc_count() == 2, "Schaden von überall doppelt")
	for i in 20:
		marks.hurt(Vector3.FORWARD.rotated(Vector3.UP, i) * 5.0)
	_check(marks.arc_count() <= HitMarker.MAX_ARCS, "zu viele Bögen")
	await _frames(2)
	_advance(marks, 2.0)
	_check(not marks.is_hit_visible() and marks.arc_count() == 0 and not marks.is_processing(), "Marken bleiben stehen")


# --- Kulisse ---------------------------------------------------------------------------------------

func _test_low_poly() -> void:
	var game := _new_game(1)
	var sizes: Array[AABB] = []
	for i in 2:
		var poly := LowPoly.new(9)
		poly.pine(Vector3(-6, 0, 0))
		poly.tree(Vector3(-3, 0, 0))
		poly.bush(Vector3(0, 0, 3))
		poly.rock(Vector3.ONE, Vector3(3, 0, 3))
		poly.fence(Vector3(-4, 0, 5), Vector3(4, 1, 5))
		sizes.append(poly.commit(game).mesh.get_aabb())
	_check(sizes[0] == sizes[1], "gleiche Saat, andere Landschaft")
	var house := LowPoly.new()
	house.house(Vector3.ZERO, Vector3(4, 2.4, 5))
	house.lamp(Vector3(5, 0, 0))
	var mesh := house.commit(game).mesh as ArrayMesh
	_check(mesh.get_surface_count() == 2, "Leuchtendes liegt nicht in eigener Fläche")
	# Giebel: über der Wand, senkrecht, Normale nach außen
	var arrays := mesh.surface_get_arrays(0)
	var found := 0
	for i in arrays[Mesh.ARRAY_VERTEX].size():
		var at: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
		var normal: Vector3 = arrays[Mesh.ARRAY_NORMAL][i]
		if absf(at.x) < 0.01 and absf(absf(at.z) - 2.5) < 0.01 and at.y > 3.0:
			found += 1
			_check(signf(normal.z) == signf(at.z), "Giebel zeigt nach innen")
	_check(found >= 2, "Giebel fehlt")
	_check(LowPoly.new().commit(game).mesh == null, "leerer Baukasten")


func _test_crowd() -> void:
	var game := _new_game(1)
	var crowd := Crowd.new()
	game.add_child(crowd)
	var first := crowd.add_rows(Vector3(-10, 0, 0), Vector3(10, 0, 0), 5, Vector3(0, 0.5, -1), Color.RED, 0.9, Color.GRAY)
	var second := crowd.add_rows(Vector3(12, 0, 0), Vector3(20, 0, 0), 3)
	await _frames(2)
	_check(first == 0 and second == 1, "Blöcke falsch gezählt")
	_check(crowd._node.multimesh.instance_count == crowd.count() and crowd.count() > 100, "Publikum fehlt")
	_check(crowd.find_children("*", "MultiMeshInstance3D", true, false).size() == 1, "mehr als ein Zeichenaufruf")
	_check((crowd._people[0][0].basis * Vector3.FORWARD).z > 0.8, "Publikum schaut nach hinten")
	crowd.set_mood(1.0)
	crowd.cheer(1.0, 1)
	_advance(crowd, 0.5)
	_check(crowd._power[1] == 1.0 and crowd._power[0] == 0.0 and crowd._mood > 0.5, "Jubel gilt nicht nur für den Block")
	_advance(crowd, 1.5)
	_check(crowd._power[1] == 0.0, "Jubel endet nicht")
	for i in 10:
		crowd.add_rows(Vector3(0, 0, 10 + i), Vector3(5, 0, 10 + i), 1)
	crowd.cheer()
	await _frames(2)
	_check(crowd._people.all(func(p: Array) -> bool: return p[2] < Crowd.MAX_BLOCKS), "zu viele Blöcke für den Shader")


func _test_stage() -> void:
	var game := _new_game(1)
	var stage := ShowStage.new()
	game.add_child(stage)
	stage.spot(Vector3.ZERO) # vor build() folgenlos
	stage.build(Vector3(18, 8, 7), Color.DARK_BLUE)
	var parts := stage.get_child_count()
	stage.build()
	_check(stage.get_child_count() == parts and parts < 25, "Bühne doppelt oder aus zu vielen Teilen: %d" % parts)
	stage.set_mood(Color.RED)
	stage.blink()
	stage.spot(Vector3(4, 0, 1))
	_advance(stage, 3.0)
	_check(stage._spot.visible and stage._color.g < 0.05, "Verfolger oder Farbe fehlt")
	# Der Kegel hängt an der Lampe nach unten (-y) und endet am Ziel
	_check((stage._spot.transform * Vector3(0, -1, 0)).distance_to(Vector3(4, 0, 1)) < 0.4, "Kegel zeigt daneben")
	_check((-stage._spot_light.global_basis.z).angle_to(Vector3(4, 0, 1) - stage._spot_light.global_position) < 0.02, "Licht zeigt daneben")
	stage.spot(stage._spot.position + Vector3.DOWN) # genau senkrecht: keine kaputte Drehung
	_advance(stage, 3.0)
	_check(stage._spot.basis.is_finite() and stage._spot_light.basis.is_finite(), "Verfolger senkrecht kaputt")
	stage.spot_off()
	_advance(stage, 1.0)
	_check(not stage._spot.visible, "Verfolger geht nicht aus")


func _test_fx() -> void:
	var game := _new_game(1)
	var fx := Fx.of(game)
	_check(Fx.of(game) == fx, "zweiter Vorrat im selben Spiel")
	await _frames(1)
	var nodes := fx.get_child_count()
	for i in 10:
		fx.splinters(Vector3(i, 0, 0), Color.RED)
		fx.dust(Vector3(i, 0, 1))
		fx.confetti(Vector3(i, 0, 2), [Color.RED, Color.WHITE])
		fx.ring(Vector3(i, 0, 3), Color.GOLD, 2.0, [Vector3.UP, Vector3.BACK, Vector3.RIGHT][i % 3])
		_check(fx.active_count() <= Fx.MAX, "mehr als %d Effekte" % Fx.MAX)
	_check(fx.active_count() == Fx.MAX and fx.get_child_count() == nodes, "Vorrat wächst")
	_check(fx._slots.any(func(s: Dictionary) -> bool: return s["ring"].visible and s["ring"].global_position.x == 9.0), "neuester Effekt fehlt")
	_advance(fx, 3.0)
	_check(fx.active_count() == 0 and not fx.is_processing(), "Effekte enden nicht")


# --- Schlussbild -------------------------------------------------------------------------------------

func _test_finale() -> void:
	# Normal: genau einmal, nach der Zeit
	var finale := Finale.make(_new_game(3))
	finale.play([[2], [1], [3]], "mit 14 Punkten", 3.0)
	_check(finale.is_running() and finale.is_shown() and _results.is_empty(), "finish() kommt sofort")
	finale.play([[1], [2], [3]])
	_advance(finale, 2.9)
	_check(_results.is_empty(), "finish() zu früh")
	_advance(finale, 3.0)
	_check(_results == [[[2], [1], [3]]] and not finale.is_running(), "finish() nicht genau einmal mit der ersten Rangliste: %s" % [_results])
	finale.play([[1]])
	_check(not finale.is_running(), "läuft nach dem Ende noch einmal")
	# Zeit in den Grenzen
	finale = Finale.make(_new_game(2))
	finale.play([[1], [2]], "", 60.0)
	_check(finale._left <= Finale.MAX_SECONDS, "länger als erlaubt")
	# Zwangsende mitten im Schlussbild
	_game.force_finish()
	_advance(finale, 8.0)
	_check(_results.size() == 1, "force_finish() und Schlussbild: finish() %d-mal" % _results.size())
	finale = Finale.make(_new_game(2))
	_check(not finale.finish_now(), "finish_now() ohne Schlussbild")
	finale.play([[2], [1]])
	_check(finale.finish_now() and _results == [[[2], [1]]], "finish_now() verliert die Rangliste")
	# Zeitlimit des Frameworks: kürzer, zuletzt gar nicht mehr
	finale = Finale.make(_new_game(2))
	_time_left(2.0)
	finale.play([[1], [2]], "", 5.0)
	_check(finale.is_running() and finale._left < 1.6, "Schlussbild länger als das Zeitlimit")
	finale = Finale.make(_new_game(2))
	_time_left(0.0) # so ruft es ein Minispiel aus force_finish()
	finale.play([[1], [2]])
	_check(_results.size() == 1 and not finale.is_shown(), "nach dem Zeitlimit kein sofortiges finish()")
	# Leere Rangliste, Weggang des Siegers
	finale = Finale.make(_new_game(2))
	finale.play([])
	_check(_results.size() == 1, "leere Rangliste hängt")
	finale = Finale.make(_new_game(2))
	NetworkManager.players.erase(2)
	finale.play([[2], [1]])
	_check(finale._banner.big == _game.player_names[2], "Name des gegangenen Siegers fehlt")
	_advance(finale, 5.0)
	_check(_results.size() == 1, "Sieger weg: kein finish()")
	# Texte: Gleichstand, viele Sieger, Team; der Name passt immer ins Bild
	finale = Finale.make(_new_game(4))
	finale.play([[1, 3, 2], [4]])
	_check(finale._banner.small == "Gleichstand" and finale._banner.big.count(LONG) == 2, "Gleichstand falsch benannt")
	await _frames(2)
	finale = Finale.make(_new_game(4, 2))
	finale.play([[2, 4], [1, 3]])
	_check(finale._banner.big == "Team Türkis" and finale._banner.small == "Sieger", "Team falsch benannt")
	# Mehr als drei ohne Team: nur die Zahl
	finale = Finale.make(_new_game(4))
	finale.play([[1, 2, 3, 4]])
	_check(finale._banner.big == "4 Sieger" and finale._banner.small == "Gleichstand", "vier Sieger falsch benannt: %s" % finale._banner.big)
	# Gleichstand von Teams: alle, die vorn sind, in fester Reihenfolge, und nur die
	finale = Finale.make(_new_game(4, 2))
	finale.play([[2, 1, 4, 3]])
	_check(finale._banner.big == "Team Gold & Team Türkis" and finale._banner.small == "Gleichstand", "zwei Teams: %s" % finale._banner.big)
	_check(finale._banner.color == PartyTheme.GOLD, "Gleichstand in der Farbe eines Teams")
	_check(finale._colors.has(Teams.team_color(0)) and finale._colors.has(Teams.team_color(1)), "Konfetti nicht in beiden Farben")
	finale = Finale.make(_new_game(8, 4))
	finale.play([[4, 8, 1, 5, 2, 6], [3, 7]])
	_check(finale._banner.big == "Team Gold, Team Türkis & Team Limette", "drei von vier Teams: %s" % finale._banner.big)
	await _frames(2)
	# Gemeinsamer Sieg ohne Teams: nur mit group_name und nur bei mehreren Siegern
	finale = Finale.make(_new_game(4))
	finale.group_name = "Die Armee"
	finale.play([[1, 2, 4], [3]])
	_check(finale._banner.big == "Die Armee" and finale._banner.small == "Gemeinsamer Sieg", "gemeinsamer Sieg: %s / %s" % [
			finale._banner.small, finale._banner.big])
	finale = Finale.make(_new_game(4))
	finale.group_name = "Die Armee"
	finale.play([[3], [1, 2, 4]])
	_check(finale._banner.big == _game.get_player_name(3) and finale._banner.small == "Sieger", "einzelner Sieger mit group_name falsch")


func _test_finale_camera() -> void:
	var finale := Finale.make(_new_game(3))
	var hud := HudKit.make(_game)
	var figures: Array = []
	for id in _game.players:
		var figure: Character = CharacterScene.instantiate()
		_game.add_child(figure)
		figure.setup_for_player(id)
		figure.position = Vector3(id * 3.0, 0, 0)
		figures.append(figure)
	# Mitspieler genau vor dem Sieger (Blick nach -z)
	figures[0].position = figures[1].position + Vector3(0, 0, -2)
	var old := Camera3D.new()
	_game.add_child(old)
	old.position = Vector3(0, 20, 20)
	old.make_current()
	await _frames(1)
	finale.play([[2], [1], [3]], "", 5.0)
	_advance(finale, 1.6)
	var camera := get_viewport().get_camera_3d()
	_check(camera != old and camera.global_position.distance_to(figures[1].global_position) < 6.0, "Kamera fährt nicht zum Sieger")
	_check(figures[1].anim == "cheer" and figures[0].anim != "cheer", "der Falsche jubelt")
	_check(not hud.visible, "Anzeigen bleiben im Schlussbild stehen")
	var to_winner: Vector3 = figures[1].global_position + Vector3.UP * 1.2 - camera.global_position
	var to_other: Vector3 = figures[0].global_position + Vector3.UP * 1.2 - camera.global_position
	_check(to_other.length() > to_winner.length() or to_winner.angle_to(to_other) > 0.5, "Mitspieler verdeckt den Sieger")
	# Der Sieger geht mitten im Bild
	var stays := camera.global_position
	figures[1].free()
	NetworkManager.players.erase(2)
	_advance(finale, 0.5)
	_check(camera.global_position.distance_to(stays) < 1.0, "Kamera springt, wenn der Sieger geht")
	_advance(finale, 4.0)
	_check(_results == [[[2], [1], [3]]], "Sieger geht im Bild: finish() fehlt")
	GameManager.phase = GameManager.Phase.ROUND_RESULTS
	_advance(finale, 0.1)
	_check(not finale._banner.visible, "Namensband bleibt hinter der Ergebnistafel stehen")
	# Eigene Figurensuche; ohne Figur bleibt die Kamera
	finale = Finale.make(_new_game(2))
	hud = HudKit.make(_game)
	finale.figure_of = func(_id: int) -> Node3D: return null
	finale.play([[1], [2]])
	_check(finale._camera == null and hud.visible, "ohne Figur Kamera oder Anzeigen verändert")


## Server und Client in einem Prozess: Der Client-Zweig hat seine eigene Verbindung und denselben Pfad darunter.
func _test_finale_network() -> void:
	var finale := Finale.make(_new_game(2))
	var branch := Node.new()
	branch.name = "ClientRoot"
	get_tree().root.add_child(branch)
	var mirror := Node.new() # gleicher Name wie diese Testszene, damit die Pfade gleich sind
	mirror.name = name
	branch.add_child(mirror)
	var api := SceneMultiplayer.new()
	get_tree().set_multiplayer(api, branch.get_path())
	var server := ENetMultiplayerPeer.new()
	var port := 0
	for attempt in 20:
		port = 21000 + randi() % 9000
		if server.create_server(port, 2) == OK:
			break
	var before := multiplayer.multiplayer_peer
	var auth: Callable = (multiplayer as SceneMultiplayer).auth_callback
	(multiplayer as SceneMultiplayer).auth_callback = Callable() # hier ohne Versionsprüfung und Anmeldung
	multiplayer.multiplayer_peer = server
	var client := ENetMultiplayerPeer.new()
	client.create_client("127.0.0.1", port)
	api.multiplayer_peer = client
	var game := Minigame.new()
	game.name = _game.name
	game.players = _game.players.duplicate()
	mirror.add_child(game)
	var there := Finale.make(game)
	var end := Time.get_ticks_msec() + 5000
	while client.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED and Time.get_ticks_msec() < end:
		await _frames(1)
	await _frames(5)
	var id := api.get_unique_id()
	NetworkManager.players[id] = { "name": "Client", "color": 3, "ready": true, "order": 9, "cosmetics": {} }
	GameManager._viewers.assign([1, id])
	_check(GameManager.get_viewers().has(id) and NetworkManager.is_peer_connected(id), "Testverbindung steht nicht")
	finale.play([[2], [1]], "mit 3 Punkten")
	while not there.is_shown() and Time.get_ticks_msec() < end + 3000:
		await _frames(1)
	_check(there.is_shown() and there._banner.big == NetworkManager.get_player_name(2) and there._banner.note == "mit 3 Punkten",
			"Schlussbild kommt beim Client nicht an")
	_check(not there.is_running(), "Client beendet die Runde selbst")
	GameManager._viewers.clear()
	branch.free()
	client.close()
	server.close()
	multiplayer.multiplayer_peer = before
	(multiplayer as SceneMultiplayer).auth_callback = auth


# --- Dedizierter Server ----------------------------------------------------------------------------------

func _test_dedicated_server() -> void:
	NetworkManager.mode = NetworkManager.Mode.SERVER
	var game := _new_game(12, 3)
	var hud := HudKit.make(game)
	var board: HudKit.Board = hud.add(HudKit.Board.new(), HudKit.TOP_RIGHT)
	board.show_scores(game, { 1: 5 })
	var heads: HudKit.Heads = hud.add(HudKit.Heads.new())
	heads.show_players(game)
	hud.add(HudKit.Ring.new()).set_cooldown(1.0, 2.0)
	hud.add(HudKit.Bar.new()).set_value(0.5)
	hud.add(HudKit.Clock.new()).set_time(5.0)
	_check(not board.is_processing() and not board.visible and heads.get_child_count() == 0, "Server zeichnet Anzeigen")
	var marks := HitMarker.make(game)
	marks.hit(true)
	marks.hurt(Vector3.ONE)
	_check(marks.get_child_count() == 0 and marks.arc_count() == 0, "Server baut Treffermarken")
	var poly := LowPoly.new(5)
	poly.house(Vector3.ZERO)
	poly.tree(Vector3.ZERO)
	var after := poly.rng.randf()
	_check(poly.commit(game).mesh == null, "Server baut Landschaft")
	NetworkManager.mode = NetworkManager.Mode.HOST
	poly = LowPoly.new(5)
	poly.house(Vector3.ZERO)
	poly.tree(Vector3.ZERO)
	_check(poly.rng.randf() == after, "Zufall läuft auf dem Server anders")
	NetworkManager.mode = NetworkManager.Mode.SERVER
	var crowd := Crowd.new()
	game.add_child(crowd)
	crowd.add_rows(Vector3.ZERO, Vector3(10, 0, 0), 3, Vector3(0, 0.5, -1), Color.RED, 1.0, Color.GRAY)
	crowd.cheer()
	var stage := ShowStage.new()
	game.add_child(stage)
	stage.build()
	stage.spot(Vector3.ONE)
	stage.set_mood(Color.RED)
	var fx := Fx.of(game)
	fx.confetti(Vector3.ZERO)
	fx.ring(Vector3.ZERO, Color.RED)
	await _frames(2)
	_check(crowd.get_child_count() + stage.get_child_count() + fx.get_child_count() == 0, "Server baut Kulisse oder Effekte")
	var finale := Finale.make(game)
	finale.play([[1, 4, 7, 10], [2, 5, 8, 11], [3, 6, 9, 12]], "", 3.0)
	_check(finale.is_running() and finale.get_child_count() == 0, "Schlussbild auf dem Server falsch")
	_advance(finale, 3.2)
	_check(_results.size() == 1, "Server ruft finish() nicht")
	NetworkManager.mode = NetworkManager.Mode.HOST
