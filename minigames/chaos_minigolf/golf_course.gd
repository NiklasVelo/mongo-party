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
const MAP_NAMES: Array[String] = ["Wiese", "Reichstag", "Drachenschloss"] # loc
## Namen der Bahnen je Karte (Nummer der Bahn auf der Karte).
const HOLE_NAMES := [ # loc
	["Windmühle", "Looping", "Lava"],
	["Westportal", "Dachterrasse", "Glaskuppel", "Rohrpost", "Hammelsprung", "Plenarsaal"],
	["Zugbrücke", "Fallgitter", "Lavafluss", "Feuerbalken", "Stampfblöcke", "Thronsaal"],
]
## Reichstag: Bahnen 0–2 liegen draußen (Vorplatz, Dach, Kuppel), 3–5 drinnen, jede mit eigener Kulisse
## (nur die der gespielten Bahn ist zu sehen), ab REICHSTAG_X.
const ROOF_HOLES := 3
const REICHSTAG_X := 1000.0
const REICHSTAG_SPACING := 60.0
## Drachenschloss: Bahnen 0–2 draußen (Burggraben, Tor, Hof), 3–5 in den Hallen, alle ab CASTLE_X.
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
## Stampfblock (Drachenschloss): Takt, Höhe oben, ab welcher Höhe er den Ball trifft, Stoß beim Aufschlag.
const STOMP_PERIOD := 3.0
const STOMP_UP := 1.6
const STOMP_HIT := 0.45
const STOMP_KNOCK := 1.5
## Rohrpost (Reichstag): Fangradius der Saugöffnung, Tempo der Büchse im Rohr.
const TUBE_RADIUS := 0.42
const TUBE_SPEED := 11.0
## Fahrender Wagen (Reichstag): Abprall, weich genug, dass er liegende Bälle nur beiseiteschiebt.
const ROVER_BOUNCE := 0.35
## Ab so vielen Banden prüft step() je Ball und Tick nur noch die in Reichweite.
const MANY_WALLS := 24

enum State { ROLL, LOOP, HOLED, GONE, TUBE }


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
	## Rohrpost: Nummer des Rohrs (loop_time zählt auch hier)
	var tube := 0
	## Liegt auf einer steilen Schräge oder dem Rollsteig, kommt also gleich ins Rollen
	var pushed := false

	func resting() -> bool:
		return state == State.ROLL and vel.length() < STOP_SPEED and not pushed

	func active() -> bool:
		return state == State.ROLL


static var _map := Map.MEADOW
static var _plan: Array = [0, 1, 2] # Nummern der Bahnen der Karte, die die Runde spielt
static var _holes: Array = []
static var _built: Dictionary = {} # "Karte:Nummer" -> Bahn


## Karte und Bahnen einer Runde, auf allen Rechnern gleich: [Karte, [Nummer, ...]].
## Wiese: immer ihre drei Bahnen. Reichstag und Schloss: 1–2 Bahnen draußen (Vorplatz, Dach, Kuppel bzw. vor der Burg),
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
## Nur im Reichstag:
##   ramps: Schrägen [{ "rect", "push": Vector2 }] oder Ringstücke [{ "c", "r0", "r1", "a0", "a1", "push": Zahl }]
##   (push = Beschleunigung in m/s²; unter ROLL_DECEL bremst oder hilft sie nur, darüber rollt jeder Ball mit),
##   doors: [{ "a", "b", "period", "phase", "open" }] Türen, den Anteil open des Takts offen,
##   tubes: [{ "in", "out", "dir", "speed", "high" }] Rohrpost, rovers: [{ "a", "b", "r", "period", "phase" }]
##   Wagen pendeln zwischen a und b; fürs Aussehen deck (Umriss statt floors), rows (Sitzreihen), panels,
##   masked (Nummern der Banden, die unter einem Hindernis liegen und keine eigene Leiste bekommen)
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
	if map == Map.REICHSTAG:
		return REICHSTAG_X + number * REICHSTAG_SPACING
	if map == Map.CASTLE:
		return CASTLE_X + number * CASTLE_SPACING
	return number * HOLE_SPACING


static func origin_x(index: int) -> float:
	return hole(index)["x0"]


static func _new_hole() -> Dictionary:
	return { "floors": [], "walls": [], "posts": [], "lava": [], "cup": Vector2.ZERO,
			"mill": {}, "loop": {}, "sweeper": {}, "paths": [], "bounds": Rect2(), "x0": 0.0,
			"hazard": "lava", "inside": false, "blocks": [], "firebars": [], "stompers": [],
			"ramps": [], "doors": [], "tubes": [], "rovers": [], "deck": [], "rows": [], "panels": [], "masked": [] }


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


## Reichstag: 0–2 draußen (Westportal, Dachterrasse, Glaskuppel), 3–5 drinnen (Rohrpost, Hammelsprung,
## Plenarsaal). Jede Bahn hat mindestens zwei Wege zum Loch: einen sicheren und einen schnellen. Lichthöfe
## wirken wie Lava (zurück zum Schlagort, ein Strafschlag). Links und rechts meinen die Sicht vom Abschlag: +x
## liegt im Bild links. Eigene Bausteine: Schrägen und Rollsteige (ramps),
## Türen im Takt (doors), Rohrpost (tubes), fahrende Wagen (rovers).
static func _make_reichstag_hole(number: int) -> Dictionary:
	var h := _new_hole()
	h["inside"] = number >= ROOF_HOLES
	h["hazard"] = "drop"
	match number:
		0: # Westportal: Mitte die Freitreppe (Schwung!), rechts die Auffahrt (Hecke, Blumenkübel), links das Drehkreuz.
			_lane(h, Rect2(-6.0, 0.0, 12.0, 31.0))
			_block(h, Rect2(-3.2, 12.0, 0.6, 5.0), false)
			_block(h, Rect2(2.6, 12.0, 0.6, 5.0), false)
			h["ramps"] = [{ "rect": Rect2(-2.6, 12.5, 5.2, 4.0), "push": Vector2(0.0, -3.0) }]
			_block(h, Rect2(-6.0, 12.0, 1.4, 0.8), false)
			h["sweeper"] = { "c": Vector2(4.6, 14.5), "half": 0.85, "speed": 1.5 }
			h["posts"] = [[Vector2(4.6, 14.5), 0.2], [Vector2(-4.7, 15.4), 0.4]]
			for x: float in [-5.0, -3.0, -1.0, 1.0, 3.0, 5.0]:
				h["posts"].append([Vector2(x, 20.5), 0.4])
			h["cup"] = Vector2(3.3, 26.3)
			h["paths"] = [
				[[Vector2(0.0, 10.4), false], [Vector2(0.0, 18.4), true], [Vector2(0.0, 22.4), false]],
				[[Vector2(-3.9, 10.6), false], [Vector2(-3.8, 18.4), false], [Vector2(-4.0, 22.2), false]],
				[[Vector2(3.6, 10.6), false], [Vector2(3.6, 18.4), false], [Vector2(4.0, 22.2), false]]]
		1: # Dachterrasse: Mittelsteg zwischen zwei Lichthöfen (kurz, davor fährt der Putzroboter) oder außen herum.
			_lane(h, Rect2(-6.0, 0.0, 12.0, 31.0))
			h["lava"] = [Rect2(-4.0, 9.0, 3.2, 6.5), Rect2(0.8, 9.0, 3.2, 6.5)]
			h["floors"] = [Rect2(-6.0, 0.0, 12.0, 9.0), Rect2(-6.0, 9.0, 2.0, 6.5), Rect2(-0.8, 9.0, 1.6, 6.5),
					Rect2(4.0, 9.0, 2.0, 6.5), Rect2(-6.0, 15.5, 12.0, 15.5)]
			h["rovers"] = [{ "a": Vector2(-2.4, 18.2), "b": Vector2(2.4, 18.2), "r": 0.5, "period": 5.5, "phase": 0.0 }]
			_panel(h, Vector2(-4.4, 20.6), Vector2(-1.5, 22.6))
			_panel(h, Vector2(4.4, 20.6), Vector2(1.5, 22.6))
			h["posts"] = [[Vector2(-2.6, 26.6), 0.35], [Vector2(2.6, 26.6), 0.35]]
			h["cup"] = Vector2(0.0, 27.5)
			h["paths"] = [[[Vector2(0.0, 7.6), false], [Vector2(0.0, 16.6), false], [Vector2(0.0, 23.6), false]]]
			for side: float in [-1.0, 1.0]:
				h["paths"].append([[Vector2(5.0 * side, 7.6), false], [Vector2(5.0 * side, 16.8), false],
						[Vector2(5.2 * side, 23.4), false]])
		2: # Glaskuppel: rechts der Rollsteig (enger Einstieg), links die freie Rampe, Mitte dicht am Spiegelkegel vorbei.
			var c := Vector2(0.0, 17.0)
			var r := 8.5
			var neck := 3.6
			var a := asin(neck / r)
			h["bounds"] = Rect2(-r, 0.0, r * 2.0, 25.5)
			h["floors"] = [h["bounds"]]
			var ring := arc(c, r, a - PI, PI - a, 36)
			var deck := PackedVector2Array([Vector2(neck, 0.0), Vector2(-neck, 0.0)])
			deck.append_array(ring)
			for i in deck.size():
				_wall(h, deck[i], deck[(i + 1) % deck.size()])
			h["deck"] = [deck]
			h["posts"] = [[c, 1.4]]
			h["lava"] = [Rect2(-3.9, 15.7, 1.4, 2.6), Rect2(2.5, 15.7, 1.4, 2.6)]
			for side: float in [-1.0, 1.0]:
				var rail := arc(c, 5.3, side * deg_to_rad(142.0), side * deg_to_rad(42.0), 12)
				for i in rail.size() - 1:
					_wall(h, rail[i], rail[i + 1])
			# Einstieg des Rollsteigs: Bande von außen, 1,5 m bleiben frei; die Gegenrampe bremst nur
			_wall(h, _polar(c, r, deg_to_rad(-140.0)), _polar(c, 6.8, deg_to_rad(-140.0)))
			h["ramps"] = [{ "c": c, "r0": 5.3, "r1": r, "a0": deg_to_rad(-132.0), "a1": deg_to_rad(-48.0), "push": 3.8 },
					{ "c": c, "r0": 5.3, "r1": r, "a0": deg_to_rad(66.0), "a1": deg_to_rad(114.0), "push": 1.3 }]
			h["cup"] = Vector2(0.0, 22.6)
			var belt: Array = [[_polar(c, 5.9, deg_to_rad(-158.0)), false], [_polar(c, 6.1, deg_to_rad(-128.0)), true]]
			var free: Array = [[_polar(c, 6.9, deg_to_rad(146.0)), false]]
			for deg: float in [100.0, 72.0, 48.0, 28.0]:
				belt.append([_polar(c, 6.9, deg_to_rad(-deg)), false])
				free.append([_polar(c, 6.9, deg_to_rad(deg)), false])
			h["paths"] = [belt, free]
			for side: float in [-1.0, 1.0]:
				h["paths"].append([[Vector2(1.95 * side, 12.6), false], [Vector2(1.95 * side, 19.4), false]])
				h["paths"].append([[Vector2(3.9 * side, 13.8), false], [Vector2(4.6 * side, 17.0), false], [Vector2(4.0 * side, 20.0), false]])
		3: # Rohrpost: Saugrohre schießen den Ball in den nächsten Raum oder fast ans Loch; zu Fuß geht es durch die Tür.
			_lane(h, Rect2(-6.0, 0.0, 12.0, 30.0))
			_block(h, Rect2(-6.0, 12.6, 8.4, 0.8), false)
			_block(h, Rect2(4.4, 12.6, 1.6, 0.8), false)
			_block(h, Rect2(-6.0, 7.4, 2.7, 0.5), false)
			_block(h, Rect2(-2.4, 17.0, 8.4, 0.8), false)
			h["tubes"] = [{ "in": Vector2(-4.7, 10.6), "out": Vector2(-5.2, 24.0), "dir": Vector2(1.0, 0.3).normalized(), "speed": 5.2, "high": 3.4 },
					{ "in": Vector2(0.0, 10.0), "out": Vector2(-5.2, 14.4), "dir": Vector2(0.22, 1.0).normalized(), "speed": 5.6, "high": 2.7 }]
			h["rovers"] = [{ "a": Vector2(-4.6, 20.2), "b": Vector2(4.6, 20.2), "r": 0.5, "period": 7.0, "phase": 0.0 }]
			h["posts"] = [[Vector2(-0.2, 22.6), 0.35], [Vector2(3.2, 24.2), 0.35]]
			h["cup"] = Vector2(0.4, 26.4)
			h["paths"] = [
				[[Vector2(-1.4, 9.0), false], [Vector2(-4.7, 10.6), false], [Vector2(-3.0, 24.6), false]],
				[[Vector2(0.0, 10.0), false], [Vector2(-4.2, 15.6), false], [Vector2(-4.0, 19.2), false]],
				[[Vector2(3.4, 11.4), false], [Vector2(3.4, 15.2), false], [Vector2(-4.2, 15.3), false], [Vector2(-4.0, 19.2), false]]]
		4: # Hammelsprung: drei Türen gehen im Takt auf. JA selten, dahinter freie Bahn; NEIN Pfosten; ENTHALTUNG fast immer, aber um Pulte.
			_lane(h, Rect2(-6.0, 0.0, 12.0, 32.0))
			for k: Rect2 in [Rect2(-6.0, 12.0, 1.1, 1.4), Rect2(-3.1, 12.0, 2.2, 1.4), Rect2(0.9, 12.0, 2.2, 1.4), Rect2(4.9, 12.0, 1.1, 1.4)]:
				_block(h, k, false)
			for x: float in [-4.0, 0.0, 4.0]:
				h["doors"].append({ "a": Vector2(x - 0.9, 12.7), "b": Vector2(x + 0.9, 12.7), "period": 5.0,
						"phase": 0.0 if x < 0.0 else 0.6, "open": 0.45 if x < 0.0 else (0.6 if x < 1.0 else 0.8) })
			for x: float in [-2.0, 2.0]:
				_block(h, Rect2(x - 0.15, 13.4, 0.3, 7.2), false)
			h["posts"] = [[Vector2(-0.5, 16.0), 0.4], [Vector2(0.5, 18.4), 0.4], [Vector2(-0.2, 23.6), 0.4], [Vector2(2.8, 25.2), 0.4]]
			_block(h, Rect2(2.15, 15.6, 1.95, 0.7), false)
			_block(h, Rect2(4.0, 18.4, 2.0, 0.7), false)
			h["cup"] = Vector2(-2.4, 28.0)
			h["paths"] = [
				[[Vector2(-4.0, 10.8), false], [Vector2(-4.0, 15.0), false], [Vector2(-4.0, 21.4), false]],
				[[Vector2(0.0, 10.8), false], [Vector2(0.9, 15.0), false], [Vector2(0.9, 17.0), false], [Vector2(-0.9, 17.4), false],
						[Vector2(-0.9, 21.4), false]],
				[[Vector2(4.4, 10.8), false], [Vector2(4.5, 14.6), false], [Vector2(5.0, 17.3), false], [Vector2(3.0, 17.4), false],
						[Vector2(3.0, 21.4), false]]]
		5: # Plenarsaal: drei Bogenreihen blauer Sessel mit versetzten Gängen, vor dem Loch senkt sich die Präsidentenglocke.
			var c := Vector2(0.0, 27.0)
			_lane(h, Rect2(-8.0, 0.0, 16.0, 27.6))
			# Mittelgang schmal und gerade, Seitengänge breit und versetzt
			for row: Array in [[19.0, 3.6, 5.5], [14.5, 4.6, 6.5], [10.0, 3.0, 4.9]]:
				for side: float in [-1.0, 1.0]:
					_row(h, c, row[0], 0.7 * side, float(row[1]) * side)
					_row(h, c, row[0], float(row[2]) * side, 8.0 * side)
			h["stompers"] = [{ "rect": Rect2(-1.0, 20.4, 2.0, 1.4), "phase": 0.0 }]
			_block(h, Rect2(-1.1, 26.6, 2.2, 1.0), true)
			h["cup"] = Vector2(0.0, 24.6)
			h["paths"] = [[[Vector2(0.0, 6.8), false], [Vector2(0.0, 10.6), false], [Vector2(0.0, 15.0), false], [Vector2(0.0, 19.2), false]]]
			for side: float in [-1.0, 1.0]:
				h["paths"].append([[Vector2(4.5 * side, 7.4), false], [Vector2(4.6 * side, 10.8), false], [Vector2(5.55 * side, 12.6), false],
						[Vector2(5.4 * side, 15.6), false], [Vector2(3.95 * side, 16.8), false], [Vector2(3.9 * side, 19.8), false]])
	return h


## Rechteckige Bahn mit Banden ringsum.
static func _lane(h: Dictionary, r: Rect2) -> void:
	h["bounds"] = r
	h["floors"] = [r]
	_add_box(h, r)


## Punkt im Abstand r um c; Winkel 0 zeigt zum Bahnende (+z), positiv nach +x (im Bild links).
static func _polar(c: Vector2, r: float, angle: float) -> Vector2:
	return c + Vector2(sin(angle), cos(angle)) * r


static func arc(c: Vector2, r: float, a0: float, a1: float, steps: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in steps + 1:
		points.append(_polar(c, r, lerpf(a0, a1, float(i) / steps)))
	return points


## Gebogene Sitzreihe um c (Außenradius r, zum Abschlag hin) zwischen den x-Werten from und to, ringsum Banden.
static func _row(h: Dictionary, c: Vector2, r: float, from: float, to: float) -> void:
	var x0 := minf(from, to)
	var x1 := maxf(from, to)
	var inner := r - 0.8
	var steps := maxi(2, int((x1 - x0) / 0.9))
	var outline := PackedVector2Array()
	for i in steps + 1:
		var x := lerpf(x0, x1, float(i) / steps)
		outline.append(Vector2(x, c.y - sqrt(r * r - x * x)))
	for i in steps + 1:
		var x := lerpf(x1, x0, float(i) / steps)
		outline.append(Vector2(x, c.y - sqrt(inner * inner - x * x)))
	h["masked"].append_array(range(h["walls"].size(), h["walls"].size() + outline.size()))
	for i in outline.size():
		_wall(h, outline[i], outline[(i + 1) % outline.size()])
	h["rows"].append(outline)


## Schräg stehendes Solarpaneel von a nach b, 0,5 m breit, ringsum Banden.
static func _panel(h: Dictionary, a: Vector2, b: Vector2) -> void:
	var side := (b - a).normalized().orthogonal() * 0.25
	var outline := PackedVector2Array([a - side, b - side, b + side, a + side])
	h["masked"].append_array(range(h["walls"].size(), h["walls"].size() + 4))
	for i in 4:
		_wall(h, outline[i], outline[(i + 1) % 4])
	h["panels"].append(outline)


## Drachenschloss (finstere Lavaburg): 0–2 draußen (Zugbrücke über den Burggraben, Tor mit Fallgitter,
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
	h["masked"].append_array(range(h["walls"].size(), h["walls"].size() + 4))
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
	for ramp: Dictionary in h["ramps"]:
		if ramp.has("rect"):
			ramp["rect"] = Rect2(ramp["rect"].position + off, ramp["rect"].size)
		else:
			ramp["c"] += off
	for list: Array in [h["doors"], h["rovers"]]:
		for part: Dictionary in list:
			part["a"] += off
			part["b"] += off
	for tube: Dictionary in h["tubes"]:
		tube["in"] += off
		tube["out"] += off
	for key in ["deck", "rows", "panels"]:
		h[key] = h[key].map(func(points: PackedVector2Array) -> PackedVector2Array: return Transform2D(0.0, off) * points)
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


## Beschleunigung der Schrägen an der Stelle p (Vector2.ZERO = eben).
static func ramp_push(h: Dictionary, p: Vector2) -> Vector2:
	for ramp: Dictionary in h["ramps"]:
		if ramp.has("rect"):
			if ramp["rect"].has_point(p):
				return ramp["push"]
			continue
		var d: Vector2 = p - ramp["c"]
		var dist := d.length()
		if dist < ramp["r0"] or dist > ramp["r1"]:
			continue
		var a := atan2(d.x, d.y)
		if a >= ramp["a0"] and a <= ramp["a1"]:
			return Vector2(d.y, -d.x) / dist * float(ramp["push"])
	return Vector2.ZERO


## Ist die Tür zur Zeit t zu?
static func door_closed(d: Dictionary, t: float) -> bool:
	return fposmod(t / float(d["period"]) + float(d["phase"]), 1.0) >= float(d["open"])


## Wie weit die Tür offen steht (0 = zu, 1 = offen), nur fürs Aussehen: geht auf und zu, solange sie offen zählt.
static func door_gap(d: Dictionary, t: float) -> float:
	var f := fposmod(t / float(d["period"]) + float(d["phase"]), 1.0)
	var open: float = d["open"]
	return minf(smoothstep(0.0, 0.05, f), 1.0 - smoothstep(open - 0.06, open, f))


## Mitte eines Wagens zur Zeit t.
static func rover_pos(rv: Dictionary, t: float) -> Vector2:
	return rv["a"].lerp(rv["b"], 0.5 - 0.5 * cos((t / float(rv["period"]) + float(rv["phase"])) * TAU))


static func rover_velocity(rv: Dictionary, t: float) -> Vector2:
	var w := TAU / float(rv["period"])
	return (rv["b"] - rv["a"]) * 0.5 * w * sin((t / float(rv["period"]) + float(rv["phase"])) * TAU)


## Rohrpost: Länge des Rohrs und Lage der Büchse bei f (0 = Saugöffnung, 1 = Auswurf), in 3D.
static func tube_length(tube: Dictionary) -> float:
	return float(tube["high"]) * 2.0 + tube["in"].distance_to(tube["out"])


static func tube_point(tube: Dictionary, f: float) -> Vector3:
	var high: float = tube["high"]
	var from: Vector2 = tube["in"]
	var to: Vector2 = tube["out"]
	var way := clampf(f, 0.0, 1.0) * tube_length(tube)
	if way < high:
		return Vector3(from.x, way, from.y)
	way -= high
	var flat := from.distance_to(to)
	if way < flat:
		var p := from.lerp(to, way / flat)
		return Vector3(p.x, high, p.y)
	return Vector3(to.x, maxf(RADIUS, high - (way - flat)), to.y)


static func tube_duration(tube: Dictionary) -> float:
	return tube_length(tube) / TUBE_SPEED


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
## [["holed"|"lava"|"loop"|"loop_back"|"loop_out"|"tube"|"tube_out", Index], ...].
static func step(h: Dictionary, balls: Array, t: float, dt: float, rules: bool) -> Array:
	var events: Array = []
	var sub := dt / SUBSTEPS
	var sloped: bool = not h["ramps"].is_empty()
	var many: bool = h["walls"].size() > MANY_WALLS
	var near: Array = [] # Banden in Reichweite je Ball
	if many:
		for b: Ball in balls:
			near.append(_near_walls(h, b, dt) if b.state == State.ROLL else [])
	for s in SUBSTEPS:
		var now := t - dt + sub * (s + 1)
		for i in balls.size():
			var b: Ball = balls[i]
			if b.state != State.ROLL:
				continue
			var push := ramp_push(h, b.pos) if sloped else Vector2.ZERO
			b.pushed = push.length() > ROLL_DECEL
			if push != Vector2.ZERO:
				b.vel += push * sub
			var speed := b.vel.length()
			if push != Vector2.ZERO:
				# Auf der Schräge ohne Haltetempo, sonst käme ein liegender Ball nie ins Rollen
				b.vel *= maxf(0.0, 1.0 - (ROLL_DECEL + ROLL_DRAG * speed) * sub / maxf(speed, 0.0001))
			elif speed > 0.0:
				var slow := (ROLL_DECEL + ROLL_DRAG * speed) * sub
				b.vel = Vector2.ZERO if speed <= slow or speed - slow < STOP_SPEED else b.vel * ((speed - slow) / speed)
			var before := b.pos
			b.pos += b.vel * sub
			_collide_static(h, b, now, near[i] if many else h["walls"])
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
		elif b.state == State.TUBE:
			b.loop_time += dt
			var tube: Dictionary = h["tubes"][b.tube]
			if rules and b.loop_time >= tube_duration(tube):
				leave_tube(tube, b)
				events.append(["tube_out", i])
	return events


## Der Ball verlässt die Rohrpost am Auswurf.
static func leave_tube(tube: Dictionary, b: Ball) -> void:
	b.state = State.ROLL
	b.loop_time = 0.0
	b.pos = tube["out"]
	b.vel = tube["dir"] * float(tube["speed"])


## Banden, die Ball b in diesem Tick erreichen kann (großzügig gerechnet, das Ergebnis ist dasselbe wie mit allen).
static func _near_walls(h: Dictionary, b: Ball, dt: float) -> Array:
	if not h.has("wall_boxes"):
		h["wall_boxes"] = h["walls"].map(func(w: Array) -> Rect2: return Rect2(w[0], Vector2.ZERO).expand(w[1]))
	var reach := RADIUS + 0.4 + (b.vel.length() + MAX_SPEED) * dt
	var area := Rect2(b.pos, Vector2.ZERO).grow(reach)
	var boxes: Array = h["wall_boxes"]
	var found: Array = []
	for i in boxes.size():
		if area.intersects(boxes[i], true):
			found.append(h["walls"][i])
	return found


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
	for k in h["tubes"].size():
		if b.pos.distance_to(h["tubes"][k]["in"]) < TUBE_RADIUS:
			b.state = State.TUBE
			b.tube = k
			b.loop_time = 0.0
			b.pos = h["tubes"][k]["in"]
			b.vel = Vector2.ZERO
			return "tube"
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


static func _collide_static(h: Dictionary, b: Ball, t: float, walls: Array) -> void:
	for w: Array in walls:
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
	for d: Dictionary in h["doors"]:
		if door_closed(d, t):
			_collide_segment(b, d["a"], d["b"], WALL_BOUNCE)
	for rv: Dictionary in h["rovers"]:
		_collide_rover(b, rover_pos(rv, t), float(rv["r"]), rover_velocity(rv, t))


## Fahrender Wagen: runder Stoß, das Tempo des Wagens zählt mit.
static func _collide_rover(b: Ball, center: Vector2, radius: float, velocity: Vector2) -> void:
	var diff := b.pos - center
	var dist := diff.length()
	if dist >= radius + RADIUS or dist < 0.0001:
		return
	var n := diff / dist
	b.pos = center + n * (radius + RADIUS)
	var into := (b.vel - velocity).dot(n)
	if into < 0.0:
		b.vel -= n * into * (1.0 + ROVER_BOUNCE)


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
	if best_score >= 90.0 and h["hazard"] == "drop":
		best = _way_out(h, pos, best)
	var target: Vector2 = best[0]
	var d := pos.distance_to(target)
	var power := 1.0
	if not best[1]:
		var extra := 0.25 if best.size() > 2 else 0.4
		var needed := speed_for_distance(d + extra)
		if not h["ramps"].is_empty():
			needed = sqrt(maxf(0.0, needed * needed + 2.0 * _climb(h, pos, target)))
		power = clampf(needed / MAX_SPEED, 0.12, 1.0)
	return [yaw_towards(target - pos), power]


## Reichstag: Der Bot liegt so, dass kein Wegpunkt frei ist (z. B. direkt an einer Öffnung). Er sucht rundum eine
## Stelle, von der es weitergeht; findet er keine, bleibt es beim Ziel fallback.
static func _way_out(h: Dictionary, pos: Vector2, fallback: Array) -> Array:
	var found := fallback
	var best_cost := INF
	for k in 24:
		var dir := Vector2.from_angle(TAU * k / 24.0)
		var from := pos + dir * RADIUS * 1.5 # die nahe Kante selbst zählt nicht
		if h["lava"].any(func(r: Rect2) -> bool: return r.grow(0.05).has_point(from)):
			continue
		for far: float in [1.0, 2.0, 3.5]:
			var spot := pos + dir * far
			if not h["bounds"].has_point(spot) or not clear_line(h, from, spot):
				break
			for path: Array in h["paths"]:
				for n in path.size():
					if clear_line(h, spot, path[n][0]):
						var cost: float = far + spot.distance_to(path[n][0]) + path[n][0].distance_to(h["cup"])
						if cost < best_cost:
							best_cost = cost
							found = [spot, false]
	return found


## Kommt ein Schlag [yaw, Kraft] zur Bahnzeit t durch die Türen auf seinem Weg? Der Bot wartet sonst kurz.
static func doors_ready(h: Dictionary, pos: Vector2, shot: Array, t: float) -> bool:
	var velocity := shot_velocity(shot[0], shot[1])
	var speed := velocity.length()
	var reach := pos + velocity.normalized() * roll_distance(speed)
	for d: Dictionary in h["doors"]:
		var hit: Variant = Geometry2D.segment_intersects_segment(pos, reach, d["a"], d["b"])
		if hit != null and door_closed(d, t + pos.distance_to(hit) / maxf(1.0, speed * 0.75)):
			return false
	return true


## Arbeit gegen die Schrägen auf dem geraden Weg von a nach b (bergab negativ), damit der Bot den Schwung anpasst.
static func _climb(h: Dictionary, a: Vector2, b: Vector2) -> float:
	var steps := maxi(1, int(a.distance_to(b) / 0.25))
	var work := 0.0
	for k in steps:
		work -= ramp_push(h, a.lerp(b, (k + 0.5) / steps)).dot(b - a) / steps
	return work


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
