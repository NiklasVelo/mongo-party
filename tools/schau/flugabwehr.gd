extends RefCounted
## Besondere Lagen von „Flugzeuge abschießen“ für tools/modus_schau.tscn, mit --ohne-bot:
## platz: zu Fuß im Gelände, Blick zum Reichstag · tor: Blick zum Brandenburger Tor · flak: am Geschütz mitten im
## Angriff · oben: Übersicht über die Stadt · reichstag, quadriga: die Bauten aus der Nähe ·
## boden, wrack, gefallene: das Gelände aus Augenhöhe · zeile, haus: die Ruinen an der Straße ·
## front, kuppel: der Reichstag von nahem · strasse, allee, wald: Belag und Tiergarten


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
		"oben", "reichstag", "quadriga", "boden", "wrack", "gefallene", "zeile", "haus", "front", "kuppel", "strasse", "allee", "wald":
			game._start_local -= 12.0
			var camera := Camera3D.new()
			camera.fov = 65.0
			camera.far = 4000.0
			game.add_child(camera)
			var views := { "oben": [Vector3(-150, 95, 190), Vector3(30, 5, -10)],
					"front": [Vector3(-34, 7, -62), Vector3(-74, 14, -84)],
					"kuppel": [Vector3(-46, 46, -62), Vector3(-60, 46, -150)],
					"strasse": [Vector3(62, 4.2, 36), Vector3(66, 0.5, -10)],
					"allee": [Vector3(-14, 5, 110), Vector3(-80, 1, 106)],
					"wald": [Vector3(-44, 3.6, 172), Vector3(-90, 2, 205)],
					"zeile": [Vector3(30, 9, 12), Vector3(84, 8, -48)],
					"haus": [Vector3(58, 9, -30), Vector3(82, 9, -42)],
					"reichstag": [Vector3(-10, 14, -8), Vector3(-58, 26, -130)],
					"quadriga": [Vector3(22, 12, 84), Vector3(64, 13, 109)] }
			var ground: Node3D = game.find_children("*", "", true, false).filter(func(n: Node) -> bool: return "_wrecks" in n)[0]
			var first: Vector3 = ground._wrecks[0][0]
			views["wrack"] = [first + Vector3(5.5, 3.2, 7.0), first + Vector3(0, 0.6, 0)]
			views["boden"] = [Vector3(0, 7.5, 44), Vector3(-4, 0, 4)]
			var body: Vector3 = ground._bodies[1]
			views["gefallene"] = [body + Vector3(2.6, 2.4, 3.4), body]
			print("%d Wracks, %d Krater, %d Gefallene" % [ground._wrecks.size(), ground._craters.size(), ground._bodies.size()])
			camera.look_at_from_position(views[name][0], views[name][1])
			camera.make_current()
			game._hud.visible = false
