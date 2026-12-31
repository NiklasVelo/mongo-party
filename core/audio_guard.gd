extends Node
## Schutz vor einem Absturz in Godots Ton-Thread (godot#124217, in 4.7.2 und auch noch in 4.8). Autoload `AudioGuard`.
##
## Der Fehler: Ändert sich die Lautstärke eines laufenden Tons, tauscht der Hauptthread dessen Einstellungen aus und
## löscht die alten zwei Bilder später, ohne nachzusehen, ob der Ton-Thread sie gerade noch liest
## (`AudioServer::_mix_step` und `_cleanup_lists`). Ist der Rechner ausgelastet und der Ton-Thread bleibt genau dort
## länger als zwei Bilder stehen, liest er gelöschten Speicher: Signal 11 oder 6, im Protokoll vorher
## „propagate_notification() on /root“ (die Meldung kommt vom Absturz-Melder, nicht von der Ursache).
## Betroffen sind vor allem Motoren: drei Schleifen je Kart, deren Lautstärke in jedem Bild neu gesetzt wird.
##
## Die Abhilfe: einmal je Bild die Sperre des Ton-Treibers nehmen und gleich wieder abgeben. Der Ton-Thread hält sie,
## solange er mischt; wir warten also, bis er mit dem angefangenen Stück fertig ist. Zwischen „ausgetauscht“ und
## „gelöscht“ liegt immer mindestens ein `process_frame`, danach kennt niemand mehr die alten Einstellungen.
## Kosten je Bild: meist 2 Mikrosekunden, nur bei laufendem Mischen mehr. Gemessen auf einem stark ausgelasteten Rechner
## im Mittel 0,1 ms bei 4 Karts und gut 1 ms bei 12 (36 Motorschleifen), vereinzelt dort 20 ms und mehr.
## Prüft tools/audio_guard_test.gd. Kann weg, sobald Godot den Fehler selbst behebt.
##
## Zweiter Fehler derselben Art, gegen den die Sperre je Bild nicht hilft: Ein `VideoStreamPlayer` hängt sich mit seiner
## eigenen Funktion in den Ton-Thread (auch stumm und ohne Tonspur). Beim Löschen meldet Godot ihn dort nur ab und gibt
## ihn sofort frei, auch wenn der Ton-Thread gerade noch darin steckt (`AudioServer::remove_mix_callback`,
## `VideoStreamPlayer::_mix_audio`). Das traf den Clip im Ladescreen beim Start einer Runde. Deshalb jeden
## VideoStreamPlayer vor dem Einhängen mit `guard_video` anmelden.


func _enter_tree() -> void:
	# Das Signal und nicht _process: Es kommt auch in der Pause und vor allen Knoten.
	get_tree().process_frame.connect(wait_for_mix)


func _exit_tree() -> void:
	get_tree().process_frame.disconnect(wait_for_mix)


## Kehrt zurück, sobald der Ton-Thread nicht mehr mitten im Mischen ist.
func wait_for_mix() -> void:
	let_mix_finish()


static func let_mix_finish() -> void:
	AudioServer.lock()
	AudioServer.unlock()


## `tree_exited` kommt, wenn der Player beim Ton-Thread schon abgemeldet, aber noch nicht gelöscht ist. Wer jetzt noch in seiner
## Funktion steckt, wird abgewartet; neu hinein kommt keiner mehr. Statisch, damit es auch beim Beenden des Spiels gilt.
static func guard_video(player: VideoStreamPlayer) -> void:
	player.tree_exited.connect(let_mix_finish)
