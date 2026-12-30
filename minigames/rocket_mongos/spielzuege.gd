extends RefCounted
## Paraden und Vorlagen in Rocket Mongos. Rechnet nur der Server, aus den Ballstößen, die er angenommen hat; alle
## bekommen dasselbe Ergebnis geschickt (rocket_mongos.gd). Keine Autoloads.
##
## Parade: Ein Gegner war zuletzt am Ball, der Ball wäre ohne den Stoß innerhalb von SAVE_AHEAD Sekunden ins eigene Tor
## geflogen (Bande und Boden mitgerechnet), und nach dem Stoß tut er das nicht mehr.
## Vorlage: Vor dem Torschützen war ein Mitspieler am Ball, höchstens ASSIST_TIME Sekunden vor dem Tor, und kein
## anderer dazwischen.
##
## Punkte bringen beide nicht: Gewertet wird die Mannschaft, und da zählen nur Tore. Die Zahlen stehen neben den Toren
## in der Tafel und bestimmen mit ihnen den Spieler des Spiels im Schlussbild (ein Tor so viel wie drei davon).

const BallPhysics := preload("res://minigames/rocket_mongos/ball_physics.gd")
const Arena := preload("res://minigames/rocket_mongos/arena.gd")

const SAVE_AHEAD := 1.6
const ASSIST_TIME := 6.0
## Gerangel auf der Linie: So bald nach einer Parade zählt keine zweite desselben Spielers
const SAVE_PAUSE := 3.0
const STEP := 1.0 / 60.0
const GOAL_WEIGHT := 3
const ASSIST_WEIGHT := 1
const SAVE_WEIGHT := 1

var _saved_at: Dictionary = {} # Spieler -> wann zuletzt
var _touches: Array = [] # [[Spieler, Team, wann]], jeder Ballbesitz einmal, der neueste hinten


## Zum Anstoß: Was vor dem letzten Tor war, zählt nicht mehr.
func clear() -> void:
	_touches.clear()


## Ein Ballstoß: before ist der Ball ohne ihn, after mit ihm. Liefert true, wenn es eine Parade war.
func touch(id: int, team: int, at: float, before: BallPhysics, after: BallPhysics, arena: Arena) -> bool:
	var side := 1 if Arena.defender_of_side(1) == team else -1
	var saved: bool = not _touches.is_empty() and _touches[-1][1] != team and at - _saved_at.get(id, -INF) >= SAVE_PAUSE \
			and flies_into(before, side, arena) and not flies_into(after, side, arena)
	if saved:
		_saved_at[id] = at
	if not _touches.is_empty() and _touches[-1][0] == id:
		_touches[-1][2] = at
	else:
		_touches.append([id, team, at])
		if _touches.size() > 4:
			_touches.pop_front()
	return saved


## Wer das Tor von scorer vorbereitet hat, 0 = niemand.
func assist_for(scorer: int, team: int, at: float) -> int:
	if _touches.size() < 2 or _touches[-1][0] != scorer:
		return 0
	var before: Array = _touches[-2]
	return before[0] if before[1] == team and at - before[2] <= ASSIST_TIME else 0


## Landet der Ball von selbst innerhalb von SAVE_AHEAD Sekunden im Tor auf dieser Seite (+1 = +z)?
static func flies_into(ball: BallPhysics, side: int, arena: Arena) -> bool:
	var probe := copy_of(ball)
	for i in roundi(SAVE_AHEAD / STEP):
		probe.step(STEP, arena)
		if arena.goal_side(probe.pos, probe.radius) == side:
			return true
	return false


static func copy_of(ball: BallPhysics) -> BallPhysics:
	var copy := BallPhysics.new()
	copy.radius = ball.radius
	copy.bounce = ball.bounce
	copy.friction = ball.friction
	copy.copy_from(ball)
	return copy


static func rating(goals: int, assists: int, saves: int) -> int:
	return goals * GOAL_WEIGHT + assists * ASSIST_WEIGHT + saves * SAVE_WEIGHT
