extends RefCounted
## Besondere Lagen von „Heiße Kartoffel“ für tools/modus_schau.tscn: die Probe für Neulinge, z. B.:
##   … -- --modus hot_potato --spieler 6 --probe --ohne-bot --lagen traeger,los,verpufft,flucht --zeiten 0.6


static func lage(game: Minigame, name: String) -> void:
	while game._wave < 1:
		await game.get_tree().process_frame
	var own: PlayerAvatar = game._avatars.local_avatar
	var k: int = game._spud_of(1)
	for spud: RefCounted in game._spuds:
		spud.heat = 0.5
	match name:
		"los":
			game._set_holder(k, game._alive.filter(func(id: int) -> bool: return game._spud_of(id) < 0)[0], 1)
		"verpufft":
			game._spuds[k].fuse = 0.05
		"flucht":
			game._set_holder(k, game._alive.filter(func(id: int) -> bool: return game._spud_of(id) < 0)[0], -1)
	game._camera.yaw = own.facing
