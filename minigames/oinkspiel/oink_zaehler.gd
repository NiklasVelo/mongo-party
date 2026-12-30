extends RefCounted
## Zählt Oinks in einem Tonsignal. Reine Rechnung ohne Mikrofon, Knoten oder Netz, deshalb mit künstlichen Signalen
## prüfbar (tools/oink_zaehler_test.gd). Behält keinen Ton: Jedes Stück wird zu einem Pegel je 10 ms und dann vergessen.
##
##   var ears := OinkZaehler.new(48000.0)
##   ears.begin_quiet() … ears.end_quiet()      # Einpegeln: Raumlautstärke
##   ears.begin_probe() … ears.end_probe()      # Einpegeln: so laut ist ein echter Oink
##   neue := ears.feed(proben)                  # so oft man will, gibt die Zahl neuer Oinks zurück
##
## Ein Oink ist ein kurzer, deutlicher Laut mit Pause davor und danach:
##   - lauter als die Schwelle (Raumlautstärke plus Abstand, nach dem Probe-Oink höher)
##   - MIN_LENGTH bis MAX_LENGTH lang (Klicks sind kürzer, Dauertöne und Atmen länger)
##   - danach mindestens GAP Pause, sonst gehört das Nächste noch dazu
##   - kein reines Zischen (Atem, Wind): Dessen Energie liegt weit oben
## Dauert ein Geräusch lange (Lüfter geht an, jemand brummt), wird es zur neuen Raumlautstärke.

const BLOCK := 0.01
const MIN_LENGTH := 0.05
const MAX_LENGTH := 0.5
const GAP := 0.07
## Öfter zählt es nie (Sekunden zwischen zwei Oinks). Passt zu OinkGrenze.MIC_RATE.
const MIN_STEP := 0.25
## Leiser als das ist nie ein Oink, und höher steigt die Schwelle nie (dB, 0 = Vollausschlag).
const QUIETEST := -50.0
const LOUDEST := -14.0
## So weit muss ein Oink über die Raumlautstärke, bevor man probe-geoinkt hat.
const MARGIN := 12.0
## Ein Laut ist zu Ende, wenn er so weit unter seine Spitze fällt (Nachhall), auch wenn der Raum laut ist.
const DROP := 18.0
## Ab so langem Dauergeräusch steigt die Raumlautstärke mit.
const STEADY := 1.2
## Mittlere Tonhöhe (Hz), ab der ein Laut als Zischen gilt.
const HISS := 3500.0

var level := -90.0 ## letzter Pegel (dB)
var floor_level := -60.0 ## Raumlautstärke (dB)
var threshold := -44.0 ## ab hier beginnt ein Laut (dB)
var probes := 0 ## Oinks seit begin_probe()

var _rate := 44100.0
var _block := 441
var _fill := 0
var _sum := 0.0
var _diff := 0.0
var _last_in := 0.0
var _last_out := 0.0
var _smooth := 0.99
var _clock := 0.0
var _margin := MARGIN

var _quiet: Array[float] = []
var _measuring := false
var _probing := false
var _peaks: Array[float] = []

var _inside := false
var _length := 0.0 # vom Anfang bis zum letzten lauten Block
var _pause := 0.0
var _peak := -90.0
var _power := 0.0
var _hiss_power := 0.0
var _hold := -90.0 # Nachhall des letzten Lauts: Der nächste muss darüber
var _last_oink := -10.0
var _steady := INF # Pegel eines Dauergeräuschs: Erst was deutlich davon abweicht, ist wieder ein Laut


func _init(rate := 44100.0) -> void:
	_rate = maxf(8000.0, rate)
	_block = maxi(1, roundi(_rate * BLOCK))
	_smooth = exp(-TAU * 90.0 / _rate) # Hochpass bei 90 Hz: Brummen und Stöße am Tisch zählen nicht


## Neue Proben (-1 bis 1, einkanalig). Gibt zurück, wie viele Oinks darin zu Ende gingen.
func feed(samples: PackedFloat32Array) -> int:
	var found := 0
	for x in samples:
		var y := _smooth * (_last_out + x - _last_in)
		_last_in = x
		_sum += y * y
		_diff += (y - _last_out) * (y - _last_out)
		_last_out = y
		_fill += 1
		if _fill >= _block:
			if _on_block(_sum / _fill, _diff / _fill):
				found += 1
			_fill = 0
			_sum = 0.0
			_diff = 0.0
	return found


## Alles bis end_quiet() gilt als Raumgeräusch, gezählt wird so lange nichts.
func begin_quiet() -> void:
	_measuring = true
	_quiet.clear()
	_inside = false


## Sekunden Raumgeräusch seit begin_quiet().
func quiet_time() -> float:
	return _quiet.size() * BLOCK


func end_quiet() -> void:
	_measuring = false
	if _quiet.size() >= 20:
		_quiet.sort()
		# Mitte statt Durchschnitt: Ein Huster beim Messen macht die Schwelle nicht zu hoch
		floor_level = _quiet[_quiet.size() / 2]
		var restless := _quiet[int(_quiet.size() * 0.8)] - floor_level
		_margin = MARGIN + clampf(restless - 2.0, 0.0, 8.0)
	_quiet.clear()
	_set_threshold()


## Ab hier werden die lauten Laute gemerkt, um die Schwelle auf diese Stimme einzustellen.
func begin_probe() -> void:
	_probing = true
	probes = 0
	_peaks.clear()


## Schwelle auf halbe Höhe zwischen Raum und Probe-Oink: Fremde Oinks aus dem Lautsprecher bleiben darunter.
func end_probe() -> void:
	_probing = false
	if not _peaks.is_empty():
		_peaks.sort()
		var loud := _peaks[_peaks.size() / 2]
		_margin = maxf(_margin, minf((loud - floor_level) * 0.5, loud - floor_level - 8.0))
	_set_threshold()


func _set_threshold() -> void:
	threshold = clampf(floor_level + _margin, QUIETEST, LOUDEST)


func _on_block(power: float, diff: float) -> bool:
	_clock += BLOCK
	level = maxf(-90.0, 10.0 * log(maxf(power, 1e-12)) / log(10.0))
	if _measuring:
		_quiet.append(level)
		return false
	_hold = maxf(-90.0, _hold - 60.0 * BLOCK)
	if not _inside:
		if absf(level - _steady) > 5.0:
			_steady = INF
		if level > maxf(threshold, _hold) and _steady == INF:
			_inside = true
			_length = 0.0
			_pause = 0.0
			_peak = level
			_power = 0.0
			_hiss_power = 0.0
		else:
			# Stille: schnell leiser werden, langsam lauter
			floor_level += (level - floor_level) * (0.04 if level < floor_level else 0.008)
			_set_threshold()
			return false
	_peak = maxf(_peak, level)
	if level > maxf(threshold - 4.0, _peak - DROP):
		_length += BLOCK + _pause
		_pause = 0.0
		_power += power
		_hiss_power += diff
		if _length > STEADY:
			floor_level += (level - floor_level) * 0.03
			_set_threshold()
			if threshold >= level:
				_inside = false # ab jetzt Raumgeräusch, zählt nicht
				_steady = level
		return false
	_pause += BLOCK
	if _pause < GAP - BLOCK * 0.5:
		return false
	_inside = false
	_hold = _peak - DROP * 0.7
	return _judge()


func _judge() -> bool:
	if _length < MIN_LENGTH - BLOCK * 0.5 or _length > MAX_LENGTH or _pitch() > HISS:
		return false
	if _clock - _last_oink < MIN_STEP - BLOCK * 0.5:
		return false
	_last_oink = _clock
	if _probing:
		_peaks.append(_peak)
		probes += 1
	return true


## Grobe mittlere Tonhöhe des Lauts aus dem Verhältnis der Energie der Änderungen zur Energie.
func _pitch() -> float:
	var share := clampf(_hiss_power / maxf(_power, 1e-12) / 2.0, 0.0, 2.0)
	return _rate / TAU * acos(1.0 - share)
