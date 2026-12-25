extends RefCounted
## Wie schnell die Lava der Bodenlava steigt. Sie folgt dem Feld, erst seiner Mitte, bald dem
## Höchsten: Je weiter er weg ist, desto schneller kommt sie.
## Ein Mindesttempo sorgt dafür, dass sie jeden einholt, der stehen bleibt; ein Höchsttempo, dass man ihr mit sauberem
## Klettern entkommt. In den letzten Sekunden bricht der Vulkan aus: Dann steigt sie nur noch so schnell wie erlaubt.
## Der Server rechnet, die Clients bekommen Höhe und Tempo geschickt.

## So lange steht die Lava noch unter dem Kraterboden
const GRACE := 12.0
const ERUPTION := 80.0
const TIME_LIMIT := 100.0
const START_Y := -1.8
## Tempo in m/s: mindestens (am Anfang und beim Ausbruch) und höchstens
const MIN_START := 0.2
const MIN_END := 0.5
const MAX_START := 0.35
const MAX_RATE := 0.95
const FULL_SPEED := 60.0 # ab hier darf sie ihr Höchsttempo erreichen
## Vorsprung des Höchsten, den die Lava ihm lässt (m), am Anfang und beim Ausbruch
const LEAD_START := 8.0
const LEAD_END := 4.5
const PULL := 0.15
## So schnell ändert sich das Tempo (m/s je s), damit sie nie plötzlich losschießt
const ACCEL := 0.25

var height := START_Y
var rate := 0.0


static func progress(time: float) -> float:
	return clampf((time - GRACE) / (ERUPTION - GRACE), 0.0, 1.0)


## Wem sie folgt: 0 = der Mitte des Feldes, 1 = nur noch dem Höchsten
static func focus(time: float) -> float:
	return clampf((time - GRACE) / (FULL_SPEED - GRACE), 0.0, 1.0)


static func min_rate(time: float) -> float:
	if time >= ERUPTION:
		return MAX_RATE
	return lerpf(MIN_START, MIN_END, progress(time)) if time >= GRACE else 0.0


static func max_rate(time: float) -> float:
	return lerpf(MAX_START, MAX_RATE, focus(time)) if time >= GRACE else 0.0


## Einen Schritt weiter. pursued = Höhe, der sie folgt.
func advance(delta: float, time: float, pursued: float) -> void:
	var low := min_rate(time)
	var wish := low + (pursued - height - lerpf(LEAD_START, LEAD_END, progress(time))) * PULL
	rate = clampf(move_toward(rate, clampf(wish, low, max_rate(time)), ACCEL * delta), 0.0, MAX_RATE)
	height += rate * delta
