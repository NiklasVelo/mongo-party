extends Node
## Test mit vielen Spielern (bis zur Höchstzahl, 12), ohne Fenster (als Szene, weil das Spiel die
## Autoloads braucht):
##   godot --headless --path . res://tools/zwoelf_test.tscn
## Einzelne Minispiele: … res://tools/zwoelf_test.tscn -- --nur sumo_ring,malerei
## Schnell (Standardlauf von tools/tests.sh): … -- --schnell spielt jede Aufstellung (solo, jede
## Team-Zahl, jede Mutation) nur einmal, mit möglichst vielen Spielern, solo dazu mit den wenigsten.
## In Teilen parallel: … -- --teil 2/4 nimmt jedes vierte Minispiel ab dem zweiten (Regeln, Punkte
## und Bildschirme nur im ersten Teil).
## Testlauf-Standard: --schnell
## Testlauf-Teile: 4
## Testlauf-Zeit: 900
## Jedes Minispiel läuft mit 2 bis 12 Spielern (solo, in jeder Team-Aufteilung und mit jeder
## Mutation) einmal durch den Rundenablauf: Alle Figuren da, Startplätze verschieden, frei und mit
## Boden darunter, Anzeigen auf dem Bildschirm, alle in der Ergebnisliste. Dazu Lobby,
## Ergebnis, Zwischenstand, Auslosung und Siegerehrung mit zwölf langen Namen.
## Endet mit 0 (alles gut) oder 1.

const CmdLine := preload("res://core/cmdline.gd")
const LobbyScene := preload("res://lobby/lobby_screen.tscn")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ModeSettings := preload("res://core/mode_settings.gd")
const PlayerColors := preload("res://core/player_colors.gd")
const RoundOverlayScene := preload("res://ui/round_overlay.tscn")
const ModeMenu := preload("res://ui/mode_menu.gd")
const SniperMap := preload("res://minigames/scharfschuetzen/sniper_map.gd")
const SpellingRules := preload("res://minigames/spelling_bee/rules.gd")
const Teams := preload("res://core/teams.gd")
const RunnerRules := preload("res://minigames/runner_sniper/rules.gd")

const MAX := 12
## Autos aus der Kosmetik (Kartrennen)
const CARS: Array[String] = ["auto_badewanne", "auto_haifisch", "auto_monstertruck", "auto_quietscheente",
		"auto_rakete", "auto_traktor"]
## Flugzeuge aus der Kosmetik (Flieger)
const PLANES: Array[String] = ["flieger_rennflieger", "flieger_dreidecker", "flieger_wasserflugzeug", "flieger_duesenflieger",
		"flieger_papierflieger", "flieger_bruchpilot"]
## So nah dürfen sich zwei Startplätze höchstens sein (eine Figur ist rund 0,7 m breit).
const MIN_GAP := 0.75
## Die Spieler haben dort keinen Boden unter den Füßen.
const FLYING: Array[String] = ["flieger", "battle_royale", "kartrennen", "seifenkiste"]
## Jeder sieht nur die eigene Figur.
const ALONE: Array[String] = ["lampenfieber"]
## Der Server verteilt beim Start neue Plätze; hier im Test ziehen die Figuren ohne Spieler nicht um.
const SERVER_SPAWNS: Array[String] = ["scharfschuetzen", "sumo_ring", "kissenschlacht", "lasertag", "runner_sniper", "verstecken", "flieger"]

var _failed := 0
var _checks := 0
var _ids: Array[int] = []


func _ready() -> void:
	# Host ohne Netzwerk: Anfragen und Eingaben landen direkt beim „Server“
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	get_window().size = Vector2i(1280, 720)
	var main := Node.new()
	main.name = "Main"
	var world := Node3D.new()
	world.name = "World"
	main.add_child(world)
	get_tree().root.add_child.call_deferred(main)
	await _frames(2)
	GameManager.set_process(false) # die Phasen schaltet der Test weiter
	var part := 0
	var parts := 1
	if CmdLine.has_flag("teil"):
		var split := CmdLine.get_value("teil").split("/")
		part = int(split[0]) - 1
		parts = maxi(1, int(split[1]))
	if part == 0:
		_test_rules()
		_test_points()
	var infos := MinigameRegistry.all_infos()
	for i in infos.size():
		var info: MinigameInfo = infos[i]
		if CmdLine.has_flag("nur") and not CmdLine.get_value("nur").split(",").has(info.id):
			continue
		if i % parts != part:
			continue
		await _test_minigame(info)
	if not CmdLine.has_flag("nur") and part == 0:
		await _test_screens()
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


func _players(count: int) -> void:
	NetworkManager.players.clear()
	_ids.clear()
	for id in range(1, count + 1):
		# 16 Zeichen: länger darf ein Name nicht sein
		NetworkManager.players[id] = { "name": "Alexandra Mey %02d" % id, "color": id - 1, "ready": true,
				"order": id, "cosmetics": {} }
		_ids.append(id)


# --- Regeln ------------------------------------------------------------------------

func _test_rules() -> void:
	_check(NetworkManager.MAX_PLAYERS == MAX, "Server lässt keine 12 Spieler zu")
	_check(PlayerColors.COLORS.size() >= MAX and PlayerColors.NAMES.size() == PlayerColors.COLORS.size(), "zu wenige Farben")
	for i in PlayerColors.COLORS.size():
		for j in i:
			var gap := _lab(PlayerColors.COLORS[i]).distance_to(_lab(PlayerColors.COLORS[j]))
			_check(gap > 30.0, "%s und %s sind sich zu ähnlich (%.0f)" % [PlayerColors.NAMES[i], PlayerColors.NAMES[j], gap])
	for info in MinigameRegistry.all_infos():
		_check(info.max_players == MAX, "%s: höchstens %d Spieler" % [info.id, info.max_players])
	# Teams: immer gleich groß und alle dabei
	_players(MAX)
	for count in range(2, MAX + 1):
		for team_count in Teams.valid_team_counts(count):
			var sizes := {}
			for team: Array in Teams.make_teams(_ids.slice(0, count), team_count):
				sizes[team.size()] = true
			_check(sizes.size() == 1, "%d Spieler: ungleiche Teams" % count)
	_check(RunnerRules.SNIPERS.size() > MAX, "Sniper vs Runner: Zahl der Sniper fehlt")
	for count in range(2, MAX + 1):
		var spots := {}
		for p in SniperMap.spawn_points(count):
			spots[p] = true
		_check(spots.size() >= count, "Scharfschützen: nur %d Startpunkte für %d" % [spots.size(), count])
	# Spelling Bee: zu zweit nur, solange viele dabei sind; jeder genau einmal dran
	for count in range(1, MAX + 1):
		var rules := SpellingRules.new(_ids.slice(0, count))
		var seen: Array = []
		for group: Array in rules.turn_groups():
			_check(group.size() == 1 if count <= 8 else group.size() <= 2, "Spelling Bee: %d Spieler, Gruppe %s" % [count, group])
			seen.append_array(group)
		_check(seen == _ids.slice(0, count), "Spelling Bee: nicht jeder genau einmal dran")
	# Server voll: der Dreizehnte kommt nicht herein
	NetworkManager._kicked[13] = true # wie nach der Ablehnung, hier gibt es keine Verbindung
	NetworkManager._server_register(13, "Zu viel", "zwoelf-test-13")
	_check(NetworkManager.players.size() == MAX, "ein Dreizehnter kommt herein")
	NetworkManager._kicked.clear()


## Punkte: bis 8 Spieler wie immer, ab 9 bekommen zehn Plätze welche.
func _test_points() -> void:
	var few := [10, 7, 5, 3, 2, 1, 0, 0]
	var many := [15, 12, 10, 8, 6, 5, 4, 3, 2, 1, 0, 0]
	for count in range(1, MAX + 1):
		_players(count)
		var wanted: Array = (few if count <= 8 else many).slice(0, count)
		_check(_points_of(_ids.map(func(id: int) -> Array: return [id])) == wanted, "%d Spieler: falsche Punkte" % count)
	# Gleichstand: alle bekommen den besseren Platz, der nächste Platz folgt direkt
	_players(9)
	_check(_points_of([[1, 2, 3], [4, 5], [6], [7], [8], [9]]) == [15, 15, 15, 12, 12, 10, 8, 6, 5], "Gleichstand mit 9")
	_players(8)
	_check(_points_of([[1, 2, 3], [4, 5], [6], [7], [8]]) == [10, 10, 10, 7, 7, 5, 3, 2], "Gleichstand mit 8")
	# Team: jeder bekommt die Punkte seines Teams
	_players(12)
	_check(_points_of([[1, 2, 3, 4], [5, 6, 7, 8], [9, 10, 11, 12]]) == [15, 15, 15, 15, 12, 12, 12, 12, 10, 10, 10, 10], "3 Teams")
	# Geht von neun einer während der Runde, bleibt es bei den Punkten für neun
	_players(9)
	_check(_points_of(_ids.map(func(id: int) -> Array: return [id]), 2) == [15, 12, 10, 8, 6, 5, 4, 3, 0], "einer von neun geht")
	# Endstand: Punkte laufen richtig auf
	_players(9)
	GameManager._scores.clear()
	for i in 2:
		_points_of(_ids.map(func(id: int) -> Array: return [id]), 0, false)
	GameManager.standings = GameManager._build_standings()
	_check(GameManager.standings[0]["total"] == 30 and GameManager.standings[8]["total"] == 4, "Endstand nach zwei Runden")
	GameManager.participants.clear()
	GameManager._round_names.clear()
	GameManager._scores.clear()


## Punkte einer Runde in der Reihenfolge des Ergebnisses. left: wer mittendrin gegangen ist.
func _points_of(ranking: Array, left := 0, fresh := true) -> Array:
	if fresh:
		GameManager._scores.clear()
	GameManager._round_names.clear()
	GameManager.participants.assign(_ids)
	for id in _ids:
		GameManager._round_names[id] = GameManager._ensure_score_entry(id)
	if left > 0:
		NetworkManager.players.erase(left)
	return GameManager._score_round(ranking).map(func(r: Dictionary) -> int: return r["points"])


## Farbe als CIELAB (Abstand = wie verschieden sie aussehen).
func _lab(color: Color) -> Vector3:
	var c := color.srgb_to_linear()
	var xyz := [(0.4124 * c.r + 0.3576 * c.g + 0.1805 * c.b) / 0.9505,
			0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b, (0.0193 * c.r + 0.1192 * c.g + 0.9505 * c.b) / 1.089]
	var f: Array = xyz.map(func(t: float) -> float: return pow(t, 1.0 / 3.0) if t > 0.008856 else 7.787 * t + 16.0 / 116.0)
	return Vector3(116.0 * f[1] - 16.0, 500.0 * (f[0] - f[1]), 200.0 * (f[1] - f[2]))


# --- Minispiele ----------------------------------------------------------------------

func _test_minigame(info: MinigameInfo) -> void:
	var begin := Time.get_ticks_msec()
	# Szene erst hier im Hauptthread laden. Sonst lädt sie GameManager._request_preload bei Auslosung
	# oder Ansage zum ersten Mal im Hintergrund-Thread, und das bleibt in Godot 4.7.2 ab und zu für
	# immer hängen (Skripte wie avatar_sync.gd, rund 1 von 12 Läufen beim Sumo-Ring); das load() im
	# Intro wartet dann ewig mit. Im Spiel liegen die Skripte meist schon im Cache. Die Variable hält
	# die Szene bis zum Ende im Cache.
	var _scene := load(info.scene_path)
	# Schnell: von 12 abwärts, jede Aufstellung nur beim ersten Mal (solo auch mit den wenigsten)
	var quick := CmdLine.has_flag("schnell")
	var fewest := maxi(2, info.min_players)
	var played := {}
	var counts := range(MAX, 1, -1) if quick else range(2, MAX + 1)
	for count: int in counts:
		if count < info.min_players:
			continue
		_players(count)
		_check(not MinigameRegistry._fitting(count, false, []).filter(func(i: MinigameInfo) -> bool:
			return i.id == info.id).is_empty(), "%s kommt mit %d Spielern nicht dran" % [info.id, count])
		if info.supports_solo and (not quick or not played.has("solo") or count == fewest):
			played["solo"] = true
			await _play(info, count, 0, "")
		for mutation in info.mutations:
			if count >= mutation.min_players and (not quick or not played.has("m:" + mutation.id)):
				played["m:" + mutation.id] = true
				await _play(info, count, 0, mutation.id)
		for team_count in Teams.team_counts(count, info.uneven_teams):
			var size := count / team_count
			if info.supports_teams and team_count <= info.max_teams and (info.uneven_teams or (info.team_size <= 0 or info.team_size == size) \
					and (info.team_sizes.is_empty() or info.team_sizes.has(size))) \
					and (not quick or not played.has("t:%d" % team_count)):
				played["t:%d" % team_count] = true
				await _play(info, count, team_count, "")
	print("%-18s %.1f s" % [info.id, (Time.get_ticks_msec() - begin) / 1000.0])


## Eine Runde durch alle Phasen.
func _play(info: MinigameInfo, count: int, team_count: int, mutation: String) -> void:
	var what := "%s, %d Spieler%s%s" % [info.id, count, ", %d Teams" % team_count if team_count > 0 else "",
			", " + mutation if mutation != "" else ""]
	_players(count)
	if info.id == "kartrennen": # alle Autos (Kosmetik) auf einmal, dazu Standard-Karts
		for id in _ids:
			if id % 7 > 0:
				NetworkManager.players[id]["cosmetics"] = { "kart": CARS[id % 7 - 1] }
	if info.id == "flieger": # alle Flugzeuge (Kosmetik) auf einmal, dazu Standard-Doppeldecker
		for id in _ids:
			if id % 7 > 0:
				NetworkManager.players[id]["cosmetics"] = { "plane": PLANES[id % 7 - 1] }
	GameManager._scores.clear()
	var chances := {}
	for m in info.mutations:
		chances[ModeSettings.key(info, m)] = 100 if m.id == mutation else 0
	GameManager.mode_settings = { "off": MinigameRegistry.all_infos().map(func(i: MinigameInfo) -> String: return i.id).filter(
			func(id: String) -> bool: return id != info.id), "chances": chances }
	GameManager.phase = GameManager.Phase.LOBBY
	GameManager._start_round()
	if GameManager.phase == GameManager.Phase.TEAM_DRAW:
		GameManager.teams = Teams.make_teams(_ids, team_count) if team_count > 0 else []
	while GameManager.phase != GameManager.Phase.INTRO:
		await _await_preload(info)
		GameManager._advance()
	var game: Minigame = GameManager.minigame
	if game == null or game.info != info or game.players.size() != count or game.teams.size() != team_count \
			or game.mutation != mutation:
		_check(false, what + ": lädt nicht")
		GameManager._server_return_to_lobby()
		return
	for i in 3:
		await get_tree().physics_frame
	_check_places(what, info, game, "Aufbau")
	if info.id == "kartrennen":
		for id in _ids:
			var car: String = game._karts[id].car
			_check(car == (CARS[id % 7 - 1] if id % 7 > 0 else ""), "%s: Spieler %d fährt „%s“" % [what, id, car])
	if info.id == "flieger":
		for id in _ids:
			var model: String = game._planes[id].model
			_check(model == (PLANES[id % 7 - 1] if id % 7 > 0 else ""), "%s: Spieler %d fliegt „%s“" % [what, id, model])
	GameManager._advance() # Countdown
	await _frames(2)
	GameManager._advance() # los
	for i in 12:
		await get_tree().physics_frame
	if GameManager.phase == GameManager.Phase.PLAYING:
		if info.id == "spelling_bee" and mutation == "" and count > 8:
			_check_spelling_pair(what, game)
		if SERVER_SPAWNS.has(info.id):
			_check_server_spawns(what, game)
		else:
			_check_places(what, info, game, "Start")
		_check_hud(what, game)
		game.force_finish()
	var found: Array = []
	for r: Dictionary in GameManager.round_results:
		found.append(r["id"])
		_check(r["place"] > 0, "%s: %s ohne Platz" % [what, r["name"]])
		_check(r["points"] == GameManager.points_for_place(r["place"], count), "%s: Platz %d bekommt %d Punkte" % [
				what, r["place"], r["points"]])
	found.sort()
	_check(GameManager.phase == GameManager.Phase.ROUND_RESULTS and found == _ids, "%s: Ergebnis unvollständig: %s" % [what, found])
	GameManager._server_return_to_lobby()
	await _frames(2)


## Wie im Spiel: Auslosung und Ansage laufen erst zu Ende, wenn das Vorladen fertig ist (hier
## dauert eine Phase keinen Frame), damit das load() im Intro nicht auf den Hintergrund-Thread wartet.
func _await_preload(info: MinigameInfo) -> void:
	var until := Time.get_ticks_msec() + 30000
	while ResourceLoader.load_threaded_get_status(info.scene_path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		if Time.get_ticks_msec() > until:
			_check(false, info.id + ": Vorladen der Szene endet nicht")
			return
		await get_tree().process_frame


## Stehen alle Figuren da, keine zwei am selben Fleck, nicht in einem Hindernis, mit Boden?
func _check_places(what: String, info: MinigameInfo, game: Minigame, moment: String) -> void:
	var wanted: int = 1 if ALONE.has(info.id) else game.players.size()
	var figures: Array[Node3D] = []
	# Wer wo steht: Figuren aus AvatarSync, sonst alle sichtbaren Figuren
	var sync: Array = game.find_children("*", "AvatarSync", true, false)
	if info.id == "flieger": # im eigenen Flugzeug sitzt keine sichtbare Figur
		figures.assign(game.get("_planes").values())
	elif not sync.is_empty():
		figures.assign(sync[0].avatars.values())
	else:
		figures.assign(game.find_children("*", "Character", true, false))
	_check(figures.size() == wanted, "%s (%s): %d von %d Figuren" % [what, moment, figures.size(), wanted])
	for i in figures.size():
		var pos := figures[i].global_position
		_check(pos.is_finite(), "%s (%s): Figur %d steht nirgends" % [what, moment, i])
		for j in i:
			var gap := pos.distance_to(figures[j].global_position)
			_check(gap >= MIN_GAP, "%s (%s): Figuren %d und %d nur %.2f m auseinander" % [what, moment, j, i, gap])
		if not sync.is_empty() and not FLYING.has(info.id):
			_check_ground("%s (%s)" % [what, moment], game, pos)


## Spelling Bee mit vielen: Zwei tippen zusammen, raus ist nur, wer falsch liegt.
func _check_spelling_pair(what: String, game: Minigame) -> void:
	game.call("_next_turn")
	var pair: Array = game.get("_active").duplicate()
	_check(pair.size() == 2, "%s: %d tippen zusammen" % [what, pair.size()])
	if pair.size() != 2:
		return
	game.set("_server_state", game.State.TYPE)
	var word: String = game.get("_word")
	game.set("_answers", { pair[0]: { "text": word, "ok": true, "entered": true, "ms": 900 },
			pair[1]: { "text": "x", "ok": false, "entered": true, "ms": 100 } })
	game.call("_resolve")
	var alive: Array = game.get("_rules").alive
	_check(alive.has(pair[0]) and not alive.has(pair[1]), what + ": der Falsche fliegt raus")
	var readers: Array = game.call("_typing_readers")
	_check(not pair.any(func(id: int) -> bool: return readers.has(id)), what + ": das Paar liest voneinander mit")
	game.call("_next_turn")
	_check(not game.get("_active").has(pair[0]), what + ": dasselbe Paar noch einmal dran")


## Plätze, die der Server beim Start eines Durchgangs verteilt.
func _check_server_spawns(what: String, game: Minigame) -> void:
	var spots: Array[Vector3] = []
	var by_id := {}
	match game.info.id:
		"scharfschuetzen", "sumo_ring", "kissenschlacht":
			by_id = game.call("_choose_spawns", _ids)
		"flieger":
			by_id = game.call("_spawn_points", _ids)
		"lasertag":
			by_id = game.get("_spawned")
		"runner_sniper":
			var snipers: Array = game.get("_snipers")
			for i in snipers.size():
				by_id[snipers[i]] = [game._course.sniper_spawn(i, snipers.size())]
			for i in game.get("_runners").size():
				by_id[game._runners[i]] = [game._course.runner_spawn(i)]
			_check(snipers.size() == RunnerRules.SNIPERS[_ids.size()], "%s: %d Sniper" % [what, snipers.size()])
		"verstecken":
			by_id = game.call("_spawn_places", _ids.slice(0, 1), _ids.slice(1))
	for id: int in by_id:
		spots.append(by_id[id][0])
	_check(spots.size() == _ids.size(), "%s (Server): %d Startplätze" % [what, spots.size()])
	for i in spots.size():
		for j in i:
			_check(spots[i].distance_to(spots[j]) >= MIN_GAP, "%s (Server): Plätze %s und %s zu nah" % [what, spots[i], spots[j]])
		if not FLYING.has(game.info.id):
			_check_ground(what + " (Server)", game, spots[i])


## Ist hier Platz für eine Figur, mit Boden darunter?
func _check_ground(what: String, game: Minigame, pos: Vector3) -> void:
	var space := game.get_world_3d().direct_space_state
	var body := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.4
	body.shape = capsule
	body.transform.origin = pos + Vector3.UP * 1.0
	body.collision_mask = 1 # nur das Level
	_check(space.intersect_shape(body).is_empty(), "%s: steckt fest bei %s" % [what, pos.snappedf(0.1)])
	# Breiter als ein Strahl, der könnte genau durch eine Fuge gehen
	body.transform.origin = pos + Vector3.UP * 0.4
	_check(not space.intersect_shape(body).is_empty(), "%s: kein Boden bei %s" % [what, pos.snappedf(0.1)])


## Keine Anzeige mit Text ragt aus dem Bildschirm (1280x720).
func _check_hud(what: String, game: Minigame) -> void:
	var screen := Rect2(Vector2.ZERO, Vector2(1280, 720)).grow(6.0)
	for layer: CanvasLayer in game.find_children("*", "CanvasLayer", true, false):
		for node: Control in layer.find_children("*", "Control", true, false):
			if not (node is Label or node is RichTextLabel) or not node.is_visible_in_tree() or node.text == "":
				continue
			_check(screen.encloses(node.get_global_rect()), "%s: Anzeige ragt hinaus: „%s“ %s" % [what,
					node.text.left(40).replace("\n", " / "), node.get_global_rect()])


# --- Gemeinsame Anzeigen ----------------------------------------------------------------

func _test_screens() -> void:
	for count: int in [8, 9, MAX]:
		_players(count)
		var what := "mit %d Spielern" % count
		GameManager.phase = GameManager.Phase.LOBBY
		GameManager.mode_settings = ModeSettings.defaults()
		var lobby := LobbyScene.instantiate()
		add_child(lobby)
		await _frames(3)
		_check(lobby._player_list.get_child_count() == count, "Lobby %s: Zeilen fehlen" % what)
		_check_inside(lobby, "Lobby " + what)
		var cast: Array = lobby._background._cast.filter(func(c: Character) -> bool: return c.visible)
		_check(cast.size() == maxi(8, count), "Lobby %s: %d Figuren" % [what, cast.size()])
		# Menü: mit mehr als der Höchstzahl passt nichts, sonst nur, was zu wenige hat
		var menu := ModeMenu.new()
		lobby.add_child(menu)
		await _frames(2)
		for entry: Dictionary in menu._cards:
			_check(entry["players"].text.contains("bis 12 Spieler") and not entry["players"].text.contains("passt nicht"),
					"Menü %s: %s: %s" % [what, entry["info"].id, entry["players"].text])
		lobby.queue_free()
		await _frames(2)

		GameManager.minigame_id = "tasten_duell"
		GameManager.round_index = 1
		GameManager.round_results = _ids.map(func(id: int) -> Dictionary:
			return { "id": id, "name": NetworkManager.get_player_name(id), "color": id - 1, "place": id,
					"points": GameManager.points_for_place(id, count) })
		GameManager.standings = _ids.map(func(id: int) -> Dictionary:
			return { "name": NetworkManager.get_player_name(id), "color": id - 1, "total": 100 - id, "connected": true, "cosmetics": {} })
		GameManager.record = { "variant": "", "value": 120.0, "name": NetworkManager.get_player_name(1), "date": "2026-12-11",
				"broken": true, "old": { "value": 110.0, "name": NetworkManager.get_player_name(2), "date": "2026-12-10" } }
		GameManager.board = { "title": "Schnellste Runde", "entries": [] }
		for i in 3:
			GameManager.board["entries"].append({ "value": 20.0 + i, "name": NetworkManager.get_player_name(1), "date": "2026-12-11" })
		for p: int in [GameManager.Phase.ROUND_RESULTS, GameManager.Phase.STANDINGS, GameManager.Phase.TEAM_DRAW,
				GameManager.Phase.INTRO, GameManager.Phase.FINAL_RESULTS]:
			for team_count: int in ([2, 4] if p in [GameManager.Phase.TEAM_DRAW, GameManager.Phase.INTRO] and count % 4 == 0 else [0]):
				GameManager.phase = p as GameManager.Phase
				GameManager.teams = Teams.make_teams(_ids, team_count) if team_count > 0 else []
				var overlay := RoundOverlayScene.instantiate()
				add_child(overlay)
				await _frames(4)
				var phase_name: String = GameManager.Phase.keys()[p]
				if overlay._team_draw:
					for card: Control in overlay._team_draw._cards:
						card.visible = true
					await _frames(2)
				_check_inside(overlay, "%s %s, %d Teams" % [phase_name, what, team_count])
				if p in [GameManager.Phase.ROUND_RESULTS, GameManager.Phase.STANDINGS]:
					var shown: Array = overlay._body.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
					for id in _ids:
						_check(shown.has(NetworkManager.get_player_name(id)), "%s %s: Spieler %d fehlt" % [phase_name, what, id])
						if p == GameManager.Phase.ROUND_RESULTS:
							_check(shown.has("+%d" % GameManager.points_for_place(id, count)), "%s: Punkte von Platz %d fehlen" % [what, id])
				overlay.queue_free()
				await _frames(2)
		GameManager._on_disconnected("")
	# Mit 13 Spielern passt nichts mehr, und das steht auch da
	_players(13)
	var menu := ModeMenu.new()
	add_child(menu)
	await _frames(2)
	_check(menu._cards.all(func(entry: Dictionary) -> bool: return entry["players"].text.contains("passt nicht zu 13")),
			"Menü sagt nicht, was bei 13 nicht passt")
	_check(menu._hint.text.contains("passt zu 13"), "Menü ohne Hinweis bei 13")
	menu.queue_free()
	await _frames(2)


func _check_inside(root: Control, what: String) -> void:
	var screen := Rect2(Vector2.ZERO, Vector2(1280, 720)).grow(1.0)
	for node: Control in root.find_children("*", "PanelContainer", true, false) + root.find_children("*", "Label", true, false):
		if node.is_visible_in_tree() and node.size.x < 2000.0:
			_check(screen.encloses(Rect2(node.global_position, node.size)), "%s: ragt hinaus: %s „%s“ %s %s" % [what, node.name,
					(node as Label).text if node is Label else "", node.global_position, node.size])
