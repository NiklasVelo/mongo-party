extends SceneTree
## Test: reine Team-Minispiele kommen nur dran, wenn sich die Spielerzahl gleichmäßig auf ihre Teams
## aufteilen lässt (MinigameInfo.is_team_blocked, MinigameRegistry.pick). Ohne Autoloads:
##   godot --headless --path . --script tools/team_auswahl_test.gd
## Endet mit 0 (alles gut) oder 1.

const MinigameRegistry := preload("res://core/minigame_registry.gd")

var _failed := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		print("FEHLER: ", what)


func _init() -> void:
	var none: Array[String] = []
	var team_only := 0
	for info in MinigameRegistry.all_infos():
		if info.supports_solo or not info.supports_teams:
			_check(not info.is_team_blocked(7), info.id + ": solo spielbar, nie gesperrt")
			continue
		team_only += 1
		for count in range(info.min_players, info.max_players + 1):
			var fits := not info.team_counts_for(count).is_empty()
			_check(info.is_team_blocked(count) == not fits, "%s mit %d Spielern: Sperre passt nicht zu den Teams" % [info.id, count])
	_check(team_only > 0, "kein reines Team-Minispiel gefunden")

	# Auswahl: gesperrte Minispiele kommen nie dran, solange es Alternativen gibt
	for count in range(1, 13):
		for i in 60:
			var info := MinigameRegistry.pick(count, none, false, [])
			if info == null:
				_check(false, "%d Spieler: nichts gewählt" % count)
				break
			_check(not info.is_team_blocked(count), "%d Spieler: %s gewählt, obwohl die Teams nicht aufgehen" % [count, info.id])
			_check(count >= info.min_players and count <= info.max_players, "%d Spieler: %s passt nicht zur Spielerzahl" % [count, info.id])

	# Nur noch ein gesperrtes Team-Minispiel eingeschaltet: nicht hängen bleiben, trotzdem wählen
	var all_ids: Array = []
	var blocked_id := ""
	for info in MinigameRegistry.all_infos():
		all_ids.append(info.id)
		if blocked_id == "" and info.is_team_blocked(7) and info.min_players <= 7 and info.max_players >= 7:
			blocked_id = info.id
	_check(blocked_id != "", "kein bei 7 Spielern gesperrtes Minispiel für den Ersatzweg")
	var off := all_ids.filter(func(id: String) -> bool: return id != blocked_id)
	var last := MinigameRegistry.pick(7, none, false, off)
	_check(last != null and last.id == blocked_id, "Ersatzweg: einziges Minispiel muss gewählt werden")
	_check(MinigameRegistry.any_playable(7, false, off), "Ersatzweg: any_playable")

	print("Team-Auswahl-Test: ", "FEHLER (%d)" % _failed if _failed else "ok")
	quit(1 if _failed else 0)
