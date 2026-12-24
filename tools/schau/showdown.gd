extends RefCounted
## Besondere Lagen von „Showdown“ für tools/modus_schau.tscn: die Probe für Neulinge an der Schießbude, z. B.:
##   … -- --modus showdown --spieler 6 --probe --ohne-bot --lagen warten,zieh,treffer,zu_frueh --zeiten 0.4


static func lage(game: Minigame, name: String) -> void:
	await _until(game, func() -> bool: return game._range.is_open())
	match name:
		"warten":
			pass
		"zu_frueh":
			game._try_draw()
		_:
			await _until(game, func() -> bool: return game._range.is_fight())
			if name == "zieh":
				return
			game._try_draw()
			game._yaw = game._center_yaw(0) - 0.01
			game._pitch = -0.04
			await _until(game, func() -> bool: return game._draw_left <= 0.0)
			await game.get_tree().process_frame
			await game.get_tree().process_frame
			game._try_shoot()


static func _until(game: Minigame, ready: Callable) -> void:
	while not ready.call():
		await game.get_tree().process_frame
