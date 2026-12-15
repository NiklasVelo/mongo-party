extends RefCounted
## Regeln von „Schleuder-Mongos“ ohne Knoten (auch im Test ohne Autoloads nutzbar): Bahnen,
## Karten, Bauwerke aus der Saat der Runde, Punkte, Flugbahn und die Zielhilfe der Bots.
##
## Eine Runde hat zwei Durchgänge auf zwei verschiedenen Karten (round_maps); jede Karte baut ihr
## eigenes Bauwerk (build_fort) und hat ihr eigenes Gelände (schleuder_look.gd).
##
## Jede Bahn liegt in der Ebene z = lane_z(i); alles darin hat nur x, y und eine Drehung um z.

enum Mat { WOOD, STONE, ICE, TARGET }
enum Map { MEADOW, CASTLE, GLACIER, DESERT }

## Name je Karte (Anzeige beim Wechsel).
const MAP_NAMES := { Map.MEADOW: "Wiese", Map.CASTLE: "Burg", Map.GLACIER: "Gletscher", Map.DESERT: "Wüste" }
## Durchgänge (Karten) pro Runde.
const STAGES := 2

## Schüsse pro Spieler und Spielzeit (Sekunden), beides je Karte.
const SHOTS := 3
const PLAY_TIME := 60.0
## Pause zwischen den Karten: Name einblenden, Bauwerk setzt sich.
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
## Wo die Bauwerke anfangen (x) und wie breit ein Turm ist.
const FORT_X := 16.0
const TOWER_GAP := 3.6
## Breite der Pfeiler (breiter = kippen schwerer).
const PILLAR_WIDTH := 0.45
## Ab dieser Verschiebung (m) oder Drehung (rad) zählt ein Teil als umgeworfen.
const MOVE_LIMIT := 0.5
const TURN_LIMIT := 0.4
const TARGET_MOVE_LIMIT := 0.5
const TARGET_TURN_LIMIT := 0.7
## Punkte je Teil und Bonus je übrigem Schuss, wenn alle Pokale einer Bahn gefallen sind.
const POINTS := { Mat.WOOD: 10, Mat.STONE: 20, Mat.ICE: 5, Mat.TARGET: 50 }
const BONUS_PER_SHOT := 40
## Dichte (Masse je m² Vorderfläche).
const DENSITY := { Mat.WOOD: 1.4, Mat.STONE: 2.6, Mat.ICE: 0.8, Mat.TARGET: 1.0 }
## Mutation „Mondschwerkraft“: so viel der normalen Schwerkraft.
const MOON_GRAVITY := 0.4
## Größe eines Pokals (Kollisionskasten).
const TARGET_SIZE := Vector2(0.6, 0.9)
## Block der Stufenpyramide (Wüste).
const DESERT_BLOCK := Vector2(1.2, 0.7)


static func lane_z(index: int) -> float:
	return -index * LANE_GAP


static func gravity(moon: bool) -> float:
	var g: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	return g * (MOON_GRAVITY if moon else 1.0)


## Die zwei Karten der Runde (verschieden, aus der Saat der Runde).
static func round_maps(seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 31 + 5
	var maps: Array = MAP_NAMES.keys()
	for i in range(maps.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: int = maps[i]
		maps[i] = maps[j]
		maps[j] = tmp
	return maps.slice(0, STAGES)


## Saat des Bauwerks im Durchgang stage.
static func stage_seed(seed_value: int, stage: int) -> int:
	return seed_value + stage * 7919


## Das Bauwerk einer Karte (für alle Bahnen gleich, damit es fair bleibt).
## Ein Teil: { "mat", "pos" (Mitte, Vector2), "size" (Vector2) }.
static func build_fort(seed_value: int, map := Map.MEADOW) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var pieces: Array = []
	var x := FORT_X + rng.randf_range(0.0, 2.0)
	match map:
		Map.CASTLE:
			x = _build_castle(pieces, rng, x)
		Map.GLACIER:
			x = _build_glacier(pieces, rng, x)
		Map.DESERT:
			x = _build_desert(pieces, rng, x)
		_:
			x = _build_meadow(pieces, rng, x)
	# Mindestens drei Pokale: sonst einen vor das Bauwerk stellen
	while count_targets(pieces) < 3:
		_add(pieces, Mat.TARGET, Vector2(x - TOWER_GAP / 2.0 + 0.4 * count_targets(pieces), TARGET_SIZE.y / 2.0), TARGET_SIZE)
	return pieces


## Wiese: 2–3 Türme mit 2–3 Stockwerken aus Holz, Stein oder Eis. Gibt das x hinter dem Bauwerk zurück.
static func _build_meadow(pieces: Array, rng: RandomNumberGenerator, x: float) -> float:
	var towers := rng.randi_range(2, 3)
	for t in towers:
		var floors := rng.randi_range(2, 3)
		var base := 0.0
		# Manchmal ein Sockel aus Stein unter dem Turm
		if rng.randf() < 0.4:
			_add(pieces, Mat.STONE, Vector2(x, 0.3), Vector2(2.8, 0.6))
			base = 0.6
		for f in floors:
			var mat := _floor_material(rng, f)
			var height := rng.randf_range(1.3, 1.7)
			# Zwei Pfeiler, oben ein Brett; dazwischen ein Pokal (oder ein Klotz)
			_add(pieces, mat, Vector2(x - 0.95, base + height / 2.0), Vector2(PILLAR_WIDTH, height))
			_add(pieces, mat, Vector2(x + 0.95, base + height / 2.0), Vector2(PILLAR_WIDTH, height))
			if f == 0 or rng.randf() < 0.6:
				_add(pieces, Mat.TARGET, Vector2(x, base + TARGET_SIZE.y / 2.0), TARGET_SIZE)
			elif rng.randf() < 0.7:
				_add(pieces, Mat.STONE, Vector2(x, base + 0.35), Vector2(0.7, 0.7))
			_add(pieces, mat, Vector2(x, base + height + 0.15), Vector2(2.6, 0.3))
			base += height + 0.3
		# Oben drauf: ein Pokal oder ein kleiner Giebel
		if rng.randf() < 0.55:
			_add(pieces, Mat.TARGET, Vector2(x, base + TARGET_SIZE.y / 2.0), TARGET_SIZE)
		else:
			_add(pieces, Mat.WOOD, Vector2(x - 0.6, base + 0.5), Vector2(0.3, 1.0))
			_add(pieces, Mat.WOOD, Vector2(x + 0.6, base + 0.5), Vector2(0.3, 1.0))
			_add(pieces, Mat.ICE, Vector2(x, base + 1.15), Vector2(1.8, 0.3))
		x += TOWER_GAP + rng.randf_range(0.0, 0.8)
	return x


## Burg: zwei Steintürme mit Zinnen, dazwischen eine Mauer aus Steinquadern mit Pokal obenauf.
static func _build_castle(pieces: Array, rng: RandomNumberGenerator, x: float) -> float:
	for t in 2:
		var tower_x := x + t * (2.0 * 1.6 + 2.4)
		var base := 0.0
		var floors := rng.randi_range(2, 3)
		for f in floors:
			var mat := Mat.STONE if f == 0 or rng.randf() < 0.5 else Mat.WOOD
			var height := rng.randf_range(1.3, 1.6)
			_add(pieces, mat, Vector2(tower_x - 0.95, base + height / 2.0), Vector2(PILLAR_WIDTH, height))
			_add(pieces, mat, Vector2(tower_x + 0.95, base + height / 2.0), Vector2(PILLAR_WIDTH, height))
			if f == 0 or rng.randf() < 0.5:
				_add(pieces, Mat.TARGET, Vector2(tower_x, base + TARGET_SIZE.y / 2.0), TARGET_SIZE)
			_add(pieces, Mat.WOOD, Vector2(tower_x, base + height + 0.15), Vector2(2.6, 0.3))
			base += height + 0.3
		# Zinnen: zwei Steinwürfel an den Rändern, dazwischen ein Pokal
		_add(pieces, Mat.STONE, Vector2(tower_x - 1.0, base + 0.25), Vector2(0.5, 0.5))
		_add(pieces, Mat.STONE, Vector2(tower_x + 1.0, base + 0.25), Vector2(0.5, 0.5))
		_add(pieces, Mat.TARGET, Vector2(tower_x, base + TARGET_SIZE.y / 2.0), TARGET_SIZE)
	# Mauer: drei Quader breit, zwei hoch, oben Zinnen und in der Mitte ein Pokal
	var wall_x := x + 1.6 + 0.4
	for row in 2:
		for k in 3:
			_add(pieces, Mat.STONE, Vector2(wall_x + k * 0.8, 0.4 + row * 0.8), Vector2(0.8, 0.8))
	_add(pieces, Mat.WOOD, Vector2(wall_x, 1.8), Vector2(0.4, 0.4))
	_add(pieces, Mat.TARGET, Vector2(wall_x + 0.8, 1.6 + TARGET_SIZE.y / 2.0), TARGET_SIZE)
	_add(pieces, Mat.WOOD, Vector2(wall_x + 1.6, 1.8), Vector2(0.4, 0.4))
	return x + 2.0 * 1.6 + 2.4 + TOWER_GAP


## Gletscher: 3 schmale, hohe Eistürme (leicht, wackelig), Pokale zwischen den Säulen.
static func _build_glacier(pieces: Array, rng: RandomNumberGenerator, x: float) -> float:
	for t in 3:
		var floors := rng.randi_range(3, 4)
		var base := 0.0
		for f in floors:
			var mat := Mat.STONE if f == 0 and rng.randf() < 0.3 else Mat.ICE if rng.randf() < 0.75 else Mat.WOOD
			var height := rng.randf_range(1.1, 1.35)
			_add(pieces, mat, Vector2(x - 0.6, base + height / 2.0), Vector2(PILLAR_WIDTH * 0.8, height))
			_add(pieces, mat, Vector2(x + 0.6, base + height / 2.0), Vector2(PILLAR_WIDTH * 0.8, height))
			if f % 2 == 0 or rng.randf() < 0.3:
				_add(pieces, Mat.TARGET, Vector2(x, base + TARGET_SIZE.y / 2.0), TARGET_SIZE)
			_add(pieces, Mat.ICE, Vector2(x, base + height + 0.125), Vector2(1.8, 0.25))
			base += height + 0.25
		_add(pieces, Mat.ICE, Vector2(x, base + 0.35), Vector2(0.7, 0.7))
		x += TOWER_GAP * 0.8 + rng.randf_range(0.0, 0.6)
	return x


## Wüste: Stufenpyramide aus Stein- und Holzblöcken, Pokale auf den Stufen und auf der Spitze,
## dahinter eine Holzhütte.
static func _build_desert(pieces: Array, rng: RandomNumberGenerator, x: float) -> float:
	var levels := rng.randi_range(3, 4)
	var center := x + (levels + 1) * DESERT_BLOCK.x / 2.0
	for level in levels:
		var count := levels + 1 - level
		var mat := Mat.STONE if level == 0 or rng.randf() < 0.4 else Mat.WOOD
		var y := DESERT_BLOCK.y / 2.0 + level * DESERT_BLOCK.y
		for k in count:
			_add(pieces, mat, Vector2(center + (k - (count - 1) / 2.0) * DESERT_BLOCK.x, y), DESERT_BLOCK)
		# Pokal auf der frei liegenden Stufe (vorn oder hinten)
		if level < levels - 1 and rng.randf() < 0.6:
			var side := 1.0 if rng.randf() < 0.5 else -1.0
			# Frei liegt je Seite ein halber Block: genau dort steht der Pokal
			_add(pieces, Mat.TARGET, Vector2(center + side * (count - 0.5) / 2.0 * DESERT_BLOCK.x,
					(level + 1) * DESERT_BLOCK.y + TARGET_SIZE.y / 2.0), TARGET_SIZE)
	_add(pieces, Mat.TARGET, Vector2(center, levels * DESERT_BLOCK.y + TARGET_SIZE.y / 2.0), TARGET_SIZE)
	# Hütte hinter der Pyramide
	var hut := center + (levels + 1) * DESERT_BLOCK.x / 2.0 + 2.0
	var height := rng.randf_range(1.3, 1.6)
	_add(pieces, Mat.WOOD, Vector2(hut - 0.95, height / 2.0), Vector2(PILLAR_WIDTH, height))
	_add(pieces, Mat.WOOD, Vector2(hut + 0.95, height / 2.0), Vector2(PILLAR_WIDTH, height))
	_add(pieces, Mat.TARGET, Vector2(hut, TARGET_SIZE.y / 2.0), TARGET_SIZE)
	_add(pieces, Mat.WOOD, Vector2(hut, height + 0.15), Vector2(2.6, 0.3))
	return hut + TOWER_GAP


static func _floor_material(rng: RandomNumberGenerator, floor_index: int) -> int:
	var roll := rng.randf()
	if floor_index == 0 and roll < 0.3:
		return Mat.STONE
	if roll < 0.25:
		return Mat.ICE
	return Mat.WOOD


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
