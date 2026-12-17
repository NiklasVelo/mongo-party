extends RefCounted
## Chaos-Minigolf: die drei Bahnen und die Ballphysik (ohne Autoloads, deshalb auch im Skript-Test
## nutzbar). Alles liegt flach in der XZ-Ebene; ein Vector2 ist (x, z). Die Bahnen liegen
## nebeneinander, Bahn i bei x = i * HOLE_SPACING. Gespielt wird von z = 0 (Abschlag) nach +z.
##
## Der Server rechnet mit step(..., true) auch die Regeln (Loch, Lava, Looping); die Clients rechnen
## mit step(..., false) nur die Bewegung voraus und bekommen die Regeln vom Server.
## Einbinden per: const Course := preload("res://minigames/chaos_minigolf/golf_course.gd")

## Bahnen je Runde (jede Karte hat mindestens so viele).
const HOLE_COUNT := 3
const HOLE_SPACING := 26.0

## Karten: Kennung (Kommandozeile --map) und Name. Die Runde wählt eine Karte per round_seed.
enum Map { MEADOW, REICHSTAG, CASTLE }
const MAP_IDS: Array[String] = ["wiese", "reichstag", "schloss"]
const MAP_NAMES: Array[String] = ["Wiese", "Reichstag", "Bowsers Schloss"]
## Namen der Bahnen je Karte (Nummer der Bahn auf der Karte).
const HOLE_NAMES := [
	["Windmühle", "Looping", "Lava"],
	["Dachfirst", "Kuppel", "Lichtschacht", "Portal", "Wandelhalle", "Plenarsaal"],
	["Zugbrücke", "Fallgitter", "Lavafluss", "Feuerbalken", "Stampfblöcke", "Thronsaal"],
]
## Reichstag: Bahnen 0–2 liegen auf dem Dach, 3–5 drinnen (Räume weit weg, x ab INSIDE_X).
const ROOF_HOLES := 3
const INSIDE_X := 1000.0
const INSIDE_SPACING := 34.0
## Bowsers Schloss: Bahnen 0–2 draußen (Burggraben, Tor, Hof), 3–5 in den Hallen, alle ab CASTLE_X.
const CASTLE_X := 2000.0
const CASTLE_SPACING := 30.0

## Ball: Radius, Höchsttempo eines Schlags, Bremsen (fest + mit dem Tempo), ab wann er liegt.
const RADIUS := 0.18
const MAX_SPEED := 14.0
const ROLL_DECEL := 2.0
const ROLL_DRAG := 0.5
const STOP_SPEED := 0.06
const WALL_BOUNCE := 0.75
const POST_BOUNCE := 1.05
const BALL_BOUNCE := 0.92
const SUBSTEPS := 4

## Loch: Fangradius, darüber springt der Ball drüber; im Umkreis zieht es langsame Bälle an.
const CUP_RADIUS := 0.36
const CUP_MAX_SPEED := 8.0
const CUP_PULL_RADIUS := 0.9
const CUP_PULL := 2.5

## Schläge je Bahn, Wertung ohne Einlochen, Zeit je Bahn.
const MAX_STROKES := 10
const MISS_SCORE := MAX_STROKES + 2
const HOLE_TIME := 50.0

## Windmühle: Drehtempo der Flügel, wie lange ein Flügel den Durchgang zumacht (Winkel), Stoß.
const MILL_SPEED := 1.8
const MILL_BLOCK := 0.25
const MILL_KNOCK := 3.0
## Looping: Mindesttempo am Einstieg, Radius, Tempo danach (Anteil).
const LOOP_MIN_SPEED := 6.0
const LOOP_RADIUS := 1.4
const LOOP_KEEP := 0.75
const LOOP_FAIL_TIME := 0.9
## Stampfblock (Bowsers Schloss): Takt, Höhe oben, ab welcher Höhe er den Ball trifft, Stoß beim Aufschlag.
const STOMP_PERIOD := 3.0
const STOMP_UP := 1.6
const STOMP_HIT := 0.45
const STOMP_KNOCK := 1.5

enum State { ROLL, LOOP, HOLED, GONE }


## Ein Ball. spot = wo der letzte Schlag begann (dahin setzt die Lava zurück).
class Ball:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var spot := Vector2.ZERO
	var state := 0
	var strokes := 0
	## Looping: wie weit (s), mit welchem Tempo, ob er durchkommt
	var loop_time := 0.0
	var loop_speed := 0.0
	var loop_ok := false

	func resting() -> bool:
		return state == State.ROLL and vel.length() < STOP_SPEED

	func active() -> bool:
		return state == State.ROLL


static var _map := Map.MEADOW
static var _plan: Array = [0, 1, 2] # Nummern der Bahnen der Karte, die die Runde spielt
static var _holes: Array = []
static var _built: Dictionary = {} # "Karte:Nummer" -> Bahn


## Karte und Bahnen einer Runde, auf allen Rechnern gleich: [Karte, [Nummer, ...]].
## Wiese: immer ihre drei Bahnen. Reichstag und Schloss: 1–2 Bahnen draußen (Dach bzw. vor der Burg),
## dann 1–2 drinnen. Alle Karten gleich oft.
static func round_plan(seed_value: int, forced_map := "") -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 23 + 11
	var map := rng.randi_range(0, MAP_IDS.size() - 1)
	if MAP_IDS.has(forced_map):
		map = MAP_IDS.find(forced_map)
	if map == Map.MEADOW:
		return [map, [0, 1, 2]]
	var roof: Array = range(ROOF_HOLES)
	var inside: Array = range(ROOF_HOLES, HOLE_NAMES[map].size())
	_shuffle(roof, rng)
	_shuffle(inside, rng)
	var on_roof := rng.randi_range(1, HOLE_COUNT - 1)
	var top: Array = roof.slice(0, on_roof)
	var below: Array = inside.slice(0, HOLE_COUNT - on_roof)
	top.sort()
	below.sort()
	return [map, top + below]


static func _shuffle(list: Array, rng: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = list[i]
		list[i] = list[j]
		list[j] = tmp


## Stellt Karte und Bahnen der Runde ein (aus round_plan). Danach liefert hole(i) Bahn i der Runde.
static func use_plan(map: int, numbers: Array) -> void:
	_map = clampi(map, 0, MAP_IDS.size() - 1)
	_plan = numbers.slice(0, HOLE_COUNT)
	_holes.clear()


static func current_map() -> int:
	return _map


## Nummer der Bahn i der Runde auf ihrer Karte.
static func hole_number(index: int) -> int:
	return _plan[clampi(index, 0, HOLE_COUNT - 1)]


static func hole_name(index: int) -> String:
	return HOLE_NAMES[_map][hole_number(index)]


## Beschreibung der Bahn index der Runde (in Weltkoordinaten):
##   floors: Rect2 (Rasen), walls: [a, b], posts: [Mitte, Radius], lava: Rect2, cup: Vector2,
##   mill: { "x", "z", "half" } oder leer, loop: { "x", "z", "half" } oder leer,
##   sweeper: { "c", "half", "speed" } oder leer, paths: Wege der Bots (Listen von [Punkt, voll]),
##   x0: Mitte der Bahn in x, hazard: "lava" oder "drop" (Lichtschacht, Regel wie Lava),
##   inside: Bahn liegt in einem Raum (Reichstag, Schloss), blocks: [Rect2, Rednerpult?] (nur fürs
##   Aussehen, die Banden darum stehen in walls),
##   firebars: [{ "c", "len", "speed", "phase" }] Feuerbalken (einarmig, drehen um c, stoßen wie der
##   Drehbalken), stompers: [{ "rect", "phase" }] Stampfblöcke (heben und senken sich, unten Hindernis)
static func hole(index: int) -> Dictionary:
	if _holes.is_empty():
		for i in HOLE_COUNT:
			_holes.append(map_hole(_map, _plan[i]))
	return _holes[clampi(index, 0, HOLE_COUNT - 1)]


## Bahn number der Karte map (unabhängig von der Runde).
static func map_hole(map: int, number: int) -> Dictionary:
	var key := "%d:%d" % [map, number]
	if not _built.has(key):
		var h: Dictionary
		match map:
			Map.REICHSTAG: h = _make_reichstag_hole(number)
			Map.CASTLE: h = _make_castle_hole(number)
			_: h = _make_hole(number)
		_built[key] = _shift(h, map_origin(map, number))
	return _built[key]


## Wo die Bahn number der Karte map liegt (Mitte in x).
static func map_origin(map: int, number: int) -> float:
	if map == Map.REICHSTAG and number >= ROOF_HOLES:
		return INSIDE_X + (number - ROOF_HOLES) * INSIDE_SPACING
	if map == Map.CASTLE:
		return CASTLE_X + number * CASTLE_SPACING
	return number * HOLE_SPACING


static func origin_x(index: int) -> float:
	return hole(index)["x0"]


static func _new_hole() -> Dictionary:
	return { "floors": [], "walls": [], "posts": [], "lava": [], "cup": Vector2.ZERO,
			"mill": {}, "loop": {}, "sweeper": {}, "paths": [], "bounds": Rect2(), "x0": 0.0,
			"hazard": "lava", "inside": false, "blocks": [], "firebars": [], "stompers": [] }


static func _make_hole(index: int) -> Dictionary:
	var h := _new_hole()
	match index:
		0: # Windmühle: Der einzige Weg führt unter den Flügeln durch.
			var lane := Rect2(-4.0, 0.0, 8.0, 30.0)
			h["bounds"] = lane
			h["floors"] = [lane]
			_add_box(h, lane)
			_wall(h, Vector2(-4.0, 14.2), Vector2(-1.0, 14.2))
			_wall(h, Vector2(1.0, 14.2), Vector2(4.0, 14.2))
			_wall(h, Vector2(-1.0, 14.2), Vector2(-1.0, 15.8))
			_wall(h, Vector2(1.0, 14.2), Vector2(1.0, 15.8))
			_wall(h, Vector2(-4.0, 15.8), Vector2(-1.0, 15.8))
			_wall(h, Vector2(1.0, 15.8), Vector2(4.0, 15.8))
			h["mill"] = { "x": 0.0, "z": 14.2, "half": 1.0 }
			h["posts"] = [[Vector2(-1.8, 20.5), 0.35], [Vector2(1.8, 20.5), 0.35], [Vector2(-2.6, 24.0), 0.3], [Vector2(2.6, 24.0), 0.3]]
			h["cup"] = Vector2(0.0, 26.5)
			h["paths"] = [[[Vector2(0.0, 12.6), false], [Vector2(0.0, 17.5), false]]]
		1: # Looping: Nur durch die Schleife geht es weiter, mit genug Schwung.
			var lane := Rect2(-3.5, 0.0, 7.0, 34.0)
			h["bounds"] = lane
			h["floors"] = [lane]
			_add_box(h, lane)
			_wall(h, Vector2(-3.5, 13.0), Vector2(-1.0, 13.0))
			_wall(h, Vector2(1.0, 13.0), Vector2(3.5, 13.0))
			_wall(h, Vector2(-1.0, 13.0), Vector2(-1.0, 16.0))
			_wall(h, Vector2(1.0, 13.0), Vector2(1.0, 16.0))
			_wall(h, Vector2(-3.5, 16.0), Vector2(-1.0, 16.0))
			_wall(h, Vector2(1.0, 16.0), Vector2(3.5, 16.0))
			h["loop"] = { "x": 0.0, "z": 14.5, "half": 1.0 }
			h["posts"] = [[Vector2(-1.4, 22.0), 0.35], [Vector2(1.4, 24.5), 0.35]]
			h["cup"] = Vector2(0.0, 29.0)
			h["paths"] = [[[Vector2(0.0, 11.0), false], [Vector2(0.0, 17.0), true], [Vector2(0.0, 23.2), false]]]
		2: # Lava: zwei schmale Brücken, dahinter ein Drehbalken vor dem Loch.
			var lane := Rect2(-4.5, 0.0, 9.0, 32.0)
			h["bounds"] = lane
			h["floors"] = [Rect2(-4.5, 0.0, 9.0, 10.0), Rect2(-4.5, 18.0, 9.0, 14.0),
					Rect2(-3.2, 10.0, 1.6, 8.0), Rect2(1.6, 10.0, 1.6, 8.0)]
			_add_box(h, lane)
			h["lava"] = [Rect2(-4.5, 10.0, 1.3, 8.0), Rect2(-1.6, 10.0, 3.2, 8.0), Rect2(3.2, 10.0, 1.3, 8.0)]
			h["sweeper"] = { "c": Vector2(0.0, 24.5), "half": 2.3, "speed": 1.3 }
			h["posts"] = [[Vector2(0.0, 24.5), 0.3]]
			h["cup"] = Vector2(0.0, 29.0)
			for side in [-1.0, 1.0]:
				h["paths"].append([[Vector2(2.4 * side, 9.0), false], [Vector2(2.4 * side, 20.0), false],
						[Vector2(3.4 * side, 24.5), false]])
	return h


## Reichstag: 0–2 auf dem Dach (Schornsteine, Lichtschächte, Kuppelbogen), 3–5 drinnen (Portal mit
## Drehtür, Wandelhalle mit Drehkreuz, Plenarsaal mit Abgeordnetenbänken). Lichtschächte wirken wie
## Lava (zurück zum Schlagort, ein Strafschlag); Säulen und Schornsteine sind Pfosten.
static func _make_reichstag_hole(number: int) -> Dictionary:
	var h := _new_hole()
	h["inside"] = number >= ROOF_HOLES
	match number:
		0: # Dachfirst: zwei Querfirste mit Durchlass erst rechts, dann links, Schornsteine dazwischen.
			var lane := Rect2(-4.0, 0.0, 8.0, 30.0)
			h["bounds"] = lane
			h["floors"] = [lane]
			_add_box(h, lane)
			_wall(h, Vector2(-4.0, 11.0), Vector2(1.4, 11.0))
			_wall(h, Vector2(-1.4, 19.0), Vector2(4.0, 19.0))
			h["posts"] = [[Vector2(-2.6, 6.5), 0.45], [Vector2(2.6, 15.0), 0.45], [Vector2(-2.6, 23.5), 0.45]]
			h["cup"] = Vector2(0.0, 26.5)
			h["paths"] = [[[Vector2(2.7, 9.5), false], [Vector2(2.7, 12.5), false], [Vector2(-2.7, 17.5), false],
					[Vector2(-2.7, 20.5), false]]]
		1: # Kuppel: Durch den Kuppelbogen (Looping) geht es weiter, danach zwischen zwei Lichtschächten durch.
			var lane := Rect2(-3.5, 0.0, 7.0, 34.0)
			h["bounds"] = lane
			h["hazard"] = "drop"
			h["floors"] = [Rect2(-3.5, 0.0, 7.0, 19.0), Rect2(-1.8, 19.0, 3.6, 5.0), Rect2(-3.5, 24.0, 7.0, 10.0)]
			_add_box(h, lane)
			_wall(h, Vector2(-3.5, 13.0), Vector2(-1.0, 13.0))
			_wall(h, Vector2(1.0, 13.0), Vector2(3.5, 13.0))
			_wall(h, Vector2(-1.0, 13.0), Vector2(-1.0, 16.0))
			_wall(h, Vector2(1.0, 13.0), Vector2(1.0, 16.0))
			_wall(h, Vector2(-3.5, 16.0), Vector2(-1.0, 16.0))
			_wall(h, Vector2(1.0, 16.0), Vector2(3.5, 16.0))
			h["loop"] = { "x": 0.0, "z": 14.5, "half": 1.0 }
			h["lava"] = [Rect2(-3.5, 19.0, 1.7, 5.0), Rect2(1.8, 19.0, 1.7, 5.0)]
			h["posts"] = [[Vector2(-1.3, 27.5), 0.3], [Vector2(1.3, 27.5), 0.3]]
			h["cup"] = Vector2(0.0, 29.5)
			h["paths"] = [[[Vector2(0.0, 11.0), false], [Vector2(0.0, 17.0), true], [Vector2(0.0, 25.0), false]]]
		2: # Lichtschacht: erst über einen schmalen Steg zwischen zwei Schächten, dann um einen herum.
			var lane := Rect2(-4.5, 0.0, 9.0, 32.0)
			h["bounds"] = lane
			h["hazard"] = "drop"
			h["floors"] = [Rect2(-4.5, 0.0, 9.0, 9.0), Rect2(-1.0, 9.0, 2.0, 3.0), Rect2(-4.5, 12.0, 9.0, 4.0),
					Rect2(-4.5, 16.0, 2.9, 4.0), Rect2(1.6, 16.0, 2.9, 4.0), Rect2(-4.5, 20.0, 9.0, 12.0)]
			_add_box(h, lane)
			h["lava"] = [Rect2(-4.5, 9.0, 3.5, 3.0), Rect2(1.0, 9.0, 3.5, 3.0), Rect2(-1.6, 16.0, 3.2, 4.0)]
			h["posts"] = [[Vector2(-2.6, 25.5), 0.4], [Vector2(2.6, 25.5), 0.4]]
			h["cup"] = Vector2(0.0, 28.0)
			for side in [-1.0, 1.0]:
				h["paths"].append([[Vector2(0.0, 7.5), false], [Vector2(0.0, 13.5), false],
						[Vector2(3.0 * side, 15.0), false], [Vector2(3.0 * side, 21.0), false]])
		3: # Portal: durch die Drehtür, dahinter eine Säule mitten im Weg.
			var lane := Rect2(-4.0, 0.0, 8.0, 30.0)
			h["bounds"] = lane
			h["floors"] = [lane]
			_add_box(h, lane)
			_wall(h, Vector2(-4.0, 12.0), Vector2(-1.0, 12.0))
			_wall(h, Vector2(1.0, 12.0), Vector2(4.0, 12.0))
			_wall(h, Vector2(-1.0, 12.0), Vector2(-1.0, 14.0))
			_wall(h, Vector2(1.0, 12.0), Vector2(1.0, 14.0))
			_wall(h, Vector2(-4.0, 14.0), Vector2(-1.0, 14.0))
			_wall(h, Vector2(1.0, 14.0), Vector2(4.0, 14.0))
			h["mill"] = { "x": 0.0, "z": 12.0, "half": 1.0 }
			h["posts"] = [[Vector2(0.0, 18.5), 0.45], [Vector2(-2.6, 19.0), 0.35], [Vector2(2.6, 19.0), 0.35],
					[Vector2(-2.6, 24.0), 0.35], [Vector2(2.6, 24.0), 0.35]]
			h["cup"] = Vector2(0.0, 26.5)
			for side in [-1.0, 1.0]:
				h["paths"].append([[Vector2(0.0, 10.6), false], [Vector2(0.0, 15.5), false],
						[Vector2(1.3 * side, 18.5), false]])
		4: # Wandelhalle: ein Drehkreuz versperrt die Mitte, davor und dahinter Säulen am Rand.
			var lane := Rect2(-4.0, 0.0, 8.0, 34.0)
			h["bounds"] = lane
			h["floors"] = [lane]
			_add_box(h, lane)
			_block(h, Rect2(-1.0, 23.0, 2.0, 0.6), false) # Sitzbank
			h["sweeper"] = { "c": Vector2(0.0, 16.0), "half": 2.2, "speed": 1.2 }
			h["posts"] = [[Vector2(0.0, 16.0), 0.3], [Vector2(-3.3, 7.0), 0.4], [Vector2(3.3, 7.0), 0.4],
					[Vector2(-3.3, 26.5), 0.4], [Vector2(3.3, 26.5), 0.4]]
			h["cup"] = Vector2(0.0, 29.5)
			for side in [-1.0, 1.0]:
				h["paths"].append([[Vector2(3.2 * side, 12.0), false], [Vector2(3.2 * side, 20.0), false]])
		5: # Plenarsaal: drei Reihen Abgeordnetenbänke, Gang erst in der Mitte, dann außen, dann wieder Mitte.
			var lane := Rect2(-5.0, 0.0, 10.0, 34.0)
			h["bounds"] = lane
			h["floors"] = [lane]
			_add_box(h, lane)
			for bench: Rect2 in [Rect2(-5.0, 9.0, 4.1, 0.8), Rect2(0.9, 9.0, 4.1, 0.8), Rect2(-3.2, 15.0, 6.4, 0.8),
					Rect2(-5.0, 21.0, 4.1, 0.8), Rect2(0.9, 21.0, 4.1, 0.8)]:
				_block(h, bench, false)
			_block(h, Rect2(-1.0, 31.0, 2.0, 1.0), true) # Rednerpult
			h["cup"] = Vector2(0.0, 28.5)
			for side in [-1.0, 1.0]:
				h["paths"].append([[Vector2(0.0, 7.8), false], [Vector2(0.0, 11.2), false],
						[Vector2(4.1 * side, 13.6), false], [Vector2(4.1 * side, 17.0), false],
						[Vector2(0.0, 19.5), false], [Vector2(0.0, 23.2), false]])
	return h


## Bowsers Schloss (finstere Lavaburg): 0–2 draußen (Zugbrücke über den Burggraben, Tor mit Fallgitter,
## Lavafluss im Hof), 3–5 in den Hallen (Feuerbalken, Stampfblöcke, Thronsaal). Lava wie auf der Wiese,
## das Fallgitter mit der Regel der Windmühle (zeitweise zu, haut zurück). Feuerbalken und Stampfblöcke
## halten Abstand zu den Banden, damit sie keinen Ball einklemmen.
static func _make_castle_hole(number: int) -> Dictionary:
	var h := _new_hole()
	h["inside"] = number >= ROOF_HOLES
	match number:
		0: # Zugbrücke: schmale Brücke über den Lavagraben, dahinter Torpfeiler und eine Feuerschale.
			var lane := Rect2(-4.5, 0.0, 9.0, 32.0)
			h["bounds"] = lane
			h["floors"] = [Rect2(-4.5, 0.0, 9.0, 10.0), Rect2(-1.2, 10.0, 2.4, 6.0), Rect2(-4.5, 16.0, 9.0, 16.0)]
			_add_box(h, lane)
			h["lava"] = [Rect2(-4.5, 10.0, 3.3, 6.0), Rect2(1.2, 10.0, 3.3, 6.0)]
			h["posts"] = [[Vector2(-2.7, 20.5), 0.5], [Vector2(2.7, 20.5), 0.5], [Vector2(0.0, 24.5), 0.35]]
			h["cup"] = Vector2(0.0, 28.0)
			for side in [-1.0, 1.0]:
				h["paths"].append([[Vector2(0.0, 8.6), false], [Vector2(0.0, 17.4), false],
						[Vector2(1.3 * side, 24.5), false]])
		1: # Fallgitter: Burgmauer mit Tor, das Gitter fällt immer wieder herunter; dahinter Lavabecken.
			var lane := Rect2(-4.0, 0.0, 8.0, 30.0)
			h["bounds"] = lane
			h["floors"] = [Rect2(-4.0, 0.0, 8.0, 19.0), Rect2(-1.8, 19.0, 3.6, 4.0), Rect2(-4.0, 23.0, 8.0, 7.0)]
			_add_box(h, lane)
			_wall(h, Vector2(-4.0, 13.0), Vector2(-1.0, 13.0))
			_wall(h, Vector2(1.0, 13.0), Vector2(4.0, 13.0))
			_wall(h, Vector2(-1.0, 13.0), Vector2(-1.0, 15.0))
			_wall(h, Vector2(1.0, 13.0), Vector2(1.0, 15.0))
			_wall(h, Vector2(-4.0, 15.0), Vector2(-1.0, 15.0))
			_wall(h, Vector2(1.0, 15.0), Vector2(4.0, 15.0))
			h["mill"] = { "x": 0.0, "z": 13.0, "half": 1.0 }
			h["lava"] = [Rect2(-4.0, 19.0, 2.2, 4.0), Rect2(1.8, 19.0, 2.2, 4.0)]
			h["posts"] = [[Vector2(-2.6, 25.5), 0.35], [Vector2(2.6, 25.5), 0.35]]
			h["cup"] = Vector2(0.0, 27.0)
			h["paths"] = [[[Vector2(0.0, 11.6), false], [Vector2(0.0, 16.5), false]]]
		2: # Lavafluss: zwei Lavaarme quer durch den Hof, die Steinbrücke erst rechts, dann links.
			var lane := Rect2(-4.5, 0.0, 9.0, 32.0)
			h["bounds"] = lane
			h["floors"] = [Rect2(-4.5, 0.0, 9.0, 8.0), Rect2(1.2, 8.0, 2.4, 3.0), Rect2(-4.5, 11.0, 9.0, 7.0),
					Rect2(-3.6, 18.0, 2.4, 3.0), Rect2(-4.5, 21.0, 9.0, 11.0)]
			_add_box(h, lane)
			h["lava"] = [Rect2(-4.5, 8.0, 5.7, 3.0), Rect2(3.6, 8.0, 0.9, 3.0), Rect2(-4.5, 18.0, 0.9, 3.0),
					Rect2(-1.2, 18.0, 5.7, 3.0)]
			h["posts"] = [[Vector2(2.2, 24.5), 0.35]]
			h["cup"] = Vector2(0.0, 28.0)
			h["paths"] = [[[Vector2(2.4, 6.8), false], [Vector2(2.4, 12.2), false], [Vector2(-2.4, 16.8), false],
					[Vector2(-2.4, 22.2), false]]]
		3: # Feuerbalken: zwei Feuerbalken drehen sich gegeneinander, außen am Rand ist ein schmaler Weg.
			var lane := Rect2(-4.5, 0.0, 9.0, 34.0)
			h["bounds"] = lane
			h["floors"] = [lane]
			_add_box(h, lane)
			h["firebars"] = [{ "c": Vector2(0.0, 11.0), "len": 2.8, "speed": 1.1, "phase": 0.0 },
					{ "c": Vector2(0.0, 22.0), "len": 2.8, "speed": -1.3, "phase": PI }]
			h["posts"] = [[Vector2(0.0, 11.0), 0.35], [Vector2(0.0, 22.0), 0.35]]
			h["cup"] = Vector2(0.0, 30.0)
			for side in [-1.0, 1.0]:
				h["paths"].append([[Vector2(3.7 * side, 7.5), false], [Vector2(3.7 * side, 25.5), false]])
		4: # Stampfblöcke: ein Gang über der Lava, drei Steinblöcke stampfen nacheinander herunter.
			var lane := Rect2(-4.0, 0.0, 8.0, 34.0)
			h["bounds"] = lane
			h["floors"] = [Rect2(-4.0, 0.0, 8.0, 10.0), Rect2(-1.5, 10.0, 3.0, 14.0), Rect2(-4.0, 24.0, 8.0, 10.0)]
			_add_box(h, lane)
			_wall(h, Vector2(-4.0, 10.0), Vector2(-1.5, 10.0))
			_wall(h, Vector2(1.5, 10.0), Vector2(4.0, 10.0))
			_wall(h, Vector2(-1.5, 10.0), Vector2(-1.5, 24.0))
			_wall(h, Vector2(1.5, 10.0), Vector2(1.5, 24.0))
			_wall(h, Vector2(-4.0, 24.0), Vector2(-1.5, 24.0))
			_wall(h, Vector2(1.5, 24.0), Vector2(4.0, 24.0))
			h["lava"] = [Rect2(-4.0, 10.0, 2.5, 14.0), Rect2(1.5, 10.0, 2.5, 14.0)]
			for k in 3:
				h["stompers"].append({ "rect": Rect2(-1.5, 12.2 + k * 4.0, 3.0, 1.6), "phase": k / 3.0 })
			h["posts"] = [[Vector2(-2.8, 27.0), 0.3], [Vector2(2.8, 27.0), 0.3]]
			h["cup"] = Vector2(0.0, 29.0)
			h["paths"] = [[[Vector2(0.0, 8.5), false]]]
		5: # Thronsaal: Lavagraben mit zwei Stegen, ein Feuerbalken, ein Stampfblock vor dem Thron.
			var lane := Rect2(-5.0, 0.0, 10.0, 34.0)
			h["bounds"] = lane
			h["floors"] = [Rect2(-5.0, 0.0, 10.0, 9.0), Rect2(-3.4, 9.0, 1.6, 3.0), Rect2(1.8, 9.0, 1.6, 3.0),
					Rect2(-5.0, 12.0, 10.0, 22.0)]
			_add_box(h, lane)
			h["lava"] = [Rect2(-5.0, 9.0, 1.6, 3.0), Rect2(-1.8, 9.0, 3.6, 3.0), Rect2(3.4, 9.0, 1.6, 3.0)]
			h["firebars"] = [{ "c": Vector2(0.0, 19.0), "len": 3.0, "speed": 1.0, "phase": 0.5 }]
			h["posts"] = [[Vector2(0.0, 19.0), 0.35]]
			h["stompers"] = [{ "rect": Rect2(-1.2, 24.5, 2.4, 1.4), "phase": 0.5 }]
			h["cup"] = Vector2(0.0, 29.0)
			for side in [-1.0, 1.0]:
				h["paths"].append([[Vector2(2.6 * side, 7.8), false], [Vector2(2.6 * side, 13.5), false],
						[Vector2(3.9 * side, 19.0), false]])
	return h


static func _wall(h: Dictionary, a: Vector2, b: Vector2) -> void:
	h["walls"].append([a, b])


static func _add_box(h: Dictionary, r: Rect2) -> void:
	var p := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		_wall(h, p[i], p[(i + 1) % 4])


## Ein Hindernis als Kasten mit Banden ringsum (Bank, Pult).
static func _block(h: Dictionary, r: Rect2, lectern: bool) -> void:
	_add_box(h, r)
	h["blocks"].append([r, lectern])


## Verschiebt alles in x (Bahn nebeneinander).
static func _shift(h: Dictionary, dx: float) -> Dictionary:
	var off := Vector2(dx, 0.0)
	h["x0"] += dx
	h["bounds"] = Rect2(h["bounds"].position + off, h["bounds"].size)
	h["floors"] = h["floors"].map(func(r: Rect2) -> Rect2: return Rect2(r.position + off, r.size))
	h["lava"] = h["lava"].map(func(r: Rect2) -> Rect2: return Rect2(r.position + off, r.size))
	h["walls"] = h["walls"].map(func(w: Array) -> Array: return [w[0] + off, w[1] + off])
	h["posts"] = h["posts"].map(func(p: Array) -> Array: return [p[0] + off, p[1]])
	h["blocks"] = h["blocks"].map(func(k: Array) -> Array: return [Rect2(k[0].position + off, k[0].size), k[1]])
	for f: Dictionary in h["firebars"]:
		f["c"] += off
	for st: Dictionary in h["stompers"]:
		st["rect"] = Rect2(st["rect"].position + off, st["rect"].size)
	h["cup"] += off
	for key in ["mill", "loop"]:
		if not h[key].is_empty():
			h[key]["x"] += dx
	if not h["sweeper"].is_empty():
		h["sweeper"]["c"] += off
	var paths: Array = []
	for path: Array in h["paths"]:
		paths.append(path.map(func(w: Array) -> Array: return [w[0] + off, w[1]]))
	h["paths"] = paths
	return h


## Abschlagplätze für count Spieler: bis zu 4 je Reihe, 1,4 m auseinander.
static func tee_spots(index: int, count: int) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	var per_row := 4
	for i in count:
		var row := i / per_row
		var in_row := mini(per_row, count - row * per_row)
		var col := i % per_row
		spots.append(Vector2(origin_x(index) + (col - (in_row - 1) * 0.5) * 1.4, 1.0 + row * 1.3))
	return spots


# --- Bewegliche Hindernisse ---------------------------------------------------------------

## Ist der Durchgang unter der Windmühle zur Zeit t zu (ein Flügel steht unten)?
static func mill_blocked(t: float) -> bool:
	var a := fposmod(t * MILL_SPEED, PI / 2.0)
	return a < MILL_BLOCK or a > PI / 2.0 - MILL_BLOCK


static func mill_angle(t: float) -> float:
	return t * MILL_SPEED


static func sweeper_angle(h: Dictionary, t: float) -> float:
	return t * float(h["sweeper"]["speed"])


## Endpunkte des Drehbalkens zur Zeit t.
static func sweeper_ends(h: Dictionary, t: float) -> Array:
	var s: Dictionary = h["sweeper"]
	var d := Vector2.from_angle(sweeper_angle(h, t)) * float(s["half"])
	return [s["c"] - d, s["c"] + d]


static func firebar_angle(f: Dictionary, t: float) -> float:
	return float(f["phase"]) + t * float(f["speed"])


## Spitze eines Feuerbalkens zur Zeit t (er reicht von f["c"] bis hierher).
static func firebar_tip(f: Dictionary, t: float) -> Vector2:
	return f["c"] + Vector2.from_angle(firebar_angle(f, t)) * float(f["len"])


## Höhe der Unterkante eines Stampfblocks zur Zeit t: oben warten, schnell fallen, unten liegen,
## langsam hoch. Unter STOMP_HIT ist er ein Hindernis.
static func stomper_height(st: Dictionary, t: float) -> float:
	var f := fposmod(t / STOMP_PERIOD + float(st["phase"]), 1.0)
	if f < 0.4:
		return STOMP_UP
	if f < 0.45:
		var k := (f - 0.4) / 0.05
		return STOMP_UP * (1.0 - k * k)
	if f < 0.72:
		return 0.0
	return STOMP_UP * smoothstep(0.72, 1.0, f)


# --- Physik -------------------------------------------------------------------------------

## Schlag: Richtung aus dem Blickwinkel (wie die Kamera: yaw 0 = -z), Kraft 0..1.
static func shot_velocity(yaw: float, power: float) -> Vector2:
	return Vector2(-sin(yaw), -cos(yaw)) * clampf(power, 0.0, 1.0) * MAX_SPEED


static func yaw_towards(dir: Vector2) -> float:
	return atan2(-dir.x, -dir.y)


## Wie weit rollt ein Ball mit Tempo v auf freier Bahn?
static func roll_distance(v: float) -> float:
	return v / ROLL_DRAG - ROLL_DECEL / (ROLL_DRAG * ROLL_DRAG) * log(1.0 + ROLL_DRAG * v / ROLL_DECEL)


## Tempo, mit dem ein Ball genau d Meter weit rollt.
static func speed_for_distance(d: float) -> float:
	var lo := 0.0
	var hi := MAX_SPEED * 2.0
	for i in 30:
		var mid := (lo + hi) * 0.5
		if roll_distance(mid) < d:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5


## Ein Zeitschritt für alle Bälle der Bahn h. t = Bahnzeit am Ende des Schritts. Mit rules = true
## (nur Server) gelten Loch, Lava und Looping; zurück kommen die Ereignisse
## [["holed"|"lava"|"loop"|"loop_back"|"loop_out", Index], ...].
static func step(h: Dictionary, balls: Array, t: float, dt: float, rules: bool) -> Array:
	var events: Array = []
	var sub := dt / SUBSTEPS
	for s in SUBSTEPS:
		var now := t - dt + sub * (s + 1)
		for i in balls.size():
			var b: Ball = balls[i]
			if b.state != State.ROLL:
				continue
			var speed := b.vel.length()
			if speed > 0.0:
				var slow := (ROLL_DECEL + ROLL_DRAG * speed) * sub
				b.vel = Vector2.ZERO if speed <= slow or speed - slow < STOP_SPEED else b.vel * ((speed - slow) / speed)
			var before := b.pos
			b.pos += b.vel * sub
			_collide_static(h, b, now)
			if rules:
				var ev := _apply_rules(h, b, before, sub)
				if ev != "":
					events.append([ev, i])
		_collide_balls(balls)
	for i in balls.size():
		var b: Ball = balls[i]
		if b.state == State.LOOP:
			b.loop_time += dt
			if rules and b.loop_time >= loop_duration(b):
				_leave_loop(h, b)
				events.append(["loop_out", i])
	return events


## Wie lange ein Ball im Looping bleibt.
static func loop_duration(b: Ball) -> float:
	if not b.loop_ok:
		return LOOP_FAIL_TIME
	return TAU * LOOP_RADIUS / maxf(1.0, b.loop_speed * 0.85)


## Wie hoch und wie weit der Ball im Looping ist: Winkel (0 = unten, TAU = einmal herum).
static func loop_angle(b: Ball) -> float:
	var d := loop_duration(b)
	var f := clampf(b.loop_time / d, 0.0, 1.0)
	if b.loop_ok:
		return f * TAU
	# Kommt nicht ganz herum: hoch bis zum Umkehrpunkt und zurück
	var top := PI * clampf(b.loop_speed / LOOP_MIN_SPEED, 0.2, 0.92)
	return top * sin(f * PI)


static func _leave_loop(h: Dictionary, b: Ball) -> void:
	var lp: Dictionary = h["loop"]
	b.state = State.ROLL
	b.loop_time = 0.0
	if b.loop_ok:
		b.pos = Vector2(b.pos.x, lp["z"] + RADIUS * 2.0)
		b.vel = Vector2(0.0, b.loop_speed * LOOP_KEEP)
	else:
		b.pos = Vector2(b.pos.x, lp["z"] - RADIUS * 2.0)
		b.vel = Vector2(0.0, -b.loop_speed * 0.6 - 1.0)


static func _apply_rules(h: Dictionary, b: Ball, before: Vector2, dt: float) -> String:
	var cup: Vector2 = h["cup"]
	var to_cup := cup - b.pos
	var speed := b.vel.length()
	if to_cup.length() < CUP_RADIUS and speed < CUP_MAX_SPEED:
		b.state = State.HOLED
		b.pos = cup
		b.vel = Vector2.ZERO
		return "holed"
	for r: Rect2 in h["lava"]:
		if r.has_point(b.pos):
			b.pos = b.spot
			b.vel = Vector2.ZERO
			b.strokes = mini(b.strokes + 1, MAX_STROKES)
			return "lava"
	var lp: Dictionary = h["loop"]
	if not lp.is_empty() and absf(b.pos.x - lp["x"]) < lp["half"] and before.y < lp["z"] and b.pos.y >= lp["z"] \
			and b.vel.y > 0.0:
		b.state = State.LOOP
		b.loop_time = 0.0
		b.loop_speed = b.vel.y
		b.loop_ok = b.vel.y >= LOOP_MIN_SPEED
		b.pos = Vector2(b.pos.x, lp["z"])
		b.vel = Vector2.ZERO
		return "loop"
	# Kurz vor dem Loch zieht es langsame Bälle sanft hinein
	if to_cup.length() < CUP_PULL_RADIUS and speed < 3.0:
		b.vel += to_cup.normalized() * CUP_PULL * dt
	return ""


static func _collide_static(h: Dictionary, b: Ball, t: float) -> void:
	for w: Array in h["walls"]:
		_collide_segment(b, w[0], w[1], WALL_BOUNCE)
	for p: Array in h["posts"]:
		_collide_circle(b, p[0], p[1], POST_BOUNCE)
	var mill: Dictionary = h["mill"]
	if not mill.is_empty() and mill_blocked(t):
		var a := Vector2(mill["x"] - mill["half"], mill["z"])
		var c := Vector2(mill["x"] + mill["half"], mill["z"])
		var hit := _collide_segment(b, a, c, WALL_BOUNCE)
		if hit:
			# Der Flügel haut den Ball zurück
			b.vel.y = minf(b.vel.y, -MILL_KNOCK) if b.pos.y < mill["z"] else maxf(b.vel.y, MILL_KNOCK)
	if not h["sweeper"].is_empty():
		var ends := sweeper_ends(h, t)
		_collide_segment(b, ends[0], ends[1], WALL_BOUNCE, h["sweeper"]["c"], float(h["sweeper"]["speed"]))
	for f: Dictionary in h["firebars"]:
		_collide_segment(b, f["c"], firebar_tip(f, t), WALL_BOUNCE, f["c"], float(f["speed"]))
	for st: Dictionary in h["stompers"]:
		if stomper_height(st, t) < STOMP_HIT:
			_collide_stomper(b, st["rect"])


## Stampfblock unten: wie ein Kasten. Liegt der Ball darunter (er ist gerade aufgeschlagen), rutscht er
## nach vorn oder hinten heraus (zur näheren Seite), nie zur Seite: Die Blöcke füllen ihren Gang aus.
static func _collide_stomper(b: Ball, r: Rect2) -> void:
	if r.has_point(b.pos):
		var back := b.pos.y - r.position.y < r.end.y - b.pos.y
		b.pos.y = r.position.y - RADIUS if back else r.end.y + RADIUS
		b.vel = Vector2(b.vel.x * 0.3, -STOMP_KNOCK if back else STOMP_KNOCK)
		return
	var closest := Vector2(clampf(b.pos.x, r.position.x, r.end.x), clampf(b.pos.y, r.position.y, r.end.y))
	var diff := b.pos - closest
	var dist := diff.length()
	if dist >= RADIUS or dist < 0.0001:
		return
	var n := diff / dist
	b.pos = closest + n * RADIUS
	var into := b.vel.dot(n)
	if into < 0.0:
		b.vel -= n * into * (1.0 + WALL_BOUNCE)


## Kreis gegen Strecke a-b. Dreht sich die Strecke (spin, um pivot), gibt sie ihr Tempo weiter.
static func _collide_segment(b: Ball, a: Vector2, c: Vector2, bounce: float, pivot := Vector2.ZERO, spin := 0.0) -> bool:
	var ab := c - a
	var f := clampf((b.pos - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	var closest := a + ab * f
	var diff := b.pos - closest
	var dist := diff.length()
	if dist >= RADIUS:
		return false
	var n := diff / dist if dist > 0.0001 else Vector2(-ab.y, ab.x).normalized()
	b.pos = closest + n * RADIUS
	var surface := Vector2.ZERO
	if spin != 0.0:
		var r := closest - pivot
		surface = Vector2(-r.y, r.x) * spin
	var rel := b.vel - surface
	var into := rel.dot(n)
	if into < 0.0:
		b.vel = surface + rel - n * into * (1.0 + bounce)
	elif spin != 0.0:
		b.vel += n * maxf(0.0, surface.dot(n) - rel.dot(n))
	return true


static func _collide_circle(b: Ball, center: Vector2, radius: float, bounce: float) -> void:
	var diff := b.pos - center
	var dist := diff.length()
	var reach := radius + RADIUS
	if dist >= reach:
		return
	var n := diff / dist if dist > 0.0001 else Vector2(0.0, -1.0)
	b.pos = center + n * reach
	var into := b.vel.dot(n)
	if into < 0.0:
		b.vel -= n * into * (1.0 + bounce)


## Bälle stoßen sich gegenseitig weg (gleiche Masse).
static func _collide_balls(balls: Array) -> void:
	for i in balls.size():
		var a: Ball = balls[i]
		if a.state != State.ROLL:
			continue
		for j in range(i + 1, balls.size()):
			var b: Ball = balls[j]
			if b.state != State.ROLL:
				continue
			var diff := b.pos - a.pos
			var dist := diff.length()
			if dist >= RADIUS * 2.0:
				continue
			var n := diff / dist if dist > 0.0001 else Vector2(1.0, 0.0)
			var push := (RADIUS * 2.0 - dist) * 0.5
			a.pos -= n * push
			b.pos += n * push
			var rel := (a.vel - b.vel).dot(n)
			if rel > 0.0:
				var impulse := n * rel * (1.0 + BALL_BOUNCE) * 0.5
				a.vel -= impulse
				b.vel += impulse


# --- Bots ---------------------------------------------------------------------------------

## Schlag eines Bots: [yaw, Kraft]. Zielt auf den weitesten Wegpunkt (oder das Loch), den er ohne
## Bande und Lava dazwischen erreicht; sonst auf den nächsten.
static func bot_shot(h: Dictionary, pos: Vector2) -> Array:
	var best: Array = []
	var best_score := INF
	for path: Array in h["paths"]:
		var ahead: Array = []
		var behind: Array = []
		for w: Array in path:
			if not ahead.is_empty() or w[0].y > pos.y + 0.4:
				ahead.append(w)
			else:
				behind = w
		ahead.append([h["cup"], false, true])
		var pick: Array = []
		var detour := 0.0
		for k in range(ahead.size() - 1, -1, -1):
			if clear_line(h, pos, ahead[k][0]):
				pick = ahead[k]
				break
		if pick.is_empty():
			detour = 100.0
			# Nichts frei: zurück zum letzten Wegpunkt oder seitlich in die Spur des nächsten
			var lineup := Vector2(ahead[0][0].x, pos.y - 0.6)
			if not behind.is_empty() and clear_line(h, pos, behind[0]):
				pick = [behind[0], false]
			elif clear_line(h, pos, lineup):
				pick = [lineup, false]
			else:
				pick = ahead[0]
		# Der Weg mit dem nächsten freien Ziel gewinnt (das Loch sofort, Umwege zuletzt)
		var score := pos.distance_to(pick[0]) + detour - (10.0 if pick.size() > 2 else 0.0)
		if score < best_score:
			best_score = score
			best = pick
	var target: Vector2 = best[0]
	var d := pos.distance_to(target)
	var power := 1.0
	if not best[1]:
		var extra := 0.25 if best.size() > 2 else 0.4
		power = clampf(speed_for_distance(d + extra) / MAX_SPEED, 0.12, 1.0)
	return [yaw_towards(target - pos), power]


## Kommt ein Ball geradeaus von a nach b, ohne Bande, Pfosten oder Lava?
static func clear_line(h: Dictionary, a: Vector2, b: Vector2) -> bool:
	var dir := (b - a).normalized()
	var side := Vector2(-dir.y, dir.x) * RADIUS
	for w: Array in h["walls"]:
		for off: Vector2 in [Vector2.ZERO, side, -side]:
			if Geometry2D.segment_intersects_segment(a + off, b + off, w[0], w[1]) != null:
				return false
	var length := a.distance_to(b)
	var steps := int(length / 0.25)
	for k in steps + 1:
		var p := a + dir * (length * k / maxf(steps, 1))
		for r: Rect2 in h["lava"]:
			if r.grow(RADIUS).has_point(p):
				return false
		for post: Array in h["posts"]:
			if p.distance_to(post[0]) < post[1] + RADIUS:
				return false
	return true
