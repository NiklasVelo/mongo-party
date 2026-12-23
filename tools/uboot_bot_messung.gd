extends SceneTree
## Misst, wie oft die Bots von „Leck im U-Boot“ eine Runde überleben, ohne Szene und ohne Netz (rund 20 s):
##   godot --headless --path . --script tools/uboot_bot_messung.gd -- [--runden 2000] [--bots 8]
## Je Stärke würfelt es Runden mit den echten Regeln: Die Bots laufen, schätzen den Druck, drehen Ventile. Niemand
## scheidet aus, sonst verzerren kurze Partien die Quote. Zum Vergleich dieselben Runden für jemanden, der blind steht.
## Kein Test, nur zum Abstimmen (docs/minigames.md, „Leck im U-Boot“).

const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")
const Rules := preload("res://minigames/uboot_flut/uboot_rules.gd")
const Bot := preload("res://minigames/uboot_flut/uboot_bot.gd")
const STEP := 1.0 / 30.0
const SPEED := 6.5


## Was ein Bot vom Spiel sieht (dieselben Fragen wie an uboot_flut.gd).
class View extends RefCounted:
	var world: Dictionary
	var pos := Vector3.ZERO
	var bot := Bot.new()
	var turned := 0.0
	var last := {}

	func reading(room: int) -> int:
		if room < 0 or Rules.room_at(pos) != room:
			return -1
		last[room] = world["pressure"][room]
		return last[room]

	func seen(room: int) -> int:
		return last.get(room, -1)

	func used(room: int) -> bool:
		return world["used"][room]

	func can_turn(room: int) -> bool:
		return reading(room) > 0 and not used(room)


func _init() -> void:
	var rounds := CmdLine.get_value("runden", "2000").to_int()
	var count := CmdLine.get_value("bots", "8").to_int()
	for level in 3:
		BotLevel._level = level
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var views: Array[View] = []
		for i in count:
			var view := View.new()
			view.pos = Rules.room_center(i % 4)
			view.bot.rng.seed = 100 + i
			views.append(view)
		var alive := 0
		var blind := 0
		var valves := 0
		var stood := [0, 0, 0, 0]
		for k in rounds:
			var number := k % 6 + 1
			var world := { "pressure": Rules.roll_pressure(rng), "used": [false, false, false, false] }
			for view in views:
				view.world = world
				view.last.clear()
				view.turned = 0.0
				view.bot.reset()
			var left := Rules.countdown_for(number)
			while left > 0.0:
				for view in views:
					var way: Vector2 = view.bot.think(view.pos, STEP, view, left)
					view.pos += Vector3(way.x, 0, way.y) * SPEED * STEP
					var room := Rules.room_at(view.pos)
					if view.bot.valve >= 0 and Rules.valve_at(view.pos) == view.bot.valve and view.can_turn(room):
						view.turned += STEP
						if view.turned >= Rules.VALVE_TIME:
							Rules.push_pressure(world["pressure"], room, view.bot.valve)
							world["used"][room] = true
							valves += 1
					else:
						view.turned = 0.0
				left -= STEP
			var flooded := Rules.pick_flooded(number, world["pressure"], rng)
			for view in views:
				var room := Rules.room_at(view.pos)
				alive += int(room >= 0 and not flooded.has(room))
				blind += int(not flooded.has(rng.randi_range(0, 3)))
				if room >= 0:
					stood[world["pressure"][room]] += 1
		var total := rounds * count
		print("%s: überlebt %.1f %% je Runde (blind %.1f %%), Ventile je Runde %.2f, steht am Ende bei Druck 0/1/2/3: %s" % [
				BotLevel.level_name(), 100.0 * alive / total, 100.0 * blind / total, float(valves) / rounds,
				" / ".join(stood.map(func(n: int) -> String: return "%.0f %%" % (100.0 * n / total)))])
	quit()
