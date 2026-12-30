extends Node
## Messreihe des Kartrennens mit Bots, alle Karts in einem Prozess und ohne Netz (kein Test):
##   godot --headless --path . res://tools/kartrennen_messreihe.tscn -- --spieler 4 --partien 5 --saat 1 --bot-staerke schwer
## Jeder Bot hat wie im Spiel sein eigenes Rennen auf seinem Rechner; Zustände, Rempler und Fortschritt kommen sofort an.
## --map N misst nur diese Strecke, sonst fährt jede Saat auf allen. Eine Zeile je Rennen, am Ende je Strecke die Mittelwerte:
## Siegerzeit, alle Zielzeiten, Rundenzeiten, Hänger (mindestens 1 s langsamer als 4 m/s), Sekunden an der Begrenzung und
## neben der Fahrbahn (je Kart), Zurücksetzungen, Drifts und wie viele davon einen Boost gaben. Dazu Berührungen je Kart (jede zählt
## einmal, bis die Karts eine halbe Sekunde getrennt waren) und wie lange sich Karts berühren.

const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const Game := preload("res://minigames/kartrennen/kartrennen.gd")
const DT := 1.0 / 60.0
const SLOW := 4.0


## Das Rennen auf dem Rechner eines Bots. Das erste ist zugleich der Server.
class Racer extends "res://minigames/kartrennen/kartrennen.gd":
	var me := 0
	var all: Array = []
	var laps: Array[float] = []

	func local_id() -> int:
		return me

	func _on_bump(a: int, dv_a: Vector3, b: int, dv_b: Vector3, _point: Vector3, _strength: float) -> void:
		for racer: Racer in all:
			if (racer.me == a or racer.me == b) and not racer._finished_local:
				racer.apply_bump(dv_a if racer.me == a else dv_b)

	func _on_finished(id: int, _place: int, time: float) -> void:
		_finish_times[id] = time
		if _finish_order.size() == 1:
			_end_timer = AFTER_FIRST
		for racer: Racer in all:
			racer._finished_local = racer._finished_local or racer.me == id
			if not racer._finish_order.has(id):
				racer._finish_order.append(id)

	func _on_lap(_id: int, time: float) -> void:
		laps.append(time)

	func _finish_game() -> void:
		_done = true


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.SERVER # keine Bilder, keine Töne
	GameManager.set_process(false)
	var count := clampi(CmdLine.get_value("spieler", "1").to_int(), 1, 12)
	var first := CmdLine.get_value("saat", "1").to_int()
	var tracks: Array = range(Game.Track.LAYOUTS.size())
	if CmdLine.has_flag("map"):
		tracks = [CmdLine.get_value("map").to_int()]
	for track: int in tracks:
		CmdLine.get_args()["course"] = str(track)
		var sum := { "win": 0.0, "times": [], "laps": [], "stuck": 0, "wall": 0.0, "off": 0.0, "rescues": 0, "drifts": 0, "boosts": 0, "bumps": 0, "contact": 0.0 }
		var races := maxi(1, CmdLine.get_value("partien", "1").to_int())
		for k in races:
			_race(count, first + k, sum)
			await get_tree().process_frame
		var times: Array = sum["times"]
		var laps: Array = sum["laps"]
		print("KART-REIHE %s, %d Karts, %d Rennen: Sieger %.2f s, Ziel %.2f s (%d von %d), Runde %.2f s (beste %.2f), Hänger %d, Wand %.2f s, daneben %.2f s, zurückgesetzt %d, Drifts %.1f, davon mit Boost %.1f, Berührungen %.2f, zusammen %.2f s" % [
				Game.Track.LAYOUTS[track]["name"], count, races, sum["win"] / races, _mean(times), times.size(), races * count,
				_mean(laps), laps.min() if not laps.is_empty() else 0.0, sum["stuck"], sum["wall"] / races / count, sum["off"] / races / count, sum["rescues"],
				float(sum["drifts"]) / races / count, float(sum["boosts"]) / races / count,
				float(sum["bumps"]) / races / count, sum["contact"] / races / count])
	get_tree().quit()


static func _mean(list: Array) -> float:
	return list.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / maxf(list.size(), 1.0)


func _race(count: int, saat: int, sum: Dictionary) -> void:
	seed(saat)
	GameManager.round_seed = saat
	NetworkManager.players.clear()
	var ids: Array[int] = []
	for id in range(2, count + 2):
		NetworkManager.players[id] = { "name": "Bot %d" % id, "color": id - 2, "ready": true, "order": id, "cosmetics": {} }
		ids.append(id)
	var racers: Array = []
	for id in ids:
		var racer := Racer.new()
		var world := Node3D.new()
		world.name = "World"
		racer.add_child(world)
		var hud := Control.new()
		hud.name = "Hud"
		racer.add_child(hud)
		hud.owner = racer
		hud.unique_name_in_owner = true
		racer.me = id
		racer.all = racers
		racer.info = MinigameRegistry.get_info("kartrennen")
		racer.players = ids
		racer.set_process(false)
		racer.set_physics_process(false)
		add_child(racer)
		racer.setup(ids, [])
		racer._is_bot = true
		racer._running = true
		racers.append(racer)
	var server: Racer = racers[0]
	var slow := {}
	var was_drifting := {}
	var apart := {} # "a:b" -> Schritte seit der letzten Berührung
	while not server._done:
		server._time += DT
		if not server._finish_order.is_empty():
			server._end_timer -= DT
		for racer: Racer in racers:
			racer._drive(DT)
			for other: Racer in racers:
				if other == racer or racer._finished_local:
					continue
				# Das Spiel schiebt genau auf Abstand, also gilt „liegt an“ als Berührung
				var key := "%d:%d" % [racer.me, other.me]
				var there: Vector3 = racer._karts[other.me].position
				if Vector2(racer._pos.x - there.x, racer._pos.z - there.z).length() < Game.KART_RADIUS * 2.0 + 0.005:
					sum["contact"] += DT
					sum["bumps"] += 1 if apart.get(key, 999) > 30 else 0
					apart[key] = 0
				else:
					apart[key] = apart.get(key, 999) + 1
			for other: Racer in racers:
				if other != racer:
					other._karts[racer.me].position = racer._pos
			if racer != server:
				server._net[racer.me] = racer._net[racer.me]
			if racer._finished_local:
				continue
			var lat := absf(racer._track.lateral(Vector2(racer._pos.x, racer._pos.z), racer._hint))
			sum["wall"] += DT if lat > Game.Track.LIMIT - Game.KART_RADIUS - 0.05 else 0.0
			sum["off"] += DT if lat > Game.Track.HALF_WIDTH + 0.6 else 0.0
			slow[racer.me] = slow.get(racer.me, 0) + 1 if server._time > 3.0 and absf(racer._speed) < SLOW else 0
			sum["stuck"] += 1 if slow[racer.me] == 60 else 0
			if racer._drifting and not was_drifting.get(racer.me, false):
				sum["drifts"] += 1
			elif not racer._drifting and was_drifting.get(racer.me, false) and racer._drift_time > Game.DRIFT_LEVEL_1:
				sum["boosts"] += 1
			was_drifting[racer.me] = racer._drifting
		server._server_tick(DT)
		for racer: Racer in racers:
			racer._progress = server._progress
	var times := server._finish_times.values()
	sum["win"] += times.min() if not times.is_empty() else Game.TIME_LIMIT
	sum["times"].append_array(times)
	sum["laps"].append_array(server.laps)
	for racer: Racer in racers:
		sum["rescues"] += racer._rescues
	print("RENNEN %s Saat %d: %s" % [Game.Track.LAYOUTS[server._track.index]["name"], saat,
			", ".join(server._finish_order.map(func(id: int) -> String: return "%d %.2f" % [id, server._finish_times[id]]))])
	for racer: Racer in racers:
		racer.free()
