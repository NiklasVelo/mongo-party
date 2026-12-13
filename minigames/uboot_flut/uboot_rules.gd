extends RefCounted
## Regeln von „Leck im U-Boot“ ohne Szene und ohne Autoloads (getestet in tools/uboot_flut_test.tscn):
## Grundriss der vier Räume, welcher Raum wo liegt, Countdown, welche Räume geflutet werden,
## Startplätze und Siegregel.
## Einbinden per: const Rules := preload("res://minigames/uboot_flut/uboot_rules.gd")

## Die vier Räume vom Bug (vorne, kleines x) zum Heck.
const ROOMS: Array[String] = ["Torpedoraum", "Mannschaftsquartier", "Kommandozentrale", "Maschinenraum"]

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

## Countdown der 1. Runde, danach (Sekunden). Ab späteren Runden etwas kürzer, damit eine
## Partie mit vielen Vorsichtigen nicht ewig dauert.
const COUNTDOWN_FIRST := 20.0
const COUNTDOWN_NORMAL := 15.0
const COUNTDOWN_LATE := 12.0
const COUNTDOWN_LAST := 10.0
const LATE_FROM := 6
const LAST_FROM := 9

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
	if round_number >= LAST_FROM:
		return COUNTDOWN_LAST
	if round_number >= LATE_FROM:
		return COUNTDOWN_LATE
	return COUNTDOWN_NORMAL


## Wie viele Räume in dieser Runde volllaufen: jede zweite Runde zwei, sonst einer (nie alle).
static func flood_count(round_number: int) -> int:
	return mini(2 if round_number % 2 == 0 else 1, ROOMS.size() - 1)


## Welche Räume volllaufen (aufsteigend sortiert). Reiner Zufall, aber nie alle Räume.
static func pick_flooded(round_number: int, rng: RandomNumberGenerator) -> Array[int]:
	var all: Array[int] = []
	for i in ROOMS.size():
		all.append(i)
	# Mischen mit dem übergebenen Zufall (shuffle() nähme den globalen)
	for i in range(all.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := all[i]
		all[i] = all[j]
		all[j] = swap
	var result: Array[int] = all.slice(0, flood_count(round_number))
	result.sort()
	return result


## Namen der gefluteten Räume für die Anzeige, z. B. „Torpedoraum und Maschinenraum“.
static func flooded_text(rooms: Array) -> String:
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
