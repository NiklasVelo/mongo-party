extends RefCounted
## Alle Emotes: Jede Datei assets/emotes/<id>.json wird automatisch gefunden, auch im
## exportierten Spiel (die JSON-Dateien stehen im include_filter von export_presets.cfg).
## Einbinden per: const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")

const Emote := preload("res://core/emotes/emote.gd")
const FOLDER := "res://assets/emotes"

static var _all: Array[Emote] = []
## Emotes, die zu einem Kosmetikstück gehören (source "worn"): Kennung der Kosmetik -> Emote
static var _worn: Dictionary = {}
static var _by_id: Dictionary = {}
static var _loaded := false


## Alle Emotes, die man freischalten und aufs Rad legen kann, in der Reihenfolge des Auswahlrads. Emotes
## zu einem Kosmetikstück (source "worn") fehlen hier, siehe worn_emote().
static func all() -> Array[Emote]:
	_load_all()
	return _all


## Das Emote mit dieser Kennung oder null (auch für Unsinn aus dem Netzwerk).
static func get_emote(id: String) -> Emote:
	if id.length() > Emote.MAX_ID_LENGTH:
		return null
	_load_all()
	return _by_id.get(id)


## Das Emote, das zu einem der getragenen Stücke { Platz: Kennung } gehört, oder null.
static func worn_emote(cosmetics: Dictionary) -> Emote:
	_load_all()
	for id: Variant in cosmetics.values():
		if _worn.has(id):
			return _worn[id]
	return null


## Alle Emotes zu Kosmetikstücken.
static func all_worn() -> Array[Emote]:
	_load_all()
	var result: Array[Emote] = []
	result.assign(_worn.values())
	return result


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
		if _by_id.has(id):
			continue
		var json := JSON.new()
		var error := "kein gültiges JSON"
		var emote := Emote.new()
		if json.parse(FileAccess.get_file_as_string(FOLDER.path_join(json_name))) == OK:
			error = emote.read(id, json.data)
		if error != "":
			push_warning("Emote %s wird übergangen: %s" % [json_name, error])
			continue
		_by_id[id] = emote
		if emote.source == "worn":
			_worn[emote.unlock_cosmetic] = emote
		else:
			_all.append(emote)
	_all.sort_custom(func(a: Emote, b: Emote) -> bool:
		return a.order < b.order if a.order != b.order else a.title.naturalnocasecmp_to(b.title) < 0)
