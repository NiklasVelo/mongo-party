extends Node
## Messreihe von Rocket Mongos mit Bots, alle Autos in einem Prozess und ohne Netz (kein Test):
##   godot --headless --path . res://tools/rocket_messreihe.tscn -- --spieler 5 --partien 40 --saat 1
## Gerechnet wird wie im Spiel: 3 Minuten, bei Gleichstand 1 Minute mit Golden Goal, Boostfelder, und das kleinere Team hat
## schwerere Autos und füllt den Boost schneller nach. Ungerade Spielerzahl: ein Team hat einen mehr, die Seite wechselt mit
## der Saat; am Ende steht, wie oft das kleinere gewinnt.

const CmdLine := preload("res://core/cmdline.gd")
const Game := preload("res://minigames/rocket_mongos/rocket_mongos.gd")
const Arena := Game.Arena
const DT := 1.0 / 60.0


func _ready() -> void:
	var count := clampi(CmdLine.get_value("spieler", "5").to_int(), 2, 12)
	var first := CmdLine.get_value("saat", "1").to_int()
	var wins := [0, 0]
	var goals := [0, 0]
	var small := [0, 0, 0] # Siege, Niederlagen, unentschieden des kleineren Teams
	for saat in range(first, first + maxi(1, CmdLine.get_value("partien", "1").to_int())):
		var score := _play(count, saat)
		var lead := signi(score[0] - score[1])
		if lead != 0:
			wins[0 if lead > 0 else 1] += 1
		var few := 1 - saat % 2 # das kleinere Team
		goals[0] += score[few]
		goals[1] += score[1 - few]
		small[2 if lead == 0 else (0 if (lead > 0) == (few == 0) else 1)] += 1
		print("PARTIE Saat %d: %d : %d" % [saat, score[0], score[1]])
		await get_tree().process_frame
	print("ROCKET-REIHE %d Spieler: Orange %d, Blau %d, unentschieden %d" % [count, wins[0], wins[1], small[2]])
	if count % 2 == 1:
		print("ROCKET-REIHE %d gegen %d: das kleinere Team gewinnt %d, verliert %d, unentschieden %d, Tore %d : %d" % [
				count / 2 + 1, count / 2, small[0], small[1], small[2], goals[0], goals[1]])
	get_tree().quit()


## Eine Partie; bei ungerader Zahl hat Team saat % 2 einen Spieler mehr. Liefert die Tore beider Teams.
func _play(count: int, saat: int) -> Array[int]:
	seed(saat)
	var arena := Arena.new()
	arena.setup(count)
	var split: Array = [[], []]
	for id in range(1, count + 1):
		split[(id - 1 + saat) % 2].append(id)
	var cars := {}
	var bots := {}
	var team_of := {}
	for team in 2:
		for id: int in split[team]:
			cars[id] = Game.CarPhysics.new()
			bots[id] = Game.RocketBot.new(id * 7919 + saat * 104729)
			team_of[id] = team
			if split[team].size() < split[1 - team].size():
				cars[id].regen *= Game.SMALL_TEAM_REGEN
	var ball := Game.BallPhysics.new()
	var rams := Game.RamPhysics.new()
	var kickoff := func() -> void:
		ball.reset()
		rams.clear()
		for team in 2:
			var spots: Array = arena.kickoff_spots(team, split[team].size())
			for i in split[team].size():
				cars[split[team][i]].place(spots[i][0], spots[i][1])
	kickoff.call()
	var score: Array[int] = [0, 0]
	var ready_at := []
	ready_at.resize(arena.pads.size())
	ready_at.fill(0.0)
	var time := 0.0
	var overtime := false
	while true:
		time += DT
		if not overtime and time >= Game.GAME_TIME:
			if score[0] != score[1]:
				break
			overtime = true
			kickoff.call()
		elif time >= Game.GAME_TIME + Game.OVERTIME:
			break
		for id: int in cars:
			var car: Game.CarPhysics = cars[id]
			var mates := []
			var foes := []
			for other: int in cars:
				if other != id:
					(mates if team_of[other] == team_of[id] else foes).append(cars[other].pos)
			car.step(bots[id].think(car, ball.pos, ball.vel, team_of[id], arena, mates, foes, DT), DT, arena)
			ball.hit_by_car(car.pos, car.basis, car.vel)
			_take_pads(car, arena, ready_at, time)
		ball.step(DT, arena)
		var bodies := []
		for id: int in cars:
			bodies.append({ "id": id, "pos": cars[id].pos + Vector3.UP * 0.5, "vel": cars[id].vel, "radius": Game.RAM_RADIUS,
					"mass": Game.SMALL_TEAM_MASS if split[team_of[id]].size() < split[1 - team_of[id]].size() else 1.0 })
		for hit: Dictionary in rams.step(bodies, DT):
			cars[hit["a"]].push(hit["dv_a"])
			cars[hit["b"]].push(hit["dv_b"])
		var side := arena.goal_side(ball.pos, Game.BallPhysics.RADIUS)
		if side != 0:
			score[1 - Arena.defender_of_side(side)] += 1
			if overtime:
				break
			kickoff.call()
	return score


## Boostfelder wie _check_pads im Spiel.
func _take_pads(car: Game.CarPhysics, arena: Arena, ready_at: Array, time: float) -> void:
	if car.boost >= 99.0 or car.pos.y > 2.0:
		return
	for i in arena.pads.size():
		var pad: Dictionary = arena.pads[i]
		var reach := Arena.PAD_RADIUS * (1.0 if pad["big"] else 0.6) + 0.8
		if ready_at[i] <= time and Vector2(pad["pos"].x - car.pos.x, pad["pos"].z - car.pos.z).length() <= reach:
			ready_at[i] = time + (Arena.BIG_PAD_COOLDOWN if pad["big"] else Arena.SMALL_PAD_COOLDOWN)
			car.boost = minf(100.0, car.boost + (Arena.BIG_PAD_BOOST if pad["big"] else Arena.SMALL_PAD_BOOST))
