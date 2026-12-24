extends Node
## Vorschauvideos vom Server (Autoload "PreviewVideos", docs/framework.md, „Vorschauvideos vom Server“).
##
## Die Vorschauvideos im Ladescreen stecken nicht im Release, sondern liegen auf dem Spielserver. Der
## liefert sie per HTTP auf derselben Portnummer wie das Spiel aus (Spiel: UDP, Videos: TCP), mit einem
## von Josh signierten Manifest (Name, Datei, Größe, SHA-256). Sobald man einem Server beitritt, holt
## dieser Knoten im Hintergrund, was im Cache (user://vorschau/) fehlt oder sich geändert hat, prüft
## Signatur, Größe und Hash und legt die Datei erst danach in den Cache. ui/loading_clip.gd fragt mit
## path_for() nach; ohne Video im Cache (offline, Server ohne Videos, Download läuft noch) zeigt der
## Ladescreen wie bisher den Clip aus dem Spiel oder das Menübild.
##
## Nichts davon blockiert: HTTPRequest läuft in eigenen Threads, Hashes werden stückweise über mehrere
## Bilder gerechnet, und während einer laufenden Runde wird kein neuer Download begonnen.

signal finished(ok: bool, message: String)
## Ein Video ist fertig geprüft im Cache angekommen.
signal video_ready(video_name: String)

const MANIFEST_FILE := "vorschau.json"
const URL_DIR := "/vorschau/"
## Größte erlaubte Manifest- und Videodatei, höchstens so viele Videos.
const MAX_MANIFEST_BYTES := 256 * 1024
const MAX_VIDEO_BYTES := 64 * 1024 * 1024
const MAX_VIDEOS := 400
const MANIFEST_TIMEOUT_SEC := 10.0
## Mindestens so schnell muss ein Video kommen (Bytes/s), sonst wird abgebrochen.
const MIN_SPEED := 50 * 1024
const HASH_CHUNK := 1024 * 1024
const NAME_REGEX := "^[a-z0-9_]{1,48}(-[a-z0-9_]{1,48})?$"

## Öffentlicher Schlüssel aus tools/release.sh --public-key (derselbe wie in tools/server_update.sh;
## tools/vorschau_test.gd prüft, dass beide gleich sind).
const PUBLIC_KEY := """-----BEGIN PUBLIC KEY-----
MIIBojANBgkqhkiG9w0BAQEFAAOCAY8AMIIBigKCAYEA4yZKozjP0irTYF76sB8+
P+PH6O59DJI0GV02xgEcPkW6JxGH+MSsShBugGmITkurB8Fr+GxsvipYlWpQIIkx
Z26zj1k2k0BK+O7bKj9vX2RIkOTFXW0U/CqqD9SA9Ick6b6nnXEzhnnIS/0I3tdz
Z87awShxxtXWywMIhwbxOhlj4Kib6REutucnSf2wQV4rrAlQDynnfak9m2RohlBn
1SSY87ep073PfDUsVfwxEwmnkQROVJz5yRg/pwlrw7sU0s1P1GrgQL1qNbEQNVlg
92lzz597reAaTxCo0DLLxah7Ndc00sK+IPknjtoNsWN6zo/gRDsI7HRGPJRIgw+L
9gSY9+58z+LIh3SiDPlHqZKgtyVhAdsahex4+Cfng8DeXioq0Mib25oR+6LPNUtD
8YWkbW/G+IfBkQYfcSsSoyIHtngBpsPdTI2PkLFcQuOomaH2c2iZDEqqG1Q4O7pe
63lLoLoo93cJFYH6GK2dzq/PMFNFV4PW86j+81AZlzBbAgMBAAE=
-----END PUBLIC KEY-----"""

## Für Tests umstellbar.
var cache_dir := "user://vorschau/"
var public_key_pem := PUBLIC_KEY
## Von selbst beim Beitritt zu einem Server laden (aus in Tests und auf Servern ohne Bild).
var auto_sync := true

## Name ("sumo_ring", "flieger-flak") -> Pfad der geprüften Datei im Cache.
var _available: Dictionary = {}
var _syncing := false
var _last_host := ""


func _ready() -> void:
	auto_sync = DisplayServer.get_name() != "headless"
	load_cache()
	var network := get_node_or_null("/root/NetworkManager")
	if network:
		network.joined.connect(_on_joined)


func _on_joined() -> void:
	var network := get_node("/root/NetworkManager")
	if auto_sync and network.mode == network.Mode.CLIENT:
		# Private Runden haben eigene Ports; die Videos gibt es auf demselben Rechner nur beim öffentlichen Server
		sync(network.server_address, network.DEFAULT_PORT if network.round_code != "" else network.server_port)


## Pfad des Videos im Cache ("" = keins da). video_name: Minispiel-ID oder „ID-Mutation“.
func path_for(video_name: String) -> String:
	return _available.get(video_name, "")


func is_syncing() -> bool:
	return _syncing


## Liest das zuletzt geprüfte Manifest aus dem Cache und nimmt die Videos, die vollständig da sind.
func load_cache() -> void:
	_available.clear()
	var text := FileAccess.get_file_as_string(cache_dir + MANIFEST_FILE)
	if text == "":
		return
	var manifest := parse_manifest(text, public_key_pem)
	if not manifest.ok:
		return
	for video: Dictionary in manifest.videos:
		var path := cache_path(video)
		if FileAccess.file_exists(path) and _file_size(path) == video.size:
			_available[video.name] = path


## Holt Manifest und fehlende Videos vom Server host:port (TCP, HTTP). Endet mit finished.
func sync(host: String, port: int) -> void:
	if _syncing or host == "" or port <= 0:
		return
	_syncing = true
	_last_host = host
	var result := await _sync(host, port)
	_syncing = false
	if not result.ok:
		print("Vorschauvideos: ", result.message)
	finished.emit(result.ok, result.message)


func _sync(host: String, port: int) -> Dictionary:
	var base := "http://%s:%d%s" % ["[%s]" % host if host.contains(":") else host, port, URL_DIR]
	var answer := await _fetch(base + MANIFEST_FILE, "", MAX_MANIFEST_BYTES, MANIFEST_TIMEOUT_SEC)
	if answer.error != "":
		return { "ok": false, "message": "Server liefert keine Videos (%s)" % answer.error }
	var text: String = answer.body.get_string_from_utf8()
	var manifest := parse_manifest(text, public_key_pem)
	if not manifest.ok:
		return { "ok": false, "message": "Manifest abgelehnt: " + manifest.error }
	DirAccess.make_dir_recursive_absolute(cache_dir)
	var failed: Array[String] = []
	for video: Dictionary in manifest.videos:
		var path := cache_path(video)
		if FileAccess.file_exists(path) and _file_size(path) == video.size:
			_available[video.name] = path
			continue
		# Während einer Runde keinen neuen Download beginnen (Bandbreite gehört dem Spiel)
		while _in_round():
			await get_tree().create_timer(1.0).timeout
		var error := await _download(base + video.file, video)
		if error != "":
			failed.append("%s: %s" % [video.name, error])
	# Erst jetzt gilt das neue Manifest; alte Dateien, die es nicht mehr nennt, kommen weg
	var file := FileAccess.open(cache_dir + MANIFEST_FILE, FileAccess.WRITE)
	if file:
		file.store_string(text)
		file.close()
	_available.clear()
	load_cache()
	_clean_cache(manifest.videos)
	if not failed.is_empty():
		return { "ok": false, "message": "%d von %d Videos nicht geladen (%s)" % [failed.size(), manifest.videos.size(), "; ".join(failed)] }
	return { "ok": true, "message": "%d Videos aktuell" % manifest.videos.size() }


## Lädt ein Video nach <Datei>.part, prüft Größe und SHA-256 und benennt es erst dann um. "" = gut.
func _download(url: String, video: Dictionary) -> String:
	var path := cache_path(video)
	var part := path + ".part"
	DirAccess.remove_absolute(part)
	var answer := await _fetch(url, part, video.size, maxf(60.0, float(video.size) / MIN_SPEED))
	if answer.error != "":
		DirAccess.remove_absolute(part)
		return answer.error
	if _file_size(part) != video.size:
		DirAccess.remove_absolute(part)
		return "falsche Größe"
	var sha := await _sha256_of(part)
	if sha != video.sha256:
		DirAccess.remove_absolute(part)
		return "Hash stimmt nicht"
	if DirAccess.rename_absolute(part, path) != OK:
		DirAccess.remove_absolute(part)
		return "Cache nicht beschreibbar"
	_available[video.name] = path
	video_ready.emit(video.name)
	return ""


## Eine Datei per HTTP GET holen: in den Speicher (target "") oder in eine Datei.
## Ergebnis { "error": "" oder Grund, "body": PackedByteArray }.
func _fetch(url: String, target: String, max_bytes: int, timeout: float) -> Dictionary:
	var request := HTTPRequest.new()
	request.use_threads = true
	request.timeout = timeout
	request.body_size_limit = max_bytes
	request.download_file = target
	request.accept_gzip = false
	add_child(request)
	var error := request.request(url)
	if error != OK:
		request.queue_free()
		return { "error": "Anfrage nicht möglich (%d)" % error, "body": PackedByteArray() }
	var response: Array = await request.request_completed
	request.queue_free()
	var result: int = response[0]
	var code: int = response[1]
	if result != HTTPRequest.RESULT_SUCCESS:
		return { "error": _result_text(result), "body": PackedByteArray() }
	if code != 200:
		return { "error": "HTTP %d" % code, "body": PackedByteArray() }
	return { "error": "", "body": response[3] }


static func _result_text(result: int) -> String:
	match result:
		HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CANT_RESOLVE, HTTPRequest.RESULT_CONNECTION_ERROR:
			return "nicht erreichbar"
		HTTPRequest.RESULT_TIMEOUT:
			return "Zeitüberschreitung"
		HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
			return "zu groß"
		HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN, HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR:
			return "Cache nicht beschreibbar"
	return "Fehler %d" % result


## SHA-256 einer Datei als Hex, stückweise (1 MB je Bild), damit nichts ruckelt.
func _sha256_of(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	while file.get_position() < file.get_length():
		hashing.update(file.get_buffer(HASH_CHUNK))
		await get_tree().process_frame
	file.close()
	return hashing.finish().hex_encode()


## Löscht im Cache alles, was das Manifest nicht (mehr) nennt, auch halbe Downloads.
func _clean_cache(videos: Array) -> void:
	var keep: Array[String] = [MANIFEST_FILE]
	for video: Dictionary in videos:
		keep.append(cache_path(video).get_file())
	for file in DirAccess.get_files_at(cache_dir):
		if not keep.has(file):
			DirAccess.remove_absolute(cache_dir + file) # Unter Windows scheitert das, solange es läuft: egal


func _in_round() -> bool:
	var manager := get_node_or_null("/root/GameManager")
	return manager != null and manager.phase == manager.Phase.PLAYING


## Dateiname im Cache: mit Anfang des Hashs, damit eine neue Fassung nie eine Datei überschreibt, die
## der Ladescreen vielleicht gerade abspielt.
func cache_path(video: Dictionary) -> String:
	return "%s%s.%s.ogv" % [cache_dir, video.name, str(video.sha256).left(16)]


static func _file_size(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	return file.get_length() if file else -1


## Prüft ein Manifest: { "ok", "error", "videos": [{ name, file, size, sha256, minigame, mutation }] }.
## Aufbau (tools/vorschau_veroeffentlichen.sh): { "format": 1, "data": "<JSON>", "signature": "<Base64>" },
## signiert ist genau der Text in data (RSA, SHA-256, Schlüssel aus tools/release.sh).
static func parse_manifest(text: String, key_pem: String) -> Dictionary:
	var fail := func(error: String) -> Dictionary: return { "ok": false, "error": error, "videos": [] }
	if text.length() > MAX_MANIFEST_BYTES:
		return fail.call("zu groß")
	var outer: Variant = _json(text)
	if not (outer is Dictionary) or not (outer.get("data") is String) or not (outer.get("signature") is String):
		return fail.call("kein Manifest")
	var data: String = outer.data
	var key := CryptoKey.new()
	if key.load_from_string(key_pem, true) != OK:
		return fail.call("Schlüssel unlesbar")
	var signature := Marshalls.base64_to_raw(outer.signature)
	if signature.is_empty() or not Crypto.new().verify(HashingContext.HASH_SHA256, data.sha256_buffer(), signature, key):
		return fail.call("Signatur falsch")
	var inner: Variant = _json(data)
	if not (inner is Dictionary) or not _same(inner.get("game"), "mongo-party") or not _same(inner.get("kind"), "vorschauvideos") \
			or not _same(inner.get("format"), 1.0) or not (inner.get("videos") is Array):
		return fail.call("falsches Format")
	if inner.videos.size() > MAX_VIDEOS:
		return fail.call("zu viele Videos")
	var name_check := RegEx.create_from_string(NAME_REGEX)
	var hash_check := RegEx.create_from_string("^[0-9a-f]{64}$")
	var videos: Array[Dictionary] = []
	var seen: Dictionary = {}
	for entry: Variant in inner.videos:
		if not (entry is Dictionary):
			return fail.call("Eintrag unlesbar")
		var video_name: Variant = entry.get("name")
		var size: Variant = entry.get("size")
		var sha: Variant = entry.get("sha256")
		if not (video_name is String) or name_check.search(video_name) == null or seen.has(video_name):
			return fail.call("Name ungültig: %s" % str(video_name))
		if not _same(entry.get("file"), video_name + ".ogv"):
			return fail.call("Datei passt nicht zu %s" % video_name)
		if not (size is float) or size != floorf(size) or size < 1.0 or size > MAX_VIDEO_BYTES:
			return fail.call("Größe ungültig bei %s" % video_name)
		if not (sha is String) or hash_check.search(sha) == null:
			return fail.call("Hash ungültig bei %s" % video_name)
		seen[video_name] = true
		videos.append({ "name": video_name, "file": entry.file, "size": int(size), "sha256": sha,
				"minigame": video_name.get_slice("-", 0), "mutation": video_name.get_slice("-", 1) if video_name.contains("-") else "" })
	return { "ok": true, "error": "", "videos": videos }


## Gleich und vom selben Typ (JSON kann an jeder Stelle etwas anderes liefern).
static func _same(value: Variant, expected: Variant) -> bool:
	return typeof(value) == typeof(expected) and value == expected


## JSON lesen, ohne bei Unsinn Fehler ins Log zu schreiben (null = unlesbar).
static func _json(text: String) -> Variant:
	var json := JSON.new()
	return json.data if json.parse(text) == OK else null
