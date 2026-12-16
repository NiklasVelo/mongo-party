extends Node
## Test der Soundeffekte ohne Fenster (als Szene, weil Sfx den NetworkManager braucht):
##   godot --headless --path . --audio-driver Dummy res://tools/sfx_test.tscn
## Endet mit 0 (alles gut) oder 1. Geprüft: Dauergeräusche (Sfx.loop, Sfx.attach_loop) machen den
## gemeinsamen Stream aus Sfx.SOUNDS nicht zur Schleife, Sfx.play() bleibt einmalig und räumt
## sich nach dem Ende weg (Fehler war: Reifen aus dem Kartrennen liefen danach in der Küche bei
## jeder Bremsung endlos weiter und stapelten sich).

var _failed := 0
var _checks := 0


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	for sound: String in Sfx.SOUNDS:
		for stream: AudioStream in Sfx.SOUNDS[sound]:
			_check(not _loops(stream), "%s ist schon beim Laden eine Schleife" % sound)

	var holder := Node3D.new()
	add_child(holder)
	var attached := Sfx.attach_loop("reifen", holder, -6.0)
	var looped := Sfx.loop("kart_leerlauf", holder)
	_check(attached != null and _loops(attached.stream), "attach_loop läuft als Schleife")
	_check(looped != null and _loops(looped.stream), "loop läuft als Schleife")
	_check(not _loops(Sfx.SOUNDS["reifen"][0]), "attach_loop setzt loop am gemeinsamen Stream")
	_check(not _loops(Sfx.SOUNDS["kart_leerlauf"][0]), "loop setzt loop am gemeinsamen Stream")

	# Wie die Küche bei einer Bremsung: einmal abspielen, danach ist der Spieler weg.
	var once := Sfx.play("reifen", -6.0, 0.0, self)
	_check(once != null and not _loops(once.stream), "Sfx.play nach attach_loop ist eine Schleife")
	if once:
		_check(once.finished.is_connected(once.queue_free), "Sfx.play räumt sich nicht weg")
		once.finished.emit()
		await get_tree().process_frame
		_check(not is_instance_valid(once), "Sfx.play bleibt nach dem Ende stehen")
	holder.queue_free()

	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _loops(stream: AudioStream) -> bool:
	return stream != null and stream.get("loop") == true


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)
