class_name MinigameMusic
## Hintergrundmusik einzelner Minispiele. Läuft über den Bus „Musik“ (Lautstärke im
## Einstellungsfenster) und endet mit dem Minispiel, an dem sie hängt.

## Rennspiele (Kartrennen, Seifenkistenrennen). In Schleife.
const RACE := preload("res://assets/musik/rennen_musik_goofy.mp3")
## Spring- und Kletterspiele (Jump and Run, Bodenlava). Ohne Schleife: endet nach 2:18.
const JUMP := preload("res://assets/musik/spring_musik.mp3")
## Leck im U-Boot: trauriges Streichquartett, in Schleife.
const SUBMARINE := preload("res://assets/musik/uboot_musik.mp3")
## Schleuder Mongos, in Schleife.
const SLINGSHOT := preload("res://assets/musik/schleuder_musik.mp3")
## Sumo-Ring. Ohne Schleife im Import: wiederholt sich mit Pause (repeat_pause).
const SUMO := preload("res://assets/musik/sumo_musik.mp3")
## Showdown. Ebenfalls ohne Schleife im Import, Wiederholung mit Pause.
const SHOWDOWN := preload("res://assets/musik/showdown_musik.mp3")
## Lasertag, leise im Hintergrund. Ohne Schleife im Import, Wiederholung mit Pause.
const LASERTAG := preload("res://assets/musik/lasertag_musik.mp3")
# KI-GENERIERT (Dateiname beginnt mit „ki_“, siehe assets/musik/QUELLE.txt): Die drei folgenden Songs
# sollen später durch menschengemachte Musik ersetzt werden. Alle ohne Schleife, Wiederholung mit Pause.
## Ritterturnier: Turniermarsch. KI-generiert.
const TOURNAMENT := preload("res://assets/musik/ki_ritterturnier.mp3")
## Piratenschiffe: Shanty. KI-generiert.
const PIRATES := preload("res://assets/musik/ki_piratenschiffe.mp3")
## Schwerkraft-Billard: Weltraum-Walzer. KI-generiert.
const SPACE := preload("res://assets/musik/ki_schwerkraft_billard.mp3")
## Abgeschaltete Songs: play() spielt sie nicht. Zum Einschalten hier herausnehmen.
const DISABLED: Array[AudioStream] = [SUMO, SHOWDOWN]
const VOLUME_DB := -1.9 # 60 % lauter als vorher (-6 dB), Motoren und Hupen bleiben hörbar


## volume_offset_db gleicht unterschiedlich laut abgemischte Songs aus.
## repeat_pause >= 0: Song endlos wiederholen, mit so vielen Sekunden Stille dazwischen (der Song
## selbst muss dafür ohne Schleife importiert sein). Zum Neustarten den zurückgegebenen Player
## mit fade_out() beenden und play() erneut aufrufen. Auf dem dedizierten Server und bei
## abgeschalteten Songs (DISABLED): null.
static func play(parent: Node, song: AudioStream, volume_offset_db := 0.0,
		repeat_pause := -1.0) -> AudioStreamPlayer:
	if NetworkManager.is_dedicated_server() or song in DISABLED:
		return null
	var player := AudioStreamPlayer.new()
	player.stream = song
	player.bus = &"Musik"
	player.volume_db = VOLUME_DB + volume_offset_db
	parent.add_child(player)
	if repeat_pause >= 0.0:
		var timer := Timer.new()
		timer.one_shot = true
		timer.wait_time = maxf(repeat_pause, 0.05)
		player.add_child(timer)
		player.finished.connect(timer.start)
		timer.timeout.connect(player.play)
	player.play()
	return player


## Blendet die Musik weich aus und gibt den Player danach frei.
static func fade_out(player: AudioStreamPlayer, seconds: float) -> void:
	if not player.playing: # gerade in der Pause zwischen zwei Wiederholungen
		player.queue_free()
		return
	var tween := player.create_tween()
	tween.tween_property(player, "volume_linear", 0.0, seconds)
	tween.tween_callback(player.queue_free)
