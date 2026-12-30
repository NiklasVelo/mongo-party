extends "res://tools/team_varianten_test.gd"
## Test: Staffelkampf, die Team-Variante von Mongo Fighters (nur im Team-Modus der Partie, team_relay.gd).
##   godot --headless --path . res://tools/mongo_fighters_team_test.tscn
## Durchgänge, Einsatzzeiten (jeder kommt dran), Ablösung nach K.o. und nach Zeit, Punkte, Wertung mit zwei bis vier Teams, ungleiche
## Teams, Verlassen (auch der gerade Kämpfende), Anzeigen, Dauer, und dass solo alles beim Alten ist. Hilfen: team_varianten_test.gd.

const Relay := preload("res://minigames/mongo_fighters/team_relay.gd")
const Strip := preload("res://minigames/mongo_fighters/team_strip.gd")


func _tests() -> Array[Callable]:
	return [_test_plan, _test_shift, _test_relief, _test_ko, _test_everyone, _test_score, _test_many_teams, _test_leave, _test_leave_all, _test_wait, _test_bench_names,
			_test_duration, _test_solo]


# --- Regeln ohne Szene -----------------------------------------------------------------------------------

func _test_plan() -> void:
	for count in [2, 3, 4]:
		var met := {}
		for fights: Array in Relay.rounds(count):
			var busy := []
			for pair: Array in fights:
				_check(not busy.has(pair[0]) and not busy.has(pair[1]), "%d Teams: eines kämpft zweimal zugleich" % count)
				busy.append_array(pair)
				var sorted := pair.duplicate()
				sorted.sort()
				met[sorted] = met.get(sorted, 0) + 1
		_check(met.size() == count * (count - 1) / 2 and met.values().max() == 1, "%d Teams: Paarungen %s" % [count, met])
	_done += 1


## Auch ohne ein einziges K.o. kommt jeder in die Arena.
func _test_shift() -> void:
	for sizes: Array in [[1, 1], [2, 2], [3, 2], [4, 3], [6, 6], [11, 1], [4, 4, 4], [10, 1, 1], [3, 3, 3, 3], [9, 1, 1, 1], [5, 3, 2, 2]]:
		var shift := Relay.shift_time(sizes)
		var entries := (sizes.size() - 1) * (floori((Relay.fight_time(sizes) - Relay.LAST_CALL) / shift) + 1)
		_check(entries >= sizes.max(), "Staffel %s: nur %d Einsätze von %.0f s" % [sizes, entries, shift])
		_check(shift >= Relay.SHIFT_MIN and shift <= Relay.SHIFT_MAX, "Staffel %s: Einsatz %.0f s" % [sizes, shift])
	_done += 1


# --- Im Spiel ----------------------------------------------------------------------------------------------

## Heldenwahl überspringen und kämpfen.
func _fight(picks: Array, count := 0) -> void:
	await _begin("mongo_fighters", picks, count)
	_game._practice.stop(false)
	_game._begin_round()
	_go()


func _go() -> void:
	_game._timer = 0.0
	_game._server_process(0.0)


## Schlag ohne Umweg über die Trefferbox. Schützt der Einstieg noch, wird das abgewartet.
func _hit(attacker: int, defender: int) -> void:
	_game._server_hit(attacker, defender, _game._hero_of(attacker).heavy, Vector2(-1, 0), Vector2(0, 1))


func _knock_out(attacker: int, defender: int) -> void:
	for i in 40:
		if _game._fights[_game._fight_index_of(attacker)]["down"].max() > 0.0:
			return
		_hit(attacker, defender)
	_check(false, "%d geht nicht K.o." % defender)


func _wait_seconds(seconds: float) -> void:
	for i in roundi(seconds / 0.1):
		_game._server_process(0.1)


func _test_relief() -> void:
	await _fight([0, 0, 0, 2, 2])
	var fight: Dictionary = _game._fights[0]
	var first: Array = [fight["a"], fight["b"]]
	_equal([_game.get_team_of(first[0]), _game.get_team_of(first[1])], [0, 1], "Staffel: Teams in der Arena")
	_equal([fight["queue"][0].size(), fight["queue"][1].size()], [2, 1], "Staffel: Wartende")
	var next: Array = [fight["queue"][0][0], fight["queue"][1][0]]
	_check(_game._views.values().filter(func(v: Node3D) -> bool: return v.seated).size() == 3, "Staffel: wer wartet, sitzt")
	_hit(first[0], first[1])
	var points: float = fight["points"][0]
	_wait_seconds(_game._shift - 0.5)
	_equal([fight["a"], fight["b"]], first, "Staffel: zu früh abgelöst")
	_wait_seconds(0.7)
	_equal([fight["a"], fight["b"]], next, "Staffel: Ablösung nach Zeit")
	_equal(fight["hp"][next[1]], _game._hero_of(next[1]).max_hp, "Staffel: Neuer ohne volles Leben")
	_equal(fight["points"][0], points, "Staffel: Punkte nach der Ablösung")
	_check(_game._views[first[0]].seated and not _game._views[next[0]].seated, "Staffel: Abgelöster steht noch da")
	_equal([_game._arena_of[first[0]], _game._arena_of[next[0]]], [-1, 0], "Staffel: Arena")
	_check(_game._views[first[0]].position.distance_to(_game._views[fight["queue"][0][0]].position) > 0.7, "Staffel: zwei auf einem Platz")
	_check(fight["queue"][0][-1] == first[0], "Staffel: Abgelöster nicht am Ende der Reihe")
	# Herein geht es auf der Seite des eigenen Balkens, außer der Gegner steht dort
	for foe_x: float in [-6.0, -2.0, 0.0, 6.0]:
		var foe: int = fight["b"]
		_game._views[foe].show_at(_game.Arena.origin_of(0), Vector2(foe_x, 0), 1, 3)
		if foe == 1:
			_game._sim.pos = Vector2(foe_x, 0)
		_game._relieve(0, 0)
		var x: float = _game._views[fight["a"]].feet.x
		_check(is_equal_approx(x, 5.5 if absf(foe_x + 5.5) < Relay.ENTRY_GAP else -5.5), "Staffel: kommt bei %.1f herein, Gegner bei %.1f" % [x, foe_x])
	next[0] = fight["a"]
	first[0] = fight["queue"][0][-2]
	# Der Abgelöste kann nicht mehr zuschlagen, der Neue ist kurz geschützt
	_game._server_attack(first[0], "light", Vector2.ZERO, Vector2.ZERO, 1, false)
	_check(not _game._moves.has(first[0]) and _game._is_guarded(next[0]), "Staffel: Angriff von der Bank oder kein Schutz")
	await _end()
	_done += 1


func _test_ko() -> void:
	await _fight([0, 0, 1])
	var fight: Dictionary = _game._fights[0]
	var alone: int = fight["b"]
	var hero_hp: float = fight["max"][alone]
	_knock_out(fight["a"], alone)
	_check(is_equal_approx(fight["points"][0], 1.0), "Staffel: K.o. zählt %.2f Leben" % fight["points"][0])
	_check(not fight["over"] and _game._phase == _game.Phase.FIGHT, "Staffel: K.o. beendet den Kampf")
	_check(_game._is_guarded(alone), "Staffel: Liegender ist zu treffen")
	_wait_seconds(Relay.DOWN_TIME + 0.1)
	# Allein im Team: er selbst macht mit vollem Leben weiter und wird nie abgelöst
	_equal([fight["b"], fight["hp"][alone]], [alone, hero_hp], "Staffel: Einzelner steht wieder auf")
	_wait_seconds(_game._shift + 0.3)
	_equal(fight["b"], alone, "Staffel: Einzelner abgelöst")
	# Beide holen im selben Augenblick aus, der erste Schlag ist das K.o.: Der andere trifft nicht mehr
	var clash := { fight["a"]: Vector2(-0.4, 0), alone: Vector2(0.4, 0) }
	for id: int in clash:
		_game._views[id].show_at(_game.Arena.origin_of(0), clash[id], 1 if id != alone else -1, 3 if id != alone else 2)
		_game._combo.erase(id)
		_game._latest.erase(id)
		_game._stun_until.erase(id)
		fight["hp"][id] = 1.0
	_game._sim.pos = clash.get(1, Vector2.ZERO)
	for id: int in clash:
		_game._server_attack(id, "light", clash[id], Vector2.ZERO, 1 if id != alone else -1, false)
	_equal(_game._moves.size(), 2, "Staffel: Angriffe zugleich")
	for id: int in clash:
		_game._moves[id]["t0"] -= _game._moves[id]["move"].startup + 0.01
	_game._server_physics(0.016)
	_equal([fight["hp"][fight["a"]], fight["hp"][alone]].count(0.0), 1, "Staffel: K.o. bei gleichzeitigen Schlägen")
	_wait_seconds(Relay.DOWN_TIME + 0.1)
	_game._combo.clear()
	# Im Team kommt nach dem K.o. der Nächste
	var down: int = fight["a"]
	_knock_out(alone, down)
	_wait_seconds(Relay.DOWN_TIME + 0.1)
	_check(fight["a"] != down and _game.get_team_of(fight["a"]) == 0, "Staffel: nach dem K.o. kommt keiner")
	await _end()
	_done += 1


## Ganze Kämpfe ohne K.o.: Jeder war in der Arena.
func _test_everyone() -> void:
	for picks: Array in [[0, 0, 0, 1, 1], [0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1], [0, 1, 2, 0, 1, 2, 0, 1, 2, 0, 1, 2], [0, 1, 2, 3, 0, 1, 2, 3, 0, 1, 2, 3],
			[0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]]:
		await _fight(picks)
		var fought := {}
		for r in Relay.rounds(_game.teams.size()).size():
			while _game._phase == _game.Phase.FIGHT:
				for fight: Dictionary in _game._fights:
					fought[fight["a"]] = true
					fought[fight["b"]] = true
					_check(fight["a"] != fight["b"], "Staffel: kämpft gegen sich selbst")
				_game._server_process(0.25)
			_go()
			if _game._phase == _game.Phase.INTRO:
				_go()
		_equal(fought.size(), picks.size(), "Staffel %s: wer gekämpft hat" % [picks])
		_equal(_game._phase, _game.Phase.DONE, "Staffel %s: nicht zu Ende" % [picks])
		await _end()
	_done += 1


func _test_score() -> void:
	# 3 gegen 2: Türkis nimmt mehr ab. Die Größe zählt nicht, das ganze Team gewinnt
	await _fight([0, 0, 0, 1, 1])
	var fight: Dictionary = _game._fights[0]
	_hit(fight["a"], fight["b"])
	_hit(fight["b"], fight["a"])
	_hit(fight["b"], fight["a"])
	_check(fight["points"][1] > fight["points"][0], "Staffel: Punkte %s" % [fight["points"]])
	_go()
	_check(_game._hud._message.text == "VERLOREN" and _game._hud._sub.text.begins_with("Zeit um!"), "Staffel: Meldung „%s / %s“" % [_game._hud._message.text, _game._hud._sub.text])
	_go()
	_check(_game._finale.is_running() and _game._views[4].cheering and _game._views[5].cheering and not _game._views[1].cheering, "Staffel: Schlussbild")
	_check_finale("3 gegen 2")
	_game._finale.finish_now()
	_equal(_places(), [[4, 5], [1, 2, 3]], "Staffel: Rangliste")
	_equal(_team_places(), { 1: 1, 0: 2 }, "Staffel: Teamwertung")
	await _end()
	# Niemand trifft: geteilt
	await _fight([0, 1])
	_go()
	_equal(_game._hud._message.text, "Unentschieden!", "Staffel: Meldung ohne Treffer")
	_go()
	_check_finale("Gleichstand")
	_game._finale.finish_now()
	_equal(_places(), [[1, 2]], "Staffel: Gleichstand")
	await _end()
	# Der Schaden zählt am Höchstwert des Getroffenen und nie mehr, als er noch hatte
	await _fight([0, 1])
	fight = _game._fights[0]
	fight["hp"][fight["b"]] = 1.0
	_hit(fight["a"], fight["b"])
	_check(is_equal_approx(fight["points"][0], 1.0 / fight["max"][fight["b"]]), "Staffel: Schaden über das Leben hinaus zählt")
	# Vorzeitiges Ende: was steht, zählt
	_game.force_finish()
	_equal(_places(), [[1], [2]] if fight["a"] == 1 else [[2], [1]], "Staffel: vorzeitig beendet")
	await _end()
	_done += 1


## Drei und vier Teams: jeder gegen jeden, erst Siege, dann der Abstand.
## Die Schlusskamera steht vor der Reihe der Sieger, nicht seitlich, sonst verdecken sie einander.
func _check_finale(what: String) -> void:
	var finale: Node = _game._finale
	var way: Vector3 = finale._to.origin - finale._focus
	_check(finale._camera != null and way.normalized().z > 0.6, "%s: Schlusskamera steht seitlich (%s)" % [what, way])


func _test_many_teams() -> void:
	for count in [3, 4]:
		var picks := range(count * 2).map(func(i: int) -> int: return i % count)
		await _fight(picks)
		for r in 3:
			_equal(_game._fights.size(), 1 if count == 3 else 2, "%d Teams: Kämpfe zugleich" % count)
			for i in _game._fights.size():
				var fight: Dictionary = _game._fights[i]
				# Das Team mit der höheren Nummer gewinnt immer
				var better := 1 if fight["teams"][1] > fight["teams"][0] else 0
				_hit([fight["a"], fight["b"]][better], [fight["a"], fight["b"]][1 - better])
				_check(_game._views[fight["queue"][0][0]].position.distance_to(_game.Arena.origin_of(i)) < 15.0, "%d Teams: sitzt bei der falschen Arena" % count)
			_go()
			_go()
			if _game._phase == _game.Phase.INTRO:
				_check(_game._bracket_text().begins_with("Siege"), "%d Teams: Übersicht fehlt" % count)
				_go()
				_equal(_game._bracket_text(), "", "%d Teams: Übersicht verdeckt den Kampf" % count)
		_check_finale("%d Teams" % count)
		_game._finale.finish_now()
		_equal(_team_places().values(), range(1, count + 1), "%d Teams: Plätze" % count)
		_equal(_team_places().keys(), range(count - 1, -1, -1), "%d Teams: Reihenfolge" % count)
		await _end()
	_done += 1


func _test_leave() -> void:
	# Der gerade Kämpfende geht: Der Nächste steht sofort da
	await _fight([0, 0, 0, 1, 1, 1])
	var fight: Dictionary = _game._fights[0]
	var gone: int = fight["b"]
	var next: int = fight["queue"][1][0]
	var last: int = fight["queue"][1][1]
	_hit(fight["a"], gone)
	_leave(gone)
	_equal(fight["b"], next, "Staffel: nach dem Weggang")
	_check(not fight["queue"][1].has(gone) and fight["points"][0] > 0.0 and not fight["over"], "Staffel: Weggegangener steht noch an")
	# Einer von der Bank geht: Er fehlt in der Reihe
	_leave(last)
	_equal(fight["queue"][1], [], "Staffel: Reihe ohne den Weggegangenen")
	_wait_seconds(_game._shift + 0.5)
	_equal(fight["b"], next, "Staffel: der Letzte bleibt drin")
	# Auch der Letzte geht: Das andere Team gewinnt
	_leave(next)
	_check(fight["over"] and _game._phase == _game.Phase.RESULT, "Staffel: Kampf läuft ohne Gegner weiter")
	_go()
	_game._finale.finish_now()
	_equal(_team_places(), { 0: 1, 1: 0 }, "Staffel: Teamwertung ohne Gegner")
	await _end()
	_done += 1


## Ein Team geht ganz, während es aussetzt: Seine Kämpfe entfallen, die anderen spielen weiter.
func _test_leave_all() -> void:
	await _fight([0, 0, 1, 1, 2])
	var fight: Dictionary = _game._fights[0]
	_hit(fight["a"], fight["b"])
	_leave(5)
	_go()
	_go()
	_check(_game._phase == _game.Phase.DONE, "Staffel: Durchgang gegen ein leeres Team")
	_game._finale.finish_now()
	_equal(_team_places(), { 0: 1, 1: 2, 2: 0 }, "Staffel: Teamwertung mit leerem Team")
	await _end()
	# Heldenwahl: Wer geht, hält sie nicht auf
	await _begin("mongo_fighters", [0, 0, 1])
	_game._practice.stop(false)
	_game._locked[1] = true
	_game._locked[3] = true
	_leave(2)
	_check(_game._timer <= 0.5, "Staffel: Heldenwahl wartet auf Weggegangenen")
	await _end()
	_done += 1


## Was der Wartende sieht. Spieler 1 ist man selbst.
func _test_wait() -> void:
	for language: String in ["de", "en"]:
		Languages.apply(language)
		await _begin("mongo_fighters", [0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1])
		_game._practice.stop(false)
		_game._relay.queues[0] = [2, 3, 1, 4, 5, 6]
		_game._begin_round()
		_go()
		_game._update_hud()
		if language == "de":
			_equal(_game._hud._hint.text, "Noch 1 vor dir: spätestens in %d s bist du dran" % ceili(_game._shift * 2.0), "Staffel: Wartetext")
		_game._relieve(0, 0)
		_game._update_hud()
		if language == "de":
			_equal(_game._hud._hint.text, "Du bist als Nächster dran: spätestens in %d s" % ceili(_game._shift), "Staffel: Wartetext für den Nächsten")
		await _frames(2)
		var left: Rect2 = _game._hud._strips[0].get_global_rect()
		var right: Rect2 = _game._hud._strips[1].get_global_rect()
		var font: Font = _game._hud._hint.get_theme_font("font")
		_check(font.get_string_size(_game._hud._hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x < 1240.0, "Staffel (%s): Wartetext zu breit" % language)
		for other: Control in [_game._hud._heroes[0], _game._hud._heroes[1], _game._hud._combos[0], _game._hud._combos[1], _game._hud._round, _game._hud._clock_plate]:
			_check(not left.intersects(other.get_global_rect()) and not right.intersects(other.get_global_rect()), "Staffel (%s): Schild liegt auf %s" % [language, other.get_class()])
		# Der längste Teamname passt neben die Punkte
		for team in 4:
			var name := tr(Teams.fixed_name(team))
			_check(PartyTheme.TitleFont.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x <= 192.0, "Staffel: „%s“ passt nicht aufs Schild" % name)
		_game._relieve(0, 0)
		_check(_game._fights[0]["a"] == 1 and not _game._sim.frozen and not _game._sim.ko and _game._watch == 0, "Staffel: man selbst kommt nicht in den Kampf")
		_equal(_game._hud._message.text, "DU BIST DRAN!", "Staffel: Ansage")
		await _end()
	Languages.apply("de")
	_done += 1


## Auf der Tribüne liegt kein Name auf einem anderen oder unter einer Anzeige, egal wie die Kämpfer stehen; im Kampf ist er wie sonst.
func _test_bench_names() -> void:
	for picks: Array in [[0, 0, 0, 1, 1], [0, 0, 0, 1, 1, 1, 2, 2, 2, 3, 3, 3], [0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2], [0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1]]:
		await _fight(picks)
		var most := 0
		for id: int in _game._views:
			_game._views[id].character.set_display_name("Alexandra Mey %02d" % id) # länger darf ein Name nicht sein
		for round_of: int in 3:
			var fight: Dictionary = _game._fights[_game._watch]
			for spots: Array in [[-1.0, 1.0], [-6.0, -4.5], [4.5, 6.0], [-6.0, 6.0]]:
				for side in 2:
					var id: int = fight["b" if side else "a"]
					_game._views[id].show_at(_game.Arena.origin_of(_game._watch), Vector2(spots[side], 0), 1 - 2 * side, 1)
				_game._update_hud()
				_game._snap_camera()
				var rects: Dictionary = _game._bench_names.rects
				most = maxi(most, rects.size())
				var what := "Tribüne %s, Kämpfer bei %s" % [picks, spots]
				var ids := rects.keys()
				for i in ids.size():
					for j in i:
						_check(not rects[ids[i]].intersects(rects[ids[j]]), "%s: Namen %d und %d übereinander" % [what, ids[i], ids[j]])
					for board: Rect2 in _game._hud.top_rects():
						_check(not rects[ids[i]].intersects(board), "%s: Name %d unter einer Anzeige" % [what, ids[i]])
					for side in 2:
						var fighter: Rect2 = _game._bench_names.fighter_rect(_game._views[fight["b" if side else "a"]], _game._camera)
						_check(not rects[ids[i]].intersects(fighter), "%s: Name %d auf dem eines Kämpfers" % [what, ids[i]])
				for side in 2:
					var tag: Label3D = _game._views[fight["b" if side else "a"]].character.get_node("Model/NameTag")
					_check(tag.font_size == 48 and tag.offset == Vector2.ZERO, "%s: Name eines Kämpfers nicht wie sonst" % what)
				if picks.size() < 6 or picks.max() == 3: # wenige Wartende: von Weitem steht jeder Name wieder über dem Kopf
					_check(spots != [-6.0, 6.0] or _game._bench_names._line.values().min() >= 0, "%s: Name hängt vor der Figur" % what)
			_game._relieve(_game._watch, round_of % 2)
		_equal(most, picks.size() - 2 if picks.max() < 3 else 4, "Tribüne %s: sichtbare Namen" % [picks])
		await _end()
	_done += 1


func _test_duration() -> void:
	var script: Script = load("res://minigames/mongo_fighters/mongo_fighters.gd")
	var limit: float = MinigameRegistry.get_info("mongo_fighters").max_duration
	for sizes: Array in [[1, 1], [6, 6], [11, 1], [4, 4, 4], [3, 3, 3, 3]]:
		var count := Relay.rounds(sizes.size()).size()
		var time: float = script.SELECT_TIME + script.FINALE_TIME + count * (script.INTRO_TIME + Relay.fight_time(sizes) + script.RESULT_TIME)
		print("Staffelkampf %s: höchstens %.0f s" % [sizes, time])
		_check(time < limit - 30.0, "Staffelkampf %s dauert bis zu %.0f s" % [sizes, time])
	_done += 1


func _test_solo() -> void:
	await _fight([], 4)
	_check(_game._relay == null and _game._fights.size() == 2 and not _game._fights[0].has("teams"), "Solo: Staffel ohne Teams")
	_game._update_hud()
	_check(_game._hud._strips.is_empty() and _game._bracket_text().contains("Halbfinale"), "Solo: Schilder oder Übersicht")
	var fight: Dictionary = _game._fights[0]
	var loser: int = fight["b"]
	for i in 40:
		if not fight["over"]:
			_hit(fight["a"], loser)
	_check(fight["over"] and _game._out.has(loser), "Solo: K.o. beendet den Kampf nicht")
	await _end()
	_done += 1
