extends RefCounted
## Alle Kosmetiks: Jede Datei assets/kosmetik/<id>.json wird automatisch gefunden, auch im
## exportierten Spiel (die JSON-Dateien stehen im include_filter von export_presets.cfg).
## Einbinden per: const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")

const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const FOLDER := "res://assets/kosmetik"

static var _all: Array[Cosmetic] = []
static var _by_id: Dictionary = {}
static var _loaded := false


## Alle Kosmetiks: erst die freien, sonst nach Namen.
static func all() -> Array[Cosmetic]:
	_load_all()
	return _all


static func get_cosmetic(id: String) -> Cosmetic:
	_load_all()
	return _by_id.get(id)


## Prüft Werte aus dem Netzwerk oder vom Speicherstand: nur bekannte Kennungen am richtigen
## Platz bleiben übrig, alles andere fällt weg. Liefert { Platz: Kennung }.
static func sanitize(ids: Variant) -> Dictionary:
	var clean := {}
	if not ids is Dictionary or ids.size() > 8:
		return clean
	for slot: String in Cosmetic.SLOTS:
		var id: Variant = ids.get(slot)
		if not id is String or id.length() > Cosmetic.MAX_ID_LENGTH:
			continue
		var cosmetic := get_cosmetic(id)
		if cosmetic != null and cosmetic.slot == slot:
			clean[slot] = id
	return clean


static func _load_all() -> void:
	if _loaded:
		return
	_loaded = true
	for file in DirAccess.get_files_at(FOLDER):
		# Im exportierten Spiel können Dateien mit angehängtem .remap gelistet sein
		var json_name := file.trim_suffix(".remap")
		if json_name.get_extension() != "json":
			continue
		var id := json_name.get_basename()
		var json := JSON.new()
		var error := "kein gültiges JSON"
		var cosmetic := Cosmetic.new()
		if json.parse(FileAccess.get_file_as_string(FOLDER.path_join(json_name))) == OK:
			error = cosmetic.read(id, json.data)
		if error != "":
			push_warning("Kosmetik %s wird übergangen: %s" % [json_name, error])
			continue
		if _by_id.has(id):
			continue
		_by_id[id] = cosmetic
		_all.append(cosmetic)
	_all.sort_custom(func(a: Cosmetic, b: Cosmetic) -> bool:
		if (a.unlock_type == "start") != (b.unlock_type == "start"):
			return a.unlock_type == "start"
		return a.title.naturalnocasecmp_to(b.title) < 0)
