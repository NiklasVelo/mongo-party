extends Node
## Das Mikrofon, nur für dieses Minispiel und nur auf dem eigenen Rechner. Liest die Proben direkt vom Eingang
## (AudioServer.get_input_frames), ohne Ton-Kanal: Nichts davon ist zu hören, wird gespeichert oder verschickt.
##
## Aus ist es immer, außer zwischen open() und close(). close() rufen auch das Entfernen aus dem Baum (Rundenende,
## Verlassen, Verbindung weg), das Schließen des Fensters und nach MAX_OPEN Sekunden die eigene Uhr.
##
## Die Projekteinstellung audio/driver/enable_input bleibt in project.godot aus. Sie wird nur im Speicher und nur
## solange gesetzt, wie das Mikrofon an ist; beim normalen Spielstart ändert sich dadurch nichts.

const SETTING := "audio/driver/enable_input"
const MAX_OPEN := 75.0
## So lange kommt gar nichts an: kein Gerät oder abgezogen. Bluetooth-Kopfhörer brauchen beim Umschalten ein, zwei Sekunden.
const NO_DATA := 3.0
## So lange kam noch nie etwas anderes als völlige Stille: stummgeschaltet oder vom System verboten. Länger als das Stillsein
## beim Einpegeln, denn manche Mikrofone (Rauschunterdrückung) liefern ohne Stimme lauter Nullen.
const NO_SOUND := 6.0

## Ersatz für den Ton-Eingang in Tests: ein Objekt mit activate(bool) -> Error, rate() -> float und read() -> PackedVector2Array.
static var test_driver: Object = null

signal lost ## Es kommt kein Ton (mehr) an; das Mikrofon ist schon wieder aus.

var _open := false
var _age := 0.0
var _starved := 0.0 # Sekunden ohne neue Proben
var _heard := false # kam schon einmal etwas anderes als Null?
var _setting_before: Variant = false


func _ready() -> void:
	set_process(false)


## Gibt es hier überhaupt einen Ton-Eingang? (Server, Bots und Rechner ohne Fenster nie)
static func possible() -> bool:
	return test_driver != null or not NetworkManager.is_dedicated_server() and DisplayServer.get_name() != "headless" \
			and AudioServer.get_driver_name() != "Dummy"


## Schaltet das Mikrofon ein. false: geht nicht (kein Gerät, keine Erlaubnis).
func open() -> bool:
	if _open:
		return true
	if not is_inside_tree() or not possible():
		return false
	_open = true # vorher, damit close() auch einen halb gelungenen Start aufräumt
	_age = 0.0
	_starved = 0.0
	_heard = false
	var error: Error
	if test_driver:
		error = test_driver.activate(true)
	else:
		_setting_before = ProjectSettings.get_setting(SETTING, false)
		ProjectSettings.set_setting(SETTING, true)
		error = AudioServer.set_input_device_active(true)
	if error != OK:
		close()
		return false
	set_process(true)
	return true


func close() -> void:
	if not _open:
		return
	_open = false
	set_process(false)
	if test_driver:
		test_driver.activate(false)
	else:
		AudioServer.set_input_device_active(false)
		ProjectSettings.set_setting(SETTING, _setting_before)


func is_open() -> bool:
	return _open


func rate() -> float:
	return test_driver.rate() if test_driver else AudioServer.get_input_mix_rate()


## Neue Proben seit dem letzten Aufruf, einkanalig.
func read() -> PackedFloat32Array:
	var mono := PackedFloat32Array()
	if not _open:
		return mono
	var frames: PackedVector2Array
	if test_driver:
		frames = test_driver.read()
	else:
		var waiting := AudioServer.get_input_frames_available()
		if waiting > 0:
			frames = AudioServer.get_input_frames(waiting)
	mono.resize(frames.size())
	if not frames.is_empty():
		_starved = 0.0
	for i in frames.size():
		mono[i] = (frames[i].x + frames[i].y) * 0.5
		_heard = _heard or mono[i] != 0.0
	return mono


func _process(delta: float) -> void:
	_age += delta
	_starved += delta
	if _starved > NO_DATA or (_age > NO_SOUND and not _heard) or _age > MAX_OPEN:
		close()
		lost.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		close()
