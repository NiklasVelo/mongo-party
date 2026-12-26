extends Node
## Test der Vorschauvideos vom Server auf der Seite des Spiels (core/preview_videos.gd, ui/loading_clip.gd):
##   godot --headless --path . res://tools/vorschau_test.tscn
## Prüft: Manifest-Prüfung (Signatur, Aufbau, Namen, Größen, Hashes), Download in den Cache über den echten
## HTTP-Dienst aus tools/server_update.sh (python3), Hash- und Größenfehler, geänderte Videos, Cache nach
## einem Neustart, kaputter Cache, Offline-Fallback, keine neuen Downloads während einer Runde, und der
## Ladescreen spielt das Video aus dem Cache bzw. sonst den Clip aus dem Spiel.
## Endet mit 0 (alles gut) oder 1.

const PreviewVideosScript := preload("res://core/preview_videos.gd")
const LoadingClip := preload("res://ui/loading_clip.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")

const CLIP_A := "res://assets/ladeclips/sumo_ring.ogv"
const CLIP_B := "res://assets/ladeclips/kartrennen.ogv"

var _failed := 0
var _checks := 0
var _key: CryptoKey
var _pem := ""
var _server_pid := -1
var _server := {} # Ausgabe des Dienstes (OS.execute_with_pipe), offen halten, solange er läuft
var _port := 0
var _serve_dir := ""
var _work := ""


func _ready() -> void:
	_key = Crypto.new().generate_rsa(2048)
	_pem = _key.save_to_string(true)
	_work = ProjectSettings.globalize_path("user://vorschau_test_%d/" % Time.get_ticks_usec())
	_serve_dir = _work + "dienst/"
	DirAccess.make_dir_recursive_absolute(_serve_dir)
	_test_real_key()
	_test_parse()
	if await _start_server():
		await _test_sync()
	else:
		_check(false, "HTTP-Dienst aus tools/server_update.sh startet nicht (python3?)")
	if _server_pid > 0:
		OS.kill(_server_pid)
	_remove_tree(_work)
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


# --- Manifest --------------------------------------------------------------------------

func _entry(video_name: String, bytes: PackedByteArray) -> Dictionary:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return { "name": video_name, "file": video_name + ".ogv", "size": bytes.size(), "sha256": hashing.finish().hex_encode() }


func _sign(data: String, key: CryptoKey = _key) -> String:
	var signature := Crypto.new().sign(HashingContext.HASH_SHA256, data.sha256_buffer(), key)
	return JSON.stringify({ "format": 1, "data": data, "signature": Marshalls.raw_to_base64(signature) })


func _manifest(videos: Array, extra: Dictionary = {}) -> String:
	var inner := { "format": 1, "game": "mongo-party", "kind": "vorschauvideos", "videos": videos }
	inner.merge(extra, true)
	return _sign(JSON.stringify(inner))


func _test_real_key() -> void:
	var key := CryptoKey.new()
	_check(key.load_from_string(PreviewVideosScript.PUBLIC_KEY, true) == OK, "Öffentlicher Schlüssel im Spiel unlesbar")
	var update := FileAccess.get_file_as_string("res://tools/server_update.sh")
	_check(update.contains(PreviewVideosScript.PUBLIC_KEY), "Schlüssel passt nicht zu tools/server_update.sh")


func _test_parse() -> void:
	var a := _entry("sumo_ring", PackedByteArray([1, 2, 3]))
	var b := _entry("flieger-flak", PackedByteArray([4, 5]))
	var good := PreviewVideosScript.parse_manifest(_manifest([a, b]), _pem)
	_check(good.ok and good.videos.size() == 2, "Gutes Manifest abgelehnt: " + str(good.error))
	if good.ok:
		_check(good.videos[1].minigame == "flieger" and good.videos[1].mutation == "flak", "Minispiel/Mutation falsch gelesen")
		_check(good.videos[0].size == 3 and good.videos[0].size is int, "Größe falsch gelesen")
	var other := Crypto.new().generate_rsa(2048)
	_check(PreviewVideosScript.parse_manifest(JSON.stringify({ "format": 1, "data": JSON.stringify({ "format": 1, "game": "mongo-party",
			"kind": "vorschauvideos", "videos": [a] }), "signature": "" }), _pem).error == "Signatur falsch", "Ohne Signatur angenommen")
	var foreign := _sign(JSON.stringify({ "format": 1, "game": "mongo-party", "kind": "vorschauvideos", "videos": [a] }), other)
	_check(PreviewVideosScript.parse_manifest(foreign, _pem).error == "Signatur falsch", "Fremder Schlüssel angenommen")
	_check(not PreviewVideosScript.parse_manifest(foreign, PreviewVideosScript.PUBLIC_KEY).ok, "Testschlüssel passt zum echten")
	# Nachträglich geändert (anderer Hash), Signatur bleibt die alte
	var outer: Dictionary = JSON.parse_string(_manifest([a]))
	outer.data = str(outer.data).replace(a.sha256, "0".repeat(64))
	_check(PreviewVideosScript.parse_manifest(JSON.stringify(outer), _pem).error == "Signatur falsch", "Geänderte Daten angenommen")
	var bad_cases := {
		"Name mit Pfad": [_with(a, "name", "../x")],
		"Name groß": [_with(_with(a, "name", "Sumo"), "file", "Sumo.ogv")],
		"Name leer": [_with(_with(a, "name", ""), "file", ".ogv")],
		"Datei anders als Name": [_with(a, "file", "anders.ogv")],
		"Datei mit Pfad": [_with(a, "file", "../sumo_ring.ogv")],
		"Größe 0": [_with(a, "size", 0)],
		"Größe krumm": [_with(a, "size", 1.5)],
		"Größe Text": [_with(a, "size", "3")],
		"zu groß": [_with(a, "size", PreviewVideosScript.MAX_VIDEO_BYTES + 1)],
		"Hash kurz": [_with(a, "sha256", "abc")],
		"Hash groß": [_with(a, "sha256", str(a.sha256).to_upper())],
		"doppelt": [a, a],
		"Eintrag kein Objekt": ["sumo_ring"],
	}
	for what: String in bad_cases:
		_check(not PreviewVideosScript.parse_manifest(_manifest(bad_cases[what]), _pem).ok, "Angenommen: " + what)
	_check(not PreviewVideosScript.parse_manifest(_manifest([a], { "kind": "spiel" }), _pem).ok, "Falsche Art angenommen")
	_check(not PreviewVideosScript.parse_manifest(_manifest([a], { "format": 2 }), _pem).ok, "Format 2 angenommen")
	_check(not PreviewVideosScript.parse_manifest(_manifest([a], { "format": "1" }), _pem).ok, "Format als Text angenommen")
	_check(not PreviewVideosScript.parse_manifest(_manifest([a], { "game": "anderes" }), _pem).ok, "Fremdes Spiel angenommen")
	_check(not PreviewVideosScript.parse_manifest(_manifest([a], { "videos": {} }), _pem).ok, "videos als Objekt angenommen")
	var many: Array = []
	for i in PreviewVideosScript.MAX_VIDEOS + 1:
		many.append(_entry("v%d" % i, PackedByteArray([i % 256])))
	_check(not PreviewVideosScript.parse_manifest(_manifest(many), _pem).ok, "Zu viele Videos angenommen")
	for junk in ["", "kaputt", "[]", "{}", "{\"data\": 1, \"signature\": \"\"}"]:
		_check(not PreviewVideosScript.parse_manifest(junk, _pem).ok, "Unsinn angenommen: " + junk)


func _with(entry: Dictionary, key: String, value: Variant) -> Dictionary:
	var copy := entry.duplicate()
	copy[key] = value
	return copy


# --- Download über den echten Dienst ---------------------------------------------------

func _start_server() -> bool:
	var source := FileAccess.get_file_as_string("res://tools/server_update.sh")
	var start := source.find("<<'VORSCHAU_SERVER'\n")
	var end := source.find("\nVORSCHAU_SERVER\n")
	if start < 0 or end < start:
		return false
	start = source.find("\n", start) + 1
	var script := _work + "vorschau_server.py"
	var file := FileAccess.open(script, FileAccess.WRITE)
	file.store_string(source.substr(start, end - start + 1))
	file.close()
	# Freier Port (Tests laufen parallel). Auf die eigene Meldung des Dienstes warten: Auf dem Port könnte
	# sonst ein fremder antworten. Nur wenn er inzwischen belegt ist, geht es mit einem neuen weiter.
	for attempt in 5:
		_port = _free_port()
		_server = OS.execute_with_pipe("python3", ["-I", script, "--dir", _serve_dir, "--port", str(_port)])
		if _server.is_empty():
			return false
		_server_pid = _server["pid"]
		if (_server["stdio"] as FileAccess).get_line().contains("auf TCP-Port %d" % _port):
			return true
		var error := ""
		while not (_server["stderr"] as FileAccess).eof_reached():
			error += (_server["stderr"] as FileAccess).get_line() + "\n"
		_server_pid = -1
		if not error.contains("Address already in use"):
			printerr(error)
			return false
		print("PORTFEHLER: %d war doch belegt, neuer Versuch" % _port)
	return false


func _free_port() -> int:
	var probe := TCPServer.new()
	for attempt in 50:
		var port := 20000 + randi() % 40000
		if probe.listen(port) == OK:
			probe.stop()
			return port
	return 0


func _serve(files: Dictionary, manifest: String) -> void:
	for file in DirAccess.get_files_at(_serve_dir):
		DirAccess.remove_absolute(_serve_dir + file)
	for file: String in files:
		var out := FileAccess.open(_serve_dir + file, FileAccess.WRITE)
		out.store_buffer(files[file])
		out.close()
	var out := FileAccess.open(_serve_dir + "vorschau.json", FileAccess.WRITE)
	out.store_string(manifest)
	out.close()


## Sync und warten; Ergebnis [ok, Meldung].
func _sync(previews: Node, port: int = _port) -> Array:
	# Schlüssel erzeugen und Dienst starten halten das Bild an, auf vollem Rechner über 10 s. Diese Zeit zählte sonst die Anfrage mit.
	await _frames(2)
	var result: Array = []
	var done := func(ok: bool, message: String) -> void: result.assign([ok, message])
	previews.finished.connect(done, CONNECT_ONE_SHOT)
	previews.sync("127.0.0.1", port)
	var waited := 0.0
	while result.is_empty() and waited < 30.0:
		await get_tree().create_timer(0.05).timeout
		waited += 0.05
	if result.is_empty():
		previews.finished.disconnect(done)
		return [false, "keine Antwort nach 30 s"]
	return result


func _test_sync() -> void:
	var previews: Node = get_node("/root/PreviewVideos")
	var old_dir: String = previews.cache_dir
	var old_key: String = previews.public_key_pem
	previews.cache_dir = _work + "cache/"
	previews.public_key_pem = _pem
	previews.auto_sync = false
	previews.load_cache()
	var clip_a := FileAccess.get_file_as_bytes(CLIP_A)
	var clip_b := FileAccess.get_file_as_bytes(CLIP_B)
	var sumo := MinigameRegistry.get_info("sumo_ring")
	var flieger := MinigameRegistry.get_info("flieger")
	var flak: MutationInfo = null
	for mutation in flieger.mutations:
		if mutation.id == "flak":
			flak = mutation
	_check(LoadingClip.clip_path(sumo, null) == CLIP_A, "Ohne Cache nicht der Clip aus dem Spiel")

	# 1. Gute Videos kommen an, falsche (Hash, Größe) nicht
	var wrong_hash := _entry("bodenlava", clip_b)
	wrong_hash.sha256 = _entry("x", clip_a).sha256
	var wrong_size := _entry("kartrennen", clip_b)
	wrong_size.size = clip_b.size() - 100
	_serve({ "sumo_ring.ogv": clip_a, "flieger-flak.ogv": clip_b, "bodenlava.ogv": clip_b, "kartrennen.ogv": clip_b },
			_manifest([_entry("sumo_ring", clip_a), _entry("flieger-flak", clip_b), wrong_hash, wrong_size]))
	var result := await _sync(previews)
	_check(not result[0] and str(result[1]).contains("2 von 4"), "Sync meldet Fehler nicht: " + str(result))
	_check(str(result[1]).contains("bodenlava: Hash stimmt nicht"), "Hash-Fehler nicht erkannt: " + str(result[1]))
	_check(str(result[1]).contains("kartrennen: zu groß"), "Größenfehler nicht erkannt: " + str(result[1]))
	var sumo_path: String = previews.path_for("sumo_ring")
	_check(sumo_path.begins_with(previews.cache_dir) and FileAccess.get_file_as_bytes(sumo_path) == clip_a, "Video nicht im Cache")
	_check(previews.path_for("flieger-flak") != "", "Video der Mutation nicht im Cache")
	_check(previews.path_for("bodenlava") == "" and previews.path_for("kartrennen") == "", "Falsches Video im Cache")
	var cached := DirAccess.get_files_at(previews.cache_dir)
	_check(not Array(cached).any(func(f: String) -> bool: return f.ends_with(".part") or f.begins_with("bodenlava") or f.begins_with("kartrennen")),
			"Reste falscher Downloads im Cache: " + str(cached))
	_check(FileAccess.file_exists(previews.cache_dir + "vorschau.json"), "Manifest nicht im Cache")

	# 2. Der Ladescreen nimmt das Video aus dem Cache und spielt es
	_check(LoadingClip.clip_path(sumo, null) == sumo_path, "Ladescreen nimmt nicht das Video vom Server")
	_check(LoadingClip.clip_path(flieger, flak) == previews.path_for("flieger-flak"), "Mutation nimmt nicht ihr Video vom Server")
	_check(LoadingClip.clip_path(MinigameRegistry.get_info("bodenlava"), null) == "res://assets/ladeclips/bodenlava.ogv",
			"Ohne gutes Video nicht der Clip aus dem Spiel")
	var box: HBoxContainer = LoadingClip.create(sumo, null)
	add_child(box)
	await _frames(5)
	_check(box.player != null and box.player.stream is VideoStreamTheora and box.player.is_playing(), "Video aus dem Cache spielt nicht")
	box.queue_free()
	await _frames(1)

	# 3. Neues Video unter gleichem Namen: neue Datei, alte weg, Rest bleibt
	_serve({ "sumo_ring.ogv": clip_b, "flieger-flak.ogv": clip_b }, _manifest([_entry("sumo_ring", clip_b), _entry("flieger-flak", clip_b)]))
	result = await _sync(previews)
	_check(result[0], "Zweiter Sync scheitert: " + str(result))
	var new_path: String = previews.path_for("sumo_ring")
	_check(new_path != sumo_path and FileAccess.get_file_as_bytes(new_path) == clip_b, "Geändertes Video nicht geladen")
	_check(not FileAccess.file_exists(sumo_path), "Alte Fassung liegt noch im Cache")
	_check(DirAccess.get_files_at(previews.cache_dir).size() == 3, "Cache nicht aufgeräumt: " + str(DirAccess.get_files_at(previews.cache_dir)))

	# 4. Nach einem Neustart ist der Cache sofort da
	previews.load_cache()
	_check(previews.path_for("sumo_ring") == new_path and previews.path_for("flieger-flak") != "", "Cache nach Neustart leer")

	# 5. Offline: nichts kaputt, Cache bleibt
	var closed_port := _free_port()
	var started := Time.get_ticks_msec()
	result = await _sync(previews, closed_port)
	_check(not result[0] and str(result[1]).contains("nicht erreichbar"), "Offline nicht erkannt: " + str(result))
	_check(Time.get_ticks_msec() - started < 15000, "Offline dauert zu lange")
	_check(previews.path_for("sumo_ring") == new_path, "Offline Cache verloren")

	# 6. Manifest mit fremder Signatur: abgelehnt, Cache bleibt
	_serve({ "sumo_ring.ogv": clip_a }, _sign(JSON.stringify({ "format": 1, "game": "mongo-party", "kind": "vorschauvideos",
			"videos": [_entry("sumo_ring", clip_a)] }), Crypto.new().generate_rsa(2048)))
	result = await _sync(previews)
	_check(not result[0] and str(result[1]).contains("Signatur falsch"), "Fremdes Manifest nicht abgelehnt: " + str(result))
	_check(previews.path_for("sumo_ring") == new_path and FileAccess.get_file_as_bytes(new_path) == clip_b, "Fremdes Manifest hat den Cache verändert")

	# 7. Während einer Runde beginnt kein Download
	_serve({ "sumo_ring.ogv": clip_a, "flieger-flak.ogv": clip_b }, _manifest([_entry("sumo_ring", clip_a), _entry("flieger-flak", clip_b)]))
	var old_phase: int = GameManager.phase
	GameManager.phase = GameManager.Phase.PLAYING
	result = []
	var done := func(ok: bool, message: String) -> void: result.assign([ok, message])
	previews.finished.connect(done, CONNECT_ONE_SHOT)
	previews.sync("127.0.0.1", _port)
	await get_tree().create_timer(1.5).timeout
	_check(result.is_empty() and previews.is_syncing() and previews.path_for("sumo_ring") == new_path, "Download während der Runde")
	GameManager.phase = old_phase
	var waited := 0.0
	while result.is_empty() and waited < 20.0:
		await get_tree().create_timer(0.05).timeout
		waited += 0.05
	_check(not result.is_empty() and result[0] and FileAccess.get_file_as_bytes(previews.path_for("sumo_ring")) == clip_a,
			"Download nach der Runde fehlt: " + str(result))

	# 8. Kaputter Cache (Manifest verändert): nichts davon wird benutzt, Ladescreen nimmt den Clip aus dem Spiel
	var file := FileAccess.open(previews.cache_dir + "vorschau.json", FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(_serve_dir + "vorschau.json").replace("sumo_ring", "sumo_rinh"))
	file.close()
	previews.load_cache()
	_check(previews.path_for("sumo_ring") == "" and previews.path_for("flieger-flak") == "", "Kaputter Cache benutzt")
	_check(LoadingClip.clip_path(sumo, null) == CLIP_A, "Kaputter Cache: nicht der Clip aus dem Spiel")

	# 9. Beitritt zu einem Server startet den Abgleich mit dessen Adresse und Port (als Client mit Bild)
	var old_mode: int = NetworkManager.mode
	var old_address: String = NetworkManager.server_address
	var old_port: int = NetworkManager.server_port
	NetworkManager.mode = NetworkManager.Mode.CLIENT
	NetworkManager.server_address = "127.0.0.1"
	NetworkManager.server_port = _port
	previews.auto_sync = true
	result.clear() # nicht neu zuweisen: done hält dieses Array
	previews.finished.connect(done, CONNECT_ONE_SHOT)
	NetworkManager.joined.emit()
	waited = 0.0
	while result.is_empty() and waited < 20.0:
		await get_tree().create_timer(0.05).timeout
		waited += 0.05
	_check(not result.is_empty() and result[0] and previews.path_for("sumo_ring") != "", "Beitritt lädt keine Videos: " + str(result))
	previews.auto_sync = false
	NetworkManager.mode = old_mode
	NetworkManager.server_address = old_address
	NetworkManager.server_port = old_port

	previews.cache_dir = old_dir
	previews.public_key_pem = old_key
	previews.load_cache()


func _remove_tree(path: String) -> void:
	for dir in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(dir))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
