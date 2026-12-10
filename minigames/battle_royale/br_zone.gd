extends RefCounted
## Zeitplan der schrumpfenden Zone. Reine Rechnung ohne Szene: circle(t), dps(t), next_circle(t).
## Der Server würfelt die Mittelpunkte (generate) und verrät den Clients immer nur den
## nächsten Kreis (known_count).

const START_RADIUS := 125.0
## Je Stufe: [Beginn (s), Ende (s), Radius danach, Schaden außerhalb je Sekunde]
const STAGES: Array = [
	[90.0, 135.0, 70.0, 2.0],
	[165.0, 205.0, 35.0, 4.0],
	[230.0, 265.0, 15.0, 7.0],
	[285.0, 345.0, 0.0, 12.0],
]

## Mittelpunkte: [0] Anfangskreis, [i + 1] Ziel von Stufe i (beim Client evtl. noch unvollständig)
var centers: Array[Vector2] = [Vector2.ZERO]


## Nur Server: jeden Kreis zufällig in den vorherigen legen. allowed(Vector2) -> bool prüft,
## ob dort Land ist.
func generate(rng: RandomNumberGenerator, allowed: Callable) -> void:
	centers = [Vector2.ZERO]
	for i in STAGES.size():
		var room := radius_before(i) - float(STAGES[i][2])
		var pick := centers[i]
		for attempt in 40:
			var p := centers[i] + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * room
			if allowed.call(p):
				pick = p
				break
		centers.append(pick)


static func radius_before(stage: int) -> float:
	return START_RADIUS if stage == 0 else float(STAGES[stage - 1][2])


## Letzte begonnene Stufe oder -1.
func stage_at(t: float) -> int:
	var stage := -1
	for i in STAGES.size():
		if t >= STAGES[i][0]:
			stage = i
	return stage


func is_shrinking(t: float) -> bool:
	var s := stage_at(t)
	return s >= 0 and t < STAGES[s][1]


## Aktueller Kreis als [Mitte, Radius].
func circle(t: float) -> Array:
	var s := stage_at(t)
	if s < 0:
		return [centers[0], START_RADIUS]
	var f := clampf((t - STAGES[s][0]) / (STAGES[s][1] - STAGES[s][0]), 0.0, 1.0)
	var target := mini(s + 1, centers.size() - 1)
	return [centers[mini(s, centers.size() - 1)].lerp(centers[target], f), lerpf(radius_before(s), STAGES[s][2], f)]


## Der nächste (bzw. gerade angesteuerte) Kreis als [Mitte, Radius] oder [].
func next_circle(t: float) -> Array:
	var i := maxi(0, stage_at(t)) + (0 if stage_at(t) < 0 or is_shrinking(t) else 1)
	if i >= STAGES.size() or i + 1 >= centers.size():
		return []
	return [centers[i + 1], float(STAGES[i][2])]


## Sekunden bis zum nächsten Schrumpfen (oder bis zu dessen Ende, wenn es gerade läuft).
func time_to_change(t: float) -> float:
	var s := stage_at(t)
	if s >= 0 and t < STAGES[s][1]:
		return STAGES[s][1] - t
	return STAGES[s + 1][0] - t if s + 1 < STAGES.size() else 0.0


func dps(t: float) -> float:
	var s := stage_at(t)
	return 0.0 if s < 0 else float(STAGES[s][3])


func is_outside(pos: Vector3, t: float) -> bool:
	var c := circle(t)
	return Vector2(pos.x, pos.z).distance_to(c[0]) > c[1]


## Wie viele Mittelpunkte die Clients zur Zeit t kennen dürfen.
func known_count(t: float) -> int:
	var count := 2
	for stage: Array in STAGES:
		count += int(t >= stage[1])
	return mini(count, STAGES.size() + 1)
