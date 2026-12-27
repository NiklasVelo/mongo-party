extends Node3D
## Haken beim Absender (Task 2820): Nach einem kurzen Standbild ist seine Figur bei den anderen schnell wieder ruhig.
##   godot --headless --path . res://tools/uhrversatz_test.tscn
## Gegenprobe: `-- --ohne ausgleich` stempelt wie früher mit der bloßen Schrittsumme; der Test muss dann rot werden.
##
## - Simuliert, mit fester Saat und eigener Uhr: A läuft hin und her, sein Spiel hakt 0,2 / 0,4 / 1 s, Godot verwirft die Schritte
##   über 8 je Bild. B zeigt ihn mit RemoteMotion (Vorausrechnen, Hybrid, aus) über ein Netz mit Laufzeit, Zittern und Verlust.
## - Ohne Haken (Zittern, verspätete Pakete, Verlust, schwankende Bildrate) wird nie etwas nachgetragen.
## - Echt: AvatarSync in diesem Godot, das Spiel hakt wirklich; der Zeitstempel holt die Uhr wieder ein.

const RemoteMotion := preload("res://core/remote_motion.gd")
const SendClock := preload("res://core/send_clock.gd")
const CmdLine := preload("res://core/cmdline.gd")
const STEP := 1.0 / 60.0
const MAX_STEPS := 8 # Godots Standard (physics/common/max_physics_steps_per_frame)
const HITCH_AT := 20.0
const END := 65.0
const GAMES := ["kissenschlacht", "lasertag", "pferderennen"] # Vorausrechnen, Hybrid, aus
## So viel (m) darf die Figur nach dem Haken weiter danebenliegen als je zuvor ohne Haken (und als zur selben Zeit mit einer
## fehlerfreien Uhr: Gehen im Netz mehrere Pakete hintereinander verloren, liegt jeder daneben).
const MARGIN := 0.1
const EXACT := -1.0 # tolerance für _simulate: Stempel mit fehlerfreier Uhr statt SendClock

var _failed := 0
var _checks := 0
var _tolerance := INF if CmdLine.get_value("ohne") == "ausgleich" else SendClock.TOLERANCE


func _ready() -> void:
	GameManager.set_process(false)
	NetworkManager.mode = NetworkManager.Mode.HOST
	_test_hitch()
	_test_no_false_alarm()
	_test_many_hitches()
	await _test_real()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: " + what)


# --- Simulation -----------------------------------------------------------------------------------------

## net: jitter (s), loss (0..1), late (Anteil Pakete, die 0,3 s zu spät kommen), fps (Bilder/s beim Absender), frame_jitter
## (Anteil), hitches ([[Zeitpunkt, Länge], …]). Ergebnis: "before" / "after" größte Abweichung (m) vor bzw. ab 1 s nach dem
## ersten Haken, "calm" = so lange (s) nach dem Haken lag die Figur noch weiter daneben als vorher, "corrected" (s), "track",
## "away" = Abweichung je Bild. exact: "away" desselben Laufs mit fehlerfreier Uhr.
func _simulate(game: String, net: Dictionary, tolerance: float, exact: Array = []) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2820
	var clock := SendClock.new()
	clock.tolerance = tolerance
	var fps: float = net.get("fps", 60.0)
	var hitches: Array = net.get("hitches", []).duplicate()
	var hitch_end := HITCH_AT + (float(hitches[0][1]) if not hitches.is_empty() else 0.0)
	# A: Hauptschleife wie in Godot, läuft mit 6,5 m/s und dreht alle 0,7 s um
	var path: Array = [[0.0, 0.0]] # [Uhrzeit, x]
	var packets: Array = [] # [Ankunft, Nummer, Zeitstempel, x]
	var t := 0.0
	var due := 0.0
	var send := 0.0
	var x := 0.0
	var speed := 0.0
	var frame := 0
	while t < END:
		var dt: float = (1.0 + rng.randf_range(-1.0, 1.0) * float(net.get("frame_jitter", 0.1))) / fps
		if not hitches.is_empty() and t >= float(hitches[0][0]):
			dt += float(hitches.pop_front()[1])
		t += dt
		frame += 1
		due += dt
		var steps := int(due / STEP)
		due -= steps * STEP
		for i in mini(steps, MAX_STEPS):
			speed = move_toward(speed, 6.5 if fmod(t, 1.4) < 0.7 else -6.5, 45.0 * STEP)
			x += speed * STEP
			clock.step(STEP, 100.0 + t, frame)
			send -= STEP
			if send <= 0.0:
				send = 0.05
				var delay: float = 0.04 + rng.randf() * float(net.get("jitter", 0.0))
				if rng.randf() < float(net.get("late", 0.0)):
					delay += 0.3
				if rng.randf() >= float(net.get("loss", 0.0)):
					var stamp := t - due - STEP * (mini(steps, MAX_STEPS) - 1 - i) if tolerance == EXACT else clock.time
					packets.append([t + delay, packets.size(), stamp, x])
		path.append([t, x])
	packets.sort()
	# B: zeigt A mit 60 Bildern/s; überholte Pakete verwirft der Kanal (unreliable_ordered)
	var motion := RemoteMotion.new(game, 6.0)
	var behind := 0.04 + (float(RemoteMotion.settings_for(game)["delay"]) if RemoteMotion.is_active(game) else 0.12)
	var before := 0.0
	var after := 0.0
	var calm := 0.0
	var track := PackedFloat32Array()
	var misses: Array = []
	var newest := -1
	var next := 0
	var at := 0
	for i in int((END - 1.0) / STEP):
		var now := i * STEP
		while next < packets.size() and float(packets[next][0]) <= now:
			if int(packets[next][1]) > newest:
				newest = packets[next][1]
				motion.push(packets[next][2], Vector3(packets[next][3], 0, 0), 0.0, "run", 500.0 + now)
			next += 1
		if motion.is_empty():
			misses.append(0.0)
			continue
		var shown: float = (motion.sample(STEP, 500.0 + now)[0] as Vector3).x
		track.append(shown)
		while at < path.size() - 2 and float(path[at + 1][0]) <= now - behind:
			at += 1
		var a: Array = path[at]
		var b: Array = path[at + 1]
		var truth := lerpf(a[1], b[1], clampf((now - behind - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0))
		misses.append(absf(shown - truth))
		if now > 3.0 and now < HITCH_AT:
			before = maxf(before, misses[-1])
	for i in range(ceili(hitch_end / STEP), misses.size()):
		var since := i * STEP - hitch_end
		var limit := before
		if not exact.is_empty():
			limit = maxf(limit, exact.slice(i - 12, i + 13).max())
		if float(misses[i]) > limit + MARGIN:
			calm = since
		if since > 1.0:
			after = maxf(after, misses[i])
	return { "before": before, "after": after, "calm": calm, "corrected": clock.corrected, "track": track, "away": misses }


func _test_hitch() -> void:
	for game: String in GAMES:
		for length: float in [0.2, 0.4, 1.0]:
			for net: Dictionary in [{}, { "jitter": 0.03, "loss": 0.05 }, { "fps": 144.0, "jitter": 0.03 }, { "fps": 35.0, "jitter": 0.03 }]:
				var setup := net.merged({ "hitches": [[HITCH_AT, length]] })
				var exact: Array = _simulate(game, setup, EXACT)["away"]
				var old := _simulate(game, setup, INF, exact)
				var new := _simulate(game, setup, _tolerance, exact)
				var what := "%s, Haken %.1f s, %s" % [game, length, net]
				print("%s: ruhig nach %.2f s (früher %.2f s), ab 1 s höchstens %.2f m daneben (früher %.2f m, vor dem Haken %.2f m)"
						% [what, new["calm"], old["calm"], new["after"], old["after"], new["before"]])
				_check(new["calm"] <= 1.0, "%s: Figur springt noch %.1f s nach dem Haken" % [what, new["calm"]])
				if length >= 0.4 and RemoteMotion.is_active(game):
					_check(old["calm"] > 5.0, "%s: Der alte Fehler ist nicht nachgestellt" % what)


## Kein Haken: nichts wird nachgetragen, das Bild ist genau dasselbe wie ohne Ausgleich.
func _test_no_false_alarm() -> void:
	for net: Dictionary in [{}, { "jitter": 0.08 }, { "late": 0.05, "jitter": 0.02 }, { "loss": 0.25, "jitter": 0.03 },
			{ "fps": 144.0, "frame_jitter": 0.6 }, { "fps": 60.0, "frame_jitter": 0.9 }, { "fps": 25.0, "frame_jitter": 0.5 },
			{ "hitches": [[HITCH_AT, 0.08]] }]: # kurzer Ruckler, den Godot ganz nachholt
		for game: String in GAMES:
			var new := _simulate(game, net, _tolerance)
			_check(new["corrected"] == 0.0, "%s %s: ohne Haken %.3f s nachgetragen" % [game, net, new["corrected"]])
			_check(new["track"] == _simulate(game, net, INF)["track"], "%s %s: Bild verändert" % [game, net])


## Viele Haken hintereinander: Der Zeitstempel läuft der Uhr weder davon noch hinterher, und nie zurück.
func _test_many_hitches() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var clock := SendClock.new()
	clock.tolerance = _tolerance
	var wall := 50.0
	var due := 0.0
	var start := 0.0
	var worst := 0.0
	var forward := true
	for frame in 20000:
		var dt := rng.randf_range(0.01, 0.024) + (rng.randf_range(0.1, 0.9) if frame % 100 == 99 else 0.0)
		wall += dt
		due += dt
		var steps := int(due / STEP)
		due -= steps * STEP
		for i in mini(steps, MAX_STEPS):
			var before := clock.time
			forward = clock.step(STEP, wall, frame) > before and forward
		if frame == 50:
			start = wall - clock.time
		elif frame > 50 and frame % 100 > 5 and frame % 100 < 99:
			worst = maxf(worst, absf(wall - clock.time - start))
	print("200 Haken: Zeitstempel höchstens %.3f s neben der Uhr" % worst)
	_check(worst < 0.08, "Nach vielen Haken liegt der Zeitstempel %.2f s neben der Uhr" % worst)
	_check(forward, "Zeitstempel läuft zurück")


# --- Echtes Godot ---------------------------------------------------------------------------------------

func _test_real() -> void:
	var sync := AvatarSync.new()
	add_child(sync)
	sync._send_clock.tolerance = _tolerance
	for i in 30:
		await get_tree().physics_frame
	for length: int in [200, 400, 1000]:
		var before := _lead(sync)
		OS.delay_msec(length)
		var away := INF
		for i in 60: # höchstens eine Sekunde
			await get_tree().physics_frame
			away = absf(_lead(sync) - before)
			if i >= 15 and away < 0.05:
				break
		print("Echtes Godot, Haken %d ms: Zeitstempel danach %.3f s neben der Uhr" % [length, away])
		_check(away < 0.05, "Echtes Godot, Haken %d ms: Zeitstempel bleibt %.2f s zurück" % [length, away])
	sync.free()


func _lead(sync: AvatarSync) -> float:
	return Time.get_ticks_usec() / 1000000.0 - sync._send_clock.time
