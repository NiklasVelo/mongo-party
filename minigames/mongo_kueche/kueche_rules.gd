extends RefCounted
## Regeln der Mongo-Küche ohne Autoloads und ohne Netzwerk: Zutaten, Rezepte, was beim Benutzen
## einer Station passiert, Aufbau einer Küche, Bestellplan und wie sich die Küche bewegt.
## Alles hängt nur von Saat und Zeit ab, damit Server und Clients dasselbe rechnen.
##
## Gegenstände sind kurze Texte:
##   ""                      nichts
##   "tomate:r"              Zutat, Zustand r (roh), g (geschnitten), b (gebraten), v (verbrannt)
##   "teller:brot:r+kaese:g" Teller mit Zutaten (sortiert), "teller:" ist ein leerer Teller

enum Station { COUNTER, CRATE, BOARD, STOVE, PLATES, SERVE, TRASH }
enum Kitchen { TRUCK, FLOES, SAHUR }

const KITCHEN_NAMES: Array[String] = ["Imbisslaster", "Eisschollen", "Sahur-Besuch"] # loc
const KITCHEN_HINTS: Array[String] = [ # loc
	"Die Küche fährt auf einem Laster mit: Bei Kurven und Bremsungen rutschen alle.",
	"Die Küche treibt auf zwei Eisschollen: Ab und zu reißt der Spalt auf. Springen oder warten!",
	"Sahur rennt immer wieder durch die Küche: Wen er erwischt, lässt alles fallen.",
]

const INGREDIENTS: Array[String] = ["tomate", "salat", "brot", "kaese", "fleisch"]
const INGREDIENT_NAMES := { # loc: Zutat
		"tomate": "Tomate", "salat": "Salat", "brot": "Brötchen", "kaese": "Käse",
		"fleisch": "Fleisch" }
## Diese Zutaten müssen aufs Schneidebrett, Fleisch muss auf den Herd, das Brötchen bleibt roh.
const CHOP: Array[String] = ["tomate", "salat", "kaese"]
const COOK: Array[String] = ["fleisch"]
## Was auf einen Teller darf
const READY: Array[String] = ["tomate:g", "salat:g", "kaese:g", "brot:r", "fleisch:b"]
const PLATE := "teller:"
const MAX_ON_PLATE := 4

const RECIPES: Array[Dictionary] = [ # loc
	{ "name": "Salat", "parts": ["salat:g", "tomate:g"], "points": 20 },
	{ "name": "Käsebrötchen", "parts": ["brot:r", "kaese:g"], "points": 20 },
	{ "name": "Burger", "parts": ["brot:r", "fleisch:b"], "points": 30 },
	{ "name": "Käseburger", "parts": ["brot:r", "fleisch:b", "kaese:g"], "points": 40 },
	{ "name": "Mongo-Burger", "parts": ["brot:r", "fleisch:b", "salat:g", "tomate:g"], "points": 60 },
]
## Wie oft ein Rezept im Bestellplan vorkommt (gleiche Reihenfolge wie RECIPES)
const RECIPE_WEIGHTS: Array[int] = [3, 3, 3, 2, 1]
const EXPIRED_PENALTY := 10
## Bis zu so viele Trinkgeldpunkte, je schneller desto mehr
const MAX_TIP := 10

const ROUND_TIME := 150.0
const CHOP_TIME := 2.4
const COOK_TIME := 7.0
## Nach dem Garwerden so lange, bis es verbrennt
const BURN_TIME := 10.0
## So nah (m, waagerecht) muss man an einer Station stehen
const REACH := 1.9

## Größe einer Küche: x von -HALF_W bis HALF_W, z von -HALF_D bis HALF_D
const HALF_W := 7.0
const HALF_D := 5.0
## Abstand der Küchen (entlang z; die Kamera schaut von +z)
const KITCHEN_SPACING := 26.0

## Eisschollen
const FLOE_START := 12.0
const FLOE_PERIOD := 22.0
const FLOE_GAP := 2.2

## Laster
const TRUCK_FIRST := 9.0
const TRUCK_WARN := 1.5

## Sahur
const SAHUR_FIRST := 8.0
const SAHUR_ACTIVE := 11.0
const SAHUR_AWAY := 9.0
const SAHUR_SPEED := 4.2
const SAHUR_HIT := 1.0
const SAHUR_WAIT := Vector3(-HALF_W - 1.6, 0.0, 0.0)
const SAHUR_PATH: Array[Vector3] = [Vector3(-5.6, 0, -2.4), Vector3(5.6, 0, -2.4), Vector3(5.6, 0, 2.4),
		Vector3(-5.6, 0, 2.4)]


# --- Gegenstände -----------------------------------------------------------------------------

static func ingredient_of(item: String) -> String:
	return item.get_slice(":", 0) if not is_plate(item) else ""


static func state_of(item: String) -> String:
	return item.get_slice(":", 1) if item.contains(":") and not is_plate(item) else ""


static func is_plate(item: String) -> bool:
	return item.begins_with(PLATE)


static func plate_parts(item: String) -> Array[String]:
	var result: Array[String] = []
	if not is_plate(item):
		return result
	var rest := item.substr(PLATE.length())
	if rest != "":
		for part in rest.split("+"):
			result.append(part)
	return result


static func make_plate(parts: Array) -> String:
	var sorted: Array[String] = []
	sorted.assign(parts)
	sorted.sort()
	return PLATE + "+".join(sorted)


## Passt diese Zutat noch auf den Teller? Nur fertige Zutaten, keine doppelt, und nur so,
## dass noch ein Rezept daraus werden kann.
static func can_add(plate: String, part: String) -> bool:
	if not is_plate(plate) or not READY.has(part):
		return false
	var parts := plate_parts(plate)
	if parts.has(part) or parts.size() >= MAX_ON_PLATE:
		return false
	parts.append(part)
	for recipe: Dictionary in RECIPES:
		if parts.all(func(p: String) -> bool: return recipe["parts"].has(p)):
			return true
	return false


static func add_to_plate(plate: String, part: String) -> String:
	var parts := plate_parts(plate)
	parts.append(part)
	return make_plate(parts)


## Rezept-Index, den dieser Teller genau ergibt, sonst -1.
static func recipe_of(plate: String) -> int:
	if not is_plate(plate):
		return -1
	var parts := plate_parts(plate)
	for i in RECIPES.size():
		var wanted: Array = RECIPES[i]["parts"]
		if parts.size() == wanted.size() and parts.all(func(p: String) -> bool: return wanted.has(p)):
			return i
	return -1


## Lesbarer Name, z. B. „Tomate (geschnitten)“ oder „Teller: Brötchen, Käse“.
static func describe(item: String) -> String:
	if item == "":
		return ""
	if is_plate(item):
		var parts := plate_parts(item)
		if parts.is_empty():
			return Loc.t("leerer Teller")
		var recipe := recipe_of(item)
		if recipe >= 0:
			return Loc.t(RECIPES[recipe]["name"])
		return Loc.t("Teller: %s") % ", ".join(parts.map(func(p: String) -> String: return ingredient_name(ingredient_of(p))))
	var ing := ingredient_of(item)
	match state_of(item):
		"g":
			return Loc.t("%s (geschnitten)") % ingredient_name(ing)
		"b":
			return Loc.t("%s (gebraten)") % ingredient_name(ing)
		"v":
			return Loc.t("%s (verbrannt)") % ingredient_name(ing)
		"r":
			if CHOP.has(ing) or COOK.has(ing):
				return Loc.t("%s (roh)") % ingredient_name(ing)
	return ingredient_name(ing)


## Name einer Zutat in der eigenen Sprache. Mit Kontext: Salat ist hier das Blatt, als Gericht der ganze Teller.
static func ingredient_name(ingredient: String) -> String:
	return Loc.t(INGREDIENT_NAMES[ingredient], "Zutat") if INGREDIENT_NAMES.has(ingredient) else "?"


## Geschnittene Fassung einer rohen Zutat oder "", wenn man sie nicht schneiden kann.
static func chopped(item: String) -> String:
	if state_of(item) == "r" and CHOP.has(ingredient_of(item)):
		return ingredient_of(item) + ":g"
	return ""


## Zustand von Fleisch nach so vielen Sekunden auf dem Herd.
static func cooked(item: String, seconds: float) -> String:
	if not COOK.has(ingredient_of(item)) or state_of(item) == "v":
		return item
	if seconds >= COOK_TIME + BURN_TIME:
		return ingredient_of(item) + ":v"
	if seconds >= COOK_TIME:
		return ingredient_of(item) + ":b"
	return item


## Was passiert, wenn man eine Station benutzt (außer der Ausgabe): [Station danach, Hand danach].
## extra ist bei Kisten die Zutat.
static func use(type: int, on_station: String, held: String, extra := "") -> Array[String]:
	match type:
		Station.CRATE:
			if held == "":
				return [on_station, extra + ":r"]
			if is_plate(held) and can_add(held, extra + ":r"):
				return [on_station, add_to_plate(held, extra + ":r")] # Brötchen direkt auf den Teller
			return [on_station, held]
		Station.PLATES:
			if held == "":
				return [on_station, PLATE]
			if READY.has(held):
				return [on_station, make_plate([held])]
			return [on_station, held]
		Station.TRASH:
			return [on_station, PLATE if is_plate(held) else ""]
		Station.STOVE:
			if held != "" and not is_plate(held) and not COOK.has(ingredient_of(held)):
				return [on_station, held] # nur Fleisch auf den Herd
	# Ablage, Brett und Herd: tauschen oder auf den Teller legen
	if held == "":
		return ["", on_station]
	if on_station == "":
		if type == Station.STOVE and is_plate(held):
			return [on_station, held]
		return [held, ""]
	if is_plate(held) and can_add(held, on_station):
		return ["", add_to_plate(held, on_station)]
	if is_plate(on_station) and can_add(on_station, held):
		return [add_to_plate(on_station, held), ""]
	return [on_station, held]


# --- Hinweise: was eine Station gerade tut ------------------------------------------------------

## Was „nehmen/ablegen“ an dieser Station mit dieser Hand tut, als kurzer Text („Tomate nehmen“,
## „aufs Brett legen“, „servieren“ …), oder "", wenn nichts passiert. Folgt aus use(), damit
## Hinweis und Regel nie auseinanderlaufen.
static func action_text(type: int, on_station: String, held: String, extra := "") -> String:
	if type == Station.SERVE:
		return Loc.t("servieren") if recipe_of(held) >= 0 else ""
	if type == Station.TRASH:
		if held == "" or held == PLATE:
			return ""
		return Loc.t("Teller leeren") if is_plate(held) else Loc.t("%s wegwerfen") % _short(held)
	var result := use(type, on_station, held, extra)
	if result[0] == on_station and result[1] == held:
		return ""
	match type:
		Station.CRATE:
			var name := ingredient_name(extra)
			return Loc.t("%s nehmen") % name if held == "" else Loc.t("%s auf den Teller") % name
		Station.PLATES:
			return Loc.t("Teller nehmen") if held == "" else Loc.t("auf einen Teller legen")
	if held == "":
		return Loc.t("%s nehmen") % _short(on_station)
	if on_station == "":
		match type:
			Station.BOARD:
				return Loc.t("aufs Brett legen")
			Station.STOVE:
				return Loc.t("auf den Herd legen")
		return Loc.t("ablegen")
	if result[0] == "":
		return Loc.t("%s auf den Teller") % _short(on_station)
	return Loc.t("auf den Teller legen")


## Warum an dieser Station gerade nichts geht (für den Hinweis), sonst "".
static func blocked_text(type: int, on_station: String, held: String) -> String:
	match type:
		Station.SERVE:
			if is_plate(held) and not plate_parts(held).is_empty():
				return Loc.t("noch nicht fertig")
			return Loc.t("fertige Gerichte hier abgeben")
		Station.STOVE:
			if held != "" and on_station == "" and not COOK.has(ingredient_of(held)):
				return Loc.t("nur Fleisch kommt auf den Herd")
		Station.CRATE:
			if held != "":
				return Loc.t("erst die Hände frei machen")
	if held != "" and on_station != "":
		return Loc.t("passt nicht zusammen")
	return ""


## Hinweis, dass man hier gerade schneiden kann ("" = nicht).
static func work_text(type: int, on_station: String) -> String:
	return Loc.t("halten: schneiden") if type == Station.BOARD and chopped(on_station) != "" else ""


## Ist diese Station der nächste sinnvolle Ort für das, was man trägt (mit leeren Händen: wo
## gerade etwas zu tun ist)? Ablegen auf freie Ablagen zählt nicht, sonst leuchtet alles.
static func suggested(type: int, on_station: String, held: String, extra := "") -> bool:
	if held == "":
		match type:
			Station.STOVE:
				return state_of(on_station) == "b" or state_of(on_station) == "v"
			Station.BOARD:
				return chopped(on_station) != ""
		return false
	if recipe_of(held) >= 0:
		return type == Station.SERVE
	if state_of(held) == "v":
		return type == Station.TRASH
	if chopped(held) != "":
		return type == Station.BOARD and on_station == ""
	if state_of(held) == "r" and COOK.has(ingredient_of(held)):
		return type == Station.STOVE and on_station == ""
	if READY.has(held):
		return type == Station.PLATES or (is_plate(on_station) and can_add(on_station, held))
	if is_plate(held):
		if type == Station.CRATE:
			return can_add(held, extra + ":r")
		return on_station != "" and can_add(held, on_station)
	return false


## Text für das Schild über der Figur („Tomate (roh)“, „Burger fertig!“, „leerer Teller“).
static func hand_text(item: String) -> String:
	var recipe := recipe_of(item)
	if recipe >= 0:
		return Loc.t("%s fertig!") % Loc.t(RECIPES[recipe]["name"])
	return describe(item)


static func _short(item: String) -> String:
	if is_plate(item):
		var recipe := recipe_of(item)
		return Loc.t(RECIPES[recipe]["name"]) if recipe >= 0 else Loc.t("Teller")
	return ingredient_name(ingredient_of(item))


# --- Aufbau einer Küche ---------------------------------------------------------------------

## Stationen einer Küche: [{ "type", "pos" (lokal, Mitte der Arbeitsplatte am Boden), "extra",
## "side" (-1 linke Scholle, 1 rechte) }]. Hinten Kisten und Herde, vorne Bretter und Ausgabe,
## in der Mitte eine Insel mit Ablagen.
static func layout() -> Array[Dictionary]:
	var back := [[Station.CRATE, "tomate"], [Station.CRATE, "salat"], [Station.CRATE, "brot"], [Station.CRATE, "kaese"],
			[Station.CRATE, "fleisch"], [Station.COUNTER, ""], [Station.COUNTER, ""], [Station.COUNTER, ""],
			[Station.STOVE, ""], [Station.STOVE, ""], [Station.STOVE, ""], [Station.COUNTER, ""], [Station.COUNTER, ""],
			[Station.TRASH, ""]]
	var front := [[Station.BOARD, ""], [Station.BOARD, ""], [Station.TRASH, ""], [Station.PLATES, ""],
			[Station.COUNTER, ""], [Station.COUNTER, ""], [Station.COUNTER, ""], [Station.COUNTER, ""],
			[Station.COUNTER, ""], [Station.BOARD, ""], [Station.PLATES, ""], [Station.COUNTER, ""],
			[Station.SERVE, ""], [Station.SERVE, ""]]
	var result: Array[Dictionary] = []
	for i in 14:
		var x := -6.5 + i
		result.append({ "type": back[i][0], "pos": Vector3(x, 0, -4.5), "extra": back[i][1], "side": -1 if x < 0 else 1 })
	for i in 14:
		var x := -6.5 + i
		result.append({ "type": front[i][0], "pos": Vector3(x, 0, 4.5), "extra": front[i][1], "side": -1 if x < 0 else 1 })
	for x in [-4.5, -3.5, -2.5, 2.5, 3.5, 4.5]:
		result.append({ "type": Station.COUNTER, "pos": Vector3(x, 0, 0), "extra": "", "side": -1 if x < 0 else 1 })
	return result


## Startplätze in einer Küche (lokal), weit genug von Insel, Spalt und Wänden.
static func spawn_spots() -> Array[Vector3]:
	return [Vector3(-4.5, 0.05, -2.2), Vector3(4.5, 0.05, -2.2), Vector3(-4.5, 0.05, 2.2), Vector3(4.5, 0.05, 2.2),
			Vector3(-1.8, 0.05, -2.2), Vector3(1.8, 0.05, 2.2), Vector3(-1.8, 0.05, 2.2), Vector3(1.8, 0.05, -2.2),
			Vector3(-6.0, 0.05, 0.0), Vector3(6.0, 0.05, 0.0), Vector3(-1.5, 0.05, 0.0), Vector3(1.5, 0.05, 0.0)]


## Mitte der Küche k von count (in Weltkoordinaten).
static func kitchen_origin(k: int, count: int) -> Vector3:
	return Vector3(0, 0, (k - (count - 1) / 2.0) * KITCHEN_SPACING)


# --- Bewegung der Küche ---------------------------------------------------------------------

## Eisschollen: Breite des Spalts zur Zeit t (0 = zu).
static func floe_gap(t: float) -> float:
	if t < FLOE_START:
		return 0.0
	var p := fmod(t - FLOE_START, FLOE_PERIOD)
	if p < 4.0:
		return FLOE_GAP * smoothstep(0.0, 4.0, p)
	if p < 11.0:
		return FLOE_GAP
	if p < 15.0:
		return FLOE_GAP * (1.0 - smoothstep(11.0, 15.0, p))
	return 0.0


## Versatz einer Scholle (side -1/1) entlang x.
static func floe_offset(side: int, t: float) -> float:
	return side * floe_gap(t) / 2.0


## Ist der Spalt gerade (fast) offen oder geht gleich auf? Für Anzeige und Bots.
static func floe_warning(t: float) -> bool:
	if t < FLOE_START - 2.0:
		return false
	var p := fposmod(t - FLOE_START, FLOE_PERIOD)
	return p > FLOE_PERIOD - 2.0 or p < 15.0


## Laster: Kurven und Bremsungen [Zeit, Richtung als Vector3 (lokal), Name], aus der Saat.
static func truck_events(seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var result: Array = []
	var t := TRUCK_FIRST
	while t < ROUND_TIME:
		var kind := rng.randi_range(0, 2)
		match kind:
			0:
				result.append([t, Vector3(0, 0, -1), "Linkskurve!"]) # loc
			1:
				result.append([t, Vector3(0, 0, 1), "Rechtskurve!"]) # loc
			_:
				result.append([t, Vector3(-1, 0, 0), "Vollbremsung!"]) # loc
		t += rng.randf_range(8.0, 13.0)
	return result


## Sahur: [Position (lokal), rennt er gerade?] zur Zeit t.
static func sahur_state(t: float) -> Array:
	if t < SAHUR_FIRST:
		return [SAHUR_WAIT, false]
	var cycle := SAHUR_ACTIVE + SAHUR_AWAY
	var round_index := int((t - SAHUR_FIRST) / cycle)
	var p := fmod(t - SAHUR_FIRST, cycle)
	if p >= SAHUR_ACTIVE:
		return [SAHUR_WAIT, false]
	# Abwechselnd andersherum
	var path := SAHUR_PATH.duplicate()
	if round_index % 2 == 1:
		path.reverse()
	var lengths: Array[float] = []
	var total := 0.0
	for i in path.size():
		var d: float = path[i].distance_to(path[(i + 1) % path.size()])
		lengths.append(d)
		total += d
	var s := fmod(p * SAHUR_SPEED, total)
	for i in path.size():
		if s <= lengths[i]:
			return [path[i].lerp(path[(i + 1) % path.size()], s / lengths[i]), true]
		s -= lengths[i]
	return [path[0], true]


# --- Bestellungen ---------------------------------------------------------------------------

## Abstand zwischen zwei Bestellungen, je mehr Köche in der größten Küche, desto schneller.
static func order_interval(cooks: int) -> float:
	return clampf(30.0 - 4.0 * cooks, 11.0, 26.0)


## So viele Bestellungen dürfen gleichzeitig offen sein.
static func max_open(cooks: int) -> int:
	return 3 + cooks / 3


## Geduld des Gasts für ein Rezept (s).
static func patience(recipe: int) -> float:
	return 45.0 + 15.0 * RECIPES[recipe]["parts"].size()


## Bestellplan für alle Küchen gleich: [[Zeit, Rezept]]. Am Anfang zwei leichte.
static func order_plan(seed_value: int, cooks: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var plan: Array = [[0.0, rng.randi_range(0, 1)], [0.0, 2 if rng.randf() < 0.5 else rng.randi_range(0, 1)]]
	var pool: Array[int] = []
	for i in RECIPES.size():
		for k in RECIPE_WEIGHTS[i]:
			pool.append(i)
	var t := order_interval(cooks) * 0.6
	while t < ROUND_TIME - 20.0:
		plan.append([t, pool[rng.randi_range(0, pool.size() - 1)]])
		t += order_interval(cooks) * rng.randf_range(0.8, 1.2)
	return plan


## Nachschub, wenn eine Küche keine offene Bestellung mehr hat: n-tes Ersatzgericht dieser Küche.
## Aus der Saat, also bekommt jede Küche dieselbe Folge (gerecht, egal wer zuerst leer ist).
static func refill_recipe(seed_value: int, n: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 7919 * n
	var pool: Array[int] = []
	for i in RECIPES.size():
		for k in RECIPE_WEIGHTS[i]:
			pool.append(i)
	return pool[rng.randi_range(0, pool.size() - 1)]


## Punkte für ein Gericht, rest = Anteil der verbliebenen Geduld (0..1).
static func dish_points(recipe: int, rest: float) -> int:
	return int(RECIPES[recipe]["points"]) + roundi(MAX_TIP * clampf(rest, 0.0, 1.0))


## Ausgleich bei ungleich großen Küchen: Punkte × √(größte Küche / eigene). Nicht ganz im
## Verhältnis, weil ein Koch mehr nicht entsprechend mehr schafft (3 gegen 2: × 1,22).
static func fair_factor(size: int, biggest: int) -> float:
	return sqrt(float(biggest) / size) if size > 0 else 1.0


static func fair_score(raw: int, size: int, biggest: int) -> int:
	return roundi(raw * fair_factor(size, biggest))
