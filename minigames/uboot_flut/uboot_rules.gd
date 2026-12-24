extends RefCounted
## Regeln von „Leck im U-Boot“ ohne Szene und ohne Autoloads (getestet in tools/uboot_flut_test.tscn):
## Grundriss der vier Räume, welcher Raum wo liegt, Countdown, Druck und Ventile, welche Räume
## geflutet werden, Startplätze und Siegregel.
## Einbinden per: const Rules := preload("res://minigames/uboot_flut/uboot_rules.gd")

## Die vier Räume vom Bug (vorne, kleines x) zum Heck.
const ROOMS: Array[String] = ["Torpedoraum", "Mannschaftsquartier", "Kommandozentrale", "Maschinenraum"] # loc
## Dieselben Räume mit „im“ bzw. „in der“ davor, und mit Artikel für „nach …“.
const ROOMS_IN: Array[String] = ["im Torpedoraum", "im Mannschaftsquartier", "in der Kommandozentrale", "im Maschinenraum"] # loc
const ROOMS_TO: Array[String] = ["in den Torpedoraum", "ins Mannschaftsquartier", "in die Kommandozentrale", "in den Maschinenraum"] # loc

## Länge eines Raums (entlang x), Breite (z) und Höhe in Metern.
const ROOM_LENGTH := 9.0
const ROOM_WIDTH := 8.0
const ROOM_HEIGHT := 4.5
## Gang zwischen zwei Räumen: so lang und so breit. Wer hier steht, wenn die Luken zugehen, ist raus.
const CORRIDOR_LENGTH := 2.4
const CORRIDOR_WIDTH := 2.0
## Dicke der Schotten (Wände zwischen Raum und Gang); sie liegen außerhalb der Räume im Gang.
const WALL := 0.3
## Möbel stehen nur am Rand: Der Streifen |z| < FREE_HALF_WIDTH bleibt in jedem Raum frei.
const FREE_HALF_WIDTH := 2.3

## Countdown der 1. Runde, der 2., danach und ab LATE_FROM (Sekunden).
const COUNTDOWN_FIRST := 14.0
const COUNTDOWN_SECOND := 12.0
const COUNTDOWN_NORMAL := 10.0
const COUNTDOWN_LATE := 8.0
const LATE_FROM := 7
## Ab dann laufen immer zwei bzw. drei Räume voll, sonst fände eine Partie unter Vorsichtigen kein Ende.
const TWO_FROM := 7
const THREE_FROM := 10

## Druck eines Raums: 0 (dicht) bis MAX_PRESSURE (bricht gleich). Der Server lost ihn je Runde aus.
const MAX_PRESSURE := 3
## Gewicht eines Raums beim Auslosen je Druck. Auch Druck 0 kann es treffen, nur selten.
const FLOOD_WEIGHTS: Array[int] = [1, 2, 4, 8]
## So lange dreht man am Ventil, und so nah muss man dran sein.
const VALVE_TIME := 2.5
const VALVE_REACH := 1.8
## Bots: wechseln ab diesem Druck so oft den Raum, und drehen so oft am Ventil.
const BOT_FLEE_FROM := 2
const BOT_FLEE_CHANCE := 0.7
const BOT_VALVE_CHANCE := 0.2
## Bots: so oft (Prozent) verschätzen sie sich beim Hinsehen um eine Stufe, je nach Stärke mehr oder weniger.
const BOT_MISJUDGE := 15.0

## Wertung für alle, die am Ende gewonnen haben (über jeder Rundenzahl).
const WIN_SCORE := 1000.0


# --- Grundriss ------------------------------------------------------------------------

## Gesamtlänge des Boots innen (vier Räume und drei Gänge).
static func total_length() -> float:
	return ROOMS.size() * ROOM_LENGTH + (ROOMS.size() - 1) * CORRIDOR_LENGTH


## Vorderes Ende (kleines x) von Raum i; das Boot liegt mittig um x = 0.
static func room_start(i: int) -> float:
	return -total_length() / 2.0 + i * (ROOM_LENGTH + CORRIDOR_LENGTH)


static func room_end(i: int) -> float:
	return room_start(i) + ROOM_LENGTH


static func room_center(i: int) -> Vector3:
	return Vector3(room_start(i) + ROOM_LENGTH / 2.0, 0.0, 0.0)


## In welchem Raum steht jemand an pos? -1: in keinem (im Gang oder außerhalb).
static func room_at(pos: Vector3) -> int:
	if absf(pos.z) > ROOM_WIDTH / 2.0:
		return -1
	for i in ROOMS.size():
		if pos.x >= room_start(i) and pos.x <= room_end(i):
			return i
	return -1


## Steht jemand im Gang zwischen zwei Räumen (oder in einer Lukenöffnung)?
static func in_corridor(pos: Vector3) -> bool:
	if absf(pos.z) > CORRIDOR_WIDTH / 2.0:
		return false
	for i in ROOMS.size() - 1:
		if pos.x > room_end(i) and pos.x < room_start(i + 1):
			return true
	return false


## Mitte des Gangs hinter Raum i (zwischen Raum i und i + 1).
static func corridor_center(i: int) -> Vector3:
	return Vector3((room_end(i) + room_start(i + 1)) / 2.0, 0.0, 0.0)


# --- Ablauf ---------------------------------------------------------------------------

## Sekunden bis die Luken in Runde round_number (1, 2, 3 …) zugehen.
static func countdown_for(round_number: int) -> float:
	if round_number <= 1:
		return COUNTDOWN_FIRST
	if round_number == 2:
		return COUNTDOWN_SECOND
	return COUNTDOWN_LATE if round_number >= LATE_FROM else COUNTDOWN_NORMAL


## Wie viele Räume in dieser Runde volllaufen: jede zweite Runde zwei, sonst einer; spät mehr (nie alle).
static func flood_count(round_number: int) -> int:
	var count := 2 if round_number % 2 == 0 or round_number >= TWO_FROM else 1
	if round_number >= THREE_FROM:
		count = 3
	return mini(count, ROOMS.size() - 1)


## Druck je Raum für eine neue Runde.
static func roll_pressure(rng: RandomNumberGenerator) -> Array[int]:
	var result: Array[int] = []
	for i in ROOMS.size():
		result.append(rng.randi_range(0, MAX_PRESSURE))
	return result


## Welche Räume volllaufen (aufsteigend sortiert, nie alle): Zufall, gewichtet nach dem Druck.
static func pick_flooded(round_number: int, pressure: Array[int], rng: RandomNumberGenerator) -> Array[int]:
	var left: Array[int] = []
	for i in ROOMS.size():
		left.append(i)
	var result: Array[int] = []
	for k in flood_count(round_number):
		var total := 0
		for i in left:
			total += FLOOD_WEIGHTS[pressure[i]]
		var ticket := rng.randi_range(1, total)
		for i in left:
			ticket -= FLOOD_WEIGHTS[pressure[i]]
			if ticket <= 0:
				result.append(i)
				left.erase(i)
				break
	result.sort()
	return result


# --- Ventile ----------------------------------------------------------------------------

## Ventile eines Raums: je Nachbarraum eines, neben der Luke dorthin. Rückgabe: Nachbarräume.
static func neighbors(room: int) -> Array[int]:
	var result: Array[int] = []
	for other: int in [room - 1, room + 1]:
		if other >= 0 and other < ROOMS.size():
			result.append(other)
	return result


## Wo das Ventil von room nach to an der Wand sitzt (Mitte des Handrads).
static func valve_position(room: int, to: int) -> Vector3:
	var side := signf(to - room)
	return room_center(room) + Vector3(side * (ROOM_LENGTH / 2.0 - 0.3), 1.25, side * 1.75)


## An welchem Ventil steht jemand an pos? Rückgabe: Raum, in den es drückt, oder -1.
static func valve_at(pos: Vector3) -> int:
	var room := room_at(pos)
	var best := -1
	var best_distance := VALVE_REACH
	if room >= 0:
		for to in neighbors(room):
			var spot := valve_position(room, to)
			var distance := Vector2(pos.x - spot.x, pos.z - spot.z).length()
			if distance <= best_distance:
				best = to
				best_distance = distance
	return best


## Druck verschieben: 1 weniger in room, 1 mehr in to (höchstens MAX_PRESSURE, der Rest entweicht).
static func push_pressure(pressure: Array[int], room: int, to: int) -> void:
	if pressure[room] <= 0 or not neighbors(room).has(to):
		return
	pressure[room] -= 1
	pressure[to] = mini(MAX_PRESSURE, pressure[to] + 1)


## Namen der gefluteten Räume für die Anzeige, z. B. „Torpedoraum und Maschinenraum“.
static func flooded_text(rooms: Array) -> String: # noloc
	var names: Array[String] = []
	for i: int in rooms:
		names.append(ROOMS[i])
	if names.size() <= 1:
		return "".join(names)
	return ", ".join(names.slice(0, names.size() - 1)) + " und " + names[-1]


## Wer ist raus? positions: Spieler-ID -> Position beim Schließen der Luken.
## Raus ist, wer in einem gefluteten Raum oder in keinem Raum steht.
static func caught(positions: Dictionary, flooded: Array) -> Array[int]:
	var result: Array[int] = []
	for id: int in positions:
		var room := room_at(positions[id])
		if room < 0 or flooded.has(room):
			result.append(id)
	result.sort()
	return result


# --- Startplätze ----------------------------------------------------------------------

## Startplätze für count Spieler: reihum auf die vier Räume verteilt, im freien Mittelstreifen.
static func start_positions(count: int) -> Array[Vector3]:
	var per_room: Array[int] = [0, 0, 0, 0]
	for k in count:
		per_room[k % ROOMS.size()] += 1
	var slots: Array = [] # je Raum die Plätze
	for i in ROOMS.size():
		var list: Array[Vector3] = []
		var n := per_room[i]
		for s in n:
			# bis zu drei Spieler je Raum: in einer Reihe quer zum Boot, mit 1,5 m Abstand
			var offset := (s - (n - 1) / 2.0) * 1.5
			list.append(room_center(i) + Vector3(-1.0 if s % 2 == 1 else 1.0, 0.05, offset))
		slots.append(list)
	var result: Array[Vector3] = []
	var used: Array[int] = [0, 0, 0, 0]
	for k in count:
		var room := k % ROOMS.size()
		result.append(slots[room][used[room]])
		used[room] += 1
	return result


# --- Siegregel ------------------------------------------------------------------------

## Ergebnis einer Runde. alive_before: wer vor dieser Runde dabei war; survivors: wer übrig ist.
## Rückgabe: { "over": Spiel zu Ende?, "winners": Sieger (nur wenn over) }
##   - bleibt genau einer übrig, gewinnt er,
##   - erwischt es alle zugleich, gewinnen alle, die vor dieser Runde noch dabei waren,
##   - sonst geht es weiter (allein spielt man, bis es einen erwischt).
static func resolve_round(alive_before: Array, survivors: Array) -> Dictionary:
	if survivors.is_empty():
		return { "over": true, "winners": alive_before.duplicate() }
	if survivors.size() == 1 and alive_before.size() > 1:
		return { "over": true, "winners": survivors.duplicate() }
	return { "over": false, "winners": [] }


## Punktzahlen für die Rangliste: Sieger oben, alle anderen nach der Runde, in der sie
## rausgeflogen sind (später = besser, gleiche Runde = gleicher Platz).
static func scores(players: Array, out_round: Dictionary, winners: Array) -> Dictionary:
	var result := {}
	for id in players:
		result[id] = WIN_SCORE if winners.has(id) else float(out_round.get(id, 0))
	return result
