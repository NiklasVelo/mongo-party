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
## Auf dem dedizierten Server passiert nichts (die Funktionen geben dann null zurück), auf
## Clients ohne Fenster (Bots, Testläufe) gibt es keine Einmal-Geräusche (siehe _silent_once).

const BUS := &"Effekte"

const SOUNDS := {
	"gewehr": [preload("res://assets/sounds/gewehr_1.ogg"), preload("res://assets/sounds/gewehr_2.ogg")],
	"repetieren": [preload("res://assets/sounds/repetieren.ogg")],
	"kar98k_schuss": [preload("res://assets/sounds/kar98k_schuss.wav")],
	"kammer_auf": [preload("res://assets/sounds/kammer_auf.wav")],
	"kammer_zu": [preload("res://assets/sounds/kammer_zu.wav")],
	"patrone": [preload("res://assets/sounds/patrone.wav")],
	"huelse": [preload("res://assets/sounds/huelse.wav")],
	"zoom": [preload("res://assets/sounds/zoom.ogg")],
	"revolver": [preload("res://assets/sounds/revolver_1.ogg"), preload("res://assets/sounds/revolver_2.ogg")],
	"mg_schuss": [preload("res://assets/sounds/mg_schuss.ogg")],
	"explosion": [preload("res://assets/sounds/explosion.ogg")],
	"kart_leerlauf": [preload("res://assets/sounds/kart_leerlauf.ogg")],
	"kart_gas": [preload("res://assets/sounds/kart_gas.ogg")],
	"reifen": [preload("res://assets/sounds/reifen.ogg")],
	"laser": [preload("res://assets/sounds/laser.ogg")],
	"laser_treffer": [preload("res://assets/sounds/laser_treffer.ogg")],
	"laser_laden": [preload("res://assets/sounds/laser_laden.ogg")],
	"schiffshupe": [preload("res://assets/sounds/schiffshupe.ogg")],
	"kart_crash": [preload("res://assets/sounds/kart_crash.ogg")],
	"propeller": [preload("res://assets/sounds/propeller.ogg")],
	"zuendschnur": [preload("res://assets/sounds/zuendschnur.ogg")],
	"jubel": [preload("res://assets/sounds/jubel.ogg")],
	"mutation": [preload("res://assets/sounds/mutation.wav")],
	"sieg": [preload("res://assets/sounds/sieg.mp3")],
	"tung_trommel": [preload("res://assets/sounds/tung_trommel.wav")],
	"tung_schlag": [preload("res://assets/sounds/tung_schlag.wav")],
	"tung_wurf": [preload("res://assets/sounds/tung_wurf.wav")],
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
	"gong": [preload("res://assets/sounds/gong.ogg")],
	"ziel": [preload("res://assets/sounds/ziel.ogg")],
	"checkpoint": [preload("res://assets/sounds/checkpoint.ogg")],
	"runter": [preload("res://assets/sounds/runter.ogg")],
	"rempler": [preload("res://assets/sounds/rempler.ogg")],
	"sprint": [preload("res://assets/sounds/sprint.ogg")],
	"broeckeln": [preload("res://assets/sounds/broeckeln.ogg")],
	"faellt": [preload("res://assets/sounds/faellt.ogg")],
	"platsch": [preload("res://assets/sounds/platsch.ogg")],
	"pissen": [preload("res://assets/sounds/pissen.wav")],
	"druck": [preload("res://assets/sounds/druck.ogg")],
	"frage": [preload("res://assets/sounds/frage.ogg")],
	"einloggen": [preload("res://assets/sounds/einloggen.ogg")],
	"antwort": [preload("res://assets/sounds/antwort.ogg")],
	"richtig": [preload("res://assets/sounds/richtig.ogg")],
	"falsch": [preload("res://assets/sounds/falsch.ogg")],
	"versinken": [preload("res://assets/sounds/versinken.ogg")],
	"lava": [preload("res://assets/sounds/lava.ogg")],
	"zischen": [preload("res://assets/sounds/zischen.ogg")],
	"wackeln": [preload("res://assets/sounds/wackeln.ogg")],
	"eis_knackt": [preload("res://assets/sounds/eis_knackt.ogg")],
	"eis_bricht": [preload("res://assets/sounds/eis_bricht.ogg")],
	"verwandeln": [preload("res://assets/sounds/verwandeln.ogg")],
	"pieps": [preload("res://assets/sounds/pieps.ogg")],
	"fund": [preload("res://assets/sounds/fund.ogg")],
	"daneben": [preload("res://assets/sounds/daneben.ogg")],
	"suche": [preload("res://assets/sounds/suche.ogg")],
	"farbe": [preload("res://assets/sounds/farbe.ogg")],
	"item_da": [preload("res://assets/sounds/item_da.ogg")],
	"item": [preload("res://assets/sounds/item.ogg")],
	"rollen": [preload("res://assets/sounds/rollen.ogg")],
	"wind": [preload("res://assets/sounds/wind.ogg")],
	"wind_leise": [preload("res://assets/sounds/wind_leise.ogg")],
	"schieben": [preload("res://assets/sounds/schieben.ogg")],
	"landung": [preload("res://assets/sounds/landung.ogg")],
	"boost": [preload("res://assets/sounds/boost.ogg")],
	"stroh": [preload("res://assets/sounds/stroh.ogg")],
	"flak_schuss": [preload("res://assets/sounds/flak_schuss.ogg")],
	"flak_nachladen": [preload("res://assets/sounds/flak_nachladen.ogg")],
	"flak_leer": [preload("res://assets/sounds/flak_leer.ogg")],
	"flak_detonation": [preload("res://assets/sounds/flak_detonation.ogg")],
	"flak_treffer": [preload("res://assets/sounds/flak_treffer.ogg")],
	"kurbel": [preload("res://assets/sounds/kurbel.ogg")],
	"scheinwerfer_an": [preload("res://assets/sounds/scheinwerfer_an.ogg")],
	"scheinwerfer": [preload("res://assets/sounds/scheinwerfer.ogg")],
	"bomber": [preload("res://assets/sounds/bomber.ogg")],
	"jaeger": [preload("res://assets/sounds/jaeger.ogg")],
	"ubahn_fahrt": [preload("res://assets/sounds/ubahn_fahrt.wav")],
	"ubahn_einfahrt": [preload("res://assets/sounds/ubahn_einfahrt.wav")],
	"ubahn_bremse": [preload("res://assets/sounds/ubahn_bremse.wav")],
	"ubahn_tuer_auf": [preload("res://assets/sounds/ubahn_tuer_auf.wav")],
	"ubahn_tuer_zu": [preload("res://assets/sounds/ubahn_tuer_zu.wav")],
	"ubahn_gong": [preload("res://assets/sounds/ubahn_gong.wav")],
	"sirene": [preload("res://assets/sounds/sirene.ogg")],
	"tanzbeat": [preload("res://assets/sounds/tanzbeat.wav")],
	"tropfen": [preload("res://assets/sounds/tropfen.wav")],
	"scharren": [preload("res://assets/sounds/scharren.wav")],
	"plopp": [preload("res://assets/sounds/plopp.wav")],
	"wusch": [preload("res://assets/sounds/wusch.wav")],
	"oink": [
		preload("res://assets/sounds/oink_1.wav"), preload("res://assets/sounds/oink_2.wav"),
		preload("res://assets/sounds/oink_3.wav"),
	],
	"fahrradklingel": [preload("res://assets/sounds/fahrradklingel.wav")],
	"sand_rieseln": [preload("res://assets/sounds/sand_rieseln.wav")],
	"sprung_bereit": [preload("res://assets/sounds/sprung_bereit.wav")],
	"sprung_gesperrt": [preload("res://assets/sounds/sprung_gesperrt.wav")],
	"todesklang": [preload("res://assets/sounds/todesklang.wav")],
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
	if _silent_once():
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


## Ticken für die letzten Sekunden: jedes Bild mit der Restzeit vorher und nachher aufrufen.
static func countdown(before: float, after: float, parent: Node, from := 5) -> void:
	var seconds := ceili(after)
	if seconds > 0 and seconds <= from and seconds < ceili(before):
		play("lampe_tick", -12.0, 0.0, parent, 1.0 + 0.08 * (from - seconds))


## Dauergeräusch, überall gleich laut, läuft solange parent da ist. Startet stumm: Wer es
## aufruft, regelt volume_db und pitch_scale selbst.
static func loop(sound: String, parent: Node) -> AudioStreamPlayer:
	if NetworkManager.is_dedicated_server():
		return null
	var player := AudioStreamPlayer.new()
	player.stream = _looped(sound)
	player.bus = BUS
	player.volume_db = -80.0
	player.autoplay = true
	parent.add_child(player)
	return player


## An einer Stelle in der Welt. reach: bis etwa zu dieser Entfernung (m) in voller
## Lautstärke, danach leiser.
static func play_at(sound: String, pos: Vector3, volume_db := 0.0, reach := 12.0,
		pitch_spread := 0.05, pitch := 1.0) -> AudioStreamPlayer3D:
	if _silent_once():
		return null
	var player := _make_3d(sound, volume_db, reach)
	player.pitch_scale = pitch * _random_pitch(pitch_spread)
	player.finished.connect(player.queue_free)
	_root().add_child(player)
	player.global_position = pos
	player.play()
	return player


## Einmaliges Geräusch, das node folgt (z. B. einem fahrenden Kart), auf Wunsch erst ab Sekunde from.
static func play_on(sound: String, node: Node3D, volume_db := 0.0, reach := 12.0, from := 0.0) -> AudioStreamPlayer3D:
	if _silent_once():
		return null
	var player := _make_3d(sound, volume_db, reach)
	player.finished.connect(player.queue_free)
	node.add_child(player)
	player.play(from)
	return player


## Dauergeräusch, das node folgt. Läuft nur, solange node sichtbar ist.
static func attach_loop(sound: String, node: Node3D, volume_db := 0.0, reach := 8.0) -> AudioStreamPlayer3D:
	if NetworkManager.is_dedicated_server():
		return null
	var player := _make_3d(sound, volume_db, reach)
	player.stream = _looped(sound)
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


## Eigene Kopie mit Schleife. Nie loop am geladenen Stream aus SOUNDS setzen: Der ist für alle
## gleich, sonst läuft danach auch jedes Sfx.play() mit diesem Namen endlos (so lief der
## Reifen-Sound aus dem Kartrennen in der Küche bei jeder Bremsung weiter und stapelte sich).
static func _looped(sound: String) -> AudioStream:
	var stream := _pick(sound).duplicate() as AudioStream
	if stream is AudioStreamWAV: # WAV hat keine „loop“-Eigenschaft, sondern Schleifenpunkte
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = wav.data.size() / (2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1) / (2 if wav.stereo else 1)
	else:
		stream.set("loop", true)
	return stream


## Einmal-Geräusche auslassen: auf dem dedizierten Server und auf Clients ohne Fenster (Bots,
## Trainings- und Testläufe mit --headless), denn dort hört sie niemand. Grund: Godot 4.7.2
## stürzt im Mix-Thread ab (Signal 11 oder 6, vorher „propagate_notification() on /root“), wenn
## sich bei vielen gleichzeitig laufenden Tönen die Lautstärken ändern (jeder AudioStreamPlayer3D
## tut das in jedem Physik-Tick). Mit mehreren Bots, vielen Schritten und Plattformen und schneller
## Spielzeit traf das in Plattform-Fallen einen von etwa 13 Clients je Partie. Szenen-Tests laufen
## im Host-Modus und hören weiter alles. Den Fehler selbst fängt core/audio_guard.gd ab, auch für Dauergeräusche.
static func _silent_once() -> bool:
	return NetworkManager.is_dedicated_server() or (NetworkManager.mode == NetworkManager.Mode.CLIENT
			and DisplayServer.get_name() == "headless")


static func _random_pitch(spread: float) -> float:
	return 1.0 + randf_range(-spread, spread)


static func _root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root
