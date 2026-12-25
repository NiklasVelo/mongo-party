extends RefCounted
## Besondere Lagen von „Mongo-Küche“ für tools/modus_schau.tscn, z. B.:
##   … -- --modus mongo_kueche --spieler 4 --saat 1 --ohne-bot --lagen hacken,braten,servieren,sieg --zeiten 0.1
##   hacken     drei Köche schneiden an allen drei Brettern      braten   ein Herd brät, einer ist gar, einer verbrannt
##   servieren  Spieler 1 gibt ein Gericht ab                    sieg     Schlussbild
##   gleich     Schluss mit Gleichstand
##   clip       5 s Betrieb für Lade-Clip und Menübild (docs/framework.md, „Lade-Clips“): drei schneiden und servieren, einer
##              brät. Mit --zuschauen --ohne-anzeigen und 8 Spielern, sonst steht die eigene Figur im Weg
##   probe, probe_brett, probe_teller, probe_serviert   Probegericht für Neulinge (mit --probe --ohne-bot)

const R := preload("res://minigames/mongo_kueche/kueche_rules.gd")


static func lage(game: Minigame, name: String) -> void:
	if name.begins_with("probe"):
		await _practice(game, name)
		return
	game._help._goal_left = 0.01
	game._help._card_left = 0.01
	game._kitchen_hint_after_card = false
	game._message_time = 0.0
	game.clock = 3.0
	if name == "clip":
		_clip(game)
		return
	var k: int = game.kitchen_of[1]
	var team: Array = game.members[k]
	match name:
		"hacken":
			var boards := _all(game, R.Station.BOARD)
			var what := ["tomate:r", "salat:r", "kaese:r"]
			for i in boards.size():
				game.items[k][boards[i]] = what[i]
				game.progress[k][boards[i]] = 0.2 + i * 0.1
				if i < team.size():
					_stand(game, team[i], boards[i])
			for i in 9: # knapp 1 s: mitten im Schneiden
				for n in mini(boards.size(), team.size()):
					game._workers[team[n]] = [boards[n], game.clock + 0.35]
				game._own_work = [boards[0], game.clock + 0.35]
				await _wait(game, 0.1)
		"braten":
			var stoves := _all(game, R.Station.STOVE)
			for i in stoves.size():
				game.items[k][stoves[i]] = ["fleisch:r", "fleisch:b", "fleisch:v"][i]
				game.progress[k][stoves[i]] = [3.0, R.COOK_TIME + 1.0, 0.0][i]
			_stand(game, 1, stoves[0] - 1)
			await _wait(game, 1.8)
		"servieren":
			var serve := _all(game, R.Station.SERVE)[0]
			_stand(game, 1, serve)
			game.orders[k].append([4, game.clock + 90.0, 105.0])
			game.held[1] = "teller:brot:r+fleisch:b+salat:g+tomate:g"
			await _wait(game, 0.5)
			game._rpc_use(serve)
			await _wait(game, 0.4)
		"sieg", "gleich":
			game.raw_scores[k] = 210
			game.served[k] = 6
			game.raw_scores[1 - k] = 210 if name == "gleich" else 140
			game.served[1 - k] = 5
			await _wait(game, 0.3)
			game.clock = R.ROUND_TIME
			await _wait(game, 2.0)


static func _practice(game: Minigame, name: String) -> void:
	await _wait(game, 0.5)
	for i in { "probe": 0, "probe_brett": 2, "probe_teller": 5, "probe_serviert": 7 }[name]:
		var next: Array = game._practice_next()
		_stand(game, 1, next[0])
		await _wait(game, 0.1)
		if str(next[1]).contains("schneiden"):
			game._practice_chop(next[0], R.CHOP_TIME + 0.1)
		else:
			game._practice_use(next[0])
	if name == "probe_brett":
		game._practice_chop(game._practice_next()[0], R.CHOP_TIME * 0.5)
		await _wait(game, 0.1)
	if name == "probe":
		_stand(game, 1, game._practice_next()[0] + 2)


## Vier Köche einer Küche nach Drehbuch. Weg: [Sekunde, x, z, Blick] in der Küche, dazwischen laufen sie. Tut:
## [Sekunde, Station] nimmt oder legt ab wie mit der Taste. Schneidet: [von, bis, Station].
static func _clip(game: Minigame) -> void:
	const FRONT := 3.45 # vor der vorderen Zeile, Gesicht zur Kamera
	const BACK := -3.45
	const DOWN := PI
	const UP := 0.0
	var k: int = game._cam_kitchen
	var team: Array = game.members[k]
	var row: Array = game.items[k]
	for start: Array in [[23, "tomate:r"], [15, "salat:r"], [14, "tomate:r"], [22, "teller:brot:r+fleisch:b+salat:g"],
			[9, "fleisch:r"], [10, "fleisch:v"], [31, "teller:brot:r+kaese:g"], [29, "teller:salat:g"]]:
		row[start[0]] = start[1]
	game.progress[k][23] = 0.2 # bis Sekunde 2 geschnitten
	game.progress[k][9] = R.COOK_TIME - 0.6 # gart im Bild fertig
	game.orders[k].append([4, game.clock + 90.0, 105.0])
	var cast := [
		{ "way": [[0.0, 2.5, FRONT, DOWN], [2.1, 2.5, FRONT, DOWN], [2.3, 1.5, FRONT, DOWN], [2.7, 1.5, FRONT, DOWN],
				[3.5, 5.5, FRONT, DOWN]], "tut": [[2.05, 23], [2.4, 22], [2.6, 22], [3.55, 26]], "schneidet": [[0.0, 2.0, 23]] },
		{ "way": [[0.0, -5.5, FRONT, DOWN], [2.6, -5.5, FRONT, DOWN], [2.85, -6.4, FRONT, DOWN]], "tut": [],
				"schneidet": [[0.0, 2.5, 15], [2.9, 9.0, 14]] },
		{ "way": [[0.0, 4.4, BACK, UP], [2.4, 4.4, BACK, UP], [2.8, 2.8, BACK, UP], [3.1, 2.8, BACK, UP], [3.7, 2.5, -1.3, DOWN]],
				"tut": [[2.95, 9], [3.8, 31]], "schneidet": [] },
		{ "way": [[0.0, -2.4, BACK, UP], [0.35, -2.4, BACK, UP], [1.15, 1.3, BACK, UP], [1.5, 1.3, BACK, UP], [2.5, -3.6, BACK, UP]],
				"tut": [[0.2, 4], [1.2, 8], [2.7, 3]], "schneidet": [] },
	]
	var done := {}
	var step := func(t: float) -> void:
		for i in mini(cast.size(), team.size()):
			var id: int = team[i]
			_walk(game, k, id, cast[i]["way"], t)
			for job: Array in cast[i]["schneidet"]:
				if t >= job[0] and t < job[1]:
					game._workers[id] = [job[2], game.clock + 0.1]
			for n in cast[i]["tut"].size():
				var act: Array = cast[i]["tut"][n]
				if t < act[0] or done.has([i, n]):
					continue
				done[[i, n]] = true
				var s: int = act[1]
				if game.stations[s]["type"] == R.Station.SERVE:
					game._serve(id, k, game.held.get(id, ""))
					continue
				var result := R.use(game.stations[s]["type"], row[s], game.held.get(id, ""), game.stations[s]["extra"])
				if result[0] != row[s]:
					game.progress[k][s] = 0.0
				row[s] = result[0]
				game.held[id] = result[1]
		# Näher heran als im Spiel, sonst sind Messer, Schnipsel und Dampf im kleinen Clip nicht zu erkennen
		var middle: Vector3 = R.kitchen_origin(k, game.members.size()) + Vector3(0.0, 0.0, 0.6)
		game._camera.global_position = middle + Vector3(0, 9.0, 10.0)
		game._camera.look_at(middle)
		game._camera.fov = 46.0
	step.call(0.0)
	game.create_tween().tween_method(step, 0.0, 10.0, 10.0)


static func _walk(game: Minigame, k: int, id: int, way: Array, t: float) -> void:
	var now: Array = way[-1]
	var spot := Vector3(now[1], 0.05, now[2])
	var facing: float = now[3]
	var anim := "idle"
	for i in way.size() - 1:
		var a: Array = way[i]
		var b: Array = way[i + 1]
		if t >= a[0] and t < b[0]:
			var from := Vector3(a[1], 0.05, a[2])
			var to := Vector3(b[1], 0.05, b[2])
			spot = from.lerp(to, (t - a[0]) / (b[0] - a[0]))
			facing = a[3]
			if from.distance_to(to) > 0.05:
				anim = "run"
				facing = atan2(from.x - to.x, from.z - to.z) # Blick ist -z
			break
	spot += R.kitchen_origin(k, game.members.size())
	var avatar: PlayerAvatar = game._avatars.get_avatar(id)
	avatar.global_position = spot
	avatar.facing = lerp_angle(avatar.facing, facing, 0.3) if t > 0.0 else facing
	avatar.apply_remote(spot, avatar.facing, anim)
	game._avatars._latest[id] = [spot, avatar.facing, anim, 0.0]


static func _all(game: Minigame, type: int) -> Array[int]:
	var found: Array[int] = []
	for s in game.stations.size():
		if game.stations[s]["type"] == type:
			found.append(s)
	return found


## Figur vor die Station stellen, Blick auf sie.
static func _stand(game: Minigame, id: int, s: int) -> void:
	var pos: Vector3 = game.station_world(game.kitchen_of[id], s)
	var back: bool = game.stations[s]["pos"].z < 0.0
	pos += Vector3(0, 0.05, 0.95 if back else -0.95)
	var facing := 0.0 if back else PI
	var avatar: PlayerAvatar = game._avatars.get_avatar(id)
	avatar.teleport(pos, facing)
	game._avatars._latest[id] = [pos, facing, "idle", 0.0]
	if not avatar.is_local:
		avatar.apply_remote(pos, facing, "idle")


static func _wait(game: Minigame, seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await game.get_tree().process_frame
		left -= game.get_process_delta_time()
