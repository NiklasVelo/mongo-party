class_name Sfx
extends RefCounted
## Soundeffekte. Aufruf von überall:
##   Sfx.play("jubel")                     überall gleich laut
##   Sfx.play_at("explosion", position)    an einer Stelle in der 3D-Welt
##   Sfx.attach_loop("propeller", plane)   Dauergeräusch an einem Node3D
##   Sfx.loop("kritzel_stift", self)       Dauergeräusch, überall gleich laut
##
## Neuer Sound: OGG nach assets/sounds/ legen, unten in SOUNDS eintragen und die Quelle in
## assets/sounds/QUELLEN.md ergänzen. Mehrere Dateien pro Name = zufällige Auswahl.
## Auf dem dedizierten Server passiert nichts (die Funktionen geben dann null zurück).

const BUS := &"Effekte"

const SOUNDS := {
	"gewehr": [preload("res://assets/sounds/gewehr_1.ogg"), preload("res://assets/sounds/gewehr_2.ogg")],
	"repetieren": [preload("res://assets/sounds/repetieren.ogg")],
	"zoom": [preload("res://assets/sounds/zoom.ogg")],
	"revolver": [preload("res://assets/sounds/revolver_1.ogg"), preload("res://assets/sounds/revolver_2.ogg")],
	"mg_schuss": [preload("res://assets/sounds/mg_schuss.ogg")],
	"explosion": [preload("res://assets/sounds/explosion.ogg")],
	"kart_leerlauf": [preload("res://assets/sounds/kart_leerlauf.ogg")],
	"kart_gas": [preload("res://assets/sounds/kart_gas.ogg")],
	"reifen": [preload("res://assets/sounds/reifen.ogg")],
	"kart_crash": [preload("res://assets/sounds/kart_crash.ogg")],
	"propeller": [preload("res://assets/sounds/propeller.ogg")],
	"zuendschnur": [preload("res://assets/sounds/zuendschnur.ogg")],
	"jubel": [preload("res://assets/sounds/jubel.ogg")],
	"lampe_ton": [preload("res://assets/sounds/lampe_ton.ogg")],
	"lampe_klick": [preload("res://assets/sounds/lampe_klick.ogg")],
	"lampe_stufe": [preload("res://assets/sounds/lampe_stufe.ogg")],
	"lampe_los": [preload("res://assets/sounds/lampe_los.ogg")],
	"lampe_richtig": [preload("res://assets/sounds/lampe_richtig.ogg")],
	"lampe_falsch": [preload("res://assets/sounds/lampe_falsch.ogg")],
	"lampe_raus": [preload("res://assets/sounds/lampe_raus.ogg")],
	"lampe_tick": [preload("res://assets/sounds/lampe_tick.ogg")],
	"kritzel_stift": [preload("res://assets/sounds/kritzel_stift.ogg")],
	"kritzel_radierer": [preload("res://assets/sounds/kritzel_radierer.ogg")],
	"kritzel_richtig": [preload("res://assets/sounds/kritzel_richtig.ogg")],
	"schritt": [
		preload("res://assets/sounds/schritt_L1.ogg"), preload("res://assets/sounds/schritt_R1.ogg"),
		preload("res://assets/sounds/schritt_L2.ogg"), preload("res://assets/sounds/schritt_R2.ogg"),
		preload("res://assets/sounds/schritt_L3.ogg"), preload("res://assets/sounds/schritt_R3.ogg"),
	],
	"schritt_dumpf": [
		preload("res://assets/sounds/schritt_dumpf_L1.ogg"), preload("res://assets/sounds/schritt_dumpf_R1.ogg"),
		preload("res://assets/sounds/schritt_dumpf_L2.ogg"), preload("res://assets/sounds/schritt_dumpf_R2.ogg"),
		preload("res://assets/sounds/schritt_dumpf_L3.ogg"), preload("res://assets/sounds/schritt_dumpf_R3.ogg"),
	],
}


## Überall gleich laut. pitch: Tonhöhe (2.0 = eine Oktave höher), pitch_spread 0.05 = zufällig
## ±5 % davon. Mit parent endet der
## Sound, sobald dieser Knoten verschwindet.
static func play(sound: String, volume_db := 0.0, pitch_spread := 0.0, parent: Node = null,
		pitch := 1.0) -> AudioStreamPlayer:
	if NetworkManager.is_dedicated_server():
		return null
	var player := AudioStreamPlayer.new()
	player.stream = _pick(sound)
	player.bus = BUS
	player.volume_db = volume_db
	player.pitch_scale = pitch * _random_pitch(pitch_spread)
	player.finished.connect(player.queue_free)
	(parent if parent else _root()).add_child(player)
	player.play()
	return player


## Dauergeräusch, überall gleich laut, läuft solange parent da ist. Startet stumm: Wer es
## aufruft, regelt volume_db und pitch_scale selbst.
static func loop(sound: String, parent: Node) -> AudioStreamPlayer:
	if NetworkManager.is_dedicated_server():
		return null
	var player := AudioStreamPlayer.new()
	player.stream = _pick(sound)
	(player.stream as AudioStreamOggVorbis).loop = true
	player.bus = BUS
	player.volume_db = -80.0
	player.autoplay = true
	parent.add_child(player)
	return player


## An einer Stelle in der Welt. reach: bis etwa zu dieser Entfernung (m) in voller
## Lautstärke, danach leiser.
static func play_at(sound: String, pos: Vector3, volume_db := 0.0, reach := 12.0,
		pitch_spread := 0.05, pitch := 1.0) -> AudioStreamPlayer3D:
	if NetworkManager.is_dedicated_server():
		return null
	var player := _make_3d(sound, volume_db, reach)
	player.pitch_scale = pitch * _random_pitch(pitch_spread)
	player.finished.connect(player.queue_free)
	_root().add_child(player)
	player.global_position = pos
	player.play()
	return player


## Dauergeräusch, das node folgt. Läuft nur, solange node sichtbar ist.
static func attach_loop(sound: String, node: Node3D, volume_db := 0.0, reach := 8.0) -> AudioStreamPlayer3D:
	if NetworkManager.is_dedicated_server():
		return null
	var player := _make_3d(sound, volume_db, reach)
	(player.stream as AudioStreamOggVorbis).loop = true
	# Nicht über stream_paused: Das wirkt nur auf bereits laufende Wiedergaben.
	var refresh := func() -> void:
		var wanted := player.is_inside_tree() and player.is_visible_in_tree()
		if wanted and not player.playing:
			player.play()
		elif not wanted:
			player.stop()
	player.ready.connect(refresh)
	player.visibility_changed.connect(refresh)
	node.add_child(player)
	return player


static func _make_3d(sound: String, volume_db: float, reach: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = _pick(sound)
	player.bus = BUS
	player.volume_db = volume_db
	player.max_db = minf(volume_db, 3.0) # nah dran nicht lauter als gewollt
	player.unit_size = reach
	return player


static func _pick(sound: String) -> AudioStream:
	return (SOUNDS[sound] as Array).pick_random()


static func _random_pitch(spread: float) -> float:
	return 1.0 + randf_range(-spread, spread)


static func _root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root
