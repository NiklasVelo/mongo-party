extends RefCounted
## Alle Helden von Mongo Fighters: Jede Datei minigames/mongo_fighters/heroes/<id>.tres wird
## automatisch gefunden (auch im exportierten Spiel, dort heißen sie .tres.remap).
## Reihenfolge: nach `order`, dann nach Kennung.
## Einbinden per: const HeroRegistry := preload("res://minigames/mongo_fighters/hero_registry.gd")

const FighterHero := preload("res://minigames/mongo_fighters/fighter_hero.gd")
const FOLDER := "res://minigames/mongo_fighters/heroes"

static var _all: Array = []
static var _by_id: Dictionary = {}


static func all() -> Array:
	_load_all()
	return _all


static func ids() -> Array[String]:
	var result: Array[String] = []
	for hero: FighterHero in all():
		result.append(hero.id)
	return result


static func get_hero(id: String) -> FighterHero:
	_load_all()
	return _by_id.get(id)


## Gibt es diesen Helden? (prüft Werte aus dem Netz)
static func has(id: Variant) -> bool:
	return id is String and get_hero(id) != null


static func _load_all() -> void:
	if not _all.is_empty():
		return
	for file in DirAccess.get_files_at(FOLDER):
		var path := FOLDER.path_join(file.trim_suffix(".remap"))
		if path.get_extension() != "tres" or _by_id.has(path.get_file().get_basename()):
			continue
		var hero := load(path) as FighterHero
		if hero == null:
			push_warning("Mongo Fighters: %s ist kein Held" % path)
			continue
		var problem := hero.problems()
		if problem != "" or hero.id != path.get_file().get_basename():
			push_warning("Mongo Fighters: Held %s wird übergangen: %s" % [path,
					problem if problem != "" else "id passt nicht zum Dateinamen"])
			continue
		_by_id[hero.id] = hero
		_all.append(hero)
	_all.sort_custom(func(a: FighterHero, b: FighterHero) -> bool:
		return a.id < b.id if a.order == b.order else a.order < b.order)
