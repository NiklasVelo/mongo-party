extends RefCounted
## Zeitstempel für gesendete Bewegungen (Task 2820): Summe der Physikschritte, die der echten Uhr nicht davonläuft.
## Einbinden per: const SendClock := preload("res://core/send_clock.gd"), dann genau einmal je Physikschritt step(delta).
##
## Die Schrittsumme passt genau zur Bewegung (auch wenn mehrere Schritte in einem Bild laufen), die Uhrzeit allein würde
## dann zittern. Hakt das Spiel aber länger als 8 Schritte (max_physics_steps_per_frame, 0,13 s), verwirft Godot den Rest. Diese
## Zeit fehlte früher für immer: Die Empfänger hielten jeden Zustand für zu alt und rechneten rund 30 s lang zu weit voraus.
## Hier wird sie nachgetragen, sobald sie sicher verloren ist. Das Netz spielt dabei keine Rolle, also auch kein Zittern dort.
##
## Ein Bild, das nur zu spät kommt, ist kein Verlust (Task 3787): Nachgetragen wird nur, nachdem ein Bild alle erlaubten Schritte
## gerechnet hat (nur dann verwirft Godot etwas) oder step() eine Weile nicht gerufen wurde. Und immer nur, was am gesamten Verlust
## seit Beginn noch fehlt: Ein Irrtum bleibt so einmalig, statt sich mit dem nächsten zu summieren.

## So weit (s) darf die Uhr gegenüber den Schritten schwanken: ein angefangener Schritt und Godots eigener Ausgleich.
const TOLERANCE := 2.0 / 60.0
## So viele Bilder ab dem vollen müssen den Verlust zeigen, das kleinste zählt: Einzelne davon können selbst zu spät gekommen sein.
const SETTLE := 3

## Zeitstempel (s), steigt immer
var time := 0.0
## Insgesamt nachgetragen (s), für Tests und Log
var corrected := 0.0
## Nur Tests: INF schaltet das Nachtragen ab (Verhalten vor Task 2820)
var tolerance := TOLERANCE

var _frame := -1
var _wall := 0.0 # Uhrzeit am Anfang des Bilds _frame
var _steps := 0 # Schritte im Bild _frame
var _tick := -1 # Physikschritt des letzten Aufrufs
var _base := INF # kleinster Vorsprung bisher: nichts verloren
var _leads: Array[float] = [] # Vorsprung der letzten SETTLE Bilder
var _watch := 0 # so viele Bilder lang darf noch nachgetragen werden


## now, frame und tick nur für Tests.
func step(delta: float, now := -1.0, frame := -1, tick := -1) -> float:
	if now < 0.0:
		now = Time.get_ticks_usec() / 1000000.0
		frame = Engine.get_process_frames()
		tick = Engine.get_physics_frames()
	if frame != _frame:
		if _frame >= 0:
			_catch_up(delta)
		_frame = frame
		_wall = now
		_steps = 0
	if _tick >= 0 and tick > _tick + 1: # Pause (z. B. zwischen Probe und Kampf): Auch diese Zeit fehlt
		_watch = SETTLE
	_tick = tick
	_steps += 1
	time += delta
	return time


## Das vorige Bild ist mit allen Schritten fertig: Wie weit liegt die Uhr vor den bloßen Schritten (ohne Nachgetragenes)?
func _catch_up(step_time: float) -> void:
	var lead := _wall - (time - corrected)
	_base = minf(_base, lead)
	_leads.append(lead)
	if _leads.size() > SETTLE:
		_leads.pop_front()
	if _steps >= Engine.max_physics_steps_per_frame:
		_watch = SETTLE
	if _watch <= 0:
		return
	_watch -= 1
	var lost: float = _leads.min() - _base - corrected
	if lost > tolerance:
		lost -= step_time # könnte der angefangene Schritt sein, nie zu weit vor
		time += lost
		corrected += lost
