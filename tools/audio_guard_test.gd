extends Node
## Test für core/audio_guard.gd (als Szene, weil es ein Autoload ist):
##   godot --headless --path . --audio-driver Dummy res://tools/audio_guard_test.tscn
## Endet mit 0 (alles gut) oder 1. Stellt nach, was den Absturz auslöst: Der Ton-Thread bleibt mitten im Mischen
## stehen (hier hält ein eigener Thread so lange die Sperre, die er dabei hält). Godot löscht ausgetauschte
## Ton-Einstellungen nach zwei Bildern, also darf der Hauptthread in dieser Zeit keine zwei Bilder weiterkommen.
## Gegenprobe im selben Test: Ohne den Wächter läuft er weiter, die Messung sieht den Fehler also.

const HOLD_MSEC := 200
const REPEATS := 5

var _failed := 0
var _checks := 0
var _mutex := Mutex.new()
var _held := false
var _frames := 0 # Bilder, die begonnen haben, während der Ton-Thread stand


func _ready() -> void:
	var guard := get_node_or_null("/root/AudioGuard")
	_check(guard != null, "Autoload AudioGuard fehlt")
	await get_tree().process_frame
	get_tree().process_frame.connect(_count) # nach dem Wächter verbunden, kommt also nach ihm dran

	for i in REPEATS:
		var frames := await _frames_while_mixing()
		_check(frames <= 1, "Ton-Thread steht mitten im Mischen, der Hauptthread läuft %d Bilder weiter" % frames)

	get_tree().paused = true
	var paused := await _frames_while_mixing()
	_check(paused <= 1, "In der Pause wartet der Hauptthread nicht (%d Bilder)" % paused)
	get_tree().paused = false

	if guard:
		get_tree().process_frame.disconnect(guard.wait_for_mix)
		var without := await _frames_while_mixing()
		_check(without > 2, "Gegenprobe: ohne Wächter nur %d Bilder, die Messung taugt nichts" % without)
		get_tree().process_frame.connect(guard.wait_for_mix)

	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


## Hält die Sperre des Ton-Treibers für HOLD_MSEC und zählt die Bilder, die währenddessen beginnen.
func _frames_while_mixing() -> int:
	_frames = 0
	var thread := Thread.new()
	thread.start(_hold)
	while thread.is_alive():
		await get_tree().process_frame
	thread.wait_to_finish()
	return _frames


func _hold() -> void:
	AudioServer.lock()
	_set_held(true)
	OS.delay_msec(HOLD_MSEC)
	_set_held(false)
	AudioServer.unlock()


func _set_held(value: bool) -> void:
	_mutex.lock()
	_held = value
	_mutex.unlock()


func _count() -> void:
	_mutex.lock()
	if _held:
		_frames += 1
	_mutex.unlock()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)
