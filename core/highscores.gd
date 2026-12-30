extends RefCounted
## Ewige Rekorde der Minispiele: vergleichen, im Speicher halten. Ohne Autoloads. Benutzt wird es
## nur auf dem Server: vom GameManager als Cache des Konto-Dienstes (der entscheidet endgültig, ohne Datei) und
## von core/server_records.gd als eigene Liste eines selbst betriebenen Servers (mit Datei). Die Clients bekommen
## das Ergebnis mit dem Rundenzustand.
##
## Aufbau (wie GET /v1/records, JSON): { "version": 1, "records": { SCHLÜSSEL: { "value", "name", "date" } },
##                 "boards": { SCHLÜSSEL: [ { "value", "name", "date" }, … ] },
##                 "labels": { SCHLÜSSEL: Variante als Servernachricht (Loc.msg) } }   nur in der eigenen Datei
## "boards" sind Bestenlisten (bester Eintrag zuerst, jeder Name nur einmal); ältere Dateien
## haben noch keine.
## SCHLÜSSEL ist die Minispiel-ID, bei getrennten Wertungen „ID/Variante“.
## Fehlt die Datei, ist sie kaputt oder nicht schreibbar, geht das Spiel trotzdem weiter: Die
## Rekorde leben dann nur, bis der Server endet.

## Zeiten und Punkte werden auf Hundertstel gerundet; was danach gleich ist, ist Gleichstand.
const STEP := 0.01
const MAX_NAME_LENGTH := 160 # acht Namen im Team
## So viele Plätze hat eine Bestenliste.
const BOARD_SIZE := 10

var path := ""
var _records: Dictionary = {}
var _boards: Dictionary = {}
var _labels: Dictionary = {}
## false: Die vorhandene Datei ist nicht lesbar, dann auch nicht überschreiben.
var _can_save := true


## file_path "": ohne Datei (Normalfall: Cache des Konto-Dienstes). Mit Pfad: eigene Liste und Tests.
func _init(file_path: String = "") -> void:
	path = file_path
	if path != "":
		_load()


## Mit Konten: Stand vom Dienst übernehmen (GET /v1/records, gleicher Aufbau wie die Datei).
func load_data(raw: Dictionary) -> void:
	if raw.get("records") is Dictionary:
		_records = normalize(raw["records"])
	if raw.get("boards") is Dictionary:
		_boards = normalize_boards(raw["boards"])


## Mit Konten: Was der Dienst endgültig entschieden hat, in den Cache.
func set_record(key: String, entry: Variant) -> void:
	var normalized := _normalize_entry(entry)
	if not normalized.is_empty():
		_records[key] = normalized


func set_board(key: String, entries: Variant) -> void:
	if entries is Array:
		_boards[key] = normalize_boards({key: entries})[key]


## Variante zum Anzeigen in der eigenen Liste; gespeichert wird sie mit dem nächsten Eintrag.
func set_label(key: String, label: Dictionary) -> void:
	if not label.is_empty():
		_labels[key] = label


## Alles, nach Schlüssel geordnet: { "board", "key", "label", "place", "value", "name", "date" }
func all_entries() -> Array:
	var keys := _records.keys()
	keys.append_array(_boards.keys().filter(func(key: String) -> bool: return not _records.has(key)))
	keys.sort()
	var result := []
	for key: String in keys:
		var about := { "key": key, "label": _labels.get(key, {}) }
		if _records.has(key):
			result.append(get_record(key).merged(about).merged({ "board": false, "place": 1 }))
		var board := get_board(key)
		for i in board.size():
			result.append((board[i] as Dictionary).merged(about).merged({ "board": true, "place": i + 1 }))
	return result


## Löscht den Rekord, mit Name stattdessen dessen Platz in der Bestenliste.
func remove(key: String, board_name := "") -> void:
	if board_name == "":
		_records.erase(key)
	elif _boards.has(key):
		_boards[key] = get_board(key).filter(func(entry: Dictionary) -> bool: return entry["name"] != board_name)
	_save()


func clear() -> void:
	_records.clear()
	_boards.clear()
	_labels.clear()
	_save()


static func make_key(minigame_id: String, variant: String) -> String:
	return minigame_id if variant == "" else "%s/%s" % [minigame_id, variant]


## { "value", "name", "date" } oder {} (noch kein Rekord).
func get_record(key: String) -> Dictionary:
	var entry: Dictionary = _records.get(key, {})
	return entry.duplicate()


## Trägt den Wert ein, wenn er besser als der Rekord ist. Liefert dann den neuen Eintrag samt
## "old" (vorheriger Eintrag oder {}), sonst {}.
func submit(key: String, value: float, player_name: String, fastest: bool, date: String) -> Dictionary:
	var old := get_record(key)
	if not is_valid(value) or not is_better(value, old, fastest):
		return {}
	var entry := { "value": snappedf(value, STEP), "name": player_name.left(MAX_NAME_LENGTH), "date": date }
	_records[key] = entry
	_save()
	var result := entry.duplicate()
	result["old"] = old
	return result


## Die Bestenliste: [{ "value", "name", "date" }], bester Eintrag zuerst.
func get_board(key: String) -> Array:
	return (_boards.get(key, []) as Array).duplicate(true)


## Trägt die Werte { "value", "name" } einer Runde in die Bestenliste ein; von jedem Namen bleibt
## nur der beste. Liefert die Liste, neue Einträge mit "new": true, oder [], wenn keiner dazukam.
func submit_board(key: String, entries: Array, fastest: bool, date: String) -> Array:
	var board := get_board(key)
	for entry: Dictionary in entries:
		if not is_valid(entry["value"]):
			continue
		var fresh := { "value": snappedf(entry["value"], STEP),
				"name": str(entry["name"]).left(MAX_NAME_LENGTH), "date": date, "new": true }
		var own := _find_name(board, fresh["name"])
		if own >= 0:
			if not is_better(fresh["value"], board[own], fastest):
				continue
			board.remove_at(own)
		# Gleichstand: Wer zuerst da war, bleibt vorn
		var place := 0
		while place < board.size() and not is_better(fresh["value"], board[place], fastest):
			place += 1
		board.insert(place, fresh)
	board = board.slice(0, BOARD_SIZE)
	if not board.any(func(entry: Dictionary) -> bool: return entry.has("new")):
		return []
	var stored := board.duplicate(true)
	for entry: Dictionary in stored:
		entry.erase("new")
	_boards[key] = stored
	_save()
	return board


static func _find_name(board: Array, player_name: String) -> int:
	for i in board.size():
		if str(board[i]["name"]).to_lower() == player_name.to_lower():
			return i
	return -1


static func is_valid(value: float) -> bool:
	return is_finite(value) and value >= STEP


## Besser als der alte Eintrag? Gleichstand ist nicht besser.
static func is_better(value: float, old: Dictionary, fastest: bool) -> bool:
	if old.is_empty():
		return true
	var gain := snappedf(value, STEP) - float(old["value"])
	if fastest:
		gain = -gain
	return gain > STEP / 2.0


## Der beste von mehreren Einträgen { "value", "name" } einer Runde oder {}. Gleich gute teilen
## sich den Platz („Anna & Ben“).
static func best_entry(entries: Array, fastest: bool) -> Dictionary:
	var best := {}
	for entry: Dictionary in entries:
		if not is_valid(entry["value"]):
			continue
		if is_better(entry["value"], best, fastest):
			best = { "value": snappedf(entry["value"], STEP), "name": entry["name"] }
		elif not is_better(best["value"], { "value": snappedf(entry["value"], STEP) }, fastest):
			var names: PackedStringArray = str(best["name"]).split(" & ")
			if not names.has(str(entry["name"])):
				best["name"] = "%s & %s" % [best["name"], entry["name"]]
	return best


# --- Anzeige ---------------------------------------------------------------------------

static func format_value(value: float, fastest: bool, unit: String) -> String:
	if not fastest:
		return ("%d %s" % [roundi(value), Loc.t(unit, "Einheit")]).strip_edges()
	var hundredths := roundi(value * 100.0)
	if hundredths < 6000:
		return "%d.%02d s" % [hundredths / 100, hundredths % 100]
	return "%d:%02d.%02d" % [hundredths / 6000, hundredths / 100 % 60, hundredths % 100]


## „2026-12-31“ -> „31.12.2026“ (Reihenfolge je Sprache)
static func format_date(date: String) -> String:
	var parts := date.split("-")
	return Loc.t("{day}.{month}.{year}").format({ "day": parts[2], "month": parts[1], "year": parts[0] }) if parts.size() == 3 else date


# --- Datei -------------------------------------------------------------------------------

## Nur brauchbare Einträge übernehmen.
static func normalize(raw: Dictionary) -> Dictionary:
	var result := {}
	for key: Variant in raw:
		var entry := _normalize_entry(raw[key])
		if key is String and not entry.is_empty():
			result[key] = entry
	return result


static func normalize_boards(raw: Dictionary) -> Dictionary:
	var result := {}
	for key: Variant in raw:
		if not (key is String and raw[key] is Array):
			continue
		var board := []
		for item: Variant in raw[key]:
			var entry := _normalize_entry(item)
			if not entry.is_empty() and _find_name(board, entry["name"]) < 0 and board.size() < BOARD_SIZE:
				board.append(entry)
		result[key] = board
	return result


static func _normalize_entry(entry: Variant) -> Dictionary:
	if not entry is Dictionary:
		return {}
	var value: Variant = entry.get("value")
	var player_name: Variant = entry.get("name")
	var date: Variant = entry.get("date")
	if not (value is float or value is int) or not is_valid(float(value)) or not player_name is String:
		return {}
	return { "value": float(value), "name": (player_name as String).left(MAX_NAME_LENGTH),
			"date": date if date is String else "" }


func _load() -> void:
	if not FileAccess.file_exists(path):
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_can_save = false
		push_warning("Rekorde nicht lesbar, sie gelten nur bis zum Ende des Servers: " + path)
		return
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	var parsed: Variant = null
	if json.parse(text) == OK:
		parsed = json.data
	if parsed is Dictionary and parsed.get("records") is Dictionary:
		_records = normalize(parsed["records"])
		if parsed.get("boards") is Dictionary:
			_boards = normalize_boards(parsed["boards"])
		if parsed.get("labels") is Dictionary:
			for key: Variant in parsed["labels"]:
				if key is String and parsed["labels"][key] is Dictionary:
					_labels[key] = _whole_numbers(parsed["labels"][key])
		return
	# Kaputte Datei zur Seite legen und frisch anfangen
	push_warning("Rekorde sind beschädigt und werden neu angelegt: " + path)
	if DirAccess.rename_absolute(path, path + ".kaputt") != OK:
		_can_save = false


## JSON kennt nur Kommazahlen; aus „4.0 Spieler“ wird wieder „4 Spieler“.
static func _whole_numbers(value: Variant) -> Variant:
	if value is float and is_finite(value) and value == roundf(value) and absf(value) < 1.0e9:
		return int(value)
	if value is Array:
		return value.map(_whole_numbers)
	if value is Dictionary:
		var result := {}
		for key: Variant in value:
			result[key] = _whole_numbers(value[key])
		return result
	return value


## Erst daneben schreiben, dann umbenennen: ein Absturz kann die Datei so nicht zerstören.
func _save() -> void:
	if not _can_save or path == "":
		return
	var temp := path + ".neu"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_warning("Rekorde können nicht gespeichert werden: " + path)
		return
	var ok := file.store_string(JSON.stringify({ "version": 1, "records": _records, "boards": _boards,
			"labels": _labels }, "\t"))
	file.flush()
	ok = ok and file.get_error() == OK
	file.close()
	if not ok or DirAccess.rename_absolute(temp, path) != OK:
		push_warning("Rekorde können nicht gespeichert werden: " + path)
