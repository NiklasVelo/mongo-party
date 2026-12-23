extends RefCounted
## Besondere Lagen von „Klavier-Hero“ für tools/modus_schau.tscn, z. B.:
##   … -- --modus klavier_hero --spieler 6 --track fuer_elise --lagen start,mitte,dicht,sieg --zeiten 0.1
## Das Spiel läuft sonst nach der echten Uhr; hier zählt ein Taktgeber feste Zeitschritte, alle Spieler treffen
## nach einem festen Plan. start = Vorlauf, mitte = eigene Serie um 20, serie = eigene Serie über 50,
## dicht = dichteste Stelle des Stücks, fehler = eben verpasst, sieg = Schlussbild, film = Anfang für Vorschau und Lade-Clip.

const WARM_UP := 2.5 # so lange läuft es sichtbar, bevor das Bild kommt


static func lage(game: Minigame, name: String) -> void:
	var clock := Clock.new()
	clock.game = game
	clock.rng.seed = 7
	match name:
		"start":
			clock.goal = -0.6
		"mitte":
			clock.goal = _time_of(game, 24)
			clock.skill = 1.0
		"serie", "fehler":
			clock.goal = _time_of(game, 66)
			clock.skill = 1.0
			clock.fail_at = clock.goal - 0.25 if name == "fehler" else INF
		"film": # läuft danach weiter, die eigene Serie erreicht dabei den vierfachen Faktor
			clock.goal = _time_of(game, 26)
			clock.skill = 1.0
		"dicht":
			clock.goal = densest(game) + 0.6
		"sieg":
			clock.goal = _time_of(game, 90)
	game.set_process(false)
	clock.skip(maxf(-2.9, clock.goal - WARM_UP))
	game.add_child(clock)
	while clock.time < clock.goal:
		await game.get_tree().process_frame
	if name == "sieg":
		game._server_game_over()
		clock.over = true
		var left := 2.4
		while left > 0.0:
			await game.get_tree().process_frame
			left -= game.get_process_delta_time()


static func _time_of(game: Minigame, note: int) -> float:
	var times: PackedInt32Array = game._track.times
	return times[mini(note, times.size() - 1)] / 1000.0 + 0.06


## Beginn der zwei Sekunden mit den meisten Noten.
static func densest(game: Minigame) -> float:
	var times: PackedInt32Array = game._track.times
	var best := 0
	var start := 0.0
	for i in times.size():
		var count := 0
		while i + count < times.size() and times[i + count] < times[i] + 2000:
			count += 1
		if count > best:
			best = count
			start = times[i] / 1000.0
	return start


class Clock extends Node:
	var game: Minigame
	var rng := RandomNumberGenerator.new()
	var time := -3.0
	var goal := 0.0
	var skill := 0.93
	var fail_at := INF
	var over := false
	var _plans: Dictionary = {} # id -> [[ms, Code]]

	func _process(delta: float) -> void:
		_step(delta)

	## Ohne Bild bis dorthin vorspulen.
	func skip(until: float) -> void:
		_make_plans()
		while time < until:
			_step(0.02)

	func _step(delta: float) -> void:
		time += delta
		var now := Time.get_ticks_usec()
		game._audio_started_usec = 1 # kein Ton, sonst zöge er die Uhr nach
		game._t0_usec = now - int(time * 1e6)
		game._start_usec = now - int((time + 3.0) * 1e6)
		if not over:
			for id: int in _plans:
				if id != game.local_id():
					var plan: Array = _plans[id]
					while not plan.is_empty() and plan[0][0] <= time * 1000.0:
						var entry: Array = plan.pop_front()
						game._judges[id].handle(entry[0], entry[1])
					game._judges[id].advance(int(time * 1000.0))
		game._process(delta)

	func _make_plans() -> void:
		var track: Variant = game._track
		for k in game.players.size():
			var id: int = game.players[k]
			var chance: float = skill if id == game.local_id() else [0.9, 0.97, 0.8, 0.94, 0.7, 0.99][k % 6]
			var plan: Array = []
			for i in track.times.size():
				if rng.randf() > chance or (id == game.local_id() and track.times[i] / 1000.0 > fail_at):
					continue
				var at: int = track.times[i] + int(rng.randfn(0.0, 22.0))
				plan.append([at, track.lanes[i]])
				if track.lengths[i] > 0:
					plan.append([track.times[i] + track.lengths[i] + int(rng.randfn(0.0, 25.0)), track.lanes[i] + 4])
			plan.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
			_plans[id] = plan
		game._bot_plan = _plans.get(game.local_id(), [])
