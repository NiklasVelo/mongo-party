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
const MAP_NAMES := { Map.MEADOW: "Wiese", Map.GLACIER: "Gletscher", Map.DESERT: "Wüste" }
const MAP_IDS := { Map.MEADOW: "wiese", Map.GLACIER: "gletscher", Map.DESERT: "wueste" }
## Namen der fünf Level je Karte (Reihenfolge wie in build_level).
const LEVEL_NAMES := {
	Map.MEADOW: ["Zwei Türme", "Brücke", "Hochstand", "Hüttendorf", "Doppelhaus"],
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
## Punkte je Teil und Bonus je übrigem Schuss, wenn alle Pokale einer Bahn gefallen sind.
const POINTS := { Mat.WOOD: 10, Mat.STONE: 20, Mat.ICE: 5, Mat.TARGET: 50, Mat.TNT: 30 }
const BONUS_PER_SHOT := 40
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
	match level:
		0: # Zwei Türme: zwei Stockwerke je Turm, weit auseinander (4 Pokale)
			var top := _floor(pieces, W, 18.0, 0.0, 1.5)
			_floor(pieces, W, 18.0, top, 1.5)
			top = _floor(pieces, S, 26.0, 0.0, 1.5, true, W)
			top = _floor(pieces, W, 26.0, top, 1.5)
			_put(pieces, S, 26.0, top, Vector2(0.7, 0.7))
		1: # Brücke: zwei Hütten, oben ein langes Brett mit zwei Pokalen, darunter TNT; hinten eine Hütte (5)
			var top := _floor(pieces, W, 18.0, 0.0, 1.5)
			_floor(pieces, W, 24.0, 0.0, 1.5)
			var deck := _put(pieces, W, 21.0, top, Vector2(6.4, 0.3))
			_goal(pieces, 20.0, deck)
			_goal(pieces, 22.0, deck)
			_tnt(pieces, 21.0, 0.0)
			_floor(pieces, W, 30.0, 0.0, 1.4)
		2: # Hochstand: hoher Turm, Pokale unten, Mitte und oben; hinten Kistenstapel und ein Pokal hinter Stein (5)
			var top := _floor(pieces, S, 19.5, 0.0, 1.4, true, W)
			top = _floor(pieces, W, 19.5, top, 1.4)
			top = _floor(pieces, W, 19.5, top, 1.4, false)
			_goal(pieces, 19.5, top)
			var crate := _put(pieces, W, 28.0, 0.0, Vector2(1.0, 1.0))
			crate = _put(pieces, W, 28.0, crate, Vector2(1.0, 1.0))
			_goal(pieces, 28.0, crate)
			_put(pieces, S, 30.8, 0.0, Vector2(0.6, 1.2))
			_goal(pieces, 31.6, 0.0)
		3: # Hüttendorf: Steinmauer vorn, drei Hütten mit Giebeln, TNT in der Gasse, Pokale überall (6)
			_put(pieces, S, 16.2, 0.0, Vector2(0.6, 1.2))
			var top := _floor(pieces, W, 18.2, 0.0, 1.4)
			_gable(pieces, 18.2, top)
			_tnt(pieces, 20.65, 0.0)
			top = _floor(pieces, W, 23.0, 0.0, 1.4)
			_goal(pieces, 23.0, top)
			_goal(pieces, 25.45, 0.0)
			top = _floor(pieces, W, 27.8, 0.0, 1.4)
			_goal(pieces, 27.8, _gable(pieces, 27.8, top))
		_: # Doppelhaus: zwei Zimmer nebeneinander, zwei Stockwerke; hinten ein Schuppen mit Pokal darin und darauf (5)
			var base := 0.0
			for f in 2:
				for x: float in [17.5, 20.0, 22.5]:
					_put(pieces, W, x, base, Vector2(PILLAR_WIDTH, 1.5))
				_goal(pieces, 18.75, base)
				if f == 1:
					_goal(pieces, 21.25, base)
				# Bretter reichen über die äußeren Pfeiler, innen stoßen sie auf dem mittleren zusammen
				var half := 2.5 + PILLAR_WIDTH / 2.0 # vom mittleren Pfeiler bis zur Außenkante
				_put(pieces, W, 20.0 - half / 2.0, base + 1.5, Vector2(half, 0.3))
				_put(pieces, W, 20.0 + half / 2.0, base + 1.5, Vector2(half, 0.3))
				base += 1.8
			_put(pieces, S, 20.0, base, Vector2(0.7, 0.7))
			var shed := _floor(pieces, W, 28.5, 0.0, 1.4)
			_goal(pieces, 28.5, shed)


# --- Gletscher: leichtes Eis auf Steinfüßen --------------------------------------------

static func _glacier(pieces: Array, level: int) -> void:
	var I := Mat.ICE
	var S := Mat.STONE
	match level:
		0: # Eistürme: drei schmale Türme mit Steinfuß, oben auf dem mittleren ein Pokal (4)
			for x: float in [18.0, 23.0, 28.0]:
				var top := _thin_floor(pieces, S, x, 0.0, true)
				top = _thin_floor(pieces, I, x, top, false)
				top = _thin_floor(pieces, I, x, top, false)
				if x == 23.0:
					_goal(pieces, x, top)
				else:
					_put(pieces, I, x, top, Vector2(0.7, 0.7))
		1: # Eiswall: Mauer aus Eis mit TNT unten in der Mitte und drei Pokalen obenauf; dahinter ein Unterstand (5)
			for k in 5:
				if k == 2:
					_tnt(pieces, 17.6 + k * 0.8, 0.0)
				else:
					_put(pieces, I, 17.6 + k * 0.8, 0.0, Vector2(0.8, 0.8))
			for k in 4:
				_put(pieces, I, 18.0 + k * 0.8, 0.8, Vector2(0.8, 0.8))
			for x: float in [18.2, 19.2, 20.2]:
				_goal(pieces, x, 1.6)
			_put(pieces, S, 24.9, 0.0, Vector2(0.36, 1.2))
			_put(pieces, S, 27.7, 0.0, Vector2(0.36, 1.2))
			_put(pieces, I, 26.3, 1.2, Vector2(3.2, 0.25))
			_goal(pieces, 25.6, 0.0)
			_goal(pieces, 27.0, 0.0)
		2: # Eistor: hohe Steinsäulen, Eisbalken mit zwei Pokalen, darunter TNT; hinten einer auf einem Felsen
			# und einer hinter einem Stein (4)
			_put(pieces, S, 19.0, 0.0, Vector2(0.6, 3.0))
			_put(pieces, S, 23.0, 0.0, Vector2(0.6, 3.0))
			var beam := _put(pieces, I, 21.0, 3.0, Vector2(4.8, 0.3))
			_goal(pieces, 20.2, beam)
			_goal(pieces, 21.8, beam)
			_tnt(pieces, 21.0, 0.0)
			_put(pieces, I, 20.1, 0.0, Vector2(0.6, 0.6))
			_put(pieces, I, 21.9, 0.0, Vector2(0.6, 0.6))
			var rock := _put(pieces, S, 28.0, 0.0, Vector2(1.0, 1.0))
			rock = _put(pieces, I, 28.0, rock, Vector2(0.6, 0.6))
			_goal(pieces, 28.0, rock)
			_put(pieces, S, 30.6, 0.0, Vector2(0.6, 1.2))
			_goal(pieces, 31.4, 0.0)
		3: # Eistreppe: vier Stufen aus Eis auf Stein, Pokale auf drei Stufen; dahinter ein schmaler Eisturm
			# mit Pokal oben und weit hinten einer am Boden (5)
			for k in 4:
				var x := 18.0 + k
				var top := _put(pieces, S, x, 0.0, Vector2(1.0, 0.6))
				for step in k:
					top = _put(pieces, I, x, top, Vector2(1.0, 0.6))
				if k != 1:
					_goal(pieces, x, top)
			var top := _thin_floor(pieces, S, 24.5, 0.0, false)
			top = _thin_floor(pieces, I, 24.5, top, false)
			_goal(pieces, 24.5, top)
			_put(pieces, I, 28.4, 0.0, Vector2(0.4, 1.0))
			_goal(pieces, 29.2, 0.0)
		_: # Eisschollen: drei Steinschollen mit Steinpfeilern, Eisdach und Pokal darunter; auf den hinteren
			# beiden Dächern noch je einer (5)
			for x: float in [17.5, 23.0, 28.5]:
				var floe := _put(pieces, S, x, 0.0, Vector2(1.6, 0.6))
				_put(pieces, S, x - 0.55, floe, Vector2(0.3, 1.0))
				_put(pieces, S, x + 0.55, floe, Vector2(0.3, 1.0))
				_goal(pieces, x, floe)
				var roof := _put(pieces, I, x, floe + 1.0, Vector2(1.5, 0.2))
				if x > 20.0:
					_goal(pieces, x, roof)


# --- Wüste: schwerer Stein, Holzaufbauten -----------------------------------------------

static func _desert(pieces: Array, level: int) -> void:
	var W := Mat.WOOD
	var S := Mat.STONE
	match level:
		0: # Pyramide: Stufen aus Stein (unten) und Holz, Pokale auf zwei Stufen und der Spitze;
			# dahinter TNT und eine Hütte (4)
			var center := 20.0
			for row in 4:
				var count := 5 - row
				for k in count:
					_put(pieces, S if row == 0 else W, center + (k - (count - 1) / 2.0) * DESERT_BLOCK.x,
							row * DESERT_BLOCK.y, DESERT_BLOCK)
			_goal(pieces, center - 2.7, DESERT_BLOCK.y)
			_goal(pieces, center + 1.5, 3.0 * DESERT_BLOCK.y)
			_goal(pieces, center, 4.0 * DESERT_BLOCK.y)
			_tnt(pieces, 23.8, 0.0)
			_floor(pieces, W, 27.5, 0.0, 1.4)
		1: # Tempel: vier Steinsäulen mit Holzbalken, links oben TNT, zwei Pokale darunter, einer oben;
			# hinten einer auf einem Sockel (4)
			var xs: Array[float] = [17.5, 19.5, 21.5, 23.5]
			for x in xs:
				_put(pieces, S, x, 0.0, Vector2(0.5, 2.0))
			var left := xs[0] - 0.25
			var right := xs[3] + 0.25
			var lintel := _put(pieces, W, (left + xs[1]) / 2.0, 2.0, Vector2(xs[1] - left, 0.3))
			var top := _put(pieces, W, (xs[1] + xs[2]) / 2.0, 2.0, Vector2(xs[2] - xs[1], 0.3))
			_put(pieces, W, (xs[2] + right) / 2.0, 2.0, Vector2(right - xs[2], 0.3))
			_tnt(pieces, 18.4, lintel)
			_goal(pieces, 18.5, 0.0)
			_goal(pieces, 22.5, 0.0)
			_goal(pieces, 20.5, top)
			var base := _put(pieces, S, 28.5, 0.0, Vector2(0.6, 1.0))
			_goal(pieces, 28.5, base)
		2: # Obelisk: Steinsäule mit Pokal obenauf, eine Hütte mit zwei Pokalen, hinten einer hinter einem Stein (4)
			var top := 0.0
			for k in 4:
				top = _put(pieces, S, 18.5, top, Vector2(0.8, 0.8))
			_goal(pieces, 18.5, top)
			top = _floor(pieces, W, 23.0, 0.0, 1.5)
			_goal(pieces, 23.0, top)
			_put(pieces, S, 27.8, 0.0, Vector2(0.6, 1.0))
			_goal(pieces, 28.6, 0.0)
		3: # Wehrturm: Steinmauer vorn mit Pokal, dahinter ein Turm mit drei Stockwerken und Pokal oben,
			# hinten einer hinter einem Stein (5)
			for k in 3:
				_put(pieces, S, 16.4 + k * 0.8, 0.0, Vector2(0.8, 0.8))
			for k in 2:
				_put(pieces, S, 16.8 + k * 0.8, 0.8, Vector2(0.8, 0.8))
			_goal(pieces, 17.2, 1.6)
			var top := _floor(pieces, S, 24.0, 0.0, 1.5, true, W)
			top = _floor(pieces, W, 24.0, top, 1.5, false)
			top = _floor(pieces, W, 24.0, top, 1.3)
			_goal(pieces, 24.0, top)
			_put(pieces, S, 28.4, 0.0, Vector2(0.6, 1.0))
			_goal(pieces, 29.2, 0.0)
		_: # Kistenberg: Kistenpyramide mit TNT-Kiste unten in der Mitte und Pokal oben, zwei Steinsockel
			# mit Pokalen, dazwischen einer am Boden (4)
			for row in 3:
				for k in 3 - row:
					var x := 18.0 + row * 0.5 + k
					if row == 0 and k == 1:
						_tnt(pieces, x, 0.0, Vector2(1.0, 1.0))
					else:
						_put(pieces, W, x, row * 1.0, Vector2(1.0, 1.0))
			_goal(pieces, 19.0, 3.0)
			var base := _put(pieces, S, 25.0, 0.0, Vector2(0.6, 1.4))
			_goal(pieces, 25.0, base)
			base = _put(pieces, S, 29.5, 0.0, Vector2(0.6, 1.4))
			_goal(pieces, 29.5, base)
			_goal(pieces, 27.25, 0.0)


# --- Bausteine -------------------------------------------------------------------------

## Teil mit Unterkante bottom; gibt die Oberkante zurück.
static func _put(pieces: Array, mat: int, x: float, bottom: float, size: Vector2) -> float:
	_add(pieces, mat, Vector2(x, bottom + size.y / 2.0), size)
	return bottom + size.y


static func _goal(pieces: Array, x: float, bottom: float) -> void:
	_put(pieces, Mat.TARGET, x, bottom, TARGET_SIZE)


static func _tnt(pieces: Array, x: float, bottom: float, size := TNT_SIZE) -> void:
	_put(pieces, Mat.TNT, x, bottom, size)


## Stockwerk: zwei Pfeiler, darauf ein Brett (plank_mat, sonst wie die Pfeiler), dazwischen ein
## Pokal. Gibt die Oberkante zurück.
static func _floor(pieces: Array, mat: int, x: float, bottom: float, height: float, target := true,
		plank_mat := -1) -> float:
	_put(pieces, mat, x - 0.95, bottom, Vector2(PILLAR_WIDTH, height))
	_put(pieces, mat, x + 0.95, bottom, Vector2(PILLAR_WIDTH, height))
	if target:
		_goal(pieces, x, bottom)
	return _put(pieces, mat if plank_mat < 0 else plank_mat, x, bottom + height, PLANK)


## Schmales Stockwerk (Gletscher): dünne Pfeiler, Eisbrett.
static func _thin_floor(pieces: Array, mat: int, x: float, bottom: float, target: bool) -> float:
	_put(pieces, mat, x - 0.6, bottom, Vector2(PILLAR_WIDTH * 0.8, 1.2))
	_put(pieces, mat, x + 0.6, bottom, Vector2(PILLAR_WIDTH * 0.8, 1.2))
	if target:
		_goal(pieces, x, bottom)
	return _put(pieces, Mat.ICE, x, bottom + 1.2, Vector2(1.8, 0.25))


## Kleiner Giebel aus zwei Latten und einem Eisbrett. Gibt die Oberkante zurück.
static func _gable(pieces: Array, x: float, bottom: float) -> float:
	_put(pieces, Mat.WOOD, x - 0.6, bottom, Vector2(0.3, 1.0))
	_put(pieces, Mat.WOOD, x + 0.6, bottom, Vector2(0.3, 1.0))
	return _put(pieces, Mat.ICE, x, bottom + 1.0, Vector2(1.8, 0.3))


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
