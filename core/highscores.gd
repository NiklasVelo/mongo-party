extends RefCounted
## Ewige Rekorde der Minispiele: laden, vergleichen, speichern. Ohne Autoloads. Benutzt wird es
## nur vom GameManager auf dem Server, die Clients bekommen das Ergebnis mit dem Rundenzustand.
##
## Datei (JSON): { "version": 1, "records": { SCHLÜSSEL: { "value", "name", "date" } } }
## SCHLÜSSEL ist die Minispiel-ID, bei getrennten Wertungen „ID/Variante“.
## Fehlt die Datei, ist sie kaputt oder nicht schreibbar, geht das Spiel trotzdem weiter: Die
## Rekorde leben dann nur, bis der Server endet.

## Im Datenordner des Servers, nicht im Spielordner: übersteht Neustart und Update.
const PATH := "user://rekorde.json"
## Zeiten und Punkte werden auf Hundertstel gerundet; was danach gleich ist, ist Gleichstand.
const STEP := 0.01
const MAX_NAME_LENGTH := 160 # acht Namen im Team

var path := PATH
var _records: Dictionary = {}
## false: Die vorhandene Datei ist nicht lesbar, dann auch nicht überschreiben.
var _can_save := true


func _init(file_path: String = PATH) -> void:
	path = file_path
	_load()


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
		return ("%d %s" % [roundi(value), unit]).strip_edges()
	var hundredths := roundi(value * 100.0)
	if hundredths < 6000:
		return "%d.%02d s" % [hundredths / 100, hundredths % 100]
	return "%d:%02d.%02d" % [hundredths / 6000, hundredths / 100 % 60, hundredths % 100]


## „2026-12-31“ -> „31.12.2026“
static func format_date(date: String) -> String:
	var parts := date.split("-")
	return "%s.%s.%s" % [parts[2], parts[1], parts[0]] if parts.size() == 3 else date


# --- Datei -------------------------------------------------------------------------------

## Nur brauchbare Einträge übernehmen.
static func normalize(raw: Dictionary) -> Dictionary:
	var result := {}
	for key: Variant in raw:
		var entry: Variant = raw[key]
		if not (key is String and entry is Dictionary):
			continue
		var value: Variant = entry.get("value")
		var player_name: Variant = entry.get("name")
		var date: Variant = entry.get("date")
		if not (value is float or value is int) or not is_valid(float(value)) or not player_name is String:
			continue
		result[key] = { "value": float(value), "name": (player_name as String).left(MAX_NAME_LENGTH),
				"date": date if date is String else "" }
	return result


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
		return
	# Kaputte Datei zur Seite legen und frisch anfangen
	push_warning("Rekorde sind beschädigt und werden neu angelegt: " + path)
	if DirAccess.rename_absolute(path, path + ".kaputt") != OK:
		_can_save = false


## Erst daneben schreiben, dann umbenennen: ein Absturz kann die Datei so nicht zerstören.
func _save() -> void:
	if not _can_save:
		return
	var temp := path + ".neu"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_warning("Rekorde können nicht gespeichert werden: " + path)
		return
	var ok := file.store_string(JSON.stringify({ "version": 1, "records": _records }, "\t"))
	file.flush()
	ok = ok and file.get_error() == OK
	file.close()
	if not ok or DirAccess.rename_absolute(temp, path) != OK:
		push_warning("Rekorde können nicht gespeichert werden: " + path)
