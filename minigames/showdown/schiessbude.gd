extends Node3D
## Übungsplatz für die Probe des Showdowns: ein Holzcowboy mit Zielscheibe steht dort, wo im Duell der Gegner steht. Ablauf
## in Schleife: bereit (kurz und zufällig lang), „ZIEH!“, schießen, Ergebnis, von vorn. Läuft nur auf dem eigenen
## Rechner; Eingabe, Kamera und Anzeigen macht showdown.gd.

const LowPoly := preload("res://minigames/shared/low_poly.gd")

## So lange wartet man auf „ZIEH!“ (kürzer als im Duell, damit man oft üben kann) und so lange hat man dann Zeit.
const WAIT_MIN := 1.5
const WAIT_MAX := 3.0
const FIGHT_TIME := 5.0
const SHOW_TIME := 1.7

enum Step { START, READY, FIGHT, SHOWN }

## Treffer bisher
var hits := 0

var _step := Step.START
var _left := 0.0
var _fight_time := 0.0
var _figure := Node3D.new() # kippt um den Fuß nach hinten


## feet: wo der Gegner stünde; der Cowboy schaut von dort nach links (-x) zum Spieler.
func build(feet: Vector3) -> void:
	position = feet
	rotation.y = -PI / 2.0
	add_child(_figure)
	var wood := Color(0.72, 0.5, 0.29)
	var dark := Color(0.36, 0.23, 0.14)
	var poly := LowPoly.new(3)
	poly.block(Vector3(0.14, 1.0, 0.1), Vector3(0, 0.5, -0.08), dark)
	poly.block(Vector3(0.72, 0.78, 0.09), Vector3(0, 1.08, 0), wood) # Rumpf
	poly.block(Vector3(0.24, 0.62, 0.09), Vector3(-0.2, 0.38, 0), wood.darkened(0.12))
	poly.block(Vector3(0.24, 0.62, 0.09), Vector3(0.2, 0.38, 0), wood.darkened(0.12))
	poly.block(Vector3(0.4, 0.4, 0.09), Vector3(0, 1.66, 0), wood.lightened(0.18)) # Kopf
	poly.block(Vector3(0.42, 0.13, 0.03), Vector3(0, 1.55, 0.055), Color(0.78, 0.2, 0.16)) # Halstuch vor dem Mund
	for x: float in [-0.09, 0.09]:
		poly.block(Vector3(0.05, 0.07, 0.02), Vector3(x, 1.7, 0.055), Color(0.1, 0.06, 0.05))
	poly.block(Vector3(0.82, 0.07, 0.12), Vector3(0, 1.86, 0), dark)
	poly.block(Vector3(0.44, 0.22, 0.11), Vector3(0, 1.98, 0), dark)
	var ring := 0.0
	for part: Array in [[0.3, Color(0.86, 0.18, 0.15)], [0.215, Color(0.97, 0.94, 0.86)], [0.13, Color(0.86, 0.18, 0.15)], [0.055, Color(0.97, 0.94, 0.86)]]:
		ring += 0.012
		poly.cone(part[0], part[0], ring, Vector3(0, 1.1, 0.045), part[1], 20, Vector3(PI / 2.0, 0, 0))
	poly.commit(_figure)


## Ein Bild weiter. Liefert, was gerade neu beginnt: "bereit", "zieh", "zu_langsam" oder "".
func tick(delta: float) -> String:
	var fallen := _step == Step.SHOWN and _fight_time > 0.0
	_figure.rotation.x = move_toward(_figure.rotation.x, -PI / 2.2 if fallen else 0.0, delta * (7.0 if fallen else 5.0))
	_left -= delta
	if _step == Step.FIGHT:
		_fight_time += delta
	if _left > 0.0:
		return ""
	match _step:
		Step.START, Step.SHOWN:
			_step = Step.READY
			_left = randf_range(WAIT_MIN, WAIT_MAX)
			return "bereit"
		Step.READY:
			_step = Step.FIGHT
			_left = FIGHT_TIME
			_fight_time = 0.0
			return "zieh"
		Step.FIGHT:
			_show(0.0)
			return "zu_langsam"
	return ""


## Wartet er noch oder darf schon geschossen werden (sonst steht gerade das Ergebnis)?
func is_open() -> bool:
	return _step == Step.READY or _step == Step.FIGHT


func is_fight() -> bool:
	return _step == Step.FIGHT


## Der Spieler zieht. true = zu früh.
func draw() -> bool:
	if _step != Step.READY:
		return false
	_show(0.0)
	return true


## Getroffen: Der Cowboy kippt um. Liefert die Zeit seit „ZIEH!“.
func hit() -> float:
	hits += 1
	_show(_fight_time)
	return _fight_time


func _show(time: float) -> void:
	_step = Step.SHOWN
	_left = SHOW_TIME
	_fight_time = time # > 0: getroffen, der Cowboy liegt
