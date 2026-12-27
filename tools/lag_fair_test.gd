extends Node3D
## Lag und faire Treffer (Task 3276): core/lag_fair.gd, core/move_guard.gd, core/connection_watch.gd.
##   godot --headless --path . res://tools/lag_fair_test.tscn
## Gegenprobe: `-- --ohne rueckrechnung | deckel | sprungpruefung | alter` schaltet einen Schutz ab; der Test muss dann rot werden.
##
## - Simuliertes Netz mit fester Saat und eigener Uhr (Opfer -> Server -> Schütze -> Server, mit Laufzeit, Schwankung, Verlust und
##   Aussetzern): Wer genau auf die gezeigte Figur zielt, trifft sie, mit und ohne Netz-Sync. Ein hängender Schütze gewinnt nichts.
## - Erfundene, zu alte und unsinnige Angaben
## - Das echte Spiel: Scharfschützen, Lasertag, Mongo Royale und Sniper vs Runner prüfen Schüsse an der gesehenen Stelle
## - Sprünge: Aussetzer, Schübe, Fall, Neueinstieg, Rückstoß
## - Symbol: Regeln, und dass es nie ohne den Namen zu sehen ist

const LagFair := preload("res://core/lag_fair.gd")
const MoveGuard := preload("res://core/move_guard.gd")
const RemoteMotion := preload("res://core/remote_motion.gd")
const ConnectionWatch := preload("res://core/connection_watch.gd")
const ConnectionHint := preload("res://ui/connection_hint.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const CmdLine := preload("res://core/cmdline.gd")
const FRAME := 1.0 / 60.0
const RADIUS := 0.42
const TARGET := 2 # Opfer in den Szenen, 1 = Host, 3 = Schütze

var _failed := 0
var _checks := 0
var _without := CmdLine.get_value("ohne")


func _ready() -> void:
	GameManager.set_process(false)
	NetworkManager.connection_watch.set_process(false)
	NetworkManager.mode = NetworkManager.Mode.HOST
	_players()
	_test_victim_lag()
	_test_shooter_lag()
	_test_claims()
	await _test_capsule()
	_test_guard()
	await _test_sniper()
	await _test_other_games()
	await _test_sync_guard()
	_test_watch()
	await _test_icon()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: " + what)


func _players(count := 3) -> void:
	NetworkManager.players.clear()
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }


# --- Simuliertes Netz -----------------------------------------------------------------------------------

## Bahn des Opfers: läuft mit 6,5 m/s und schlägt alle 0,7 s einen Haken.
func _truth(t: float) -> Vector3:
	var turn := fmod(t, 1.4)
	return Vector3(6.5 * t * 0.6, 0.0, 6.5 * 0.8 * (turn if turn < 0.7 else 1.4 - turn))


## Fremde Figur beim Schützen: RemoteMotion oder (ohne Netz-Sync) der Puffer aus PlayerAvatar, hier mit eigener Uhr.
class Viewer:
	var motion: RemoteMotion
	var buffer: Array = []
	var offset := INF
	var last := -1.0
	var gap := 0.05
	var time := INF
	var pos := Vector3.ZERO

	func push(s: Array, now: float) -> void:
		motion.push(s[0], s[1], 0.0, "run", now)
		offset = minf(offset, now - float(s[0]))
		gap = maxf(now - last, gap * 0.97) if last >= 0.0 else gap
		last = now
		if buffer.is_empty() or float(s[0]) > float(buffer[-1][0]):
			buffer.append(s)

	func show(now: float) -> void:
		if last < 0.0:
			return
		if RemoteMotion.is_active(motion.game_id):
			pos = motion.sample(FRAME, now)[0]
			time = motion.view_time(now)
			return
		offset += 0.1 * FRAME
		time = now - offset - clampf(0.05 + gap, 0.1, 0.6)
		while buffer.size() >= 2 and float(buffer[1][0]) <= time:
			buffer.pop_front()
		var goal: Vector3 = buffer[0][1]
		if buffer.size() >= 2 and float(buffer[0][0]) <= time:
			goal = goal.lerp(buffer[1][1], (time - float(buffer[0][0])) / (float(buffer[1][0]) - float(buffer[0][0])))
		pos = pos.lerp(goal, 1.0 - exp(-30.0 * FRAME)) if pos.distance_to(goal) < 6.0 else goal


## Spielt 40 s. net: up (Laufzeit Opfer -> Server), down (Server -> Schütze), back (Schuss -> Server), jitter, loss, victim_gap /
## shooter_gap / shot_gap [alle x s, so lange]. Gibt { shots, hits, old_hits, dropped, worst } zurück: getroffen an der gesehenen
## Stelle, nach der alten Prüfung (Figur beim Server), zu alt, größte Abweichung (m).
func _simulate(game: String, net: Dictionary, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var server := LagFair.new(game)
	var host := Viewer.new() # was der Server selbst zeigt: die alte Prüfung (Puffer)
	host.motion = RemoteMotion.new("pferderennen")
	var viewer := Viewer.new()
	viewer.motion = RemoteMotion.new(game, 6.0)
	var to_server: Array = [] # [Ankunft, Zustand]
	var to_viewer: Array = []
	var shots: Array = [] # [Ankunft, Angabe, gezeigte Stelle]
	var pending: Array = []
	var result := { "shots": 0, "hits": 0, "old_hits": 0, "dropped": 0, "worst": 0.0 }
	var ping: float = net["down"] + net["back"]
	var send := 0.0
	var spread := 0.0
	var shot_at := 3.0
	var start := 100.0
	for step in int(40.0 / FRAME):
		var t := step * FRAME
		var now := start + t
		if t >= send:
			send += 0.05
			if not _in_gap(net.get("victim_gap", []), t) and rng.randf() >= net.get("loss", 0.0):
				to_server.append([now + net["up"] + rng.randf() * net.get("jitter", 0.0), [t, _truth(t)]])
		for packet: Array in _arrived(to_server, now):
			server.push(TARGET, packet[0], packet[1], 0.0, "run", now)
			host.push(packet, now)
			pending.append(packet)
		server.step(FRAME, now)
		host.show(now)
		if t >= spread:
			spread += 0.05
			if not pending.is_empty() and not _in_gap(net.get("shooter_gap", []), t) and rng.randf() >= net.get("loss", 0.0):
				to_viewer.append([now + net["down"] + rng.randf() * net.get("jitter", 0.0), pending])
			pending = []
		for packet: Array in _arrived(to_viewer, now):
			for state: Array in packet:
				viewer.push(state, now)
		viewer.show(now)
		if t >= shot_at:
			shot_at += 0.23
			var hold := 0.0
			if _in_gap(net.get("shot_gap", []), t):
				hold = net["shot_gap"][1] - fmod(t, net["shot_gap"][0])
			shots.append([now + net["back"] + hold + rng.randf() * net.get("jitter", 0.0), [viewer.time, viewer.pos]])
		for claim: Array in _arrived(shots, now):
			result["shots"] += 1
			var aim: Vector3 = claim[1]
			result["old_hits"] += int(aim.distance_to(host.pos) <= RADIUS)
			var seen: Variant = _seen(server, claim, ping, now, host)
			if seen.is_empty():
				result["dropped"] += 1
				continue
			result["hits"] += int(aim.distance_to(seen[0]) <= RADIUS)
			result["worst"] = maxf(result["worst"], aim.distance_to(seen[0]))
	return result


## seen() oder, als Gegenprobe, ohne den Schutz.
func _seen(server: LagFair, claim: Array, ping: float, now: float, host: Viewer) -> Variant:
	if _without == "rueckrechnung":
		return [host.pos, 0.0, "run"]
	if _without == "deckel":
		return [claim[1], 0.0, "run"]
	return server.seen(TARGET, claim, ping, now)


func _in_gap(gap: Array, t: float) -> bool:
	return not gap.is_empty() and t > 2.0 and fmod(t, gap[0]) < gap[1]


## Fällige Pakete in der Reihenfolge der Ankunft; überholte fallen weg (unreliable_ordered).
func _arrived(queue: Array, now: float) -> Array:
	var due := queue.filter(func(p: Array) -> bool: return p[0] <= now)
	for p: Array in due:
		queue.erase(p)
	due.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return due.map(func(p: Array) -> Variant: return p[1])


## Das Opfer hängt: Der Schütze trifft, was er sieht.
func _test_victim_lag() -> void:
	var nets := {
		"gute Leitung": { "up": 0.02, "down": 0.02, "back": 0.02, "jitter": 0.005 },
		"Opfer mit 200 ms Laufzeit": { "up": 0.2, "down": 0.03, "back": 0.03, "jitter": 0.01 },
		"Opfer schwankt stark": { "up": 0.1, "down": 0.03, "back": 0.03, "jitter": 0.04 },
		"Opfer mit Aussetzern von 0,4 s": { "up": 0.08, "down": 0.03, "back": 0.03, "jitter": 0.01, "victim_gap": [1.9, 0.4] },
		"Opfer mit Aussetzern von 1 s": { "up": 0.08, "down": 0.03, "back": 0.03, "jitter": 0.01, "victim_gap": [3.1, 1.0] },
		"10 % Verlust": { "up": 0.05, "down": 0.04, "back": 0.04, "jitter": 0.02, "loss": 0.1 },
	}
	for game: String in ["scharfschuetzen", "runner_sniper"]: # Hybrid und der alte Puffer
		for what: String in nets:
			var r := _simulate(game, nets[what], 7)
			var share: float = float(r["hits"]) / r["shots"]
			print("%-16s %-32s gesehen %3d %%, alte Prüfung %3d %%, größte Abweichung %.2f m" % [game, what, roundi(share * 100.0),
					roundi(100.0 * r["old_hits"] / r["shots"]), r["worst"]])
			_check(r["shots"] > 100, "%s, %s: zu wenige Schüsse" % [game, what])
			_check(share >= (0.95 if nets[what].has("loss") else 0.97), "%s, %s: nur %d %% treffen, was sie sehen" % [game, what, roundi(share * 100.0)])
	# Bleibt die Figur beim Schützen stehen, weil das Opfer hängt, zählt der Treffer auf sie
	var gap := _simulate("scharfschuetzen", nets["Opfer mit Aussetzern von 1 s"], 3)
	_check(gap["hits"] > gap["old_hits"], "Aussetzer: nicht besser als vorher")


## Der Schütze hängt: Was er dadurch falsch sieht, zählt nicht.
func _test_shooter_lag() -> void:
	# Er bekommt nichts mehr, die Figur steht bei ihm still. In Wahrheit ist sie weg.
	var frozen := _simulate("scharfschuetzen", { "up": 0.03, "down": 0.03, "back": 0.03, "shooter_gap": [2.0, 1.2] }, 5)
	var fine := _simulate("scharfschuetzen", { "up": 0.03, "down": 0.03, "back": 0.03 }, 5)
	print("Schütze empfängt nichts: %d von %d treffen (ohne Hänger %d von %d)" % [frozen["hits"], frozen["shots"], fine["hits"], fine["shots"]])
	_check(frozen["hits"] < 0.75 * fine["hits"], "Schütze mit Standbild trifft weiter")
	# Seine Schüsse bleiben liegen und kommen gesammelt an
	var held := _simulate("scharfschuetzen", { "up": 0.03, "down": 0.03, "back": 0.03, "shot_gap": [2.0, 1.2] }, 5)
	print("Schüsse hängen fest: %d von %d treffen, %d zu alt" % [held["hits"], held["shots"], held["dropped"]])
	_check(held["dropped"] > 10 and held["hits"] < 0.85 * fine["hits"], "Alte Schüsse zählen")
	# Sehr langer Ping: höchstens MAX_REWIND zurück
	var slow := _simulate("scharfschuetzen", { "up": 0.03, "down": 0.25, "back": 0.25 }, 5)
	print("Schütze mit 500 ms Ping: %d von %d treffen" % [slow["hits"], slow["shots"]])
	_check(slow["hits"] < 0.8 * fine["hits"], "500 ms Ping: Schütze trifft weiter wie ohne Lag")
	_check(slow["hits"] > 0, "500 ms Ping: gar kein Treffer mehr")


## Läuft mit 6,5 m/s geradeaus an z = 0 entlang; bis now = 105 ist alles angekommen.
func _straight(game: String) -> LagFair:
	var server := LagFair.new(game)
	for i in 301:
		var now := 100.0 + i * FRAME
		if i % 3 == 0:
			server.push(TARGET, i * FRAME, Vector3(6.5 * i * FRAME, 0, 0), 0.0, "run", now)
		server.step(FRAME, now)
	return server


func _test_claims() -> void:
	for game: String in ["scharfschuetzen", "runner_sniper"]:
		var server := _straight(game)
		var now := 105.0
		var track: LagFair.Track = server._tracks[TARGET]
		var view := track.view_now(now)
		var at := func(time: float) -> Vector3: return Vector3(6.5 * time, 0, 0)
		var honest: Array = server.seen(TARGET, [view - 0.1, at.call(view - 0.1)], 0.06, now)
		_check(honest[0].distance_to(at.call(view - 0.1)) < 0.05, "%s: ehrliche Angabe landet %s" % [game, honest[0]])
		# Älter, als der Ping erklärt: gekürzt auf Ping + SLACK
		var capped: Array = [at.call(view - 0.5)] if _without == "deckel" else server.seen(TARGET, [view - 0.5, at.call(view - 0.5)], 0.02, now)
		_check(capped[0].x > at.call(view - 0.02 - LagFair.SLACK).x - LagFair.TOLERANCE - 0.05, "%s: Angabe nicht gedeckelt: %s" % [game, capped[0]])
		_check(LagFair.allowed_age(5.0) == LagFair.MAX_REWIND and LagFair.allowed_age(0.0) == LagFair.SLACK, "Grenzen von allowed_age")
		# Zu alt: kein Treffer möglich
		var old: Array = [Vector3.ZERO] if _without == "alter" else server.seen(TARGET, [view - LagFair.TOO_OLD - 0.05, at.call(view)], 5.0, now)
		_check(old.is_empty(), "%s: zu alter Schuss trifft" % game)
		# Aus der Zukunft: verworfen, es zählt der Ping
		var rejected: int = server.stats["rejected"]
		var future: Array = server.seen(TARGET, [view + 1.0, Vector3(999, 0, 0)], 0.1, now)
		_check(server.stats["rejected"] == rejected + 1 and future[0].distance_to(at.call(view - 0.1)) < 0.05, "%s: Zukunft angenommen: %s" % [game, future])
		# Erfundene Stelle: höchstens TOLERANCE neben der echten
		var moved: Array = server.seen(TARGET, [view, at.call(view) + Vector3(0, 0, 30)], 0.0, now)
		_check(moved[0].distance_to(at.call(view)) <= LagFair.TOLERANCE + 0.05, "%s: erfundene Stelle gilt: %s" % [game, moved[0]])
		_check(server.seen(TARGET, [], 0.0, now) == null and server.seen(77, [], 0.1, now) == null, "%s: Verlauf ohne Spieler oder Ping" % game)
		_check(track.records.size() < 120, "%s: Verlauf wächst: %d" % [game, track.records.size()])
	var junk := LagFair.parse([1, "x", [2, 3, Vector3.ZERO], [2, NAN, Vector3.ZERO], [2, 1.0, Vector3(INF, 0, 0)], [2, 1.0], [2, 1.0, Vector3.ONE], []])
	_check(junk == { 2: [1.0, Vector3.ONE] }, "Unsinn nicht aussortiert: %s" % junk)
	# Gesprungen: nie eine Stelle dazwischen
	var server := _straight("runner_sniper")
	server.push(TARGET, 5.05, Vector3(500, 0, 0), 0.0, "idle", 105.05)
	for i in 6:
		var spot: Vector3 = (server._tracks[TARGET] as LagFair.Track).at(4.98 + i * 0.015)[0]
		_check(spot.x < 40.0 or spot.x > 499.0, "Zwischen Start und Ziel eines Sprungs: %s" % spot)


## Der gerechnete Strahl gegen die Kapsel trifft genau wie der von Jolt.
func _test_capsule() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1 << 9
	var shape := CapsuleShape3D.new()
	shape.height = 1.9
	shape.radius = RADIUS
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position.y = 0.95
	body.add_child(collision)
	add_child(body)
	body.global_position = Vector3(3, 500, -2)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var hits := 0
	var wrong := 0
	for i in 2000:
		var from := body.global_position + Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized() * rng.randf_range(3.0, 60.0)
		var to := body.global_position + Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.3, 2.2), rng.randf_range(-0.7, 0.7))
		to = from + (to - from).normalized() * 100.0
		var query := PhysicsRayQueryParameters3D.create(from, to, 1 << 9)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		var own := LagFair.ray_capsule(from, to, body.global_position, 1.9, RADIUS)
		hits += int(not hit.is_empty())
		if hit.is_empty() != (own < 0.0) or (not hit.is_empty() and absf(from.distance_to(hit["position"]) - own) > 0.03):
			wrong += 1
	_check(hits > 500 and hits < 1900 and wrong <= 4, "Kapsel: %d von 2000 anders als die Physik (%d Treffer)" % [wrong, hits])
	_check(LagFair.ray_capsule(Vector3(0, 1, 0), Vector3(0, 1, 9), Vector3.ZERO, 1.9, RADIUS) < 0.0, "Kapsel: Start darin")
	_check(absf(LagFair.ray_capsule(Vector3(0, 9, 0), Vector3(0, -9, 0), Vector3.ZERO, 1.9, RADIUS) - 7.1) < 0.02, "Kapsel: von oben")
	body.free()


# --- Sprünge ----------------------------------------------------------------------------------------

func _guard(extra := 0.0) -> MoveGuard:
	return MoveGuard.new(func(_id: int) -> float: return PlayerAvatar.SPEED, extra)


## Läuft sekundenlang; packets: [Zeit der Ankunft, Stelle]. Gibt die Zahl der Ablehnungen zurück.
func _feed(guard: MoveGuard, from: Vector3, packets: Array) -> int:
	var last := from
	var refused := 0
	for p: Array in packets:
		var back := guard.check(2, last, p[1], p[0])
		if _without == "sprungpruefung":
			back = []
		refused += int(not back.is_empty())
		last = p[1] if back.is_empty() else back[0]
	return refused


func _test_guard() -> void:
	var run := func(t: float) -> Vector3: return Vector3(PlayerAvatar.SPEED * t, 0, 0)
	var steady: Array = range(1200).map(func(i: int) -> Array: return [i * 0.05, run.call(i * 0.05)])
	_check(_feed(_guard(), Vector3.ZERO, steady) == 0, "Dauerlauf wird begrenzt")
	# Pakete in Schüben: 0,5 s nichts, dann alle auf einmal, eine Minute lang
	var bursts: Array = range(1200).map(func(i: int) -> Array: return [ceilf(i * 0.05 / 0.5) * 0.5, run.call(i * 0.05)])
	_check(_feed(_guard(), Vector3.ZERO, bursts) == 0, "Schübe werden begrenzt")
	# Aussetzer mit Verlust: 1 s ist noch erlaubt, 3 s nicht mehr
	for gap: Array in [[0.4, true], [1.0, true], [3.0, false]]:
		var packets := steady.filter(func(p: Array) -> bool: return p[0] <= 5.0 or p[0] >= 5.0 + float(gap[0]))
		_check((_feed(_guard(), Vector3.ZERO, packets) == 0) == gap[1], "Aussetzer von %.1f s, Sprung %.1f m" % [gap[0], gap[0] * PlayerAvatar.SPEED])
	# Alle 5 s ein Aussetzer von 0,8 s: nie zurückgesetzt
	var rough := steady.filter(func(p: Array) -> bool: return fmod(p[0], 5.0) > 0.8)
	_check(_feed(_guard(), Vector3.ZERO, rough) == 0, "Wer kurz ruckelt, wird zurückgesetzt")
	# Der Server hing 3 s, danach kommt alles auf einmal
	var stuck := _guard()
	_feed(stuck, Vector3.ZERO, steady.slice(0, 100))
	stuck.forgive(3.0)
	_check(_feed(stuck, run.call(4.95), range(100, 160).map(func(i: int) -> Array: return [8.0, run.call(i * 0.05)])) == 0, "Hänger des Servers kostet die Spieler Weg")
	# Kurz weg, aber stehen geblieben: nie ein Problem
	_check(_feed(_guard(), Vector3.ZERO, [[0.0, Vector3.ZERO], [9.0, Vector3(0.5, 0, 0)]]) == 0, "Lange weg, aber am Platz")
	# Teleport ohne Ansage, auch gleich nach einem Aussetzer
	_check(_feed(_guard(), Vector3.ZERO, [[0.0, Vector3.ZERO], [0.05, Vector3(20, 0, 0)]]) == 1, "Teleport angenommen")
	_check(_feed(_guard(), Vector3.ZERO, [[0.0, Vector3.ZERO], [2.0, Vector3(0, 25, 0)]]) == 1, "Flug nach oben angenommen")
	# Sprung (8 m/s) und langer Fall aus 30 m
	var fall: Array = range(50).map(func(i: int) -> Array:
		var t := i * 0.05
		return [t, Vector3(3.0 * t, maxf(0.0, 30.0 + 8.0 * t - 12.0 * t * t), 0)])
	_check(_feed(_guard(), Vector3(0, 30, 0), fall) == 0, "Sprung vom Turm wird begrenzt")
	# Schub mit 17 m/s (Mechs)
	var dash: Array = range(60).map(func(i: int) -> Array: return [i * 0.05, Vector3(6.5 * i * 0.05 + 7.0 * minf(1.0, i / 7.0), 0, 0)])
	_check(_feed(_guard(10.0), Vector3.ZERO, dash) == 0, "Schub wird begrenzt")
	# Angesagter Sprung: erst noch alte Meldungen, dann der neue Platz
	var guard := _guard()
	var home := Vector3(60, 0, 60)
	guard.check(2, Vector3.ZERO, Vector3.ZERO, 0.0)
	guard.allow_jump(2, home, 0.1)
	_check(_feed(guard, Vector3.ZERO, [[0.15, Vector3(0.3, 0, 0)], [0.2, Vector3(0.6, 0, 0)], [0.4, home], [0.45, home + Vector3(0.3, 0, 0)]]) == 0,
			"Neueinstieg wird begrenzt")
	_check(not guard.check(2, home, Vector3.ZERO, 0.5).is_empty() or _without == "sprungpruefung", "Sprung gilt zweimal")
	# Erst nach einem Aussetzer gemeldet, da schon losgelaufen
	guard = _guard()
	guard.allow_jump(2, home, 0.0)
	_check(guard.check(2, Vector3.ZERO, home + Vector3(6, 0, 0), 1.5).is_empty(), "Neueinstieg mit Lag wird begrenzt")
	# Bleibt am alten Platz: muss nach JUMP_TIME an den neuen
	guard = _guard()
	guard.allow_jump(2, home, 0.0)
	var back := guard.check(2, Vector3.ZERO, Vector3.ZERO, MoveGuard.JUMP_TIME + 0.1)
	_check(not back.is_empty() and back[0] == home, "Neuer Durchgang: bleibt am alten Platz")
	_check(guard.may_correct(2, 9.0) and not guard.may_correct(2, 9.2) and guard.may_correct(2, 9.6), "Takt der Korrekturen")


# --- Echte Spiele ------------------------------------------------------------------------------------

func _start(id: String, count := 3) -> Minigame:
	NetworkManager.mode = NetworkManager.Mode.HOST
	_players(count)
	GameManager.phase = GameManager.Phase.INTRO # nichts übers Netz schicken
	GameManager.round_seed = 0
	seed(1)
	var info := MinigameRegistry.get_info(id)
	var game: Minigame = load(info.scene_path).instantiate()
	game.info = info
	for player in range(1, count + 1):
		game.players.append(player)
		game.player_names[player] = "Spieler %d" % player
	add_child(game)
	game.setup(game.players, [])
	game.set_process(false)
	game.set_physics_process(false)
	return game


## Opfer läuft 1 s lang quer von goal weg. Danach steht die Uhr (LagFair.fixed_clock). Ergebnis: [gezeigte Stelle vor age Sekunden, Angabe dazu].
func _run_victim(avatars: AvatarSync, goal: Vector3, side: Vector3, age: float) -> Array:
	LagFair.fixed_clock = 500.0 # sonst hinge das Ergebnis davon ab, wie schnell der Rechner ist
	var start := 499.0
	for i in 61:
		var now := start + i * FRAME
		if i % 3 == 0:
			var pos := goal + side * (6.5 * i * FRAME)
			avatars._latest[TARGET] = [pos, 0.0, "run", 50.0 + i * FRAME]
			avatars.lag_fair.push(TARGET, 50.0 + i * FRAME, pos, 0.0, "run", now)
		avatars.lag_fair.step(FRAME, now)
	var track: LagFair.Track = avatars.lag_fair._tracks[TARGET]
	var time := track.view_now(LagFair.clock()) - age
	var pos: Vector3 = track.at(time)[0]
	return [pos, [[TARGET, time, pos]]]


func _claims(claims: Array) -> Array:
	return [] if _without == "rueckrechnung" else claims


func _free(from: Vector3, to: Vector3) -> bool:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty()


## Schütze und Ziel mit freier Bahn, auch 7 m weit zur Seite: [Schütze, Ziel, Seite]
func _open_line(game: Minigame) -> Array:
	for far in 14:
		for i in 24:
			var goal := Vector3(cos(TAU * i / 24.0), 0, sin(TAU * i / 24.0)) * (3.0 * far)
			for j in 24:
				var dir := Vector3(cos(TAU * j / 24.0), 0, sin(TAU * j / 24.0))
				var from := goal + dir * 14.0
				var side := dir.cross(Vector3.UP)
				if game._map.is_free(goal) and game._map.is_free(from) and range(0, 8).all(func(x: int) -> bool:
						return [0.4, 1.0, 1.6].all(func(y: float) -> bool:
							return _free(from + Vector3.UP * 1.6, goal - dir * 0.5 + side * x + Vector3.UP * y))):
					return [from, goal, side]
	return []


func _test_sniper() -> void:
	var game := _start("scharfschuetzen")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var line := _open_line(game)
	_check(not line.is_empty(), "Scharfschützen: keine freie Bahn")
	var eye: Vector3 = line[0] + Vector3.UP * 1.6
	for what: String in ["gesehen", "zu alt", "beim Server", "gefälscht", "Deckung"]:
		game._on_prepare({ "round": 1, "spawn": { 1: [Vector3(0, 0, 60), 0.0], 2: [line[1], 0.0], 3: [line[0], 0.0] }, "zone": Vector3.ZERO })
		game._on_fight()
		game._time_left = 60.0
		game._last_shot.clear()
		for id in [TARGET, 3]:
			game._avatars.get_avatar(id).set_physics_process(false)
		game._avatars.get_avatar(3).global_position = line[0]
		var wall: StaticBody3D = null
		if what == "Deckung": # Mauer vor dem Opfer
			wall = StaticBody3D.new()
			var shape := CollisionShape3D.new()
			shape.shape = BoxShape3D.new()
			(shape.shape as BoxShape3D).size = Vector3(8, 4, 8)
			wall.add_child(shape)
			game.add_child(wall)
			wall.global_position = line[0].lerp(line[1] + line[2] * 5.0, 0.5) + Vector3.UP * 1.5
			await get_tree().physics_frame
			await get_tree().physics_frame
		game._avatars.lag_fair.forget(TARGET)
		var seen := _run_victim(game._avatars, line[1], line[2], 0.9 if what == "zu alt" else 0.11)
		var now_at: Vector3 = game._avatars.lag_fair._tracks[TARGET].at(INF)[0]
		game._avatars.get_avatar(TARGET).global_position = now_at # hier steht die Figur beim Server
		var aim: Vector3 = seen[0]
		var claims: Array = _claims(seen[1])
		var want := what == "gesehen"
		if what == "beim Server": # er schießt dorthin, wo er niemanden sieht
			aim = now_at
			_check(now_at.distance_to(seen[0]) > RADIUS + 0.1, "gesehen und beim Server ist dasselbe")
		elif what == "gefälscht": # behauptet, die Figur stehe 5 m weiter
			aim = seen[0] - line[2] * 5.0
			claims = [[TARGET, claims[0][1] if not claims.is_empty() else 0.0, aim]]
		game._last_line.clear()
		game._server_shot(3, eye, (aim + Vector3.UP * 1.1 - eye).normalized(), claims)
		_check(game._alive.has(TARGET) != want, "Scharfschützen, %s: %s" % [what, "nicht getroffen" if want else "getroffen"])
		if want and not game._last_line.is_empty():
			_check((game._last_line[3][0] as Vector3).distance_to(seen[0]) < 0.2, "Kugelkamera zeigt das Opfer woanders als gesehen")
		if wall:
			wall.free()
		game._stop_bullet_camera()
	# Der Schütze hing selbst: gezeigte Figur weit zurück, letzte Meldung aktuell
	game._avatars._latest[3] = [line[0], 0.0, "run", 1.0]
	game._avatars.get_avatar(3).global_position = line[0] + Vector3(9, 0, 0)
	_check(game._avatars.is_near(3, line[0], 3.0) and not game._avatars.is_near(3, line[0] + Vector3(0, 0, 9), 3.0), "Startpunkt des Schusses")
	game.free()


## Lasertag, Mongo Royale, Sniper vs Runner: Schuss auf die gesehene Stelle, 3 m neben der Figur beim Server.
func _test_other_games() -> void:
	for id: String in ["lasertag", "battle_royale", "runner_sniper"]:
		var game := _start(id)
		await get_tree().physics_frame
		var avatars: AvatarSync = game._avatars
		_check(avatars.lag_fair != null, "%s: Rückrechnung nicht an" % id)
		var hitboxes: Dictionary = game._combat._hitboxes if id == "battle_royale" else game._hitboxes
		var size: Callable = game._combat._hitbox_size if id == "battle_royale" else game._hitbox_size
		if id == "battle_royale":
			game._phase[TARGET] = game.Phase.GROUND # bis zur Landung fliegt jeder Schuss vorbei
		(hitboxes[TARGET] as StaticBody3D).collision_layer = 4
		var high := Vector3(0, 300, 0) # über der Karte ist nichts im Weg
		avatars.lag_fair.forget(TARGET)
		avatars.get_avatar(TARGET).set_physics_process(false)
		avatars.get_avatar(TARGET).global_position = high + Vector3(20, 0, 0)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var seen := _run_victim(avatars, high, Vector3.RIGHT, 0.11)
		var from := high + Vector3(3, 1.2, 25)
		var to: Vector3 = seen[0] + Vector3.UP * 1.2
		to = from + (to - from) * 2.0
		var hit := avatars.cast_shot(3, from, to, _claims(seen[1]), hitboxes, size)
		_check(hit.get("id", -1) == TARGET, "%s: trifft nicht, was der Schütze sieht" % id)
		_check(avatars.cast_shot(3, from, to, _claims(seen[1]), hitboxes, size, [TARGET]).is_empty(), "%s: Teamkollege hält auf" % id)
		(hitboxes[TARGET] as StaticBody3D).collision_layer = 0
		_check(avatars.cast_shot(3, from, to, _claims(seen[1]), hitboxes, size).is_empty(), "%s: trifft ausgeschaltete Zone" % id)
		game.free()
		await get_tree().process_frame


## AvatarSync im Spiel: Ein unmöglicher Sprung kommt weder beim Server noch bei den anderen an.
func _test_sync_guard() -> void:
	LagFair.fixed_clock = -1.0
	for id: String in ["scharfschuetzen", "lasertag", "mongo_panzer", "mongo_mechs"]:
		var game := _start(id)
		var avatars: AvatarSync = game._avatars
		_check(avatars.move_guard != null, "%s: Sprungprüfung nicht an" % id)
		if avatars.move_guard and _without == "sprungpruefung":
			avatars.move_guard = null
		var at := avatars.get_raw_position(2)
		avatars._store_state(2, at + Vector3(0.3, 0, 0), 0.0, "run", 1.0)
		_check(avatars.get_raw_position(2).is_equal_approx(at + Vector3(0.3, 0, 0)), "%s: normale Bewegung fehlt" % id)
		avatars._pending.clear()
		avatars._store_state(2, at + Vector3(60, 0, 0), 0.0, "run", 1.05)
		_check(avatars.get_raw_position(2).distance_to(at) < 1.0 and avatars._pending.is_empty(), "%s: Sprung um 60 m kommt an" % id)
		_check(avatars.heard_recently(2), "%s: abgelehnt gilt als still" % id)
		avatars.allow_jump(2, at + Vector3(60, 0, 0))
		avatars._store_state(2, at + Vector3(60, 0, 0), 0.0, "run", 1.1)
		_check(avatars.get_raw_position(2).distance_to(at) > 50.0, "%s: angesagter Sprung abgelehnt" % id)
		game.free()
		await get_tree().process_frame


# --- Symbol ------------------------------------------------------------------------------------------

func _test_watch() -> void:
	var watch := ConnectionWatch.new() # nicht im Baum: nur die Regeln
	var beats := func(list: Array) -> Array: return list.map(func(n: int) -> Array: return [n, n * 0.25])
	_check(not watch._is_poor(beats.call(range(1, 13)), 0.05, 3.1), "gute Leitung gilt als schlecht")
	_check(watch._is_poor(beats.call(range(1, 13)), 0.3, 3.1), "300 ms Ping gilt als gut")
	_check(watch._is_poor(beats.call(range(1, 13)), 0.05, 3.9), "0,9 s Stille gilt als gut")
	_check(not watch._is_poor(beats.call([1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12]), 0.05, 3.1), "ein verlorener Takt gilt als schlecht")
	_check(watch._is_poor(beats.call([1, 2, 4, 5, 7, 8, 10, 11, 12]).filter(func(b: Array) -> bool: return b[0] != 5), 0.05, 3.1), "ein Drittel Verlust gilt als gut")
	watch.free()
	# Liste: bleibt RECOVER Sekunden stehen, verschwindet dann, Gegangene fallen heraus
	var live := NetworkManager.connection_watch
	GameManager.phase = GameManager.Phase.PLAYING
	live._beat(2, 1, 10.0)
	live._judge(10.2)
	_check(live.bad_players().is_empty(), "sofort schlecht")
	live._judge(11.0)
	_check(live.bad_players() == ([2] as Array[int]) and live.is_bad(2) and not live.is_bad(1), "Aussetzer nicht erkannt")
	for i in 20:
		live._beat(2, 2 + i, 11.1 + i * 0.25)
		live._judge(11.1 + i * 0.25)
		if i == 4:
			_check(live.is_bad(2), "Symbol verschwindet sofort")
	_check(not live.is_bad(2), "Symbol bleibt stehen")
	live._judge(30.0)
	NetworkManager.players.erase(2)
	live._judge(30.1)
	_check(live.bad_players().is_empty(), "Gegangener steht noch in der Liste")
	_players()
	# Der Client merkt selbst, dass nichts mehr kommt
	live._answered = 5.0
	live._check_own(5.5)
	_check(live.bad_players().is_empty(), "zu früh")
	live._check_own(6.0)
	_check(live.bad_players() == ([1] as Array[int]), "eigener Ausfall nicht gezeigt")
	GameManager.phase = GameManager.Phase.STANDINGS
	live._on_state_changed()
	_check(live.bad_players().is_empty(), "nach der Runde noch da")


func _test_icon() -> void:
	var live := NetworkManager.connection_watch
	var hint := ConnectionHint.new()
	add_child(hint)
	GameManager.phase = GameManager.Phase.PLAYING
	_check(not hint._panel.visible, "Schild ohne Grund")
	for language: String in Languages.choices():
		Languages.apply(language)
		live._bad.assign([2, 3])
		live.changed.emit()
		_check(hint._panel.visible and hint._text.text.contains("Spieler 2") and hint._text.text.contains("Spieler 3"), "%s: Schild für andere: %s" % [language, hint._text.text])
		live._bad.assign([2, 1])
		live.changed.emit()
		_check(not hint._text.text.contains("Spieler") and hint._text.text != "", "%s: eigenes Schild: %s" % [language, hint._text.text])
		_check(language == "de" or not hint._text.text.contains("Verbindung"), "%s: nicht übersetzt" % language)
		_check(hint._panel.get_combined_minimum_size().x <= 490.0, "%s: Schild zu breit" % language)
	Languages.apply("de")
	live._bad.assign([2])
	# In jedem Minispiel mit Figuren: Symbol nur, wo auch der Name zu sehen ist
	for id: String in ["scharfschuetzen", "lasertag", "verstecken", "battle_royale", "runner_sniper", "malerei"]:
		var game := _start(id, 4)
		GameManager.phase = GameManager.Phase.PLAYING
		live.changed.emit()
		await get_tree().process_frame
		var figure: Character = game._avatars.get_avatar(2).character
		var tag: Node3D = figure.get_node("Model/NameTag")
		var icon: Node3D = tag.get_node_or_null("Connection")
		_check(icon != null and icon.visible, "%s: kein Symbol" % id)
		_check(game._avatars.get_avatar(3).character.get_node_or_null("Model/NameTag/Connection") == null, "%s: Symbol beim Falschen" % id)
		if id == "malerei": # fällt um, während sie hängt: Die Leiche trägt weder Namen noch Symbol
			var corpse := DeathAnimation.play(figure)
			_check(corpse != null and corpse.find_children("*", "Sprite3D", true, false).is_empty(), "Leiche mit Symbol")
		if icon:
			for shown: bool in [true, false]:
				figure.set_name_visible(shown)
				_check(icon.is_visible_in_tree() == tag.is_visible_in_tree() and (shown or not icon.is_visible_in_tree()), "%s: Symbol ohne Namen" % id)
			figure.set_name_visible(true)
			figure.visible = false
			_check(not icon.is_visible_in_tree(), "%s: Symbol über versteckter Figur" % id)
		if id == "scharfschuetzen" or id == "lasertag":
			_check(not _start_shows_name(id), "%s: Gegnername ist zu sehen, das Symbol also auch" % id)
		game.free()
		await get_tree().process_frame
	live._bad.clear()
	live.changed.emit()
	_check(not hint._panel.visible, "Schild bleibt")
	hint.free()


func _start_shows_name(id: String) -> bool:
	var game := _start(id)
	var shown: bool = game._avatars.get_avatar(2).character.get_node("Model/NameTag").visible
	game.free()
	return shown
