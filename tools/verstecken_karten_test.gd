extends Node
## Test der Karten im Verstecken (Hof, Wald, Stadt) ohne Fenster (als Szene, weil das Spiel die
## Autoloads braucht):
##   godot --headless --path . res://tools/verstecken_karten_test.tscn
## Prüft je Karte: Startplätze (12 Spieler) frei und mit Boden innerhalb der Begrenzung, alle
## Objekte innerhalb, nichts ragt bis an die Oberkante der Wand, und Figuren, die am Rand nach
## außen laufen, springen, von oben herunterfallen oder weggeschleudert werden, bleiben auf der
## Karte. Dazu die zufällige Auswahl: aus dem gemeinsamen Zufallswert der Runde, jede Karte kommt
## vor, gleicher Wert = gleiche Karte und gleiches Layout, `--map` erzwingt eine.
## Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/verstecken/verstecken.tscn")
const Maps := preload("res://minigames/verstecken/maps.gd")

## Wie PlayerAvatar (Kapsel aus player_avatar.tscn, Tempo, Sprung, Schwerkraft)
const RADIUS := 0.35
const HEIGHT := 1.85
const SPEED := 6.5
const JUMP_VELOCITY := 8.0
const GRAVITY := 24.0
const SIM_SECONDS := 3.0

var _failed := 0
var _checks := 0


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _ready() -> void:
	_check_selection()
	for index in Maps.IDS.size():
		var game := GameScene.instantiate()
		add_child(game)
		game._build_map(index)
		for i in 3:
			await get_tree().physics_frame
		_check(game._map_id == Maps.IDS[index], "Karte %d heißt %s" % [index, game._map_id])
		_check_layout(game, Maps.IDS[index])
		_check_spawns(game, Maps.IDS[index])
		await _check_edges(game, Maps.IDS[index])
		game.free()
	await _check_same_layout()
	print("verstecken_karten_test: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


# --- Zufällige Auswahl -----------------------------------------------------------------

func _check_selection() -> void:
	var count := [0, 0, 0]
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var runs := 3000
	for i in runs:
		var value := rng.randi() # wie GameManager.round_seed = randi()
		var index := Maps.pick(value)
		_check(index >= 0 and index < Maps.IDS.size(), "Index %d außerhalb" % index)
		_check(Maps.pick(value) == index, "gleicher Zufallswert, andere Karte")
		count[index] += 1
	for index in count.size():
		_check(count[index] > runs * 0.25, "Karte %s kommt zu selten dran: %d von %d" % [Maps.IDS[index], count[index], runs])
	# Benachbarte Werte wechseln die Karte (nicht immer dieselbe)
	_check(Maps.pick(0) != Maps.pick(1) and Maps.pick(1) != Maps.pick(2), "Werte 0, 1, 2 ergeben dieselbe Karte")
	# Erzwingen per Kennung, Unsinn wird ignoriert
	for index in Maps.IDS.size():
		_check(Maps.pick(12345, Maps.IDS[index]) == index, "--map %s wirkt nicht" % Maps.IDS[index])
	_check(Maps.pick(4, "quatsch") == Maps.pick(4), "unbekannte Karte muss ignoriert werden")
	_check(Maps.pick(-7) >= 0, "negativer Zufallswert ergibt negativen Index")
	# Das Spiel nimmt den Zufallswert der Runde (vom Server ausgelost, an alle Clients geschickt)
	var game := GameScene.instantiate()
	var old_seed := GameManager.round_seed
	for value in [0, 1, 2, 5, 1000001, 2147483647, -3]:
		GameManager.round_seed = value
		_check(game._choose_map() == Maps.pick(value), "Spiel wählt bei round_seed %d nicht Maps.pick" % value)
	GameManager.round_seed = old_seed
	game.free()


## Zwei Rechner mit derselben Karte bauen dasselbe Layout.
func _check_same_layout() -> void:
	for index in Maps.IDS.size():
		var a := GameScene.instantiate()
		var b := GameScene.instantiate()
		add_child(a)
		add_child(b)
		a._build_map(index)
		b._build_map(index)
		_check(a._prop_spots.size() >= 100, "%s: zu wenige Objekte (%d)" % [Maps.IDS[index], a._prop_spots.size()])
		_check(a._prop_spots == b._prop_spots, "%s: Layout nicht auf allen Rechnern gleich" % Maps.IDS[index])
		_check(a.get_node("World").get_child_count() == b.get_node("World").get_child_count(),
				"%s: verschieden viele Teile" % Maps.IDS[index])
		a.free()
		b.free()
	await get_tree().process_frame


# --- Layout ------------------------------------------------------------------------------

func _check_layout(game: Node, map_id: String) -> void:
	var half := Maps.HALF_SIZE
	var kinds := {}
	for body in game.get_node("World").find_children("*", "StaticBody3D", true, false):
		if body.get_parent().name == "Boundary":
			continue
		if body.has_meta("prop_kind"):
			kinds[body.get_meta("prop_kind")] = true
			var p := (body as Node3D).global_position
			_check(absf(p.x) < half - 0.5 and absf(p.z) < half - 0.5, "%s: Objekt außerhalb bei %s" % [map_id, p])
		for col in body.find_children("*", "CollisionShape3D", true, false):
			var top := _top_of(col as CollisionShape3D)
			_check(top < Maps.WALL_HEIGHT - 15.0, "%s: %s ragt bis %.1f m hoch" % [map_id, body.name, top])
	_check(kinds.size() >= 6, "%s: nur %d Objektarten zum Verwandeln" % [map_id, kinds.size()])


func _top_of(col: CollisionShape3D) -> float:
	var shape := col.shape
	var extent := 0.0
	if shape is BoxShape3D:
		extent = (shape as BoxShape3D).size.y / 2.0
	elif shape is CylinderShape3D:
		extent = (shape as CylinderShape3D).height / 2.0
	return col.global_position.y + extent


func _check_spawns(game: Node, map_id: String) -> void:
	var ids: Array[int] = []
	for i in 12:
		ids.append(100 + i)
	var spawn: Dictionary = game._spawn_places(ids.slice(0, 1), ids.slice(1))
	_check(spawn.size() == 12, "%s: 12 Startplätze erwartet" % map_id)
	var space := (game as Node3D).get_world_3d().direct_space_state
	var inner := Maps.HALF_SIZE - 1.0
	for id: int in spawn:
		var pos: Vector3 = spawn[id][0]
		_check(absf(pos.x) < inner and absf(pos.z) < inner, "%s: Startplatz %s außerhalb" % [map_id, pos])
		_check(_free(space, pos + Vector3.UP * (HEIGHT / 2.0 + 0.05)), "%s: Startplatz %s steckt fest" % [map_id, pos])
		var ray := PhysicsRayQueryParameters3D.create(pos + Vector3.UP, pos + Vector3.DOWN * 3.0, 1)
		var hit := space.intersect_ray(ray)
		_check(not hit.is_empty() and absf(hit["position"].y) < 0.2, "%s: kein Boden unter Startplatz %s" % [map_id, pos])


func _free(space: PhysicsDirectSpaceState3D, center: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = RADIUS
	capsule.height = HEIGHT
	q.shape = capsule
	q.transform.origin = center
	q.collision_mask = 1
	return space.intersect_shape(q, 1).is_empty()


# --- Rand: niemand kommt von der Karte --------------------------------------------------

## Figuren am Rand: laufen und springen nach außen, fallen von oben am Rand herunter oder
## werden mit 30 m/s nach außen (und oben) geschleudert. Alle müssen auf der Karte bleiben.
func _check_edges(game: Node, map_id: String) -> void:
	var half := Maps.HALF_SIZE
	var space := (game as Node3D).get_world_3d().direct_space_state
	var runners: Array = [] # [Körper, Richtung nach außen (Vector3), Art]
	var along := [-0.97, -0.6, -0.2, 0.2, 0.6, 0.97]
	var starts: Array = []
	for t in along:
		for side in [-1.0, 1.0]:
			starts.append([Vector2(t * (half - 2.0), side * (half - 2.0)), Vector2(0, side)])
			starts.append([Vector2(side * (half - 2.0), t * (half - 2.0)), Vector2(side, 0)])
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			starts.append([Vector2(sx, sz) * (half - 2.0), Vector2(sx, sz).normalized()])
	for s: Array in starts:
		var out: Vector2 = s[1]
		var dir := Vector3(out.x, 0, out.y)
		# Am Boden: falls dort ein Haus steht, nach innen rücken, bis Platz ist
		var ground := Vector3(s[0].x, HEIGHT / 2.0 + 0.05, s[0].y)
		var tries := 0
		while not _free(space, ground) and tries < 30:
			ground -= dir * 0.5
			tries += 1
		if tries < 30:
			runners.append([_runner(game, ground), dir, "läuft"])
		runners.append([_runner(game, Vector3(s[0].x, 8.0, s[0].y) + dir * 1.0), dir, "fällt"])
		var flung := _runner(game, Vector3(s[0].x, 20.0, s[0].y))
		flung.velocity = dir * 30.0 + Vector3.UP * 12.0
		runners.append([flung, dir, "fliegt"])
	var frames := int(SIM_SECONDS * Engine.physics_ticks_per_second)
	var dt := 1.0 / Engine.physics_ticks_per_second
	for f in frames:
		await get_tree().physics_frame
		for r: Array in runners:
			var body: CharacterBody3D = r[0]
			var dir: Vector3 = r[1]
			if body.is_on_floor():
				body.velocity.x = dir.x * SPEED
				body.velocity.z = dir.z * SPEED
				body.velocity.y = JUMP_VELOCITY
			else:
				body.velocity.y -= GRAVITY * dt
				if r[2] != "fliegt": # in der Luft weiter nach außen drücken
					body.velocity.x = dir.x * SPEED
					body.velocity.z = dir.z * SPEED
			body.move_and_slide()
	var limit := half + 0.3 + 0.05 # Außenkante von Zaun bzw. Mauer = Innenkante der Wand
	var lost := 0
	for r: Array in runners:
		var p: Vector3 = (r[0] as Node3D).global_position
		var inside := absf(p.x) < limit and absf(p.z) < limit and p.y > -0.5
		if not inside:
			lost += 1
			printerr("  %s: Figur (%s) bei %s" % [map_id, r[2], p.snappedf(0.1)])
		(r[0] as Node).free()
	_check(lost == 0, "%s: %d von %d Figuren am Rand verlassen die Karte" % [map_id, lost, runners.size()])
	_check(runners.size() >= 80, "%s: nur %d Figuren geprüft" % [map_id, runners.size()])


func _runner(game: Node, pos: Vector3) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 1
	var capsule := CapsuleShape3D.new()
	capsule.radius = RADIUS
	capsule.height = HEIGHT
	var col := CollisionShape3D.new()
	col.shape = capsule
	body.add_child(col)
	game.add_child(body)
	body.global_position = pos
	return body
