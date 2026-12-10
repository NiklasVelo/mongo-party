extends RefCounted
## Liste aller verfügbaren Minispiele.
## Neues Minispiel: seine info.tres in MINIGAMES eintragen – mehr nicht.
## Einbinden per: const MinigameRegistry := preload("res://core/minigame_registry.gd")

const MINIGAMES: Array[String] = [
	"res://minigames/plattform_fallen/info.tres",
	"res://minigames/wissensabfrage/info.tres",
	"res://minigames/lampenfieber/info.tres",
	"res://minigames/scharfschuetzen/info.tres",
	"res://minigames/jump_and_run/info.tres",
	"res://minigames/flieger/info.tres",
	"res://minigames/sumo_ring/info.tres",
	"res://minigames/verstecken/info.tres",
	"res://minigames/malerei/info.tres",
	"res://minigames/kartrennen/info.tres",
	"res://minigames/bodenlava/info.tres",
	"res://minigames/hot_potato/info.tres",
	"res://minigames/kritzel_raten/info.tres",
	"res://minigames/klavier_hero/info.tres",
	"res://minigames/showdown/info.tres",
	"res://minigames/seifenkiste/info.tres",
	"res://minigames/lasertag/info.tres",
	"res://minigames/runner_sniper/info.tres",
	"res://minigames/tasten_duell/info.tres",
]

## Test-Minispiele: nur aktiv, wenn der Server mit --test-minigames (oder --minigame ID) läuft
## oder MINIGAMES leer ist.
const TEST_MINIGAMES: Array[String] = [
	# Nur per --minigame battle_royale, bis es für alle freigegeben ist (dann nach MINIGAMES)
	"res://minigames/battle_royale/info.tres",
]

static var _cache: Dictionary = {}


static func get_info(id: String) -> MinigameInfo:
	_load_all()
	return _cache.get(id)


## Wählt zufällig ein passendes Minispiel für die Spielerzahl.
## played: alle in dieser Partie schon gespielten IDs (in Reihenfolge). Es kommen zuerst
## die Minispiele dran, die am seltensten gespielt wurden; erst wenn alle passenden einmal
## dran waren, wiederholt sich eines. Das zuletzt gespielte kommt nie direkt noch einmal,
## sofern es eine Alternative gibt.
static func pick(player_count: int, played: Array[String], include_test: bool) -> MinigameInfo:
	_load_all()
	var paths: Array[String] = MINIGAMES.duplicate()
	if include_test or paths.is_empty():
		paths.append_array(TEST_MINIGAMES)
	var candidates: Array[MinigameInfo] = []
	for path in paths:
		var info: MinigameInfo = load(path)
		if player_count >= info.min_players and player_count <= info.max_players:
			candidates.append(info)
	if candidates.is_empty():
		# Notfall: irgendein Minispiel nehmen, statt die Partie abzubrechen.
		for path in paths:
			candidates.append(load(path))
	if candidates.size() > 1 and not played.is_empty():
		for info in candidates.duplicate():
			if info.id == played.back():
				candidates.erase(info)
	# Nur die am seltensten gespielten behalten
	var fewest := INF
	for info in candidates:
		fewest = minf(fewest, played.count(info.id))
	candidates = candidates.filter(func(info: MinigameInfo) -> bool: return played.count(info.id) == fewest)
	return candidates.pick_random()


static func _load_all() -> void:
	if not _cache.is_empty():
		return
	for path in MINIGAMES + TEST_MINIGAMES:
		var info: MinigameInfo = load(path)
		assert(info != null, "Minispiel-Info nicht gefunden: " + path)
		assert(not _cache.has(info.id), "Doppelte Minispiel-ID: " + info.id)
		_cache[info.id] = info
