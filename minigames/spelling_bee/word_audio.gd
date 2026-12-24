extends RefCounted
## Sprachausgabe von „Spelling Bee“: Die Wörter werden nicht angezeigt, sondern vorgelesen.
## Alle Wörter stecken als Ogg-Vorbis-Clips in EINER Datei (assets/woerter/spelling_bee.bin,
## erzeugt von tools/spelling_bee_sprache.py mit einer künstlichen Stimme). So klingt es auf
## jedem Rechner gleich und braucht keine Systemstimme.
##
## Aufbau der Datei: Deflate-gepackt (zlib-Format; die Clips teilen sich fast denselben Vorbis-Kopf).
## Entpackt (alles little endian): "SBW1", Anzahl u32, je Wort { Namenslänge u16, Name (UTF-8),
## Größe u32 }, danach die Clips in derselben Reihenfolge.
## Andere Serversprachen haben ihre eigene Datei (locale/<Kennung>/content/spelling_bee.bin), use() wählt sie aus.
## Ohne Autoloads, damit tools/spelling_bee_test.gd es prüfen kann.

const PATH := "res://assets/woerter/spelling_bee.bin"
const MAGIC := "SBW1"
## Pause nach dem Vorlesen, bevor die Tippzeit läuft (Sekunden).
const PAUSE := 0.4
## So lange wird ein Wort ohne Clip angenommen (Sekunden), falls die Datei fehlt.
const FALLBACK_LENGTH := 1.2

static var _path := PATH
static var _data := PackedByteArray()
## Wort -> [Beginn, Größe] in _data
static var _index: Dictionary = {}
static var _loaded := false
static var _streams: Dictionary = {}


## Ab jetzt die Aufnahmen aus dieser Datei. Entladen wird nur, wenn es eine andere ist.
static func use(path: String) -> void:
	if path == _path:
		return
	_path = path
	_loaded = false
	_data = PackedByteArray()
	_index = {}
	_streams = {}


## Gibt es überhaupt eine Sprachausgabe (Datei vorhanden und lesbar)?
static func available() -> bool:
	_load()
	return not _index.is_empty()


## Gibt es einen Clip für dieses Wort?
static func has(word: String) -> bool:
	_load()
	return _index.has(word)


## Dauer des Vorlesens in Sekunden (ohne Pause). Server und Clients rechnen mit demselben Wert.
static func length(word: String) -> float:
	var stream := stream_for(word)
	return stream.get_length() if stream != null else FALLBACK_LENGTH


## Zeit von Beginn des Vorlesens, bis getippt werden darf.
static func speak_time(word: String) -> float:
	return length(word) + PAUSE


static func stream_for(word: String) -> AudioStreamOggVorbis:
	_load()
	if _streams.has(word):
		return _streams[word]
	if not _index.has(word):
		return null
	var entry: Array = _index[word]
	var stream := AudioStreamOggVorbis.load_from_buffer(_data.slice(entry[0], entry[0] + entry[1]))
	_streams[word] = stream
	if _streams.size() > 40: # nur die letzten behalten
		_streams.erase(_streams.keys()[0])
	return stream


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var file := FileAccess.open(_path, FileAccess.READ)
	if file == null:
		push_warning("Spelling Bee: Sprachausgabe fehlt: " + _path)
		return
	_data = file.get_buffer(file.get_length()).decompress_dynamic(-1, FileAccess.COMPRESSION_DEFLATE)
	_index = parse(_data)


## Liest das Inhaltsverzeichnis: Wort -> [Beginn, Größe]. Leer, wenn die Datei kaputt ist.
static func parse(data: PackedByteArray) -> Dictionary:
	var result := {}
	if data.size() < 8 or data.slice(0, 4).get_string_from_ascii() != MAGIC:
		return result
	var count := data.decode_u32(4)
	var pos := 8
	var entries: Array = []
	for i in count:
		if pos + 2 > data.size():
			return {}
		var name_len := data.decode_u16(pos)
		if pos + 6 + name_len > data.size():
			return {}
		var name := data.slice(pos + 2, pos + 2 + name_len).get_string_from_utf8()
		entries.append([name, data.decode_u32(pos + 2 + name_len)])
		pos += 6 + name_len
	for entry: Array in entries:
		if pos + entry[1] > data.size():
			return {}
		result[entry[0]] = [pos, entry[1]]
		pos += entry[1]
	return result
