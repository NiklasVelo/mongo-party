extends Node
## Test der freischaltbaren Emotes (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/emote_freischalten_test.tscn
## Prüft Freischaltung (nur Grund-Emotes von Anfang an), Migration alter Stände (version 1 behält alle
## Emotes von vorher), die gespeicherte Belegung des Emote-Rads (Cache je Konto, Rad im Spiel, Tasten),
## die Prüfung auf dem Server (Gesperrtes wird nicht abgespielt), den Emote-Reiter im Spind und den
## Demon Shot (Glas, Trinken, Stichflamme) und den Bengalo (Fackel, Zünden, Licht, Rauch, Schwenken). Gleiche Fälle für den Konto-Dienst in
## account_service/tests/test_emotes.py. Endet mit 0 (alles gut) oder 1.

const CosmeticStats := preload("res://core/cosmetics/cosmetic_stats.gd")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const Emote := preload("res://core/emotes/emote.gd")
const EmoteWheel := preload("res://ui/emote_wheel.gd")
const Wardrobe := preload("res://ui/wardrobe.gd")
const EmoteEffect := preload("res://core/emotes/emote_effect.gd")
const EmoteDemonShot := preload("res://core/emotes/emote_demon_shot.gd")
const EmoteFlare := preload("res://core/emotes/emote_flare.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const ME := 1

var _failed := 0
var _checks := 0
var _played: Array[String] = []


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.set("_joined", true)
	NetworkManager.players[ME] = { "name": "S1", "color": 0, "ready": false, "order": 0, "cosmetics": {} }
	NetworkManager.emote_played.connect(func(_id: int, emote_id: String) -> void: _played.append(emote_id))
	CosmeticProgress._persistent = false
	CosmeticProgress._data = CosmeticStats.start_progress()
	get_window().size = Vector2i(1280, 720)
	_test_stats()
	_test_migration()
	_test_wheel_data()
	_test_progress_wheel()
	_test_cache()
	_test_server()
	await _test_wheel_ui()
	await _test_wardrobe()
	await _test_demon_shot()
	await _test_flare()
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


func _start_emotes() -> Array[String]:
	var ids: Array[String] = []
	for emote in EmoteRegistry.all():
		if emote.unlock_type == "start":
			ids.append(emote.id)
	return ids


## Ein Emote, das man nicht von Anfang an hat (aus dem Shop).
func _locked_id() -> String:
	for emote in EmoteRegistry.all():
		if emote.source == "shop":
			return emote.id
	return ""


func _test_stats() -> void:
	var data := CosmeticStats.start_progress()
	var emotes: Array = data["unlocked"].filter(func(id: String) -> bool: return EmoteRegistry.get_emote(id) != null)
	_check(emotes == _start_emotes(), "neu: nur die Grund-Emotes frei, %s" % [emotes])
	_check(_start_emotes().size() >= 3, "zu wenige Grund-Emotes, das Rad wäre fast leer")
	_check(data["version"] == CosmeticStats.VERSION, "Version")
	for emote in EmoteRegistry.all():
		var open := emote.unlock_type == "start"
		_check(CosmeticStats.is_unlocked(emote, data) == open, emote.id + ": falsch frei/gesperrt")
		_check(CosmeticStats.find_item(emote.id) == emote, emote.id + " wird nicht gefunden")
		_check(emote.rarity in ["common", "rare", "epic", "legendary"], emote.id + " ohne Seltenheit")
	# Ein Emote mit Bedingung wird frei und genau einmal gemeldet
	var earned: Emote = null
	for emote in EmoteRegistry.all():
		if emote.unlock_type == "last_places":
			earned = emote
	if earned:
		data["counts"]["last_places"] = earned.unlock_count
		var fresh := CosmeticStats.collect_unlocks(data)
		_check(fresh.has(earned) and CosmeticStats.is_unlocked(earned, data), earned.id + " wird nicht frei")
		_check(CosmeticStats.collect_unlocks(data).is_empty(), "doppelt gemeldet")
	_check(CosmeticStats.find_item("partyhut") != null and not CosmeticStats.find_item("partyhut").is_emote(), "Kosmetik als Emote")


## Stände von vor den freischaltbaren Emotes (version 1) behalten die damaligen Emotes, außer REVOKED_EMOTES.
func _test_migration() -> void:
	for id in CosmeticStats.LEGACY_EMOTES:
		_check(EmoteRegistry.get_emote(id) != null, "altes Emote fehlt: " + id)
	var old := CosmeticStats.normalize({ "version": 1, "unlocked": ["partyhut"], "counts": { "rounds": 4 } })
	for id in CosmeticStats.LEGACY_EMOTES:
		if CosmeticStats.REVOKED_EMOTES.has(id):
			_check(not old["unlocked"].has(id), id + " wurde nicht entzogen")
		else:
			_check(old["unlocked"].has(id) and CosmeticStats.is_unlocked(EmoteRegistry.get_emote(id), old), id + " ging verloren")
	_check(old["unlocked"].has("partyhut") and old["counts"]["rounds"] == 4 and old["version"] == CosmeticStats.VERSION,
			"alter Stand verändert")
	# Version 2: entzogene Emotes verschwinden auch vom Rad, danach bleiben neu gekaufte
	var two := CosmeticStats.normalize({ "version": 2, "unlocked": ["winken", "pissen", "wurm"],
			"emote_wheel": ["pissen", "winken", "haufen", "tanzen"] })
	_check(two["unlocked"] == ["winken"] and two["emote_wheel"].slice(0, 4) == ["", "winken", "", "tanzen"],
			"Entzug falsch: %s %s" % [two["unlocked"], two["emote_wheel"].slice(0, 4)])
	two["unlocked"].append("pissen")
	_check(CosmeticStats.normalize(two)["unlocked"].has("pissen"), "neu gekauftes Emote erneut entzogen")
	# Später dazugekommene Emotes (Bengalo) stehen in REVOKED_EMOTES, ein Kauf ab Version 3 bleibt trotzdem
	var bought := CosmeticStats.normalize({ "version": 4, "unlocked": ["winken", "bengalo"], "emote_wheel": ["bengalo"] })
	_check(bought["unlocked"].has("bengalo") and bought["emote_wheel"].slice(0, 1) == ["bengalo"], "gekaufter Bengalo entzogen")
	for emote in EmoteRegistry.all():
		_check(CosmeticStats.REVOKED_EMOTES.has(emote.id) != (emote.unlock_type == "start"),
				emote.id + ": nur Basis-Emotes bleiben")
	var json := JSON.new()
	_check(json.parse(JSON.stringify(old)) == OK and CosmeticStats.normalize(json.data) == old, "Speichern verändert den Stand")
	for raw: Variant in [null, {}, { "version": 2 }, { "version": "1" }, { "unlocked": [] }]:
		var data := CosmeticStats.normalize(raw)
		_check(not data["unlocked"].has(_locked_id()), "neuer Stand bekommt alte Emotes: %s" % [raw])
	# Der Server prüft mit dem Stand vom Dienst ohne version: keine Migration dort
	_check(not CosmeticStats.normalize({ "unlocked": ["winken"] })["unlocked"].has(_locked_id()), "Prüfstand migriert")
	# Version 4: Kopfstand ist im Shop (selten, Preis wie Six Seven); wer vorher 5 Siege hatte, behält ihn
	var head := EmoteRegistry.get_emote("kopfstand")
	_check(head.source == "shop" and head.unlock_type == "shop" and head.rarity == "rare"
			and head.price == EmoteRegistry.get_emote("six_seven").price, "Kopfstand nicht im Shop")
	_check(EmoteRegistry.get_emote("salto").unlock_type == "different_wins", "Salto ist kein Erfolg mehr")
	for version in [1, 2, 3]:
		var done := CosmeticStats.normalize({ "version": version, "counts": { "wins": 5 } })
		_check(done["unlocked"].has("kopfstand") and CosmeticStats.normalize(done) == done,
				"Kopfstand bei Version %d verloren" % version)
		_check(not CosmeticStats.normalize({ "version": version, "counts": { "wins": 4 } })["unlocked"].has("kopfstand"),
				"Kopfstand ohne 5 Siege (Version %d)" % version)
	var fresh := CosmeticStats.normalize({ "version": CosmeticStats.VERSION, "counts": { "wins": 50 } })
	_check(not CosmeticStats.is_unlocked(head, fresh), "Kopfstand noch durch Siege frei")
	_check(CosmeticStats.is_unlocked(head, CosmeticStats.normalize({ "version": 3, "unlocked": ["kopfstand"] })),
			"freigeschalteter Kopfstand verloren")


func _test_wheel_data() -> void:
	var data := CosmeticStats.start_progress()
	var auto := CosmeticStats.wheel(data)
	_check(auto.size() == CosmeticStats.WHEEL_SLOTS, "Rad hat nicht 16 Plätze")
	_check(auto.slice(0, _start_emotes().size()) == _start_emotes(), "von selbst belegt: falsche Reihenfolge")
	_check(CosmeticStats.wheel(data, true).filter(func(id: String) -> bool: return id != "").size()
			== mini(EmoteRegistry.all().size(), CosmeticStats.WHEEL_SLOTS), "--unlock-all füllt das Rad nicht")
	var start := _start_emotes()
	data["emote_wheel"] = CosmeticStats.normalize_wheel(["", start[1], _locked_id(), start[1], 5, "x".repeat(99), start[0]])
	var own := CosmeticStats.wheel(data)
	_check(own.slice(0, 7) == ["", start[1], "", "", "", "", start[0]], "eigenes Rad falsch: %s" % [own.slice(0, 7)])
	_check(CosmeticStats.normalize_wheel([]).is_empty() and CosmeticStats.normalize_wheel(["", ""]).is_empty()
			and CosmeticStats.normalize_wheel("x").is_empty(), "leeres Rad nicht von selbst")
	var long := []
	for i in 40:
		long.append(start[i % start.size()])
	_check(CosmeticStats.normalize_wheel(long).size() == CosmeticStats.WHEEL_SLOTS, "zu langes Rad")


func _test_progress_wheel() -> void:
	CosmeticProgress._data = CosmeticStats.start_progress()
	var start := _start_emotes()
	_check(not CosmeticProgress.has_own_wheel(), "neu schon eigenes Rad")
	CosmeticProgress.set_emote_wheel([start[2], _locked_id(), start[0]])
	var wheel := CosmeticProgress.get_emote_wheel()
	_check(wheel.slice(0, 3) == [start[2], "", start[0]] and CosmeticProgress.has_own_wheel(), "Rad nicht gesetzt: %s" % [wheel.slice(0, 3)])
	_check(not CosmeticProgress.add_to_wheel(_locked_id()), "Gesperrtes aufs Rad gelegt")
	_check(CosmeticProgress.add_to_wheel(start[1]) and CosmeticProgress.get_emote_wheel()[1] == start[1], "add_to_wheel nimmt nicht den ersten freien Platz")
	_check(CosmeticProgress.add_to_wheel(start[1]) and CosmeticProgress.get_emote_wheel().count(start[1]) == 1, "doppelt aufs Rad")
	CosmeticProgress.set_emote_wheel([])
	_check(not CosmeticProgress.has_own_wheel() and CosmeticProgress.get_emote_wheel().slice(0, start.size()) == start, "zurücksetzen")


## Die Belegung liegt im Cache je Konto (und im Konto selbst, siehe test_emotes.py) und kommt nach dem
## Neustart wieder; ein Stand vom Dienst überschreibt eine noch nicht gespeicherte Änderung nicht.
func _test_cache() -> void:
	var id_before := Account.player_id
	Account.player_id = "00000000000099ab"
	CosmeticProgress._persistent = true
	CosmeticProgress._data = CosmeticStats.start_progress()
	var start := _start_emotes()
	CosmeticProgress.set_emote_wheel([start[1], start[0]]) # nicht angemeldet: nur der Cache
	CosmeticProgress._data = CosmeticStats.start_progress()
	CosmeticProgress._load()
	_check(CosmeticProgress.get_emote_wheel().slice(0, 2) == [start[1], start[0]], "Rad nach dem Laden weg")
	CosmeticProgress._wheel_changed = true
	CosmeticProgress.apply_server_state(CosmeticStats.start_progress(), [], true)
	_check(CosmeticProgress.get_emote_wheel().slice(0, 2) == [start[1], start[0]], "Stand vom Dienst überschreibt ungespeichertes Rad")
	CosmeticProgress._wheel_changed = false
	var from_service := CosmeticStats.start_progress()
	from_service["emote_wheel"] = [start[0]]
	CosmeticProgress.apply_server_state(from_service, [], true)
	_check(CosmeticProgress.get_emote_wheel()[0] == start[0] and CosmeticProgress.get_emote_wheel()[1] == "", "Rad vom Dienst nicht übernommen")
	DirAccess.remove_absolute(CosmeticProgress._path())
	CosmeticProgress._persistent = false
	Account.player_id = id_before
	CosmeticProgress._data = CosmeticStats.start_progress()


## Der Server spielt nur Freigeschaltetes ab (Host ohne Konto = Gast mit Startstand).
func _test_server() -> void:
	PlayerProfiles.set_account_info(ME, {})
	var start := _start_emotes()
	_played.clear()
	_emote(start[0])
	_emote(_locked_id())
	_emote("gibtsnicht")
	_check(_played == [start[0]], "Server spielt Gesperrtes ab: %s" % [_played])
	PlayerProfiles.set_account_info(ME, { "unlocked": [_locked_id()] })
	_played.clear()
	_emote(_locked_id())
	_check(_played == [_locked_id()], "freigeschaltetes Emote abgelehnt")
	PlayerProfiles.set_account_info(ME, {})


func _emote(id: String) -> void:
	NetworkManager._emote_times.clear()
	NetworkManager._own_emote_time = -100000
	NetworkManager.request_emote(id)


## Das Rad im Spiel zeigt die Belegung, Tasten 1 bis 8 lösen den Platz aus, leere Plätze nichts.
func _test_wheel_ui() -> void:
	var wheel := EmoteWheel.new()
	add_child(wheel)
	await _frames(2)
	var start := _start_emotes()
	CosmeticProgress.set_emote_wheel(["", start[2], "", "", "", "", "", "", "", start[0]])
	wheel._open(false)
	await _frames(1)
	_check(wheel._buttons.size() == EmoteWheel.PER_PAGE, "Rad zeigt nicht acht Plätze")
	_check(wheel._buttons[1].text.contains(EmoteRegistry.get_emote(start[2]).title), "Platz 2 falsch beschriftet")
	_check(wheel._buttons[0].text.contains("–"), "leerer Platz nicht leer")
	_check(wheel._page_count() == 2, "zweite Seite fehlt")
	wheel.close()
	_played.clear()
	NetworkManager._own_emote_time = -100000
	_check(not wheel._choose(0), "leerer Platz löst aus")
	NetworkManager._own_emote_time = -100000
	NetworkManager._emote_times.clear()
	_check(wheel._choose(1) and _played == [start[2]], "Taste 2 löst nicht das Emote von Platz 2 aus: %s" % [_played])
	wheel._page = 1
	NetworkManager._own_emote_time = -100000
	NetworkManager._emote_times.clear()
	_played.clear()
	_check(wheel._choose(1) and _played == [start[0]], "zweite Seite falsch")
	CosmeticProgress.set_emote_wheel([])
	wheel._page = 0
	_check(wheel._page_count() == 1 and wheel._slot_id(0) == start[0], "von selbst belegtes Rad falsch")
	wheel.queue_free()


## Spind, Reiter „Emotes“: alle Emotes als Karten (gesperrte mit Schloss), das Rad mit 16 Plätzen,
## Klick legt ein freies Emote auf den gewählten Platz, ein gesperrtes wird nur vorgeführt.
func _test_wardrobe() -> void:
	CosmeticProgress._data = CosmeticStats.start_progress()
	var menu := Wardrobe.new()
	add_child(menu)
	await _frames(3)
	menu._show_slot(Wardrobe.EMOTE_TAB)
	await _frames(3)
	_check(Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).encloses(
			menu.find_child("*PanelContainer*", false, false).get_global_rect()), "Spind mit Emotes passt nicht in 1280x720")
	_check(menu._wheel_box.visible and menu._wheel_buttons.size() == CosmeticStats.WHEEL_SLOTS, "Rad im Spind fehlt")
	_check(menu._cards.size() == EmoteRegistry.all().size(), "nicht alle Emotes als Karte: %d" % menu._cards.size())
	var locked := 0
	for card in menu._cards:
		var emote := EmoteRegistry.get_emote(card.get_meta(&"cosmetic_id"))
		var labels := card.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
		_check(labels.has(emote.rarity_name()), emote.id + ": Seltenheit fehlt auf der Karte")
		if not CosmeticProgress.is_unlocked(emote):
			locked += 1
			_check(labels.has(emote.unlock_text()), emote.id + ": Bedingung fehlt")
	_check(locked == EmoteRegistry.all().size() - _start_emotes().size(), "Gesperrtes nicht gesperrt")
	var start := _start_emotes()
	menu._pick_wheel_slot(9)
	menu._on_emote_pressed(start[3])
	await _frames(3)
	var wheel := CosmeticProgress.get_emote_wheel()
	_check(wheel[9] == start[3] and wheel.count(start[3]) == 1, "Emote nicht auf Platz 10 gelegt (getauscht)")
	_check(menu._wheel_slot == 10, "nächster Platz nicht gewählt")
	_check(menu._wheel_buttons[9].text.contains(EmoteRegistry.get_emote(start[3]).title), "Platz 10 nicht beschriftet")
	menu._on_emote_pressed(_locked_id())
	await _frames(3)
	_check(not CosmeticProgress.get_emote_wheel().has(_locked_id()) and menu._try_label.visible, "Gesperrtes aufs Rad gelegt")
	_check(menu._character.is_emoting(), "Figur führt das Emote nicht vor")
	menu._pick_wheel_slot(9)
	menu._clear_wheel_slot()
	await _frames(3)
	_check(CosmeticProgress.get_emote_wheel()[9] == "", "Platz nicht geleert")
	menu._reset_wheel()
	await _frames(3)
	_check(not CosmeticProgress.has_own_wheel(), "„Wie am Anfang“ wirkt nicht")
	menu.queue_free()
	await _frames(2)


## Demon Shot: Glas in der rechten Hand, steht aufrecht, am Mund leer getrunken, dann weg und Feuer.
func _test_demon_shot() -> void:
	var emote := EmoteRegistry.get_emote("demon_shot")
	_check(emote != null and emote.effect == "demon_shot" and emote.rarity == "epic" and emote.source == "shop",
			"Demon Shot fehlt oder falsch eingestuft")
	if emote == null:
		return
	_check(EmoteDemonShot.SOUND.get_length() >= EmoteDemonShot.FIRE_TO, "Ton kürzer als das Emote")
	var figure: Character = CharacterScene.instantiate()
	add_child(figure)
	await _frames(1)
	figure.rotation.y = 1.1
	figure.play_emote(emote)
	await _frames(1)
	var effect: Variant = figure._emote_effect
	var shot: EmoteDemonShot = effect._demon_shot
	_check(shot != null and is_instance_valid(shot.glass) and shot.glass.get_parent().name == "ArmR", "kein Glas in der rechten Hand")
	_check(not effect.emitting, "Feuer schon am Anfang")
	_at(figure, shot, 0.05)
	var small := shot.glass.scale.x
	_at(figure, shot, EmoteDemonShot.GROW_TIME)
	_check(small < 0.5 and is_equal_approx(shot.glass.global_basis.get_scale().x, 1.0), "Glas wächst nicht auf")
	_at(figure, shot, EmoteDemonShot.TOAST_AT)
	_check(shot.glass.global_basis.y.normalized().dot(Vector3.UP) > 0.97, "Glas steht beim Anstoßen nicht aufrecht")
	_check(shot.glass.global_position.y > 1.6, "Glas beim Anstoßen nicht oben: %.2f" % shot.glass.global_position.y)
	_check(is_equal_approx(shot.liquid.scale.y, 1.0), "Glas schon beim Anstoßen leer")
	_at(figure, shot, (EmoteDemonShot.DRINK_FROM + EmoteDemonShot.DRINK_TO) / 2.0)
	var mouth := figure.global_transform * EmoteEffect.on_head(figure, EmoteDemonShot.MOUTH)
	var distance := shot.glass.global_position.distance_to(mouth)
	_check(distance < 0.12, "Glas beim Trinken nicht am Mund: %.2f m" % distance)
	var fist := (figure.get_node("Model/ArmR") as Node3D).global_transform * EmoteDemonShot.HAND
	_check(shot.glass.global_position.distance_to(fist) < 0.2, "Glas beim Trinken nicht an der Faust: %.2f m" % shot.glass.global_position.distance_to(fist))
	_check(shot.liquid.scale.y < 0.8 and shot.liquid.scale.y > 0.1, "Inhalt wird beim Trinken nicht weniger")
	var toward_face := shot.glass.global_basis.y.normalized().dot(figure.global_basis.z.normalized())
	_check(toward_face > 0.5, "Glas kippt nicht zum Mund: %.2f" % toward_face)
	_at(figure, shot, EmoteDemonShot.SLAM_AT + 0.02)
	_check(shot.glass == null, "Glas nach dem Leeren noch da")
	var flying := shot.tossed
	_check(is_instance_valid(flying) and not figure.is_ancestor_of(flying) and flying.get_child_count() == 1, "Glas fliegt nicht weg")
	_check(not (flying.find_child("Inhalt", true, false) as Node3D).visible, "geworfenes Glas ist noch voll")
	flying.set_process(false)
	var from := figure.to_local(flying.global_position)
	for i in 120:
		flying._process(1.0 / 60.0)
		if flying.landed:
			break
	var there := figure.to_local(flying.global_position)
	_check(flying.landed and there.x > from.x + 0.8 and absf(there.y) < 0.1, "Glas landet nicht neben der Figur: %s" % there)
	for i in 60:
		if not flying.is_queued_for_deletion():
			flying._process(1.0 / 60.0)
	_check(flying.is_queued_for_deletion(), "geworfenes Glas bleibt liegen")
	_at(figure, shot, (EmoteDemonShot.FIRE_FROM + EmoteDemonShot.FIRE_TO) / 2.0)
	_check(effect.emitting, "keine Stichflamme")
	_at(figure, shot, EmoteDemonShot.FIRE_TO + 0.1)
	_check(not effect.emitting, "Feuer hört nicht auf")
	# Abbruch mitten im Trinken: Glas sofort weg
	figure.play_emote(emote)
	await _frames(1)
	var fx: Variant = figure._emote_effect
	var glass: Node3D = fx._demon_shot.glass
	figure.stop_emote()
	await _frames(1)
	_check(not is_instance_valid(glass), "Glas bleibt nach Abbruch")
	_check(find_children("GeworfenesGlas*", "", true, false).is_empty(), "Glas fliegt trotz Abbruch")
	# Vorschaubild: Haltung ohne Effekte
	figure.hold_emote_pose(emote, emote.thumb * emote.duration)
	var expected := deg_to_rad(emote.sample("arm_r", emote.thumb * emote.duration).x)
	_check(absf(figure._arm_r.rotation.x - expected) < 0.05, "Vorschau-Haltung falsch")
	_check(figure._emote_effect == null, "Vorschau mit Effekt")
	figure.queue_free()


## Bengalo: Fackel in der rechten Hand, zündet erst nach dem Abreißen, brennt über dem Kopf mit Licht,
## Funken und Rauch an der Spitze, schwenkt hin und her, geht vor dem Ende aus; Abbruch räumt alles weg.
func _test_flare() -> void:
	var emote := EmoteRegistry.get_emote("bengalo")
	_check(emote != null and emote.effect == "flare" and emote.rarity == "epic" and emote.source == "shop"
			and emote.price == EmoteRegistry.get_emote("demon_shot").price, "Bengalo fehlt oder falsch eingestuft")
	if emote == null:
		return
	_check(EmoteFlare.OUT_AT < emote.duration and EmoteFlare.IGNITE_AT < 1.5, "Zeitplan passt nicht zur Dauer")
	_check(EmoteFlare.SOUND.get_length() >= EmoteFlare.OUT_AT and EmoteFlare.SOUND.get_length() <= emote.duration,
			"Ton passt nicht zum Emote: %.2f s" % EmoteFlare.SOUND.get_length())
	var figure: Character = CharacterScene.instantiate()
	add_child(figure)
	await _frames(1)
	figure.rotation.y = -0.7
	figure.play_emote(emote)
	await _frames(1)
	var smoke: Variant = figure._emote_effect
	var flare: EmoteFlare = smoke._flare
	_check(flare != null and is_instance_valid(flare.flare) and flare.flare.get_parent().name == "ArmR",
			"keine Fackel in der rechten Hand")
	if flare == null:
		figure.queue_free()
		return
	_at_flare(figure, flare, EmoteFlare.IGNITE_AT - 0.2)
	_check(not smoke.emitting and not flare.flame.visible and flare.light.light_energy == 0.0 and flare.cap.visible,
			"Fackel brennt schon vor dem Zünden")
	var tip := flare.flare.global_transform * EmoteFlare.TIP
	var hand_l: Vector3 = figure._arm_l.global_transform * EmoteFlare.HAND
	_check(hand_l.distance_to(tip) < 0.35, "linke Hand nicht an der Kappe: %.2f m" % hand_l.distance_to(tip))
	_check((tip - figure.global_position).dot(-figure.global_basis.z) > 0.4, "Fackel beim Zünden nicht vor der Figur")
	_at_flare(figure, flare, EmoteFlare.IGNITE_AT + 0.05)
	_check(flare.burst.emitting, "kein Funkenstoß beim Zünden")
	# Schwenken über dem Kopf: brennt, Spitze hoch oben, Rauch und Licht an der Spitze, wandert hin und her
	var sides: Array[float] = []
	for t: float in [1.88, 2.18, 2.48, 2.78]:
		_at_flare(figure, flare, t)
		tip = flare.flare.global_transform * EmoteFlare.TIP
		_check(smoke.emitting and flare.sparks.emitting and flare.flame.visible and not flare.cap.visible,
				"Fackel brennt nicht bei %.2f s" % t)
		_check(flare.light.light_energy > 1.5, "kein rotes Licht bei %.2f s" % t)
		_check(tip.y > 1.95, "Fackel nicht über dem Kopf bei %.2f s: %.2f" % [t, tip.y])
		_check(smoke.global_position.distance_to(tip) < 0.01, "Rauch nicht an der Spitze bei %.2f s" % t)
		sides.append((tip - figure.global_position).dot(figure.global_basis.x))
	_check(absf(sides[0] - sides[1]) > 0.3 and absf(sides[1] - sides[2]) > 0.3 and signf(sides[0] - sides[1]) != signf(sides[1] - sides[2]),
			"Fackel schwenkt nicht hin und her: %s" % str(sides))
	_at_flare(figure, flare, EmoteFlare.OUT_AT + 0.05)
	_check(not smoke.emitting and not flare.sparks.emitting and not flare.flame.visible and flare.light.light_energy == 0.0,
			"Fackel geht nicht aus")
	# Abbruch mitten im Schwenken: Fackel samt Licht sofort weg, Rauch hört auf
	figure.play_emote(emote)
	await _frames(1)
	var fx: Variant = figure._emote_effect
	var stick: Node3D = fx._flare.flare
	figure.stop_emote()
	await _frames(1)
	_check(not is_instance_valid(stick), "Fackel bleibt nach Abbruch")
	_check(not fx.emitting, "Rauch nach Abbruch")
	# Vorschaubild: brennende Fackel ohne Teilchen und Licht
	var thumb := EmoteFlare.build_flare(true)
	_check(thumb.get_node("Flamme").visible and not thumb.get_node("Kappe").visible
			and thumb.find_children("*", "CPUParticles3D", true, false).is_empty()
			and thumb.find_children("*", "Light3D", true, false).is_empty(), "Vorschau-Fackel falsch")
	thumb.free()
	figure.queue_free()


## Figur und Fackel in den Augenblick t des Emotes bringen.
func _at_flare(figure: Character, flare: EmoteFlare, t: float) -> void:
	figure._emote_time = t - 1.0
	figure._process(1.0)
	flare.update(t)


## Figur und Glas in den Augenblick t des Emotes bringen.
func _at(figure: Character, shot: EmoteDemonShot, t: float) -> void:
	figure._emote_time = t - 1.0
	figure._process(1.0)
	shot.update(t)
