extends Node
## Test des Emotes „Oink“ (als Szene, weil die Figur Autoloads nutzt):
##   godot --headless --path . res://tools/emote_oink_test.tscn
## Registriert, für neue Spieler ohne Konto frei und auf dem Rad, Texte deutsch und englisch, dreimal Grunzen an der
## Figur (Bus, Reichweite, drei Fassungen), kein Tonstapel bei schnellem Auslösen. Übers echte Netz prüft
## tools/emote_oink_lauf.sh. Endet mit 0 oder 1.

const CharacterScene := preload("res://core/character/character.tscn")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const CosmeticStats := preload("res://core/cosmetics/cosmetic_stats.gd")
const ID := "oink"
const ME := 1

var _failed := 0
var _checks := 0


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.set("_joined", true)
	NetworkManager.players[ME] = { "name": "S1", "color": 0, "ready": false, "order": 0, "cosmetics": {} }
	var emote := EmoteRegistry.get_emote(ID)
	_check(emote != null, "oink nicht gefunden")
	if emote:
		_test_free(emote)
		_test_texts(emote)
		await _test_sound(emote)
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _test_free(emote: EmoteRegistry.Emote) -> void:
	var data := CosmeticStats.start_progress()
	_check(emote.source == "start" and emote.unlock_type == "start" and emote.price == 0, "nicht von Anfang an frei")
	_check(CosmeticStats.is_unlocked(emote, data) and CosmeticStats.wheel(data).has(ID), "neuer Spieler hat es nicht auf dem Rad")
	PlayerProfiles.set_account_info(ME, {})
	_check(PlayerProfiles.server_may_emote(ME, ID), "Server lehnt es bei einem Gast ab")


func _test_texts(emote: EmoteRegistry.Emote) -> void:
	var before := TranslationServer.get_locale()
	for language: String in ["de", "en"]:
		Languages.apply(language)
		for text: String in [emote.title, emote.text, emote.description]:
			_check(text != "" and Loc.t(text) != "", "Text fehlt (%s)" % language)
	_check(Loc.t(emote.description) != emote.description, "Beschreibung nicht übersetzt")
	Languages.apply(before)


func _test_sound(emote: EmoteRegistry.Emote) -> void:
	_check((Sfx.SOUNDS[ID] as Array).size() == 3, "drei Fassungen des Tons erwartet")
	for stream: AudioStreamWAV in Sfx.SOUNDS[ID]:
		_check(stream.get_length() > 0.2 and stream.get_length() < 0.5 and stream.loop_mode == AudioStreamWAV.LOOP_DISABLED,
				"Ton zu lang, zu kurz oder Schleife")
	var figure: Character = CharacterScene.instantiate()
	add_child(figure)
	figure.setup_for_player(ME)
	figure.set_process(false) # Zeit nur von Hand, sonst hängt es am Tempo des Rechners
	NetworkManager.request_emote(ID)
	_check(figure._emote == emote, "Figur spielt es nicht ab")
	var heard := 0
	var time := 0.0
	while time < emote.duration - 0.1:
		figure._process(0.05)
		time += 0.05
		heard = maxi(heard, figure._emote_sounds.size())
	_check(heard == 3, "%d statt 3 Grunzer" % heard)
	for player in figure._emote_sounds:
		_check(player.bus == Sfx.BUS and player.unit_size == 5.0 and player.get_parent() == figure and player.volume_db <= -7.0,
				"Bus, Reichweite, Platz oder Lautstärke falsch")
	# Schnell noch einmal: Die Abklingzeit lehnt es ab, und ein neues Emote beendet die Töne des alten
	NetworkManager.request_emote(ID)
	_check(figure._emote_time > 2.0, "Abklingzeit greift nicht")
	for i in 5:
		figure.play_emote(emote)
		for step in 24: # bis kurz nach dem ersten Grunzer
			figure._process(0.05)
	await get_tree().process_frame
	await get_tree().process_frame
	var players := figure.find_children("*", "AudioStreamPlayer3D", true, false)
	_check(players.size() == 1, "%d Töne gestapelt" % players.size())
	figure.stop_emote()
	figure.queue_free()
