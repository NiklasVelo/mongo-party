extends RefCounted
## Liste aller Champions. Ein neuer Champion: Datei in champions/ anlegen, hier eine Zeile ergänzen.

const Brocken := preload("res://minigames/liga_der_mongos/moba/champions/brocken.gd")
const Pflaster := preload("res://minigames/liga_der_mongos/moba/champions/pflaster.gd")
const Saebel := preload("res://minigames/liga_der_mongos/moba/champions/saebel.gd")
const Schleuder := preload("res://minigames/liga_der_mongos/moba/champions/schleuder.gd")
const Zunder := preload("res://minigames/liga_der_mongos/moba/champions/zunder.gd")

static var _cache: Dictionary = {}


## Alle Champions, in fester Reihenfolge (auf allen Rechnern gleich).
static func all() -> Array:
	_load()
	return _cache.values()


static func get_def(champion_id: String):
	_load()
	return _cache.get(champion_id)


static func _load() -> void:
	if not _cache.is_empty():
		return
	for def in [Brocken.make(), Saebel.make(), Zunder.make(), Schleuder.make(), Pflaster.make()]:
		_cache[def.id] = def
