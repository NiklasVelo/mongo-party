extends Node
## Test der Feldgröße in Plattform-Fallen ohne Fenster (als Szene, weil das Spiel die Autoloads
## braucht):
##   godot --headless --path . res://tools/plattform_fallen_feld_test.tscn
## Prüft: Das Feld wächst mit der Spielerzahl (6x6 bei 1–2 bis 15x15 bei 12 Spielern) und
## schrumpft nie, jeder Spieler hat genug Fläche, alle Startplätze liegen auf verschiedenen
## Plattformen der obersten Schicht mit Abstand zum Rand, und die zufälligen Abstürze nehmen in
## jeder Größe etwa denselben Anteil des Felds weg. Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/plattform_fallen/plattform_fallen.tscn")
const Game := preload("res://minigames/plattform_fallen/plattform_fallen.gd")

## Erwartete Kantenlänge je Spielerzahl (Index = Spielerzahl)
const EXPECTED := [0, 6, 6, 7, 8, 9, 10, 11, 12, 13, 13, 14, 15]

var _failed := 0
var _checks := 0


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _ready() -> void:
	_test_sizes()
	_test_random_falls()
	for n in range(1, 13):
		var game := GameScene.instantiate()
		add_child(game)
		game._grid_size = Game._grid_size_for(n)
		game._build_tiles()
		_test_field(game, n)
		game.free()
	print("plattform_fallen_feld_test: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _test_sizes() -> void:
	for n in range(1, 13):
		var size := Game._grid_size_for(n)
		_check(size == EXPECTED[n], "%d Spieler: %dx%d statt %dx%d" % [n, size, size, EXPECTED[n], EXPECTED[n]])
		# Genug Platz je Spieler (mindestens 16 Plattformen je Schicht), aber nicht verloren auf dem Feld
		if n >= 2:
			var per_player := float(size * size) / n
			_check(per_player >= 16.0 and per_player <= 25.0,
					"%d Spieler: %.1f Plattformen je Spieler" % [n, per_player])
		if n < 12:
			_check(Game._grid_size_for(n + 1) >= size, "Feld schrumpft bei %d Spielern" % (n + 1))


## Über die ganze Zeit mit Zufallsabstürzen fällt in jeder Größe derselbe Anteil des Felds.
func _test_random_falls() -> void:
	var reference := _random_share(12)
	for size in [6, 8, 10, 13, 15]:
		var share := _random_share(size)
		_check(absf(share - reference) < reference * 0.1,
				"%dx%d: %.0f %% zufällig gefallen statt %.0f %%" % [size, size, share * 100.0, reference * 100.0])
	_check(is_equal_approx(Game.random_fall_interval(Game.RANDOM_FALL_START, 12), Game.RANDOM_FALL_INTERVAL_START),
			"12x12: Startabstand verändert")
	_check(is_equal_approx(Game.random_fall_interval(Game.TIME_LIMIT, 12), Game.RANDOM_FALL_INTERVAL_END),
			"12x12: Endabstand verändert")


## Anteil der Plattformen einer Schicht, die bis zum Zeitende zufällig fallen.
func _random_share(size: int) -> float:
	var t := Game.RANDOM_FALL_START
	var count := 0
	while t < Game.TIME_LIMIT:
		t += Game.random_fall_interval(t, size)
		count += 1
	return float(count) / (size * size)


func _test_field(game: Node, n: int) -> void:
	var size: int = game._grid_size
	_check(game._tiles.size() == size * size * Game.LAYERS, "%d Spieler: falsche Plattformzahl" % n)
	var edge: float = (size - 1) / 2.0 * Game.TILE_SPACING # Mitte der Randplattformen
	var used := {}
	var positions: Array[Vector3] = game._spawn_positions(n)
	_check(positions.size() == n, "%d Spieler: %d Startplätze" % [n, positions.size()])
	for p in positions:
		var index: int = game._tile_index_at(p)
		_check(index >= 0 and index < size * size, "%d Spieler: Startplatz %s nicht auf der obersten Schicht" % [n, p])
		_check(not used.has(index), "%d Spieler: zwei Startplätze auf Plattform %d" % [n, index])
		used[index] = true
		if n > 1:
			_check(absf(p.x) <= edge - Game.TILE_SPACING + 0.01 and absf(p.z) <= edge - Game.TILE_SPACING + 0.01,
					"%d Spieler: Startplatz %s auf der Randreihe" % [n, p])
