class_name RaceMusic
## Hintergrundmusik der Rennspiele (Kartrennen, Seifenkistenrennen). Läuft in Schleife über den
## Bus „Musik“ (Lautstärke im Einstellungsfenster) und endet mit dem Minispiel, an dem sie hängt.

const SONG := preload("res://assets/musik/rennen_musik_goofy.mp3")
const VOLUME_DB := -1.9 # 60 % lauter als vorher (-6 dB), Motoren und Hupen bleiben hörbar


static func play(parent: Node) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var player := AudioStreamPlayer.new()
	player.stream = SONG
	player.bus = &"Musik"
	player.volume_db = VOLUME_DB
	parent.add_child(player)
	player.play()
