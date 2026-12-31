extends Node
## Test für tools/haenger_melder.gd:
##   godot --headless --path . res://tools/haenger_melder_test.tscn
## Hält den Hauptthread absichtlich an und sieht nach, ob die Meldung die Stelle nennt. Endet mit 0 (alles gut) oder 1.

const HaengerMelder := preload("res://tools/haenger_melder.gd")

var _failed := 0
var _checks := 0


func _ready() -> void:
	var watch := HaengerMelder.start(self, 1.5)
	watch.step = "läuft"
	for i in 30:
		await get_tree().process_frame
	_check(watch.report == "", "Meldet einen Hänger, obwohl Bilder laufen: " + watch.report)
	watch.step = "Prüfstelle"
	print("Die folgende Meldung ist Absicht:")
	OS.delay_msec(4000)
	var report: String = watch.report
	_check(report.contains("„Prüfstelle“"), "Meldung nennt den Schritt nicht: " + report)
	if OS.get_name() == "Linux":
		var stack := report.get_slice("Adressen auf dem Stapel: ", 1).get_slice("\n", 0)
		_check(stack.split(" ").size() > 5 and stack.split(" ")[0].is_valid_hex_number(), "Keine Adressen vom Hauptthread: " + stack)
		_check(report.count("Takte in 0,5 s") > 3, "Threads fehlen: " + report)
	# Bilder laufen, aber der Schritt kommt nicht weiter
	watch.step_sec = 0.5
	watch.step = "Warteschritt"
	await get_tree().create_timer(1.5).timeout
	_check(watch.report.begins_with("LANGSAM ODER WARTET: Schritt „Warteschritt“"), "Wartender Schritt nicht gemeldet: " + watch.report)
	watch.queue_free()
	await get_tree().process_frame
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)
