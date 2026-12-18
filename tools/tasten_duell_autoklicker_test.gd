extends SceneTree
## Tests des Autoklicker-Schutzes im Tasten-Duell (minigames/tasten_duell/press_guard.gd),
## ohne Fenster und ohne Autoloads:
##   godot --headless --path . --script tools/tasten_duell_autoklicker_test.gd
## Endet mit 0 (alles gut) oder 1. Alle Zeiten sind ausgedacht (feste Saat), nichts wartet.

const PressGuard := preload("res://minigames/tasten_duell/press_guard.gd")

var _failed := 0
var _checks := 0


func _initialize() -> void:
	_test_rate_cap()
	_test_rate_cap_any_key()
	_test_lag_bundle()
	_test_clicker_detected()
	_test_humans_not_punished()
	_test_slow_frames()
	_test_forget()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


## Lässt `intervals` (ms, Takt am Client) durch den Schutz laufen. Client-Zeit auf das Bildraster
## `frame_ms` gerundet (so sieht Godot Eingaben), Ankunft am Server 40 ms später plus Zittern.
## Gibt [gezählt, zu schnell, zu gleichmäßig] zurück.
func _run(guard: PressGuard, id: int, intervals: Array, frame_ms: float, rng: RandomNumberGenerator) -> Array[int]:
	var result: Array[int] = [0, 0, 0]
	var t := 1000.0
	var phase := rng.randf() * frame_ms
	for interval: float in intervals:
		t += interval
		var seen := ceilf((t - phase) / frame_ms) * frame_ms + phase if frame_ms > 0.0 else t
		var arrival := int(seen + 40.0 + rng.randf() * 10.0)
		result[guard.check(id, arrival, int(seen * 1000.0), frame_ms)] += 1
	return result


## Ein Mensch: Abstand um `mean` ms mit `cv` Streuung, dazu langsames Abfallen (Ermüdung).
func _human(rng: RandomNumberGenerator, count: int, mean: float, cv: float, fatigue: float) -> Array:
	var out := []
	for i in count:
		var m := mean * (1.0 + fatigue * i / count)
		out.append(maxf(5.0, rng.randfn(m, m * cv)))
	return out


func _clicker(count: int, period: float, rng: RandomNumberGenerator, jitter: float) -> Array:
	var out := []
	var last := 0.0
	for i in count:
		# Fester Takt, kleines Zittern auf der Zeit selbst (nicht auf dem Abstand)
		var t := (i + 1) * period + rng.randfn(0.0, jitter)
		out.append(t - last)
		last = t
	return out


func _test_rate_cap() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var guard := PressGuard.new()
	# 100 Drücke in einer Sekunde: 24 aus dem vollen Eimer + knapp 16 nachgefüllt
	var burst := []
	for i in 100:
		burst.append(10.0)
	var r := _run(guard, 1, burst, 0.0, rng)
	_check(r[0] >= 38 and r[0] <= 41, "Ratendeckel: 100 Drücke in 1 s, gezählt %d statt etwa 40" % r[0])
	_check(r[0] + r[1] + r[2] == 100 and r[1] > 50, "Ratendeckel: falscher Grund %s" % [r])
	# Dauerfeuer mit 40/s über 20 s (unregelmäßig, damit nur der Deckel greift): höchstens 16/s
	guard = PressGuard.new()
	r = _run(guard, 2, _human(rng, 800, 25.0, 0.3, 0.0), 6.9, rng)
	var seconds := 800 * 25.0 / 1000.0
	_check(r[0] <= int(seconds * 16.0) + 40 and r[0] >= int(seconds * 16.0) - 16,
			"Ratendeckel über 20 s: %d gezählt (erwartet um %d)" % [r[0], int(seconds * 16.0)])
	_check(r[1] > 0 and r[2] == 0, "Ratendeckel über 20 s: falscher Grund %s" % [r])
	# Spieler sind getrennt
	r = _run(guard, 3, [50.0, 50.0, 60.0], 0.0, rng)
	_check(r[0] == 3, "Deckel eines Spielers trifft einen anderen")


func _test_rate_cap_any_key() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var guard := PressGuard.new(25.0)
	var burst := []
	for i in 100:
		burst.append(10.0)
	var r := _run(guard, 1, burst, 0.0, rng)
	# 37,5 aus dem Eimer + knapp 25 nachgefüllt
	_check(r[0] >= 60 and r[0] <= 63, "Jede Taste: 25/s, gezählt %d statt etwa 62" % r[0])


## Kurze Lags: Der Server bekommt 1,2 s Drücke auf einmal. Bei 14/s zählen trotzdem alle.
func _test_lag_bundle() -> void:
	var guard := PressGuard.new()
	var counted := 0
	var total := 0
	var t := 1000
	for lag in 5:
		for i in 40:
			t += 71
			total += 1
			counted += int(guard.check(1, t) == PressGuard.Verdict.OK)
		var stalled := t + 1200
		for i in 17:
			t += 71
			total += 1
			counted += int(guard.check(1, stalled) == PressGuard.Verdict.OK)
	_check(counted == total, "Lag-Bündel bremst einen Menschen: %d von %d" % [counted, total])


func _test_clicker_detected() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for frame: float in [16.7, 6.9, 4.2]:
		for period: float in [50.0, 67.0, 80.0, 100.0, 125.0]:
			for jitter: float in [0.3, 1.0]:
				var guard := PressGuard.new()
				# 20 s Autoklicker
				var count := int(20000.0 / period)
				var r := _run(guard, 1, _clicker(count, period, rng, jitter), frame, rng)
				var after := count - PressGuard.REGULAR_COUNT
				# Bis die Prüfung genug Drücke hat, zählt höchstens REGULAR_COUNT; danach fast nichts mehr
				_check(r[2] >= after * 0.5,
						"Autoklicker %.0f ms (Bild %.1f ms, Zittern %.1f) nicht erkannt: %s" % [period, frame, jitter, r])
	# Klicker mit grobem Zittern: Takt nicht sicher erkennbar, aber der Deckel hält ihn bei 16/s
	for frame: float in [16.7, 4.2]:
		var noisy := PressGuard.new()
		var res := _run(noisy, 1, _clicker(800, 25.0, rng, 3.0), frame, rng)
		_check(res[0] <= 20 * 16 + 40, "Zitternder Klicker mit 40/s zählt zu viel: %s" % [res])
	# Sehr schneller Klicker (mehrere Drücke pro Bild): Deckel und Takt greifen
	var guard := PressGuard.new()
	var fast := _clicker(2000, 10.0, rng, 0.2)
	var r := _run(guard, 1, fast, 16.7, rng)
	_check(r[0] <= 20 * 16 + 32, "Klicker mit 100/s zählt zu viel: %s" % [r])
	# Die Prüfung selbst: Gerade ohne Abweichung hat Spanne 0
	var line := PackedFloat64Array()
	for i in 10:
		line.append(3.0 + 50.0 * i)
	_check(is_zero_approx(PressGuard.lattice_spread(line)), "Spanne einer Geraden nicht 0")


## Echtes schnelles Hämmern: unregelmäßig, mit Ermüdung, bei 60/144/240 fps. Kein Druck darf
## wegen des Takts abgewiesen werden, und unter dem Deckel auch keiner wegen der Rate.
func _test_humans_not_punished() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var players := 0
	for frame: float in [16.7, 6.9, 4.2]:
		for mean: float in [72.0, 80.0, 100.0, 150.0]:
			for cv: float in [0.05, 0.08, 0.15]:
				for fatigue: float in [0.0, 0.2]:
					for round_ in 3:
						var guard := PressGuard.new()
						players += 1
						# Marathon-Länge (90 s), damit möglichst viele Fenster geprüft werden
						var r := _run(guard, players, _human(rng, int(90000.0 / mean), mean, cv, fatigue), frame, rng)
						_check(r[1] == 0 and r[2] == 0, "Mensch bestraft: %.0f ms, cv %.2f, Bild %.1f ms, Ermüdung %.1f: %s" %
								[mean, cv, frame, fatigue, r])
	# Ein Mensch, der über 16/s kommt, behält 16/s
	var guard := PressGuard.new()
	var r := _run(guard, 999, _human(rng, 360, 55.0, 0.12, 0.0), 6.9, rng)
	_check(r[2] == 0 and r[0] >= int(360 * 55.0 / 1000.0 * 16.0) - 16, "18/s: Takt bestraft oder zu wenig gezählt: %s" % [r])


## Bei groben Bildern (30 fps) trennt der Takt nicht sicher: nur der Deckel prüft.
func _test_slow_frames() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var guard := PressGuard.new()
	var r := _run(guard, 1, _clicker(300, 70.0, rng, 0.5), 33.3, rng)
	_check(r[2] == 0 and r[1] == 0, "Taktprüfung bei 30 fps aktiv: %s" % [r])
	# Ein einziges langsames Bild im Fenster schaltet sie ebenfalls ab
	guard = PressGuard.new()
	for i in PressGuard.REGULAR_COUNT + 5:
		var frame := 40.0 if i == PressGuard.REGULAR_COUNT else 6.9
		guard.check(2, 1000 + i * 70, (1000 + i * 70) * 1000, frame)
	_check(guard.check(2, 1000 + 106 * 70, (1000 + 106 * 70) * 1000, 6.9) == PressGuard.Verdict.OK,
			"Ruckler im Fenster: Taktprüfung trotzdem aktiv")
	# Ohne Client-Zeit (alte Pakete) keine Taktprüfung
	guard = PressGuard.new()
	var ok := 0
	for i in 200:
		ok += int(guard.check(3, 1000 + i * 70) == PressGuard.Verdict.OK)
	_check(ok == 200, "ohne Client-Zeit abgewiesen: %d von 200" % ok)


func _test_forget() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	var guard := PressGuard.new()
	_run(guard, 1, _clicker(150, 60.0, rng, 0.3), 6.9, rng)
	guard.forget(1)
	_check(guard.check(1, 999999, 999999000, 6.9) == PressGuard.Verdict.OK, "forget() vergisst nicht")
