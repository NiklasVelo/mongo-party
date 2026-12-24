extends RefCounted
## Besondere Lagen von „Sand Run“ für tools/modus_schau.tscn, z. B.:
##   … -- --modus sand_run --spieler 8 --lagen alle --zeiten 5,12,25
##   alle    alle Figuren laufen als Bots (sonst stehen die Mitspieler still)
##   unten   ebenso, aber die Runde beginnt auf der untersten Ebene
##   sieg    der letzte Gegner versinkt: Schlussbild

const Field := preload("res://minigames/sand_run/sand_field.gd")


static func lage(game: Minigame, name: String) -> void:
	for avatar: PlayerAvatar in game._avatars.avatars.values():
		if name == "unten":
			avatar.teleport(avatar.global_position + Vector3(0, Field.layer_y(Field.LAYERS - 1), 0), avatar.facing)
		if avatar.is_local and avatar.bot:
			continue
		avatar.is_local = true
		avatar.collision_layer = 2
		avatar.collision_mask = 1
		avatar.controls_enabled = true
		game.make_bot(avatar)
	if name == "sieg":
		var left := 6.0
		while left > 0.0:
			await game.get_tree().process_frame
			left -= game.get_process_delta_time()
		for id: int in game.players.slice(1):
			game._avatars.get_avatar(id).global_position.y = game.OUT_Y - 0.2
