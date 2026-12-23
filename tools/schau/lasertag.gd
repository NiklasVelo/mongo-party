extends RefCounted
## Besondere Lagen von Lasertag für tools/modus_schau.tscn, mit --mutation energiekern --ohne-bot:
## kern: der Energiekern schwebt über dem Podest · traeger: Spieler 2 hat ihn · selbst: der eigene Spieler hat ihn


static func lage(game: Minigame, name: String) -> void:
	game._spawn_all = false
	for i in game.players.size():
		var id: int = game.players[i]
		var pos := Vector3(-1.2 + i * 1.6, 0.05, 6.5 if i % 2 == 0 else 8.0)
		if i == 0:
			pos = Vector3(-2.6, 0.05, 11.5)
		elif i == 1:
			pos = Vector3(0, 0.85, 3.5)
		game._on_spawn(id, pos, 0.0)
		var avatar: PlayerAvatar = game._avatars.get_avatar(id)
		avatar.global_position = pos
		if not avatar.is_local:
			avatar.remote_motion = null
			avatar._snapshots.clear()
			avatar.apply_remote(pos, 0.0, "run" if i == 1 else "idle")
	game._yaw = -0.22
	game._pitch = 0.1
	match name:
		"kern":
			game._core._apply(true, -1)
		"traeger":
			game._core._apply(false, 2)
		"selbst":
			game._core._apply(false, 1)
