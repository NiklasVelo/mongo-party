extends SceneTree
## Test des Oink-Zählers (minigames/oinkspiel/oink_zaehler.gd) und der Obergrenze (oink_grenze.gd) mit künstlich
## erzeugten Signalen, ohne Mikrofon:
##   godot --headless --path . --script tools/oink_zaehler_test.gd
## Endet mit 0 (alles gut) oder 1.

const Zaehler := preload("res://minigames/oinkspiel/oink_zaehler.gd")
const Grenze := preload("res://minigames/oinkspiel/oink_grenze.gd")
const RATES: Array[float] = [44100.0, 48000.0, 16000.0]

var _failed := 0
var _checks := 0
var _rate := 44100.0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	for rate in RATES:
		_rate = rate
		_rng.seed = 5
		_test_oinks()
		_test_no_oinks()
		_test_rooms()
	_test_real_sound()
	_test_limit()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: %s (%d Hz)" % [what, int(_rate)])


# --- Signale ------------------------------------------------------------------------------------------

func _silence(seconds: float, noise := 0.001) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * _rate))
	for i in out.size():
		out[i] = _rng.randf_range(-noise, noise)
	return out


## Ein Grunzer: rauer Ton mit Obertönen, der in der Höhe wandert, weich an und aus.
func _oink(seconds := 0.18, loud := 0.3, pitch := 160.0, noise := 0.001) -> PackedFloat32Array:
	var out := _silence(seconds, noise)
	var phase := 0.0
	for i in out.size():
		var t := float(i) / out.size()
		phase += TAU * pitch * (1.0 + 0.6 * sin(t * PI)) / _rate
		var tone := sin(phase) + 0.6 * sin(phase * 2.0) + 0.4 * sin(phase * 5.0) + 0.3 * _rng.randf_range(-1.0, 1.0)
		out[i] += tone * 0.5 * loud * minf(1.0, minf(t, 1.0 - t) * 8.0)
	return out


func _hiss(seconds: float, loud: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * _rate))
	var last := 0.0
	for i in out.size():
		var white := _rng.randf_range(-1.0, 1.0)
		var t := float(i) / out.size()
		out[i] = (white - last) * 0.5 * loud * sin(t * PI)
		last = white
	return out


## count Oinks mit pause Sekunden dazwischen.
func _series(count: int, pause: float, length := 0.18, loud := 0.3, noise := 0.001) -> PackedFloat32Array:
	var out := _silence(0.3, noise)
	for i in count:
		out.append_array(_oink(length, loud, 150.0 + 20.0 * (i % 4), noise))
		out.append_array(_silence(pause, noise))
	out.append_array(_silence(0.3, noise))
	return out


## Fertig eingepegelter Zähler; probe: Lautstärke der Probe-Oinks (0 = keine).
func _tuned(noise := 0.001, probe := 0.3) -> Zaehler:
	var ears := Zaehler.new(_rate)
	ears.begin_quiet()
	_feed(ears, _silence(1.5, noise))
	ears.end_quiet()
	if probe > 0.0:
		ears.begin_probe()
		_feed(ears, _series(2, 0.4, 0.18, probe, noise))
		_check(ears.probes == 2, "Probe-Oinks: %d statt 2" % ears.probes)
		ears.end_probe()
	return ears


## In Häppchen wie im Spiel (ein Bild bei wechselnder Bildrate).
func _feed(ears: Zaehler, samples: PackedFloat32Array) -> int:
	var found := 0
	var at := 0
	while at < samples.size():
		var size := int(_rate * _rng.randf_range(0.004, 0.05))
		found += ears.feed(samples.slice(at, at + size))
		at += size
	return found


# --- Zählt ----------------------------------------------------------------------------------------------

func _test_oinks() -> void:
	_check(_feed(_tuned(), _series(1, 0.3)) == 1, "ein einzelner Oink")
	_check(_feed(_tuned(), _series(5, 0.5)) == 5, "fünf einzelne Oinks")
	_check(_feed(_tuned(), _series(12, 0.14, 0.16)) == 12, "schnelle Folge, gut 3 in der Sekunde")
	_check(_feed(_tuned(), _series(4, 0.4, 0.4)) == 4, "lange Oinks")
	_check(_feed(_tuned(0.001, 0.0), _series(3, 0.4, 0.18, 0.1)) == 3, "leise Oinks ohne Probe")
	_check(_feed(_tuned(0.02), _series(5, 0.3, 0.18, 0.4, 0.02)) == 5, "Oinks in einem lauten Raum")
	_check(_feed(_tuned(), _series(3, 0.4, 0.18, 0.95)) == 3, "sehr laute Oinks")
	# Schneller als erlaubt: höchstens 4 in der Sekunde
	var rapid := _series(30, 0.08, 0.06)
	var found := _feed(_tuned(), rapid)
	_check(found >= 8 and found <= ceili(rapid.size() / _rate / Zaehler.MIN_STEP), "Dauerfeuer: %d gezählt" % found)


# --- Zählt nicht -----------------------------------------------------------------------------------------

func _test_no_oinks() -> void:
	_check(_feed(_tuned(), _silence(8.0, 0.0)) == 0, "völlige Stille")
	_check(_feed(_tuned(), _silence(8.0)) == 0, "Raumrauschen")
	_check(_feed(_tuned(0.02), _silence(8.0, 0.02)) == 0, "lauter Lüfter")
	var tone := _silence(4.0)
	var trembling := _silence(4.0)
	for i in tone.size():
		var wave := sin(TAU * 220.0 * i / _rate)
		tone[i] += 0.3 * wave
		trembling[i] += (0.25 + 0.1 * sin(TAU * 5.0 * i / _rate)) * wave
	_check(_feed(_tuned(), tone + _silence(0.5)) == 0, "Dauerton")
	_check(_feed(_tuned(), trembling + _silence(0.5)) == 0, "zitternder Dauerton")
	_check(_feed(_tuned(), _silence(4.0, 0.3) + _silence(0.5)) == 0, "lautes Rauschen")
	var breath := PackedFloat32Array()
	var puffs := PackedFloat32Array()
	for i in 5:
		breath.append_array(_hiss(1.1, 0.05) + _silence(0.7))
		puffs.append_array(_hiss(0.25, 0.3) + _silence(0.4))
	_check(_feed(_tuned(), breath) == 0, "Atmen")
	if _rate > 20000.0: # bei 16 kHz reicht der Eingang nicht hoch genug, um Zischen zu erkennen
		_check(_feed(_tuned(), puffs) == 0, "kurzes Zischen")
	var clicks := PackedFloat32Array()
	for i in 10:
		clicks.append_array(_oink(0.012, 0.6, 900.0) + _silence(0.25))
	_check(_feed(_tuned(), clicks) == 0, "Tastenklicks")
	var hum := _silence(4.0)
	for i in hum.size():
		hum[i] += 0.02 * sin(TAU * 50.0 * i / _rate) + 0.05
	_check(_feed(_tuned(), hum) == 0, "Netzbrummen mit Gleichanteil")
	# Fremde Oinks aus dem Lautsprecher sind viel leiser als die eigenen
	_check(_feed(_tuned(), _series(6, 0.3, 0.18, 0.02)) == 0, "leise Oinks der anderen")


# --- Der Raum ändert sich ----------------------------------------------------------------------------------

func _test_rooms() -> void:
	# Ein Lüfter geht an: zählt nicht, und danach werden Oinks darüber weiter erkannt
	var ears := _tuned()
	_check(_feed(ears, _silence(6.0, 0.05)) == 0, "Lüfter geht an")
	_check(_feed(ears, _series(4, 0.4, 0.18, 0.6, 0.05)) == 4, "Oinks über dem Lüfter")
	# Er geht wieder aus: auch normale Oinks zählen bald wieder
	_check(_feed(ears, _silence(3.0)) == 0, "Lüfter geht aus")
	_check(_feed(ears, _series(4, 0.4)) == 4, "Oinks nach dem Lüfter")
	# Ein Huster beim Messen der Stille macht nicht taub
	ears = Zaehler.new(_rate)
	ears.begin_quiet()
	_feed(ears, _silence(0.7) + _oink(0.3, 0.9) + _silence(0.7))
	ears.end_quiet()
	_check(_feed(ears, _series(3, 0.4)) == 3, "Huster beim Einpegeln")
	# Nie eingepegelt (Zeit abgelaufen): geht trotzdem
	_check(_feed(Zaehler.new(_rate), _series(3, 0.4)) == 3, "ohne Einpegeln")
	_check(Zaehler.new(_rate).feed(PackedFloat32Array()) == 0, "kein Ton")


## Die Grunzer aus dem Spiel selbst.
func _test_real_sound() -> void:
	for i in range(1, 4):
		var file := FileAccess.get_file_as_bytes("res://assets/sounds/oink_%d.wav" % i)
		_rate = file.decode_u32(24)
		var channels := file.decode_u16(22)
		var at := 12
		while file.slice(at, at + 4).get_string_from_ascii() != "data":
			at += 8 + file.decode_u32(at + 4)
		var samples := PackedFloat32Array()
		for k in range(at + 8, mini(file.size() - 1, at + 8 + file.decode_u32(at + 4)), 2 * channels):
			samples.append(file.decode_s16(k) / 32768.0)
		var found := _feed(_tuned(), _silence(0.3) + samples + _silence(0.4) + samples + _silence(0.4))
		_check(found == 2, "oink_%d.wav zweimal: %d gezählt" % [i, found])


# --- Obergrenze des Servers ----------------------------------------------------------------------------------

func _test_limit() -> void:
	var limit := Grenze.new()
	for id in [1, 2, 3, 4]:
		limit.add_player(id)
	limit.report(9, 5, false) # unbekannt
	var seconds := 20.0
	var time := 0.0
	var next := 0.0
	var fair := 0
	while time < seconds:
		time += 0.05
		next += 0.05
		if next >= 0.3:
			next = 0.0
			fair += 1
			limit.report(1, fair, false)
		limit.report(2, int(time * 40.0), false) # Schummler
		limit.report(3, int(time * 40.0), true) # Schummler mit der Taste
		limit.step(0.05)
	for i in 10:
		limit.step(0.05)
	_check(limit.counts[1] == fair, "ehrlicher Client: %d von %d" % [limit.counts[1], fair])
	_check(limit.counts[2] <= (seconds + 0.5) * Grenze.MIC_RATE + Grenze.BURST, "Mikrofon über der Grenze: %d" % limit.counts[2])
	_check(limit.counts[3] <= (seconds + 0.5) * Grenze.KEY_RATE + Grenze.BURST, "Taste über der Grenze: %d" % limit.counts[3])
	_check(limit.counts[4] == 0 and not limit.counts.has(9), "jemand anders bekommt Oinks")
	# Netzhänger: fünf auf einmal werden nachgezählt, ein Riesenwert nicht
	limit.start_counting()
	limit.report(1, fair + 5, false)
	for i in 40:
		limit.step(0.05)
	_check(limit.counts[1] == 5, "nach einem Hänger: %d statt 5" % limit.counts[1])
	limit.report(4, 1000000, false)
	limit.report(4, -3, false)
	limit.report(4, 5, false)
	for i in 200:
		limit.step(0.05)
	_check(limit.counts[4] <= Grenze.BACKLOG, "Riesenwert: %d gezählt" % limit.counts[4])
	limit.forget(4)
	limit.report(4, 1000001, false)
	_check(limit.step(1.0).is_empty(), "wer weg ist, zählt weiter")
	_check(Grenze.KEY_RATE < Grenze.MIC_RATE and is_equal_approx(1.0 / Zaehler.MIN_STEP, Grenze.MIC_RATE), "Grenzen passen nicht zusammen")
