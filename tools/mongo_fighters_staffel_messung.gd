extends SceneTree
## Misst den Staffelkampf von Mongo Fighters mit ungleichen Teams, ohne Szene und ohne Netz (rund 2 min):
##   godot --headless --path . --script tools/mongo_fighters_staffel_messung.gd -- [--partien 200] [--teams 3:2,4:3]
## Bots mit zufälligen Helden, Regeln und Trefferboxen wie im Spiel. Die Seite des größeren Teams wechselt mit der Saat.
## Kein Test, nur zum Abstimmen (docs/minigames.md, „Mongo Fighters“).

const CmdLine := preload("res://core/cmdline.gd")
const Relay := preload("res://minigames/mongo_fighters/team_relay.gd")
const Sim := preload("res://minigames/mongo_fighters/fighter_sim.gd")
const Bot := preload("res://minigames/mongo_fighters/fighter_bot.gd")
const Move := preload("res://minigames/mongo_fighters/fighter_move.gd")
const Rules := preload("res://minigames/mongo_fighters/fight_rules.gd")
const Heroes := preload("res://minigames/mongo_fighters/hero_registry.gd")
const DT := 1.0 / 60.0

var _rng := RandomNumberGenerator.new()


## Wer gerade auf einer Seite steht.
class Fighter extends RefCounted:
	var sim: Sim
	var bot := Bot.new()
	var hp := 0.0
	var down := 0.0
	var shift := 0.0
	var combo := {}
	var attack := {} # move, t, p0, v0, face, crouched, hit
	var serial := 0


func _init() -> void:
	var count := CmdLine.get_value("partien", "200").to_int()
	for text: String in CmdLine.get_value("teams", "3:2,4:3").split(","):
		var sizes: Array = [text.get_slice(":", 0).to_int(), text.get_slice(":", 1).to_int()]
		var result := [0, 0, 0] # großes, kleines Team, unentschieden
		var points := [0.0, 0.0]
		for k in count:
			_rng.seed = 1000 + k
			var flip := k % 2 == 1
			var score := _play([sizes[1], sizes[0]] if flip else sizes)
			if flip:
				score.reverse()
			points[0] += score[0]
			points[1] += score[1]
			result[2 if Relay.shown(score[0]) == Relay.shown(score[1]) else (0 if score[0] > score[1] else 1)] += 1
		print("STAFFEL %s: größeres Team %d, kleineres %d, unentschieden %d, abgenommene Leben je Partie %.2f : %.2f" % [text, result[0], result[1],
				result[2], points[0] / count, points[1] / count])
	quit()


func _enter(fighter: Fighter, hero: Resource, x: float, shift: float) -> void:
	fighter.sim = Sim.new(hero)
	fighter.sim.reset(x, 1 if x < 0.0 else -1)
	fighter.sim.frozen = false
	fighter.hp = hero.max_hp
	fighter.down = 0.0
	fighter.shift = shift
	fighter.attack = {}


func _entry(side: int, foe_x: float) -> float:
	var x := 5.5 if side else -5.5
	return -x if absf(foe_x - x) < Relay.ENTRY_GAP else x


func _play(sizes: Array) -> Array:
	var all := Heroes.all()
	var heroes: Array = sizes.map(func(size: int) -> Array: return range(size).map(func(_i: int) -> Resource: return all[_rng.randi_range(0, all.size() - 1)]))
	var turn := [0, 0]
	var shift := Relay.shift_time(sizes)
	var sides: Array = [Fighter.new(), Fighter.new()]
	for i in 2:
		sides[i].bot._rng.seed = _rng.randi()
		_enter(sides[i], heroes[i][0], -3.0 if i == 0 else 3.0, shift)
	var points := [0.0, 0.0]
	var shots: Array = [] # [Seite, Ort, Richtung, Move, geflogen]
	var left := Relay.fight_time(sizes)
	var now := 0.0
	while left > 0.0:
		left -= DT
		now += DT
		for i in 2:
			var me: Fighter = sides[i]
			var foe: Fighter = sides[1 - i]
			if me.down > 0.0:
				me.down -= DT
				me.sim.tick(DT, {"x": 0.0, "jump": false, "crouch": false, "block": false, "attack": ""}, null)
			else:
				me.shift -= DT
			if me.down <= 0.0 and me.sim.ko or me.down <= 0.0 and me.shift <= 0.0 and left > Relay.LAST_CALL and sizes[i] > 1:
				turn[i] += 1
				_enter(me, heroes[i][turn[i] % sizes[i]], _entry(i, foe.sim.pos.x), shift)
				me.combo = { "guard_until": now + Relay.GUARD_TIME }
			if me.sim.ko:
				continue
			var seen := { "pos": foe.sim.pos, "flags": foe.sim.flags(), "hero": foe.sim.hero, "move": foe.sim.move_key, "serial": foe.sim.move_serial }
			var near: Array = shots.map(func(s: Array) -> Dictionary: return { "pos": s[1], "dir": s[2], "owner_is_me": s[0] == i, "bottom": s[1].y - s[3].projectile_size / 2.0 })
			var p0 := me.sim.pos
			var v0 := me.sim.vel
			var crouched := me.sim.crouching
			if me.sim.tick(DT, me.bot.think(DT, me.sim, seen, near), foe.sim.pos) != "":
				me.attack = { "move": me.sim.current_move(), "t": 0.0, "p0": p0, "v0": v0, "face": me.sim.facing, "crouched": crouched, "hit": false }
				me.combo.erase("guard_until")
		for i in 2:
			var me: Fighter = sides[i]
			if me.attack.is_empty():
				continue
			var move: Move = me.attack["move"]
			me.attack["t"] += DT
			if me.attack["t"] > move.total() or me.sim.ko or me.sim.move_key == "":
				me.attack = {}
				continue
			var origin := Sim.move_origin(move, me.attack["p0"], me.attack["v0"], me.attack["face"], me.attack["t"], Sim.BODY_HALF * me.sim.hero.body_scale.x)
			if me.attack["hit"]:
				continue
			if move.kind == Move.Kind.PROJECTILE:
				if me.attack["t"] >= move.startup:
					me.attack["hit"] = true
					shots.append([i, Vector2(origin.x + me.attack["face"] * 0.6 * me.sim.hero.body_scale.x, origin.y + move.projectile_height), me.attack["face"], move, 0.0])
			elif move.is_active_at(me.attack["t"]) and Sim.hitbox(me.sim.hero, move, origin, me.attack["face"], me.attack["crouched"]).intersects(_hurt(sides[1 - i])):
				if _strike(sides, points, i, move, origin, now):
					me.attack["hit"] = true
		for shot: Array in shots.duplicate():
			var step: float = shot[3].projectile_speed * DT
			shot[1].x += shot[2] * step
			shot[4] += step
			var half: float = shot[3].projectile_size / 2.0
			if Rect2(shot[1] - Vector2(half, half), Vector2(half, half) * 2.0).intersects(_hurt(sides[1 - shot[0]])) \
					and _strike(sides, points, shot[0], shot[3], shot[1] - Vector2(shot[2], 0), now) or shot[4] >= shot[3].projectile_range:
				shots.erase(shot)
	return points


func _hurt(fighter: Fighter) -> Rect2:
	return Sim.hurtbox(fighter.sim.hero, fighter.sim.pos, fighter.sim.crouching)


## Treffer wie _server_hit. false = der andere ist gerade geschützt.
func _strike(sides: Array, points: Array, i: int, move: Move, from: Vector2, now: float) -> bool:
	var foe: Fighter = sides[1 - i]
	if foe.sim.ko or Rules.is_guarded(foe.combo, now):
		return false
	var dir := 1 if foe.sim.pos.x >= from.x else -1
	var blocked := foe.sim.blocking and (foe.sim.facing > 0) == (dir < 0) and foe.attack.is_empty()
	var damage := minf(foe.hp, move.damage * (move.chip if blocked else 1.0))
	foe.hp -= damage
	points[i] += damage / foe.sim.hero.max_hp
	var combo := Rules.combo_hit(foe.combo, now, move.hitstun * (0.6 if blocked else 1.0), blocked)
	var push := Vector2(dir * move.knockback.x * (0.5 if blocked else 1.0), 0.0 if blocked else move.knockback.y)
	if combo["break"]:
		push.x = dir * maxf(absf(push.x), Rules.BREAK_PUSH)
	if not blocked:
		foe.attack = {}
	foe.sim.apply_hit(push, combo["stun"], blocked)
	if foe.hp <= 0.0:
		foe.sim.knock_out(1 if foe.sim.pos.x >= 0.0 else -1)
		foe.down = Relay.DOWN_TIME
	return true
