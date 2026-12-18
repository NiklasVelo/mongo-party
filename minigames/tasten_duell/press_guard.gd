extends RefCounted
## Schutz gegen Autoklicker im Tasten-Duell (nur Server, ohne Autoloads, damit testbar).
##
## Zwei Prüfungen je Spieler:
##
## 1. **Ratendeckel** über die Ankunftszeit am Server, als gleitender „Eimer“ (Token-Bucket): Er
##    füllt sich mit max_rate Drücken pro Sekunde und fasst BURST_SECONDS davon, jeder gezählte Druck
##    nimmt einen heraus, ist er leer, zählt der Druck nicht. Auf Dauer zählen so höchstens max_rate
##    pro Sekunde. Anders als ein festes Fenster füllt sich der Eimer auch während eines Lags: Stellt
##    das Netz nach einem Ruckler die Drücke von einer Sekunde auf einmal zu, zählen sie trotzdem.
##    Mit einem Finger auf einer Taste schafft ein Mensch über einige Sekunden etwa 10–14 Drücke pro
##    Sekunde; 16 lässt dafür Luft.
##
## 2. **Gleichmäßiger Takt**: Der Client schickt mit jedem Druck seine eigene Uhrzeit (µs) und die
##    Dauer seines Bildes (ms). Godot sieht Eingaben nur einmal pro Bild, die Zeiten liegen also auf
##    einem Raster von einem Bild (bei 60 fps 16,7 ms). Deshalb taugt die Streuung der einzelnen
##    Abstände nicht (ein Mensch mit sehr ruhigem Takt sähe bei 60 fps aus wie ein Klicker). Geprüft
##    wird stattdessen über die letzten REGULAR_COUNT Drücke: Zeitstempel gegen ihre Nummer, eine
##    Gerade durchgelegt, Spanne der Abweichungen (größte minus kleinste). Ein Autoklicker liegt auf
##    einem festen Takt, seine Abweichungen bleiben im Bildraster (≤ Bilddauer + etwas Zittern).
##    Beim Menschen summieren sich die kleinen Schwankungen jedes Abstands auf (Zufallsweg), über
##    100 Drücke weit über ein Bild hinaus, dazu kommen Ermüdung und Tempowechsel.
##    Simulation (stationärer Takt ohne Ermüdung, also der ungünstigste Fall) mit 100 Drücken und
##    5 ms Spielraum: Ein Mensch mit 5 % Streuung je Abstand bis 16/s fällt bei 60–240 fps in
##    weniger als 1 von 1000 Fenstern auf (ein einzelner Druck zählt dann nicht), mit 3 % (sehr
##    ruhiger Profi) in wenigen Prozent; ein Autoklicker mit festem Takt und bis zu 1 ms Zittern
##    in 70–90 % der Fenster. Da das Fenster mit jedem Druck nur einen weiterrückt, zählt beim
##    Klicker danach kaum noch etwas. Klicker mit grobem Zittern (Abstände selbst zufällig) fängt
##    nur der Ratendeckel; mehr geht bei Eingaben im Bildraster nicht, ohne Menschen zu treffen.
##    Bei langsamen Bildern (über MAX_FRAME_MS, unter ~57 fps) ist das Raster zu grob, um Mensch
##    und Maschine sicher zu trennen: Dann prüft nur der Ratendeckel.

enum Verdict { OK, TOO_FAST, TOO_REGULAR }

const MAX_RATE := 16.0
## So viele Sekunden Drücke darf der Eimer fassen (kurze Spurts, Lag-Bündel).
const BURST_SECONDS := 1.5
## So viele Drücke braucht die Taktprüfung (bei 14/s gut 7 s).
const REGULAR_COUNT := 100
## Spanne der Abweichungen bis Bilddauer + so viel (ms) gilt als Maschinentakt.
const REGULAR_SLACK_MS := 5.0
## Langsamere Bilder (ms): keine Taktprüfung.
const MAX_FRAME_MS := 17.5

var max_rate := MAX_RATE

## id -> [Füllstand des Eimers, letzte Ankunft (ms)]
var _buckets: Dictionary = {}
## id -> PackedFloat64Array: Client-Zeiten (ms) der letzten Drücke (auch der nicht gezählten)
var _times: Dictionary = {}
## id -> PackedFloat32Array: Bilddauer (ms) zu jedem dieser Drücke
var _frames: Dictionary = {}


func _init(p_max_rate := MAX_RATE) -> void:
	max_rate = p_max_rate


## Ein Druck von `id`, angekommen um `server_ms`. `client_us` < 0: keine Client-Zeit bekannt
## (dann keine Taktprüfung für diesen Druck). Gibt Verdict zurück; nur OK zählt.
func check(id: int, server_ms: int, client_us: int = -1, frame_ms: float = 0.0) -> Verdict:
	var verdict := Verdict.OK
	if client_us >= 0 and _record_time(id, client_us / 1000.0, frame_ms):
		verdict = Verdict.TOO_REGULAR
	var capacity := max_rate * BURST_SECONDS
	var bucket: Array = _buckets.get(id, [capacity, server_ms])
	var level := minf(capacity, float(bucket[0]) + maxi(0, server_ms - int(bucket[1])) * max_rate / 1000.0)
	if verdict == Verdict.OK:
		if level >= 1.0:
			level -= 1.0
		else:
			verdict = Verdict.TOO_FAST
	_buckets[id] = [level, maxi(server_ms, int(bucket[1]))]
	return verdict


func forget(id: int) -> void:
	_buckets.erase(id)
	_times.erase(id)
	_frames.erase(id)


## Merkt sich die Zeit und sagt, ob die letzten REGULAR_COUNT Drücke im Maschinentakt kamen.
func _record_time(id: int, time_ms: float, frame_ms: float) -> bool:
	var times: PackedFloat64Array = _times.get(id, PackedFloat64Array())
	var frames: PackedFloat32Array = _frames.get(id, PackedFloat32Array())
	times.append(time_ms)
	frames.append(maxf(frame_ms, 0.0))
	if times.size() > REGULAR_COUNT:
		times = times.slice(times.size() - REGULAR_COUNT)
		frames = frames.slice(frames.size() - REGULAR_COUNT)
	_times[id] = times
	_frames[id] = frames
	if times.size() < REGULAR_COUNT:
		return false
	var frame := 0.0
	for f in frames:
		frame = maxf(frame, f)
	if frame > MAX_FRAME_MS:
		return false
	return lattice_spread(times) <= frame + REGULAR_SLACK_MS


## Spanne (ms) der Abweichungen der Zeiten von der besten Geraden durch (Nummer, Zeit).
static func lattice_spread(times: PackedFloat64Array) -> float:
	var n := times.size()
	if n < 3:
		return INF
	var mean_x := (n - 1) / 2.0
	var mean_t := 0.0
	for t in times:
		mean_t += t
	mean_t /= n
	var sxx := 0.0
	var sxt := 0.0
	for i in n:
		sxx += (i - mean_x) * (i - mean_x)
		sxt += (i - mean_x) * (times[i] - mean_t)
	var slope := sxt / sxx
	var low := INF
	var high := -INF
	for i in n:
		var r := times[i] - mean_t - slope * (i - mean_x)
		low = minf(low, r)
		high = maxf(high, r)
	return high - low
