extends RefCounted
## Besondere Lagen von „Woolblock“ für tools/modus_schau.tscn: der Probedurchgang für Neulinge, z. B.:
##   … -- --modus woolblock --spieler 6 --probe --ohne-bot --lagen ansage,gut,daneben --zeiten 1.5


static func lage(game: Minigame, name: String) -> void:
	await _until(game, func() -> bool: return game._phase == game.Phase.COUNTDOWN)
	if name == "ansage":
		return
	var own: PlayerAvatar = game._avatars.local_avatar
	var here: int = game._cell_at(own.global_position)
	for cell in game._layout.size():
		if (game._layout[cell] == game._target) == (name == "gut") and (name != "gut" or game._is_interior(cell)):
			here = cell
			break
	own.teleport(game._cell_center(here) + Vector3.UP * 0.1, own.facing)
	game._camera.snap_to_target()
	game._practice.left -= game._countdown - 0.3 # die Probe misst daran, wie lange die Blöcke schon fallen
	game._countdown = 0.3
	await _until(game, func() -> bool: return game._judged)


static func _until(game: Minigame, ready: Callable) -> void:
	while not ready.call():
		await game.get_tree().process_frame
