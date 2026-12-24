extends Node
## Serverprozess einer privaten Runde (docs/private-runden.md). Hängt nur im dedizierten Server mit --round KENNUNG,
## den der Rundenverwalter (tools/runden_verwalter.py) startet. Schreibt ihm den Stand in eine Datei und beendet den
## Prozess, wenn niemand (mehr) da ist, auch wenn der Verwalter es nicht tut.
##   --round-status DATEI   Stand als JSON, alle WRITE_SECONDS und bei jeder Änderung der Spielerzahl
##   --round-wait S         so lange wartet die Runde auf den ersten Spieler
##   --round-empty S        so lange bleibt sie nach dem letzten offen (für die Rückkehr nach einem Abbruch)

const CmdLine := preload("res://core/cmdline.gd")
const WRITE_SECONDS := 2.0
## So lange dürfen beim Beenden noch Ergebnisse an den Konto-Dienst gehen. Der Rest liegt auf der Platte und geht mit
## der nächsten Runde auf diesem Port raus.
const GOODBYE_SECONDS := 10.0

var status_file := CmdLine.get_value("round-status")
var wait_seconds := CmdLine.get_value("round-wait", "180").to_float()
var empty_seconds := CmdLine.get_value("round-empty", "60").to_float()

var _empty := 0.0 # so lange ist schon niemand da
var _visited := false
var _ended := ""
var _shown := -1
var _write_in := 0.0
## Für Lastmessungen: Bilder und längstes Bild (ms) seit dem letzten Schreiben
var _frames := 0
var _longest := 0.0
var _written := 0
var _last := 0


func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _last > 0:
		_frames += 1
		_longest = maxf(_longest, (now - _last) / 1000.0)
	_last = now
	if _ended != "":
		return
	var count := NetworkManager.players.size()
	_write_in -= delta
	if count != _shown or _write_in <= 0.0:
		_write(count)
	var reason := check(count, delta)
	if reason != "":
		_finish(reason)


## Zeit weiterzählen; Ergebnis: Grund zum Beenden oder "".
func check(count: int, delta: float) -> String:
	if count > 0:
		_visited = true
		_empty = 0.0
		return ""
	_empty += delta
	return "empty" if _empty >= (empty_seconds if _visited else wait_seconds) else ""


func _finish(reason: String) -> void:
	_ended = reason
	NetworkManager.log_info("Private Runde endet: niemand mehr da")
	_write(0)
	NetworkManager.leave() # nimmt ab jetzt niemanden mehr an
	var until := Time.get_ticks_msec() + int(GOODBYE_SECONDS * 1000.0)
	while PlayerProfiles.pending_reports() > 0 and Time.get_ticks_msec() < until:
		await get_tree().create_timer(0.2).timeout
	get_tree().quit()


func _write(count: int) -> void:
	_shown = count
	_write_in = WRITE_SECONDS
	if status_file == "":
		return
	var now := Time.get_ticks_msec()
	var data := {"players": count, "phase": GameManager.Phase.keys()[GameManager.phase], "minigame": GameManager.minigame_id,
			"fps": snappedf(_frames * 1000.0 / maxi(1, now - _written), 0.1), "longest_ms": snappedf(_longest, 0.1),
			"process_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01),
			"physics_ms": snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.01)}
	if _ended != "":
		data["ended"] = _ended
	_written = now
	_frames = 0
	_longest = 0.0
	# Erst fertig schreiben, dann umbenennen: Der Verwalter liest nie eine halbe Datei
	var file := FileAccess.open(status_file + ".neu", FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data))
		file.close()
		DirAccess.rename_absolute(status_file + ".neu", status_file)
