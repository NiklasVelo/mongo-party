extends RefCounted
## Besondere Lagen von „Flugzeuge abschießen“ für tools/modus_schau.tscn, mit --ohne-bot:
## platz: zu Fuß im Gelände, Blick zum Reichstag · tor: Blick zum Brandenburger Tor · flak: am Geschütz mitten im
## Angriff · oben: Übersicht über die Stadt · reichstag, quadriga: die Bauten aus der Nähe


static func lage(game: Minigame, name: String) -> void:
	var avatar: PlayerAvatar = game._avatars.local_avatar
	match name:
		"platz":
			game._tpc.yaw = 0.35
			game._tpc.pitch = 0.05
		"tor":
			game._tpc.yaw = -2.6
			game._tpc.pitch = 0.02
		"flak":
			game._start_local -= 34.0
			game._seat_everywhere(1, game._rules.home_of(1))
			await avatar.get_tree().process_frame
			game._aim[game._own] = Vector2(0.4, 0.42)
			game._aim_target[game._own] = game._aim[game._own]
		"oben", "reichstag", "quadriga":
			game._start_local -= 12.0
			var camera := Camera3D.new()
			camera.fov = 65.0
			camera.far = 4000.0
			game.add_child(camera)
			var views := { "oben": [Vector3(-150, 95, 190), Vector3(30, 5, -10)],
					"reichstag": [Vector3(-10, 14, -8), Vector3(-58, 26, -130)],
					"quadriga": [Vector3(22, 12, 84), Vector3(64, 13, 109)] }
			camera.look_at_from_position(views[name][0], views[name][1])
			camera.make_current()
			game._hud.visible = false
