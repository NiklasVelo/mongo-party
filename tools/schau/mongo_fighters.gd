extends RefCounted
## Besondere Lagen von „Mongo Fighters“ für tools/modus_schau.tscn, z. B.:
##   … -- --modus mongo_fighters --spieler 4 --lagen treffer,ko,ring,tipp,sieg --zeiten 0.05,0.4,1.5
## kampf      alle kämpfen (Bots), auch die Gegner
## treffer    der eigene schwere Schlag trifft gerade (treffer_wiesel: mit diesem Helden, auch bei ko, sieg, kombo, ring)
## kombo      drei leichte Treffer in Folge
## ko         der letzte Schlag trifft gerade
## ring       der Spezialangriff wird in 0,2 s wieder bereit
## tipp       ausgeschieden, die nächste Runde wird angesagt; tippklein: Annahmeschluss vorbei, ein Kampf entschieden
## tribuene   ausgeschieden, das Finale läuft (Bots), hinten sitzen alle Ausgeschiedenen; endsieg: der Kampf ist gerade entschieden
## rundensieg dasselbe im Halbfinale (ab 7 Spielern), der Rundenname steht über dem Sieger
## sieg       Schlussbild, der eigene Held hat das Turnier gewonnen, mit „Bester Riecher“

const FighterBot := preload("res://minigames/mongo_fighters/fighter_bot.gd")
const FighterSim := preload("res://minigames/mongo_fighters/fighter_sim.gd")
const FighterMove := preload("res://minigames/mongo_fighters/fighter_move.gd")
const Arena := preload("res://minigames/mongo_fighters/arena.gd")


## probe, probe_treffer, probe_block: Übungskampf für Neulinge (mit --probe --ohne-bot)
static func lage(game: Minigame, name: String) -> void:
	if name.begins_with("probe"):
		await _practice(game, name)
		return
	var parts := name.split("_")
	game._rng.seed = 5
	game._bot = null
	var ids: Array = ["brummbaer", "funkel", "wiesel", "ruediger"]
	for i in game.players.size():
		game._heroes[game.players[i]] = ids[(i + 3) % 4]
	if parts.size() > 1:
		game._heroes[1] = parts[1]
	for id: int in game.players:
		game._apply_hero(id)
	var puppets := Puppets.new()
	puppets.game = game
	game.add_child(puppets)
	game._begin_round()
	if parts[0].begins_with("tipp"):
		_finish_round(game, false)
		_next_round(game)
		await _wait(game, 1.2)
		game._tip(0, game._fights[0]["a"])
		if parts[0] == "tippklein":
			if game._fights.size() > 1:
				game._tip(1, game._fights[1]["b"])
			_go(game)
			puppets.brains = true
			await _wait(game, 6.5)
			game._end_fight(0, game._fights[0]["a"], game._fights[0]["b"], "K.O.!")
		return
	if parts[0] in ["tribuene", "rundensieg", "endsieg"]:
		while game._alive.size() > (4 if parts[0] == "rundensieg" else 2):
			_finish_round(game, false)
			_next_round(game)
		_go(game)
		puppets.brains = true
		await _until(game, func() -> bool: return not game._hud.tips.is_open) # so früh endet kein echter Kampf
		if parts[0] != "tribuene":
			_finish_round(game, false)
		return
	if parts[0] == "sieg":
		while game._alive.size() > 2:
			for id: int in game._out:
				game._tips.place(id, 0, game._fights[0]["a"])
			_finish_round(game, true)
			_next_round(game)
	_go(game)
	if parts[0] == "kampf":
		puppets.brains = true
		return
	var mine: int = game._fight_index_of(1)
	var fight: Dictionary = game._fights[mine]
	var enemy: int = game._opponent_of(1)
	var side := 1.0 if fight["a"] == 1 else -1.0
	var reach := 1.5
	game._sim.pos.x = -0.75 * side
	puppets.sim_of(enemy).pos.x = -0.75 * side + reach * side
	await _wait(game, 1.4)
	match parts[0]:
		"treffer":
			game._sim._start("heavy")
			await _until(game, func() -> bool: return game._views[enemy].is_held())
		"kombo":
			for i in 3:
				puppets.sim_of(enemy).pos.x = game._sim.pos.x + reach * side
				game._sim._start("light")
				var hits: int = game.event_counts["treffer"]
				await _until(game, func() -> bool: return game.event_counts["treffer"] > hits)
				game._combo[enemy]["stun_end"] = game._now() + 5.0 # hier zählen Zeitschritte, nicht die Uhr
				if i == 2:
					break
				await _wait(game, 0.12)
				game._sim.move_key = ""
		"ring":
			game._sim._start("special")
			await _wait(game, 1.0)
			game._sim._ready_at["special"] = game._sim.time + 0.2
		"ko", "sieg":
			fight["hp"][enemy] = 4.0
			puppets._serial["hp%d" % enemy] = 4.0 # kein Treffer, nur die Ausgangslage
			game._sim._start("heavy")
			if parts[0] == "ko":
				await _until(game, func() -> bool: return fight["over"])
			else:
				for id: int in game._out:
					game._tips.place(id, 0, 1)
				await _until(game, func() -> bool: return game._finale.is_running())


static func _next_round(game: Minigame) -> void:
	game._alive.assign(game._next)
	game._begin_round()


static func _go(game: Minigame) -> void:
	game._timer = 0.0
	game._server_process(0.0)


## Alle Kämpfe entscheiden; own_wins: Spieler 1 kommt weiter.
static func _finish_round(game: Minigame, own_wins: bool) -> void:
	for i in game._fights.size():
		var fight: Dictionary = game._fights[i]
		var loser: int = fight["b"]
		if 1 in [fight["a"], fight["b"]]:
			loser = 1
			if own_wins:
				loser = fight["b"] if fight["a"] == 1 else fight["a"]
		game._end_fight(i, fight["a"] if loser == fight["b"] else fight["b"], loser, "K.O.!")


static func _practice(game: Minigame, name: String) -> void:
	for id in game.players:
		game._locked[id] = true
	await _wait(game, 1.2)
	game.set_physics_process(false) # Eingaben von hier
	var goals: Dictionary = { "probe": [], "probe_treffer": ["light", "heavy"], "probe_block": ["light", "heavy", "special"] }
	var training: Node3D = game._training
	for key: String in goals[name]:
		if key != goals[name][-1] or name == "probe_block":
			training.done[key] = true
	var last := name == "probe_treffer"
	for i in 400:
		var near: bool = absf(game._sim.pos.x - training.spot) < 1.25
		var input := { "x": 0.0 if near or name == "probe" else 1.0, "attack": "heavy" if last and near else "", "block": name == "probe_block" and near }
		var p0: Vector2 = game._sim.pos
		var v0: Vector2 = game._sim.vel
		var started: String = game._sim.tick(1.0 / 60.0, input, Vector2(training.spot, 0.0))
		training.step(1.0 / 60.0, game._sim, started, p0, v0, false)
		await game.get_tree().process_frame
		if last and training.done.has("heavy") or name == "probe" and i > 40 or name == "probe_block" and training.is_winding_up() and training._swing > 0.5:
			return


static func _wait(game: Minigame, seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await game.get_tree().process_frame
		left -= game.get_process_delta_time()


static func _until(game: Minigame, done: Callable) -> void:
	for i in 900:
		if done.call():
			return
		await game.get_tree().process_frame


## Spielt die Gegner (sie haben hier keinen Rechner) und prüft Treffer in Zeitschritten statt nach der Uhr.
class Puppets extends Node:
	var game: Minigame
	var brains := false # alle schlagen selbst zu
	var _sims: Dictionary = {}
	var _bots: Dictionary = {}
	var _round := -1
	var _hits: Array = [] # [Zeit bis zum Treffer, Angreifer, Angriff]
	var _serial: Dictionary = {}

	func sim_of(id: int) -> FighterSim:
		if game._round_no != _round:
			_build()
		return game._sim if id == 1 else _sims[id]

	func _enter_tree() -> void:
		process_physics_priority = 10
		process_priority = -10

	func _build() -> void:
		_round = game._round_no
		_sims.clear()
		_hits.clear()
		for fight: Dictionary in game._fights:
			for id: int in [fight["a"], fight["b"]]:
				if id != 1:
					var sim := FighterSim.new(game._hero_of(id))
					sim.reset(-3.0 if id == fight["a"] else 3.0, 1 if id == fight["a"] else -1)
					_sims[id] = sim
				_serial[id] = sim_of(id).move_serial
				_bots[id] = FighterBot.new()
		if brains:
			game._bot = _bots.get(1)

	func _process(_delta: float) -> void:
		if game._round_no != _round:
			_build()
		for id: int in _sims:
			var index: int = game._fight_index_of(id)
			if index < 0:
				continue
			var sim: FighterSim = _sims[id]
			game._views[id].show_at(Arena.origin_of(index), sim.pos, sim.facing, sim.flags())
			game._views[id].move_key = sim.move_key
			game._views[id].move_time = sim.move_time

	func _physics_process(delta: float) -> void:
		if game._round_no != _round:
			_build()
		game._moves.clear()
		for index in game._fights.size():
			var fight: Dictionary = game._fights[index]
			for id: int in [fight["a"], fight["b"]]:
				var sim := sim_of(id)
				var other: int = game._opponent_of(id)
				if id != 1:
					sim.frozen = game._phase != game.Phase.FIGHT or fight["over"]
					if fight["over"] and fight["ko"] and fight["winner"] != id and not sim.ko:
						sim.knock_out(1 if sim.pos.x >= 0.0 else -1)
					var before: float = fight["hp"][id]
					if before < float(_serial.get("hp%d" % id, before)):
						sim.apply_hit(Vector2(sim.facing * -4.5, 1.5), 0.35, false)
					_serial["hp%d" % id] = before
					var input := { "x": 0.0 }
					if brains and not sim.frozen:
						var foe := sim_of(other)
						input = _bots[id].think(delta, sim, { "pos": foe.pos, "flags": foe.flags(), "hero": foe.hero, "move": foe.move_key,
								"serial": foe.move_serial }, [])
					sim.tick(delta, input, sim_of(other).pos)
				if sim.move_serial != _serial[id]:
					_serial[id] = sim.move_serial
					var move := sim.current_move()
					if move:
						_hits.append([move.startup + (0.0 if move.kind == FighterMove.Kind.PROJECTILE else move.active * 0.5), id, sim.move_key])
		for hit: Array in _hits.duplicate():
			hit[0] -= delta
			if hit[0] > 0.0:
				continue
			_hits.erase(hit)
			_strike(hit[1], hit[2])

	func _strike(id: int, key: String) -> void:
		var index: int = game._fight_index_of(id)
		var sim := sim_of(id)
		if index < 0 or game._fights[index]["over"] or sim.move_key != key:
			return
		var move := sim.hero.move(key)
		var other: int = game._opponent_of(id)
		if move.kind == FighterMove.Kind.PROJECTILE:
			game._server_spawn_shot(index, id, sim.pos, sim.facing, key)
			return
		if move.kind == FighterMove.Kind.SHOCKWAVE:
			game._on_effect("welle", index, sim.pos, sim.hero.id)
		var box := FighterSim.hitbox(sim.hero, move, sim.pos, sim.facing, sim.move_crouched)
		var hurt := FighterSim.hurtbox(sim_of(other).hero, sim_of(other).pos, sim_of(other).crouching)
		if box.intersects(hurt):
			game._server_hit(id, other, move, sim.pos, box.intersection(hurt).get_center())
