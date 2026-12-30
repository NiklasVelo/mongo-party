extends Node
## Test: Team-Varianten, die es nur im Team-Modus der Partie gibt (MinigameInfo.team_match_variant): Woolblock, Jump and Run,
## Heiße Kartoffel und Brückenbauer. Dazu die Minispiele, die im Team-Modus ungleiche Teams bekommen (uneven_team_match).
##   godot --headless --path . res://tools/team_varianten_test.tscn
## Letztes Team gewinnt, Durchschnitt der Plätze, nur Gegner nehmen die Kartoffel, eine gemeinsame Brücke, Verlassen mitten in der Runde, ein Team mit nur
## einem Spieler, Anzeigen, und dass solo alles beim Alten ist. Die Runden laufen durch den echten GameManager (Host ohne
## Netzwerk), den Takt des Servers gibt der Test vor. Endet mit 0 (alles gut) oder 1.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const Teams := preload("res://core/teams.gd")
const ModeSettings := preload("res://core/mode_settings.gd")
const Rules := preload("res://minigames/woolblock/woolblock_rules.gd")
const Bridge := preload("res://minigames/brueckenbauer/bruecken_rules.gd")
const Bau := preload("res://minigames/brueckenbauer/bruecken_bau.gd")
const LoadingClip := preload("res://ui/loading_clip.gd")

const VARIANTS: Array[String] = ["brueckenbauer", "hot_potato", "jump_and_run", "mongo_fighters", "ritterturnier", "runner_sniper", "showdown", "uboot_flut", "uboot_sonar", "verstecken", "woolblock"]
const UNEVEN: Array[String] = ["klavier_hero", "oinkspiel", "wissensabfrage"]

var _failed := 0
var _checks := 0
var _done := 0
var _game: Minigame
var _ranking: Array = []


func _ready() -> void:
	Languages.apply("de")
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	var main := Node.new()
	main.name = "Main"
	var world := Node3D.new()
	world.name = "World"
	main.add_child(world)
	get_tree().root.add_child.call_deferred(main)
	await _frames(2)
	GameManager.set_process(false) # die Phasen schaltet der Test weiter
	for id in VARIANTS + UNEVEN:
		load(MinigameRegistry.get_info(id).scene_path)
	var tests := _tests()
	for test in tests:
		await test.call()
	# Ein Skriptfehler bricht nur die eine Funktion ab, das darf nicht als bestanden gelten
	_check(_done == tests.size(), "nur %d von %d Prüfungen bis zum Ende gekommen" % [_done, tests.size()])
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


## Alle Prüfungen; tools/team_varianten_neu_test.gd ersetzt sie durch seine eigenen.
func _tests() -> Array[Callable]:
	return [_test_infos, _test_round_setup, _test_woolblock_rules, _test_woolblock, _test_woolblock_ties,
			_test_woolblock_leave, _test_woolblock_solo, _test_potato_pass, _test_potato_end, _test_potato_layout, _test_potato_leave, _test_potato_double,
			_test_potato_practice, _test_potato_solo, _test_jump_average, _test_jump_leave, _test_jump_solo,
			_test_bridge_edits, _test_bridge_together, _test_bridge_race, _test_bridge_mates, _test_bridge_score, _test_bridge_end, _test_bridge_leave, _test_bridge_bots,
			_test_bridge_solo, _test_uneven]


# --- Hilfen -------------------------------------------------------------------------------------------

func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _equal(value: Variant, wanted: Variant, what: String) -> void:
	_check(value == wanted, "%s: %s statt %s" % [what, value, wanted])


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## Runde bis zum Spielbeginn bringen. picks: Team je Spieler (ID = Stelle + 1), leer = ohne Team-Modus mit count Spielern.
## Der Takt steht danach still (kein _process), der Test rechnet selbst.
func _begin(id: String, picks: Array, count := 0, mutation := "") -> void:
	NetworkManager.players.clear()
	GameManager._scores.clear()
	GameManager._team_totals.clear()
	GameManager._team_by_name.clear()
	GameManager.team_match = not picks.is_empty()
	GameManager.team_count = 4
	GameManager.team_picks = {}
	for i in maxi(count, picks.size()):
		NetworkManager.players[i + 1] = { "name": "Spieler %d" % (i + 1), "color": i, "ready": true, "order": i + 1, "cosmetics": {} }
		if not picks.is_empty():
			GameManager.team_picks[i + 1] = picks[i]
			GameManager._team_totals[picks[i]] = 0
	var info := MinigameRegistry.get_info(id)
	var chances := {}
	for m in info.mutations:
		chances[ModeSettings.key(info, m)] = 100 if m.id == mutation else 0
	GameManager.mode_settings = { "off": [], "chances": chances }
	GameManager.phase = GameManager.Phase.LOBBY
	GameManager.round_index = 1
	GameManager.rounds_total = 5
	GameManager._start_round(info, true)
	while GameManager.phase != GameManager.Phase.PLAYING:
		GameManager._advance()
		await _frames(2)
	_game = GameManager.minigame
	_game.set_process(false)
	_game.set_physics_process(false)
	_ranking = []
	_game.finished.connect(func(ranking: Array) -> void: _ranking = ranking)


func _end() -> void:
	GameManager._server_return_to_lobby()
	GameManager.team_match = false
	GameManager.team_picks = {}
	await _frames(2)


## Figur eines Spielers; im Brückenbauer steht sie neben ihrer Brücke, in Duellen auf der Tribüne, im Sonar-Boot in der Kuppel.
func _character(id: int) -> Character:
	match GameManager.minigame_id:
		"brueckenbauer":
			return _game.spuren[_game.lane_of(id)].characters[id]
		"showdown", "ritterturnier":
			return _game._characters[id]
		"mongo_fighters":
			return _game._views[id].character
		"uboot_sonar":
			return _game._subs[id]["character"]
	return _game._avatars.get_avatar(id).character


func _leave(id: int) -> void:
	var player: Dictionary = NetworkManager.players[id]
	NetworkManager.players.erase(id)
	GameManager._on_player_left(id, player)


## Rangliste mit sortierten Plätzen.
func _places() -> Array:
	return _ranking.map(func(group: Array) -> Array:
		var ids := group.duplicate()
		ids.sort()
		return ids)


## Platz je festem Team nach der Rundenwertung.
func _team_places() -> Dictionary:
	var places := {}
	for row: Dictionary in GameManager.team_results:
		places[row["team"]] = row["place"]
	return places


# --- Auswahl und Ladescreen ----------------------------------------------------------------------------

func _test_infos() -> void:
	var variants: Array = []
	var uneven: Array = []
	for info in MinigameRegistry.all_infos():
		if info.team_match_variant:
			variants.append(info.id)
			_check(info.supports_solo and not info.supports_teams, info.id + ": ohne Team-Modus nicht mehr nur solo")
			for count in range(1, 13):
				_check(info.team_counts_for(count).is_empty(), "%s: Teams ohne Team-Modus bei %d Spielern" % [info.id, count])
			_check(info.fits_teams([1, 5] as Array[int]) and info.fits_teams([4, 1, 1] as Array[int]), info.id + " lehnt ungleiche Teams ab")
			_check(info.has_team_match_teams([3, 3] as Array[int]) and info.has_team_match_teams([1, 1, 1] as Array[int]), info.id + ": gleich große Teams spielen einzeln")
			_equal(info.has_team_match_teams([5, 1] as Array[int]), info.team_variant_diff >= MinigameInfo.MAX_DIFF, info.id + ": 5 gegen 1")
			_check(LoadingClip.team_tip_source(info.id) != "", info.id + ": kein Kurztext für Teams")
		if info.uneven_team_match:
			uneven.append(info.id)
			_check(info.supports_teams and not info.uneven_teams, info.id + ": ungleiche Teams doppelt oder ohne Teams")
			_check(info.fits_teams([3, 2] as Array[int]) and info.fits_teams([3, 4] as Array[int]) and info.fits_teams([3, 2, 2] as Array[int]),
					info.id + " kommt mit 3/2, 3/4 oder 3/2/2 nicht")
			_check(not info.fits_teams([4, 2] as Array[int]) and not info.fits_teams([2, 1] as Array[int]), info.id + " kommt mit 4/2 oder 2/1")
			for count in [5, 7, 11]: # ohne Team-Modus weiter solo
				_check(info.team_counts_for(count).is_empty(), "%s: Teams ohne Team-Modus bei %d Spielern" % [info.id, count])
	variants.sort()
	uneven.sort()
	_equal(variants, VARIANTS as Array, "Minispiele mit Team-Variante")
	_equal(uneven, UNEVEN as Array, "für ungleiche Teams freigeschaltet")
	_done += 1


func _test_round_setup() -> void:
	for id in VARIANTS:
		var info := MinigameRegistry.get_info(id)
		# Feste Teams 0, 2 und 3, eines davon mit nur einem Spieler; wo das nicht fair wäre, gleich große
		var any := info.team_variant_diff >= MinigameInfo.MAX_DIFF
		await _begin(id, [0, 0, 0, 2, 3, 3] if any else [0, 0, 2, 2, 3, 3])
		_equal(GameManager.teams.map(func(team: Array) -> int: return team.size()), [3, 1, 2] if any else [2, 2, 2], id + ": Teams")
		_check(_game.is_team_mode() and not GameManager.is_average_round(), id + ": zählt noch im Durchschnitt")
		_equal(Teams.team_name(1), "Team Violett", id + ": Name des zweiten Teams")
		for player in range(1, 7):
			var band: MeshInstance3D = _character(player).get_node_or_null("Model/Head/Headband")
			_check(band != null and band.visible and (band.material_override as StandardMaterial3D).albedo_color.is_equal_approx(
					Color(Teams.team_color(_game.get_team_of(player)), (band.material_override as StandardMaterial3D).albedo_color.a)),
					"%s: Spieler %d ohne Stirnband in Teamfarbe" % [id, player])
		var tip := LoadingClip.tip_bbcode(info, null, true)
		_check(tip == LoadingClip.markup(LoadingClip.team_tip_source(id)) and tip != LoadingClip.tip_bbcode(info, null), id + ": Ladescreen ohne Team-Regel")
		await _end()
		# Ohne Team-Modus: solo, wie immer
		await _begin(id, [], 6)
		_check(GameManager.teams.is_empty() and not _game.is_team_mode() and not GameManager.team_drawn, id + ": Teams ohne Team-Modus")
		# (im Verstecken trägt der Sucher ein rotes)
		var plain: MeshInstance3D = _character(2).get_node_or_null("Model/Head/Headband")
		_check(plain == null or not plain.visible or id == "verstecken" and _game._seekers == [2], id + ": Stirnband ohne Teams")
		await _end()
	_done += 1


# --- Woolblock -----------------------------------------------------------------------------------------

func _test_woolblock_rules() -> void:
	var teams := [[1, 2, 3], [4], [5, 6]]
	_equal(Rules.standing_teams(teams, [3, 6]), [0, 2] as Array[int], "Teams, die noch stehen")
	_check(not Rules.resolve_team_round(teams, [1, 2, 4], [1, 4])["over"], "Ende, obwohl zwei Teams stehen")
	_check(Rules.resolve_team_round(teams, [1, 2, 4], [1, 2]) == { "over": true, "winners": [1, 2] }, "kein Ende mit einem Team")
	_check(Rules.resolve_team_round(teams, [1, 4], []) == { "over": true, "winners": [1, 4] }, "alle gefallen")
	_check(Rules.resolve_team_round(teams, [1, 4], [1, 4], true) == { "over": true, "winners": [1, 4] }, "letzte Runde überstanden")
	# Es zählt das Mitglied, das am längsten steht, nicht wie viele es waren
	_equal(Rules.team_scores(teams, { 1: 2, 2: 2, 3: 5, 5: 6, 6: 1 }, [4]), [5.0, Rules.WIN_SCORE, 6.0], "Wertung je Team")
	_done += 1


## Eine Runde ohne Wartezeit: Diese Spieler stürzen.
func _wool_round(fallen: Array[int]) -> void:
	_game._begin_round()
	_game._countdown = 0.0
	_game._server_tick(0.0)
	_game._eliminate(fallen)
	_game._server_tick(_game.HOLD_TIME + 0.1)


func _wool_result() -> void:
	await get_tree().create_timer(_game.END_DELAY + 0.3).timeout


func _test_woolblock() -> void:
	# 3 gegen 1 gegen 2; der Einzelne gewinnt gegen die Übermacht
	await _begin("woolblock", [0, 0, 0, 1, 2, 2])
	_wool_round([1, 5])
	_check(_game._phase == _game.Phase.BETWEEN, "Woolblock: Ende, obwohl alle Teams stehen")
	_game._update_hud()
	_check(_game._status_label.text.contains("Team Gold: 2") and _game._status_label.text.contains("Team Violett: 1") \
			and _game._status_label.text.contains("▸ Team Gold"), "Woolblock: Anzeige „%s“" % _game._status_label.text)
	_check(_game._hint_label.text.contains("dein Team ist noch dabei"), "Woolblock: Hinweis „%s“" % _game._hint_label.text)
	_wool_round([6])
	_check(_game._phase == _game.Phase.BETWEEN, "Woolblock: Ende mit zwei Teams")
	_wool_round([2, 3])
	_check(_game._phase == _game.Phase.OVER, "Woolblock: kein Ende, obwohl nur ein Team steht")
	_equal(_game._center_label.text, "Team Türkis gewinnt!", "Woolblock: Siegtext")
	await _wool_result()
	_equal(_places(), [[4], [1, 2, 3], [5, 6]], "Woolblock: Rangliste")
	_equal(_team_places(), { 1: 1, 0: 2, 2: 3 }, "Woolblock: Teamwertung")
	_check(GameManager.team_results.all(func(r: Dictionary) -> bool: return r["average"] < 0.0), "Woolblock: Durchschnitt statt Teamwertung")
	_equal(GameManager.round_results.filter(func(r: Dictionary) -> bool: return r["id"] in [1, 2, 3]).map(
			func(r: Dictionary) -> int: return r["points"]), [7, 7, 7], "Woolblock: auch wer früh fiel, bekommt die Punkte seines Teams")
	await _end()
	# Ein Team hält zu zweit durch: Es ist vorbei, obwohl noch zwei Spieler stehen
	await _begin("woolblock", [0, 0, 1])
	_wool_round([3])
	_check(_game._phase == _game.Phase.OVER, "Woolblock: Team spielt gegen sich selbst weiter")
	_equal(_game._center_label.text, "Team Gold gewinnt!", "Woolblock: Siegtext mit zwei Überlebenden")
	await _end()
	_done += 1


func _test_woolblock_ties() -> void:
	# Die Letzten beider Teams stürzen in derselben Runde: geteilter Sieg
	await _begin("woolblock", [0, 0, 1, 1])
	_wool_round([1])
	_wool_round([2, 3, 4])
	_equal(_game._phase, _game.Phase.OVER, "Woolblock: alle gefallen")
	_check(_game._center_label.text.contains("Team Gold & Team Türkis gewinnen!"), "Woolblock: Text bei Gleichstand „%s“" % _game._center_label.text)
	await _wool_result()
	_equal(_places(), [[1, 2, 3, 4]], "Woolblock: alle gefallen, Rangliste")
	await _end()
	# Zeitlimit: Wer noch steht, gewinnt gemeinsam, Team Violett ist raus
	await _begin("woolblock", [0, 1, 2])
	_wool_round([3])
	_game.force_finish()
	_equal(_places(), [[1, 2], [3]], "Woolblock: Zeitlimit")
	await _end()
	_done += 1


func _test_woolblock_leave() -> void:
	await _begin("woolblock", [0, 0, 1, 1])
	_game._begin_round()
	_leave(3)
	_equal(_game._phase, _game.Phase.COUNTDOWN, "Woolblock: Weggang beendet, obwohl beide Teams stehen")
	_leave(4)
	_equal(_game._phase, _game.Phase.OVER, "Woolblock: ganzes Team weg")
	_equal(_game._center_label.text, "Team Gold gewinnt!", "Woolblock: Siegtext nach Weggang")
	await _wool_result()
	_equal(_team_places(), { 0: 1, 1: 0 }, "Woolblock: Teamwertung nach Weggang")
	await _end()
	# Der Letzte von Türkis geht, während die Stürze laufen, Gold ist schon komplett gestürzt
	await _begin("woolblock", [0, 0, 1, 1])
	_wool_round([3])
	_game._begin_round()
	_game._countdown = 0.0
	_game._server_tick(0.0)
	_game._eliminate([1, 2] as Array[int])
	_leave(4)
	_game._server_tick(_game.HOLD_TIME + 0.1)
	await _wool_result()
	_equal(_places().front(), [1, 2], "Woolblock: Weggang während der Stürze")
	await _end()
	_done += 1


func _test_woolblock_solo() -> void:
	await _begin("woolblock", [], 4)
	_wool_round([1])
	_wool_round([2])
	_equal(_game._phase, _game.Phase.BETWEEN, "Woolblock solo: endet mit zwei Spielern")
	_game._update_hud()
	_check(_game._status_label.text.contains("2 von 4 übrig"), "Woolblock solo: Anzeige „%s“" % _game._status_label.text)
	_wool_round([4])
	_equal(_game._center_label.text, "Spieler 3 gewinnt!", "Woolblock solo: Siegtext")
	await _wool_result()
	_equal(_places(), [[3], [4], [2], [1]], "Woolblock solo: Rangliste")
	await _end()
	_done += 1


# --- Heiße Kartoffel -------------------------------------------------------------------------------------

## Alle weit auseinander (je 5 m), damit sich niemand zufällig berührt.
func _spread() -> void:
	for id: int in _game._avatars.avatars:
		_put(id, Vector3(5.0 * id - 20.0, 0.05, 10.0))


func _put(id: int, pos: Vector3) -> void:
	_game._avatars.get_avatar(id).global_position = pos
	_game._avatars._latest[id] = [pos, 0.0, "idle", 0.0]


## Diesem Spieler die Kartoffel geben, mit langer Lunte und so, dass er sie gleich weitergeben darf.
func _give(id: int, k := 0) -> void:
	_game._set_holder(k, id, -1)
	_game._spuds[k].fuse_total = 100.0
	_game._spuds[k].fuse = 100.0
	_game._spuds[k].pass_time = 1.0


func _explode(id: int, k := 0) -> void:
	_give(id, k)
	_game._spuds[k].fuse = 0.0
	_game._server_spud(k, 0.01)


func _test_potato_pass() -> void:
	await _begin("hot_potato", [0, 0, 0, 1, 1])
	_spread()
	_give(1)
	_put(2, _game._avatars.get_avatar(1).global_position + Vector3(0.5, 0, 0))
	_game._server_spud(0, 0.1)
	_equal(_game._spuds[0].holder, 1, "Kartoffel: Mitspieler nimmt sie")
	# Gegner weiter weg als der Mitspieler, aber in Reichweite
	_put(4, _game._avatars.get_avatar(1).global_position + Vector3(-1.5, 0, 0))
	_game._server_spud(0, 0.1)
	_equal(_game._spuds[0].holder, 4, "Kartoffel: Gegner nimmt sie nicht")
	# Freund und Feind
	for id in range(1, 6):
		var ring: MeshInstance3D = _game._avatars.get_avatar(id).character.get_node_or_null("TeamRing")
		_check(ring != null and (ring.material_override as StandardMaterial3D).albedo_color == Teams.team_color(_game.get_team_of(id)),
				"Kartoffel: Spieler %d ohne Ring in Teamfarbe" % id)
	_give(1)
	_game._update_hud(0.1)
	_check(_game._warn_label.text.contains("Gegner"), "Kartoffel: Warnung „%s“" % _game._warn_label.text)
	_check(_game._hint_label.text.contains("einen Gegner berühren"), "Kartoffel: Hinweis „%s“" % _game._hint_label.text)
	var shown: String = _game._status_label.text.replace("\u00a0", " ")
	_check(shown.contains("Team Gold 3") and shown.contains("Team Türkis 2"),
			"Kartoffel: Anzeige „%s“" % _game._status_label.text)
	# Bots: der Träger läuft zum Gegner statt zum näheren Mitspieler, niemand flieht vor dem eigenen Team
	_spread()
	_put(2, Vector3(-14, 0.05, 10))
	_put(4, Vector3(-15, 0.05, 0))
	_put(5, Vector3(15, 0.05, 0))
	_check(_game._bot_brain(Vector3(-15, 0.05, 10)).y < -0.9, "Kartoffel: Bot jagt den Mitspieler")
	_give(2)
	_equal(_game._nearest_holder(Vector3.ZERO), null, "Kartoffel: Bot flieht vor dem eigenen Team")
	await _end()
	_done += 1


func _test_potato_end() -> void:
	await _begin("hot_potato", [0, 0, 0, 1, 2, 2])
	_spread()
	_explode(1)
	_check(_game._center_label.text.contains("dein Team ist noch dabei"), "Kartoffel: Text für den Ausgeschiedenen „%s“" % _game._center_label.text)
	_explode(5)
	_explode(2)
	_check(not _game._game_over, "Kartoffel: endet mit drei Teams")
	_explode(6)
	_check(not _game._game_over, "Kartoffel: endet mit zwei Teams")
	_explode(3)
	_check(_game._game_over, "Kartoffel: Das letzte Team spielt weiter")
	_equal(_game._center_label.text, "Team Türkis gewinnt!", "Kartoffel: Siegtext")
	_game.finish_now()
	_equal(_places(), [[4], [1, 2, 3], [5, 6]], "Kartoffel: Rangliste")
	_equal(_team_places(), { 1: 1, 0: 2, 2: 3 }, "Kartoffel: Teamwertung")
	await _end()
	# Drei gegen zwei: Ende, obwohl noch drei Spieler da sind
	await _begin("hot_potato", [0, 0, 0, 1, 1])
	_spread()
	_explode(4)
	_explode(5)
	_check(_game._game_over and _game._center_label.text == "Team Gold gewinnt!", "Kartoffel: Ende mit drei Siegern „%s“" % _game._center_label.text)
	await _end()
	# Zeitlimit: Alle Teams, die noch jemanden haben, teilen sich den Sieg
	await _begin("hot_potato", [0, 0, 1, 1, 2])
	_spread()
	_explode(5)
	_game.force_finish()
	_equal(_places(), [[1, 2, 3, 4], [5]], "Kartoffel: Zeitlimit")
	await _end()
	_done += 1


## Vier Teams und die langen Texte passen auf 1280 Bildpunkte, ohne einen Teamnamen zu zerreißen.
func _test_potato_layout() -> void:
	for language: String in ["de", "en"]:
		Languages.apply(language)
		await _begin("hot_potato", [0, 1, 2, 3, 0, 1, 2, 3, 0, 1, 2, 3])
		_spread()
		_explode(1)
		_game._update_hud(0.01)
		await _frames(2)
		var status: Label = _game._status_label
		_equal(status.get_line_count(), 2, "Kartoffel %s: Zeilen der Teams und der Kartoffel „%s“" % [language, status.text])
		var center: Label = _game._center_label
		_check(center.size.x <= 860.0 and center.get_line_count() == 2, "Kartoffel %s: Text in der Mitte %.0f breit, %d Zeilen" % [language, center.size.x, center.get_line_count()])
		await _end()
	Languages.apply("de")
	_done += 1


func _test_potato_leave() -> void:
	await _begin("hot_potato", [0, 0, 0, 1, 1])
	_spread()
	_give(4)
	_leave(4)
	_check(not _game._game_over and _game._spuds[0].holder == -1, "Kartoffel: Träger geht")
	_leave(5)
	_check(_game._game_over, "Kartoffel: ganzes Team weg, läuft weiter")
	_equal(_game._center_label.text, "Team Gold gewinnt!", "Kartoffel: Siegtext nach Weggang")
	_game.finish_now()
	_equal(_team_places(), { 0: 1, 1: 0 }, "Kartoffel: Teamwertung nach Weggang")
	await _end()
	_done += 1


## „Doppelt heiß“: Nie dürfen zwei Kartoffeln so liegen, dass ein Träger keinen Abnehmer mehr finden kann.
func _test_potato_double() -> void:
	await _begin("hot_potato", [0, 0, 0, 1, 1], 0, "doppelt_heiss")
	_equal(_game._spuds.size(), 2, "Doppelt heiß: zwei Kartoffeln")
	_equal(_game._fewest_foes(), 2, "Doppelt heiß: wenigste Gegner")
	_spread()
	_game._spuds[1].pause = 0.0
	_game._server_spud(1, 0.01)
	_check(_game._spuds[1].holder > 0, "Doppelt heiß: 3 gegen 2 ohne zweite Kartoffel")
	_give(4, 0)
	_give(1, 1)
	_explode(4, 0) # jetzt 3 gegen 1
	_equal(_game._fewest_foes(), 1, "Doppelt heiß: 3 gegen 1")
	_give(5, 0)
	_give(1, 1)
	_game._drop_second()
	_check(_game._spuds[0].holder == 5 and _game._spuds[1].holder == -1, "Doppelt heiß: Der Einzelne nimmt niemandem die zweite ab")
	for i in 20:
		_game._server_spud(1, 1.0)
	_equal(_game._spuds[1].holder, -1, "Doppelt heiß: zweite Kartoffel kommt bei 3 gegen 1 wieder")
	await _end()
	_done += 1


func _test_potato_practice() -> void:
	await _begin("hot_potato", [0, 0, 0, 0, 1])
	var ids: Array[int] = [1, 2, 3, 4, 5]
	_equal(_game._practice_takers(ids, 3), [1, 2, 3] as Array[int], "Probe: drei gegen den Einzelnen")
	_equal(_game._practice_takers([5, 1, 2, 3, 4] as Array[int], 3), [5] as Array[int], "Probe: Der Einzelne hat eine, sein Gegner findet keinen Abnehmer")
	await _end()
	await _begin("hot_potato", [], 5)
	_equal(_game._practice_takers(ids, 3), [1, 2, 3] as Array[int], "Probe solo")
	_equal(_game._practice_takers(ids, 9), [1, 2, 3, 4] as Array[int], "Probe solo: einer bleibt immer frei")
	await _end()
	_done += 1


func _test_potato_solo() -> void:
	await _begin("hot_potato", [], 5)
	_spread()
	_give(1)
	_put(2, _game._avatars.get_avatar(1).global_position + Vector3(0.5, 0, 0))
	_put(4, _game._avatars.get_avatar(1).global_position + Vector3(-1.5, 0, 0))
	_game._server_spud(0, 0.1)
	_equal(_game._spuds[0].holder, 2, "Kartoffel solo: der Nächste nimmt sie")
	_check(_game._avatars.get_avatar(1).character.get_node_or_null("TeamRing") == null, "Kartoffel solo: Ring ohne Teams")
	_give(1)
	_game._update_hud(0.1)
	_check(_game._warn_label.text == "Du hast die Kartoffel – berühr jemanden!" and _game._status_label.text.begins_with("Noch 5 im Spiel"),
			"Kartoffel solo: Texte „%s“, „%s“" % [_game._warn_label.text, _game._status_label.text])
	_spread()
	for id in [3, 1, 5]:
		_explode(id)
	_check(not _game._game_over, "Kartoffel solo: endet mit zwei Spielern")
	_explode(2)
	_equal(_game._center_label.text, "Spieler 4 gewinnt!", "Kartoffel solo: Siegtext")
	_game.finish_now()
	_equal(_places(), [[4], [2], [5], [1], [3]], "Kartoffel solo: Rangliste")
	await _end()
	await _begin("hot_potato", [], 5, "doppelt_heiss")
	_equal(_game._fewest_foes(), 4, "Doppelt heiß solo: alle anderen sind Gegner")
	_game._alive.assign([1, 2, 3])
	_give(1, 0)
	_give(2, 1)
	_game._drop_second()
	_equal(_game._spuds[1].holder, 2, "Doppelt heiß solo: zu dritt bleiben beide")
	_game._alive.assign([1, 2])
	_game._drop_second()
	_equal(_game._spuds[1].holder, -1, "Doppelt heiß solo: zu zweit bleibt eine")
	await _end()
	_done += 1


# --- Jump and Run ----------------------------------------------------------------------------------------

func _tick() -> void:
	_game._clock += 0.1
	_game._server_tick(0.1)


func _arrive(ids: Array) -> void:
	for id: int in ids:
		var avatar: PlayerAvatar = _game._avatars.get_avatar(id)
		var center: Vector2 = _game._builder.finish_rect.get_center()
		avatar.global_position = Vector3(center.x, _game._builder.finish_y, center.y)
		avatar.anim = "idle"
		_tick()


func _run_out() -> void:
	for i in 40:
		_tick()


func _time_up() -> void:
	_game._clock = _game.TIME_LIMIT
	_run_out()


func _test_jump_average() -> void:
	# 3 gegen 2: Gold auf 2, 3 und 4 (Schnitt 3), Türkis auf 1 und 5 (Schnitt 3): Gleichstand, die Größe zählt nicht
	await _begin("jump_and_run", [0, 0, 0, 1, 1])
	_equal(_game._team_places(), [3.0, 3.0], "Jump and Run: Stand am Start")
	_arrive([4, 1, 2, 3])
	_equal(_game._team_places(), [3.0, 3.0], "Jump and Run: Schnitt 3/2")
	_run_out()
	_equal(_places(), [[1, 2, 3, 4, 5]], "Jump and Run: gleicher Schnitt")
	await _end()
	# Einer gegen drei: Der Einzelne auf Platz 2 schlägt 1, 3 und 4 (Schnitt 2,67), obwohl der Schnellste dort ist
	await _begin("jump_and_run", [0, 0, 0, 1])
	_arrive([1, 4, 2])
	_check(_game._end_timer >= 0.0, "Jump and Run: läuft weiter, obwohl nur noch einer unterwegs ist")
	_equal(_game._center_label.text, "Team Türkis gewinnt!", "Jump and Run: Siegtext")
	_game._update_hud()
	_equal(_game._board._teams.map(func(t: Dictionary) -> Array: return [t["team"], t["value"]]), [[1, "Ø 2,0"], [0, "Ø 2,7"]], "Jump and Run: Tafel")
	_run_out()
	_equal(_places(), [[4], [1, 2, 3]], "Jump and Run: einer gegen drei")
	_equal(_team_places(), { 1: 1, 0: 2 }, "Jump and Run: Teamwertung")
	await _end()
	# Nicht alle im Ziel: Der Fortschritt bestimmt die übrigen Plätze, gleich weit teilt sich die Mitte
	await _begin("jump_and_run", [0, 0, 1, 1])
	_game._progress = { 1: 0.0, 2: 20.0, 3: 20.0, 4: 5.0 }
	_arrive([1])
	_equal(_game._team_places(), [1.75, 3.25], "Jump and Run: Plätze nach Fortschritt")
	_time_up()
	_check(_game._center_label.text.begins_with("Zeit um!") and _game._center_label.text.ends_with("Team Gold gewinnt!"),
			"Jump and Run: Text nach Ablauf „%s“" % _game._center_label.text)
	_equal(_places(), [[1, 2], [3, 4]], "Jump and Run: Zeitlimit")
	await _end()
	_done += 1


func _test_jump_leave() -> void:
	# Der Letzte von Gold geht: Er zieht den Schnitt nicht herunter, zählt aber auch nicht als Platz
	await _begin("jump_and_run", [0, 0, 1, 1])
	_arrive([1, 3])
	_leave(2)
	_tick()
	_equal(_game._team_places(), [1.0, 2.5], "Jump and Run: Schnitt ohne den Weggegangenen")
	_run_out()
	_equal(_team_places(), { 0: 1, 1: 2 }, "Jump and Run: Teamwertung nach Weggang")
	await _end()
	# Der Sieger geht nach dem Zieleinlauf: Die anderen rücken auf
	await _begin("jump_and_run", [0, 0, 1, 1])
	_arrive([1])
	_leave(1)
	_arrive([3, 4])
	_equal(_game._team_places(), [3.0, 1.5], "Jump and Run: Weggang nach dem Ziel")
	await _end()
	# Ein ganzes Team geht: hinter allen, auch wenn der Rest nie ankommt
	await _begin("jump_and_run", [0, 0, 1])
	_leave(3)
	_equal(_game._team_places(), [1.5, 4.0], "Jump and Run: Team ohne Spieler")
	_game._update_hud()
	_equal(_game._board._teams[-1]["value"], "weg", "Jump and Run: Tafel ohne das Team")
	_time_up()
	_equal(_team_places(), { 0: 1, 1: 0 }, "Jump and Run: Teamwertung ohne das Team")
	await _end()
	_done += 1


func _test_jump_solo() -> void:
	await _begin("jump_and_run", [], 4)
	_arrive([2, 4, 1])
	_equal(_game._center_label.text, "Rennen vorbei!", "Jump and Run solo: Meldung")
	_game._update_hud()
	_check(_game._board._teams.is_empty(), "Jump and Run solo: Teams auf der Tafel")
	_run_out()
	_equal(_places(), [[2], [4], [1], [3]], "Jump and Run solo: Rangliste")
	await _end()
	_done += 1


# --- Brückenbauer ------------------------------------------------------------------------------------------

func _add(kind: int, a: Vector2i, b: Vector2i) -> PackedInt32Array:
	return PackedInt32Array([Bridge.ADD, kind, a.x, a.y, b.x, b.y])


func _all_of(plan: PackedInt32Array) -> PackedInt32Array:
	return PackedInt32Array([Bridge.ADD]) + plan


## Runde auf der Waldschlucht, der Takt steht.
func _bridge(picks: Array, count := 0) -> void:
	await _begin("brueckenbauer", picks, count)
	if _game.map["id"] != "wald": # die Saat würfelt der GameManager selbst; hier zählt nur, dass jeder Lauf gleich ist
		_game.map = Bridge.MAPS[0]
		for spur in _game.spuren.values():
			spur.map = _game.map
		if _game._bau:
			_game._bau._map = _game.map


## Bauzeit vorbei und die Kolonne ganz durch.
func _drive_through() -> void:
	_game._server_end_build()
	_run_convoy()


func _run_convoy() -> void:
	for spur in _game.spuren.values():
		for i in ceili(_game._drive_end / 0.2) + 1:
			spur.animate(i * 0.2)
	_game._update_hud()
	_check(not _game._winner_label or not _game._winner_label.visible, "Brücke: Siegtext vor dem Ende der Kolonne")
	_game._drive_time = _game._drive_end
	_game._update_hud()


## Alle Brücken zeigen (sonst sind die vor der eigenen ausgeblendet).
func _look_at_all() -> void:
	_game._view = -1
	_game._place_camera(1.0)


func _bridge_over() -> void:
	_game._drive_time = _game._drive_end + _game.END_DELAY
	_game._tick_drive(0.01)


## Eine Änderung am gemeinsamen Plan geht ganz oder gar nicht.
func _test_bridge_edits() -> void:
	var map: Dictionary = Bridge.MAPS[0]
	var empty := PackedInt32Array()
	var road := _add(Bridge.Kind.ROAD, Vector2i(0, 0), Vector2i(1, 0))
	var one := Bridge.edited(map, empty, road)
	_equal(Bridge.count(one), 1, "Brücke: ein Teil")
	_equal(Bridge.edited(map, one, _add(Bridge.Kind.WOOD, Vector2i(1, 0), Vector2i(0, 0))), PackedInt32Array([Bridge.Kind.WOOD, 0, 0, 1, 0]), "Brücke: ersetzen")
	_equal(Bridge.edited(map, one, PackedInt32Array([Bridge.REMOVE, 0, 1, 0, 0, 0])), empty, "Brücke: abreißen")
	_equal(Bridge.edited(map, one, PackedInt32Array([Bridge.REMOVE, 0, 1, 0, 2, 0])), one, "Brücke: abreißen, was schon weg ist")
	for bad: PackedInt32Array in [PackedInt32Array(), PackedInt32Array([1]), PackedInt32Array([1, 0, 0]), PackedInt32Array([7, 0, 1, 0, 2, 0]),
			_add(9, Vector2i(1, 0), Vector2i(2, 0)), _add(Bridge.Kind.ROAD, Vector2i(1, 0), Vector2i(900, 0)),
			road + PackedInt32Array([Bridge.Kind.WOOD, 1, 0, 1, 0])]:
		_equal(Bridge.edited(map, one, bad), one, "Brücke: Unsinn %s" % [bad])
	# Zu teuer: gar nichts davon
	var poor := map.duplicate()
	poor["budget"] = Bridge.cost(one) + 100
	_equal(Bridge.edited(poor, one, _all_of(Bridge.bot_plan(map, 1))), one, "Brücke: über dem Budget")
	_done += 1


## Ein Team, eine Brücke, ein Budget; das andere Team merkt nichts davon.
func _test_bridge_together() -> void:
	await _bridge([0, 0, 0, 2])
	_equal(_game.lanes, [0, 1] as Array[int], "Brücke: Spuren")
	_equal(_game.spuren[0].characters.keys().size(), 3, "Brücke: Figuren neben der Brücke")
	_equal(_game.lane_name(1), "Team Violett", "Brücke: Name der zweiten Spur")
	_equal(_game.lane_color(1), Teams.fixed_color(2), "Brücke: Farbe der zweiten Spur")
	var plan := Bridge.bot_plan(_game.map, 1)
	var half := plan.size() / Bridge.FIELDS / 2 * Bridge.FIELDS
	_game.server_edit(2, 1, _all_of(plan.slice(0, half)))
	_equal(_game._bau.current_plan(), plan.slice(0, half), "Brücke: Teile des Mitspielers beim Host")
	_equal(_game.spuren[0].plan, plan.slice(0, half), "Brücke: Teile des Mitspielers im Bild")
	_game._bau._change(plan, _all_of(plan.slice(half)))
	_equal(_game._plans[0], plan, "Brücke: beide Hälften beim Server")
	_check(_game._bau._waiting.is_empty(), "Brücke: eigene Änderung ohne Antwort")
	_equal(_game._bau._left(), _game.map["budget"] - Bridge.cost(plan), "Brücke: gemeinsames Geld")
	_equal(_game._plans[1], PackedInt32Array(), "Brücke: Plan des Gegners")
	_game.server_edit(4, 1, _add(Bridge.Kind.ROAD, Vector2i(0, 0), Vector2i(1, 0)))
	_equal(_game._bau.current_plan(), plan, "Brücke: Gegner baut mit")
	_game.server_plan(1, PackedInt32Array())
	_equal(_game._plans[0], plan, "Brücke: ganzer Plan eines Einzelnen überschreibt das Team")
	_game.server_edit(99, 1, _add(Bridge.Kind.ROAD, Vector2i(0, 0), Vector2i(1, 0)))
	_equal(_game._plans.size(), 2, "Brücke: Fremder baut mit")
	# Abreißen, was ein anderer gebaut hat
	_game.server_edit(3, 1, PackedInt32Array([Bridge.REMOVE]) + plan.slice(0, Bridge.FIELDS))
	_equal(_game._bau.current_plan(), plan.slice(Bridge.FIELDS), "Brücke: Mitspieler reißt ab")
	await _end()
	_done += 1


## Zwei bauen gleichzeitig: Eigene Änderungen sind sofort da und bleiben, bis der Server geantwortet hat; gilt eine nicht, verschwindet sie.
func _test_bridge_race() -> void:
	await _bridge([0, 0, 1])
	var bau: Bau = _game._bau
	var mine := _add(Bridge.Kind.ROAD, Vector2i(0, 0), Vector2i(1, 0))
	var other := _add(Bridge.Kind.WOOD, Vector2i(0, 0), Vector2i(1, 1))
	# Wie auf einem Client: gebaut, aber noch keine Antwort
	bau._edit_number = 5
	bau._waiting = [[5, mine]]
	bau._show_plan(mine.slice(1), 1)
	bau.receive(other.slice(1), 2, 40)
	_equal(bau.current_plan(), other.slice(1) + mine.slice(1), "Brücke: eigenes Teil vor der Antwort weg")
	bau.receive(other.slice(1) + mine.slice(1), 1, 5)
	_check(bau._waiting.is_empty() and Bridge.count(bau.current_plan()) == 2 and bau._message == "", "Brücke: Antwort nicht übernommen")
	# Der Server hat es abgelehnt
	bau._waiting = [[6, _add(Bridge.Kind.WOOD, Vector2i(1, 0), Vector2i(2, 0))]]
	bau.receive(other.slice(1), 1, 6)
	_equal(bau.current_plan(), other.slice(1), "Brücke: abgelehntes Teil bleibt stehen")
	_equal(bau._message, "Zu wenig Geld", "Brücke: Meldung")
	# Die eigene Probefahrt läuft weiter, wenn jemand baut, danach ist alles da
	bau.toggle_test()
	_check(bau._test_time >= 0.0, "Brücke: keine Probefahrt")
	bau.receive(other.slice(1) + mine.slice(1), 2, 41)
	_check(bau._test_time >= 0.0 and _game.spuren[0].plan == other.slice(1), "Brücke: Probefahrt abgebrochen oder verändert")
	bau._stop_test()
	_equal(_game.spuren[0].plan, other.slice(1) + mine.slice(1), "Brücke: nach der Probefahrt")
	# Wer an einem Stück zieht, das ein anderer abreißt, zieht nicht ins Leere
	bau._from = Vector2i(1, 1)
	bau.receive(mine.slice(1), 2, 42)
	_equal(bau._from, Bau.NONE, "Brücke: Zug an einem abgerissenen Stück")
	await _end()
	_done += 1


func _test_bridge_mates() -> void:
	await _bridge([0, 0, 1])
	_equal(_game._bau._money.label, "Geld eures Teams", "Brücke: Anzeige des Gelds")
	_game._rpc_pointer(Vector2(INF, 0), Vector2i.ZERO, 0)
	_game._rpc_pointer(Vector2.ONE, Vector2i.ZERO, 99)
	_check(_game._bau._mates.is_empty(), "Brücke: Zeiger mit Unsinn")
	_game._to_team(0, 2, &"_rpc_mate_pointer", 2, Vector2(3, 1), Bau.NONE, 1)
	_check(_game._bau._mates.has(2), "Brücke: Zeiger des Mitspielers fehlt")
	_game._to_team(1, -1, &"_rpc_mate_pointer", 3, Vector2(3, 1), Bau.NONE, 1)
	_check(not _game._bau._mates.has(3), "Brücke: Zeiger des Gegners verrät seine Brücke")
	_leave(2)
	_check(_game._bau._mates.is_empty(), "Brücke: Zeiger eines Weggegangenen")
	await _end()
	# Allein im Team
	await _bridge([0, 1, 1])
	_equal(_game._bau._money.label, "Geld deines Teams", "Brücke allein: Anzeige des Gelds")
	await _end()
	_done += 1


## Es zählt die Brücke des Teams, nicht wie viele daran gebaut haben.
func _test_bridge_score() -> void:
	await _bridge([0, 0, 0, 1, 2, 2])
	var good := Bridge.bot_plan(_game.map, 1)
	_game.server_edit(1, 1, _add(Bridge.Kind.ROAD, Vector2i(0, 0), Vector2i(1, 0)))
	_game.server_edit(4, 1, _all_of(good))
	_drive_through()
	_check(_game.spuren[1].result["crossed"] > _game.spuren[0].result["crossed"], "Brücke: Vergleich taugt nichts")
	_check(_game._winner_label.visible, "Brücke: kein Siegtext")
	_equal(_game._winner_label.text, "Team Türkis gewinnt!", "Brücke: Siegtext")
	_equal(_game._board.rows.map(func(r: Dictionary) -> String: return r["name"]), ["Team Türkis", "Team Gold", "Team Violett"], "Brücke: Tafel")
	_equal(_game._board.rows.map(func(r: Dictionary) -> bool: return r["own"]), [false, true, false], "Brücke: eigene Zeile")
	_bridge_over()
	_equal(_places(), [[4], [1, 2, 3], [5, 6]], "Brücke: Rangliste")
	_equal(_team_places(), { 0: 2, 1: 1, 2: 3 }, "Brücke: Teamwertung")
	await _end()
	# Englisch
	Languages.apply("en")
	await _bridge([0, 1])
	for team in 4:
		var label := tr(Teams.fixed_name(team))
		_check(ThemeDB.fallback_font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, _game._board.name_size(label)).x <= _game._board.NAME_WIDTH,
				"Brücke: „%s“ passt nicht in die Tafel" % label)
	_check(_game._board.name_size("Team Turquoise") < 15, "Brücke: Prüfung der Namen misst nichts")
	_game.server_edit(1, 1, _all_of(good))
	_drive_through()
	_equal(_game._winner_label.text, "Team Gold wins!", "Brücke: Siegtext englisch")
	await _end()
	Languages.apply("de")
	_done += 1


func _test_bridge_end() -> void:
	# Gleiche Brücken: geteilter Platz, egal wie groß die Teams sind
	await _bridge([0, 0, 0, 1, 2])
	var good := Bridge.bot_plan(_game.map, 1)
	_game.server_edit(1, 1, _all_of(good))
	_game.server_edit(4, 1, _all_of(good))
	_drive_through()
	_equal(_game._winner_label.text, "Team Gold & Team Türkis gewinnen!", "Brücke: zwei Sieger")
	_bridge_over()
	_equal(_places(), [[1, 2, 3, 4], [5]], "Brücke: Gleichstand")
	await _end()
	# Niemand hat gebaut
	await _bridge([0, 0, 1])
	_drive_through()
	_equal(_game._winner_label.text, "Unentschieden!", "Brücke: nichts gebaut")
	await _end()
	# Rekord nur fürs Team und getrennt von dem der Einzelnen
	await _bridge([0, 0, 1])
	_check(_game.record_variant().ends_with(", im Team"), "Brücke: Rekord heißt wie der eines Einzelnen: %s" % _game.record_variant())
	_game.server_edit(1, 1, _all_of(good))
	_leave(2)
	_game._server_end_build()
	_check(_game._record_entries.all(func(e: Dictionary) -> bool: return e["ids"] == [1]), "Brücke: Rekord von einem, der weg ist")
	_equal(_game._record_entries.size(), int(_game.spuren[0].result["crossed"] == Bridge.CONVOY.size()), "Brücke: Rekorde")
	await _end()
	_done += 1


func _test_bridge_leave() -> void:
	# Einer geht mitten im Bau: Seine Teile bleiben, das Team baut weiter
	await _bridge([0, 0, 1, 1])
	var good := Bridge.bot_plan(_game.map, 1)
	_game.server_edit(3, 1, _all_of(good))
	var tags: Array = _game.spuren[0].characters.values().map(func(c: Character) -> Label3D: return c.get_node("Model/NameTag"))
	_check(not tags[0].visible, "Brücke: Namen beim Bauen hinter der Geldanzeige")
	_look_at_all()
	_leave(3)
	_check(_game.spuren[1].node.visible and not _game.spuren[1].characters[3].visible and _game.spuren[1].characters[4].visible, "Brücke: Figuren nach Weggang")
	_equal(_game._plans[1], good, "Brücke: Teile des Weggegangenen")
	_game.server_edit(3, 2, PackedInt32Array([Bridge.REMOVE]) + good.slice(0, Bridge.FIELDS))
	_equal(_game._plans[1], good, "Brücke: Weggegangener baut noch")
	_drive_through()
	_bridge_over()
	_game._view = 0
	_game._place_camera(1.0)
	_check(tags[0].visible and tags[1].visible, "Brücke: Namen in der Fahrt")
	_equal(_team_places(), { 0: 2, 1: 1 }, "Brücke: Teamwertung nach Weggang")
	await _end()
	# Ein ganzes Team geht während der Fahrt, obwohl seine Brücke die beste ist
	await _bridge([0, 0, 1, 2])
	_game.server_edit(3, 1, _all_of(good))
	_game.server_edit(1, 1, _add(Bridge.Kind.ROAD, Vector2i(0, 0), Vector2i(1, 0)))
	_game._server_end_build()
	_look_at_all()
	_leave(3)
	_game._place_camera(1.0)
	_check(not _game.spuren[1].node.visible, "Brücke: Spur ohne Team noch da")
	_run_convoy()
	_equal(_game._board.rows.size(), 2, "Brücke: Tafel ohne das Team")
	_equal(_game._winner_label.text, "Team Gold gewinnt!", "Brücke: Siegtext ohne das Team")
	_bridge_over()
	_equal(_team_places(), { 0: 1, 2: 2, 1: 0 }, "Brücke: Teamwertung ohne das Team")
	await _end()
	# Nur noch ein Team da: Das Framework beendet die Runde, gewertet wird, was steht
	await _bridge([0, 0, 1])
	_game.server_edit(1, 1, _all_of(good))
	_leave(3)
	_check(GameManager._alone_left > 0.0, "Brücke: läuft mit einem Team endlos weiter")
	GameManager._abort_round([])
	_equal(_team_places(), { 0: 1, 1: 0 }, "Brücke: Abbruch mit einem Team")
	await _end()
	_done += 1


## Bots eines Teams bauen gemeinsam genau eine Brücke.
func _test_bridge_bots() -> void:
	await _bridge([0, 0, 0, 1])
	var bau: Bau = _game._bau
	var level := bau._bot_level()
	var plan := Bridge.bot_plan(_game.map, level)
	for i in Bridge.count(plan):
		bau._bot_parts.append(Bridge.part(plan, i))
	# Ein Mitspieler hat das erste Teil schon gebaut
	_game.server_edit(2, 1, _all_of(plan.slice(0, Bridge.FIELDS)))
	for i in Bridge.count(plan) + 5:
		bau._bot(10.0)
	_equal(Bridge.count(_game._plans[0]), Bridge.count(plan), "Brücke: Teile der Bots")
	_equal(Bridge.cost(_game._plans[0]), Bridge.cost(plan), "Brücke: Kosten der Bots")
	await _end()
	_done += 1


func _test_bridge_solo() -> void:
	await _bridge([], 4)
	_equal(_game.lanes, [1, 2, 3, 4] as Array[int], "Brücke solo: Spuren")
	var good := Bridge.bot_plan(_game.map, 1)
	_game.server_edit(2, 1, _all_of(good))
	_equal(_game._plans[2], PackedInt32Array(), "Brücke solo: Änderung wie im Team")
	_game.server_plan(2, good)
	_equal(_game._plans[2], good, "Brücke solo: Bauplan")
	_equal(_game.spuren[2].characters[2].position, Vector3(-1.5, 0.0, -1.95), "Brücke solo: Platz der Figur")
	_equal(_game._bau._money.label, "Geld", "Brücke solo: Anzeige des Gelds")
	_check(not "Team" in _game.record_variant(), "Brücke solo: Rekordname")
	_drive_through()
	_check(_game._winner_label == null, "Brücke solo: Siegtext")
	_equal(_game._board.rows[0]["name"], "Spieler 2", "Brücke solo: Tafel")
	_bridge_over()
	_equal(_places(), [[2], [1, 3, 4]], "Brücke solo: Rangliste")
	await _end()
	_done += 1


# --- Ungleiche Teams -------------------------------------------------------------------------------------

## Beide Minispiele werten den Durchschnitt je Kopf. Das kleine Team steht einmal vorn und einmal hinten: Jeder braucht eine Figur.
func _test_uneven() -> void:
	for picks: Array in [[0, 0, 1, 1, 1], [0, 0, 0, 0, 1, 1, 1]]:
		var sizes: Array = [picks.count(0), picks.count(1)]
		await _begin("klavier_hero", picks)
		_equal(GameManager.teams.map(func(team: Array) -> int: return team.size()), sizes, "Klavier-Hero: Teams")
		_equal(_game._characters.size(), picks.size(), "Klavier-Hero %s: Figuren" % [sizes])
		# Jeder in Gold 100, jeder in Türkis 110: Das größere Team hat in der Summe mehr, vorn liegt der bessere Schnitt
		for id in range(1, picks.size() + 1):
			_game._judges.erase(id)
			_game._scores[id] = 100 if picks[id - 1] == 0 else 110
		_equal(_game._team_average(_game.teams[0]), 100.0, "Klavier-Hero: Schnitt Gold")
		_equal(_game._server_ranking().map(func(group: Array) -> int: return _game.get_team_of(group[0])), [1, 0], "Klavier-Hero %s: Rangliste" % [sizes])
		await _end()
		await _begin("wissensabfrage", picks)
		_equal(_game._seats.size(), picks.size(), "Wissensabfrage %s: Sessel" % [sizes])
		_game._questions = _game._questions.filter(func(q: Dictionary) -> bool: return q["type"] == "choice")
		_game._ask_next()
		# In jedem Team liegt genau einer daneben
		_game._answers = {}
		for id in range(1, picks.size() + 1):
			var wrong: bool = _game.teams[_game.get_team_of(id)][0] == id
			_game._answers[id] = (_game._correct_index + int(wrong)) % 4
		var wanted: Array = sizes.map(func(size: int) -> int: return roundi(100.0 * (size - 1) / size))
		_game._reveal()
		_equal(Array(_game._team_totals), wanted, "Wissensabfrage %s: Punkte je Team" % [sizes])
		await _end()
	_done += 1
