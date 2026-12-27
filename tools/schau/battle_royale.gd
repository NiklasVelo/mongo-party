extends RefCounted
## Besondere Lagen von „Mongo Royale“ für tools/modus_schau.tscn: Flugbahn der Granate vor dem Wurf, Fallschirm, z. B.:
##   … -- --modus battle_royale --spieler 4 --ohne-bot --lagen granate_frei,granate_haus,granate_wurf --zeiten 0.3
##   granate_frei    auf freiem Feld gehalten
##   granate_haus    in der Kleinstadt auf eine Hauswand gezielt
##   granate_wurf    gerade losgelassen: Die Granate fliegt, die Bahn ist weg
##   schirm          am Fallschirm über der Stadt, mit dem Hinweis auf den Schutz bis zur Landung


static func lage(game: Minigame, name: String) -> void:
	var town := name == "granate_haus"
	var at := Vector2(-12.5, -1) if town else Vector2(26, -104)
	for id: int in game.players:
		game._phase[id] = game.Phase.GROUND
		var pos := Vector3(at.x, 0, at.y) + (Vector3.ZERO if id == 1 else Vector3(id * 2.5 - 8.0, 0, -13))
		pos.y = game._map.ground_y(pos.x, pos.z) + 0.05
		game._avatars.force_position(id, pos)
		var avatar: PlayerAvatar = game._avatars.get_avatar(id)
		avatar.global_position = pos
		if id != 1:
			avatar.remote_motion = null
			avatar._snapshots.clear()
			avatar.apply_remote(pos, 0.0, "idle")
	game._clock = 30.0
	game._own_air = true
	if name == "schirm":
		game._phase[1] = game.Phase.CHUTE
		game._air_time[1] = 5.0
		game._own_chute = true
		var high := Vector3(at.x, 22, at.y)
		game._avatars.force_position(1, high)
		game._avatars.local_avatar.global_position = high
		await _wait(game, 1.5)
		return
	game._land()
	game._combat.fighters[1].take_in(preload("res://minigames/battle_royale/br_rules.gd").make_item("grenade", -1, 3))
	game._camera.yaw = PI if town else 0.15
	game._camera.pitch = 0.1 if town else -0.12 # so weit nach unten, dass man den Aufprall sieht
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _wait(game, 1.5)
	game._camera.snap_to_target()
	Input.action_press(&"primary")
	game._combat._trigger = true
	game._combat._clicked = true
	await _wait(game, 0.3)
	if name == "granate_wurf":
		game._combat._trigger = false


static func _wait(game: Minigame, seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await game.get_tree().process_frame
		left -= game.get_process_delta_time()
