class_name PreferredColor
extends RefCounted
## Wunschfarbe des Spielers (Spind, docs/plan-konten.md Etappe 7b). Gespeichert in
## user://settings.cfg; beim Beitreten fragt die Lobby sie beim Server an (wenn frei).

const PATH := "user://settings.cfg"
const PlayerColors := preload("res://core/player_colors.gd")


static func saved() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return -1
	var value: Variant = cfg.get_value("player", "color", -1)
	return int(value) if (value is int or value is float) and int(value) >= 0 \
			and int(value) < PlayerColors.COLORS.size() else -1


static func save(index: int) -> void:
	var cfg := ConfigFile.new()
	cfg.load(PATH) # andere Abschnitte behalten
	cfg.set_value("player", "color", index)
	cfg.save(PATH)


## Farbe, die man gerade hat (in der Lobby die vom Server, sonst die gespeicherte).
static func current() -> int:
	if NetworkManager.has_joined():
		return int(NetworkManager.get_player(NetworkManager.local_id()).get("color", 0))
	return maxi(saved(), 0)


## In der Lobby: gespeicherte Wunschfarbe anfragen, falls sie frei ist.
static func request_on_join() -> void:
	var wish := saved()
	if wish < 0 or not NetworkManager.has_joined():
		return
	if current() != wish and not NetworkManager.is_color_taken(wish, NetworkManager.local_id()):
		NetworkManager.request_set_color(wish)
