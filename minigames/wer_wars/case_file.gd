extends RefCounted
## Wer war's?: der Fall einer Runde, ohne Szene (damit er sich ohne Fenster testen lässt).
##
## Jeder Verdächtige (Spieler) hat zwei öffentliche Merkmale: wo er zur Tatzeit war (PLACES) und
## was er dabeihatte (ITEMS). Einer ist der Täter; seine Kombination kommt bei niemandem sonst vor.
## Jeder Unschuldige bekommt einen wahren Hinweis über den Täter. Erst alle wahren Hinweise
## zusammen lassen genau einen Verdächtigen übrig. Der Täter bekommt FORGERY_COUNT gefälschte
## Hinweise, die nicht auf ihn passen, aber auf mindestens einen Unschuldigen.
##
## Ein Hinweis ist ein Array [Art, Wert] (Art aus Clue), damit er sich leicht per RPC schicken lässt.
## Den Fall würfelt nur der Server, mit eigener Saat: Wer der Täter ist, darf kein Client vorher
## ausrechnen können.

enum Clue { PLACE, NOT_PLACE, ITEM, NOT_ITEM, ALIBI }

const PLACES: Array[String] = ["Küche", "Garten", "Keller", "Dachboden"]
const PLACES_IN: Array[String] = ["in der Küche", "im Garten", "im Keller", "auf dem Dachboden"]
const PLACE_COLORS: Array[Color] = [Color(0.95, 0.75, 0.3), Color(0.35, 0.75, 0.35), Color(0.45, 0.5, 0.75), Color(0.75, 0.45, 0.35)]
const ITEMS: Array[String] = ["Regenschirm", "Gitarre", "Taschenlampe", "Gummiente"]
const ITEMS_A: Array[String] = ["einen Regenschirm", "eine Gitarre", "eine Taschenlampe", "eine Gummiente"]
const ITEMS_NONE: Array[String] = ["keinen Regenschirm", "keine Gitarre", "keine Taschenlampe", "keine Gummiente"]
const FORGERY_COUNT := 3

## Die Verbrechen: Überschrift und ein, zwei Sätze dazu. Immer harmlos und albern.
const CRIMES: Array[Dictionary] = [
	{ "title": "Der Kuchen ist weg!", "text": "Eben stand noch eine Torte mit sieben Kerzen auf dem Tisch. Jetzt liegen da nur noch Krümel und eine Gabel." },
	{ "title": "Der Pokal ist verschwunden!", "text": "In der Vitrine stand der goldene Mongo-Pokal. Jetzt steht dort ein angemalter Joghurtbecher." },
	{ "title": "Der Gummibaum wurde umgetopft!", "text": "Die Lobbypflanze steht plötzlich in einem Kochtopf. Sie wirkt nicht glücklich." },
	{ "title": "Die Konfettikanone ging los!", "text": "Mitten in der Nacht, in der Besenkammer. Das Aufsammeln dauert Wochen." },
	{ "title": "Jemand hat die Musik geändert!", "text": "Statt Partymusik läuft seit einer Stunde nur Panflöte. Der Knopf ist mit Honig verklebt." },
	{ "title": "Der Hamster hat einen Schnurrbart!", "text": "Herr Knusper sah heute früh noch ganz normal aus. Jetzt trägt er einen aufgemalten Schnurrbart." },
	{ "title": "Überall liegt Ananas!", "text": "Auf jeder Pizza im Kühlschrank liegt jetzt Ananas. Sogar auf der Schokopizza." },
	{ "title": "Alle Stühle stehen kopf!", "text": "Jeder Stuhl in der Lobby steht verkehrt herum. Einer klebt sogar an der Decke." },
	{ "title": "Das WLAN-Passwort ist neu!", "text": "Es lautet jetzt „IchWarEsNicht123“. Sehr verdächtig." },
	{ "title": "Die Kekse sind angebissen!", "text": "Aus jedem Keks in der Dose fehlt genau ein Bissen. Wer macht so etwas?" },
	{ "title": "Der Pinguin ist los!", "text": "Der aufblasbare Pinguin aus dem Bällebad sitzt jetzt auf dem Dach und trägt eine Krone." },
	{ "title": "Die Socken sind vertauscht!", "text": "Aus der Garderobe fehlt von jedem Paar eine Socke. Die übrigen sind zu einer Girlande geknotet." },
]


## Würfelt einen Fall für diese Spieler. Gleiche Saat und gleiche Spieler ergeben denselben Fall,
## egal in welcher Reihenfolge die IDs kommen.
## Ergebnis: { "crime", "culprit", "traits": {id: [Ort, Gegenstand]}, "clues": {id: Hinweis}, "forgeries": [...] }
static func make_case(player_ids: Array, seed_value: int) -> Dictionary:
	var ids: Array = player_ids.duplicate()
	ids.sort()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var case := { "crime": rng.randi_range(0, CRIMES.size() - 1), "culprit": -1, "traits": {}, "clues": {}, "forgeries": [] }
	if ids.is_empty():
		return case
	var culprit: int = ids[rng.randi_range(0, ids.size() - 1)]
	case["culprit"] = culprit
	var traits: Dictionary = case["traits"]
	for id: int in ids:
		traits[id] = [rng.randi_range(0, PLACES.size() - 1), rng.randi_range(0, ITEMS.size() - 1)]
	# Niemand sonst hat dieselbe Kombination wie der Täter
	for id: int in ids:
		while id != culprit and traits[id] == traits[culprit]:
			traits[id] = [traits[id][0], rng.randi_range(0, ITEMS.size() - 1)]
	var innocents: Array = ids.filter(func(id: int) -> bool: return id != culprit)
	_shuffle(innocents, rng)
	case["clues"] = _deal_clues(innocents, culprit, traits, ids, rng)
	case["forgeries"] = _make_forgeries(culprit, traits, ids, rng)
	return case


## Passt der Hinweis auf den Verdächtigen id?
static func fits(clue: Array, id: int, traits: Dictionary) -> bool:
	if clue.size() != 2 or not traits.has(id):
		return false
	var own: Array = traits[id]
	match clue[0]:
		Clue.PLACE:
			return own[0] == clue[1]
		Clue.NOT_PLACE:
			return own[0] != clue[1]
		Clue.ITEM:
			return own[1] == clue[1]
		Clue.NOT_ITEM:
			return own[1] != clue[1]
		Clue.ALIBI:
			return id != clue[1]
	return false


## Alle Verdächtigen, auf die jeder dieser Hinweise passt (aufsteigend sortiert).
static func suspects_for(clues: Array, traits: Dictionary) -> Array:
	var result: Array = traits.keys().filter(func(id: int) -> bool:
		return clues.all(func(clue: Array) -> bool: return fits(clue, id, traits)))
	result.sort()
	return result


## Ist das ein gültiger Hinweis für diese Runde? (Prüft, was vom Netz kommt.)
static func is_valid(clue: Variant, traits: Dictionary) -> bool:
	if not clue is Array or clue.size() != 2 or not clue[0] is int or not clue[1] is int:
		return false
	match clue[0]:
		Clue.PLACE, Clue.NOT_PLACE:
			return clue[1] >= 0 and clue[1] < PLACES.size()
		Clue.ITEM, Clue.NOT_ITEM:
			return clue[1] >= 0 and clue[1] < ITEMS.size()
		Clue.ALIBI:
			return traits.has(clue[1])
	return false


## Der Hinweis als Satz. names: Spieler-ID -> Name (für Alibis).
static func clue_text(clue: Array, names: Dictionary) -> String:
	if clue.size() != 2:
		return "?"
	match clue[0]:
		Clue.PLACE:
			return "Der Täter war zur Tatzeit %s." % PLACES_IN[clue[1]]
		Clue.NOT_PLACE:
			return "Der Täter war zur Tatzeit nicht %s." % PLACES_IN[clue[1]]
		Clue.ITEM:
			return "Der Täter hatte %s dabei." % ITEMS_A[clue[1]]
		Clue.NOT_ITEM:
			return "Der Täter hatte %s dabei." % ITEMS_NONE[clue[1]]
		Clue.ALIBI:
			return "%s hat ein wasserdichtes Alibi." % names.get(clue[1], "?")
	return "?"


static func trait_text(own: Array) -> String:
	return "%s · %s" % [PLACES[own[0]], ITEMS[own[1]]]


## Wertung. votes: Wähler -> Verdächtiger. presented: wer seinen Hinweis vorgelegt hat.
## active: wer noch da ist (nur sie bekommen Punkte und zählen als Wähler).
## Verurteilt wird, wer allein die meisten Stimmen hat; Gleichstand an der Spitze heißt Freispruch.
## Unschuldige: +1 Hinweis vorgelegt, +3 richtig getippt, +2 wenn der Täter verurteilt wird.
## Täter: +1 je Unschuldigen, der nicht auf ihn getippt hat, +3 wenn er davonkommt.
static func score(culprit: int, votes: Dictionary, presented: Dictionary, active: Array) -> Dictionary:
	var counts := {}
	for voter: int in votes:
		if active.has(voter):
			counts[votes[voter]] = int(counts.get(votes[voter], 0)) + 1
	var convicted := -1
	var top := 0
	for id: int in counts:
		if counts[id] > top:
			top = counts[id]
			convicted = id
		elif counts[id] == top:
			convicted = -1
	if not active.has(culprit):
		convicted = culprit # geflohen: gilt als überführt
	var points := {}
	for id: int in active:
		if id == culprit:
			continue
		points[id] = (1 if presented.get(id, false) else 0) + (3 if votes.get(id, -1) == culprit else 0) \
				+ (2 if convicted == culprit else 0)
	if active.has(culprit):
		var fooled := 0
		for id: int in active:
			if id != culprit and votes.get(id, -1) != culprit:
				fooled += 1
		points[culprit] = fooled + (3 if convicted != culprit else 0)
	return { "points": points, "convicted": convicted, "counts": counts }


## Für Testbots: auf wen tippen? Wer zu den meisten vorgelegten Hinweisen passt (nicht man selbst).
## board: Array von [Vorleger, Hinweis]; own_clue: eigener wahrer Hinweis oder [].
static func bot_guess(me: int, board: Array, own_clue: Array, traits: Dictionary, rng: RandomNumberGenerator) -> int:
	var best: Array = []
	var best_score := -1
	var ids: Array = traits.keys()
	ids.sort()
	for id: int in ids:
		if id == me:
			continue
		var value := 0
		for card: Array in board:
			if card[0] != id and fits(card[1], id, traits):
				value += 1
		if not own_clue.is_empty() and fits(own_clue, id, traits):
			value += 2
		if value > best_score:
			best_score = value
			best = [id]
		elif value == best_score:
			best.append(id)
	return -1 if best.is_empty() else best[rng.randi_range(0, best.size() - 1)]


# --- Intern ------------------------------------------------------------------------------

## Wahre Hinweise für die Unschuldigen. Versucht erst schwache Hinweise (jeder schließt nur einen
## Teil aus), sodass alle zusammen genau den Täter übrig lassen; klappt das nicht, gierig.
static func _deal_clues(innocents: Array, culprit: int, traits: Dictionary, ids: Array, rng: RandomNumberGenerator) -> Dictionary:
	var pool := _true_clues(culprit, traits, innocents)
	for attempt in 40:
		var dealt := {}
		var remaining: Array = ids.duplicate()
		var used: Array = []
		for id: int in innocents:
			var limit := maxi(1, ceili((remaining.size() - 1) / 2.0))
			var options: Array = pool.filter(func(clue: Array) -> bool:
				var gone := _eliminated(clue, remaining, traits)
				return not used.has(clue) and clue != [Clue.ALIBI, id] and gone >= 1 and gone <= limit)
			var attributes: Array = options.filter(func(clue: Array) -> bool: return clue[0] != Clue.ALIBI)
			if not attributes.is_empty() and rng.randf() < 0.85:
				options = attributes
			if options.is_empty():
				options = pool.filter(func(clue: Array) -> bool: return not used.has(clue) and clue != [Clue.ALIBI, id])
			var clue: Array = options[rng.randi_range(0, options.size() - 1)]
			used.append(clue)
			dealt[id] = clue
			remaining = remaining.filter(func(s: int) -> bool: return fits(clue, s, traits))
		if remaining == [culprit]:
			return dealt
	# Gierig: immer der Hinweis, der am meisten ausschließt (Ort und Gegenstand reichen immer)
	var dealt := {}
	var remaining: Array = ids.duplicate()
	for id: int in innocents:
		var best: Array = []
		var best_gone := -1
		for clue: Array in pool:
			if dealt.values().has(clue) or clue == [Clue.ALIBI, id]:
				continue
			var gone := _eliminated(clue, remaining, traits) * 2 + (0 if clue[0] == Clue.ALIBI else 1)
			if gone > best_gone:
				best_gone = gone
				best = clue
		dealt[id] = best
		remaining = remaining.filter(func(s: int) -> bool: return fits(best, s, traits))
	return dealt


static func _true_clues(culprit: int, traits: Dictionary, innocents: Array) -> Array:
	var own: Array = traits[culprit]
	var pool: Array = [[Clue.PLACE, own[0]], [Clue.ITEM, own[1]]]
	for p in PLACES.size():
		if p != own[0]:
			pool.append([Clue.NOT_PLACE, p])
	for i in ITEMS.size():
		if i != own[1]:
			pool.append([Clue.NOT_ITEM, i])
	var sorted_innocents: Array = innocents.duplicate()
	sorted_innocents.sort()
	for id: int in sorted_innocents:
		pool.append([Clue.ALIBI, id])
	return pool


static func _eliminated(clue: Array, remaining: Array, traits: Dictionary) -> int:
	return remaining.filter(func(id: int) -> bool: return not fits(clue, id, traits)).size()


## Falsche Hinweise: passen nicht auf den Täter, aber auf mindestens einen Unschuldigen.
## Möglichst verschiedene Arten.
static func _make_forgeries(culprit: int, traits: Dictionary, ids: Array, rng: RandomNumberGenerator) -> Array:
	var candidates: Array = []
	for p in PLACES.size():
		candidates.append([Clue.PLACE, p])
		candidates.append([Clue.NOT_PLACE, p])
	for i in ITEMS.size():
		candidates.append([Clue.ITEM, i])
		candidates.append([Clue.NOT_ITEM, i])
	candidates.append([Clue.ALIBI, culprit])
	var others: Array = ids.filter(func(id: int) -> bool: return id != culprit)
	candidates = candidates.filter(func(clue: Array) -> bool:
		return not fits(clue, culprit, traits) and others.any(func(id: int) -> bool: return fits(clue, id, traits)))
	_shuffle(candidates, rng)
	var chosen: Array = []
	var kinds := {}
	for clue: Array in candidates: # erst je Art einer
		if chosen.size() < FORGERY_COUNT and not kinds.has(clue[0]):
			chosen.append(clue)
			kinds[clue[0]] = true
	for clue: Array in candidates:
		if chosen.size() < FORGERY_COUNT and not chosen.has(clue):
			chosen.append(clue)
	return chosen


static func _shuffle(list: Array, rng: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = list[i]
		list[i] = list[j]
		list[j] = tmp
