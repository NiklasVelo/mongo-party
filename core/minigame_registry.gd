extends RefCounted
## Liste aller verfügbaren Minispiele.
## Neues Minispiel: seine info.tres in MINIGAMES eintragen – mehr nicht. Soll es anfangs aus sein,
## dort off_by_default setzen.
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
	"res://minigames/spelling_bee/info.tres",
	"res://minigames/klavier_hero/info.tres",
	"res://minigames/fast_typers/info.tres",
	"res://minigames/showdown/info.tres",
	"res://minigames/seifenkiste/info.tres",
	"res://minigames/lasertag/info.tres",
	"res://minigames/runner_sniper/info.tres",
	"res://minigames/tasten_duell/info.tres",
	"res://minigames/mongo_date/info.tres",
	"res://minigames/battle_royale/info.tres",
	"res://minigames/woolblock/info.tres",
	"res://minigames/pferderennen/info.tres",
	"res://minigames/tung_sahur/info.tres",
	"res://minigames/kaiju_alarm/info.tres",
	"res://minigames/mongo_panzer/info.tres",
	"res://minigames/ritterturnier/info.tres",
	"res://minigames/liga_der_mongos/info.tres",
	"res://minigames/mongo_fighters/info.tres",
	"res://minigames/kissenschlacht/info.tres",
	"res://minigames/rocket_mongos/info.tres",
	"res://minigames/flugabwehr/info.tres",
	"res://minigames/mongo_mechs/info.tres",
	"res://minigames/piratenschiffe/info.tres",
	"res://minigames/stichfest/info.tres",
	"res://minigames/uboot_flut/info.tres",
	"res://minigames/mongo_boerse/info.tres",
	"res://minigames/brueckenbauer/info.tres",
	"res://minigames/pointen_battle/info.tres",
	"res://minigames/mongo_imbiss/info.tres",
	"res://minigames/mongo_kueche/info.tres",
	"res://minigames/mongo_taktik/info.tres",
	"res://minigames/schleuder_mongos/info.tres",
	"res://minigames/chaos_minigolf/info.tres",
	"res://minigames/uboot_sonar/info.tres",
	"res://minigames/schwerkraft_billard/info.tres",
	"res://minigames/sand_run/info.tres",
	"res://minigames/dateinamen_raten/info.tres",
]

## Test-Minispiele: nur aktiv, wenn der Server mit --test-minigames (oder --minigame ID) läuft
## oder MINIGAMES leer ist.
const TEST_MINIGAMES: Array[String] = []

static var _cache: Dictionary = {}


static func get_info(id: String) -> MinigameInfo:
	_load_all()
	return _cache.get(id)


## Wählt zufällig ein passendes Minispiel für die Spielerzahl.
## played: alle in dieser Partie schon gespielten IDs (in Reihenfolge). Es kommen zuerst
## die Minispiele dran, die am seltensten gespielt wurden; erst wenn alle passenden einmal
## dran waren, wiederholt sich eines. Das zuletzt gespielte kommt nie direkt noch einmal,
## sofern es eine Alternative gibt.
## off: vom Spielleiter ausgeschaltete IDs, sie kommen nie dran. Passt dann keines zur
## Reine Team-Minispiele kommen nur dran, wenn sich die Spielerzahl gleichmäßig auf ihre Teams
## aufteilen lässt (MinigameInfo.is_team_blocked); bleibt sonst nichts übrig, gilt die Sperre nicht.
## Passt dann keines zur Spielerzahl, ist das Ergebnis null (der GameManager fragt vorher any_playable).
## solo_only (letzte Runde): nur solo spielbare Minispiele. Passt davon keines, gelten die normalen Regeln.
## team_sizes (Team-Modus der Partie, auch bei den anderen Funktionen): Mitgliederzahl je festem Team. Dann kommt nur dran,
## was damit geht (MinigameInfo.fits_teams), ohne Ersatzweg. Leer = keine festen Teams.
static func pick(player_count: int, played: Array[String], include_test: bool, off: Array = [], solo_only := false,
		team_sizes: Array[int] = []) -> MinigameInfo:
	_load_all()
	var candidates := _fitting(player_count, include_test, off, true, solo_only, team_sizes)
	if candidates.is_empty() and solo_only:
		candidates = _fitting(player_count, include_test, off, true, false, team_sizes)
	if candidates.is_empty():
		# Nur Team-Minispiele ohne passende Teams übrig: lieber eines davon (wird solo gespielt)
		# als gar keines.
		candidates = _fitting(player_count, include_test, off, false, false, team_sizes)
	if candidates.is_empty():
		return null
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


## Mehrere verschiedene Minispiele zur Auswahl (Abstimmung), nach denselben Regeln wie pick. Kann weniger als
## count liefern, wenn nicht genug passen. Reine Lückenfüller (Team-Minispiele ohne passende Teams) sind nie dabei,
## mit solo_only auch keine reinen Team-Minispiele.
static func pick_several(count: int, player_count: int, played: Array[String], include_test: bool, off: Array, solo_only := false,
		team_sizes: Array[int] = []) -> Array:
	_load_all()
	var taken := off.duplicate()
	var result: Array = []
	while result.size() < count:
		if _fitting(player_count, include_test, taken, true, solo_only, team_sizes).is_empty():
			break
		var info := pick(player_count, played, include_test, taken, solo_only, team_sizes)
		result.append(info.id)
		taken.append(info.id)
	return result


## Passt dieses Minispiel zur Spielerzahl (und zu den festen Teams), und ist es eingeschaltet?
static func fits(info: MinigameInfo, player_count: int, off: Array, team_sizes: Array[int] = []) -> bool:
	return player_count >= info.min_players and player_count <= info.max_players and not off.has(info.id) \
			and (not info.is_team_blocked(player_count) if team_sizes.is_empty() else info.fits_teams(team_sizes))


## Gibt es ein eingeschaltetes (mit solo_only: solo spielbares) Minispiel für so viele Spieler?
static func any_playable(player_count: int, include_test: bool, off: Array, solo_only := false,
		team_sizes: Array[int] = []) -> bool:
	return not _fitting(player_count, include_test, off, false, solo_only, team_sizes).is_empty()


## Alle Minispiele (ohne Test-Minispiele), z. B. für das Menü des Spielleiters.
static func all_infos() -> Array[MinigameInfo]:
	var result: Array[MinigameInfo] = []
	for path in MINIGAMES:
		result.append(load(path))
	return result


## Kennungen der Minispiele ohne Inhalte in dieser Serversprache; sie kommen nicht dran.
static func without_content(language: String) -> Array:
	return all_infos().filter(func(info: MinigameInfo) -> bool: return not info.has_content_in(language)) \
			.map(func(info: MinigameInfo) -> String: return info.id)


static func _paths(include_test: bool) -> Array[String]:
	var paths: Array[String] = MINIGAMES.duplicate()
	if include_test or paths.is_empty():
		paths.append_array(TEST_MINIGAMES)
	return paths


static func _fitting(player_count: int, include_test: bool, off: Array, skip_blocked := false,
		solo_only := false, team_sizes: Array[int] = []) -> Array[MinigameInfo]:
	var result: Array[MinigameInfo] = []
	for path in _paths(include_test):
		var info: MinigameInfo = load(path)
		if player_count >= info.min_players and player_count <= info.max_players and not off.has(info.id) \
				and not (skip_blocked and info.is_team_blocked(player_count)) \
				and (info.supports_solo or not solo_only) \
				and (team_sizes.is_empty() or info.fits_teams(team_sizes)):
			result.append(info)
	return result


static func _load_all() -> void:
	if not _cache.is_empty():
		return
	for path in MINIGAMES + TEST_MINIGAMES:
		var info: MinigameInfo = load(path)
		assert(info != null, "Minispiel-Info nicht gefunden: " + path)
		assert(not _cache.has(info.id), "Doppelte Minispiel-ID: " + info.id)
		_cache[info.id] = info
