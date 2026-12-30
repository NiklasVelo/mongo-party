extends Node
## Messreihe des Seifenkistenrennens mit Bots, alle Kisten in einem Prozess und ohne Netz (kein Test):
##   godot --headless --path . res://tools/seifenkiste_messreihe.tscn -- --spieler 8 --partien 5 --saat 1
## Jeder Bot rechnet wie im Spiel seine eigene Kiste, die Zustände kommen sofort an. --map N misst nur diese Strecke, sonst
## fährt jede Saat auf allen. Eine Zeile je Rennen, am Ende je Strecke: Siegerzeit, alle Zielzeiten, Rempler je Kiste (jede
## Berührung zählt einmal, bis die Kisten eine halbe Sekunde getrennt waren) und wie lange sich Kisten berühren.
## Dazu Hänger: So oft kam eine Kiste 2 s lang keine 2 m weiter (und wie lange höchstens), je Rennen mit Kiste, Zeit und Stelle.
## --variante frei: ohne Hindernisse und Schlamm. Dann bleibt vom Zufall nur, was die Kisten einander tun.

const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const Game := preload("res://minigames/seifenkiste/seifenkiste.gd")
const DT := 1.0 / 60.0
## Hänger: So lange (s) kommt eine rollende Kiste keine 2 m weiter
const STUCK_TIME := 2.0


## Das Rennen auf dem Rechner eines Bots. Das erste ist zugleich der Server.
class Racer extends "res://minigames/seifenkiste/seifenkiste.gd":
	var me := 0
	var all: Array = []

	func local_id() -> int:
		return me

	func _on_finished(id: int, _place: int, time: float) -> void:
		_finish_times[id] = time
		for racer: Racer in all:
			racer._finished_local = racer._finished_local or racer.me == id
			if not racer._finish_order.has(id):
				racer._finish_order.append(id)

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
		var sum := { "win": 0.0, "best": INF, "times": [], "bumps": 0, "contact": 0.0, "stuck": 0, "worst": 0.0 }
		var races := maxi(1, CmdLine.get_value("partien", "1").to_int())
		for k in races:
			_race(count, first + k, sum)
			await get_tree().process_frame
		var times: Array = sum["times"]
		print("KISTEN-REIHE %s, %d Kisten, %d Rennen: Sieger %.2f s (bester %.2f), Ziel %.2f s (%d von %d), Rempler %.2f, Berührung %.2f s je Kiste, Hänger %d (längster %.1f s)" % [
				Game.Track.LAYOUTS[track]["name"], count, races, sum["win"] / races, sum["best"],
				times.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / maxf(times.size(), 1.0), times.size(), races * count,
				float(sum["bumps"]) / races / count, sum["contact"] / races / count, sum["stuck"], sum["worst"]])
	get_tree().quit()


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
		racer.me = id
		racer.all = racers
		racer.info = MinigameRegistry.get_info("seifenkiste")
		racer.players = ids
		racer.set_process(false)
		racer.set_physics_process(false)
		add_child(racer)
		racer.setup(ids, [])
		racer._is_bot = true
		if CmdLine.get_value("variante") == "frei":
			racer._track.hay_spots.clear()
			racer._track.mud_spots.clear()
		racer._running = true
		racers.append(racer)
	var server: Racer = racers[0]
	var apart := {} # "a:b" -> Bilder seit der letzten Berührung
	var best := {} # id -> [weiteste Stelle, Zeit dort, hängt schon]
	while not server._done:
		for racer: Racer in racers:
			racer._time += DT
			var pos := racer._pos
			racer._drive(DT)
			for id: int in ids:
				if id == racer.me or racer._finished_local:
					continue
				var other: Vector3 = racer._boxes[id].position
				var key := "%d:%d" % [racer.me, id]
				# Berührung wie im Spiel: Abstand vor dem Wegschieben (hier aus Ort und Tempo), das Spiel schiebt genau auf Abstand
				var gap := Vector2(racer._pos.x - other.x, racer._pos.z - other.z).length()
				if gap < Game.BOX_RADIUS * 2.0 + 0.005 and absf(other.y - pos.y) < 1.2:
					sum["contact"] += DT
					sum["bumps"] += 1 if apart.get(key, 999) > 30 else 0
					apart[key] = 0
				else:
					apart[key] = apart.get(key, 999) + 1
			for other: Racer in racers:
				if other != racer:
					other._boxes[racer.me].position = racer._pos
			if racer != server:
				server._net[racer.me] = racer._net[racer.me]
			var mark: Array = best.get_or_add(racer.me, [racer._last_s, racer._time, false])
			if racer._last_s > mark[0] + 2.0 or not racer._rolling or racer._finished_local:
				best[racer.me] = [racer._last_s, racer._time, false]
				continue
			sum["worst"] = maxf(sum["worst"], racer._time - mark[1])
			if racer._time - mark[1] > STUCK_TIME and not mark[2]:
				mark[2] = true
				sum["stuck"] += 1
				print("HÄNGER %s Saat %d: Kiste %d bei %.1f s, Strecke %.1f m, seitlich %.2f m, Tempo %.1f" % [racer._track.layout_name, saat, racer.me,
						racer._time, racer._last_s, racer._track.lateral(Vector2(racer._pos.x, racer._pos.z), racer._hint), racer._speed])
		server._server_tick(DT)
	var times := server._finish_times.values()
	var win: float = times.min() if not times.is_empty() else Game.TIME_LIMIT
	sum["win"] += win
	sum["best"] = minf(sum["best"], win)
	sum["times"].append_array(times)
	print("RENNEN %s Saat %d: %s" % [server._track.layout_name, saat,
			", ".join(server._finish_order.map(func(id: int) -> String: return "%d %.2f" % [id, server._finish_times[id]]))])
	for racer: Racer in racers:
		racer.free()
