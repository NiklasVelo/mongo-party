extends RefCounted
## Regeln von „Schleuder-Mongos“ ohne Knoten (auch im Test ohne Autoloads nutzbar): Bahnen,
## Karten und Level, Punkte, Flugbahn und die Zielhilfe der Bots.
##
## Eine Runde spielt auf einer Karte (Wiese, Gletscher oder Wüste, je mit eigenem Gelände in
## schleuder_look.gd). Jede Karte hat fünf feste Level (build_level), drei davon kommen zufällig dran
## (round_plan). Die Level haben 3 bis 6 Pokale, verteilt über die Bahn, manche auch TNT, und sind
## etwa gleich schwer.
##
## Jede Bahn liegt in der Ebene z = lane_z(i); alles darin hat nur x, y und eine Drehung um z.

enum Mat { WOOD, STONE, ICE, TARGET, TNT }
enum Map { MEADOW, GLACIER, DESERT }

## Name und Kennung (Kommandozeile --map) je Karte.
const MAP_NAMES := { Map.MEADOW: "Wiese", Map.GLACIER: "Gletscher", Map.DESERT: "Wüste" } # loc
const MAP_IDS := { Map.MEADOW: "wiese", Map.GLACIER: "gletscher", Map.DESERT: "wueste" }
## Namen der fünf Level je Karte (Reihenfolge wie in build_level).
const LEVEL_NAMES := { # loc
	Map.MEADOW: ["Burg", "Brücke", "Hochstand", "Hüttendorf", "Fachwerkhaus"],
	Map.GLACIER: ["Eistürme", "Eiswall", "Eistor", "Eistreppe", "Eisschollen"],
	Map.DESERT: ["Pyramide", "Tempel", "Obelisk", "Wehrturm", "Kistenberg"],
}
const LEVELS := 5
## Level pro Runde.
const STAGES := 3

## Schüsse pro Spieler und Spielzeit (Sekunden), beides je Level.
const SHOTS := 5
const PLAY_TIME := 70.0
## Pause zwischen den Leveln: Name einblenden, Bauwerk setzt sich.
const STAGE_PAUSE := 3.0
## Abstand der Bahnen (z).
const LANE_GAP := 9.0
## Ruhelage der Figur in der Schleuder, wie weit man ziehen kann und wie schnell sie höchstens fliegt.
const POUCH := Vector2(0.0, 2.0)
const MAX_PULL := 2.4
const MIN_POWER := 0.15
const MAX_SPEED := 21.0
## Erlaubte Abschusswinkel (Bogenmaß): leicht nach unten bis fast senkrecht.
const MIN_ANGLE := -0.35
const MAX_ANGLE := 1.45
## Die Figur als Geschoss: Kugel, Masse (Bauteile wiegen um 1).
const BALL_RADIUS := 0.45
const BALL_MASS := 5.0
## Ein Schuss ist vorbei, wenn die Figur so lange (fast) ruht oder nach FLIGHT_MAX.
const REST_SPEED := 0.5
const REST_TIME := 0.6
const FLIGHT_MAX := 6.0
## Weiter als hier gilt die Figur als davongeflogen.
const OUT_X := 62.0
## Wo die Bauwerke anfangen (x).
const FORT_X := 16.0
## Breite der Pfeiler (breiter = kippen schwerer).
const PILLAR_WIDTH := 0.45
## Ab dieser Verschiebung (m) oder Drehung (rad) zählt ein Teil als umgeworfen.
const MOVE_LIMIT := 0.5
const TURN_LIMIT := 0.4
const TARGET_MOVE_LIMIT := 0.5
const TARGET_TURN_LIMIT := 0.7
## Punkte je Teil. Liegen alle Pokale einer Bahn, gibt es je übrigem Schuss einen Bonus (bonus_per_shot).
const POINTS := { Mat.WOOD: 10, Mat.STONE: 20, Mat.ICE: 5, Mat.TARGET: 50, Mat.TNT: 30 }
## Dichte (Masse je m² Vorderfläche).
const DENSITY := { Mat.WOOD: 1.4, Mat.STONE: 2.6, Mat.ICE: 0.8, Mat.TARGET: 1.0, Mat.TNT: 1.2 }
## TNT: zündet ab dieser Summe der Kontaktimpulse in einem Physikschritt (ruhende Last bleibt weit
## darunter), ab diesem Tempo (m/s) oder wenn es umgeworfen wird. Die Druckwelle stößt alles im Umkreis
## (m) mit bis zu TNT_PUSH m/s weg, nach außen weniger; anderes TNT darin geht mit hoch.
const TNT_SIZE := Vector2(0.8, 0.8)
const TNT_IMPULSE := 1.6
const TNT_SPEED := 4.0
const TNT_RADIUS := 3.5
const TNT_PUSH := 10.0
## Mutation „Mondschwerkraft“: so viel der normalen Schwerkraft.
const MOON_GRAVITY := 0.4
## Größe eines Pokals (Kollisionskasten).
const TARGET_SIZE := Vector2(0.6, 0.9)
## Block der Stufenpyramide (Wüste).
const DESERT_BLOCK := Vector2(1.2, 0.7)
## Brett auf einem Stockwerk.
const PLANK := Vector2(2.6, 0.3)


static func lane_z(index: int) -> float:
	return -index * LANE_GAP


static func gravity(moon: bool) -> float:
	var g: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	return g * (MOON_GRAVITY if moon else 1.0)


## Karte und Level der Runde aus der Saat: [Karte, [drei verschiedene Level]].
## forced_map / forced_level (≥ 0, zum Testen) legen die Karte bzw. das erste Level fest.
static func round_plan(seed_value: int, forced_map := -1, forced_level := -1) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 31 + 5
	var map := rng.randi_range(0, MAP_NAMES.size() - 1)
	if forced_map >= 0 and forced_map < MAP_NAMES.size():
		map = forced_map
	var levels: Array = range(LEVELS)
	for i in range(levels.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: int = levels[i]
		levels[i] = levels[j]
		levels[j] = tmp
	if forced_level >= 0 and forced_level < LEVELS:
		levels.erase(forced_level)
		levels.push_front(forced_level)
	return [map, levels.slice(0, STAGES)]


## Das Bauwerk eines Levels (für alle Bahnen gleich, damit es fair bleibt).
## Ein Teil: { "mat", "pos" (Mitte, Vector2), "size" (Vector2) }.
static func build_level(map: int, level: int) -> Array:
	var pieces: Array = []
	match map:
		Map.GLACIER:
			_glacier(pieces, level)
		Map.DESERT:
			_desert(pieces, level)
		_:
			_meadow(pieces, level)
	return pieces


# --- Wiese: Holz, ein bisschen Stein ---------------------------------------------------

static func _meadow(pieces: Array, level: int) -> void:
	var W := Mat.WOOD
	var S := Mat.STONE
	var T := Mat.TARGET
	match level:
		0: # Burg: Mauer mit Zinnen vorn, hoher Turm (Pokal unten und ganz oben in der Turmstube), Halle mit TNT
			# und Obergeschoss (Pokal darin und auf dem Dach), hinten ein zweiter Turm mit Pokal zwischen den Zinnen (5)
			var top := _wall(pieces, S, 15.0, 0.0, 2, 3, Vector2(0.6, 0.5))
			_merlons(pieces, S, 15.0, top, 1.2, 2)
			top = _hall(pieces, S, 17.0, 0.0, 1, 2.4, 1.5, { 0: T }, W)
			top = _hall(pieces, W, 17.0, top, 1, 2.4, 1.4)
			top = _hall(pieces, W, 17.2, top, 1, 2.0, 1.2, { 0: T })
			_merlons(pieces, S, 17.2, top, 2.0, 2)
			top = _hall(pieces, W, 20.0, 0.0, 3, 2.0, 1.5, { 1: Mat.TNT })
			top = _hall(pieces, W, 21.0, top, 2, 2.0, 1.3, { 0: T })
			_goal(pieces, 23.0, top)
			top = _hall(pieces, S, 27.0, 0.0, 1, 2.2, 1.4, {}, W)
			top = _hall(pieces, W, 27.0, top, 1, 2.2, 1.3)
			_merlons(pieces, S, 27.0, top, 2.2, 2)
			_goal(pieces, 28.1, top)
		1: # Brücke: Steinpfeiler, ein Mittelpfeiler und eine Steinmauer tragen die Fahrbahn, darauf ein Wachhäuschen;
			# darunter TNT und ein Pokal, hinten ein Kistenstapel (5)
			var top := _put(pieces, S, 15.9, 0.0, Vector2(0.6, 2.0))
			_put(pieces, S, 22.0, 0.0, Vector2(0.6, top))
			_wall(pieces, S, 26.6, 0.0, 3, 4, Vector2(0.6, 0.5))
			_put(pieces, W, 18.8, top, Vector2(6.4, 0.3))
			var deck := _put(pieces, W, 25.2, top, Vector2(6.4, 0.3))
			_tnt(pieces, 21.0, 0.0)
			_goal(pieces, 20.0, 0.0)
			_goal(pieces, 16.6, deck)
			_goal(pieces, 27.4, deck)
			var hut := _hall(pieces, W, 21.0, deck, 1, 2.0, 1.2, { 0: T })
			_put(pieces, W, 22.0, hut, Vector2(0.8, 0.4))
			var crate := _put(pieces, W, 30.5, 0.0, Vector2(1.0, 1.0))
			crate = _put(pieces, W, 30.5, crate, Vector2(1.0, 1.0))
			_goal(pieces, 30.5, crate)
		2: # Hochstand: drei Stockwerke mit Balkon nach hinten (Pokale in den unteren beiden, auf dem Balkon und
			# oben), dahinter eine Kistenpyramide mit Pokal und ein Grenzstein (5)
			var top := _hall(pieces, S, 19.5, 0.0, 1, 2.6, 1.4, { 0: T }, W)
			top = _hall(pieces, W, 19.5, top, 1, 2.6, 1.4, { 0: T })
			var balcony := _put(pieces, W, 21.3, top, Vector2(3.6, 0.3))
			_goal(pieces, 22.7, balcony)
			top = _hall(pieces, W, 19.8, balcony, 1, 2.0, 1.2)
			_goal(pieces, 20.8, top)
			for row in 3:
				for k in 3 - row:
					_put(pieces, W, 26.0 + row * 0.5 + k, row * 1.0, Vector2(1.0, 1.0))
			_goal(pieces, 27.0, 3.0)
			_put(pieces, S, 30.4, 0.0, Vector2(0.6, 1.2))
		3: # Hüttendorf: Steinmauer vorn, drei Hütten (eine mit Obergeschoss und Schornstein) mit Pokalen drin und
			# obendrauf, TNT in beiden Gassen, hinten ein Grenzstein (5)
			_put(pieces, S, 15.6, 0.0, Vector2(0.6, 1.0))
			var top := _hall(pieces, W, 16.8, 0.0, 1, 2.4, 1.4, { 0: T })
			_gable(pieces, 18.0, top)
			_tnt(pieces, 20.0, 0.0)
			top = _hall(pieces, W, 20.8, 0.0, 1, 2.6, 1.4, { 0: T })
			top = _hall(pieces, W, 20.8, top, 1, 2.6, 1.2)
			_goal(pieces, 22.1, top)
			_put(pieces, S, 23.0, top, Vector2(0.4, 0.8))
			_tnt(pieces, 24.2, 0.0)
			top = _hall(pieces, W, 25.0, 0.0, 1, 2.4, 1.4, { 0: T })
			_goal(pieces, 26.2, _gable(pieces, 26.2, top))
			_put(pieces, S, 28.8, 0.0, Vector2(0.6, 1.2))
		_: # Fachwerkhaus: Steinsockel, Erdgeschoss mit drei Zimmern, Obergeschoss mit zwei, Pokale verteilt;
			# hinten ein Schuppen mit Pokal darin und darauf (5)
			var top := _wall(pieces, S, 16.5, 0.0, 8, 1, Vector2(0.75, 0.5))
			top = _hall(pieces, W, 16.5, top, 3, 2.0, 1.4, { 0: T, 2: T })
			top = _hall(pieces, W, 17.0, top, 2, 2.5, 1.3, { 1: T })
			_put(pieces, S, 19.5, top, Vector2(0.8, 0.5))
			top = _hall(pieces, W, 26.0, 0.0, 1, 2.2, 1.2, { 0: T })
			_goal(pieces, 27.1, top)


# --- Gletscher: leichtes Eis auf Steinfüßen --------------------------------------------

static func _glacier(pieces: Array, level: int) -> void:
	var I := Mat.ICE
	var S := Mat.STONE
	match level:
		0: # Eistürme: drei verschieden hohe Türme mit Pokalen in und auf den Stockwerken, dazwischen
			# Eisbrocken, hinten einer hinter einem Stein (5)
			var top := _thin_floor(pieces, S, 17.5, 0.0, true)
			top = _thin_floor(pieces, I, 17.5, top, false)
			_put(pieces, I, 17.5, top, Vector2(0.7, 0.7))
			_put(pieces, I, 19.8, 0.0, Vector2(0.6, 0.6))
			_put(pieces, I, 19.8, 0.6, Vector2(0.6, 0.6))
			top = _thin_floor(pieces, S, 22.0, 0.0, false)
			top = _thin_floor(pieces, I, 22.0, top, true)
			top = _thin_floor(pieces, I, 22.0, top, false)
			_goal(pieces, 22.0, top)
			top = _thin_floor(pieces, S, 26.5, 0.0, false)
			top = _thin_floor(pieces, I, 26.5, top, false)
			_goal(pieces, 26.5, top)
			_put(pieces, S, 29.6, 0.0, Vector2(0.6, 1.2))
			_goal(pieces, 30.4, 0.0)
		1: # Eiswall: Mauer aus Eisblöcken im Verband mit TNT unten drin, zwei Pokalen obenauf und einem dahinter;
			# ein Unterstand mit Pokal darunter und einem Türmchen obendrauf (5)
			var block := Vector2(0.8, 0.6)
			var top := _wall(pieces, I, 16.4, 0.0, 6, 3, block, [2])
			_tnt(pieces, 16.4 + 2.5 * block.x, 0.0, block)
			for x: float in [17.2, 20.4]:
				_goal(pieces, x, top)
			_goal(pieces, 22.0, 0.0)
			_put(pieces, S, 24.4, 0.0, Vector2(0.36, 1.2))
			_put(pieces, S, 27.6, 0.0, Vector2(0.36, 1.2))
			var roof := _put(pieces, I, 26.0, 1.2, Vector2(3.6, 0.25))
			_goal(pieces, 26.0, 0.0)
			_goal(pieces, 26.0, _thin_floor(pieces, I, 26.0, roof, false))
		2: # Eistor: hohe Steinsäulen, langer Eisbalken mit zwei Pokalen und einem Eishäuschen (Pokal darin),
			# darunter TNT; hinten einer auf einem Felsen und einer hinter einem Stein (5)
			_put(pieces, S, 18.5, 0.0, Vector2(0.6, 3.0))
			_put(pieces, S, 23.5, 0.0, Vector2(0.6, 3.0))
			var beam := _put(pieces, I, 21.0, 3.0, Vector2(5.6, 0.3))
			_goal(pieces, 19.3, beam)
			_goal(pieces, 22.7, beam)
			var top := _thin_floor(pieces, I, 21.0, beam, true)
			_put(pieces, I, 21.0, top, Vector2(0.6, 0.6))
			_tnt(pieces, 21.0, 0.0)
			_put(pieces, I, 20.1, 0.0, Vector2(0.6, 0.6))
			_put(pieces, I, 21.9, 0.0, Vector2(0.6, 0.6))
			var rock := _put(pieces, S, 27.5, 0.0, Vector2(1.0, 1.0))
			rock = _put(pieces, I, 27.5, rock, Vector2(0.6, 0.6))
			_goal(pieces, 27.5, rock)
			_put(pieces, S, 30.4, 0.0, Vector2(0.6, 1.2))
			_goal(pieces, 31.2, 0.0)
		3: # Eistreppe: Treppe hinauf zu einer Plattform mit Eishäuschen (Pokal darunter, darin und obendrauf),
			# Treppe wieder hinunter; hinten einer hinter einer Eissäule (5)
			for k in 4:
				var x := 16.5 + k
				var top := _put(pieces, S, x, 0.0, Vector2(1.0, 0.6))
				for step in k:
					top = _put(pieces, I, x, top, Vector2(1.0, 0.6))
				if k == 1:
					_goal(pieces, x, top)
			_put(pieces, I, 20.4, 0.0, Vector2(0.4, 2.4))
			_put(pieces, I, 22.6, 0.0, Vector2(0.4, 2.4))
			var deck := _put(pieces, I, 21.5, 2.4, Vector2(2.8, 0.25))
			_goal(pieces, 21.5, 0.0)
			var top := _thin_floor(pieces, I, 21.5, deck, true)
			_goal(pieces, 21.5, top)
			for k in 4:
				var x := 23.5 + k
				var top2 := _put(pieces, S, x, 0.0, Vector2(1.0, 0.6))
				for step in 3 - k:
					top2 = _put(pieces, I, x, top2, Vector2(1.0, 0.6))
			_put(pieces, I, 28.6, 0.0, Vector2(0.4, 1.0))
			_goal(pieces, 29.4, 0.0)
		_: # Eisschollen: drei Steinschollen mit Eishütten, die mittlere mit Obergeschoss, eine Eisbrücke auf
			# einem Pfeiler aus Eiswürfeln; Pokale in jeder Hütte, oben in der mittleren, auf der Brücke und auf
			# dem hinteren Dach (6)
			for x: float in [17.5, 27.5]:
				var floe := _put(pieces, S, x, 0.0, Vector2(1.6, 0.6))
				_put(pieces, S, x - 0.55, floe, Vector2(0.3, 1.0))
				_put(pieces, S, x + 0.55, floe, Vector2(0.3, 1.0))
				_goal(pieces, x, floe)
				var roof := _put(pieces, I, x, floe + 1.0, Vector2(1.5, 0.2))
				if x > 20.0:
					_goal(pieces, x, roof)
			var floe := _put(pieces, S, 22.5, 0.0, Vector2(2.0, 0.6))
			_put(pieces, S, 21.75, floe, Vector2(0.3, 1.0))
			_put(pieces, S, 23.25, floe, Vector2(0.3, 1.0))
			_goal(pieces, 22.5, floe)
			var roof := _put(pieces, I, 22.5, floe + 1.0, Vector2(2.0, 0.2))
			_put(pieces, I, 21.85, roof, Vector2(0.3, 0.9))
			_put(pieces, I, 23.15, roof, Vector2(0.3, 0.9))
			_goal(pieces, 22.5, roof)
			_put(pieces, I, 22.5, roof + 0.9, Vector2(1.8, 0.2))
			var pier := 0.0
			for k in 3:
				pier = _put(pieces, I, 19.9, pier, Vector2(0.6, 0.6))
			var bridge := _put(pieces, I, 19.85, pier, Vector2(3.5, 0.2))
			_goal(pieces, 19.6, bridge)
			_put(pieces, I, 25.0, 0.0, Vector2(0.4, 0.8))
			_put(pieces, I, 25.0, 0.8, Vector2(0.4, 0.8))


# --- Wüste: schwerer Stein, Holzaufbauten -----------------------------------------------

static func _desert(pieces: Array, level: int) -> void:
	var W := Mat.WOOD
	var S := Mat.STONE
	var T := Mat.TARGET
	match level:
		0: # Pyramide: Stufen aus Stein und Holz mit einer Sprengkammer (TNT unter einem Holzsturz); TNT außen an
			# der Flanke zündet die Kammer mit und sprengt die Pyramide. Pokale auf zwei Absätzen und der Spitze,
			# dahinter einer auf dem Dach einer Hütte (4)
			var center := 20.5
			var block := DESERT_BLOCK
			for k in range(-3, 4):
				if k != 0 and k != 1:
					_put(pieces, W if k == -1 else S, center + k * block.x, 0.0, Vector2(block.x, 1.0))
			_tnt(pieces, center + 1.4, 0.0)
			var y := 1.0
			for row in range(1, 5):
				var count := 7 - row
				for k in count:
					var x := center + (k - (count - 1) / 2.0) * block.x
					if row == 1 and k >= 2 and k <= 4:
						if k == 3:
							_put(pieces, W, x, y, Vector2(3.0 * block.x, block.y))
					elif row == 2 and k == count - 1:
						_tnt(pieces, x, y, block) # zündet die Kammer mit
					else:
						_put(pieces, W, x, y, block)
				y += block.y
			_goal(pieces, center, y)
			_goal(pieces, center - 3.9, 1.0)
			_goal(pieces, center + 2.7, 1.0 + 2.0 * block.y)
			_goal(pieces, 28.2, _hall(pieces, W, 27.0, 0.0, 1, 2.4, 1.4))
		1: # Tempel: Sockel, zwei Säulenreihen übereinander mit Holzbalken, Giebel aus Stein; Pokale zwischen den
			# unteren Säulen, oben neben TNT und auf dem Giebel, hinten einer auf dem Altar (5)
			var base := _put(pieces, S, 21.0, 0.0, Vector2(9.0, 0.4))
			var xs: Array[float] = [17.0, 19.0, 21.0, 23.0, 25.0]
			for x in xs:
				_put(pieces, S, x, base, Vector2(0.4, 1.8))
			var y := base + 1.8
			_beams(pieces, W, [16.8, 19.0, 21.0, 23.0, 25.2], y)
			y += 0.3
			for x: float in [18.0, 20.0, 22.0, 24.0]:
				_put(pieces, S, x, y, Vector2(0.4, 1.2))
			_goal(pieces, 18.0, base)
			_goal(pieces, 22.0, base)
			_tnt(pieces, 19.0, y)
			_goal(pieces, 21.0, y)
			y += 1.2
			_beams(pieces, W, [17.8, 20.0, 22.0, 24.2], y)
			y += 0.3
			for x: float in [19.4, 21.0, 22.6]:
				_put(pieces, S, x, y, Vector2(1.2, 0.5))
			y += 0.5
			for x: float in [20.2, 21.8]:
				_put(pieces, S, x, y, Vector2(1.2, 0.5))
			_goal(pieces, 21.0, y + 0.5)
			_goal(pieces, 28.5, _put(pieces, S, 28.5, 0.0, Vector2(0.8, 0.8)))
		2: # Obelisk: schlanke Steinsäule mit Pokal obenauf und Baugerüst daneben (Pokal oben im Gerüst), eine
			# Halle mit Pokal darin, Sphinx und Pokal darauf, hinten einer hinter einem Stein (5)
			var top := _put(pieces, S, 17.5, 0.0, Vector2(0.9, 0.9))
			for width: float in [0.8, 0.7, 0.6]:
				top = _put(pieces, S, 17.5, top, Vector2(width, 0.8))
			_goal(pieces, 17.5, top)
			top = _hall(pieces, W, 18.4, 0.0, 1, 1.6, 1.3)
			_hall(pieces, W, 18.4, top, 1, 1.6, 1.3, { 0: T })
			top = _hall(pieces, S, 21.0, 0.0, 2, 2.2, 1.4, { 0: T }, W)
			top = _put(pieces, S, 21.8, top, Vector2(1.0, 0.5))
			_put(pieces, S, 21.6, top, Vector2(0.6, 0.6))
			_goal(pieces, 24.6, top - 0.5)
			_put(pieces, S, 28.0, 0.0, Vector2(0.6, 1.0))
			_goal(pieces, 28.8, 0.0)
		3: # Wehrturm: Mauer mit Zinnen und Pokal auf dem Wehrgang, Turm mit drei Stockwerken (Pokal unten und
			# zwischen den Zinnen), Pokal im Hof hinter einer Kiste, hinten einer auf der Rückmauer (5)
			var top := _wall(pieces, S, 15.6, 0.0, 3, 2, Vector2(0.8, 0.6))
			_merlons(pieces, S, 15.6, top, 2.4, 2, Vector2(0.5, 0.5))
			_goal(pieces, 16.8, top)
			top = _hall(pieces, S, 20.5, 0.0, 1, 2.6, 1.5, { 0: T }, W)
			top = _hall(pieces, W, 20.5, top, 1, 2.6, 1.4)
			top = _hall(pieces, W, 20.8, top, 1, 2.0, 1.2)
			_merlons(pieces, S, 20.8, top, 2.0, 2)
			_goal(pieces, 21.8, top)
			_put(pieces, W, 24.0, 0.0, Vector2(1.0, 1.0))
			_goal(pieces, 25.0, 0.0)
			_goal(pieces, 27.8, _wall(pieces, S, 27.0, 0.0, 2, 2, Vector2(0.8, 0.6)))
		_: # Kistenberg: Kistenpyramide mit TNT-Kiste unten und Pokal oben, ein Marktstand mit Pokal darin,
			# TNT daneben und Pokal auf dem Dach, ein Steinsockel und eine Kiste mit Pokal (5)
			for row in 4:
				for k in 4 - row:
					var x := 17.0 + row * 0.5 + k
					if row == 0 and k == 1:
						_tnt(pieces, x, 0.0, Vector2(1.0, 1.0))
					else:
						_put(pieces, W, x, row * 1.0, Vector2(1.0, 1.0))
			_goal(pieces, 18.5, 4.0)
			var top := _hall(pieces, W, 22.0, 0.0, 2, 2.0, 1.4, { 0: T, 1: Mat.TNT })
			_goal(pieces, 25.0, top)
			_goal(pieces, 28.0, _put(pieces, S, 28.0, 0.0, Vector2(0.6, 1.4)))
			_goal(pieces, 30.5, _put(pieces, W, 30.5, 0.0, Vector2(1.0, 1.0)))


# --- Bausteine -------------------------------------------------------------------------

## Teil mit Unterkante bottom; gibt die Oberkante zurück.
static func _put(pieces: Array, mat: int, x: float, bottom: float, size: Vector2) -> float:
	_add(pieces, mat, Vector2(x, bottom + size.y / 2.0), size)
	return bottom + size.y


static func _goal(pieces: Array, x: float, bottom: float) -> void:
	_put(pieces, Mat.TARGET, x, bottom, TARGET_SIZE)


static func _tnt(pieces: Array, x: float, bottom: float, size := TNT_SIZE) -> void:
	_put(pieces, Mat.TNT, x, bottom, size)


## Halle aus bays nebeneinanderliegenden Feldern (x0 = linke Außenkante, je Feld bay_w breit): ein Pfeiler
## an jeder Feldgrenze, darauf je Feld ein Brett; die Bretter stoßen auf den inneren Pfeilern zusammen.
## inside legt Pokale oder TNT in Felder ({ Feld: Mat }). Gibt die Oberkante zurück.
static func _hall(pieces: Array, mat: int, x0: float, bottom: float, bays: int, bay_w: float, height: float,
		inside := {}, plank_mat := -1) -> float:
	var width := bays * bay_w
	var step := (width - PILLAR_WIDTH) / bays
	var centers: Array[float] = []
	for k in bays + 1:
		centers.append(x0 + PILLAR_WIDTH / 2.0 + k * step)
		_put(pieces, mat, centers[k], bottom, Vector2(PILLAR_WIDTH, height))
	for k: int in inside:
		var x := (centers[k] + centers[k + 1]) / 2.0
		if inside[k] == Mat.TNT:
			_tnt(pieces, x, bottom)
		else:
			_goal(pieces, x, bottom)
	var edges: Array[float] = centers.duplicate()
	edges[0] = x0
	edges[bays] = x0 + width
	_beams(pieces, mat if plank_mat < 0 else plank_mat, edges, bottom + height)
	return bottom + height + 0.3


## Bretter (0,3 m dick) von Kante zu Kante: edges = [links, Stoß, Stoß, …, rechts].
static func _beams(pieces: Array, mat: int, edges: Array, bottom: float) -> void:
	for k in edges.size() - 1:
		_put(pieces, mat, (edges[k] + edges[k + 1]) / 2.0, bottom, Vector2(edges[k + 1] - edges[k], 0.3))


## Mauer im Verband (x0 = linke Kante): gerade Reihen aus cols ganzen Blöcken, ungerade versetzt mit halben
## Blöcken an den Enden. holes: Spalten der untersten Reihe, die frei bleiben (z. B. für TNT).
## Gibt die Oberkante zurück.
static func _wall(pieces: Array, mat: int, x0: float, bottom: float, cols: int, rows: int, block: Vector2,
		holes := []) -> float:
	for r in rows:
		var y := bottom + r * block.y
		if r % 2 == 0:
			for c in cols:
				if r > 0 or not holes.has(c):
					_put(pieces, mat, x0 + (c + 0.5) * block.x, y, block)
		else:
			var half := Vector2(block.x / 2.0, block.y)
			_put(pieces, mat, x0 + block.x / 4.0, y, half)
			for c in cols - 1:
				_put(pieces, mat, x0 + (c + 1) * block.x, y, block)
			_put(pieces, mat, x0 + cols * block.x - block.x / 4.0, y, half)
	return bottom + rows * block.y


## Zinnen: count kleine Blöcke gleichmäßig über width verteilt, die äußeren bündig mit den Kanten.
static func _merlons(pieces: Array, mat: int, x0: float, bottom: float, width: float, count: int,
		size := Vector2(0.4, 0.4)) -> void:
	for k in count:
		_put(pieces, mat, x0 + size.x / 2.0 + k * (width - size.x) / maxf(1.0, count - 1), bottom, size)


## Schmales Stockwerk (Gletscher): dünne Pfeiler, Eisbrett.
static func _thin_floor(pieces: Array, mat: int, x: float, bottom: float, target: bool) -> float:
	_put(pieces, mat, x - 0.6, bottom, Vector2(PILLAR_WIDTH * 0.8, 1.2))
	_put(pieces, mat, x + 0.6, bottom, Vector2(PILLAR_WIDTH * 0.8, 1.2))
	if target:
		_goal(pieces, x, bottom)
	return _put(pieces, Mat.ICE, x, bottom + 1.2, Vector2(1.8, 0.25))


## Kleiner Giebel aus zwei Latten und einem Brett. Gibt die Oberkante zurück.
static func _gable(pieces: Array, x: float, bottom: float) -> float:
	_put(pieces, Mat.WOOD, x - 0.6, bottom, Vector2(0.3, 1.0))
	_put(pieces, Mat.WOOD, x + 0.6, bottom, Vector2(0.3, 1.0))
	return _put(pieces, Mat.WOOD, x, bottom + 1.0, Vector2(1.8, 0.3))


static func _add(pieces: Array, mat: int, pos: Vector2, size: Vector2) -> void:
	pieces.append({ "mat": mat, "pos": pos, "size": size })


static func count_targets(pieces: Array) -> int:
	return pieces.filter(func(p: Dictionary) -> bool: return p["mat"] == Mat.TARGET).size()


static func mass_of(piece: Dictionary) -> float:
	var size: Vector2 = piece["size"]
	return maxf(0.15, size.x * size.y * DENSITY[piece["mat"]])


## Ist ein Teil umgeworfen? start/now: [x, y, Drehung].
static func knocked(mat: int, start: Vector3, now: Vector3) -> bool:
	var moved := Vector2(now.x - start.x, now.y - start.y).length()
	var turned := absf(angle_difference(start.z, now.z))
	if mat == Mat.TARGET:
		return moved > TARGET_MOVE_LIMIT or turned > TARGET_TURN_LIMIT
	return moved > MOVE_LIMIT or turned > TURN_LIMIT


static func points_for(mat: int) -> int:
	return POINTS[mat]


## Bonus je übrigem Schuss, wenn alle Pokale liegen, je Level: alle Teile außer den Pokalen zusammen
## (mehr kann kein Schuss an Trümmern holen) plus ein Pokal, auf volle 10 aufgerundet. So bringt ein
## gesparter Schuss immer mehr als jeder weitere Schuss ins Bauwerk: Bei gleich vielen Pokalen gewinnt,
## wer weniger Schüsse braucht (Wiese/Burg 650, Gletscher/Eistor 200 je Schuss).
static func bonus_per_shot(pieces: Array) -> int:
	var rubble := 0
	for piece: Dictionary in pieces:
		if piece["mat"] != Mat.TARGET:
			rubble += POINTS[piece["mat"]]
	return ceili((rubble + POINTS[Mat.TARGET]) / 10.0) * 10


## Abschuss aus Winkel und Kraft (beide schon geprüft): Geschwindigkeit in der Bahn.
static func launch_velocity(angle: float, power: float) -> Vector2:
	return Vector2(cos(angle), sin(angle)) * power * MAX_SPEED


static func valid_shot(angle: float, power: float) -> bool:
	return is_finite(angle) and is_finite(power) and angle >= MIN_ANGLE and angle <= MAX_ANGLE \
			and power >= MIN_POWER and power <= 1.0


## Winkel und Kraft aus dem Zug an der Schleuder (Zug = Mausposition − Ruhelage). Leer, wenn
## der Zug nicht nach hinten geht.
static func shot_from_pull(pull: Vector2) -> Array:
	if pull.length() < 0.05:
		return []
	var dir := -pull.normalized()
	if dir.x <= 0.05:
		return []
	var angle := clampf(atan2(dir.y, dir.x), MIN_ANGLE, MAX_ANGLE)
	var power := clampf(pull.length() / MAX_PULL, 0.0, 1.0)
	return [angle, power]


## Punkte der Flugbahn (ohne Hindernisse) für die Zielhilfe.
static func trajectory(angle: float, power: float, g: float, steps: int, dt: float) -> PackedVector2Array:
	var v := launch_velocity(angle, power)
	var points := PackedVector2Array()
	for i in steps:
		var t := (i + 1) * dt
		points.append(POUCH + v * t + Vector2(0.0, -0.5 * g * t * t))
	return points


## Bot: Kraft (0..1) für einen Winkel, damit die Flugbahn den Punkt (relativ zur Schleuder) trifft.
## −1, wenn es mit dem Winkel nicht geht.
static func power_for(angle: float, target: Vector2, g: float) -> float:
	var d := target - POUCH
	var c := cos(angle)
	var denom := 2.0 * c * c * (d.x * tan(angle) - d.y)
	if d.x <= 0.0 or denom <= 0.0:
		return -1.0
	var v := sqrt(g * d.x * d.x / denom)
	var power := v / MAX_SPEED
	return power if power >= MIN_POWER and power <= 1.0 else -1.0
