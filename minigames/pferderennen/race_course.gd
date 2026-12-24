extends RefCounted
## Der Verlauf eines Pferderennens, rein aus Saat und Sieger berechnet: Der Server würfelt beides,
## schickt nur diese zwei Zahlen, und jeder Rechner baut denselben Lauf. Kein Zufall außer dem
## RandomNumberGenerator mit fester Saat (so sehen alle dasselbe Rennen).
##
## Jedes Pferd läuft mit einer eigenen Welle um das gleichmäßige Tempo herum: Mal liegt es vorn,
## mal hinten, und alle kommen zur selben Zeit an, wo ihre Zielzeit es vorsieht. Das Siegerpferd
## hat die kürzeste Zielzeit (WINNER_TIME), die anderen kommen Sekundenbruchteile später an.
## Läufe mit zu wenigen Führungswechseln werden verworfen und neu gewürfelt.

const HORSES: Array[String] = ["Kirsch Komet", "Wilde Welle", "Donner Dotter", "Lavendel Turbo", "Minze Mirakel"] # loc
const COUNT := 5
## So lange läuft das Siegerpferd bis ins Ziel (Sekunden).
const WINNER_TIME := 15.0
## Mindestens so oft wechselt die Führung während des Rennens.
const MIN_LEAD_CHANGES := 3
const _SAMPLE_STEP := 0.1

## Zielzeit je Pferd (Sekunden).
var finish_times := PackedFloat64Array()
var winner := 0
## Je Pferd: Wellen [Stärke, Anzahl der Schwingungen, Phase].
var _waves: Array = []


## Baut den Lauf. winner ist die Nummer des Siegerpferds (0 bis COUNT - 1).
static func create(race_seed: int, winner_index: int) -> RefCounted:
	var course: RefCounted = (load("res://minigames/pferderennen/race_course.gd") as GDScript).new()
	course.winner = clampi(winner_index, 0, COUNT - 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = race_seed
	for attempt in 40:
		course._roll(rng)
		if course.lead_changes() >= MIN_LEAD_CHANGES:
			break
	return course


func _roll(rng: RandomNumberGenerator) -> void:
	# Abstände im Ziel: knapp hinter dem Sieger (Fotofinish), dann dichtauf
	var margins: Array[float] = []
	var behind := rng.randf_range(0.12, 0.35)
	for i in COUNT - 1:
		margins.append(behind)
		behind += rng.randf_range(0.08, 0.45)
	# Welches Pferd wird Zweiter, Dritter, …: gemischt
	var others: Array[int] = []
	for i in COUNT:
		if i != winner:
			others.append(i)
	for i in range(others.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := others[i]
		others[i] = others[j]
		others[j] = tmp
	finish_times.resize(COUNT)
	finish_times[winner] = WINNER_TIME
	for i in others.size():
		finish_times[others[i]] = WINNER_TIME + margins[i]
	# Zwei Wellen je Pferd; die Stärken ergeben zusammen weniger als 1, also läuft nie eines rückwärts
	_waves.clear()
	for i in COUNT:
		_waves.append([
			[rng.randf_range(0.35, 0.55), rng.randi_range(1, 2), rng.randf_range(0.0, TAU)],
			[rng.randf_range(0.15, 0.3), rng.randi_range(3, 4), rng.randf_range(0.0, TAU)],
		])


## Wie weit ein Pferd zur Zeit t (Sekunden seit dem Start) ist: 0 = Start, 1 = Ziel.
func progress(horse: int, t: float) -> float:
	var u := clampf(t / finish_times[horse], 0.0, 1.0)
	var result := u
	for wave: Array in _waves[horse]:
		var turns: float = TAU * wave[1]
		result += wave[0] * (sin(turns * u + wave[2]) - sin(wave[2])) / turns
	return clampf(result, 0.0, 1.0) if u < 1.0 else 1.0


## Zeit, bis das letzte Pferd im Ziel ist.
func duration() -> float:
	return finish_times[finish_order().back()]


## Pferde in der Reihenfolge, in der sie ins Ziel kommen.
func finish_order() -> Array:
	var order: Array = range(COUNT)
	order.sort_custom(func(a: int, b: int) -> bool: return finish_times[a] < finish_times[b])
	return order


## Pferde nach Stand zur Zeit t, das vorderste zuerst.
func standings(t: float) -> Array:
	var order: Array = range(COUNT)
	order.sort_custom(func(a: int, b: int) -> bool:
		var pa := progress(a, t)
		var pb := progress(b, t)
		if is_equal_approx(pa, pb):
			return finish_times[a] < finish_times[b]
		return pa > pb)
	return order


## Wie oft die Führung wechselt, von Start bis Ziel des Siegers.
func lead_changes() -> int:
	var changes := 0
	var leader := -1
	var t := _SAMPLE_STEP
	while t < WINNER_TIME:
		var first: int = standings(t)[0]
		if leader != -1 and first != leader:
			changes += 1
		leader = first
		t += _SAMPLE_STEP
	return changes
