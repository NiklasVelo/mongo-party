extends Node
## Test des Gesichts „Ludwig van Beethoven“ und seines Emotes „Klavier“ (als Szene, weil das Spiel die
## Autoloads braucht):
##   godot --headless --path . res://tools/emote_klavier_test.tscn
## Prüft: legendär und nur im Shop, das Emote liegt beim Tragen auf Platz 1 und die eigene Belegung ist
## danach unverändert wieder da, der Server spielt es nur für Träger ab und verteilt es an alle, Koffer,
## Flügel, Hocker und Ton nach Zeitplan, Hände an den Tasten, Abbruch und Weglaufen räumen alles weg.
## Endet mit 0 (alles gut) oder 1.

const CosmeticStats := preload("res://core/cosmetics/cosmetic_stats.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const Emote := preload("res://core/emotes/emote.gd")
const EmotePiano := preload("res://core/emotes/emote_piano.gd")
const EmoteWheel := preload("res://ui/emote_wheel.gd")
const Wardrobe := preload("res://ui/wardrobe.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const ME := 1
const OTHER := 2
const FACE := "beethoven"
const PIANO := "klavier"

var _failed := 0
var _checks := 0
var _played: Array = []


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.set("_joined", true)
	for id: int in [ME, OTHER]:
		NetworkManager.players[id] = { "name": "S%d" % id, "color": id, "ready": false, "order": id, "cosmetics": {} }
	NetworkManager.emote_played.connect(func(id: int, emote_id: String) -> void: _played.append([id, emote_id]))
	CosmeticProgress._persistent = false
	get_window().size = Vector2i(1280, 720)
	_test_files()
	_test_wheel()
	_test_server()
	await _test_wheel_ui()
	await _test_wardrobe()
	await _test_piano()
	await _test_network_figures()
	await _test_cleanup()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## Stand, in dem das Gesicht gekauft ist.
func _owned() -> Dictionary:
	var data := CosmeticStats.start_progress()
	data["unlocked"].append(FACE)
	return data


func _test_files() -> void:
	var face := CosmeticRegistry.get_cosmetic(FACE)
	_check(face != null and face.slot == "face" and face.full_head and face.rarity == "legendary", "Gesicht fehlt oder falsch")
	_check(face.source == "shop" and face.unlock_type == "shop" and face.price == 1200, "nicht nur im Shop")
	_check(not CosmeticStats.is_unlocked(face, CosmeticStats.start_progress()), "Gesicht ohne Kauf frei")
	var emote := EmoteRegistry.get_emote(PIANO)
	_check(emote != null and emote.effect == "piano" and emote.source == "worn" and emote.unlock_cosmetic == FACE, "Emote fehlt oder falsch")
	_check(EmoteRegistry.worn_emote({ "hair": "zylinder", "face": FACE }) == emote, "Gesicht bringt das Emote nicht mit")
	_check(EmoteRegistry.worn_emote({ "face": "agnes_tachyon" }) == null and EmoteRegistry.worn_emote({}) == null, "Emote ohne Gesicht")
	_check(not EmoteRegistry.all().has(emote), "Emote steht in der Liste zum Freischalten")
	for worn in EmoteRegistry.all_worn():
		_check(CosmeticRegistry.get_cosmetic(worn.unlock_cosmetic) != null, worn.id + ": Kosmetik fehlt")
	var rich := _owned()
	for key: String in rich["counts"]:
		rich["counts"][key] = 1000
	CosmeticStats.collect_unlocks(rich)
	_check(not rich["unlocked"].has(PIANO) and not CosmeticStats.is_unlocked(emote, rich), "Emote durch Erfolge frei")
	_check(absf(EmotePiano.SOUND.get_length() - EmotePiano.SOUND_LENGTH) < 0.05 and EmotePiano.SOUND_LENGTH <= emote.duration, "Ton passt nicht zum Zeitplan")
	_check(EmotePiano.PACK_AT > EmotePiano.END_AT and EmotePiano.PACK_AT + EmotePiano.PACK_TIME < emote.duration, "Einpacken passt nicht zur Dauer")


## Platz 1 gehört beim Tragen dem Klavier, die gespeicherte Belegung bleibt.
func _test_wheel() -> void:
	CosmeticProgress._data = _owned()
	CosmeticProgress.set_emote_wheel(["tanzen", "winken", "", "lachen"])
	var own := CosmeticProgress.get_emote_wheel()
	_check(CosmeticProgress.get_active_wheel() == own, "ohne Gesicht ein anderes Rad")
	CosmeticProgress.equip("face", FACE)
	var active := CosmeticProgress.get_active_wheel()
	_check(active[0] == PIANO and active.slice(1) == own.slice(1), "Klavier nicht auf Platz 1: %s" % [active.slice(0, 4)])
	_check(CosmeticProgress.get_emote_wheel() == own and CosmeticProgress._data["emote_wheel"][0] == "tanzen", "eigene Belegung überschrieben")
	# Etwas dazulegen, während man es trägt: Platz 1 bleibt gespeichert, das Klavier wird nie gespeichert
	CosmeticProgress.add_to_wheel("jubeln")
	_check(CosmeticProgress._data["emote_wheel"].slice(0, 4) == ["tanzen", "winken", "jubeln", "lachen"], "Rad beim Tragen beschädigt")
	CosmeticProgress.set_emote_wheel([PIANO, "winken"])
	_check(not CosmeticProgress._data["emote_wheel"].has(PIANO), "Klavier in der gespeicherten Belegung")
	CosmeticProgress.set_emote_wheel(own)
	CosmeticProgress.equip("face", "")
	_check(CosmeticProgress.get_active_wheel() == own, "nach dem Ablegen ist das eigene Emote nicht wieder da")
	# Von selbst belegtes Rad ebenso
	CosmeticProgress.set_emote_wheel([])
	var first := CosmeticProgress.get_active_wheel()[0]
	CosmeticProgress.equip("face", FACE)
	_check(CosmeticProgress.get_active_wheel()[0] == PIANO and not CosmeticProgress.has_own_wheel(), "von selbst belegtes Rad")
	CosmeticProgress.equip("face", "")
	_check(CosmeticProgress.get_active_wheel()[0] == first, "von selbst belegtes Rad kommt nicht zurück")


## Der Server spielt es nur ab, solange der Spieler das Gesicht trägt.
func _test_server() -> void:
	_played.clear()
	_emote(PIANO)
	_check(_played.is_empty(), "Server spielt das Klavier ohne Gesicht ab")
	NetworkManager.players[OTHER]["cosmetics"] = { "face": FACE }
	_emote(PIANO)
	_check(_played.is_empty(), "Gesicht eines anderen genügt")
	NetworkManager.players[ME]["cosmetics"] = { "face": FACE }
	_emote(PIANO)
	_check(_played == [[ME, PIANO]], "Server lehnt das Klavier mit Gesicht ab")


func _emote(id: String) -> void:
	NetworkManager._emote_times.clear()
	NetworkManager._own_emote_time = -100000
	NetworkManager.request_emote(id)


## Taste 1 spielt Klavier, das Rad zeigt es auf Platz 1.
func _test_wheel_ui() -> void:
	CosmeticProgress._data = _owned()
	CosmeticProgress.set_emote_wheel(["tanzen", "winken"])
	CosmeticProgress.equip("face", FACE)
	var wheel := EmoteWheel.new()
	add_child(wheel)
	await _frames(2)
	wheel._open(false)
	_check(wheel._buttons[0].text.contains("Klavier") and wheel._buttons[1].text.contains("Winken"), "Rad falsch beschriftet")
	wheel.close()
	_played.clear()
	NetworkManager._emote_times.clear()
	NetworkManager._own_emote_time = -100000
	_check(wheel._choose(0) and _played == [[ME, PIANO]], "Taste 1 spielt nicht Klavier")
	wheel.queue_free()


## Spind: Platz 1 zeigt das Klavier; ein anderer Platz lässt sich belegen, ohne Platz 1 zu verlieren.
func _test_wardrobe() -> void:
	var menu := Wardrobe.new()
	add_child(menu)
	await _frames(3)
	menu._show_slot(Wardrobe.EMOTE_TAB)
	await _frames(2)
	_check(menu._wheel_buttons[0].text.contains("Klavier"), "Spind zeigt das Klavier nicht")
	menu._pick_wheel_slot(0)
	_check(menu._character.is_emoting() and menu._character._emote.id == PIANO, "Platz 1 führt nicht das Klavier vor")
	_check(menu._hint_label.text.contains("Platz 1") and not menu._try_label.visible, "Hinweis zu Platz 1 fehlt")
	menu._pick_wheel_slot(4)
	menu._on_emote_pressed("lachen")
	await _frames(3)
	_check(CosmeticProgress._data["emote_wheel"].slice(0, 5) == ["tanzen", "winken", "", "", "lachen"], "Belegen beim Tragen beschädigt Platz 1")
	menu.queue_free()
	await _frames(2)


func _test_piano() -> void:
	var emote := EmoteRegistry.get_emote(PIANO)
	var figure: Character = CharacterScene.instantiate()
	add_child(figure)
	await _frames(1)
	figure.rotation.y = 0.8
	figure.play_emote(emote)
	await _frames(1)
	var piano: EmotePiano = figure._emote_effect._piano
	_check(piano != null and piano.player.playing and piano.player.bus == &"Effekte", "kein Ton")
	_at(figure, piano, 0.2)
	_check(piano.case_node.visible and not piano.piano.visible and not piano.stool.visible, "am Anfang nicht nur der Koffer")
	_at(figure, piano, EmotePiano.MUSIC_AT)
	_check(not piano.case_node.visible and piano.piano.visible and piano.stool.visible, "Flügel beim ersten Ton nicht da")
	_check(piano.piano.scale.is_equal_approx(Vector3.ONE) and piano.stool.scale.is_equal_approx(Vector3.ONE), "Flügel nicht ganz aufgebaut")
	_check(piano._notes.emitting, "keine Noten")
	var seat := figure.to_local(figure._leg_l.global_position).y
	_check(absf(seat - EmotePiano.SEAT) < 0.05, "Figur sitzt nicht auf dem Hocker: %.2f" % seat)
	var paint: Material = (piano.piano.get_node("Mesh") as MeshInstance3D).material_override
	_check(not SurfaceDetail._is_plain(paint), "Flügel bekäme die raue Oberflächenstruktur")
	# Jeden Schlag beide Hände über den Tasten, die rechte wandert die Lagen hinauf
	var right: Array[float] = []
	for beat in 15:
		_at(figure, piano, EmotePiano.MUSIC_AT + beat * EmotePiano.BEAT)
		for arm: Node3D in [figure._arm_l, figure._arm_r]:
			var hand := figure.to_local(arm.global_transform * Vector3(0, -0.57, 0))
			_check(hand.y > 0.7 and hand.y < 0.9 and absf(hand.z - EmotePiano.KEY_Z) < 0.2 and absf(hand.x) < 0.7,
					"Hand nicht an den Tasten (Viertel %d): %s" % [beat, hand])
			if arm == figure._arm_r:
				right.append(hand.x)
	_check(right[6] - right[0] > 0.2 and right[8] < right[6] - 0.2, "rechte Hand wandert nicht: %s" % [right])
	_at(figure, piano, EmotePiano.PACK_AT + EmotePiano.PACK_TIME + 0.02)
	_check(not piano.piano.visible and not piano.stool.visible and not piano._notes.emitting, "nicht eingepackt")
	figure._process(1.0) # Emote zu Ende
	_check(not figure.is_emoting(), "Emote endet nicht")
	await _frames(2)
	_check(not figure.has_node("Klavier"), "Klavier bleibt nach dem Ende")
	figure.queue_free()


## Alle Rechner bekommen dieselbe Nachricht: Nur die Figur des Spielers packt das Klavier aus.
func _test_network_figures() -> void:
	var figures: Array[Character] = []
	for id: int in [ME, OTHER]:
		var figure: Character = CharacterScene.instantiate()
		add_child(figure)
		figure.setup_for_player(id)
		figures.append(figure)
	await _frames(1)
	NetworkManager._rpc_play_emote(OTHER, PIANO) # so kommt es beim Mitspieler an
	await _frames(1)
	_check(figures[1].has_node("Klavier") and not figures[0].has_node("Klavier"), "Klavier bei der falschen Figur")
	_check(figures[1].is_emoting() and figures[1].get_node("Klavier").find_children("*", "AudioStreamPlayer3D", true, false).size() == 1,
			"Mitspieler hört nichts")
	for figure in figures:
		figure.queue_free()
	await _frames(1)


## Abbruch, anderes Emote, Weglaufen und Verschwinden der Figur räumen Flügel und Ton weg.
func _test_cleanup() -> void:
	var emote := EmoteRegistry.get_emote(PIANO)
	var figure: Character = CharacterScene.instantiate()
	add_child(figure)
	await _frames(1)
	for how: String in ["stop", "anderes", "laufen", "zweimal"]:
		figure.anim = "idle"
		figure.play_emote(emote)
		await _frames(1)
		var piano: EmotePiano = figure._emote_effect._piano
		var stage := piano.stage
		var player := piano.player
		_at(figure, piano, 3.0)
		match how:
			"stop": figure.stop_emote()
			"anderes": figure.play_emote(EmoteRegistry.get_emote("winken"))
			"zweimal": figure.play_emote(emote)
			"laufen":
				figure.anim = "run"
				piano.update(3.1)
				_check(figure.is_emoting(), "ein kurzer Ruck bricht schon ab")
				piano.update(3.4)
				_check(not figure.is_emoting(), "Klavier fährt beim Laufen mit")
		await _frames(2)
		_check(not is_instance_valid(stage) and not is_instance_valid(player), "Rest bleibt nach: " + how)
		var pianos := figure.get_children().filter(func(n: Node) -> bool: return n is Node3D and n.has_node("Fluegel")).size()
		_check(pianos == (1 if how == "zweimal" else 0), "Zahl der Klaviere nach: " + how)
	figure.queue_free()
	await _frames(2)
	# Vorschaubild: fertiger Flügel ohne Ton
	var ready_piano := EmotePiano.build_ready()
	_check(ready_piano.find_children("*", "AudioStreamPlayer3D", true, false).is_empty() and ready_piano.get_child_count() == 2, "Vorschau falsch")
	ready_piano.free()


## Figur und Klavier in den Augenblick t des Emotes bringen.
func _at(figure: Character, piano: EmotePiano, t: float) -> void:
	figure._emote_time = t - 1.0
	figure._process(1.0)
	piano.update(t)
