extends "res://tools/team_varianten_test.gd"
## Test: Team-Varianten, die es nur im Team-Modus der Partie gibt, zweiter Teil: Leck im U-Boot, Showdown, Ritterturnier,
## U-Boot im Dunkeln und Sniper vs Runner. Gemeinsame Regeln und die Hilfen stehen in tools/team_varianten_test.gd.
##   godot --headless --path . res://tools/team_varianten_neu_test.tscn
## Wertung, Teamzuordnung, ungleiche Teams, Verlassen mitten in der Runde, Anzeigen, und dass solo alles beim Alten ist.

const Flood := preload("res://minigames/uboot_flut/uboot_rules.gd")


func _tests() -> Array[Callable]:
	return [_test_flood_sizes, _test_flood_boats, _test_flood_valve, _test_flood_end, _test_flood_leave, _test_flood_view, _test_flood_solo]


# --- Leck im U-Boot --------------------------------------------------------------------------------------

func _in_room(id: int, room: int) -> void:
	_put(id, Flood.room_center(room) + Vector3(0, 0.05, 0) if room >= 0 else Flood.corridor_center(0))


## Eine Runde mit diesem Druck in allen Booten; rooms: Spieler -> Raum. Danach sind die Luken zu und die Erwischten raus.
func _flood_round(pressure: Array, rooms: Dictionary) -> void:
	_game._begin_round()
	_game._fill_boats(pressure)
	for id: int in rooms:
		_in_room(id, rooms[id])


func _flood_close() -> void:
	_game._close_hatches()
	_game._finish_round()


## Fairness: gleich große Teams und ein Spieler Unterschied (ab 2 je Team), sonst spielt jeder für sich.
func _test_flood_sizes() -> void:
	var info := MinigameRegistry.get_info("uboot_flut")
	for sizes: Array in [[3, 2], [4, 3], [3, 2, 2]]:
		_check(info.has_team_match_teams(Array(sizes, TYPE_INT, "", null)), "U-Boot: %s spielt einzeln" % [sizes])
	for sizes: Array in [[2, 1], [4, 2], [1, 5]]:
		_check(not info.has_team_match_teams(Array(sizes, TYPE_INT, "", null)), "U-Boot: %s spielt als Team" % [sizes])
	await _begin("uboot_flut", [0, 0, 1])
	_check(GameManager.is_average_round() and not _game.is_team_mode(), "U-Boot: 2 gegen 1 nicht im Durchschnitt")
	await _end()
	_done += 1


func _test_flood_boats() -> void:
	await _begin("uboot_flut", [0, 0, 0, 2, 2])
	_equal([_game.boat_of(1), _game.boat_of(4), _game._pressures.size()], [0, 1, 2], "U-Boot: Boote")
	# Der Druck ist zu Beginn überall gleich, und dieselben Lose fluten dieselben Räume
	for i in 20:
		_game._begin_round()
		_equal(_game._pressures[0], _game._pressures[1], "U-Boot: Druck zu Beginn")
		_check(not is_same(_game._pressures[0], _game._pressures[1]), "U-Boot: beide Boote teilen sich den Druck")
		for id in range(1, 6):
			_in_room(id, 0)
		_game._alive.assign([1, 2, 3, 4, 5])
		_game._close_hatches()
		_equal(_game._fates[0][0], _game._fates[1][0], "U-Boot: gleicher Druck, andere Räume geflutet")
	await _end()
	_done += 1


func _test_flood_valve() -> void:
	await _begin("uboot_flut", [0, 0, 1, 1])
	_flood_round([2, 1, 0, 0], { 1: 0, 2: 0, 3: 0, 4: 3 })
	_game._send_readings()
	_equal(_game.reading(0), 2, "U-Boot: eigener Druck")
	# Spieler 3 dreht in Boot 1; Boot 0 merkt davon nichts
	_put(3, Flood.valve_position(0, 1) - Vector3(0.6, 1.2, 0))
	_game._turning[3] = [0, 1, 0.0]
	_game._turn_valves(Flood.VALVE_TIME + 0.1)
	_equal(_game._pressures, [[2, 1, 0, 0], [1, 2, 0, 0]], "U-Boot: Druck nach dem Ventil")
	_check(_game._valves_used[1][0] and not _game._valves_used[0][0] and _game._may_turn(1, 0, 1) == (Flood.valve_at(_game._avatars.get_raw_position(1)) == 1),
			"U-Boot: Ventil im anderen Boot benutzt")
	_game._send_readings()
	_equal(_game.reading(0), 2, "U-Boot: Druck aus dem anderen Boot")
	await _end()
	_done += 1


func _test_flood_end() -> void:
	# Gold steht im sicheren Raum, Türkis im Gang: Türkis ist komplett weg, Gold gewinnt, auch der schon Erwischte
	await _begin("uboot_flut", [0, 0, 0, 1, 1])
	_flood_round([0, 3, 3, 3], { 1: 0, 2: -1, 3: -1, 4: -1, 5: -1 })
	_game._rng.seed = 3
	while Flood.pick_flooded(1, _game._pressures[0], _lots()).has(0):
		_game._rng.seed += 1
	_flood_close()
	_equal(_game._alive, [1] as Array[int], "U-Boot: Überlebende")
	_check(_game._phase == _game.Phase.OVER, "U-Boot: geht weiter, obwohl nur ein Boot dicht ist")
	_equal(_places_of_finale(), [[1, 2, 3], [4, 5]], "U-Boot: Rangliste")
	await _end()
	# Beide Boote laufen in derselben Runde ganz voll: gemeinsamer Sieg der Teams, die noch dabei waren
	await _begin("uboot_flut", [0, 0, 1, 1, 2, 2])
	_flood_round([1, 1, 1, 1], { 1: -1, 2: 0, 3: -1, 4: 0, 5: -1, 6: -1 })
	_game._alive_before.assign([1, 2, 3, 4, 5, 6])
	_game._eliminate([5, 6] as Array[int])
	_game._finish_round()
	_check(_game._phase == _game.Phase.DRAINING, "U-Boot: endet mit zwei Booten")
	_flood_round([1, 1, 1, 1], { 1: -1, 2: -1, 3: -1, 4: -1 })
	_flood_close()
	_equal(_places_of_finale(), [[1, 2, 3, 4], [5, 6]], "U-Boot: gemeinsamer Sieg")
	await _end()
	_done += 1


## Kopie des Zufalls, mit der man das Los der nächsten Runde vorhersieht.
func _lots() -> RandomNumberGenerator:
	var copy := RandomNumberGenerator.new()
	copy.seed = _game._rng.seed
	copy.state = _game._rng.state
	var lots := copy.randi()
	copy.seed = lots
	return copy


## Rangliste, die gerade im Schlussbild steht, sortiert je Platz.
func _places_of_finale() -> Array:
	_ranking = _game._finale._ranking if not _game._finale._ranking.is_empty() else _ranking
	return _places()


func _test_flood_leave() -> void:
	await _begin("uboot_flut", [0, 0, 1, 1])
	_game._begin_round()
	_leave(3)
	_check(_game._phase != _game.Phase.OVER, "U-Boot: endet, obwohl das Boot noch besetzt ist")
	_leave(4)
	_check(_game._phase == _game.Phase.OVER, "U-Boot: läuft mit einem Boot weiter")
	_equal(_places_of_finale()[0], [1, 2], "U-Boot: Sieger nach Weggang")
	await _end()
	# Zeit um: Alle Boote, in denen noch jemand ist, teilen sich den Sieg
	await _begin("uboot_flut", [0, 0, 1, 1, 2, 2])
	_game._begin_round()
	_game._eliminate([2, 5, 6] as Array[int])
	_game.force_finish()
	_equal(_places(), [[1, 2, 3, 4], [5, 6]], "U-Boot: Zeitlimit")
	await _end()
	_done += 1


## Man sieht nur das eigene Boot; wer raus ist, folgt zuerst den eigenen Leuten, danach dem anderen Boot.
func _test_flood_view() -> void:
	await _begin("uboot_flut", [0, 0, 1, 1])
	_flood_round([0, 0, 0, 0], { 1: 1, 2: 1, 3: 1, 4: 2 })
	_game._physics_process(0.01)
	_equal(_seen(), [1, 2], "U-Boot: sichtbare Figuren")
	_equal(_game._boat._state["rooms"][1].size(), 2, "U-Boot: Köpfe im Schnitt")
	_equal(_game._status_label.text, "Runde 1 · 2 von 2 Booten dicht", "U-Boot: Stand")
	_game._eliminate([1] as Array[int])
	_game._sinking.clear()
	_game._physics_process(0.01)
	_equal([_game._watched(), _game._shown_boat], [2, 0], "U-Boot: Zuschauen im eigenen Boot")
	_check(_game._hint_label.text.begins_with("Du bist raus, dein Boot ist noch dicht!"), "U-Boot: Hinweis „%s“" % _game._hint_label.text)
	_game._eliminate([2] as Array[int])
	_game._sinking.clear()
	_game._physics_process(0.01)
	_game._physics_process(0.01)
	_equal([_game._shown_boat, _seen()], [1, [3, 4]], "U-Boot: Blick ins andere Boot")
	await _end()
	_done += 1


func _seen() -> Array:
	return _game._avatars.avatars.keys().filter(func(id: int) -> bool: return _game._avatars.get_avatar(id).visible)


func _test_flood_solo() -> void:
	await _begin("uboot_flut", [], 4)
	var copy := RandomNumberGenerator.new() # solo dieselben Lose wie vor den Team-Varianten
	copy.seed = _game._rng.seed
	copy.state = _game._rng.state
	var wanted := Flood.pick_flooded(1, Flood.roll_pressure(copy), copy)
	_game._begin_round()
	_game._close_hatches()
	_equal(_game._flooded, wanted, "U-Boot solo: geflutete Räume")
	_game._alive.assign([1, 2, 3, 4])
	_game._phase = _game.Phase.DRAINING
	_game._round = 0
	_flood_round([0, 3, 3, 3], { 1: 0, 2: -1, 3: -1, 4: -1 })
	_equal([_game._pressures.size(), _game.boat_of(3)], [1, 0], "U-Boot solo: Boote")
	_game._physics_process(0.01)
	_equal(_seen(), [1, 2, 3, 4], "U-Boot solo: sichtbare Figuren")
	_equal(_game._status_label.text, "Runde 1 · 4 von 4 übrig", "U-Boot solo: Stand")
	_game._eliminate([2] as Array[int])
	_check(not _game._hint_label.text.contains("Boot ist"), "U-Boot solo: Hinweis")
	await _end()
	_done += 1
