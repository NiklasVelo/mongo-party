extends Node
## Test der Boost-Felder ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/boost_richtung_test.tscn
## Prüft im Kartrennen und in der Seifenkiste für jedes Boost-Feld jeder Strecke gegen die
## Fahrtrichtung: Die Pfeile zeigen nach vorn (gemessen an den gebauten Netzen: Die Spitze in der
## Mitte liegt weiter vorn als die Außenenden), und wer darüberfährt, wird nach vorn schneller.
## Endet mit 0 (alles gut) oder 1.

const KartScene := preload("res://minigames/kartrennen/kartrennen.tscn")
const KartTrack := preload("res://minigames/kartrennen/track.gd")
const SoapScene := preload("res://minigames/seifenkiste/seifenkiste.tscn")
const SoapTrack := preload("res://minigames/seifenkiste/track.gd")
const CmdLine := preload("res://core/cmdline.gd")
const STEP := 1.0 / 60.0
## Tempo beim Auffahren und wie lange danach gemessen wird
const ENTRY_SPEED := 12.0
const STEPS := 20
## Größter Abstand eines Pfeil-Eckpunkts von der Feldmitte
const PAD_REACH := 2.6
## So viel weiter vorn als die Außenenden muss die Spitze mindestens liegen
const MIN_LEAD := 0.3

var _failed := 0
var _checks := 0


func _ready() -> void:
	await get_tree().process_frame # Geräusche brauchen einen fertigen Baum
	NetworkManager.mode = NetworkManager.Mode.HOST
	for index in KartTrack.LAYOUTS.size():
		var track := KartTrack.new(index)
		var root := Node3D.new()
		add_child(root)
		track.build(root)
		_test_arrows("Kart, " + String(track.layout["name"]), track, _kart_arrow_points(root))
		root.free()
		_test_kart_push(index)
	for index in SoapTrack.LAYOUTS.size():
		var track := SoapTrack.new(index)
		var root := Node3D.new()
		add_child(root)
		track.call("_boosts", root) # nur die Pfeile, alle in einem Netz
		var points := PackedVector2Array()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			points.append_array(_flat_points(mi))
		_test_arrows("Seifenkiste, " + track.layout_name, track, points)
		root.free()
		_test_soap_push(index)
	CmdLine.get_args().erase("course")
	NetworkManager.mode = NetworkManager.Mode.OFFLINE
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


# --- Pfeile ----------------------------------------------------------------------------------

## Eckpunkte eines Netzes von oben gesehen, in Weltkoordinaten.
func _flat_points(mi: MeshInstance3D) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in mi.mesh.get_faces():
		var p := mi.global_transform * v
		out.append(Vector2(p.x, p.z))
	return out


## Eckpunkte aller Pfeilbalken: flache, leuchtende Quader am Boden.
func _kart_arrow_points(root: Node3D) -> PackedVector2Array:
	var out := PackedVector2Array()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var mat := mi.material_override as StandardMaterial3D
		if mi.mesh is BoxMesh and mat and mat.emission_enabled and mi.global_position.y < 0.3:
			out.append_array(_flat_points(mi))
	return out


func _test_arrows(what: String, track: Object, points: PackedVector2Array) -> void:
	var spots: Array[Vector2] = track.boost_spots
	_check(not spots.is_empty(), "%s: keine Boost-Felder" % what)
	for k in spots.size():
		var i: int = track.nearest(spots[k])
		var forward: Vector2 = track.tangents[i]
		var side: Vector2 = track.normal(i)
		var widest := 0.0
		var own: Array[Vector2] = [] # (seitlich, längs) ab Feldmitte
		for p in points:
			var off := p - spots[k]
			if off.length() < PAD_REACH:
				own.append(Vector2(off.dot(side), off.dot(forward)))
				widest = maxf(widest, absf(off.dot(side)))
		# Mittlere Lage der Eckpunkte in der Mitte und ganz außen; die drei Winkel eines Felds
		# sind gleich, also hebt sich ihr Abstand voneinander heraus.
		var tip := _mean_along(own, 0.0, widest * 0.25)
		var ends := _mean_along(own, widest * 0.75, widest)
		_check(is_finite(tip) and is_finite(ends), "%s: Feld %d ohne Pfeile" % [what, k])
		_check(tip - ends > MIN_LEAD, "%s: Pfeile von Feld %d zeigen nicht in Fahrtrichtung (Spitze %+.2f m vor den Enden)"
				% [what, k, tip - ends])


func _mean_along(points: Array[Vector2], from: float, to: float) -> float:
	var sum := 0.0
	var count := 0
	for p in points:
		if absf(p.x) >= from - 0.001 and absf(p.x) <= to + 0.001:
			sum += p.y
			count += 1
	return sum / count if count > 0 else NAN


# --- Schub -----------------------------------------------------------------------------------

func _new_game(scene: PackedScene) -> Node:
	var game: Node = scene.instantiate()
	var players: Array[int] = [NetworkManager.local_id()]
	game.players = players
	game.set_process(false)
	game.set_physics_process(false)
	add_child(game)
	game.setup(players, [])
	game.set("_running", true)
	return game


## Auf das Feld stellen, in Fahrtrichtung rollen lassen (ohne Gas) und den Zuwachs messen.
func _test_push(what: String, game: Node, track: Object, spot: Vector2, height: float) -> void:
	var i: int = track.nearest(spot)
	var forward: Vector2 = track.tangents[i]
	game.set("_pos", Vector3(spot.x, height, spot.y))
	game.set("_hint", i)
	game.set("_heading", track.heading(i))
	game.set("_speed", ENTRY_SPEED)
	game.set("_vel", forward * ENTRY_SPEED)
	for k in STEPS:
		game.call("_drive", STEP)
	var gain: Vector2 = game.get("_vel") - forward * ENTRY_SPEED
	_check(gain.dot(forward) > 3.0, "%s: Schub nicht in Fahrtrichtung (%+.1f m/s)" % [what, gain.dot(forward)])
	_check(absf(gain.angle_to(forward)) < 0.35, "%s: Schub schräg zur Fahrtrichtung (%.0f°)"
			% [what, rad_to_deg(gain.angle_to(forward))])


func _test_kart_push(index: int) -> void:
	CmdLine.get_args()["course"] = str(index)
	var game := _new_game(KartScene)
	var track: KartTrack = game.get("_track")
	for k in track.boost_spots.size():
		game.set("_boost", 0.0)
		_test_push("Kart, %s, Feld %d" % [track.layout["name"], k], game, track, track.boost_spots[k], 0.0)
	game.free()


func _test_soap_push(index: int) -> void:
	var game := _new_game(SoapScene)
	var track := SoapTrack.new(index)
	game.set("_track", track)
	game.set("_rolling", true)
	game.set("_time", 5.0)
	for k in track.boost_spots.size():
		var spot := track.boost_spots[k]
		game.set("_boost_cooldown", 0.0)
		game.set("_airborne", false)
		_test_push("Seifenkiste, %s, Feld %d" % [track.layout_name, k], game, track, spot,
				track.height(track.s_at(spot, track.nearest(spot))))
	game.free()
