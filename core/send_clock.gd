extends RefCounted
## Zeitstempel für gesendete Bewegungen (Task 2820): Summe der Physikschritte, die der echten Uhr nicht davonläuft.
## Einbinden per: const SendClock := preload("res://core/send_clock.gd"), dann genau einmal je Physikschritt step(delta).
##
## Die Schrittsumme passt genau zur Bewegung (auch wenn mehrere Schritte in einem Bild laufen), die Uhrzeit allein würde
## dann zittern. Hakt das Spiel aber länger als 8 Schritte (max_physics_steps_per_frame, 0,13 s), verwirft Godot den Rest. Diese
## Zeit fehlte früher für immer: Die Empfänger hielten jeden Zustand für zu alt und rechneten rund 30 s lang zu weit voraus.
## Hier wird sie nachgetragen, sobald sie sicher verloren ist. Das Netz spielt dabei keine Rolle, also auch kein Zittern dort.

## So weit (s) darf die Uhr gegenüber den Schritten schwanken: ein angefangener Schritt und Godots eigener Ausgleich.
const TOLERANCE := 2.0 / 60.0

## Zeitstempel (s), steigt immer
var time := 0.0
## Insgesamt nachgetragen (s), für Tests und Log
var corrected := 0.0
## Nur Tests: INF schaltet das Nachtragen ab (Verhalten vor Task 2820)
var tolerance := TOLERANCE

var _frame := -1
var _wall := 0.0 # Uhrzeit am Anfang des Bilds _frame
var _base := INF # kleinster Vorsprung der Uhr vor time: nichts verloren
var _last_lead := INF


## now und frame nur für Tests.
func step(delta: float, now := -1.0, frame := -1) -> float:
	if now < 0.0:
		now = Time.get_ticks_usec() / 1000000.0
		frame = Engine.get_process_frames()
	if frame != _frame:
		if _frame >= 0:
			_catch_up(delta)
		_frame = frame
		_wall = now
	time += delta
	return time


## Das vorige Bild ist mit allen Schritten fertig: Wie weit liegt die Uhr vorn?
func _catch_up(step_time: float) -> void:
	var lead := _wall - time
	_base = minf(_base, lead)
	# Erst was zwei Bilder lang fehlt, ist verloren: Nach dem Haken holt Godot im nächsten Bild noch bis zu 8 Schritte nach.
	var lost := minf(lead, _last_lead) - _base
	_last_lead = lead
	if lost > tolerance:
		lost -= step_time # könnte der angefangene Schritt sein, nie zu weit vor
		time += lost
		corrected += lost
		_last_lead -= lost
