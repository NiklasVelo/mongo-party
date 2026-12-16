extends SceneTree
## Tests der Lasertag-Arena ohne Fenster und ohne Autoloads:
##   godot --headless --path . --script tools/lasertag_karte_test.gd
## Prüft, dass die Arena zur Spielerzahl passt (klein bis 4, mittel bis 8, groß ab 9 Spielern),
## alle Zellen erreichbar sind und jeder Startplatz in der Arena liegt.
## Endet mit 0 (alles gut) oder 1. Vorher einmal importieren (godot --headless --import).

const LaserMap := preload("res://minigames/lasertag/laser_map.gd")

var _failed := 0
var _checks := 0


func _initialize() -> void:
	_test_sizes()
	_test_maps()
	_test_same_everywhere()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


## Größenstufen je Spielerzahl, und größer wird sie mit mehr Spielern nie kleiner.
func _test_sizes() -> void:
	for n in range(2, 5):
		_check(LaserMap.cells_for(n) == 8, "%d Spieler: kleine Arena erwartet" % n)
	for n in range(5, 9):
		_check(LaserMap.cells_for(n) == 10, "%d Spieler: mittlere Arena erwartet" % n)
	for n in range(9, 13):
		_check(LaserMap.cells_for(n) == 12, "%d Spieler: große Arena erwartet" % n)
	for n in range(2, 12):
		_check(LaserMap.cells_for(n) <= LaserMap.cells_for(n + 1), "Arena schrumpft bei %d Spielern" % (n + 1))


## Jede Stufe: alles erreichbar, genug Startplätze, alle innerhalb der Außenwände und nicht im Podest.
func _test_maps() -> void:
	for n in [2, 4, 5, 8, 9, 12]:
		var root := Node3D.new()
		var map := LaserMap.new(n)
		map.build(root, false)
		var size := map.cells
		_check(is_equal_approx(map.half_size, size * LaserMap.CELL / 2.0), "%d Spieler: halbe Kantenlänge falsch" % n)
		_check(map._reachable().size() == size * size, "%d Spieler: nicht alle Zellen erreichbar" % n)
		# Genug Plätze, damit der Server weit auseinander verteilen kann
		_check(map.spawn_points.size() >= n * 2, "%d Spieler: nur %d Startplätze" % [n, map.spawn_points.size()])
		for p: Vector3 in map.spawn_points:
			_check(absf(p.x) < map.half_size - 1.0 and absf(p.z) < map.half_size - 1.0,
					"%d Spieler: Startplatz %s außerhalb der Arena" % [n, p])
			_check(not map._is_center(map.cell_of(p)), "%d Spieler: Startplatz %s im Podest" % [n, p])
			_check(map.cell_center(map.cell_of(p)).distance_to(p) < 0.1, "%d Spieler: Startplatz %s nicht in Zellmitte" % [n, p])
		# Jede Zelle hat mindestens zwei begehbare Seiten
		for x in size:
			for z in size:
				var open := map._edges_of(Vector2i(x, z)).filter(func(e: Array) -> bool: return map._walkable(e))
				_check(open.size() >= 2, "%d Spieler: Zelle %d,%d hat weniger als zwei Ausgänge" % [n, x, z])
		# Wegenetz der Bots findet von Ecke zu Ecke einen Weg
		var a := map.cell_center(Vector2i(0, 0))
		var b := map.cell_center(Vector2i(size - 1, size - 1))
		_check(map.next_waypoint(a, b) != b, "%d Spieler: kein Weg über die Arena" % n)
		root.free()


## Gleiche Spielerzahl ergibt auf jedem Rechner dieselbe Arena.
func _test_same_everywhere() -> void:
	for n in [3, 7, 11]:
		var first := _built(n)
		var second := _built(n)
		_check(first.spawn_points == second.spawn_points and first._v == second._v and first._h == second._h,
				"%d Spieler: Arena nicht auf allen Rechnern gleich" % n)


func _built(n: int) -> RefCounted:
	var root := Node3D.new()
	var map := LaserMap.new(n)
	map.build(root, false)
	root.free()
	return map
