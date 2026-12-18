extends Node
## Test: Das Pissen-Emote plätschert (als Szene, weil Sfx Autoloads nutzt):
##   godot --headless --path . res://tools/emote_pissen_ton_test.tscn
## Der Ton hängt an der Figur, läuft in Schleife und ist weg, wenn das Emote endet. Endet mit 0 oder 1.

const CharacterScene := preload("res://core/character/character.tscn")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")

var _failed := 0


func _ready() -> void:
	var c: Character = CharacterScene.instantiate()
	add_child(c)
	var emote := EmoteRegistry.get_emote("pissen")
	_check(emote != null, "pissen nicht gefunden")
	if emote == null:
		get_tree().quit(1)
		return
	c.play_emote(emote)
	await get_tree().process_frame
	var players := c.find_children("*", "AudioStreamPlayer3D", true, false)
	_check(players.size() == 1, "erwartet einen Ton, gefunden: %d" % players.size())
	if players.size() == 1:
		var p := players[0] as AudioStreamPlayer3D
		_check(p.stream is AudioStreamWAV and (p.stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD,
				"Ton läuft nicht in Schleife")
		_check(p.bus == &"Effekte", "falscher Bus: %s" % p.bus)
		_check(p.playing, "Ton spielt nicht")
	c.stop_emote()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(c.find_children("*", "AudioStreamPlayer3D", true, false).is_empty(), "Ton läuft nach dem Emote weiter")
	print("Pissen-Ton: %d Fehler" % _failed)
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, text: String) -> void:
	if not ok:
		_failed += 1
		printerr("FEHLER: " + text)
