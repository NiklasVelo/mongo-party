extends RefCounted
## Zeitplan der schrumpfenden Zone. Reine Rechnung ohne Szene: circle(t), dps(t), next_circle(t).
## Der Server würfelt die Mittelpunkte (generate) und verrät den Clients immer nur den
## nächsten Kreis (known_count).
##
## Bis zum ersten Schrumpfen gibt es keine Zone (is_active): Die ganze Insel ist frei, und nichts ist rot. Der erste Kreis wird
## WARNING Sekunden vorher verraten, dann kommt der Rand von außerhalb der Küste.

## Kleine Insel; die große bekommt BIG_ (use_big)
## Der Startkreis liegt ganz um die quadratische Insel (halbe Diagonale), damit beim Start niemand in einer Ecke schon draußen steht.
const START_RADIUS := 182.0
const BIG_RADIUS := 363.0
## So weit von der Mitte reicht der erste Zielkreis höchstens, damit er nicht in einer Ecke landet.
const FIRST_REACH := 125.0
const BIG_REACH := 250.0
## So lange vor dem ersten Schrumpfen (s) erfährt man den ersten Kreis.
const WARNING := 30.0
## Je Stufe: [Beginn (s), Ende (s), Radius danach, Schaden außerhalb je Sekunde]
const STAGES: Array = [
	[90.0, 135.0, 70.0, 2.0],
	[165.0, 205.0, 35.0, 4.0],
	[230.0, 265.0, 15.0, 7.0],
	[285.0, 345.0, 0.0, 12.0],
]
## Doppelt so weite Wege: eine Stufe mehr, der erste Kreis schrumpft schon nach 80 s, und der Rand kommt nie schneller als 4,2 m/s auf
## einen zu (gelaufen wird mit 6 m/s). Die Runde dauert dadurch höchstens 75 s länger.
const BIG_STAGES: Array = [
	[80.0, 160.0, 140.0, 2.0],
	[185.0, 230.0, 75.0, 3.0],
	[255.0, 292.0, 38.0, 5.0],
	[312.0, 342.0, 16.0, 8.0],
	[362.0, 420.0, 0.0, 12.0],
]

var stages := STAGES
var start_radius := START_RADIUS
var first_reach := FIRST_REACH

## Mittelpunkte: [0] Anfangskreis, [i + 1] Ziel von Stufe i (beim Client evtl. noch unvollständig)
var centers: Array[Vector2] = [Vector2.ZERO]


## Zeitplan der großen Insel um deren Mitte.
func use_big(middle: Vector2) -> void:
	stages = BIG_STAGES
	start_radius = BIG_RADIUS
	first_reach = BIG_REACH
	centers = [middle]


## Nur Server: jeden Kreis zufällig in den vorherigen legen. allowed(Vector2) -> bool prüft,
## ob dort Land ist.
func generate(rng: RandomNumberGenerator, allowed: Callable) -> void:
	centers = [centers[0]]
	for i in stages.size():
		var room := (first_reach if i == 0 else radius_before(i)) - float(stages[i][2])
		var pick := centers[i]
		for attempt in 40:
			var p := centers[i] + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * room
			if allowed.call(p):
				pick = p
				break
		centers.append(pick)


func radius_before(stage: int) -> float:
	return start_radius if stage == 0 else float(stages[stage - 1][2])


## Gibt es die Zone schon? Vorher ist sie nirgends zu sehen und schadet niemandem.
func is_active(t: float) -> bool:
	return t >= stages[0][0]


## Letzte begonnene Stufe oder -1.
func stage_at(t: float) -> int:
	var stage := -1
	for i in stages.size():
		if t >= stages[i][0]:
			stage = i
	return stage


func is_shrinking(t: float) -> bool:
	var s := stage_at(t)
	return s >= 0 and t < stages[s][1]


## Aktueller Kreis als [Mitte, Radius].
func circle(t: float) -> Array:
	var s := stage_at(t)
	if s < 0:
		return [centers[0], start_radius]
	var f := clampf((t - stages[s][0]) / (stages[s][1] - stages[s][0]), 0.0, 1.0)
	var target := mini(s + 1, centers.size() - 1)
	return [centers[mini(s, centers.size() - 1)].lerp(centers[target], f), lerpf(radius_before(s), stages[s][2], f)]


## Der nächste (bzw. gerade angesteuerte) Kreis als [Mitte, Radius] oder [], auch solange der erste noch geheim ist.
func next_circle(t: float) -> Array:
	if t < stages[0][0] - WARNING:
		return []
	var i := maxi(0, stage_at(t)) + (0 if stage_at(t) < 0 or is_shrinking(t) else 1)
	if i >= stages.size() or i + 1 >= centers.size():
		return []
	return [centers[i + 1], float(stages[i][2])]


## Sekunden bis zum nächsten Schrumpfen (oder bis zu dessen Ende, wenn es gerade läuft).
func time_to_change(t: float) -> float:
	var s := stage_at(t)
	if s >= 0 and t < stages[s][1]:
		return stages[s][1] - t
	return stages[s + 1][0] - t if s + 1 < stages.size() else 0.0


func dps(t: float) -> float:
	var s := stage_at(t)
	return 0.0 if s < 0 else float(stages[s][3])


func is_outside(pos: Vector3, t: float) -> bool:
	var c := circle(t)
	return Vector2(pos.x, pos.z).distance_to(c[0]) > c[1]


## Wie viele Mittelpunkte die Clients zur Zeit t kennen dürfen.
func known_count(t: float) -> int:
	var count := 1 + int(t >= stages[0][0] - WARNING)
	for stage: Array in stages:
		count += int(t >= stage[1])
	return mini(count, stages.size() + 1)
