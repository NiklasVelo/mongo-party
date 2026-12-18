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
const VOLUME_DB := -1.9 # 60 % lauter als vorher (-6 dB), Motoren und Hupen bleiben hörbar


## volume_offset_db gleicht unterschiedlich laut abgemischte Songs aus.
static func play(parent: Node, song: AudioStream, volume_offset_db := 0.0) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var player := AudioStreamPlayer.new()
	player.stream = song
	player.bus = &"Musik"
	player.volume_db = VOLUME_DB + volume_offset_db
	parent.add_child(player)
	player.play()
