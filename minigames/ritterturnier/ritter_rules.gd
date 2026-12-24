extends RefCounted
## Regeln des Ritterturniers ohne Szene (auch für Tests): Zielzeiger, Wertung eines Ritts,
## Bahn der Pferde. Alles hängt nur von der Serverzeit und den Werten aus dem Server-Paket ab,
## damit Server und Clients dasselbe rechnen.

## Halbe Bahnlänge: Die Ritter starten bei x = ∓LANE_HALF und treffen sich bei x = 0.
const LANE_HALF := 18.0
## Seitlicher Abstand jedes Reiters zur Planke in der Mitte (links an links vorbei).
const LANE_SIDE := 1.0
const TOP_SPEED := 9.0 # m/s
const ACCEL := 1.0 # so lange dauert das Antraben bis zum vollen Galopp (s)
const BRAKE := 1.4 # nach dem Zusammenstoß: so lange bremsen sie bis zum Stand (s)
## Bis zum Zusammenstoß in der Mitte vergehen so viele Sekunden nach dem Start.
const IMPACT := LANE_HALF / TOP_SPEED + ACCEL / 2.0
const RIDER_HEIGHT := 0.62 # Sattelhöhe der Figur über dem Boden (wie beim Showdown)

## Zonen des Zeigers (Betrag des Zeigerwerts) und ihre Punkte.
const FULL := 0.12
const GOOD := 0.35
const GRAZE := 0.6
## Die Treffer-Zonen (Volltreffer, Treffer, Streifschuss) werden mit jedem Ritt des Turniers
## schmaler: je Ritt um SHRINK_STEP, nie unter MIN_ZONE_SCALE (Anteil der Grundbreite).
const SHRINK_STEP := 0.08
const MIN_ZONE_SCALE := 0.5
## Zeigertempo (Hin und Her je Sekunde) im ersten Ritt; jeder weitere wird schneller.
const BASE_RATE := 0.7
const RATE_STEP := 0.15
const MAX_RATE := 1.3
## Ohne gesenkte Lanze: so weit daneben (für den Gleichstand nach Genauigkeit)
const NO_LANCE := 1.5
const PASSES := 3 # reguläre Ritte je Duell
const EXTRA_PASSES := 3 # danach höchstens so viele Stechen


## Zeigertempo im Ritt number (0 = erster).
static func rate(number: int) -> float:
	return minf(MAX_RATE, BASE_RATE + RATE_STEP * number)


## Breite der Treffer-Zonen (1 = Grundbreite) im Ritt pass_number (0 = erster) der Turnierrunde
## tour_round (1 = erste). Zählt über alle Ritte des Turniers, Stechen eingeschlossen.
static func zone_scale(tour_round: int, pass_number: int) -> float:
	var stage := maxi(0, tour_round - 1) * PASSES + maxi(0, pass_number)
	return maxf(MIN_ZONE_SCALE, 1.0 - SHRINK_STEP * stage)


## Zeigerwert in [-1, 1] (Dreieckswelle, also überall gleich schnell): 0 ist die Mitte des
## Schilds. elapsed: Sekunden seit dem Start des Ritts.
static func aim(phase: float, pass_rate: float, elapsed: float) -> float:
	var u := fposmod(phase + elapsed * pass_rate, 1.0)
	return 1.0 - 4.0 * absf(u - 0.5)


## Punkte für einen Zeigerwert: 3 Volltreffer, 2 Treffer, 1 Streifschuss, 0 daneben.
static func points(value: float, scale := 1.0) -> int:
	var a := absf(value)
	if a <= FULL * scale:
		return 3
	if a <= GOOD * scale:
		return 2
	if a <= GRAZE * scale:
		return 1
	return 0


## Ergebnis eines Ritts nach Punkten 0 bis 3.
const RESULTS: Array[String] = ["Daneben", "Streifschuss", "Treffer", "Volltreffer"] # loc: Lanze


## Deutsch, denn das Log ist überall gleich; zum Anzeigen tr(…, "Lanze").
static func points_text(value: float, locked: bool, scale := 1.0) -> String:
	if not locked:
		return "Lanze nicht gesenkt" # loc: Lanze
	return RESULTS[points(value, scale)]


## Zurückgelegter Weg (m) seit dem Start: antraben, Galopp, nach der Mitte bremsen.
static func distance(elapsed: float) -> float:
	var t := maxf(0.0, elapsed)
	if t < ACCEL:
		return TOP_SPEED * t * t / (2.0 * ACCEL)
	var after := t - IMPACT
	if after <= 0.0:
		return TOP_SPEED * (t - ACCEL / 2.0)
	var b := minf(after, BRAKE)
	return LANE_HALF + TOP_SPEED * (b - b * b / (2.0 * BRAKE))


## Tempo (0 bis 1) für die Gangart des Pferds.
static func pace(elapsed: float) -> float:
	if elapsed <= 0.0:
		return 0.0
	if elapsed < ACCEL:
		return elapsed / ACCEL
	var after := elapsed - IMPACT
	if after <= 0.0:
		return 1.0
	return clampf(1.0 - after / BRAKE, 0.0, 1.0)


## Boden unter dem Pferd von Reiter index (0 reitet nach +x, 1 nach -x).
static func ground(index: int, elapsed: float) -> Vector3:
	var dir := 1.0 if index == 0 else -1.0
	return Vector3(dir * (-LANE_HALF + distance(elapsed)), 0.0, LANE_SIDE * dir)


## Blickrichtung (Gierwinkel, vorn ist -Z) des Reiters index.
static func heading(index: int) -> float:
	return -PI / 2.0 if index == 0 else PI / 2.0


## Wertung eines Ritts. a, b: Punkte der beiden. Ergebnis: Index des Abgeworfenen oder -1.
## Ein Volltreffer wirft den Gegner ab, außer der trifft ebenfalls voll.
static func unhorsed(a: int, b: int) -> int:
	if a == 3 and b < 3:
		return 1
	if b == 3 and a < 3:
		return 0
	return -1


## Wer gewinnt nach den Ritten? totals: Punkte, misses: Summe der Abweichungen (kleiner ist
## genauer), pass_count: gerittene Ritte. Ergebnis 0 oder 1, -1 = weiterreiten (Stechen).
static func decide(totals: Array, misses: Array, pass_count: int) -> int:
	if pass_count < PASSES:
		return -1
	if totals[0] != totals[1]:
		return 0 if totals[0] > totals[1] else 1
	if pass_count < PASSES + EXTRA_PASSES:
		return -1
	if not is_equal_approx(misses[0], misses[1]):
		return 0 if misses[0] < misses[1] else 1
	return -2 # auch gleich genau: Los
