extends Node3D
## Haken beim Absender (Task 2820): Nach einem kurzen Standbild ist seine Figur bei den anderen schnell wieder ruhig.
##   godot --headless --path . res://tools/uhrversatz_test.tscn
## Gegenprobe: `-- --ohne ausgleich` stempelt wie früher mit der bloßen Schrittsumme; der Test muss dann rot werden.
##
## - Simuliert, mit fester Saat und eigener Uhr: A läuft hin und her, sein Spiel hakt 0,2 / 0,4 / 1 s, Godot verwirft die Schritte
##   über 8 je Bild. B zeigt ihn mit RemoteMotion (Vorausrechnen, Hybrid, aus) über ein Netz mit Laufzeit, Zittern und Verlust.
## - Ohne Haken (Zittern, verspätete Pakete, Verlust, schwankende Bildrate) wird nie etwas nachgetragen.
## - Bildfolgen von 27 s (Task 3787): Bilder, die nur zu spät kommen, sind kein Verlust; verworfene Schritte kommen ganz zurück;
##   beides gemischt ergibt keinen wachsenden Fehler; läuft alles glatt, wird nichts nachgetragen.
## - Echt: AvatarSync in diesem Godot, das Spiel hakt wirklich; der Zeitstempel holt die Uhr wieder ein. Kommen Bilder nur zu spät,
##   läuft er nicht voraus.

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
	_test_late_frames()
	_test_lost_steps()
	_test_mixed()
	_test_smooth()
	_test_pause()
	await _test_real()
	await _test_real_late()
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


# --- Bildfolgen von 27 s (Task 3787) --------------------------------------------------------------------

const LENGTH := 27.0
const LIMIT := 0.05 # so weit (s) darf der Zeitstempel vor oder hinter der wirklichen Spielzeit liegen


## Godots Zeitrechnung im Kleinen. Jede knappe Sekunde beginnt reihum die nächste Gruppe aus groups:
## [Bilder nacheinander, Länge von, bis (s), lost, direkt]. direkt (darf fehlen): Die nächste Gruppe folgt ohne Abstand. lost: Die Pause liegt vor Godots Uhr, Godot holt sie nach und verwirft, was über die
## erlaubten Schritte geht. Sonst liegt sie zwischen Godots Uhr und dem ersten Schritt: Das Bild kommt nur zu spät (was danach über die
## erlaubten Schritte geht, verwirft Godot auch hier).
## Ergebnis (s): "lost" wirklich verworfen, "corrected" nachgetragen, "ahead" größter Vorlauf, "first" / "last" größter Vorlauf in
## der ersten und letzten Hälfte, "behind" größter Rest jeweils vor der nächsten Gruppe, "forward" = nie zurückgelaufen.
func _frames(groups: Array, fps: float, seed_value: int, allowed := 8) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var clock := SendClock.new()
	clock.tolerance = _tolerance
	var normal := Engine.max_physics_steps_per_frame
	Engine.max_physics_steps_per_frame = allowed
	var out := { "lost": 0.0, "ahead": 0.0, "first": 0.0, "last": 0.0, "behind": 0.0, "forward": true }
	var wall := 0.0
	var ticks := 0.0 # Godots Uhr
	var due := 0.0
	var next := 1.0
	var index := 0
	var left := 0
	var group: Array = []
	var frame := 0
	while wall < LENGTH:
		frame += 1
		wall += rng.randf_range(0.96, 1.04) / fps
		if left == 0 and wall >= next and not groups.is_empty():
			if group.size() <= 4:
				out["behind"] = maxf(out["behind"], out["lost"] - clock.corrected)
			group = groups[index % groups.size()]
			index += 1
			left = group[0]
			next = wall + (0.0 if group.size() > 4 else left * float(group[2]) + rng.randf_range(0.9, 1.0))
		if left > 0 and group[3]:
			wall += rng.randf_range(group[1], group[2])
			left -= 1
		due += wall - ticks
		ticks = wall
		var steps := int(due / STEP + 0.000001)
		if steps == 0:
			continue
		due -= steps * STEP
		if left > 0 and not group[3]:
			wall += rng.randf_range(group[1], group[2])
			left -= 1
		for i in mini(steps, allowed):
			var before := clock.time
			if clock.step(STEP, 100.0 + wall, frame) <= before:
				out["forward"] = false
		# Der Stempel gilt für alles, was bis zu diesem Bild verworfen war
		var ahead: float = clock.corrected - float(out["lost"])
		out["ahead"] = maxf(out["ahead"], ahead)
		var half := "first" if wall < LENGTH / 2.0 else "last"
		out[half] = maxf(out[half], ahead)
		out["lost"] += maxi(0, steps - allowed) * STEP
	out["corrected"] = clock.corrected
	Engine.max_physics_steps_per_frame = normal
	return out


## Mehrere Saaten und Bildraten; je Wert der schlechteste. "lost" und "corrected": der größte.
func _worst(what: String, groups: Array, allowed := 8) -> Dictionary:
	var worst := {}
	for fps: float in [60.0, 75.0, 144.0]:
		for seed_value in range(1, 11):
			var run := _frames(groups, fps, seed_value, allowed)
			_check(run["forward"], "%s: Zeitstempel läuft zurück (%.0f Bilder/s, Saat %d)" % [what, fps, seed_value])
			for key: String in run:
				if key != "forward":
					worst[key] = maxf(worst.get(key, 0.0), run[key])
	print("%s: verworfen bis %.2f s, nachgetragen bis %.2f s, Vorlauf höchstens %.3f s (erste Hälfte %.3f, zweite %.3f), Rest höchstens %.3f s"
			% [what, worst["lost"], worst["corrected"], worst["ahead"], worst["first"], worst["last"], worst["behind"]])
	return worst


## Drei Bilder nacheinander kommen zu spät, Godot verwirft nichts.
func _test_late_frames() -> void:
	for length: float in [0.02, 0.04, 0.055]:
		var what := "3 Bilder je %.0f ms verspätet" % (length * 1000.0)
		var run := _worst(what, [[3, length, length, false]])
		_check(run["lost"] == 0.0, what + ": Die Folge verwirft doch Schritte")
		_check(run["ahead"] <= LIMIT, "%s: Zeitstempel läuft %.2f s voraus" % [what, run["ahead"]])


func _test_lost_steps() -> void:
	for allowed: int in [8, 15]: # 15: Die Uhr muss die Einstellung lesen
		for count: int in [1, 3]:
			var what := "%d Hänger von 300 bis 500 ms, %d Schritte erlaubt" % [count, allowed]
			var run := _worst(what, [[count, 0.3, 0.5, true]], allowed)
			_check(run["lost"] > 1.0, what + ": Die Folge verwirft nichts")
			_check(run["ahead"] <= LIMIT, "%s: Zeitstempel läuft %.2f s voraus" % [what, run["ahead"]])
			_check(run["behind"] <= LIMIT, "%s: Zeitstempel bleibt %.2f s zurück" % [what, run["behind"]])


func _test_mixed() -> void:
	var late := [3, 0.04, 0.04, false]
	var hitch := [1, 0.3, 0.5, true]
	for mix: Array in [["Hänger und verspätete Bilder im Wechsel", [late, hitch]], ["Hänger, dann mehrmals verspätet", [hitch, late, late, late]],
			["Hänger vor und nach Godots Uhr, verspätet", [hitch, late, [1, 0.3, 0.5, false], late]],
			["Hänger und direkt danach verspätet", [[1, 0.3, 0.5, true, true], late]],
			["3 Hänger nacheinander zwischen Godots Uhr und Schritt", [[3, 0.25, 0.3, false], late]]]:
		var run := _worst(mix[0], mix[1])
		_check(run["lost"] > 1.0, mix[0] + ": Die Folge verwirft nichts")
		_check(run["last"] <= float(run["first"]) + 0.02, "%s: Vorlauf wächst von %.2f auf %.2f s" % [mix[0], run["first"], run["last"]])
		_check(run["ahead"] <= LIMIT, "%s: Zeitstempel läuft %.2f s voraus" % [mix[0], run["ahead"]])
		_check(run["behind"] <= LIMIT, "%s: Zeitstempel bleibt %.2f s zurück" % [mix[0], run["behind"]])


func _test_smooth() -> void:
	var run := _worst("Glatter Lauf", [])
	_check(run["lost"] == 0.0 and run["corrected"] == 0.0, "Glatter Lauf: %.3f s nachgetragen" % run["corrected"])


## Die Uhr ruht eine Weile (Piratenschiffe zwischen Probe und Kampf): Auch diese Zeit kommt ohne volles Bild zurück.
func _test_pause() -> void:
	var clock := SendClock.new()
	clock.tolerance = _tolerance
	for frame in 300:
		if frame < 100 or frame >= 220:
			clock.step(STEP, 100.0 + frame * STEP, frame, frame)
	_check(absf(clock.corrected - 120 * STEP) <= LIMIT, "Pause von 2 s: nur %.2f s nachgetragen" % clock.corrected)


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


## Hält ein Bild zwischen Godots Uhr und dem Physikschritt der Figur auf.
class Late extends Node:
	var wait := 0 # so viele Bilder noch
	var _frame := -1

	func _physics_process(_delta: float) -> void:
		if wait > 0 and Engine.get_process_frames() != _frame:
			_frame = Engine.get_process_frames()
			wait -= 1
			OS.delay_msec(40)


func _test_real_late() -> void:
	var late := Late.new()
	late.process_physics_priority = -100
	add_child(late)
	var sync := AvatarSync.new()
	add_child(sync)
	sync._send_clock.tolerance = _tolerance
	var before := INF # der kleinste Vorsprung: Je nach angefangenem Schritt schwankt er auch ohne Verspätung um einen Schritt
	for i in 60:
		await get_tree().physics_frame
		before = minf(before, _lead(sync))
	var ahead := 0.0
	for i in 12:
		late.wait = 3
		for j in 25:
			await get_tree().physics_frame
			ahead = maxf(ahead, before - _lead(sync))
	print("Echtes Godot, 12-mal 3 Bilder je 40 ms verspätet: Vorlauf höchstens %.3f s (nachgetragen %.3f s)" % [ahead, sync._send_clock.corrected])
	_check(ahead <= LIMIT, "Echtes Godot, verspätete Bilder: Zeitstempel läuft %.2f s voraus" % ahead)
	sync.free()
	late.free()


func _lead(sync: AvatarSync) -> float:
	return Time.get_ticks_usec() / 1000000.0 - sync._send_clock.time
