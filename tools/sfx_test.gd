extends Node
## Test der Soundeffekte ohne Fenster (als Szene, weil Sfx den NetworkManager braucht):
##   godot --headless --path . --audio-driver Dummy res://tools/sfx_test.tscn
## Endet mit 0 (alles gut) oder 1. Geprüft: Dauergeräusche (Sfx.loop, Sfx.attach_loop) machen den
## gemeinsamen Stream aus Sfx.SOUNDS nicht zur Schleife, Sfx.play() bleibt einmalig und räumt
## sich nach dem Ende weg (Fehler war: Reifen aus dem Kartrennen liefen danach in der Küche bei
## jeder Bremsung endlos weiter und stapelten sich). Außerdem: Ein Client ohne Fenster (Bot,
## Trainingslauf) spielt keine Einmal-Geräusche (Godot 4.7.2 stürzte daran im Mix-Thread ab, siehe
## Sfx._silent_once), ein Host-Spiel ohne Fenster (Szenen-Tests) schon.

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

	# Headless-Client (Bot): keine Einmal-Geräusche, Dauergeräusche bleiben (wenige, für Tests)
	NetworkManager.mode = NetworkManager.Mode.CLIENT
	var before := get_tree().root.find_children("*", "AudioStreamPlayer*", true, false).size()
	_check(Sfx.play("runter", -18.0, 0.05, self) == null, "Sfx.play spielt auf einem Client ohne Fenster")
	_check(Sfx.play("jubel") == null, "Sfx.play (an der Wurzel) spielt auf einem Client ohne Fenster")
	_check(Sfx.play_at("faellt", Vector3.ZERO) == null, "Sfx.play_at spielt auf einem Client ohne Fenster")
	_check(Sfx.play_on("wackeln", holder) == null, "Sfx.play_on spielt auf einem Client ohne Fenster")
	_check(get_tree().root.find_children("*", "AudioStreamPlayer*", true, false).size() == before,
			"Client ohne Fenster legt Tonspieler an")
	_check(Sfx.attach_loop("reifen", holder) != null, "attach_loop fehlt auf einem Client ohne Fenster")
	NetworkManager.mode = NetworkManager.Mode.HOST
	var host_once := Sfx.play_at("faellt", Vector3.ZERO)
	_check(host_once != null and host_once.playing, "Sfx.play_at spielt im Host-Modus nicht")
	if host_once:
		host_once.queue_free()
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
